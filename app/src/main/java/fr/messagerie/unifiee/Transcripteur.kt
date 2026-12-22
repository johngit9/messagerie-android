package fr.messagerie.unifiee

import android.content.Intent
import android.media.AudioFormat
import android.media.MediaCodec
import android.media.MediaExtractor
import android.media.MediaFormat
import android.os.Build
import android.os.Bundle
import android.os.ParcelFileDescriptor
import android.speech.RecognitionListener
import android.speech.RecognizerIntent
import android.speech.SpeechRecognizer
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.isActive
import kotlinx.coroutines.launch
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext
import kotlinx.coroutines.withTimeoutOrNull
import java.io.File
import java.io.FileOutputStream

/**
 * Transcription des messages vocaux avec la reconnaissance vocale du téléphone (Android 13 et plus).
 * Le son est ramené en 16 kHz mono et envoyé au rythme de la parole, morceau par morceau.
 * Le vocal est décodé sur le téléphone puis donné au service de reconnaissance ; la reconnaissance
 * « sur l'appareil » est utilisée quand le téléphone la propose. Le texte reste sur le téléphone.
 */
object Transcripteur {
    val possible get() = Build.VERSION.SDK_INT >= 33 && SpeechRecognizer.isRecognitionAvailable(Moteur.app)
    private val unAlaFois = Mutex()

    /** Format donné à la reconnaissance : 16 kHz, mono, 16 bits. */
    private const val FREQUENCE = 16_000
    private const val OCTETS_PAR_SECONDE = FREQUENCE * 2

    /**
     * Vitesse d'envoi du son à la reconnaissance (1 = temps réel).
     * Donné d'un bloc (lecture d'un fichier), le son arrivait plus vite que la reconnaissance du téléphone
     * ne le traite : elle en sautait des passages entiers, différents à chaque essai, ou ne rendait rien.
     */
    private const val VITESSE = 1.0

    /** Essais dans l'ordre : true = reconnaissance sur l'appareil, false = reconnaissance standard du téléphone. */
    private fun essais(): List<Boolean> {
        val app = Moteur.app
        val surAppareil = Build.VERSION.SDK_INT >= 33 && SpeechRecognizer.isOnDeviceRecognitionAvailable(app)
        return if (surAppareil) listOf(true, false) else listOf(false)
    }

    /** Durée du morceau à la vitesse d'envoi, plus une marge pour le démarrage et le résultat. */
    private fun delaiMax(octets: ByteArray) = (octets.size * 1000L / OCTETS_PAR_SECONDE / VITESSE).toLong() + 30_000L

    /**
     * Texte du vocal, ou une exception avec un message lisible.
     * Le vocal est coupé aux silences en morceaux de moins de ~25 s, reconnus l'un après l'autre :
     * la reconnaissance du téléphone s'arrête souvent à la première pause, ce qui tronquait les longs vocaux.
     * Le texte est ensuite remis en forme (majuscules, points, paragraphes) ; l'IA (Ollama, sur votre serveur)
     * corrige la ponctuation si elle est configurée, sans changer les mots.
     */
    suspend fun transcrire(m: Message, avancement: (String) -> Unit = {}): String =
        transcrireFichier(Moteur.fichierMedia(m), avancement)

    /**
     * Texte d'un fichier son : vocal reçu, ou dictée enregistrée dans la zone d'écriture
     * (« Texte » : la voix devient du texte à relire avant l'envoi).
     */
    suspend fun transcrireFichier(fichier: File, avancement: (String) -> Unit = {}): String = unAlaFois.withLock {
        if (Build.VERSION.SDK_INT < 33) throw IllegalStateException("il faut Android 13 ou plus")
        // Toujours 16 kHz mono 16 bits : le format natif de la reconnaissance (les vocaux arrivent souvent en 48 kHz)
        val pcm = withContext(Dispatchers.IO) { decoder(fichier) }
        try {
            val morceaux = withContext(Dispatchers.IO) { decouper(pcm, FREQUENCE, 1) }
            val textes = ArrayList<String>()
            var dernierEchec: Throwable? = null
            morceaux.forEachIndexed { i, f ->
                if (morceaux.size > 1) avancement("${i + 1}/${morceaux.size}") else avancement("≈ ${f.length() / OCTETS_PAR_SECONDE + 2} s")
                try {
                    val octets = withContext(Dispatchers.IO) { f.readBytes() }
                    // Reconnaissance sur le téléphone d'abord ; si elle ne rend rien, la reconnaissance standard du téléphone
                    val t = essais().firstNotNullOfOrNull { surAppareil ->
                        try { withTimeoutOrNull(delaiMax(octets)) { reconnaitre(octets, surAppareil) }?.takeIf { it.isNotBlank() } }
                        catch (e: Exception) { dernierEchec = e; null }
                    }
                    if (t != null) textes += t
                } finally { if (f != pcm) f.delete() }
            }
            if (textes.isEmpty()) throw dernierEchec ?: IllegalStateException("aucune parole reconnue")
            val brut = mettreEnForme(textes)
            if (!Moteur.cfg.ollamaConfigure) return@withLock brut
            avancement("mise en forme")
            withContext(Dispatchers.IO) { runCatching { Ollama(Moteur.cfg).ponctuer(brut) }.getOrNull() }
                ?.takeIf { memesMots(brut, it) } ?: brut
        } finally { pcm.delete() }
    }

    /** Majuscule en début de phrase, point final, un paragraphe par longue pause. */
    internal fun mettreEnForme(morceaux: List<String>): String = morceaux.map { it.trim() }.filter { it.isNotEmpty() }.joinToString("\n\n") { t ->
        val debut = t.replaceFirstChar { it.titlecase(java.util.Locale.FRANCE) }
        if (debut.last() in ".!?…»)") debut else "$debut."
    }

    /** L'IA a seulement ponctué : mêmes mots (à 8 % près), sinon on garde le texte reconnu. */
    internal fun memesMots(a: String, b: String): Boolean {
        fun mots(t: String) = t.lowercase(java.util.Locale.FRANCE).split(Regex("[^\\p{L}\\p{N}']+")).filter { it.isNotEmpty() }
        val x = mots(a); val y = mots(b)
        if (y.isEmpty()) return false
        val communs = x.groupingBy { it }.eachCount().let { cx -> y.groupingBy { it }.eachCount().entries.sumOf { (k, n) -> minOf(n, cx[k] ?: 0) } }
        return communs >= maxOf(x.size, y.size) * 0.92
    }

    /**
     * Coupe le PCM aux silences : morceaux de 3 à 25 s, coupés au moment le plus calme.
     * Un vocal court reste d'un seul morceau.
     */
    private fun decouper(pcm: File, frequence: Int, canaux: Int): List<File> {
        val octetsParSeconde = frequence * canaux * 2
        val total = pcm.length()
        if (total <= octetsParSeconde * 25L) return listOf(pcm)
        val octets = pcm.readBytes()
        // Énergie par tranche de 100 ms
        val tranche = (octetsParSeconde / 10).let { it - it % (2 * canaux) }
        val energies = ArrayList<Double>()
        var i = 0
        while (i < octets.size) {
            val fin = minOf(octets.size, i + tranche)
            var somme = 0.0; var n = 0
            var j = i
            while (j + 1 < fin) {
                val v = ((octets[j + 1].toInt() shl 8) or (octets[j].toInt() and 0xFF)).toShort().toDouble()
                somme += v * v; n++; j += 2
            }
            energies += if (n > 0) somme / n else 0.0
            i = fin
        }
        // Coupures : entre 3 s et 25 s après la précédente, à la tranche la plus calme (milieu d'un silence de préférence)
        val coupures = ArrayList<Int>()
        var debut = 0
        while (energies.size - debut > 250) {
            val de = debut + 30; val a = minOf(energies.size - 1, debut + 250)
            var meilleure = a; var min = Double.MAX_VALUE
            for (k in de..a) {
                // Calme sur 500 ms autour de k : préfère un vrai silence à un creux isolé
                val e = (maxOf(0, k - 2)..minOf(energies.size - 1, k + 2)).sumOf { energies[it] }
                if (e < min) { min = e; meilleure = k }
            }
            coupures += meilleure; debut = meilleure
        }
        if (coupures.isEmpty()) return listOf(pcm)
        val bornes = listOf(0) + coupures + listOf(energies.size)
        return bornes.zipWithNext().mapIndexed { n, (d, f) ->
            val sortie = File(Moteur.app.cacheDir, "transcription-$n.pcm")
            FileOutputStream(sortie).use { it.write(octets, d * tranche, minOf(octets.size, f * tranche) - d * tranche) }
            sortie
        }
    }

    /**
     * Décode le vocal (ogg/opus, m4a, amr…) puis le ramène en PCM 16 bits, mono, 16 kHz.
     * Gère la sortie en virgule flottante de certains décodeurs.
     */
    private fun decoder(source: File): File {
        val ex = MediaExtractor(); ex.setDataSource(source.absolutePath)
        val piste = (0 until ex.trackCount).firstOrNull { ex.getTrackFormat(it).getString(MediaFormat.KEY_MIME)?.startsWith("audio/") == true }
            ?: throw IllegalStateException("pas de piste audio")
        ex.selectTrack(piste)
        val format = ex.getTrackFormat(piste)
        val codec = MediaCodec.createDecoderByType(format.getString(MediaFormat.KEY_MIME)!!)
        codec.configure(format, null, null, 0); codec.start()
        val brut = File(Moteur.app.cacheDir, "transcription-brut.pcm")
        var frequence = format.getInteger(MediaFormat.KEY_SAMPLE_RATE)
        var canaux = format.getInteger(MediaFormat.KEY_CHANNEL_COUNT)
        var flottant = false
        FileOutputStream(brut).use { out ->
            val info = MediaCodec.BufferInfo()
            var finEntree = false
            while (true) {
                if (!finEntree) {
                    val i = codec.dequeueInputBuffer(10_000)
                    if (i >= 0) {
                        val n = ex.readSampleData(codec.getInputBuffer(i)!!, 0)
                        if (n < 0) { codec.queueInputBuffer(i, 0, 0, 0, MediaCodec.BUFFER_FLAG_END_OF_STREAM); finEntree = true }
                        else { codec.queueInputBuffer(i, 0, n, ex.sampleTime, 0); ex.advance() }
                    }
                }
                val o = codec.dequeueOutputBuffer(info, 10_000)
                if (o == MediaCodec.INFO_OUTPUT_FORMAT_CHANGED) {
                    codec.outputFormat.let { f ->
                        frequence = f.getInteger(MediaFormat.KEY_SAMPLE_RATE); canaux = f.getInteger(MediaFormat.KEY_CHANNEL_COUNT)
                        flottant = f.containsKey(MediaFormat.KEY_PCM_ENCODING) && f.getInteger(MediaFormat.KEY_PCM_ENCODING) == AudioFormat.ENCODING_PCM_FLOAT
                    }
                } else if (o >= 0) {
                    val b = codec.getOutputBuffer(o)!!
                    val octets = ByteArray(info.size); b.position(info.offset); b.get(octets)
                    out.write(octets)
                    codec.releaseOutputBuffer(o, false)
                    if (info.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM != 0) break
                }
            }
        }
        codec.stop(); codec.release(); ex.release()
        val octets = brut.readBytes(); brut.delete()
        val sortie = File(Moteur.app.cacheDir, "transcription.pcm")
        sortie.writeBytes(versPcm16(normaliser(octets, frequence, canaux, flottant)))
        return sortie
    }

    /** Échantillons du décodeur → mono, 16 kHz, en -1..1. */
    internal fun normaliser(octets: ByteArray, frequence: Int, canaux: Int, flottant: Boolean): FloatArray {
        val c = maxOf(1, canaux)
        val buf = java.nio.ByteBuffer.wrap(octets).order(java.nio.ByteOrder.LITTLE_ENDIAN)
        val n = if (flottant) octets.size / 4 / c else octets.size / 2 / c
        val mono = FloatArray(n)
        for (i in 0 until n) {
            var somme = 0f
            for (k in 0 until c) somme += if (flottant) buf.getFloat((i * c + k) * 4) else buf.getShort((i * c + k) * 2) / 32768f
            mono[i] = somme / c
        }
        return reechantillonner(mono, frequence, FREQUENCE)
    }

    /** Rééchantillonnage simple : moyenne sur la fenêtre de chaque échantillon de sortie (filtre anti-repliement) puis interpolation. */
    internal fun reechantillonner(x: FloatArray, de: Int, vers: Int): FloatArray {
        if (de == vers || x.isEmpty()) return x
        val rapport = de.toDouble() / vers
        val n = (x.size / rapport).toInt()
        val y = FloatArray(n)
        if (rapport > 1) {
            // Sommes cumulées : moyenne de x sur [i·r, (i+1)·r)
            val cumul = DoubleArray(x.size + 1)
            for (i in x.indices) cumul[i + 1] = cumul[i] + x[i]
            for (i in 0 until n) {
                val a = (i * rapport).toInt(); val b = minOf(x.size, maxOf(a + 1, ((i + 1) * rapport).toInt()))
                y[i] = ((cumul[b] - cumul[a]) / (b - a)).toFloat()
            }
        } else {
            for (i in 0 until n) {
                val p = i * rapport; val a = p.toInt(); val f = (p - a).toFloat()
                y[i] = x[a] * (1 - f) + x[minOf(x.size - 1, a + 1)] * f
            }
        }
        return y
    }

    private fun versPcm16(x: FloatArray): ByteArray {
        val b = java.nio.ByteBuffer.allocate(x.size * 2).order(java.nio.ByteOrder.LITTLE_ENDIAN)
        for (v in x) b.putShort((v.coerceIn(-1f, 1f) * 32767f).toInt().toShort())
        return b.array()
    }

    /**
     * Reconnaît un morceau (PCM 16 kHz mono). Le son passe par un tube, au rythme de la parole,
     * précédé d'un court silence (démarrage de la reconnaissance) et suivi d'un silence (pour qu'elle
     * termine la dernière phrase au lieu de la couper à la fin du fichier).
     */
    private suspend fun reconnaitre(pcm: ByteArray, surAppareil: Boolean): String = coroutineScope {
        val (lecture, ecriture) = ParcelFileDescriptor.createPipe()
        val envoi = launch(Dispatchers.IO) {
            try {
                ParcelFileDescriptor.AutoCloseOutputStream(ecriture).use { out ->
                    val bloc = OCTETS_PAR_SECONDE / 10 // 100 ms
                    val debut = System.nanoTime()
                    var envoye = 0L
                    fun ecrire(b: ByteArray, de: Int, n: Int) {
                        out.write(b, de, n); envoye += n
                        // Attendre que le son envoyé corresponde au temps écoulé (à la vitesse choisie)
                        val attendu = (envoye * 1_000_000_000L / OCTETS_PAR_SECONDE / VITESSE).toLong()
                        val avance = attendu - (System.nanoTime() - debut)
                        if (avance > 0) Thread.sleep(avance / 1_000_000, (avance % 1_000_000).toInt())
                    }
                    val silence = ByteArray(bloc)
                    repeat(3) { ecrire(silence, 0, bloc) }
                    var i = 0
                    while (i < pcm.size && isActive) { val n = minOf(bloc, pcm.size - i); ecrire(pcm, i, n); i += n }
                    repeat(15) { if (isActive) ecrire(silence, 0, bloc) }
                }
            } catch (_: java.io.IOException) { /* reconnaissance terminée avant la fin de l'envoi */ }
        }
        try { ecouter(lecture, surAppareil) } finally { envoi.cancel(); runCatching { lecture.close() } }
    }

    private suspend fun ecouter(pfd: ParcelFileDescriptor, surAppareil: Boolean): String = withContext(Dispatchers.Main) {
        val app = Moteur.app
        val r = if (surAppareil) SpeechRecognizer.createOnDeviceSpeechRecognizer(app) else SpeechRecognizer.createSpeechRecognizer(app)
        val fini = CompletableDeferred<String>()
        val morceaux = ArrayList<String>()
        r.setRecognitionListener(object : RecognitionListener {
            private fun texte(b: Bundle?) = b?.getStringArrayList(SpeechRecognizer.RESULTS_RECOGNITION)?.firstOrNull()?.trim().orEmpty()
            override fun onSegmentResults(b: Bundle) { texte(b).takeIf { it.isNotEmpty() }?.let { morceaux += it } }
            override fun onEndOfSegmentedSession() { fini.complete(morceaux.joinToString(" ")) }
            override fun onResults(b: Bundle?) { texte(b).takeIf { it.isNotEmpty() }?.let { morceaux += it }; fini.complete(morceaux.joinToString(" ")) }
            override fun onError(code: Int) {
                if (morceaux.isNotEmpty()) fini.complete(morceaux.joinToString(" "))
                else fini.completeExceptionally(IllegalStateException(when (code) {
                    SpeechRecognizer.ERROR_NO_MATCH, SpeechRecognizer.ERROR_SPEECH_TIMEOUT -> "aucune parole reconnue"
                    SpeechRecognizer.ERROR_INSUFFICIENT_PERMISSIONS -> "autorisez le micro pour Messagerie"
                    SpeechRecognizer.ERROR_NETWORK, SpeechRecognizer.ERROR_NETWORK_TIMEOUT -> "réseau indisponible pour la reconnaissance"
                    SpeechRecognizer.ERROR_LANGUAGE_NOT_SUPPORTED, SpeechRecognizer.ERROR_LANGUAGE_UNAVAILABLE -> "le français n'est pas installé pour la reconnaissance vocale"
                    else -> "la reconnaissance a échoué (code $code)"
                }))
            }
            override fun onReadyForSpeech(p: Bundle?) {}
            override fun onBeginningOfSpeech() {}
            override fun onRmsChanged(v: Float) {}
            override fun onBufferReceived(b: ByteArray?) {}
            override fun onEndOfSpeech() {}
            override fun onPartialResults(b: Bundle?) {}
            override fun onEvent(t: Int, b: Bundle?) {}
        })
        val intent = Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH)
            .putExtra(RecognizerIntent.EXTRA_LANGUAGE_MODEL, RecognizerIntent.LANGUAGE_MODEL_FREE_FORM)
            .putExtra(RecognizerIntent.EXTRA_LANGUAGE, "fr-FR")
            .putExtra(RecognizerIntent.EXTRA_PREFER_OFFLINE, true)
            .putExtra(RecognizerIntent.EXTRA_AUDIO_SOURCE, pfd)
            .putExtra(RecognizerIntent.EXTRA_AUDIO_SOURCE_CHANNEL_COUNT, 1)
            .putExtra(RecognizerIntent.EXTRA_AUDIO_SOURCE_ENCODING, AudioFormat.ENCODING_PCM_16BIT)
            .putExtra(RecognizerIntent.EXTRA_AUDIO_SOURCE_SAMPLING_RATE, FREQUENCE)
            .putExtra(RecognizerIntent.EXTRA_SEGMENTED_SESSION, RecognizerIntent.EXTRA_AUDIO_SOURCE)
            // Ponctuation et majuscules par la reconnaissance elle-même quand elle sait le faire
            .putExtra(RecognizerIntent.EXTRA_ENABLE_FORMATTING, RecognizerIntent.FORMATTING_OPTIMIZE_QUALITY)
            .putExtra(RecognizerIntent.EXTRA_MASK_OFFENSIVE_WORDS, false)
            // Ne pas s'arrêter aux pauses (indications, pas toujours suivies)
            .putExtra(RecognizerIntent.EXTRA_SPEECH_INPUT_COMPLETE_SILENCE_LENGTH_MILLIS, 10_000L)
            .putExtra(RecognizerIntent.EXTRA_SPEECH_INPUT_POSSIBLY_COMPLETE_SILENCE_LENGTH_MILLIS, 10_000L)
        try {
            r.startListening(intent)
            fini.await()
        } finally {
            runCatching { r.destroy() }
        }
    }
}

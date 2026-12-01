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
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext
import kotlinx.coroutines.withTimeoutOrNull
import java.io.File
import java.io.FileOutputStream

/**
 * Transcription des messages vocaux avec la reconnaissance vocale du téléphone (Android 13 et plus).
 * Le vocal est décodé sur le téléphone puis donné au service de reconnaissance ; la reconnaissance
 * « sur l'appareil » est utilisée quand le téléphone la propose. Le texte reste sur le téléphone.
 */
object Transcripteur {
    val possible get() = Build.VERSION.SDK_INT >= 33 && SpeechRecognizer.isRecognitionAvailable(Moteur.app)
    private val unAlaFois = Mutex()

    /**
     * Texte du vocal, ou une exception avec un message lisible.
     * Le vocal est coupé aux silences en morceaux de moins de ~25 s, reconnus l'un après l'autre :
     * la reconnaissance du téléphone s'arrête souvent à la première pause, ce qui tronquait les longs vocaux.
     * Le texte est ensuite remis en forme (majuscules, points, paragraphes) ; l'IA (Ollama, sur votre serveur)
     * corrige la ponctuation si elle est configurée, sans changer les mots.
     */
    suspend fun transcrire(m: Message, avancement: (String) -> Unit = {}): String = unAlaFois.withLock {
        if (Build.VERSION.SDK_INT < 33) throw IllegalStateException("il faut Android 13 ou plus")
        val fichier = Moteur.fichierMedia(m)
        val (pcm, frequence, canaux) = withContext(Dispatchers.IO) { decoder(fichier) }
        try {
            val morceaux = withContext(Dispatchers.IO) { decouper(pcm, frequence, canaux) }
            val textes = ArrayList<String>()
            var dernierEchec: Throwable? = null
            morceaux.forEachIndexed { i, f ->
                if (morceaux.size > 1) avancement("${i + 1}/${morceaux.size}")
                try {
                    val t = withTimeoutOrNull(120_000) { reconnaitre(f, frequence, canaux) }
                    if (!t.isNullOrBlank()) textes += t
                } catch (e: Exception) { dernierEchec = e }
                finally { if (f != pcm) f.delete() }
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

    /** Décode le vocal (ogg/opus, m4a…) en PCM 16 bits mono. Renvoie (fichier, fréquence, canaux). */
    private fun decoder(source: File): Triple<File, Int, Int> {
        val ex = MediaExtractor(); ex.setDataSource(source.absolutePath)
        val piste = (0 until ex.trackCount).firstOrNull { ex.getTrackFormat(it).getString(MediaFormat.KEY_MIME)?.startsWith("audio/") == true }
            ?: throw IllegalStateException("pas de piste audio")
        ex.selectTrack(piste)
        val format = ex.getTrackFormat(piste)
        val codec = MediaCodec.createDecoderByType(format.getString(MediaFormat.KEY_MIME)!!)
        codec.configure(format, null, null, 0); codec.start()
        val sortie = File(Moteur.app.cacheDir, "transcription.pcm")
        var frequence = format.getInteger(MediaFormat.KEY_SAMPLE_RATE)
        var canaux = format.getInteger(MediaFormat.KEY_CHANNEL_COUNT)
        FileOutputStream(sortie).use { out ->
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
                    codec.outputFormat.let { f -> frequence = f.getInteger(MediaFormat.KEY_SAMPLE_RATE); canaux = f.getInteger(MediaFormat.KEY_CHANNEL_COUNT) }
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
        return Triple(sortie, frequence, canaux)
    }

    private suspend fun reconnaitre(pcm: File, frequence: Int, canaux: Int): String = withContext(Dispatchers.Main) {
        val app = Moteur.app
        val surAppareil = Build.VERSION.SDK_INT >= 33 && SpeechRecognizer.isOnDeviceRecognitionAvailable(app)
        val r = if (surAppareil) SpeechRecognizer.createOnDeviceSpeechRecognizer(app) else SpeechRecognizer.createSpeechRecognizer(app)
        val fini = CompletableDeferred<String>()
        val morceaux = ArrayList<String>()
        val pfd = ParcelFileDescriptor.open(pcm, ParcelFileDescriptor.MODE_READ_ONLY)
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
            .putExtra(RecognizerIntent.EXTRA_AUDIO_SOURCE_CHANNEL_COUNT, canaux)
            .putExtra(RecognizerIntent.EXTRA_AUDIO_SOURCE_ENCODING, AudioFormat.ENCODING_PCM_16BIT)
            .putExtra(RecognizerIntent.EXTRA_AUDIO_SOURCE_SAMPLING_RATE, frequence)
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
            runCatching { r.destroy() }; runCatching { pfd.close() }
        }
    }
}

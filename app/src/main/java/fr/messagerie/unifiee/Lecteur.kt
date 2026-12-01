package fr.messagerie.unifiee

import android.content.Context
import android.media.AudioAttributes
import android.media.AudioDeviceInfo
import android.media.AudioManager
import android.media.MediaPlayer
import android.os.Build
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.isActive
import kotlinx.coroutines.launch

/** Lecteur des messages vocaux : un seul vocal joue à la fois. */
object Lecteur {
    data class Etat(
        val cle: String? = null,       // message en cours
        val chargement: Boolean = false,
        val enLecture: Boolean = false,
        val position: Int = 0,         // ms
        val duree: Int = 0,            // ms
        val erreur: String? = null,
        val vitesse: Float = 1f,       // 1×, 1,5×, 2×
    )

    private val _etat = MutableStateFlow(Etat())
    val etat: StateFlow<Etat> = _etat.asStateFlow()
    private val portee = CoroutineScope(SupervisorJob() + Dispatchers.Main)
    private var lecteur: MediaPlayer? = null
    private var suivi: Job? = null
    /** Vitesse choisie : gardée d'un vocal à l'autre (comme WhatsApp). */
    private var vitesse = 1f

    /** 1× → 1,5× → 2× → 1×. */
    fun changerVitesse() {
        vitesse = when (vitesse) { 1f -> 1.5f; 1.5f -> 2f; else -> 1f }
        lecteur?.let { p -> runCatching { val jouait = p.isPlaying; p.playbackParams = p.playbackParams.setSpeed(vitesse); if (!jouait) p.pause() } }
        _etat.value = _etat.value.copy(vitesse = vitesse)
    }

    /** Lecture / pause du vocal `m` (téléchargé au premier appui). */
    fun basculer(m: Message) {
        val e = _etat.value
        val mp = lecteur
        if (e.cle == m.cle && mp != null) {
            if (mp.isPlaying) { mp.pause(); SortieAudio.sortir(); _etat.value = e.copy(enLecture = false) }
            else { SortieAudio.entrer(); mp.start(); runCatching { mp.playbackParams = mp.playbackParams.setSpeed(vitesse) }; _etat.value = e.copy(enLecture = true); suivre() }
            return
        }
        arreter()
        _etat.value = Etat(cle = m.cle, chargement = true, vitesse = vitesse)
        portee.launch {
            try {
                val f = Moteur.fichierMedia(m)
                if (_etat.value.cle != m.cle) return@launch
                fichier = f
                val p = creer(f)
                lecteur = p
                SortieAudio.entrer()
                p.start()
                if (vitesse != 1f) runCatching { p.playbackParams = p.playbackParams.setSpeed(vitesse) }
                _etat.value = Etat(cle = m.cle, enLecture = true, duree = p.duration, vitesse = vitesse)
                suivre()
            } catch (ex: Exception) {
                _etat.value = Etat(cle = m.cle, erreur = "Lecture impossible : ${ex.message ?: ex.javaClass.simpleName}")
            }
        }
    }

    /** Fichier du vocal en cours (pour changer de sortie sans recommencer). */
    private var fichier: java.io.File? = null

    private fun creer(f: java.io.File) = MediaPlayer().apply {
        setAudioAttributes(SortieAudio.attributs(AudioAttributes.CONTENT_TYPE_SPEECH))
        setDataSource(f.absolutePath)
        prepare()
        SortieAudio.appliquer(this)
        setOnCompletionListener { SortieAudio.sortir(); _etat.value = _etat.value.copy(enLecture = false, position = 0); suivi?.cancel() }
    }

    /** Haut-parleur ↔ écouteur (ou casque) : le vocal en cours reprend au même endroit sur la nouvelle sortie. */
    fun changerSortie() {
        SortieAudio.basculer()
        val ancien = lecteur ?: return
        val f = fichier ?: return
        val jouait = runCatching { ancien.isPlaying }.getOrDefault(false)
        val pos = runCatching { ancien.currentPosition }.getOrDefault(0)
        suivi?.cancel()
        runCatching { ancien.stop() }; ancien.release()
        lecteur = null
        try {
            val p = creer(f)
            p.seekTo(pos)
            lecteur = p
            if (jouait) {
                SortieAudio.entrer()
                p.start()
                if (vitesse != 1f) runCatching { p.playbackParams = p.playbackParams.setSpeed(vitesse) }
                suivre()
            } else SortieAudio.sortir()
        } catch (ex: Exception) {
            SortieAudio.sortir()
            _etat.value = _etat.value.copy(enLecture = false, erreur = "Lecture impossible : ${ex.message ?: ex.javaClass.simpleName}")
        }
    }

    /** Avance à une fraction (0..1) du vocal en cours. */
    fun aller(fraction: Float) {
        val p = lecteur ?: return
        val pos = (p.duration * fraction).toInt()
        p.seekTo(pos)
        _etat.value = _etat.value.copy(position = pos)
    }

    private fun suivre() {
        suivi?.cancel()
        suivi = portee.launch {
            while (isActive) {
                val p = lecteur ?: break
                try { if (p.isPlaying) _etat.value = _etat.value.copy(position = p.currentPosition) } catch (_: Exception) { break }
                delay(200)
            }
        }
    }

    fun arreter() {
        suivi?.cancel()
        lecteur?.let { try { it.stop() } catch (_: Exception) {}; it.release() }
        lecteur = null
        fichier = null
        SortieAudio.sortir()
        _etat.value = Etat(vitesse = vitesse)
    }
}

/**
 * Sortie du son des vocaux et des vidéos : haut-parleur, écouteur (à l'oreille, comme un appel) ou casque.
 * Le choix est gardé d'un média à l'autre. AUTO = choix d'Android (casque s'il est branché, sinon haut-parleur).
 */
object SortieAudio {
    enum class Mode { AUTO, HAUT_PARLEUR, ECOUTEUR }
    /** Ce que l'utilisateur entend vraiment (pour l'icône du bouton). */
    enum class Effective(val libelle: String) { HAUT_PARLEUR("Haut-parleur"), ECOUTEUR("Écouteur"), CASQUE("Casque") }

    private val _mode = MutableStateFlow(Mode.AUTO)
    val mode: StateFlow<Mode> = _mode.asStateFlow()
    private val audio get() = Moteur.app.getSystemService(Context.AUDIO_SERVICE) as AudioManager
    private var modeAvant: Int? = null

    private val typesCasque = setOf(AudioDeviceInfo.TYPE_WIRED_HEADPHONES, AudioDeviceInfo.TYPE_WIRED_HEADSET,
        AudioDeviceInfo.TYPE_BLUETOOTH_A2DP, AudioDeviceInfo.TYPE_BLUETOOTH_SCO, AudioDeviceInfo.TYPE_USB_HEADSET) +
        (if (Build.VERSION.SDK_INT >= 31) setOf(AudioDeviceInfo.TYPE_BLE_HEADSET, AudioDeviceInfo.TYPE_BLE_SPEAKER) else emptySet())

    private fun sorties() = runCatching { audio.getDevices(AudioManager.GET_DEVICES_OUTPUTS).toList() }.getOrDefault(emptyList())
    fun casqueBranche() = sorties().any { it.type in typesCasque }
    private fun appareil(type: Int) = sorties().firstOrNull { it.type == type }

    fun effective(m: Mode = _mode.value) = when (m) {
        Mode.HAUT_PARLEUR -> Effective.HAUT_PARLEUR
        Mode.ECOUTEUR -> Effective.ECOUTEUR
        Mode.AUTO -> if (casqueBranche()) Effective.CASQUE else Effective.HAUT_PARLEUR
    }

    /** Un appui : on passe à l'autre sortie (haut-parleur ↔ écouteur ; avec un casque : casque ↔ haut-parleur). */
    fun basculer() {
        val casque = casqueBranche()
        _mode.value = when (effective()) {
            Effective.HAUT_PARLEUR -> if (casque) Mode.AUTO else Mode.ECOUTEUR
            Effective.ECOUTEUR, Effective.CASQUE -> Mode.HAUT_PARLEUR
        }
    }

    /** Attributs du lecteur : « appel » pour l'écouteur (seul moyen d'y envoyer le son), « média » sinon. */
    fun attributs(contenu: Int): AudioAttributes = AudioAttributes.Builder()
        .setUsage(if (_mode.value == Mode.ECOUTEUR) AudioAttributes.USAGE_VOICE_COMMUNICATION else AudioAttributes.USAGE_MEDIA)
        .setContentType(contenu).build()

    /** Force la sortie choisie sur ce lecteur (Android 9 et plus). */
    fun appliquer(p: MediaPlayer) {
        if (Build.VERSION.SDK_INT < 28) return
        val d = when (_mode.value) {
            Mode.HAUT_PARLEUR -> appareil(AudioDeviceInfo.TYPE_BUILTIN_SPEAKER)
            Mode.ECOUTEUR -> appareil(AudioDeviceInfo.TYPE_BUILTIN_EARPIECE)
            Mode.AUTO -> null
        }
        runCatching { p.setPreferredDevice(d) }
    }

    /** Début de lecture : pour l'écouteur, Android doit passer en mode « communication » (comme WhatsApp). */
    @Suppress("DEPRECATION")
    fun entrer() {
        if (_mode.value != Mode.ECOUTEUR) { sortir(); return }
        val a = audio
        runCatching {
            if (modeAvant == null) modeAvant = a.mode
            a.mode = AudioManager.MODE_IN_COMMUNICATION
            if (Build.VERSION.SDK_INT >= 31) appareil(AudioDeviceInfo.TYPE_BUILTIN_EARPIECE)?.let { a.setCommunicationDevice(it) }
            else a.isSpeakerphoneOn = false
        }
    }

    /** Fin ou pause : on rend le son à Android tel qu'il était. */
    fun sortir() {
        val avant = modeAvant ?: return
        modeAvant = null
        val a = audio
        runCatching {
            if (Build.VERSION.SDK_INT >= 31) a.clearCommunicationDevice()
            a.mode = avant
        }
    }
}

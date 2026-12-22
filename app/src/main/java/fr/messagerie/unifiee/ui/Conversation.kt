package fr.messagerie.unifiee.ui

import android.content.ClipData
import android.content.ClipboardManager
import android.content.Context
import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.background
import androidx.compose.ui.text.withLink
import androidx.compose.ui.focus.focusRequester
import androidx.compose.foundation.border
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.verticalScroll
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.layout.heightIn
import androidx.compose.material.icons.outlined.TextFields
import androidx.compose.material.icons.outlined.TextFormat
import androidx.compose.material.icons.outlined.FormatBold
import androidx.compose.material.icons.outlined.FormatItalic
import androidx.compose.material.icons.outlined.FormatUnderlined
import androidx.compose.material.icons.outlined.FormatStrikethrough
import androidx.compose.material.icons.outlined.Code
import androidx.compose.material.icons.outlined.DataObject
import androidx.compose.material.icons.outlined.FormatQuote
import androidx.compose.material.icons.automirrored.outlined.FormatListBulleted
import androidx.compose.material.icons.outlined.FormatListNumbered
import androidx.compose.material.icons.outlined.Link
import androidx.compose.material.icons.outlined.VisibilityOff
import androidx.compose.material.icons.outlined.Edit
import androidx.compose.material.icons.outlined.Schedule
import androidx.compose.material.icons.outlined.IosShare
import androidx.compose.material.icons.outlined.Translate
import androidx.compose.material.icons.outlined.Star
import androidx.compose.material.icons.outlined.StarOutline
import androidx.compose.material.icons.outlined.PushPin
import androidx.compose.material.icons.outlined.Timer
import androidx.compose.material.icons.outlined.Check
import androidx.compose.material.icons.outlined.SelectAll
import androidx.compose.material.icons.outlined.Deselect
import androidx.compose.foundation.clickable
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.content.contentReceiver
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.CheckCircle
import androidx.compose.material.icons.outlined.CheckCircle
import androidx.compose.foundation.layout.offset
import androidx.compose.ui.draw.shadow
import androidx.compose.foundation.gestures.detectHorizontalDragGestures
import androidx.compose.material.icons.automirrored.outlined.ArrowBack
import androidx.compose.material.icons.automirrored.outlined.ExitToApp
import androidx.compose.material.icons.automirrored.outlined.Send
import androidx.compose.material.icons.outlined.AutoAwesome
import androidx.compose.material.icons.outlined.Bolt
import androidx.compose.material.icons.outlined.EmojiEmotions
import androidx.compose.material.icons.outlined.Add
import androidx.compose.material.icons.outlined.Close
import androidx.compose.material.icons.outlined.Person
import androidx.compose.material.icons.outlined.Movie
import androidx.compose.material.icons.outlined.Description
import androidx.compose.material.icons.outlined.AttachFile
import androidx.compose.material.icons.outlined.PhotoCamera
import androidx.compose.material.icons.outlined.AddCircleOutline
import androidx.compose.material.icons.outlined.Image
import androidx.compose.material.icons.outlined.MoreVert
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.LinearProgressIndicator
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material.icons.automirrored.outlined.Reply
import androidx.compose.material.icons.outlined.ContentCopy
import androidx.compose.material.icons.outlined.MoreHoriz
import androidx.compose.material.icons.outlined.Pause
import androidx.compose.material.icons.outlined.PlayArrow
import androidx.compose.material.icons.outlined.KeyboardArrowDown
import androidx.compose.material.icons.outlined.KeyboardArrowUp
import androidx.compose.material.icons.outlined.Search
import androidx.compose.material.icons.outlined.Delete
import androidx.compose.material.icons.outlined.Stop
import androidx.compose.material.icons.outlined.Mic
import androidx.compose.material.icons.outlined.Call
import androidx.compose.material.icons.outlined.DeleteOutline
import androidx.compose.material.icons.outlined.Checklist
import androidx.compose.material.icons.outlined.Info
import androidx.compose.material.icons.outlined.Tune
import androidx.compose.material.icons.outlined.OpenInFull
import androidx.compose.material.icons.outlined.CloseFullscreen
import androidx.compose.material.icons.automirrored.outlined.Forward
import androidx.compose.material3.AlertDialog
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.runtime.collectAsState
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.foundation.gestures.detectTapGestures
import fr.messagerie.unifiee.Lecteur
import fr.messagerie.unifiee.MaReaction
import fr.messagerie.unifiee.Reaction
import fr.messagerie.unifiee.Teintes
import fr.messagerie.unifiee.cleEmoji
import fr.messagerie.unifiee.sansTeinte
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Scaffold
import androidx.compose.material3.SnackbarHost
import androidx.compose.material3.SnackbarHostState
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.TopAppBar
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.produceState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.draw.clip
import androidx.compose.ui.text.font.FontStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import fr.messagerie.unifiee.Conversation
import fr.messagerie.unifiee.Etat
import fr.messagerie.unifiee.Message
import fr.messagerie.unifiee.Moteur
import fr.messagerie.unifiee.Ollama
import fr.messagerie.unifiee.Source
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

private sealed class Ligne(val cle: String) {
    class Jour(val date: Long) : Ligne("jour-$date")
    data object NonLus : Ligne("nonlus")
    /** auteur = premier du bloc (même expéditeur, à moins de 5 min) ; dernier = fin du bloc. */
    class Msg(val m: Message, val auteur: Boolean, val dernier: Boolean = true) : Ligne(m.cle)
}

@OptIn(ExperimentalMaterial3Api::class, ExperimentalFoundationApi::class)
@Composable
fun EcranConversation(e: Etat, c: Conversation, vm: ConversationVM, retour: () -> Unit,
    rechercheInitiale: String? = null, messageCible: String? = null, ouvrir: (String) -> Unit = {}) {
    val portee = rememberCoroutineScope()
    val snack = remember { SnackbarHostState() }
    val historique by vm.historique.collectAsState()
    val total by vm.total.collectAsState()
    val chargement by vm.chargement.collectAsState()
    val reactions by vm.reactions.collectAsState()
    val mesReactions by vm.mesReactions.collectAsState()
    // Brouillon gardé sur le téléphone : on le retrouve en revenant dans la conversation
    var brouillon by rememberSaveable(c.cle) { mutableStateOf(Moteur.brouillon(c.cle)) }
    // Message en cours de modification (le vôtre) : le champ contient son texte, « Enregistrer » le remplace
    var enModification by remember(c.cle) { mutableStateOf<Message?>(null) }
    LaunchedEffect(brouillon, enModification) {
        if (enModification != null) return@LaunchedEffect
        kotlinx.coroutines.delay(600)
        Moteur.garderBrouillon(c.cle, brouillon)
    }
    val vote by vm.votes.collectAsState()
    val favoris by vm.favoris.collectAsState()
    var listeFavoris by remember { mutableStateOf(false) }
    // Messages épinglés et messages éphémères (lus sur le serveur, rien n'est envoyé)
    val infosSalon by androidx.compose.runtime.produceState<Moteur.InfosSalon?>(null, c.cle) { value = Moteur.infosSalon(c) }
    // Versions précédentes du texte avant chaque modification par l'IA (pour revenir en arrière)
    var versionsIA by remember(c.cle) { mutableStateOf(listOf<String>()) }
    var saisieAgrandie by rememberSaveable(c.cle) { mutableStateOf(false) }
    // Barre de mise en forme (gras, italique…) au-dessus de la saisie, selon ce que la messagerie accepte
    var barreForme by rememberSaveable(c.cle) { mutableStateOf(false) }
    val actionsForme = remember(c.source) { fr.messagerie.unifiee.MiseEnForme.actions(c.source) }
    // Icônes de la saisie passées sous le texte (texte de plus d'une ligne) ; elles reviennent quand le champ est vidé
    var iconesDessous by rememberSaveable(c.cle) { mutableStateOf(false) }
    // Champ de saisie avec position du curseur (pour les mentions @)
    var champ by remember(c.cle) { mutableStateOf(androidx.compose.ui.text.input.TextFieldValue("")) }
    // Correcteur d'orthographe du téléphone (sur l'appareil, rien n'est envoyé)
    val correcteur = remember { fr.messagerie.unifiee.Correcteur(Moteur.app) }
    androidx.compose.runtime.DisposableEffect(Unit) { onDispose { correcteur.fermer() } }
    var fautes by remember(c.cle) { mutableStateOf<Pair<String, List<fr.messagerie.unifiee.Faute>>>("" to emptyList()) }
    LaunchedEffect(brouillon) {
        if (brouillon.isBlank()) { fautes = "" to emptyList(); return@LaunchedEffect }
        kotlinx.coroutines.delay(500)
        val t = brouillon
        fautes = t to correcteur.verifier(t)
    }
    // Mentions insérées : nom affiché → identifiant du membre
    var mentions by remember(c.cle) { mutableStateOf(mapOf<String, String>()) }
    val membresMention by androidx.compose.runtime.produceState<List<Moteur.Membre>>(emptyList(), c.cle) {
        if (c.estGroupe) value = Moteur.membresGroupe(c).orEmpty().filter { !it.moi && it.id.isNotEmpty() }
    }
    // Image collée depuis le presse-papiers (copie d'écran…) : envoyée seulement sur « Envoyer »
    var imageCollee by remember(c.cle) { mutableStateOf<Pair<ByteArray, String>?>(null) }
    // Image venue du clavier en .webp : envoyée comme autocollant (sans bulle chez le contact)
    var commeAutocollant by remember(c.cle) { mutableStateOf(false) }
    // Messages programmés de cette conversation (envoyés par l'appli à l'heure choisie)
    var choixHeure by remember { mutableStateOf(false) }
    val versionProg by Moteur.versionProgrammes.collectAsState()
    val programmes by androidx.compose.runtime.produceState(emptyList<fr.messagerie.unifiee.Archive.Programme>(), c.cle, versionProg) {
        value = kotlinx.coroutines.withContext(kotlinx.coroutines.Dispatchers.IO) { Moteur.archive.programmes(c.cle) }
    }
    var pieceJointe by remember(c.cle) { mutableStateOf<PieceJointe?>(null) }
    var menuJoindre by remember { mutableStateOf(false) }
    var imageDispo by remember { mutableStateOf(false) }
    var reponseA by remember(c.cle) { mutableStateOf<Message?>(null) }
    var envoi by remember { mutableStateOf(false) }
    var iaEnCours by remember { mutableStateOf(false) }
    var menu by remember { mutableStateOf(false) }
    var menuIA by remember { mutableStateOf(false) }
    var reponsesRapides by remember { mutableStateOf(false) }
    // Choix d'émoticônes de la saisie (insérées à la position du curseur)
    var choixEmojis by remember { mutableStateOf(false) }
    var menuAppel by remember { mutableStateOf(false) }
    var menuPlus by remember { mutableStateOf(false) }
    // « En train d'écrire » : reçu seulement, l'appli n'envoie jamais le sien
    var ecrivent by remember(c.cle) { mutableStateOf(listOf<String>()) }
    LaunchedEffect(c.cle) { Moteur.suivreSaisie(c) { ecrivent = it } }
    var infos by remember { mutableStateOf(false) }
    var aQuitter by remember { mutableStateOf(false) }
    val nature by produceState(Moteur.natureConnue(c), c.cle) { value = Moteur.nature(c) }
    // Sélection de plusieurs messages (copier, transférer)
    var selection by remember(c.cle) { mutableStateOf(setOf<String>()) }
    var modeSelection by remember(c.cle) { mutableStateOf(false) }
    var transfert by remember { mutableStateOf(false) }
    var destination by remember { mutableStateOf<Conversation?>(null) }
    var transfertEnCours by remember { mutableStateOf(false) }
    var aSupprimer by remember { mutableStateOf<Set<String>?>(null) }
    fun quitterSelection() { modeSelection = false; selection = emptySet() }
    fun basculerSelection(m: Message) {
        modeSelection = true
        selection = if (m.cle in selection) selection - m.cle else selection + m.cle
        if (selection.isEmpty()) modeSelection = false
    }
    androidx.activity.compose.BackHandler(enabled = modeSelection) { quitterSelection() }
    // Recherche dans la discussion
    var rechercheOuverte by remember(c.cle) { mutableStateOf(rechercheInitiale != null) }
    var requete by remember(c.cle) { mutableStateOf(rechercheInitiale.orEmpty()) }
    // Ouvert depuis la recherche globale : mots déjà cherchés, puis le message choisi
    var cibleRecherche by remember(c.cle) { mutableStateOf(messageCible) }
    LaunchedEffect(c.cle) { if (rechercheInitiale != null) vm.chercher(rechercheInitiale) }
    val trouves by vm.trouves.collectAsState()
    var rang by remember(c.cle) { mutableStateOf(0) }
    var courant by remember(c.cle) { mutableStateOf<String?>(null) }
    val liste = androidx.compose.foundation.lazy.rememberLazyListState()
    val ctxVocal = LocalContext.current
    val enregistreur = remember(c.cle) { fr.messagerie.unifiee.Enregistreur(ctxVocal.applicationContext) }
    var vocal by remember(c.cle) { mutableStateOf(0) }   // 0 rien, 1 enregistrement, 2 aperçu, 3 mise en texte
    var avancementDictee by remember(c.cle) { mutableStateOf("") }
    var tacheDictee by remember(c.cle) { mutableStateOf<kotlinx.coroutines.Job?>(null) }
    var ecouteVocal by remember(c.cle) { mutableStateOf(false) }
    var tempsVocal by remember(c.cle) { mutableStateOf(0L) }
    androidx.compose.runtime.DisposableEffect(c.cle) { onDispose { enregistreur.annuler() } }
    // Le presse-papiers contient-il une image ? (on lit seulement sa description ; l'image n'est lue que sur appui)
    val pressePapiers = remember { ctxVocal.getSystemService(ClipboardManager::class.java) }
    fun verifierPressePapiers() {
        // Image, ou tout autre fichier copié (PDF, document…) : pas du simple texte
        imageDispo = runCatching {
            val d = pressePapiers.primaryClipDescription ?: return@runCatching false
            (0 until d.mimeTypeCount).any { i -> val m = d.getMimeType(i); !m.startsWith("text/") }
        }.getOrDefault(false)
    }
    androidx.compose.runtime.DisposableEffect(Unit) {
        val l = ClipboardManager.OnPrimaryClipChangedListener { verifierPressePapiers() }
        pressePapiers.addPrimaryClipChangedListener(l)
        onDispose { pressePapiers.removePrimaryClipChangedListener(l) }
    }
    val fenetreActive = androidx.compose.ui.platform.LocalWindowInfo.current.isWindowFocused
    LaunchedEffect(fenetreActive) { if (fenetreActive) verifierPressePapiers() }
    LaunchedEffect(vocal) { while (vocal == 1) { tempsVocal = enregistreur.ecoule(); kotlinx.coroutines.delay(200) } }
    val demandeMicro = androidx.activity.compose.rememberLauncherForActivityResult(
        androidx.activity.result.contract.ActivityResultContracts.RequestPermission()) { ok ->
        if (ok) runCatching { enregistreur.demarrer(); vocal = 1 }
    }
    // Date de lecture à l'ouverture : place le repère « Nouveaux messages ».
    val luAvant = remember(c.cle) { if (e.estNonLue(c)) e.luJusqua(c) else null }

    LaunchedEffect(c.cle) { Moteur.marquerLue(c) }
    // Element : accusés de lecture des contacts, relus à chaque actualisation
    LaunchedEffect(c.cle, e.derniereActualisation) { Moteur.actualiserAccusesElement(c) }
    androidx.compose.runtime.DisposableEffect(c.cle) {
        Moteur.convOuverte = c.cle
        // Une notification affichée en bulle reste : la retirer fermerait la bulle
        fr.messagerie.unifiee.Bulles.retirerNotification(Moteur.app, c.cle.hashCode())
        onDispose { if (Moteur.convOuverte == c.cle) Moteur.convOuverte = null }
    }   // lu dans l'appli seulement : aucun accusé envoyé
    LaunchedEffect(c.derniere) {
        vm.actualiser(c.messages)
        if (!e.estForcee(c)) Moteur.marquerLue(c)
    }

    // Contact connu = conversation où vous avez déjà écrit : aperçu automatique des liens seulement là
    val contactConnu = remember(historique, c.messages) { historique.any { it.deMoi } || c.messages.any { it.deMoi } }
    // Fils de discussion (sujets Telegram, fils Element) : repliés sous leur premier message, ouverts à part
    var filOuvert by remember(c.cle) { mutableStateOf<String?>(null) }
    androidx.activity.compose.BackHandler(enabled = filOuvert != null && !modeSelection) { filOuvert = null }
    val reponsesFils = remember(historique) { historique.mapNotNull { it.fil }.groupingBy { it }.eachCount() }
    val lignes = remember(historique, luAvant, filOuvert) {
        val l = ArrayList<Ligne>()
        var nonLusPlace = false
        val visibles = historique.filter { m -> if (filOuvert == null) m.fil == null || historique.none { it.cle == m.fil } else m.cle == filOuvert || m.fil == filOuvert }
        visibles.forEachIndexed { i, m ->
            val prec = visibles.getOrNull(i - 1)
            if (prec == null || jourComplet(prec.date) != jourComplet(m.date)) l.add(Ligne.Jour(m.date))
            val nouveauJour = prec == null || jourComplet(prec.date) != jourComplet(m.date)
            var marque = false
            if (!nonLusPlace && luAvant != null && !m.deMoi && m.date > luAvant) { l.add(Ligne.NonLus); nonLusPlace = true; marque = true }
            val suite = prec != null && !nouveauJour && !marque && prec.deMoi == m.deMoi && prec.auteur == m.auteur && m.date - prec.date < 300_000
            l.add(Ligne.Msg(m, !suite))
        }
        // Fin de bloc : la ligne suivante n'est pas un message, ou commence un autre bloc
        for (i in l.indices) {
            val x = l[i] as? Ligne.Msg ?: continue
            val n = l.getOrNull(i + 1)
            if (n is Ligne.Msg && !n.auteur) l[i] = Ligne.Msg(x.m, x.auteur, dernier = false)
        }
        l
    }

    fun afficher(t: String) { portee.launch { snack.showSnackbar(t) } }
    // « Texte » : la voix enregistrée devient du texte, placé dans la zone d'écriture pour relecture.
    // Rien n'est envoyé ; en cas d'échec, l'enregistrement reste (écouter, envoyer en vocal ou réessayer).
    fun mettreEnTexte() {
        val f = enregistreur.fichier ?: return
        enregistreur.arreterEcoute(); ecouteVocal = false
        vocal = 3; avancementDictee = ""
        tacheDictee = portee.launch {
            try {
                val t = fr.messagerie.unifiee.Transcripteur.transcrireFichier(f) { a -> avancementDictee = a }
                val avant = brouillon.trimEnd()
                val nouveau = if (avant.isEmpty()) t else "$avant $t"
                brouillon = nouveau
                champ = androidx.compose.ui.text.input.TextFieldValue(nouveau, androidx.compose.ui.text.TextRange(nouveau.length))
                enregistreur.annuler(); vocal = 0
            } catch (e: kotlinx.coroutines.CancellationException) {
                if (vocal == 3) vocal = 2
                throw e
            } catch (e: Exception) {
                vocal = 2
                afficher("Mise en texte impossible : " + (e.message ?: "erreur"))
            } finally { tacheDictee = null }
        }
    }
    val lignesActuelles by androidx.compose.runtime.rememberUpdatedState(lignes)
    /** Fait défiler jusqu'à un message (cité, épinglé, favori), même ancien. */
    fun allerAuMessage(cle: String) {
        portee.launch {
            val m = historique.firstOrNull { it.cle == cle }
                ?: kotlinx.coroutines.withContext(kotlinx.coroutines.Dispatchers.IO) { Moteur.archive.messageParCle(cle) }
                ?: run { afficher("Message introuvable (pas encore récupéré)"); return@launch }
            courant = m.cle
            vm.allerA(m) { portee.launch {
                kotlinx.coroutines.delay(120)
                val idx = lignesActuelles.asReversed().indexOfFirst { it is Ligne.Msg && it.m.cle == m.cle }
                if (idx >= 0) liste.animateScrollToItem(idx + 1)
                kotlinx.coroutines.delay(2500)
                if (courant == m.cle && !rechercheOuverte) courant = null
            } }
        }
    }

    // Ouverte depuis une notification : on va au message notifié (conversation déjà affichée comprise)
    val messageNotifie by fr.messagerie.unifiee.Raccourcis.messageDemande.collectAsState()
    LaunchedEffect(messageNotifie, c.cle) {
        val cleMessage = messageNotifie?.takeIf { it.first == c.cle }?.second ?: return@LaunchedEffect
        // Historique pas encore lu : on l'attend, sinon l'affichage reviendrait en bas
        kotlinx.coroutines.withTimeoutOrNull(3000) { androidx.compose.runtime.snapshotFlow { historique.any { it.cle == cleMessage } }.first { it } }
        filOuvert = historique.firstOrNull { it.cle == cleMessage }?.fil?.takeIf { f -> historique.any { it.cle == f } }
        allerAuMessage(cleMessage)
        fr.messagerie.unifiee.Raccourcis.messageDemande.value = null
    }

    // Pièces jointes : photo / vidéo, fichier, contact. Rien ne part avant l'appui sur « Envoyer » de l'aperçu.
    /** Photo prise : lue depuis le cache, montrée dans l'aperçu (rien ne part avant « Envoyer »). */
    fun chargerPhoto(uri: android.net.Uri) {
        runCatching {
            val octets = ctxVocal.contentResolver.openInputStream(uri)?.use { it.readBytes() } ?: error("photo illisible")
            if (octets.isEmpty()) error("photo vide")
            imageCollee = octets to "image/jpeg"
        }.onFailure { afficher("Impossible de joindre la photo : ${it.message}") }
    }
    fun chargerFichier(uri: android.net.Uri) {
        runCatching {
            val cr = ctxVocal.contentResolver
            val mime = cr.getType(uri) ?: "application/octet-stream"
            var nom = "fichier"; var taille = -1L
            cr.query(uri, arrayOf(android.provider.OpenableColumns.DISPLAY_NAME, android.provider.OpenableColumns.SIZE), null, null, null)?.use {
                if (it.moveToFirst()) { nom = it.getString(0) ?: nom; if (!it.isNull(1)) taille = it.getLong(1) }
            }
            if (taille > 50_000_000) error("fichier trop lourd (50 Mo au plus)")
            val octets = cr.openInputStream(uri)?.use { it.readBytes() } ?: error("fichier illisible")
            if (octets.size > 50_000_000) error("fichier trop lourd (50 Mo au plus)")
            if (mime.startsWith("image/") && mime != "image/svg+xml") imageCollee = octets to mime
            else pieceJointe = PieceJointe(octets, mime, nom)
        }.onFailure { afficher("Impossible de joindre le fichier : ${it.message}") }
    }
    // Partage reçu d'une autre appli pour cette conversation : texte dans le champ, fichier dans l'aperçu.
    // Rien ne part avant l'appui sur « Envoyer ».
    val partage by fr.messagerie.unifiee.Raccourcis.partageEnAttente.collectAsState()
    LaunchedEffect(partage, c.cle) {
        val p = partage?.takeIf { it.cle == c.cle } ?: return@LaunchedEffect
        fr.messagerie.unifiee.Raccourcis.partageEnAttente.value = null
        if (c.source == Source.TEAMS || c.estStatuts) { afficher("Cette conversation ne peut pas recevoir de partage"); return@LaunchedEffect }
        p.texte?.let { t -> if (!brouillon.contains(t)) brouillon = if (brouillon.isBlank()) t else brouillon.trimEnd() + "\n" + t }
        p.fichier?.let { chargerFichier(it) }
    }
    fun collerImage() {
        runCatching {
            val clip = pressePapiers.primaryClip ?: error("presse-papiers vide")
            val uri = (0 until clip.itemCount).firstNotNullOfOrNull { clip.getItemAt(it).uri } ?: error("aucune image")
            val type = ctxVocal.contentResolver.getType(uri)
            // Autre chose qu'une image : même aperçu que « Joindre un fichier »
            if (type != null && !type.startsWith("image/")) { chargerFichier(uri); return@runCatching }
            val mime = type ?: "image/png"
            val octets = ctxVocal.contentResolver.openInputStream(uri)?.use { it.readBytes() } ?: error("image illisible")
            if (octets.size > 20_000_000) error("image trop lourde")
            imageCollee = octets to mime
        }.onFailure { portee.launch { snack.showSnackbar("Impossible de coller l'image : ${it.message}") } }
    }
    fun chargerContact(uri: android.net.Uri) {
        runCatching {
            val cr = ctxVocal.contentResolver
            var id = ""; var cleRecherche = ""; var nom = "Contact"
            cr.query(uri, arrayOf(android.provider.ContactsContract.Contacts._ID, android.provider.ContactsContract.Contacts.LOOKUP_KEY,
                android.provider.ContactsContract.Contacts.DISPLAY_NAME), null, null, null)?.use {
                if (it.moveToFirst()) { id = it.getString(0) ?: ""; cleRecherche = it.getString(1) ?: ""; nom = it.getString(2) ?: nom }
            }
            if (cleRecherche.isEmpty()) error("contact introuvable")
            val numeros = mutableListOf<String>()
            cr.query(android.provider.ContactsContract.CommonDataKinds.Phone.CONTENT_URI,
                arrayOf(android.provider.ContactsContract.CommonDataKinds.Phone.NUMBER),
                android.provider.ContactsContract.CommonDataKinds.Phone.CONTACT_ID + " = ?", arrayOf(id), null)?.use {
                while (it.moveToNext()) it.getString(0)?.let { n -> if (numeros.none { x -> x.filter(Char::isDigit) == n.filter(Char::isDigit) }) numeros += n }
            }
            val vcf = android.net.Uri.withAppendedPath(android.provider.ContactsContract.Contacts.CONTENT_VCARD_URI, cleRecherche)
            val octets = cr.openAssetFileDescriptor(vcf, "r")?.use { it.createInputStream().use { s -> s.readBytes() } } ?: error("fiche illisible")
            val texte = (listOf(nom) + numeros).joinToString("\n")
            pieceJointe = PieceJointe(octets, "text/vcard", nom.replace(Regex("""[\\/:*?"<>|]"""), "") + ".vcf", texte)
        }.onFailure { afficher("Impossible de joindre le contact : ${it.message}") }
    }
    // Appareil photo : la photo va dans le cache puis passe par le même aperçu que les images choisies
    var photoUri by remember { mutableStateOf<android.net.Uri?>(null) }
    val prendrePhoto = androidx.activity.compose.rememberLauncherForActivityResult(
        androidx.activity.result.contract.ActivityResultContracts.TakePicture()) { ok -> photoUri?.let { u -> if (ok) chargerPhoto(u) } }
    fun lancerAppareil() {
        runCatching {
            val dossier = java.io.File(ctxVocal.cacheDir, "medias").apply { mkdirs() }
            dossier.listFiles { f -> f.name.startsWith("photo-") }?.forEach { it.delete() }
            val f = java.io.File(dossier, "photo-${System.currentTimeMillis()}.jpg")
            val u = androidx.core.content.FileProvider.getUriForFile(ctxVocal, ctxVocal.packageName + ".fichiers", f)
            photoUri = u; prendrePhoto.launch(u)
        }.onFailure { afficher("Appareil photo indisponible : ${it.message}") }
    }
    val permissionAppareil = androidx.activity.compose.rememberLauncherForActivityResult(
        androidx.activity.result.contract.ActivityResultContracts.RequestPermission()) { ok ->
        if (ok) lancerAppareil() else afficher("Autorisez l'appareil photo pour prendre une photo")
    }
    fun prendreUnePhoto() {
        if (androidx.core.content.ContextCompat.checkSelfPermission(ctxVocal, android.Manifest.permission.CAMERA) ==
            android.content.pm.PackageManager.PERMISSION_GRANTED) lancerAppareil()
        else permissionAppareil.launch(android.Manifest.permission.CAMERA)
    }
    val choisirMedia = androidx.activity.compose.rememberLauncherForActivityResult(
        androidx.activity.result.contract.ActivityResultContracts.PickVisualMedia()) { it?.let { u -> chargerFichier(u) } }
    val choisirFichier = androidx.activity.compose.rememberLauncherForActivityResult(
        androidx.activity.result.contract.ActivityResultContracts.OpenDocument()) { it?.let { u -> chargerFichier(u) } }
    val choisirContact = androidx.activity.compose.rememberLauncherForActivityResult(
        androidx.activity.result.contract.ActivityResultContracts.PickContact()) { it?.let { u -> chargerContact(u) } }
    val permissionContacts = androidx.activity.compose.rememberLauncherForActivityResult(
        androidx.activity.result.contract.ActivityResultContracts.RequestPermission()) { ok ->
        if (ok) choisirContact.launch(null) else afficher("Autorisez l'accès aux contacts pour en joindre un")
    }
    fun joindreContact() {
        val ok = androidx.core.content.ContextCompat.checkSelfPermission(ctxVocal, android.Manifest.permission.READ_CONTACTS) ==
            android.content.pm.PackageManager.PERMISSION_GRANTED
        if (ok) choisirContact.launch(null) else permissionContacts.launch(android.Manifest.permission.READ_CONTACTS)
    }

    // Style de l'appli d'origine (Réglages > Apparence > Style des conversations)
    val st = styleConv(c.source)
    // Qui a lu : pastilles des lecteurs sous le dernier message que chacun a lu (style Element).
    // Groupes : toutes les messageries dont la passerelle transmet les accusés ; discussions à deux : style Element.
    val lecteursSalon = Moteur.lecteurs.collectAsState().value[c.cle].orEmpty()
    val lecteursParMessage = remember(historique, lecteursSalon, st.lecteurs, c.estGroupe) {
        if (!(st.lecteurs || c.estGroupe) || c.source == Source.TEAMS) emptyMap()
        else lecteursSalon.mapNotNull { l ->
            val cible = historique.lastOrNull { l.evenement.isNotEmpty() && it.cle == "${c.source.id}:${l.evenement}" }
                ?: historique.lastOrNull { it.date <= l.ts }
            cible?.let { it.cle to l }
        }.groupBy({ it.first }, { it.second }).mapValues { (_, v) -> v.sortedByDescending { it.ts } }
    }
    // LinkedIn : « Vu » sous votre dernier message lu par le contact
    val luContact = e.lusParContacts[c.cle] ?: 0L
    val cleVu = remember(historique, luContact, st.vu) {
        if (!st.vu || luContact <= 0) null else historique.lastOrNull { it.deMoi && it.date <= luContact }?.cle
    }
    // Signal : l'appui long met le message en avant et ouvre la barre d'actions du bas
    var messageActif by remember(c.cle) { mutableStateOf<Message?>(null) }
    var menuPour by remember(c.cle) { mutableStateOf<String?>(null) }
    androidx.activity.compose.BackHandler(enabled = messageActif != null) { messageActif = null }
    Scaffold(
        snackbarHost = { SnackbarHost(snack) },
        topBar = {
            if (modeSelection) TopAppBar(
                navigationIcon = { IconButton(onClick = { quitterSelection() }) { Icon(Icons.Outlined.Close, "Annuler la sélection") } },
                title = { Text(when (selection.size) { 0 -> "Touchez les messages"; 1 -> "1 message sélectionné"; else -> "${selection.size} messages sélectionnés" },
                    maxLines = 1, overflow = TextOverflow.Ellipsis) },
                actions = {
                    val tous = historique.isNotEmpty() && historique.all { it.cle in selection }
                    TextButton(onClick = { selection = if (tous) emptySet() else historique.map { it.cle }.toSet() }) {
                        Icon(if (tous) Icons.Outlined.Deselect else Icons.Outlined.SelectAll, null, Modifier.size(18.dp))
                        Spacer(Modifier.width(6.dp))
                        Text(if (tous) "Tout décocher" else "Tout")
                    }
                },
                colors = androidx.compose.material3.TopAppBarDefaults.topAppBarColors(containerColor = MaterialTheme.colorScheme.secondaryContainer),
            ) else TopAppBar(
                navigationIcon = { IconButton(onClick = retour) { Icon(Icons.AutoMirrored.Outlined.ArrowBack, "Retour") } },
                title = {
                    if (rechercheOuverte) {
                        val focus = remember { androidx.compose.ui.focus.FocusRequester() }
                        LaunchedEffect(Unit) { focus.requestFocus() }
                        androidx.compose.foundation.text.BasicTextField(
                            value = requete, onValueChange = { requete = it; vm.chercher(it) }, singleLine = true,
                            textStyle = androidx.compose.ui.text.TextStyle(fontSize = 17.sp, color = MaterialTheme.colorScheme.onSurface),
                            cursorBrush = androidx.compose.ui.graphics.SolidColor(MaterialTheme.colorScheme.primary),
                            modifier = Modifier.fillMaxWidth().focusRequester(focus),
                            decorationBox = { champ ->
                                Box { if (requete.isEmpty()) Text("Rechercher dans la discussion", color = MaterialTheme.colorScheme.onSurfaceVariant, fontSize = 17.sp); champ() }
                            },
                        )
                    } else
                    Row(Modifier.clickable { infos = true }, verticalAlignment = Alignment.CenterVertically) {
                    Avatar(c.nom, c.source, c.estGroupe, taille = 38.dp, cle = c.cle)
                    Spacer(Modifier.width(12.dp))
                    Column {
                        Text(c.nom, maxLines = 1, overflow = TextOverflow.Ellipsis)
                        if (ecrivent.isNotEmpty()) Text(
                            when {
                                !c.estGroupe -> "en train d'écrire…"
                                ecrivent.size == 1 -> "${ecrivent[0]} écrit…"
                                ecrivent.size == 2 -> "${ecrivent[0]} et ${ecrivent[1]} écrivent…"
                                else -> "${ecrivent.size} personnes écrivent…"
                            },
                            style = MaterialTheme.typography.labelMedium, color = st.enTeteTexte?.copy(alpha = 0.8f) ?: c.source.teinte(), fontStyle = FontStyle.Italic,
                            maxLines = 1, overflow = TextOverflow.Ellipsis)
                        else Text(e.libelleSource(c) + (if (c.estGroupe) " · groupe" else "") +
                            when (fr.messagerie.unifiee.Presences.etat.collectAsState().value[c.cle]) { "online" -> " · en ligne"; "unavailable" -> " · absent"; else -> "" },
                            style = MaterialTheme.typography.labelMedium, color = st.enTeteTexte?.copy(alpha = 0.75f) ?: c.source.teinte())
                    }
                    }
                },
                actions = actions@{
                    if (rechercheOuverte) {
                        fun aller(i: Int) {
                            if (trouves.isEmpty()) return
                            rang = i.coerceIn(0, trouves.size - 1)
                            val m = trouves[trouves.size - 1 - rang]   // du plus récent au plus ancien
                            courant = m.cle
                            vm.allerA(m) { portee.launch {
                                kotlinx.coroutines.delay(80)
                                val idx = lignes.asReversed().indexOfFirst { it is Ligne.Msg && it.m.cle == m.cle }
                                if (idx >= 0) liste.animateScrollToItem(idx + 1)
                            } }
                        }
                        LaunchedEffect(trouves) {
                            if (trouves.isEmpty()) { courant = null; return@LaunchedEffect }
                            val i = cibleRecherche?.let { m -> trouves.indexOfFirst { it.cle == m } } ?: -1
                            cibleRecherche = null
                            aller(if (i >= 0) trouves.size - 1 - i else 0)
                        }
                        Text(if (requete.isBlank()) "" else if (trouves.isEmpty()) "0" else "${rang + 1}/${trouves.size}",
                            fontSize = 13.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
                        IconButton(onClick = { aller(rang + 1) }, enabled = rang < trouves.size - 1) { Icon(Icons.Outlined.KeyboardArrowUp, "Plus ancien") }
                        IconButton(onClick = { aller(rang - 1) }, enabled = rang > 0) { Icon(Icons.Outlined.KeyboardArrowDown, "Plus récent") }
                        IconButton(onClick = { rechercheOuverte = false; requete = ""; vm.chercher(""); courant = null }) { Icon(Icons.Outlined.Close, "Fermer la recherche") }
                        return@actions
                    }
                    // Icônes regroupées : l'appel reste visible, le reste passe dans le menu ⋯
                    val ctxAppel = LocalContext.current
                    val appels = remember(c.cle) { moyensAppel(c) }
                    Box {
                        IconButton(onClick = { menuAppel = true }) { Icon(Icons.Outlined.Call, "Appeler") }
                        DropdownMenu(expanded = menuAppel, onDismissRequest = { menuAppel = false }) {
                            appels.forEach { (libelle, lien) ->
                                DropdownMenuItem(text = { Text(libelle) }, onClick = { menuAppel = false; lancerAppel(ctxAppel, lien) })
                            }
                            if (c.source != Source.TEAMS) {
                                HorizontalDivider()
                                // Jitsi Meet : appel vidéo gratuit sans compte ; le lien est mis dans le champ, envoyé seulement si vous appuyez sur Envoyer
                                DropdownMenuItem(
                                    text = { Column {
                                        Text("Appel vidéo Jitsi")
                                        Text("S'ouvre dans l'appli ; le lien est mis dans votre message (à envoyer)", fontSize = 12.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
                                    } },
                                    onClick = {
                                        menuAppel = false
                                        val lien = fr.messagerie.unifiee.AppelJitsi.nouveauLien(Moteur.cfg)
                                        brouillon = (if (brouillon.isBlank()) "" else brouillon.trimEnd() + " ") + "Appel vidéo : $lien"
                                        fr.messagerie.unifiee.AppelJitsi.ouvrir(ctxAppel, lien)
                                    },
                                )
                            }
                        }
                    }
                    Box {
                        IconButton(onClick = { menuPlus = true }) { Icon(Icons.Outlined.MoreVert, "Plus d'actions") }
                        DropdownMenu(expanded = menuPlus, onDismissRequest = { menuPlus = false }) {
                            DropdownMenuItem(text = { Text("Rechercher") }, leadingIcon = { Icon(Icons.Outlined.Search, null) },
                                onClick = { menuPlus = false; rechercheOuverte = true })
                            DropdownMenuItem(text = { Text(when (nature) { Moteur.Nature.CANAL -> "Infos du canal"; Moteur.Nature.GROUPE -> "Infos du groupe"; else -> if (c.estGroupe) "Infos du groupe" else "Infos du contact" }) }, leadingIcon = { Icon(Icons.Outlined.Info, null) },
                                onClick = { menuPlus = false; infos = true })
                            DropdownMenuItem(text = { Text("Sélectionner des messages") }, leadingIcon = { Icon(Icons.Outlined.Checklist, null) },
                                onClick = { menuPlus = false; modeSelection = true })
                            DropdownMenuItem(text = { Text("Messages favoris") }, leadingIcon = { Icon(Icons.Outlined.StarOutline, null) },
                                onClick = { menuPlus = false; listeFavoris = true })
                            DropdownMenuItem(text = { Text("Exporter la discussion") }, leadingIcon = { Icon(Icons.Outlined.IosShare, null) },
                                onClick = {
                                    menuPlus = false
                                    portee.launch {
                                        runCatching {
                                            val f = Moteur.exporter(c)
                                            val u = androidx.core.content.FileProvider.getUriForFile(ctxVocal, ctxVocal.packageName + ".fichiers", f)
                                            val envoi = android.content.Intent(android.content.Intent.ACTION_SEND).setType("text/plain")
                                                .putExtra(android.content.Intent.EXTRA_STREAM, u).putExtra(android.content.Intent.EXTRA_SUBJECT, f.nameWithoutExtension)
                                                .addFlags(android.content.Intent.FLAG_GRANT_READ_URI_PERMISSION)
                                            ctxVocal.startActivity(android.content.Intent.createChooser(envoi, "Exporter la discussion"))
                                        }.onFailure { afficher("Export impossible : ${it.message}") }
                                    }
                                })
                            DropdownMenuItem(text = { Text("Actions de la conversation") }, leadingIcon = { Icon(Icons.Outlined.Tune, null) },
                                onClick = { menuPlus = false; menu = true })
                            if (Moteur.peutQuitter(c, nature)) DropdownMenuItem(
                                text = { Text(Moteur.libelleQuitter(nature) + "…", color = MaterialTheme.colorScheme.error) },
                                leadingIcon = { Icon(Icons.AutoMirrored.Outlined.ExitToApp, null, tint = MaterialTheme.colorScheme.error) },
                                onClick = { menuPlus = false; aQuitter = true })
                        }
                    }
                    Spacer(Modifier.width(4.dp))
                },
                colors = androidx.compose.material3.TopAppBarDefaults.topAppBarColors(
                    containerColor = st.enTete ?: MaterialTheme.colorScheme.surfaceContainerLow,
                    titleContentColor = st.enTeteTexte ?: MaterialTheme.colorScheme.onSurface,
                    navigationIconContentColor = st.enTeteTexte ?: MaterialTheme.colorScheme.onSurface,
                    actionIconContentColor = st.enTeteTexte ?: MaterialTheme.colorScheme.onSurfaceVariant),
            )
        },
    ) { pad ->
        Column(Modifier.padding(pad).fillMaxSize().imePadding()) {
            if (!rechercheOuverte && !modeSelection) AussiSur(e, c, ouvrir)
            if (!rechercheOuverte && !modeSelection) BandeauSalon(infosSalon, historique, c) { allerAuMessage(it) }
            filOuvert?.let { f ->
                val racine = historique.firstOrNull { it.cle == f }
                Row(Modifier.fillMaxWidth().background(c.source.teinte().copy(alpha = 0.12f)).padding(start = 16.dp),
                    verticalAlignment = Alignment.CenterVertically) {
                    Column(Modifier.weight(1f)) {
                        Text(if (c.source == Source.TELEGRAM) "Sujet" else "Fil de discussion", fontSize = 12.sp, fontWeight = FontWeight.SemiBold, color = c.source.teinte())
                        Text(racine?.let { apercuMessage(it) } ?: "", fontSize = 13.sp, maxLines = 1, overflow = TextOverflow.Ellipsis)
                    }
                    TextButton(onClick = { filOuvert = null }) { Text("Fermer le fil") }
                }
            }
            // Anti-spam : alerte sur une conversation suspecte (score ≥ 30), avec le pourquoi
            e.risques[c.cle]?.takeIf { !it.manuel || it.estSpam }?.let { v -> AlerteSpam(v) { spam -> Moteur.marquerSpam(c, spam) } }
            LazyColumn(Modifier.weight(1f).fillMaxWidth().fondConversation(st), state = liste, reverseLayout = true, contentPadding = androidx.compose.foundation.layout.PaddingValues(12.dp)) {
                item(key = "resume") { CarteResume(e, c) { brouillon = it } }
                items(lignes.asReversed(), key = { it.cle }) { l ->
                    when (l) {
                        is Ligne.Jour -> if (st.puceJour != null) Box(Modifier.fillMaxWidth().padding(vertical = 8.dp), contentAlignment = Alignment.Center) {
                            Text(jourComplet(l.date), fontSize = 12.5.sp, color = st.puceJourTexte ?: MaterialTheme.colorScheme.onSurfaceVariant,
                                modifier = Modifier.background(st.puceJour, RoundedCornerShape(8.dp)).padding(horizontal = 12.dp, vertical = 5.dp))
                        } else Text(jourComplet(l.date), fontSize = 12.sp, color = MaterialTheme.colorScheme.onSurfaceVariant,
                            modifier = Modifier.fillMaxWidth().padding(vertical = 10.dp), textAlign = androidx.compose.ui.text.style.TextAlign.Center)
                        is Ligne.NonLus -> Text("— Nouveaux messages —", fontSize = 12.sp, fontWeight = FontWeight.SemiBold,
                            color = MaterialTheme.colorScheme.primary, modifier = Modifier.fillMaxWidth().padding(vertical = 8.dp), textAlign = androidx.compose.ui.text.style.TextAlign.Center)
                        is Ligne.Msg -> androidx.compose.runtime.CompositionLocalProvider(LocalContactConnu provides contactConnu) { Row(Modifier.fillMaxWidth().background(
                            when {
                                l.m.cle in selection -> c.source.teinte().copy(alpha = 0.14f)
                                l.m.cle == messageActif?.cle -> c.source.teinte().copy(alpha = 0.14f)
                                l.m.cle == courant -> MaterialTheme.colorScheme.tertiaryContainer.copy(alpha = 0.8f)
                                else -> Color.Transparent
                            }, RoundedCornerShape(14.dp))
                            .then(if (modeSelection) Modifier.clickable { basculerSelection(l.m) } else Modifier)
                            .padding(top = if (l.auteur) 10.dp else 0.dp),
                            verticalAlignment = if (st.plat) Alignment.Top else Alignment.Bottom) {
                            if (modeSelection) { Spacer(Modifier.width(4.dp)); PastilleSelection(l.m.cle in selection, c.source.teinte()); Spacer(Modifier.width(6.dp)) }
                            // Fil plat (LinkedIn) : photo de chacun, vous compris, en tête de son bloc
                            if (st.plat) {
                                Box(Modifier.size(36.dp)) { if (l.auteur) PastilleAuteur(if (l.m.deMoi) "Vous" else l.m.auteur, 36.dp) }
                                Spacer(Modifier.width(10.dp))
                            } else
                            // Groupe : pastille de l'expéditeur au bas de son bloc de messages
                            if ((c.estGroupe || c.estStatuts || st.cartes) && !l.m.deMoi) {
                                Box(Modifier.padding(bottom = 2.dp).size(30.dp)) { if (l.dernier) PastilleAuteur(l.m.auteur) }
                                Spacer(Modifier.width(6.dp))
                            }
                            Box(Modifier.weight(1f)) { Bulle(l.m, c, l.auteur, dernier = l.dernier, st = st,
                            lecteurs = lecteursParMessage[l.m.cle].orEmpty(), vu = l.m.cle == cleVu,
                            activer = { messageActif = l.m }, forcerMenu = menuPour == l.m.cle, menuOuvert = { menuPour = null },
                            reactions = reactions[l.m.cle].orEmpty(), maReaction = mesReactions[l.m.cle],
                            repondre = { reponseA = l.m },
                            copier = { copier(it, l.m.texteUtile); afficher("Texte copié") },
                            reagir = { emoji -> vm.reagir(l.m, c, emoji) { afficher(it) } },
                            afficherMessage = { afficher(it) },
                            luParContact = e.lusParContacts[c.cle] ?: 0L,
                            recuParContact = e.recusParContacts[c.cle] ?: 0L,
                            modeSelection = modeSelection, choisi = l.m.cle in selection,
                            basculer = { basculerSelection(l.m) },
                            supprimer = { aSupprimer = setOf(l.m.cle) },
                            transferer = { selection = setOf(l.m.cle); modeSelection = true; transfert = true },
                            votes = vote[l.m.cle].orEmpty(),
                            voter = { choix -> vm.voter(l.m, c, choix) { afficher(it) } },
                            favori = l.m.cle in favoris,
                            basculerFavori = { vm.basculerFavori(l.m); afficher(if (l.m.cle in favoris) "Retiré des favoris" else "Ajouté aux favoris") },
                            allerA = { allerAuMessage(it) },
                            reponsesFil = if (filOuvert == null) reponsesFils[l.m.cle] ?: 0 else 0,
                            ouvrirFil = { filOuvert = l.m.cle },
                            traduire = { afficher("Traduction…"); portee.launch { Moteur.traduire(l.m)?.let { afficher("Échec : $it") } } },
                            modifier = if (Moteur.modifiable(l.m, c)) ({ enModification = l.m; reponseA = null
                                // Message mis en forme : ses marques (*gras*…) reviennent dans la saisie
                                brouillon = l.m.html?.let { fr.messagerie.unifiee.MiseEnForme.versMarques(it) } ?: l.m.texte }) else null) } } }
                    }
                }
                if (historique.size < total) item(key = "plus") {
                    OutlinedButton(onClick = { vm.plusAnciens() }, modifier = Modifier.fillMaxWidth().padding(bottom = 8.dp)) {
                        Text(if (chargement) "Chargement…" else "Messages plus anciens (${total - historique.size})")
                    }
                }
            }

            // --- Sélection : actions avec libellés (pas d'icônes seules à deviner)
            if (messageActif != null && !modeSelection) messageActif?.let { m ->
                val ctxAct = LocalContext.current
                BarreActionsMessage(m, mesReactions[m.cle]?.emoji, c.source.teinte(),
                    reagir = { emoji -> messageActif = null; vm.reagir(m, c, emoji) { afficher(it) } },
                    repondre = { messageActif = null; reponseA = m },
                    transferer = { messageActif = null; selection = setOf(m.cle); modeSelection = true; transfert = true },
                    copier = { messageActif = null; copier(ctxAct, m.texteUtile); afficher("Texte copié") },
                    supprimer = { messageActif = null; aSupprimer = setOf(m.cle) },
                    plus = { messageActif = null; menuPour = m.cle })
            } else
            if (modeSelection) Surface(tonalElevation = 3.dp) {
                val ctxSel = LocalContext.current
                val choisis = historique.filter { it.cle in selection }
                Row(Modifier.fillMaxWidth().navigationBarsPadding().padding(horizontal = 8.dp, vertical = 6.dp),
                    horizontalArrangement = Arrangement.SpaceEvenly) {
                    ActionSelection(Icons.Outlined.ContentCopy, "Copier", choisis.isNotEmpty()) {
                        val texte = choisis.joinToString("\n") { m ->
                            (if (choisis.size > 1) "[${heure(m.date)}] ${m.auteur} : " else "") + m.texteUtile
                        }
                        copier(ctxSel, texte); afficher(if (choisis.size > 1) "${choisis.size} messages copiés" else "Texte copié"); quitterSelection()
                    }
                    ActionSelection(Icons.AutoMirrored.Outlined.Forward, if (transfertEnCours) "Envoi…" else "Transférer", choisis.isNotEmpty() && !transfertEnCours) { transfert = true }
                    ActionSelection(Icons.Outlined.DeleteOutline, "Supprimer", choisis.isNotEmpty()) { aSupprimer = selection }
                    ActionSelection(Icons.Outlined.Close, "Terminé", true) { quitterSelection() }
                }
            } else
            // --- Statuts WhatsApp : lecture seule
            if (c.estStatuts) Surface(tonalElevation = 3.dp) {
                val ctx = LocalContext.current
                Row(Modifier.fillMaxWidth().navigationBarsPadding().padding(12.dp), verticalAlignment = Alignment.CenterVertically) {
                    Text("Statuts de vos contacts, en lecture seule. Pour répondre à un statut, ouvrez WhatsApp.", fontSize = 13.sp,
                        color = MaterialTheme.colorScheme.onSurfaceVariant, modifier = Modifier.weight(1f))
                    TextButton(onClick = { runCatching { ctx.startActivity(ctx.packageManager.getLaunchIntentForPackage("com.whatsapp")) } }) { Text("Ouvrir WhatsApp") }
                }
            } else
            // --- Compositeur (Teams : lecture seule, on répond depuis l'appli Teams)
            if (c.source == Source.TEAMS) Surface(tonalElevation = 3.dp) {
                val ctx = LocalContext.current
                Column(Modifier.fillMaxWidth().navigationBarsPadding().padding(10.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    e.synthese(c)?.reponse?.takeIf { it.isNotEmpty() && it != brouillon }?.let { r ->
                        Text("✨ $r", fontSize = 13.sp, maxLines = 3, overflow = TextOverflow.Ellipsis,
                            modifier = Modifier.fillMaxWidth().border(1.dp, degradeIA, RoundedCornerShape(10.dp))
                                .clickable { brouillon = r }.padding(8.dp))
                    }
                    OutlinedTextField(
                        value = brouillon, onValueChange = { brouillon = it },
                        placeholder = { Text("Préparer la réponse Teams…") },
                        maxLines = 6, shape = RoundedCornerShape(20.dp), modifier = Modifier.fillMaxWidth(),
                    )
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Text("Rien n'est envoyé d'ici : le texte est copié, collez-le dans Teams.", fontSize = 12.sp,
                            color = MaterialTheme.colorScheme.onSurfaceVariant, modifier = Modifier.weight(1f))
                        Spacer(Modifier.width(8.dp))
                        Button(onClick = {
                            if (brouillon.isNotBlank()) {
                                ctx.getSystemService(android.content.ClipboardManager::class.java)
                                    .setPrimaryClip(android.content.ClipData.newPlainText("Réponse Teams", brouillon.trim()))
                                android.widget.Toast.makeText(ctx, "Réponse copiée : collez-la dans Teams", android.widget.Toast.LENGTH_LONG).show()
                            }
                            ouvrirTeams(ctx, c.jid, historique.lastOrNull()?.cle?.substringAfter(':'))
                        }, colors = ButtonDefaults.buttonColors(containerColor = c.source.teinte())) {
                            Text(if (brouillon.isNotBlank()) "Copier et ouvrir Teams" else "Ouvrir Teams")
                        }
                    }
                }
            } else Surface(tonalElevation = 3.dp) {
                Column(Modifier.fillMaxWidth().navigationBarsPadding().padding(10.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    programmes.forEach { p ->
                        Row(Modifier.fillMaxWidth().background(MaterialTheme.colorScheme.secondaryContainer.copy(alpha = 0.6f), RoundedCornerShape(10.dp))
                            .padding(start = 10.dp), verticalAlignment = Alignment.CenterVertically) {
                            Icon(Icons.Outlined.Schedule, null, modifier = Modifier.size(18.dp))
                            Spacer(Modifier.width(8.dp))
                            Column(Modifier.weight(1f)) {
                                Text("Programmé : " + jourComplet(p.quand) + " à " + heure(p.quand), fontSize = 12.sp, fontWeight = FontWeight.SemiBold)
                                Text(p.texte, fontSize = 13.sp, maxLines = 1, overflow = TextOverflow.Ellipsis)
                            }
                            TextButton(onClick = { Moteur.annulerProgramme(p.id); if (brouillon.isBlank()) brouillon = p.texte; afficher("Envoi programmé annulé") }) { Text("Annuler") }
                        }
                    }
                    enModification?.let { m ->
                        Row(Modifier.fillMaxWidth().background(c.source.teinte().copy(alpha = 0.12f), RoundedCornerShape(10.dp)).padding(8.dp),
                            verticalAlignment = Alignment.CenterVertically) {
                            Icon(Icons.Outlined.Edit, null, tint = c.source.teinte())
                            Spacer(Modifier.width(8.dp))
                            Column(Modifier.weight(1f)) {
                                Text("Modifier le message", fontSize = 12.sp, fontWeight = FontWeight.SemiBold, color = c.source.teinte())
                                Text(m.texte, maxLines = 1, overflow = TextOverflow.Ellipsis, fontSize = 13.sp)
                            }
                            IconButton(onClick = { enModification = null; brouillon = Moteur.brouillon(c.cle) }) { Icon(Icons.Outlined.Close, "Annuler la modification") }
                        }
                    }
                    reponseA?.let { m ->
                        Row(Modifier.fillMaxWidth().background(c.source.teinte().copy(alpha = 0.12f), RoundedCornerShape(10.dp)).padding(8.dp),
                            verticalAlignment = Alignment.CenterVertically) {
                            Column(Modifier.weight(1f)) {
                                Text("En réponse à ${m.auteur}", fontSize = 12.sp, fontWeight = FontWeight.SemiBold, color = c.source.teinte())
                                Text(m.texteUtile, maxLines = 1, overflow = TextOverflow.Ellipsis, fontSize = 13.sp)
                            }
                            IconButton(onClick = { reponseA = null }) { Icon(Icons.Outlined.Close, "Annuler la réponse") }
                        }
                    }
                    // Réponse proposée par l'IA : jamais insérée d'office, seulement sur votre appui.
                    e.synthese(c)?.reponse?.takeIf { it.isNotEmpty() && it != brouillon }?.let { r ->
                        Text("✨ $r", fontSize = 13.sp, maxLines = 3, overflow = TextOverflow.Ellipsis,
                            modifier = Modifier.fillMaxWidth().border(1.dp, degradeIA, RoundedCornerShape(10.dp))
                                .clickable { brouillon = r }.padding(8.dp))
                    }
                    if (versionsIA.isNotEmpty()) Row(
                        Modifier.fillMaxWidth().background(MaterialTheme.colorScheme.surfaceVariant.copy(alpha = 0.6f), RoundedCornerShape(12.dp))
                            .border(1.dp, degradeIA, RoundedCornerShape(12.dp)).padding(start = 10.dp),
                        verticalAlignment = Alignment.CenterVertically) {
                        Text("✨ Modifié par l'IA", fontSize = 12.sp, color = MaterialTheme.colorScheme.onSurfaceVariant, modifier = Modifier.weight(1f))
                        TextButton(onClick = { brouillon = versionsIA.last(); versionsIA = versionsIA.dropLast(1) }) {
                            Text(if (versionsIA.size > 1) "↶ Annuler (${versionsIA.size})" else "↶ Annuler", fontSize = 13.sp)
                        }
                        if (versionsIA.size > 1) TextButton(onClick = { brouillon = versionsIA.first(); versionsIA = emptyList() }) { Text("Mon texte", fontSize = 13.sp) }
                    }
                    // Image collée : aperçu, puis envoi sur appui
                    imageCollee?.let { (octets, mime) ->
                        Row(Modifier.fillMaxWidth().background(c.source.teinte().copy(alpha = 0.10f), RoundedCornerShape(14.dp)).padding(8.dp),
                            verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                            coil3.compose.AsyncImage(model = octets, contentDescription = "Image collée",
                                contentScale = androidx.compose.ui.layout.ContentScale.Crop,
                                modifier = Modifier.size(72.dp).background(Color.White, RoundedCornerShape(10.dp))
                                    .then(Modifier.padding(0.dp)))
                            Column(Modifier.weight(1f)) {
                                Text(if (commeAutocollant) "Autocollant à envoyer" else if (mime == "image/gif") "GIF à envoyer" else "Image à envoyer",
                                    fontWeight = FontWeight.SemiBold, fontSize = 14.sp)
                                Text("${octets.size / 1024} Ko", fontSize = 12.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
                                if ((mime == "image/webp" || mime == "image/png") && Moteur.autocollantPossible(c)) Text(
                                    if (commeAutocollant) "☑ Comme autocollant" else "☐ Comme autocollant", fontSize = 12.sp,
                                    fontWeight = FontWeight.SemiBold, color = c.source.teinte(),
                                    modifier = Modifier.clickable { commeAutocollant = !commeAutocollant }.padding(vertical = 4.dp))
                            }
                            IconButton(onClick = { imageCollee = null; commeAutocollant = false }) { Icon(Icons.Outlined.Close, "Retirer l'image") }
                            Button(onClick = {
                                envoi = true
                                portee.launch {
                                    val err = if (commeAutocollant) Moteur.envoyerAutocollant(octets, mime, c) else Moteur.envoyerImage(octets, mime, c)
                                    envoi = false
                                    if (err == null) { imageCollee = null; commeAutocollant = false; afficher(if (mime == "image/gif") "GIF envoyé" else "Image envoyée") } else afficher("Échec : $err")
                                }
                            }, enabled = !envoi, colors = ButtonDefaults.buttonColors(containerColor = c.source.teinte())) {
                                if (envoi) CircularProgressIndicator(Modifier.size(18.dp), strokeWidth = 2.dp, color = Color.White)
                                else Icon(Icons.AutoMirrored.Outlined.Send, "Envoyer l'image")
                            }
                        }
                    }
                    // Fichier ou contact joint : aperçu, puis envoi sur appui
                    pieceJointe?.let { pj ->
                        Row(Modifier.fillMaxWidth().background(c.source.teinte().copy(alpha = 0.10f), RoundedCornerShape(14.dp)).padding(8.dp),
                            verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                            Box(Modifier.size(48.dp).background(c.source.teinte().copy(alpha = 0.18f), RoundedCornerShape(12.dp)), contentAlignment = Alignment.Center) {
                                Icon(when {
                                    pj.contact != null -> Icons.Outlined.Person
                                    pj.mime.startsWith("video/") -> Icons.Outlined.Movie
                                    else -> Icons.Outlined.Description
                                }, null, tint = c.source.teinte())
                            }
                            Column(Modifier.weight(1f)) {
                                Text(pj.contact?.substringBefore('\n') ?: pj.nom, fontWeight = FontWeight.SemiBold, fontSize = 14.sp, maxLines = 1, overflow = TextOverflow.Ellipsis)
                                Text(if (pj.contact != null) "Fiche contact" + pj.contact.lines().drop(1).firstOrNull()?.let { " · $it" }.orEmpty()
                                    else if (pj.octets.size >= 1_048_576) "%.1f Mo".format(pj.octets.size / 1_048_576.0) else "${pj.octets.size / 1024} Ko",
                                    fontSize = 12.sp, color = MaterialTheme.colorScheme.onSurfaceVariant, maxLines = 1)
                                if (pj.contact != null) Text("Mettre en texte", fontSize = 12.sp, fontWeight = FontWeight.SemiBold, color = c.source.teinte(),
                                    modifier = Modifier.clickable {
                                        brouillon = (if (brouillon.isBlank()) "" else brouillon.trimEnd() + "\n") + pj.contact
                                        pieceJointe = null
                                    }.padding(vertical = 4.dp))
                            }
                            IconButton(onClick = { pieceJointe = null }) { Icon(Icons.Outlined.Close, "Retirer la pièce jointe") }
                            Button(onClick = {
                                envoi = true
                                portee.launch {
                                    val err = Moteur.envoyerFichier(pj.octets, pj.mime, pj.nom, c)
                                    envoi = false
                                    if (err == null) { pieceJointe = null; afficher(if (pj.contact != null) "Contact envoyé" else "Fichier envoyé") } else afficher("Échec : $err")
                                }
                            }, enabled = !envoi, colors = ButtonDefaults.buttonColors(containerColor = c.source.teinte())) {
                                if (envoi) CircularProgressIndicator(Modifier.size(18.dp), strokeWidth = 2.dp, color = Color.White)
                                else Icon(Icons.AutoMirrored.Outlined.Send, "Envoyer la pièce jointe")
                            }
                        }
                    }
                    if (imageCollee == null && imageDispo && Moteur.imagePossible(c)) Text("📋 Coller ce qui a été copié",
                        fontSize = 13.sp, fontWeight = FontWeight.SemiBold, color = c.source.teinte(),
                        modifier = Modifier.background(c.source.teinte().copy(alpha = 0.10f), RoundedCornerShape(16.dp))
                            .clickable { collerImage() }.padding(horizontal = 12.dp, vertical = 8.dp))
                    if (vocal != 0) Row(
                        Modifier.fillMaxWidth().background(c.source.teinte().copy(alpha = 0.10f), RoundedCornerShape(20.dp)).padding(horizontal = 12.dp, vertical = 6.dp),
                        verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp),
                    ) {
                        val sec = (if (vocal == 1) tempsVocal else enregistreur.dureeMs) / 1000
                        // Deux façons de finir : « Texte » (la voix devient du texte à relire) ou « Vocal » (message audio)
                        val dicteePossible = fr.messagerie.unifiee.Transcripteur.possible
                        val envoiVocal = Moteur.vocalPossible(c)
                        if (vocal == 1) {
                            Box(Modifier.size(10.dp).background(MaterialTheme.colorScheme.error, CircleShape))
                            Text((if (dicteePossible && envoiVocal) "" else "Enregistrement  ") + "${sec / 60}:${"%02d".format(sec % 60)}",
                                maxLines = 1, modifier = Modifier.weight(1f))
                            IconButton(onClick = { enregistreur.annuler(); vocal = 0 }) { Icon(Icons.Outlined.Close, "Annuler l'enregistrement") }
                            if (dicteePossible) OutlinedButton(onClick = {
                                if (enregistreur.arreter()) mettreEnTexte() else { vocal = 0; afficher("Enregistrement trop court") }
                            }, contentPadding = PaddingValues(horizontal = 12.dp)) {
                                Icon(Icons.Outlined.TextFields, null, modifier = Modifier.size(18.dp)); Spacer(Modifier.width(6.dp)); Text("Texte")
                            }
                            if (envoiVocal) Button(onClick = { vocal = if (enregistreur.arreter()) 2 else 0; if (vocal == 0) afficher("Vocal trop court") },
                                colors = ButtonDefaults.buttonColors(containerColor = c.source.teinte()), contentPadding = PaddingValues(horizontal = 12.dp)) {
                                Icon(Icons.Outlined.Mic, null, modifier = Modifier.size(18.dp)); Spacer(Modifier.width(6.dp)); Text("Vocal")
                            }
                        } else if (vocal == 3) {
                            CircularProgressIndicator(Modifier.size(18.dp), strokeWidth = 2.dp, color = c.source.teinte())
                            Text("Mise en texte…" + (if (avancementDictee.isNotEmpty()) "  $avancementDictee" else ""),
                                maxLines = 1, modifier = Modifier.weight(1f).padding(start = 6.dp))
                            TextButton(onClick = { tacheDictee?.cancel(); vocal = 2 }) { Text("Annuler") }
                        } else {
                            IconButton(onClick = {
                                if (ecouteVocal) { enregistreur.arreterEcoute(); ecouteVocal = false }
                                else { ecouteVocal = true; runCatching { enregistreur.ecouter { ecouteVocal = false } } }
                            }) { Icon(if (ecouteVocal) Icons.Outlined.Stop else Icons.Outlined.PlayArrow, if (ecouteVocal) "Arrêter l'écoute" else "Écouter") }
                            Text("Vocal  ${sec / 60}:${"%02d".format(sec % 60)}", modifier = Modifier.weight(1f))
                            IconButton(onClick = { enregistreur.annuler(); vocal = 0; ecouteVocal = false }) { Icon(Icons.Outlined.Delete, "Supprimer le vocal") }
                            if (dicteePossible) IconButton(onClick = { mettreEnTexte() }) { Icon(Icons.Outlined.TextFields, "Mettre en texte (à relire avant l'envoi)") }
                            if (envoiVocal) Button(onClick = {
                                val f = enregistreur.fichier ?: return@Button
                                enregistreur.arreterEcoute(); ecouteVocal = false
                                envoi = true
                                portee.launch {
                                    val err = Moteur.envoyerVocal(f, enregistreur.typeMime, enregistreur.dureeMs, c)
                                    envoi = false
                                    if (err == null) { enregistreur.annuler(); vocal = 0; afficher("Vocal envoyé") } else afficher("Échec : $err")
                                }
                            }, enabled = !envoi, colors = ButtonDefaults.buttonColors(containerColor = c.source.teinte())) {
                                if (envoi) CircularProgressIndicator(Modifier.size(18.dp), strokeWidth = 2.dp, color = Color.White)
                                else Icon(Icons.AutoMirrored.Outlined.Send, "Envoyer le vocal")
                            }
                        }
                    } else {
                    // Suggestions de mention : « @ » suivi des premières lettres d'un membre
                    val avantCurseur = if (champ.text == brouillon) brouillon.take(champ.selection.start.coerceIn(0, brouillon.length)) else brouillon
                    val saisieMention = Regex("""(?:^|\s)@([^\s@]{0,24})$""").find(avantCurseur)?.groupValues?.get(1)
                    val proposes = if (saisieMention == null || membresMention.isEmpty()) emptyList() else {
                        val q = sansAccents(saisieMention)
                        membresMention.filter { mb ->
                            q.isEmpty() || sansAccents(mb.libelle).split(' ', '-').any { it.startsWith(q) } || (mb.numero?.contains(q) == true)
                        }.take(6)
                    }
                    val aCorriger = if (fautes.first == brouillon) fautes.second.filter { it.suggestions.isNotEmpty() }.take(4) else emptyList()
                    if (aCorriger.isNotEmpty() && proposes.isEmpty()) Row(
                        Modifier.fillMaxWidth().horizontalScroll(androidx.compose.foundation.rememberScrollState()),
                        horizontalArrangement = Arrangement.spacedBy(6.dp), verticalAlignment = Alignment.CenterVertically) {
                        Text("Orthographe :", fontSize = 12.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
                        aCorriger.forEach { f ->
                            f.suggestions.take(2).forEach { sug ->
                                Text(buildString { append(f.mot); append(" → "); append(sug) }, fontSize = 13.sp,
                                    modifier = Modifier.background(MaterialTheme.colorScheme.errorContainer.copy(alpha = 0.6f), RoundedCornerShape(12.dp))
                                        .clickable {
                                            if (f.fin <= brouillon.length && brouillon.substring(f.debut, f.fin) == f.mot) {
                                                val nouveau = brouillon.substring(0, f.debut) + sug + brouillon.substring(f.fin)
                                                val curseur = (champ.selection.start + sug.length - f.mot.length).coerceIn(0, nouveau.length)
                                                brouillon = nouveau
                                                champ = androidx.compose.ui.text.input.TextFieldValue(nouveau, androidx.compose.ui.text.TextRange(if (champ.selection.start >= f.fin) curseur else champ.selection.start))
                                            }
                                        }.padding(horizontal = 10.dp, vertical = 6.dp))
                            }
                        }
                    }
                    if (proposes.isNotEmpty()) Column(
                        Modifier.fillMaxWidth().background(MaterialTheme.colorScheme.surface, RoundedCornerShape(14.dp))
                            .border(1.dp, MaterialTheme.colorScheme.outlineVariant, RoundedCornerShape(14.dp)).padding(vertical = 4.dp),
                    ) {
                        proposes.forEach { mb ->
                            Row(Modifier.fillMaxWidth().height(48.dp).clickable {
                                val debut = avantCurseur.length - saisieMention!!.length - 1
                                val apres = brouillon.substring(avantCurseur.length)
                                val insere = "@" + mb.libelle + " "
                                val nouveau = brouillon.substring(0, debut) + insere + apres
                                brouillon = nouveau
                                champ = androidx.compose.ui.text.input.TextFieldValue(nouveau, androidx.compose.ui.text.TextRange(debut + insere.length))
                                mentions = mentions + (mb.libelle to mb.id)
                            }.padding(horizontal = 12.dp), verticalAlignment = Alignment.CenterVertically) {
                                Avatar(mb.libelle, c.source, false, taille = 30.dp)
                                Spacer(Modifier.width(10.dp))
                                Text(mb.libelle, fontSize = 15.sp, fontWeight = FontWeight.Medium, maxLines = 1, overflow = TextOverflow.Ellipsis, modifier = Modifier.weight(1f))
                                if (mb.nom != null && mb.numero != null) Text("+" + mb.numero, fontSize = 12.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
                            }
                        }
                    }
                    if (barreForme && actionsForme.isNotEmpty()) BarreMiseEnForme(actionsForme, c.source.teinte(), onFermer = { barreForme = false }) { action ->
                        val v = if (champ.text == brouillon) champ
                            else androidx.compose.ui.text.input.TextFieldValue(brouillon, androidx.compose.ui.text.TextRange(brouillon.length))
                        val res = fr.messagerie.unifiee.MiseEnForme.appliquer(v.text, v.selection.min, v.selection.max, action)
                        champ = androidx.compose.ui.text.input.TextFieldValue(res.texte, androidx.compose.ui.text.TextRange(res.debut, res.fin))
                        brouillon = res.texte
                    }
                    Row(verticalAlignment = Alignment.Bottom, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                        val valeurChamp = if (champ.text == brouillon) champ
                            else androidx.compose.ui.text.input.TextFieldValue(brouillon, androidx.compose.ui.text.TextRange(brouillon.length))
                        val fautesActuelles = if (fautes.first == brouillon) fautes.second else emptyList()
                        val rougeFaute = MaterialTheme.colorScheme.error
                        val couleurMarque = MaterialTheme.colorScheme.onSurfaceVariant.copy(alpha = 0.55f)
                        val couleurSaisie = MaterialTheme.colorScheme.onSurface
                        // Aperçu de la mise en forme dans la saisie : gras en gras, marques * _ ~ ` plus pâles
                        val apercuForme = remember(brouillon, actionsForme.isEmpty()) {
                            if (actionsForme.isEmpty() || !fr.messagerie.unifiee.MiseEnForme.aDesMarques(brouillon)) null
                            else fr.messagerie.unifiee.MiseEnForme.apercu(brouillon)
                        }
                        // Barre de saisie (comme Messages) : une ligne avec les icônes autour du texte ; dès que le texte
                        // dépasse une ligne, les icônes passent dessous et le texte prend toute la largeur
                        val dessous = iconesDessous || saisieAgrandie
                        LaunchedEffect(brouillon.isEmpty()) { if (brouillon.isEmpty()) iconesDessous = false }
                        val boutonJoindre: @Composable () -> Unit = {
                            if (Moteur.imagePossible(c)) Box {
                                IconButton(onClick = { menuJoindre = true }) { Icon(Icons.Outlined.AddCircleOutline, "Joindre", tint = MaterialTheme.colorScheme.onSurfaceVariant) }
                                DropdownMenu(expanded = menuJoindre, onDismissRequest = { menuJoindre = false }) {
                                    DropdownMenuItem(text = { Text("Prendre une photo") }, leadingIcon = { Icon(Icons.Outlined.PhotoCamera, null) }, onClick = {
                                        menuJoindre = false; prendreUnePhoto()
                                    })
                                    DropdownMenuItem(text = { Text("Photo ou vidéo") }, leadingIcon = { Icon(Icons.Outlined.Image, null) }, onClick = {
                                        menuJoindre = false
                                        choisirMedia.launch(androidx.activity.result.PickVisualMediaRequest(
                                            androidx.activity.result.contract.ActivityResultContracts.PickVisualMedia.ImageAndVideo))
                                    })
                                    DropdownMenuItem(text = { Text("Fichier") }, leadingIcon = { Icon(Icons.Outlined.Description, null) }, onClick = {
                                        menuJoindre = false; choisirFichier.launch(arrayOf("*/*"))
                                    })
                                    DropdownMenuItem(text = { Text("Contact") }, leadingIcon = { Icon(Icons.Outlined.Person, null) }, onClick = {
                                        menuJoindre = false; joindreContact()
                                    })
                                    if (c.source != Source.TEAMS) DropdownMenuItem(text = { Text("Programmer l'envoi") }, leadingIcon = { Icon(Icons.Outlined.Schedule, null) }, onClick = {
                                        menuJoindre = false
                                        if (brouillon.isBlank()) afficher("Écrivez d'abord le message, puis choisissez l'heure") else choixHeure = true
                                    })
                                }
                            }
                        }
                        val boutonsDroite: @Composable () -> Unit = {
                            // Émoticônes : insérées là où se trouve le curseur
                            IconButton(onClick = { choixEmojis = true }, enabled = !iaEnCours) {
                                Icon(Icons.Outlined.EmojiEmotions, "Insérer une émoticône", tint = MaterialTheme.colorScheme.onSurfaceVariant)
                            }
                            // Mise en forme : ouvre la barre gras, italique, barré, code, listes…
                            if (actionsForme.isNotEmpty() && (brouillon.isNotBlank() || barreForme))
                                IconButton(onClick = { barreForme = !barreForme }, enabled = !iaEnCours) {
                                    Icon(Icons.Outlined.TextFormat, if (barreForme) "Fermer la mise en forme" else "Mise en forme",
                                        tint = if (barreForme) c.source.teinte() else MaterialTheme.colorScheme.onSurfaceVariant)
                                }
                            // Texte long : agrandir / réduire la zone
                            if (saisieAgrandie || brouillon.length > 120 || brouillon.count { it == '\n' } >= 3)
                                IconButton(onClick = { saisieAgrandie = !saisieAgrandie }) {
                                    Icon(if (saisieAgrandie) Icons.Outlined.CloseFullscreen else Icons.Outlined.OpenInFull,
                                        if (saisieAgrandie) "Réduire la zone de saisie" else "Agrandir la zone de saisie", modifier = Modifier.size(18.dp),
                                        tint = MaterialTheme.colorScheme.onSurfaceVariant)
                                }
                            // Champ vide : réponses rapides ; sinon, améliorer avec l'IA
                            if (brouillon.isBlank() && !iaEnCours) IconButton(onClick = { reponsesRapides = true }) {
                                Icon(Icons.Outlined.Bolt, "Réponses rapides", tint = MaterialTheme.colorScheme.onSurfaceVariant)
                            }
                            else if (Moteur.cfg.ollamaConfigure) Box {
                                IconButton(onClick = { menuIA = true }, enabled = brouillon.isNotBlank() && !iaEnCours) {
                                    if (iaEnCours) CircularProgressIndicator(Modifier.size(18.dp), strokeWidth = 2.dp)
                                    else Icon(Icons.Outlined.AutoAwesome, "Améliorer avec l'IA", tint = MaterialTheme.colorScheme.onSurfaceVariant)
                                }
                                DropdownMenu(expanded = menuIA, onDismissRequest = { menuIA = false }) {
                                    Ollama.Facon.entries.forEach { f ->
                                        DropdownMenuItem(text = { Text(f.libelle) }, onClick = {
                                            menuIA = false
                                            val avant = brouillon
                                            iaEnCours = true
                                            portee.launch {
                                                val r = Moteur.ameliorer(avant, f, c)
                                                iaEnCours = false
                                                if (r != null) { versionsIA = versionsIA + avant; brouillon = r } else afficher("L'IA n'a pas répondu")
                                            }
                                        })
                                    }
                                }
                            }
                        }
                        Surface(shape = RoundedCornerShape(26.dp), color = st.saisie ?: MaterialTheme.colorScheme.surfaceContainerHighest, modifier = Modifier.weight(1f)) {
                            Column {
                                Row(verticalAlignment = Alignment.Bottom, modifier = Modifier.padding(horizontal = 2.dp)) {
                                    if (!dessous && Moteur.imagePossible(c)) boutonJoindre() else Spacer(Modifier.width(14.dp))
                                    androidx.compose.foundation.text.BasicTextField(
                                        value = valeurChamp, onValueChange = { champ = it; brouillon = it.text }, enabled = !iaEnCours,
                                        textStyle = MaterialTheme.typography.bodyLarge.copy(color = MaterialTheme.colorScheme.onSurface),
                                        cursorBrush = androidx.compose.ui.graphics.SolidColor(c.source.teinte()),
                                        keyboardOptions = androidx.compose.foundation.text.KeyboardOptions(
                                            capitalization = androidx.compose.ui.text.input.KeyboardCapitalization.Sentences,
                                            autoCorrectEnabled = true, keyboardType = androidx.compose.ui.text.input.KeyboardType.Text),
                                        // Fautes soulignées en rouge
                                        visualTransformation = if (fautesActuelles.isEmpty() && apercuForme == null) androidx.compose.ui.text.input.VisualTransformation.None
                                            else androidx.compose.ui.text.input.VisualTransformation { texte ->
                                                val souligne = androidx.compose.ui.text.SpanStyle(color = rougeFaute,
                                                    textDecoration = androidx.compose.ui.text.style.TextDecoration.Underline)
                                                val a = androidx.compose.ui.text.buildAnnotatedString {
                                                    append(texte)
                                                    if (apercuForme != null && texte.text == brouillon) {
                                                        apercuForme.passages.forEach { p -> if (p.fin <= texte.length) addStyle(styleDe(p.style, couleurSaisie), p.debut, p.fin) }
                                                        apercuForme.marques.forEach { m -> if (m.last < texte.length)
                                                            addStyle(androidx.compose.ui.text.SpanStyle(color = couleurMarque), m.first, m.last + 1) }
                                                    }
                                                    fautesActuelles.forEach { f -> if (f.fin <= texte.length) addStyle(souligne, f.debut, f.fin) }
                                                }
                                                androidx.compose.ui.text.input.TransformedText(a, androidx.compose.ui.text.input.OffsetMapping.Identity)
                                            },
                                        minLines = if (saisieAgrandie) 8 else 1, maxLines = if (saisieAgrandie) 16 else 6,
                                        // Collé, glissé-déposé ou venu du clavier (GIF, autocollants) : image ou fichier, aperçu,
                                        // envoyé seulement sur « Envoyer »
                                        onTextLayout = { r -> if (r.lineCount >= 2 && brouillon.isNotEmpty()) iconesDessous = true },
                                        modifier = Modifier.weight(1f)
                                            .padding(top = if (dessous) 12.dp else 13.dp, bottom = if (dessous) 2.dp else 13.dp).contentReceiver { contenu ->
                                            val clip = contenu.clipEntry.clipData
                                            val uri = (0 until clip.itemCount).firstNotNullOfOrNull { clip.getItemAt(it).uri }
                                            if (uri == null || !Moteur.imagePossible(c)) contenu
                                            else {
                                                runCatching {
                                                    val type = ctxVocal.contentResolver.getType(uri)
                                                    // Fichier collé ou glissé (PDF, document…) : aperçu de pièce jointe
                                                    if (type != null && !type.startsWith("image/")) { chargerFichier(uri); return@runCatching }
                                                    val mime = type ?: "image/gif"
                                                    val octets = ctxVocal.contentResolver.openInputStream(uri)?.use { it.readBytes() } ?: error("illisible")
                                                    imageCollee = octets to mime
                                                    commeAutocollant = mime == "image/webp" && Moteur.autocollantPossible(c)
                                                }.onFailure { afficher("Impossible d'ajouter l'image du clavier") }
                                                null
                                            }
                                        },
                                        decorationBox = { champTexte ->
                                            Box {
                                                if (brouillon.isEmpty()) Text(if (c.source == Source.SMS) "Message SMS" else "Message ${c.source.id}",
                                                    style = MaterialTheme.typography.bodyLarge, color = MaterialTheme.colorScheme.onSurfaceVariant, maxLines = 1)
                                                champTexte()
                                            }
                                        },
                                    )
                                    if (!dessous) boutonsDroite() else Spacer(Modifier.width(12.dp))
                                }
                                // Icônes sous le texte (texte long)
                                if (dessous) Row(Modifier.fillMaxWidth().padding(horizontal = 2.dp), verticalAlignment = Alignment.CenterVertically) {
                                    if (Moteur.imagePossible(c)) boutonJoindre()
                                    Spacer(Modifier.weight(1f))
                                    boutonsDroite()
                                }
                            }
                        }
                        // Bouton rond : micro quand le champ est vide, sinon envoyer
                        val micro = brouillon.isBlank() && enModification == null && c.source != Source.TEAMS &&
                            (Moteur.vocalPossible(c) || fr.messagerie.unifiee.Transcripteur.possible)
                        Box(Modifier.size(52.dp).clip(CircleShape).background(if (micro || brouillon.isNotBlank()) c.source.teinte() else c.source.teinte().copy(alpha = 0.4f))
                            .clickable(enabled = micro || (brouillon.isNotBlank() && !envoi)) {
                                if (micro) {
                                    val ok = androidx.core.content.ContextCompat.checkSelfPermission(ctxVocal, android.Manifest.permission.RECORD_AUDIO) ==
                                        android.content.pm.PackageManager.PERMISSION_GRANTED
                                    if (ok) runCatching { enregistreur.demarrer(); vocal = 1 }.onFailure { afficher("Micro indisponible") }
                                    else demandeMicro.launch(android.Manifest.permission.RECORD_AUDIO)
                                } else if (enModification != null) {
                                    val m = enModification!!
                                    envoi = true
                                    portee.launch {
                                        val err = Moteur.modifier(m, brouillon, c)
                                        envoi = false
                                        if (err == null) {
                                            enModification = null; brouillon = Moteur.brouillon(c.cle); versionsIA = emptyList(); saisieAgrandie = false
                                            afficher("Message modifié")
                                        } else afficher("Échec : $err")
                                    }
                                } else {
                                    // Envoi immédiat : le champ se vide tout de suite ; texte remis seulement en cas d'échec
                                    val texte = brouillon; val cite = reponseA; val ments = mentions
                                    brouillon = ""; champ = androidx.compose.ui.text.input.TextFieldValue("")
                                    versionsIA = emptyList(); reponseA = null; saisieAgrandie = false; mentions = emptyMap()
                                    val fil = filOuvert
                                    val dernier = fil?.let { f -> historique.lastOrNull { it.fil == f }?.cle ?: f }
                                    Moteur.envoyerEnFond(texte, c, cite, ments, fil, dernier) { err ->
                                        if (err != null && brouillon.isBlank()) { brouillon = texte; reponseA = cite; mentions = ments }
                                    }
                                }
                            }, contentAlignment = Alignment.Center) {
                            if (envoi) CircularProgressIndicator(Modifier.size(20.dp), strokeWidth = 2.dp, color = Color.White)
                            else if (enModification != null && !micro) Icon(Icons.Outlined.Check, "Enregistrer la modification", tint = Color.White)
                            else Icon(if (micro) Icons.Outlined.Mic else Icons.AutoMirrored.Outlined.Send, if (micro) "Enregistrer : en vocal ou en texte" else "Envoyer", tint = Color.White)
                        }
                    }
                    }
                }
            }
        }
    }
    if (menu) FeuilleActions(e, c) { menu = false }
    if (choixHeure) DialogueHeure(fermer = { choixHeure = false }) { quand ->
        choixHeure = false
        Moteur.programmer(c, brouillon, quand, reponseA)
        brouillon = ""; champ = androidx.compose.ui.text.input.TextFieldValue(""); reponseA = null; mentions = emptyMap()
        afficher("Message programmé pour " + jourComplet(quand) + " à " + heure(quand))
    }
    if (listeFavoris) DialogueFavoris(c, fermer = { listeFavoris = false }) { listeFavoris = false; allerAuMessage(it) }
    if (choixEmojis) FeuilleEmojis("Insérer une émoticône", fermer = { choixEmojis = false }, teinte = c.source.teinte()) { e ->
        // Remplace la sélection éventuelle, sinon insère au curseur (à la fin si le champ n'a pas encore servi)
        val v = if (champ.text == brouillon) champ
            else androidx.compose.ui.text.input.TextFieldValue(brouillon, androidx.compose.ui.text.TextRange(brouillon.length))
        val debut = v.selection.min.coerceIn(0, brouillon.length); val fin = v.selection.max.coerceIn(debut, brouillon.length)
        val nouveau = brouillon.substring(0, debut) + e + brouillon.substring(fin)
        brouillon = nouveau
        champ = androidx.compose.ui.text.input.TextFieldValue(nouveau, androidx.compose.ui.text.TextRange(debut + e.length))
        choixEmojis = false
    }
    if (reponsesRapides) FeuilleReponsesRapides(c, fermer = { reponsesRapides = false }) { t -> brouillon = t }
    if (infos) FeuilleInfos(e, c, historique, fermer = { infos = false },
        appeler = { menuAppel = true }, rechercher = { rechercheOuverte = true }, selectionner = { modeSelection = true },
        message = { afficher(it) }, apresSuppression = retour, ouvrir = ouvrir)
    if (aQuitter) DialogueQuitter(c, nature, fermer = { aQuitter = false }, message = { afficher(it) }, apres = retour)
    // Suppression de messages : dans Messagerie seulement, après confirmation
    aSupprimer?.let { cles ->
        AlertDialog(
            onDismissRequest = { aSupprimer = null },
            title = { Text(if (cles.size > 1) "Supprimer ${cles.size} messages ?" else "Supprimer ce message ?") },
            text = {
                val tous = historique.filter { it.cle in cles }
                val partout = tous.count { Moteur.supprimablePourTous(it, c) }
                Text(when {
                    partout == tous.size -> "« Pour tout le monde » le supprime aussi chez vos contacts et dans ${c.source.libelle} (définitif)."
                    partout > 0 -> "$partout de vos messages peuvent être supprimés pour tout le monde ; les autres seulement dans Messagerie."
                    else -> "Seuls vos propres messages peuvent être supprimés pour tout le monde : ici, la suppression se fera dans Messagerie seulement."
                })
            },
            confirmButton = {
                val choisis = historique.filter { it.cle in cles }
                Column(horizontalAlignment = Alignment.End) {
                    if (choisis.any { Moteur.supprimablePourTous(it, c) }) TextButton(onClick = {
                        aSupprimer = null; quitterSelection()
                        portee.launch {
                            val (n, err) = Moteur.supprimerPourTous(choisis, c)
                            // Ceux qui ne pouvaient pas l'être partout : dans Messagerie seulement
                            val reste = choisis.filter { !Moteur.supprimablePourTous(it, c) }.map { it.cle }
                            if (reste.isNotEmpty()) Moteur.supprimerMessages(reste)
                            kotlinx.coroutines.delay(400); vm.actualiser(c.messages)
                            afficher(when {
                                err == null -> "$n message" + (if (n > 1) "s supprimés" else " supprimé") + " pour tout le monde"
                                n > 0 -> "$n supprimé(s) pour tout le monde, mais : $err"
                                else -> "Échec : $err"
                            })
                        }
                    }) { Text("Pour tout le monde", color = MaterialTheme.colorScheme.error) }
                    TextButton(onClick = {
                        aSupprimer = null; quitterSelection()
                        Moteur.supprimerMessages(cles.toList())
                        portee.launch { kotlinx.coroutines.delay(400); vm.actualiser(c.messages) }
                        afficher(if (cles.size > 1) "${cles.size} messages supprimés de Messagerie" else "Message supprimé de Messagerie")
                    }) { Text("Dans Messagerie seulement") }
                    TextButton(onClick = { aSupprimer = null }) { Text("Annuler") }
                }
            },
        )
    }
    if (transfert) FeuilleTransfert(e, selection.size, fermer = { transfert = false }) { d -> transfert = false; destination = d }
    destination?.let { d ->
        val n = selection.size
        AlertDialog(
            onDismissRequest = { destination = null },
            title = { Text("Transférer à ${d.nom} ?") },
            text = { Text("$n message" + (if (n > 1) "s seront envoyés" else " sera envoyé") + " dans cette conversation ${d.source.libelle}.") },
            confirmButton = {
                TextButton(onClick = {
                    destination = null
                    val choisis = historique.filter { it.cle in selection }
                    transfertEnCours = true
                    portee.launch {
                        val (faits, err) = Moteur.transferer(choisis, d)
                        transfertEnCours = false
                        quitterSelection()
                        afficher(when {
                            err == null -> "$faits message" + (if (faits > 1) "s transférés" else " transféré") + " à ${d.nom}"
                            faits > 0 -> "$faits transféré(s), mais : $err"
                            else -> "Échec : $err"
                        })
                    }
                }) { Text("Transférer") }
            },
            dismissButton = { TextButton(onClick = { destination = null }) { Text("Annuler") } },
        )
    }
}

/** Minuscules sans accents (pour comparer les noms). */
private fun sansAccents(t: String) = java.text.Normalizer.normalize(t, java.text.Normalizer.Form.NFD)
    .replace(Regex("\\p{Mn}+"), "").lowercase()

private fun copier(ctx: Context, texte: String) {
    (ctx.getSystemService(Context.CLIPBOARD_SERVICE) as ClipboardManager).setPrimaryClip(ClipData.newPlainText("message", texte))
}

/** Couleur propre à chaque expéditeur d'un groupe (nom et pastille), lisible en clair comme en sombre. */
private val COULEURS_AUTEURS = listOf(0xFF1E88E5, 0xFFD81B60, 0xFF8E24AA, 0xFF43A047, 0xFFF4511E, 0xFF00897B, 0xFF6D4C41, 0xFF3949AB, 0xFFC0CA33, 0xFF5E35B1)
private fun couleurAuteur(nom: String) = Color(COULEURS_AUTEURS[Math.floorMod(nom.hashCode(), COULEURS_AUTEURS.size)])

@Composable
private fun PastilleAuteur(nom: String, taille: androidx.compose.ui.unit.Dp = 30.dp) {
    val initiale = nom.trim().firstOrNull { it.isLetterOrDigit() }?.uppercaseChar()?.toString() ?: "?"
    Box(Modifier.size(taille).background(couleurAuteur(nom), CircleShape), contentAlignment = Alignment.Center) {
        Text(initiale, color = Color.White, fontSize = if (taille < 24.dp) 10.sp else 13.sp, fontWeight = FontWeight.Bold)
    }
}

private val emojisRapides = listOf("👍", "❤️", "😂", "😮", "😢", "🙏", "✅", "👀",
    "🚀", "🎉", "🔥", "👏", "💪", "👌", "🤝")

@OptIn(ExperimentalFoundationApi::class, ExperimentalLayoutApi::class)
@Composable
private fun Bulle(
    m: Message, c: Conversation, afficherAuteur: Boolean, dernier: Boolean = true,
    st: StyleConv = StyleConv(),
    lecteurs: List<fr.messagerie.unifiee.LuPar> = emptyList(),
    vu: Boolean = false,
    activer: () -> Unit = {},
    forcerMenu: Boolean = false,
    menuOuvert: () -> Unit = {},
    reactions: List<Reaction>, maReaction: MaReaction?,
    repondre: () -> Unit, copier: (Context) -> Unit, reagir: (String?) -> Unit,
    afficherMessage: (String) -> Unit = {},
    luParContact: Long = 0,
    recuParContact: Long = 0,
    modeSelection: Boolean = false, choisi: Boolean = false, basculer: () -> Unit = {},
    supprimer: () -> Unit = {},
    transferer: () -> Unit = {},
    votes: List<fr.messagerie.unifiee.Vote> = emptyList(),
    voter: (List<String>) -> Unit = {},
    favori: Boolean = false,
    basculerFavori: () -> Unit = {},
    allerA: (String) -> Unit = {},
    modifier: (() -> Unit)? = null,
    traduire: () -> Unit = {},
    reponsesFil: Int = 0,
    ouvrirFil: () -> Unit = {},
) {
    val ctx = LocalContext.current
    var menu by remember { mutableStateOf(false) }
    var voirLecteurs by remember { mutableStateOf(false) }
    // « Plus » de la barre d'actions du bas (Signal) : ouvre le menu complet du message
    LaunchedEffect(forcerMenu) { if (forcerMenu) { menu = true; menuOuvert() } }
    val moi = m.deMoi
    // Mon émoji : celui posé dans l'appli, sinon une réaction « de moi » venue d'un autre appareil.
    val monEmoji = maReaction?.emoji ?: reactions.firstOrNull { it.deMoi }?.emoji
    // Glisser la bulle pour répondre (vers la droite ; vers la gauche façon Telegram)
    val portee = rememberCoroutineScope()
    val haptique = androidx.compose.ui.platform.LocalHapticFeedback.current
    val decalage = remember { androidx.compose.animation.core.Animatable(0f) }
    val seuil = with(androidx.compose.ui.platform.LocalDensity.current) { 64.dp.toPx() }
    Box(Modifier.fillMaxWidth()) {
    if (decalage.value != 0f) Icon(Icons.AutoMirrored.Outlined.Reply, null,
        tint = MaterialTheme.colorScheme.onSurfaceVariant.copy(alpha = (kotlin.math.abs(decalage.value) / seuil).coerceIn(0f, 1f)),
        modifier = Modifier.align(if (st.glisser > 0) Alignment.CenterStart else Alignment.CenterEnd).padding(horizontal = 8.dp).size(22.dp))
    Column(Modifier.fillMaxWidth().padding(top = 2.dp)
        .offset { androidx.compose.ui.unit.IntOffset(decalage.value.toInt(), 0) }
        .pointerInput(st.glisser, modeSelection) {
            if (modeSelection || st.glisser == 0) return@pointerInput
            var vibre = false
            detectHorizontalDragGestures(
                onDragStart = { vibre = false },
                onDragEnd = {
                    if (kotlin.math.abs(decalage.value) >= seuil) repondre()
                    portee.launch { decalage.animateTo(0f) }
                },
                onDragCancel = { portee.launch { decalage.animateTo(0f) } },
            ) { changement, d ->
                val v = decalage.value + d
                val borne = if (st.glisser > 0) v.coerceIn(0f, seuil * 1.4f) else v.coerceIn(-seuil * 1.4f, 0f)
                if (!vibre && kotlin.math.abs(borne) >= seuil) { vibre = true; haptique.performHapticFeedback(androidx.compose.ui.hapticfeedback.HapticFeedbackType.LongPress) }
                changement.consume()
                portee.launch { decalage.snapTo(borne) }
            }
        },
        horizontalAlignment = if (moi && !st.plat) Alignment.End else Alignment.Start) {
        if ((c.estGroupe || c.estStatuts) && !moi && afficherAuteur && !st.plat && !st.cartes) {
            Text(m.auteur, fontSize = 12.sp, fontWeight = FontWeight.SemiBold, color = couleurAuteur(m.auteur), modifier = Modifier.padding(start = 12.dp, bottom = 3.dp))
        }
        // Fil plat (LinkedIn) : nom et heure en tête du bloc
        if (st.plat && afficherAuteur) Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.padding(bottom = 2.dp)) {
            Text(if (moi) "Vous" else m.auteur, fontSize = 14.sp, fontWeight = FontWeight.SemiBold, color = st.texteAutre ?: MaterialTheme.colorScheme.onSurface)
            Text(" · " + heure(m.date), fontSize = 12.5.sp, color = st.heure ?: MaterialTheme.colorScheme.onSurfaceVariant)
        }
        // Bloc de messages : coins resserrés du côté de l'expéditeur entre deux bulles du même bloc
        val r = st.rayon.dp
        val serre = if (st.rayon <= 8) r else 5.dp
        val (haut, bas) = when {
            st.pointeHaut -> (if (afficherAuteur) 0.dp else r) to r          // pointe en haut du premier message (WhatsApp)
            st.pointeBas -> (if (afficherAuteur) r else 6.dp) to (if (dernier) 4.dp else 6.dp)   // pointe en bas du dernier (Telegram)
            else -> (if (afficherAuteur) r else serre) to (if (dernier) r else serre)
        }
        val forme = if (moi) RoundedCornerShape(r, haut, bas, r) else RoundedCornerShape(haut, r, r, bas)
        // Texte affiché et liens (Markdown [texte](adresse), HTML <a href>, adresses écrites en clair)
        val textes = remember(m.texte, m.html) { analyserTexte(m.texte, m.html) }
        val sansBulle = m.type == "autocollant" || st.plat
        Column(
            (if (st.plat) Modifier.fillMaxWidth() else Modifier.widthIn(max = 300.dp))
                .then(if (st.ombre && !sansBulle) Modifier.shadow(1.dp, forme) else Modifier)
                .background(if (sansBulle) Color.Transparent else if (moi) st.bulleMoi ?: c.source.teinte() else st.bulleAutre ?: MaterialTheme.colorScheme.surfaceContainerHigh, forme)
                .combinedClickable(onClick = {
                    if (modeSelection) basculer()
                    else textes.liens.firstOrNull()?.let { ouvrirUrl(ctx, it.url) } ?: run { if (st.toucherOuvreMenu) menu = true }
                }, onLongClick = { if (modeSelection) basculer() else if (st.barreActions) activer() else menu = true })
                .padding(horizontal = if (st.plat) 0.dp else 12.dp, vertical = if (st.plat) 2.dp else 8.dp),
        ) {
            val couleur = if (m.type == "autocollant") MaterialTheme.colorScheme.onSurface
                else if (moi) st.texteMoi ?: Color.White else st.texteAutre ?: MaterialTheme.colorScheme.onSurface
            // Cartes (Teams) : nom et heure en haut de la carte des autres
            if (st.cartes && !moi && afficherAuteur) Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.padding(bottom = 3.dp)) {
                Text(m.auteur, fontSize = 12.5.sp, fontWeight = FontWeight.SemiBold, color = couleur)
                Text("  " + heure(m.date), fontSize = 12.sp, color = st.heure ?: couleur.copy(alpha = 0.7f))
            }
            // Photos, vidéos, fichiers, positions : leur toucher ouvre le média ; l'appui long ouvre le menu (réagir, répondre…)
            val appuiLong = { if (modeSelection) basculer() else menu = true }
            // Réponse : le message cité, touché = on y remonte
            m.cite?.let { k -> Citation(k, moi, couleur, c) { allerA(k) } }
            when (m.type) {
                "autocollant" -> AutocollantMessage(m, couleur)
                "position" -> PositionMessage(m, couleur, appuiLong)
                "sondage" -> m.sondage?.let { CarteSondage(it, votes, couleur, Moteur.votePossible(c), voter) } ?: Text(m.texte, color = couleur)
                "audio" -> if (m.media != null) LecteurVocal(m, couleur) else
                    Text("🎤 Message vocal" + (m.duree?.let { d -> " · " + minSec(d.toInt() * 1000) } ?: ""),
                        color = couleur, fontStyle = FontStyle.Italic)
                "image" -> PhotoMessage(m, couleur, appuiLong)
                "video" -> VideoMessage(m, couleur, afficherMessage, appuiLong)
                "fichier" -> FichierMessage(m, couleur, afficherMessage, appuiLong)
                else -> {
                    var masquesVisibles by remember(m.cle) { mutableStateOf(false) }
                    Text(texteAvecLiens(textes, couleur, ctx, masquesVisibles) { masquesVisibles = true }, color = couleur)
                    // Aperçu du premier lien (titre, description, image de la page)
                    // Contact connu : aperçu chargé tout de suite ; inconnu : domaine bien visible, aperçu seulement à la demande
                    textes.liens.firstOrNull { it.url.startsWith("http", ignoreCase = true) }?.let { ApercuLien(it.url, moi, couleur, LocalContactConnu.current) }
                    // Traduction (IA sur votre serveur), sous le texte d'origine
                    Moteur.traductions.collectAsState().value[m.cle]?.let { tr ->
                        val (texteTraduit, langue) = tr.substringBefore('\u0000') to tr.substringAfter('\u0000', "")
                        HorizontalDivider(Modifier.padding(vertical = 6.dp), color = couleur.copy(alpha = 0.25f))
                        Text("🌐 Traduit" + (if (langue.isNotEmpty()) (if (langue.first().lowercaseChar() in "aeiouyhéè") " de l'" else " du ") + langue.lowercase() else "") + " · masquer", fontSize = 11.sp,
                            color = couleur.copy(alpha = 0.7f), modifier = Modifier.clickable { Moteur.oublierTraduction(m) })
                        Text(texteTraduit, color = couleur, fontStyle = FontStyle.Italic)
                    }
                }
            }
            val lu = luParContact >= m.date && luParContact > 0
            val recu = lu || (recuParContact >= m.date && recuParContact > 0)
            val heureDans = !st.heureSous && !st.plat && !(st.cartes && !moi && afficherAuteur)
            val accuseDans = moi && c.source != Source.TEAMS && !st.heureSous && st.accuses != Accuses.AUCUN
            if (favori || m.modifie || heureDans || accuseDans) Row(Modifier.align(Alignment.End), verticalAlignment = Alignment.CenterVertically) {
                if (favori) { Icon(Icons.Outlined.Star, "Favori", tint = couleur.copy(alpha = 0.8f), modifier = Modifier.size(12.dp)); Spacer(Modifier.width(3.dp)) }
                if (m.modifie) { Text("modifié" + if (heureDans) " · " else "", fontSize = 10.sp, fontStyle = FontStyle.Italic, color = st.heure ?: couleur.copy(alpha = 0.7f)) }
                if (heureDans) Text(heure(m.date), fontSize = 10.sp, color = st.heure ?: couleur.copy(alpha = 0.7f))
                // Statut de vos messages : ✓ envoyé, ✓✓ gris distribué, ✓✓ en couleur lu (si la messagerie le transmet)
                if (accuseDans) { Spacer(Modifier.width(3.dp)); Accuse(st, lu, recu, st.heure ?: couleur.copy(alpha = 0.7f)) }
            }
        }
        // Heure et accusé sous la bulle, en fin de bloc (Signal, SMS)
        if (st.heureSous && dernier) Row(Modifier.padding(top = 2.dp, start = 8.dp, end = 8.dp), verticalAlignment = Alignment.CenterVertically) {
            val gris = st.heure ?: MaterialTheme.colorScheme.onSurfaceVariant
            val lu = luParContact >= m.date && luParContact > 0
            val recu = lu || (recuParContact >= m.date && recuParContact > 0)
            if (moi && st.accuses == Accuses.TEXTE) Text((if (lu) "Lu" else if (recu) "Distribué" else "Envoyé") + " · ", fontSize = 11.5.sp, color = gris)
            Text(heure(m.date), fontSize = 11.5.sp, color = gris)
            if (moi && st.accuses == Accuses.CERCLES) { Spacer(Modifier.width(4.dp)); Accuse(st, lu, recu, gris) }
        }
        // Fil de discussion : nombre de réponses, ouvert au toucher
        if (reponsesFil > 0) Text("💬 $reponsesFil réponse" + (if (reponsesFil > 1) "s" else "") + " dans le fil ›", fontSize = 13.sp,
            fontWeight = FontWeight.SemiBold, color = c.source.teinte(),
            modifier = Modifier.padding(top = 2.dp, start = 6.dp, end = 6.dp).clip(RoundedCornerShape(10.dp))
                .clickable { ouvrirFil() }.padding(horizontal = 8.dp, vertical = 4.dp))
        // Réactions sous la bulle
        // Réactions de tous (contacts et vous, y compris depuis les applis officielles) : emoji → auteurs
        val autres = reactions.filter { !it.deMoi }.distinctBy { it.auteur + it.emoji }
        if (autres.isNotEmpty() || monEmoji != null) {
            // Variantes d'une même émoticône (FE0F, teinte de peau) regroupées ; la forme la plus utilisée est affichée
            // et renvoyée au toucher, pour que les autres applis regroupent aussi.
            val parCle = LinkedHashMap<String, MutableList<Pair<String, String>>>()
            if (monEmoji != null) parCle.getOrPut(cleEmoji(monEmoji)) { ArrayList() }.add(monEmoji to "Vous")
            autres.forEach { parCle.getOrPut(cleEmoji(it.emoji)) { ArrayList() }.add(it.emoji to it.auteur) }
            val auteurs = parCle.values.associate { l ->
                // La vôtre s'affiche dans sa couleur ; toucher celle d'un autre envoie la forme sans couleur
                val forme = monEmoji?.takeIf { m -> cleEmoji(m) == cleEmoji(l.first().first) }
                    ?: l.groupingBy { sansTeinte(it.first) }.eachCount().maxByOrNull { it.value }!!.key
                forme to l.map { it.second }.distinct()
            }
            val groupes = auteurs.mapValues { it.value.size }
            var detailReactions by remember { mutableStateOf(false) }
            if (detailReactions) AlertDialog(
                onDismissRequest = { detailReactions = false },
                title = { Text("Réactions") },
                text = {
                    Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                        auteurs.forEach { (emoji, qui) ->
                            Row(verticalAlignment = Alignment.Top) {
                                Text(emoji, fontSize = 22.sp, modifier = Modifier.width(40.dp))
                                Text(qui.joinToString(", "), fontSize = 15.sp,
                                    fontWeight = if ("Vous" in qui) FontWeight.SemiBold else FontWeight.Normal)
                            }
                        }
                    }
                },
                confirmButton = {
                    TextButton(onClick = { detailReactions = false; menu = true }) { Text(if (monEmoji != null) "Changer ma réaction" else "Réagir") }
                },
                dismissButton = { TextButton(onClick = { detailReactions = false }) { Text("Fermer") } },
            )
            FlowRow(Modifier.padding(top = 2.dp, start = 4.dp, end = 4.dp), horizontalArrangement = Arrangement.spacedBy(4.dp)) {
                groupes.forEach { (emoji, n) ->
                    val aMoi = monEmoji != null && cleEmoji(emoji) == cleEmoji(monEmoji)
                    Text(
                        emoji + if (n > 1) " $n" else "", fontSize = 13.sp,
                        modifier = Modifier
                            .background(if (aMoi) c.source.teinte().copy(alpha = 0.18f) else MaterialTheme.colorScheme.surfaceVariant, RoundedCornerShape(12.dp))
                            .border(1.dp, if (aMoi) c.source.teinte() else MaterialTheme.colorScheme.outlineVariant, RoundedCornerShape(12.dp))
                            // Toucher : ajoute (ou retire) la vôtre ; appui long : qui a réagi
                            .combinedClickable(
                                onClick = { if (modeSelection) basculer() else reagir(if (aMoi) null else emoji) },
                                onLongClick = { detailReactions = true })
                            .padding(horizontal = 8.dp, vertical = 2.dp),
                    )
                }
            }
        }
        // Lecteurs : petites pastilles à droite ; un appui montre la liste avec l'heure de lecture
        if (lecteurs.isNotEmpty()) Row(Modifier.align(Alignment.End).padding(top = 2.dp, end = 4.dp)
            .clip(RoundedCornerShape(12.dp)).clickable(onClickLabel = "Voir qui a lu") { voirLecteurs = true }
            .heightIn(min = 24.dp).padding(horizontal = 4.dp)
            .semantics { contentDescription = "Lu par " + lecteurs.joinToString(", ") { it.nom } }, verticalAlignment = Alignment.CenterVertically) {
            lecteurs.take(3).forEachIndexed { i, l ->
                Box(Modifier.offset(x = (-4 * i).dp).border(1.5.dp, MaterialTheme.colorScheme.surface, CircleShape)) { PastilleAuteur(l.nom, 18.dp) }
            }
            if (lecteurs.size > 3) Text("+${lecteurs.size - 3}", fontSize = 11.sp, color = st.heure ?: MaterialTheme.colorScheme.onSurfaceVariant)
        }
        // « Vu » (LinkedIn) : sous votre dernier message lu, avec la pastille du contact
        if (vu) Row(Modifier.align(Alignment.End).padding(top = 2.dp, end = 4.dp), verticalAlignment = Alignment.CenterVertically) {
            Text("Vu ", fontSize = 11.5.sp, color = st.heure ?: MaterialTheme.colorScheme.onSurfaceVariant)
            PastilleAuteur(c.nom, 16.dp)
        }
    }
    }
    if (voirLecteurs) FeuilleLecteurs(lecteurs) { voirLecteurs = false }
    if (menu) FeuilleMessage(m, c, monEmoji, fermer = { menu = false },
        reagir = { menu = false; reagir(it) }, repondre = { menu = false; repondre() }, copier = { menu = false; copier(ctx) },
        selectionner = { menu = false; basculer() }, supprimer = { menu = false; supprimer() },
        transferer = { menu = false; transferer() },
        favori = favori, basculerFavori = { menu = false; basculerFavori() },
        modifier = modifier?.let { f -> { menu = false; f() } }, traduire = { menu = false; traduire() })
}

@OptIn(ExperimentalMaterial3Api::class, ExperimentalLayoutApi::class)
@Composable
private fun FeuilleMessage(m: Message, c: Conversation, monEmoji: String?, fermer: () -> Unit,
                           reagir: (String?) -> Unit, repondre: () -> Unit, copier: () -> Unit, selectionner: () -> Unit, supprimer: () -> Unit,
                           favori: Boolean = false, basculerFavori: () -> Unit = {}, modifier: (() -> Unit)? = null, traduire: () -> Unit = {},
                           transferer: () -> Unit = {}) {
    var partie by remember { mutableStateOf(false) }
    var toutes by remember { mutableStateOf(false) }
    // Réaction rapide dont on choisit la couleur
    var aTeinter by remember { mutableStateOf<String?>(null) }
    val couleur = CatalogueEmojis.teinte(LocalContext.current)
    if (partie) { DialogueSelectionTexte(m.texte) { partie = false; fermer() }; return }
    // Toutes les émoticônes, pour réagir avec une autre que les rapides
    if (toutes) { FeuilleEmojis("Réagir", fermer = fermer, actuelle = monEmoji, teinte = c.source.teinte()) { e -> reagir(if (e == monEmoji) null else e) }; return }
    ModalBottomSheet(onDismissRequest = fermer) {
        Column(Modifier.fillMaxWidth().navigationBarsPadding().padding(bottom = 12.dp)) {
            Text("Réagir", style = MaterialTheme.typography.labelLarge, color = MaterialTheme.colorScheme.onSurfaceVariant,
                modifier = Modifier.padding(horizontal = 20.dp))
            // Deux rangées de huit, le « + » en dernier
            FlowRow(Modifier.fillMaxWidth().padding(horizontal = 12.dp, vertical = 8.dp), horizontalArrangement = Arrangement.SpaceBetween,
                verticalArrangement = Arrangement.spacedBy(4.dp), maxItemsInEachRow = 8) {
                emojisRapides.forEach { emoji ->
                    val choisi = monEmoji != null && cleEmoji(emoji) == cleEmoji(monEmoji)
                    Box(
                        Modifier.size(42.dp)
                            .background(if (choisi) c.source.teinte().copy(alpha = 0.2f) else Color.Transparent, CircleShape)
                            .clickable {
                                if (choisi) { reagir(null) }
                                else if (Teintes.possibles(emoji)) { aTeinter = if (aTeinter == emoji) null else emoji }
                                else { reagir(emoji) }
                            },
                        contentAlignment = Alignment.Center,
                    ) { Text(if (choisi) monEmoji!! else Teintes.appliquer(couleur, emoji), fontSize = 24.sp) }
                }
                // Votre réaction actuelle si elle n'est pas parmi les rapides, sinon « + » pour toutes les émoticônes
                val autre = monEmoji?.takeIf { e -> emojisRapides.none { cleEmoji(it) == cleEmoji(e) } }
                Box(
                    Modifier.size(42.dp)
                        .background(if (autre != null) c.source.teinte().copy(alpha = 0.2f) else MaterialTheme.colorScheme.surfaceVariant, CircleShape)
                        .clickable { toutes = true }
                        .semantics { contentDescription = "Plus d'émoticônes" },
                    contentAlignment = Alignment.Center,
                ) { if (autre != null) Text(autre, fontSize = 24.sp) else Icon(Icons.Outlined.Add, null) }
            }
            aTeinter?.let { base -> RangeeTeintes(base) { reagir(it) } }
            Text(
                if (Moteur.reactionTransmissible(m, c)) "Votre réaction sera envoyée au contact."
                else "Votre réaction restera sur ce téléphone.",
                fontSize = 12.sp, color = MaterialTheme.colorScheme.onSurfaceVariant, modifier = Modifier.padding(horizontal = 20.dp),
            )
            HorizontalDivider(Modifier.padding(vertical = 8.dp))
            if (monEmoji != null) ElementAction(Icons.Outlined.DeleteOutline, "Retirer ma réaction $monEmoji") { reagir(null) }
            ElementAction(Icons.AutoMirrored.Outlined.Reply, "Répondre") { repondre() }
            ElementAction(Icons.AutoMirrored.Outlined.Forward, "Transférer à quelqu'un…") { transferer() }
            if (modifier != null) ElementAction(Icons.Outlined.Edit, "Modifier le message") { modifier() }
            TitreGroupeActions("Copier")
            if (m.type != "audio") ElementAction(Icons.Outlined.ContentCopy, "Copier le texte") { copier() }
            if (m.type != "audio" && m.texte.isNotBlank()) ElementAction(Icons.Outlined.TextFields, "Copier une partie du texte…") { partie = true }
            TitreGroupeActions("Autres actions")
            if (m.type == "texte" && m.texte.isNotBlank() && !m.deMoi) ElementAction(Icons.Outlined.Translate, "Traduire en français") { traduire() }
            ElementAction(if (favori) Icons.Outlined.Star else Icons.Outlined.StarOutline,
                if (favori) "Retirer des favoris" else "Ajouter aux favoris") { basculerFavori() }
            ElementAction(Icons.Outlined.Checklist, "Sélectionner plusieurs messages…") { selectionner() }
            HorizontalDivider(Modifier.padding(vertical = 6.dp))
            ElementAction(Icons.Outlined.DeleteOutline, "Supprimer…") { supprimer() }
        }
    }
}

/** Lecteur intégré à la bulle d'un message vocal. */
@Composable
private fun LecteurVocal(m: Message, couleur: Color) {
    val etat by Lecteur.etat.collectAsState()
    val actif = etat.cle == m.cle
    val dureeMs = if (actif && etat.duree > 0) etat.duree else ((m.duree ?: 0.0) * 1000).toInt()
    val position = if (actif) etat.position else 0
    // Largeur minimale du lecteur ; la transcription prend toute la largeur de la bulle
    Column(Modifier.widthIn(min = 240.dp)) {
        Row(Modifier.width(240.dp), verticalAlignment = Alignment.CenterVertically) {
            Box(Modifier.size(40.dp).background(couleur.copy(alpha = 0.15f), CircleShape).clickable { Lecteur.basculer(m) },
                contentAlignment = Alignment.Center) {
                when {
                    actif && etat.chargement -> CircularProgressIndicator(Modifier.size(20.dp), strokeWidth = 2.dp, color = couleur)
                    actif && etat.enLecture -> Icon(Icons.Outlined.Pause, "Pause", tint = couleur)
                    else -> Icon(Icons.Outlined.PlayArrow, "Écouter", tint = couleur)
                }
            }
            Spacer(Modifier.width(10.dp))
            Column(Modifier.weight(1f)) {
                var largeur by remember { mutableIntStateOf(1) }
                // Vitesse de lecture (1×, 1,5×, 2×), gardée d'un vocal à l'autre
                val fraction = if (dureeMs > 0) (position.toFloat() / dureeMs).coerceIn(0f, 1f) else 0f
                LinearProgressIndicator(
                    progress = { fraction },
                    modifier = Modifier.fillMaxWidth().height(4.dp)
                        .onSizeChanged { largeur = maxOf(1, it.width) }
                        .pointerInput(m.cle, actif) {
                            detectTapGestures { p -> if (actif) Lecteur.aller(p.x / largeur) }
                        },
                    color = couleur, trackColor = couleur.copy(alpha = 0.25f),
                )
                Spacer(Modifier.size(4.dp))
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Text(
                        (if (actif && position > 0) minSec(position) + " / " else "🎤 ") + (if (dureeMs > 0) minSec(dureeMs) else "Message vocal"),
                        fontSize = 12.sp, color = couleur.copy(alpha = 0.85f), modifier = Modifier.weight(1f),
                    )
                    Text(when (etat.vitesse) { 1.5f -> "1,5×"; 2f -> "2×"; else -> "1×" }, fontSize = 12.sp, fontWeight = FontWeight.Bold, color = couleur,
                        modifier = Modifier.clip(RoundedCornerShape(10.dp)).background(couleur.copy(alpha = 0.15f))
                            .clickable { Lecteur.changerVitesse() }.padding(horizontal = 8.dp, vertical = 3.dp)
                            .semantics { contentDescription = "Vitesse de lecture" })
                }
            }
            // Haut-parleur ↔ écouteur (casque s'il est branché) ; le vocal en cours reprend au même endroit
            BoutonSortieAudio(couleur, Modifier.size(44.dp)) { Lecteur.changerSortie() }
        }
        if (actif && etat.erreur != null) Text(etat.erreur!!, fontSize = 11.sp, color = couleur, fontStyle = FontStyle.Italic)
        // Transcription (sur le téléphone ; rien n'est envoyé au contact)
        Moteur.versionTranscriptions.collectAsState().value
        val transcrit = Moteur.transcriptionConnue(m)
        // File de transcription du Moteur : automatique dès réception, ou « Transcrire » / « Refaire » à la main
        val avancement = Moteur.transcriptionsEnCours.collectAsState().value[m.cle]
        val enCours = avancement != null
        var erreurMicro by remember(m.cle) { mutableStateOf<String?>(null) }
        val erreur = erreurMicro ?: Moteur.erreursTranscription.collectAsState().value[m.cle]
        fun lancer() { erreurMicro = null; Moteur.transcrire(m) }
        val micro = androidx.activity.compose.rememberLauncherForActivityResult(
            androidx.activity.result.contract.ActivityResultContracts.RequestPermission()) { ok -> if (ok) lancer() else erreurMicro = "Autorisez le micro pour transcrire" }
        val ctx = LocalContext.current
        val microOk = androidx.core.content.ContextCompat.checkSelfPermission(ctx, android.Manifest.permission.RECORD_AUDIO) ==
            android.content.pm.PackageManager.PERMISSION_GRANTED
        fun demander() { if (microOk) lancer() else micro.launch(android.Manifest.permission.RECORD_AUDIO) }
        // Vocal reçu affiché sans transcription (arrivé appli fermée, ou plus ancien) : transcrit tout de suite
        if (Moteur.cfg.transcriptionAuto && !m.deMoi && microOk) LaunchedEffect(m.cle) {
            if (Moteur.transcriptionConnue(m) == null) Moteur.transcrire(m, manuel = false)
        }
        when {
            enCours -> Row(Modifier.padding(top = 8.dp), verticalAlignment = Alignment.CenterVertically) {
                CircularProgressIndicator(Modifier.size(14.dp), strokeWidth = 2.dp, color = couleur)
                Spacer(Modifier.width(6.dp)); Text("Transcription… $avancement".trim(), fontSize = 12.sp, color = couleur)
            }
            // Transcription en entier, en paragraphes, sélectionnable (copier une partie)
            transcrit != null -> Column(
                Modifier.padding(top = 8.dp).clip(RoundedCornerShape(10.dp)).background(couleur.copy(alpha = 0.08f))
                    .padding(horizontal = 10.dp, vertical = 8.dp),
            ) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Icon(Icons.Outlined.TextFields, null, tint = couleur.copy(alpha = 0.7f), modifier = Modifier.size(14.dp))
                    Spacer(Modifier.width(4.dp))
                    Text("Transcription", fontSize = 11.sp, fontWeight = FontWeight.SemiBold, color = couleur.copy(alpha = 0.7f), modifier = Modifier.weight(1f))
                    if (fr.messagerie.unifiee.Transcripteur.possible) Text("Refaire", fontSize = 11.sp, fontWeight = FontWeight.SemiBold, color = couleur,
                        modifier = Modifier.clip(RoundedCornerShape(8.dp)).clickable { demander() }.padding(horizontal = 6.dp, vertical = 4.dp))
                }
                Spacer(Modifier.size(2.dp))
                androidx.compose.foundation.text.selection.SelectionContainer {
                    Text(transcrit, fontSize = 15.sp, lineHeight = 21.sp, color = couleur)
                }
            }
            fr.messagerie.unifiee.Transcripteur.possible -> Text("Transcrire", fontSize = 13.sp, fontWeight = FontWeight.SemiBold, color = couleur,
                modifier = Modifier.padding(top = 4.dp).clickable { demander() }.padding(horizontal = 4.dp, vertical = 6.dp))
        }
        erreur?.let { Text(it, fontSize = 11.sp, color = couleur, fontStyle = FontStyle.Italic) }
    }
}

private fun minSec(ms: Int): String { val s = ms / 1000; return "%d:%02d".format(s / 60, s % 60) }

@Composable
private fun CarteResume(e: Etat, c: Conversation, utiliser: (String) -> Unit) {
    if (!Moteur.cfg.ollamaConfigure) return
    var deplie by rememberSaveable(c.cle) { mutableStateOf(false) }
    val s = e.synthese(c)
    val enCours = c.cle in e.resumesEnCours
    Column(
        Modifier.fillMaxWidth().padding(top = 12.dp)
            .border(1.dp, degradeIA, RoundedCornerShape(16.dp))
            .background(MaterialTheme.colorScheme.surfaceVariant.copy(alpha = 0.4f), RoundedCornerShape(16.dp))
            .clickable { deplie = !deplie }.padding(12.dp),
    ) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text((if (deplie) "▾ " else "▸ ") + "✨ Résumé IA", fontWeight = FontWeight.SemiBold, modifier = Modifier.weight(1f))
            if (enCours) CircularProgressIndicator(Modifier.size(14.dp), strokeWidth = 2.dp)
            if (e.aTraiter(c)) Text("Réponse attendue", fontSize = 11.sp, color = orangeAttente, fontWeight = FontWeight.SemiBold)
        }
        if (deplie) {
            Spacer(Modifier.size(8.dp))
            when {
                s != null -> {
                    Text(s.resume)
                    if (s.reponse.isNotEmpty()) TextButton(onClick = { utiliser(s.reponse) }) { Text("Utiliser : « ${s.reponse} »", maxLines = 2) }
                }
                enCours -> Text("L'IA lit la conversation…", color = MaterialTheme.colorScheme.onSurfaceVariant)
                else -> OutlinedButton(onClick = { Moteur.regenerer(c) }) { Text("Résumer cette conversation") }
            }
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text("Généré par Ollama sur votre serveur · peut contenir des erreurs", fontSize = 11.sp,
                    color = MaterialTheme.colorScheme.onSurfaceVariant, modifier = Modifier.weight(1f))
                if (s != null && !enCours) TextButton(onClick = { Moteur.regenerer(c) }) { Text("Refaire", fontSize = 12.sp) }
            }
        }
    }
}

/** Ouvre l'appli Teams sur la discussion (lien profond vers le dernier message), sinon l'appli seule. */
internal fun ouvrirTeams(ctx: android.content.Context, conversation: String, dernierMessage: String?) {
    val paquet = "com.microsoft.teams"
    if (dernierMessage != null && conversation.isNotEmpty()) {
        val lien = android.net.Uri.parse("https://teams.microsoft.com/l/message/" + android.net.Uri.encode(conversation) + "/" +
            android.net.Uri.encode(dernierMessage) + "?context=" + android.net.Uri.encode("{\"contextType\":\"chat\"}"))
        val i = android.content.Intent(android.content.Intent.ACTION_VIEW, lien).setPackage(paquet)
            .addFlags(android.content.Intent.FLAG_ACTIVITY_NEW_TASK)
        if (runCatching { ctx.startActivity(i) }.isSuccess) return
    }
    val i = ctx.packageManager.getLaunchIntentForPackage(paquet)
        ?: android.content.Intent(android.content.Intent.ACTION_VIEW, android.net.Uri.parse("https://teams.microsoft.com"))
    runCatching { ctx.startActivity(i.addFlags(android.content.Intent.FLAG_ACTIVITY_NEW_TASK)) }
}

/** Moyens d'appeler ce contact : l'appel se fait dans l'appli concernée (Messagerie ne passe pas d'appel). */
private fun moyensAppel(c: Conversation): List<Pair<String, String>> {
    val l = ArrayList<Pair<String, String>>()
    // Numéro : identifiant WhatsApp (numéro@s.whatsapp.net) ou nom de la conversation s'il ressemble à un numéro
    val tel = Moteur.numeroTelephone(c)?.filter { it.isDigit() || it == '+' }?.takeIf { it.count(Char::isDigit) >= 6 }
    // wa.me demande le numéro international : seulement l'identifiant WhatsApp ou un numéro en +
    val numero = c.jid.substringBefore('@').substringBefore(':').takeIf { c.source == Source.WHATSAPP && c.jid.endsWith("@s.whatsapp.net") }
        ?: tel?.takeIf { it.startsWith("+") }?.trimStart('+')
    // Appel par le téléphone en premier : ouvre le composeur, rien n'est composé automatiquement
    if (tel != null) l += "Appel téléphonique ($tel)" to "tel:$tel"
    when (c.source) {
        Source.WHATSAPP -> if (numero != null) l += "Appel WhatsApp (vidéo ou audio)" to "https://wa.me/$numero" else l += "Ouvrir WhatsApp" to "appli:com.whatsapp"
        Source.TELEGRAM -> l += "Appel Telegram (ouvrir l'appli)" to "appli:org.telegram.messenger"
        Source.TEAMS -> l += "Appel Teams (ouvrir la discussion)" to "teams:${c.jid}"
        Source.LINKEDIN -> l += "Ouvrir LinkedIn" to "appli:com.linkedin.android"
        Source.SIGNAL -> l += "Appel Signal (ouvrir l'appli)" to "appli:org.thoughtcrime.securesms"
        Source.ELEMENT -> l += "Appel Element (ouvrir l'appli)" to "appli:im.vector.app"
        else -> {}
    }
    l += "Nouvelle visio Google Meet" to "https://meet.google.com/new"
    return l
}

private fun lancerAppel(ctx: Context, lien: String) {
    val nt = android.content.Intent.FLAG_ACTIVITY_NEW_TASK
    when {
        lien.startsWith("appli:") -> {
            val i = ctx.packageManager.getLaunchIntentForPackage(lien.removePrefix("appli:"))
            if (i == null) android.widget.Toast.makeText(ctx, "Appli non installée", android.widget.Toast.LENGTH_SHORT).show()
            else runCatching { ctx.startActivity(i.addFlags(nt)) }
        }
        lien.startsWith("teams:") -> ouvrirTeams(ctx, lien.removePrefix("teams:"), null)
        lien.startsWith("tel:") -> runCatching { ctx.startActivity(android.content.Intent(android.content.Intent.ACTION_DIAL, android.net.Uri.parse(lien)).addFlags(nt)) }
        else -> runCatching { ctx.startActivity(android.content.Intent(android.content.Intent.ACTION_VIEW, android.net.Uri.parse(lien)).addFlags(nt)) }
    }
}

// Liens avec http(s):// ou www., et aussi sans schéma (« my.dpd.fr/47yabsol2 ») quand le domaine finit par une extension connue
private val LIEN = Regex("""(?i)(?<![@\w.\-/])((?:https?://|www\.)[^\s<>"']*[^\s<>"'.,;:!?)\]}]|(?:[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?\.)+(?:fr|com|net|org|eu|be|ch|io|co|me|app|info|biz|de|uk|es|it|nl|lu|ca|us|ly|gl|gle|link|page|dev|xyz|shop|store|online|site|tv|re|mq|gp|pf|nc)\b(?::\d+)?(?:/[^\s<>"']*[^\s<>"'.,;:!?)\]}])?/?)""")

/** Adresse complète d'un lien trouvé dans le texte (https:// ajouté s'il manque). */
private fun urlComplete(brut: String) = if (Regex("(?i)^https?://").containsMatchIn(brut)) brut else "https://$brut"

/** Texte affiché d'un message, ses liens et ses passages stylés. */
private class TexteMessage(val texte: String, val liens: List<fr.messagerie.unifiee.Liens.Lien>,
                           val passages: List<fr.messagerie.unifiee.MiseEnForme.Passage>)

/**
 * Lit le texte d'un message : HTML reçu (liens <a href> et styles) s'il y en a, sinon le texte brut
 * dont les liens Markdown [texte](adresse) n'affichent que le texte ; puis les adresses écrites en clair.
 */
private fun analyserTexte(brut: String, html: String?): TexteMessage {
    val lu = html?.let { fr.messagerie.unifiee.MiseEnForme.lire(it) }
    val (texte, explicites) = if (lu != null) lu.texte to lu.liens else fr.messagerie.unifiee.Liens.markdown(brut)
    val liens = ArrayList(explicites.map { if (Regex("(?i)^(https?|mailto|tel|geo):").containsMatchIn(it.url)) it else it.copy(url = urlComplete(it.url)) })
    for (r in LIEN.findAll(texte)) {
        val d = r.range.first; val f = r.range.last + 1
        if (explicites.none { d < it.fin && f > it.debut }) liens += fr.messagerie.unifiee.Liens.Lien(d, f, urlComplete(r.value))
    }
    liens.sortBy { it.debut }
    return TexteMessage(texte, liens, lu?.passages.orEmpty())
}

/** Ouvre une adresse : appel Jitsi ou lien Telegram dans l'appli, sinon l'appli qui la gère (navigateur, LinkedIn…). */
private fun ouvrirUrl(ctx: Context, url: String) {
    // Lien Telegram (t.me…) : ouvert dans Messagerie (réglage de la page Telegram), sinon dans l'appli Telegram
    if (fr.messagerie.unifiee.LiensTelegram.prendre(ctx, url)) return
    val uri = android.net.Uri.parse(url)
    val hote = uri.host
    if (hote != null && (hote == "meet.jit.si" || hote == runCatching { android.net.Uri.parse(Moteur.cfg.jitsi).host }.getOrNull())) {
        fr.messagerie.unifiee.AppelJitsi.ouvrir(Moteur.app, url); return
    }
    val i = android.content.Intent(android.content.Intent.ACTION_VIEW, uri)
        .addCategory(android.content.Intent.CATEGORY_BROWSABLE)
    if (ctx !is android.app.Activity) i.addFlags(android.content.Intent.FLAG_ACTIVITY_NEW_TASK)
    runCatching { ctx.startActivity(i) }.onFailure {
        android.widget.Toast.makeText(ctx, "Aucune appli pour ouvrir ce lien", android.widget.Toast.LENGTH_SHORT).show()
    }
}

/** Style Compose d'un passage mis en forme (bulles et aperçu dans la saisie). */
private fun styleDe(s: fr.messagerie.unifiee.MiseEnForme.Style, couleur: Color): androidx.compose.ui.text.SpanStyle = when (s) {
    fr.messagerie.unifiee.MiseEnForme.Style.GRAS -> androidx.compose.ui.text.SpanStyle(fontWeight = FontWeight.Bold)
    fr.messagerie.unifiee.MiseEnForme.Style.ITALIQUE -> androidx.compose.ui.text.SpanStyle(fontStyle = FontStyle.Italic)
    fr.messagerie.unifiee.MiseEnForme.Style.SOULIGNE -> androidx.compose.ui.text.SpanStyle(textDecoration = androidx.compose.ui.text.style.TextDecoration.Underline)
    fr.messagerie.unifiee.MiseEnForme.Style.BARRE -> androidx.compose.ui.text.SpanStyle(textDecoration = androidx.compose.ui.text.style.TextDecoration.LineThrough)
    fr.messagerie.unifiee.MiseEnForme.Style.CODE -> androidx.compose.ui.text.SpanStyle(fontFamily = androidx.compose.ui.text.font.FontFamily.Monospace,
        background = couleur.copy(alpha = 0.12f))
    fr.messagerie.unifiee.MiseEnForme.Style.CITATION -> androidx.compose.ui.text.SpanStyle(fontStyle = FontStyle.Italic, color = couleur.copy(alpha = 0.75f))
    fr.messagerie.unifiee.MiseEnForme.Style.MASQUE -> androidx.compose.ui.text.SpanStyle(background = couleur.copy(alpha = 0.18f))
}

/**
 * Barre de mise en forme au-dessus de la saisie : chaque bouton entoure le texte sélectionné de ses marques
 * (ou les retire), ou les place au curseur. Seules les mises en forme que la messagerie affiche sont proposées.
 */
@Composable
private fun BarreMiseEnForme(actions: List<fr.messagerie.unifiee.MiseEnForme.Action>, teinte: Color, onFermer: () -> Unit,
                             onAction: (fr.messagerie.unifiee.MiseEnForme.Action) -> Unit) {
    Surface(shape = RoundedCornerShape(16.dp), color = MaterialTheme.colorScheme.surfaceContainerHigh,
        modifier = Modifier.fillMaxWidth().padding(bottom = 6.dp)) {
        Row(Modifier.horizontalScroll(rememberScrollState()).padding(horizontal = 2.dp), verticalAlignment = Alignment.CenterVertically) {
            for (a in actions) {
                val icone = when (a) {
                    fr.messagerie.unifiee.MiseEnForme.Action.GRAS -> Icons.Outlined.FormatBold
                    fr.messagerie.unifiee.MiseEnForme.Action.ITALIQUE -> Icons.Outlined.FormatItalic
                    fr.messagerie.unifiee.MiseEnForme.Action.SOULIGNE -> Icons.Outlined.FormatUnderlined
                    fr.messagerie.unifiee.MiseEnForme.Action.BARRE -> Icons.Outlined.FormatStrikethrough
                    fr.messagerie.unifiee.MiseEnForme.Action.MASQUE -> Icons.Outlined.VisibilityOff
                    fr.messagerie.unifiee.MiseEnForme.Action.CODE -> Icons.Outlined.Code
                    fr.messagerie.unifiee.MiseEnForme.Action.BLOC -> Icons.Outlined.DataObject
                    fr.messagerie.unifiee.MiseEnForme.Action.CITATION -> Icons.Outlined.FormatQuote
                    fr.messagerie.unifiee.MiseEnForme.Action.PUCES -> Icons.AutoMirrored.Outlined.FormatListBulleted
                    fr.messagerie.unifiee.MiseEnForme.Action.NUMEROS -> Icons.Outlined.FormatListNumbered
                    fr.messagerie.unifiee.MiseEnForme.Action.LIEN -> Icons.Outlined.Link
                }
                IconButton(onClick = { onAction(a) }) { Icon(icone, a.libelle, tint = MaterialTheme.colorScheme.onSurface) }
            }
            IconButton(onClick = onFermer) { Icon(Icons.Outlined.Close, "Fermer la mise en forme", tint = teinte) }
        }
    }
}

/** Texte avec ses styles et ses liens cliquables (soulignés). */
private fun texteAvecLiens(t: TexteMessage, couleur: Color, ctx: Context, masquesVisibles: Boolean = true,
                           reveler: () -> Unit = {}): androidx.compose.ui.text.AnnotatedString =
    androidx.compose.ui.text.buildAnnotatedString {
        append(t.texte)
        for (p in t.passages) {
            if (p.fin > t.texte.length) continue
            // Texte masqué : caché sous un pavé jusqu'au toucher
            if (p.style == fr.messagerie.unifiee.MiseEnForme.Style.MASQUE && !masquesVisibles) {
                addStyle(androidx.compose.ui.text.SpanStyle(color = Color.Transparent, background = couleur.copy(alpha = 0.45f)), p.debut, p.fin)
                addLink(androidx.compose.ui.text.LinkAnnotation.Clickable("masque") { reveler() }, p.debut, p.fin)
            } else addStyle(styleDe(p.style, couleur), p.debut, p.fin)
        }
        val styleLien = androidx.compose.ui.text.TextLinkStyles(androidx.compose.ui.text.SpanStyle(color = couleur,
            textDecoration = androidx.compose.ui.text.style.TextDecoration.Underline))
        for (l in t.liens) {
            if (l.fin > t.texte.length || l.fin <= l.debut) continue
            addLink(androidx.compose.ui.text.LinkAnnotation.Clickable(l.url, styleLien) { ouvrirUrl(ctx, l.url) }, l.debut, l.fin)
        }
    }

/** Pièce jointe en attente d'envoi ; [contact] = nom et numéros quand c'est une fiche contact. */
private class PieceJointe(val octets: ByteArray, val mime: String, val nom: String, val contact: String? = null)

private val LocalContactConnu = androidx.compose.runtime.compositionLocalOf { false }

/** Carte d'aperçu d'un lien sous le texte de la bulle ; rien ne s'affiche si la page ne donne ni titre ni image. */
@Composable
private fun ApercuLien(url: String, moi: Boolean, couleur: Color, auto: Boolean) {
    var demande by remember(url) { mutableStateOf(auto) }
    var essaye by remember(url) { mutableStateOf(false) }
    val apercu by androidx.compose.runtime.produceState(fr.messagerie.unifiee.ApercusLiens.enCache(url), url, demande) {
        if (value == null && demande) {
            value = kotlinx.coroutines.withContext(kotlinx.coroutines.Dispatchers.IO) { fr.messagerie.unifiee.ApercusLiens.charger(url) }
            essaye = true
        }
    }
    val site = remember(url) { runCatching { android.net.Uri.parse(url).host?.removePrefix("www.") }.getOrNull() ?: url }
    val a = apercu
    val ctx = LocalContext.current
    if (a == null) {
        // Domaine bien lisible (repérer un faux site) ; premier appui = charger l'aperçu, ensuite (ou sans aperçu) = ouvrir le lien
        Row(Modifier.padding(top = 6.dp).clip(RoundedCornerShape(10.dp)).background(if (moi) Color.White.copy(alpha = 0.16f) else MaterialTheme.colorScheme.surface)
            .clickable { if (!demande) demande = true else ouvrirUrl(ctx, url) }.padding(horizontal = 10.dp, vertical = 6.dp),
            verticalAlignment = Alignment.CenterVertically) {
            Text("🔗 ", fontSize = 12.sp)
            Text(site, color = couleur, fontWeight = FontWeight.Bold, fontSize = 13.sp, maxLines = 1, overflow = TextOverflow.Ellipsis,
                modifier = Modifier.weight(1f, fill = false))
            Text(when { !demande -> "  · Aperçu"; essaye -> "  · pas d'aperçu"; else -> "  · …" }, color = couleur.copy(alpha = 0.7f), fontSize = 12.sp)
        }
        return
    }
    val fond = if (moi) Color.White.copy(alpha = 0.16f) else MaterialTheme.colorScheme.surface
    Column(Modifier.padding(top = 8.dp).widthIn(max = 276.dp).clip(RoundedCornerShape(12.dp)).background(fond)
        .clickable { ouvrirUrl(ctx, url) }) {
        a.image?.let {
            coil3.compose.AsyncImage(model = it, contentDescription = null, contentScale = androidx.compose.ui.layout.ContentScale.Crop,
                modifier = Modifier.fillMaxWidth().height(140.dp))
        }
        Column(Modifier.padding(horizontal = 10.dp, vertical = 8.dp)) {
            a.titre?.let { Text(it, color = couleur, fontWeight = FontWeight.SemiBold, fontSize = 14.sp, maxLines = 2, overflow = TextOverflow.Ellipsis) }
            a.description?.let { Text(it, color = couleur.copy(alpha = 0.8f), fontSize = 12.sp, maxLines = 3, overflow = TextOverflow.Ellipsis) }
            Text(a.site, color = couleur.copy(alpha = 0.6f), fontSize = 11.sp, maxLines = 1)
        }
    }
}

/** Bandeau anti-spam en haut d'une conversation suspecte : raisons, puis « Spam » / « Pas spam » (qui apprennent). */
@Composable
private fun AlerteSpam(v: fr.messagerie.unifiee.Spam.Verdict, marquer: (Boolean) -> Unit) {
    val rouge = v.estSpam
    val fond = if (rouge) Color(0xFFFDE2E1) else Color(0xFFFDEEDC)
    val texte = if (rouge) Color(0xFF8A1C1C) else Color(0xFF7A3A08)
    Column(Modifier.fillMaxWidth().padding(horizontal = 12.dp, vertical = 6.dp).background(fond, RoundedCornerShape(14.dp)).padding(12.dp)) {
        Text(if (v.manuel) "⚠️ Vous avez marqué cette conversation comme spam"
            else if (rouge) "⚠️ Spam probable (risque ${v.score} %)" else "⚠️ Message à vérifier (risque ${v.score} %)",
            color = texte, fontWeight = FontWeight.SemiBold, fontSize = 14.sp)
        if (v.raisons.isNotEmpty()) Text(v.raisons.joinToString(" · ").replaceFirstChar { it.uppercase() }, color = texte, fontSize = 12.sp,
            modifier = Modifier.padding(top = 2.dp))
        if (!v.manuel) Text("N'ouvrez pas le lien et ne donnez aucune information si vous avez un doute.", color = texte.copy(alpha = 0.85f), fontSize = 12.sp,
            modifier = Modifier.padding(top = 2.dp))
        Row(Modifier.padding(top = 4.dp), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            if (!v.estSpam || !v.manuel) TextButton(onClick = { marquer(true) }) { Text("C'est un spam", color = texte, fontWeight = FontWeight.SemiBold) }
            TextButton(onClick = { marquer(false) }) { Text("Ce n'est pas un spam", color = texte) }
        }
    }
}

/**
 * Texte du message sélectionnable : appui long sur un mot puis poignées pour choisir la partie à copier.
 * Les blocs de code (entre ```) sont en police à chasse fixe, défilables, avec leur propre bouton « Copier le code ».
 */
@Composable
private fun DialogueSelectionTexte(texte: String, fermer: () -> Unit) {
    val ctx = LocalContext.current
    val cs = MaterialTheme.colorScheme
    // Découpage en morceaux : texte normal / bloc de code
    val morceaux = remember(texte) {
        val res = ArrayList<Pair<Boolean, String>>()
        var reste = texte
        val bloc = Regex("```[a-zA-Z0-9_+-]*\\n?([\\s\\S]*?)```")
        var debut = 0
        bloc.findAll(texte).forEach { r ->
            if (r.range.first > debut) res += false to texte.substring(debut, r.range.first).trim('\n')
            res += true to r.groupValues[1].trimEnd('\n')
            debut = r.range.last + 1
        }
        if (debut < texte.length) res += false to texte.substring(debut).trim('\n')
        res.filter { it.second.isNotBlank() }.ifEmpty { listOf(false to reste) }
    }
    androidx.compose.ui.window.Dialog(onDismissRequest = fermer,
        properties = androidx.compose.ui.window.DialogProperties(usePlatformDefaultWidth = false)) {
        Surface(shape = RoundedCornerShape(24.dp), color = cs.surfaceContainerHigh,
            modifier = Modifier.fillMaxWidth().padding(16.dp).heightIn(max = 600.dp)) {
            Column(Modifier.padding(20.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
                Text("Copier une partie", fontSize = 20.sp, fontWeight = FontWeight.SemiBold)
                Text("Appui long sur un mot, ajustez avec les poignées, puis « Copier ».", fontSize = 13.sp, color = cs.onSurfaceVariant)
                Column(Modifier.weight(1f, fill = false).verticalScroll(rememberScrollState()), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                    morceaux.forEach { (code, t) ->
                        if (!code) androidx.compose.foundation.text.selection.SelectionContainer {
                            Text(t, fontSize = 16.sp, lineHeight = 22.sp)
                        } else Column(Modifier.fillMaxWidth().background(cs.surfaceContainerLowest, RoundedCornerShape(12.dp))
                            .border(1.dp, cs.outlineVariant, RoundedCornerShape(12.dp))) {
                            Row(Modifier.fillMaxWidth().padding(start = 12.dp), verticalAlignment = Alignment.CenterVertically) {
                                Text("Code", fontSize = 12.sp, color = cs.onSurfaceVariant, modifier = Modifier.weight(1f))
                                TextButton(onClick = { copier(ctx, t) }) {
                                    Icon(Icons.Outlined.ContentCopy, null, Modifier.size(16.dp)); Spacer(Modifier.width(6.dp)); Text("Copier le code")
                                }
                            }
                            androidx.compose.foundation.text.selection.SelectionContainer {
                                Text(t, fontSize = 13.sp, lineHeight = 18.sp, fontFamily = androidx.compose.ui.text.font.FontFamily.Monospace, softWrap = false,
                                    modifier = Modifier.horizontalScroll(rememberScrollState()).padding(start = 12.dp, end = 12.dp, bottom = 12.dp))
                            }
                        }
                    }
                }
                Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.End) {
                    TextButton(onClick = { copier(ctx, texte); fermer() }) { Text("Tout copier") }
                    TextButton(onClick = fermer) { Text("Fermer") }
                }
            }
        }
    }
}


/** Bloc du message cité en haut d'une réponse reçue ou envoyée. */
@Composable
private fun Citation(cle: String, moi: Boolean, couleur: Color, c: Conversation, aller: () -> Unit) {
    val cite by androidx.compose.runtime.produceState<Message?>(null, cle) {
        value = kotlinx.coroutines.withContext(kotlinx.coroutines.Dispatchers.IO) { Moteur.archive.messageParCle(cle) }
    }
    val accent = if (moi) Color.White else c.source.teinte()
    Row(
        Modifier.padding(bottom = 6.dp).widthIn(min = 120.dp).clip(RoundedCornerShape(8.dp))
            .background(couleur.copy(alpha = 0.10f)).clickable { aller() },
    ) {
        Box(Modifier.width(3.dp).height(42.dp).background(accent))
        Column(Modifier.padding(horizontal = 8.dp, vertical = 4.dp)) {
            Text(cite?.auteur ?: "Message", fontSize = 12.sp, fontWeight = FontWeight.SemiBold, color = accent, maxLines = 1)
            Text(cite?.let { apercuMessage(it) } ?: "Message plus ancien", fontSize = 13.sp, color = couleur.copy(alpha = 0.85f),
                maxLines = 2, overflow = TextOverflow.Ellipsis)
        }
    }
}


/** Sondage : question, réponses avec le nombre de votes ; toucher une réponse vote (seulement sur votre appui). */
@Composable
private fun CarteSondage(s: fr.messagerie.unifiee.Sondage, votes: List<fr.messagerie.unifiee.Vote>, couleur: Color, peutVoter: Boolean,
                         voter: (List<String>) -> Unit) {
    val mesChoix = votes.firstOrNull { it.deMoi }?.choix.orEmpty()
    var aConfirmer by remember { mutableStateOf<List<String>?>(null) }
    var voirVotants by remember { mutableStateOf(false) }
    val total = votes.count { it.choix.isNotEmpty() }
    Column(Modifier.widthIn(min = 220.dp, max = 280.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
        Text("📊 " + s.question, color = couleur, fontWeight = FontWeight.SemiBold)
        Text(if (s.max > 1) "Plusieurs réponses possibles" else "Une seule réponse", fontSize = 11.sp, color = couleur.copy(alpha = 0.7f))
        s.reponses.forEach { (id, texte) ->
            val n = votes.count { id in it.choix }
            val choisi = id in mesChoix
            val part = if (total > 0) n.toFloat() / total else 0f
            Box(
                Modifier.fillMaxWidth().clip(RoundedCornerShape(10.dp)).background(couleur.copy(alpha = 0.08f))
                    .border(1.dp, if (choisi) couleur else couleur.copy(alpha = 0.25f), RoundedCornerShape(10.dp))
                    .clickable(enabled = peutVoter) {
                        aConfirmer = if (s.max > 1) (if (choisi) mesChoix - id else (mesChoix + id).takeLast(s.max)) else listOf(id)
                    },
            ) {
                Box(Modifier.matchParentSize()) { Box(Modifier.fillMaxHeight().fillMaxWidth(part).background(couleur.copy(alpha = 0.16f))) }
                Row(Modifier.padding(horizontal = 10.dp, vertical = 8.dp), verticalAlignment = Alignment.CenterVertically) {
                    Text(if (choisi) "✓ " else "", color = couleur, fontWeight = FontWeight.Bold)
                    Text(texte, color = couleur, modifier = Modifier.weight(1f))
                    Text("$n", color = couleur, fontWeight = FontWeight.SemiBold)
                }
            }
        }
        Text("$total vote" + (if (total > 1) "s" else "") + (if (total > 0) " · voir qui" else "") +
            (if (!peutVoter) " · vote impossible d'ici" else ""), fontSize = 11.sp, color = couleur.copy(alpha = 0.75f),
            modifier = Modifier.clickable(enabled = total > 0) { voirVotants = true })
    }
    aConfirmer?.let { choix ->
        AlertDialog(
            onDismissRequest = { aConfirmer = null },
            title = { Text(if (choix.isEmpty()) "Retirer votre vote ?" else "Voter ?") },
            text = { Text(if (choix.isEmpty()) "Votre vote sera retiré du sondage."
                else "Votre vote (" + choix.mapNotNull { id -> s.reponses.firstOrNull { it.first == id }?.second }.joinToString(", ") + ") sera visible par les participants.") },
            confirmButton = { TextButton(onClick = { aConfirmer = null; voter(choix) }) { Text(if (choix.isEmpty()) "Retirer" else "Voter") } },
            dismissButton = { TextButton(onClick = { aConfirmer = null }) { Text("Annuler") } },
        )
    }
    if (voirVotants) AlertDialog(
        onDismissRequest = { voirVotants = false },
        title = { Text("Votes") },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                s.reponses.forEach { (id, texte) ->
                    val qui = votes.filter { id in it.choix }.map { it.auteur }
                    Text(texte + " (" + qui.size + ")", fontWeight = FontWeight.SemiBold)
                    if (qui.isNotEmpty()) Text(qui.joinToString(", "), fontSize = 13.sp)
                }
            }
        },
        confirmButton = { TextButton(onClick = { voirVotants = false }) { Text("Fermer") } },
    )
}

/** Bandeaux en haut de la conversation : message épinglé (le plus récent) et messages éphémères. */
@Composable
private fun BandeauSalon(infos: Moteur.InfosSalon?, historique: List<Message>, c: Conversation, aller: (String) -> Unit) {
    if (infos == null) return
    val cs = MaterialTheme.colorScheme
    infos.ephemere?.let { ms ->
        val duree = when {
            ms >= 86_400_000L * 7 && ms % (86_400_000L * 7) == 0L -> "${ms / (86_400_000L * 7)} semaine" + if (ms / (86_400_000L * 7) > 1) "s" else ""
            ms >= 86_400_000L -> "${ms / 86_400_000L} jour" + if (ms / 86_400_000L > 1) "s" else ""
            ms >= 3_600_000L -> "${ms / 3_600_000L} h"
            ms >= 60_000L -> "${ms / 60_000L} min"
            else -> "${ms / 1000} s"
        }
        Row(Modifier.fillMaxWidth().background(cs.surfaceContainerLow).padding(horizontal = 16.dp, vertical = 6.dp),
            verticalAlignment = Alignment.CenterVertically) {
            Icon(Icons.Outlined.Timer, null, tint = c.source.teinte(), modifier = Modifier.size(16.dp))
            Spacer(Modifier.width(8.dp))
            Text("Messages éphémères : effacés après $duree" + (if (infos.apresLecture) " (après lecture)" else ""),
                fontSize = 12.sp, color = cs.onSurfaceVariant)
        }
    }
    val cle = infos.epingles.lastOrNull() ?: return
    val m by androidx.compose.runtime.produceState(historique.firstOrNull { it.cle == cle }, cle) {
        if (value == null) value = kotlinx.coroutines.withContext(kotlinx.coroutines.Dispatchers.IO) { Moteur.archive.messageParCle(cle) }
    }
    Row(Modifier.fillMaxWidth().background(cs.surfaceContainerLow).clickable { aller(cle) }.padding(horizontal = 16.dp, vertical = 8.dp),
        verticalAlignment = Alignment.CenterVertically) {
        Icon(Icons.Outlined.PushPin, null, tint = c.source.teinte(), modifier = Modifier.size(18.dp))
        Spacer(Modifier.width(10.dp))
        Column(Modifier.weight(1f)) {
            Text(if (infos.epingles.size > 1) "${infos.epingles.size} messages épinglés" else "Message épinglé",
                fontSize = 12.sp, fontWeight = FontWeight.SemiBold, color = c.source.teinte())
            Text(m?.let { (if (it.deMoi) "Vous : " else if (c.estGroupe || c.estStatuts) it.auteur + " : " else "") + apercuMessage(it) } ?: "Message plus ancien",
                fontSize = 13.sp, maxLines = 1, overflow = TextOverflow.Ellipsis)
        }
    }
}

/** Messages favoris de la conversation (gardés sur ce téléphone). */
@Composable
private fun DialogueFavoris(c: Conversation, fermer: () -> Unit, aller: (String) -> Unit) {
    val liste by androidx.compose.runtime.produceState<List<Message>?>(null, c.cle) {
        value = kotlinx.coroutines.withContext(kotlinx.coroutines.Dispatchers.IO) { Moteur.archive.favoris(c.cle) }
    }
    AlertDialog(
        onDismissRequest = fermer,
        title = { Text("Messages favoris") },
        text = {
            val l = liste
            when {
                l == null -> CircularProgressIndicator(Modifier.size(24.dp))
                l.isEmpty() -> Text("Aucun favori. Appui long sur un message > Ajouter aux favoris.")
                else -> Column(Modifier.heightIn(max = 420.dp).verticalScroll(rememberScrollState()), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    l.forEach { m ->
                        Column(Modifier.fillMaxWidth().clip(RoundedCornerShape(10.dp)).background(MaterialTheme.colorScheme.surfaceContainerHigh)
                            .clickable { aller(m.cle) }.padding(10.dp)) {
                            Text(m.auteur + " · " + jourComplet(m.date), fontSize = 12.sp, fontWeight = FontWeight.SemiBold, color = c.source.teinte())
                            Text(apercuMessage(m), maxLines = 3, overflow = TextOverflow.Ellipsis)
                        }
                    }
                }
            }
        },
        confirmButton = { TextButton(onClick = fermer) { Text("Fermer") } },
    )
}


/** Choix de l'heure d'un envoi programmé : raccourcis, ou date et heure au choix. */
@Composable
private fun DialogueHeure(fermer: () -> Unit, choisir: (Long) -> Unit) {
    val ctx = LocalContext.current
    fun a(jours: Int, h: Int, m: Int = 0): Long = java.util.Calendar.getInstance().apply {
        add(java.util.Calendar.DAY_OF_YEAR, jours); set(java.util.Calendar.HOUR_OF_DAY, h); set(java.util.Calendar.MINUTE, m)
        set(java.util.Calendar.SECOND, 0); set(java.util.Calendar.MILLISECOND, 0)
    }.timeInMillis
    val maintenant = System.currentTimeMillis()
    val choix = listOfNotNull(
        "Dans 1 heure" to maintenant + 3_600_000L,
        ("Ce soir à 19 h" to a(0, 19)).takeIf { it.second > maintenant + 600_000 },
        "Demain à 8 h" to a(1, 8),
        "Demain à 9 h" to a(1, 9),
        "Lundi à 9 h" to java.util.Calendar.getInstance().apply {
            set(java.util.Calendar.HOUR_OF_DAY, 9); set(java.util.Calendar.MINUTE, 0); set(java.util.Calendar.SECOND, 0)
            do add(java.util.Calendar.DAY_OF_YEAR, 1) while (get(java.util.Calendar.DAY_OF_WEEK) != java.util.Calendar.MONDAY)
        }.timeInMillis,
    )
    AlertDialog(
        onDismissRequest = fermer,
        title = { Text("Envoyer plus tard") },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
                Text("L'appli enverra le message elle-même à l'heure choisie (téléphone allumé et connecté). Annulable jusque-là.",
                    fontSize = 13.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
                choix.forEach { (libelle, quand) ->
                    TextButton(onClick = { choisir(quand) }, modifier = Modifier.fillMaxWidth()) {
                        Text(libelle, modifier = Modifier.weight(1f)); Text(jourComplet(quand).take(20) + " " + heure(quand), fontSize = 12.sp)
                    }
                }
                TextButton(onClick = {
                    val cal = java.util.Calendar.getInstance()
                    android.app.DatePickerDialog(ctx, { _, an, mois, jour ->
                        android.app.TimePickerDialog(ctx, { _, h, mn ->
                            val q = java.util.Calendar.getInstance().apply { set(an, mois, jour, h, mn, 0); set(java.util.Calendar.MILLISECOND, 0) }.timeInMillis
                            if (q > System.currentTimeMillis() + 60_000) choisir(q) else fermer()
                        }, cal.get(java.util.Calendar.HOUR_OF_DAY), cal.get(java.util.Calendar.MINUTE), true).show()
                    }, cal.get(java.util.Calendar.YEAR), cal.get(java.util.Calendar.MONTH), cal.get(java.util.Calendar.DAY_OF_MONTH)).apply {
                        datePicker.minDate = System.currentTimeMillis() - 1000
                    }.show()
                }, modifier = Modifier.fillMaxWidth()) { Text("Choisir la date et l'heure…") }
            }
        },
        confirmButton = { TextButton(onClick = fermer) { Text("Annuler") } },
    )
}

/** Petit titre qui sépare les groupes d'actions de la feuille d'appui long. */
@Composable
private fun TitreGroupeActions(titre: String) {
    HorizontalDivider(Modifier.padding(top = 6.dp))
    Text(titre, style = MaterialTheme.typography.labelLarge, color = MaterialTheme.colorScheme.onSurfaceVariant,
        modifier = Modifier.padding(start = 20.dp, top = 10.dp, bottom = 2.dp))
}

/** Bouton de la barre de sélection : icône + libellé, zone de toucher ≥ 44 dp. */
@Composable
private fun ActionSelection(icone: androidx.compose.ui.graphics.vector.ImageVector, libelle: String, actif: Boolean, clic: () -> Unit) {
    val couleur = if (actif) MaterialTheme.colorScheme.onSurface else MaterialTheme.colorScheme.onSurface.copy(alpha = 0.38f)
    Column(
        Modifier.clip(RoundedCornerShape(12.dp)).clickable(enabled = actif, onClick = clic)
            .widthIn(min = 64.dp).heightIn(min = 52.dp).padding(horizontal = 8.dp, vertical = 6.dp),
        horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.Center,
    ) {
        Icon(icone, null, tint = couleur)
        Spacer(Modifier.size(2.dp))
        Text(libelle, fontSize = 12.sp, color = couleur, maxLines = 1)
    }
}

/** Accusé d'un message envoyé, dessiné à la façon de la messagerie (coches ou cercles). */
@Composable
private fun Accuse(st: StyleConv, lu: Boolean, recu: Boolean, gris: Color) {
    val texte = when { lu -> "Lu"; recu -> "Distribué"; else -> "Envoyé" }
    if (st.accuses == Accuses.CERCLES) Row(Modifier.semantics { contentDescription = texte }) {
        val icone = if (lu) Icons.Filled.CheckCircle else Icons.Outlined.CheckCircle
        Icon(icone, null, tint = gris, modifier = Modifier.size(13.dp))
        if (recu) Icon(icone, null, tint = gris, modifier = Modifier.offset(x = (-4).dp).size(13.dp))
    } else Text(if (recu) "✓✓" else "✓", fontSize = 11.sp, fontWeight = FontWeight.Bold,
        color = if (lu) st.luCouleur else gris,
        modifier = Modifier.semantics { contentDescription = texte })
}

/** Appui long façon Signal : réactions puis actions, dans une barre en bas de l'écran. */
@Composable
private fun BarreActionsMessage(m: Message, monEmoji: String?, teinte: Color, reagir: (String?) -> Unit, repondre: () -> Unit,
                                transferer: () -> Unit, copier: () -> Unit, supprimer: () -> Unit, plus: () -> Unit) {
    Surface(tonalElevation = 3.dp) {
        Column(Modifier.fillMaxWidth().navigationBarsPadding().padding(vertical = 4.dp)) {
            Row(Modifier.fillMaxWidth().padding(horizontal = 8.dp), horizontalArrangement = Arrangement.SpaceEvenly) {
                listOf("❤️", "👍", "👎", "😂", "😮", "😢").forEach { e ->
                    val choisi = monEmoji != null && cleEmoji(monEmoji) == cleEmoji(e)
                    Text(e, fontSize = 24.sp, modifier = Modifier.clip(CircleShape)
                        .background(if (choisi) teinte.copy(alpha = 0.2f) else Color.Transparent)
                        .clickable { reagir(if (choisi) null else e) }.padding(8.dp))
                }
            }
            Row(Modifier.fillMaxWidth().padding(horizontal = 8.dp), horizontalArrangement = Arrangement.SpaceEvenly) {
                ActionSelection(Icons.AutoMirrored.Outlined.Reply, "Répondre", true) { repondre() }
                ActionSelection(Icons.AutoMirrored.Outlined.Forward, "Transférer", true) { transferer() }
                ActionSelection(Icons.Outlined.ContentCopy, "Copier", m.texteUtile.isNotEmpty()) { copier() }
                ActionSelection(Icons.Outlined.DeleteOutline, "Supprimer", true) { supprimer() }
                ActionSelection(Icons.Outlined.MoreHoriz, "Plus", true) { plus() }
            }
        }
    }
}

/** Liste des lecteurs d'un message (accusés reçus des contacts), du plus récent au plus ancien, avec l'heure. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun FeuilleLecteurs(lecteurs: List<fr.messagerie.unifiee.LuPar>, fermer: () -> Unit) {
    ModalBottomSheet(onDismissRequest = fermer) {
        Column(Modifier.fillMaxWidth().padding(bottom = 24.dp)) {
            Text(if (lecteurs.size > 1) "Lu par ${lecteurs.size} personnes" else "Lu par",
                fontWeight = FontWeight.SemiBold, fontSize = 17.sp, modifier = Modifier.padding(horizontal = 20.dp, vertical = 8.dp))
            LazyColumn(Modifier.heightIn(max = 480.dp)) {
                items(lecteurs, key = { it.id }) { l ->
                    Row(Modifier.fillMaxWidth().heightIn(min = 52.dp).padding(horizontal = 20.dp), verticalAlignment = Alignment.CenterVertically) {
                        PastilleAuteur(l.nom, 34.dp)
                        Spacer(Modifier.width(12.dp))
                        Text(l.nom, fontSize = 15.sp, maxLines = 1, overflow = TextOverflow.Ellipsis, modifier = Modifier.weight(1f))
                        Text(dateCourte(l.ts),
                            fontSize = 13.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
                    }
                }
            }
        }
    }
}

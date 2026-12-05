package fr.messagerie.unifiee

import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Paint
import android.graphics.Typeface
import androidx.core.content.pm.ShortcutInfoCompat
import androidx.core.content.pm.ShortcutManagerCompat
import androidx.core.graphics.drawable.IconCompat
import kotlinx.coroutines.flow.MutableStateFlow

/**
 * Non-lus par messagerie sur l'icône de l'appli : Android n'affiche qu'un seul chiffre sur l'icône,
 * donc chaque messagerie devient un raccourci (appui long sur l'icône) « WhatsApp · 3 non lus ».
 */
object Raccourcis {
    /** Filtre demandé par un raccourci ou une notification (lu par l'écran Liste). */
    val filtreDemande = MutableStateFlow<FiltreDemande?>(null)
    /** Appui sur une notification ou un widget « non lus » : résolu à l'ouverture de l'appli (voir MainActivity). */
    val nonLusDemandes = MutableStateFlow<NonLusDemandes?>(null)

    /** Appui sur une notification de message : la conversation s'ouvre sur ce message (conversation, message). */
    val messageDemande = MutableStateFlow<Pair<String, String>?>(null)

    /** Partage reçu d'une autre appli (menu Partager), en attente du choix de la conversation. */
    val partageEnAttente = MutableStateFlow<Partage?>(null)

    /**
     * Texte ou fichier partagé : rien ne part tout seul, la conversation choisie le reçoit dans son champ
     * de saisie ou son aperçu de pièce jointe, et l'envoi attend l'appui sur « Envoyer ».
     * cle = conversation déjà choisie (raccourci de partage direct, ou appui dans la liste).
     */
    data class Partage(val texte: String?, val fichier: android.net.Uri?, val nomFichier: String?, val cle: String?)

    /** Catégorie des raccourcis de conversation proposés en tête du menu Partager (voir res/xml/raccourcis.xml). */
    const val CATEGORIE_PARTAGE = "fr.messagerie.unifiee.PARTAGE"

    /** Conversation choisie pour le partage en attente. */
    fun cibler(cle: String) { partageEnAttente.value?.takeIf { it.cle == null }?.let { partageEnAttente.value = it.copy(cle = cle) } }

    /** Messagerie (null = toutes) et vue « Non lues » ou « Toutes » à afficher dans la liste. */
    data class FiltreDemande(val source: Source?, val nonLus: Boolean)
    /** Non-lus d'une messagerie (null = toutes) ; l'horodatage distingue deux appuis de suite. */
    data class NonLusDemandes(val source: Source?, val quand: Long = System.currentTimeMillis())

    /**
     * Intention « ouvrir les non-lus » : la conversation elle-même s'il n'y en a qu'une, sinon la liste
     * filtrée sur « Non lues » (et sur la messagerie). Calculé au moment de l'appui, pas à l'affichage de la notification.
     */
    fun intentionNonLus(ctx: Context, source: Source?): Intent =
        Intent(ctx, MainActivity::class.java).setAction("nonlus." + (source?.name ?: "tout"))
            .putExtra("nonlus", source?.name ?: "")
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP)
    private var dernier: String? = null
    private var derniersPartage: String? = null

    /** Republie tout (raccourcis de messagerie et de conversation) : Android les retire quand l'entrée d'icône change. */
    fun republier(ctx: Context) { dernier = null; derniersPartage = null; runCatching { mettreAJour(ctx, Moteur.etat.value) } }

    /**
     * Partage direct : les conversations où vous avez écrit le plus récemment deviennent des raccourcis
     * « conversation » ; Android les montre sur la première ligne du menu Partager, avant les applis.
     * Rien n'est envoyé sur le réseau.
     */
    private fun publierPartage(ctx: Context, e: Etat) {
        val convs = e.conversations.filter { it.source != Source.TEAMS && !it.estStatuts }
            .sortedWith(compareByDescending<Conversation> { c -> c.messages.lastOrNull { it.deMoi }?.date ?: 0L }.thenByDescending { it.derniere })
            .take(NB_PARTAGE)
        val signature = convs.joinToString { it.cle + "|" + it.nom }
        if (signature == derniersPartage) return
        derniersPartage = signature
        val gardes = convs.map { Bulles.idRaccourci(it) }.toSet() + Bulles.recents().map { it.id }
        val anciens = ShortcutManagerCompat.getDynamicShortcuts(ctx).map { it.id }.filter { it.startsWith("conv:") && it !in gardes }
        if (anciens.isNotEmpty()) ShortcutManagerCompat.removeDynamicShortcuts(ctx, anciens)
        convs.forEachIndexed { rang, c ->
            val id = Bulles.idRaccourci(c)
            val personne = androidx.core.app.Person.Builder().setName(c.nom.ifEmpty { "Conversation" }).setKey(c.cle).build()
            val r = ShortcutInfoCompat.Builder(ctx, id)
                .setShortLabel(c.nom.take(24).ifEmpty { "Conversation" })
                .setLongLabel(c.nom.ifEmpty { "Conversation" })
                .setIcon(IconCompat.createWithAdaptiveBitmap(Bulles.image(ctx, c, telecharger = false)))
                .setIntent(Intent(ctx, MainActivity::class.java).setAction(Intent.ACTION_VIEW).putExtra("cle", c.cle)
                    .addFlags(Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP))
                .setLongLived(true)
                .setLocusId(androidx.core.content.LocusIdCompat(id))
                .setPerson(personne)
                .setCategories(setOf(CATEGORIE_PARTAGE))
                .setRank(10 + rang)   // après les messageries dans l'appui long sur l'icône
                .build()
            ShortcutManagerCompat.pushDynamicShortcut(ctx, r)
        }
    }
    private const val NB_PARTAGE = 4

    fun mettreAJour(ctx: Context, e: Etat) {
        runCatching { publierPartage(ctx, e) }
        val presentes = Source.entries.filter { s -> e.conversations.any { it.source == s } }
        val comptes = presentes.associateWith { e.nombreMessagesNonLus(it) }
        val signature = comptes.entries.joinToString { "${it.key.id}=${it.value}" }
        if (signature == dernier) return   // rien de changé : on n'appelle pas le système
        dernier = signature
        // Place laissée aux raccourcis de conversation : sans eux, Android retire la bulle aussitôt
        val max = (ShortcutManagerCompat.getMaxShortcutCountPerActivity(ctx) - 3).coerceIn(1, 3)
        val liste = presentes.sortedByDescending { comptes[it] ?: 0 }.take(max).mapIndexed { rang, s ->
            val n = comptes[s] ?: 0
            ShortcutInfoCompat.Builder(ctx, "source.${s.name}")
                .setShortLabel(if (n > 0) "${s.id} · $n" else s.id)
                .setLongLabel(when (n) { 0 -> "${s.libelle} : tout est lu"; 1 -> "${s.libelle} : 1 non lu"; else -> "${s.libelle} : $n non lus" })
                .setIcon(IconCompat.createWithAdaptiveBitmap(pastille(s, n)))
                .setIntent(Intent(ctx, MainActivity::class.java).setAction(Intent.ACTION_VIEW)
                    .putExtra("source", s.name).addFlags(Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP))
                .setRank(rang)
                .build()
        }
        // Pas de setDynamicShortcuts : il effacerait les raccourcis de conversation, indispensables aux bulles
        runCatching {
            val gardes = liste.map { it.id }.toSet()
            val anciens = ShortcutManagerCompat.getDynamicShortcuts(ctx).map { it.id }.filter { it.startsWith("source.") && it !in gardes }
            if (anciens.isNotEmpty()) ShortcutManagerCompat.removeDynamicShortcuts(ctx, anciens)
            liste.forEach { ShortcutManagerCompat.pushDynamicShortcut(ctx, it) }
            // Les conversations en bulle repassent en dernier : ce sont les plus récentes, jamais évincées
            Bulles.recents().forEach { ShortcutManagerCompat.pushDynamicShortcut(ctx, it) }
        }
    }

    /** Icône ronde à la couleur de la messagerie, avec le nombre de non-lus (ou l'initiale). */
    private fun pastille(s: Source, n: Int): Bitmap {
        val t = 216   // icône adaptative : le contenu utile tient dans le cercle central
        val b = Bitmap.createBitmap(t, t, Bitmap.Config.ARGB_8888)
        val c = Canvas(b)
        c.drawColor(s.couleur.toInt())
        val p = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = android.graphics.Color.WHITE; textAlign = Paint.Align.CENTER
            typeface = Typeface.DEFAULT_BOLD
        }
        val texte = if (n > 0) (if (n > 99) "99+" else n.toString()) else s.id.take(1)
        p.textSize = if (texte.length >= 3) 54f else 72f
        c.drawText(texte, t / 2f, t / 2f - (p.descent() + p.ascent()) / 2, p)
        return b
    }
}

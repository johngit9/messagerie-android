package fr.messagerie.unifiee

import android.content.Context
import android.content.Intent
import android.net.Uri
import kotlinx.coroutines.flow.MutableStateFlow

/**
 * Liens Telegram (t.me/nom, t.me/+invitation, tg://resolve…) ouverts dans Messagerie au lieu de l'appli Telegram.
 * Ils viennent d'un message de l'appli ou d'une autre appli (navigateur, mail…) quand Messagerie est choisie
 * pour les ouvrir. Rien n'est envoyé à personne : seule une commande part au robot de la passerelle de VOTRE serveur.
 */
object LiensTelegram {
    const val PAQUET_TELEGRAM = "org.telegram.messenger"

    /** Ce que désigne un lien. */
    sealed class Cible {
        /** Personne, robot, canal ou groupe public (t.me/nom, t.me/nom/123, tg://resolve?domain=nom). */
        data class Nom(val nom: String) : Cible()
        /** Lien d'invitation à un groupe ou canal privé (t.me/+code, t.me/joinchat/code, tg://join?invite=code). */
        data class Invitation(val code: String) : Cible() { val lien get() = "https://t.me/+$code" }
    }

    /** Lien en attente d'ouverture (lu par l'écran principal, qui affiche l'avancement). */
    val demande = MutableStateFlow<Demande?>(null)
    /** L'horodatage distingue deux appuis de suite sur le même lien. */
    data class Demande(val url: String, val cible: Cible, val quand: Long = System.currentTimeMillis())

    private val HOTES = setOf("t.me", "telegram.me", "telegram.dog")
    // Chemins réservés de t.me qui ne désignent pas une discussion : laissés à l'appli Telegram
    private val RESERVES = setOf("addstickers", "addemoji", "addtheme", "setlanguage", "share", "proxy", "socks", "login",
        "confirmphone", "bg", "invoice", "giftcode", "boost", "addlist", "c", "m", "contact", "iv", "k", "a", "z", "s")
    // Même règle que la passerelle : 5 à 32 caractères, commence par une lettre, pas de « _ » final
    private val NOM = Regex("^[A-Za-z]\\w{3,30}[A-Za-z0-9]$")
    private val CODE = Regex("^[A-Za-z0-9_-]{8,64}$")

    /** Lien vers Telegram (quel qu'il soit) ? */
    fun estTelegram(uri: Uri): Boolean = uri.scheme.equals("tg", true) ||
        ((uri.scheme.equals("https", true) || uri.scheme.equals("http", true)) && uri.host?.lowercase()?.removePrefix("www.") in HOTES)

    /** Discussion désignée par le lien, ou null si Messagerie ne sait pas l'ouvrir (autocollants, partage, t.me/c/…). */
    fun analyser(uri: Uri): Cible? {
        if (uri.scheme.equals("tg", true)) {
            return when (uri.host?.lowercase()) {
                "resolve" -> uri.getQueryParameter("domain")?.takeIf { NOM.matches(it) }?.let { Cible.Nom(it) }
                "join" -> uri.getQueryParameter("invite")?.takeIf { CODE.matches(it) }?.let { Cible.Invitation(it) }
                else -> null
            }
        }
        if (!estTelegram(uri)) return null
        val segments = uri.pathSegments.filter { it.isNotEmpty() }
        val premier = segments.firstOrNull() ?: return null
        return when {
            premier.startsWith("+") -> premier.drop(1).takeIf { CODE.matches(it) }?.let { Cible.Invitation(it) }
            premier.equals("joinchat", true) -> segments.getOrNull(1)?.takeIf { CODE.matches(it) }?.let { Cible.Invitation(it) }
            // t.me/s/nom : aperçu web d'un canal public
            premier == "s" -> segments.getOrNull(1)?.takeIf { NOM.matches(it) }?.let { Cible.Nom(it) }
            premier.lowercase() in RESERVES -> null
            NOM.matches(premier) -> Cible.Nom(premier)
            else -> null
        }
    }

    /**
     * Lien touché ou reçu : ouvert dans Messagerie si le réglage le permet et si la passerelle peut le faire,
     * sinon dans l'appli Telegram. Renvoie true si Messagerie s'en charge.
     */
    fun prendre(ctx: Context, url: String): Boolean {
        val uri = runCatching { Uri.parse(url) }.getOrNull() ?: return false
        if (!estTelegram(uri)) return false
        val cible = analyser(uri)
        if (cible == null || !Moteur.cfg.liensTelegramIci || !Moteur.cfg.matrixConfigure) {
            ouvrirDansTelegram(ctx, url); return true
        }
        demande.value = Demande(url, cible)
        // Lien touché ailleurs que dans l'écran principal (bulle) : on ramène l'appli devant
        if (ctx !is MainActivity) runCatching {
            ctx.startActivity(Intent(ctx, MainActivity::class.java)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_REORDER_TO_FRONT))
        }
        return true
    }

    /** Ouvre le lien dans l'appli Telegram, sinon dans le navigateur (jamais dans Messagerie, pour ne pas tourner en rond). */
    fun ouvrirDansTelegram(ctx: Context, url: String) {
        val uri = Uri.parse(url)
        val nt = Intent.FLAG_ACTIVITY_NEW_TASK
        val telegram = Intent(Intent.ACTION_VIEW, uri).setPackage(PAQUET_TELEGRAM).addFlags(nt)
        if (runCatching { ctx.startActivity(telegram) }.isSuccess) return
        val web = if (uri.scheme.equals("tg", true)) versWeb(uri) else uri
        val navigateur = Intent(Intent.ACTION_VIEW, web).addCategory(Intent.CATEGORY_BROWSABLE).addFlags(nt)
            .apply { selector = Intent.makeMainSelectorActivity(Intent.ACTION_MAIN, Intent.CATEGORY_APP_BROWSER) }
        runCatching { ctx.startActivity(navigateur) }.onFailure {
            android.widget.Toast.makeText(ctx, "Aucune appli pour ouvrir ce lien", android.widget.Toast.LENGTH_SHORT).show()
        }
    }

    /** tg://resolve?domain=nom → https://t.me/nom (pour le navigateur quand Telegram n'est pas installé). */
    private fun versWeb(uri: Uri): Uri = when (val c = analyser(uri)) {
        is Cible.Nom -> Uri.parse("https://t.me/${c.nom}")
        is Cible.Invitation -> Uri.parse(c.lien)
        null -> Uri.parse("https://telegram.org")
    }
}

package fr.messagerie.unifiee

/** Messageries prises en charge. `id` sert de préfixe aux clés (« SMS:!salon… »). */
enum class Source(val id: String, val libelle: String, val couleur: Long) {
    WHATSAPP("WhatsApp", "WhatsApp", 0xFF21B866),
    SMS("SMS", "SMS / RCS", 0xFF337AFA),
    ELEMENT("Element", "Element", 0xFF0DBD8C),
    TELEGRAM("Telegram", "Telegram", 0xFF29A1D9),
    LINKEDIN("LinkedIn", "LinkedIn", 0xFF0A66C2),
    SIGNAL("Signal", "Signal", 0xFF3A76F0),
    TEAMS("Teams", "Teams", 0xFF5B5FC7);

    companion object {
        fun depuis(id: String): Source? = entries.firstOrNull { it.id == id }
    }
}

/** Un message, toutes sources confondues. Dates en millisecondes. */
data class Message(
    val cle: String,              // "<Source>:<event_id>"
    val conv: String,             // clé de la conversation
    val date: Long,
    val deMoi: Boolean,
    val auteur: String,
    val texte: String,
    val type: String = "texte",   // texte, audio, image, video, fichier, autre
    val media: String? = null,
    val duree: Double? = null,
    /** Compléments en JSON : message cité, texte mis en forme, sondage, position, modifié (voir [Extra]). */
    val extra: String? = null,
) {
    val texteUtile: String
        get() = if (type == "audio") "🎤 (message vocal)" else texte

    private val x: org.json.JSONObject? by lazy { extra?.let { runCatching { org.json.JSONObject(it) }.getOrNull() } }
    /** Clé du message auquel celui-ci répond. */
    val cite: String? get() = x?.optString("cite")?.takeIf { it.isNotEmpty() }
    /** Texte mis en forme (HTML simple des messageries). */
    val html: String? get() = x?.optString("html")?.takeIf { it.isNotEmpty() }
    /** Position partagée : « geo:lat,lon ». */
    val geo: String? get() = x?.optString("geo")?.takeIf { it.isNotEmpty() }
    val modifie: Boolean get() = x?.optBoolean("modifie") == true
    /** Heure de la dernière modification (si connue). */
    val modifieLe: Long? get() = x?.optLong("modifie_le", 0L)?.takeIf { it > 0 }
    /** Versions précédentes connues sur ce téléphone, de la plus ancienne à la plus récente : date où ce texte est apparu → texte. */
    val versions: List<Pair<Long, String>> get() = x?.optJSONArray("versions")?.let { a ->
        (0 until a.length()).mapNotNull { i -> a.optJSONObject(i)?.let { it.optLong("d") to it.optString("t") } }
    }.orEmpty()
    /** Fil de discussion (Element) ou sujet (Telegram) : clé du premier message du fil. */
    val fil: String? get() = x?.optString("fil")?.takeIf { it.isNotEmpty() }
    /** Sondage : question, réponses (id → texte), choix multiples, format (« msc3381 » ou « stable »). */
    val sondage: Sondage? get() = x?.optJSONObject("sondage")?.let { o ->
        val r = o.optJSONArray("reponses") ?: return@let null
        Sondage(o.optString("question"), (0 until r.length()).mapNotNull { i -> r.optJSONObject(i)?.let { it.optString("id") to it.optString("texte") } },
            o.optInt("max", 1), o.optString("format", "msc3381"))
    }
}

data class Sondage(val question: String, val reponses: List<Pair<String, String>>, val max: Int, val format: String)

/** Vote à un sondage (le dernier vote de chaque personne compte). */
data class Vote(val cle: String, val sondage: String, val conv: String, val auteur: String, val deMoi: Boolean, val choix: List<String>, val date: Long)

/** Fabrique le JSON « extra » d'un message (null si vide). */
object Extra {
    fun de(vararg paires: Pair<String, Any?>): String? {
        val o = org.json.JSONObject()
        for ((k, v) in paires) if (v != null && v != false && v != "") o.put(k, v)
        return if (o.length() == 0) null else o.toString()
    }
    /** Ajoute ou remplace une valeur dans un extra existant. */
    fun avec(extra: String?, cle: String, valeur: Any?): String? {
        val o = extra?.let { runCatching { org.json.JSONObject(it) }.getOrNull() } ?: org.json.JSONObject()
        if (valeur == null) o.remove(cle) else o.put(cle, valeur)
        return if (o.length() == 0) null else o.toString()
    }
    /**
     * Note une modification dans l'extra du nouveau message : drapeau « modifie », heure de la modification,
     * et texte précédent ajouté aux versions (10 au plus), en gardant celles que l'ancien message connaissait déjà.
     */
    fun modification(extra: String?, nouveauTexte: String, ancien: Message?, quand: Long?): String? {
        val o = extra?.let { runCatching { org.json.JSONObject(it) }.getOrNull() } ?: org.json.JSONObject()
        o.put("modifie", true)
        val versions = ArrayList(ancien?.versions.orEmpty())
        if (ancien != null && ancien.texte.isNotBlank() && ancien.texte != nouveauTexte) {
            versions.add((ancien.modifieLe ?: ancien.date) to ancien.texte)
            if (quand != null && quand > 0) o.put("modifie_le", quand)
        } else {
            // Rien de neuf (modification déjà appliquée) : on garde l'heure déjà connue
            (ancien?.modifieLe ?: quand?.takeIf { it > 0 })?.let { o.put("modifie_le", it) }
        }
        if (versions.isNotEmpty()) o.put("versions", org.json.JSONArray().apply {
            versions.takeLast(10).forEach { (d, t) -> put(org.json.JSONObject().put("d", d).put("t", t)) }
        })
        return o.toString()
    }
}

data class Conversation(
    val cle: String,              // "<Source>:<jid>"
    val source: Source,
    val jid: String,
    val nom: String,
    val estGroupe: Boolean,
    val derniere: Long,
    val messages: List<Message>,  // derniers messages (ordre chronologique)
) {
    val dernierDeMoi: Boolean get() = messages.lastOrNull()?.deMoi ?: false
    /** Statuts WhatsApp (lecture seule : on répond à un statut depuis WhatsApp). */
    val estStatuts: Boolean get() = source == Source.WHATSAPP && jid.startsWith("status@broadcast")
}

/** Résumé IA, valable tant qu'aucun nouveau message n'arrive. */
data class Synthese(val resume: String, val actionRequise: Boolean, val reponse: String, val pourLeMessageDu: Long)

/** État local d'une conversation (rien de tout cela n'est envoyé aux réseaux). */
data class EtatConv(
    val lue: Long = 0,            // date du dernier message lu dans l'appli
    val forcee: Long = 0,         // « marquer comme non lu » (valable jusqu'au prochain message)
    val traitee: Long = 0,
    val notifiee: Long = 0,
    val manuel: Boolean = false,  // « À traiter » posé à la main
    val sourdine: Boolean = false,
)

sealed class EtatSource {
    data object Inactif : EtatSource()
    data object NonConfigure : EtatSource()
    data class Ok(val conversations: Int) : EtatSource()
    data class Erreur(val message: String) : EtatSource()
}

fun cleConv(source: Source, jid: String) = "${source.id}:$jid"

/** Forme de comparaison d'une émoticône : sans teinte de peau ni sélecteurs de variation (👍, 👍️ et 👍🏽 sont la même). */
fun cleEmoji(e: String): String = sansTeinte(e).filter { it.code != 0xFE0F && it.code != 0xFE0E }

/** Sans teinte de peau : 👍🏽 → 👍. */
fun sansTeinte(e: String): String = buildString {
    var i = 0
    while (i < e.length) {
        val cp = e.codePointAt(i)
        if (cp !in 0x1F3FB..0x1F3FF) appendCodePoint(cp)
        i += Character.charCount(cp)
    }
}

/** Couleurs (teintes de peau) des émoticônes : 👍 → 👍🏻 👍🏼 👍🏽 👍🏾 👍🏿. "" = jaune. */
object Teintes {
    val toutes = listOf("") + (0x1F3FB..0x1F3FF).map { String(Character.toChars(it)) }

    /** Caractères Unicode « Emoji_Modifier_Base » (propriété lisible par Android seulement depuis la version 9). */
    private val bases: Set<Int> = buildSet {
        addAll(listOf(0x261D, 0x26F9, 0x1F385, 0x1F3C7, 0x1F47C, 0x1F48F, 0x1F491, 0x1F4AA, 0x1F57A, 0x1F590, 0x1F6A3, 0x1F6C0,
            0x1F6CC, 0x1F90C, 0x1F90F, 0x1F926, 0x1F977, 0x1F9BB))
        for (r in listOf(0x270A..0x270D, 0x1F3C2..0x1F3C4, 0x1F3CA..0x1F3CC, 0x1F442..0x1F443, 0x1F446..0x1F450, 0x1F466..0x1F478,
            0x1F481..0x1F483, 0x1F485..0x1F487, 0x1F574..0x1F575, 0x1F595..0x1F596, 0x1F645..0x1F647, 0x1F64B..0x1F64F,
            0x1F6B4..0x1F6B6, 0x1F918..0x1F91F, 0x1F930..0x1F939, 0x1F93C..0x1F93E, 0x1F9B5..0x1F9B6, 0x1F9B8..0x1F9B9,
            0x1F9CD..0x1F9CF, 0x1F9D1..0x1F9DD, 0x1FAC3..0x1FAC5, 0x1FAF0..0x1FAF6)) addAll(r)
    }

    private fun codes(e: String): List<Int> = buildList {
        var i = 0
        while (i < e.length) { val cp = e.codePointAt(i); add(cp); i += Character.charCount(cp) }
    }

    /** Une seule personne ou main à colorer. */
    fun possibles(e: String): Boolean = codes(e).count { it in bases } == 1 && affichable(e)

    /** Ce téléphone sait-il dessiner les couleurs de cette émoticône ? (🤝, couples… : Android récent seulement) */
    private val affichables = java.util.concurrent.ConcurrentHashMap<String, Boolean>()
    private fun affichable(e: String): Boolean = affichables.getOrPut(e) {
        runCatching { android.graphics.Paint().hasGlyph(colorer(toutes[1], e)) }.getOrDefault(true)
    }

    fun appliquer(teinte: String, e: String): String {
        if (!possibles(e)) return e
        return if (teinte.isEmpty()) sansTeinte(e) else colorer(teinte, e)
    }

    private fun colorer(teinte: String, e: String): String {
        val nu = sansTeinte(e)
        return buildString {
            var apresBase = false
            for (cp in codes(nu)) {
                if (apresBase && cp == 0xFE0F) { apresBase = false; continue }   // remplacé par la teinte
                appendCodePoint(cp)
                apresBase = cp in bases
                if (apresBase) append(teinte)
            }
        }
    }
}

/** Réaction (émoji) posée sur un message, par un contact ou par vous. */
data class Reaction(val cle: String, val cible: String, val conv: String, val emoji: String, val auteur: String, val deMoi: Boolean)

/** Votre réaction choisie dans l'appli. `idEnvoi` : identifiant Matrix si elle a été transmise au contact. */
data class MaReaction(val cible: String, val conv: String, val emoji: String, val salon: String?, val idEnvoi: String?)

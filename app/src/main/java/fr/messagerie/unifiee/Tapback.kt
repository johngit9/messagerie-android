package fr.messagerie.unifiee

/**
 * Réactions SMS / RCS venues d'un iPhone (ou de Google Messages vers un iPhone) : elles arrivent comme un texte
 * du genre « 😂 à "message visé" », « A aimé "…" » ou « Reacted 👍 to "…" ».
 * On les reconnaît pour les afficher en réaction collée au message visé, sans bulle ni notification.
 */
object Tapback {
    private const val GUILLEMETS_OUVRANTS = "\"“«„'‘"
    private const val GUILLEMETS_FERMANTS = "\"”»“'’"

    private val OPTIONS = setOf(RegexOption.IGNORE_CASE, RegexOption.DOT_MATCHES_ALL)
    private val CITE = """[$GUILLEMETS_OUVRANTS]\s*(.+?)\s*[$GUILLEMETS_FERMANTS]"""

    private val EMOJI_A = Regex("""^(\S{1,12})\s+(?:à|a|to)\s+$CITE\s*$""", RegexOption.DOT_MATCHES_ALL)
    private val REACTED = Regex("""^Reacted\s+(?:with\s+)?(\S{1,12})\s+to\s+$CITE\s*$""", OPTIONS)
    // iOS 18 en français : « A réagi avec 😂 à « … » » (ou « A réagi 😂 à »)
    private val A_REAGI = Regex("""^A\s+réagi\s+(?:avec\s+)?(\S{1,12})\s+(?:à|a)\s+$CITE\s*$""", OPTIONS)
    private val MOTS = listOf(
        "A adoré" to "❤️", "A aimé" to "👍", "N'a pas aimé" to "👎", "N’a pas aimé" to "👎", "A ri de" to "😂",
        "A mis en évidence" to "‼️", "A souligné" to "‼️", "A posé une question sur" to "❓", "S'est interrogé sur" to "❓",
        "S’est interrogé sur" to "❓",
        "Loved" to "❤️", "Liked" to "👍", "Disliked" to "👎", "Laughed at" to "😂", "Emphasized" to "‼️", "Questioned" to "❓",
    )
    private val MOTS_RE = MOTS.joinToString("|") { Regex.escape(it.first) }
    private val MOT = Regex("""^($MOTS_RE)\s+$CITE\s*$""", OPTIONS)
    // Réaction à une photo, une vidéo, un vocal… : pas de citation (« A aimé une image », « Liked an image »)
    private val MOT_MEDIA = Regex("""^($MOTS_RE)\s+(?:un|une|an|a)\s+([\p{L}’' ]{3,30}?)\s*\.?$""", OPTIONS)

    /** Réaction reconnue : émoji, texte cité (ou null), type de média visé (ou null). */
    data class Lu(val emoji: String, val cite: String?, val typeVise: String? = null)

    private fun emojiDe(mot: String) = MOTS.firstOrNull { it.first.equals(mot, ignoreCase = true) }?.second

    private fun typeDe(nom: String): String? {
        val n = nom.lowercase()
        return when {
            "image" in n || "photo" in n -> "image"
            "vidéo" in n || "video" in n -> "video"
            "audio" in n || "vocal" in n -> "audio"
            "pièce jointe" in n || "piece jointe" in n || "attachment" in n || "fichier" in n || "document" in n -> "fichier"
            "autocollant" in n || "sticker" in n -> "image"
            "message" in n -> "texte"
            else -> null
        }
    }

    /** Réaction reconnue, sinon null. */
    fun lire(texte: String): Lu? {
        val t = espaces(texte).trim()
        if (t.length > 2000) return null
        REACTED.find(t)?.let { return Lu(it.groupValues[1], it.groupValues[2]) }
        A_REAGI.find(t)?.let { return Lu(it.groupValues[1], it.groupValues[2]) }
        MOT.find(t)?.let { r -> emojiDe(r.groupValues[1])?.let { return Lu(it, r.groupValues[2]) } }
        MOT_MEDIA.find(t)?.let { r ->
            val type = typeDe(r.groupValues[2]) ?: return@let
            emojiDe(r.groupValues[1])?.let { return Lu(it, null, type) }
        }
        EMOJI_A.find(t)?.let { r ->
            val e = r.groupValues[1]
            // Le premier mot doit être un émoji (aucune lettre ni chiffre)
            if (e.none { it.isLetterOrDigit() }) return Lu(e, r.groupValues[2])
        }
        return null
    }

    /**
     * Texte affiché quand le message visé est introuvable : l'émoticône au lieu de « A aimé »,
     * suivie d'un extrait du message visé (« 👍 « À demain » »).
     */
    fun enEmoji(lu: Lu): String {
        val extrait = lu.cite?.let { c -> normal(c).let { if (it.length > 80) it.take(80).trimEnd() + "…" else it } }
        val quoi = extrait?.let { "« $it »" } ?: when (lu.typeVise) {
            "image" -> "sur une photo"; "video" -> "sur une vidéo"; "audio" -> "sur un vocal"; "fichier" -> "sur un fichier"
            else -> "sur un message"
        }
        return "${lu.emoji} $quoi"
    }

    /** Espaces insécables (« texte » à la française) remplacés par des espaces simples. */
    private fun espaces(t: String) = t.replace('\u00A0', ' ').replace('\u202F', ' ').replace('\u2009', ' ')

    private fun normal(t: String) = espaces(t).replace(Regex("\\s+"), " ").trim().trimEnd('…', '.').trim()

    /** Le message visé parmi les précédents (le plus récent d'abord) : texte identique, ou début identique si la citation est tronquée. */
    fun cible(cite: String, precedents: List<Message>): Message? {
        val c = normal(cite)
        if (c.isEmpty()) return null
        val candidats = precedents.filter { it.type != "reaction" && lire(it.texte) == null }.sortedByDescending { it.date }
        return candidats.firstOrNull { normal(it.texte) == c }
            ?: candidats.firstOrNull { c.length >= 12 && normal(it.texte).startsWith(c) }
            ?: candidats.firstOrNull { normal(it.texte).length >= 12 && c.startsWith(normal(it.texte)) }
    }

    /** Pour une réaction sans citation (« A aimé une image ») : le dernier message de ce type, de préférence de l'autre personne. */
    fun cibleMedia(type: String, auteurDeMoi: Boolean, precedents: List<Message>): Message? {
        val candidats = precedents.filter { it.type == type && lire(it.texte) == null }.sortedByDescending { it.date }
        return candidats.firstOrNull { it.deMoi != auteurDeMoi } ?: candidats.firstOrNull()
    }

    /**
     * Sépare un lot de messages en vrais messages et réactions reconnues.
     * precedents : messages déjà archivés de la conversation (pour retrouver le message visé).
     */
    fun separer(lot: List<Message>, precedents: List<Message>): Pair<List<Message>, List<Reaction>> {
        val messages = ArrayList<Message>(); val reactions = ArrayList<Reaction>()
        for (m in lot.sortedBy { it.date }) {
            val lu = if (m.type == "texte") lire(m.texte) else null
            if (lu == null) { messages += m; continue }
            val avant = precedents.filter { it.date <= m.date && it.cle != m.cle } + messages.filter { it.conv == m.conv }
            val visee = if (lu.cite != null) cible(lu.cite, avant) else cibleMedia(lu.typeVise ?: "texte", m.deMoi, avant)
            if (visee == null) {
                // Message visé introuvable (trop ancien, envoyé ailleurs…) : on garde la bulle, mais en émoticône
                messages += m.copy(texte = enEmoji(lu), extra = Extra.avec(m.extra, "html", null))
                continue
            }
            reactions += Reaction(m.cle + "#reaction", visee.cle, m.conv, lu.emoji, m.auteur, m.deMoi)
        }
        return messages to reactions
    }
}

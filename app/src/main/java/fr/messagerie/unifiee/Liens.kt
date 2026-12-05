package fr.messagerie.unifiee

/**
 * Liens écrits en Markdown dans le texte d'un message : [texte](adresse) et <adresse>.
 * Seul le texte s'affiche ; l'adresse est gardée pour l'appui.
 */
object Liens {
    /** Lien dans le texte affiché : de [debut] (inclus) à [fin] (exclu). */
    data class Lien(val debut: Int, val fin: Int, val url: String)

    // Adresse entre parenthèses : les parenthèses équilibrées sont permises (ex. pages Wikipédia)
    private val MARKDOWN = Regex(
        """\[([^\[\]\n]+)]\(\s*<?((?:https?://|www\.|mailto:)[^\s()<>]*(?:\([^\s()<>]*\)[^\s()<>]*)*)>?\s*\)|<((?:https?://|mailto:)[^\s<>]+)>""",
        RegexOption.IGNORE_CASE)

    /** Texte sans la syntaxe Markdown des liens, et les liens trouvés (positions dans ce texte). */
    fun markdown(t: String): Pair<String, List<Lien>> {
        if ('[' !in t && '<' !in t) return t to emptyList()
        val sb = StringBuilder()
        val liens = ArrayList<Lien>()
        var i = 0
        for (r in MARKDOWN.findAll(t)) {
            sb.append(t, i, r.range.first)
            val texte = r.groups[1]?.value ?: r.groupValues[3]
            val url = r.groups[2]?.value ?: r.groupValues[3]
            val d = sb.length
            sb.append(texte)
            liens += Lien(d, sb.length, url)
            i = r.range.last + 1
        }
        sb.append(t, i, t.length)
        return sb.toString() to liens
    }

    /** Texte seul, pour les aperçus (liste, notifications). */
    fun sansMarkdown(t: String) = markdown(t).first

    /** Mention d'une personne (lien matrix.to vers @utilisateur) : affichée comme un nom, pas comme un lien. */
    fun estMention(url: String) = url.startsWith("https://matrix.to/#/@", ignoreCase = true)
}

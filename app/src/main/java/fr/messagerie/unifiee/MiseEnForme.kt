package fr.messagerie.unifiee

/**
 * Mise en forme du texte, avec des marques écrites dans le message (comme WhatsApp et Signal) :
 * *gras*, _italique_, __souligné__, ~barré~, `code`, ```bloc de code```, « > » citation, « - » liste à puces,
 * « 1. » liste numérotée, [texte](adresse) lien.
 * À l'envoi, ces marques deviennent du HTML Matrix (formatted_body) que les passerelles traduisent
 * pour chaque messagerie. À la réception, le HTML des passerelles est affiché avec ses styles.
 */
object MiseEnForme {
    private val GRAS = Regex("""(?<![\w*])\*(?=\S)([^*\n]+?)(?<=\S)\*(?![\w*])""")
    private val SOULIGNE = Regex("""(?<![\w_])__(?=[^\s_])([^_\n]+?)(?<=[^\s_])__(?![\w_])""")
    private val ITALIQUE = Regex("""(?<![\w_])_(?=[^\s_])([^_\n]+?)(?<=[^\s_])_(?![\w_])""")
    private val BARRE = Regex("""(?<![\w~])~(?=\S)([^~\n]+?)(?<=\S)~(?![\w~])""")
    private val CODE = Regex("""`([^`\n]+)`""")
    private val BLOC = Regex("""(?s)```\n?(.+?)\n?```""")
    private val LIEN = Regex("""\[([^\]\n]+)]\(((?:https?://|mailto:|tel:)[^\s)]+)\)""")
    private val CITATION = Regex("""^>\s?""")
    private val PUCE = Regex("""^[-•]\s+""")
    private val NUMERO = Regex("""^(\d{1,3})[.)]\s+""")

    /** Mises en forme proposées par la barre (dans l'ordre d'affichage). */
    enum class Action(val libelle: String) {
        GRAS("Gras"), ITALIQUE("Italique"), SOULIGNE("Souligné"), BARRE("Barré"), CODE("Code"),
        BLOC("Bloc de code"), CITATION("Citation"), PUCES("Liste à puces"), NUMEROS("Liste numérotée"), LIEN("Lien")
    }

    /**
     * Ce que chaque messagerie affiche vraiment chez le contact (traduit par sa passerelle).
     * SMS, LinkedIn et Teams : texte seul, pas de mise en forme.
     */
    fun actions(source: Source): List<Action> = when (source) {
        Source.TELEGRAM, Source.ELEMENT -> Action.entries
        Source.WHATSAPP -> listOf(Action.GRAS, Action.ITALIQUE, Action.BARRE, Action.CODE, Action.BLOC,
            Action.CITATION, Action.PUCES, Action.NUMEROS)
        Source.SIGNAL -> listOf(Action.GRAS, Action.ITALIQUE, Action.BARRE, Action.CODE, Action.BLOC,
            Action.PUCES, Action.NUMEROS)
        Source.SMS, Source.LINKEDIN, Source.TEAMS -> emptyList()
    }

    fun possible(source: Source) = actions(source).isNotEmpty()

    fun aDesMarques(t: String) = listOf(GRAS, SOULIGNE, ITALIQUE, BARRE, CODE, BLOC, LIEN).any { it.containsMatchIn(t) } ||
        t.lineSequence().any { CITATION.containsMatchIn(it) || PUCE.containsMatchIn(it) || NUMERO.containsMatchIn(it) }

    /** HTML Matrix à envoyer pour cette messagerie, ou null (texte seul, ou aucune marque). */
    fun htmlPour(texte: String, source: Source): String? =
        if (possible(source) && aDesMarques(texte)) versHtml(texte) else null

    private fun echapper(t: String) = android.text.TextUtils.htmlEncode(t)

    /** Texte brut (non échappé) → HTML avec les styles ; les retours à la ligne deviennent <br>. */
    fun versHtml(texte: String): String {
        val sb = StringBuilder()
        var i = 0
        val morceaux = ArrayList<Pair<String, Boolean>>() // (html, bloc)
        for (b in BLOC.findAll(texte)) {
            lignes(texte.substring(i, b.range.first).removeSuffix("\n"), morceaux)
            morceaux += "<pre><code>" + echapper(b.groupValues[1]) + "</code></pre>" to true
            i = b.range.last + 1
            if (i < texte.length && texte[i] == '\n') i++
        }
        lignes(texte.substring(i), morceaux)
        // <br> seulement entre deux lignes ordinaires : citations, listes et blocs passent déjà à la ligne
        for ((k, m) in morceaux.withIndex()) {
            if (k > 0 && !m.second && !morceaux[k - 1].second) sb.append("<br>")
            sb.append(m.first)
        }
        return sb.toString()
    }

    /** Découpe un passage sans bloc de code : citations et listes regroupées, autres lignes en ligne. */
    private fun lignes(seg: String, sortie: MutableList<Pair<String, Boolean>>) {
        if (seg.isEmpty()) return
        val ls = seg.split("\n")
        var i = 0
        while (i < ls.size) {
            val l = ls[i]
            when {
                CITATION.containsMatchIn(l) -> {
                    val groupe = ArrayList<String>()
                    while (i < ls.size && CITATION.containsMatchIn(ls[i])) { groupe += enLigne(ls[i].replaceFirst(CITATION, "")); i++ }
                    sortie += "<blockquote>" + groupe.joinToString("<br>") + "</blockquote>" to true
                }
                PUCE.containsMatchIn(l) -> {
                    val groupe = ArrayList<String>()
                    while (i < ls.size && PUCE.containsMatchIn(ls[i])) { groupe += "<li>" + enLigne(ls[i].replaceFirst(PUCE, "")) + "</li>"; i++ }
                    sortie += "<ul>" + groupe.joinToString("") + "</ul>" to true
                }
                NUMERO.containsMatchIn(l) -> {
                    val debut = NUMERO.find(l)!!.groupValues[1].toIntOrNull() ?: 1
                    val groupe = ArrayList<String>()
                    while (i < ls.size && NUMERO.containsMatchIn(ls[i])) { groupe += "<li>" + enLigne(ls[i].replaceFirst(NUMERO, "")) + "</li>"; i++ }
                    sortie += (if (debut == 1) "<ol>" else "<ol start=\"$debut\">") + groupe.joinToString("") + "</ol>" to true
                }
                else -> { sortie += enLigne(l) to false; i++ }
            }
        }
    }

    /** Une ligne : code et liens mis de côté (leur contenu n'est pas interprété), puis gras, souligné, italique, barré. */
    private fun enLigne(brut: String): String {
        val codes = ArrayList<String>()
        val liens = ArrayList<Pair<String, String>>()
        var t = brut.replace(CODE) { codes += it.groupValues[1]; "\u0000" + (codes.size - 1) + "\u0000" }
        t = t.replace(LIEN) { liens += it.groupValues[1] to it.groupValues[2]; "\u0001" + (liens.size - 1) + "\u0001" }
        t = styles(echapper(t))
        t = t.replace(Regex("\u0001(\\d+)\u0001")) { r ->
            val (libelle, url) = liens[r.groupValues[1].toInt()]
            "<a href=\"" + echapper(url) + "\">" + styles(echapper(libelle)) + "</a>"
        }
        return t.replace(Regex("\u0000(\\d+)\u0000")) { r -> "<code>" + echapper(codes[r.groupValues[1].toInt()]) + "</code>" }
    }

    private fun styles(echappe: String) = echappe
        .replace(GRAS) { "<strong>" + it.groupValues[1] + "</strong>" }
        .replace(SOULIGNE) { "<u>" + it.groupValues[1] + "</u>" }
        .replace(ITALIQUE) { "<em>" + it.groupValues[1] + "</em>" }
        .replace(BARRE) { "<del>" + it.groupValues[1] + "</del>" }

    // MARK: Barre de mise en forme de la saisie

    /** Texte et sélection après une action de la barre. */
    data class Resultat(val texte: String, val debut: Int, val fin: Int)

    private fun marques(a: Action) = when (a) {
        Action.GRAS -> "*" to "*"
        Action.ITALIQUE -> "_" to "_"
        Action.SOULIGNE -> "__" to "__"
        Action.BARRE -> "~" to "~"
        Action.CODE -> "`" to "`"
        else -> "" to ""
    }

    /**
     * Applique une mise en forme à la sélection (ou au curseur) : entoure le texte choisi, ou retire les marques
     * s'il en a déjà ; pour les citations et les listes, ajoute ou retire le début des lignes concernées.
     */
    fun appliquer(texte: String, selDebut: Int, selFin: Int, a: Action): Resultat {
        var d = selDebut.coerceIn(0, texte.length); var f = selFin.coerceIn(d, texte.length)
        when (a) {
            Action.CITATION, Action.PUCES, Action.NUMEROS -> return prefixer(texte, d, f, a)
            Action.BLOC -> {
                val sel = texte.substring(d, f)
                val avant = if (d > 0 && texte[d - 1] != '\n') "\n```\n" else "```\n"
                val apres = if (f < texte.length && texte[f] != '\n') "\n```\n" else "\n```"
                val n = texte.substring(0, d) + avant + sel + apres + texte.substring(f)
                return Resultat(n, d + avant.length, d + avant.length + sel.length)
            }
            Action.LIEN -> {
                // Texte choisi → [texte](https://) avec l'adresse sélectionnée, prête à être remplacée
                while (f > d && texte[f - 1].isWhitespace()) f--
                val libelle = texte.substring(d, f).ifEmpty { "texte" }
                val n = texte.substring(0, d) + "[" + libelle + "](https://)" + texte.substring(f)
                return if (d == f) Resultat(n, d + 1, d + 1 + libelle.length)
                else Resultat(n, d + libelle.length + 3, d + libelle.length + 11)
            }
            else -> {}
        }
        val (o, c) = marques(a)
        // Les marques doivent toucher le texte : espaces de la sélection laissés dehors (double appui sur un mot)
        while (d < f && texte[d].isWhitespace()) d++
        while (f > d && texte[f - 1].isWhitespace()) f--
        if (d == f) {
            val n = texte.substring(0, d) + o + c + texte.substring(d)
            return Resultat(n, d + o.length, d + o.length)
        }
        // Déjà entouré : on retire les marques
        if (d >= o.length && f + c.length <= texte.length && texte.substring(d - o.length, d) == o && texte.substring(f, f + c.length) == c &&
            !(a == Action.ITALIQUE && (texte.getOrNull(d - 2) == '_' || texte.getOrNull(f + 1) == '_'))) {
            val n = texte.substring(0, d - o.length) + texte.substring(d, f) + texte.substring(f + c.length)
            return Resultat(n, d - o.length, f - o.length)
        }
        val sel = texte.substring(d, f)
        if (sel.length >= o.length + c.length && sel.startsWith(o) && sel.endsWith(c)) {
            val interieur = sel.substring(o.length, sel.length - c.length)
            return Resultat(texte.substring(0, d) + interieur + texte.substring(f), d, d + interieur.length)
        }
        // Sur plusieurs lignes : chaque ligne non vide est entourée (une marque ne passe pas à la ligne)
        val entoure = sel.split("\n").joinToString("\n") { ligne ->
            val t = ligne.trim()
            if (t.isEmpty()) ligne else ligne.substring(0, ligne.indexOf(t)) + o + t + c + ligne.substring(ligne.indexOf(t) + t.length)
        }
        val n = texte.substring(0, d) + entoure + texte.substring(f)
        return if ('\n' in sel) Resultat(n, d, d + entoure.length) else Resultat(n, d + o.length, d + o.length + sel.length)
    }

    private fun prefixer(texte: String, d: Int, f: Int, a: Action): Resultat {
        val debutLigne = texte.lastIndexOf('\n', (d - 1).coerceAtLeast(-1)).let { if (d == 0) 0 else it + 1 }
        val finLigne = texte.indexOf('\n', f).let { if (it < 0) texte.length else it }
        val bloc = texte.substring(debutLigne, finLigne)
        val ls = bloc.split("\n")
        val motif = when (a) { Action.CITATION -> CITATION; Action.PUCES -> PUCE; else -> NUMERO }
        val toutes = ls.filter { it.isNotBlank() }.let { l -> l.isNotEmpty() && l.all { motif.containsMatchIn(it) } }
        var num = 0
        val nouveau = ls.joinToString("\n") { l ->
            when {
                toutes -> l.replaceFirst(motif, "")
                l.isBlank() && ls.size > 1 -> l
                else -> {
                    val sans = l.replaceFirst(CITATION, "").replaceFirst(PUCE, "").replaceFirst(NUMERO, "")
                    when (a) { Action.CITATION -> "> "; Action.PUCES -> "- "; else -> "${++num}. " } + sans
                }
            }
        }
        val n = texte.substring(0, debutLigne) + nouveau + texte.substring(finLigne)
        val fin = debutLigne + nouveau.length
        return if (d == f) Resultat(n, fin, fin) else Resultat(n, debutLigne, fin)
    }

    /** Aperçu dans la saisie : passages stylés et marques (affichées en plus pâle). */
    data class Apercu(val passages: List<Passage>, val marques: List<IntRange>)

    fun apercu(t: String): Apercu {
        val passages = ArrayList<Passage>(); val marques = ArrayList<IntRange>()
        val blocs = BLOC.findAll(t).map { it.range }.toList()
        fun dansBloc(i: Int) = blocs.any { i in it }
        for (b in BLOC.findAll(t)) {
            val g = b.groups[1]!!.range
            passages += Passage(g.first, g.last + 1, Style.CODE)
            marques += b.range.first until g.first; marques += (g.last + 1)..b.range.last
        }
        val codes = CODE.findAll(t).filterNot { dansBloc(it.range.first) }.map { it.range }.toList()
        fun dansCode(i: Int) = dansBloc(i) || codes.any { i in it }
        for ((re, st) in listOf(CODE to Style.CODE, GRAS to Style.GRAS, SOULIGNE to Style.SOULIGNE, ITALIQUE to Style.ITALIQUE, BARRE to Style.BARRE)) {
            for (m in re.findAll(t)) {
                if (dansBloc(m.range.first) || (re != CODE && dansCode(m.range.first))) continue
                val g = m.groups[1]!!.range
                passages += Passage(g.first, g.last + 1, st)
                marques += m.range.first until g.first; marques += (g.last + 1)..m.range.last
            }
        }
        var pos = 0
        for (l in t.split("\n")) {
            if (!dansBloc(pos)) CITATION.find(l)?.let { m ->
                marques += pos until pos + m.value.length
                if (l.length > m.value.length) passages += Passage(pos + m.value.length, pos + l.length, Style.CITATION)
            }
            pos += l.length + 1
        }
        return Apercu(passages, marques.filter { !it.isEmpty() })
    }

    /** Style d'un passage du texte affiché. */
    enum class Style { GRAS, ITALIQUE, SOULIGNE, BARRE, CODE, CITATION }
    data class Passage(val debut: Int, val fin: Int, val style: Style)
    /** HTML lu : texte affichable, passages stylés, liens (<a href>). */
    data class Lu(val texte: String, val passages: List<Passage>, val liens: List<Liens.Lien>)

    /**
     * Lit le HTML d'un message reçu : texte affichable, passages stylés et liens.
     * null si le HTML ne contient ni style utile ni lien (le texte brut suffit alors).
     */
    fun lire(html: String): Lu? {
        val prepare = numeroter(html)
            .replace(Regex("(?i)<(/?)code>"), "<$1tt>")
            .replace(Regex("(?i)<pre[^>]*>"), "<tt>").replace(Regex("(?i)</pre>"), "</tt><br>")
            .replace(Regex("(?i)<(/?)s>"), "<$1strike>").replace(Regex("(?i)<(/?)del>"), "<$1strike>")
            .replace(Regex("(?i)<(/?)ins>"), "<$1u>")
        val sp = runCatching { android.text.Html.fromHtml(prepare, android.text.Html.FROM_HTML_MODE_COMPACT) }.getOrNull() ?: return null
        val texte = sp.toString().trimEnd()
        val passages = ArrayList<Passage>()
        val liens = ArrayList<Liens.Lien>()
        for (o in sp.getSpans(0, sp.length, Any::class.java)) {
            val d = sp.getSpanStart(o).coerceAtMost(texte.length); val f = sp.getSpanEnd(o).coerceAtMost(texte.length)
            if (f <= d) continue
            if (o is android.text.style.URLSpan) {
                val url = o.url.orEmpty()
                if (url.isNotBlank() && !Liens.estMention(url)) liens.add(Liens.Lien(d, f, url))
                continue
            }
            val style = when (o) {
                is android.text.style.StyleSpan -> when (o.style) {
                    android.graphics.Typeface.BOLD -> Style.GRAS
                    android.graphics.Typeface.ITALIC -> Style.ITALIQUE
                    else -> null
                }
                is android.text.style.UnderlineSpan -> Style.SOULIGNE
                is android.text.style.StrikethroughSpan -> Style.BARRE
                is android.text.style.TypefaceSpan -> if (o.family == "monospace") Style.CODE else null
                is android.text.style.QuoteSpan -> Style.CITATION
                else -> null
            } ?: continue
            passages.add(Passage(d, f, style))
        }
        return if (passages.isEmpty() && liens.isEmpty() && !texte.contains('•') && !html.contains("<ol", true)) null
        else Lu(texte, passages, liens.sortedBy { it.debut })
    }

    /** Listes numérotées : Android les affiche avec des puces ; on écrit les numéros dans le texte. */
    private fun numeroter(html: String): String {
        if (!html.contains("<ol", true)) return html
        return html.replace(Regex("(?is)<ol([^>]*)>(.*?)</ol>")) { r ->
            var n = Regex("""start\s*=\s*"?(\d+)""").find(r.groupValues[1])?.groupValues?.get(1)?.toIntOrNull() ?: 1
            val items = Regex("(?is)<li[^>]*>(.*?)</li>").findAll(r.groupValues[2]).joinToString("") { "<br>" + (n++) + ". " + it.groupValues[1] }
            "<div>" + items.removePrefix("<br>") + "</div>"
        }
    }
}

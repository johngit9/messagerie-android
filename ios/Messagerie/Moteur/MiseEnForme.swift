import Foundation
import SwiftUI

extension NSRegularExpression {
    convenience init(_ motif: String, _ options: NSRegularExpression.Options = []) { try! self.init(pattern: motif, options: options) }

    /// Remplace chaque correspondance par le résultat de `f` (groupes : 0 = tout, 1… = groupes).
    func remplacer(_ t: String, _ f: ([String]) -> String) -> String {
        let ns = t as NSString
        var r = "", dernier = 0
        for m in matches(in: t, range: NSRange(location: 0, length: ns.length)) {
            r += ns.substring(with: NSRange(location: dernier, length: m.range.location - dernier))
            var groupes: [String] = []
            for i in 0..<m.numberOfRanges { let g = m.range(at: i); groupes.append(g.location == NSNotFound ? "" : ns.substring(with: g)) }
            r += f(groupes)
            dernier = m.range.location + m.range.length
        }
        return r + ns.substring(from: dernier)
    }
    func premier(_ t: String) -> [String]? {
        let ns = t as NSString
        guard let m = firstMatch(in: t, range: NSRange(location: 0, length: ns.length)) else { return nil }
        return (0..<m.numberOfRanges).map { let g = m.range(at: $0); return g.location == NSNotFound ? "" : ns.substring(with: g) }
    }
}

/// Mise en forme avec des marques écrites dans le message (comme WhatsApp et Signal) :
/// *gras*, _italique_, __souligné__, ~barré~, ||masqué||, `code`, ```bloc```, « > » citation, « - » puces, « 1. » numéros, [texte](adresse).
/// À l'envoi, ces marques deviennent du HTML Matrix que les passerelles traduisent pour chaque messagerie.
enum MiseEnForme {
    private static let gras = NSRegularExpression(#"(?<![\w*])\*(?=\S)([^*\n]+?)(?<=\S)\*(?![\w*])"#)
    private static let souligne = NSRegularExpression(#"(?<![\w_])__(?=[^\s_])([^_\n]+?)(?<=[^\s_])__(?![\w_])"#)
    private static let italique = NSRegularExpression(#"(?<![\w_])_(?=[^\s_])([^_\n]+?)(?<=[^\s_])_(?![\w_])"#)
    private static let barre = NSRegularExpression(#"(?<![\w~])~(?=\S)([^~\n]+?)(?<=\S)~(?![\w~])"#)
    private static let masque = NSRegularExpression(#"\|\|(?=\S)([^|\n]+?)(?<=\S)\|\|"#)
    private static let code = NSRegularExpression(#"`([^`\n]+)`"#)
    private static let bloc = NSRegularExpression(#"```\n?(.+?)\n?```"#, [.dotMatchesLineSeparators])
    private static let lien = NSRegularExpression(#"\[([^\]\n]+)]\(((?:https?://|mailto:|tel:)[^\s)]+)\)"#)
    private static let citation = NSRegularExpression(#"^>\s?"#)
    private static let puce = NSRegularExpression(#"^[-•]\s+"#)
    private static let numero = NSRegularExpression(#"^(\d{1,3})[.)]\s+"#)

    enum Action: String, CaseIterable, Identifiable {
        case gras = "Gras", italique = "Italique", souligne = "Souligné", barre = "Barré", masque = "Texte masqué", code = "Code",
             bloc = "Bloc de code", citation = "Citation", puces = "Liste à puces", numeros = "Liste numérotée", lien = "Lien"
        var id: String { rawValue }
        var icone: String {
            switch self {
            case .gras: return "bold"; case .italique: return "italic"; case .souligne: return "underline"; case .barre: return "strikethrough"
            case .masque: return "eye.slash"; case .code: return "chevron.left.forwardslash.chevron.right"; case .bloc: return "curlybraces"
            case .citation: return "text.quote"; case .puces: return "list.bullet"; case .numeros: return "list.number"; case .lien: return "link"
            }
        }
    }

    /// Ce que chaque messagerie affiche vraiment chez le contact (SMS, LinkedIn, Teams : texte seul).
    static func actions(_ s: Source) -> [Action] {
        switch s {
        case .telegram, .element: return Action.allCases
        case .whatsapp: return [.gras, .italique, .barre, .code, .bloc, .citation, .puces, .numeros]
        case .signal: return [.gras, .italique, .barre, .masque, .code, .bloc, .citation, .puces, .numeros]
        case .sms, .linkedin, .teams: return []
        }
    }
    static func possible(_ s: Source) -> Bool { !actions(s).isEmpty }

    static func aDesMarques(_ t: String) -> Bool {
        [gras, souligne, italique, barre, masque, code, bloc, lien].contains { $0.trouve(t) } ||
            t.components(separatedBy: "\n").contains { citation.trouve($0) || puce.trouve($0) || numero.trouve($0) }
    }

    /// HTML Matrix à envoyer pour cette messagerie, ou nil.
    static func htmlPour(_ texte: String, _ s: Source) -> String? { possible(s) && aDesMarques(texte) ? versHtml(texte) : nil }

    static func echapper(_ t: String) -> String {
        t.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;").replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;").replacingOccurrences(of: "'", with: "&#39;")
    }

    /// Texte brut → HTML avec les styles ; les retours à la ligne deviennent <br>.
    static func versHtml(_ texte: String) -> String {
        var morceaux: [(String, Bool)] = []
        let ns = texte as NSString
        var i = 0
        for b in bloc.matches(in: texte, range: NSRange(location: 0, length: ns.length)) {
            var avant = ns.substring(with: NSRange(location: i, length: b.range.location - i))
            if avant.hasSuffix("\n") { avant.removeLast() }
            lignes(avant, &morceaux)
            morceaux.append(("<pre><code>" + echapper(ns.substring(with: b.range(at: 1))) + "</code></pre>", true))
            i = b.range.location + b.range.length
            if i < ns.length && ns.character(at: i) == 10 { i += 1 }
        }
        lignes(ns.substring(from: i), &morceaux)
        var sb = ""
        for (k, m) in morceaux.enumerated() {
            if k > 0 && !m.1 && !morceaux[k - 1].1 { sb += "<br>" }
            sb += m.0
        }
        return sb
    }

    private static func lignes(_ seg: String, _ sortie: inout [(String, Bool)]) {
        if seg.isEmpty { return }
        let ls = seg.components(separatedBy: "\n")
        var i = 0
        while i < ls.count {
            let l = ls[i]
            if citation.trouve(l) {
                var g: [String] = []
                while i < ls.count && citation.trouve(ls[i]) { g.append(enLigne(citation.remplacer(ls[i]) { _ in "" })); i += 1 }
                sortie.append(("<blockquote>" + g.joined(separator: "<br>") + "</blockquote>", true))
            } else if puce.trouve(l) {
                var g: [String] = []
                while i < ls.count && puce.trouve(ls[i]) { g.append("<li>" + enLigne(puce.remplacer(ls[i]) { _ in "" }) + "</li>"); i += 1 }
                sortie.append(("<ul>" + g.joined() + "</ul>", true))
            } else if let n = numero.premier(l) {
                let debut = Int(n[1]) ?? 1
                var g: [String] = []
                while i < ls.count && numero.trouve(ls[i]) { g.append("<li>" + enLigne(numero.remplacer(ls[i]) { _ in "" }) + "</li>"); i += 1 }
                sortie.append(((debut == 1 ? "<ol>" : "<ol start=\"\(debut)\">") + g.joined() + "</ol>", true))
            } else {
                sortie.append((enLigne(l), false)); i += 1
            }
        }
    }

    private static func enLigne(_ brut: String) -> String {
        var codes: [String] = [], liens: [(String, String)] = []
        var t = code.remplacer(brut) { g in codes.append(g[1]); return "\u{0}\(codes.count - 1)\u{0}" }
        t = lien.remplacer(t) { g in liens.append((g[1], g[2])); return "\u{1}\(liens.count - 1)\u{1}" }
        t = styles(echapper(t))
        t = NSRegularExpression("\u{1}(\\d+)\u{1}").remplacer(t) { g in
            let (lib, url) = liens[Int(g[1]) ?? 0]
            return "<a href=\"" + echapper(url) + "\">" + styles(echapper(lib)) + "</a>"
        }
        return NSRegularExpression("\u{0}(\\d+)\u{0}").remplacer(t) { g in "<code>" + echapper(codes[Int(g[1]) ?? 0]) + "</code>" }
    }

    private static func styles(_ e: String) -> String {
        var t = gras.remplacer(e) { "<strong>" + $0[1] + "</strong>" }
        t = souligne.remplacer(t) { "<u>" + $0[1] + "</u>" }
        t = italique.remplacer(t) { "<em>" + $0[1] + "</em>" }
        t = barre.remplacer(t) { "<del>" + $0[1] + "</del>" }
        return masque.remplacer(t) { "<span data-mx-spoiler>" + $0[1] + "</span>" }
    }

    /// Texte sans les marques (champ body).
    static func texteSimple(_ t: String) -> String {
        var codes: [String] = []
        var r = bloc.remplacer(t) { g in codes.append(g[1]); return "\u{0}\(codes.count - 1)\u{0}" }
        r = code.remplacer(r) { g in codes.append(g[1]); return "\u{0}\(codes.count - 1)\u{0}" }
        r = lien.remplacer(r) { $0[1] + " (" + $0[2] + ")" }
        for x in [gras, souligne, italique, barre, masque] { r = x.remplacer(r) { $0[1] } }
        return NSRegularExpression("\u{0}(\\d+)\u{0}").remplacer(r) { codes[Int($0[1]) ?? 0] }
    }

    /// HTML d'un de vos messages → texte avec les marques, pour le modifier.
    static func versMarques(_ html: String) -> String {
        var t = html.replacingOccurrences(of: "(?s)<mx-reply>.*?</mx-reply>", with: "", options: .regularExpression)
        t = NSRegularExpression("(?is)<pre[^>]*>\\s*(?:<code[^>]*>)?(.*?)(?:</code>)?\\s*</pre>").remplacer(t) { "\u{2}```\n" + $0[1].trimmingCharacters(in: .newlines) + "\n```\u{2}" }
        t = NSRegularExpression("(?is)<blockquote[^>]*>(.*?)</blockquote>").remplacer(t) { g in
            "\u{2}" + g[1].components(separatedBy: "<br>").filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }.map { "> " + $0.trimmingCharacters(in: .whitespaces) }.joined(separator: "\n") + "\u{2}"
        }
        t = NSRegularExpression("(?is)<ol([^>]*)>(.*?)</ol>").remplacer(t) { g in
            var n = Int(NSRegularExpression(#"start\s*=\s*"?(\d+)"#).premier(g[1])?[1] ?? "1") ?? 1
            let items = NSRegularExpression("(?is)<li[^>]*>(.*?)</li>").matches(in: g[2], range: NSRange(location: 0, length: (g[2] as NSString).length))
                .map { (g[2] as NSString).substring(with: $0.range(at: 1)) }
            return "\u{2}" + items.map { defer { n += 1 }; return "\(n). " + $0.trimmingCharacters(in: .whitespaces) }.joined(separator: "\n") + "\u{2}"
        }
        t = NSRegularExpression("(?is)<ul[^>]*>(.*?)</ul>").remplacer(t) { g in
            let items = NSRegularExpression("(?is)<li[^>]*>(.*?)</li>").matches(in: g[1], range: NSRange(location: 0, length: (g[1] as NSString).length))
                .map { (g[1] as NSString).substring(with: $0.range(at: 1)) }
            return "\u{2}" + items.map { "- " + $0.trimmingCharacters(in: .whitespaces) }.joined(separator: "\n") + "\u{2}"
        }
        t = NSRegularExpression("(?is)<a\\s[^>]*href=\"([^\"]*)\"[^>]*>(.*?)</a>").remplacer(t) { g in g[1].hasPrefix("https://matrix.to/") ? g[2] : "[" + g[2] + "](" + g[1] + ")" }
        t = NSRegularExpression("(?is)<span[^>]*data-mx-spoiler[^>]*>(.*?)</span>").remplacer(t) { "||" + $0[1] + "||" }
        for (motif, rempl) in [("(?i)</?(strong|b)>", "*"), ("(?i)</?(em|i)>", "_"), ("(?i)</?(u|ins)>", "__"), ("(?i)</?(del|s|strike)>", "~"),
                               ("(?i)</?code[^>]*>", "`"), ("(?i)<br\\s*/?>", "\n"), ("(?i)</p>\\s*<p[^>]*>", "\n\n"), ("<[^>]+>", "")] {
            t = t.replacingOccurrences(of: motif, with: rempl, options: .regularExpression)
        }
        t = entites(t)
        t = t.replacingOccurrences(of: "\n?\u{2}+\n?", with: "\n", options: .regularExpression).replacingOccurrences(of: "\n{3,}", with: "\n\n", options: .regularExpression)
        return t.trimmingCharacters(in: .newlines)
    }

    static func entites(_ t: String) -> String {
        t.replacingOccurrences(of: "&lt;", with: "<").replacingOccurrences(of: "&gt;", with: ">").replacingOccurrences(of: "&quot;", with: "\"")
            .replacingOccurrences(of: "&#39;", with: "'").replacingOccurrences(of: "&nbsp;", with: " ").replacingOccurrences(of: "&amp;", with: "&")
    }

    /// Applique une action de la barre à la sélection (ou insère les marques au curseur).
    static func appliquer(_ texte: String, selection: Range<String.Index>?, _ a: Action) -> String {
        let sel = selection ?? texte.endIndex..<texte.endIndex
        let choisi = String(texte[sel])
        let remplace: String
        switch a {
        case .gras: remplace = "*\(choisi)*"
        case .italique: remplace = "_\(choisi)_"
        case .souligne: remplace = "__\(choisi)__"
        case .barre: remplace = "~\(choisi)~"
        case .masque: remplace = "||\(choisi)||"
        case .code: remplace = "`\(choisi)`"
        case .bloc: remplace = "```\n\(choisi)\n```"
        case .citation: remplace = choisi.isEmpty ? "> " : choisi.components(separatedBy: "\n").map { "> " + $0 }.joined(separator: "\n")
        case .puces: remplace = choisi.isEmpty ? "- " : choisi.components(separatedBy: "\n").map { "- " + $0 }.joined(separator: "\n")
        case .numeros: remplace = choisi.isEmpty ? "1. " : choisi.components(separatedBy: "\n").enumerated().map { "\($0.offset + 1). " + $0.element }.joined(separator: "\n")
        case .lien: remplace = "[\(choisi.isEmpty ? "texte" : choisi)](https://)"
        }
        var t = texte
        t.replaceSubrange(sel, with: remplace)
        return t
    }

    // MARK: Affichage du HTML reçu

    /// HTML simple des messageries → texte mis en forme (gras, italique, barré, souligné, code, liens, listes, citations).
    static func affichage(_ html: String, taille: CGFloat = 16) -> AttributedString {
        var sortie = AttributedString()
        var gras = 0, ital = 0, barre = 0, soul = 0, code = 0, cite = 0, masque = 0
        var lienCourant: URL? = nil
        var listes: [(ordonnee: Bool, n: Int)] = []
        let ns = html as NSString
        let balise = NSRegularExpression("<(/?)([a-zA-Z0-9-]+)([^>]*)>")
        var pos = 0
        func ajouter(_ brut: String) {
            let t = entites(brut)
            if t.isEmpty { return }
            var a = AttributedString(t)
            var f = Font.system(size: taille, weight: gras > 0 ? .semibold : .regular, design: code > 0 ? .monospaced : .default)
            if ital > 0 { f = f.italic() }
            a.font = f
            if barre > 0 { a.strikethroughStyle = .single }
            if soul > 0 { a.underlineStyle = .single }
            if cite > 0 { a.foregroundColor = .secondary }
            if masque > 0 { a.backgroundColor = .gray; a.foregroundColor = .gray }
            if let lienCourant { a.link = lienCourant; a.underlineStyle = .single }
            sortie += a
        }
        for m in balise.matches(in: html, range: NSRange(location: 0, length: ns.length)) {
            ajouter(ns.substring(with: NSRange(location: pos, length: m.range.location - pos)))
            pos = m.range.location + m.range.length
            let ferme = ns.substring(with: m.range(at: 1)) == "/"
            let nom = ns.substring(with: m.range(at: 2)).lowercased()
            let attrs = ns.substring(with: m.range(at: 3))
            let d = ferme ? -1 : 1
            switch nom {
            case "strong", "b": gras = max(0, gras + d)
            case "em", "i": ital = max(0, ital + d)
            case "del", "s", "strike": barre = max(0, barre + d)
            case "u", "ins": soul = max(0, soul + d)
            case "code": code = max(0, code + d)
            case "pre": code = max(0, code + d); if !ferme && !sortie.characters.isEmpty { ajouter("\n") }
            case "span": if attrs.contains("data-mx-spoiler") { masque = max(0, masque + d) }
            case "blockquote":
                cite = max(0, cite + d)
                if !ferme { if !sortie.characters.isEmpty && sortie.characters.last != "\n" { ajouter("\n") }; ajouter("▎ ") } else { ajouter("\n") }
            case "br": ajouter("\n"); if cite > 0 { ajouter("▎ ") }
            case "p": if ferme { ajouter("\n") }
            case "a":
                if ferme { lienCourant = nil }
                else if let h = NSRegularExpression(#"href="([^"]*)""#).premier(attrs)?[1] { lienCourant = URL(string: entites(h)) }
            case "ul", "ol":
                if ferme { _ = listes.popLast(); if listes.isEmpty { ajouter("\n") } }
                else {
                    if !sortie.characters.isEmpty && sortie.characters.last != "\n" { ajouter("\n") }
                    let start = Int(NSRegularExpression(#"start="?(\d+)"#).premier(attrs)?[1] ?? "1") ?? 1
                    listes.append((nom == "ol", start))
                }
            case "li":
                if !ferme {
                    if var l = listes.last {
                        ajouter(String(repeating: "   ", count: max(0, listes.count - 1)) + (l.ordonnee ? "\(l.n). " : "• "))
                        l.n += 1; listes[listes.count - 1] = l
                    }
                } else { ajouter("\n") }
            default: break
            }
        }
        ajouter(ns.substring(from: pos))
        // Retours à la ligne en trop à la fin
        while let c = sortie.characters.last, c == "\n" { sortie.removeSubrange(sortie.characters.index(before: sortie.endIndex)..<sortie.endIndex) }
        return sortie
    }
}

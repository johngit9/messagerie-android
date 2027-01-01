import Foundation

/// Anti-spam local : score de risque de 0 à 100 pour les conversations d'expéditeurs inconnus.
/// Tout reste sur l'iPhone : rien n'est signalé ni envoyé aux messageries.
final class Spam: @unchecked Sendable {
    static let partage = Spam()
    static let seuil = 60

    struct Verdict: Hashable {
        let score: Int; let raisons: [String]; var manuel = false
        var estSpam: Bool { score >= Spam.seuil }
        var douteux: Bool { score >= 30 && score < Spam.seuil }
    }

    private let v = NSLock()
    private let p = UserDefaults.standard
    private var manuels: [String: Bool] = [:]
    private var ia: [String: Bool] = [:]
    private var motsSpam: [String: Int] = [:], motsOk: [String: Int] = [:]
    private var docsSpam = 0, docsOk = 0

    init() {
        manuels = (p.dictionary(forKey: "spam.manuels") as? [String: Bool]) ?? [:]
        ia = (p.dictionary(forKey: "spam.ia") as? [String: Bool]) ?? [:]
        motsSpam = (p.dictionary(forKey: "spam.motsSpam") as? [String: Int]) ?? [:]
        motsOk = (p.dictionary(forKey: "spam.motsOk") as? [String: Int]) ?? [:]
        docsSpam = p.integer(forKey: "spam.docsSpam"); docsOk = p.integer(forKey: "spam.docsOk")
    }

    private func sauver() {
        func garder(_ m: [String: Int]) -> [String: Int] { Dictionary(uniqueKeysWithValues: m.sorted { $0.value > $1.value }.prefix(3000).map { ($0.key, $0.value) }) }
        p.set(manuels, forKey: "spam.manuels"); p.set(ia, forKey: "spam.ia")
        p.set(garder(motsSpam), forKey: "spam.motsSpam"); p.set(garder(motsOk), forKey: "spam.motsOk")
        p.set(docsSpam, forKey: "spam.docsSpam"); p.set(docsOk, forKey: "spam.docsOk")
    }

    func oublier() { v.lock(); manuels = [:]; ia = [:]; motsSpam = [:]; motsOk = [:]; docsSpam = 0; docsOk = 0; sauver(); v.unlock() }
    var nombreAppris: Int { docsSpam + docsOk }

    private static let raccourcis: Set<String> = ["bit.ly", "tinyurl.com", "t.co", "cutt.ly", "is.gd", "rb.gy", "shorturl.at", "ow.ly", "s.id", "tiny.cc",
        "urlz.fr", "goo.gl", "t.ly", "lnkd.in", "shorturl.com", "rebrand.ly", "v.gd", "qrco.de", "bit.do", "x.gd"]
    private static let extensions: Set<String> = ["xyz", "top", "click", "live", "online", "site", "icu", "buzz", "info", "shop", "store", "vip",
        "monster", "cyou", "rest", "sbs", "cfd", "lol", "work", "support", "help", "app", "link", "page"]
    private static let marques: [(String, [String])] = [
        ("laposte", ["laposte.fr", "laposte.net"]), ("colissimo", ["colissimo.fr", "laposte.fr"]), ("chronopost", ["chronopost.fr"]),
        ("dpd", ["dpd.fr", "dpd.com"]), ("dhl", ["dhl.com", "dhl.fr"]), ("ups", ["ups.com"]), ("mondialrelay", ["mondialrelay.fr"]),
        ("relais", ["mondialrelay.fr"]), ("ameli", ["ameli.fr"]), ("impots", ["impots.gouv.fr"]), ("antai", ["antai.gouv.fr"]),
        ("caf", ["caf.fr"]), ("cpf", ["moncompteformation.gouv.fr"]), ("netflix", ["netflix.com"]), ("paypal", ["paypal.com", "paypal.fr"]),
        ("amazon", ["amazon.fr", "amazon.com"]), ("vinted", ["vinted.fr"]), ("credit", []), ("banque", []), ("sg", ["societegenerale.fr"]),
        ("bnp", ["mabanque.bnpparibas"]), ("lcl", ["lcl.fr"]), ("ca-", ["credit-agricole.fr"]), ("orange", ["orange.fr"]), ("sfr", ["sfr.fr"]),
        ("free", ["free.fr"]), ("bouygues", ["bouyguestelecom.fr"]), ("edf", ["edf.fr"]), ("engie", ["engie.fr"]),
        ("crit", ["critair.fr", "certificat-air.gouv.fr"]), ("ants", ["ants.gouv.fr"]),
    ]
    private static let themes: [(NSRegularExpression, String)] = [
        (NSRegularExpression(#"(?i)\b(colis|livraison|livreur|frais de (port|livraison|douane)|reprogramm\w*|adresse incompl[eè]te)"#), "colis ou livraison"),
        (NSRegularExpression(#"(?i)\b(amende|antai|contravention|infraction|majoration)"#), "amende"),
        (NSRegularExpression(#"(?i)\b(carte vitale|ameli|remboursement|trop[- ]per[çc]u|cpf|compte formation)"#), "remboursement ou aide"),
        (NSRegularExpression(#"(?i)\b(compte (bloqu|suspendu|d[ée]sactiv)\w*|activit[ée] (inhabituelle|suspecte)|opposition|virement|conseiller bancaire|banque)"#), "compte bancaire"),
        (NSRegularExpression(#"(?i)\b(gagn[ée]|cadeau|f[ée]licitations|tirage au sort|lot|r[ée]compense|offert)"#), "gain ou cadeau"),
        (NSRegularExpression(#"(?i)\b(code de (v[ée]rification|confirmation)|mot de passe|identifiant|mettre? [àa] jour vos (informations|coordonn[ée]es))"#), "demande d'identifiants"),
        (NSRegularExpression(#"(?i)\b(crypto|bitcoin|investissement|rendement|trading|placement)"#), "investissement"),
        (NSRegularExpression(#"(?i)\b(maman|papa)\b.{0,40}\b(nouveau num[ée]ro|t[ée]l[ée]phone cass[ée])"#), "« nouveau numéro » d'un proche"),
    ]
    private static let urgence = NSRegularExpression(#"(?i)\b(urgent|imm[ée]diatement|dernier (rappel|d[ée]lai|avis)|avant (minuit|ce soir|24 ?h|48 ?h)|sous (24|48) ?h|aujourd'hui seulement|expire|sinon)"#)
    private static let lien = NSRegularExpression(#"(?i)(?:https?://)?((?:[a-z0-9-]+\.)+[a-z]{2,})(?:/[^\s]*)?"#)
    private static let motRe = NSRegularExpression(#"[\p{L}\p{N}][\p{L}\p{N}.-]{2,}"#)

    private func mots(_ t: String) -> Set<String> {
        let l = t.lowercased(), ns = l as NSString
        return Set(Spam.motRe.matches(in: l, range: NSRange(location: 0, length: ns.length)).map { ns.substring(with: $0.range).trimmingCharacters(in: CharacterSet(charactersIn: ".")) })
    }
    private func cleIA(_ c: Conversation) -> String { "\(c.cle)@\(c.derniere)" }

    func evaluer(_ c: Conversation, connuCarnet: Bool) -> Verdict {
        v.lock(); defer { v.unlock() }
        if let m = manuels[c.cle] { return m ? Verdict(score: 100, raisons: ["Marqué comme spam par vous"], manuel: true) : Verdict(score: 0, raisons: [], manuel: true) }
        if c.estGroupe || c.source == .teams || c.messages.contains(where: \.deMoi) { return Verdict(score: 0, raisons: []) }
        let recus = c.messages.filter { !$0.deMoi }.suffix(5)
        if recus.isEmpty { return Verdict(score: 0, raisons: []) }
        let texte = recus.map(\.texteUtile).joined(separator: "\n")
        var score = 0
        var raisons: [String] = []
        if connuCarnet { score -= 40 } else { score += 15; raisons.append("expéditeur inconnu") }
        let ns = texte as NSString
        let domaines = Spam.lien.matches(in: texte, range: NSRange(location: 0, length: ns.length)).map { ns.substring(with: $0.range(at: 1)).lowercased() }
            .map { $0.hasPrefix("www.") ? String($0.dropFirst(4)) : $0 }
            .filter { d in let ext = d.components(separatedBy: ".").last ?? ""; return ext.count >= 2 && ext.contains(where: \.isLetter) && d.contains(".") }
        if !domaines.isEmpty { score += 15; raisons.append("contient un lien") }
        if let d = domaines.first(where: { Spam.raccourcis.contains($0) }) { score += 20; raisons.append("lien raccourci (\(d)) qui cache la vraie adresse") }
        if let d = domaines.first(where: { Spam.extensions.contains($0.components(separatedBy: ".").last ?? "") }) {
            score += 15; raisons.append("adresse en .\(d.components(separatedBy: ".").last ?? ""), souvent utilisée par les arnaques")
        }
        for d in domaines {
            if let (marque, _) = Spam.marques.first(where: { (m, off) in d.contains(m) && !off.contains { d == $0 || d.hasSuffix("." + $0) } }) {
                score += 35; raisons.append("« \(d) » imite \(marque.trimmingCharacters(in: CharacterSet(charactersIn: "-"))) sans être son site officiel"); break
            }
        }
        let officiels = Set(Spam.marques.flatMap(\.1))
        if !domaines.isEmpty && domaines.allSatisfy({ d in officiels.contains { d == $0 || d.hasSuffix("." + $0) } }) { score -= 30 }
        let th = Spam.themes.filter { $0.0.trouve(texte) }.map(\.1)
        if !th.isEmpty { score += min(30, 15 * th.count); raisons.append("sujet typique des arnaques : " + th.joined(separator: ", ")) }
        if Spam.urgence.trouve(texte) { score += 15; raisons.append("pousse à agir vite") }
        if !domaines.isEmpty && !th.isEmpty { score += 10 }
        if docsSpam > 0 && docsOk > 0 {
            let ts = Double(motsSpam.values.reduce(0, +)), to = Double(motsOk.values.reduce(0, +))
            var lo = log(Double(docsSpam) / Double(docsOk))
            for w in mots(texte) { lo += log(Double((motsSpam[w] ?? 0) + 1) / (ts + 1000)) - log(Double((motsOk[w] ?? 0) + 1) / (to + 1000)) }
            let apport = max(-35, min(35, Int(lo * 4)))
            if apport >= 10 { raisons.append("ressemble aux messages que vous avez marqués comme spam") }
            score += apport
        }
        if let a = ia[cleIA(c)] { if a { score += 30; raisons.append("l'IA y voit une arnaque probable") } else { score -= 25 } }
        return Verdict(score: max(0, min(100, score)), raisons: raisons)
    }

    func marquer(_ c: Conversation, spam: Bool) {
        v.lock(); defer { v.unlock() }
        let avant = manuels[c.cle]
        manuels[c.cle] = spam
        let ws = mots(c.messages.filter { !$0.deMoi }.suffix(5).map(\.texteUtile).joined(separator: "\n"))
        if let avant, avant != spam {
            for w in ws { if avant { if let n = motsSpam[w] { motsSpam[w] = n <= 1 ? nil : n - 1 } } else { if let n = motsOk[w] { motsOk[w] = n <= 1 ? nil : n - 1 } } }
            if avant { docsSpam = max(0, docsSpam - 1) } else { docsOk = max(0, docsOk - 1) }
        }
        if avant != spam {
            for w in ws { if spam { motsSpam[w, default: 0] += 1 } else { motsOk[w, default: 0] += 1 } }
            if spam { docsSpam += 1 } else { docsOk += 1 }
        }
        sauver()
    }

    func iaAVerifier(_ c: Conversation, _ verdict: Verdict) -> Bool { v.lock(); defer { v.unlock() }; return !verdict.manuel && verdict.douteux && ia[cleIA(c)] == nil }
    func noterIA(_ c: Conversation, spam: Bool) { v.lock(); ia[cleIA(c)] = spam; sauver(); v.unlock() }
}

import Foundation

/// Liens Telegram (t.me/nom, tg://resolve?domain=nom) touchés dans un message : ouverts dans Messagerie
/// par la passerelle de votre serveur (commande « start-chat » au robot, rien n'est envoyé au contact).
/// Les invitations (t.me/+code) et les autres liens restent ouverts dans Telegram ou le navigateur.
enum LiensTelegram {
    private static let hotes: Set<String> = ["t.me", "telegram.me", "telegram.dog"]
    private static let reserves: Set<String> = ["addstickers", "addemoji", "addtheme", "setlanguage", "share", "proxy", "socks", "login",
                                                "confirmphone", "bg", "invoice", "giftcode", "boost", "addlist", "c", "m", "contact", "iv", "k", "a", "z", "s", "joinchat"]

    static func estNomValide(_ n: String) -> Bool {
        n.range(of: #"^[A-Za-z]\w{3,30}[A-Za-z0-9]$"#, options: .regularExpression) != nil
    }

    /// Nom Telegram désigné par le lien, ou nil si Messagerie ne sait pas l'ouvrir.
    static func nom(_ u: URL) -> String? {
        if u.scheme?.lowercased() == "tg" {
            guard u.host?.lowercased() == "resolve", let d = URLComponents(url: u, resolvingAgainstBaseURL: false)?.queryItems?.first(where: { $0.name == "domain" })?.value, estNomValide(d) else { return nil }
            return d
        }
        guard let s = u.scheme?.lowercased(), s == "https" || s == "http",
              let h = u.host?.lowercased(), hotes.contains(h.hasPrefix("www.") ? String(h.dropFirst(4)) : h) else { return nil }
        let segments = u.pathComponents.filter { $0 != "/" && !$0.isEmpty }
        guard let premier = segments.first else { return nil }
        if premier == "s", segments.count > 1, estNomValide(segments[1]) { return segments[1] }
        if premier.hasPrefix("+") || reserves.contains(premier.lowercased()) { return nil }
        return estNomValide(premier) ? premier : nil
    }
}

import Foundation
import CryptoKit
import UIKit

/// Connexion d'un nouvel appareil par QR code (même format que les apps Android et Mac).
///
/// L'appareil configuré chiffre sa configuration (AES-256-GCM, clé aléatoire) et la dépose sur le relais
/// (POST /appairage, jeton du relais). Le QR contient les adresses du relais, le code de retrait et la clé :
/// le relais ne voit jamais la configuration en clair. Usage unique, 3 minutes.
/// QR : messagerie://appairage?v=1&c=<code>&k=<clé base64url>&r=<adresse>&r=<adresse>…
enum Appairage {
    struct Lien { let relais: [String]; let code: String; let cle: Data }
    struct Recu { let appareil: String; let config: String; let contenu: [String] }
    struct Session { let base: String; let code: String; let expire: Date; let lien: String }

    static func b64url(_ d: Data) -> String {
        d.base64EncodedString().replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "")
    }
    static func deB64url(_ s: String) -> Data? {
        var t = s.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        while t.count % 4 != 0 { t += "=" }
        return Data(base64Encoded: t)
    }

    /// Lit le texte d'un QR code ; nil si ce n'est pas un QR de connexion de Messagerie.
    static func lire(_ texte: String) -> Lien? {
        guard let u = URLComponents(string: texte.trimmingCharacters(in: .whitespacesAndNewlines)), u.scheme == "messagerie", u.host == "appairage" else { return nil }
        let q = u.queryItems ?? []
        guard let code = q.first(where: { $0.name == "c" })?.value, code.range(of: "^[A-Za-z0-9_-]{20,64}$", options: .regularExpression) != nil,
              let k = q.first(where: { $0.name == "k" })?.value, let cle = deB64url(k), cle.count == 32 else { return nil }
        var relais: [String] = []
        for r in q where r.name == "r" {
            guard let v = r.value?.trimmingCharacters(in: .whitespaces).trimmingCharacters(in: CharacterSet(charactersIn: "/")),
                  v.hasPrefix("http://") || v.hasPrefix("https://"), !relais.contains(v) else { continue }
            relais.append(v)
        }
        return relais.isEmpty ? nil : Lien(relais: relais, code: code, cle: cle)
    }

    /// Retire la configuration sur le relais (usage unique) et la déchiffre.
    static func recuperer(_ l: Lien) async throws -> Recu {
        guard let base = await Http.premiereQuiRepond(l.relais, test: { a in
            [200, 401].contains((try? await Http.requete(a + "/etat", delaiMs: 5_000))?.code ?? 0)
        }) else { throw Injoignable("Relais injoignable depuis cet iPhone. Il doit être sur le même réseau que le serveur (ou sur le VPN).") }
        let r = try await Http.requete("\(base)/appairage/\(Http.enc(l.code))", delaiMs: 10_000)
        if r.code == 404 { throw ErreurSimple("Ce QR code a expiré ou a déjà servi. Affichez-en un nouveau sur l'autre appareil.") }
        guard r.code == 200, let donnees = r.json?.s("donnees"), let octets = deB64url(donnees) else { throw ErreurHttp(code: r.code, chemin: "/appairage") }
        let clair: Data
        do { clair = try AES.GCM.open(try AES.GCM.SealedBox(combined: octets), using: SymmetricKey(data: l.cle)) }
        catch { throw ErreurSimple("Configuration illisible : le QR code ne correspond pas.") }
        let texte = String(decoding: clair, as: UTF8.self)
        let j = Json.lire(texte) ?? [:]
        var contenu: [String] = []
        if j.aCle("matrix") { contenu.append("serveur Matrix") }
        if j.aCle("relais") { contenu.append("relais Element") }
        if !(j.o("ollama")?.s("adresses").isEmpty ?? true) { contenu.append("IA (Ollama)") }
        return Recu(appareil: j.s("appareil").nonVide ?? "un autre appareil", config: texte, contenu: contenu)
    }

    /// Dépose la configuration chiffrée de cet iPhone sur le relais et renvoie le lien à mettre dans le QR code.
    static func creer(_ cfg: Config) async throws -> Session {
        guard cfg.relaisConfigure else { throw Injoignable("Le relais n'est pas configuré sur cet iPhone : il sert à transmettre la configuration.") }
        let adresses = Config.liste(cfg.relaisUrls).filter { u in
            guard let h = URLComponents(string: u)?.host?.lowercased() else { return false }
            return h != "localhost" && !h.hasPrefix("127.") && h != "::1"
        }
        if adresses.isEmpty { throw Injoignable("Aucune adresse du relais joignable depuis un autre appareil.") }
        let jeton = cfg.relaisJeton
        guard let base = await Http.premiereQuiRepond(adresses, test: { a in ((try? await Http.requete(a + "/etat", jeton: jeton, delaiMs: 5_000))?.code ?? 0) == 200 })
        else { throw Injoignable("Relais injoignable : le serveur est-il allumé ?") }
        let cle = SymmetricKey(size: .bits256)
        var j = Json.lire(cfg.exporterJson()) ?? [:]
        j["appareil"] = await UIDevice.current.name
        guard let scelle = try AES.GCM.seal(Json.donnees(j), using: cle).combined else { throw ErreurSimple("chiffrement impossible") }
        let r = try await Http.requete("\(base)/appairage", methode: "POST", jeton: jeton, corps: Json.texte(["donnees": b64url(scelle)]), delaiMs: 10_000)
        if r.code == 404 { throw ErreurSimple("Le relais ne connaît pas encore l'appairage : il doit être mis à jour.") }
        guard r.code == 200, let rep = r.json, let code = rep.s("code").nonVide else { throw ErreurHttp(code: r.code, chemin: "/appairage") }
        var c = URLComponents()
        c.scheme = "messagerie"; c.host = "appairage"
        c.queryItems = [URLQueryItem(name: "v", value: "1"), URLQueryItem(name: "c", value: code),
                        URLQueryItem(name: "k", value: b64url(cle.withUnsafeBytes { Data($0) }))] + adresses.map { URLQueryItem(name: "r", value: $0) }
        let expire = rep.ln("expire").map { dateDe($0) } ?? Date().addingTimeInterval(180)
        return Session(base: base, code: code, expire: expire, lien: c.string ?? "")
    }

    static func etat(_ cfg: Config, _ s: Session) async -> (recupere: Bool, expire: Bool) {
        guard let r = try? await Http.requete("\(s.base)/appairage-etat?code=\(Http.enc(s.code))", jeton: cfg.relaisJeton, delaiMs: 5_000), r.code == 200, let j = r.json
        else { return (false, Date() > s.expire) }
        return (j.b("recupere"), j.b("expire"))
    }

    static func annuler(_ cfg: Config, _ s: Session) async {
        _ = try? await Http.requete("\(s.base)/appairage/\(Http.enc(s.code))", methode: "DELETE", jeton: cfg.relaisJeton, delaiMs: 5_000)
    }
}

import Foundation

struct ErreurHttp: LocalizedError {
    let code: Int
    let chemin: String
    var errorDescription: String? { "erreur \(code) sur \(chemin)" }
}

struct Injoignable: LocalizedError {
    let message: String
    init(_ m: String) { message = m }
    var errorDescription: String? { message }
}

struct ErreurSimple: LocalizedError {
    let message: String
    init(_ m: String) { message = m }
    var errorDescription: String? { message }
}

enum Http {
    struct Reponse {
        let code: Int
        let corps: Data
        var texte: String { String(decoding: corps, as: UTF8.self) }
        var json: J? { Json.lire(corps) }
    }

    /// Session sans cache ni cookies ; les connexions restent ouvertes et resservent.
    static let session: URLSession = {
        let c = URLSessionConfiguration.default
        c.requestCachePolicy = .reloadIgnoringLocalCacheData
        c.urlCache = nil
        c.httpCookieStorage = nil
        c.waitsForConnectivity = false
        c.timeoutIntervalForResource = 300
        c.httpMaximumConnectionsPerHost = 8
        return URLSession(configuration: c)
    }()

    static func requete(_ url: String, methode: String = "GET", jeton: String? = nil, corps: String? = nil, delaiMs: Int = 8_000) async throws -> Reponse {
        guard let u = URL(string: url) else { throw Injoignable("adresse invalide : \(url)") }
        var r = URLRequest(url: u, timeoutInterval: Double(delaiMs) / 1000)
        r.httpMethod = methode
        if let jeton { r.setValue("Bearer \(jeton)", forHTTPHeaderField: "Authorization") }
        if let corps {
            r.httpBody = Data(corps.utf8)
            r.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        let (d, rep) = try await session.data(for: r)
        return Reponse(code: (rep as? HTTPURLResponse)?.statusCode ?? 0, corps: d)
    }

    /// Envoie des octets bruts (téléversement d'un média).
    static func envoyerOctets(_ url: String, jeton: String?, octets: Data, typeMime: String, delaiMs: Int = 120_000) async throws -> Reponse {
        guard let u = URL(string: url) else { throw Injoignable("adresse invalide") }
        var r = URLRequest(url: u, timeoutInterval: Double(delaiMs) / 1000)
        r.httpMethod = "POST"
        if let jeton { r.setValue("Bearer \(jeton)", forHTTPHeaderField: "Authorization") }
        r.setValue(typeMime, forHTTPHeaderField: "Content-Type")
        let (d, rep) = try await session.upload(for: r, from: octets)
        return Reponse(code: (rep as? HTTPURLResponse)?.statusCode ?? 0, corps: d)
    }

    /// Essaie toutes les adresses EN MÊME TEMPS et renvoie la première qui répond (test vrai), sinon nil.
    static func premiereQuiRepond(_ adresses: [String], test: @escaping @Sendable (String) async -> Bool) async -> String? {
        if adresses.isEmpty { return nil }
        return await withTaskGroup(of: String?.self) { g in
            for a in adresses { g.addTask { await test(a) ? a : nil } }
            for await r in g { if let r { g.cancelAll(); return r } }
            return nil
        }
    }

    /// Encode tout sauf les caractères alphanumériques (identifiants Matrix dans un chemin).
    static func enc(_ s: String) -> String {
        s.addingPercentEncoding(withAllowedCharacters: permisUrl) ?? s
    }
    private static let permisUrl = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")
}

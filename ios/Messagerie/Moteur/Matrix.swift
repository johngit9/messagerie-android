import Foundation

/// Adresse vérifiée du serveur, partagée entre les clients (évite une sonde à chaque appel).
actor MemoireAdresse {
    var bonne: String?
    var verifieLe: Date = .distantPast
    func recente() -> String? { Date().timeIntervalSince(verifieLe) < 120 ? bonne : nil }
    func noter(_ u: String?) { bonne = u; verifieLe = u == nil ? .distantPast : Date() }
    func oublierDelai() { verifieLe = .distantPast }
}

/// Client Matrix minimal (API Client-Server de Synapse), en appels HTTP directs.
/// Volontairement : aucun accusé de lecture public (sauf cas prévus), aucune présence imposée, aucun indicateur de frappe.
/// Les écritures (envoyer, réagir…) ne sont appelées que sur un appui de l'utilisateur.
final class Matrix: @unchecked Sendable {
    static let memoire = MemoireAdresse()
    static let filtreVeille = #"{"room":{"timeline":{"limit":1,"types":["m.room.message","m.room.redaction","m.reaction","m.sticker","org.matrix.msc3381.poll.start","m.poll.start","org.matrix.msc3381.poll.response","m.poll.response","com.beeper.message_send_status"]},"state":{"types":[]},"ephemeral":{"types":["m.receipt"]},"account_data":{"not_types":["*"]}},"presence":{"not_types":["*"]},"account_data":{"not_types":["*"]}}"#

    let cfg: Config
    private(set) var base = ""
    var utilisateur: String { cfg.matrixUtilisateur }
    var presence: String { cfg.presence }
    private let jeton: String

    init(_ cfg: Config) { self.cfg = cfg; jeton = cfg.matrixJeton }

    /// Essaie toutes les adresses saisies en même temps et garde la plus rapide.
    func connecter() async throws {
        guard cfg.matrixConfigure else { throw Injoignable("serveur Matrix non configuré") }
        if let b = await Matrix.memoire.recente() { base = b; return }
        let saisies = Config.liste(cfg.matrixUrls)
        var essais: [String] = []
        for u in ([cfg.derniereMatrix] + saisies) where !u.isEmpty && saisies.contains(u) && !essais.contains(u) { essais.append(u) }
        let j = jeton
        if let u = await Http.premiereQuiRepond(essais, test: { a in
            ((try? await Http.requete(a + "/_matrix/client/v3/account/whoami", jeton: j, delaiMs: 5_000))?.code ?? 0) == 200
        }) {
            base = u
            await Matrix.memoire.noter(u)
            if cfg.derniereMatrix != u { cfg.derniereMatrix = u }
            return
        }
        await Matrix.memoire.noter(nil)
        throw Injoignable("serveur Matrix injoignable : le serveur est-il allumé et joignable depuis cet iPhone (VPN) ?")
    }

    func get(_ chemin: String, delaiMs: Int = 8_000) async throws -> J {
        let r: Http.Reponse
        do { r = try await Http.requete(base + chemin, jeton: jeton, delaiMs: delaiMs) }
        catch { await Matrix.memoire.oublierDelai(); throw error }
        guard r.code == 200 else { throw ErreurHttp(code: r.code, chemin: chemin.avantPremier("?")) }
        return r.json ?? [:]
    }

    private func ecrire(_ chemin: String, _ methode: String, _ corps: Any, delaiMs: Int = 15_000, quoi: String) async throws -> J {
        try await connecter()
        let r = try await Http.requete(base + chemin, methode: methode, jeton: jeton, corps: Json.texte(corps), delaiMs: delaiMs)
        if r.code == 403 { throw ErreurSimple("refusé par le serveur (\(quoi))") }
        guard r.code == 200 else { throw ErreurHttp(code: r.code, chemin: quoi) }
        return r.json ?? [:]
    }

    private func txn() -> String { "messagerie-" + UUID().uuidString }
    private func salonChemin(_ salon: String) -> String { "/_matrix/client/v3/rooms/\(Http.enc(salon))" }

    func telecharger(_ chemin: String) async throws -> Data {
        let r = try await Http.requete(base + chemin, jeton: jeton, delaiMs: 60_000)
        guard r.code == 200 else { throw ErreurHttp(code: r.code, chemin: "média") }
        return r.corps
    }

    /// Envoie un texte — UNIQUEMENT sur le bouton « Envoyer ». Renvoie l'identifiant de l'événement.
    func envoyer(salon: String, texte: String, reponseA: String?, mentions: [String: String] = [:], formater: Bool = false,
                 fil: String? = nil, dernierDuFil: String? = nil) async throws -> String {
        let formate = formater && MiseEnForme.aDesMarques(texte)
        var contenu: J = ["msgtype": "m.text", "body": formate ? MiseEnForme.texteSimple(texte) : texte]
        if formate { contenu["format"] = "org.matrix.custom.html"; contenu["formatted_body"] = MiseEnForme.versHtml(texte) }
        // Mentions « @Nom » : lien vers le membre (la passerelle en fait une vraie mention)
        let presentes = mentions.filter { texte.contains("@" + $0.key) }
        if !presentes.isEmpty {
            var html = formater ? MiseEnForme.versHtml(texte) : MiseEnForme.echapper(texte).replacingOccurrences(of: "\n", with: "<br>")
            for (nom, id) in presentes.sorted(by: { $0.key.count > $1.key.count }) {
                html = html.replacingOccurrences(of: "@" + MiseEnForme.echapper(nom), with: "<a href=\"https://matrix.to/#/\(id)\">\(MiseEnForme.echapper(nom))</a>")
            }
            contenu["format"] = "org.matrix.custom.html"; contenu["formatted_body"] = html
            contenu["m.mentions"] = ["user_ids": Array(Set(presentes.values))]
        }
        if let fil {
            contenu["m.relates_to"] = ["rel_type": "m.thread", "event_id": fil, "is_falling_back": reponseA == nil,
                                       "m.in_reply_to": ["event_id": reponseA ?? dernierDuFil ?? fil]] as J
        } else if let reponseA {
            contenu["m.relates_to"] = ["m.in_reply_to": ["event_id": reponseA]]
        }
        return try await envoyerEvenement(salon: salon, type: "m.room.message", contenu: contenu)
    }

    /// Envoie un événement d'un type donné — UNIQUEMENT sur un appui de l'utilisateur.
    func envoyerEvenement(salon: String, type: String, contenu: J) async throws -> String {
        let j = try await ecrire("\(salonChemin(salon))/send/\(Http.enc(type))/\(Http.enc(txn()))", "PUT", contenu, delaiMs: 20_000, quoi: "envoi")
        return j.s("event_id")
    }

    /// Téléverse un fichier (avant un envoi demandé par l'utilisateur). Renvoie l'adresse mxc.
    func televerser(_ octets: Data, typeMime: String, nom: String) async throws -> String {
        try await connecter()
        let u = try await Http.envoyerOctets("\(base)/_matrix/media/v3/upload?filename=\(Http.enc(nom))", jeton: jeton, octets: octets, typeMime: typeMime)
        guard u.code == 200 else { throw ErreurHttp(code: u.code, chemin: "téléversement") }
        guard let c = u.json?.s("content_uri").nonVide else { throw ErreurSimple("téléversement sans adresse") }
        return c
    }

    /// Pose une réaction — UNIQUEMENT sur un appui. Renvoie l'identifiant de la réaction.
    func reagir(salon: String, cible: String, emoji: String) async throws -> String {
        try await envoyerEvenement(salon: salon, type: "m.reaction", contenu: ["m.relates_to": ["rel_type": "m.annotation", "event_id": cible, "key": emoji]])
    }

    /// Retire une réaction ou supprime un message pour tous (rédaction) — UNIQUEMENT sur un appui / après confirmation.
    func rediger(salon: String, evenement: String, raison: String? = nil) async throws {
        var corps: J = [:]
        if let raison { corps["reason"] = raison }
        _ = try await ecrire("\(salonChemin(salon))/redact/\(Http.enc(evenement))/\(Http.enc(txn()))", "PUT", corps, quoi: "suppression")
    }

    /// Données privées du compte (jamais transmises aux contacts ni aux passerelles). nil si absentes.
    func lireDonneesCompte(_ type: String) async throws -> J? {
        try await connecter()
        let r = try await Http.requete("\(base)/_matrix/client/v3/user/\(Http.enc(utilisateur))/account_data/\(Http.enc(type))", jeton: jeton, delaiMs: 10_000)
        if r.code == 404 { return nil }
        guard r.code == 200 else { throw ErreurHttp(code: r.code, chemin: "données du compte") }
        return r.json
    }

    func ecrireDonneesCompte(_ type: String, _ contenu: J) async throws {
        _ = try await ecrire("/_matrix/client/v3/user/\(Http.enc(utilisateur))/account_data/\(Http.enc(type))", "PUT", contenu, quoi: "données du compte")
    }

    /// Lu reporté dans l'appli officielle (WhatsApp : en « read-self » par la passerelle du serveur ; SMS sur option).
    /// JAMAIS appelé pour Telegram, Signal ni LinkedIn.
    func marquerLuPasserelle(salon: String, evenement: String) async throws {
        _ = try await ecrire("\(salonChemin(salon))/read_markers", "POST", ["m.fully_read": evenement, "m.read": evenement], quoi: "lu")
    }

    /// Votre statut de présence — UNIQUEMENT quand vous le choisissez dans les Réglages.
    func definirPresence(_ etat: String) async throws {
        _ = try await ecrire("/_matrix/client/v3/presence/\(Http.enc(utilisateur))/status", "PUT", ["presence": etat], quoi: "présence")
    }

    /// Modifie un de VOS messages texte (m.replace) — UNIQUEMENT sur « Enregistrer la modification ».
    func modifier(salon: String, evenement: String, texte: String, formater: Bool) async throws -> String {
        let formate = formater && MiseEnForme.aDesMarques(texte)
        let simple = formate ? MiseEnForme.texteSimple(texte) : texte
        var nouveau: J = ["msgtype": "m.text", "body": simple]
        if formate { nouveau["format"] = "org.matrix.custom.html"; nouveau["formatted_body"] = MiseEnForme.versHtml(texte) }
        let contenu: J = ["msgtype": "m.text", "body": "* " + simple, "m.new_content": nouveau,
                          "m.relates_to": ["rel_type": "m.replace", "event_id": evenement]]
        return try await envoyerEvenement(salon: salon, type: "m.room.message", contenu: contenu)
    }

    /// Vote à un sondage — UNIQUEMENT sur un appui. Même format que le sondage reçu.
    func voter(salon: String, sondage: String, choix: [String], format: String) async throws -> String {
        let rel: J = ["rel_type": "m.reference", "event_id": sondage]
        if format == "stable" {
            return try await envoyerEvenement(salon: salon, type: "m.poll.response", contenu: ["m.selections": choix, "m.relates_to": rel])
        }
        return try await envoyerEvenement(salon: salon, type: "org.matrix.msc3381.poll.response",
                                          contenu: ["org.matrix.msc3381.poll.response": ["answers": choix], "m.relates_to": rel])
    }

    /// Un événement d'état du salon (lecture seule). nil s'il n'existe pas.
    func etatSalon(_ salon: String, _ type: String) async -> J? {
        guard (try? await connecter()) != nil else { return nil }
        guard let r = try? await Http.requete("\(base)\(salonChemin(salon))/state/\(Http.enc(type))/", jeton: jeton, delaiMs: 10_000), r.code == 200 else { return nil }
        return r.json
    }

    /// Rejoint un salon où la passerelle vous a invité (discussion demandée par vous).
    func rejoindre(_ salon: String) async throws {
        _ = try await ecrire("/_matrix/client/v3/join/\(Http.enc(salon))", "POST", J(), quoi: "rejoindre")
    }

    /// Membres d'un salon (lecture seule) : identifiant → nom affiché.
    func membres(_ salon: String) async throws -> [String: String] {
        try await connecter()
        let o = try await get("\(salonChemin(salon))/joined_members").o("joined") ?? [:]
        var r: [String: String] = [:]
        for (u, v) in o { r[u] = ((v as? J)?.s("display_name")).flatMap { $0.isEmpty || $0 == "null" ? nil : $0 } ?? u }
        return r
    }

    /// Peut-on écrire dans ce salon (sinon canal de diffusion), et type annoncé par la passerelle.
    func natureSalon(_ salon: String, moi: String) async throws -> (peutEcrire: Bool, type: String?) {
        try await connecter()
        let chemin = "\(salonChemin(salon))/state"
        var peutEcrire = true
        if let pl = try? await get("\(chemin)/m.room.power_levels/") {
            let users = pl.o("users") ?? [:]
            let mien = users[moi] != nil ? users.i(moi) : pl.i("users_default")
            let events = pl.o("events") ?? [:]
            let requis = events["m.room.message"] != nil ? events.i("m.room.message") : pl.i("events_default")
            peutEcrire = mien >= requis
        }
        var type: String? = nil
        if let r = try? await Http.requete(base + chemin, jeton: jeton, delaiMs: 10_000), r.code == 200, let a = Json.tableau(r.corps) as? [J] {
            type = a.first(where: { $0.s("type") == "m.bridge" || $0.s("type") == "uk.half-shot.bridge" })?.o("content")?.o("channel")?.s("fi.mau.room_type").nonVide
        }
        return (peutEcrire, type)
    }

    /// Quitte le salon — UNIQUEMENT après confirmation.
    func quitter(_ salon: String) async throws { _ = try await ecrire("\(salonChemin(salon))/leave", "POST", J(), quoi: "quitter le groupe") }

    /// Renomme le groupe pour tous — UNIQUEMENT après confirmation.
    func renommer(_ salon: String, _ nom: String) async throws {
        _ = try await ecrire("\(salonChemin(salon))/state/m.room.name/", "PUT", ["name": nom], quoi: "renommer le groupe")
    }

    /// Crée un salon privé avec ces invités (avant « create » de la passerelle) — UNIQUEMENT après confirmation.
    func creerSalon(nom: String, invites: [String]) async throws -> String {
        let j = try await ecrire("/_matrix/client/v3/createRoom", "POST", ["name": nom, "preset": "private_chat", "is_direct": false, "invite": invites] as J, delaiMs: 30_000, quoi: "création du salon")
        guard let id = j.s("room_id").nonVide else { throw ErreurSimple("salon créé sans identifiant") }
        return id
    }

    func inviter(_ salon: String, _ utilisateur: String) async throws {
        _ = try await ecrire("\(salonChemin(salon))/invite", "POST", ["user_id": utilisateur], delaiMs: 20_000, quoi: "ajouter le membre")
    }
    func retirer(_ salon: String, _ utilisateur: String) async throws {
        _ = try await ecrire("\(salonChemin(salon))/kick", "POST", ["user_id": utilisateur], delaiMs: 20_000, quoi: "retirer le membre")
    }

    /// Télécharge un média mxc://serveur/id (lecture seule).
    func media(_ mxc: String) async throws -> Data {
        try await connecter()
        let chemin = mxc.replacingOccurrences(of: "mxc://", with: "")
        if let d = try? await telecharger("/_matrix/client/v1/media/download/\(chemin)") { return d }
        return try await telecharger("/_matrix/media/v3/download/\(chemin)")
    }

    /// Miniature carrée d'une image mxc:// (photos de contact).
    func miniature(_ mxc: String, taille: Int = 128) async throws -> Data {
        try await connecter()
        let chemin = mxc.replacingOccurrences(of: "mxc://", with: "") + "?width=\(taille)&height=\(taille)&method=crop"
        if let d = try? await telecharger("/_matrix/client/v1/media/thumbnail/\(chemin)") { return d }
        if let d = try? await telecharger("/_matrix/media/v3/thumbnail/\(chemin)") { return d }
        return try await media(mxc)
    }

    /// « En train d'écrire » : attente longue, RÉCEPTION seulement. Aucun indicateur n'est envoyé.
    func attendreSaisie(salon: String, depuis: String?) async throws -> (String, [String]?) {
        try await connecter()
        let filtre: J = ["room": ["rooms": [salon], "timeline": ["limit": 0], "state": ["types": [String]()],
                                  "ephemeral": ["types": ["m.typing"]], "account_data": ["not_types": ["*"]]] as J,
                         "presence": ["not_types": ["*"]], "account_data": ["not_types": ["*"]]]
        var chemin = "/_matrix/client/v3/sync?set_presence=\(presence)&filter=\(Http.enc(Json.texte(filtre)))"
        chemin += depuis.map { "&timeout=25000&since=\(Http.enc($0))" } ?? "&timeout=0"
        let j = try await get(chemin, delaiMs: 40_000)
        let ev = j.o("rooms")?.o("join")?.o(salon)?.o("ephemeral")?.objets("events").last { $0.s("type") == "m.typing" }
        return (j.s("next_batch"), ev?.o("content")?.textes("user_ids"))
    }

    /// Attend un nouveau message (long-poll). Renvoie le jeton suivant et s'il y a du nouveau.
    func attendreNouveautes(depuis: String?, premierPlan: Bool = true) async throws -> (String, Bool) {
        try await connecter()
        let attente = premierPlan ? 30_000 : 55_000
        var chemin = "/_matrix/client/v3/sync?set_presence=\(presence)&filter=\(Http.enc(Matrix.filtreVeille))"
        chemin += depuis.map { "&timeout=\(attente)&since=\(Http.enc($0))" } ?? "&timeout=0"
        let j = try await get(chemin, delaiMs: attente + 15_000)
        var nouveau = false
        if depuis != nil, let salons = j.o("rooms")?.o("join") {
            for (_, v) in salons {
                guard let r = v as? J else { continue }
                if !(r.o("timeline")?.objets("events").isEmpty ?? true) || (premierPlan && !(r.o("ephemeral")?.objets("events").isEmpty ?? true)) { nouveau = true; break }
            }
        }
        return (j.s("next_batch"), nouveau)
    }
}

/// Avis d'échec des passerelles mautrix : « ⚠️ Your message may not have been bridged: <raison> ».
enum AlerteEnvoi {
    private static let avis = try! NSRegularExpression(pattern: #"^\x{26A0}\x{FE0F}?\s*Your (message|reaction|redaction) (may not have been|was not) bridged:?\s*(.*)$"#, options: [.dotMatchesLineSeparators])

    /// Message visé (event_id) et état (« incertain » / « echec », raison), ou nil.
    static func lire(_ e: J) -> (cible: String, etat: String, raison: String)? {
        guard e.s("type") == "m.room.message", let c = e.o("content"), c.s("msgtype") == "m.notice" else { return nil }
        let corps = c.s("body").trimmingCharacters(in: .whitespacesAndNewlines)
        guard let m = avis.firstMatch(in: corps, range: NSRange(corps.startIndex..., in: corps)) else { return nil }
        func g(_ i: Int) -> String { Range(m.range(at: i), in: corps).map { String(corps[$0]) } ?? "" }
        let rel = c.o("m.relates_to")
        guard let cible = rel?.o("m.in_reply_to")?.s("event_id").nonVide ?? rel?.s("event_id").nonVide else { return nil }
        if g(1) != "message" { return (cible, "", "") }
        return (cible, g(2) == "was not" ? "echec" : "incertain", g(3).trimmingCharacters(in: .whitespaces))
    }

    /// Raison en français, pour l'affichage.
    static func raison(_ anglais: String?) -> String {
        let t = (anglais ?? "").lowercased()
        if t.contains("google messages app is not responding") { return "Google Messages ne répond pas sur le téléphone" }
        if t.contains("phone is not responding") { return "le téléphone ne répond pas" }
        if t.contains("no sim") || t.contains("sim card") { return "aucune carte SIM détectée sur le téléphone" }
        if t.contains("not logged in") || t.contains("logged out") { return "la passerelle n'est plus connectée au compte" }
        if t.contains("timed out") || t.contains("timeout") { return "délai dépassé" }
        if t.contains("too large") { return "fichier trop lourd" }
        if t.contains("not supported") || t.contains("unsupported") { return "non pris en charge par cette messagerie" }
        return "la passerelle n'a pas confirmé l'envoi"
    }
}

/// Retire l'ancienne citation de repli (« > <@…> texte » puis ligne vide) en tête d'une réponse.
func sansCitation(_ corps: String) -> String {
    guard corps.hasPrefix("> ") else { return corps }
    let lignes = corps.components(separatedBy: "\n")
    guard let i = lignes.firstIndex(where: { !$0.hasPrefix(">") }) else { return corps }
    let reste = lignes[i...].drop(while: { $0.trimmingCharacters(in: .whitespaces).isEmpty }).joined(separator: "\n")
    return reste.isEmpty ? corps : reste
}

/// Lit un sondage (MSC3381 ou m.poll stable) : {question, reponses:[{id,texte}], max, format}. nil si illisible.
func lireSondage(_ c: J) -> J? {
    func texteDe(_ o: J?) -> String {
        guard let o else { return "" }
        if let t = o.s("org.matrix.msc1767.text").nonVide { return t }
        if let t = o.s("body").nonVide { return t }
        if let t = o.objets("m.text").first?.s("body").nonVide { return t }
        if let t = o.objets("org.matrix.msc1767.text").first?.s("body").nonVide { return t }
        return ""
    }
    let instable = c.o("org.matrix.msc3381.poll.start")
    guard let p = instable ?? c.o("m.poll") else { return nil }
    var liste: [J] = []
    for r in p.objets("answers") {
        guard let id = (r.s("id").nonVide ?? r.s("m.id").nonVide) else { continue }
        liste.append(["id": id, "texte": texteDe(r)])
    }
    if liste.isEmpty { return nil }
    return ["question": texteDe(p.o("question")).nonVide ?? "Sondage", "reponses": liste,
            "max": p.i("max_selections", 1), "format": instable != nil ? "msc3381" : "stable"]
}

let regexAppel = try! NSRegularExpression(pattern: #"(?i)^\s*(incoming|missed|started an?|unsupported)?\s*(voice |video |audio |group )?call\b|\bappel (entrant|manqué|vidéo|audio|vocal)"#)

extension NSRegularExpression {
    func trouve(_ t: String) -> Bool { firstMatch(in: t, range: NSRange(t.startIndex..., in: t)) != nil }
}

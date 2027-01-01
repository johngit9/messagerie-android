import Foundation

/// Relais Element (sur votre serveur) : garde la session chiffrée et sert l'historique déchiffré.
/// Recopie par morceaux (curseur « seq »). Écritures seulement sur un appui de l'utilisateur.
final class Relais: @unchecked Sendable {
    static let maxParPassage = 6_000
    static let memoire = MemoireAdresse()
    nonisolated(unsafe) static var versionInvitations: Int?

    let cfg: Config
    private var base = ""
    private let jeton: String

    init(_ cfg: Config) { self.cfg = cfg; jeton = cfg.relaisJeton }

    func connecter() async throws {
        guard cfg.relaisConfigure else { throw Injoignable("relais non configuré") }
        if let b = await Relais.memoire.recente() { base = b; return }
        let saisies = Config.liste(cfg.relaisUrls)
        var essais: [String] = []
        for u in ([cfg.dernierRelais] + saisies) where !u.isEmpty && saisies.contains(u) && !essais.contains(u) { essais.append(u) }
        let j = jeton
        if let u = await Http.premiereQuiRepond(essais, test: { a in
            ((try? await Http.requete(a + "/etat", jeton: j, delaiMs: 5_000))?.code ?? 0) == 200
        }) {
            base = u
            await Relais.memoire.noter(u)
            if cfg.dernierRelais != u { cfg.dernierRelais = u }
            return
        }
        await Relais.memoire.noter(nil)
        throw Injoignable("relais injoignable : le serveur est-il allumé ?")
    }

    private func get(_ chemin: String, delaiMs: Int = 15_000) async throws -> J {
        let r = try await Http.requete(base + chemin, jeton: jeton, delaiMs: delaiMs)
        guard r.code == 200 else { throw ErreurHttp(code: r.code, chemin: chemin.avantPremier("?")) }
        return r.json ?? [:]
    }

    private func post(_ chemin: String, _ corps: J, delaiMs: Int = 20_000) async throws -> Http.Reponse {
        try await connecter()
        return try await Http.requete(base + chemin, methode: "POST", jeton: jeton, corps: Json.texte(corps), delaiMs: delaiMs)
    }

    private func erreurDe(_ r: Http.Reponse, _ defaut: String) -> Error {
        let j = r.json
        if let e = j?.s("erreur").nonVide ?? j?.s("detail").nonVide { return ErreurSimple(e) }
        switch r.code {
        case 403: return ErreurSimple("refusé par le serveur (droits insuffisants)")
        case 404: return ErreurSimple("le relais ne connaît pas encore cette fonction (mettre à jour le relais)")
        default: return ErreurSimple("\(defaut) (erreur \(r.code))")
        }
    }

    private func retire(_ l: J) -> Bool { l.b("supprime") }

    /// Recopie dans l'archive tout ce que le relais a de nouveau.
    func synchroniser(_ archive: Archive) async throws -> Int {
        try await connecter()
        archive.purgerEchosElement()
        var apres = Int64(archive.curseur("element.seq") ?? "") ?? 0
        var total = 0
        while true {
            let j = try await get("/messages?apres=\(apres)&limite=2000&reactions=1", delaiMs: 30_000)
            let lignes = j.objets("messages")
            if lignes.isEmpty { break }
            var convs: [String: Conversation] = [:]
            var lot: [Message] = [], supprimes: [String] = [], reactions: [Reaction] = [], retirees: [String] = []
            for l in lignes {
                guard let eid = l.s("event_id").nonVide, !eid.hasPrefix("~"), let salon = l.s("salon").nonVide else { continue }
                let cle = "Element:\(eid)"
                if l.s("type") == "reaction" {
                    if retire(l) { retirees.append(cle); continue }
                    guard let cible = l.s("cible").nonVide, let emoji = l.s("cle").nonVide else { continue }
                    let moi = l.i("de_moi") == 1
                    reactions.append(Reaction(cle: cle, cible: "Element:\(cible)", conv: cleConv(.element, salon), emoji: emoji,
                                              auteur: moi ? "Vous" : (l.s("auteur").nonVide ?? "Quelqu'un"), deMoi: moi))
                    continue
                }
                if retire(l) { supprimes.append(cle); continue }
                let nomSalon = l.s("nom_salon")
                let conv = Conversation(cle: cleConv(.element, salon), source: .element, jid: salon,
                                        nom: (nomSalon.isEmpty || nomSalon == "null") ? "Element" : nomSalon,
                                        estGroupe: l.i("est_groupe") == 1, derniere: 0, messages: [])
                convs[conv.cle] = conv
                let type = l.s("type").nonVide ?? "texte"
                var duree: Double? = nil, media: String? = nil
                let brut = l.s("media")
                if !brut.isEmpty && brut != "null", let md = Json.lire(brut) {
                    duree = md.ln("duree").map { Double($0) / 1000 }
                    let mime = md.s("mimetype").nonVide ?? (type == "audio" ? "audio/ogg" : "application/octet-stream")
                    media = "element:\(eid)#\(mime)#" + md.s("nom").replacingOccurrences(of: "#", with: "")
                }
                let deMoi = l.i("de_moi") == 1
                let cite = l.s("reponse_a").hasPrefix("$") ? "Element:" + l.s("reponse_a") : nil
                let geo = l.s("geo").hasPrefix("geo:") ? l.s("geo") : nil
                let fil = l.s("fil").hasPrefix("$") ? "Element:" + l.s("fil") : nil
                let h = l.s("html")
                let html = (h != "null" && h.contains("<")) ? h.replacingOccurrences(of: "(?s)<mx-reply>.*?</mx-reply>", with: "", options: .regularExpression) : nil
                lot.append(Message(cle: cle, conv: conv.cle, date: l.l("ts"), deMoi: deMoi,
                                   auteur: deMoi ? "Vous" : (l.s("auteur").nonVide ?? "?"),
                                   texte: cite != nil ? sansCitation(l.s("texte")) : l.s("texte"), type: type, media: media, duree: duree,
                                   extra: Extra.de([("cite", cite), ("geo", geo), ("fil", fil), ("html", html)])))
            }
            archive.enregistrerConversations(Array(convs.values))
            archive.enregistrerMessages(lot)
            archive.supprimerMessages(supprimes)
            archive.enregistrerReactions(reactions)
            retirees.forEach { archive.oublierReactionCle($0) }
            total += lot.count
            apres = j.l("dernier", apres)
            archive.definirCurseur("element.seq", String(apres))
            if lignes.count < 2000 || total >= Relais.maxParPassage { break }
        }
        return total
    }

    /// Position de lecture sur vos autres appareils Element : conversation → date.
    func lus() async throws -> (Int, [String: Int64]) {
        try await connecter()
        let j = try await get("/lus")
        var r: [String: Int64] = [:]
        for l in j.objets("salons") { if let s = l.s("salon").nonVide, let ts = l.ln("ts") { r[cleConv(.element, s)] = ts } }
        return (j.i("lus_version"), r)
    }

    /// Attente longue : le relais répond dès qu'un message arrive ou que vos lectures changent.
    func attendre(apres: Int64, lusVersion: Int?) async throws -> (Bool, Int) {
        try await connecter()
        var chemin = "/messages?apres=\(apres)&attendre=25&limite=1"
        if let lusVersion { chemin += "&lus_version=\(lusVersion)" }
        let j = try await get(chemin, delaiMs: 45_000)
        let v = j.aCle("lus_version") ? j.i("lus_version") : (lusVersion ?? 0)
        let msgs = j.objets("messages").count
        let inv: Int? = j.aCle("invitations_version") ? j.i("invitations_version") : nil
        let invChange = inv != nil && Relais.versionInvitations != nil && inv != Relais.versionInvitations
        if let inv { Relais.versionInvitations = inv }
        return (msgs > 0 || invChange || (lusVersion != nil && v != lusVersion), v)
    }

    /// Salons de la passerelle WhatsApp → identifiant WhatsApp (numéro@s.whatsapp.net ou groupe@g.us).
    func salonsWhatsApp() async throws -> [String: String] {
        try await connecter()
        let j = try await get("/whatsapp/salons")
        var r: [String: String] = [:]
        for s in j.objets("salons") { if let sa = s.s("salon").nonVide, let jid = s.s("jid").nonVide { r[sa] = jid } }
        if j.s("statuts").hasPrefix("!") { r[j.s("statuts")] = "status@broadcast" }
        return r
    }

    /// Télécharge (et déchiffre côté relais) le média d'un message Element — lecture seule.
    func media(_ evenement: String) async throws -> Data {
        try await connecter()
        let r = try await Http.requete("\(base)/media?event=\(Http.enc(evenement))", jeton: jeton, delaiMs: 60_000)
        guard r.code == 200 else { throw ErreurHttp(code: r.code, chemin: "média") }
        return r.corps
    }

    /// Envoie une réponse Element — UNIQUEMENT sur le bouton « Envoyer ».
    func envoyer(salon: String, texte: String, reponseA: String?, html: String? = nil) async throws -> String {
        var d: J = ["salon": salon, "texte": html != nil ? MiseEnForme.texteSimple(texte) : texte]
        if let html { d["html"] = html }
        if let reponseA { d["reponse_a"] = reponseA }
        let r = try await post("/envoyer", d)
        guard r.code == 200 else { throw ErreurHttp(code: r.code, chemin: "envoi") }
        return r.json?.s("event_id") ?? ""
    }

    /// Envoie une photo, une vidéo, un vocal ou un fichier — UNIQUEMENT sur « Envoyer ». type : image, video, audio, fichier.
    func envoyerMedia(salon: String, octets: Data, nom: String, mimetype: String, type: String, dureeMs: Int64? = nil, largeur: Int? = nil, hauteur: Int? = nil) async throws -> String {
        var d: J = ["salon": salon, "nom": nom, "mimetype": mimetype, "type": type, "donnees": octets.base64EncodedString()]
        if let dureeMs { d["duree"] = dureeMs }
        if let largeur, largeur > 0 { d["largeur"] = largeur }
        if let hauteur, hauteur > 0 { d["hauteur"] = hauteur }
        let r = try await post("/envoyer-media", d, delaiMs: 180_000)
        if r.code == 413 { throw ErreurSimple("fichier trop lourd pour le relais (50 Mo au plus)") }
        guard r.code == 200 else { throw erreurDe(r, "envoi du fichier") }
        return r.json?.s("event_id") ?? ""
    }

    /// Modifie un de VOS messages Element — UNIQUEMENT sur « Enregistrer la modification ».
    func modifier(salon: String, evenement: String, texte: String, html: String? = nil) async throws {
        var d: J = ["salon": salon, "event_id": evenement, "texte": html != nil ? MiseEnForme.texteSimple(texte) : texte]
        if let html { d["html"] = html }
        let r = try await post("/modifier", d)
        switch r.code {
        case 200: return
        case 403: throw ErreurSimple("seuls vos propres messages peuvent être modifiés")
        default: throw erreurDe(r, "modification")
        }
    }

    /// Lu Element PUBLIC (m.read + m.fully_read) : choix de l'utilisateur, 24/11.
    func luPublic(salon: String, evenement: String) async throws {
        let r = try await post("/lu", ["salon": salon, "event_id": evenement], delaiMs: 10_000)
        guard r.code == 200 else { throw ErreurHttp(code: r.code, chemin: "lu") }
    }

    /// Accusés de lecture des contacts dans un salon Element : (identifiant, nom, date).
    func accuses(salon: String) async throws -> [(String, String, Int64)] {
        try await connecter()
        return try await get("/accuses?salon=" + Http.enc(salon), delaiMs: 10_000).objets("lecteurs").compactMap {
            let ts = $0.l("ts")
            return ts > 0 ? ($0.s("id"), $0.s("nom"), ts) : nil
        }
    }

    /// Qui écrit dans ce salon Element (lecture seule ; rien n'est envoyé).
    func saisie(salon: String) async -> [String]? {
        guard (try? await connecter()) != nil, let r = try? await Http.requete("\(base)/saisie?salon=\(Http.enc(salon))", jeton: jeton, delaiMs: 8_000), r.code == 200 else { return nil }
        return r.json?.objets("ecrivent").compactMap { $0.s("nom").nonVide }
    }

    /// Votre statut de présence Element, choisi dans les Réglages.
    func presence(_ etat: String) async throws {
        let r = try await post("/presence", ["presence": etat], delaiMs: 10_000)
        guard r.code == 200 else { throw ErreurHttp(code: r.code, chemin: "présence") }
    }

    /// Supprime pour tout le monde un de VOS messages Element — UNIQUEMENT après confirmation.
    func supprimer(salon: String, evenement: String) async throws {
        let r = try await post("/supprimer", ["salon": salon, "event_id": evenement], delaiMs: 15_000)
        guard r.code == 200 else { throw erreurDe(r, "suppression") }
    }

    /// Pose votre réaction Element — UNIQUEMENT sur votre appui.
    func reagir(salon: String, evenement: String, emoji: String) async throws -> String {
        let r = try await post("/reagir", ["salon": salon, "event_id": evenement, "cle": emoji], delaiMs: 15_000)
        guard r.code == 200 else { throw ErreurHttp(code: r.code, chemin: "réaction") }
        return r.json?.s("event_id") ?? ""
    }

    func retirerReaction(salon: String, idReaction: String) async throws {
        let r = try await post("/retirer-reaction", ["salon": salon, "event_id": idReaction], delaiMs: 15_000)
        guard r.code == 200 else { throw ErreurHttp(code: r.code, chemin: "retrait de réaction") }
    }

    struct Personne: Identifiable, Hashable { let id: String; let nom: String }

    /// Recherche une personne Element par nom (lecture seule).
    func annuaire(_ q: String) async throws -> [Personne] {
        try await connecter()
        let r = try await Http.requete("\(base)/annuaire?q=" + Http.enc(q), jeton: jeton, delaiMs: 10_000)
        guard r.code == 200 else { return [] }
        return (r.json?.objets("utilisateurs") ?? []).compactMap { o in
            guard o.s("id").hasPrefix("@") else { return nil }
            let n = o.s("nom")
            return Personne(id: o.s("id"), nom: (n.isEmpty || n == "null") ? o.s("id") : n)
        }
    }

    /// Discussion à deux : reprise si elle existe, sinon créée (invitation seulement). Sur un appui seulement.
    func discussion(utilisateur: String) async throws -> (String, String) {
        let r = try await post("/discussion", ["utilisateur": utilisateur], delaiMs: 30_000)
        guard r.code == 200, let j = r.json else { throw erreurDe(r, "discussion") }
        guard j.s("salon").hasPrefix("!") else { throw ErreurSimple("réponse du relais incomplète") }
        let n = j.s("nom")
        return (j.s("salon"), (n.isEmpty || n == "null") ? utilisateur : n)
    }

    struct Invitation: Identifiable, Hashable {
        let salon: String, nom: String, parId: String, parNom: String, estGroupe: Bool, membres: Int, ts: Int64, sujet: String
        var id: String { salon }
    }

    /// Invitations en attente (lecture seule). nil si le relais ne connaît pas la route.
    func invitations() async throws -> [Invitation]? {
        try await connecter()
        let r = try await Http.requete("\(base)/invitations", jeton: jeton, delaiMs: 10_000)
        if r.code == 404 { return nil }
        guard r.code == 200 else { throw ErreurHttp(code: r.code, chemin: "invitations") }
        return (r.json?.objets("invitations") ?? []).compactMap { o in
            guard o.s("salon").hasPrefix("!") else { return nil }
            let parId = o.s("invite_par") == "null" ? "" : o.s("invite_par")
            let pn = o.s("invite_par_nom")
            let parNom = (pn.isEmpty || pn == "null") ? parId.dropFirst().description.avantPremier(":") : pn
            let n = o.s("nom")
            return Invitation(salon: o.s("salon"), nom: (n.isEmpty || n == "null") ? (parNom.nonVide ?? "Groupe Element") : n, parId: parId, parNom: parNom,
                              estGroupe: o.b("est_groupe", true), membres: o.i("membres"), ts: o.l("ts"), sujet: o.s("sujet") == "null" ? "" : o.s("sujet"))
        }
    }

    func accepterInvitation(_ salon: String) async throws -> String {
        let r = try await post("/invitation/accepter", ["salon": salon], delaiMs: 45_000)
        guard r.code == 200 else { throw erreurDe(r, "impossible de rejoindre") }
        let n = r.json?.s("nom") ?? ""
        return n == "null" ? "" : n
    }
    func refuserInvitation(_ salon: String) async throws {
        let r = try await post("/invitation/refuser", ["salon": salon])
        guard r.code == 200 else { throw erreurDe(r, "impossible de refuser") }
    }
    func quitter(_ salon: String) async throws {
        let r = try await post("/quitter", ["salon": salon])
        guard r.code == 200 else { throw erreurDe(r, "impossible de quitter le groupe") }
    }
    func inviter(salon: String, utilisateur: String) async throws {
        let r = try await post("/inviter", ["salon": salon, "utilisateur": utilisateur])
        guard r.code == 200 else { throw erreurDe(r, "invitation impossible") }
    }

    /// Présence de l'autre membre de chaque salon Element à deux (lecture seule).
    func presences() async throws -> [String: String] {
        try await connecter()
        let o = try await get("/presences", delaiMs: 10_000).o("presences") ?? [:]
        return o.mapValues { ($0 as? J)?.s("presence") ?? "" }
    }

    struct Profil: Identifiable, Hashable { let reseau: String, nom: String, identifiant: String, connecte: Bool, modifiable: Bool, raison: String, max: Int; var id: String { reseau } }
    func profils() async throws -> [Profil] {
        try await connecter()
        let j = try await get("/profil")
        let maxG = j.i("nom_max", 64)
        return (j.o("profils") ?? [:]).compactMap { (k, v) in
            guard let p = v as? J else { return nil }
            return Profil(reseau: k, nom: p.s("nom"), identifiant: p.s("identifiant"), connecte: p.b("connecte"), modifiable: p.b("modifiable"), raison: p.s("raison"), max: p.i("nom_max", maxG))
        }.sorted { $0.reseau < $1.reseau }
    }
    func changerNomProfil(reseau: String, nom: String) async throws {
        let r = try await post("/profil", ["reseau": reseau, "nom": nom], delaiMs: 30_000)
        guard r.code == 200 else { throw erreurDe(r, "changement de nom") }
    }

    // MARK: Reconnexion WhatsApp par code d'association

    func demarrerConnexionWhatsApp(telephone: String) async throws -> (id: String, code: String) {
        let r = try await post("/whatsapp/connexion/demarrer", ["telephone": telephone], delaiMs: 100_000)
        guard r.code == 200, let j = r.json, let code = j.s("code").nonVide else { throw erreurDe(r, "aucun code reçu") }
        return (j.s("id"), code)
    }
    func etatConnexionWhatsApp(id: String) async throws -> (String, String) {
        try await connecter()
        let r = try await Http.requete("\(base)/whatsapp/connexion/etat?attendre=20&id=" + Http.enc(id), jeton: jeton, delaiMs: 40_000)
        if r.code == 404 { return ("erreur", "Demande expirée sur le serveur. Demandez un nouveau code.") }
        guard let j = r.json else { return ("erreur", "réponse illisible (\(r.code))") }
        return (j.s("etat").nonVide ?? "erreur", j.s("detail"))
    }
    func annulerConnexionWhatsApp(id: String) async { _ = try? await post("/whatsapp/connexion/annuler", ["id": id], delaiMs: 10_000) }

    struct EtatServeur: Hashable { let ok: Bool?; let detail: String; let depuis: Int64?; let verifie: Int64? }

    /// Surveillance des passerelles par le serveur (lecture seule).
    func passerelles() async throws -> [Source: EtatServeur] {
        try await connecter()
        let j = try await get("/passerelles", delaiMs: 10_000)
        var res: [Source: EtatServeur] = [:]
        for (k, v) in j.o("passerelles") ?? [:] {
            let s: Source?
            switch k.lowercased() {
            case "whatsapp": s = .whatsapp; case "telegram": s = .telegram; case "linkedin": s = .linkedin; case "signal": s = .signal
            case "gmessages", "sms": s = .sms; case "element": s = .element; default: s = nil
            }
            guard let s, let e = v as? J else { continue }
            let ok: Bool? = e.aCle("ok") ? e.b("ok") : nil
            res[s] = EtatServeur(ok: ok, detail: e.s("detail"), depuis: e.ln("depuis").flatMap { $0 > 0 ? $0 : nil }, verifie: e.ln("verifie").flatMap { $0 > 0 ? $0 : nil })
        }
        return res
    }
}

/// Teams, en LECTURE SEULE, via le service Teams du serveur (même jeton que le relais).
final class Teams: @unchecked Sendable {
    nonisolated(unsafe) static var derniereBonne: String?
    let cfg: Config
    private var base = ""
    private let jeton: String
    init(_ cfg: Config) { self.cfg = cfg; jeton = cfg.relaisJeton }

    func connecter() async throws {
        guard cfg.teamsConfigure else { throw Injoignable("Teams non configuré") }
        var erreurs: [String] = []
        var essais = [Teams.derniereBonne].compactMap { $0 }
        for a in cfg.teamsAdresses where !essais.contains(a) { essais.append(a) }
        for u in essais {
            do {
                let code = try await Http.requete("\(u)/teams/etat", jeton: jeton, delaiMs: 5_000).code
                if code == 200 { base = u; Teams.derniereBonne = u; return }
                erreurs.append("\(u) : " + (code == 401 ? "jeton refusé (401)" : code == 404 ? "pas de service Teams (404)" : "erreur \(code)"))
            } catch { erreurs.append("\(u) : \(error.localizedDescription)") }
        }
        Teams.derniereBonne = nil
        throw Injoignable("service Teams injoignable — " + erreurs.joined(separator: " ; "))
    }

    func tester() async -> String {
        do {
            try await connecter()
            let r = try await Http.requete("\(base)/teams/etat", jeton: jeton, delaiMs: 8_000)
            let l = r.json?.o("lecture")
            return "✅ \(base) : \(l?.i("conversations") ?? 0) conversations, \(l?.i("messages") ?? 0) messages"
        } catch { return "⚠️ " + error.localizedDescription }
    }

    func synchroniser(_ archive: Archive) async throws -> Int {
        try await connecter()
        var apres = Int64(archive.curseur("teams.seq") ?? "") ?? 0
        var total = 0
        for _ in 0..<200 {
            let r = try await Http.requete("\(base)/teams/messages?apres=\(apres)&limite=500", jeton: jeton, delaiMs: 30_000)
            guard r.code == 200, let j = r.json else { throw ErreurHttp(code: r.code, chemin: "/teams/messages") }
            var convs: [String: Conversation] = [:], lot: [Message] = [], supprimes: [String] = []
            for l in j.objets("messages") {
                guard let id = l.s("id").nonVide, let conv = l.s("conversation").nonVide else { continue }
                let cle = "Teams:\(id)"
                if l.b("supprime") { supprimes.append(cle); continue }
                let n = l.s("nom_conversation")
                let c = Conversation(cle: cleConv(.teams, conv), source: .teams, jid: conv, nom: (n.isEmpty || n == "null") ? "Teams" : n,
                                     estGroupe: l.b("est_groupe"), derniere: 0, messages: [])
                convs[c.cle] = c
                let deMoi = l.b("de_moi")
                lot.append(Message(cle: cle, conv: c.cle, date: l.l("ts"), deMoi: deMoi, auteur: deMoi ? "Vous" : (l.s("auteur").nonVide ?? "?"),
                                   texte: l.s("texte"), type: l.s("type") == "appel" ? "autre" : "texte"))
            }
            archive.enregistrerConversations(Array(convs.values))
            archive.enregistrerMessages(lot)
            archive.supprimerMessages(supprimes)
            total += lot.count
            let suivant = j.l("dernier", apres)
            if suivant < apres { archive.definirCurseur("teams.seq", "0"); return total }
            let avance = suivant > apres
            apres = suivant
            archive.definirCurseur("teams.seq", String(apres))
            if !j.b("encore") || !avance { return total }
        }
        return total
    }
}

import Foundation

/// Une passerelle mautrix : ses utilisateurs « fantômes » ont un préfixe propre.
struct Pont: Hashable, Sendable {
    let prefixe: String
    let source: Source
    let curseur: String
    static let sms = Pont(prefixe: "@gmessages_", source: .sms, curseur: "sms.sync")
    static let telegram = Pont(prefixe: "@telegram_", source: .telegram, curseur: "telegram.sync")
    static let linkedin = Pont(prefixe: "@linkedin_", source: .linkedin, curseur: "linkedin.sync")
    static let whatsapp = Pont(prefixe: "@whatsapp_", source: .whatsapp, curseur: "whatsapp.sync")
    static let signal = Pont(prefixe: "@signal_", source: .signal, curseur: "signal.sync")
    static func pour(_ s: Source) -> Pont {
        switch s { case .telegram: return .telegram; case .linkedin: return .linkedin; case .whatsapp: return .whatsapp; case .signal: return .signal; default: return .sms }
    }
}

struct InfoSalon: Sendable {
    var membres: [String: String]
    var nom: String?
    var avatars: [String: String] = [:]
    var avatarSalon: String? = nil
}

/// Mémoire partagée des passerelles (entre deux synchronisations).
final class MemoirePonts: @unchecked Sendable {
    static let partagee = MemoirePonts()
    private let v = NSLock()
    struct Cache { let infos: [String: InfoSalon]; let moi: String?; let date: Date }
    private var caches: [String: Cache] = [:]
    private var autres: [String: Set<String>] = [:]
    private var noms: [String: (String, Date)] = [:]
    private var repares: Set<String> = []
    private var essais: [String: Date] = [:]

    func cache(_ k: String) -> Cache? { v.lock(); defer { v.unlock() }; return caches[k] }
    func definirCache(_ k: String, _ c: Cache?) { v.lock(); caches[k] = c; v.unlock() }
    func autres(_ k: String) -> Set<String> { v.lock(); defer { v.unlock() }; return autres[k] ?? [] }
    func definirAutres(_ k: String, _ s: Set<String>) { v.lock(); autres[k] = s; v.unlock() }
    func nom(_ id: String) -> (String, Date)? { v.lock(); defer { v.unlock() }; return noms[id] }
    func definirNom(_ id: String, _ n: String) { v.lock(); noms[id] = (n, Date()); v.unlock() }
    /// Vrai la première fois seulement (réparation faite une fois par session).
    func premiereFois(_ k: String) -> Bool { v.lock(); defer { v.unlock() }; return repares.insert(k).inserted }
    func essai(_ k: String) -> Date? { v.lock(); defer { v.unlock() }; return essais[k] }
    func noterEssai(_ k: String, _ d: Date?) { v.lock(); essais[k] = d; v.unlock() }
    func vider() { v.lock(); caches = [:]; v.unlock() }
    func moiDetecte(_ p: Pont) -> String? { cache(p.curseur)?.moi }
}

/// Synchronisation d'une passerelle vers l'archive. Lecture seule (GET).
/// Premier passage : l'historique récent ; ensuite une requête /sync qui ne renvoie que les nouveautés.
final class SyncPont: @unchecked Sendable {
    private static let filtreSync = #"{"room":{"timeline":{"limit":100,"types":["m.room.message","m.room.redaction","m.reaction","m.sticker","org.matrix.msc3381.poll.start","m.poll.start","org.matrix.msc3381.poll.response","m.poll.response","com.beeper.message_send_status"]},"state":{"types":["m.room.name"]},"ephemeral":{"types":["m.receipt"]},"account_data":{"not_types":["*"]}},"presence":{"not_types":["*"]},"account_data":{"not_types":["*"]}}"#
    private static let filtreDepart = #"{"room":{"timeline":{"limit":20,"types":["m.room.message","m.sticker","org.matrix.msc3381.poll.start","m.poll.start"]},"state":{"types":["m.bridge"]},"ephemeral":{"types":["m.receipt"]},"account_data":{"not_types":["*"]}},"presence":{"not_types":["*"]},"account_data":{"not_types":["*"]}}"#
    private static let filtreMessages = #"{"types":["m.room.message","m.room.redaction","m.reaction","m.sticker","org.matrix.msc3381.poll.start","m.poll.start","org.matrix.msc3381.poll.response","m.poll.response","com.beeper.message_send_status"]}"#
    private static let pagesRapides = 3

    private let m: Matrix
    private let pont: Pont
    private let archive: Archive
    private let correspondance: [String: String]?
    private let moiConfig: String?
    private let memoire = MemoirePonts.partagee
    private let verrou = NSLock()

    /// Lectures faites sur vos autres appareils : conversation → date.
    private(set) var lectures: [String: Int64] = [:]
    /// Jusqu'où vos contacts ont lu (accusés reçus, jamais envoyés).
    private(set) var lusParContacts: [String: Int64] = [:]
    /// Accusés de chaque contact : conversation → (identifiant → lecteur).
    private(set) var lecteursContacts: [String: [String: LuPar]] = [:]
    /// Remise au contact (« distribué »).
    private(set) var recusParContacts: [String: Int64] = [:]
    /// Dernière mention de vous par conversation.
    private(set) var mentionsMoi: [String: Int64] = [:]
    /// Conversations SMS passant par RCS.
    private(set) var rcs: Set<String>?

    init(_ m: Matrix, _ pont: Pont, _ archive: Archive, correspondance: [String: String]? = nil, moi: String? = nil) {
        self.m = m; self.pont = pont; self.archive = archive; self.correspondance = correspondance
        moiConfig = moi?.nonVide
    }

    private func jid(_ salon: String) -> String { correspondance?[salon] ?? salon }
    private func cle(_ salon: String) -> String { cleConv(pont.source, jid(salon)) }
    private var sid: String { pont.source.rawValue }

    func synchroniser() async throws -> Int {
        try await m.connecter()
        if let jeton = archive.curseur(pont.curseur), let c = memoire.cache(pont.curseur), Date().timeIntervalSince(c.date) < 900 {
            return try await incremental(jeton, c.infos, c.moi)
        }
        return try await complet()
    }

    private func incremental(_ jeton: String, _ infos: [String: InfoSalon], _ moi: String?) async throws -> Int {
        let rep = try await m.get("/_matrix/client/v3/sync?set_presence=\(m.presence)&timeout=0&since=\(Http.enc(jeton))&filter=\(Http.enc(SyncPont.filtreSync))", delaiMs: 30_000)
        var total = 0
        if let salons = rep.o("rooms")?.o("join") {
            for (id, v) in salons {
                guard let r = v as? J else { continue }
                guard let info = infos[id] else {
                    // Nouvelle conversation : passage complet au prochain tour
                    if !memoire.autres(pont.curseur).contains(id) { memoire.definirCache(pont.curseur, nil) }
                    continue
                }
                noterLectures(r, cle(id), moi, info)
                let tl = r.o("timeline")
                total += await enregistrer(tl?.objets("events") ?? [], cle(id), info, moi).nouveaux
                if tl?.b("limited") == true, let prev = tl?.s("prev_batch").nonVide {
                    total += await remonter(id, cle(id), prev, info, moi)
                }
            }
        }
        if let n = rep.s("next_batch").nonVide { archive.definirCurseur(pont.curseur, n) }
        return total
    }

    private func complet() async throws -> Int {
        let ids = try await m.get("/_matrix/client/v3/joined_rooms").textes("joined_rooms")
        // Membres et noms des salons relayés par cette passerelle (12 à la fois).
        var infos: [String: InfoSalon] = [:]
        var i = 0
        while i < ids.count {
            let lot = Array(ids[i..<min(i + 12, ids.count)])
            i += 12
            let trouves = await withTaskGroup(of: (String, InfoSalon)?.self) { g -> [(String, InfoSalon)] in
                for id in lot { g.addTask { await self.infoSalon(id) } }
                var r: [(String, InfoSalon)] = []
                for await x in g { if let x { r.append(x) } }
                return r
            }
            for (id, inf) in trouves { infos[id] = inf }
        }

        // Jeton de départ (pris AVANT la remontée), derniers messages et accusés.
        let depart = try? await m.get("/_matrix/client/v3/sync?set_presence=\(m.presence)&timeout=0&filter=\(Http.enc(SyncPont.filtreDepart))", delaiMs: 30_000)
        let salonsDepart = depart?.o("rooms")?.o("join")

        // Le fantôme qui vous représente : présent dans bien plus de conversations que les autres.
        func elire(_ freq: [String: Int]) -> String? {
            let cl = freq.sorted { $0.value > $1.value }
            guard let p = cl.first else { return nil }
            let second = cl.count > 1 ? cl[1].value : 0
            return p.value >= 3 && p.value > second * 2 ? p.key : nil
        }
        var freq: [String: Int] = [:]
        for inf in infos.values { for k in inf.membres.keys where k.hasPrefix(pont.prefixe) { freq[k, default: 0] += 1 } }
        var freqExp: [String: Int] = [:]
        for (id, inf) in infos {
            guard let evs = (salonsDepart?.o(id)?.o("timeline"))?.objets("events") else { continue }
            for s in Set(evs.map { $0.s("sender") }) where s.hasPrefix(pont.prefixe) && inf.membres[s] == nil { freqExp[s, default: 0] += 1 }
        }
        let moi = moiConfig ?? elire(freq) ?? elire(freqExp) ?? archive.curseur("moi.\(pont.curseur)")
        if let moi {
            archive.definirCurseur("moi.\(pont.curseur)", moi)
            if memoire.premiereFois(pont.curseur) {
                for (id, inf) in infos {
                    guard let nomMoi = inf.membres[moi]?.replacingOccurrences(of: " (WA)", with: "").trimmingCharacters(in: .whitespaces).nonVide else { continue }
                    let autres = inf.membres.filter { $0.key != moi }.values.map { $0.replacingOccurrences(of: " (WA)", with: "").trimmingCharacters(in: .whitespaces) }
                    if !autres.contains(nomMoi) { archive.corrigerMesMessages(cle(id), nomMoi: nomMoi) }
                }
            }
        }
        if pont == .sms && memoire.premiereFois("\(pont.curseur).nonmembre") {
            for id in infos.keys { archive.corrigerMesMessages(cle(id), nomMoi: "Quelqu'un") }
        }

        var convs: [Conversation] = []
        for (id, inf) in infos {
            let contacts = inf.membres.filter { $0.key.hasPrefix(pont.prefixe) && $0.key != moi }
            let nom = (inf.nom ?? contacts.values.sorted().joined(separator: ", ")).replacingOccurrences(of: " (WA)", with: "")
            let j = jid(id)
            convs.append(Conversation(cle: cleConv(pont.source, j), source: pont.source, jid: j,
                                      nom: j.hasPrefix("status@broadcast") ? "Statuts WhatsApp" : (nom.nonVide ?? pont.source.rawValue),
                                      estGroupe: correspondance != nil ? j.hasSuffix("@g.us") : contacts.count > 1, derniere: 0, messages: []))
        }
        archive.enregistrerConversations(convs, garderNoms: correspondance != nil)

        // Photos de contact : celle du salon (groupes), sinon celle du contact.
        var photos: [String: String] = [:]
        for (id, inf) in infos {
            let contacts = inf.avatars.filter { $0.key.hasPrefix(pont.prefixe) && $0.key != moi }
            if let a = inf.avatarSalon ?? (contacts.count == 1 ? contacts.values.first : nil) { photos[cle(id)] = a }
        }
        archive.definirAvatars(photos)

        var enRcs = Set<String>()
        if let salonsDepart {
            for (id, v) in salonsDepart {
                guard let inf = infos[id], let r = v as? J else { continue }
                let etats = r.o("state")?.objets("events") ?? []
                if etats.contains(where: { $0.o("content")?.o("protocol")?.s("id") == "gmessages-rcs" }) { enRcs.insert(cle(id)) }
                noterLectures(r, cle(id), moi, inf)
            }
        }

        // Remontée de l'historique, 6 conversations à la fois.
        var total = 0
        let entrees = Array(infos)
        i = 0
        while i < entrees.count {
            let lot = Array(entrees[i..<min(i + 6, entrees.count)])
            i += 6
            total += await withTaskGroup(of: Int.self) { g -> Int in
                for (id, inf) in lot { g.addTask { await self.remonter(id, self.cle(id), nil, inf, moi, pages: SyncPont.pagesRapides) } }
                var s = 0
                for await n in g { s += n }
                return s
            }
        }
        if let n = depart?.s("next_batch").nonVide { archive.definirCurseur(pont.curseur, n) }
        if pont.source == .sms { rcs = enRcs }
        if memoire.premiereFois("\(pont.curseur).inconnus") { await reparerInconnus(infos, moi) }
        memoire.definirCache(pont.curseur, .init(infos: infos, moi: moi, date: Date()))
        memoire.definirAutres(pont.curseur, Set(ids).subtracting(infos.keys))
        return total
    }

    private func infoSalon(_ id: String) async -> (String, InfoSalon)? {
        var membres: [String: String] = [:], avatars: [String: String] = [:]
        guard let j = try? await m.get("/_matrix/client/v3/rooms/\(Http.enc(id))/joined_members") else { return nil }
        for (u, v) in j.o("joined") ?? [:] {
            let o = v as? J
            let n = o?.s("display_name") ?? ""
            membres[u] = (n.isEmpty || n == "null") ? u : n
            if let a = o?.s("avatar_url"), a.hasPrefix("mxc://") { avatars[u] = a }
        }
        guard membres.keys.contains(where: { $0.hasPrefix(pont.prefixe) }) else { return nil }
        if let correspondance, correspondance[id] == nil { return nil }
        let nom = (try? await m.get("/_matrix/client/v3/rooms/\(Http.enc(id))/state/m.room.name/"))?.s("name").nonVide
        let avatar = (try? await m.get("/_matrix/client/v3/rooms/\(Http.enc(id))/state/m.room.avatar/"))?.s("url")
        return (id, InfoSalon(membres: membres, nom: nom, avatars: avatars, avatarSalon: (avatar?.hasPrefix("mxc://") ?? false) ? avatar : nil))
    }

    /// Complète l'historique ancien des salons, quelques pages à chaque passage.
    func completerHistorique(budget: Int = 30) async {
        guard let c = memoire.cache(pont.curseur) else { return }
        var reste = budget
        for (id, inf) in c.infos {
            if reste <= 0 { return }
            guard let jeton = archive.curseur("remontee.\(pont.curseur).\(id)") else { continue }
            _ = await remonter(id, cle(id), jeton, inf, c.moi, pages: min(10, reste), suite: true)
            reste -= 10
        }
    }

    /// Expéditeur = vous ? Votre compte, le fantôme « moi », et pour SMS tout fantôme non membre du salon.
    private func estMoi(_ exp: String, _ membres: [String: String], _ moi: String?) -> Bool {
        exp == m.utilisateur || exp == moi || (pont == .sms && exp.hasPrefix(pont.prefixe) && membres[exp] == nil)
    }

    /// Accusés de lecture : les vôtres (autre appareil) et ceux des contacts (reçus, jamais envoyés).
    private func noterLectures(_ salon: J, _ conv: String, _ moi: String?, _ info: InfoSalon?) {
        verrou.lock(); defer { verrou.unlock() }
        for e in salon.o("ephemeral")?.objets("events") ?? [] where e.s("type") == "m.receipt" {
            guard let contenu = e.o("content") else { continue }
            for (ev, tv) in contenu {
                guard let types = tv as? J else { continue }
                for t in ["m.read", "m.read.private"] {
                    guard let users = types.o(t) else { continue }
                    for (u, uv) in users {
                        guard let ts = (uv as? J)?.ln("ts") else { continue }
                        if u != m.utilisateur && u != moi {
                            if t == "m.read" && !u.contains("bot:") && ts > (lusParContacts[conv] ?? 0) { lusParContacts[conv] = ts }
                            if t == "m.read" && !u.contains("bot:"), let info, !estMoi(u, info.membres, moi),
                               let nom = info.membres[u]?.replacingOccurrences(of: " (WA)", with: "").trimmingCharacters(in: .whitespaces).nonVide, !nom.hasPrefix("@") {
                                var l = lecteursContacts[conv] ?? [:]
                                if ts > (l[u]?.ts ?? 0) { l[u] = LuPar(id: u, nom: nom, ts: ts, evenement: ev) }
                                lecteursContacts[conv] = l
                            }
                            continue
                        }
                        if ts > (lectures[conv] ?? 0) { lectures[conv] = ts }
                    }
                }
            }
        }
    }

    /// Remonte l'historique d'un salon (au plus `pages` pages de 100), en gardant le point d'arrêt.
    private func remonter(_ salon: String, _ conv: String, _ debut: String?, _ info: InfoSalon, _ moi: String?, pages: Int = 5000, suite: Bool = false) async -> Int {
        var depuis = debut
        var total = 0
        let reprise = "remontee.\(pont.curseur).\(salon)"
        var page = 0
        while true {
            if page >= pages { if let depuis { archive.definirCurseur(reprise, depuis) }; return total }
            page += 1
            var chemin = "/_matrix/client/v3/rooms/\(Http.enc(salon))/messages?dir=b&limit=100&filter=\(Http.enc(SyncPont.filtreMessages))"
            if let depuis { chemin += "&from=\(Http.enc(depuis))" }
            guard let rep = try? await m.get(chemin, delaiMs: 20_000) else { return total }
            let evs = rep.objets("chunk")
            let (lus, nouveaux) = await enregistrer(evs, conv, info, moi)
            total += nouveaux
            if evs.isEmpty { if suite { archive.definirCurseur(reprise, nil) }; return total }
            if !suite && lus > 0 && nouveaux < lus { return total }   // retombé sur des messages déjà archivés
            guard let fin = rep.s("end").nonVide else { if suite { archive.definirCurseur(reprise, nil) }; return total }
            depuis = fin
        }
    }

    /// Nom d'un expéditeur absent de la liste des membres : son profil sur le serveur (retenté après une heure).
    private func nomRetrouve(_ id: String) async -> String? {
        if let (nom, date) = memoire.nom(id), !nom.isEmpty || Date().timeIntervalSince(date) < 3600 { return nom.nonVide }
        let nom = (try? await m.get("/_matrix/client/v3/profile/\(Http.enc(id))/displayname"))?.s("displayname")
            .replacingOccurrences(of: " (WA)", with: "").trimmingCharacters(in: .whitespaces)
        let ok = (nom?.isEmpty == false && nom != "null" && !(nom?.hasPrefix("@") ?? true)) ? nom : nil
        memoire.definirNom(id, ok ?? "")
        return ok
    }

    private func reparerInconnus(_ infos: [String: InfoSalon], _ moi: String?) async {
        if pont == .sms { return }
        for id in infos.keys {
            for cm in archive.clesInconnus(cle(id), limite: 40) {
                let eid = cm.apresPremier(":")
                guard eid.hasPrefix("$"), let exp = (try? await m.get("/_matrix/client/v3/rooms/\(Http.enc(id))/event/\(Http.enc(eid))"))?.s("sender"),
                      exp.hasPrefix(pont.prefixe), exp != moi else { continue }
                var nom = infos[id]?.membres[exp]?.replacingOccurrences(of: " (WA)", with: "")
                if nom?.isEmpty ?? true || nom?.hasPrefix("@") == true { nom = await nomRetrouve(exp) }
                if let nom { archive.nommerInconnu(cm, nom) }
            }
        }
    }

    /// Archive des événements ; renvoie (messages lus, messages nouveaux).
    private func enregistrer(_ evenements: [J], _ conv: String, _ infoSalon: InfoSalon, _ moi: String?) async -> (lus: Int, nouveaux: Int) {
        var info = infoSalon
        if pont != .sms {
            let inconnus = Set(evenements.map { $0.s("sender") }).filter { e in
                e.hasPrefix(pont.prefixe) && e != moi && (infoSalon.membres[e].map { $0.isEmpty || $0.hasPrefix("@") } ?? true)
            }
            for e in inconnus { if let n = await nomRetrouve(e) { info.membres[e] = n } }
        }
        var lot: [Message] = [], supprimes: [String] = [], reactions: [Reaction] = [], votes: [Vote] = []
        var modifs: [String: J] = [:]
        var alertes: [(String, (String, String)?)] = []
        func alerte(_ cible: String) -> (present: Bool, valeur: (String, String)?) {
            if let i = alertes.lastIndex(where: { $0.0 == cible }) { return (true, alertes[i].1) }
            return (false, nil)
        }
        for e in evenements {
            guard let eid = e.s("event_id").nonVide else { continue }
            let type = e.s("type")
            let exp = e.s("sender")
            if type.hasSuffix("poll.response") {
                guard let ct = e.o("content"), let cible = ct.o("m.relates_to")?.s("event_id").nonVide else { continue }
                let choix = ct.o("org.matrix.msc3381.poll.response")?.textes("answers") ?? ct.textes("m.selections")
                let deMoi = estMoi(exp, info.membres, moi)
                votes.append(Vote(cle: "\(sid):\(eid)", sondage: "\(sid):\(cible)", conv: conv,
                                  auteur: deMoi ? "Vous" : (info.membres[exp]?.replacingOccurrences(of: " (WA)", with: "") ?? "Quelqu'un"),
                                  deMoi: deMoi, choix: choix, date: e.l("origin_server_ts")))
                continue
            }
            if type == "m.reaction" {
                guard let rel = e.o("content")?.o("m.relates_to"), rel.s("rel_type") == "m.annotation",
                      let cible = rel.s("event_id").nonVide, let k = rel.s("key").nonVide else { continue }
                let deMoi = estMoi(exp, info.membres, moi)
                reactions.append(Reaction(cle: "\(sid):\(eid)", cible: "\(sid):\(cible)", conv: conv, emoji: k,
                                          auteur: deMoi ? "Vous" : (info.membres[exp]?.replacingOccurrences(of: " (WA)", with: "") ?? "Quelqu'un"), deMoi: deMoi))
                continue
            }
            if type == "com.beeper.message_send_status" {
                let ct = e.o("content")
                let ts = e.l("origin_server_ts")
                if !(ct?.textes("delivered_to_users").isEmpty ?? true) {
                    verrou.lock(); if ts > (recusParContacts[conv] ?? 0) { recusParContacts[conv] = ts }; verrou.unlock()
                }
                if let cible = ct?.o("m.relates_to")?.s("event_id").nonVide, let ct {
                    let raison = ct.s("message").nonVide ?? ct.s("reason")
                    switch ct.s("status") {
                    case "SUCCESS": alertes.append((cible, nil))
                    case "RETRIABLE": alertes.append((cible, ("incertain", raison)))
                    case "FAIL": alertes.append((cible, ("echec", raison)))
                    default: break
                    }
                }
                continue
            }
            if type == "m.room.redaction" {
                let r = e.s("redacts").nonVide ?? e.o("content")?.s("redacts") ?? ""
                if !r.isEmpty { supprimes.append("\(sid):\(r)") }
                continue
            }
            if let rel = e.o("content")?.o("m.relates_to"), rel.s("rel_type") == "m.replace" {
                guard let cible = rel.s("event_id").nonVide else { continue }
                if let prec = modifs[cible], e.l("origin_server_ts") < prec.l("origin_server_ts") { continue }
                modifs[cible] = e
                continue
            }
            // Avis de la passerelle « ⚠️ Your message may not have been bridged » : état discret sur votre message
            if let a = AlerteEnvoi.lire(e) {
                let (present, valeur) = alerte(a.cible)
                if !a.etat.isEmpty && (!present || valeur != nil) { alertes.append((a.cible, (a.etat, a.raison))) }
                supprimes.append("\(sid):\(eid)")
                continue
            }
            if let msg = messageMatrix(e, info.membres, moi, "\(sid):\(eid)", conv) { lot.append(msg) }
        }
        // Modifications : appliquées au message du même lot, sinon au message déjà archivé.
        var maj: [Message] = []
        for (cible, modif) in modifs {
            let cc = "\(sid):\(cible)"
            let i = lot.firstIndex { $0.cle == cc }
            guard let origine = i.map({ lot[$0] }) ?? archive.messageParCle(cc), let r = messageModifie(modif, origine, info.membres, moi) else { continue }
            if let i { lot[i] = r } else { maj.append(r) }
        }
        archive.enregistrerMessages(maj)
        // Réactions iPhone arrivées en texte (« 😂 à "…" ») : collées au message visé
        if lot.contains(where: { Tapback.lire($0.texte) != nil }) {
            let (vrais, tb) = Tapback.separer(lot, precedents: archive.messages(conv, avant: nil, limite: 300))
            lot = vrais; reactions += tb
        }
        let deja = archive.existantes(lot.map(\.cle))
        let nouveaux = lot.filter { !deja.contains($0.cle) }
        archive.enregistrerMessages(nouveaux)
        archive.supprimerMessages(supprimes)
        archive.enregistrerReactions(reactions)
        archive.enregistrerVotes(votes)
        // Alertes d'envoi (dernier état par message visé)
        var dernier: [String: (String, String)?] = [:]
        for (c, v) in alertes { dernier[c] = v }
        var alertesMaj: [Message] = []
        for (cible, etat) in dernier {
            guard var msg = archive.messageParCle("\(sid):\(cible)") else { continue }
            if etat == nil && msg.envoi == nil { continue }
            if let etat, msg.envoi == etat.0, (msg.envoiRaison ?? "") == etat.1 { continue }
            msg.extra = Extra.avec(Extra.avec(msg.extra, "envoi", etat?.0), "envoiRaison", etat?.1.nonVide)
            alertesMaj.append(msg)
        }
        archive.enregistrerMessages(alertesMaj)
        return (lot.count, nouveaux.count)
    }

    /// Message d'origine avec le contenu de sa modification (même clé, même date).
    private func messageModifie(_ modif: J, _ origine: Message, _ membres: [String: String], _ moi: String?) -> Message? {
        guard let contenu = modif.o("content")?.o("m.new_content") else { return nil }
        let ev: J = ["event_id": origine.cle.apresPremier(":"), "sender": modif.s("sender"), "origin_server_ts": origine.date, "content": contenu]
        guard var m2 = messageMatrix(ev, membres, moi, origine.cle, origine.conv) else { return nil }
        let vraie = !origine.texte.hasPrefix("Waiting for attachment")
        m2.extra = Extra.avec(Extra.avec(m2.extra, "cite", origine.cite), "modifie", vraie ? true : nil)
        m2.date = origine.date; m2.deMoi = origine.deMoi; m2.auteur = origine.auteur
        return m2
    }

    /// Rattrape les pièces jointes SMS archivées avant leur téléchargement par la passerelle (GET).
    func reparerPiecesJointes(limite: Int = 10) async {
        guard pont.source == .sms, let c = memoire.cache(pont.curseur) else { return }
        var salons: [String: String] = [:]
        for k in c.infos.keys { salons[cle(k)] = k }
        let attente = archive.messagesEnAttenteDePieceJointe(source: sid, depuis: maintenantMs() - 30 * 86_400_000)
            .filter { Date().timeIntervalSince(memoire.essai($0.cle) ?? .distantPast) > 600 }.prefix(limite)
        for msg in attente {
            memoire.noterEssai(msg.cle, Date())
            guard let salon = salons[msg.conv] else { continue }
            let eid = msg.cle.apresPremier(":")
            guard let rep = try? await m.get("/_matrix/client/v1/rooms/\(Http.enc(salon))/relations/\(Http.enc(eid))/m.replace?limit=1&dir=b", delaiMs: 15_000),
                  let modif = rep.objets("chunk").first,
                  let r = messageModifie(modif, msg, c.infos[salon]?.membres ?? [:], c.moi) else { continue }
            archive.enregistrerMessages([r])
            memoire.noterEssai(msg.cle, nil)
        }
    }

    /// Convertit un événement Matrix en message (texte, vocal, photo…).
    private func messageMatrix(_ e: J, _ membres: [String: String], _ moi: String?, _ cle: String, _ conv: String) -> Message? {
        guard let ts = e.ln("origin_server_ts"), let brut = e.o("content"), let exp = e.s("sender").nonVide else { return nil }
        if brut.o("m.relates_to")?.s("rel_type") == "m.replace" { return nil }
        let remplacement = e.o("unsigned")?.o("m.relations")?.o("m.replace")?.o("content")?.o("m.new_content")
        let c = remplacement ?? brut
        let evType = e.s("type")
        let relation = brut.o("m.relates_to")
        let fil = relation?.s("rel_type") == "m.thread" ? relation?.s("event_id").nonVide.map { "\(sid):\($0)" } : nil
        let cite = (fil == nil || relation?.b("is_falling_back") != true) ? relation?.o("m.in_reply_to")?.s("event_id").nonVide.map { "\(sid):\($0)" } : nil
        let corps = cite != nil ? sansCitation(c.s("body")) : c.s("body")
        var type = "texte", texte = corps
        var media: String? = nil, duree: Double? = nil, geo: String? = nil, sondage: J? = nil
        let html: String? = c.s("format") == "org.matrix.custom.html"
            ? c.s("formatted_body").replacingOccurrences(of: "(?s)<mx-reply>.*?</mx-reply>", with: "", options: .regularExpression).nonVide.flatMap { $0.contains("<") ? $0 : nil }
            : nil
        let modifie = remplacement != nil && !brut.s("body").hasPrefix("Waiting for attachment")
        let info = c.o("info")
        let mtype: String = evType == "m.sticker" ? "m.sticker" : (evType.hasSuffix("poll.start") ? "sondage" : c.s("msgtype"))
        switch mtype {
        case "m.sticker":
            type = "autocollant"
            texte = (corps.nonVide ?? "Autocollant").hasPrefix("[") ? corps : "[autocollant] " + (corps.nonVide ?? "Autocollant")
            if let u = c.s("url").nonVide { media = u + "#" + (info?.s("mimetype").nonVide ?? "image/webp") + "#autocollant" }
        case "sondage":
            guard let s = lireSondage(c) else { return nil }
            sondage = s; type = "sondage"; texte = "📊 " + s.s("question")
        case "m.text", "m.notice", "m.emote":
            if corps.isEmpty { return nil }
            if mtype == "m.notice" && regexAppel.trouve(corps) {
                type = "appel"
                let video = corps.range(of: "vid[eé]o", options: [.regularExpression, .caseInsensitive]) != nil
                let manque = corps.range(of: "missed|manqu", options: [.regularExpression, .caseInsensitive]) != nil
                texte = manque ? (video ? "📵 Appel vidéo manqué" : "📵 Appel manqué") : (video ? "📹 Appel vidéo entrant" : "📞 Appel entrant")
            }
        case "m.audio":
            type = "audio"; texte = ""
            if let u = c.s("url").nonVide { media = u + "#" + (info?.s("mimetype").nonVide ?? "audio/mpeg") }
            duree = info?.ln("duration").map { Double($0) / 1000 }
        case "m.image", "m.video", "m.file":
            type = mtype == "m.image" ? "image" : (mtype == "m.video" ? "video" : "fichier")
            texte = type == "image" ? "[photo]" : (type == "video" ? "[vidéo]" : "[fichier] " + corps)
            let nom = (c.s("filename").nonVide ?? corps).replacingOccurrences(of: "#", with: "")
            if let u = c.s("url").nonVide { media = u + "#" + (info?.s("mimetype").nonVide ?? "application/octet-stream") + "#" + nom }
            if let v = info?.s("thumbnail_url"), v.hasPrefix("mxc://"), media != nil { media! += "#" + v }
            if type == "video" { duree = info?.ln("duration").map { Double($0) / 1000 } }
        case "m.location":
            type = "position"
            geo = c.s("geo_uri").hasPrefix("geo:") ? c.s("geo_uri") : c.o("org.matrix.msc3488.location")?.s("uri").nonVide.flatMap { $0.hasPrefix("geo:") ? $0 : nil }
            let l = corps.components(separatedBy: "\n").first { !$0.trimmingCharacters(in: .whitespaces).isEmpty && !$0.hasPrefix("geo:") && !$0.hasPrefix("http") }
            texte = "📍 " + ((l == nil || l!.hasPrefix("Location:") || l!.hasPrefix("Shared")) ? "Position" : l!)
        default:
            if corps.isEmpty { return nil }
        }
        let deMoi = estMoi(exp, membres, moi)
        if !deMoi {
            let ids = [m.utilisateur.nonVide, moi].compactMap { $0 }
            let cites = c.o("m.mentions")?.textes("user_ids") ?? []
            let fb = c.s("formatted_body")
            if ids.contains(where: { cites.contains($0) || fb.contains($0) || fb.contains(Http.enc($0)) }) {
                verrou.lock(); if ts > (mentionsMoi[conv] ?? 0) { mentionsMoi[conv] = ts }; verrou.unlock()
            }
        }
        let auteur = deMoi ? "Vous" : (membres[exp]?.replacingOccurrences(of: " (WA)", with: "") ?? "Quelqu'un")
        let extra = Extra.de([("cite", cite), ("html", html), ("geo", geo), ("sondage", sondage), ("modifie", modifie), ("fil", fil)])
        return Message(cle: cle, conv: conv, date: ts, deMoi: deMoi, auteur: auteur, texte: texte, type: type, media: media, duree: duree, extra: extra)
    }
}

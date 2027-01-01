import Foundation
import SQLite3

private let TRANSITOIRE = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

/// Valeur liée à une requête SQLite.
enum ValeurSQL {
    case t(String?), i(Int64), d(Double?)
}

/// Ligne lue : accès par nom de colonne.
struct Ligne {
    let valeurs: [String: Any]
    func s(_ n: String) -> String? { valeurs[n] as? String }
    func l(_ n: String) -> Int64 { (valeurs[n] as? Int64) ?? Int64((valeurs[n] as? Double) ?? 0) }
    func d(_ n: String) -> Double? { (valeurs[n] as? Double) ?? (valeurs[n] as? Int64).map(Double.init) }
}

/// Archive locale (SQLite, WAL) : messages, recherche plein texte, états, synthèses, réactions.
/// Accès protégé par un verrou : utilisable depuis n'importe quel fil.
final class Archive: @unchecked Sendable {
    static let partagee = Archive()

    private var db: OpaquePointer?
    private let verrou = NSRecursiveLock()

    static var dossier: URL {
        let d = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("Messagerie", isDirectory: true)
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        return d
    }

    init(chemin: URL? = nil) {
        let url = chemin ?? Archive.dossier.appendingPathComponent("archive.sqlite")
        sqlite3_open_v2(url.path, &db, SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE | SQLITE_OPEN_FULLMUTEX, nil)
        exec("PRAGMA journal_mode=WAL")
        exec("PRAGMA synchronous=NORMAL")
        creer()
    }

    deinit { sqlite3_close(db) }

    // MARK: Outils SQLite

    @discardableResult
    func exec(_ sql: String, _ args: [ValeurSQL] = []) -> Bool {
        verrou.lock(); defer { verrou.unlock() }
        var st: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &st, nil) == SQLITE_OK else { return false }
        defer { sqlite3_finalize(st) }
        lier(st, args)
        let r = sqlite3_step(st)
        return r == SQLITE_DONE || r == SQLITE_ROW
    }

    func lignes(_ sql: String, _ args: [ValeurSQL] = []) -> [Ligne] {
        verrou.lock(); defer { verrou.unlock() }
        var st: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &st, nil) == SQLITE_OK else { return [] }
        defer { sqlite3_finalize(st) }
        lier(st, args)
        var r: [Ligne] = []
        while sqlite3_step(st) == SQLITE_ROW {
            var v: [String: Any] = [:]
            for i in 0..<sqlite3_column_count(st) {
                let nom = String(cString: sqlite3_column_name(st, i))
                switch sqlite3_column_type(st, i) {
                case SQLITE_INTEGER: v[nom] = sqlite3_column_int64(st, i)
                case SQLITE_FLOAT: v[nom] = sqlite3_column_double(st, i)
                case SQLITE_TEXT: v[nom] = String(cString: sqlite3_column_text(st, i))
                default: break
                }
            }
            r.append(Ligne(valeurs: v))
        }
        return r
    }

    private func lier(_ st: OpaquePointer?, _ args: [ValeurSQL]) {
        for (n, a) in args.enumerated() {
            let i = Int32(n + 1)
            switch a {
            case .t(let s): if let s { sqlite3_bind_text(st, i, s, -1, TRANSITOIRE) } else { sqlite3_bind_null(st, i) }
            case .i(let v): sqlite3_bind_int64(st, i, v)
            case .d(let v): if let v { sqlite3_bind_double(st, i, v) } else { sqlite3_bind_null(st, i) }
            }
        }
    }

    func transaction(_ f: () -> Void) {
        verrou.lock(); defer { verrou.unlock() }
        exec("BEGIN")
        f()
        exec("COMMIT")
    }

    private func creer() {
        exec("""
            CREATE TABLE IF NOT EXISTS conversations (cle TEXT PRIMARY KEY, source TEXT NOT NULL, ident TEXT NOT NULL,
            nom TEXT, est_groupe INTEGER DEFAULT 0, derniere INTEGER DEFAULT 0)
            """)
        exec("""
            CREATE TABLE IF NOT EXISTS messages (cle TEXT PRIMARY KEY, conv TEXT NOT NULL, date INTEGER NOT NULL,
            de_moi INTEGER, auteur TEXT, type TEXT, texte TEXT, media TEXT, duree REAL, extra TEXT)
            """)
        exec("CREATE INDEX IF NOT EXISTS messages_conv_date ON messages(conv, date)")
        if !exec("CREATE VIRTUAL TABLE IF NOT EXISTS recherche USING fts5(cle UNINDEXED, conv UNINDEXED, contenu, tokenize='unicode61 remove_diacritics 2')") {
            exec("CREATE VIRTUAL TABLE IF NOT EXISTS recherche USING fts4(cle, conv, contenu)")
        }
        exec("CREATE TABLE IF NOT EXISTS curseurs (nom TEXT PRIMARY KEY, valeur TEXT)")
        exec("""
            CREATE TABLE IF NOT EXISTS etats (cle TEXT PRIMARY KEY, lue INTEGER DEFAULT 0, forcee INTEGER DEFAULT 0,
            traitee INTEGER DEFAULT 0, notifiee INTEGER DEFAULT 0, manuel INTEGER DEFAULT 0, sourdine INTEGER DEFAULT 0)
            """)
        exec("CREATE TABLE IF NOT EXISTS syntheses (cle TEXT PRIMARY KEY, resume TEXT, action INTEGER, reponse TEXT, pour INTEGER)")
        exec("CREATE TABLE IF NOT EXISTS reactions (cle TEXT PRIMARY KEY, cible TEXT NOT NULL, conv TEXT NOT NULL, emoji TEXT NOT NULL, auteur TEXT, de_moi INTEGER DEFAULT 0)")
        exec("CREATE INDEX IF NOT EXISTS reactions_conv ON reactions(conv)")
        exec("CREATE TABLE IF NOT EXISTS mes_reactions (cible TEXT PRIMARY KEY, conv TEXT NOT NULL, emoji TEXT NOT NULL, salon TEXT, id_envoi TEXT)")
        exec("CREATE TABLE IF NOT EXISTS avatars (conv TEXT PRIMARY KEY, mxc TEXT NOT NULL)")
        exec("CREATE TABLE IF NOT EXISTS brouillons (conv TEXT PRIMARY KEY, texte TEXT NOT NULL, date INTEGER)")
        exec("CREATE TABLE IF NOT EXISTS favoris (cle TEXT PRIMARY KEY, conv TEXT NOT NULL, date INTEGER)")
        exec("CREATE TABLE IF NOT EXISTS votes (cle TEXT PRIMARY KEY, sondage TEXT NOT NULL, conv TEXT NOT NULL, auteur TEXT, de_moi INTEGER DEFAULT 0, choix TEXT, date INTEGER)")
        exec("CREATE INDEX IF NOT EXISTS votes_sondage ON votes(sondage)")
        exec("CREATE TABLE IF NOT EXISTS transcriptions (cle TEXT PRIMARY KEY, texte TEXT NOT NULL)")
        exec("CREATE TABLE IF NOT EXISTS supprimes (cle TEXT PRIMARY KEY, jusqua INTEGER NOT NULL DEFAULT 0)")
        exec("CREATE TABLE IF NOT EXISTS programmes (id TEXT PRIMARY KEY, conv TEXT NOT NULL, texte TEXT NOT NULL, quand INTEGER NOT NULL, erreur TEXT)")
    }

    /// Avez-vous déjà écrit dans cette conversation ? (aperçu automatique des liens)
    func aEcritDans(_ conv: String) -> Bool {
        !lignes("SELECT 1 FROM messages WHERE conv = ? AND de_moi = 1 LIMIT 1", [.t(conv)]).isEmpty
    }

    // MARK: Messages programmés

    struct Programme: Identifiable, Hashable { let id: String; let conv: String; let texte: String; let quand: Int64; let erreur: String? }
    func programmes(_ conv: String? = nil) -> [Programme] {
        let l = conv.map { lignes("SELECT * FROM programmes WHERE conv = ? ORDER BY quand", [.t($0)]) } ?? lignes("SELECT * FROM programmes ORDER BY quand")
        return l.map { Programme(id: $0.s("id") ?? "", conv: $0.s("conv") ?? "", texte: $0.s("texte") ?? "", quand: $0.l("quand"), erreur: $0.s("erreur")?.nonVide) }
    }
    func programmer(_ p: Programme) {
        exec("INSERT OR REPLACE INTO programmes (id, conv, texte, quand, erreur) VALUES (?,?,?,?,?)", [.t(p.id), .t(p.conv), .t(p.texte), .i(p.quand), p.erreur.map { .t($0) } ?? .t("")])
    }
    func oublierProgramme(_ id: String) { exec("DELETE FROM programmes WHERE id = ?", [.t(id)]) }

    /// Efface toute l'archive (Réglages > Effacer les données de cet iPhone).
    func toutEffacer() {
        transaction {
            for t in ["conversations", "messages", "recherche", "curseurs", "etats", "syntheses", "reactions", "mes_reactions",
                      "avatars", "brouillons", "favoris", "votes", "transcriptions", "supprimes", "programmes"] { exec("DELETE FROM \(t)") }
        }
        cacheEffaces = nil
    }

    // MARK: Écriture

    /// Ajoute ou met à jour les conversations. `garderNoms` : n'écrase pas le nom d'une conversation connue.
    func enregistrerConversations(_ convs: [Conversation], garderNoms: Bool = false) {
        if convs.isEmpty { return }
        transaction {
            for c in convs {
                let existe = !lignes("SELECT 1 AS x FROM conversations WHERE cle = ?", [.t(c.cle)]).isEmpty
                if !existe {
                    exec("INSERT INTO conversations (cle, source, ident, nom, est_groupe) VALUES (?,?,?,?,?)",
                         [.t(c.cle), .t(c.source.rawValue), .t(c.jid), .t(c.nom), .i(c.estGroupe ? 1 : 0)])
                } else if !garderNoms {
                    exec("UPDATE conversations SET nom = ?, est_groupe = ? WHERE cle = ?", [.t(c.nom), .i(c.estGroupe ? 1 : 0), .t(c.cle)])
                } else if c.nom.contains(where: { $0.isLetter }) {
                    // Noms gardés : on remplace quand même un numéro par un vrai nom
                    exec("UPDATE conversations SET nom = ? WHERE cle = ? AND nom NOT GLOB '*[A-Za-zÀ-ÿ]*'", [.t(c.nom), .t(c.cle)])
                }
            }
        }
    }

    func enregistrerMessages(_ messages: [Message]) {
        if messages.isEmpty { return }
        let eff = effaces()
        transaction {
            for m in messages {
                // Supprimé par vous dans Messagerie : ne revient pas à la synchro suivante
                if eff.messages.contains(m.cle) { continue }
                if let j = eff.convs[m.conv], m.date <= j { continue }
                exec("INSERT OR REPLACE INTO messages (cle, conv, date, de_moi, auteur, type, texte, media, duree, extra) VALUES (?,?,?,?,?,?,?,?,?,?)",
                     [.t(m.cle), .t(m.conv), .i(m.date), .i(m.deMoi ? 1 : 0), .t(m.auteur), .t(m.type), .t(m.texte), .t(m.media), .d(m.duree), .t(m.extra)])
                exec("DELETE FROM recherche WHERE cle = ?", [.t(m.cle)])
                if !m.texte.isEmpty { exec("INSERT INTO recherche (cle, conv, contenu) VALUES (?,?,?)", [.t(m.cle), .t(m.conv), .t(m.texte)]) }
                exec("UPDATE conversations SET derniere = MAX(derniere, ?) WHERE cle = ?", [.i(m.date), .t(m.conv)])
            }
        }
    }

    /// Échos provisoires d'Element (identifiant « ~… ») : doublons du vrai message.
    func purgerEchosElement() {
        supprimerMessages(lignes("SELECT cle FROM messages WHERE cle LIKE 'Element:~%'").compactMap { $0.s("cle") })
    }

    private var cacheEffaces: (messages: Set<String>, convs: [String: Int64])?

    private func effaces() -> (messages: Set<String>, convs: [String: Int64]) {
        verrou.lock(); defer { verrou.unlock() }
        if let c = cacheEffaces { return c }
        var msgs = Set<String>(), convs: [String: Int64] = [:]
        for l in lignes("SELECT cle, jusqua FROM supprimes") {
            guard let c = l.s("cle") else { continue }
            if c.hasPrefix("conv:") { convs[String(c.dropFirst(5))] = l.l("jusqua") } else { msgs.insert(c) }
        }
        cacheEffaces = (msgs, convs)
        return (msgs, convs)
    }

    /// Supprime des messages de Messagerie (et s'en souvient pour ne pas les reprendre). Rien n'est supprimé sur les messageries.
    func effacerMessages(_ cles: [String]) {
        if cles.isEmpty { return }
        var convs = Set<String>()
        for c in cles { if let v = lignes("SELECT conv FROM messages WHERE cle = ?", [.t(c)]).first?.s("conv") { convs.insert(v) } }
        for c in cles { exec("INSERT OR REPLACE INTO supprimes (cle, jusqua) VALUES (?, 0)", [.t(c)]) }
        verrou.lock(); cacheEffaces = nil; verrou.unlock()
        supprimerMessages(cles)
        for conv in convs { recalculerDerniere(conv) }
    }

    /// Supprime toute une conversation de Messagerie ; elle réapparaît seulement si un nouveau message arrive.
    func effacerConversation(_ conv: String, jusqua: Int64) {
        exec("INSERT OR REPLACE INTO supprimes (cle, jusqua) VALUES (?, ?)", [.t("conv:" + conv), .i(jusqua)])
        verrou.lock(); cacheEffaces = nil; verrou.unlock()
        supprimerMessages(lignes("SELECT cle FROM messages WHERE conv = ? AND date <= ?", [.t(conv), .i(jusqua)]).compactMap { $0.s("cle") })
        recalculerDerniere(conv)
    }

    private func recalculerDerniere(_ conv: String) {
        exec("UPDATE conversations SET derniere = COALESCE((SELECT MAX(date) FROM messages WHERE conv = ?), 0) WHERE cle = ?", [.t(conv), .t(conv)])
    }

    func supprimerMessages(_ cles: [String]) {
        if cles.isEmpty { return }
        transaction {
            for c in cles {
                exec("DELETE FROM messages WHERE cle = ?", [.t(c)])
                exec("DELETE FROM recherche WHERE cle = ?", [.t(c)])
                exec("DELETE FROM reactions WHERE cle = ? OR cible = ?", [.t(c), .t(c)])
                exec("DELETE FROM favoris WHERE cle = ?", [.t(c)])
                exec("DELETE FROM votes WHERE cle = ? OR sondage = ?", [.t(c), .t(c)])
            }
        }
    }

    func existantes(_ cles: [String]) -> Set<String> {
        var r = Set<String>()
        var i = 0
        while i < cles.count {
            let lot = Array(cles[i..<min(i + 400, cles.count)])
            let marques = Array(repeating: "?", count: lot.count).joined(separator: ",")
            for l in lignes("SELECT cle FROM messages WHERE cle IN (\(marques))", lot.map { .t($0) }) { if let c = l.s("cle") { r.insert(c) } }
            i += 400
        }
        return r
    }

    // MARK: Curseurs (petites valeurs persistantes)

    func curseurs(_ prefixe: String) -> [String: String] {
        var r: [String: String] = [:]
        for l in lignes("SELECT nom, valeur FROM curseurs WHERE substr(nom, 1, ?) = ?", [.i(Int64(prefixe.count)), .t(prefixe)]) {
            if let n = l.s("nom"), let v = l.s("valeur") { r[String(n.dropFirst(prefixe.count))] = v }
        }
        return r
    }

    func curseur(_ nom: String) -> String? { lignes("SELECT valeur FROM curseurs WHERE nom = ?", [.t(nom)]).first?.s("valeur") }

    func definirCurseur(_ nom: String, _ valeur: String?) {
        if let valeur { exec("INSERT OR REPLACE INTO curseurs (nom, valeur) VALUES (?, ?)", [.t(nom), .t(valeur)]) }
        else { exec("DELETE FROM curseurs WHERE nom = ?", [.t(nom)]) }
    }

    // MARK: Photos de contact

    func definirAvatars(_ a: [String: String]) {
        if a.isEmpty { return }
        transaction { for (c, m) in a { exec("INSERT OR REPLACE INTO avatars (conv, mxc) VALUES (?, ?)", [.t(c), .t(m)]) } }
    }
    func avatar(_ conv: String) -> String? { lignes("SELECT mxc FROM avatars WHERE conv = ?", [.t(conv)]).first?.s("mxc") }

    // MARK: Transcriptions des vocaux (sur cet iPhone seulement)

    func transcriptions() -> [String: String] {
        var r: [String: String] = [:]
        for l in lignes("SELECT cle, texte FROM transcriptions") { if let c = l.s("cle"), let t = l.s("texte") { r[c] = t } }
        return r
    }
    func enregistrerTranscription(_ cle: String, _ texte: String) {
        exec("INSERT OR REPLACE INTO transcriptions (cle, texte) VALUES (?, ?)", [.t(cle), .t(texte)])
    }

    // MARK: Réactions

    func enregistrerReactions(_ rs: [Reaction]) {
        if rs.isEmpty { return }
        transaction {
            for r in rs {
                exec("INSERT OR REPLACE INTO reactions (cle, cible, conv, emoji, auteur, de_moi) VALUES (?,?,?,?,?,?)",
                     [.t(r.cle), .t(r.cible), .t(r.conv), .t(r.emoji), .t(r.auteur), .i(r.deMoi ? 1 : 0)])
            }
        }
    }

    /// Par conversation : date du message reçu le plus récent auquel vous avez réagi.
    func datesMesReactions() -> [String: Int64] {
        var r: [String: Int64] = [:]
        for l in lignes("""
            SELECT m.conv AS conv, MAX(m.date) AS d FROM messages m WHERE m.de_moi = 0 AND (
            m.cle IN (SELECT cible FROM mes_reactions) OR m.cle IN (SELECT cible FROM reactions WHERE de_moi = 1)) GROUP BY m.conv
            """) { if let c = l.s("conv") { r[c] = l.l("d") } }
        return r
    }

    /// Réactions d'une conversation, par message visé.
    func reactions(_ conv: String) -> [String: [Reaction]] {
        Dictionary(grouping: lignes("SELECT * FROM reactions WHERE conv = ?", [.t(conv)]).map {
            Reaction(cle: $0.s("cle") ?? "", cible: $0.s("cible") ?? "", conv: $0.s("conv") ?? "", emoji: $0.s("emoji") ?? "", auteur: $0.s("auteur") ?? "", deMoi: $0.l("de_moi") == 1)
        }, by: { $0.cible })
    }
    func oublierReactionCle(_ cle: String) { exec("DELETE FROM reactions WHERE cle = ?", [.t(cle)]) }
    func oublierReaction(idEvenement: String) { exec("DELETE FROM reactions WHERE cle LIKE ?", [.t("%:" + idEvenement)]) }

    private func maReactionDe(_ l: Ligne) -> MaReaction {
        MaReaction(cible: l.s("cible") ?? "", conv: l.s("conv") ?? "", emoji: l.s("emoji") ?? "", salon: l.s("salon"), idEnvoi: l.s("id_envoi"))
    }
    func mesReactions(_ conv: String) -> [String: MaReaction] {
        Dictionary(lignes("SELECT * FROM mes_reactions WHERE conv = ?", [.t(conv)]).map { (maReactionDe($0).cible, maReactionDe($0)) }, uniquingKeysWith: { a, _ in a })
    }
    func maReaction(_ cible: String) -> MaReaction? { lignes("SELECT * FROM mes_reactions WHERE cible = ?", [.t(cible)]).first.map(maReactionDe) }
    func definirMaReaction(_ cible: String, _ r: MaReaction?) {
        guard let r else { exec("DELETE FROM mes_reactions WHERE cible = ?", [.t(cible)]); return }
        exec("INSERT OR REPLACE INTO mes_reactions (cible, conv, emoji, salon, id_envoi) VALUES (?,?,?,?,?)",
             [.t(r.cible), .t(r.conv), .t(r.emoji), .t(r.salon), .t(r.idEnvoi)])
    }

    // MARK: Lecture

    private func message(_ l: Ligne) -> Message {
        Message(cle: l.s("cle") ?? "", conv: l.s("conv") ?? "", date: l.l("date"), deMoi: l.l("de_moi") == 1, auteur: l.s("auteur") ?? "",
                texte: l.s("texte") ?? "", type: l.s("type") ?? "texte", media: l.s("media"), duree: l.d("duree"), extra: l.s("extra"))
    }

    /// Toutes les conversations : `nbRecents` derniers messages si actives depuis `depuis`, sinon le dernier seul.
    func conversations(depuis: Int64, nbRecents: Int = 60) -> [Conversation] {
        let convs = lignes("SELECT * FROM conversations WHERE derniere > 0 ORDER BY derniere DESC")
        var derniers: [String: Message] = [:]
        for l in lignes("SELECT m.* FROM messages m JOIN conversations c ON c.cle = m.conv AND m.date = c.derniere") {
            let m = message(l); derniers[m.conv] = m
        }
        return convs.compactMap { l in
            guard let cle = l.s("cle"), let src = Source.depuis(l.s("source") ?? "") else { return nil }
            let d = l.l("derniere")
            let msgs = d >= depuis ? messages(cle, avant: nil, limite: nbRecents) : (derniers[cle].map { [$0] } ?? [])
            if msgs.isEmpty { return nil }
            return Conversation(cle: cle, source: src, jid: l.s("ident") ?? "", nom: l.s("nom") ?? "?", estGroupe: l.l("est_groupe") == 1, derniere: d, messages: msgs)
        }
    }

    func conversation(_ cle: String) -> Conversation? {
        guard let l = lignes("SELECT * FROM conversations WHERE cle = ?", [.t(cle)]).first, let src = Source.depuis(l.s("source") ?? "") else { return nil }
        return Conversation(cle: cle, source: src, jid: l.s("ident") ?? "", nom: l.s("nom") ?? "?", estGroupe: l.l("est_groupe") == 1, derniere: l.l("derniere"), messages: messages(cle, avant: nil, limite: 60))
    }

    /// Historique d'une conversation (ordre chronologique), avant une date.
    func messages(_ conv: String, avant: Int64?, limite: Int = 200) -> [Message] {
        lignes("SELECT * FROM messages WHERE conv = ? AND date < ? ORDER BY date DESC LIMIT ?", [.t(conv), .i(avant ?? Int64.max), .i(Int64(limite))]).map(message).reversed()
    }

    func nombreMessages(_ conv: String) -> Int { Int(lignes("SELECT COUNT(*) AS n FROM messages WHERE conv = ?", [.t(conv)]).first?.l("n") ?? 0) }
    func messageParCle(_ cle: String) -> Message? { lignes("SELECT * FROM messages WHERE cle = ?", [.t(cle)]).first.map(message) }

    func messagesEnAttenteDePieceJointe(source: String, depuis: Int64) -> [Message] {
        lignes("SELECT * FROM messages WHERE cle LIKE ? AND date > ? AND texte LIKE 'Waiting for attachment%' ORDER BY date DESC LIMIT 50",
               [.t(source + ":%"), .i(depuis)]).map(message)
    }

    /// Vos messages archivés par erreur comme reçus : remis « de moi ».
    func corrigerMesMessages(_ conv: String, nomMoi: String) {
        exec("UPDATE messages SET de_moi = 1, auteur = 'Vous' WHERE conv = ? AND de_moi = 0 AND auteur = ?", [.t(conv), .t(nomMoi)])
    }
    func clesInconnus(_ conv: String, limite: Int) -> [String] {
        lignes("SELECT cle FROM messages WHERE conv = ? AND de_moi = 0 AND auteur = ? ORDER BY date DESC LIMIT ?", [.t(conv), .t("Quelqu'un"), .i(Int64(limite))]).compactMap { $0.s("cle") }
    }
    func nommerInconnu(_ cle: String, _ nom: String) {
        exec("UPDATE messages SET auteur = ? WHERE cle = ? AND auteur = ?", [.t(nom), .t(cle), .t("Quelqu'un")])
    }

    private func requeteMots(_ texte: String) -> String? {
        let mots = texte.components(separatedBy: CharacterSet.alphanumerics.inverted).filter { !$0.isEmpty }.map { "\"\($0)\"*" }
        return mots.isEmpty ? nil : mots.joined(separator: " ")
    }

    /// Conversations contenant tous les mots cherchés (début de mot).
    func rechercher(_ texte: String) -> Set<String> {
        guard let q = requeteMots(texte) else { return [] }
        return Set(lignes("SELECT DISTINCT conv FROM recherche WHERE recherche MATCH ? LIMIT 2000", [.t(q)]).compactMap { $0.s("conv") })
    }

    /// Messages d'une conversation contenant ces mots (du plus ancien au plus récent).
    func chercherDans(_ conv: String, _ texte: String, limite: Int = 300) -> [Message] {
        guard let q = requeteMots(texte) else { return [] }
        return lignes("SELECT m.* FROM recherche r JOIN messages m ON m.cle = r.cle WHERE recherche MATCH ? AND r.conv = ? ORDER BY m.date DESC LIMIT ?",
                      [.t(q), .t(conv), .i(Int64(limite))]).map(message).reversed()
    }

    /// Recherche globale, avec filtres facultatifs par messagerie et pièces jointes.
    func chercherPartout(_ texte: String, source: Source? = nil, piecesJointes: Bool = false, limite: Int = 300) -> [Message] {
        let q = requeteMots(texte)
        if q == nil && !piecesJointes { return [] }
        var conds: [String] = [], args: [ValeurSQL] = []
        if let q { conds.append("recherche MATCH ?"); args.append(.t(q)) }
        if let source { conds.append("m.conv LIKE ?"); args.append(.t(source.rawValue + ":%")) }
        if piecesJointes { conds.append("m.type IN ('image','video','fichier','audio')") }
        let table = q != nil ? "recherche r JOIN messages m ON m.cle = r.cle" : "messages m"
        args.append(.i(Int64(limite)))
        return lignes("SELECT m.* FROM \(table) WHERE \(conds.joined(separator: " AND ")) ORDER BY m.date DESC LIMIT ?", args).map(message)
    }

    func aDesConversations(_ s: Source) -> Bool { !lignes("SELECT 1 AS x FROM conversations WHERE source = ? LIMIT 1", [.t(s.rawValue)]).isEmpty }

    /// Comptages par messagerie : (conversations, messages).
    func statistiques() -> [Source: (Int, Int)] {
        var r: [Source: (Int, Int)] = [:]
        for l in lignes("SELECT c.source AS s, COUNT(DISTINCT c.cle) AS nc, COUNT(m.cle) AS nm FROM conversations c LEFT JOIN messages m ON m.conv = c.cle GROUP BY c.source") {
            if let s = Source.depuis(l.s("s") ?? "") { r[s] = (Int(l.l("nc")), Int(l.l("nm"))) }
        }
        return r
    }

    // MARK: État local

    func etats() -> [String: EtatConv] {
        var r: [String: EtatConv] = [:]
        for l in lignes("SELECT * FROM etats") {
            guard let c = l.s("cle") else { continue }
            r[c] = EtatConv(lue: l.l("lue"), forcee: l.l("forcee"), traitee: l.l("traitee"), notifiee: l.l("notifiee"), manuel: l.l("manuel") == 1, sourdine: l.l("sourdine") == 1)
        }
        return r
    }
    func enregistrerEtat(_ cle: String, _ e: EtatConv) {
        exec("INSERT OR REPLACE INTO etats (cle, lue, forcee, traitee, notifiee, manuel, sourdine) VALUES (?,?,?,?,?,?,?)",
             [.t(cle), .i(e.lue), .i(e.forcee), .i(e.traitee), .i(e.notifiee), .i(e.manuel ? 1 : 0), .i(e.sourdine ? 1 : 0)])
    }

    func syntheses() -> [String: Synthese] {
        var r: [String: Synthese] = [:]
        for l in lignes("SELECT * FROM syntheses") {
            guard let c = l.s("cle") else { continue }
            r[c] = Synthese(resume: l.s("resume") ?? "", actionRequise: l.l("action") == 1, reponse: l.s("reponse") ?? "", pourLeMessageDu: l.l("pour"))
        }
        return r
    }
    func enregistrerSynthese(_ cle: String, _ s: Synthese?) {
        guard let s else { exec("DELETE FROM syntheses WHERE cle = ?", [.t(cle)]); return }
        exec("INSERT OR REPLACE INTO syntheses (cle, resume, action, reponse, pour) VALUES (?,?,?,?,?)",
             [.t(cle), .t(s.resume), .i(s.actionRequise ? 1 : 0), .t(s.reponse), .i(s.pourLeMessageDu)])
    }

    // MARK: Brouillons (texte vide gardé avec sa date : effacement à partager)

    func brouillons() -> [String: (texte: String, date: Int64)] {
        var r: [String: (String, Int64)] = [:]
        for l in lignes("SELECT conv, texte, date FROM brouillons") { if let c = l.s("conv") { r[c] = (l.s("texte") ?? "", l.l("date")) } }
        return r
    }
    func definirBrouillon(_ conv: String, _ texte: String, date: Int64) {
        exec("INSERT OR REPLACE INTO brouillons (conv, texte, date) VALUES (?,?,?)", [.t(conv), .t(texte), .i(date)])
    }

    // MARK: Favoris

    func favoris() -> [Message] { lignes("SELECT m.* FROM favoris f JOIN messages m ON m.cle = f.cle ORDER BY m.date DESC LIMIT 500").map(message) }
    func clesFavoris(_ conv: String) -> Set<String> { Set(lignes("SELECT cle FROM favoris WHERE conv = ?", [.t(conv)]).compactMap { $0.s("cle") }) }
    func definirFavori(_ m: Message, _ oui: Bool) {
        if oui { exec("INSERT OR REPLACE INTO favoris (cle, conv, date) VALUES (?,?,?)", [.t(m.cle), .t(m.conv), .i(maintenantMs())]) }
        else { exec("DELETE FROM favoris WHERE cle = ?", [.t(m.cle)]) }
    }

    // MARK: Votes des sondages

    func enregistrerVotes(_ votes: [Vote]) {
        if votes.isEmpty { return }
        transaction {
            for v in votes {
                exec("INSERT OR REPLACE INTO votes (cle, sondage, conv, auteur, de_moi, choix, date) VALUES (?,?,?,?,?,?,?)",
                     [.t(v.cle), .t(v.sondage), .t(v.conv), .t(v.auteur), .i(v.deMoi ? 1 : 0), .t(v.choix.joined(separator: "\u{1}")), .i(v.date)])
            }
        }
    }

    /// Votes d'une conversation par sondage ; seul le dernier vote de chaque personne compte.
    func votes(_ conv: String) -> [String: [Vote]] {
        let tous = lignes("SELECT * FROM votes WHERE conv = ? ORDER BY date", [.t(conv)]).map {
            Vote(cle: $0.s("cle") ?? "", sondage: $0.s("sondage") ?? "", conv: $0.s("conv") ?? "", auteur: $0.s("auteur") ?? "?", deMoi: $0.l("de_moi") == 1,
                 choix: ($0.s("choix") ?? "").components(separatedBy: "\u{1}").filter { !$0.isEmpty }, date: $0.l("date"))
        }
        return Dictionary(grouping: tous, by: { $0.sondage }).mapValues { l in
            var parPersonne: [String: Vote] = [:]
            for v in l { parPersonne[v.deMoi ? "Vous" : v.auteur] = v }
            return Array(parPersonne.values)
        }
    }
}

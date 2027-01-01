import Foundation
import Security

/// Petit coffre (trousseau iOS) pour les jetons : jamais dans les préférences en clair.
enum Coffre {
    private static let service = "fr.messagerie.unifiee"
    static func lire(_ cle: String) -> String {
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service,
                                kSecAttrAccount as String: cle, kSecReturnData as String: true, kSecMatchLimit as String: kSecMatchLimitOne]
        var r: CFTypeRef?
        guard SecItemCopyMatching(q as CFDictionary, &r) == errSecSuccess, let d = r as? Data else { return "" }
        return String(decoding: d, as: UTF8.self)
    }
    static func ecrire(_ cle: String, _ valeur: String) {
        let base: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service, kSecAttrAccount as String: cle]
        SecItemDelete(base as CFDictionary)
        guard !valeur.isEmpty else { return }
        var q = base
        q[kSecValueData as String] = Data(valeur.utf8)
        // Lisible en arrière-plan une fois l'iPhone déverrouillé une première fois (actualisation de fond)
        q[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        SecItemAdd(q as CFDictionary, nil)
    }
}

/// Réglages et identifiants de connexion, saisis dans l'appli (Réglages) ou importés.
/// Rien n'est codé en dur : aucune adresse ni aucun jeton n'est livré avec l'appli.
final class Config: @unchecked Sendable {
    static let partagee = Config()
    private let p: UserDefaults

    init(defaults: UserDefaults = .standard) { p = defaults }

    private func s(_ k: String) -> String { (p.string(forKey: k) ?? "").trimmingCharacters(in: .whitespacesAndNewlines) }
    private func set(_ k: String, _ v: String) { p.set(v.trimmingCharacters(in: .whitespacesAndNewlines), forKey: k) }
    private func bool(_ k: String, _ d: Bool) -> Bool { p.object(forKey: k) == nil ? d : p.bool(forKey: k) }
    private func int(_ k: String, _ d: Int) -> Int { p.object(forKey: k) == nil ? d : p.integer(forKey: k) }

    // Serveur Matrix (Synapse) et passerelles mautrix
    var matrixUrls: String { get { s("matrix.urls") } set { set("matrix.urls", newValue) } }
    var matrixUtilisateur: String { get { s("matrix.user") } set { set("matrix.user", newValue) } }
    var matrixJeton: String { get { Coffre.lire("matrix.jeton") } set { Coffre.ecrire("matrix.jeton", newValue.trimmingCharacters(in: .whitespacesAndNewlines)) } }
    var moiFantome: String { get { s("matrix.moi") } set { set("matrix.moi", newValue) } }

    // Relais Element
    var relaisUrls: String { get { s("relais.urls") } set { set("relais.urls", newValue) } }
    var relaisJeton: String { get { Coffre.lire("relais.jeton") } set { Coffre.ecrire("relais.jeton", newValue.trimmingCharacters(in: .whitespacesAndNewlines)) } }

    // Teams (lecture seule), même jeton que le relais
    var teamsUrls: String { get { s("teams.urls") } set { set("teams.urls", newValue) } }
    var afficherTeams: Bool { get { bool("teams", true) } set { p.set(newValue, forKey: "teams") } }
    var teamsAdresses: [String] {
        let l = Config.liste(teamsUrls)
        if !l.isEmpty { return l }
        var r: [String] = []
        for u in Config.liste(relaisUrls) {
            if let c = URLComponents(string: u), let h = c.host, let sch = c.scheme {
                let a = "\(sch)://\(h):8789"
                if !r.contains(a) { r.append(a) }
            }
        }
        return r
    }

    // Ollama
    var ollamaUrls: String { get { s("ollama.urls") } set { set("ollama.urls", newValue) } }
    var ollamaModele: String { get { s("ollama.modele").nonVide ?? "qwen3:8b" } set { set("ollama.modele", newValue) } }

    // Préférences
    var jours: Int { get { int("jours", 3) } set { p.set(newValue, forKey: "jours") } }
    var intervalle: Int { get { int("intervalle", 60) } set { p.set(newValue, forKey: "intervalle") } }
    var notifications: Bool { get { bool("notifications", true) } set { p.set(newValue, forKey: "notifications") } }
    /// Transmettre vos émoticônes aux contacts (sinon elles restent sur cet iPhone).
    var envoyerReactions: Bool { get { bool("reactions", true) } set { p.set(newValue, forKey: "reactions") } }
    /// Noms du carnet d'adresses à la place des numéros (lecture seule, sur l'iPhone).
    /// Liens t.me touchés dans un message : ouverts dans Messagerie (par la passerelle) plutôt que dans Telegram.
    var liensTelegramIci: Bool { get { bool("liensTelegramIci", true) } set { p.set(newValue, forKey: "liensTelegramIci") } }
    var carnet: Bool { get { bool("carnet", true) } set { p.set(newValue, forKey: "carnet") } }
    var synchroArrierePlan: Bool { get { bool("synchroFond", true) } set { p.set(newValue, forKey: "synchroFond") } }
    var tailleTexte: Int { get { int("tailleTexte", 100) } set { p.set(newValue, forKey: "tailleTexte") } }
    /// Notifications par messagerie : "tous", "attendue" (réponse attendue), "aucun".
    func notif(_ s: Source) -> String { p.string(forKey: "notif.\(s.rawValue)") ?? "tous" }
    func definirNotif(_ s: Source, _ v: String) { p.set(v, forKey: "notif.\(s.rawValue)") }
    var antiSpam: Bool { get { bool("antiSpam", true) } set { p.set(newValue, forKey: "antiSpam") } }
    var spamIA: Bool { get { bool("spamIA", false) } set { p.set(newValue, forKey: "spamIA") } }
    var transcriptionAuto: Bool { get { bool("transcriptionAuto", true) } set { p.set(newValue, forKey: "transcriptionAuto") } }
    var liensTelegramIci: Bool { get { bool("liensTelegram", true) } set { p.set(newValue, forKey: "liensTelegram") } }
    var derniereMatrix: String { get { s("matrix.derniere") } set { set("matrix.derniere", newValue) } }
    var dernierRelais: String { get { s("relais.derniere") } set { set("relais.derniere", newValue) } }
    var telephoneWhatsApp: String { get { s("telephoneWhatsApp") } set { set("telephoneWhatsApp", newValue) } }
    var vacances: Bool { get { bool("vacances", false) } set { p.set(newValue, forKey: "vacances") } }
    var vacancesDate: Int64 { get { Int64(p.double(forKey: "vacancesDate")) } set { p.set(Double(newValue), forKey: "vacancesDate") } }
    func pro(_ s: Source) -> Bool { bool("pro.\(s.rawValue)", s == .element || s == .linkedin || s == .teams) }
    func definirPro(_ s: Source, _ v: Bool) { p.set(v, forKey: "pro.\(s.rawValue)") }
    /// Messagerie affichée dans la barre et la liste.
    func active(_ s: Source) -> Bool { bool("active.\(s.rawValue)", true) }
    func definirActive(_ s: Source, _ v: Bool) { p.set(v, forKey: "active.\(s.rawValue)") }

    private func carte(_ k: String) -> [String: String] { (Json.lire(p.string(forKey: k) ?? "{}") ?? [:]).mapValues { "\($0)" } }
    private func ecrireCarte(_ k: String, _ m: [String: String]) { p.set(Json.texte(m), forKey: k) }

    /// Classement manuel d'une conversation : "pro" ou "perso".
    var categories: [String: String] { get { carte("categories") } set { ecrireCarte("categories", newValue) } }
    /// Conversations archivées → date d'archivage.
    var archivees: [String: Int64] {
        get { carte("archivees").mapValues { Int64($0) ?? 0 } }
        set { ecrireCarte("archivees", newValue.mapValues { String($0) }) }
    }
    var epinglees: [String] {
        get { (Json.tableau(Data((p.string(forKey: "epinglees") ?? "[]").utf8)) as? [String]) ?? [] }
        set { p.set(Json.texte(newValue), forKey: "epinglees") }
    }
    /// Réponses rapides (modèles), insérées dans le champ : jamais envoyées sans votre appui.
    var reponsesRapides: [String] {
        get {
            if let t = p.string(forKey: "reponsesRapides"), let a = Json.tableau(Data(t.utf8)) as? [String] { return a }
            return ["Merci, je regarde et je reviens vers toi.", "D'accord, ça marche !", "Je te rappelle dès que possible.",
                    "Je suis en réunion, je te réponds plus tard.", "Bien reçu, merci."]
        }
        set { p.set(Json.texte(newValue), forKey: "reponsesRapides") }
    }
    /// Thème : 0 = comme l'iPhone, 1 = clair, 2 = sombre.
    var theme: Int { get { int("theme", 0) } set { p.set(newValue, forKey: "theme") } }
    /// Conversation affichée avec les couleurs de l'appli d'origine.
    func styleOrigine(_ s: Source) -> Bool { bool("styleOrigine.\(s.rawValue)", true) }
    func definirStyleOrigine(_ s: Source, _ v: Bool) { p.set(v, forKey: "styleOrigine.\(s.rawValue)") }
    /// Heures de silence des notifications (-1 = désactivé).
    var silenceDebut: Int { get { int("silenceDebut", -1) } set { p.set(newValue, forKey: "silenceDebut") } }
    var silenceFin: Int { get { int("silenceFin", 7) } set { p.set(newValue, forKey: "silenceFin") } }
    func enSilence(heure: Int = Calendar.current.component(.hour, from: Date())) -> Bool {
        let d = silenceDebut, f = silenceFin
        if d < 0 || d == f { return false }
        return d < f ? (heure >= d && heure < f) : (heure >= d || heure < f)
    }
    /// Serveur Jitsi Meet pour les appels vidéo.
    var jitsi: String { get { (s("jitsi").nonVide ?? "https://meet.jit.si").trimmingCharacters(in: CharacterSet(charactersIn: "/")) } set { set("jitsi", newValue) } }
    /// Votre statut de présence choisi : offline (par défaut, discret), unavailable ou online.
    var presence: String { get { s("presence").nonVide ?? "offline" } set { set("presence", newValue) } }
    var presenceElement: String { get { s("presenceElement").nonVide ?? presence } set { set("presenceElement", newValue) } }
    /// SMS lus dans Messagerie aussi lus dans Google Messages (désactivé par défaut).
    var lusSmsGoogle: Bool { get { bool("lusSmsGoogle", false) } set { p.set(newValue, forKey: "lusSmsGoogle") } }
    var notifApercu: Int { get { int("notifApercu", 0) } set { p.set(newValue, forKey: "notifApercu") } }
    var verifierMaj: Bool { get { bool("verifierMaj", true) } set { p.set(newValue, forKey: "verifierMaj") } }
    /// Fiche contact : nom choisi par vous pour une conversation.
    var nomsPerso: [String: String] { get { carte("nomsPerso") } set { ecrireCarte("nomsPerso", newValue) } }
    /// Fiche contact unifiée : liens choisis à la main (conversation → personne, ou « seul:… » pour séparer).
    var liensContacts: [String: String] { get { carte("liensContacts") } set { ecrireCarte("liensContacts", newValue) } }

    /// Historique des fichiers importés.
    struct Import: Identifiable, Hashable { let nom: String; let date: Int64; let faits: String; let contenu: String; var id: Int64 { date } }
    var imports: [Import] {
        guard let t = p.string(forKey: "imports"), let a = Json.tableau(Data(t.utf8)) as? [J] else { return [] }
        return a.map { Import(nom: $0.s("nom"), date: $0.l("date"), faits: $0.s("faits"), contenu: $0.s("contenu")) }
    }
    func memoriserImport(nom: String, faits: [String], contenu: String) {
        let l = [Import(nom: nom, date: maintenantMs(), faits: faits.joined(separator: ", "), contenu: contenu)] + imports.filter { $0.contenu != contenu }
        p.set(Json.texte(l.prefix(10).map { ["nom": $0.nom, "date": $0.date, "faits": $0.faits, "contenu": $0.contenu] as J }), forKey: "imports")
    }
    func oublierImport(_ i: Import) {
        p.set(Json.texte(imports.filter { $0.date != i.date }.map { ["nom": $0.nom, "date": $0.date, "faits": $0.faits, "contenu": $0.contenu] as J }), forKey: "imports")
    }

    /// Les messages plus anciens comptent comme lus (fixé au premier lancement : maintenant − 24 h).
    var debutLecture: Int64 {
        if p.object(forKey: "debutLecture") == nil { p.set(Double(maintenantMs() - 86_400_000), forKey: "debutLecture") }
        return Int64(p.double(forKey: "debutLecture"))
    }

    var matrixConfigure: Bool { !matrixUrls.isEmpty && !matrixJeton.isEmpty && !matrixUtilisateur.isEmpty }
    var relaisConfigure: Bool { !relaisUrls.isEmpty && !relaisJeton.isEmpty }
    var ollamaConfigure: Bool { !ollamaUrls.isEmpty }
    var teamsConfigure: Bool { afficherTeams && !relaisJeton.isEmpty && !teamsAdresses.isEmpty }
    var configure: Bool { matrixConfigure || relaisConfigure }

    /// Exporte les réglages au format du fichier de configuration (voir messagerie-config.exemple.json).
    func exporterJson() -> String {
        let o: J = [
            "matrix": ["adresses": matrixUrls, "utilisateur": matrixUtilisateur, "jeton": matrixJeton, "moi": moiFantome],
            "relais": ["adresses": relaisUrls, "jeton": relaisJeton],
            "teams": ["adresses": teamsUrls],
            "ollama": ["adresses": ollamaUrls, "modele": ollamaModele],
            "jours": jours, "intervalle": intervalle, "notifications": notifications, "envoyerReactions": envoyerReactions,
            "tailleTexte": tailleTexte,
        ]
        return Json.texte(o, joli: true)
    }

    /// Importe un fichier de configuration : format de l'appli, client.json de l'app Mac, element.json du relais.
    /// Seules les valeurs présentes remplacent les réglages actuels. Renvoie ce qui a été importé.
    @discardableResult
    func importerJson(_ texte: String) throws -> [String] {
        guard let j = Json.lire(texte) else { throw NSError(domain: "Messagerie", code: 1, userInfo: [NSLocalizedDescriptionKey: "Fichier illisible : ce n'est pas un JSON valide."]) }
        var faits: [String] = []
        func txt(_ o: J, _ k: String) -> String? { o.aCle(k) ? o.s(k).trimmingCharacters(in: .whitespacesAndNewlines).nonVide : nil }
        func adresses(_ o: J, _ cles: [String]) -> String? {
            var l: [String] = []
            for k in cles where o.aCle(k) {
                let brut: [String] = (o[k] as? [Any])?.compactMap { $0 as? String } ?? Config.liste(o.s(k))
                for a in brut {
                    let t = a.trimmingCharacters(in: .whitespacesAndNewlines).trimmingCharacters(in: CharacterSet(charactersIn: "/"))
                    if !t.isEmpty && !l.contains(t) { l.append(t) }
                }
            }
            return l.isEmpty ? nil : l.joined(separator: ", ")
        }
        if let m = j.o("matrix") {
            if let a = adresses(m, ["adresses"]) { matrixUrls = a }
            if let v = txt(m, "utilisateur") { matrixUtilisateur = v }
            if let v = txt(m, "jeton") { matrixJeton = v }
            if let v = txt(m, "moi") { moiFantome = v }
            faits.append("serveur Matrix")
        }
        if let r = j.o("relais") {
            if let a = adresses(r, ["adresses"]) { relaisUrls = a }
            if let v = txt(r, "jeton") { relaisJeton = v }
            faits.append("relais Element")
        }
        if let t = j.o("teams") {
            if let a = adresses(t, ["adresses"]) { teamsUrls = a }
            faits.append("Teams")
        }
        if let o = j.o("ollama") {
            if let a = adresses(o, ["adresses"]) { ollamaUrls = a }
            if let v = txt(o, "modele") { ollamaModele = v }
            faits.append("Ollama")
        }
        if j.aCle("access_token") || j.aCle("homeserver_url") {
            if let a = adresses(j, ["homeserver_url_tailscale", "homeserver_url_lan", "homeserver_url", "homeserver_url_ip"]) { matrixUrls = a }
            if let v = txt(j, "user_id") { matrixUtilisateur = v }
            if let v = txt(j, "access_token") { matrixJeton = v }
            if let v = txt(j, "moi_fantome") { moiFantome = v }
            faits.append("serveur Matrix")
        }
        if j.aCle("jeton") && (j.aCle("url") || j.aCle("url_tailscale")) {
            if let a = adresses(j, ["url_tailscale", "url", "url_ip"]) { relaisUrls = a }
            if let v = txt(j, "jeton") { relaisJeton = v }
            faits.append("relais Element")
        }
        if j.aCle("jours") { jours = j.i("jours", jours); faits.append("préférences") }
        if j.aCle("intervalle") { intervalle = j.i("intervalle", intervalle) }
        if j.aCle("notifications") { notifications = j.b("notifications", notifications) }
        if j.aCle("envoyerReactions") { envoyerReactions = j.b("envoyerReactions", envoyerReactions) }
        if j.aCle("tailleTexte") { tailleTexte = j.i("tailleTexte", tailleTexte) }
        var vus = Set<String>()
        return faits.filter { vus.insert($0).inserted }
    }

    /// Efface toute la configuration de connexion (Réglages > Déconnecter).
    func effacerConnexion() {
        matrixUrls = ""; matrixUtilisateur = ""; matrixJeton = ""; moiFantome = ""
        relaisUrls = ""; relaisJeton = ""; teamsUrls = ""; ollamaUrls = ""
        derniereMatrix = ""; dernierRelais = ""
    }

    static func liste(_ s: String) -> [String] {
        s.components(separatedBy: CharacterSet(charactersIn: ", \n"))
            .map { $0.trimmingCharacters(in: .whitespaces).trimmingCharacters(in: CharacterSet(charactersIn: "/")) }
            .filter { !$0.isEmpty }
    }
}

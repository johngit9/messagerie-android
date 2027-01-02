import Foundation
import SwiftUI

/// Dictionnaire JSON (comme JSONObject sur Android).
typealias J = [String: Any]

extension Dictionary where Key == String, Value == Any {
    /// Texte (vide si absent ou null).
    func s(_ k: String) -> String {
        switch self[k] {
        case let t as String: return t
        case let n as NSNumber: return n.stringValue
        default: return ""
        }
    }
    func o(_ k: String) -> J? { self[k] as? J }
    func a(_ k: String) -> [Any]? { self[k] as? [Any] }
    func objets(_ k: String) -> [J] { (self[k] as? [Any])?.compactMap { $0 as? J } ?? [] }
    func textes(_ k: String) -> [String] { (self[k] as? [Any])?.compactMap { $0 as? String } ?? [] }
    func l(_ k: String, _ defaut: Int64 = 0) -> Int64 {
        switch self[k] {
        case let n as NSNumber: return n.int64Value
        case let t as String: return Int64(t) ?? defaut
        default: return defaut
        }
    }
    /// Nombre éventuel (nil si absent).
    func ln(_ k: String) -> Int64? {
        switch self[k] {
        case let n as NSNumber: return n.int64Value
        case let t as String: return Int64(t)
        default: return nil
        }
    }
    func i(_ k: String, _ defaut: Int = 0) -> Int { Int(l(k, Int64(defaut))) }
    func b(_ k: String, _ defaut: Bool = false) -> Bool {
        switch self[k] {
        case let n as NSNumber: return n.boolValue
        case let t as String: return t == "true" || t == "1"
        default: return defaut
        }
    }
    func aCle(_ k: String) -> Bool { if let v = self[k] { return !(v is NSNull) } else { return false } }
}

enum Json {
    static func lire(_ d: Data) -> J? { (try? JSONSerialization.jsonObject(with: d)) as? J }
    static func lire(_ t: String) -> J? { lire(Data(t.utf8)) }
    static func tableau(_ d: Data) -> [Any]? { (try? JSONSerialization.jsonObject(with: d)) as? [Any] }
    static func texte(_ o: Any, joli: Bool = false) -> String {
        guard JSONSerialization.isValidJSONObject(o),
              let d = try? JSONSerialization.data(withJSONObject: o, options: joli ? [.prettyPrinted, .sortedKeys] : [.sortedKeys]) else { return "{}" }
        return String(decoding: d, as: UTF8.self)
    }
    static func donnees(_ o: Any) -> Data { Data(texte(o).utf8) }
}

/// Maintenant, en millisecondes depuis 1970 (comme System.currentTimeMillis()).
func maintenantMs() -> Int64 { Int64(Date().timeIntervalSince1970 * 1000) }
func dateDe(_ ms: Int64) -> Date { Date(timeIntervalSince1970: Double(ms) / 1000) }

/// Messageries prises en charge. `rawValue` sert de préfixe aux clés (« SMS:!salon… »).
enum Source: String, CaseIterable, Identifiable, Codable {
    case whatsapp = "WhatsApp", sms = "SMS", element = "Element", telegram = "Telegram", linkedin = "LinkedIn", signal = "Signal", teams = "Teams"
    var id: String { rawValue }
    var libelle: String { self == .sms ? "SMS / RCS" : rawValue }
    var couleurHex: UInt32 {
        switch self {
        case .whatsapp: return 0x21B866
        case .sms: return 0x337AFA
        case .element: return 0x0DBD8C
        case .telegram: return 0x29A1D9
        case .linkedin: return 0x0A66C2
        case .signal: return 0x3A76F0
        case .teams: return 0x5B5FC7
        }
    }
    var couleur: Color { Color(hex: couleurHex) }
    var icone: String {
        switch self {
        case .whatsapp: return "phone.bubble.fill"
        case .sms: return "message.fill"
        case .element: return "square.grid.3x3.square"
        case .telegram: return "paperplane.fill"
        case .linkedin: return "briefcase.fill"
        case .signal: return "lock.shield.fill"
        case .teams: return "person.3.fill"
        }
    }
    /// Lien pour ouvrir l'appli officielle (si elle est installée).
    var appliOfficielle: URL? {
        switch self {
        case .whatsapp: return URL(string: "whatsapp://")
        case .telegram: return URL(string: "tg://")
        case .signal: return URL(string: "sgnl://")
        case .linkedin: return URL(string: "linkedin://")
        case .element: return URL(string: "element://")
        case .teams: return URL(string: "msteams://")
        case .sms: return URL(string: "sms:")
        }
    }
    static func depuis(_ id: String) -> Source? { Source(rawValue: id) }
}

func cleConv(_ s: Source, _ jid: String) -> String { "\(s.rawValue):\(jid)" }

/// Un message, toutes sources confondues. Dates en millisecondes.
struct Message: Identifiable, Hashable {
    var cle: String              // "<Source>:<event_id>"
    var conv: String
    var date: Int64
    var deMoi: Bool
    var auteur: String
    var texte: String
    var type: String = "texte"   // texte, audio, image, video, fichier, autocollant, position, sondage, appel, autre
    var media: String? = nil
    var duree: Double? = nil
    /// Compléments JSON : cite, html, geo, sondage, modifie, envoi, envoiRaison, fil.
    var extra: String? = nil

    var id: String { cle }
    var texteUtile: String { type == "audio" ? "🎤 (message vocal)" : texte }

    private var x: J? { extra.flatMap { Json.lire($0) } }
    var cite: String? { x?.s("cite").nonVide }
    var html: String? { x?.s("html").nonVide }
    var geo: String? { x?.s("geo").nonVide }
    var modifie: Bool { x?.b("modifie") ?? false }
    var envoi: String? { x?.s("envoi").nonVide }
    var envoiRaison: String? { x?.s("envoiRaison").nonVide }
    var fil: String? { x?.s("fil").nonVide }
    var sondage: Sondage? {
        guard let o = x?.o("sondage") else { return nil }
        let r = o.objets("reponses").map { ($0.s("id"), $0.s("texte")) }
        if r.isEmpty { return nil }
        return Sondage(question: o.s("question"), reponses: r.map { ReponseSondage(id: $0.0, texte: $0.1) }, max: o.i("max", 1), format: o.s("format").nonVide ?? "msc3381")
    }
    /// Identifiant Matrix de l'événement (commence par $), ou nil.
    var evenement: String? {
        let e = cle.apresPremier(":")
        return e.hasPrefix("$") ? e : nil
    }
    /// Éléments du champ média : référence (mxc://… ou element:…), type MIME, nom, vignette.
    var partiesMedia: [String] { media?.components(separatedBy: "#") ?? [] }
    var mime: String { partiesMedia.count > 1 ? partiesMedia[1] : (type == "audio" ? "audio/ogg" : "application/octet-stream") }
    var nomFichier: String? { partiesMedia.count > 2 && !partiesMedia[2].isEmpty ? partiesMedia[2] : nil }
    var vignette: String? { partiesMedia.count > 3 && partiesMedia[3].hasPrefix("mxc://") ? partiesMedia[3] : nil }
}

struct ReponseSondage: Hashable { let id: String; let texte: String }
struct Sondage: Hashable { let question: String; let reponses: [ReponseSondage]; let max: Int; let format: String }

/// Vote à un sondage (le dernier vote de chaque personne compte).
struct Vote: Hashable { let cle: String; let sondage: String; let conv: String; let auteur: String; let deMoi: Bool; let choix: [String]; let date: Int64 }

/// Fabrique le JSON « extra » d'un message (nil si vide).
enum Extra {
    static func de(_ paires: [(String, Any?)]) -> String? {
        var o = J()
        for (k, v) in paires {
            guard let v else { continue }
            if let b = v as? Bool, !b { continue }
            if let t = v as? String, t.isEmpty { continue }
            o[k] = v
        }
        return o.isEmpty ? nil : Json.texte(o)
    }
    static func avec(_ extra: String?, _ cle: String, _ valeur: Any?) -> String? {
        var o = extra.flatMap { Json.lire($0) } ?? J()
        if let valeur { o[cle] = valeur } else { o.removeValue(forKey: cle) }
        return o.isEmpty ? nil : Json.texte(o)
    }
}

struct Conversation: Identifiable, Hashable {
    var cle: String
    var source: Source
    var jid: String
    var nom: String
    var estGroupe: Bool
    var derniere: Int64
    var messages: [Message]     // derniers messages (ordre chronologique)

    var id: String { cle }
    var dernierDeMoi: Bool { messages.last?.deMoi ?? false }
    /// Statuts WhatsApp (lecture seule).
    var estStatuts: Bool { source == .whatsapp && jid.hasPrefix("status@broadcast") }
    static func == (a: Conversation, b: Conversation) -> Bool { a.cle == b.cle && a.derniere == b.derniere && a.nom == b.nom && a.messages.count == b.messages.count }
    func hash(into h: inout Hasher) { h.combine(cle) }
}

/// Résumé IA, valable tant qu'aucun nouveau message n'arrive.
struct Synthese: Hashable { let resume: String; let actionRequise: Bool; let reponse: String; let pourLeMessageDu: Int64 }

/// État local d'une conversation (rien de tout cela n'est envoyé aux réseaux).
struct EtatConv: Hashable {
    var lue: Int64 = 0
    var forcee: Int64 = 0
    var traitee: Int64 = 0
    var notifiee: Int64 = 0
    var manuel: Bool = false
    var sourdine: Bool = false
}

enum EtatSource: Equatable {
    case inactif, nonConfigure, ok(Int), erreur(String)
    var estErreur: Bool { if case .erreur = self { return true } else { return false } }
}

/// Réaction (émoji) posée sur un message, par un contact ou par vous.
struct Reaction: Hashable { let cle: String; let cible: String; let conv: String; let emoji: String; let auteur: String; let deMoi: Bool }

/// Votre réaction choisie dans l'appli. `idEnvoi` : identifiant Matrix si elle a été transmise.
struct MaReaction: Hashable { let cible: String; let conv: String; let emoji: String; let salon: String?; let idEnvoi: String? }

/// Accusé de lecture d'un contact (reçu, jamais envoyé).
struct LuPar: Hashable { let id: String; let nom: String; let ts: Int64; var evenement: String = "" }

/// Forme de comparaison d'une émoticône : sans teinte de peau ni sélecteurs de variation.
func cleEmoji(_ e: String) -> String {
    String(String.UnicodeScalarView(e.unicodeScalars.filter { !(0x1F3FB...0x1F3FF).contains($0.value) && $0.value != 0xFE0F && $0.value != 0xFE0E }))
}

extension String {
    var nonVide: String? { isEmpty ? nil : self }
    /// Partie après le premier séparateur (toute la chaîne s'il est absent).
    func apresPremier(_ sep: Character) -> String {
        guard let i = firstIndex(of: sep) else { return self }
        return String(self[index(after: i)...])
    }
    func avantPremier(_ sep: Character) -> String {
        guard let i = firstIndex(of: sep) else { return self }
        return String(self[..<i])
    }
    var sansAccents: String { folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "fr_FR")).lowercased() }
    func tronque(_ n: Int) -> String { count > n ? String(prefix(n)) + "…" : self }
}

extension Color {
    init(hex: UInt32, alpha: Double = 1) {
        self.init(.sRGB, red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255, blue: Double(hex & 0xFF) / 255, opacity: alpha)
    }
}

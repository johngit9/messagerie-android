import Foundation

/// Données partagées entre l'appli, le widget et l'extension « Partager » (groupe d'applis).
/// Aucun jeton ici : seulement des compteurs, des noms de conversations récentes et les partages en attente.
enum GroupeApp {
    static let id = "group.fr.messagerie.unifiee"

    static var defauts: UserDefaults? { UserDefaults(suiteName: id) }
    static var dossier: URL? { FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: id) }

    /// Conversation récente proposée dans le menu Partager.
    struct Recente: Codable, Hashable, Identifiable {
        let cle: String
        let nom: String
        let source: String
        let couleur: UInt32
        var id: String { cle }
    }

    /// Ce que le widget affiche.
    struct Instantane: Codable, Equatable {
        var total: Int
        var parSource: [Source]
        var maj: Date
        struct Source: Codable, Equatable { let nom: String; let n: Int; let couleur: UInt32 }
    }

    /// Partage reçu par l'extension, repris par l'appli à son ouverture (rien n'est envoyé sans appui sur Envoyer).
    struct PartageEnAttente: Codable {
        var conv: String?
        var texte: String
        var fichiers: [String]   // noms de fichiers dans dossier/partages
        var date: Date
    }

    static func lireInstantane() -> Instantane? {
        guard let d = defauts?.data(forKey: "instantane") else { return nil }
        return try? JSONDecoder().decode(Instantane.self, from: d)
    }
    static func ecrireInstantane(_ i: Instantane) { defauts?.set(try? JSONEncoder().encode(i), forKey: "instantane") }

    static func lireRecentes() -> [Recente] {
        guard let d = defauts?.data(forKey: "recentes") else { return [] }
        return (try? JSONDecoder().decode([Recente].self, from: d)) ?? []
    }
    static func ecrireRecentes(_ r: [Recente]) { defauts?.set(try? JSONEncoder().encode(r), forKey: "recentes") }

    static var dossierPartages: URL? {
        guard let d = dossier?.appendingPathComponent("partages", isDirectory: true) else { return nil }
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        return d
    }
    static func deposerPartage(_ p: PartageEnAttente) { defauts?.set(try? JSONEncoder().encode(p), forKey: "partage") }
    /// Reprend (et retire) le partage en attente.
    static func reprendrePartage() -> PartageEnAttente? {
        guard let d = defauts?.data(forKey: "partage") else { return nil }
        defauts?.removeObject(forKey: "partage")
        return try? JSONDecoder().decode(PartageEnAttente.self, from: d)
    }
}

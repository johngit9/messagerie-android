import Foundation
import Contacts

/// Noms du carnet d'adresses de l'iPhone : remplacent les numéros affichés à la place d'un nom.
/// Lecture seule, rien ne quitte l'iPhone.
@MainActor final class Carnet {
    static let partage = Carnet()
    /// 9 derniers chiffres du numéro → nom du contact.
    private(set) var noms: [String: String] = [:]

    var autorise: Bool {
        let s = CNContactStore.authorizationStatus(for: .contacts)
        return s == .authorized || s.rawValue == 4   // 4 = accès limité (iOS 18)
    }
    var dejaDemande: Bool { CNContactStore.authorizationStatus(for: .contacts) != .notDetermined }

    func demander() async -> Bool {
        _ = try? await CNContactStore().requestAccess(for: .contacts)
        return autorise
    }

    func charger() async {
        guard autorise else { noms = [:]; return }
        noms = await Task.detached(priority: .utility) { Carnet.lire() }.value
    }

    nonisolated private static func lire() -> [String: String] {
        var d: [String: String] = [:]
        let cles = [CNContactPhoneNumbersKey as CNKeyDescriptor, CNContactFormatter.descriptorForRequiredKeys(for: .fullName)]
        let req = CNContactFetchRequest(keysToFetch: cles)
        try? CNContactStore().enumerateContacts(with: req) { c, _ in
            guard let nom = CNContactFormatter.string(from: c, style: .fullName)?.trimmingCharacters(in: .whitespaces), !nom.isEmpty else { return }
            for n in c.phoneNumbers {
                let chiffres = n.value.stringValue.filter(\.isNumber)
                if chiffres.count >= 8 { d[String(chiffres.suffix(9))] = nom }
            }
        }
        return d
    }

    /// Nom du contact si le texte est un numéro de téléphone (+33 6 12…, 0612…, 33612…@s.whatsapp.net).
    func nom(pourNumero t: String) -> String? {
        guard !noms.isEmpty, Carnet.estNumero(t) else { return nil }
        return noms[String(t.avantPremier("@").filter(\.isNumber).suffix(9))]
    }

    nonisolated static func estNumero(_ t: String) -> Bool {
        let s = t.avantPremier("@")
        let chiffres = s.filter(\.isNumber).count
        return chiffres >= 8 && s.allSatisfy { $0.isNumber || " +-.()".contains($0) }
    }
}

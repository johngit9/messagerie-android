import SwiftUI
import ContactsUI

/// Choix d'un contact du carnet à partager (fiche .vcf). Le sélecteur d'Apple ne donne accès qu'au contact choisi.
struct ChoixContact: UIViewControllerRepresentable {
    let choisi: (CNContact) -> Void
    let annule: () -> Void

    func makeUIViewController(context: Context) -> CNContactPickerViewController {
        let v = CNContactPickerViewController()
        v.delegate = context.coordinator
        return v
    }
    func updateUIViewController(_ v: CNContactPickerViewController, context: Context) {}
    func makeCoordinator() -> Coordinateur { Coordinateur(self) }

    final class Coordinateur: NSObject, CNContactPickerDelegate {
        let parent: ChoixContact
        init(_ p: ChoixContact) { parent = p }
        func contactPicker(_ picker: CNContactPickerViewController, didSelect contact: CNContact) { parent.choisi(contact) }
        func contactPickerDidCancel(_ picker: CNContactPickerViewController) { parent.annule() }
    }
}

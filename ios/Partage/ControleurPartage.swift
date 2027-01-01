import UIKit
import SwiftUI
import UniformTypeIdentifiers

/// Extension « Partager » : texte, lien, photos, vidéos ou fichiers vers une conversation de Messagerie.
/// Rien n'est envoyé ici : le partage est déposé, puis Messagerie s'ouvre sur la conversation avec le brouillon prêt.
@objc(ControleurPartage)
final class ControleurPartage: UIViewController {
    override func viewDidLoad() {
        super.viewDidLoad()
        let vue = VuePartage(recentes: GroupeApp.lireRecentes(), groupeDisponible: GroupeApp.dossier != nil,
                             choisir: { [weak self] cle in self?.deposer(conv: cle) },
                             annuler: { [weak self] in self?.extensionContext?.cancelRequest(withError: NSError(domain: "Messagerie", code: 0)) })
        let h = UIHostingController(rootView: vue)
        addChild(h)
        h.view.frame = view.bounds
        h.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(h.view)
        h.didMove(toParent: self)
    }

    private func deposer(conv: String?) {
        Task { @MainActor in
            let (texte, fichiers) = await lireElements()
            GroupeApp.deposerPartage(.init(conv: conv, texte: texte, fichiers: fichiers, date: Date()))
            var c = URLComponents(string: "messagerie://partage")!
            if let conv { c.queryItems = [URLQueryItem(name: "cle", value: conv)] }
            if let u = c.url { ouvrir(u) }
            extensionContext?.completeRequest(returningItems: nil)
        }
    }

    /// Ouvre Messagerie (par la chaîne des répondeurs : seule voie disponible depuis une extension de partage).
    private func ouvrir(_ url: URL) {
        // UIApplication.open est interdit dans une extension : appel par le moteur d'exécution Objective-C.
        // Si iOS le refuse, Messagerie reprend le partage à sa prochaine ouverture.
        let sel = NSSelectorFromString("openURL:options:completionHandler:")
        var r: UIResponder? = self
        while let courant = r {
            if courant.responds(to: sel), let imp = courant.method(for: sel) {
                typealias Ouvrir = @convention(c) (AnyObject, Selector, NSURL, NSDictionary, AnyObject?) -> Void
                unsafeBitCast(imp, to: Ouvrir.self)(courant, sel, url as NSURL, NSDictionary(), nil)
                return
            }
            r = courant.next
        }
    }

    private func lireElements() async -> (String, [String]) {
        var textes: [String] = []
        var fichiers: [String] = []
        let items = (extensionContext?.inputItems as? [NSExtensionItem]) ?? []
        for item in items {
            for p in item.attachments ?? [] {
                if p.hasItemConformingToTypeIdentifier(UTType.url.identifier), !p.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
                    if let u = try? await p.loadItem(forTypeIdentifier: UTType.url.identifier) as? URL { textes.append(u.absoluteString) }
                } else if p.hasItemConformingToTypeIdentifier(UTType.plainText.identifier), !p.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
                    if let t = try? await p.loadItem(forTypeIdentifier: UTType.plainText.identifier) as? String { textes.append(t) }
                } else if let type = [UTType.image, .movie, .pdf, .data].first(where: { p.hasItemConformingToTypeIdentifier($0.identifier) }),
                          let nom = await copier(p, type) {
                    fichiers.append(nom)
                }
            }
        }
        return (textes.joined(separator: "\n"), fichiers)
    }

    /// Copie le fichier partagé dans le dossier du groupe d'applis.
    private func copier(_ p: NSItemProvider, _ type: UTType) async -> String? {
        guard let dossier = GroupeApp.dossierPartages else { return nil }
        return await withCheckedContinuation { suite in
            p.loadFileRepresentation(forTypeIdentifier: type.identifier) { url, _ in
                guard let url else { suite.resume(returning: nil); return }
                let nom = UUID().uuidString.prefix(8) + "-" + url.lastPathComponent
                let dest = dossier.appendingPathComponent(String(nom))
                do { try FileManager.default.copyItem(at: url, to: dest); suite.resume(returning: String(nom)) } catch { suite.resume(returning: nil) }
            }
        }
    }
}

struct VuePartage: View {
    let recentes: [GroupeApp.Recente]
    let groupeDisponible: Bool
    let choisir: (String?) -> Void
    let annuler: () -> Void

    var body: some View {
        NavigationStack {
            List {
                if !groupeDisponible {
                    Text("Partage indisponible : l'appli n'a pas accès au groupe d'applis (signature).").foregroundStyle(.secondary)
                }
                Section {
                    Button { choisir(nil) } label: { Label("Choisir la conversation dans Messagerie", systemImage: "magnifyingglass") }
                }
                if !recentes.isEmpty {
                    Section("Conversations récentes") {
                        ForEach(recentes) { r in
                            Button { choisir(r.cle) } label: {
                                HStack {
                                    Circle().fill(Color(red: Double((r.couleur >> 16) & 0xFF) / 255, green: Double((r.couleur >> 8) & 0xFF) / 255, blue: Double(r.couleur & 0xFF) / 255)).frame(width: 10, height: 10)
                                    Text(r.nom).foregroundStyle(.primary)
                                    Spacer()
                                    Text(r.source).font(.caption).foregroundStyle(.secondary)
                                }
                                .frame(minHeight: 44)
                            }
                        }
                    }
                }
                Section {
                    Text("Rien n'est envoyé d'ici : Messagerie s'ouvre avec le brouillon prêt, vous appuyez sur Envoyer.").font(.footnote).foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Envoyer avec Messagerie").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Annuler", action: annuler) } }
        }
    }
}

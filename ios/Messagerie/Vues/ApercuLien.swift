import SwiftUI
import LinkPresentation

/// Aperçu d'un lien (titre, image, site). Chargé tout seul seulement si vous avez déjà écrit dans la conversation
/// (contact connu) ; sinon le site est affiché et l'aperçu se charge sur appui (comme sur Android).
struct ApercuLien: View {
    let url: URL
    let automatique: Bool
    let couleurTexte: Color
    let fond: Color
    @State private var apercu: ApercusLiens.Apercu?
    @State private var chargement = false
    @State private var echec = false
    @Environment(\.openURL) private var ouvrirURL

    var body: some View {
        Group {
            if let a = apercu {
                Button { ouvrirURL(url) } label: {
                    VStack(alignment: .leading, spacing: 4) {
                        if let i = a.image {
                            Image(uiImage: i).resizable().scaledToFill().frame(maxWidth: 260, maxHeight: 140).clipped()
                                .clipShape(RoundedRectangle(cornerRadius: 8))
                        }
                        if let t = a.titre { Text(t).font(.footnote.weight(.semibold)).lineLimit(2).foregroundStyle(couleurTexte) }
                        Text(url.host() ?? url.absoluteString).font(.caption2).foregroundStyle(couleurTexte.opacity(0.7))
                    }
                    .frame(maxWidth: 260, alignment: .leading)
                    .padding(8).background(RoundedRectangle(cornerRadius: 10).fill(fond))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Aperçu du lien : " + (a.titre ?? url.host() ?? ""))
            } else if !automatique || echec || chargement {
                Button { Task { await charger() } } label: {
                    HStack(spacing: 6) {
                        Text(url.host() ?? "").font(.caption.weight(.bold))
                        Text(chargement ? "Chargement…" : echec ? "Réessayer l'aperçu" : "Aperçu").font(.caption)
                    }
                    .foregroundStyle(couleurTexte)
                    .padding(.horizontal, 8).frame(minHeight: 30).background(Capsule().fill(fond))
                }
                .buttonStyle(.plain)
                .disabled(chargement)
            }
        }
        .task(id: url) { if automatique || ApercusLiens.enCache(url) != nil { await charger() } }
    }

    private func charger() async {
        if let a = ApercusLiens.enCache(url) { apercu = a; return }
        chargement = true; defer { chargement = false }
        apercu = await ApercusLiens.charger(url)
        echec = apercu == nil
    }
}

@MainActor enum ApercusLiens {
    struct Apercu { let titre: String?; let image: UIImage? }
    private static var cache: [URL: Apercu] = [:]

    static func enCache(_ u: URL) -> Apercu? { cache[u] }

    static func charger(_ u: URL) async -> Apercu? {
        if let a = cache[u] { return a }
        let p = LPMetadataProvider()
        p.timeout = 8
        guard let m = try? await p.startFetchingMetadata(for: u) else { return nil }
        var image: UIImage?
        if let ip = m.imageProvider ?? m.iconProvider {
            image = await withCheckedContinuation { suite in
                ip.loadObject(ofClass: UIImage.self) { o, _ in suite.resume(returning: (o as? UIImage)?.preparingThumbnail(of: CGSize(width: 520, height: 520))) }
            }
        }
        let a = Apercu(titre: m.title, image: image)
        cache[u] = a
        return a
    }

    /// Premier lien web d'un texte (ajoute https:// aux liens sans schéma).
    static func premierLien(_ t: String) -> URL? {
        guard t.contains("."), let det = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue) else { return nil }
        for r in det.matches(in: t, range: NSRange(t.startIndex..., in: t)) {
            guard var u = r.url else { continue }
            if u.scheme == nil, let v = URL(string: "https://" + u.absoluteString) { u = v }
            if u.scheme == "http" || u.scheme == "https" { return u }
        }
        return nil
    }
}

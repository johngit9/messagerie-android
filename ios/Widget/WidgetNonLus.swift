import WidgetKit
import SwiftUI

/// Widget des non-lus (écran d'accueil et écran verrouillé). Toucher : ouvre les conversations non lues.
struct Entree: TimelineEntry {
    let date: Date
    let instantane: GroupeApp.Instantane?
}

struct Fournisseur: TimelineProvider {
    func placeholder(in context: Context) -> Entree {
        Entree(date: Date(), instantane: .init(total: 3, parSource: [.init(nom: "WhatsApp", n: 2, couleur: 0x21B866), .init(nom: "SMS", n: 1, couleur: 0x337AFA)], maj: Date()))
    }
    func getSnapshot(in context: Context, completion: @escaping (Entree) -> Void) {
        completion(context.isPreview ? placeholder(in: context) : Entree(date: Date(), instantane: GroupeApp.lireInstantane()))
    }
    func getTimeline(in context: Context, completion: @escaping (Timeline<Entree>) -> Void) {
        // L'appli demande un rafraîchissement à chaque changement ; sinon relecture toutes les 30 min.
        completion(Timeline(entries: [Entree(date: Date(), instantane: GroupeApp.lireInstantane())], policy: .after(Date().addingTimeInterval(1800))))
    }
}

private extension Color {
    init(rvb: UInt32) { self.init(red: Double((rvb >> 16) & 0xFF) / 255, green: Double((rvb >> 8) & 0xFF) / 255, blue: Double(rvb & 0xFF) / 255) }
}

struct VueWidget: View {
    @Environment(\.widgetFamily) private var famille
    let e: Entree
    private let accent = Color(rvb: 0x3B5BDB)

    private var total: Int { e.instantane?.total ?? 0 }
    private var libelle: String { e.instantane == nil ? "Ouvrez Messagerie" : total == 0 ? "Tout est lu" : total == 1 ? "message non lu" : "messages non lus" }
    private var texteTotal: String { total > 999 ? "999+" : "\(total)" }

    var body: some View {
        switch famille {
        case .accessoryCircular:
            ZStack {
                AccessoryWidgetBackground()
                VStack(spacing: 0) {
                    Image(systemName: "bubble.left.and.bubble.right.fill").font(.caption2)
                    Text(texteTotal).font(.headline.monospacedDigit())
                }
            }
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 1) {
                Label("Messagerie", systemImage: "bubble.left.and.bubble.right.fill").font(.caption.weight(.semibold))
                Text(total == 0 ? libelle : "\(texteTotal) \(libelle)").font(.headline)
                if let p = e.instantane?.parSource, !p.isEmpty {
                    Text(p.prefix(3).map { "\($0.nom) \($0.n)" }.joined(separator: " · ")).font(.caption2).lineLimit(1)
                }
            }
        case .accessoryInline:
            Text(total == 0 ? "Messagerie : tout est lu" : "Messagerie : \(texteTotal) non lus")
        default:
            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .firstTextBaseline) {
                    Text(texteTotal).font(.system(size: 40, weight: .bold, design: .rounded)).foregroundStyle(accent).minimumScaleFactor(0.6)
                    Spacer()
                    Image(systemName: "bubble.left.and.bubble.right.fill").foregroundStyle(accent)
                }
                Text(libelle).font(.footnote.weight(.medium)).foregroundStyle(.secondary)
                Spacer(minLength: 0)
                let liste = (e.instantane?.parSource ?? []).prefix(famille == .systemSmall ? 3 : 6)
                if famille == .systemSmall {
                    ForEach(Array(liste), id: \.nom) { p in ligne(p) }
                } else {
                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], alignment: .leading, spacing: 4) {
                        ForEach(Array(liste), id: \.nom) { p in ligne(p) }
                    }
                }
            }
        }
    }

    private func ligne(_ p: GroupeApp.Instantane.Source) -> some View {
        HStack(spacing: 6) {
            Circle().fill(Color(rvb: p.couleur)).frame(width: 8, height: 8)
            Text(p.nom).font(.caption).foregroundStyle(.primary).lineLimit(1)
            Spacer(minLength: 2)
            Text("\(p.n)").font(.caption.weight(.semibold).monospacedDigit()).foregroundStyle(.primary)
        }
    }
}

struct WidgetNonLus: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "nonlus", provider: Fournisseur()) { e in
            VueWidget(e: e)
                .containerBackground(for: .widget) { Color(uiColor: .systemBackground) }
                .widgetURL(URL(string: "messagerie://nonlues"))
        }
        .configurationDisplayName("Messages non lus")
        .description("Nombre de messages non lus, par messagerie.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular, .accessoryRectangular, .accessoryInline])
    }
}

@main
struct PaquetWidgets: WidgetBundle {
    var body: some Widget { WidgetNonLus() }
}

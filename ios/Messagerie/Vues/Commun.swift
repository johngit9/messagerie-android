import SwiftUI
import UIKit

/// Palette des maquettes (fond #F6F7F9, cartes blanches, accent #3B5BDB…), avec variante sombre.
enum Palette {
    static let accent = Color(hex: 0x3B5BDB)
    static let fond = Color(uiColor: UIColor { $0.userInterfaceStyle == .dark ? UIColor(red: 0.07, green: 0.07, blue: 0.09, alpha: 1) : UIColor(red: 0.965, green: 0.969, blue: 0.976, alpha: 1) })
    static let carte = Color(uiColor: UIColor { $0.userInterfaceStyle == .dark ? UIColor(red: 0.12, green: 0.12, blue: 0.14, alpha: 1) : .white })
    static let bordure = Color(uiColor: UIColor { $0.userInterfaceStyle == .dark ? UIColor(white: 0.22, alpha: 1) : UIColor(red: 0.925, green: 0.933, blue: 0.949, alpha: 1) })
    static let texte = Color(uiColor: UIColor { $0.userInterfaceStyle == .dark ? UIColor(white: 0.93, alpha: 1) : UIColor(red: 0.082, green: 0.09, blue: 0.11, alpha: 1) })
    static let texte2 = Color(uiColor: UIColor { $0.userInterfaceStyle == .dark ? UIColor(white: 0.65, alpha: 1) : UIColor(red: 0.353, green: 0.376, blue: 0.427, alpha: 1) })
    static let attenteTexte = Color(hex: 0xA04A0B)
    static let attenteFond = Color(hex: 0xFDEEDC)
    static let bandeau = Color(hex: 0x1B2A4A)
}

enum Dates {
    private static let fr = Locale(identifier: "fr_FR")
    private static func f(_ format: String) -> DateFormatter { let d = DateFormatter(); d.locale = fr; d.dateFormat = format; return d }
    private static let heureF = f("HH:mm"), jourF = f("EEE"), dateF = f("dd/MM/yy"), longueF = f("EEEE d MMMM"), longueAnF = f("EEEE d MMMM yyyy")

    static func heure(_ ms: Int64) -> String { heureF.string(from: dateDe(ms)) }
    /// Date courte de la liste : heure aujourd'hui, « hier », jour de la semaine, sinon la date.
    static func courte(_ ms: Int64) -> String {
        let d = dateDe(ms), cal = Calendar.current
        if cal.isDateInToday(d) { return heureF.string(from: d) }
        if cal.isDateInYesterday(d) { return "hier" }
        if let j = cal.dateComponents([.day], from: d, to: Date()).day, j < 7 { return jourF.string(from: d).capitalized }
        return dateF.string(from: d)
    }
    /// Séparateur de jour dans une conversation.
    static func jour(_ ms: Int64) -> String {
        let d = dateDe(ms), cal = Calendar.current
        if cal.isDateInToday(d) { return "Aujourd'hui" }
        if cal.isDateInYesterday(d) { return "Hier" }
        return (cal.isDate(d, equalTo: Date(), toGranularity: .year) ? longueF : longueAnF).string(from: d).capitalized
    }
    static func relative(_ d: Date) -> String {
        let r = RelativeDateTimeFormatter(); r.locale = fr; r.unitsStyle = .full
        return r.localizedString(for: d, relativeTo: Date())
    }
}

/// Aperçu d'un message dans la liste et les notifications.
func apercuMessage(_ m: Message) -> String {
    switch m.type {
    case "audio": return "🎤 Message vocal" + (m.duree.map { " (\(dureeTexte($0)))" } ?? "")
    case "image": return "📷 Photo"
    case "video": return "🎬 Vidéo"
    case "fichier": return "📎 " + (m.nomFichier ?? "Fichier")
    case "autocollant": return "Autocollant"
    default: return m.texte.replacingOccurrences(of: "\n", with: " ")
    }
}

func dureeTexte(_ s: Double) -> String { let t = Int(s.rounded()); return String(format: "%d:%02d", t / 60, t % 60) }

/// Initiales d'un nom (avatar sans photo).
func initiales(_ nom: String) -> String {
    let mots = nom.split(whereSeparator: { $0 == " " || $0 == "-" }).filter { $0.first?.isLetter == true }
    if mots.isEmpty { return String(nom.prefix(1)).uppercased() }
    return mots.prefix(2).compactMap { $0.first.map(String.init) }.joined().uppercased()
}

/// Photo du contact (mxc du serveur) ou initiales sur la couleur de la messagerie.
struct Avatar: View {
    let c: Conversation
    var taille: CGFloat = 46
    @Environment(Moteur.self) private var moteur
    @State private var image: UIImage?

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            Group {
                if let image { Image(uiImage: image).resizable().scaledToFill() }
                else {
                    ZStack {
                        Circle().fill(c.source.couleur.opacity(0.18))
                        if c.estGroupe && initiales(moteur.nom(c)).isEmpty { Image(systemName: "person.3.fill").foregroundStyle(c.source.couleur) }
                        else { Text(initiales(moteur.nom(c))).font(.system(size: taille * 0.38, weight: .semibold)).foregroundStyle(c.source.couleur) }
                    }
                }
            }
            .frame(width: taille, height: taille).clipShape(Circle())
            LogoSource(source: c.source, taille: taille * 0.38).offset(x: 2, y: 2)
        }
        .overlay(alignment: .topTrailing) {
            // Présence du contact (lecture seule, là où la messagerie la transmet)
            if let p = moteur.presences[c.cle] {
                Circle().fill(p == "online" ? Color.green : Color.orange).frame(width: taille * 0.24, height: taille * 0.24)
                    .overlay(Circle().stroke(Palette.fond, lineWidth: 2))
            }
        }
        .task(id: c.cle) {
            guard let mxc = moteur.avatar(c) else { return }
            if let u = await moteur.miniature(mxc, taille: 128), let d = try? Data(contentsOf: u) { image = UIImage(data: d) }
        }
        .accessibilityHidden(true)
    }
}

/// Pastille ronde de la messagerie (couleur + pictogramme).
struct LogoSource: View {
    let source: Source
    var taille: CGFloat = 22
    var body: some View {
        ZStack {
            Circle().fill(source.couleur)
            Image(systemName: source.icone).font(.system(size: taille * 0.5, weight: .bold)).foregroundStyle(.white)
        }
        .frame(width: taille, height: taille)
        .overlay(Circle().stroke(Palette.carte, lineWidth: 1.5))
    }
}

/// Pastille de compteur (non-lus).
struct Compteur: View {
    let n: Int
    var couleur: Color = Palette.accent
    var body: some View {
        Text(n > 999 ? "999+" : "\(n)")
            .font(.caption2.weight(.bold)).foregroundStyle(.white)
            .padding(.horizontal, 6).frame(minWidth: 20, minHeight: 20)
            .background(Capsule().fill(couleur))
    }
}

/// Bref message en bas de l'écran.
struct Annonce: ViewModifier {
    @Environment(Moteur.self) private var moteur
    func body(content: Content) -> some View {
        content.overlay(alignment: .bottom) {
            if let a = moteur.annonce {
                Text(a).font(.subheadline).foregroundStyle(.white).padding(.horizontal, 16).padding(.vertical, 10)
                    .background(Capsule().fill(Color.black.opacity(0.85))).padding(.bottom, 90).padding(.horizontal, 20)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                    .task(id: a) { try? await Task.sleep(nanoseconds: 3_500_000_000); withAnimation { moteur.annonce = nil } }
                    .onTapGesture { withAnimation { moteur.annonce = nil } }
            }
        }
        .animation(.easeInOut, value: moteur.annonce)
    }
}

extension View {
    func avecAnnonces() -> some View { modifier(Annonce()) }
    /// Carte des maquettes : fond blanc, bordure légère, arrondi 16.
    func carte(rayon: CGFloat = 16) -> some View {
        background(RoundedRectangle(cornerRadius: rayon).fill(Palette.carte))
            .overlay(RoundedRectangle(cornerRadius: rayon).stroke(Palette.bordure, lineWidth: 1))
    }
}

/// Feuille de partage iOS (exporter un fichier, un message…).
struct Partage: UIViewControllerRepresentable {
    let elements: [Any]
    func makeUIViewController(context: Context) -> UIActivityViewController { UIActivityViewController(activityItems: elements, applicationActivities: nil) }
    func updateUIViewController(_ vc: UIActivityViewController, context: Context) {}
}

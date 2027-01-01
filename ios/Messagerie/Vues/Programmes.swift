import SwiftUI

/// Choix de l'heure d'un envoi programmé : raccourcis, ou date et heure au choix.
struct ProgrammerEnvoi: View {
    @Environment(Moteur.self) private var moteur
    @Environment(\.dismiss) private var fermer
    let c: Conversation
    @State var texte: String
    let fait: () -> Void
    @State private var quand = Date().addingTimeInterval(3600)

    init(c: Conversation, texte: String, fait: @escaping () -> Void) {
        self.c = c
        self._texte = State(initialValue: texte)
        self.fait = fait
    }

    private var raccourcis: [(String, Date)] {
        let cal = Calendar.current
        let maintenant = Date()
        var l: [(String, Date)] = [("Dans 1 heure", maintenant.addingTimeInterval(3600))]
        if let soir = cal.date(bySettingHour: 18, minute: 0, second: 0, of: maintenant), soir > maintenant.addingTimeInterval(600) { l.append(("Ce soir à 18 h", soir)) }
        if let demain = cal.date(byAdding: .day, value: 1, to: maintenant), let d8 = cal.date(bySettingHour: 8, minute: 0, second: 0, of: demain) { l.append(("Demain à 8 h", d8)) }
        if let lundi = cal.nextDate(after: maintenant, matching: DateComponents(hour: 8, minute: 0, weekday: 2), matchingPolicy: .nextTime) { l.append(("Lundi à 8 h", lundi)) }
        return l
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Message pour \(moteur.nom(c))") {
                    TextField("Message", text: $texte, axis: .vertical).lineLimit(2...8).accessibilityIdentifier("texte-programme")
                }
                Section("Quand") {
                    ForEach(raccourcis, id: \.0) { r in
                        Button { quand = r.1 } label: {
                            HStack {
                                Text(r.0)
                                Spacer()
                                if abs(quand.timeIntervalSince(r.1)) < 30 { Image(systemName: "checkmark").foregroundStyle(Palette.accent) }
                            }
                        }
                    }
                    DatePicker("Date et heure", selection: $quand, in: Date().addingTimeInterval(60)..., displayedComponents: [.date, .hourAndMinute])
                }
                Section {
                    Text("Le message part de cet iPhone à l'heure choisie si Messagerie est ouverte. Sinon iOS peut le retarder : un rappel s'affiche alors, touchez-le pour l'envoyer.")
                        .font(.footnote).foregroundStyle(Palette.texte2)
                }
            }
            .navigationTitle("Programmer l'envoi").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Annuler") { fermer() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Programmer") {
                        moteur.programmer(c, texte, quand: quand)
                        moteur.annonce = "Message programmé pour " + quand.formatted(.dateTime.weekday(.wide).day().month().hour().minute())
                        fait()
                        fermer()
                    }
                    .disabled(texte.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || quand <= Date())
                    .accessibilityIdentifier("valider-programme")
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}

/// Messages programmés de la conversation, au-dessus de la saisie.
struct BandeauProgrammes: View {
    @Environment(Moteur.self) private var moteur
    let c: Conversation
    let reprendre: (String) -> Void

    var body: some View {
        let _ = moteur.versionProgrammes
        let l = moteur.archive.programmes(c.cle)
        if !l.isEmpty {
            VStack(spacing: 4) {
                ForEach(l) { p in
                    HStack(spacing: 8) {
                        Image(systemName: p.erreur == nil ? "clock" : "exclamationmark.triangle").foregroundStyle(p.erreur == nil ? Palette.accent : .red)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(p.erreur.map { "Non envoyé : \($0)" } ?? ("Programmé " + Date(timeIntervalSince1970: Double(p.quand) / 1000).formatted(.dateTime.weekday(.abbreviated).day().month().hour().minute())))
                                .font(.caption.weight(.semibold)).foregroundStyle(p.erreur == nil ? Palette.texte2 : .red)
                            Text(p.texte).font(.footnote).lineLimit(1).foregroundStyle(Palette.texte)
                        }
                        Spacer()
                        if p.erreur != nil { Button("Réessayer") { moteur.reessayerProgramme(p) }.font(.footnote) }
                        Button("Annuler") { moteur.annulerProgramme(p.id); reprendre(p.texte); moteur.annonce = "Envoi programmé annulé" }
                            .font(.footnote).accessibilityIdentifier("annuler-programme")
                    }
                    .padding(.horizontal, 12).padding(.vertical, 6)
                    .background(RoundedRectangle(cornerRadius: 12).fill(Palette.carte))
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(Palette.bordure))
                }
            }
            .padding(.horizontal, 10).padding(.top, 4)
            .accessibilityIdentifier("bandeau-programmes")
        }
    }
}

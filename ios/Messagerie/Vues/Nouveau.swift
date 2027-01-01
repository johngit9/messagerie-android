import SwiftUI

/// Nouveau message : conversation existante, personne Element, ou numéro / pseudo via la passerelle.
struct NouveauView: View {
    @Environment(Moteur.self) private var moteur
    @Environment(\.dismiss) private var fermer
    let ouvrir: (String) -> Void
    @State private var q = ""
    @State private var source: Source = .whatsapp
    @State private var personnes: [Relais.Personne] = []
    @State private var enCours = false
    @State private var message: String?
    @State private var aConfirmer: Relais.Personne?

    private var existantes: [Conversation] {
        guard q.count >= 1 else { return Array(moteur.conversations.filter { !$0.estStatuts }.prefix(12)) }
        let s = q.sansAccents
        return moteur.conversations.filter { !$0.estStatuts && moteur.nom($0).sansAccents.contains(s) }
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    TextField("Nom, numéro (+33…) ou @pseudo", text: $q).textInputAutocapitalization(.never).autocorrectionDisabled()
                        .accessibilityIdentifier("nouveau-recherche")
                }
                if !existantes.isEmpty {
                    Section("Conversations") {
                        ForEach(existantes) { c in
                            Button { ouvrir(c.cle) } label: {
                                HStack { Avatar(c: c, taille: 36); Text(moteur.nom(c)).foregroundStyle(Palette.texte); Spacer(); Text(moteur.libelleSource(c)).font(.caption).foregroundStyle(c.source.couleur) }
                            }
                        }
                    }
                }
                if moteur.cfg.relaisConfigure && q.count >= 2 {
                    Section("Element") {
                        if personnes.isEmpty { Text("Aucune personne trouvée").foregroundStyle(Palette.texte2) }
                        ForEach(personnes) { p in
                            Button { aConfirmer = p } label: { VStack(alignment: .leading) { Text(p.nom).foregroundStyle(Palette.texte); Text(p.id).font(.caption).foregroundStyle(Palette.texte2) } }
                        }
                    }
                }
                if moteur.cfg.matrixConfigure && q.count >= 3 {
                    Section(footer: Text("La discussion est ouverte par la passerelle de votre serveur. Aucun message n'est envoyé tant que vous n'appuyez pas sur Envoyer.")) {
                        Picker("Messagerie", selection: $source) {
                            ForEach(moteur.sourcesNouvelleDiscussion) { Text($0.libelle).tag($0) }
                        }
                        Button {
                            enCours = true
                            Task {
                                let (cle, msg) = await moteur.nouvelleDiscussion(source, q)
                                enCours = false
                                if let cle { ouvrir(cle) } else { message = msg }
                            }
                        } label: { HStack { Text("Écrire à « \(q) » sur \(source.libelle)"); if enCours { Spacer(); ProgressView() } } }
                        .disabled(enCours)
                    }
                }
            }
            .navigationTitle("Nouveau message").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Fermer") { fermer() } } }
            .task(id: q) {
                guard q.count >= 2 else { personnes = []; return }
                try? await Task.sleep(nanoseconds: 350_000_000)
                personnes = await moteur.chercherElement(q)
            }
            .alert("Nouveau message", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) { Button("OK") {} } message: { Text(message ?? "") }
            .confirmationDialog("Ouvrir une discussion ?", isPresented: Binding(get: { aConfirmer != nil }, set: { if !$0 { aConfirmer = nil } }), titleVisibility: .visible, presenting: aConfirmer) { p in
                Button("Discuter avec \(p.nom)") {
                    Task { let (cle, msg) = await moteur.nouvelleDiscussionElement(p); if let cle { ouvrir(cle) } else { message = msg } }
                }
            } message: { p in Text("\(p.nom) recevra une invitation Element à discuter.") }
        }
    }
}

/// Fiche d'une conversation : membres, nom, réglages, quitter.
struct InfosConversationView: View {
    @Environment(Moteur.self) private var moteur
    @Environment(\.dismiss) private var fermer
    let cle: String
    @State private var membres: [Moteur.Membre]?
    @State private var nomPerso = ""
    @State private var nouveauNom = ""
    @State private var quitter = false
    @State private var message: String?
    @State private var inviter = false

    var body: some View {
        if let c = moteur.conversation(cle) {
            Form {
                Section {
                    HStack { Spacer(); VStack(spacing: 8) { Avatar(c: c, taille: 84); Text(moteur.nom(c)).font(.title3.weight(.semibold)); Text(moteur.libelleSource(c)).font(.caption).foregroundStyle(c.source.couleur) }; Spacer() }
                }
                Section(header: Text("Nom affiché dans Messagerie"), footer: Text("Seulement sur vos appareils.")) {
                    TextField(c.nom, text: $nomPerso)
                        .onSubmit { var m = moteur.cfg.nomsPerso; m[c.cle] = nomPerso.nonVide; moteur.cfg.nomsPerso = m; moteur.version += 1 }
                }
                if c.estGroupe && moteur.groupesGerables(c.source) {
                    Section("Nom du groupe (pour tous)") {
                        TextField("Nouveau nom", text: $nouveauNom)
                        Button("Renommer le groupe") { Task { message = await moteur.renommerGroupe(c, nouveauNom).map { "Échec : \($0)" } ?? "Groupe renommé" } }
                            .disabled(nouveauNom.trimmingCharacters(in: .whitespaces).isEmpty)
                    }
                }
                Section("Réglages") {
                    Toggle("Sourdine", isOn: Binding(get: { moteur.etat(c).sourdine }, set: { _ in moteur.basculerSourdine(c) }))
                    Picker("Espace", selection: Binding(get: { moteur.estPro(c) }, set: { moteur.classer(c, $0 ? "pro" : "perso") })) { Text("Perso").tag(false); Text("Pro").tag(true) }
                    Toggle("Épinglée", isOn: Binding(get: { moteur.estEpinglee(c) }, set: { _ in moteur.basculerEpingle(c) }))
                    Toggle("Archivée", isOn: Binding(get: { moteur.estArchivee(c) }, set: { _ in moteur.basculerArchive(c) }))
                }
                if c.estGroupe {
                    Section("Membres") {
                        if let membres {
                            if membres.isEmpty { Text("Liste indisponible").foregroundStyle(Palette.texte2) }
                            ForEach(membres) { m in Text(m.nom) }
                        } else if c.source != .element && c.source != .teams { ProgressView() }
                        if c.source == .element && moteur.cfg.relaisConfigure { Button("Inviter quelqu'un…") { inviter = true } }
                    }
                    if moteur.peutQuitter(c, moteur.natureConnue(c) ?? .groupe) {
                        Section { Button("Quitter le groupe", role: .destructive) { quitter = true } }
                    }
                }
            }
            .navigationTitle("Infos").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("OK") { var m = moteur.cfg.nomsPerso; m[c.cle] = nomPerso.nonVide; moteur.cfg.nomsPerso = m; moteur.version += 1; fermer() } } }
            .task { nomPerso = moteur.cfg.nomsPerso[c.cle] ?? ""; if c.estGroupe { membres = await moteur.membresGroupe(c) ?? [] } }
            .confirmationDialog("Quitter le groupe ?", isPresented: $quitter, titleVisibility: .visible) {
                Button("Quitter « \(moteur.nom(c)) »", role: .destructive) { Task { let e = await moteur.quitterGroupe(c); if let e { message = "Échec : \(e)" } else { fermer() } } }
            } message: { Text("Les autres membres verront que vous êtes parti.") }
            .alert("Infos", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) { Button("OK") {} } message: { Text(message ?? "") }
            .sheet(isPresented: $inviter) { InviterElement(c: c) }
        } else {
            Text("Conversation introuvable")
        }
    }
}

struct InviterElement: View {
    @Environment(Moteur.self) private var moteur
    @Environment(\.dismiss) private var fermer
    let c: Conversation
    @State private var q = ""
    @State private var personnes: [Relais.Personne] = []
    @State private var choisie: Relais.Personne?
    var body: some View {
        NavigationStack {
            List(personnes) { p in Button { choisie = p } label: { VStack(alignment: .leading) { Text(p.nom); Text(p.id).font(.caption).foregroundStyle(Palette.texte2) } } }
                .searchable(text: $q, prompt: "Nom")
                .task(id: q) { try? await Task.sleep(nanoseconds: 350_000_000); personnes = await moteur.chercherElement(q) }
                .navigationTitle("Inviter").navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Annuler") { fermer() } } }
                .confirmationDialog("Inviter ?", isPresented: Binding(get: { choisie != nil }, set: { if !$0 { choisie = nil } }), titleVisibility: .visible, presenting: choisie) { p in
                    Button("Inviter \(p.nom)") { Task { let e = await moteur.inviterElement(c, p); moteur.annonce = e.map { "Échec : \($0)" } ?? "\(p.nom) est invité"; fermer() } }
                }
        }
    }
}

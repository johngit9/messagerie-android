import SwiftUI

enum Dossier: String, CaseIterable, Identifiable {
    case toutes = "Toutes", nonLues = "Non lues", aTraiter = "À traiter", pro = "Pro", perso = "Perso", archivees = "Archivées", spam = "Spam"
    var id: String { rawValue }
}

/// Écran principal : toutes les conversations, filtres, recherche.
struct ListeView: View {
    @Environment(Moteur.self) private var moteur
    @Binding var chemin: NavigationPath
    @State private var dossier: Dossier = .toutes
    @State private var source: Source?
    @State private var recherche = ""
    @State private var resultats: [Message] = []
    @State private var actions: Conversation?
    @State private var nouveau = false
    @State private var aSupprimer: Conversation?
    @State private var aQuitter: Conversation?

    private var sourcesActives: [Source] { Source.allCases.filter { moteur.cfg.active($0) && (moteur.statistiques[$0]?.0 ?? 0) > 0 } }

    private var liste: [Conversation] {
        let m = moteur
        var l = m.conversations.filter { c in
            if let source, c.source != source { return false }
            switch dossier {
            case .toutes: return !m.estArchivee(c) && !m.estSpam(c) && !c.estStatuts
            case .nonLues: return m.estNonLue(c) && !m.estArchivee(c) && !m.estSpam(c)
            case .aTraiter: return m.aTraiter(c) && !m.estArchivee(c) && !m.estSpam(c)
            case .pro: return m.estPro(c) && !m.estArchivee(c) && !m.estSpam(c)
            case .perso: return !m.estPro(c) && !m.estArchivee(c) && !m.estSpam(c) && !c.estStatuts
            case .archivees: return m.estArchivee(c)
            case .spam: return m.estSpam(c)
            }
        }
        if !recherche.isEmpty {
            let q = recherche.sansAccents
            let trouvees = m.archive.rechercher(recherche)
            l = l.filter { m.nom($0).sansAccents.contains(q) || trouvees.contains($0.cle) }
        }
        // Épinglées en tête, dans l'ordre choisi
        let ep = l.filter { m.estEpinglee($0) }.sorted { (m.epinglees.firstIndex(of: $0.cle) ?? 0) < (m.epinglees.firstIndex(of: $1.cle) ?? 0) }
        return ep + l.filter { !m.estEpinglee($0) }
    }

    private func compte(_ d: Dossier) -> Int {
        let m = moteur
        switch d {
        case .toutes: return m.nombreMessagesNonLus(source)
        case .nonLues: return m.conversations.filter { (source == nil || $0.source == source) && m.estNonLue($0) && !m.estArchivee($0) && !m.estSpam($0) }.count
        case .aTraiter: return m.nombreATraiter(source)
        case .pro: return m.nombreMessagesNonLus(source, pro: true)
        case .perso: return m.nombreMessagesNonLus(source, pro: false)
        case .archivees: return 0
        case .spam: return m.risques.values.filter(\.estSpam).count
        }
    }

    var body: some View {
        List {
            Section {
                EnteteListe(dossier: $dossier, source: $source, recherche: $recherche, compte: compte, sources: sourcesActives)
                    .listRowInsets(EdgeInsets()).listRowBackground(Color.clear).listRowSeparator(.hidden)
            }
            if moteur.vacances {
                BandeauVacances().listRowBackground(Color.clear).listRowSeparator(.hidden)
            }
            let pannes = Source.allCases.filter { moteur.sources[$0]?.estErreur == true || moteur.etatsServeur[$0]?.ok == false }
            if !pannes.isEmpty && recherche.isEmpty {
                BandeauPannes(pannes: pannes).listRowBackground(Color.clear).listRowSeparator(.hidden)
                    .onTapGesture { chemin.append(Route.etatMessageries) }
            }
            if !moteur.invitations.isEmpty && recherche.isEmpty {
                BandeauInvitations(chemin: $chemin).listRowBackground(Color.clear).listRowSeparator(.hidden)
            }
            if let imp = moteur.importEnCours {
                HStack { ProgressView(); Text(imp).font(.subheadline).foregroundStyle(Palette.texte2) }
                    .listRowBackground(Color.clear).listRowSeparator(.hidden)
            }
            if dossier == .toutes && source == nil && recherche.isEmpty, let st = moteur.conversations.first(where: \.estStatuts) {
                Button { chemin.append(Route.conversation(st.cle)) } label: {
                    Label("Statuts WhatsApp", systemImage: "circle.dashed").font(.subheadline.weight(.semibold))
                }
                .listRowBackground(Color.clear).listRowSeparator(.hidden)
            }
            let l = liste
            if l.isEmpty && resultats.isEmpty {
                EtatVide(dossier: dossier, configure: moteur.cfg.configure, enCours: moteur.enCours)
                    .listRowBackground(Color.clear).listRowSeparator(.hidden)
            }
            ForEach(l) { c in
                LigneConversation(c: c)
                    .contentShape(Rectangle())
                    .onTapGesture { chemin.append(Route.conversation(c.cle)) }
                    .listRowInsets(EdgeInsets(top: 4, leading: 12, bottom: 4, trailing: 12))
                    .listRowBackground(Color.clear).listRowSeparator(.hidden)
                    .swipeActions(edge: .leading, allowsFullSwipe: true) {
                        Button { withAnimation { moteur.estNonLue(c) ? moteur.marquerLue(c) : moteur.marquerNonLue(c) } } label: {
                            Label(moteur.estNonLue(c) ? "Lu" : "Non lu", systemImage: moteur.estNonLue(c) ? "envelope.open" : "envelope.badge")
                        }.tint(Palette.accent)
                        Button { withAnimation { moteur.basculerEpingle(c) } } label: {
                            Label(moteur.estEpinglee(c) ? "Détacher" : "Épingler", systemImage: moteur.estEpinglee(c) ? "pin.slash" : "pin")
                        }.tint(.orange)
                    }
                    .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                        Button { withAnimation { moteur.basculerArchive(c) } } label: {
                            Label(moteur.estArchivee(c) ? "Désarchiver" : "Archiver", systemImage: "archivebox")
                        }.tint(.gray)
                        Button { withAnimation { moteur.mettreATraiter(c, !moteur.aTraiter(c)) } } label: {
                            Label(moteur.aTraiter(c) ? "Traitée" : "À traiter", systemImage: moteur.aTraiter(c) ? "checkmark.circle" : "flag")
                        }.tint(Palette.attenteTexte)
                    }
                    .contextMenu { MenuConversation(c: c, aSupprimer: $aSupprimer, aQuitter: $aQuitter) }
            }
            if !recherche.isEmpty && !resultats.isEmpty {
                Section("Dans les messages") {
                    ForEach(resultats) { m in
                        Button { chemin.append(Route.conversationSur(m.conv, m.cle)) } label: { LigneResultat(m: m) }
                            .listRowBackground(Palette.carte)
                    }
                }
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .background(Palette.fond)
        .refreshable { await moteur.actualiser(relancerSiOccupe: true) }
        .navigationTitle("Messagerie")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Menu {
                    Button { moteur.toutMarquerLu() } label: { Label("Tout marquer comme lu", systemImage: "checkmark.circle") }
                    Button { moteur.actualiserMaintenant() } label: { Label("Actualiser", systemImage: "arrow.clockwise") }
                    Button { chemin.append(Route.favoris) } label: { Label("Messages favoris", systemImage: "star") }
                    Toggle(isOn: Binding(get: { moteur.vacances }, set: { moteur.definirVacances($0) })) { Label("Mode vacances", systemImage: "sun.max") }
                } label: { Image(systemName: "ellipsis.circle").frame(minWidth: 44, minHeight: 44) }
                .accessibilityLabel("Plus")
            }
            ToolbarItem(placement: .topBarTrailing) {
                HStack(spacing: 4) {
                    if moteur.enCours { ProgressView().controlSize(.small) }
                    Button { chemin.append(Route.reglages) } label: { Image(systemName: "gearshape").frame(minWidth: 44, minHeight: 44) }
                        .accessibilityLabel("Réglages").accessibilityIdentifier("reglages")
                }
            }
        }
        .overlay(alignment: .bottomTrailing) {
            Button { nouveau = true } label: {
                Label("Nouveau", systemImage: "square.and.pencil").font(.body.weight(.semibold)).padding(.horizontal, 18).padding(.vertical, 14)
                    .foregroundStyle(.white).background(Capsule().fill(Palette.accent)).shadow(radius: 4, y: 2)
            }
            .padding(20).accessibilityIdentifier("nouveau")
        }
        .sheet(isPresented: $nouveau) { NouveauView { cle in nouveau = false; chemin.append(Route.conversation(cle)) } }
        .task(id: recherche) {
            guard recherche.count >= 2 else { resultats = []; return }
            try? await Task.sleep(nanoseconds: 300_000_000)
            resultats = moteur.archive.chercherPartout(recherche, source: source, limite: 60)
        }
        .confirmationDialog("Supprimer de Messagerie ?", isPresented: Binding(get: { aSupprimer != nil }, set: { if !$0 { aSupprimer = nil } }), titleVisibility: .visible, presenting: aSupprimer) { c in
            Button("Supprimer", role: .destructive) { moteur.supprimerConversation(c) }
        } message: { _ in Text("Seulement dans Messagerie : les messages restent chez vos contacts et sur les messageries. La conversation revient si un nouveau message arrive.") }
        .confirmationDialog("Quitter le groupe ?", isPresented: Binding(get: { aQuitter != nil }, set: { if !$0 { aQuitter = nil } }), titleVisibility: .visible, presenting: aQuitter) { c in
            Button("Quitter « \(moteur.nom(c)) »", role: .destructive) {
                Task { let e = await moteur.quitterGroupe(c); moteur.annonce = e.map { "Échec : \($0)" } ?? "Vous avez quitté « \(moteur.nom(c)) »" }
            }
        } message: { _ in Text("Les autres membres verront que vous êtes parti.") }
    }
}

/// Haut de la liste (style « Bandeau ») : recherche, dossiers, messageries.
struct EnteteListe: View {
    @Environment(Moteur.self) private var moteur
    @Binding var dossier: Dossier
    @Binding var source: Source?
    @Binding var recherche: String
    let compte: (Dossier) -> Int
    let sources: [Source]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(source?.libelle ?? "Toutes vos messageries").font(.title2.weight(.bold)).foregroundStyle(.white)
                    let n = moteur.nombreMessagesNonLus(source)
                    Text(n == 0 ? "Tout est lu" : "\(n) message\(n > 1 ? "s" : "") non lu\(n > 1 ? "s" : "")").font(.subheadline).foregroundStyle(.white.opacity(0.8))
                }
                Spacer()
                if let d = moteur.derniereActualisation {
                    Text(Dates.heure(Int64(d.timeIntervalSince1970 * 1000))).font(.caption).foregroundStyle(.white.opacity(0.7))
                }
            }
            HStack {
                Image(systemName: "magnifyingglass").foregroundStyle(Palette.texte2)
                TextField("Rechercher dans tous les messages", text: $recherche).textInputAutocapitalization(.never).autocorrectionDisabled()
                    .accessibilityIdentifier("recherche")
                if !recherche.isEmpty {
                    Button { recherche = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(Palette.texte2).frame(minWidth: 44, minHeight: 44) }
                        .accessibilityLabel("Effacer la recherche")
                }
            }
            .padding(.horizontal, 12).frame(minHeight: 44)
            .background(RoundedRectangle(cornerRadius: 12).fill(Palette.carte))
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(Dossier.allCases) { d in
                        let n = compte(d)
                        if d == .toutes || d == .nonLues || d == .aTraiter || d == .pro || d == .perso || n > 0 || d == dossier {
                            Puce(libelle: d.rawValue, n: n, choisie: dossier == d, attente: d == .aTraiter) { withAnimation { dossier = d } }
                        }
                    }
                }
            }
            if sources.count > 1 {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        PuceSource(s: nil, n: moteur.nombreMessagesNonLus(nil), choisie: source == nil, erreur: false) { withAnimation { source = nil } }
                        ForEach(sources) { s in
                            PuceSource(s: s, n: moteur.nombreMessagesNonLus(s), choisie: source == s, erreur: moteur.sources[s]?.estErreur == true) {
                                withAnimation { source = source == s ? nil : s }
                            }
                        }
                    }
                }
            }
        }
        .padding(16)
        .background(LinearGradient(colors: [Palette.bandeau, Palette.accent], startPoint: .topLeading, endPoint: .bottomTrailing))
    }
}

struct Puce: View {
    let libelle: String; let n: Int; let choisie: Bool; var attente = false; let action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Text(libelle).font(.subheadline.weight(choisie ? .semibold : .regular))
                if n > 0 { Text(n > 999 ? "999+" : "\(n)").font(.caption.weight(.bold)).padding(.horizontal, 6).padding(.vertical, 1)
                    .background(Capsule().fill(attente ? Palette.attenteFond : Color.white.opacity(choisie ? 1 : 0.25)))
                    .foregroundStyle(attente ? Palette.attenteTexte : (choisie ? Palette.accent : .white)) }
            }
            .padding(.horizontal, 14).frame(minHeight: 36)
            .foregroundStyle(choisie ? Palette.accent : .white)
            .background(Capsule().fill(choisie ? Color.white : Color.white.opacity(0.15)))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("dossier-" + libelle)
    }
}

struct PuceSource: View {
    let s: Source?; let n: Int; let choisie: Bool; let erreur: Bool; let action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if let s { LogoSource(source: s, taille: 20) } else { Image(systemName: "tray.2.fill").foregroundStyle(choisie ? Palette.accent : .white) }
                Text(s?.rawValue ?? "Toutes").font(.footnote.weight(.medium))
                if erreur { Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange).font(.caption) }
                else if n > 0 { Text("\(n)").font(.caption2.weight(.bold)) }
            }
            .padding(.horizontal, 10).frame(minHeight: 34)
            .foregroundStyle(choisie ? Color(hex: 0x15171C) : .white)
            .background(Capsule().fill(choisie ? Color.white : Color.white.opacity(0.12)))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(s?.libelle ?? "Toutes les messageries")
    }
}

/// Carte d'une conversation dans la liste.
struct LigneConversation: View {
    @Environment(Moteur.self) private var moteur
    let c: Conversation
    var body: some View {
        let nonLus = moteur.nombreNonLus(c)
        let nonLue = moteur.estNonLue(c)
        let dernier = c.messages.last
        let brouillon = moteur.brouillon(c.cle)
        HStack(alignment: .top, spacing: 12) {
            Avatar(c: c)
            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .firstTextBaseline) {
                    if moteur.estEpinglee(c) { Image(systemName: "pin.fill").font(.caption2).foregroundStyle(Palette.texte2) }
                    Text(moteur.nom(c)).font(.body.weight(nonLue ? .bold : .semibold)).foregroundStyle(Palette.texte).lineLimit(1)
                    if moteur.etat(c).sourdine { Image(systemName: "bell.slash.fill").font(.caption2).foregroundStyle(Palette.texte2) }
                    Spacer(minLength: 4)
                    Text(Dates.courte(c.derniere)).font(.caption).foregroundStyle(nonLue ? Palette.accent : Palette.texte2)
                }
                HStack(alignment: .top) {
                    Group {
                        if !brouillon.isEmpty {
                            Text("Brouillon : ").foregroundStyle(.red) + Text(brouillon.replacingOccurrences(of: "\n", with: " "))
                        } else if let d = dernier {
                            Text(d.deMoi ? "Vous : " : (c.estGroupe ? d.auteur + " : " : "")).foregroundStyle(Palette.texte2) + Text(apercuMessage(d))
                        }
                    }
                    .font(.subheadline).foregroundStyle(nonLue ? Palette.texte : Palette.texte2).lineLimit(2)
                    Spacer(minLength: 4)
                    if nonLus > 0 { Compteur(n: nonLus) } else if moteur.estForcee(c) { Circle().fill(Palette.accent).frame(width: 10, height: 10) }
                }
                HStack(spacing: 6) {
                    Text(moteur.libelleSource(c)).font(.caption2.weight(.semibold)).foregroundStyle(c.source.couleur)
                    if moteur.estPro(c) { Text("Pro").font(.caption2.weight(.semibold)).foregroundStyle(Palette.texte2) }
                    if moteur.aTraiter(c) {
                        Text("Réponse attendue").font(.caption2.weight(.semibold)).padding(.horizontal, 7).padding(.vertical, 2)
                            .background(Capsule().fill(Palette.attenteFond)).foregroundStyle(Palette.attenteTexte)
                    }
                    if moteur.resumesEnCours.contains(c.cle) { ProgressView().controlSize(.mini) }
                }
                if let s = moteur.synthese(c), !s.resume.isEmpty, moteur.aTraiter(c) {
                    Text(s.resume).font(.footnote).foregroundStyle(Palette.texte2).lineLimit(2)
                }
            }
        }
        .padding(12)
        .carte()
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("conv-" + c.nom)
    }
}

struct LigneResultat: View {
    @Environment(Moteur.self) private var moteur
    let m: Message
    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack {
                Text(moteur.conversation(m.conv).map { moteur.nom($0) } ?? "").font(.subheadline.weight(.semibold)).lineLimit(1)
                Spacer()
                Text(Dates.courte(m.date)).font(.caption).foregroundStyle(Palette.texte2)
            }
            Text((m.deMoi ? "Vous : " : m.auteur + " : ") + apercuMessage(m)).font(.footnote).foregroundStyle(Palette.texte2).lineLimit(2)
        }
        .foregroundStyle(Palette.texte)
    }
}

/// Menu d'une conversation (appui long).
struct MenuConversation: View {
    @Environment(Moteur.self) private var moteur
    let c: Conversation
    @Binding var aSupprimer: Conversation?
    @Binding var aQuitter: Conversation?
    var body: some View {
        Button { moteur.estNonLue(c) ? moteur.marquerLue(c) : moteur.marquerNonLue(c) } label: {
            Label(moteur.estNonLue(c) ? "Marquer comme lu" : "Marquer comme non lu", systemImage: moteur.estNonLue(c) ? "envelope.open" : "envelope.badge")
        }
        Button { moteur.mettreATraiter(c, !moteur.aTraiter(c)) } label: {
            Label(moteur.aTraiter(c) ? "Pas de réponse attendue" : "Réponse attendue", systemImage: "flag")
        }
        Button { moteur.basculerEpingle(c) } label: { Label(moteur.estEpinglee(c) ? "Détacher" : "Épingler", systemImage: "pin") }
        Button { moteur.basculerSourdine(c) } label: {
            Label(moteur.etat(c).sourdine ? "Réactiver les notifications" : "Mettre en sourdine", systemImage: moteur.etat(c).sourdine ? "bell" : "bell.slash")
        }
        Button { moteur.classer(c, moteur.estPro(c) ? "perso" : "pro") } label: {
            Label(moteur.estPro(c) ? "Ranger en Perso" : "Ranger en Pro", systemImage: "briefcase")
        }
        Button { moteur.basculerArchive(c) } label: { Label(moteur.estArchivee(c) ? "Désarchiver" : "Archiver", systemImage: "archivebox") }
        if moteur.risques[c.cle] != nil || moteur.estSpam(c) {
            Button { moteur.marquerSpam(c, !moteur.estSpam(c)) } label: { Label(moteur.estSpam(c) ? "Pas un spam" : "C'est un spam", systemImage: "exclamationmark.shield") }
        } else if !c.estGroupe && !c.messages.contains(where: \.deMoi) {
            Button { moteur.marquerSpam(c, true) } label: { Label("C'est un spam", systemImage: "exclamationmark.shield") }
        }
        if c.estGroupe && moteur.peutQuitter(c, moteur.natureConnue(c) ?? .groupe) {
            Button(role: .destructive) { aQuitter = c } label: { Label("Quitter le groupe", systemImage: "rectangle.portrait.and.arrow.right") }
        }
        Button(role: .destructive) { aSupprimer = c } label: { Label("Supprimer de Messagerie", systemImage: "trash") }
    }
}

struct EtatVide: View {
    let dossier: Dossier; let configure: Bool; let enCours: Bool
    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: !configure ? "link.badge.plus" : dossier == .aTraiter ? "checkmark.seal" : "tray").font(.system(size: 40)).foregroundStyle(Palette.texte2)
            Text(!configure ? "Aucune messagerie connectée" : enCours ? "Chargement des conversations…" :
                    dossier == .aTraiter ? "Rien à traiter" : dossier == .nonLues ? "Tout est lu" : "Aucune conversation").font(.headline)
            Text(!configure ? "Ouvrez les Réglages pour importer votre configuration ou scanner le QR code d'un autre appareil." :
                    dossier == .aTraiter ? "Aucune réponse attendue de vous pour l'instant." : "").font(.subheadline).foregroundStyle(Palette.texte2).multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity).padding(.vertical, 40)
    }
}

struct BandeauVacances: View {
    @Environment(Moteur.self) private var moteur
    var body: some View {
        HStack {
            Image(systemName: "sun.max.fill").foregroundStyle(Color(hex: 0xA04A0B))
            VStack(alignment: .leading) {
                Text("Mode vacances").font(.subheadline.weight(.semibold)).foregroundStyle(Color(hex: 0x7A3A08))
                Text("Aucune notification Pro").font(.caption).foregroundStyle(Color(hex: 0x7A3A08))
            }
            Spacer()
            Button("Désactiver") { moteur.definirVacances(false) }.font(.subheadline.weight(.semibold)).foregroundStyle(Color(hex: 0xA04A0B))
        }
        .padding(12).background(RoundedRectangle(cornerRadius: 14).fill(Palette.attenteFond))
    }
}

struct BandeauPannes: View {
    @Environment(Moteur.self) private var moteur
    let pannes: [Source]
    var body: some View {
        HStack(alignment: .top) {
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
            VStack(alignment: .leading, spacing: 2) {
                Text(pannes.map(\.libelle).joined(separator: ", ") + (pannes.count > 1 ? " : problème de connexion" : " : problème de connexion")).font(.subheadline.weight(.semibold))
                if let p = pannes.first, case .erreur(let e)? = moteur.sources[p] { Text(e).font(.caption).foregroundStyle(Palette.texte2).lineLimit(2) }
                else if let p = pannes.first, let d = moteur.etatsServeur[p]?.detail, !d.isEmpty { Text(d).font(.caption).foregroundStyle(Palette.texte2).lineLimit(2) }
            }
            Spacer()
            Image(systemName: "chevron.right").foregroundStyle(Palette.texte2)
        }
        .padding(12).carte(rayon: 14)
    }
}

struct BandeauInvitations: View {
    @Environment(Moteur.self) private var moteur
    @Binding var chemin: NavigationPath
    @State private var enCours: String?
    @State private var aRefuser: Relais.Invitation?
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("Invitations Element", systemImage: "envelope.badge").font(.subheadline.weight(.semibold))
            ForEach(moteur.invitations.prefix(3)) { inv in
                VStack(alignment: .leading, spacing: 6) {
                    Text(inv.nom).font(.subheadline.weight(.semibold))
                    Text("\(inv.parNom) vous invite" + (inv.estGroupe ? (inv.membres > 0 ? " · \(inv.membres) membres" : "") : " à discuter")).font(.caption).foregroundStyle(Palette.texte2)
                    HStack {
                        Button {
                            enCours = inv.salon
                            Task {
                                let (cle, msg) = await moteur.accepterInvitation(inv)
                                enCours = nil; moteur.annonce = msg
                                if let cle { chemin.append(Route.conversation(cle)) }
                            }
                        } label: { Text("Rejoindre").frame(minHeight: 36) }.buttonStyle(.borderedProminent).disabled(enCours != nil)
                        Button { aRefuser = inv } label: { Text("Refuser").frame(minHeight: 36) }.buttonStyle(.bordered).disabled(enCours != nil)
                        if enCours == inv.salon { ProgressView() }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12).carte(rayon: 14)
        .confirmationDialog("Refuser l'invitation ?", isPresented: Binding(get: { aRefuser != nil }, set: { if !$0 { aRefuser = nil } }), titleVisibility: .visible, presenting: aRefuser) { inv in
            Button("Refuser", role: .destructive) { Task { if let e = await moteur.refuserInvitation(inv) { moteur.annonce = "Échec : \(e)" } } }
        } message: { inv in Text("Vous ne rejoindrez pas « \(inv.nom) ». La personne pourra voir que l'invitation a été refusée.") }
    }
}

/// Messages mis en favoris (locaux).
struct FavorisView: View {
    @Environment(Moteur.self) private var moteur
    @Binding var chemin: NavigationPath
    var body: some View {
        let l = moteur.archive.favoris()
        List {
            if l.isEmpty { Text("Aucun favori. Appui long sur un message > Favori.").foregroundStyle(Palette.texte2) }
            ForEach(l) { m in Button { chemin.append(Route.conversationSur(m.conv, m.cle)) } label: { LigneResultat(m: m) } }
        }
        .navigationTitle("Favoris")
    }
}

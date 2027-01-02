import SwiftUI
import PhotosUI
import UniformTypeIdentifiers
import QuickLook
import Contacts

/// Écran d'une conversation : messages, réactions, médias, vocaux, saisie.
struct ConversationView: View {
    @Environment(Moteur.self) private var moteur
    @Environment(\.openURL) private var ouvrirURL
    let cle: String
    var cibleInitiale: String? = nil

    @State private var messages: [Message] = []
    @State private var limite = 150
    @State private var toutCharge = false
    @State private var reactions: [String: [Reaction]] = [:]
    @State private var mesReactions: [String: MaReaction] = [:]
    @State private var votes: [String: [Vote]] = [:]
    @State private var favoris: Set<String> = []
    @State private var texte = ""
    @State private var reponseA: Message?
    @State private var enModification: Message?
    @State private var envoiEnCours = false
    @State private var erreur: String?
    @State private var infos = false
    @State private var recherche = ""
    @State private var rechercheOuverte = false
    @State private var aSupprimer: Message?
    @State private var aTransferer: Message?
    @State private var auteursReaction: (Message, [Reaction])?
    @State private var sondageAVoter: (Message, [String])?
    @State private var apercu: URL?
    @State private var surligne: String?
    @State private var premierDefilement = true
    @State private var mentions: [String: String] = [:]
    @State private var membres: [Moteur.Membre] = []
    @State private var ecrivent: [String] = []
    /// Sélection multiple : nil = mode désactivé.
    @State private var selection: Set<String>?
    @State private var transfertGroupe = false
    @State private var suppressionGroupe = false
    @State private var programmer = false
    @State private var infosSalon: Moteur.InfosSalon?
    @State private var lienTelegram: String?

    private var c: Conversation? { moteur.conversation(cle) }

    var body: some View {
        Group {
            if let c {
                contenu(c)
            } else {
                ContentUnavailableView("Conversation introuvable", systemImage: "bubble.left.and.exclamationmark.bubble.right")
            }
        }
        .background(Palette.fond)
        .avecAnnonces()
    }

    private func contenu(_ c: Conversation) -> some View {
        let base = fil(c)
            .environment(\.openURL, OpenURLAction { u in
                // Lien t.me vers une personne, un robot ou un canal public : proposé dans Messagerie
                if moteur.cfg.liensTelegramIci && moteur.cfg.matrixConfigure, let n = LiensTelegram.nom(u) { lienTelegram = n; return .handled }
                return .systemAction
            })
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { barre(c) }
            .searchable(text: $recherche, isPresented: $rechercheOuverte, placement: .navigationBarDrawer, prompt: "Rechercher dans la discussion")
        return dialogues(feuilles(base, c), c)
            .task(id: moteur.version) { charger(c) }
            .task(id: c.cle) {
                // Membres (suggestions de mentions @) et « en train d'écrire » reçu (rien n'est envoyé)
                if c.estGroupe { membres = await moteur.membresGroupe(c) ?? [] }
                infosSalon = await moteur.infosSalon(c)
                guard c.source == .element, moteur.cfg.relaisConfigure else { return }
                while !Task.isCancelled {
                    ecrivent = await Relais(moteur.cfg).saisie(salon: c.jid) ?? []
                    try? await Task.sleep(nanoseconds: 3_000_000_000)
                }
            }
            .onAppear {
                moteur.convOuverte = c.cle
                texte = moteur.brouillon(c.cle)
                moteur.marquerLue(c)
                moteur.actualiserAccusesElement(c)
                Task { if await moteur.recupererReactions(c) { charger(c) } }
            }
            .onDisappear {
                if moteur.convOuverte == c.cle { moteur.convOuverte = nil }
                if enModification == nil { moteur.garderBrouillon(c.cle, texte) }
            }
            .onChange(of: c.derniere) { _, _ in moteur.marquerLue(c); moteur.actualiserAccusesElement(c) }
            .onChange(of: texte) { _, t in if enModification == nil { moteur.garderBrouillon(c.cle, t) } }
    }

    private func fil(_ c: Conversation) -> some View {
        ScrollViewReader { defil in
            ScrollView {
                LazyVStack(spacing: 2) {
                    if !toutCharge && recherche.isEmpty {
                        Button("Messages plus anciens") { limite += 200; charger(c) }.font(.footnote).padding(8)
                    }
                    if let s = moteur.synthese(c), recherche.isEmpty { CarteSynthese(c: c, s: s) { texte = $0 }.padding(.bottom, 8) }
                    let liste = filtres
                    let dernierMoi = liste.last(where: \.deMoi)?.cle
                    let acts = actions(c)
                    ForEach(Array(liste.enumerated()), id: \.element.cle) { i, m in
                        ligne(liste, i, m, c, dernierMoi, acts)
                    }
                    if let lecteurs = moteur.lecteurs[c.cle], c.estGroupe, !lecteurs.isEmpty, let dernier = liste.last, dernier.deMoi {
                        let ont = lecteurs.filter { $0.ts >= dernier.date }
                        if !ont.isEmpty {
                            Text("Lu par " + ont.map(\.nom).prefix(5).joined(separator: ", ") + (ont.count > 5 ? "…" : ""))
                                .font(.caption2).foregroundStyle(Palette.texte2).frame(maxWidth: .infinity, alignment: .trailing)
                        }
                    }
                    Color.clear.frame(height: 4).id("fin")
                }
                .padding(.horizontal, 10)
            }
            .safeAreaInset(edge: .top, spacing: 0) { EnteteConversation(c: c, infos: infosSalon, messages: messages) { cle in surligne = cle; withAnimation { defil.scrollTo(cle, anchor: .center) } } }
            .defaultScrollAnchor(.bottom)
            .scrollDismissesKeyboard(.interactively)
            .onChange(of: messages.last?.cle) { _, _ in
                if let cible = cibleInitiale, premierDefilement { premierDefilement = false; surligne = cible; defil.scrollTo(cible, anchor: .center) }
                else { withAnimation { defil.scrollTo("fin", anchor: .bottom) } }
            }
            .safeAreaInset(edge: .bottom) {
                if let sel = selection {
                    BarreSelection(nombre: sel.count, toutes: filtres.count,
                                   copier: { copierSelection() },
                                   transferer: { transfertGroupe = true },
                                   supprimer: { suppressionGroupe = true },
                                   toutSelectionner: { selection = Set(filtres.map(\.cle)) },
                                   annuler: { selection = nil })
                } else if c.source == .teams {
                    BarreTeams(c: c)
                } else if c.estStatuts {
                    Text("Statuts WhatsApp : lecture seule").font(.footnote).foregroundStyle(Palette.texte2).frame(maxWidth: .infinity).padding(12).background(.bar)
                } else {
                    VStack(spacing: 0) {
                    BandeauProgrammes(c: c) { t in if texte.isEmpty { texte = t } }
                    Saisie(c: c, texte: $texte, reponseA: $reponseA, enModification: $enModification, envoiEnCours: $envoiEnCours,
                           mentions: $mentions, membres: membres, ecrivent: ecrivent, programmer: { programmer = true }) { envoyer(c) }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func ligne(_ liste: [Message], _ i: Int, _ m: Message, _ c: Conversation, _ dernierMoi: String?, _ acts: ActionsMessage) -> some View {
        let prec: Message? = i > 0 ? liste[i - 1] : nil
        let suiv: Message? = i + 1 < liste.count ? liste[i + 1] : nil
        let nouveauJour: Bool = prec.map { Dates.jour($0.date) != Dates.jour(m.date) } ?? true
        let debutBloc: Bool = prec.map { p in p.deMoi != m.deMoi || p.auteur != m.auteur || m.date - p.date > 600_000 } ?? true
        let finBloc: Bool = suiv.map { n in n.deMoi != m.deMoi || n.auteur != m.auteur || n.date - m.date > 600_000 } ?? true
        if nouveauJour {
            Text(Dates.jour(m.date).capitalized).font(.caption.weight(.semibold)).foregroundStyle(Palette.texte2)
                .padding(.horizontal, 10).padding(.vertical, 4).background(Capsule().fill(Palette.carte)).padding(.vertical, 8)
        }
        LigneMessage(m: m, c: c, debutBloc: debutBloc, finBloc: finBloc,
                     reactions: reactions[m.cle] ?? [], maReaction: mesReactions[m.cle], votes: votes[m.cle] ?? [],
                     favori: favoris.contains(m.cle), surligne: surligne == m.cle, dernierDeMoi: m.cle == dernierMoi,
                     actions: acts, selectionne: selection.map { $0.contains(m.cle) })
            .id(m.cle)
            .padding(.top, debutBloc ? 6 : 0)
    }

    @ToolbarContentBuilder
    private func barre(_ c: Conversation) -> some ToolbarContent {
        ToolbarItem(placement: .principal) {
            Button { infos = true } label: {
                HStack(spacing: 8) {
                    Avatar(c: c, taille: 32)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(moteur.nom(c)).font(.headline).foregroundStyle(Palette.texte).lineLimit(1).minimumScaleFactor(0.75)
                        Text(moteur.libelleSource(c) + (c.estGroupe ? " · groupe" : "")).font(.caption2).foregroundStyle(c.source.couleur)
                    }
                }
            }
            .accessibilityIdentifier("titre-conversation")
        }
        ToolbarItemGroup(placement: .topBarTrailing) {
            Button { rechercheOuverte.toggle(); if !rechercheOuverte { recherche = "" } } label: { Image(systemName: "magnifyingglass") }
                .accessibilityLabel("Rechercher dans la discussion")
            Menu {
                if let u = c.source.appliOfficielle {
                    Button { ouvrirURL(u) } label: { Label("Ouvrir \(c.source.rawValue)", systemImage: "arrow.up.forward.app") }
                }
                Button { texte += (texte.isEmpty ? "" : " ") + moteur.cfg.jitsi + "/Messagerie-" + UUID().uuidString.prefix(8) } label: {
                    Label("Appel vidéo (lien Jitsi)", systemImage: "video")
                }
                Picker("Statut", selection: Binding(get: { moteur.statutChoisi(c) }, set: { moteur.choisirStatut(c, $0) })) {
                    Text("Réponse attendue").tag(Moteur.Statut.attendue)
                    Text("Pas de réponse attendue").tag(Moteur.Statut.aucune)
                    Text("Automatique").tag(Moteur.Statut.auto)
                }
                if moteur.cfg.ollamaConfigure {
                    Button { moteur.regenerer(c) } label: { Label("Refaire le résumé IA", systemImage: "sparkles") }
                }
                Button { moteur.marquerNonLue(c) } label: { Label("Marquer comme non lu", systemImage: "envelope.badge") }
                Button { infos = true } label: { Label("Infos", systemImage: "info.circle") }
                Button { exporter(c) } label: { Label("Exporter en texte", systemImage: "square.and.arrow.up") }
            } label: { Image(systemName: "ellipsis.circle") }
            .accessibilityLabel("Plus")
        }
    }

    private func feuilles<V: View>(_ v: V, _ c: Conversation) -> some View {
        v
        .sheet(isPresented: $infos) { NavigationStack { InfosConversationView(cle: cle) } }
        .sheet(item: Binding(get: { aTransferer.map { ElementId(m: $0) } }, set: { aTransferer = $0?.m })) { e in
            ChoixConversation(titre: "Transférer à…") { dest in
                aTransferer = nil
                Task { let (n, err) = await moteur.transferer([e.m], vers: dest); moteur.annonce = err.map { "Échec : \($0)" } ?? (n > 0 ? "Transféré à \(moteur.nom(dest))" : nil) }
            }
        }
        .sheet(item: $apercu) { u in ApercuFichier(url: u).ignoresSafeArea() }
        .sheet(isPresented: $transfertGroupe) {
            ChoixConversation(titre: "Transférer \(selectionnes.count) message\(selectionnes.count > 1 ? "s" : "") à…") { dest in
                transfertGroupe = false
                let l = selectionnes
                selection = nil
                Task { let (n, err) = await moteur.transferer(l, vers: dest); moteur.annonce = err.map { "Échec : \($0)" } ?? "\(n) transféré\(n > 1 ? "s" : "") à \(moteur.nom(dest))" }
            }
        }
        .sheet(isPresented: $programmer) {
            ProgrammerEnvoi(c: c, texte: texte) { texte = "" }
        }
    }

    private func dialogues<V: View>(_ v: V, _ c: Conversation) -> some View {
        v
        .confirmationDialog("Supprimer ce message ?", isPresented: Binding(get: { aSupprimer != nil }, set: { if !$0 { aSupprimer = nil } }), titleVisibility: .visible, presenting: aSupprimer) { m in
            if moteur.supprimablePourTous(m, c) {
                Button("Supprimer pour tout le monde", role: .destructive) {
                    Task { let (_, e) = await moteur.supprimerPourTous([m], c); moteur.annonce = e.map { "Échec : \($0)" } ?? "Message supprimé pour tout le monde"; charger(c) }
                }
            }
            Button("Supprimer dans Messagerie seulement", role: .destructive) { moteur.supprimerLocalement([m.cle]); charger(c) }
        } message: { m in Text(moteur.supprimablePourTous(m, c) ? "« Pour tout le monde » le retire aussi chez vos contacts." : "Le message reste chez vos contacts et sur la messagerie.") }
        .confirmationDialog("Supprimer \(selectionnes.count) message\(selectionnes.count > 1 ? "s" : "") ?", isPresented: $suppressionGroupe, titleVisibility: .visible) {
            let l = selectionnes
            if !l.isEmpty && l.allSatisfy({ moteur.supprimablePourTous($0, c) }) {
                Button("Supprimer pour tout le monde", role: .destructive) {
                    selection = nil
                    Task { let (n, e) = await moteur.supprimerPourTous(l, c); moteur.annonce = e.map { "Échec : \($0)" } ?? "\(n) supprimé\(n > 1 ? "s" : "") pour tout le monde"; charger(c) }
                }
            }
            Button("Supprimer dans Messagerie seulement", role: .destructive) { selection = nil; moteur.supprimerLocalement(l.map(\.cle)); charger(c) }
        } message: { Text("« Pour tout le monde » n'est proposé que si tous les messages choisis sont à vous.") }
        .confirmationDialog("Lien Telegram", isPresented: Binding(get: { lienTelegram != nil }, set: { if !$0 { lienTelegram = nil } }), titleVisibility: .visible, presenting: lienTelegram) { n in
            Button("Ouvrir @\(n) dans Messagerie") {
                Task {
                    let (cle, msg) = await moteur.nouvelleDiscussion(.telegram, "@" + n)
                    if let cle { moteur.aOuvrir = cle } else { moteur.annonce = msg }
                }
            }
            Button("Ouvrir dans Telegram") { if let u = URL(string: "https://t.me/" + n) { ouvrirURL(u) } }
        } message: { n in Text("La discussion avec @\(n) est ouverte par la passerelle de votre serveur. Rien n'est envoyé tant que vous n'écrivez pas.") }
        .confirmationDialog("Voter ?", isPresented: Binding(get: { sondageAVoter != nil }, set: { if !$0 { sondageAVoter = nil } }), titleVisibility: .visible) {
            if let v = sondageAVoter {
                Button("Envoyer mon vote") { Task { if let e = await moteur.voter(v.0, c, v.1) { moteur.annonce = "Échec : \(e)" }; charger(c) } }
            }
        } message: { Text("Votre vote sera visible des autres membres.") }
        .sheet(item: Binding(get: { auteursReaction.map { AuteursId(m: $0.0, r: $0.1) } }, set: { if $0 == nil { auteursReaction = nil } })) { a in
            NavigationStack {
                List(a.r, id: \.cle) { r in HStack { Text(r.emoji).font(.title2); Text(r.deMoi ? "Vous" : r.auteur).fontWeight(r.deMoi ? .semibold : .regular) } }
                    .navigationTitle("Réactions").navigationBarTitleDisplayMode(.inline)
            }
            .presentationDetents([.medium])
        }
    }

    private var filtres: [Message] {
        guard !recherche.isEmpty else { return messages }
        let q = recherche.sansAccents
        return messages.filter { $0.texte.sansAccents.contains(q) || $0.auteur.sansAccents.contains(q) }
    }

    private var selectionnes: [Message] { messages.filter { selection?.contains($0.cle) == true }.sorted { $0.date < $1.date } }

    private func copierSelection() {
        let l = selectionnes
        let multi = Set(l.map(\.auteur)).count > 1 || l.contains(where: \.deMoi) != l.allSatisfy(\.deMoi)
        UIPasteboard.general.string = l.map { m in
            multi || l.count > 1 ? "[\(Dates.heure(m.date))] \(m.deMoi ? "Vous" : m.auteur) : \(m.texteUtile)" : m.texteUtile
        }.joined(separator: "\n")
        moteur.annonce = "\(l.count) message\(l.count > 1 ? "s" : "") copié\(l.count > 1 ? "s" : "")"
        selection = nil
    }

    private func charger(_ c: Conversation) {
        let l = moteur.archive.messages(c.cle, avant: nil, limite: limite)
        toutCharge = l.count < limite
        messages = l.isEmpty ? c.messages : l
        reactions = moteur.archive.reactions(c.cle)
        mesReactions = moteur.archive.mesReactions(c.cle)
        votes = moteur.archive.votes(c.cle)
        favoris = moteur.archive.clesFavoris(c.cle)
        if let cible = cibleInitiale, !messages.contains(where: { $0.cle == cible }), !toutCharge, limite < 5000 { limite *= 2; charger(c) }
    }

    private func envoyer(_ c: Conversation) {
        let t = texte
        guard !t.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, !envoiEnCours else { return }
        envoiEnCours = true
        Task {
            let e: String?
            if let m = enModification { e = await moteur.modifier(m, t, c) }
            else { e = await moteur.envoyer(t, c, cite: reponseA, mentions: mentions, fil: reponseA?.fil) }
            envoiEnCours = false
            if let e { moteur.annonce = "Non envoyé : \(e)" }
            else { texte = ""; reponseA = nil; enModification = nil; mentions = [:]; charger(c) }
        }
    }

    private func exporter(_ c: Conversation) {
        let l = moteur.archive.messages(c.cle, avant: nil, limite: 100_000)
        let t = l.map { "[\(Dates.jour($0.date)) \(Dates.heure($0.date))] \($0.deMoi ? "Vous" : $0.auteur) : \($0.texteUtile)" }.joined(separator: "\n")
        let f = FileManager.default.temporaryDirectory.appendingPathComponent("\(moteur.nom(c).replacingOccurrences(of: "/", with: "-")).txt")
        try? t.write(to: f, atomically: true, encoding: .utf8)
        apercu = f
    }

    private func actions(_ c: Conversation) -> ActionsMessage {
        ActionsMessage(
            repondre: { m in enModification = nil; reponseA = m },
            reagir: { m, e in Task { if let err = await moteur.reagir(m, c, e) { moteur.annonce = "Réaction non transmise : \(err)" }; charger(c) } },
            modifier: { m in reponseA = nil; enModification = m; texte = m.texte },
            supprimer: { m in aSupprimer = m },
            transferer: { m in aTransferer = m },
            favori: { m in moteur.archive.definirFavori(m, !favoris.contains(m.cle)); favoris = moteur.archive.clesFavoris(c.cle) },
            voirReactions: { m, r in auteursReaction = (m, r) },
            voter: { m, choix in sondageAVoter = (m, choix) },
            ouvrir: { u in apercu = u },
            selectionner: { m in
                var s = selection ?? []
                if s.contains(m.cle) { s.remove(m.cle) } else { s.insert(m.cle) }
                selection = s
            }
        )
    }
}

/// Haut de la conversation : « Aussi sur » (même personne ailleurs), message épinglé, messages éphémères.
struct EnteteConversation: View {
    @Environment(Moteur.self) private var moteur
    let c: Conversation
    let infos: Moteur.InfosSalon?
    let messages: [Message]
    let allerA: (String) -> Void

    var body: some View {
        let autres = moteur.autresComptes(c)
        let epingle = infos?.epingles.last.flatMap { cle in messages.first { $0.cle == cle } }
        if !autres.isEmpty || epingle != nil || infos?.ephemereMs != nil {
            VStack(alignment: .leading, spacing: 6) {
                if !autres.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            Text("Aussi sur").font(.caption).foregroundStyle(Palette.texte2)
                            ForEach(autres.prefix(5)) { a in
                                Button { moteur.aOuvrir = a.cle } label: {
                                    HStack(spacing: 4) { LogoSource(source: a.source, taille: 14); Text(moteur.libelleSource(a)).font(.caption.weight(.semibold)) }
                                        .padding(.horizontal, 8).frame(minHeight: 30).background(Capsule().fill(Palette.carte)).overlay(Capsule().stroke(Palette.bordure))
                                }
                                .buttonStyle(.plain)
                                .contextMenu { Button("Ce n'est pas la même personne", systemImage: "person.crop.circle.badge.xmark") { moteur.separerContact(a) } }
                                .accessibilityLabel("Ouvrir sur \(moteur.libelleSource(a))")
                            }
                        }
                    }
                }
                if let e = epingle {
                    Button { allerA(e.cle) } label: {
                        Label { Text(Self.sansMarques(apercuMessage(e))).lineLimit(1) } icon: { Image(systemName: "pin.fill") }
                            .font(.caption).foregroundStyle(Palette.texte).frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .buttonStyle(.plain).accessibilityLabel("Message épinglé : " + apercuMessage(e))
                }
                if let d = infos?.ephemereMs {
                    Label("Messages éphémères : " + Self.duree(d) + (infos?.apresLecture == true ? " après lecture" : ""), systemImage: "timer")
                        .font(.caption).foregroundStyle(Palette.texte2)
                }
            }
            .padding(.horizontal, 12).padding(.vertical, 6)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.bar)
        }
    }

    /// Texte sans les marques de mise en forme (**gras**, __souligné__, ~~barré~~).
    static func sansMarques(_ t: String) -> String {
        ["**", "__", "~~", "`"].reduce(t) { $0.replacingOccurrences(of: $1, with: "") }
    }

    static func duree(_ ms: Int64) -> String {
        let s = ms / 1000
        if s >= 86_400 * 7 && s % (86_400 * 7) == 0 { let n = s / (86_400 * 7); return "\(n) semaine\(n > 1 ? "s" : "")" }
        if s >= 86_400 { let n = s / 86_400; return "\(n) jour\(n > 1 ? "s" : "")" }
        if s >= 3600 { let n = s / 3600; return "\(n) h" }
        return "\(max(1, s / 60)) min"
    }
}

/// Bulle de texte lue d'un bloc par VoiceOver ; les bulles avec boutons (vocal, sondage, média) gardent leurs boutons.
struct AccessibiliteBulle: ViewModifier {
    let m: Message
    func body(content: Content) -> some View {
        if m.type == "texte" {
            content.accessibilityElement(children: .combine)
                .accessibilityLabel((m.deMoi ? "Vous" : m.auteur) + ", " + Dates.heure(m.date) + " : " + apercuMessage(m))
        } else {
            content.accessibilityElement(children: .contain)
        }
    }
}

struct ElementId: Identifiable { let m: Message; var id: String { m.cle } }
struct AuteursId: Identifiable { let m: Message; let r: [Reaction]; var id: String { m.cle } }
extension URL: @retroactive Identifiable { public var id: String { absoluteString } }

struct ActionsMessage {
    let repondre: (Message) -> Void
    let reagir: (Message, String?) -> Void
    let modifier: (Message) -> Void
    let supprimer: (Message) -> Void
    let transferer: (Message) -> Void
    let favori: (Message) -> Void
    let voirReactions: (Message, [Reaction]) -> Void
    let voter: (Message, [String]) -> Void
    let ouvrir: (URL) -> Void
    let selectionner: (Message) -> Void
}

/// Barre du bas en sélection multiple : Copier, Transférer, Supprimer (toujours après confirmation).
struct BarreSelection: View {
    let nombre: Int
    let toutes: Int
    let copier: () -> Void
    let transferer: () -> Void
    let supprimer: () -> Void
    let toutSelectionner: () -> Void
    let annuler: () -> Void

    var body: some View {
        VStack(spacing: 6) {
            HStack {
                Button("Annuler", action: annuler).accessibilityIdentifier("annuler-selection")
                Spacer()
                Text("\(nombre) sélectionné\(nombre > 1 ? "s" : "")").font(.subheadline.weight(.semibold))
                Spacer()
                Button(nombre < toutes ? "Tout" : "", action: toutSelectionner).disabled(nombre >= toutes)
            }
            HStack(spacing: 0) {
                bouton("Copier", "doc.on.doc", copier)
                bouton("Transférer", "arrowshape.turn.up.right", transferer)
                bouton("Supprimer", "trash", supprimer, role: .destructive)
            }
            .disabled(nombre == 0)
        }
        .padding(.horizontal, 14).padding(.vertical, 8)
        .background(.bar)
    }

    private func bouton(_ t: String, _ i: String, _ a: @escaping () -> Void, role: ButtonRole? = nil) -> some View {
        Button(role: role, action: a) {
            VStack(spacing: 2) { Image(systemName: i).font(.title3); Text(t).font(.caption) }.frame(maxWidth: .infinity, minHeight: 44)
        }
        .accessibilityIdentifier("selection-" + t.lowercased())
    }
}

// MARK: Bulle

struct LigneMessage: View {
    @Environment(Moteur.self) private var moteur
    let m: Message
    let c: Conversation
    let debutBloc: Bool
    let finBloc: Bool
    let reactions: [Reaction]
    let maReaction: MaReaction?
    let votes: [Vote]
    let favori: Bool
    let surligne: Bool
    let dernierDeMoi: Bool
    let actions: ActionsMessage
    /// nil hors sélection multiple ; sinon : ce message est-il choisi ?
    var selectionne: Bool? = nil
    @State private var traduction: String?

    static let rapides = ["👍", "❤️", "😂", "😮", "😢", "🙏"]

    var body: some View {
        if m.type == "evenement" || m.type == "appel" && m.texte.hasPrefix("[") {
            Text(m.texte).font(.caption).foregroundStyle(Palette.texte2).multilineTextAlignment(.center).frame(maxWidth: .infinity).padding(.vertical, 4)
        } else {
            HStack(alignment: .bottom, spacing: 6) {
                if let s = selectionne {
                    Image(systemName: s ? "checkmark.circle.fill" : "circle").font(.title3)
                        .foregroundStyle(s ? Palette.accent : Palette.texte2).frame(width: 28).padding(.bottom, 8)
                }
                if m.deMoi { Spacer(minLength: 48) }
                VStack(alignment: m.deMoi ? .trailing : .leading, spacing: 2) {
                    if c.estGroupe && !m.deMoi && debutBloc {
                        Text(m.auteur).font(.caption.weight(.semibold)).foregroundStyle(couleurAuteur(m.auteur)).padding(.leading, 12)
                    }
                    bulle
                        .contextMenu { menu }
                    let tout = fusion
                    if !tout.isEmpty {
                        Button { actions.voirReactions(m, reactions) } label: {
                            HStack(spacing: 3) {
                                ForEach(tout, id: \.0) { t in
                                    Text(t.1 > 1 ? "\(t.0) \(t.1)" : t.0).font(.footnote)
                                        .padding(.horizontal, 6).padding(.vertical, 2)
                                        .background(Capsule().fill(t.2 ? Palette.accent.opacity(0.18) : Palette.carte))
                                        .overlay(Capsule().stroke(Palette.bordure))
                                }
                            }
                        }
                        .buttonStyle(.plain).offset(y: -4)
                    }
                    if let e = m.envoiRaison ?? (m.envoi == "echec" ? "Non distribué" : nil), m.deMoi {
                        Label(e, systemImage: "exclamationmark.circle").font(.caption2).foregroundStyle(.red)
                    }
                }
                if !m.deMoi { Spacer(minLength: 48) }
            }
            .overlay {
                // En sélection multiple, tout appui sur la ligne coche / décoche
                if let s = selectionne {
                    Color.white.opacity(0.001).contentShape(Rectangle())
                        .onTapGesture { actions.selectionner(m) }
                        .accessibilityElement().accessibilityLabel((s ? "Sélectionné : " : "") + apercuMessage(m))
                        .accessibilityAddTraits(s ? [.isButton, .isSelected] : .isButton)
                        .accessibilityIdentifier("choisir-message")
                }
            }
        }
    }

    private var fusion: [(String, Int, Bool)] {
        var d: [String: (Int, Bool, String)] = [:]
        for r in reactions { let k = cleEmoji(r.emoji); let v = d[k] ?? (0, false, r.emoji); d[k] = (v.0 + 1, v.1 || r.deMoi, v.2) }
        if let mr = maReaction, !reactions.contains(where: { $0.deMoi && cleEmoji($0.emoji) == cleEmoji(mr.emoji) }) {
            let k = cleEmoji(mr.emoji); let v = d[k] ?? (0, false, mr.emoji); d[k] = (v.0 + 1, true, v.2)
        }
        return d.values.map { ($0.2, $0.0, $0.1) }.sorted { $0.1 > $1.1 }
    }

    private func couleurAuteur(_ a: String) -> Color {
        let couleurs: [UInt32] = [0x3B5BDB, 0x0CA678, 0xD6336C, 0xF08C00, 0x7048E8, 0x1098AD, 0xE8590C, 0x5C940D]
        return Color(hex: couleurs[abs(a.hashValue) % couleurs.count])
    }

    private var couleurBulle: Color { m.deMoi ? Palette.accent : Palette.carte }
    private var couleurTexte: Color { m.deMoi ? .white : Palette.texte }

    @ViewBuilder private var bulle: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let cite = m.cite {
                HStack(spacing: 6) {
                    Rectangle().fill(m.deMoi ? Color.white.opacity(0.7) : Palette.accent).frame(width: 3)
                    Text(cite).font(.footnote).lineLimit(3).foregroundStyle(couleurTexte.opacity(0.85))
                }
                .padding(6).background(RoundedRectangle(cornerRadius: 8).fill(m.deMoi ? Color.white.opacity(0.15) : Palette.fond))
            }
            ContenuMessage(m: m, c: c, couleurTexte: couleurTexte, votes: votes, actions: actions)
            if let t = traduction ?? moteur.traductions[m.cle] {
                Divider()
                Text(t).font(.callout).italic().foregroundStyle(couleurTexte.opacity(0.9))
            }
            if let tr = moteur.transcriptions[m.cle], m.type == "audio" {
                Text("« \(tr) »").font(.callout).italic().foregroundStyle(couleurTexte.opacity(0.9)).textSelection(.enabled)
            }
            HStack(spacing: 4) {
                if favori { Image(systemName: "star.fill").font(.caption2) }
                if m.modifie { Image(systemName: "pencil").font(.caption2) }
                Text(Dates.heure(m.date)).font(.caption2)
                if m.deMoi && c.source != .teams { coches }
            }
            .foregroundStyle(couleurTexte.opacity(0.7))
            .frame(maxWidth: .infinity, alignment: .trailing)
        }
        .padding(.horizontal, 12).padding(.vertical, 8)
        .background(
            UnevenRoundedRectangle(topLeadingRadius: !m.deMoi && !debutBloc ? 6 : 18, bottomLeadingRadius: !m.deMoi && !finBloc ? 6 : 18,
                                   bottomTrailingRadius: m.deMoi && !finBloc ? 6 : 18, topTrailingRadius: m.deMoi && !debutBloc ? 6 : 18)
                .fill(couleurBulle)
        )
        .overlay(surligne ? RoundedRectangle(cornerRadius: 18).stroke(Color.orange, lineWidth: 2) : nil)
        .modifier(AccessibiliteBulle(m: m))
    }

    @ViewBuilder private var coches: some View {
        let lu = (moteur.lusParContacts[c.cle] ?? 0) >= m.date
        if m.envoi == "echec" { Image(systemName: "exclamationmark.circle").font(.caption2) }
        else if lu { Image(systemName: "checkmark").font(.caption2.bold()).overlay(Image(systemName: "checkmark").font(.caption2.bold()).offset(x: 4)).foregroundStyle(Color(hex: 0x9BD1FF)).padding(.trailing, 4).accessibilityLabel("Lu") }
        else { Image(systemName: "checkmark").font(.caption2).accessibilityLabel("Envoyé") }
    }

    @ViewBuilder private var menu: some View {
        if c.source != .teams && !c.estStatuts {
            Section {
                ForEach(Self.rapides, id: \.self) { e in Button(e) { actions.reagir(m, e) } }
                if maReaction != nil || reactions.contains(where: \.deMoi) { Button("Retirer ma réaction", systemImage: "xmark") { actions.reagir(m, nil) } }
            }
            Button("Répondre", systemImage: "arrowshape.turn.up.left") { actions.repondre(m) }
        }
        if !m.texte.isEmpty { Button("Copier", systemImage: "doc.on.doc") { UIPasteboard.general.string = m.texte } }
        if moteur.modifiable(m, c) { Button("Modifier", systemImage: "pencil") { actions.modifier(m) } }
        Button("Transférer…", systemImage: "arrowshape.turn.up.right") { actions.transferer(m) }
        Button(favori ? "Retirer des favoris" : "Favori", systemImage: favori ? "star.slash" : "star") { actions.favori(m) }
        if moteur.cfg.ollamaConfigure && !m.texte.isEmpty && m.type == "texte" {
            Button("Traduire", systemImage: "character.book.closed") { Task { traduction = await moteur.traduire(m) ?? "Traduction impossible" } }
        }
        if m.type == "audio" && moteur.transcriptions[m.cle] == nil {
            Button("Transcrire", systemImage: "text.bubble") { transcrireAvecAutorisation() }
        }
        Button("Sélectionner plusieurs…", systemImage: "checkmark.circle") { actions.selectionner(m) }
        Button("Supprimer…", systemImage: "trash", role: .destructive) { actions.supprimer(m) }
    }

    private func transcrireAvecAutorisation() {
        Task {
            if !Transcripteur.autorise { guard await Transcripteur.demanderAutorisation() else { moteur.annonce = "Reconnaissance vocale refusée : autorisez-la dans Réglages > Messagerie."; return } }
            moteur.transcrire(m)
        }
    }
}

/// Contenu selon le type : texte mis en forme, photo, vidéo, vocal, fichier, position, sondage.
struct ContenuMessage: View {
    @Environment(Moteur.self) private var moteur
    @Environment(\.openURL) private var ouvrirURL
    let m: Message
    let c: Conversation
    let couleurTexte: Color
    let votes: [Vote]
    let actions: ActionsMessage
    @State private var image: UIImage?
    @State private var chargement = false
    @State private var echec: String?

    var body: some View {
        switch m.type {
        case "image", "autocollant":
            Button { ouvrirFichier() } label: {
                ZStack {
                    if let image { Image(uiImage: image).resizable().scaledToFit() }
                    else { RoundedRectangle(cornerRadius: 12).fill(Palette.fond).frame(width: 220, height: 160).overlay(chargement ? AnyView(ProgressView()) : AnyView(Image(systemName: "photo").font(.largeTitle).foregroundStyle(Palette.texte2))) }
                }
                .frame(maxWidth: m.type == "autocollant" ? 140 : 260, maxHeight: 320).clipShape(RoundedRectangle(cornerRadius: 12))
            }
            .buttonStyle(.plain)
            .task { await chargerImage() }
            legende
        case "video":
            Button { ouvrirFichier() } label: {
                ZStack {
                    if let image { Image(uiImage: image).resizable().scaledToFill() } else { Palette.bandeau }
                    Image(systemName: chargement ? "hourglass" : "play.circle.fill").font(.system(size: 44)).foregroundStyle(.white)
                }
                .frame(width: 240, height: 160).clipShape(RoundedRectangle(cornerRadius: 12))
            }
            .buttonStyle(.plain)
            .task { if let v = m.vignette, let u = await moteur.miniature(v, taille: 480), let d = try? Data(contentsOf: u) { image = UIImage(data: d) } }
            legende
        case "audio":
            LecteurVocal(m: m, couleur: couleurTexte)
        case "fichier":
            Button { ouvrirFichier() } label: {
                HStack {
                    Image(systemName: chargement ? "hourglass" : "doc.fill").font(.title2)
                    VStack(alignment: .leading) {
                        Text(m.nomFichier ?? m.texte).font(.subheadline.weight(.semibold)).lineLimit(2)
                        Text(m.mime).font(.caption2).opacity(0.7)
                    }
                }
                .foregroundStyle(couleurTexte)
            }
            .buttonStyle(.plain)
        case "position":
            Button {
                if let g = m.geo?.replacingOccurrences(of: "geo:", with: "").components(separatedBy: ";").first,
                   let u = URL(string: "https://maps.apple.com/?ll=\(g)&q=Position") { ouvrirURL(u) }
            } label: { Label(m.texte.nonVide ?? "Position", systemImage: "mappin.and.ellipse").foregroundStyle(couleurTexte) }
            .buttonStyle(.plain)
        case "sondage":
            if let s = m.sondage { VueSondage(m: m, c: c, s: s, votes: votes, couleur: couleurTexte, voter: actions.voter) }
            else { texte }
        case "appel":
            Label(m.texte, systemImage: "phone.arrow.down.left").foregroundStyle(couleurTexte)
        default:
            texte
        }
        if let echec { Text(echec).font(.caption2).foregroundStyle(.red) }
    }

    @ViewBuilder private var legende: some View {
        let t = m.texte.trimmingCharacters(in: .whitespaces)
        if !t.isEmpty && t != m.nomFichier && !t.hasPrefix("[") { Text(t).foregroundStyle(couleurTexte) }
    }

    @ViewBuilder private var texte: some View {
        if let h = m.html {
            Text(MiseEnForme.affichage(h)).foregroundStyle(couleurTexte).tint(m.deMoi ? .white : Palette.accent).textSelection(.enabled)
        } else {
            Text(liens(m.texte)).foregroundStyle(couleurTexte).tint(m.deMoi ? .white : Palette.accent).textSelection(.enabled)
        }
        if m.type == "texte", let u = ApercusLiens.premierLien(m.texte) {
            // Aperçu automatique seulement si vous avez déjà écrit dans la conversation (contact connu)
            ApercuLien(url: u, automatique: m.deMoi || c.messages.contains(where: \.deMoi) || moteur.archive.aEcritDans(c.cle),
                       couleurTexte: couleurTexte, fond: m.deMoi ? Color.white.opacity(0.15) : Palette.fond)
        }
    }

    /// Texte avec liens cliquables (y compris sans https://).
    private func liens(_ t: String) -> AttributedString {
        var a = AttributedString(t)
        guard let det = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue | NSTextCheckingResult.CheckingType.phoneNumber.rawValue) else { return a }
        for r in det.matches(in: t, range: NSRange(t.startIndex..., in: t)) {
            guard let rr = Range(r.range, in: t), let debut = AttributedString.Index(rr.lowerBound, within: a), let fin = AttributedString.Index(rr.upperBound, within: a) else { continue }
            if let u = r.url { a[debut..<fin].link = u; a[debut..<fin].underlineStyle = .single }
            else if let n = r.phoneNumber, let u = URL(string: "tel:" + n.filter { $0.isNumber || $0 == "+" }) { a[debut..<fin].link = u }
        }
        return a
    }

    private func chargerImage() async {
        guard image == nil else { return }
        chargement = true; defer { chargement = false }
        if let v = m.vignette, let u = await moteur.miniature(v, taille: 480), let d = try? Data(contentsOf: u), let i = UIImage(data: d) { image = i; return }
        do {
            let u = try await moteur.fichierMedia(m)
            if let d = try? Data(contentsOf: u), let i = UIImage(data: d) { image = i.reduite(max: 1200) }
        } catch { echec = "Photo indisponible" }
    }

    private func ouvrirFichier() {
        chargement = true
        Task {
            defer { chargement = false }
            do { actions.ouvrir(try await moteur.fichierMedia(m)) } catch { echec = "Téléchargement impossible : \(error.localizedDescription)" }
        }
    }
}

struct LecteurVocal: View {
    @Environment(Moteur.self) private var moteur
    let m: Message
    let couleur: Color
    @State private var lecteur = Lecteur.partage
    @State private var chargement = false
    @State private var erreur: String?

    var body: some View {
        let actif = lecteur.enCours == m.cle
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 10) {
                Button {
                    chargement = true
                    Task {
                        defer { chargement = false }
                        do { let f = try await moteur.fichierMedia(m); lecteur.basculer(m.cle, fichier: f); erreur = lecteur.erreur }
                        catch { erreur = "Vocal indisponible : \(error.localizedDescription)" }
                    }
                } label: {
                    Image(systemName: chargement ? "hourglass" : (actif && !lecteur.enPause ? "pause.circle.fill" : "play.circle.fill")).font(.system(size: 34))
                }
                .accessibilityLabel(actif && !lecteur.enPause ? "Pause" : "Écouter le vocal")
                .accessibilityIdentifier("lire-vocal")
                if actif {
                    Slider(value: Binding(get: { lecteur.position }, set: { lecteur.chercher($0) }), in: 0...max(lecteur.duree, 0.1)).frame(minWidth: 110)
                    Button { lecteur.changerVitesse() } label: { Text(lecteur.vitesse == 1 ? "1×" : lecteur.vitesse == 1.5 ? "1,5×" : "2×").font(.caption.weight(.bold)) }
                } else {
                    Capsule().fill(couleur.opacity(0.3)).frame(width: 110, height: 4)
                }
                Text(dureeTexte(actif ? lecteur.position : (m.duree ?? 0))).font(.caption.monospacedDigit())
            }
            .foregroundStyle(couleur)
            if let erreur { Text(erreur).font(.caption2).foregroundStyle(.red) }
        }
    }
}

struct VueSondage: View {
    let m: Message
    let c: Conversation
    let s: Sondage
    let votes: [Vote]
    let couleur: Color
    let voter: (Message, [String]) -> Void
    @State private var choix: Set<String> = []

    var body: some View {
        let total = max(1, votes.count)
        let mien = votes.first(where: \.deMoi)?.choix ?? []
        VStack(alignment: .leading, spacing: 8) {
            Label(s.question, systemImage: "chart.bar.fill").font(.subheadline.weight(.semibold))
            ForEach(s.reponses, id: \.id) { r in
                let n = votes.filter { $0.choix.contains(r.id) }.count
                Button {
                    if s.max <= 1 { choix = [r.id] } else if choix.contains(r.id) { choix.remove(r.id) } else if choix.count < s.max { choix.insert(r.id) }
                } label: {
                    VStack(alignment: .leading, spacing: 3) {
                        HStack {
                            Image(systemName: (choix.isEmpty ? mien.contains(r.id) : choix.contains(r.id)) ? "checkmark.circle.fill" : "circle")
                            Text(r.texte)
                            Spacer()
                            Text("\(n)").font(.caption)
                        }
                        GeometryReader { g in Capsule().fill(couleur.opacity(0.25)).overlay(alignment: .leading) { Capsule().fill(couleur.opacity(0.8)).frame(width: g.size.width * CGFloat(n) / CGFloat(total)) } }.frame(height: 4)
                    }
                }
                .buttonStyle(.plain)
            }
            if !choix.isEmpty && Set(mien) != choix {
                Button("Voter") { voter(m, Array(choix)) }.buttonStyle(.borderedProminent).controlSize(.small)
            }
            Text("\(votes.count) vote\(votes.count > 1 ? "s" : "")").font(.caption2).opacity(0.7)
        }
        .foregroundStyle(couleur)
        .frame(minWidth: 220)
    }
}

/// Résumé IA en tête de conversation, avec la réponse suggérée.
struct CarteSynthese: View {
    @Environment(Moteur.self) private var moteur
    let c: Conversation
    let s: Synthese
    let utiliser: (String) -> Void
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Label("Résumé", systemImage: "sparkles").font(.caption.weight(.semibold)).foregroundStyle(Palette.accent)
            Text(s.resume).font(.subheadline).foregroundStyle(Palette.texte)
            if s.actionRequise && !s.reponse.isEmpty {
                Button { utiliser(s.reponse) } label: {
                    Text("Réponse suggérée : « \(s.reponse) »").font(.footnote).multilineTextAlignment(.leading)
                }
            }
        }
        .padding(12).frame(maxWidth: .infinity, alignment: .leading).carte(rayon: 14)
    }
}

/// Teams : lecture seule, on répond dans l'appli Teams.
struct BarreTeams: View {
    let c: Conversation
    @Environment(\.openURL) private var ouvrirURL
    var body: some View {
        HStack {
            Text("Teams est en lecture seule").font(.footnote).foregroundStyle(Palette.texte2)
            Spacer()
            Button("Ouvrir Teams") { if let u = Source.teams.appliOfficielle { ouvrirURL(u) } }.buttonStyle(.borderedProminent)
        }
        .padding(12).background(.bar)
    }
}

// MARK: Saisie

struct Saisie: View {
    @Environment(Moteur.self) private var moteur
    let c: Conversation
    @Binding var texte: String
    @Binding var reponseA: Message?
    @Binding var enModification: Message?
    @Binding var envoiEnCours: Bool
    @Binding var mentions: [String: String]
    let membres: [Moteur.Membre]
    let ecrivent: [String]
    var programmer: () -> Void = {}
    let envoyer: () -> Void
    @State private var camera = false

    @State private var enregistreur = Enregistreur()
    @State private var photos: [PhotosPickerItem] = []
    @State private var choixPhotos = false
    @State private var choixFichier = false
    @State private var choixContact = false
    @State private var pieceJointe: PieceJointe?
    @State private var iaEnCours = false
    @State private var propositions: [String] = []
    @State private var versions: [String] = []
    @State private var barreForme = false
    @FocusState private var focus: Bool

    struct PieceJointe: Identifiable { let id = UUID(); let donnees: Data; let mime: String; let nom: String; let apercu: UIImage?; var dureeMs: Int64? = nil; var vocal = false; var largeur: Int? = nil; var hauteur: Int? = nil }

    var body: some View {
        VStack(spacing: 6) {
            if !ecrivent.isEmpty {
                Text(ecrivent.prefix(3).joined(separator: ", ") + (ecrivent.count > 1 ? " écrivent…" : " écrit…"))
                    .font(.caption).italic().foregroundStyle(Palette.texte2).frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 8)
            }
            let sugg = suggestionsMention
            if !sugg.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack {
                        ForEach(sugg) { m in
                            Button { choisirMention(m) } label: {
                                Text("@" + m.nom).font(.subheadline).padding(.horizontal, 10).frame(minHeight: 36).background(Capsule().fill(Palette.carte))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            if let r = reponseA ?? enModification {
                HStack {
                    Rectangle().fill(Palette.accent).frame(width: 3)
                    VStack(alignment: .leading) {
                        Text(enModification != nil ? "Modifier le message" : "Réponse à \(r.deMoi ? "vous" : r.auteur)").font(.caption.weight(.semibold)).foregroundStyle(Palette.accent)
                        Text(apercuMessage(r)).font(.caption).lineLimit(1).foregroundStyle(Palette.texte2)
                    }
                    Spacer()
                    Button { if enModification != nil { texte = "" }; reponseA = nil; enModification = nil } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(Palette.texte2) }
                        .frame(minWidth: 44, minHeight: 44).accessibilityLabel("Annuler")
                }
                .frame(height: 44)
            }
            if !propositions.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack {
                        ForEach(propositions, id: \.self) { p in
                            Button { texte = p; propositions = [] } label: { Text(p).font(.footnote).lineLimit(2).frame(maxWidth: 240).padding(8).background(RoundedRectangle(cornerRadius: 12).fill(Palette.carte)) }
                                .buttonStyle(.plain)
                        }
                        Button { propositions = [] } label: { Image(systemName: "xmark") }.frame(minWidth: 44, minHeight: 44)
                    }
                }
            }
            if let pj = pieceJointe {
                HStack(spacing: 10) {
                    if let i = pj.apercu { Image(uiImage: i).resizable().scaledToFill().frame(width: 56, height: 56).clipShape(RoundedRectangle(cornerRadius: 8)) }
                    else { Image(systemName: pj.vocal ? "waveform" : "doc.fill").font(.title).frame(width: 56, height: 56) }
                    VStack(alignment: .leading) {
                        Text(pj.vocal ? "Message vocal · \(dureeTexte(Double(pj.dureeMs ?? 0) / 1000))" : pj.nom).font(.subheadline.weight(.semibold)).lineLimit(1)
                        Text(ByteCountFormatter.string(fromByteCount: Int64(pj.donnees.count), countStyle: .file)).font(.caption).foregroundStyle(Palette.texte2)
                    }
                    Spacer()
                    Button { pieceJointe = nil } label: { Image(systemName: "xmark.circle.fill").font(.title2).foregroundStyle(Palette.texte2) }.frame(minWidth: 44, minHeight: 44)
                    Button { envoyerPieceJointe(pj) } label: { Image(systemName: envoiEnCours ? "hourglass" : "arrow.up.circle.fill").font(.system(size: 34)).foregroundStyle(Palette.accent) }
                        .disabled(envoiEnCours).accessibilityLabel("Envoyer la pièce jointe")
                }
                .padding(8).carte(rayon: 12)
            }
            if barreForme && MiseEnForme.possible(c.source) {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack {
                        ForEach(MiseEnForme.actions(c.source)) { a in
                            Button { texte = MiseEnForme.appliquer(texte, selection: nil, a) } label: { Image(systemName: a.icone).frame(minWidth: 40, minHeight: 40) }
                                .accessibilityLabel(a.rawValue)
                        }
                    }
                }
            }
            if enregistreur.actif {
                HStack {
                    Button { _ = enregistreur.arreter(garder: false) } label: { Image(systemName: "trash").foregroundStyle(.red) }.frame(minWidth: 44, minHeight: 44).accessibilityLabel("Annuler le vocal")
                    Circle().fill(.red).frame(width: 10, height: 10)
                    TimelineView(.periodic(from: .now, by: 0.5)) { _ in
                        Text(dureeTexte(enregistreur.debut.map { Date().timeIntervalSince($0) } ?? 0)).monospacedDigit()
                    }
                    Capsule().fill(Palette.accent.opacity(0.6)).frame(width: CGFloat(20 + 160 * enregistreur.niveau), height: 6).animation(.linear(duration: 0.1), value: enregistreur.niveau)
                    Spacer()
                    Button { finirVocal() } label: { Image(systemName: "stop.circle.fill").font(.system(size: 34)).foregroundStyle(Palette.accent) }.accessibilityLabel("Terminer le vocal")
                }
                .padding(.horizontal, 8)
            } else {
                HStack(alignment: .bottom, spacing: 6) {
                    Menu {
                        if moteur.mediaPossible(c) {
                            Button { choixPhotos = true } label: { Label("Photo ou vidéo", systemImage: "photo.on.rectangle") }
                            if UIImagePickerController.isSourceTypeAvailable(.camera) {
                                Button { camera = true } label: { Label("Prendre une photo", systemImage: "camera") }
                            }
                            Button { choixFichier = true } label: { Label("Fichier", systemImage: "doc") }
                            Button { choixContact = true } label: { Label("Contact", systemImage: "person.crop.circle") }
                            if UIPasteboard.general.hasImages { Button { collerImage() } label: { Label("Coller l'image copiée", systemImage: "doc.on.clipboard") } }
                        }
                        if MiseEnForme.possible(c.source) { Button { barreForme.toggle() } label: { Label("Mise en forme", systemImage: "textformat") } }
                        Menu { ForEach(moteur.cfg.reponsesRapides, id: \.self) { r in Button(r) { texte = r } } } label: { Label("Réponses rapides", systemImage: "bolt") }
                        if enModification == nil {
                            Button { programmer() } label: { Label("Programmer l'envoi…", systemImage: "clock") }
                        }
                        if moteur.cfg.ollamaConfigure {
                            Button { proposer() } label: { Label("Réponses proposées par l'IA", systemImage: "sparkles") }
                        }
                    } label: { Image(systemName: "plus.circle.fill").font(.system(size: 30)).foregroundStyle(Palette.accent).frame(minWidth: 44, minHeight: 44) }
                    .accessibilityLabel("Ajouter").accessibilityIdentifier("plus-saisie")

                    HStack(alignment: .bottom) {
                        TextField(enModification != nil ? "Nouveau texte" : "Message", text: $texte, axis: .vertical)
                            .lineLimit(1...8).focused($focus).padding(.vertical, 10).accessibilityIdentifier("champ-message")
                        if !texte.isEmpty && moteur.cfg.ollamaConfigure {
                            Menu {
                                ForEach(Ollama.Facon.allCases) { f in Button(f.rawValue) { ameliorer(f) } }
                                if !versions.isEmpty { Button("Annuler", systemImage: "arrow.uturn.backward") { texte = versions.removeLast() } }
                            } label: { Image(systemName: iaEnCours ? "hourglass" : "wand.and.stars").frame(minWidth: 36, minHeight: 40) }
                            .accessibilityLabel("Améliorer avec l'IA")
                        }
                    }
                    .padding(.horizontal, 12)
                    .background(RoundedRectangle(cornerRadius: 22).fill(Palette.carte))
                    .overlay(RoundedRectangle(cornerRadius: 22).stroke(Palette.bordure))

                    if texte.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && moteur.mediaPossible(c) && enModification == nil {
                        Button { Task { if let e = await enregistreur.demarrer() { moteur.annonce = e } } } label: {
                            Image(systemName: "mic.fill").font(.system(size: 22)).foregroundStyle(Palette.accent).frame(minWidth: 44, minHeight: 44)
                        }
                        .accessibilityLabel("Enregistrer un vocal").accessibilityIdentifier("micro")
                    } else {
                        Button(action: envoyer) {
                            Image(systemName: envoiEnCours ? "hourglass" : (enModification != nil ? "checkmark.circle.fill" : "arrow.up.circle.fill")).font(.system(size: 34)).foregroundStyle(Palette.accent).frame(minWidth: 44, minHeight: 44)
                        }
                        .disabled(envoiEnCours || texte.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        .accessibilityLabel("Envoyer").accessibilityIdentifier("envoyer")
                    }
                }
            }
        }
        .padding(.horizontal, 8).padding(.vertical, 6)
        .background(.bar)
        .fullScreenCover(isPresented: $camera) {
            Camera { i in
                camera = false
                guard let i else { return }
                let r = i.reduite()
                pieceJointe = PieceJointe(donnees: r.jpegData(compressionQuality: 0.85) ?? Data(), mime: "image/jpeg", nom: "photo.jpg", apercu: r,
                                          largeur: Int(r.size.width * r.scale), hauteur: Int(r.size.height * r.scale))
            }
            .ignoresSafeArea()
        }
        .photosPicker(isPresented: $choixPhotos, selection: $photos, maxSelectionCount: 1, matching: .any(of: [.images, .videos]))
        .onChange(of: photos) { _, l in if let p = l.first { charger(p) }; photos = [] }
        .sheet(isPresented: $choixContact) {
            ChoixContact(choisi: { ct in
                choixContact = false
                guard let d = try? CNContactVCardSerialization.data(with: [ct]) else { moteur.annonce = "Contact illisible"; return }
                let nom = CNContactFormatter.string(from: ct, style: .fullName) ?? "Contact"
                pieceJointe = PieceJointe(donnees: d, mime: "text/vcard", nom: nom.replacingOccurrences(of: "/", with: "-") + ".vcf", apercu: nil)
            }, annule: { choixContact = false })
            .ignoresSafeArea()
        }
        .task(id: (moteur.fichiersPartages[c.cle]?.count ?? 0) * 2 + (pieceJointe == nil ? 1 : 0)) { prendrePartage() }
        .fileImporter(isPresented: $choixFichier, allowedContentTypes: [.item]) { r in
            guard case .success(let u) = r else { return }
            let acces = u.startAccessingSecurityScopedResource(); defer { if acces { u.stopAccessingSecurityScopedResource() } }
            guard let d = try? Data(contentsOf: u) else { moteur.annonce = "Fichier illisible"; return }
            if d.count > 50_000_000 { moteur.annonce = "Fichier trop gros (50 Mo maximum)"; return }
            let mime = UTType(filenameExtension: u.pathExtension)?.preferredMIMEType ?? "application/octet-stream"
            pieceJointe = PieceJointe(donnees: d, mime: mime, nom: u.lastPathComponent, apercu: mime.hasPrefix("image/") ? UIImage(data: d) : nil)
        }
    }

    /// Mot en cours commençant par @ dans un groupe : membres proposés.
    private var suggestionsMention: [Moteur.Membre] {
        guard c.estGroupe, !membres.isEmpty, let dernier = texte.split(whereSeparator: { $0 == " " || $0 == "\n" }).last,
              dernier.hasPrefix("@"), !texte.hasSuffix(" ") else { return [] }
        let q = String(dernier.dropFirst()).sansAccents
        return Array(membres.filter { q.isEmpty || $0.nom.sansAccents.contains(q) }.prefix(6))
    }

    private func choisirMention(_ m: Moteur.Membre) {
        guard let r = texte.range(of: "@", options: .backwards) else { return }
        texte.replaceSubrange(r.lowerBound..., with: "@\(m.nom) ")
        mentions[m.nom] = m.id
    }

    private func charger(_ p: PhotosPickerItem) {
        Task {
            guard let d = try? await p.loadTransferable(type: Data.self) else { moteur.annonce = "Impossible de lire ce média"; return }
            let video = p.supportedContentTypes.contains { $0.conforms(to: .movie) }
            if video {
                let ext = p.supportedContentTypes.first?.preferredFilenameExtension ?? "mov"
                if d.count > 50_000_000 { moteur.annonce = "Vidéo trop lourde (50 Mo maximum)"; return }
                pieceJointe = PieceJointe(donnees: d, mime: p.supportedContentTypes.first?.preferredMIMEType ?? "video/quicktime", nom: "video.\(ext)", apercu: nil)
            } else if let i = UIImage(data: d) {
                let r = i.reduite()
                let jpg = r.jpegData(compressionQuality: 0.85) ?? d
                pieceJointe = PieceJointe(donnees: jpg, mime: "image/jpeg", nom: "photo.jpg", apercu: r, largeur: Int(r.size.width * r.scale), hauteur: Int(r.size.height * r.scale))
            }
        }
    }

    /// Fichier reçu par le menu Partager : affiché en aperçu, envoyé seulement sur appui.
    private func prendrePartage() {
        guard pieceJointe == nil, let u = moteur.prendreFichierPartage(c.cle) else { return }
        defer { try? FileManager.default.removeItem(at: u) }
        guard let d = try? Data(contentsOf: u), d.count <= 50_000_000 else { moteur.annonce = "Fichier partagé illisible ou trop gros (50 Mo maximum)"; return }
        let mime = UTType(filenameExtension: u.pathExtension)?.preferredMIMEType ?? "application/octet-stream"
        let nom = String(u.lastPathComponent.drop(while: { $0 != "-" }).dropFirst())
        let img = mime.hasPrefix("image/") ? UIImage(data: d) : nil
        pieceJointe = PieceJointe(donnees: d, mime: mime, nom: nom.isEmpty ? u.lastPathComponent : nom, apercu: img,
                                  largeur: img.map { Int($0.size.width * $0.scale) }, hauteur: img.map { Int($0.size.height * $0.scale) })
    }

    private func collerImage() {
        guard let i = UIPasteboard.general.image else { return }
        let r = i.reduite()
        pieceJointe = PieceJointe(donnees: r.jpegData(compressionQuality: 0.85) ?? Data(), mime: "image/jpeg", nom: "image.jpg", apercu: r,
                                  largeur: Int(r.size.width * r.scale), hauteur: Int(r.size.height * r.scale))
    }

    private func finirVocal() {
        guard let r = enregistreur.arreter(garder: true), let data = try? Data(contentsOf: r.0) else { return }
        pieceJointe = PieceJointe(donnees: data, mime: "audio/mp4", nom: "Message vocal.m4a", apercu: nil, dureeMs: r.1, vocal: true)
    }

    private func envoyerPieceJointe(_ pj: PieceJointe) {
        envoiEnCours = true
        Task {
            let e = await moteur.envoyerFichier(pj.donnees, mime: pj.mime, nom: pj.nom, c, dureeMs: pj.dureeMs, largeur: pj.largeur, hauteur: pj.hauteur, vocal: pj.vocal)
            envoiEnCours = false
            if let e { moteur.annonce = "Non envoyé : \(e)" } else { pieceJointe = nil }
        }
    }

    private func ameliorer(_ f: Ollama.Facon) {
        let avant = texte
        iaEnCours = true
        Task {
            defer { iaEnCours = false }
            if let t = await moteur.ameliorer(avant, f, c) { versions.append(avant); texte = t } else { moteur.annonce = "L'IA n'a pas répondu" }
        }
    }

    private func proposer() {
        iaEnCours = true
        Task {
            defer { iaEnCours = false }
            if let l = await moteur.brouillonsIA(c), !l.isEmpty { propositions = l } else { moteur.annonce = "L'IA n'a pas répondu" }
        }
    }
}

/// Appareil photo (la photo est montrée en aperçu, envoyée seulement sur « Envoyer »).
struct Camera: UIViewControllerRepresentable {
    let fini: (UIImage?) -> Void
    func makeUIViewController(context: Context) -> UIImagePickerController {
        let p = UIImagePickerController()
        p.sourceType = .camera
        p.delegate = context.coordinator
        return p
    }
    func updateUIViewController(_ vc: UIImagePickerController, context: Context) {}
    func makeCoordinator() -> Coord { Coord(fini: fini) }
    final class Coord: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let fini: (UIImage?) -> Void
        init(fini: @escaping (UIImage?) -> Void) { self.fini = fini }
        func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            fini(info[.originalImage] as? UIImage)
        }
        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) { fini(nil) }
    }
}

/// Aperçu d'un fichier (photo, vidéo, PDF…) avec partage, par QuickLook.
struct ApercuFichier: UIViewControllerRepresentable {
    let url: URL
    func makeUIViewController(context: Context) -> UINavigationController {
        let q = QLPreviewController()
        q.dataSource = context.coordinator
        q.navigationItem.leftBarButtonItem = UIBarButtonItem(systemItem: .close, primaryAction: UIAction { _ in q.dismiss(animated: true) })
        return UINavigationController(rootViewController: q)
    }
    func updateUIViewController(_ vc: UINavigationController, context: Context) {}
    func makeCoordinator() -> Coord { Coord(url: url) }
    final class Coord: NSObject, QLPreviewControllerDataSource {
        let url: URL
        init(url: URL) { self.url = url }
        func numberOfPreviewItems(in controller: QLPreviewController) -> Int { 1 }
        func previewController(_ controller: QLPreviewController, previewItemAt index: Int) -> QLPreviewItem { url as NSURL }
    }
}

/// Choix d'une conversation (transfert).
struct ChoixConversation: View {
    @Environment(Moteur.self) private var moteur
    @Environment(\.dismiss) private var fermer
    let titre: String
    /// false : choix simple, sans envoi (menu Partager : le brouillon est seulement préparé).
    var confirmer = true
    let choisir: (Conversation) -> Void
    @State private var q = ""
    @State private var choisie: Conversation?
    var body: some View {
        NavigationStack {
            List(moteur.conversations.filter { $0.source != .teams && !$0.estStatuts && (q.isEmpty || moteur.nom($0).sansAccents.contains(q.sansAccents)) }) { c in
                Button { if confirmer { choisie = c } else { choisir(c); fermer() } } label: {
                    HStack { Avatar(c: c, taille: 36); Text(moteur.nom(c)).foregroundStyle(Palette.texte); Spacer(); Text(moteur.libelleSource(c)).font(.caption).foregroundStyle(c.source.couleur) }
                }
            }
            .searchable(text: $q, prompt: "Rechercher")
            .navigationTitle(titre).navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Annuler") { fermer() } } }
            .confirmationDialog("Transférer ?", isPresented: Binding(get: { choisie != nil }, set: { if !$0 { choisie = nil } }), titleVisibility: .visible, presenting: choisie) { c in
                Button("Envoyer à \(moteur.nom(c))") { choisir(c) }
            } message: { c in Text("Le message sera envoyé à \(moteur.nom(c)) (\(moteur.libelleSource(c))).") }
        }
    }
}

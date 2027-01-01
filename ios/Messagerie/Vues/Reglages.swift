import SwiftUI
import UniformTypeIdentifiers

/// Réglages, rangés en rubriques comme sur Android.
struct ReglagesView: View {
    @Environment(Moteur.self) private var moteur
    @Binding var chemin: NavigationPath
    @State private var maj = 0
    @State private var importer = false
    @State private var exporter: URL?
    @State private var scanner = false
    @State private var resultat: String?
    @State private var effacer = false
    @State private var deconnecter = false

    private var cfg: Config { moteur.cfg }

    /// Lien vers un réglage : écrit aussitôt et rafraîchit l'écran.
    private func lien<T>(_ get: @escaping () -> T, _ set: @escaping (T) -> Void) -> Binding<T> {
        Binding(get: { _ = maj; return get() }, set: { set($0); maj += 1 })
    }

    var body: some View {
        Form {
            Section {
                Toggle(isOn: Binding(get: { moteur.vacances }, set: { moteur.definirVacances($0) })) {
                    Label { VStack(alignment: .leading) { Text("Mode vacances"); Text("Aucune notification des messageries Pro").font(.caption).foregroundStyle(Palette.texte2) } } icon: { Image(systemName: "sun.max.fill").foregroundStyle(.orange) }
                }
            }
            Section("Connexion") {
                NavigationLink { ReglagesServeur() } label: {
                    Label { VStack(alignment: .leading) { Text("Serveur et relais"); Text(cfg.configure ? "Configuré" : "À configurer").font(.caption).foregroundStyle(cfg.configure ? Palette.texte2 : .orange) } } icon: { Image(systemName: "server.rack") }
                }
                Button { importer = true } label: { Label("Importer un fichier de configuration", systemImage: "square.and.arrow.down") }
                    .accessibilityIdentifier("importer-config")
                Button { scanner = true } label: { Label("Scanner le QR code d'un autre appareil", systemImage: "qrcode.viewfinder") }
                if cfg.relaisConfigure {
                    NavigationLink { ConnecterAppareilView() } label: { Label("Connecter un autre appareil (QR code)", systemImage: "qrcode") }
                }
                Button { exporterConfig() } label: { Label("Exporter ma configuration", systemImage: "square.and.arrow.up") }
                if !cfg.imports.isEmpty {
                    NavigationLink { HistoriqueImports() } label: { Label("Fichiers importés", systemImage: "clock.arrow.circlepath") }
                }
            }
            Section("Messageries") {
                NavigationLink { EtatMessageriesView() } label: { Label("État des messageries", systemImage: "antenna.radiowaves.left.and.right") }
                NavigationLink { ReglagesMessageries() } label: { Label("Messageries affichées, Pro et Perso", systemImage: "square.grid.2x2") }
                if cfg.relaisConfigure {
                    NavigationLink { ProfilView() } label: { Label("Mon profil", systemImage: "person.crop.circle") }
                    NavigationLink { ReconnexionWhatsAppView() } label: { Label("Reconnecter WhatsApp", systemImage: "link") }
                }
            }
            Section("Préférences") {
                NavigationLink { ReglagesNotifications() } label: { Label("Notifications", systemImage: "bell.badge") }
                NavigationLink { ReglagesConfidentialite() } label: { Label("Confidentialité", systemImage: "hand.raised") }
                NavigationLink { ReglagesIA() } label: { Label("Intelligence artificielle", systemImage: "sparkles") }
                NavigationLink { ReglagesApparence() } label: { Label("Apparence", systemImage: "paintbrush") }
                NavigationLink { ReglagesReponsesRapides() } label: { Label("Réponses rapides", systemImage: "bolt") }
                NavigationLink { ReglagesSynchro() } label: { Label("Synchronisation", systemImage: "arrow.triangle.2.circlepath") }
            }
            Section("Données") {
                NavigationLink { StatistiquesView() } label: { Label("Statistiques et stockage", systemImage: "chart.bar") }
                Button(role: .destructive) { effacer = true } label: { Label("Effacer l'historique local", systemImage: "trash") }
                if cfg.configure { Button(role: .destructive) { deconnecter = true } label: { Label("Déconnecter cet iPhone", systemImage: "rectangle.portrait.and.arrow.right") } }
            }
            Section {
                LabeledContent("Version", value: (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "") + " (" + (Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "") + ")")
            }
        }
        .navigationTitle("Réglages")
        .fileImporter(isPresented: $importer, allowedContentTypes: [.json, .plainText, .data]) { r in
            guard case .success(let u) = r else { return }
            let acces = u.startAccessingSecurityScopedResource(); defer { if acces { u.stopAccessingSecurityScopedResource() } }
            guard let t = try? String(contentsOf: u, encoding: .utf8) else { resultat = "Fichier illisible"; return }
            appliquerImport(t, nom: u.lastPathComponent)
        }
        .sheet(isPresented: $scanner) {
            ScannerQRView { texte in scanner = false; Task { await recevoirAppairage(texte) } }
        }
        .sheet(item: $exporter) { u in Partage(elements: [u]) }
        .alert("Configuration", isPresented: Binding(get: { resultat != nil }, set: { if !$0 { resultat = nil } })) { Button("OK") {} } message: { Text(resultat ?? "") }
        .confirmationDialog("Effacer l'historique local ?", isPresented: $effacer, titleVisibility: .visible) {
            Button("Effacer", role: .destructive) { moteur.toutEffacer(); moteur.actualiserMaintenant() }
        } message: { Text("Les messages gardés sur cet iPhone sont effacés puis rechargés depuis le serveur. Rien n'est supprimé sur les messageries.") }
        .confirmationDialog("Déconnecter cet iPhone ?", isPresented: $deconnecter, titleVisibility: .visible) {
            Button("Déconnecter", role: .destructive) { cfg.effacerConnexion(); moteur.toutEffacer(); maj += 1 }
        } message: { Text("Les adresses et jetons sont effacés de cet iPhone ainsi que l'historique local.") }
    }

    private func appliquerImport(_ t: String, nom: String) {
        do {
            let faits = try cfg.importerJson(t)
            if faits.isEmpty { resultat = "Rien de reconnu dans ce fichier."; return }
            cfg.memoriserImport(nom: nom, faits: faits, contenu: t)
            resultat = "Importé : " + faits.joined(separator: ", ")
            maj += 1
            moteur.redemarrer()
        } catch { resultat = error.localizedDescription }
    }

    private func recevoirAppairage(_ texte: String) async {
        guard let l = Appairage.lire(texte) else { resultat = "Ce QR code n'est pas un code de connexion Messagerie."; return }
        do {
            let r = try await Appairage.recuperer(l)
            appliquerImport(r.config, nom: "QR code · " + r.appareil)
        } catch { resultat = "Connexion impossible : \(error.localizedDescription)" }
    }

    private func exporterConfig() {
        let f = FileManager.default.temporaryDirectory.appendingPathComponent("messagerie-config.json")
        try? cfg.exporterJson().write(to: f, atomically: true, encoding: .utf8)
        try? FileManager.default.setAttributes([.protectionKey: FileProtectionType.complete], ofItemAtPath: f.path)
        exporter = f
    }
}

// MARK: Serveur

struct ReglagesServeur: View {
    @Environment(Moteur.self) private var moteur
    @State private var matrix = ""
    @State private var utilisateur = ""
    @State private var jeton = ""
    @State private var moi = ""
    @State private var relais = ""
    @State private var jetonRelais = ""
    @State private var teams = ""
    @State private var afficherTeams = true
    @State private var tests: [String] = []
    @State private var enTest = false

    var body: some View {
        Form {
            Section { Text("Les adresses et jetons restent sur cet iPhone (jetons dans le trousseau). Plusieurs adresses possibles, séparées par des virgules : la première qui répond est utilisée.").font(.footnote).foregroundStyle(Palette.texte2) }
            Section("Serveur Matrix (WhatsApp, SMS, Telegram, LinkedIn, Signal)") {
                TextField("Adresses (http://…:8008)", text: $matrix, axis: .vertical).keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                TextField("Utilisateur (@vous:serveur)", text: $utilisateur).textInputAutocapitalization(.never).autocorrectionDisabled()
                SecureField("Jeton d'accès", text: $jeton)
                TextField("Votre fantôme SMS (facultatif)", text: $moi).textInputAutocapitalization(.never).autocorrectionDisabled()
            }
            Section("Relais Element") {
                TextField("Adresses (http://…:8787)", text: $relais, axis: .vertical).keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                SecureField("Jeton du relais", text: $jetonRelais)
            }
            Section("Teams (lecture seule)") {
                Toggle("Afficher Teams", isOn: $afficherTeams)
                TextField("Adresses (vide = relais, port 8789)", text: $teams).keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
            }
            Section {
                Button("Enregistrer et tester") { Task { await enregistrer() } }.disabled(enTest)
                if enTest { ProgressView() }
                ForEach(tests, id: \.self) { Text($0).font(.footnote) }
            }
        }
        .navigationTitle("Serveur et relais")
        .onAppear {
            let c = moteur.cfg
            matrix = c.matrixUrls; utilisateur = c.matrixUtilisateur; jeton = c.matrixJeton; moi = c.moiFantome
            relais = c.relaisUrls; jetonRelais = c.relaisJeton; teams = c.teamsUrls; afficherTeams = c.afficherTeams
        }
    }

    private func enregistrer() async {
        let c = moteur.cfg
        c.matrixUrls = matrix.trimmingCharacters(in: .whitespacesAndNewlines); c.matrixUtilisateur = utilisateur.trimmingCharacters(in: .whitespaces)
        c.matrixJeton = jeton; c.moiFantome = moi.trimmingCharacters(in: .whitespaces)
        c.relaisUrls = relais.trimmingCharacters(in: .whitespacesAndNewlines); c.relaisJeton = jetonRelais
        c.teamsUrls = teams.trimmingCharacters(in: .whitespacesAndNewlines); c.afficherTeams = afficherTeams
        c.derniereMatrix = ""; c.dernierRelais = ""
        enTest = true; tests = []
        if c.matrixConfigure {
            do { try await Matrix(c).connecter(); tests.append("✅ Serveur Matrix joignable") } catch { tests.append("⚠️ Matrix : " + error.localizedDescription) }
        }
        if c.relaisConfigure {
            do { try await Relais(c).connecter(); tests.append("✅ Relais Element joignable") } catch { tests.append("⚠️ Relais : " + error.localizedDescription) }
        }
        if c.teamsConfigure { tests.append(await Teams(c).tester()) }
        enTest = false
        moteur.redemarrer()
    }
}

struct HistoriqueImports: View {
    @Environment(Moteur.self) private var moteur
    @State private var maj = 0
    var body: some View {
        List {
            ForEach(moteur.cfg.imports) { i in
                VStack(alignment: .leading) {
                    Text(i.nom).font(.subheadline.weight(.semibold))
                    Text(Dates.courte(i.date) + " · " + i.faits).font(.caption).foregroundStyle(Palette.texte2)
                }
                .swipeActions {
                    Button("Réimporter") { _ = try? moteur.cfg.importerJson(i.contenu); moteur.redemarrer() }.tint(Palette.accent)
                    Button("Oublier", role: .destructive) { moteur.cfg.oublierImport(i); maj += 1 }
                }
            }
        }
        .id(maj)
        .navigationTitle("Fichiers importés")
    }
}

// MARK: Messageries

struct ReglagesMessageries: View {
    @Environment(Moteur.self) private var moteur
    @State private var maj = 0
    var body: some View {
        Form {
            Section(footer: Text("Pro : rangées dans « Pro » et sans notification en mode vacances.")) {
                ForEach(Source.allCases) { s in
                    VStack(alignment: .leading) {
                        HStack {
                            LogoSource(source: s, taille: 26)
                            Toggle(s.libelle, isOn: Binding(get: { _ = maj; return moteur.cfg.active(s) }, set: { moteur.cfg.definirActive(s, $0); maj += 1; moteur.recharger() }))
                        }
                        Picker("Espace", selection: Binding(get: { _ = maj; return moteur.cfg.pro(s) }, set: { moteur.cfg.definirPro(s, $0); maj += 1; moteur.recharger() })) {
                            Text("Perso").tag(false); Text("Pro").tag(true)
                        }
                        .pickerStyle(.segmented)
                    }
                }
            }
            Section(footer: Text("Un lien t.me vers une personne, un robot ou un canal public s'ouvre dans Messagerie, par la passerelle de votre serveur.")) {
                Toggle("Ouvrir les liens Telegram ici", isOn: Binding(get: { _ = maj; return moteur.cfg.liensTelegramIci }, set: { moteur.cfg.liensTelegramIci = $0; maj += 1 }))
            }
        }
        .navigationTitle("Messageries")
    }
}

struct EtatMessageriesView: View {
    @Environment(Moteur.self) private var moteur
    @State private var verif = false
    var body: some View {
        List {
            ForEach(Source.allCases.filter { moteur.cfg.active($0) }) { s in
                HStack(alignment: .top) {
                    LogoSource(source: s, taille: 30)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(s.libelle).font(.headline)
                        switch moteur.sources[s] ?? .inactif {
                        case .ok:
                            let n = moteur.statistiques[s]?.0 ?? moteur.conversations.filter { $0.source == s }.count
                            Text("Connecté · \(n) conversation\(n > 1 ? "s" : "")").font(.caption).foregroundStyle(.green)
                        case .erreur(let e): Text(e).font(.caption).foregroundStyle(.red)
                        case .nonConfigure: Text("Non configuré").font(.caption).foregroundStyle(Palette.texte2)
                        case .inactif: Text("En attente").font(.caption).foregroundStyle(Palette.texte2)
                        }
                        if let e = moteur.etatsServeur[s] {
                            Text("Serveur : " + (e.ok == true ? "passerelle OK" : e.ok == false ? "passerelle déconnectée" : "vérification…") + (e.detail.isEmpty ? "" : " · " + e.detail))
                                .font(.caption2).foregroundStyle(e.ok == false ? .red : Palette.texte2)
                        }
                    }
                }
            }
            Section {
                Button { verif = true; Task { await moteur.actualiser(relancerSiOccupe: true); verif = false } } label: {
                    HStack { Text("Vérifier maintenant"); if verif { Spacer(); ProgressView() } }
                }
                if moteur.etatsServeur[.whatsapp]?.ok == false && moteur.cfg.relaisConfigure {
                    NavigationLink("Reconnecter WhatsApp") { ReconnexionWhatsAppView() }
                }
            }
        }
        .navigationTitle("État des messageries")
    }
}

struct ProfilView: View {
    @Environment(Moteur.self) private var moteur
    @State private var profils: [Relais.Profil] = []
    @State private var noms: [String: String] = [:]
    @State private var message: String?
    @State private var chargement = true
    var body: some View {
        Form {
            if chargement { ProgressView() }
            ForEach(profils) { p in
                Section(p.reseau.capitalized) {
                    if p.modifiable {
                        TextField("Nom affiché", text: Binding(get: { noms[p.id] ?? p.nom }, set: { noms[p.id] = String($0.prefix(p.max)) }))
                        Button("Enregistrer") {
                            Task {
                                do { try await Relais(moteur.cfg).changerNomProfil(reseau: p.reseau, nom: noms[p.id] ?? p.nom); message = "Nom enregistré" }
                                catch { message = error.localizedDescription }
                            }
                        }
                        .disabled((noms[p.id] ?? p.nom) == p.nom)
                    } else {
                        LabeledContent("Nom", value: p.nom.nonVide ?? "—")
                        if !p.raison.isEmpty { Text(p.raison).font(.caption).foregroundStyle(Palette.texte2) }
                    }
                    if !p.identifiant.isEmpty { LabeledContent("Identifiant", value: p.identifiant) }
                    LabeledContent("État", value: p.connecte ? "Connecté" : "Déconnecté")
                }
            }
            Section("Statut affiché aux autres") {
                Picker("Présence", selection: Binding(get: { moteur.cfg.presence }, set: { v in Task { if let e = await moteur.definirPresence(v) { message = e } } })) {
                    Text("Hors ligne").tag("offline"); Text("En ligne").tag("online"); Text("Absent").tag("unavailable")
                }
            }
        }
        .navigationTitle("Mon profil")
        .task {
            profils = (try? await Relais(moteur.cfg).profils()) ?? []
            chargement = false
        }
        .alert("Profil", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) { Button("OK") {} } message: { Text(message ?? "") }
    }
}

struct ReconnexionWhatsAppView: View {
    @Environment(Moteur.self) private var moteur
    @State private var telephone = ""
    @State private var code: String?
    @State private var id: String?
    @State private var etat = ""
    @State private var enCours = false
    var body: some View {
        Form {
            Section(footer: Text("Sur le téléphone WhatsApp : Réglages > Appareils connectés > Connecter un appareil > Connecter avec le numéro de téléphone, puis saisissez le code.")) {
                TextField("Votre numéro (+33…)", text: $telephone).keyboardType(.phonePad)
                Button("Obtenir un code") { Task { await demarrer() } }.disabled(enCours || telephone.filter(\.isNumber).count < 9)
            }
            if let code {
                Section("Code d'association") {
                    Text(code).font(.system(.largeTitle, design: .monospaced).weight(.bold)).textSelection(.enabled).frame(maxWidth: .infinity)
                    Text(etat).font(.footnote)
                    Button("Annuler", role: .destructive) { Task { if let id { await Relais(moteur.cfg).annulerConnexionWhatsApp(id: id) }; self.code = nil; self.id = nil } }
                }
            }
        }
        .navigationTitle("Reconnecter WhatsApp")
        .onAppear { telephone = moteur.cfg.telephoneWhatsApp }
    }

    private func demarrer() async {
        var t = telephone.filter { $0.isNumber || $0 == "+" }
        if t.hasPrefix("0") && t.count == 10 { t = "+33" + t.dropFirst() }
        moteur.cfg.telephoneWhatsApp = t
        enCours = true; defer { enCours = false }
        do {
            let (i, c) = try await Relais(moteur.cfg).demarrerConnexionWhatsApp(telephone: t)
            id = i; code = c; etat = "En attente de la saisie du code…"
            while id == i {
                let (e, d) = try await Relais(moteur.cfg).etatConnexionWhatsApp(id: i)
                if e == "connecte" { etat = "✅ WhatsApp est reconnecté"; id = nil; moteur.actualiserMaintenant(); break }
                if e == "erreur" { etat = "⚠️ " + (d.nonVide ?? "échec"); id = nil; break }
            }
        } catch { etat = "⚠️ " + error.localizedDescription }
    }
}

// MARK: Préférences

struct ReglagesNotifications: View {
    @Environment(Moteur.self) private var moteur
    @State private var maj = 0
    private func lien<T>(_ get: @escaping () -> T, _ set: @escaping (T) -> Void) -> Binding<T> { Binding(get: { _ = maj; return get() }, set: { set($0); maj += 1 }) }
    var body: some View {
        let c = moteur.cfg
        Form {
            Section {
                Toggle("Notifications", isOn: lien({ c.notifications }, { v in c.notifications = v; if v { Task { _ = await Notifications.demanderAutorisation() } } }))
                Picker("Contenu affiché", selection: lien({ c.notifApercu }, { c.notifApercu = $0 })) { Text("Texte du message").tag(0); Text("« Nouveau message »").tag(1) }
                Button("Notification d'essai") { Notifications.envoyer(id: "essai", titre: "Messagerie", texte: "Ceci est une notification d'essai.", cle: nil, silencieux: false) }
            }
            Section(header: Text("Par messagerie")) {
                ForEach(Source.allCases.filter { c.active($0) }) { s in
                    Picker(s.libelle, selection: lien({ c.notif(s) }, { c.definirNotif(s, $0) })) {
                        Text("Tous les messages").tag("tous"); Text("Réponse attendue").tag("attendue"); Text("Aucune").tag("aucun")
                    }
                }
            }
            Section(header: Text("Heures de silence"), footer: Text("Les notifications arrivent sans son pendant ces heures.")) {
                Toggle("Activer", isOn: lien({ c.silenceDebut >= 0 }, { c.silenceDebut = $0 ? 22 : -1 }))
                if c.silenceDebut >= 0 {
                    Stepper("De \(c.silenceDebut) h", value: lien({ c.silenceDebut }, { c.silenceDebut = $0 }), in: 0...23)
                    Stepper("À \(c.silenceFin) h", value: lien({ c.silenceFin }, { c.silenceFin = $0 }), in: 0...23)
                }
            }
            Section(footer: Text("Sans serveur de notifications Apple, l'iPhone vérifie les nouveaux messages quand iOS le permet (en général toutes les 15 à 30 minutes appli fermée).")) {
                Toggle("Vérifier en arrière-plan", isOn: lien({ c.synchroArrierePlan }, { c.synchroArrierePlan = $0 }))
            }
        }
        .navigationTitle("Notifications")
    }
}

struct ReglagesConfidentialite: View {
    @Environment(Moteur.self) private var moteur
    @State private var maj = 0
    private func lien<T>(_ get: @escaping () -> T, _ set: @escaping (T) -> Void) -> Binding<T> { Binding(get: { _ = maj; return get() }, set: { set($0); maj += 1 }) }
    var body: some View {
        let c = moteur.cfg
        Form {
            Section(header: Text("Lu / non lu"), footer: Text("Lu / non lu reste sur vos appareils. WhatsApp : lu reporté sur votre téléphone sans que vos contacts le voient. Element : lu visible des autres. Jamais pour Telegram, Signal, LinkedIn. Aucun indicateur « en train d'écrire » n'est envoyé.")) {
                Toggle("SMS lus aussi dans Google Messages", isOn: lien({ c.lusSmsGoogle }, { c.lusSmsGoogle = $0 }))
            }
            Section("Statut affiché aux autres") {
                Picker("Présence", selection: lien({ c.presence }, { v in Task { _ = await moteur.definirPresence(v) } })) {
                    Text("Hors ligne").tag("offline"); Text("En ligne").tag("online"); Text("Absent").tag("unavailable")
                }
            }
            Section(header: Text("Réactions")) {
                Toggle("Transmettre mes réactions aux contacts", isOn: lien({ c.envoyerReactions }, { c.envoyerReactions = $0 }))
            }
            Section(header: Text("Anti-spam"), footer: Text("Analyse locale des messages d'inconnus : liens suspects, demandes d'argent, colis… Les spams vont dans le dossier Spam, sans notification.")) {
                Toggle("Anti-spam", isOn: lien({ c.antiSpam }, { c.antiSpam = $0; moteur.recharger() }))
                Toggle("Vérification par l'IA (Ollama)", isOn: lien({ c.spamIA }, { c.spamIA = $0 })).disabled(!c.ollamaConfigure)
            }
            Section(header: Text("Carnet d'adresses"), footer: Text(Carnet.partage.dejaDemande && !Carnet.partage.autorise ? "Accès refusé : autorisez-le dans Réglages > Messagerie > Contacts." : "Les noms de vos contacts remplacent les numéros affichés. Lecture seule, rien ne quitte l'iPhone.")) {
                Toggle("Noms du carnet d'adresses", isOn: lien({ c.carnet }, { v in
                    c.carnet = v
                    Task { if v { await moteur.chargerCarnet(demander: true) } else { moteur.version += 1 } }
                }))
            }
            Section(header: Text("Messages vocaux"), footer: Text("Transcription faite sur l'iPhone par la reconnaissance vocale d'Apple.")) {
                Toggle("Transcrire les vocaux dès réception", isOn: lien({ c.transcriptionAuto }, { v in
                    c.transcriptionAuto = v
                    if v { Task { _ = await Transcripteur.demanderAutorisation() } }
                }))
            }
        }
        .navigationTitle("Confidentialité")
    }
}

struct ReglagesIA: View {
    @Environment(Moteur.self) private var moteur
    @State private var adresses = ""
    @State private var modele = ""
    @State private var test: String?
    var body: some View {
        Form {
            Section(footer: Text("Résumés, réponses suggérées, amélioration et traduction par Ollama sur votre serveur. Rien n'est envoyé ailleurs.")) {
                TextField("Adresses Ollama (http://…:11434)", text: $adresses).keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                TextField("Modèle", text: $modele).textInputAutocapitalization(.never).autocorrectionDisabled()
                Button("Enregistrer et tester") {
                    moteur.cfg.ollamaUrls = adresses.trimmingCharacters(in: .whitespacesAndNewlines)
                    moteur.cfg.ollamaModele = modele.trimmingCharacters(in: .whitespaces)
                    test = "…"
                    Task { test = await Ollama(cfg: moteur.cfg).tester() }
                }
                if let test { Text(test).font(.footnote) }
            }
        }
        .navigationTitle("Intelligence artificielle")
        .onAppear { adresses = moteur.cfg.ollamaUrls; modele = moteur.cfg.ollamaModele }
    }
}

struct ReglagesApparence: View {
    @Environment(Moteur.self) private var moteur
    @State private var maj = 0
    var body: some View {
        let c = moteur.cfg
        Form {
            Picker("Thème", selection: Binding(get: { _ = maj; return c.theme }, set: { c.theme = $0; maj += 1; moteur.version += 1 })) {
                Text("Automatique").tag(0); Text("Clair").tag(1); Text("Sombre").tag(2)
            }
            .pickerStyle(.inline)
            Section(footer: Text("La taille du texte suit aussi le réglage de l'iPhone (Réglages > Luminosité et affichage > Taille du texte).")) {
                Picker("Taille du texte", selection: Binding(get: { _ = maj; return c.tailleTexte }, set: { c.tailleTexte = $0; maj += 1; moteur.version += 1 })) {
                    Text("Petite").tag(90); Text("Normale").tag(100); Text("Grande").tag(115); Text("Très grande").tag(130)
                }
            }
        }
        .navigationTitle("Apparence")
    }
}

struct ReglagesReponsesRapides: View {
    @Environment(Moteur.self) private var moteur
    @State private var liste: [String] = []
    @State private var nouvelle = ""
    var body: some View {
        List {
            Section(footer: Text("Proposées dans le menu + de la saisie. Elles ne sont jamais envoyées sans votre appui sur Envoyer.")) {
                ForEach(liste, id: \.self) { Text($0) }
                    .onDelete { liste.remove(atOffsets: $0); moteur.cfg.reponsesRapides = liste }
                    .onMove { liste.move(fromOffsets: $0, toOffset: $1); moteur.cfg.reponsesRapides = liste }
                HStack {
                    TextField("Nouvelle réponse", text: $nouvelle)
                    Button("Ajouter") { liste.append(nouvelle); nouvelle = ""; moteur.cfg.reponsesRapides = liste }.disabled(nouvelle.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
        .toolbar { EditButton() }
        .navigationTitle("Réponses rapides")
        .onAppear { liste = moteur.cfg.reponsesRapides }
    }
}

struct ReglagesSynchro: View {
    @Environment(Moteur.self) private var moteur
    @State private var maj = 0
    var body: some View {
        let c = moteur.cfg
        Form {
            Section(footer: Text("Les messages reçus arrivent aussitôt tant que l'appli est ouverte.")) {
                Stepper("Historique : \(c.jours) jour\(c.jours > 1 ? "s" : "")", value: Binding(get: { _ = maj; return c.jours }, set: { c.jours = $0; maj += 1; moteur.recharger() }), in: 1...60)
                Picker("Vérification complète", selection: Binding(get: { _ = maj; return c.intervalle }, set: { c.intervalle = $0; maj += 1 })) {
                    Text("30 s").tag(30); Text("1 min").tag(60); Text("5 min").tag(300); Text("15 min").tag(900)
                }
                TextField("Serveur Jitsi pour les appels vidéo", text: Binding(get: { _ = maj; return c.jitsi }, set: { c.jitsi = $0; maj += 1 })).keyboardType(.URL).textInputAutocapitalization(.never)
            }
        }
        .navigationTitle("Synchronisation")
    }
}

struct StatistiquesView: View {
    @Environment(Moteur.self) private var moteur
    @State private var cache: Int64 = 0
    var body: some View {
        List {
            Section("Conversations et messages gardés") {
                ForEach(Source.allCases) { s in
                    if let st = moteur.statistiques[s], st.0 > 0 {
                        HStack { LogoSource(source: s, taille: 24); Text(s.libelle); Spacer(); Text("\(st.0) · \(st.1) msg").foregroundStyle(Palette.texte2).font(.footnote) }
                    }
                }
            }
            Section("Stockage") {
                LabeledContent("Photos, vocaux et fichiers en cache", value: ByteCountFormatter.string(fromByteCount: cache, countStyle: .file))
                Button("Vider le cache", role: .destructive) { Medias.viderCache(); cache = Medias.tailleCache() }
            }
        }
        .navigationTitle("Statistiques")
        .onAppear { cache = Medias.tailleCache() }
    }
}

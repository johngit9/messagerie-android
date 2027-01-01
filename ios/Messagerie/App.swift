import SwiftUI
import UserNotifications
import BackgroundTasks

enum Route: Hashable {
    case conversation(String)
    case conversationSur(String, String)
    case reglages
    case etatMessageries
    case favoris
}

@main
struct MessagerieApp: App {
    @UIApplicationDelegateAdaptor(Delegue.self) private var delegue
    @Environment(\.scenePhase) private var phase

    init() {
        MessagerieApp.preparerTests()
    }

    /// Tests automatiques : configuration fictive passée au lancement (serveur simulé), historique vierge.
    static func preparerTests() {
        let env = ProcessInfo.processInfo.environment
        guard let json = env["MESSAGERIE_CONFIG_TEST"], !json.isEmpty else { return }
        Config.partagee.effacerConnexion()
        Archive.partagee.toutEffacer()
        for k in ["vacances", "categories", "archivees", "epinglees", "nomsPerso", "debutLecture"] { UserDefaults.standard.removeObject(forKey: k) }
        UserDefaults.standard.set(Double(maintenantMs() - 30 * 86_400_000), forKey: "debutLecture")
        _ = try? Config.partagee.importerJson(json)
        Config.partagee.notifications = false
        Config.partagee.theme = Int(env["MESSAGERIE_THEME"] ?? "0") ?? 0
    }

    var body: some Scene {
        WindowGroup {
            RacineView()
                .environment(Moteur.shared)
        }
        .onChange(of: phase) { _, p in
            switch p {
            case .active:
                Moteur.shared.demarrer()
                // Partage déposé par l'extension (si elle n'a pas pu ouvrir l'appli elle-même)
                if let cle = Moteur.shared.reprendrePartage() { Moteur.shared.aOuvrir = cle }
            case .background:
                Moteur.shared.auRepos()
                Delegue.planifierActualisation()
            default: break
            }
        }
    }
}

/// Racine : pile de navigation, thème, liens messagerie://, ouverture depuis une notification.
struct RacineView: View {
    @Environment(Moteur.self) private var moteur
    @State private var chemin = NavigationPath()
    @State private var appairage: String?
    @State private var resultat: String?

    var body: some View {
        let _ = moteur.version
        NavigationStack(path: $chemin) {
            ListeView(chemin: $chemin)
                .navigationDestination(for: Route.self) { r in
                    switch r {
                    case .conversation(let cle): ConversationView(cle: cle)
                    case .conversationSur(let cle, let msg): ConversationView(cle: cle, cibleInitiale: msg)
                    case .reglages: ReglagesView(chemin: $chemin)
                    case .etatMessageries: EtatMessageriesView()
                    case .favoris: FavorisView(chemin: $chemin)
                    }
                }
        }
        .tint(Palette.accent)
        .preferredColorScheme(moteur.cfg.theme == 1 ? .light : moteur.cfg.theme == 2 ? .dark : nil)
        .dynamicTypeSize(taille)
        .avecAnnonces()
        .onChange(of: moteur.aOuvrir) { _, cle in
            guard let cle else { return }
            moteur.aOuvrir = nil
            chemin = NavigationPath()
            chemin.append(Route.conversation(cle))
        }
        .onAppear {
            if let cle = moteur.aOuvrir { moteur.aOuvrir = nil; chemin.append(Route.conversation(cle)) }
            // Pas de demande d'autorisation pendant les tests automatiques (l'alerte bloquerait l'écran).
            let env = ProcessInfo.processInfo.environment
            let enTest = env["XCTestConfigurationFilePath"] != nil || env["MESSAGERIE_CONFIG_TEST"] != nil
            Task {
                if moteur.cfg.notifications && !enTest { _ = await Notifications.demanderAutorisation() }
                await moteur.chargerCarnet(demander: !enTest)
            }
        }
        .onOpenURL { u in
            if u.scheme == "messagerie" && u.host == "appairage" { appairage = u.absoluteString }
            else if u.scheme == "messagerie" && u.host == "nonlues" {
                chemin = NavigationPath()
                moteur.dossierDemande = Dossier.nonLues.rawValue
            }
            else if u.scheme == "messagerie" && u.host == "partage" {
                if let cle = moteur.reprendrePartage() { chemin = NavigationPath(); chemin.append(Route.conversation(cle)) }
            }
            else if u.scheme == "messagerie" && u.host == "conversation", let cle = URLComponents(url: u, resolvingAgainstBaseURL: false)?.queryItems?.first(where: { $0.name == "cle" })?.value {
                chemin.append(Route.conversation(cle))
            }
        }
        .confirmationDialog("Connecter cet iPhone ?", isPresented: Binding(get: { appairage != nil }, set: { if !$0 { appairage = nil } }), titleVisibility: .visible, presenting: appairage) { lien in
            Button("Importer la configuration") {
                Task {
                    guard let l = Appairage.lire(lien) else { resultat = "Lien de connexion invalide"; return }
                    do {
                        let r = try await Appairage.recuperer(l)
                        let faits = try moteur.cfg.importerJson(r.config)
                        moteur.cfg.memoriserImport(nom: "QR code · " + r.appareil, faits: faits, contenu: r.config)
                        resultat = "Importé : " + faits.joined(separator: ", ")
                        moteur.redemarrer()
                    } catch { resultat = "Connexion impossible : \(error.localizedDescription)" }
                }
            }
        } message: { _ in Text("Les adresses et jetons de l'autre appareil seront enregistrés sur cet iPhone.") }
        .sheet(isPresented: Binding(get: { moteur.partageSansConversation != nil }, set: { if !$0 { moteur.partageSansConversation = nil } })) {
            ChoixConversation(titre: "Préparer un message pour…", confirmer: false) { dest in
                if let p = moteur.partageSansConversation { moteur.appliquerPartage(p, a: dest.cle) }
                moteur.partageSansConversation = nil
                chemin = NavigationPath()
                chemin.append(Route.conversation(dest.cle))
            }
        }
        .alert("Configuration", isPresented: Binding(get: { resultat != nil }, set: { if !$0 { resultat = nil } })) { Button("OK") {} } message: { Text(resultat ?? "") }
    }

    private var taille: DynamicTypeSize {
        switch moteur.cfg.tailleTexte {
        case ..<95: return .small
        case ..<110: return .large
        case ..<125: return .xLarge
        default: return .xxLarge
        }
    }
}

/// Délégué : notifications (ouvrir, Répondre, Marquer comme lu) et actualisation en arrière-plan.
final class Delegue: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    static let tache = "fr.messagerie.unifiee.actualiser"

    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        Notifications.enregistrerCategories()
        BGTaskScheduler.shared.register(forTaskWithIdentifier: Self.tache, using: nil) { t in
            guard let t = t as? BGAppRefreshTask else { t.setTaskCompleted(success: false); return }
            let travail = Task { @MainActor in
                Self.planifierActualisation()
                await Moteur.shared.actualiser(arrierePlan: true)
                Moteur.shared.mettreAJourPastille()
                t.setTaskCompleted(success: true)
            }
            t.expirationHandler = { travail.cancel(); t.setTaskCompleted(success: false) }
        }
        return true
    }

    @MainActor static func planifierActualisation(au quand: Date? = nil) {
        guard Config.partagee.configure else { return }
        // Un message programmé avance le prochain réveil (iOS reste seul juge de l'heure réelle).
        let prochain = Moteur.shared.archive.programmes().filter { $0.erreur == nil }.map { Date(timeIntervalSince1970: Double($0.quand) / 1000) }.min()
        guard Config.partagee.synchroArrierePlan || prochain != nil || quand != nil else { return }
        let r = BGAppRefreshTaskRequest(identifier: tache)
        let regulier = Date(timeIntervalSinceNow: 15 * 60)
        r.earliestBeginDate = [quand, prochain, Config.partagee.synchroArrierePlan ? regulier : nil].compactMap { $0 }.min().map { max($0, Date(timeIntervalSinceNow: 60)) } ?? regulier
        try? BGTaskScheduler.shared.submit(r)
    }

    // Appli ouverte : bannière seulement si la conversation n'est pas à l'écran.
    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        let cle = notification.request.content.userInfo["cle"] as? String
        let ouverte = await MainActor.run { Moteur.shared.convOuverte }
        return cle != nil && cle == ouverte ? [] : [.banner, .list, .sound]
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive reponse: UNNotificationResponse) async {
        guard let cle = reponse.notification.request.content.userInfo["cle"] as? String else { return }
        let texte = (reponse as? UNTextInputNotificationResponse)?.userText
        let action = reponse.actionIdentifier
        let appli = (reponse.notification.request.content.userInfo["appli"] as? String).flatMap(URL.init(string:))
        await MainActor.run {
            if let appli, action == UNNotificationDefaultActionIdentifier {
                UIApplication.shared.open(appli) { ok in if !ok { Task { @MainActor in Moteur.shared.aOuvrir = cle } } }
                return
            }
            let m = Moteur.shared
            guard let c = m.conversation(cle) else { return }
            switch action {
            case "lu":
                m.marquerLue(c)
                m.mettreAJourPastille()
                UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: [cle])
            case "repondre":
                // Envoi demandé par l'utilisateur (il a écrit et appuyé sur Envoyer dans la notification).
                if let t = texte, !t.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    Task { @MainActor in
                        if let e = await m.envoyer(t, c) {
                            Notifications.envoyer(id: "echec" + cle, titre: "Réponse non envoyée", texte: e, cle: cle, silencieux: false)
                        } else { m.marquerLue(c); m.mettreAJourPastille() }
                    }
                }
            default:
                m.aOuvrir = cle
            }
        }
    }
}

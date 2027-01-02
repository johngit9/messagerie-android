import Foundation
import WidgetKit
import SwiftUI
import Observation
import UserNotifications

/// Objet central : état de l'interface, synchronisation (sources en parallèle), lu/non lu local, IA, envoi, réactions, médias.
/// Tout ce qui part vers un réseau est déclenché par un appui de l'utilisateur, sauf les lectures (GET) et
/// les accusés explicitement autorisés (Element public ; WhatsApp en « read-self » ; SMS sur option).
@MainActor
@Observable
final class Moteur {
    static let shared = Moteur()

    let cfg: Config
    let archive: Archive

    // MARK: État affiché
    var conversations: [Conversation] = []
    var etats: [String: EtatConv] = [:]
    var syntheses: [String: Synthese] = [:]
    var sources: [Source: EtatSource] = Dictionary(uniqueKeysWithValues: Source.allCases.map { ($0, EtatSource.inactif) })
    var statistiques: [Source: (Int, Int)] = [:]
    var rcs: Set<String> = []
    var lusParContacts: [String: Int64] = [:]
    var recusParContacts: [String: Int64] = [:]
    var mesReactions: [String: Int64] = [:]
    var mentions: [String: Int64] = [:]
    var salonsWhatsApp: [String: String] = [:]   // jid WhatsApp → salon Matrix
    var enCours = false
    var derniereActualisation: Date?
    var importEnCours: String?
    var resumesEnCours: Set<String> = []
    var categories: [String: String] = [:]
    var archivees: [String: Int64] = [:]
    var epinglees: [String] = []
    var risques: [String: Spam.Verdict] = [:]
    var brouillons: [String: String] = [:]
    var lecteurs: [String: [LuPar]] = [:]
    var invitations: [Relais.Invitation] = []
    var vacances: Bool
    var transcriptions: [String: String] = [:]
    var transcriptionsEnCours: Set<String> = []
    var traductions: [String: String] = [:]
    var etatsServeur: [Source: Relais.EtatServeur] = [:]
    /// Augmente à chaque rechargement (les écrans de conversation relisent leur historique).
    var version = 0
    /// Bref message affiché en bas de l'écran.
    var annonce: String?
    /// Conversation à ouvrir (appui sur une notification, lien).
    var aOuvrir: String?
    /// Conversation affichée à l'écran (pas de notification pour elle).
    var convOuverte: String?
    var premierPlan = true

    @ObservationIgnored private var boucle: Task<Void, Never>?
    @ObservationIgnored private var veilleMatrixTache: Task<Void, Never>?
    @ObservationIgnored private var veilleElementTache: Task<Void, Never>?
    @ObservationIgnored private var programmesTache: Task<Void, Never>?
    @ObservationIgnored private var actualisationEnCours = false
    @ObservationIgnored private var relanceDemandee = false
    @ObservationIgnored private var fileIA: Task<Void, Never>?
    @ObservationIgnored private var envoiPartage: Task<Void, Never>?
    @ObservationIgnored private var discussionsVides: [String: Conversation] = [:]
    @ObservationIgnored private var datesBrouillons: [String: Int64] = [:]
    @ObservationIgnored private var etatsEnAttente: [String: EtatConv] = [:]
    @ObservationIgnored private var natures: [String: Nature] = [:]

    init(cfg: Config = .partagee, archive: Archive = .partagee) {
        self.cfg = cfg
        self.archive = archive
        vacances = cfg.vacances
        chargerOrganisation()
        transcriptions = archive.transcriptions()
        for (k, v) in archive.brouillons() {
            datesBrouillons[k] = v.date
            if !v.texte.isEmpty { brouillons[k] = v.texte }
        }
        if let t = archive.curseur("whatsapp.salons"), let j = Json.lire(t) {
            salonsWhatsApp = Dictionary(j.compactMap { (k, v) in (v as? String).map { ($0, k) } }, uniquingKeysWith: { a, _ in a })
        }
        rcs = Set((archive.curseur("sms.rcs") ?? "").components(separatedBy: "\n").filter { !$0.isEmpty })
        recharger()
    }

    // MARK: Calculs (comme l'état Android)

    var debutLecture: Int64 { cfg.debutLecture }
    var depuis: Int64 { maintenantMs() - Int64(cfg.jours) * 86_400_000 }
    func etat(_ c: Conversation) -> EtatConv { etats[c.cle] ?? EtatConv() }
    func estPro(_ c: Conversation) -> Bool { categories[c.cle].map { $0 == "pro" } ?? cfg.pro(c.source) }
    func estArchivee(_ c: Conversation) -> Bool { archivees[c.cle].map { a in !c.messages.contains { !$0.deMoi && $0.date > a } } ?? false }
    func estEpinglee(_ c: Conversation) -> Bool { epinglees.contains(c.cle) }
    func estSpam(_ c: Conversation) -> Bool { risques[c.cle]?.estSpam == true }
    func synthese(_ c: Conversation) -> Synthese? { syntheses[c.cle].flatMap { $0.pourLeMessageDu == c.derniere ? $0 : nil } }
    /// Date jusqu'à laquelle la conversation est lue (vos propres réponses valent lecture).
    func luJusqua(_ c: Conversation) -> Int64 { max(etat(c).lue, debutLecture, c.messages.last(where: \.deMoi)?.date ?? 0) }
    func nombreNonLus(_ c: Conversation) -> Int {
        if c.estStatuts { return 0 }
        let d = luJusqua(c)
        return c.messages.filter { !$0.deMoi && $0.date > d }.count
    }
    func estForcee(_ c: Conversation) -> Bool { !c.estStatuts && etat(c).forcee == c.derniere }
    func estNonLue(_ c: Conversation) -> Bool { estForcee(c) || nombreNonLus(c) > 0 }
    private func compte(_ c: Conversation, _ pro: Bool?) -> Bool { c.estStatuts ? false : !(vacances && pro != true && estPro(c)) }
    func nombreMessagesNonLus(_ s: Source?, pro: Bool? = nil) -> Int {
        conversations.filter { (s == nil || $0.source == s) && (pro == nil || estPro($0) == pro) && compte($0, pro) && !estArchivee($0) && !estSpam($0) }
            .reduce(0) { $0 + max(nombreNonLus($1), estForcee($1) ? 1 : 0) }
    }
    /// « À traiter » : l'IA attend une réponse de vous, vous n'avez pas répondu en dernier, pas déjà traitée.
    func aTraiter(_ c: Conversation) -> Bool {
        let e = etat(c)
        if e.manuel { return true }
        if c.dernierDeMoi || c.derniere < depuis || c.estStatuts { return false }
        let dernierRecu = c.messages.last(where: { !$0.deMoi })?.date ?? c.derniere
        if (mesReactions[c.cle] ?? 0) >= dernierRecu { return false }
        if estAutomatique(c) { return false }
        if c.estGroupe {
            guard let mention = mentions[c.cle] else { return false }
            let monDernier = c.messages.last(where: \.deMoi)?.date ?? 0
            return mention > monDernier && mention > e.traitee && e.traitee != c.derniere
        }
        guard let s = synthese(c) else { return false }
        return s.actionRequise && e.traitee != c.derniere
    }
    func nombreATraiter(_ s: Source? = nil, pro: Bool? = nil) -> Int {
        conversations.filter { (s == nil || $0.source == s) && (pro == nil || estPro($0) == pro) && compte($0, pro) && aTraiter($0) && !estArchivee($0) && !estSpam($0) }.count
    }
    func libelleSource(_ c: Conversation) -> String { rcs.contains(c.cle) ? "RCS" : c.source.rawValue }
    /// Expéditeur automatique : robot Telegram ou copilote quotidien.
    func estAutomatique(_ c: Conversation) -> Bool {
        if c.estGroupe { return false }
        let n = c.nom.sansAccents.trimmingCharacters(in: .whitespaces)
        return n.contains("copilot") || (c.source == .telegram && (n.hasSuffix("bot") || n.hasSuffix("robot")))
    }
    func nom(_ c: Conversation) -> String {
        if let n = cfg.nomsPerso[c.cle]?.nonVide { return n }
        if cfg.carnet && !c.estGroupe, Carnet.estNumero(c.nom) {
            return Carnet.partage.nom(pourNumero: c.nom) ?? (c.source == .whatsapp ? Carnet.partage.nom(pourNumero: c.jid) : nil) ?? c.nom
        }
        return c.nom
    }

    /// Charge les noms du carnet d'adresses (demande l'accès une seule fois).
    func chargerCarnet(demander: Bool) async {
        guard cfg.carnet else { return }
        if demander && !Carnet.partage.dejaDemande { _ = await Carnet.partage.demander() }
        await Carnet.partage.charger()
        version += 1
    }
    func conversation(_ cle: String) -> Conversation? { conversations.first { $0.cle == cle } ?? archive.conversation(cle) }

    // MARK: Boucles de synchronisation

    /// Premier plan : actualisation régulière + réception en temps réel (long-poll).
    func demarrer() {
        premierPlan = true
        if boucle == nil {
            boucle = Task { [weak self] in
                while !Task.isCancelled {
                    guard let self else { return }
                    await self.actualiser()
                    try? await Task.sleep(nanoseconds: UInt64(max(15, self.cfg.intervalle)) * 1_000_000_000)
                }
            }
        }
        if veilleMatrixTache == nil && cfg.matrixConfigure { veilleMatrixTache = Task { [weak self] in await self?.veilleMatrix() } }
        if veilleElementTache == nil && cfg.relaisConfigure { veilleElementTache = Task { [weak self] in await self?.veilleElement() } }
        if programmesTache == nil {
            programmesTache = Task { [weak self] in
                while !Task.isCancelled {
                    await self?.envoyerProgrammesEchus()
                    try? await Task.sleep(nanoseconds: 20_000_000_000)
                }
            }
        }
    }

    /// Appli en arrière-plan : iOS suspend l'appli ; les boucles s'arrêtent (l'actualisation de fond prend le relais).
    func auRepos() {
        premierPlan = false
        boucle?.cancel(); boucle = nil
        veilleMatrixTache?.cancel(); veilleMatrixTache = nil
        veilleElementTache?.cancel(); veilleElementTache = nil
        programmesTache?.cancel(); programmesTache = nil
        mettreAJourPastille()
    }

    func redemarrer() {
        auRepos()
        Task {
            await Matrix.memoire.noter(nil); await Relais.memoire.noter(nil)
            MemoirePonts.partagee.vider()
            demarrer()
        }
    }

    private func veilleMatrix() async {
        var jeton: String? = nil
        var pause: UInt64 = 2
        while !Task.isCancelled {
            do {
                let (suivant, nouveau) = try await Matrix(cfg).attendreNouveautes(depuis: jeton, premierPlan: true)
                jeton = suivant; pause = 2
                if nouveau { await actualiser(relancerSiOccupe: true) }
            } catch {
                if Task.isCancelled { return }
                try? await Task.sleep(nanoseconds: pause * 1_000_000_000); pause = min(pause * 2, 60)
            }
        }
    }

    private func veilleElement() async {
        var version: Int? = nil
        var pause: UInt64 = 2
        while !Task.isCancelled {
            do {
                let apres = Int64(archive.curseur("element.seq") ?? "") ?? 0
                let (nouveau, v) = try await Relais(cfg).attendre(apres: apres, lusVersion: version)
                let premier = version == nil
                version = v; pause = 2
                if nouveau && !premier { await actualiser(relancerSiOccupe: true) }
            } catch {
                if Task.isCancelled { return }
                try? await Task.sleep(nanoseconds: pause * 1_000_000_000); pause = min(pause * 2, 60)
            }
        }
    }

    func actualiserMaintenant() { Task { await actualiser(relancerSiOccupe: true) } }

    /// Synchronise toutes les messageries en même temps, puis recharge l'affichage.
    func actualiser(relancerSiOccupe: Bool = false, arrierePlan: Bool = false) async {
        if actualisationEnCours { if relancerSiOccupe { relanceDemandee = true }; return }
        actualisationEnCours = true
        enCours = true
        defer { actualisationEnCours = false; enCours = false; importEnCours = nil }
        let cfg = self.cfg, archive = self.archive
        let premierElement = archive.curseur("element.seq") == nil

        async let element: EtatSource = {
            guard cfg.relaisConfigure else { return .nonConfigure }
            do {
                _ = try await Relais(cfg).synchroniser(archive)
                return .ok(0)
            } catch { return .erreur(error.localizedDescription) }
        }()
        async let teams: EtatSource = {
            guard cfg.teamsConfigure else { return .nonConfigure }
            do { _ = try await Teams(cfg).synchroniser(archive); return .ok(0) } catch { return .erreur(error.localizedDescription) }
        }()
        if premierElement && cfg.relaisConfigure { importEnCours = "Import de l'historique Element…" }

        if cfg.matrixConfigure {
            var correspondance: [String: String]? = nil
            if cfg.relaisConfigure { correspondance = try? await Relais(cfg).salonsWhatsApp() }
            if let c = correspondance, !c.isEmpty { memoriserSalonsWhatsApp(c) }
            let ponts: [(Pont, [String: String]?)] = [(.sms, nil), (.telegram, nil), (.linkedin, nil), (.signal, nil)] +
                ((correspondance?.isEmpty == false) ? [(.whatsapp, correspondance)] : [])
            if ponts.contains(where: { archive.curseur($0.0.source.rawValue.lowercased() + ".initial") == nil }) { importEnCours = "Import de l'historique…" }
            let moi = cfg.moiFantome
            await withTaskGroup(of: (Source, EtatSource, SyncPont?).self) { g in
                for (p, corr) in ponts {
                    g.addTask {
                        let s = SyncPont(Matrix(cfg), p, archive, correspondance: corr, moi: moi)
                        do {
                            _ = try await s.synchroniser()
                            await s.completerHistorique()
                            await s.reparerPiecesJointes()
                            if !archive.aDesConversations(p.source) { return (p.source, .nonConfigure, s) }
                            archive.definirCurseur(p.source.rawValue.lowercased() + ".initial", "fait")
                            return (p.source, .ok(0), s)
                        } catch {
                            return (p.source, archive.aDesConversations(p.source) ? .erreur(error.localizedDescription) : .nonConfigure, nil)
                        }
                    }
                }
                for await (src, etat, s) in g {
                    sources[src] = etat
                    if let s { integrer(s) }
                    recharger()
                }
            }
            if correspondance?.isEmpty != false {
                sources[.whatsapp] = archive.aDesConversations(.whatsapp) ? .erreur("passerelle WhatsApp injoignable") : .nonConfigure
            }
        } else {
            for s in [Source.whatsapp, .sms, .telegram, .linkedin, .signal] { sources[s] = .nonConfigure }
        }
        sources[.element] = await element
        sources[.teams] = await teams
        if cfg.relaisConfigure {
            if let r = try? await Relais(cfg).lus() { appliquerLectures(r.1) }
            await rafraichirInvitations()
            if let e = try? await Relais(cfg).passerelles() { etatsServeur = e }
        }
        recharger()
        derniereActualisation = Date()
        await echangerEtatsPartages(envoyer: true)
        await synchroniserVacances()
        await echangerBrouillons()
        await envoyerProgrammesEchus()
        nouveauxMessages(arrierePlan: arrierePlan)
        lancerResumes()
        if relanceDemandee { relanceDemandee = false; Task { await actualiser() } }
    }

    private func integrer(_ s: SyncPont) {
        appliquerLectures(s.lectures)
        for (conv, ts) in s.mentionsMoi where ts > (Int64(archive.curseur("mention.\(conv)") ?? "") ?? 0) { archive.definirCurseur("mention.\(conv)", String(ts)) }
        for (conv, ts) in s.lusParContacts where ts > (Int64(archive.curseur("luPar.\(conv)") ?? "") ?? 0) { archive.definirCurseur("luPar.\(conv)", String(ts)) }
        for (conv, ts) in s.recusParContacts where ts > (Int64(archive.curseur("recuPar.\(conv)") ?? "") ?? 0) { archive.definirCurseur("recuPar.\(conv)", String(ts)) }
        fusionnerLecteurs(s.lecteursContacts)
        if let r = s.rcs { rcs = r; archive.definirCurseur("sms.rcs", r.sorted().joined(separator: "\n")) }
    }

    /// Lectures faites sur un autre appareil : la conversation passe en lue (rien n'est envoyé).
    private func appliquerLectures(_ lectures: [String: Int64]) {
        for (cle, d) in lectures where d > (etats[cle]?.lue ?? 0) {
            majEtat(cle, partager: false) { var e = $0; e.lue = max(e.lue, d); return e }
        }
    }

    /// Relit l'archive et met à jour l'affichage.
    func recharger() {
        let convsArchive = archive.conversations(depuis: depuis, nbRecents: 60)
        discussionsVides = discussionsVides.filter { k, _ in !convsArchive.contains { $0.cle == k } }
        let convs = convsArchive.filter { cfg.active($0.source) } + discussionsVides.values
        var r: [String: Spam.Verdict] = [:]
        if cfg.antiSpam {
            for c in convsArchive { let v = Spam.partage.evaluer(c, connuCarnet: false); if v.score >= 30 { r[c.cle] = v } }
        }
        conversations = convs
        risques = r
        statistiques = archive.statistiques()
        var et = archive.etats()
        for (k, v) in etatsEnAttente { et[k] = v }
        etats = et
        syntheses = archive.syntheses()
        lusParContacts = archive.curseurs("luPar.").compactMapValues { Int64($0) }
        recusParContacts = archive.curseurs("recuPar.").compactMapValues { Int64($0) }
        mentions = archive.curseurs("mention.").compactMapValues { Int64($0) }
        mesReactions = archive.datesMesReactions()
        if lecteurs.isEmpty { lecteurs = archive.curseurs("lecteurs.").mapValues(lecteursDepuisJson) }
        verifierSpamIA(convsArchive, r)
        version += 1
        mettreAJourPastille()
    }

    // MARK: Organisation (locale)

    func chargerOrganisation() { categories = cfg.categories; archivees = cfg.archivees; epinglees = cfg.epinglees }
    func classer(_ c: Conversation, _ categorie: String?) {
        var m = cfg.categories; m[c.cle] = categorie; cfg.categories = m; categories = m
    }
    func basculerEpingle(_ c: Conversation) {
        var l = cfg.epinglees
        if let i = l.firstIndex(of: c.cle) { l.remove(at: i) } else { l.insert(c.cle, at: 0) }
        cfg.epinglees = l; epinglees = l
    }
    func basculerArchive(_ c: Conversation) {
        var m = cfg.archivees
        if estArchivee(c) { m[c.cle] = nil } else { m[c.cle] = max(c.derniere, maintenantMs()) }
        cfg.archivees = m; archivees = m
    }

    // MARK: Anti-spam

    @ObservationIgnored private var iaSpamEnCours = false
    private func verifierSpamIA(_ convs: [Conversation], _ r: [String: Spam.Verdict]) {
        guard cfg.antiSpam, cfg.spamIA, cfg.ollamaConfigure, !iaSpamEnCours else { return }
        let aVoir = convs.filter { c in r[c.cle].map { Spam.partage.iaAVerifier(c, $0) } ?? false }.prefix(3)
        if aVoir.isEmpty { return }
        iaSpamEnCours = true
        Task {
            for c in aVoir { if let s = await Ollama(cfg: cfg).estArnaque(c) { Spam.partage.noterIA(c, spam: s) } }
            iaSpamEnCours = false
            recharger()
        }
    }
    func marquerSpam(_ c: Conversation, _ spam: Bool) { Spam.partage.marquer(c, spam: spam); recharger() }

    // MARK: Lu / non lu — LOCAL (sauf les cas autorisés)

    private func majEtat(_ cle: String, partager: Bool = true, _ f: (EtatConv) -> EtatConv) {
        let avant = etats[cle] ?? EtatConv()
        let n = f(avant)
        if partager && (n.lue > avant.lue || n.traitee > avant.traitee) { partagerPlusTard() }
        etatsEnAttente[cle] = n
        etats[cle] = n
        archive.enregistrerEtat(cle, n)
        etatsEnAttente[cle] = nil
        mettreAJourPastille()
    }

    private func finDe(_ c: Conversation) -> Int64 { max(c.derniere, c.messages.map(\.date).max() ?? 0) }

    func marquerLue(_ c: Conversation) {
        UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: [c.cle])
        guard estNonLue(c) else { return }
        majEtat(c.cle) { var e = $0; e.lue = max(e.lue, finDe(c)); e.forcee = 0; return e }
        luDansElement(c)
        luDansAppliOfficielle(c)
    }
    func marquerNonLue(_ c: Conversation) { majEtat(c.cle) { var e = $0; e.forcee = c.derniere; return e } }
    func toutMarquerLu() {
        for c in conversations where estNonLue(c) {
            majEtat(c.cle) { var e = $0; e.lue = max(e.lue, finDe(c)); e.forcee = 0; return e }
            luDansElement(c); luDansAppliOfficielle(c)
        }
        UNUserNotificationCenter.current().removeAllDeliveredNotifications()
    }

    /// Lu reporté dans l'appli officielle : WhatsApp toujours (« read-self », invisible des contacts), SMS sur option.
    /// JAMAIS pour Telegram, Signal ni LinkedIn.
    private func luDansAppliOfficielle(_ c: Conversation) {
        let permis: Bool
        switch c.source { case .whatsapp: permis = true; case .sms: permis = cfg.lusSmsGoogle; default: permis = false }
        guard permis, cfg.matrixConfigure, !c.estStatuts, let salon = salonDe(c),
              let eid = c.messages.last(where: { $0.evenement != nil })?.evenement else { return }
        let cfg = self.cfg
        Task.detached { try? await Matrix(cfg).marquerLuPasserelle(salon: salon, evenement: eid) }
    }

    /// Element : le message lu est lu aussi pour l'extérieur (accusé PUBLIC, choix de l'utilisateur, 24/11).
    private func luDansElement(_ c: Conversation) {
        guard c.source == .element, cfg.relaisConfigure, let eid = c.messages.last?.evenement else { return }
        let cfg = self.cfg, salon = c.jid
        Task.detached { try? await Relais(cfg).luPublic(salon: salon, evenement: eid) }
    }

    enum Statut { case attendue, aucune, auto }
    func statutChoisi(_ c: Conversation) -> Statut {
        let e = etat(c)
        if e.manuel { return .attendue }
        if e.traitee != 0 && e.traitee >= c.derniere { return .aucune }
        return .auto
    }
    func choisirStatut(_ c: Conversation, _ st: Statut) {
        majEtat(c.cle) { var e = $0
            switch st {
            case .attendue: e.manuel = true; e.traitee = 0
            case .aucune: e.manuel = false; e.traitee = c.derniere
            case .auto: e.manuel = false; e.traitee = 0
            }
            return e
        }
    }
    func mettreATraiter(_ c: Conversation, _ oui: Bool) { choisirStatut(c, oui ? .attendue : .aucune) }
    func basculerSourdine(_ c: Conversation) { majEtat(c.cle) { var e = $0; e.sourdine.toggle(); return e } }

    // MARK: Accusés des contacts (reçus seulement)

    private func lecteursDepuisJson(_ v: String) -> [LuPar] {
        guard let o = Json.lire(v) else { return [] }
        return o.compactMap { (id, x) -> LuPar? in
            guard let d = x as? J, !d.s("n").isEmpty, d.l("t") > 0 else { return nil }
            return LuPar(id: id, nom: d.s("n"), ts: d.l("t"), evenement: d.s("e"))
        }
    }

    private func fusionnerLecteurs(_ nouveaux: [String: [String: LuPar]]) {
        for (conv, recus) in nouveaux where !recus.isEmpty {
            var tous = Dictionary((lecteurs[conv] ?? []).map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
            for (id, l) in recus where l.ts > (tous[id]?.ts ?? 0) { tous[id] = l }
            var json = J()
            for l in tous.values { json[l.id] = ["n": l.nom, "t": l.ts, "e": l.evenement] }
            archive.definirCurseur("lecteurs.\(conv)", Json.texte(json))
            lecteurs[conv] = Array(tous.values)
        }
    }

    /// Element : qui a lu vos messages (lecture seule, GET /accuses du relais).
    func actualiserAccusesElement(_ c: Conversation) {
        guard c.source == .element, cfg.relaisConfigure else { return }
        Task {
            guard let l = try? await Relais(cfg).accuses(salon: c.jid) else { return }
            let autres = l.filter { $0.0 != cfg.matrixUtilisateur }
            lecteurs[c.cle] = autres.map { LuPar(id: $0.0, nom: $0.1.nonVide ?? $0.0, ts: $0.2) }
            guard !autres.isEmpty else { return }
            let ts = c.estGroupe ? autres.map(\.2).min()! : autres.map(\.2).max()!
            if ts > (lusParContacts[c.cle] ?? 0) { archive.definirCurseur("luPar.\(c.cle)", String(ts)); lusParContacts[c.cle] = ts }
        }
    }

    // MARK: Lu, traité, vacances et brouillons partagés entre vos applis (données privées du compte Matrix)

    func salonDe(_ c: Conversation) -> String? { c.source == .whatsapp ? salonsWhatsApp[c.jid] : c.jid }
    private func clePartagee(_ c: Conversation) -> String? { c.source == .teams ? nil : salonDe(c) }

    private func partagerPlusTard() {
        guard cfg.matrixConfigure else { return }
        envoiPartage?.cancel()
        envoiPartage = Task { try? await Task.sleep(nanoseconds: 8_000_000_000); if !Task.isCancelled { await echangerEtatsPartages(envoyer: true) } }
    }

    private func echangerEtatsPartages(envoyer: Bool) async {
        guard cfg.matrixConfigure else { return }
        let m = Matrix(cfg)
        guard let distant = try? await m.lireDonneesCompte("fr.messagerie.etats") ?? J() else { return }
        var salons = distant.o("salons") ?? [:]
        for c in conversations {
            guard let k = clePartagee(c), let d = salons[k] as? J else { continue }
            let lu = d.l("lu"), traite = d.l("traite")
            let local = etat(c)
            if lu > local.lue || traite > local.traitee {
                let etaitNonLue = estNonLue(c)
                majEtat(c.cle, partager: false) { var e = $0; e.lue = max(e.lue, lu); e.traitee = max(e.traitee, traite); return e }
                if etaitNonLue && lu >= finDe(c) { luDansAppliOfficielle(c) }
            }
        }
        guard envoyer else { return }
        let limite = maintenantMs() - 60 * 86_400_000
        var change = false
        for c in conversations where c.derniere >= limite {
            guard let k = clePartagee(c) else { continue }
            let local = etat(c)
            let d = salons[k] as? J ?? [:]
            let lu = max(d.l("lu"), local.lue), traite = max(d.l("traite"), local.traitee)
            if lu != d.l("lu") || traite != d.l("traite") { salons[k] = ["lu": lu, "traite": traite]; change = true }
        }
        for (k, v) in salons {
            let d = v as? J
            if d == nil || max(d!.l("lu"), d!.l("traite")) < limite { salons[k] = nil; change = true }
        }
        if change { try? await m.ecrireDonneesCompte("fr.messagerie.etats", ["v": 1, "salons": salons]) }
    }

    /// Mode vacances partagé (fr.messagerie.vacances = {"v":1,"actif":bool,"maj":ms}) : le plus récent l'emporte.
    private func synchroniserVacances(envoyer: Bool = false) async {
        guard cfg.matrixConfigure else { return }
        let m = Matrix(cfg)
        let d = try? await m.lireDonneesCompte("fr.messagerie.vacances")
        let dateDistante = d?.l("maj") ?? 0
        if !envoyer, let d, dateDistante > cfg.vacancesDate {
            cfg.vacancesDate = dateDistante
            if d.b("actif") != cfg.vacances { definirVacances(d.b("actif"), partager: false) }
        } else if envoyer || cfg.vacancesDate > dateDistante {
            try? await m.ecrireDonneesCompte("fr.messagerie.vacances", ["v": 1, "actif": cfg.vacances, "maj": cfg.vacancesDate])
        }
    }

    func definirVacances(_ actif: Bool, partager: Bool = true) {
        cfg.vacances = actif
        vacances = actif
        if partager { cfg.vacancesDate = maintenantMs(); Task { await synchroniserVacances(envoyer: true) } }
        if actif { UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: conversations.filter { estPro($0) }.map(\.cle)) }
        mettreAJourPastille()
    }

    func brouillon(_ conv: String) -> String { brouillons[conv] ?? "" }

    func garderBrouillon(_ conv: String, _ texte: String?) {
        let t = (texte?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true) ? nil : texte
        if brouillons[conv] == t { return }
        brouillons[conv] = t
        let d = maintenantMs()
        datesBrouillons[conv] = d
        archive.definirBrouillon(conv, t ?? "", date: d)
    }

    /// Brouillons retrouvés sur chaque appareil : fr.messagerie.brouillons = {"v":1,"salons":{salon:{texte,date}}}.
    private func echangerBrouillons() async {
        guard cfg.matrixConfigure else { return }
        let m = Matrix(cfg)
        guard let distant = try? await m.lireDonneesCompte("fr.messagerie.brouillons") ?? J() else { return }
        var salons = distant.o("salons") ?? [:]
        var change = false
        for c in conversations {
            guard let k = clePartagee(c) else { continue }
            let d = salons[k] as? J
            let dl = datesBrouillons[c.cle] ?? 0
            let dd = d?.l("date") ?? 0
            if let d, dd > dl {
                let t = d.s("texte")
                brouillons[c.cle] = t.isEmpty ? nil : t
                datesBrouillons[c.cle] = dd
                archive.definirBrouillon(c.cle, t, date: dd)
            } else if dl > dd {
                let t = brouillons[c.cle] ?? ""
                if t.isEmpty && d == nil { continue }
                if t.count > 20_000 { continue }
                salons[k] = ["texte": t, "date": dl]; change = true
            }
        }
        let limite = maintenantMs() - 30 * 86_400_000
        for (k, v) in salons { if let d = v as? J, d.s("texte").isEmpty, d.l("date") < limite { salons[k] = nil; change = true } }
        if change { try? await m.ecrireDonneesCompte("fr.messagerie.brouillons", ["v": 1, "salons": salons]) }
    }

    // MARK: IA

    private func lancerResumes() {
        guard cfg.ollamaConfigure, fileIA == nil else { return }
        fileIA = Task {
            var faites = Set<String>()
            while !Task.isCancelled {
                guard let c = conversations.first(where: { $0.derniere >= depuis && synthese($0) == nil && !faites.contains($0.cle) && !$0.estStatuts }) else { break }
                faites.insert(c.cle)
                if !(await resumer(c)) { break }
            }
            fileIA = nil
        }
    }

    @discardableResult
    func resumer(_ c: Conversation) async -> Bool {
        resumesEnCours.insert(c.cle)
        defer { resumesEnCours.remove(c.cle) }
        let msgs = archive.messages(c.cle, avant: nil, limite: 60)
        guard let s = await Ollama(cfg: cfg).synthetiser(c, msgs.isEmpty ? c.messages : msgs) else { return false }
        archive.enregistrerSynthese(c.cle, s)
        syntheses[c.cle] = s
        notifierSiBesoin(c)
        return true
    }

    func regenerer(_ c: Conversation) {
        syntheses[c.cle] = nil
        archive.enregistrerSynthese(c.cle, nil)
        Task { await resumer(c) }
    }

    func ameliorer(_ brouillon: String, _ facon: Ollama.Facon, _ c: Conversation) async -> String? {
        guard cfg.ollamaConfigure else { return nil }
        return await Ollama(cfg: cfg).ameliorer(brouillon, facon, c, archive.messages(c.cle, avant: nil, limite: 30))
    }
    func brouillonsIA(_ c: Conversation) async -> [String]? {
        guard cfg.ollamaConfigure else { return nil }
        return await Ollama(cfg: cfg).brouillons(c, archive.messages(c.cle, avant: nil, limite: 30))
    }
    func traduire(_ m: Message) async -> String? {
        guard cfg.ollamaConfigure else { return nil }
        guard let tl = await Ollama(cfg: cfg).traduire(m.texte) else { return nil }
        let (t, langue) = tl
        let r = langue.isEmpty ? t : "\(t)\n— traduit de l'\(langue.lowercased())"
        traductions[m.cle] = r
        return r
    }

    // MARK: Envoi — uniquement sur le bouton « Envoyer »

    func salonPourEnvoi(_ c: Conversation) async -> String? {
        switch c.source {
        case .whatsapp:
            if let s = salonsWhatsApp[c.jid] { return s }
            if let m = try? await Relais(cfg).salonsWhatsApp(), !m.isEmpty { memoriserSalonsWhatsApp(m); return salonsWhatsApp[c.jid] }
            return nil
        case .element, .teams: return nil
        default: return c.jid
        }
    }

    func memoriserSalonsWhatsApp(_ salonVersJid: [String: String]) {
        salonsWhatsApp = Dictionary(salonVersJid.map { ($0.value, $0.key) }, uniquingKeysWith: { a, _ in a })
        archive.definirCurseur("whatsapp.salons", Json.texte(salonVersJid))
    }

    /// Envoie un texte. Renvoie nil si envoyé, sinon le message d'erreur.
    func envoyer(_ texte: String, _ c: Conversation, cite: Message? = nil, mentions: [String: String] = [:], fil: String? = nil, dernierDuFil: String? = nil) async -> String? {
        let t = texte.trimmingCharacters(in: .whitespacesAndNewlines)
        if t.isEmpty { return "message vide" }
        let idCite = cite?.evenement
        let idFil = c.source != .element ? fil.map { $0.apresPremier(":") }.flatMap { $0.hasPrefix("$") ? $0 : nil } : nil
        let idDernier = dernierDuFil.map { $0.apresPremier(":") }.flatMap { $0.hasPrefix("$") ? $0 : nil }
        do {
            let eid: String
            switch c.source {
            case .teams: return "Teams est en lecture seule : répondez depuis l'appli Teams"
            case .element: eid = try await Relais(cfg).envoyer(salon: c.jid, texte: t, reponseA: idCite, html: MiseEnForme.htmlPour(t, .element))
            case .whatsapp:
                guard let salon = await salonPourEnvoi(c) else {
                    return salonsWhatsApp.isEmpty ? "relais injoignable : impossible de trouver la discussion WhatsApp sur le serveur" : "cette discussion WhatsApp n'est pas reliée au serveur (passerelle)"
                }
                eid = try await Matrix(cfg).envoyer(salon: salon, texte: t, reponseA: idCite, mentions: mentions, formater: true, fil: idFil, dernierDuFil: idDernier)
            default:
                eid = try await Matrix(cfg).envoyer(salon: c.jid, texte: t, reponseA: idCite, mentions: mentions, formater: MiseEnForme.possible(c.source), fil: idFil, dernierDuFil: idDernier)
            }
            let html = MiseEnForme.htmlPour(t, c.source)
            afficherEnvoye(c, eid, html != nil ? MiseEnForme.texteSimple(t) : t,
                           extra: Extra.de([("cite", cite?.cle), ("fil", idFil != nil ? fil : nil), ("html", html)]))
            return nil
        } catch { return error.localizedDescription }
    }

    func mediaPossible(_ c: Conversation) -> Bool {
        switch c.source { case .teams: return false; case .element: return cfg.relaisConfigure; default: return cfg.matrixConfigure && !c.estStatuts }
    }

    /// Envoie une photo, une vidéo, un vocal ou un fichier — UNIQUEMENT sur « Envoyer » de l'aperçu.
    func envoyerFichier(_ octets: Data, mime: String, nom: String, _ c: Conversation, dureeMs: Int64? = nil, largeur: Int? = nil, hauteur: Int? = nil, vocal: Bool = false) async -> String? {
        guard mediaPossible(c) else { return "envoi de fichiers impossible pour \(c.source.libelle)" }
        let type: String = vocal ? "audio" : mime.hasPrefix("image/") ? "image" : mime.hasPrefix("video/") ? "video" : "fichier"
        let apercu = type == "image" ? "[photo]" : type == "video" ? "[vidéo]" : type == "audio" ? "" : nom
        do {
            if c.source == .element {
                let eid = try await Relais(cfg).envoyerMedia(salon: c.jid, octets: octets, nom: nom, mimetype: mime, type: type, dureeMs: dureeMs, largeur: largeur, hauteur: hauteur)
                afficherEnvoye(c, eid, apercu, type: type, media: "element:\(eid)#\(mime)#\(nom)", duree: dureeMs.map { Double($0) / 1000 })
                return nil
            }
            guard let salon = await salonPourEnvoi(c) else { return "discussion introuvable sur le serveur" }
            let m = Matrix(cfg)
            let mxc = try await m.televerser(octets, typeMime: mime, nom: nom)
            var info: J = ["mimetype": mime, "size": octets.count]
            if let largeur, largeur > 0 { info["w"] = largeur }
            if let hauteur, hauteur > 0 { info["h"] = hauteur }
            if let dureeMs { info["duration"] = dureeMs }
            var contenu: J = ["msgtype": type == "image" ? "m.image" : type == "video" ? "m.video" : type == "audio" ? "m.audio" : "m.file",
                              "body": nom, "url": mxc, "info": info]
            if type == "fichier" { contenu["filename"] = nom }
            if vocal, let dureeMs { contenu["org.matrix.msc1767.audio"] = ["duration": dureeMs]; contenu["org.matrix.msc3245.voice"] = J() }
            let eid = try await m.envoyerEvenement(salon: salon, type: "m.room.message", contenu: contenu)
            afficherEnvoye(c, eid, apercu, type: type, media: vocal ? "\(mxc)#\(mime)" : "\(mxc)#\(mime)#\(nom)", duree: dureeMs.map { Double($0) / 1000 })
            return nil
        } catch { return error.localizedDescription }
    }

    /// Le message envoyé s'affiche tout de suite (même clé que l'écho du serveur : pas de doublon).
    private func afficherEnvoye(_ c: Conversation, _ eid: String, _ texte: String, type: String = "texte", media: String? = nil, duree: Double? = nil, extra: String? = nil) {
        if !eid.isEmpty {
            archive.enregistrerMessages([Message(cle: "\(c.source.rawValue):\(eid)", conv: c.cle, date: maintenantMs(), deMoi: true, auteur: "Vous",
                                                 texte: texte, type: type, media: media, duree: duree, extra: extra)])
            recharger()
        }
        let n = conversations.first { $0.cle == c.cle } ?? c
        majEtat(c.cle) { var e = $0; e.traitee = max(n.derniere, c.derniere); e.manuel = false; e.lue = max(n.derniere, c.derniere); e.forcee = 0; return e }
        garderBrouillon(c.cle, nil)
        Task { try? await Task.sleep(nanoseconds: 1_500_000_000); await actualiser(relancerSiOccupe: true) }
    }

    // MARK: Modifier, voter, réagir, supprimer

    private func delaiModification(_ s: Source) -> Int64? {
        switch s { case .element: return Int64.max / 2; case .whatsapp: return 15 * 60_000; case .signal: return 24 * 3_600_000; case .telegram: return 48 * 3_600_000; default: return nil }
    }
    func modifiable(_ m: Message, _ c: Conversation) -> Bool {
        guard let d = delaiModification(c.source) else { return false }
        return m.deMoi && m.type == "texte" && (c.source == .element ? cfg.relaisConfigure : cfg.matrixConfigure) && m.evenement != nil && maintenantMs() - m.date < d
    }
    func modifier(_ m: Message, _ texte: String, _ c: Conversation) async -> String? {
        let t = texte.trimmingCharacters(in: .whitespacesAndNewlines)
        if t.isEmpty { return "message vide" }
        if t == m.texte { return nil }
        guard modifiable(m, c), let eid = m.evenement else { return "ce message ne peut plus être modifié" }
        do {
            if c.source == .element { try await Relais(cfg).modifier(salon: c.jid, evenement: eid, texte: t, html: MiseEnForme.htmlPour(t, .element)) }
            else {
                guard let salon = await salonPourEnvoi(c) else { return "discussion introuvable sur le serveur" }
                _ = try await Matrix(cfg).modifier(salon: salon, evenement: eid, texte: t, formater: MiseEnForme.possible(c.source))
            }
            let html = MiseEnForme.htmlPour(t, c.source)
            var n = m
            n.texte = html != nil ? MiseEnForme.texteSimple(t) : t
            n.extra = Extra.avec(Extra.avec(m.extra, "html", html), "modifie", true)
            archive.enregistrerMessages([n])
            recharger()
            return nil
        } catch { return error.localizedDescription }
    }

    func votePossible(_ c: Conversation) -> Bool { cfg.matrixConfigure && ![.element, .teams, .sms].contains(c.source) }
    func voter(_ m: Message, _ c: Conversation, _ choix: [String]) async -> String? {
        guard let s = m.sondage, votePossible(c), let eid = m.evenement else { return "vote impossible" }
        do {
            guard let salon = await salonPourEnvoi(c) else { return "discussion introuvable sur le serveur" }
            let v = try await Matrix(cfg).voter(salon: salon, sondage: eid, choix: choix, format: s.format)
            archive.enregistrerVotes([Vote(cle: "\(c.source.rawValue):\(v.nonVide ?? "local-\(maintenantMs())")", sondage: m.cle, conv: c.cle, auteur: "Vous", deMoi: true, choix: choix, date: maintenantMs())])
            version += 1
            return nil
        } catch { return error.localizedDescription }
    }

    func reactionTransmissible(_ m: Message, _ c: Conversation) -> Bool {
        cfg.envoyerReactions && c.source != .teams && m.evenement != nil && (c.source == .element ? cfg.relaisConfigure : salonDe(c) != nil)
    }

    /// Réactions déjà posées dans une conversation (lecture seule, quelques pages d'événements m.reaction).
    func recupererReactions(_ c: Conversation) async -> Bool {
        guard cfg.matrixConfigure, c.source != .element, c.source != .teams, let salon = salonDe(c) else { return false }
        let m = Matrix(cfg)
        guard (try? await m.connecter()) != nil else { return false }
        let noms = (try? await m.membres(salon)) ?? [:]
        let moi = Set([cfg.matrixUtilisateur, cfg.moiFantome, MemoirePonts.partagee.moiDetecte(Pont.pour(c.source)) ?? ""].filter { !$0.isEmpty })
        let filtre = Http.enc(#"{"types":["m.reaction"]}"#)
        var lot: [Reaction] = [], retirees: [String] = []
        var depuisJeton: String? = nil
        for _ in 0..<4 {
            var chemin = "/_matrix/client/v3/rooms/\(Http.enc(salon))/messages?dir=b&limit=500&filter=\(filtre)"
            if let depuisJeton { chemin += "&from=\(Http.enc(depuisJeton))" }
            guard let rep = try? await m.get(chemin, delaiMs: 20_000) else { break }
            let evs = rep.objets("chunk")
            for e in evs {
                guard let eid = e.s("event_id").nonVide else { continue }
                guard let rel = e.o("content")?.o("m.relates_to") else { retirees.append("\(c.source.rawValue):\(eid)"); continue }
                guard rel.s("rel_type") == "m.annotation", let cible = rel.s("event_id").nonVide, let k = rel.s("key").nonVide else { continue }
                let exp = e.s("sender")
                let deMoi = moi.contains(exp)
                lot.append(Reaction(cle: "\(c.source.rawValue):\(eid)", cible: "\(c.source.rawValue):\(cible)", conv: c.cle, emoji: k,
                                    auteur: deMoi ? "Vous" : (noms[exp]?.replacingOccurrences(of: " (WA)", with: "").trimmingCharacters(in: .whitespaces) ?? "Quelqu'un"), deMoi: deMoi))
            }
            guard let fin = rep.s("end").nonVide, !evs.isEmpty else { break }
            depuisJeton = fin
        }
        let avant = archive.reactions(c.cle)
        archive.enregistrerReactions(lot)
        retirees.forEach { archive.oublierReactionCle($0) }
        return archive.reactions(c.cle) != avant
    }

    /// Pose (emoji) ou retire (nil) votre réaction. Renvoie nil si tout va bien, sinon l'erreur.
    func reagir(_ m: Message, _ c: Conversation, _ emoji: String?) async -> String? {
        do {
            let avant = archive.maReaction(m.cle)
            if let id = avant?.idEnvoi, let salon = avant?.salon {
                if c.source == .element { try await Relais(cfg).retirerReaction(salon: salon, idReaction: id) }
                else { try await Matrix(cfg).rediger(salon: salon, evenement: id) }
                archive.oublierReaction(idEvenement: id)
            }
            if emoji == nil {
                let miennes = (archive.reactions(c.cle)[m.cle] ?? []).filter { $0.deMoi && $0.cle.apresPremier(":").hasPrefix("$") && !$0.cle.hasSuffix("#reaction") }
                let visee = (avant?.emoji ?? miennes.first?.emoji).map(cleEmoji)
                if let salonM = salonDe(c) {
                    for r in miennes where cleEmoji(r.emoji) == visee {
                        let ev = r.cle.apresPremier(":")
                        if c.source == .element { try await Relais(cfg).retirerReaction(salon: salonM, idReaction: ev) }
                        else { try await Matrix(cfg).rediger(salon: salonM, evenement: ev) }
                        archive.oublierReactionCle(r.cle)
                    }
                }
                archive.definirMaReaction(m.cle, nil)
            } else if let emoji {
                var salon: String? = nil, id: String? = nil
                if reactionTransmissible(m, c), let s = salonDe(c), let eid = m.evenement {
                    salon = s
                    id = (c.source == .element ? try await Relais(cfg).reagir(salon: s, evenement: eid, emoji: emoji)
                          : try await Matrix(cfg).reagir(salon: s, cible: eid, emoji: emoji)).nonVide
                }
                archive.definirMaReaction(m.cle, MaReaction(cible: m.cle, conv: c.cle, emoji: emoji, salon: salon, idEnvoi: id))
            }
            mesReactions = archive.datesMesReactions()
            version += 1
            return nil
        } catch { return error.localizedDescription }
    }

    /// Supprime des messages DE MESSAGERIE seulement (rien n'est supprimé sur les messageries).
    func supprimerLocalement(_ cles: [String]) { archive.effacerMessages(cles); recharger() }

    func supprimablePourTous(_ m: Message, _ c: Conversation) -> Bool {
        m.deMoi && c.source != .teams && c.source != .sms && m.evenement != nil && (c.source == .element ? cfg.relaisConfigure : cfg.matrixConfigure)
    }

    /// Supprime VOS messages pour tout le monde — UNIQUEMENT après confirmation. Renvoie (supprimés, erreur).
    func supprimerPourTous(_ messages: [Message], _ c: Conversation) async -> (Int, String?) {
        var n = 0, err: String? = nil, faits: [String] = []
        let salon = c.source == .element ? c.jid : await salonPourEnvoi(c)
        for m in messages where supprimablePourTous(m, c) {
            guard let eid = m.evenement else { continue }
            do {
                guard let salon else { throw ErreurSimple("discussion introuvable sur le serveur") }
                if c.source == .element { try await Relais(cfg).supprimer(salon: salon, evenement: eid) }
                else { try await Matrix(cfg).rediger(salon: salon, evenement: eid, raison: "Supprimé par l'expéditeur") }
                faits.append(m.cle); n += 1
            } catch { err = error.localizedDescription }
        }
        archive.effacerMessages(faits)
        recharger()
        return (n, err)
    }

    func supprimerConversation(_ c: Conversation) {
        archive.effacerConversation(c.cle, jusqua: max(c.derniere, maintenantMs()))
        recharger()
    }

    /// Transfère des messages (texte renvoyé, pièce jointe reprise du serveur) — après confirmation.
    func transferer(_ messages: [Message], vers: Conversation) async -> (Int, String?) {
        var faits = 0, erreur: String? = nil
        for m in messages.sorted(by: { $0.date < $1.date }) {
            let ref = m.partiesMedia
            if ["image", "video", "fichier", "audio"].contains(m.type), let mxc = ref.first, mxc.hasPrefix("mxc://") {
                guard vers.source != .element, let salon = await salonPourEnvoi(vers) else { erreur = "pièce jointe non transférable vers \(vers.source.libelle)"; continue }
                var info: J = ["mimetype": m.mime]
                if let d = m.duree { info["duration"] = Int64(d * 1000) }
                let nom = m.nomFichier ?? (m.type == "image" ? "photo" : m.type == "video" ? "video" : m.type == "audio" ? "vocal" : "fichier")
                let contenu: J = ["msgtype": m.type == "image" ? "m.image" : m.type == "video" ? "m.video" : m.type == "audio" ? "m.audio" : "m.file", "body": nom, "url": mxc, "info": info]
                do {
                    let eid = try await Matrix(cfg).envoyerEvenement(salon: salon, type: "m.room.message", contenu: contenu)
                    afficherEnvoye(vers, eid, m.texte, type: m.type, media: m.media, duree: m.duree); faits += 1
                } catch { erreur = error.localizedDescription }
            } else if !m.texte.trimmingCharacters(in: .whitespaces).isEmpty && m.type != "audio" {
                if let e = await envoyer(m.texte, vers) { erreur = e } else { faits += 1 }
            } else { erreur = "certains messages ne peuvent pas être transférés" }
        }
        return (faits, erreur)
    }

    // MARK: Groupes

    enum Nature { case discussion, groupe, canal }
    func natureConnue(_ c: Conversation) -> Nature? {
        if let n = natures[c.cle] { return n }
        if c.estStatuts { return .discussion }
        if c.source == .element || c.source == .teams { return c.estGroupe ? .groupe : .discussion }
        return nil
    }
    func nature(_ c: Conversation) async -> Nature {
        if let n = natureConnue(c) { return n }
        let repli: Nature = c.estGroupe ? .groupe : .discussion
        guard cfg.matrixConfigure, let salon = await salonPourEnvoi(c), let info = try? await Matrix(cfg).natureSalon(salon, moi: cfg.matrixUtilisateur) else { return repli }
        let n: Nature = !info.peutEcrire ? .canal : c.estGroupe ? .groupe : (info.type == nil || info.type == "dm") ? .discussion : .groupe
        natures[c.cle] = n
        return n
    }
    func peutQuitter(_ c: Conversation, _ n: Nature?) -> Bool {
        guard n == .groupe || n == .canal else { return false }
        switch c.source { case .teams: return false; case .element: return cfg.relaisConfigure; default: return cfg.matrixConfigure && !c.estStatuts }
    }
    func quitterGroupe(_ c: Conversation) async -> String? {
        let n = await nature(c)
        guard peutQuitter(c, n) else { return "impossible de quitter depuis Messagerie" }
        do {
            if c.source == .element { try await Relais(cfg).quitter(c.jid) }
            else { guard let s = await salonPourEnvoi(c) else { return "introuvable sur le serveur" }; try await Matrix(cfg).quitter(s) }
            if !estArchivee(c) { basculerArchive(c) }
            return nil
        } catch { return error.localizedDescription }
    }
    func groupesGerables(_ s: Source) -> Bool { cfg.matrixConfigure && [.whatsapp, .signal, .telegram].contains(s) }
    func renommerGroupe(_ c: Conversation, _ nom: String) async -> String? {
        guard let s = await salonPourEnvoi(c) else { return "introuvable sur le serveur" }
        do { try await Matrix(cfg).renommer(s, nom); return nil } catch { return error.localizedDescription }
    }

    /// Fantôme (compte de la passerelle) du contact d'une discussion à deux.
    private func fantomeDe(_ m: Matrix, _ dm: Conversation) async -> String? {
        guard let salon = await salonPourEnvoi(dm), let membres = try? await m.membres(salon) else { return nil }
        let p = Pont.pour(dm.source)
        let moi = Set([cfg.matrixUtilisateur, cfg.moiFantome, MemoirePonts.partagee.moiDetecte(p) ?? ""].filter { !$0.isEmpty })
        return membres.keys.sorted().first { $0.hasPrefix(p.prefixe) && !moi.contains($0) && !$0.contains("bot:") }
    }

    /// Crée un groupe WhatsApp, Signal ou Telegram par la passerelle (après confirmation de l'utilisateur).
    /// Renvoie (clé de la conversation si elle est déjà visible, message à afficher).
    func creerGroupe(_ s: Source, nom: String, contacts: [Conversation]) async -> (String?, String) {
        guard groupesGerables(s) else { return (nil, "impossible pour \(s.libelle)") }
        let m = Matrix(cfg)
        do {
            try await m.connecter()
            var fantomes: [String] = []
            for c in contacts { if let f = await fantomeDe(m, c) { fantomes.append(f) } }
            guard !fantomes.isEmpty else { return (nil, "aucun contact trouvé sur la passerelle") }
            guard let rg = await salonRobot(m, s) else { return (nil, "robot de la passerelle \(s.libelle) introuvable") }
            let salon = try await m.creerSalon(nom: nom.trimmingCharacters(in: .whitespaces), invites: fantomes + [rg.0])
            try? await Task.sleep(nanoseconds: 4_000_000_000)   // le temps que le robot et les contacts rejoignent le salon
            let prefixe = s == .whatsapp ? "!wa" : s == .signal ? "!signal" : "!tg"
            _ = try await m.envoyerEvenement(salon: salon, type: "m.room.message", contenu: ["msgtype": "m.text", "body": "\(prefixe) create"])
            try? await m.rejoindre(salon)
            for _ in 0..<6 {
                await actualiser(relancerSiOccupe: true)
                let jid = s == .whatsapp ? salonsWhatsApp.first(where: { $0.value == salon })?.key : salon
                if let c = conversations.first(where: { $0.source == s && $0.jid == jid }) { return (c.cle, "Groupe créé") }
                if s == .whatsapp, let corr = try? await Relais(cfg).salonsWhatsApp(), !corr.isEmpty { memoriserSalonsWhatsApp(corr) }
                try? await Task.sleep(nanoseconds: 2_500_000_000)
            }
            return (nil, "Groupe créé : il apparaîtra dans la liste après le premier message")
        } catch { return (nil, error.localizedDescription) }
    }

    struct Membre: Identifiable, Hashable { let id: String; let nom: String }
    func membresGroupe(_ c: Conversation) async -> [Membre]? {
        guard c.source != .teams else { return nil }
        if c.source == .element { return nil }
        guard let s = await salonPourEnvoi(c), let m = try? await Matrix(cfg).membres(s) else { return nil }
        let moi = Set([cfg.matrixUtilisateur, cfg.moiFantome, MemoirePonts.partagee.moiDetecte(Pont.pour(c.source)) ?? ""])
        return m.filter { !moi.contains($0.key) && !$0.key.contains("bot:") }
            .map { Membre(id: $0.key, nom: $0.value.replacingOccurrences(of: " (WA)", with: "")) }.sorted { $0.nom < $1.nom }
    }

    // MARK: Fiche contact unifiée (même personne sur plusieurs messageries ; tout reste sur l'iPhone)

    /// Repères d'une personne : nom simplifié (mots triés) et 9 derniers chiffres du numéro ; ou le lien choisi à la main.
    private func reperes(_ c: Conversation, _ liens: [String: String]) -> Set<String> {
        if let l = liens[c.cle] { return [l] }
        var r = Set<String>()
        let n = c.nom.trimmingCharacters(in: .whitespaces)
        if Carnet.estNumero(n) { r.insert("tel:" + String(n.filter(\.isNumber).suffix(9))) }
        else {
            let mots = n.sansAccents.components(separatedBy: CharacterSet.alphanumerics.inverted).filter { $0.count >= 2 }.sorted()
            let cle = mots.joined(separator: " ")
            if cle.count >= 4 && (mots.count >= 2 || cle.count >= 5) { r.insert("nom:" + cle) }
        }
        let chiffres = c.jid.avantPremier("@")
        if c.source == .whatsapp && chiffres.count >= 8 && chiffres.allSatisfy(\.isNumber) { r.insert("tel:" + String(chiffres.suffix(9))) }
        return r
    }

    /// Autres discussions à deux avec la même personne, sur d'autres messageries ou comptes (les plus récentes d'abord).
    func autresComptes(_ c: Conversation) -> [Conversation] {
        guard !c.estGroupe, !c.estStatuts else { return [] }
        let liens = cfg.liensContacts
        let miens = reperes(c, liens)
        guard !miens.isEmpty else { return [] }
        return conversations.filter { $0.cle != c.cle && !$0.estGroupe && !$0.estStatuts && !reperes($0, liens).isDisjoint(with: miens) }
            .sorted { $0.derniere > $1.derniere }
    }

    /// Sépare une conversation de la fiche (ce n'est pas la même personne).
    func separerContact(_ c: Conversation) {
        var l = cfg.liensContacts
        l[c.cle] = "seul:" + c.cle
        cfg.liensContacts = l
        version += 1
    }

    /// Relie deux conversations à la même personne (choix manuel).
    func lierContacts(_ a: Conversation, _ b: Conversation) {
        var l = cfg.liensContacts
        let personne = l[b.cle].flatMap { $0.hasPrefix("seul:") ? nil : $0 } ?? l[a.cle].flatMap { $0.hasPrefix("seul:") ? nil : $0 } ?? ("lien:" + b.cle)
        for x in [a, b] + autresComptes(a) + autresComptes(b) { l[x.cle] = personne }
        cfg.liensContacts = l
        version += 1
    }

    // MARK: Présence des contacts (lecture seule : Element, par le relais)

    var presences: [String: String] = [:]
    @ObservationIgnored private var dernieresPresences: Date = .distantPast

    func actualiserPresences() async {
        guard cfg.relaisConfigure, Date().timeIntervalSince(dernieresPresences) > 110 else { return }
        dernieresPresences = Date()
        guard let p = try? await Relais(cfg).presences() else { return }
        var r: [String: String] = [:]
        for c in conversations where c.source == .element && !c.estGroupe {
            if let v = p[c.jid], v == "online" || v == "unavailable" { r[c.cle] = v }
        }
        if r != presences { presences = r }
    }

    // MARK: Informations du salon (lecture seule) : messages épinglés, messages éphémères

    struct InfosSalon: Equatable { let epingles: [String]; let ephemereMs: Int64?; let apresLecture: Bool }

    func infosSalon(_ c: Conversation) async -> InfosSalon? {
        guard cfg.matrixConfigure, c.source != .element, c.source != .teams, let salon = await salonPourEnvoi(c) else { return nil }
        let m = Matrix(cfg)
        let ep = (await m.etatSalon(salon, "m.room.pinned_events"))?.textes("pinned").map { c.source.rawValue + ":" + $0 } ?? []
        let minuterie = await m.etatSalon(salon, "com.beeper.disappearing_timer")
        let duree = minuterie?.l("timer") ?? 0
        return InfosSalon(epingles: ep, ephemereMs: duree > 0 ? duree : nil, apresLecture: minuterie?.s("type") == "after_read")
    }

    // MARK: Messages programmés (écrits par vous, envoyés par l'appli à l'heure choisie)

    var versionProgrammes = 0
    private var envoiProgrammesEnCours = false

    func programmer(_ c: Conversation, _ texte: String, quand: Date) {
        let p = Archive.Programme(id: UUID().uuidString, conv: c.cle, texte: texte.trimmingCharacters(in: .whitespacesAndNewlines),
                                  quand: Int64(quand.timeIntervalSince1970 * 1000), erreur: nil)
        archive.programmer(p)
        versionProgrammes += 1
        // iOS ne réveille pas l'appli à l'heure exacte : un rappel 2 min après l'heure prévue permet de l'ouvrir
        // pour qu'elle envoie le message (le rappel est retiré dès que l'envoi est fait).
        Notifications.rappelProgramme(id: p.id, conv: c.cle, nom: nom(c), texte: p.texte, quand: quand.addingTimeInterval(120))
        Delegue.planifierActualisation(au: quand)
    }

    func annulerProgramme(_ id: String) {
        archive.oublierProgramme(id)
        Notifications.retirerRappel(id)
        versionProgrammes += 1
    }

    /// Envoie les messages programmés dont l'heure est passée (appli ouverte ou actualisation de fond).
    func envoyerProgrammesEchus() async {
        guard !envoiProgrammesEnCours else { return }
        envoiProgrammesEnCours = true
        defer { envoiProgrammesEnCours = false }
        let maintenant = maintenantMs()
        for p in archive.programmes() where p.quand <= maintenant && p.erreur == nil {
            guard let c = conversation(p.conv) else { archive.oublierProgramme(p.id); Notifications.retirerRappel(p.id); continue }
            let err = await envoyer(p.texte, c)
            Notifications.retirerRappel(p.id)
            if let err {
                archive.programmer(Archive.Programme(id: p.id, conv: p.conv, texte: p.texte, quand: p.quand, erreur: err))
                Notifications.envoyer(id: "prog-echec" + p.id, titre: "Message programmé non envoyé", texte: "\(nom(c)) : \(err)", cle: c.cle, silencieux: false)
            } else {
                archive.oublierProgramme(p.id)
            }
            versionProgrammes += 1
        }
    }

    /// Réessaie un message programmé qui a échoué (sur appui de l'utilisateur).
    func reessayerProgramme(_ p: Archive.Programme) {
        archive.programmer(Archive.Programme(id: p.id, conv: p.conv, texte: p.texte, quand: maintenantMs(), erreur: nil))
        versionProgrammes += 1
        Task { await envoyerProgrammesEchus() }
    }

    // MARK: Nouvelle discussion

    let sourcesNouvelleDiscussion: [Source] = [.whatsapp, .signal, .sms, .telegram]

    func chercherElement(_ q: String) async -> [Relais.Personne] {
        guard cfg.relaisConfigure, q.trimmingCharacters(in: .whitespaces).count >= 2 else { return [] }
        return (try? await Relais(cfg).annuaire(q.trimmingCharacters(in: .whitespaces))) ?? []
    }

    /// Ouvre (ou crée) la discussion Element à deux avec cette personne. Aucun message n'est envoyé.
    func nouvelleDiscussionElement(_ p: Relais.Personne) async -> (String?, String) {
        do {
            let (salon, nom) = try await Relais(cfg).discussion(utilisateur: p.id)
            let cle = cleConv(.element, salon)
            if !conversations.contains(where: { $0.cle == cle }) {
                discussionsVides[cle] = Conversation(cle: cle, source: .element, jid: salon, nom: nom, estGroupe: false, derniere: maintenantMs(), messages: [])
                recharger()
            }
            return (cle, "Discussion ouverte")
        } catch { return (nil, error.localizedDescription) }
    }

    /// Salon de gestion du robot d'une passerelle (trouvé par m.direct) : (robot, salon).
    func salonRobot(_ m: Matrix, _ s: Source) async -> (String, String)? {
        let nom = Pont.pour(s).prefixe.trimmingCharacters(in: CharacterSet(charactersIn: "@_"))
        guard let direct = try? await m.get("/_matrix/client/v3/user/\(Http.enc(cfg.matrixUtilisateur))/account_data/m.direct") else { return nil }
        guard let robot = direct.keys.first(where: { k in
            let local = k.dropFirst().description.avantPremier(":").lowercased()
            return local.hasPrefix(nom) && local.hasSuffix("bot")
        }), let salon = direct.textes(robot).first else { return nil }
        return (robot, salon)
    }

    /// Envoie une commande au robot de VOTRE serveur (rien n'est envoyé au contact) et attend sa réponse.
    private func commandeRobot(_ m: Matrix, _ s: Source, _ commande: String) async -> (salon: String?, texte: String?)? {
        guard let rg = await salonRobot(m, s) else { return nil }
        let (robot, gestion) = rg
        let depuis = maintenantMs()
        guard (try? await m.envoyerEvenement(salon: gestion, type: "m.room.message", contenu: ["msgtype": "m.text", "body": commande])) != nil else { return nil }
        for _ in 0..<15 {
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            guard let r = try? await m.get("/_matrix/client/v3/rooms/\(Http.enc(gestion))/messages?dir=b&limit=10"),
                  let ev = r.objets("chunk").first(where: { $0.s("sender") == robot && $0.s("type") == "m.room.message" && $0.l("origin_server_ts") >= depuis - 5_000 }) else { continue }
            let ct = ev.o("content")
            let tout = (ct?.s("body") ?? "") + " " + (ct?.s("formatted_body") ?? "")
            let dec = tout.removingPercentEncoding ?? tout
            let salon = NSRegularExpression(#"![A-Za-z0-9._=\-]+:[A-Za-z0-9.\-]+(:\d+)?"#).premier(dec)?[0]
            return (salon, ct?.s("body"))
        }
        return (nil, nil)
    }

    /// Démarre une discussion par la passerelle (numéro +33…, ou @nom Telegram).
    func nouvelleDiscussion(_ s: Source, _ ident: String) async -> (String?, String) {
        guard cfg.matrixConfigure, sourcesNouvelleDiscussion.contains(s) else { return (nil, "impossible pour \(s.libelle)") }
        let m = Matrix(cfg)
        do { try await m.connecter() } catch { return (nil, error.localizedDescription) }
        guard let r = await commandeRobot(m, s, "start-chat " + ident.trimmingCharacters(in: .whitespaces)) else { return (nil, "robot de la passerelle \(s.libelle) introuvable") }
        guard let id = r.salon else {
            let l = r.texte?.components(separatedBy: "\n").first { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
            return (nil, l.map { "Réponse de la passerelle : \($0.prefix(200))" } ?? "pas de réponse de la passerelle \(s.libelle)")
        }
        try? await m.rejoindre(id)
        for _ in 0..<6 {
            await actualiser(relancerSiOccupe: true)
            let jid = s == .whatsapp ? salonsWhatsApp.first(where: { $0.value == id })?.key : id
            if let c = conversations.first(where: { $0.source == s && $0.jid == jid }) { return (c.cle, "Discussion ouverte") }
            try? await Task.sleep(nanoseconds: 2_500_000_000)
        }
        return (nil, "Discussion créée : elle apparaîtra dans la liste après votre premier message ou à la prochaine synchronisation")
    }

    // MARK: Invitations Element

    private func rafraichirInvitations() async {
        guard let liste = try? await Relais(cfg).invitations() else { return }
        invitations = liste.sorted { $0.ts > $1.ts }
        let dejaVues = archive.curseur("element.invitations")
        let vues = Set((dejaVues ?? "").components(separatedBy: "\n"))
        if dejaVues != nil {
            for inv in liste where !vues.contains(inv.salon) {
                Notifications.envoyer(id: "invitation" + inv.salon, titre: inv.estGroupe ? "Invitation : \(inv.nom)" : "Nouvelle discussion Element",
                                      texte: "\(inv.parNom) vous invite" + (inv.estGroupe ? " à rejoindre ce groupe" : " à discuter"), cle: nil, silencieux: cfg.enSilence())
            }
        }
        archive.definirCurseur("element.invitations", liste.isEmpty ? "-" : liste.map(\.salon).joined(separator: "\n"))
    }

    func accepterInvitation(_ inv: Relais.Invitation) async -> (String?, String) {
        do {
            let nom = try await Relais(cfg).accepterInvitation(inv.salon).nonVide ?? inv.nom
            invitations.removeAll { $0.salon == inv.salon }
            let cle = cleConv(.element, inv.salon)
            if !conversations.contains(where: { $0.cle == cle }) {
                discussionsVides[cle] = Conversation(cle: cle, source: .element, jid: inv.salon, nom: nom, estGroupe: inv.estGroupe, derniere: maintenantMs(), messages: [])
                recharger()
            }
            Task { try? await Task.sleep(nanoseconds: 2_000_000_000); await actualiser(relancerSiOccupe: true) }
            return (cle, "Vous avez rejoint « \(nom) »")
        } catch { return (nil, error.localizedDescription) }
    }
    func refuserInvitation(_ inv: Relais.Invitation) async -> String? {
        do { try await Relais(cfg).refuserInvitation(inv.salon); invitations.removeAll { $0.salon == inv.salon }; return nil }
        catch { return error.localizedDescription }
    }
    func inviterElement(_ c: Conversation, _ p: Relais.Personne) async -> String? {
        guard c.source == .element else { return "impossible pour \(c.source.libelle)" }
        do { try await Relais(cfg).inviter(salon: c.jid, utilisateur: p.id); return nil } catch { return error.localizedDescription }
    }

    // MARK: Présence (seulement le statut choisi)

    func definirPresence(_ etat: String) async -> String? {
        cfg.presence = etat
        cfg.presenceElement = etat
        var erreurs: [String] = []
        if cfg.matrixConfigure { do { try await Matrix(cfg).definirPresence(etat) } catch { erreurs.append("serveur : \(error.localizedDescription)") } }
        if cfg.relaisConfigure { do { try await Relais(cfg).presence(etat) } catch { erreurs.append("Element : \(error.localizedDescription)") } }
        return erreurs.isEmpty ? nil : erreurs.joined(separator: " ; ")
    }

    // MARK: Médias

    /// Fichier local d'un média (téléchargé une fois, puis gardé en cache).
    nonisolated func fichierMedia(_ m: Message) async throws -> URL {
        guard let ref = m.partiesMedia.first else { throw ErreurSimple("média absent") }
        let url = Medias.emplacement(ref: ref, mime: m.mime, nom: m.nomFichier, type: m.type)
        if FileManager.default.fileExists(atPath: url.path) { return url }
        let cfg = await self.cfg
        let donnees: Data
        if ref.hasPrefix("mxc://") { donnees = try await Matrix(cfg).media(ref) }
        else if ref.hasPrefix("element:") { donnees = try await Relais(cfg).media(String(ref.dropFirst(8))) }
        else { throw ErreurSimple("média introuvable") }
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try donnees.write(to: url, options: .atomic)
        return url
    }

    /// Miniature mxc (vignette vidéo, photo de contact), mise en cache.
    nonisolated func miniature(_ mxc: String, taille: Int = 128) async -> URL? {
        let url = Medias.emplacement(ref: mxc + "@\(taille)", mime: "image/jpeg", nom: nil, type: "image")
        if FileManager.default.fileExists(atPath: url.path) { return url }
        let cfg = await self.cfg
        guard let d = try? await Matrix(cfg).miniature(mxc, taille: taille) else { return nil }
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? d.write(to: url, options: .atomic)
        return url
    }

    func avatar(_ c: Conversation) -> String? { archive.avatar(c.cle) }

    // MARK: Transcription des vocaux (sur l'iPhone)

    func transcrire(_ m: Message) {
        guard transcriptions[m.cle] == nil, !transcriptionsEnCours.contains(m.cle) else { return }
        transcriptionsEnCours.insert(m.cle)
        Task {
            defer { transcriptionsEnCours.remove(m.cle) }
            do {
                let f = try await fichierMedia(m)
                var t = try await Transcripteur.transcrire(f)
                if t.isEmpty { t = "(aucune parole reconnue)" }
                else if cfg.ollamaConfigure, let p = await Ollama(cfg: cfg).ponctuer(t) { t = p }
                transcriptions[m.cle] = t
                archive.enregistrerTranscription(m.cle, t)
            } catch {
                annonce = "Transcription impossible : \(error.localizedDescription)"
            }
        }
    }

    // MARK: Notifications (locales)

    /// Nouveaux messages depuis le passage précédent : notifications et transcriptions automatiques.
    private func nouveauxMessages(arrierePlan: Bool) {
        let maintenant = maintenantMs()
        let depuisVu = Int64(archive.curseur("vu.jusqua") ?? "")
        archive.definirCurseur("vu.jusqua", String(maintenant))
        let vus = Set((archive.curseur("vu.cles") ?? "").components(separatedBy: "\n"))
        let recents = conversations.flatMap { c in c.messages.filter { !$0.deMoi && $0.date > maintenant - 6 * 3_600_000 }.map { (c, $0) } }
        archive.definirCurseur("vu.cles", recents.suffix(3000).map { $0.1.cle }.joined(separator: "\n"))
        // Vos messages envoyés ailleurs : la conversation est lue jusque-là
        for c in conversations {
            if let d = c.messages.last(where: \.deMoi)?.date, d > etat(c).lue { majEtat(c.cle, partager: false) { var e = $0; e.lue = max(e.lue, d); return e } }
        }
        if cfg.transcriptionAuto && Transcripteur.autorise {
            for (_, m) in recents where m.type == "audio" && transcriptions[m.cle] == nil && !vus.contains(m.cle) { transcrire(m) }
        }
        guard let depuisVu else { return }
        let nouveaux = recents.filter { (c, m) in !vus.contains(m.cle) && (m.date > depuisVu || !vus.isEmpty) && m.date > luJusqua(c) }
        if nouveaux.isEmpty || !cfg.notifications { return }
        let groupes = Dictionary(grouping: nouveaux, by: { $0.0.cle })
        for (_, l) in groupes {
            let c = l[0].0
            // Appel reçu (avis de la passerelle, moins de 2 min) : notification qui ouvre l'appli officielle pour répondre
            if let appel = l.map(\.1).last(where: { $0.type == "appel" }), maintenant - appel.date < 120_000,
               !etat(c).sourdine, !(vacances && estPro(c)), !estSpam(c), let u = c.source.appliOfficielle {
                Notifications.appel(id: "appel" + appel.cle, titre: "Appel \(c.source.rawValue) : \(nom(c))", texte: "Touchez pour répondre dans \(c.source.rawValue).", appli: u, cle: c.cle)
                continue
            }
            if (premierPlan && !arrierePlan) || c.cle == convOuverte { continue }
            if cfg.notif(c.source) != "tous" || etat(c).sourdine || c.estStatuts { continue }
            if vacances && estPro(c) { continue }
            if estSpam(c) { continue }
            let msgs = l.map(\.1).sorted { $0.date < $1.date }
            let dernier = msgs.last!
            let texte = cfg.notifApercu == 1 ? "Nouveau message" :
                (dernier.type == "audio" ? (transcriptions[dernier.cle].map { "🎤 « \($0) »" } ?? dernier.texteUtile) : dernier.texteUtile)
            Notifications.envoyer(id: c.cle, titre: nom(c), sousTitre: c.estGroupe ? dernier.auteur + " · " + libelleSource(c) : libelleSource(c),
                                  texte: msgs.count > 1 ? "\(msgs.count) nouveaux messages · " + texte : texte, cle: c.cle, silencieux: cfg.enSilence(),
                                  pastille: nombreMessagesNonLus(nil))
        }
    }

    private func notifierSiBesoin(_ c: Conversation) {
        let ec = etat(c)
        guard cfg.notifications, cfg.notif(c.source) != "aucun", !ec.sourdine, aTraiter(c), ec.notifiee != c.derniere,
              !(vacances && estPro(c)), !estSpam(c), let s = synthese(c) else { return }
        majEtat(c.cle) { var e = $0; e.notifiee = c.derniere; return e }
        if premierPlan { return }
        Notifications.envoyer(id: c.cle, titre: nom(c), sousTitre: "\(c.source.rawValue) · réponse attendue", texte: s.resume, cle: c.cle, silencieux: cfg.enSilence())
    }

    func mettreAJourPastille() {
        Notifications.pastille(nombreMessagesNonLus(nil))
        publierPourWidget()
    }

    // MARK: Widget et menu Partager (groupe d'applis)

    @ObservationIgnored private var dernierInstantane: GroupeApp.Instantane?
    @ObservationIgnored private var dernieresRecentes: [GroupeApp.Recente] = []

    /// Compteurs pour le widget et conversations récentes pour le menu Partager (aucun message, aucun jeton).
    func publierPourWidget() {
        let parSource = Source.allCases.map { ($0, nombreMessagesNonLus($0)) }.filter { $0.1 > 0 }.sorted { $0.1 > $1.1 }
            .map { GroupeApp.Instantane.Source(nom: $0.0.rawValue, n: $0.1, couleur: $0.0.couleurHex) }
        var i = GroupeApp.Instantane(total: nombreMessagesNonLus(nil), parSource: parSource, maj: Date())
        if let d = dernierInstantane, d.total == i.total, d.parSource == i.parSource { i.maj = d.maj } else {
            GroupeApp.ecrireInstantane(i)
            dernierInstantane = i
            WidgetCenter.shared.reloadAllTimelines()
        }
        let recentes = conversations.filter { $0.source != .teams && !$0.estStatuts && !estSpam($0) && !estArchivee($0) }.prefix(8)
            .map { GroupeApp.Recente(cle: $0.cle, nom: nom($0), source: libelleSource($0), couleur: $0.source.couleurHex) }
        if Array(recentes) != dernieresRecentes { GroupeApp.ecrireRecentes(Array(recentes)); dernieresRecentes = Array(recentes) }
    }

    /// Fichiers reçus par le menu Partager, par conversation (pris un par un par la saisie).
    var fichiersPartages: [String: [URL]] = [:]
    /// Dossier de la liste demandé de l'extérieur (widget → « Non lues »).
    var dossierDemande: String?
    /// Partage sans conversation choisie : l'utilisateur la choisit dans l'appli.
    var partageSansConversation: GroupeApp.PartageEnAttente?

    /// Reprend le partage déposé par l'extension ; renvoie la conversation à ouvrir.
    func reprendrePartage() -> String? {
        guard let p = GroupeApp.reprendrePartage(), Date().timeIntervalSince(p.date) < 3600 else { return nil }
        guard let cle = p.conv else { partageSansConversation = p; return nil }
        appliquerPartage(p, a: cle)
        return cle
    }

    func appliquerPartage(_ p: GroupeApp.PartageEnAttente, a cle: String) {
        if !p.texte.isEmpty {
            let b = brouillon(cle)
            garderBrouillon(cle, b.isEmpty ? p.texte : b + "\n" + p.texte)
        }
        if let d = GroupeApp.dossierPartages { fichiersPartages[cle, default: []] += p.fichiers.map { d.appendingPathComponent($0) } }
    }

    func prendreFichierPartage(_ cle: String) -> URL? {
        guard var l = fichiersPartages[cle], !l.isEmpty else { return nil }
        let u = l.removeFirst()
        fichiersPartages[cle] = l.isEmpty ? nil : l
        return u
    }

    // MARK: Réinitialisation

    func toutEffacer() {
        auRepos()
        archive.toutEffacer()
        brouillons = [:]; datesBrouillons = [:]; transcriptions = [:]; lecteurs = [:]
        recharger()
    }
}

import XCTest
import AVFoundation
@testable import Messagerie

/// Tests du moteur, avec des données fictives uniquement.
final class MoteurTests: XCTestCase {

    private func fixture(_ nom: String, _ ext: String) throws -> URL {
        try XCTUnwrap(Bundle(for: MoteurTests.self).url(forResource: nom, withExtension: ext), "fixture \(nom).\(ext) absente")
    }

    // MARK: Vocaux reçus (Ogg Opus des passerelles)

    func testLectureVocalOggOpus() throws {
        let u = try fixture("vocal", "ogg")
        let copie = FileManager.default.temporaryDirectory.appendingPathComponent("essai-\(UUID().uuidString).ogg")
        try FileManager.default.copyItem(at: u, to: copie)
        let lisible = try Medias.versLisible(copie)
        XCTAssertEqual(lisible.pathExtension, "caf")
        let f = try AVAudioFile(forReading: lisible)
        XCTAssertEqual(Double(f.length) / f.processingFormat.sampleRate, 3, accuracy: 0.3, "durée du vocal décodé")
        let p = try AVAudioPlayer(contentsOf: lisible)
        XCTAssertEqual(p.duration, 3, accuracy: 0.3, "AVAudioPlayer lit le vocal")
        XCTAssertEqual(try Medias.versLisible(copie), lisible, "deuxième appel : fichier en cache")
    }

    func testNormalisationPourTranscription() throws {
        let u = try fixture("vocal", "ogg")
        let sortie = try Transcripteur.normaliser(u)
        let f = try AVAudioFile(forReading: sortie)
        XCTAssertEqual(f.processingFormat.sampleRate, 16_000)
        XCTAssertGreaterThan(f.length, 40_000)
    }

    // MARK: Mise en forme

    func testMiseEnFormeHtml() {
        XCTAssertEqual(MiseEnForme.htmlPour("bonjour", .whatsapp), nil)
        let h = MiseEnForme.htmlPour("un *mot* important", .telegram) ?? ""
        XCTAssertTrue(h.contains("<strong>mot</strong>") || h.contains("<b>mot</b>"), h)
        XCTAssertNil(MiseEnForme.htmlPour("un *mot*", .sms), "pas de mise en forme en SMS")
        let a = MiseEnForme.affichage("Le <strong>rendez-vous</strong> &amp; la suite")
        XCTAssertEqual(String(a.characters), "Le rendez-vous & la suite")
    }

    func testBoutonsMiseEnForme() {
        XCTAssertEqual(MiseEnForme.appliquer("", selection: nil, .gras), "**")
        XCTAssertTrue(MiseEnForme.actions(.sms).isEmpty)
        XCTAssertFalse(MiseEnForme.actions(.signal).isEmpty)
    }

    // MARK: Réactions iPhone reçues par SMS

    func testTapback() {
        XCTAssertEqual(Tapback.lire("A aimé « À demain »")?.emoji, "👍")
        XCTAssertEqual(Tapback.lire("Loved “See you”")?.emoji, "❤️")
        XCTAssertNil(Tapback.lire("On se voit demain ?"))
    }

    // MARK: Anti-spam

    func testSpamColis() {
        let m = Message(cle: "SMS:$1", conv: "SMS:!x", date: maintenantMs(), deMoi: false, auteur: "+33 7 00 00 00 00",
                        texte: "Votre colis est en attente. Reglez 1,99 EUR de frais sur http://colis-exemple.test/suivi avant 24h.")
        let c = Conversation(cle: "SMS:!x", source: .sms, jid: "!x", nom: "+33 7 00 00 00 00", estGroupe: false, derniere: m.date, messages: [m])
        XCTAssertTrue(Spam.partage.evaluer(c, connuCarnet: false).estSpam)
        let ami = Message(cle: "SMS:$2", conv: "SMS:!y", date: maintenantMs(), deMoi: false, auteur: "Camille", texte: "On déjeune samedi ?")
        let c2 = Conversation(cle: "SMS:!y", source: .sms, jid: "!y", nom: "Camille", estGroupe: false, derniere: ami.date, messages: [ami])
        XCTAssertFalse(Spam.partage.evaluer(c2, connuCarnet: false).estSpam)
    }

    // MARK: Configuration

    func testImportConfigurations() throws {
        let d = UserDefaults(suiteName: "test.config")!
        d.removePersistentDomain(forName: "test.config")
        let c = Config(defaults: d)
        let faits = try c.importerJson(#"{"matrix":{"adresses":["http://serveur.exemple:8008/"],"utilisateur":"@moi:exemple.test","jeton":"jeton-test"},"relais":{"adresses":"http://serveur.exemple:8787","jeton":"jeton-relais-test"},"ollama":{"adresses":"http://serveur.exemple:11434"}}"#)
        XCTAssertEqual(faits, ["serveur Matrix", "relais Element", "Ollama"])
        XCTAssertEqual(c.matrixUrls, "http://serveur.exemple:8008")
        XCTAssertTrue(c.matrixConfigure && c.relaisConfigure && c.ollamaConfigure)
        // Format client.json de l'app Mac
        let f2 = try c.importerJson(#"{"homeserver_url":"http://autre.exemple:8008","user_id":"@moi:exemple.test","access_token":"jeton-mac"}"#)
        XCTAssertEqual(f2, ["serveur Matrix"])
        XCTAssertEqual(c.matrixUrls, "http://autre.exemple:8008")
        XCTAssertThrowsError(try c.importerJson("pas du json"))
        // L'export ne contient que ce qui a été saisi
        XCTAssertTrue(c.exporterJson().contains("autre.exemple"))
        c.effacerConnexion()
        XCTAssertFalse(c.configure)
    }

    func testTeamsParDefautSurLeRelais() throws {
        let d = UserDefaults(suiteName: "test.teams")!
        d.removePersistentDomain(forName: "test.teams")
        let c = Config(defaults: d)
        c.relaisUrls = "http://serveur.exemple:8787"
        XCTAssertEqual(c.teamsAdresses, ["http://serveur.exemple:8789"])
    }

    // MARK: Archive

    func testArchiveRechercheEtEtats() {
        let f = FileManager.default.temporaryDirectory.appendingPathComponent("archive-test-\(UUID().uuidString).sqlite")
        let a = Archive(chemin: f)
        let c = Conversation(cle: "WhatsApp:1@s.whatsapp.net", source: .whatsapp, jid: "1@s.whatsapp.net", nom: "Camille", estGroupe: false, derniere: 0, messages: [])
        a.enregistrerConversations([c])
        let t = maintenantMs()
        a.enregistrerMessages([
            Message(cle: "WhatsApp:$a", conv: c.cle, date: t - 1000, deMoi: false, auteur: "Camille", texte: "Déjeuner au café samedi ?"),
            Message(cle: "WhatsApp:$b", conv: c.cle, date: t, deMoi: true, auteur: "Vous", texte: "Avec plaisir"),
        ])
        XCTAssertEqual(a.messages(c.cle, avant: nil).count, 2)
        XCTAssertEqual(a.rechercher("dejeuner"), [c.cle], "recherche sans accents")
        XCTAssertEqual(a.chercherPartout("cafe").first?.cle, "WhatsApp:$a")
        a.enregistrerEtat(c.cle, EtatConv(lue: t, forcee: 0, traitee: 0, notifiee: 0, manuel: false, sourdine: true))
        XCTAssertEqual(a.etats()[c.cle]?.sourdine, true)
        a.definirBrouillon(c.cle, "brouillon fictif", date: t)
        XCTAssertEqual(a.brouillons()[c.cle]?.texte, "brouillon fictif")
        a.effacerMessages(["WhatsApp:$a"])
        a.enregistrerMessages([Message(cle: "WhatsApp:$a", conv: c.cle, date: t - 1000, deMoi: false, auteur: "Camille", texte: "revient ?")])
        XCTAssertEqual(a.messages(c.cle, avant: nil).count, 1, "un message supprimé localement ne revient pas")
    }

    // MARK: QR code de connexion

    func testLienAppairage() {
        let cle = Appairage.b64url(Data(repeating: 7, count: 32))
        let l = Appairage.lire("messagerie://appairage?v=1&c=abcdefghijklmnopqrstuvwx&k=\(cle)&r=http%3A%2F%2Fserveur.exemple%3A8787")
        XCTAssertNotNil(l)
        XCTAssertEqual(l?.relais, ["http://serveur.exemple:8787"])
        XCTAssertNil(Appairage.lire("https://exemple.test"))
        XCTAssertNil(Appairage.lire("messagerie://appairage?v=1&c=court&k=\(cle)"))
    }

    // MARK: Divers

    func testEncodageUrl() {
        XCTAssertEqual(Http.enc("!salon:exemple.test"), "%21salon%3Aexemple.test")
        XCTAssertEqual(Http.enc("é"), "%C3%A9")
    }

    func testSondage() {
        let j: J = ["org.matrix.msc3381.poll.start": ["question": ["org.matrix.msc1767.text": "Resto ?"], "max_selections": 1,
                                                      "answers": [["id": "a", "org.matrix.msc1767.text": "Pizza"], ["id": "b", "org.matrix.msc1767.text": "Sushis"]]]]
        let s = lireSondage(j)
        XCTAssertEqual(s?.s("question"), "Resto ?")
        XCTAssertEqual(s?.objets("reponses").count, 2)
    }

    // MARK: 2e partie : liens Telegram, numéros, aperçus, envois programmés

    func testLiensTelegram() {
        XCTAssertEqual(LiensTelegram.nom(URL(string: "https://t.me/exemple_resa_bot")!), "exemple_resa_bot")
        XCTAssertEqual(LiensTelegram.nom(URL(string: "https://www.telegram.me/s/canal_public")!), "canal_public")
        XCTAssertEqual(LiensTelegram.nom(URL(string: "tg://resolve?domain=quelquun")!), "quelquun")
        XCTAssertNil(LiensTelegram.nom(URL(string: "https://t.me/+AbCdEfGh123")!), "invitation : laissée à Telegram")
        XCTAssertNil(LiensTelegram.nom(URL(string: "https://t.me/addstickers/pack")!))
        XCTAssertNil(LiensTelegram.nom(URL(string: "https://t.me/abc")!), "nom trop court")
        XCTAssertNil(LiensTelegram.nom(URL(string: "https://exemple.test/nom_valide")!))
    }

    func testReconnaissanceNumeros() {
        XCTAssertTrue(Carnet.estNumero("+33 6 00 00 00 01"))
        XCTAssertTrue(Carnet.estNumero("33600000001@s.whatsapp.net"))
        XCTAssertTrue(Carnet.estNumero("06.00.00.00.01"))
        XCTAssertFalse(Carnet.estNumero("Camille Martin"))
        XCTAssertFalse(Carnet.estNumero("12 34"))
    }

    @MainActor func testPremierLienEtDurees() {
        XCTAssertEqual(ApercusLiens.premierLien("Le menu est sur https://example.com et le robot")?.absoluteString, "https://example.com")
        XCTAssertEqual(ApercusLiens.premierLien("voir exemple.fr/page")?.host(), "exemple.fr")
        XCTAssertNil(ApercusLiens.premierLien("aucun lien ici"))
        XCTAssertEqual(EnteteConversation.duree(604_800_000), "1 semaine")
        XCTAssertEqual(EnteteConversation.duree(86_400_000), "1 jour")
        XCTAssertEqual(EnteteConversation.duree(3_600_000 * 8), "8 h")
        XCTAssertEqual(EnteteConversation.duree(300_000), "5 min")
    }

    func testMessagesProgrammes() {
        let f = FileManager.default.temporaryDirectory.appendingPathComponent("prog-\(UUID().uuidString).sqlite")
        let a = Archive(chemin: f)
        a.programmer(.init(id: "p1", conv: "Telegram:!tg1", texte: "À demain", quand: 2_000, erreur: nil))
        a.programmer(.init(id: "p2", conv: "Telegram:!tg1", texte: "Plus tard", quand: 1_000, erreur: nil))
        a.programmer(.init(id: "p3", conv: "SMS:!sms1", texte: "Autre", quand: 500, erreur: nil))
        XCTAssertEqual(a.programmes("Telegram:!tg1").map(\.id), ["p2", "p1"], "triés par heure")
        XCTAssertEqual(a.programmes().count, 3)
        XCTAssertNil(a.programmes().first?.erreur)
        a.programmer(.init(id: "p2", conv: "Telegram:!tg1", texte: "Plus tard", quand: 1_000, erreur: "hors ligne"))
        XCTAssertEqual(a.programmes("Telegram:!tg1").first?.erreur, "hors ligne")
        a.oublierProgramme("p2")
        XCTAssertEqual(a.programmes().map(\.id), ["p3", "p1"])
    }

    func testGroupeAppInstantane() throws {
        let i = GroupeApp.Instantane(total: 4, parSource: [.init(nom: "WhatsApp", n: 3, couleur: 0x21B866)], maj: Date(timeIntervalSince1970: 0))
        let d = try JSONEncoder().encode(i)
        XCTAssertEqual(try JSONDecoder().decode(GroupeApp.Instantane.self, from: d), i)
    }
}

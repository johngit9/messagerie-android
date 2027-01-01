import XCTest

/// Parcours complet dans le simulateur, face au serveur simulé (données fictives).
/// Aucun message n'est envoyé : on vérifie seulement que le bouton Envoyer est prêt.
final class ParcoursUITests: XCTestCase {
    var app: XCUIApplication!

    static let config = #"{"matrix":{"adresses":"http://127.0.0.1:8765","utilisateur":"@moi:exemple.test","jeton":"jeton-fictif-matrix"},"relais":{"adresses":"http://127.0.0.1:8765","jeton":"jeton-fictif-relais"},"teams":{"adresses":"http://127.0.0.1:8765"},"ollama":{"adresses":"http://127.0.0.1:8765","modele":"qwen3:8b"}}"#

    override func setUp() {
        continueAfterFailure = true
        app = XCUIApplication()
        app.launchEnvironment["MESSAGERIE_CONFIG_TEST"] = Self.config
        addUIInterruptionMonitor(withDescription: "Autorisations") { alerte in
            for b in ["Autoriser", "Allow", "OK", "Autoriser une fois", "Allow Once"] where alerte.buttons[b].exists { alerte.buttons[b].tap(); return true }
            return false
        }
    }

    private func capture(_ nom: String) {
        let a = XCTAttachment(screenshot: app.screenshot())
        a.name = nom
        a.lifetime = .keepAlways
        add(a)
    }

    private func element(_ id: String) -> XCUIElement { app.descendants(matching: .any)[id] }

    /// Fait défiler la liste jusqu'à l'élément (la liste ne crée que les lignes visibles).
    @discardableResult
    private func trouver(_ id: String, remonter: Bool = true) -> XCUIElement {
        let e = element(id)
        if remonter && !e.exists { for _ in 0..<4 { app.swipeDown() } }
        for _ in 0..<8 {
            if e.exists && e.isHittable { return e }
            app.swipeUp()
        }
        return e
    }

    private func retour() {
        let b = app.navigationBars.buttons.element(boundBy: 0)
        if b.exists { b.tap() }
    }

    func testParcoursComplet() throws {
        app.launch()
        sleep(2)

        // 1. Liste : toutes les messageries chargées
        let camille = element("conv-Camille Martin")
        XCTAssertTrue(camille.waitForExistence(timeout: 60), "conversation WhatsApp chargée")
        XCTAssertTrue(element("conv-Équipe projet").waitForExistence(timeout: 30), "conversation Element chargée")
        sleep(3)
        capture("01-liste")
        XCTAssertTrue(trouver("conv-Inès").exists, "conversation Signal chargée")
        XCTAssertTrue(trouver("conv-Pharmacie du Centre").exists, "conversation SMS chargée")
        XCTAssertTrue(trouver("conv-Léo").exists, "conversation Telegram chargée")
        XCTAssertTrue(trouver("conv-Famille").exists, "groupe WhatsApp chargé")
        XCTAssertTrue(trouver("conv-Recruteur Exemple").exists, "conversation LinkedIn chargée")
        capture("01b-liste-bas")
        for _ in 0..<4 { app.swipeDown() }

        // 2. Dossiers
        element("dossier-À traiter").tap()
        sleep(1)
        capture("02-a-traiter")
        element("dossier-Non lues").tap()
        sleep(1)
        capture("03-non-lues")
        if element("dossier-Spam").exists {
            element("dossier-Spam").tap(); sleep(1)
            XCTAssertTrue(element("conv-+33 7 00 00 00 00").exists, "le SMS de faux colis est classé en spam")
            capture("04-spam")
        } else {
            XCTFail("dossier Spam absent : le faux SMS de colis n'a pas été repéré")
        }
        element("dossier-Toutes").tap()
        sleep(1)

        // 3. Conversation WhatsApp : vocal, réaction, coches
        trouver("conv-Camille Martin").tap()
        XCTAssertTrue(app.staticTexts["Oui avec plaisir 😊"].waitForExistence(timeout: 10))
        sleep(2)
        capture("05-conversation-whatsapp")
        let vocal = element("lire-vocal").firstMatch
        XCTAssertTrue(vocal.waitForExistence(timeout: 10), "vocal affiché")
        vocal.tap()
        sleep(2)
        XCTAssertFalse(app.staticTexts.containing(NSPredicate(format: "label CONTAINS 'Lecture impossible'")).firstMatch.exists, "le vocal Ogg Opus se lit")
        XCTAssertFalse(app.staticTexts.containing(NSPredicate(format: "label CONTAINS 'Vocal indisponible'")).firstMatch.exists, "le vocal se télécharge")
        capture("06-vocal-en-lecture")
        vocal.tap()

        // Saisie : le bouton Envoyer apparaît (sans appuyer dessus)
        let champ = element("champ-message").firstMatch
        XCTAssertTrue(champ.exists)
        champ.tap()
        champ.typeText("Brouillon de test")
        XCTAssertTrue(element("envoyer").waitForExistence(timeout: 3), "bouton Envoyer prêt")
        capture("07-saisie")
        // Efface le brouillon (sans l'envoyer)
        champ.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 20))
        XCTAssertTrue(element("micro").waitForExistence(timeout: 3), "champ vidé : le micro revient")
        retour()
        sleep(1)

        // 4. Groupe WhatsApp avec photo
        trouver("conv-Famille").tap()
        sleep(4)
        capture("08-groupe-photo")
        retour()

        // 5. Element (relais) : groupe, réaction, mise en forme
        trouver("conv-Équipe projet").tap()
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS 'Réunion demain'")).firstMatch.waitForExistence(timeout: 10))
        sleep(1)
        capture("09-element")
        retour()

        // 6. Telegram : sondage et texte en gras
        trouver("conv-Léo").tap()
        XCTAssertTrue(app.staticTexts["Resto ce soir ?"].waitForExistence(timeout: 10), "sondage affiché")
        capture("10-telegram-sondage")
        retour()

        // 7. Signal : document
        trouver("conv-Inès").tap()
        XCTAssertTrue(app.staticTexts["compte-rendu.pdf"].waitForExistence(timeout: 10), "document affiché")
        capture("11-signal-document")
        retour()

        // 8. Teams : lecture seule
        if trouver("conv-Service informatique").exists {
            trouver("conv-Service informatique").tap()
            XCTAssertTrue(app.staticTexts["Teams est en lecture seule"].waitForExistence(timeout: 5))
            capture("12-teams")
            retour()
        } else { XCTFail("conversation Teams absente") }

        // 9. Recherche dans tous les messages
        for _ in 0..<4 { app.swipeDown() }
        let recherche = element("recherche").firstMatch
        recherche.tap()
        recherche.typeText("budget")
        sleep(2)
        capture("13-recherche")
        XCTAssertTrue(element("conv-Équipe projet").exists, "recherche plein texte")
        app.buttons.matching(NSPredicate(format: "label CONTAINS 'Effacer' OR label CONTAINS 'Clear'")).firstMatch.tap()

        // 10. Nouveau message
        element("nouveau").tap()
        XCTAssertTrue(element("nouveau-recherche").waitForExistence(timeout: 5))
        capture("14-nouveau-message")
        app.buttons["Fermer"].tap()

        // 11. Réglages
        element("reglages").firstMatch.tap()
        XCTAssertTrue(app.navigationBars["Réglages"].waitForExistence(timeout: 5))
        capture("15-reglages")
        app.buttons["Confidentialité"].tap()
        sleep(1)
        capture("16-confidentialite")
        retour()
        app.buttons["État des messageries"].tap()
        sleep(1)
        capture("17-etat-messageries")
    }

    func testThemeSombre() throws {
        app.launchArguments += ["-AppleInterfaceStyle", "Dark"]
        app.launchEnvironment["MESSAGERIE_THEME"] = "2"
        app.launch()
        XCTAssertTrue(element("conv-Camille Martin").waitForExistence(timeout: 60))
        sleep(2)
        capture("20-liste-sombre")
        trouver("conv-Camille Martin").tap()
        sleep(2)
        capture("21-conversation-sombre")
    }
}

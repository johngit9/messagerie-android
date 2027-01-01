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

    private func retour() {
        let b = app.navigationBars.buttons.element(boundBy: 0)
        if b.exists { b.tap() }
    }

    func testParcoursComplet() throws {
        app.launch()
        // Alerte de notifications au premier lancement
        sleep(2)
        app.tap()

        // 1. Liste : toutes les messageries chargées
        let camille = element("conv-Camille Martin")
        XCTAssertTrue(camille.waitForExistence(timeout: 60), "conversation WhatsApp chargée")
        XCTAssertTrue(element("conv-Équipe projet").waitForExistence(timeout: 30), "conversation Element chargée")
        XCTAssertTrue(element("conv-Léo").waitForExistence(timeout: 30), "conversation Telegram chargée")
        XCTAssertTrue(element("conv-Inès").exists, "conversation Signal chargée")
        XCTAssertTrue(element("conv-Pharmacie du Centre").exists, "conversation SMS chargée")
        sleep(3)
        capture("01-liste")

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
        element("conv-Camille Martin").tap()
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
        // Efface le brouillon
        champ.press(forDuration: 1.2)
        if app.menuItems["Tout sélectionner"].waitForExistence(timeout: 2) { app.menuItems["Tout sélectionner"].tap() }
        else if app.menuItems["Select All"].exists { app.menuItems["Select All"].tap() }
        app.keys["delete"].exists ? app.keys["delete"].tap() : champ.typeText(XCUIKeyboardKey.delete.rawValue)
        retour()
        sleep(1)

        // 4. Groupe WhatsApp avec photo
        element("conv-Famille").tap()
        sleep(4)
        capture("08-groupe-photo")
        retour()

        // 5. Element (relais) : groupe, réaction, mise en forme
        element("conv-Équipe projet").tap()
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS 'Réunion demain'")).firstMatch.waitForExistence(timeout: 10))
        sleep(1)
        capture("09-element")
        retour()

        // 6. Telegram : sondage et texte en gras
        element("conv-Léo").tap()
        XCTAssertTrue(app.staticTexts["Resto ce soir ?"].waitForExistence(timeout: 10), "sondage affiché")
        capture("10-telegram-sondage")
        retour()

        // 7. Signal : document
        element("conv-Inès").tap()
        XCTAssertTrue(app.staticTexts["compte-rendu.pdf"].waitForExistence(timeout: 10), "document affiché")
        capture("11-signal-document")
        retour()

        // 8. Teams : lecture seule
        if element("conv-Service informatique").waitForExistence(timeout: 5) {
            element("conv-Service informatique").tap()
            XCTAssertTrue(app.staticTexts["Teams est en lecture seule"].waitForExistence(timeout: 5))
            capture("12-teams")
            retour()
        } else { XCTFail("conversation Teams absente") }

        // 9. Recherche dans tous les messages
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
        sleep(2)
        app.tap()
        XCTAssertTrue(element("conv-Camille Martin").waitForExistence(timeout: 60))
        sleep(2)
        capture("20-liste-sombre")
        element("conv-Camille Martin").tap()
        sleep(2)
        capture("21-conversation-sombre")
    }
}

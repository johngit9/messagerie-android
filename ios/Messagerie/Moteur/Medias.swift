import Foundation
import AVFoundation
import CryptoKit
import UniformTypeIdentifiers
import Speech
import UserNotifications
import UIKit

/// Emplacement local des médias téléchargés (cache).
enum Medias {
    static var dossier: URL {
        let d = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent("medias", isDirectory: true)
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        return d
    }

    static func extensionPour(_ mime: String, type: String) -> String {
        let m = mime.lowercased()
        if m.contains("ogg") || m.contains("opus") { return "ogg" }
        if m.contains("amr") { return "amr" }
        if m.contains("3gpp") { return "3gp" }
        if let e = UTType(mimeType: m)?.preferredFilenameExtension { return e }
        if m.hasPrefix("audio/") || type == "audio" { return "m4a" }
        if m.hasPrefix("image/") { return "jpg" }
        if m.hasPrefix("video/") { return "mp4" }
        return "bin"
    }

    static func hache(_ t: String) -> String { SHA256.hash(data: Data(t.utf8)).prefix(12).map { String(format: "%02x", $0) }.joined() }

    static func emplacement(ref: String, mime: String, nom: String?, type: String) -> URL {
        let h = hache(ref)
        // Documents : on garde le vrai nom (dans un sous-dossier propre au message), pour l'aperçu et le partage.
        if type == "fichier", let n = nom?.replacingOccurrences(of: "/", with: "-").nonVide {
            let avecExt = (n as NSString).pathExtension.isEmpty ? n + "." + extensionPour(mime, type: type) : n
            return dossier.appendingPathComponent(h, isDirectory: true).appendingPathComponent(avecExt)
        }
        return dossier.appendingPathComponent(h + "." + extensionPour(mime, type: type))
    }

    /// Taille du cache (Réglages > Stockage).
    static func tailleCache() -> Int64 {
        guard let e = FileManager.default.enumerator(at: dossier, includingPropertiesForKeys: [.fileSizeKey]) else { return 0 }
        var t: Int64 = 0
        for case let u as URL in e { t += Int64((try? u.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0) }
        return t
    }
    static func viderCache() { try? FileManager.default.removeItem(at: dossier) }

    /// Version lisible par AVAudioPlayer d'un vocal : les Ogg Opus des passerelles sont décodés une fois
    /// en PCM (.caf, même fréquence) et gardés en cache à côté de l'original.
    static func versLisible(_ url: URL) throws -> URL {
        let ext = url.pathExtension.lowercased()
        guard ["ogg", "oga", "opus", "amr", "3gp", "webm"].contains(ext) else { return url }
        let sortie = url.deletingPathExtension().appendingPathExtension("lisible.caf")
        if FileManager.default.fileExists(atPath: sortie.path) { return sortie }
        let src = try AVAudioFile(forReading: url)
        let format = src.processingFormat
        let temp = sortie.deletingLastPathComponent().appendingPathComponent(UUID().uuidString + ".caf")
        let dest = try AVAudioFile(forWriting: temp, settings: format.settings, commonFormat: format.commonFormat, interleaved: format.isInterleaved)
        guard let tampon = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 16_384) else { throw CocoaError(.fileReadCorruptFile) }
        while true {
            do { try src.read(into: tampon, frameCount: 16_384) } catch { break }
            if tampon.frameLength == 0 { break }
            try dest.write(from: tampon)
        }
        try? FileManager.default.removeItem(at: sortie)
        try FileManager.default.moveItem(at: temp, to: sortie)
        return sortie
    }
}

/// Lecture des vocaux (un seul à la fois), avec vitesse et haut-parleur / écouteur.
@MainActor
@Observable
final class Lecteur: NSObject, AVAudioPlayerDelegate {
    static let partage = Lecteur()
    var enCours: String?          // clé du message en lecture
    var position: Double = 0
    var duree: Double = 0
    var vitesse: Float = 1
    var enPause = false
    var erreur: String?
    @ObservationIgnored private var lecteur: AVAudioPlayer?
    @ObservationIgnored private var minuterie: Timer?

    func basculer(_ cle: String, fichier: URL) {
        if enCours == cle, let l = lecteur {
            if l.isPlaying { l.pause(); enPause = true } else { l.play(); enPause = false }
            return
        }
        arreter()
        do {
            try AVAudioSession.sharedInstance().setCategory(.playback, mode: .spokenAudio)
            try AVAudioSession.sharedInstance().setActive(true)
            let l: AVAudioPlayer
            if let direct = try? AVAudioPlayer(contentsOf: fichier), direct.duration > 0, !["ogg", "oga", "opus"].contains(fichier.pathExtension.lowercased()) {
                l = direct
            } else {
                l = try AVAudioPlayer(contentsOf: try Medias.versLisible(fichier))
            }
            l.delegate = self
            l.enableRate = true
            l.rate = vitesse
            l.prepareToPlay()
            l.play()
            lecteur = l
            enCours = cle; duree = l.duration; position = 0; enPause = false; erreur = nil
            minuterie = Timer.scheduledTimer(withTimeInterval: 0.2, repeats: true) { [weak self] _ in
                Task { @MainActor in self?.position = self?.lecteur?.currentTime ?? 0 }
            }
        } catch {
            erreur = "Lecture impossible de ce vocal sur l'iPhone (\(fichier.pathExtension))."
        }
    }

    func chercher(_ t: Double) { lecteur?.currentTime = t; position = t }
    func changerVitesse() {
        vitesse = vitesse >= 2 ? 1 : (vitesse == 1 ? 1.5 : 2)
        lecteur?.rate = vitesse
    }

    func arreter() {
        lecteur?.stop(); lecteur = nil
        minuterie?.invalidate(); minuterie = nil
        enCours = nil; position = 0; enPause = false
    }

    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        Task { @MainActor in self.arreter() }
    }
}

/// Enregistrement d'un message vocal (AAC, .m4a) : envoyé seulement sur « Envoyer ».
@MainActor
@Observable
final class Enregistreur {
    var actif = false
    var debut: Date?
    var niveau: Float = 0
    @ObservationIgnored private var rec: AVAudioRecorder?
    @ObservationIgnored private var minuterie: Timer?
    @ObservationIgnored private(set) var fichier: URL?

    func demarrer() async -> String? {
        let ok = await AVAudioApplication.requestRecordPermission()
        guard ok else { return "Micro refusé : autorisez-le dans Réglages > Messagerie." }
        do {
            try AVAudioSession.sharedInstance().setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker, .allowBluetoothHFP])
            try AVAudioSession.sharedInstance().setActive(true)
            let f = FileManager.default.temporaryDirectory.appendingPathComponent("Message vocal \(Int(Date().timeIntervalSince1970)).m4a")
            let r = try AVAudioRecorder(url: f, settings: [AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: 44_100, AVNumberOfChannelsKey: 1,
                                                           AVEncoderAudioQualityKey: AVAudioQuality.high.rawValue])
            r.isMeteringEnabled = true
            r.record()
            rec = r; fichier = f; actif = true; debut = Date()
            minuterie = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in
                Task { @MainActor in
                    guard let self, let r = self.rec else { return }
                    r.updateMeters()
                    self.niveau = max(0, min(1, (r.averagePower(forChannel: 0) + 50) / 50))
                }
            }
            return nil
        } catch { return "Enregistrement impossible : \(error.localizedDescription)" }
    }

    /// Arrête ; renvoie le fichier et sa durée (ms), ou nil si annulé / trop court.
    func arreter(garder: Bool) -> (URL, Int64)? {
        let d = debut.map { Int64(Date().timeIntervalSince($0) * 1000) } ?? 0
        rec?.stop(); rec = nil
        minuterie?.invalidate(); minuterie = nil
        actif = false; debut = nil
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        guard garder, let f = fichier, d >= 700 else { if let f = fichier { try? FileManager.default.removeItem(at: f) }; return nil }
        return (f, d)
    }
}

/// Transcription des vocaux sur l'iPhone (reconnaissance vocale d'Apple, en français, locale si possible).
enum Transcripteur {
    static var autorise: Bool { SFSpeechRecognizer.authorizationStatus() == .authorized }

    static func demanderAutorisation() async -> Bool {
        await withCheckedContinuation { c in SFSpeechRecognizer.requestAuthorization { c.resume(returning: $0 == .authorized) } }
    }

    /// Convertit un fichier audio lisible en PCM 16 kHz mono (certains vocaux annoncent une durée erronée).
    static func normaliser(_ url: URL) throws -> URL {
        let src = try AVAudioFile(forReading: url)
        let cible = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: 16_000, channels: 1, interleaved: false)!
        let sortie = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".caf")
        let dest = try AVAudioFile(forWriting: sortie, settings: cible.settings, commonFormat: .pcmFormatFloat32, interleaved: false)
        guard let conv = AVAudioConverter(from: src.processingFormat, to: cible),
              let lecture = AVAudioPCMBuffer(pcmFormat: src.processingFormat, frameCapacity: 8192) else { throw CocoaError(.fileReadCorruptFile) }
        var fini = false
        while !fini {
            guard let out = AVAudioPCMBuffer(pcmFormat: cible, frameCapacity: 8192) else { break }
            var erreur: NSError?
            let statut = conv.convert(to: out, error: &erreur) { _, etat in
                do { try src.read(into: lecture, frameCount: 8192) } catch { lecture.frameLength = 0 }
                if lecture.frameLength == 0 { etat.pointee = .endOfStream; return nil }
                etat.pointee = .haveData
                return lecture
            }
            if out.frameLength > 0 { try dest.write(from: out) }
            if statut == .endOfStream || statut == .error || out.frameLength == 0 { fini = true }
        }
        return sortie
    }

    static func transcrire(_ url: URL) async throws -> String {
        if !autorise { guard await demanderAutorisation() else { throw ErreurSimple("reconnaissance vocale refusée (Réglages > Messagerie)") } }
        guard let r = SFSpeechRecognizer(locale: Locale(identifier: "fr-FR")), r.isAvailable else { throw ErreurSimple("reconnaissance vocale indisponible") }
        let fichier = (try? normaliser(url)) ?? url
        let req = SFSpeechURLRecognitionRequest(url: fichier)
        req.shouldReportPartialResults = false
        if r.supportsOnDeviceRecognition { req.requiresOnDeviceRecognition = true }
        req.addsPunctuation = true
        return try await withCheckedThrowingContinuation { c in
            var fini = false
            r.recognitionTask(with: req) { res, err in
                if fini { return }
                if let err { fini = true; c.resume(throwing: err); return }
                if let res, res.isFinal { fini = true; c.resume(returning: res.bestTranscription.formattedString) }
            }
        }
    }
}

/// Notifications locales (l'appli doit avoir tourné, au premier plan ou en actualisation de fond).
enum Notifications {
    static func demanderAutorisation() async -> Bool {
        (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])) ?? false
    }

    static func envoyer(id: String, titre: String, sousTitre: String? = nil, texte: String, cle: String?, silencieux: Bool, pastille: Int? = nil) {
        let c = UNMutableNotificationContent()
        c.title = titre
        if let sousTitre { c.subtitle = sousTitre }
        c.body = texte
        c.threadIdentifier = cle ?? "messagerie"
        if !silencieux { c.sound = .default }
        if let pastille { c.badge = NSNumber(value: pastille) }
        if let cle { c.userInfo = ["cle": cle]; c.categoryIdentifier = "message" }
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: id, content: c, trigger: nil))
    }

    /// Appel reçu : le toucher ouvre l'appli officielle (Messagerie ne prend pas les appels).
    static func appel(id: String, titre: String, texte: String, appli: URL, cle: String) {
        let c = UNMutableNotificationContent()
        c.title = titre
        c.body = texte
        c.sound = .default
        c.interruptionLevel = .timeSensitive
        c.userInfo = ["cle": cle, "appli": appli.absoluteString]
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: id, content: c, trigger: nil))
    }

    /// Rappel d'un message programmé (retiré dès que l'appli l'a envoyé).
    static func rappelProgramme(id: String, conv: String, nom: String, texte: String, quand: Date) {
        let c = UNMutableNotificationContent()
        c.title = "Message programmé pour \(nom)"
        c.body = "Touchez pour l'envoyer : « \(texte.prefix(120)) »"
        c.sound = .default
        c.userInfo = ["cle": conv]
        let d = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute, .second], from: quand)
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "prog" + id, content: c, trigger: UNCalendarNotificationTrigger(dateMatching: d, repeats: false)))
    }
    static func retirerRappel(_ id: String) {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: ["prog" + id])
        UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: ["prog" + id])
    }

    static func pastille(_ n: Int) {
        UNUserNotificationCenter.current().setBadgeCount(n)
    }

    /// Bouton « Marquer comme lu » sur les notifications de message.
    static func enregistrerCategories() {
        let lu = UNNotificationAction(identifier: "lu", title: "Marquer comme lu", options: [])
        let rep = UNTextInputNotificationAction(identifier: "repondre", title: "Répondre", options: [], textInputButtonTitle: "Envoyer", textInputPlaceholder: "Votre réponse")
        UNUserNotificationCenter.current().setNotificationCategories([UNNotificationCategory(identifier: "message", actions: [rep, lu], intentIdentifiers: [])])
    }
}

extension UIImage {
    /// Image réduite (envoi de photos : 2560 px au plus, JPEG).
    func reduite(max: CGFloat = 2560) -> UIImage {
        let cote = Swift.max(size.width, size.height)
        guard cote > max else { return self }
        let f = max / cote
        let t = CGSize(width: size.width * f, height: size.height * f)
        return UIGraphicsImageRenderer(size: t).image { _ in draw(in: CGRect(origin: .zero, size: t)) }
    }
}

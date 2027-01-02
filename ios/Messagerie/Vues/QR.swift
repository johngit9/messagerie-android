import SwiftUI
import AVFoundation
import CoreImage.CIFilterBuiltins

/// Lecteur de QR code (caméra). Renvoie le texte lu.
struct ScannerQRView: View {
    let lu: (String) -> Void
    @Environment(\.dismiss) private var fermer
    @State private var refuse = false
    @State private var colle = ""
    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                if refuse {
                    ContentUnavailableView("Caméra refusée", systemImage: "camera.fill", description: Text("Autorisez la caméra dans Réglages > Messagerie, ou collez le lien ci-dessous."))
                } else {
                    CameraQR(lu: lu).clipShape(RoundedRectangle(cornerRadius: 16)).frame(maxHeight: 420).padding()
                    Text("Sur l'autre appareil : Réglages > Connecter un appareil. Visez le QR code.").font(.footnote).foregroundStyle(Palette.texte2).multilineTextAlignment(.center).padding(.horizontal)
                }
                HStack {
                    TextField("Ou collez le lien messagerie://…", text: $colle).textInputAutocapitalization(.never).autocorrectionDisabled()
                    Button("OK") { lu(colle) }.disabled(!colle.hasPrefix("messagerie://"))
                }
                .padding()
                Spacer()
            }
            .navigationTitle("Scanner le QR code").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Annuler") { fermer() } } }
            .task {
                switch AVCaptureDevice.authorizationStatus(for: .video) {
                case .notDetermined: refuse = !(await AVCaptureDevice.requestAccess(for: .video))
                case .denied, .restricted: refuse = true
                default: break
                }
            }
        }
    }
}

struct CameraQR: UIViewControllerRepresentable {
    let lu: (String) -> Void
    func makeUIViewController(context: Context) -> VueCamera { let v = VueCamera(); v.lu = lu; return v }
    func updateUIViewController(_ vc: VueCamera, context: Context) {}

    final class VueCamera: UIViewController, AVCaptureMetadataOutputObjectsDelegate {
        var lu: ((String) -> Void)?
        private let session = AVCaptureSession()
        private var couche: AVCaptureVideoPreviewLayer?
        private var fini = false

        override func viewDidLoad() {
            super.viewDidLoad()
            view.backgroundColor = .black
            guard let cam = AVCaptureDevice.default(for: .video), let entree = try? AVCaptureDeviceInput(device: cam), session.canAddInput(entree) else { return }
            session.addInput(entree)
            let sortie = AVCaptureMetadataOutput()
            guard session.canAddOutput(sortie) else { return }
            session.addOutput(sortie)
            sortie.setMetadataObjectsDelegate(self, queue: .main)
            sortie.metadataObjectTypes = [.qr]
            let c = AVCaptureVideoPreviewLayer(session: session)
            c.videoGravity = .resizeAspectFill
            view.layer.addSublayer(c)
            couche = c
            let s = session
            DispatchQueue.global(qos: .userInitiated).async { s.startRunning() }
        }
        override func viewDidLayoutSubviews() { super.viewDidLayoutSubviews(); couche?.frame = view.bounds }
        override func viewWillDisappear(_ animated: Bool) { super.viewWillDisappear(animated); let s = session; DispatchQueue.global().async { s.stopRunning() } }

        func metadataOutput(_ output: AVCaptureMetadataOutput, didOutput objets: [AVMetadataObject], from connection: AVCaptureConnection) {
            guard !fini, let t = (objets.first as? AVMetadataMachineReadableCodeObject)?.stringValue else { return }
            fini = true
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            lu?(t)
        }
    }
}

/// Image d'un QR code.
func imageQR(_ texte: String) -> UIImage? {
    let f = CIFilter.qrCodeGenerator()
    f.message = Data(texte.utf8)
    f.correctionLevel = "M"
    guard let img = f.outputImage?.transformed(by: CGAffineTransform(scaleX: 10, y: 10)),
          let cg = CIContext().createCGImage(img, from: img.extent) else { return nil }
    return UIImage(cgImage: cg)
}

/// Affiche un QR code à usage unique (3 min) pour connecter un autre appareil.
struct ConnecterAppareilView: View {
    @Environment(Moteur.self) private var moteur
    @State private var session: Appairage.Session?
    @State private var erreur: String?
    @State private var etat = ""
    @State private var maintenant = Date()

    var body: some View {
        VStack(spacing: 18) {
            if let session {
                if let img = imageQR(session.lien) {
                    Image(uiImage: img).interpolation(.none).resizable().scaledToFit().frame(maxWidth: 280).padding(12).background(Color.white).clipShape(RoundedRectangle(cornerRadius: 16))
                }
                let reste = max(0, Int(session.expire.timeIntervalSince(maintenant)))
                Text(etat.isEmpty ? "Expire dans \(reste / 60):\(String(format: "%02d", reste % 60))" : etat).font(.headline)
                Text("Sur le nouvel appareil : Messagerie > Scanner le QR code. Le code contient vos adresses et jetons, chiffrés ; il ne sert qu'une fois.")
                    .font(.footnote).foregroundStyle(Palette.texte2).multilineTextAlignment(.center)
                Button("Nouveau code") { Task { await creer() } }
            } else if let erreur {
                ContentUnavailableView("QR code impossible", systemImage: "exclamationmark.triangle", description: Text(erreur))
                Button("Réessayer") { Task { await creer() } }
            } else { ProgressView("Préparation du code…") }
        }
        .padding()
        .navigationTitle("Connecter un appareil")
        .task { await creer() }
        .task(id: session?.code) {
            guard let s = session else { return }
            while !Task.isCancelled && etat.isEmpty {
                try? await Task.sleep(nanoseconds: 2_000_000_000)
                maintenant = Date()
                let r = await Appairage.etat(moteur.cfg, s)
                if r.recupere { etat = "✅ Appareil connecté" } else if r.expire || maintenant > s.expire { etat = "Code expiré" }
            }
        }
        .onDisappear { if let s = session, etat.isEmpty { let cfg = moteur.cfg; Task { await Appairage.annuler(cfg, s) } } }
    }

    private func creer() async {
        erreur = nil; etat = ""; session = nil
        do { session = try await Appairage.creer(moteur.cfg) } catch { erreur = error.localizedDescription }
    }
}

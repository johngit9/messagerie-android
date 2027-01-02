import Foundation

/// Résumés et réécritures avec Ollama, sur votre serveur (réseau local / VPN). Rien ne part sur Internet.
struct Ollama {
    let cfg: Config

    static let instructions = "Tu aides l'utilisateur, désigné par « Vous » dans les messages, à suivre ses messages. " +
        "On te donne les derniers messages d'une conversation, au format « [heure] Auteur : texte ». " +
        "Résume ce qui s'est dit, indique si « Vous » doit répondre ou agir, et propose une réponse si c'est le cas. " +
        "Dans le résumé, parle de l'utilisateur à la deuxième personne (« vous »). " +
        "Fais attention à qui a écrit chaque message (l'auteur est indiqué avant les deux-points). " +
        "Réponds toujours en français. N'invente rien qui ne soit pas dans les messages."

    static func transcription(_ messages: [Message], max: Int) -> String {
        let f = DateFormatter(); f.locale = Locale(identifier: "fr_FR"); f.dateFormat = "dd/MM HH:mm"
        var lignes: [String] = [], total = 0
        for m in messages.reversed() {
            var t = m.texteUtile.replacingOccurrences(of: "\\s*\\n\\s*", with: " ", options: .regularExpression)
            if t.count > 400 { t = String(t.prefix(400)) + "…" }
            let l = "[\(f.string(from: dateDe(m.date)))] \(m.auteur) : \(t)"
            if total + l.count > max && !lignes.isEmpty { break }
            lignes.append(l); total += l.count + 1
        }
        return lignes.reversed().joined(separator: "\n")
    }

    enum Facon: String, CaseIterable, Identifiable {
        case ameliorer = "Améliorer", corriger = "Corriger les fautes", court = "Plus court", formel = "Plus formel",
             chaleureux = "Plus chaleureux", anglais = "Traduire en anglais", espagnol = "Traduire en espagnol"
        var id: String { rawValue }
        var consigne: String {
            switch self {
            case .ameliorer: return "Améliore ce brouillon : plus clair, plus fluide et bien écrit, sans changer le sens ni le ton (tutoiement/vouvoiement)."
            case .corriger: return "Corrige uniquement l'orthographe, la grammaire et la ponctuation de ce brouillon, sans rien reformuler d'autre."
            case .court: return "Raccourcis ce brouillon au strict nécessaire, sans perdre d'information importante."
            case .formel: return "Réécris ce brouillon sur un ton plus formel et professionnel (vouvoiement)."
            case .chaleureux: return "Réécris ce brouillon sur un ton plus chaleureux et amical, sans en faire trop."
            case .anglais: return "Traduis ce brouillon en anglais naturel, même ton, même sens. Rends le texte en anglais."
            case .espagnol: return "Traduis ce brouillon en espagnol naturel, même ton, même sens. Rends le texte en espagnol."
            }
        }
    }

    private func schema(_ champs: [(String, String)]) -> J {
        var p = J()
        for (n, t) in champs { p[n] = ["type": t] }
        return ["type": "object", "properties": p, "required": champs.map(\.0)]
    }

    private func chat(_ systeme: String, _ prompt: String, _ schema: J) async -> J? {
        let corps: J = ["model": cfg.ollamaModele, "stream": false, "think": false, "format": schema, "options": ["temperature": 0.2],
                        "messages": [["role": "system", "content": systeme], ["role": "user", "content": prompt]]]
        for a in Config.liste(cfg.ollamaUrls) {
            guard let r = try? await Http.requete("\(a)/api/chat", methode: "POST", corps: Json.texte(corps), delaiMs: 120_000), r.code == 200,
                  let contenu = r.json?.o("message")?.s("content"), let j = Json.lire(contenu) else { continue }
            return j
        }
        return nil
    }

    private func decrire(_ c: Conversation) -> String { c.estGroupe ? "groupe « \(c.nom) »" : "discussion privée avec \(c.nom)" }

    /// Anti-spam : l'IA juge si les messages d'un inconnu sont une arnaque ; nil si injoignable.
    func estArnaque(_ c: Conversation) async -> Bool? {
        let r = await chat("Tu détectes les messages indésirables reçus par SMS ou messagerie : spam, hameçonnage, fausses livraisons de colis, " +
                           "fausses banques, amendes, CPF, remboursements, faux « nouveau numéro » d'un proche. Les vrais messages ne sont pas du spam. Réponds en JSON.",
                           "Expéditeur : \(c.nom) (\(c.source.libelle)), à qui l'utilisateur n'a jamais écrit.\nMessages reçus :\n" +
                           Ollama.transcription(Array(c.messages.filter { !$0.deMoi }.suffix(5)), max: 1500),
                           schema([("spam", "boolean"), ("raison", "string")]))
        return r?.b("spam")
    }

    /// Résumé d'une conversation : nil si Ollama est injoignable.
    func synthetiser(_ c: Conversation, _ messages: [Message]) async -> Synthese? {
        let prompt = "Conversation \(c.source.rawValue) (\(decrire(c))) :\n\n" + Ollama.transcription(messages, max: 8000) +
            "\n\nRéponds en JSON : resume (1 à 3 phrases), actionRequise (booléen), reponse (si une réponse est attendue : " +
            "le texte exact du message que « Vous » enverrait, à la première personne, court, au ton de la conversation ; sinon chaîne vide)."
        guard let j = await chat(Ollama.instructions, prompt, schema([("resume", "string"), ("actionRequise", "boolean"), ("reponse", "string")])) else { return nil }
        let action = j.b("actionRequise")
        return Synthese(resume: j.s("resume"), actionRequise: action, reponse: action ? j.s("reponse") : "", pourLeMessageDu: c.derniere)
    }

    /// Réécrit le brouillon selon la consigne choisie.
    func ameliorer(_ brouillon: String, _ facon: Facon, _ c: Conversation, _ messages: [Message]) async -> String? {
        let systeme = "Tu réécris les messages que l'utilisateur s'apprête à envoyer. Garde la même langue que le brouillon, " +
            "la même personne (« je ») et le même destinataire. N'ajoute aucune information absente du brouillon. Rends uniquement le texte final."
        let prompt = "\(facon.consigne)\n\nContexte (derniers messages de la conversation \(c.source.rawValue) avec \(c.nom)) :\n" +
            Ollama.transcription(messages, max: 1500) + "\n\nBROUILLON :\n\(brouillon)"
        return await chat(systeme, prompt, schema([("texte", "string")]))?.s("texte").trimmingCharacters(in: .whitespacesAndNewlines).nonVide
    }

    /// Trois réponses courtes et différentes que « Vous » pourrait envoyer.
    func brouillons(_ c: Conversation, _ messages: [Message]) async -> [String]? {
        let prompt = "Conversation \(c.source.rawValue) (\(decrire(c))) :\n\n" + Ollama.transcription(messages, max: 4000) +
            "\n\nPropose 3 réponses que « Vous » pourrait envoyer maintenant, courtes (une ou deux phrases), à la première personne, " +
            "au ton de la conversation (tutoiement ou vouvoiement comme dans les messages), et différentes entre elles " +
            "(par exemple : accepter, refuser ou décaler, demander une précision). Réponds en JSON : reponses (liste de textes)."
        let s: J = ["type": "object", "properties": ["reponses": ["type": "array", "items": ["type": "string"]]], "required": ["reponses"]]
        guard let j = await chat(Ollama.instructions, prompt, s) else { return nil }
        var vus = Set<String>()
        return Array(j.textes("reponses").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty && vus.insert($0).inserted }.prefix(4))
    }

    /// Traduit un message reçu en français : (traduction, langue d'origine).
    func traduire(_ texte: String) async -> (String, String)? {
        guard let j = await chat("Tu traduis des messages en français naturel. Garde le sens, le ton, les émojis et les noms propres. " +
                                 "Si le message est déjà en français, rends-le tel quel. Réponds en JSON : traduction, langue (nom en français de la langue d'origine).",
                                 String(texte.prefix(4000)), schema([("traduction", "string"), ("langue", "string")])),
              let t = j.s("traduction").trimmingCharacters(in: .whitespacesAndNewlines).nonVide else { return nil }
        return (t, j.s("langue").trimmingCharacters(in: .whitespaces))
    }

    /// Ponctue la transcription d'un vocal sans changer les mots ; nil si injoignable.
    func ponctuer(_ texte: String) async -> String? {
        await chat("Tu remets en forme la transcription automatique d'un message vocal en français. " +
                   "Ajoute la ponctuation, les majuscules et les apostrophes manquantes, et coupe en paragraphes quand le sujet change. " +
                   "Ne change, n'ajoute et ne retire AUCUN mot. Réponds en JSON : texte.",
                   String(texte.prefix(8000)), schema([("texte", "string")]))?.s("texte").trimmingCharacters(in: .whitespacesAndNewlines).nonVide
    }

    /// Vérifie qu'Ollama répond et que le modèle est installé.
    func tester() async -> String {
        let adresses = Config.liste(cfg.ollamaUrls)
        if adresses.isEmpty { return "Aucune adresse Ollama saisie." }
        for a in adresses {
            guard let r = try? await Http.requete("\(a)/api/tags", delaiMs: 5_000), r.code == 200 else { continue }
            let noms = (r.json?.objets("models") ?? []).map { $0.s("name") }
            return noms.contains(cfg.ollamaModele) ? "✅ Connecté · modèle \(cfg.ollamaModele) disponible"
                : "⚠️ Ollama répond mais le modèle \(cfg.ollamaModele) n'est pas installé. Modèles : \(noms.joined(separator: ", "))"
        }
        return "❌ Ollama injoignable"
    }
}

/// Réactions SMS / RCS venues d'un iPhone (« 😂 à "message" », « A aimé "…" », « Reacted 👍 to "…" »).
enum Tapback {
    private static let ouv = "\"“«„'‘", fer = "\"”»“'’"
    private static var cite: String { "[\(ouv)]\\s*(.+?)\\s*[\(fer)]" }
    private static let mots: [(String, String)] = [
        ("A adoré", "❤️"), ("A aimé", "👍"), ("N'a pas aimé", "👎"), ("N’a pas aimé", "👎"), ("A ri de", "😂"),
        ("A mis en évidence", "‼️"), ("A souligné", "‼️"), ("A posé une question sur", "❓"), ("S'est interrogé sur", "❓"), ("S’est interrogé sur", "❓"),
        ("Loved", "❤️"), ("Liked", "👍"), ("Disliked", "👎"), ("Laughed at", "😂"), ("Emphasized", "‼️"), ("Questioned", "❓"),
    ]
    private static let motsRe = mots.map { NSRegularExpression.escapedPattern(for: $0.0) }.joined(separator: "|")
    private static let emojiA = NSRegularExpression("^(\\S{1,12})\\s+(?:à|a|to)\\s+\(cite)\\s*$", [.dotMatchesLineSeparators])
    private static let reacted = NSRegularExpression("^Reacted\\s+(?:with\\s+)?(\\S{1,12})\\s+to\\s+\(cite)\\s*$", [.caseInsensitive, .dotMatchesLineSeparators])
    private static let aReagi = NSRegularExpression("^A\\s+réagi\\s+(?:avec\\s+)?(\\S{1,12})\\s+(?:à|a)\\s+\(cite)\\s*$", [.caseInsensitive, .dotMatchesLineSeparators])
    private static let mot = NSRegularExpression("^(\(motsRe))\\s+\(cite)\\s*$", [.caseInsensitive, .dotMatchesLineSeparators])
    private static let motMedia = NSRegularExpression("^(\(motsRe))\\s+(?:un|une|an|a)\\s+([\\p{L}’' ]{3,30}?)\\s*\\.?$", [.caseInsensitive, .dotMatchesLineSeparators])

    struct Lu: Equatable { let emoji: String; let cite: String?; var typeVise: String? = nil }

    private static func emojiDe(_ m: String) -> String? { mots.first { $0.0.lowercased() == m.lowercased() }?.1 }
    private static func typeDe(_ nom: String) -> String? {
        let n = nom.lowercased()
        if n.contains("image") || n.contains("photo") || n.contains("autocollant") || n.contains("sticker") { return "image" }
        if n.contains("vidéo") || n.contains("video") { return "video" }
        if n.contains("audio") || n.contains("vocal") { return "audio" }
        if n.contains("pièce jointe") || n.contains("attachment") || n.contains("fichier") || n.contains("document") { return "fichier" }
        if n.contains("message") { return "texte" }
        return nil
    }
    private static func espaces(_ t: String) -> String {
        t.replacingOccurrences(of: "\u{00A0}", with: " ").replacingOccurrences(of: "\u{202F}", with: " ").replacingOccurrences(of: "\u{2009}", with: " ")
    }
    private static func normal(_ t: String) -> String {
        espaces(t).replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression).trimmingCharacters(in: .whitespaces)
            .trimmingCharacters(in: CharacterSet(charactersIn: "….")).trimmingCharacters(in: .whitespaces)
    }

    static func lire(_ texte: String) -> Lu? {
        let t = espaces(texte).trimmingCharacters(in: .whitespacesAndNewlines)
        if t.count > 2000 || t.isEmpty { return nil }
        if let g = reacted.premier(t) { return Lu(emoji: g[1], cite: g[2]) }
        if let g = aReagi.premier(t) { return Lu(emoji: g[1], cite: g[2]) }
        if let g = mot.premier(t), let e = emojiDe(g[1]) { return Lu(emoji: e, cite: g[2]) }
        if let g = motMedia.premier(t), let ty = typeDe(g[2]), let e = emojiDe(g[1]) { return Lu(emoji: e, cite: nil, typeVise: ty) }
        if let g = emojiA.premier(t), !g[1].contains(where: { $0.isLetter || $0.isNumber }) { return Lu(emoji: g[1], cite: g[2]) }
        return nil
    }

    static func enEmoji(_ lu: Lu) -> String {
        if let c = lu.cite { let n = normal(c); return "\(lu.emoji) « \(n.count > 80 ? String(n.prefix(80)) + "…" : n) »" }
        switch lu.typeVise {
        case "image": return "\(lu.emoji) sur une photo"
        case "video": return "\(lu.emoji) sur une vidéo"
        case "audio": return "\(lu.emoji) sur un vocal"
        case "fichier": return "\(lu.emoji) sur un fichier"
        default: return "\(lu.emoji) sur un message"
        }
    }

    static func separer(_ lot: [Message], precedents: [Message]) -> ([Message], [Reaction]) {
        var messages: [Message] = [], reactions: [Reaction] = []
        for m in lot.sorted(by: { $0.date < $1.date }) {
            guard m.type == "texte", let lu = lire(m.texte) else { messages.append(m); continue }
            let avant = precedents.filter { $0.date <= m.date && $0.cle != m.cle } + messages.filter { $0.conv == m.conv }
            let candidats = avant.filter { lire($0.texte) == nil }.sorted { $0.date > $1.date }
            var visee: Message?
            if let c = lu.cite {
                let n = normal(c)
                visee = candidats.first { normal($0.texte) == n } ?? candidats.first { n.count >= 12 && normal($0.texte).hasPrefix(n) }
                    ?? candidats.first { normal($0.texte).count >= 12 && n.hasPrefix(normal($0.texte)) }
            } else {
                let t = candidats.filter { $0.type == (lu.typeVise ?? "texte") }
                visee = t.first { $0.deMoi != m.deMoi } ?? t.first
            }
            guard let visee else {
                var x = m; x.texte = enEmoji(lu); x.extra = Extra.avec(m.extra, "html", nil); messages.append(x); continue
            }
            reactions.append(Reaction(cle: m.cle + "#reaction", cible: visee.cle, conv: m.conv, emoji: lu.emoji, auteur: m.auteur, deMoi: m.deMoi))
        }
        return (messages, reactions)
    }
}

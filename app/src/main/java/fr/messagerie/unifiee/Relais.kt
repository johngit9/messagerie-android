package fr.messagerie.unifiee

import org.json.JSONObject

/**
 * Relais Element (sur votre serveur) : garde la session chiffrée et sert l'historique déchiffré.
 * Ici on le recopie par morceaux (curseur « seq »). Le relais n'envoie jamais d'accusé de lecture.
 */
class Relais(private val cfg: Config) {
    companion object {
        const val MAX_PAR_PASSAGE = 6_000
        @Volatile var derniereBonne: String? = null
        @Volatile private var verifieLe = 0L
        @Volatile private var versionInvitations: Int? = null
    }

    private var base = ""
    private val jeton get() = cfg.relaisJeton

    fun connecter() {
        if (!cfg.relaisConfigure) throw Injoignable("relais non configuré")
        derniereBonne?.let { if (System.currentTimeMillis() - verifieLe < 120_000) { base = it; return } }
        synchronized(Relais::class.java) {
            derniereBonne?.let { if (System.currentTimeMillis() - verifieLe < 120_000) { base = it; return } }
            val toutes = (listOfNotNull(derniereBonne, cfg.dernierRelais.ifEmpty { null }) + Config.liste(cfg.relaisUrls)).distinct()
                .filter { it in Config.liste(cfg.relaisUrls) || it == derniereBonne }
            // Toutes les adresses en même temps : la première qui répond gagne
            val u = Http.premiereQuiRepond(toutes) { Http.requete("$it/etat", jeton = jeton, delaiMs = 5_000).code == 200 }
            if (u != null) {
                base = u; derniereBonne = u; verifieLe = System.currentTimeMillis()
                if (cfg.dernierRelais != u) cfg.dernierRelais = u
                return
            }
        }
        derniereBonne = null
        throw Injoignable("relais injoignable : le serveur est-il allumé ?")
    }

    private fun get(chemin: String, delaiMs: Int = 15_000): JSONObject {
        val r = Http.requete(base + chemin, jeton = jeton, delaiMs = delaiMs)
        if (r.code != 200) throw ErreurHttp(r.code, chemin.substringBefore('?'))
        return JSONObject(r.texte)
    }

    /** Recopie dans l'archive tout ce que le relais a de nouveau. */
    /** « supprime » vaut 1 ou true selon les lignes. */
    private fun retire(l: JSONObject) = l.optBoolean("supprime", false) || l.optInt("supprime", 0) == 1

    fun synchroniser(archive: Archive): Int {
        connecter()
        runCatching { archive.purgerEchosElement() }
        var apres = archive.curseur("element.seq")?.toLongOrNull() ?: 0
        // Une seule fois : relire depuis le début des réactions reprises par le relais (le 17/11, à partir du n° ~746 000)
        if (archive.curseur("element.reactions") == null) {
            if (apres > 745_000) apres = 745_000
            archive.definirCurseur("element.reactions", "1")
        }
        var total = 0
        while (true) {
            val j = get("/messages?apres=$apres&limite=2000&reactions=1", 30_000)
            val lignes = j.optJSONArray("messages")?.objets() ?: break
            if (lignes.isEmpty()) break
            val convs = HashMap<String, Conversation>()
            val lot = ArrayList<Message>()
            val supprimes = ArrayList<String>()
            val reactions = ArrayList<Reaction>()
            val reactionsRetirees = ArrayList<String>()
            for (l in lignes) {
                // « ~… » = écho provisoire d'un message envoyé : le vrai message arrive ensuite
                val eid = l.optString("event_id").takeIf { it.isNotEmpty() && !it.startsWith("~") } ?: continue
                val salon = l.optString("salon").takeIf { it.isNotEmpty() } ?: continue
                val cle = "Element:$eid"
                // Réaction reçue (contact, ou vous depuis Element) : { cible, cle = emoji, auteur, de_moi, supprime }
                if (l.optString("type") == "reaction") {
                    if (retire(l)) { reactionsRetirees.add(cle); continue }
                    val cible = l.optString("cible").takeIf { it.isNotEmpty() } ?: continue
                    val emoji = l.optString("cle").takeIf { it.isNotEmpty() } ?: continue
                    val moi = l.optInt("de_moi") == 1
                    reactions.add(Reaction(cle, "Element:$cible", cleConv(Source.ELEMENT, salon), emoji,
                        if (moi) "Vous" else l.optString("auteur").ifEmpty { "Quelqu'un" }, moi))
                    continue
                }
                if (retire(l)) { supprimes.add(cle); continue }
                val conv = Conversation(cleConv(Source.ELEMENT, salon), Source.ELEMENT, salon,
                    l.optString("nom_salon").takeIf { it.isNotEmpty() && it != "null" } ?: "Element",
                    l.optInt("est_groupe") == 1, 0, emptyList())
                convs[conv.cle] = conv
                val type = l.optString("type").ifEmpty { "texte" }
                var duree: Double? = null
                var media: String? = null
                l.optString("media").takeIf { it.isNotEmpty() && it != "null" }?.let { brut ->
                    runCatching { JSONObject(brut) }.getOrNull()?.let { md ->
                        duree = md.ts("duree")?.let { it / 1000.0 }
                        val mime = md.optString("mimetype").ifEmpty { if (type == "audio") "audio/ogg" else "application/octet-stream" }
                        media = "element:$eid#$mime#" + md.optString("nom").replace("#", "")
                    }
                }
                val deMoi = l.optInt("de_moi") == 1
                // Réponse : message cité, si le relais le fournit (champ reponse_a)
                val cite = l.optString("reponse_a").takeIf { it.startsWith("$") }?.let { "Element:$it" }
                val geo = l.optString("geo").takeIf { it.startsWith("geo:") }
                val fil = l.optString("fil").takeIf { it.startsWith("$") }?.let { "Element:$it" }
                // Mise en forme (formatted_body, sans <mx-reply>) si le relais la fournit
                val html = l.optString("html").takeIf { it != "null" && it.contains('<') }
                    ?.replace(Regex("(?s)<mx-reply>.*?</mx-reply>"), "")
                lot.add(Message(cle, conv.cle, l.ts("ts") ?: 0, deMoi,
                    if (deMoi) "Vous" else l.optString("auteur").ifEmpty { "?" },
                    if (cite != null) sansCitation(l.optString("texte")) else l.optString("texte"), type, media, duree,
                    Extra.de("cite" to cite, "geo" to geo, "fil" to fil, "html" to html)))
            }
            archive.enregistrerConversations(convs.values.toList())
            archive.enregistrerMessages(lot)
            archive.supprimerMessages(supprimes)
            archive.enregistrerReactions(reactions)
            reactionsRetirees.forEach { archive.oublierReactionCle(it) }
            total += lot.size
            apres = j.optLong("dernier", apres)
            archive.definirCurseur("element.seq", apres.toString())
            if (lignes.size < 2000 || total >= MAX_PAR_PASSAGE) break
        }
        return total
    }

    /** Position de lecture sur vos autres appareils Element : conversation → date. */
    fun lus(): Pair<Int, Map<String, Long>> {
        connecter()
        val j = get("/lus")
        val r = HashMap<String, Long>()
        for (l in j.optJSONArray("salons")?.objets() ?: emptyList()) {
            val salon = l.optString("salon").takeIf { it.isNotEmpty() } ?: continue
            r[cleConv(Source.ELEMENT, salon)] = l.ts("ts") ?: continue
        }
        return j.optInt("lus_version") to r
    }

    /** Attente longue : le relais répond dès qu'un message arrive ou que vos lectures changent. */
    fun attendre(apres: Long, lusVersion: Int?): Pair<Boolean, Int> {
        connecter()
        var chemin = "/messages?apres=$apres&attendre=25&limite=1"
        if (lusVersion != null) chemin += "&lus_version=$lusVersion"
        val j = get(chemin, 45_000)
        val v = if (j.has("lus_version")) j.optInt("lus_version") else (lusVersion ?: 0)
        val msgs = j.optJSONArray("messages")?.length() ?: 0
        // Nouvelle invitation (ou acceptée / refusée ailleurs) : le relais change « invitations_version »
        val inv = if (j.has("invitations_version")) j.optInt("invitations_version") else null
        val invChange = inv != null && versionInvitations != null && inv != versionInvitations
        if (inv != null) versionInvitations = inv
        return (msgs > 0 || invChange || (lusVersion != null && v != lusVersion)) to v
    }

    /** Salons de la passerelle WhatsApp → identifiant WhatsApp (numéro@s.whatsapp.net ou groupe@g.us). */
    fun salonsWhatsApp(): Map<String, String> {
        connecter()
        val r = HashMap<String, String>()
        val j = get("/whatsapp/salons")
        for (s in j.optJSONArray("salons")?.objets() ?: emptyList()) {
            val salon = s.optString("salon"); val jid = s.optString("jid")
            if (salon.isNotEmpty() && jid.isNotEmpty()) r[salon] = jid
        }
        // Salon des statuts (absent tant qu'aucun statut n'est arrivé) : conversation en lecture seule
        j.optString("statuts").takeIf { it.startsWith("!") }?.let { r[it] = "status@broadcast" }
        return r
    }

    /** Télécharge (et déchiffre côté relais) le média d'un message Element — lecture seule. */
    fun media(eventId: String): ByteArray {
        connecter()
        val r = Http.requete("$base/media?event=${Http.enc(eventId)}", jeton = jeton, delaiMs = 30_000)
        if (r.code != 200) throw ErreurHttp(r.code, "média")
        return r.corps
    }

    /**
     * Envoie une réponse Element — UNIQUEMENT sur le bouton « Envoyer ».
     * html : mise en forme (formatted_body Matrix), ignorée par un relais qui ne la connaît pas encore.
     */
    fun envoyer(salon: String, texte: String, reponseA: String?, html: String? = null): String {
        connecter()
        val d = JSONObject().put("salon", salon).put("texte", if (html != null) MiseEnForme.texteSimple(texte) else texte)
        if (html != null) d.put("html", html)
        if (reponseA != null) d.put("reponse_a", reponseA)
        val r = Http.requete("$base/envoyer", "POST", jeton, d.toString(), 20_000)
        if (r.code != 200) throw ErreurHttp(r.code, "envoi")
        return runCatching { JSONObject(r.texte).optString("event_id") }.getOrDefault("")
    }

    /**
     * Envoie une photo, une vidéo, un vocal ou un fichier dans Element — UNIQUEMENT sur « Envoyer » de l'aperçu.
     * type : image, video, audio, fichier. Renvoie l'identifiant du message.
     */
    fun envoyerMedia(salon: String, octets: ByteArray, nom: String, mimetype: String, type: String,
                     dureeMs: Long? = null, largeur: Int? = null, hauteur: Int? = null): String {
        connecter()
        val d = JSONObject().put("salon", salon).put("nom", nom).put("mimetype", mimetype).put("type", type)
            .put("donnees", android.util.Base64.encodeToString(octets, android.util.Base64.NO_WRAP))
        if (dureeMs != null) d.put("duree", dureeMs)
        if (largeur != null && largeur > 0) d.put("largeur", largeur)
        if (hauteur != null && hauteur > 0) d.put("hauteur", hauteur)
        val r = Http.requete("$base/envoyer-media", "POST", jeton, d.toString(), 120_000)
        if (r.code == 413) throw Exception("fichier trop lourd pour le relais (50 Mo au plus)")
        if (r.code == 404) throw Exception("le relais Element ne sait pas encore envoyer de fichiers")
        if (r.code != 200) throw ErreurHttp(r.code, "envoi du fichier")
        return runCatching { JSONObject(r.texte).optString("event_id") }.getOrDefault("")
    }

    /** Modifie un de VOS messages texte Element (m.replace) — UNIQUEMENT sur « Enregistrer la modification ». */
    fun modifier(salon: String, eventId: String, texte: String, html: String? = null) {
        connecter()
        val d = JSONObject().put("salon", salon).put("event_id", eventId).put("texte", if (html != null) MiseEnForme.texteSimple(texte) else texte)
        if (html != null) d.put("html", html)
        val r = Http.requete("$base/modifier", "POST", jeton, d.toString(), 20_000)
        when (r.code) {
            200 -> {}
            403 -> throw Exception("seuls vos propres messages peuvent être modifiés")
            404 -> throw Exception("message introuvable (ou relais pas encore à jour)")
            else -> throw ErreurHttp(r.code, "modification")
        }
    }

    /**
     * Marque lu dans Element, en PRIVÉ seulement (m.read.private / m.fully_read) :
     * vos contacts ne voient pas que vous avez lu. Appelé quand vous lisez dans Messagerie.
     */
    // MARK: Mon profil (nom affiché sur chaque réseau)

    data class Profil(val reseau: String, val nom: String, val identifiant: String, val connecte: Boolean, val modifiable: Boolean, val raison: String, val max: Int = 64)

    fun profils(): Pair<List<Profil>, Int> {
        connecter()
        val j = get("/profil", 15_000)
        val o = j.optJSONObject("profils") ?: JSONObject()
        val maxGeneral = j.optInt("nom_max", 64)
        val l = o.keys().asSequence().map { k ->
            val p = o.optJSONObject(k) ?: JSONObject()
            // Longueur maximale propre à chaque réseau (25 WhatsApp, 26 Signal, 64 Element), sinon la valeur générale
            Profil(k, p.optString("nom"), p.optString("identifiant"), p.optBoolean("connecte"), p.optBoolean("modifiable"), p.optString("raison"),
                p.optInt("nom_max", maxGeneral))
        }.toList()
        return l to maxGeneral
    }

    /** Change VOTRE nom affiché sur ce réseau — uniquement sur appui explicite. */
    fun changerNomProfil(reseau: String, nom: String) {
        connecter()
        val r = Http.requete("$base/profil", "POST", jeton, JSONObject().put("reseau", reseau).put("nom", nom).toString(), 30_000)
        if (r.code != 200) {
            val j = runCatching { JSONObject(r.texte) }.getOrNull()
            throw Exception(j?.optString("erreur")?.ifBlank { null } ?: j?.optString("detail")?.ifBlank { null } ?: when (r.code) {
                409 -> "réseau non connecté"; 501 -> "non pris en charge"; 502 -> "refusé par la passerelle"; else -> "erreur ${r.code}"
            })
        }
    }

    // MARK: Reconnexion WhatsApp par code d'association (le relais parle à la passerelle du serveur)

    data class Association(val id: String, val code: String)

    /** Demande un code d'association pour ce numéro (à saisir dans WhatsApp > Appareils connectés > Lier avec le numéro). */
    fun demarrerConnexionWhatsApp(telephone: String): Association {
        connecter()
        val r = Http.requete("$base/whatsapp/connexion/demarrer", "POST", jeton, JSONObject().put("telephone", telephone).toString(), 100_000)   // jusqu'à ~60 s côté WhatsApp
        val j = runCatching { JSONObject(r.texte) }.getOrNull()
        if (r.code != 200 || j == null) throw Exception(listOfNotNull(j?.optString("erreur")?.ifBlank { null }, j?.optString("detail")?.ifBlank { null }).joinToString(" : ").ifBlank { null }
            ?: if (r.code == 404) "le relais du serveur ne gère pas encore la reconnexion" else "erreur ${r.code}")
        val code = j.optString("code")
        if (code.isBlank()) throw Exception(j.optString("detail").ifBlank { "aucun code reçu" })
        return Association(j.optString("id"), code)
    }

    /** « attente », « connecte » ou « erreur », avec un détail. Attend au plus ~25 s côté serveur. */
    fun etatConnexionWhatsApp(id: String): Pair<String, String> {
        connecter()
        val r = Http.requete("$base/whatsapp/connexion/etat?attendre=20&id=" + Http.enc(id), jeton = jeton, delaiMs = 40_000)
        if (r.code == 404) return "erreur" to "Demande expirée sur le serveur. Demandez un nouveau code."
        val j = runCatching { JSONObject(r.texte) }.getOrNull() ?: return "erreur" to "réponse illisible (${r.code})"
        return j.optString("etat", "erreur") to j.optString("detail")
    }

    fun annulerConnexionWhatsApp(id: String) {
        connecter()
        runCatching { Http.requete("$base/whatsapp/connexion/annuler", "POST", jeton, JSONObject().put("id", id).toString(), 10_000) }
    }

    /** Lu Element PUBLIC (m.read + m.fully_read) : choix d'Alain du 24/11, le contact voit que c'est lu. */
    fun luPublic(salon: String, eventId: String) {
        connecter()
        val d = JSONObject().put("salon", salon).put("event_id", eventId)
        val r = Http.requete("$base/lu", "POST", jeton, d.toString(), 10_000)
        if (r.code != 200) throw ErreurHttp(r.code, "lu")
    }

    /** Accusés de lecture des contacts dans un salon Element : (identifiant, date de lecture). */
    fun accuses(salon: String): List<Pair<String, Long>> {
        connecter()
        val a = get("/accuses?salon=" + Http.enc(salon), 10_000).optJSONArray("lecteurs") ?: return emptyList()
        for (i in 0 until a.length()) a.optJSONObject(i)?.let { o ->
            val id = o.optString("id"); val nom = o.optString("nom")
            if (id.startsWith("@") && nom.isNotEmpty() && !nom.startsWith("@")) Moteur.apprendreNomElement(id, nom)
        }
        return (0 until a.length()).mapNotNull { i -> a.optJSONObject(i)?.let { it.optString("id") to it.optLong("ts") }?.takeIf { it.second > 0 } }
    }

    /** Noms des membres connus du relais (GET /noms : {"noms": {"@id": "Nom"}}). Vide si le relais ne l'a pas encore. Lecture seule. */
    fun noms(): Map<String, String> = runCatching {
        connecter()
        val o = get("/noms", 10_000).optJSONObject("noms") ?: return emptyMap()
        o.keys().asSequence().associateWith { o.optString(it) }.filterValues { it.isNotEmpty() && !it.startsWith("@") }
    }.getOrDefault(emptyMap())

    fun luPrive(salon: String, eventId: String) {
        connecter()
        val d = JSONObject().put("salon", salon).put("event_id", eventId)
        val r = Http.requete("$base/lu-prive", "POST", jeton, d.toString(), 10_000)
        if (r.code != 200) throw ErreurHttp(r.code, "lu privé")
    }

    /** Qui écrit dans ce salon Element (lecture seule ; rien n'est envoyé). null si le relais ne le sait pas. */
    fun saisie(salon: String): List<String>? {
        connecter()
        val r = Http.requete("$base/saisie?salon=${Http.enc(salon)}", jeton = jeton, delaiMs = 8_000)
        if (r.code != 200) return null
        return JSONObject(r.texte).optJSONArray("ecrivent")?.let { a ->
            (0 until a.length()).mapNotNull { a.optJSONObject(it)?.optString("nom")?.ifEmpty { null } }
        }
    }

    /** Votre statut de présence Element (offline / unavailable / online), choisi dans les Réglages. */
    fun presence(etat: String) {
        connecter()
        val r = Http.requete("$base/presence", "POST", jeton, JSONObject().put("presence", etat).toString(), 10_000)
        if (r.code != 200) throw ErreurHttp(r.code, "présence")
    }

    /** Supprime pour tout le monde un de VOS messages Element — UNIQUEMENT après votre confirmation. */
    fun supprimer(salon: String, eventId: String) {
        connecter()
        val r = Http.requete("$base/supprimer", "POST", jeton, JSONObject().put("salon", salon).put("event_id", eventId).toString(), 15_000)
        if (r.code != 200) throw ErreurHttp(r.code, "suppression")
    }

    /** Pose votre réaction (emoji) sur un message Element — UNIQUEMENT sur votre appui. Renvoie l'identifiant de la réaction. */
    fun reagir(salon: String, eventId: String, emoji: String): String {
        connecter()
        val d = JSONObject().put("salon", salon).put("event_id", eventId).put("cle", emoji)
        val r = Http.requete("$base/reagir", "POST", jeton, d.toString(), 15_000)
        if (r.code != 200) throw ErreurHttp(r.code, "réaction")
        return runCatching { JSONObject(r.texte).optString("event_id") }.getOrDefault("")
    }

    /** Retire votre réaction Element (identifiant de la réaction) — UNIQUEMENT sur votre appui. */
    fun retirerReaction(salon: String, idReaction: String) {
        connecter()
        val r = Http.requete("$base/retirer-reaction", "POST", jeton, JSONObject().put("salon", salon).put("event_id", idReaction).toString(), 15_000)
        if (r.code != 200) throw ErreurHttp(r.code, "retrait de réaction")
    }

    /** Personne Element trouvée dans l'annuaire (membres de vos salons + annuaire du serveur). */
    data class Personne(val id: String, val nom: String)

    /** Recherche une personne Element par nom (lecture seule). Liste vide si le relais ne connaît pas la route. */
    fun annuaire(q: String): List<Personne> {
        connecter()
        val r = Http.requete("$base/annuaire?q=" + Http.enc(q), jeton = jeton, delaiMs = 10_000)
        if (r.code != 200) return emptyList()
        return JSONObject(r.texte).optJSONArray("utilisateurs")?.objets()?.mapNotNull { o ->
            val id = o.optString("id").takeIf { it.startsWith("@") } ?: return@mapNotNull null
            Personne(id, o.optString("nom").takeIf { it.isNotEmpty() && it != "null" } ?: id)
        } ?: emptyList()
    }

    /**
     * Discussion à deux avec cette personne : la reprend si elle existe, sinon la crée (la personne reçoit
     * une invitation, aucun message). Appelé seulement sur un appui de l'utilisateur. Renvoie (salon, nom).
     */
    fun discussion(utilisateur: String): Pair<String, String> {
        connecter()
        val r = Http.requete("$base/discussion", "POST", jeton, JSONObject().put("utilisateur", utilisateur).toString(), 30_000)
        if (r.code == 404) throw Exception("le relais ne sait pas encore ouvrir de discussion (mettre à jour le relais)")
        if (r.code != 200) throw ErreurHttp(r.code, "discussion")
        val j = JSONObject(r.texte)
        val salon = j.optString("salon").takeIf { it.startsWith("!") } ?: throw Exception("réponse du relais incomplète")
        return salon to (j.optString("nom").takeIf { it.isNotEmpty() && it != "null" } ?: utilisateur)
    }

    // MARK: Invitations aux groupes Element — accepter, refuser, inviter : UNIQUEMENT sur un appui de l'utilisateur

    /** Invitation reçue : salon, nom du groupe, qui invite, groupe ou discussion à deux, nombre de membres, date. */
    data class Invitation(val salon: String, val nom: String, val parId: String, val parNom: String,
                          val estGroupe: Boolean, val membres: Int, val ts: Long, val sujet: String)

    /** Invitations en attente (lecture seule). null si le relais ne connaît pas encore la route. */
    fun invitations(): List<Invitation>? {
        connecter()
        val r = Http.requete("$base/invitations", jeton = jeton, delaiMs = 10_000)
        if (r.code == 404) return null
        if (r.code != 200) throw ErreurHttp(r.code, "invitations")
        return JSONObject(r.texte).optJSONArray("invitations")?.objets()?.mapNotNull { o ->
            val salon = o.optString("salon").takeIf { it.startsWith("!") } ?: return@mapNotNull null
            val parId = o.optString("invite_par").takeIf { it != "null" }.orEmpty()
            val parNom = o.optString("invite_par_nom").takeIf { it.isNotEmpty() && it != "null" } ?: parId.removePrefix("@").substringBefore(':')
            Invitation(salon, o.optString("nom").takeIf { it.isNotEmpty() && it != "null" } ?: parNom.ifEmpty { "Groupe Element" },
                parId, parNom, o.optBoolean("est_groupe", true), o.optInt("membres", 0), o.optLong("ts", 0),
                o.optString("sujet").takeIf { it != "null" }.orEmpty())
        } ?: emptyList()
    }

    private fun erreurDe(r: Http.Reponse, defaut: String): Exception {
        val j = runCatching { JSONObject(r.texte) }.getOrNull()
        return Exception(j?.optString("erreur")?.ifBlank { null } ?: j?.optString("detail")?.ifBlank { null } ?: when (r.code) {
            403 -> "refusé par le serveur (droits insuffisants)"
            404 -> "le relais ne gère pas encore les invitations (mettre à jour le relais)"
            else -> "$defaut (erreur ${r.code})"
        })
    }

    /** Rejoint le groupe où vous êtes invité — UNIQUEMENT sur « Rejoindre ». Renvoie le nom du salon. */
    fun accepterInvitation(salon: String): String {
        connecter()
        val r = Http.requete("$base/invitation/accepter", "POST", jeton, JSONObject().put("salon", salon).toString(), 45_000)
        if (r.code != 200) throw erreurDe(r, "impossible de rejoindre")
        return runCatching { JSONObject(r.texte).optString("nom") }.getOrDefault("").takeIf { it != "null" }.orEmpty()
    }

    /** Refuse l'invitation (le salon disparaît de vos invitations) — UNIQUEMENT après votre confirmation. */
    fun refuserInvitation(salon: String) {
        connecter()
        val r = Http.requete("$base/invitation/refuser", "POST", jeton, JSONObject().put("salon", salon).toString(), 20_000)
        if (r.code != 200) throw erreurDe(r, "impossible de refuser")
    }

    /** Quitte un groupe Element — UNIQUEMENT après votre confirmation « Quitter le groupe ». */
    fun quitter(salon: String) {
        connecter()
        val r = Http.requete("$base/quitter", "POST", jeton, JSONObject().put("salon", salon).toString(), 20_000)
        if (r.code == 404 && runCatching { JSONObject(r.texte).has("erreur") }.getOrDefault(false).not())
            throw Exception("le relais ne sait pas encore quitter un groupe (mettre à jour le relais)")
        if (r.code != 200) throw erreurDe(r, "impossible de quitter le groupe")
    }

    /** Invite quelqu'un dans un groupe Element existant — UNIQUEMENT après votre confirmation. */
    fun inviter(salon: String, utilisateur: String) {
        connecter()
        val r = Http.requete("$base/inviter", "POST", jeton, JSONObject().put("salon", salon).put("utilisateur", utilisateur).toString(), 20_000)
        if (r.code != 200) throw erreurDe(r, "invitation impossible")
    }

    /** Présence de l'autre membre de chaque salon Element à deux (lecture seule) : salon → online / unavailable / offline. */
    fun presences(): Map<String, String> {
        connecter()
        val o = get("/presences", 10_000).optJSONObject("presences") ?: return emptyMap()
        return o.keys().asSequence().associateWith { k -> o.optJSONObject(k)?.optString("presence").orEmpty() }
    }

    /** État d'une passerelle vu par le serveur : ok (true / false / null si inconnu), détail, depuis quand, vérifié quand. */
    data class EtatServeur(val ok: Boolean?, val detail: String, val depuis: Long?, val verifie: Long?)

    /**
     * Surveillance des passerelles par le serveur (lecture seule : rien n'est envoyé aux robots).
     * Renvoie l'état par messagerie et la date de la dernière sauvegarde de la configuration.
     */
    fun passerelles(): Pair<Map<Source, EtatServeur>, Long?> {
        connecter()
        val j = get("/passerelles", 10_000)
        val o = j.optJSONObject("passerelles") ?: JSONObject()
        val res = HashMap<Source, EtatServeur>()
        for (k in o.keys()) {
            val s = when (k.lowercase()) {
                "whatsapp" -> Source.WHATSAPP; "telegram" -> Source.TELEGRAM; "linkedin" -> Source.LINKEDIN; "signal" -> Source.SIGNAL
                "gmessages", "sms" -> Source.SMS; "element" -> Source.ELEMENT; else -> null
            } ?: continue
            val e = o.optJSONObject(k) ?: continue
            val ok = if (e.isNull("ok") || !e.has("ok")) null else e.optBoolean("ok")
            res[s] = EtatServeur(ok, e.optString("detail"), e.optLong("depuis").takeIf { it > 0 }, e.optLong("verifie").takeIf { it > 0 })
        }
        return res to j.optLong("derniere_sauvegarde").takeIf { it > 0 }
    }
}

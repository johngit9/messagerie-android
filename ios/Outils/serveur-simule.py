#!/usr/bin/env python3
"""Serveur simulé pour les tests automatiques de l'app iOS.

Imite, avec des données FICTIVES, un serveur Synapse et ses passerelles mautrix (WhatsApp, SMS, Telegram,
Signal, LinkedIn), le relais Element, le service Teams et Ollama, sur un seul port.
Toutes les écritures (POST/PUT/DELETE) sont notées dans un journal : GET /_test/journal.
Le contrôle final vérifie qu'aucun envoi n'a eu lieu sans appui de l'utilisateur et que les règles de
discrétion sont respectées (aucun indicateur de saisie, aucun accusé pour Telegram/Signal/LinkedIn).

Usage : python3 serveur-simule.py [port]   (8765 par défaut)
"""
import json
import os
import sys
import threading
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import urlparse, parse_qs, unquote

PORT = int(sys.argv[1]) if len(sys.argv) > 1 else 8765
ICI = os.path.dirname(os.path.abspath(__file__))
FIX = os.path.join(ICI, "fixtures")
JETON_MATRIX = "jeton-fictif-matrix"
JETON_RELAIS = "jeton-fictif-relais"
MOI = "@moi:exemple.test"
H = "exemple.test"

maintenant = int(time.time() * 1000)
MIN = 60_000

journal = []
verrou = threading.Lock()
donnees_compte = {}


def ev(eid, sender, ts, contenu, type_="m.room.message"):
    return {"event_id": eid, "sender": sender, "origin_server_ts": ts, "type": type_, "content": contenu}


def txt(corps, html=None):
    c = {"msgtype": "m.text", "body": corps}
    if html:
        c["format"] = "org.matrix.custom.html"
        c["formatted_body"] = html
    return c


CAMILLE = "@whatsapp_33600000001:" + H
PAUL = "@whatsapp_33600000002:" + H
PHARMA = "@gmessages_1:" + H
INCONNU = "@gmessages_2:" + H
LEO = "@telegram_1001:" + H
INES = "@signal_abc1:" + H
RECRUTEUR = "@linkedin_r1:" + H

SALONS = {
    "!wa1:" + H: {
        "nom": None,
        "membres": {MOI: "Moi", CAMILLE: "Camille Martin (WA)", "@whatsappbot:" + H: "WhatsApp bridge bot"},
        "evenements": [
            ev("$wa1-1", CAMILLE, maintenant - 180 * MIN, txt("Salut ! Tu es dispo samedi pour le déjeuner ?")),
            ev("$wa1-2", MOI, maintenant - 170 * MIN, txt("Oui avec plaisir 😊")),
            ev("$wa1-3", CAMILLE, maintenant - 160 * MIN, {"m.relates_to": {"rel_type": "m.annotation", "event_id": "$wa1-2", "key": "👍"}}, "m.reaction"),
            ev("$wa1-4", CAMILLE, maintenant - 30 * MIN, {"msgtype": "m.audio", "body": "Message vocal", "url": "mxc://" + H + "/vocal",
                                                         "info": {"mimetype": "audio/ogg", "duration": 3000, "size": 12137},
                                                         "org.matrix.msc3245.voice": {}}),
            ev("$wa1-5", CAMILLE, maintenant - 25 * MIN, txt("Super, 12 h 30 chez Léa ? Dis-moi vite 🙏")),
        ],
        "accuses": {"$wa1-2": {CAMILLE: maintenant - 165 * MIN}},
    },
    "!wa2:" + H: {
        "nom": "Famille",
        "membres": {MOI: "Moi", CAMILLE: "Camille Martin (WA)", PAUL: "Paul Bernard (WA)"},
        "evenements": [
            ev("$wa2-1", PAUL, maintenant - 300 * MIN, {"msgtype": "m.image", "body": "photo.png", "url": "mxc://" + H + "/photo",
                                                        "info": {"mimetype": "image/png", "w": 640, "h": 480, "size": 14405}}),
            ev("$wa2-2", PAUL, maintenant - 299 * MIN, txt("Les vacances 🌞")),
            ev("$wa2-3", CAMILLE, maintenant - 200 * MIN, txt("Trop belle ! On refait ça l'an prochain")),
        ],
        "accuses": {},
    },
    "!sms1:" + H: {
        "nom": None,
        "membres": {MOI: "Moi", PHARMA: "Pharmacie du Centre", "@gmessagesbot:" + H: "Google Messages bridge bot"},
        "evenements": [
            ev("$sms1-1", PHARMA, maintenant - 90 * MIN, txt("Bonjour, votre commande est prête. Bonne journée !")),
        ],
        "accuses": {},
    },
    "!sms2:" + H: {
        "nom": None,
        "membres": {MOI: "Moi", INCONNU: "+33 7 00 00 00 00"},
        "evenements": [
            ev("$sms2-1", INCONNU, maintenant - 60 * MIN,
               txt("Votre colis est en attente. Reglez 1,99 EUR de frais de livraison sur http://colis-exemple.test/suivi avant 24h.")),
        ],
        "accuses": {},
    },
    "!tg1:" + H: {
        "nom": None,
        "membres": {MOI: "Moi", LEO: "Léo", "@telegrambot:" + H: "Telegram bridge bot"},
        "evenements": [
            ev("$tg1-1", LEO, maintenant - 400 * MIN, txt("Le rendez-vous est **confirmé** pour jeudi", "Le rendez-vous est <strong>confirmé</strong> pour jeudi")),
            ev("$tg1-2", LEO, maintenant - 390 * MIN, {
                "org.matrix.msc3381.poll.start": {"question": {"org.matrix.msc1767.text": "Resto ce soir ?"}, "max_selections": 1,
                                                   "answers": [{"id": "a", "org.matrix.msc1767.text": "Pizza"},
                                                               {"id": "b", "org.matrix.msc1767.text": "Sushis"}]},
                "org.matrix.msc1767.text": "Resto ce soir ?"}, "org.matrix.msc3381.poll.start"),
            ev("$tg1-4", LEO, maintenant - 385 * MIN, txt("Le menu est sur https://example.com et le robot de réservation t.me/exemple_resa_bot")),
            ev("$tg1-3", MOI, maintenant - 380 * MIN, txt("Je regarde et je te dis")),
        ],
        "accuses": {"$tg1-3": {LEO: maintenant - 379 * MIN}},
        "etat": {"m.room.pinned_events": {"pinned": ["$tg1-1"]}},
    },
    "!sig1:" + H: {
        "nom": None,
        "membres": {MOI: "Moi", INES: "Inès"},
        "evenements": [
            ev("$sig1-1", INES, maintenant - 50 * MIN, {"msgtype": "m.file", "body": "compte-rendu.pdf", "url": "mxc://" + H + "/pdf",
                                                       "info": {"mimetype": "application/pdf", "size": 800}}),
            ev("$sig1-2", INES, maintenant - 49 * MIN, txt("Tu as reçu mon document ? Peux-tu le relire avant demain ?")),
        ],
        "accuses": {},
        "etat": {"com.beeper.disappearing_timer": {"type": "after_send", "timer": 604800000}},
    },
    "!sig2:" + H: {
        "nom": None,
        "membres": {MOI: "Moi", "@signal_cam2:" + H: "Martin Camille"},
        "evenements": [
            ev("$sig2-1", "@signal_cam2:" + H, maintenant - 3000 * MIN, txt("Voici mon numéro Signal")),
            ev("$sig2-2", MOI, maintenant - 2990 * MIN, txt("Bien reçu, merci")),
        ],
        "accuses": {},
    },
    "!li1:" + H: {
        "nom": None,
        "membres": {MOI: "Moi", RECRUTEUR: "Recruteur Exemple"},
        "evenements": [
            ev("$li1-1", RECRUTEUR, maintenant - 1500 * MIN, txt("Bonjour, votre profil nous intéresse pour un poste. Seriez-vous disponible pour un échange ?")),
        ],
        "accuses": {},
    },
}

WHATSAPP_JID = {"!wa1:" + H: "33600000001@s.whatsapp.net", "!wa2:" + H: "120363000000000001@g.us"}

ELEMENT = [
    {"seq": 1, "event_id": "$el-1", "salon": "!el1:" + H, "nom_salon": "Équipe projet", "est_groupe": 1, "ts": maintenant - 240 * MIN,
     "auteur": "Marie Durand", "de_moi": 0, "type": "texte", "texte": "Réunion demain 10 h, salle B. Qui peut préparer le point budget ?"},
    {"seq": 2, "event_id": "$el-2", "salon": "!el1:" + H, "nom_salon": "Équipe projet", "est_groupe": 1, "ts": maintenant - 230 * MIN,
     "auteur": "Vous", "de_moi": 1, "type": "texte", "texte": "Je m'en occupe", "html": "Je m'en <em>occupe</em>"},
    {"seq": 3, "event_id": "$el-r1", "salon": "!el1:" + H, "type": "reaction", "cible": "$el-2", "cle": "🎉", "auteur": "Marie Durand", "de_moi": 0,
     "ts": maintenant - 229 * MIN},
    {"seq": 4, "event_id": "$el-3", "salon": "!el1:" + H, "nom_salon": "Équipe projet", "est_groupe": 1, "ts": maintenant - 20 * MIN,
     "auteur": "Thomas Petit", "de_moi": 0, "type": "texte", "texte": "@Moi tu peux m'envoyer les chiffres du trimestre ?"},
]

TEAMS = [
    {"seq": 1, "id": "t1", "conversation": "19:conv-exemple", "nom_conversation": "Service informatique", "est_groupe": True,
     "ts": maintenant - 600 * MIN, "auteur": "Support", "de_moi": False, "texte": "La maintenance du réseau aura lieu vendredi soir."},
]


def journaliser(methode, chemin, corps):
    with verrou:
        journal.append({"methode": methode, "chemin": chemin, "corps": corps[:2000], "ts": int(time.time() * 1000)})


class Gestion(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"

    def log_message(self, fmt, *args):
        sys.stderr.write("[simulé] " + (fmt % args) + "\n")

    # --- réponses ---
    def json(self, code, obj):
        b = json.dumps(obj, ensure_ascii=False).encode("utf-8")
        self.send_response(code)
        self.send_header("Content-Type", "application/json; charset=utf-8")
        self.send_header("Content-Length", str(len(b)))
        self.end_headers()
        self.wfile.write(b)

    def fichier(self, nom, mime):
        with open(os.path.join(FIX, nom), "rb") as f:
            b = f.read()
        self.send_response(200)
        self.send_header("Content-Type", mime)
        self.send_header("Content-Length", str(len(b)))
        self.end_headers()
        self.wfile.write(b)

    def jeton(self):
        a = self.headers.get("Authorization", "")
        return a[7:] if a.startswith("Bearer ") else ""

    def corps(self):
        n = int(self.headers.get("Content-Length") or 0)
        return self.rfile.read(n).decode("utf-8", "replace") if n else ""

    # --- méthodes ---
    def do_GET(self):
        self.traiter("GET", "")

    def do_POST(self):
        self.traiter("POST", self.corps())

    def do_PUT(self):
        self.traiter("PUT", self.corps())

    def do_DELETE(self):
        self.traiter("DELETE", self.corps())

    def traiter(self, methode, corps):
        u = urlparse(self.path)
        chemin = u.path
        q = {k: v[0] for k, v in parse_qs(u.query).items()}
        if methode != "GET":
            journaliser(methode, self.path, corps)
        try:
            if chemin == "/_test/journal":
                with verrou:
                    return self.json(200, {"journal": journal})
            if chemin.startswith("/_matrix/"):
                return self.matrix(methode, chemin, q, corps)
            if chemin.startswith("/api/"):
                return self.ollama(methode, chemin, corps)
            if chemin.startswith("/teams/"):
                if self.jeton() != JETON_RELAIS:
                    return self.json(401, {"erreur": "jeton"})
                return self.teams(chemin, q)
            if self.jeton() != JETON_RELAIS and not chemin.startswith("/appairage/"):
                return self.json(401, {"erreur": "jeton refusé"})
            return self.relais(methode, chemin, q, corps)
        except BrokenPipeError:
            pass
        except Exception as e:  # noqa
            sys.stderr.write(f"[simulé] erreur {e!r} sur {self.path}\n")
            return self.json(500, {"erreur": str(e)})

    # --- Matrix ---
    def matrix(self, methode, chemin, q, corps):
        if "/media/" in chemin:
            nom = chemin.rsplit("/", 1)[-1]
            if nom == "vocal":
                return self.fichier("vocal.ogg", "audio/ogg")
            if nom == "pdf":
                return self.fichier("document.pdf", "application/pdf")
            return self.fichier("photo.png", "image/png")
        if self.jeton() != JETON_MATRIX:
            return self.json(401, {"errcode": "M_UNKNOWN_TOKEN"})
        p = chemin.split("/")
        if chemin.endswith("/account/whoami"):
            return self.json(200, {"user_id": MOI})
        if chemin.endswith("/joined_rooms"):
            return self.json(200, {"joined_rooms": list(SALONS.keys()) + ["!gestion:" + H]})
        if chemin.endswith("/sync"):
            return self.sync(q)
        if "/account_data/" in chemin:
            type_ = unquote(p[-1])
            if methode == "PUT":
                donnees_compte[type_] = json.loads(corps or "{}")
                return self.json(200, {})
            if type_ in donnees_compte:
                return self.json(200, donnees_compte[type_])
            return self.json(404, {"errcode": "M_NOT_FOUND"})
        if "/presence/" in chemin:
            return self.json(200, {})
        if "/rooms/" in chemin:
            i = p.index("rooms")
            salon = unquote(p[i + 1])
            reste = p[i + 2:]
            s = SALONS.get(salon)
            if reste[:1] == ["joined_members"]:
                if not s:
                    return self.json(200, {"joined": {MOI: {"display_name": "Moi"}}})
                return self.json(200, {"joined": {u: {"display_name": n} for u, n in s["membres"].items()}})
            if reste[:2] == ["state", "m.room.name"]:
                if s and s["nom"]:
                    return self.json(200, {"name": s["nom"]})
                return self.json(404, {"errcode": "M_NOT_FOUND"})
            if reste[:1] == ["state"]:
                t = unquote(reste[1]) if len(reste) > 1 else ""
                if s and t in s.get("etat", {}):
                    return self.json(200, s["etat"][t])
                return self.json(404, {"errcode": "M_NOT_FOUND"})
            if reste[:1] == ["messages"]:
                if not s or q.get("from"):
                    return self.json(200, {"chunk": [], "start": "t0"})
                filtre = q.get("filter", "")
                evs = list(reversed(s["evenements"]))
                if "m.reaction" in filtre and '"types":["m.reaction"]' in filtre.replace(" ", ""):
                    evs = [e for e in evs if e["type"] == "m.reaction"]
                return self.json(200, {"chunk": evs, "start": "t0", "end": "fin-" + salon})
            if reste[:1] == ["event"]:
                eid = unquote(reste[1])
                for e in (s or {}).get("evenements", []):
                    if e["event_id"] == eid:
                        return self.json(200, e)
                return self.json(404, {"errcode": "M_NOT_FOUND"})
            if reste[:1] in (["send"], ["redact"], ["read_markers"], ["receipt"], ["typing"], ["leave"], ["invite"], ["kick"]):
                return self.json(200, {"event_id": "$simule-" + str(len(journal))})
        if "/relations/" in chemin:
            return self.json(200, {"chunk": []})
        if "/profile/" in chemin:
            return self.json(200, {"displayname": "Contact"})
        if chemin.endswith("/join/" + p[-1]):
            return self.json(200, {"room_id": unquote(p[-1])})
        return self.json(404, {"errcode": "M_UNRECOGNIZED", "error": chemin})

    def sync(self, q):
        since = q.get("since")
        if since:
            # Pas de nouveauté : attente courte pour imiter le long-poll.
            attente = min(int(q.get("timeout", "0") or 0) / 1000, 3)
            time.sleep(attente)
            return self.json(200, {"next_batch": "s2", "rooms": {"join": {}}})
        join = {}
        for sid, s in SALONS.items():
            recus = {}
            for eid, lecteurs in s["accuses"].items():
                recus[eid] = {"m.read": {u: {"ts": ts} for u, ts in lecteurs.items()}}
            join[sid] = {
                "timeline": {"events": [e for e in s["evenements"] if e["type"] != "m.reaction"][-20:], "limited": False, "prev_batch": "p-" + sid},
                "state": {"events": []},
                "ephemeral": {"events": [{"type": "m.receipt", "content": recus}] if recus else []},
            }
        return self.json(200, {"next_batch": "s1", "rooms": {"join": join}})

    # --- Relais Element ---
    def relais(self, methode, chemin, q, corps):
        if chemin == "/etat":
            return self.json(200, {"ok": True, "version": "simulé"})
        if chemin == "/messages":
            apres = int(q.get("apres", "0") or 0)
            if q.get("attendre"):
                time.sleep(3)
                return self.json(200, {"messages": [], "dernier": apres, "lus_version": 1})
            lignes = [l for l in ELEMENT if l["seq"] > apres and (q.get("reactions") == "1" or l["type"] != "reaction")]
            return self.json(200, {"messages": lignes, "dernier": max([apres] + [l["seq"] for l in lignes]), "lus_version": 1})
        if chemin == "/lus":
            return self.json(200, {"lus_version": 1, "salons": []})
        if chemin == "/whatsapp/salons":
            return self.json(200, {"salons": [{"salon": k, "jid": v} for k, v in WHATSAPP_JID.items()]})
        if chemin == "/passerelles":
            return self.json(200, {"passerelles": {k: {"ok": True, "detail": "", "verifie": maintenant}
                                                   for k in ["whatsapp", "telegram", "linkedin", "signal", "gmessages"]}})
        if chemin == "/invitations":
            return self.json(200, {"invitations": [{"salon": "!inv1:" + H, "nom": "Club lecture", "invite_par": "@julie:" + H,
                                                    "invite_par_nom": "Julie", "est_groupe": True, "membres": 5, "ts": maintenant - 10 * MIN}]})
        if chemin == "/accuses":
            return self.json(200, {"lecteurs": [{"id": "@marie:" + H, "nom": "Marie Durand", "ts": maintenant - 100 * MIN}]})
        if chemin == "/presences":
            return self.json(200, {})
        if chemin == "/saisie":
            return self.json(200, {"ecrivent": []})
        if chemin == "/profil":
            return self.json(200, {"nom_max": 64, "profils": {
                "element": {"nom": "Moi", "identifiant": MOI, "connecte": True, "modifiable": True},
                "whatsapp": {"nom": "Moi", "identifiant": "+33 6 00 00 00 00", "connecte": True, "modifiable": False, "raison": "Modifiable dans WhatsApp"}}})
        if chemin == "/annuaire":
            return self.json(200, {"utilisateurs": [{"id": "@julie:" + H, "nom": "Julie Exemple"}]})
        if chemin == "/media":
            return self.fichier("photo.png", "image/png")
        if chemin == "/appairage" and methode == "POST":
            return self.json(200, {"code": "codefictif0123456789abcdef", "expire": maintenant + 180_000})
        if chemin == "/appairage-etat":
            return self.json(200, {"recupere": False, "expire": False})
        if methode == "POST":
            return self.json(200, {"event_id": "$relais-" + str(len(journal)), "ok": True})
        return self.json(404, {"erreur": "route inconnue du relais simulé"})

    # --- Teams ---
    def teams(self, chemin, q):
        if chemin == "/teams/etat":
            return self.json(200, {"lecture": {"conversations": 1, "messages": len(TEAMS)}})
        if chemin == "/teams/messages":
            apres = int(q.get("apres", "0") or 0)
            lignes = [l for l in TEAMS if l["seq"] > apres]
            return self.json(200, {"messages": lignes, "dernier": max([apres] + [l["seq"] for l in lignes]), "encore": False})
        return self.json(404, {})

    # --- Ollama ---
    def ollama(self, methode, chemin, corps):
        if chemin == "/api/tags":
            return self.json(200, {"models": [{"name": "qwen3:8b"}]})
        if chemin == "/api/chat":
            d = json.loads(corps or "{}")
            champs = d.get("format", {}).get("required", [])
            prompt = " ".join(m.get("content", "") for m in d.get("messages", []))
            if "resume" in champs:
                r = {"resume": "Résumé fictif : un contact attend votre réponse.", "actionRequise": "?" in prompt, "reponse": "Avec plaisir, c'est noté !"}
            elif "reponses" in champs:
                r = {"reponses": ["Oui, parfait !", "Je ne peux pas, on décale ?", "À quelle heure exactement ?"]}
            elif "spam" in champs:
                r = {"spam": "colis" in prompt.lower(), "raison": "demande de frais de livraison"}
            elif "traduction" in champs:
                r = {"traduction": "Texte traduit (fictif)", "langue": "Anglais"}
            elif "texte" in champs:
                r = {"texte": "Texte amélioré (fictif)."}
            else:
                r = {}
            return self.json(200, {"message": {"role": "assistant", "content": json.dumps(r, ensure_ascii=False)}, "done": True})
        return self.json(404, {})


if __name__ == "__main__":
    srv = ThreadingHTTPServer(("0.0.0.0", PORT), Gestion)
    srv.daemon_threads = True
    print(f"Serveur simulé sur le port {PORT}", flush=True)
    srv.serve_forever()

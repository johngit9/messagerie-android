#!/usr/bin/env python3
"""Vérifie le journal du serveur simulé après les tests : règles d'envoi et de discrétion."""
import json, sys, urllib.request
port = sys.argv[1] if len(sys.argv) > 1 else "8765"
j = json.load(urllib.request.urlopen(f"http://127.0.0.1:{port}/_test/journal"))["journal"]
interdits = []
for e in j:
    c, m = e["chemin"], e["methode"]
    if "/typing/" in c: interdits.append(("indicateur de saisie envoyé", e))
    if c.startswith("/envoyer") or c.startswith("/reagir") or c.startswith("/modifier") or c.startswith("/supprimer"): interdits.append(("envoi par le relais sans appui", e))
    if "/send/" in c and "m.room.message" in c: interdits.append(("message envoyé sans appui", e))
    if "/send/m.reaction" in c: interdits.append(("réaction envoyée sans appui", e))
    for salon in ["tg1", "sig1", "li1"]:
        if f"%21{salon}%3A" in c or f"!{salon}:" in c:
            if "read_markers" in c or "/receipt/" in c: interdits.append((f"accusé de lecture envoyé pour {salon}", e))
    if "/presence/" in c and '"online"' in e["corps"]: interdits.append(("présence « en ligne » envoyée sans choix", e))
print(f"{len(j)} écritures notées :")
for e in j: print(" ", e["methode"], e["chemin"][:140])
if interdits:
    print("\nÉCHEC — règles non respectées :")
    for r, e in interdits: print(" -", r, ":", e["methode"], e["chemin"])
    sys.exit(1)
print("\nOK : aucun envoi sans appui, aucune saisie, aucun accusé Telegram/Signal/LinkedIn, présence respectée.")

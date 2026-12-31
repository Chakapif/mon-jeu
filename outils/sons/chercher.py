#!/usr/bin/env python3
"""Cherche des clips de FSD50K par mots (titre et mots-clés), licences acceptées seulement.
    python3 outils/sons/chercher.py <metadata/dev_clips_info_FSD50K.json> mot [mot…] [-sauf mot…]
Tous les mots doivent y être ; aucun mot après -sauf. Une ligne par clip : numéro, licence, auteur, titre."""
import json, sys
fichier, mots = sys.argv[1], sys.argv[2:]
sauf = mots[mots.index("-sauf") + 1:] if "-sauf" in mots else []
mots = mots[:mots.index("-sauf")] if "-sauf" in mots else mots
for numero, i in json.load(open(fichier, encoding="utf8")).items():
    l = i["license"]
    if not ("zero" in l or "publicdomain" in l or "/by/" in l or "/by-nc/" in l):
        continue
    texte = (i["title"] + " " + " ".join(i["tags"])).lower()
    if all(m in texte for m in mots) and not any(m in texte for m in sauf):
        court = "CC0" if "zero" in l else ("BY-NC" if "by-nc" in l else "BY") + l.rstrip("/").split("/")[-1]
        print(numero, court, i["uploader"], "«", " ".join(i["title"].split())[:70], "»")

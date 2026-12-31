#!/usr/bin/env python3
"""Écrit docs/inventaire_release.md d'après outils/inventaire_release/inventaire.json.

    python3 outils/inventaire_release/ecrire.py

Une ligne par chose faite : est-elle dans main, et comment un joueur y arrive sans commande.
Le contrôle (rien ne manque, les rumeurs sont dites) est scripts/test_inventaire_release.gd.
"""
import json
import os
import sys

ICI = os.path.dirname(os.path.abspath(__file__))
RACINE = os.path.dirname(os.path.dirname(ICI))
SOURCE = os.path.join(ICI, "inventaire.json")
CIBLE = os.path.join(RACINE, "docs", "inventaire_release.md")

GENRES = [
    ("monde", "Mondes et cartes"), ("lieu", "Lieux"), ("boss", "Boss"), ("personnage", "Personnages"),
    ("bete", "Bêtes et ennemis"), ("sort", "Sorts et talents"), ("arme", "Armes, armures, objets"),
    ("metier", "Métiers"), ("voyage", "Moyens de voyager"), ("scene", "Scènes"),
    ("evenement", "Événements du monde"), ("effet", "Effets"), ("son", "Musiques et sons"), ("exception", "Hors de la release"),
]
ACCES = {
    "depart": "dès la partie neuve", "pied": "à pied", "portail": "par un portail",
    "marchand": "chez un marchand", "niveau": "en gagnant des niveaux (talents, N)",
    "hasard": "un événement du monde", "mort": "en mourant", "aucun": "**rien n'y mène**",
    "dehors": "pas dans la release",
}


def acces_en_clair(acces):
    if acces.startswith("quete:"):
        return "par la quête %s" % acces.split(":")[1]
    return ACCES[acces]


def main():
    choses = json.load(open(SOURCE, encoding="utf-8"))["choses"]
    choses = [c for c in choses if c.get("etat") != "réservé"]
    dedans = [c for c in choses if c.get("etat") == "dans l'histoire"]
    a_relier = [c for c in choses if c.get("etat") in ("à mettre dans l'histoire", "à vérifier")]
    dehors = [c for c in choses if c.get("etat") in ("plus tard", "hors de la release", "outil d'essai", "refusé")]
    lignes = [
        "# Inventaire de la release",
        "",
        "Écrit par `outils/inventaire_release/ecrire.py` d'après `outils/inventaire_release/inventaire.json` ;"
        " contrôlé par `scripts/test_inventaire_release.gd`. Ne pas modifier à la main.",
        "",
        "Chaque chose faite, et comment un joueur l'atteint sans aucune commande ni le panneau"
        " « À tester », depuis une partie neuve sur la carte d'essai.",
        "",
        "**%d choses : %d sur le chemin de l'histoire, %d à y mettre, %d hors de la release ; les autres sont partout (règles, outils du joueur).**" % (
            len(choses), len(dedans), len(a_relier), len(dehors)),
        "",
    ]
    for genre, titre in GENRES:
        du_genre = [c for c in choses if c["genre"] == genre]
        if not du_genre:
            continue
        lignes += ["## " + titre, "", "| Chose | Quête | État | Aujourd'hui, sans commande | Lien |", "|---|---|---|---|---|"]
        for c in du_genre:
            comment = acces_en_clair(c["acces"]) if c.get("acces") else ""
            if c.get("comment"):
                comment += " — " + c["comment"]
            quete = str(c.get("quete", "")) + (" — " + c["etape"] if c.get("etape") else "")
            lignes.append("| %s | %s | %s | %s | %s |" % (c["nom"], quete, c.get("etat", ""), comment, c.get("relier", "")))
        lignes.append("")
    donnees = json.load(open(SOURCE, encoding="utf-8"))
    lignes += ["## Ce qui était rangé pour plus tard", "", "| Chose | État | Ce qu'il en est |", "|---|---|---|"]
    for a in donnees.get("plus_tard", []):
        lignes.append("| %s | %s | %s |" % (a["chose"], a["etat"], a["detail"]))
    lignes += ["", "## Les brouillons ouverts", "", "| PR | Ce qu'elle porte | Verdict | Pourquoi |", "|---|---|---|---|"]
    for b in donnees.get("brouillons", []):
        lignes.append("| #%d | %s | %s | %s |" % (b["pr"], b["titre"], b["verdict"], b["detail"]))
    lignes.append("")
    inconnus = {c["genre"] for c in choses} - {g for g, _ in GENRES} - {"réservé"}
    if inconnus:
        sys.exit("genres inconnus : %s" % sorted(inconnus))
    texte = "\n".join(lignes)
    open(CIBLE, "w", encoding="utf-8").write(texte)
    print("écrit : %s (%d choses, %d atteignables, %d à relier, %d dehors)" % (
        os.path.relpath(CIBLE, RACINE), len(choses), len(dedans), len(a_relier), len(dehors)))


if __name__ == "__main__":
    main()

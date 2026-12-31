#!/usr/bin/env python3
"""L'épreuve du vérificateur : muet sur une copie complète, il retrouve un boss, un lieu et
un sort cachés exprès dans une autre copie.

    python3 outils/inventaire_release/epreuve.py

Les copies sont faites dans un dossier temporaire, effacé à la fin, même en cas d'erreur.
"""
import json
import os
import shutil
import subprocess
import sys
import tempfile

ICI = os.path.dirname(os.path.abspath(__file__))
RACINE = os.path.dirname(os.path.dirname(ICI))
A_COPIER = ["scripts/bdd/data", "scenes/mondes", "scenes/lieux", "scenes/effets", "outils/inventaire_release"]
CACHES = ["pnj:boss_cache_epreuve", "lieu:lieu_cache_epreuve", "sort:sort_cache_epreuve"]
## Une ligne réservée sans son contenu : une empreinte que rien ne porte plus.
EMPREINTE_ORPHELINE = "0000000000000000"


def copier(vers):
    for chemin in A_COPIER:
        shutil.copytree(os.path.join(RACINE, chemin), os.path.join(vers, chemin))


def verifier(dans):
    sortie = subprocess.run([sys.executable, "-I", os.path.join(dans, "outils/inventaire_release/verifier.py"), "--contenu"],
                            capture_output=True, text=True, timeout=60)
    return sortie.returncode, sortie.stdout


def cacher(dans):
    data = os.path.join(dans, "scripts/bdd/data")
    with open(os.path.join(data, "pnjs.json"), encoding="utf-8") as f:
        pnjs = json.load(f)
    pnjs.append({"id": "boss_cache_epreuve", "nom": "Boss caché"})
    with open(os.path.join(data, "pnjs.json"), "w", encoding="utf-8") as f:
        json.dump(pnjs, f)
    with open(os.path.join(data, "lieux_vivants", "lieu_cache_epreuve.json"), "w", encoding="utf-8") as f:
        json.dump({"nom": "Lieu caché"}, f)
    with open(os.path.join(data, "capacites.json"), encoding="utf-8") as f:
        sorts = json.load(f)
    sorts.append({"id": "sort_cache_epreuve", "nom": "Sort caché"})
    with open(os.path.join(data, "capacites.json"), "w", encoding="utf-8") as f:
        json.dump(sorts, f)


def main():
    dossier = tempfile.mkdtemp(prefix="epreuve_inventaire_")
    try:
        complete = os.path.join(dossier, "complete")
        copier(complete)
        code, texte = verifier(complete)
        muet = code == 0 and "SANS LIGNE" not in texte
        print("[%s] copie complète : muet (code %d)" % ("OK" if muet else "ECHEC", code))
        trouee = os.path.join(dossier, "trouee")
        copier(trouee)
        cacher(trouee)
        code, texte = verifier(trouee)
        trouves = [c for c in CACHES if "SANS LIGNE : %s" % c in texte]
        autres = [l for l in texte.splitlines() if l.startswith("SANS LIGNE") and not any(c in l for c in CACHES)]
        retrouve = code == 1 and len(trouves) == 3 and not autres
        print("[%s] trois cachés retrouvés : %s%s" % ("OK" if retrouve else "ECHEC", trouves, " ; en trop : %s" % autres if autres else ""))
        orpheline = os.path.join(dossier, "orpheline")
        copier(orpheline)
        chemin = os.path.join(orpheline, "outils/inventaire_release/inventaire.json")
        with open(chemin, encoding="utf-8") as f:
            inventaire = json.load(f)
        inventaire["choses"].append({"genre": "réservé", "id": "réservé épreuve", "nom": "réservé épreuve", "etat": "réservé",
                                     "quete": "", "couvre": [], "empreintes": [EMPREINTE_ORPHELINE]})
        with open(chemin, "w", encoding="utf-8") as f:
            json.dump(inventaire, f)
        code, texte = verifier(orpheline)
        vue = code == 1 and "DISPARU : une chose réservée (ligne réservé épreuve)" in texte
        print("[%s] une ligne réservée sans contenu sort, sans nom" % ("OK" if vue else "ECHEC"))
        return 0 if muet and retrouve and vue else 1
    finally:
        shutil.rmtree(dossier, ignore_errors=True)


if __name__ == "__main__":
    sys.exit(main())

#!/usr/bin/env python3
"""Ce qu'une version du jeu a perdu ou gagné par rapport à une autre : outils/depot/perdu_entre.py <avant> <après>

Systèmes allumés sur la carte d'essai, commandes du chat, fichiers du jeu, et chaque valeur de scripts/bdd/data. À lancer
quand une réunion de plusieurs branches doit garder tout ce que chacune apportait. Lit git seulement.
"""
import json
import subprocess
import sys

DONNEES = "scripts/bdd/data/"
MONTRER = 60


def git(*arguments):
    return subprocess.run(["git", "-c", "core.quotepath=off", *arguments], capture_output=True, text=True, errors="replace").stdout


def lire(version, fichier):
    return json.loads(git("show", f"{version}:{fichier}") or "null")


def systemes(version):
    essai, base = lire(version, DONNEES + "essai/systemes.json") or {}, lire(version, DONNEES + "systemes.json") or {}
    return {nom for nom in {*essai, *base} if essai.get(nom, base.get(nom)) is True}


def commandes(version):
    familles = (lire(version, DONNEES + "chat_lisible.json") or {}).values()
    return {nom for famille in familles if isinstance(famille, dict)
            for nom, fiche in famille.items() if isinstance(fiche, dict) and "famille" in fiche}


def fichiers(version):
    noms = git("ls-tree", "-r", "--name-only", version, "scripts", "scenes", "assets").splitlines()
    return {nom for nom in noms if not nom.endswith((".uid", ".import"))}


def aplatir(valeur, chemin=""):
    """Chaque valeur avec son chemin ; une liste d'objets se suit par leurs « id », pas par leur rang."""
    if isinstance(valeur, dict):
        for cle, dedans in valeur.items():
            if not cle.startswith("_"):
                yield from aplatir(dedans, f"{chemin}/{cle}")
    elif isinstance(valeur, list):
        for rang, dedans in enumerate(valeur):
            yield from aplatir(dedans, f"{chemin}/{dedans['id'] if isinstance(dedans, dict) and 'id' in dedans else rang}")
    else:
        yield chemin, valeur


def dire(titre, noms):
    print(f"{titre} : {len(noms)}")
    print("".join(f"   {nom}\n" for nom in sorted(noms)[:MONTRER]), end="")


def main():
    if len(sys.argv) != 3:
        sys.exit(__doc__)
    avant, apres = sys.argv[1:]
    for quoi, lister in (("systèmes", systemes), ("commandes", commandes), ("fichiers", fichiers)):
        x, y = lister(avant), lister(apres)
        dire(f"{quoi}, en moins", x - y)
        if quoi == "fichiers":
            print(f"fichiers, en plus : {len(y - x)}")
        else:
            dire(f"{quoi}, en plus", y - x)
    for fichier in git("diff", "--name-only", "--diff-filter=M", avant, apres, "--", DONNEES).splitlines():
        if not fichier.endswith(".json") or "/fiches_essais/" in fichier:
            continue
        x, y = dict(aplatir(lire(avant, fichier))), dict(aplatir(lire(apres, fichier)))
        lignes = [f"   PERDU {cle} = {str(x[cle])[:60]}" for cle in x if cle not in y]
        lignes += [f"   {cle} : {str(x[cle])[:50]} -> {str(y[cle])[:50]}" for cle in x if cle in y and x[cle] != y[cle]]
        if lignes:
            print(fichier.removeprefix(DONNEES), *lignes[:MONTRER], sep="\n")


if __name__ == "__main__":
    main()

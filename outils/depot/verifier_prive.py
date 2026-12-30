#!/usr/bin/env python3
"""Cherche ce qui ne doit jamais entrer dans ce dépôt public : clés, adresses, noms de personnes et de machines.

  outils/depot/verifier_prive.py                   les lignes ajoutées et prêtes à être enregistrées (git add)
  outils/depot/verifier_prive.py --depuis main     les lignes ajoutées depuis cette branche (--branche X : par X)
  outils/depot/verifier_prive.py <fichier>...      ces fichiers en entier

Les mots propres à chacun (son nom, sa machine, le nom réel d'un autre) sont dans un fichier qui reste chez lui,
~/.config/mon-jeu/mots-prives.txt, un par ligne. Code 1 dès qu'une ligne est trouvée. Cela ne remplace pas la
relecture : une phrase privée sans mot interdit passe.
"""
import argparse
import os
import pathlib
import re
import subprocess
import sys

MOTS = pathlib.Path.home() / ".config/mon-jeu/mots-prives.txt"
INTERDITS = {  # ce que c'est : à quoi on le reconnaît
    "clé ou mot de passe": r"PRIVATE[ ]KEY|\bgh[pousr]_\w{20}|github_pat_\w|\bsk-[\w-]{20}|\btsk_[\w-]{16}|\bAKIA[0-9A-Z]{16}"
                           r"|(?i:password|mot_de_passe|token|secret|api_key)\s*[=:]\s*[\"'](?=[^\"']*\d)[^\"'\s]{12}",
    "adresse de courriel": r"[\w.+-]+@(?!example\.|local\b)[\w-]+\.(?:com|fr|net|org|io|eu)\b",
    "adresse de machine": r"(?<![\d.])(?!127\.|0\.|255\.)(?:\d{1,3}\.){3}\d{1,3}(?![\d.])",
    "dossier personnel": r"/home/(?!<|\[|\$|\.\.\.)[a-z][\w-]*|(?i:/mnt/c/Users/|C:\\+Users\\+)(?![<$%{*\"']|Public)[\w. -]+",
    "identifiant d'un agent": r"\ba[0-9a-f]{16}\b"}
NOMS = re.compile(r"(^|/)(DEMANDES|QUESTIONS|RÉVEIL|REVEIL|BILAN-DEMANDES|SCENARIO|CLAUDE\.local)\.md$|(^|/)(reponses|refus)\.jsonl$"
                  r"|(^|/)(sauvegarde|etat)\.json$|(^|/)\.env|\.(pem|key|p12)$|(^|/)id_(rsa|ed25519)", re.I)


def mots_locaux():
    if not MOTS.exists():
        print(f"Attention : pas de liste de mots privés ({MOTS}), seules les règles générales servent.", file=sys.stderr)
        return []
    lignes = (ligne.strip() for ligne in MOTS.read_text(encoding="utf-8").splitlines())
    return [ligne for ligne in lignes if ligne and not ligne.startswith("#")]


def git(*arguments):
    return subprocess.run(["git", "-c", "core.quotepath=off", *arguments], check=True, capture_output=True).stdout.decode("utf-8", "replace")


def lignes_ajoutees(*depuis):
    fichier, numero = "", 0
    for ligne in git("diff", "--unified=0", "--no-color", "--no-ext-diff", *depuis).splitlines():
        if ligne.startswith("+++ "):
            fichier = ligne[4:].removeprefix("b/")
        elif ligne.startswith("@@"):
            numero = int(re.search(r"\+(\d+)", ligne)[1])
        elif ligne.startswith("+"):
            yield fichier, numero, ligne[1:]
            numero += 1


def lignes_des_fichiers(fichiers):
    for fichier in filter(os.path.isfile, fichiers):
        for numero, ligne in enumerate(pathlib.Path(fichier).read_text(encoding="utf-8", errors="replace").splitlines(), 1):
            yield fichier, numero, ligne


def main():
    options = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    options.add_argument("--depuis", help="la branche de comparaison")
    options.add_argument("--branche", default="HEAD", help="avec --depuis : la branche à regarder")
    options.add_argument("fichiers", nargs="*")
    options = options.parse_args()
    regles = {quoi: re.compile(motif) for quoi, motif in INTERDITS.items()}
    mots = mots_locaux()
    if mots:  # mot entier, sans regarder les majuscules ; jamais recopié à l'écran
        regles["mot de ta liste privée"] = re.compile(r"(?<!\w)(?:" + "|".join(map(re.escape, mots)) + r")(?!\w)", re.I)
    if options.fichiers:
        noms, lignes = options.fichiers, lignes_des_fichiers(options.fichiers)
    else:
        depuis = [f"{options.depuis}...{options.branche}"] if options.depuis else ["--cached"]
        noms, lignes = git("diff", "--name-only", "--diff-filter=AMR", *depuis).splitlines(), lignes_ajoutees(*depuis)
    trouves = [f"{nom} : ce fichier ne doit pas être ici" for nom in noms if NOMS.search(nom)]
    for fichier, numero, ligne in lignes:
        trouves += [f"{fichier}:{numero} : {quoi}" for quoi, regle in regles.items() if regle.search(ligne)]
    print("\n".join(trouves) if trouves else f"Rien de privé trouvé ({len(noms)} fichier(s)).")
    return 1 if trouves else 0


if __name__ == "__main__":
    sys.exit(main())

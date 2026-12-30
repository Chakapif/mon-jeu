#!/usr/bin/env python3
"""Ce qu'une branche change, avant de la fusionner : outils/depot/controler_branche.py <branche> [base : origin/main]

Fichiers touchés et supprimés (arrêt au-delà de cinq), conflits avec la base, marques de conflit oubliées, JSON illisible ou
clé en double, fiche d'essai sans bouton, système d'essai inconnu de la base, code qui lance un programme ou parle au
réseau, et ce qui est privé (verifier_prive.py). Lit git seulement : la copie de travail ne change pas. Code 1 s'il faut regarder.
"""
import json
import pathlib
import re
import subprocess
import sys

DONNEES = "scripts/bdd/data/"
A_REGARDER = re.compile(r"OS\.(execute|create_process|shell_open)|HTTPRequest|HTTPClient|TCPServer|WebSocket")
MARQUES = r"^(<<<<<<<|>>>>>>>) "


def git(*arguments):
    return subprocess.run(["git", "-c", "core.quotepath=off", *arguments], capture_output=True, text=True, errors="replace")


def fichiers(base, branche, *filtre):
    return git("diff", "--name-only", "--no-renames", *filtre, f"{base}...{branche}").stdout.splitlines()


def soucis_json(branche, fichier):
    doubles = []

    def paires(liste):
        cles = [cle for cle, _ in liste]
        doubles.extend(sorted({cle for cle in cles if cles.count(cle) > 1}))
        return dict(liste)
    try:
        donnees = json.loads(git("show", f"{branche}:{fichier}").stdout, object_pairs_hook=paires)
    except ValueError as erreur:
        return [f"{fichier} : illisible, {erreur}"]
    soucis = [f"{fichier} : clé en double, {cle}" for cle in doubles]
    if "/fiches_essais/" in fichier and not any(donnees.get(cle) for cle in ("lieu", "commande", "sans_bouton")):
        soucis.append(f"{fichier} : fiche sans bouton (lieu, commande ou sans_bouton)")
    return soucis


def main():
    if len(sys.argv) not in (2, 3):
        sys.exit(__doc__)
    branche, base = sys.argv[1], (sys.argv[2:] or ["origin/main"])[0]
    for nom in (branche, base):
        if git("rev-parse", "--verify", "-q", nom + "^{commit}").returncode:
            sys.exit(f"inconnu de git : {nom}")
    supprimes = fichiers(base, branche, "--diff-filter=D")
    print(f"{len(fichiers(base, branche))} fichiers touchés, {len(fichiers(base, branche, '--diff-filter=A'))} ajoutés, {len(supprimes)} supprimés")
    print("".join(f"  supprimé : {nom}\n" for nom in supprimes[:20]), end="")
    soucis = ["plus de cinq fichiers supprimés"] if len(supprimes) > 5 else []
    essai = git("merge-tree", "--write-tree", "--name-only", "--no-messages", base, branche)
    if essai.returncode:
        soucis += [f"conflit : {nom}" for nom in essai.stdout.splitlines()[1:]]
    presents = fichiers(base, branche, "--diff-filter=AM")
    if presents:
        soucis += ["marque de conflit : " + ligne.split(":", 1)[1] for ligne in
                   git("grep", "-nIE", MARQUES, branche, "--", *presents).stdout.splitlines()]
    for fichier in presents:
        if fichier.endswith(".json"):
            soucis += soucis_json(branche, fichier)
    tables = [git("show", f"{branche}:{DONNEES}{nom}") for nom in ("essai/systemes.json", "systemes.json")]
    if not any(table.returncode for table in tables):
        essais, connus = (json.loads(table.stdout) for table in tables)
        soucis += [f"système d'essai absent de systemes.json : {nom}" for nom in essais if nom not in connus]
    ajouts = [ligne[1:] for ligne in git("diff", f"{base}...{branche}", "--", "*.gd").stdout.splitlines()
              if ligne.startswith("+") and not ligne.startswith("+++")]
    soucis += ["à relire : " + ligne.strip()[:140] for ligne in ajouts if A_REGARDER.search(ligne)]
    prive = subprocess.run([sys.executable, "-I", str(pathlib.Path(__file__).with_name("verifier_prive.py")), "--depuis", base,
                            "--branche", branche], capture_output=True, text=True)
    if prive.returncode:
        soucis += ["privé : " + ligne for ligne in (prive.stdout + prive.stderr).splitlines()]
    print("\n".join(soucis) if soucis else "Rien à signaler.")
    return 1 if soucis else 0


if __name__ == "__main__":
    sys.exit(main())

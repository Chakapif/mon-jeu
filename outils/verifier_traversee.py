#!/usr/bin/env python3
"""verifier_traversee.py <alpha_journal.txt> [outils/pilote_alpha.gd]

Rougit (sortie 1) si une traversée se dit « sans aide » alors que le journal du pilote montre
une commande ou une aide, ou si le pilote de l'histoire appelle une commande ou écrit le héros
hors des endroits qui l'arrêtent dans la traversée. Vert (sortie 0) sinon.

Ce qu'il cherche au journal, sur les lignes « pilote : » : une commande (/histoire, /quete,
planche, bloc sauté), une aide déclarée (déplacement direct, soigné, vie remise, combat
raccourci, dialogue ouvert directement, mort voulue). Dans le pilote : tout appel de commande
doit passer par _commande() (compté), et _pivot.rotation.y ne doit plus être écrit.
"""
import re
import sys

AIDES = ["déplacement direct", "soigné", "vie remise", "combat raccourci", "dialogue ouvert directement",
         "mort voulue", "planche :", "bloc sauté", "exploration :", "/histoire", "/quete", "pause levée sans touche",
         "étape PASSÉE par un repère de secours"]


def verifier_journal(chemin: str) -> list[str]:
    rouges = []
    lignes = open(chemin, encoding="utf-8", errors="replace").read().splitlines()
    vues = []
    for ligne in lignes:
        if " pilote : " not in ligne or "TRAVERSÉE" in ligne or "CHAÎNE" in ligne:
            continue
        for mot in AIDES:
            if mot in ligne:
                vues.append("%s : %s" % (mot, ligne[:140]))
    for ligne in lignes:
        if ligne.startswith("TRAVERSEE |"):
            champs = [c.strip() for c in ligne.split("|")]
            if len(champs) < 9:
                rouges.append("ligne TRAVERSEE mal formée : " + ligne[:140])
            elif champs[3] == "sans aide" and vues:
                rouges.append("« sans aide » mais le journal montre : " + vues[0])
    return rouges


def verifier_pilote(chemin: str) -> list[str]:
    rouges = []
    texte = open(chemin, encoding="utf-8").read()
    for n, ligne in enumerate(texte.splitlines(), 1):
        code = ligne.split("#")[0]
        if "Commandes.executer(" in code and "func _commande" not in texte.splitlines()[max(0, n - 3)]:
            rouges.append("%s:%d : commande hors de _commande() (pas comptée)" % (chemin, n))
        if re.search(r"_pivot\.rotation\.y\s*=", code):
            rouges.append("%s:%d : la caméra écrite (tourner avec A et D)" % (chemin, n))
    return rouges


def main() -> int:
    if len(sys.argv) < 2:
        print(__doc__)
        return 2
    rouges = verifier_journal(sys.argv[1])
    if len(sys.argv) > 2:
        rouges += verifier_pilote(sys.argv[2])
    for r in rouges:
        print("ROUGE : " + r)
    print("VERT" if not rouges else "ROUGE : %d point(s)" % len(rouges))
    return 1 if rouges else 0


if __name__ == "__main__":
    sys.exit(main())

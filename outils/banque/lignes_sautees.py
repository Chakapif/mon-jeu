#!/usr/bin/env python3
"""Ce que les deux listes fabriquées (assets/CATALOGUE.md et outils/banque/LISTE.md) laissent de côté.

Lu dans outils/banque/lignes_sautees.local.txt, réglage local ignoré par git : une expression par ligne, « # » pour
un commentaire. Un autre endroit : LIGNES_SAUTEES=<fichier>. Sans ce fichier, rien n'est écrit.
"""
import os
import re
import sys
from pathlib import Path

ICI = Path(__file__).resolve().parent


def lire():
    """Rend une fonction : vrai si ce texte (chemin ou ligne) ne se liste pas."""
    fichier = Path(os.environ.get("LIGNES_SAUTEES") or ICI / "lignes_sautees.local.txt")
    motifs = []
    if fichier.is_file():
        lignes = fichier.read_text(encoding="utf-8").splitlines()
        motifs = [l.strip() for l in lignes if l.strip() and not l.startswith("#")]
    if not motifs:
        sys.exit(f"Réglage local absent ou vide : {fichier}\nIl n'est pas dans git. Demande-le à qui tient les listes "
                 "de la banque, puis relance. Rien n'a été écrit.")
    return re.compile("|".join(f"(?:{m})" for m in motifs), re.I).search

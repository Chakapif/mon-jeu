#!/usr/bin/env python3
"""Ce que les deux listes fabriquées (assets/CATALOGUE.md et outils/banque/LISTE.md) laissent de côté.

lignes_sautees.json, à côté, en donne les empreintes. Un texte est sauté si l'un de ses mots, l'un de ses noms de
fichier ou le début de l'un de ses chemins y est. Même lecture que scripts/test_listes_de_la_banque.gd.
"""
import hashlib
import json
import re
from functools import lru_cache
from pathlib import Path

EMPREINTES = frozenset(json.loads((Path(__file__).resolve().parent / "lignes_sautees.json").read_text(encoding="utf-8"))["empreintes"])
MOTS = re.compile(r"[\w.-]+(?:/[\w.-]+)*")


@lru_cache(maxsize=None)
def connu(mot):
    return hashlib.sha256(mot.encode()).hexdigest() in EMPREINTES


def saute(texte):
    """Vrai si ce texte (un chemin ou une ligne) ne se liste pas."""
    for trouve in MOTS.findall(texte.lower()):
        m = trouve.split("/")
        if any(map(connu, m)) or any(connu("/".join(m[:n])) for n in range(2, len(m) + 1)):
            return True
    return False

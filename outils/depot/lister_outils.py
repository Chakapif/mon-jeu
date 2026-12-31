#!/usr/bin/env python3
"""Écrit le tableau outil par outil (outils/TOUS_LES_OUTILS.md) d'après l'en-tête de chaque outil, et signale ceux qui n'en ont pas.

python3 outils/depot/lister_outils.py              réécrit le tableau
python3 outils/depot/lister_outils.py --verifier   code 1 si le tableau n'est plus à jour ou si un outil n'a pas d'en-tête

Un outil qui dit « Hors liste » dans ses premières lignes n'y est pas.
"""
import argparse
import re
import subprocess
import sys
from pathlib import Path

DEPOT = Path(__file__).resolve().parents[2]
OUTILS = DEPOT / "outils"
SORTIE = OUTILS / "TOUS_LES_OUTILS.md"
# Ce qui n'est pas un outil : réglages, données, fichiers de Godot, modes d'emploi.
PAS_UN_OUTIL = re.compile(r"\.(uid|import|json|csv|md|txt|cfg|tres|tscn|png|jpg|webp|glb|gdshader|gdshaderinc|exemple)$|^\.|^__")
CODE = {".py", ".gd", ".sh", ".js", ".mjs", ".html", ""}
HORS_LISTE = "Hors liste"
TRAIT = re.compile(r"^[=#\-*\s]*$")


def premiere_phrase(texte):
    texte = " ".join(texte.split())
    m = re.match(r"(.+?[.!?])(\s|$)", texte)
    return (m[1] if m else texte).strip()


def en_tete(chemin):
    """La première phrase du commentaire de tête, sans le nom du fichier qui la précède souvent."""
    try:
        lignes = chemin.read_text(encoding="utf-8", errors="replace").splitlines()[:40]
    except OSError:
        return ""
    if lignes and lignes[0].startswith("#!"):
        lignes = lignes[1:]
    bloc, doc = [], None
    for ligne in lignes:
        brut = ligne.strip()
        if doc:
            fin = brut.find(doc)
            bloc.append(brut[:fin] if fin >= 0 else brut)
            if fin >= 0 or not brut:
                break
            continue
        if not bloc and re.match(r"^(extends|class_name|@tool|import|from|set -|<!doctype|<html|\"use strict\")", brut, re.I):
            continue
        m = re.match(r'^[rbu]?("""|\'\'\')(.*)$', brut)
        if not bloc and m:
            if m[1] in m[2]:
                bloc.append(m[2][:m[2].index(m[1])])
                break
            doc = m[1]
            bloc.append(m[2])
            continue
        m = re.match(r"^(##?|//|<!--|;)\s?(.*)$", brut)
        if not m:
            break
        if TRAIT.match(m[2]):
            if bloc:
                break
            continue
        bloc.append(m[2].removesuffix("-->"))
    # Une ligne de titre sans point, puis une phrase qui commence par une capitale ou une commande : le titre suffit.
    texte = ""
    for ligne in (l.strip() for l in bloc):
        if not ligne:
            break
        if texte and (re.search(r"[.!?]$", texte) or re.match(r"[A-ZÀ-Ý«]|(godot|python3?|outils/|blender|usage)\b", ligne)):
            break
        texte = f"{texte} {ligne}".strip()
    return nettoyer(chemin, texte)


def nettoyer(chemin, texte):
    texte = re.sub(rf"^(outils/)?[\w/.-]*{re.escape(chemin.stem)}[\w.]*\s*[—:–-]+\s*", "", texte.strip())
    return premiere_phrase(texte)


def suivis():
    r = subprocess.run(["git", "-C", str(DEPOT), "ls-files", "outils"], capture_output=True, text=True)
    return {DEPOT / l for l in r.stdout.splitlines()} if r.returncode == 0 else None


def outils():
    """Rend [(chemin relatif, phrase)] : chaque programme de outils/, rangé par dossier."""
    connus = suivis()
    rangs = []
    for f in sorted(OUTILS.rglob("*")):
        rel = f.relative_to(OUTILS)
        if not f.is_file() or connus is not None and f not in connus or PAS_UN_OUTIL.search(f.name):
            continue
        if any(PAS_UN_OUTIL.search(p) or p in ("exemple", "page") for p in rel.parts[:-1]):
            continue  # données d'un outil (exemples, pages, sous-dossiers cachés)
        if f.suffix not in CODE or f.suffix == "" and not f.read_bytes()[:2] == b"#!":
            continue
        if HORS_LISTE in "\n".join(f.read_text(encoding="utf-8", errors="replace").splitlines()[:40]) and f.name != Path(__file__).name:
            continue
        rangs.append((rel.as_posix(), en_tete(f)))
    return rangs


def tableau(rangs):
    sans = [r for r, p in rangs if not p]
    lignes = ["# Tous les outils", "",
              "Écrit par `outils/depot/lister_outils.py` d'après l'en-tête de chaque outil : pour changer une ligne, changer",
              "l'en-tête de l'outil, puis relancer. Les grands outils ont leur mode d'emploi dans [`LISEZMOI.md`](./LISEZMOI.md).", "",
              f"{len(rangs)} outils, {len(sans)} sans en-tête.", "",
              "| Outil | À quoi il sert |", "|---|---|"]
    lignes += [f"| `{r}` | {p.replace('|', '/') if p else '**sans en-tête**'} |" for r, p in rangs]
    return "\n".join(lignes) + "\n", sans


def main():
    p = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    p.add_argument("--verifier", action="store_true", help="ne réécrit rien ; code 1 si le tableau est vieux ou un en-tête manque")
    o = p.parse_args()
    texte, sans = tableau(outils())
    if o.verifier:
        vieux = not SORTIE.exists() or SORTIE.read_text(encoding="utf-8") != texte
        for r in sans:
            print(f"sans en-tête : outils/{r}")
        if vieux:
            print("tableau à refaire : python3 outils/depot/lister_outils.py")
        return 1 if vieux or sans else 0
    SORTIE.write_text(texte, encoding="utf-8")
    print(f"{SORTIE.relative_to(DEPOT)} : {texte.splitlines()[5]}")
    return 0


if __name__ == "__main__":
    sys.exit(main())

#!/usr/bin/env python3
"""Écrit la liste de la banque (pack, nom, auteur, licence, lien) d'après les SOURCES.md de banque/, sans ouvrir un modèle.

python3 outils/banque/lister.py              réécrit outils/banque/LISTE.md
python3 outils/banque/lister.py --verifier   code 1 si la liste n'est plus à jour
python3 outils/banque/lister.py --depuis origin/main   lit les SOURCES.md dans git (copie sans banque/)
Demande un réglage local : voir lignes_sautees.py, à côté.
"""
import argparse
import re
import subprocess
import sys
from pathlib import Path

import lignes_sautees

DEPOT = Path(__file__).resolve().parents[2]
SORTIE = DEPOT / "outils/banque/LISTE.md"
URL = re.compile(r"https?://[^\s)>|`«»\"]+")
# De la plus précise à la plus vague : « CC BY 4.0 » avant « CC0 », qu'un texte peut citer en passant.
LICENCES = [
    (re.compile(r"CC[- ]?BY[- ]NC[- ]SA[- ]?([34]\.0)?", re.I), "CC-BY-NC-SA {}"),
    (re.compile(r"CC[- ]?BY[- ]NC[- ]?([34]\.0)?", re.I), "CC-BY-NC {}"),
    (re.compile(r"CC[- ]?BY[- ]SA[- ]?([34]\.0)?", re.I), "CC-BY-SA {}"),
    (re.compile(r"CC[- ]?BY[- ]?([34]\.0)?|Creative Commons Attribution(?: ([34]\.0))?", re.I), "CC-BY {}"),
    (re.compile(r"CC0(?: ?1\.0)?|domaine public", re.I), "CC0"),
    (re.compile(r"\bMIT\b"), "MIT"),
    (re.compile(r"SIL OFL|Open Font License", re.I), "SIL OFL 1.1"),
]
LIEN_DE_LICENCE = re.compile(r"creativecommons\.org|opensource\.org|/LICENSE", re.I)
# « Titre », Auteur : https://…   (une source citée en liste)
PUCE = re.compile(r"^- *« *([^»]+?) *» *, *([^:]+?) *: *(https?://\S+)", re.M)
MAISON = re.compile(r"fait(e|s|es)? pour ce jeu|fabriqué(e|s|es)? par nous|faits? par nous|dessiné(e|s|es)? pour", re.I)


def licence(texte):
    trouvees = []
    for motif, nom in LICENCES:
        for m in motif.finditer(texte or ""):
            version = next((g for g in m.groups() if g), "") if m.groups() else ""
            trouvees.append((m.start(), nom.format(version).strip()))
    return min(trouvees)[1] if trouvees else ""


def liens(texte):
    return [u.rstrip(".,;:") for u in URL.findall(texte or "")]


def cellules(ligne):
    return [c.strip() for c in ligne.strip().strip("|").split("|")]


def propre(texte):
    return re.sub(r"\s+", " ", re.sub(r"\*\*|`", "", texte or "")).strip()


def colonne(entete, *noms):
    for i, c in enumerate(entete):
        if any(c.lower().startswith(n) for n in noms):
            return i
    return None


def lire_pack(pack, texte):
    """Rend les lignes (pack, nom, auteur, licence, lien) d'un SOURCES.md."""
    lignes = texte.splitlines()
    hors_table = "\n".join(l for l in lignes if not l.lstrip().startswith("|"))
    titre = next((propre(l[2:]) for l in lignes if l.startswith("# ")), pack)
    auteur = ""
    m = re.search(r"^- *\**(?:Titre et auteur|Auteurs?)\b[^:\n]*: *(.+)$", hors_table, re.M | re.I)
    if m:
        auteur = propre(re.sub(r"«[^»]*»,? *|\([^)]*\)", "", URL.sub("", m[1]))).strip(" ,.")
    m = re.search(r"^- *\**Pack\** *: *(.+?), de ([^,\n]+)$", hors_table, re.M)
    if m and not auteur:
        auteur = propre(m[2]).strip(" .")
    m = re.search(r"^« *([^»]+?) *» par ([^,\n]+)", hors_table, re.M)
    if m:
        titre, auteur = titre if titre != pack else m[1], auteur or propre(m[2])
    propres = [u for u in liens(hors_table) if not LIEN_DE_LICENCE.search(u)]
    defaut = {"licence": licence(hors_table), "auteur": auteur, "lien": next(iter(propres or liens(hors_table)), "")}
    if not defaut["licence"] and MAISON.search(hors_table):
        defaut |= {"licence": "celle du jeu", "auteur": defaut["auteur"] or "fait pour le jeu", "lien": defaut["lien"] or "—"}
    rangs, i = [], 0
    while i < len(lignes):
        if lignes[i].lstrip().startswith("|") and i + 1 < len(lignes) and re.fullmatch(r"\s*\|[\s:|-]+\|?\s*", lignes[i + 1]):
            entete = [propre(c) for c in cellules(lignes[i])]
            c_titre, c_auteur = colonne(entete, "titre"), colonne(entete, "auteur")
            c_lien, c_licence = colonne(entete, "page", "original"), colonne(entete, "licence")
            c_nom = c_titre if c_titre is not None else colonne(entete, "fichier", "dossier", "matière", "sol")
            i += 2
            while i < len(lignes) and lignes[i].lstrip().startswith("|"):
                c = cellules(lignes[i])
                if c_auteur is not None or c_lien is not None or c_licence is not None:
                    def lire(k):
                        return c[k] if k is not None and k < len(c) else ""
                    nom = propre(URL.sub("", lire(c_nom)).replace("()", "")).strip(" ,—-«»") or propre(c[0])
                    lien = next(iter(liens(" ".join(lire(k) for k in (c_lien, c_titre)))), "") or defaut["lien"]
                    lic = licence(lire(c_licence)) or propre(lire(c_licence)) or defaut["licence"]
                    maison = "fait pour le jeu" if re.match(r"celle du (jeu|projet)", lic) else ""
                    rangs.append((pack, nom, propre(lire(c_auteur)) or maison or defaut["auteur"], lic, "—" if maison else lien))
                i += 1
            continue
        i += 1
    for m in PUCE.finditer(hors_table):
        rangs.append((pack, propre(m[1]), propre(m[2]), licence(hors_table[m.end():]) or defaut["licence"], m[3].rstrip(".,;")))
    if not rangs:  # pas de tableau de sources : le pack en une ligne
        rangs.append((pack, titre, defaut["auteur"], defaut["licence"], defaut["lien"]))
    return rangs


def sources(depuis):
    """Rend {pack: texte} : SOURCES.md de chaque pack, ou sa LICENCE s'il n'en a pas."""
    if depuis:
        noms = subprocess.run(["git", "-C", str(DEPOT), "ls-tree", "-r", "--name-only", depuis, "banque/"],
                              capture_output=True, text=True, check=True).stdout.split("\n")
        lire = lambda n: subprocess.run(["git", "-C", str(DEPOT), "show", f"{depuis}:{n}"],
                                        capture_output=True, text=True, check=True).stdout
    else:
        noms = [str(p.relative_to(DEPOT)) for p in (DEPOT / "banque").rglob("*") if p.is_file()]
        lire = lambda n: (DEPOT / n).read_text(encoding="utf-8")
    packs = {}
    for n in sorted(noms):
        chemin = Path(n)
        if chemin.name == "SOURCES.md" or re.fullmatch(r"LICEN[CS]E\.md", chemin.name) and not (chemin.parent / "SOURCES.md").as_posix() in noms:
            pack = chemin.parent.relative_to("banque").as_posix()
            if pack != "." and (pack not in packs or chemin.name == "SOURCES.md"):
                packs[pack] = lire(n)
    return packs


def ecrire(packs):
    saute = lignes_sautees.lire()
    rangs = [r for pack, texte in packs.items() for r in lire_pack(pack, texte) if not saute(" ".join(r))]
    manque = sum(not r[2] or not r[3] for r in rangs)
    lignes = ["# Liste de la banque", "",
              "Écrite par `outils/banque/lister.py` d'après les `SOURCES.md` de `banque/` : ne pas la corriger à la main,",
              "corriger le `SOURCES.md` du pack puis relancer. Les modèles ne sont jamais listés ici que par leur nom ; la",
              "licence qui fait foi est celle de la page d'origine. Un « ? » : la source ne le dit pas, à lire.", "",
              f"{len({r[0] for r in rangs})} packs, {len(rangs)} lignes, {manque} à compléter.", "",
              "| Pack | Nom | Auteur | Licence | Lien |", "|---|---|---|---|---|"]
    for pack, nom, auteur, lic, lien in rangs:
        lignes.append("| " + " | ".join(x.replace("|", "/") or "?" for x in (f"`{pack}`", nom, auteur, lic, lien)) + " |")
    return "\n".join(lignes) + "\n"


def main():
    p = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    p.add_argument("--verifier", action="store_true", help="ne réécrit rien ; code 1 si la liste n'est plus à jour")
    p.add_argument("--depuis", metavar="REVISION", help="lit banque/ dans git (copie qui n'a pas banque/)")
    o = p.parse_args()
    if not o.depuis and not (DEPOT / "banque").is_dir():
        sys.exit("lister : pas de dossier banque/ ici ; essaie --depuis origin/main")
    texte = ecrire(sources(o.depuis))
    if o.verifier:
        a_jour = SORTIE.exists() and SORTIE.read_text(encoding="utf-8") == texte
        print("liste à jour" if a_jour else f"liste à refaire : python3 {SORTIE.parent.relative_to(DEPOT)}/lister.py")
        return 0 if a_jour else 1
    SORTIE.write_text(texte, encoding="utf-8")
    print(f"{SORTIE.relative_to(DEPOT)} : {texte.splitlines()[6]}")
    return 0


if __name__ == "__main__":
    sys.exit(main())

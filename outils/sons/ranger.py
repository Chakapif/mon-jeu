#!/usr/bin/env python3
"""Range ce que preparer.py a fait dans le dépôt.
    python3 outils/sons/ranger.py <dossier de sortie de preparer.py>
- les .ogg vont dans assets/sons/provisoires/, avec leur .import (comme Godot l'écrirait) ;
- la table s'ajoute à scripts/bdd/data/sons_provisoires.json (un évènement déjà rangé est remplacé) ;
- les crédits s'ajoutent à assets/sons/provisoires/CREDITS.md ;
- infos_fsd50k.json, s'il est là, va dans outils/sons/ (on ne reprend plus les grandes listes)."""
import csv, hashlib, json, os, random, shutil, sys

RACINE = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
SONS = os.path.join(RACINE, "assets/sons/provisoires")
TABLE = os.path.join(RACINE, "scripts/bdd/data/sons_provisoires.json")
CREDITS = os.path.join(SONS, "CREDITS.md")
ENTETE = """# Sons provisoires : d'où ils viennent

Sons de remplacement, en attendant les vrais (système « sons_provisoires », carte d'essai et grand siège).
Presque tous viennent de FSD50K (https://zenodo.org/records/4060432), des sons de Freesound classés par
l'équipe de Freesound (Universitat Pompeu Fabra) ; pris sur la copie Hugging Face Fhrozen/FSD50k.
Tous ont été coupés, mis au même niveau et souvent ralentis, assourdis ou passés dans un écho.
Pour remplacer un son : déposer un fichier du même nom ici (voir docs/sons_provisoires.md).

| Fichier | Titre d'origine | Auteur | Licence | Page |
|---|---|---|---|---|
"""
LETTRES = "abcdefghijklmnopqrstuvwxyz012345678"   # comme ResourceUID::id_to_text de Godot


def uid():
    n, t = random.getrandbits(62) + 1, ""
    while n:
        t, n = LETTRES[n % 35] + t, n // 35
    return "uid://" + t


def importer(nom, dossier="assets/sons/provisoires"):
    """Le .import d'un ogg, comme Godot l'écrirait (un uid neuf, le chemin haché en md5)."""
    source = f"res://{dossier}/{nom}"
    chemin = os.path.join(RACINE, dossier, nom + ".import")
    if os.path.exists(chemin):
        return   # garder son uid : rien ne change pour Godot
    cible = f"res://.godot/imported/{nom}-{hashlib.md5(source.encode()).hexdigest()}.oggvorbisstr"
    open(chemin, "w").write(f"""[remap]

importer="oggvorbisstr"
type="AudioStreamOggVorbis"
uid="{uid()}"
path="{cible}"

[deps]

source_file="{source}"
dest_files=["{cible}"]

[params]

loop=false
loop_offset=0
bpm=0
beat_count=0
bar_beats=4
""")


def licence_lisible(adresse):
    for cle, nom in (("zero", "CC0 1.0"), ("by-nc/", "CC BY-NC"), ("by/", "CC BY"), ("by-sa/", "CC BY-SA")):
        if cle in adresse:
            version = adresse.rstrip("/").split("/")[-1]
            return f"{nom} {version}" if nom != "CC0 1.0" else nom
    return adresse


if __name__ == "__main__":
    sortie = sys.argv[1]
    os.makedirs(SONS, exist_ok=True)
    fait = json.load(open(os.path.join(sortie, "sons_provisoires.json"), encoding="utf8"))
    faits = {os.path.basename(c) for e in fait["evenements"].values() for c in e["fichiers"]}   # pas un son à moitié écrit
    for nom in sorted(faits):
        shutil.copy(os.path.join(sortie, nom), SONS); importer(nom)
    table = json.load(open(TABLE, encoding="utf8"))
    table["_lisez_moi"] = fait["_lisez_moi"]
    table["evenements"].update(fait["evenements"])
    table["evenements"] = dict(sorted(table["evenements"].items()))
    json.dump(table, open(TABLE, "w", encoding="utf8"), ensure_ascii=False, indent="\t")
    open(TABLE, "a").write("\n")

    lignes = {}
    if os.path.exists(CREDITS):
        for l in open(CREDITS, encoding="utf8"):
            if l.startswith("| `"):
                lignes[l.split("`")[1]] = l
    for fichier, titre, auteur, licence, page in csv.reader(open(os.path.join(sortie, "credits.tsv"), encoding="utf8"), delimiter="\t"):
        if fichier not in faits: continue
        if page.startswith("assets/"):   # un son déjà au dépôt
            auteur, licence, page = "Kenney (kenney.nl)", "CC0 1.0", f"`{page}`, voir `License.txt` à côté"
        else:
            licence = f"[{licence_lisible(licence)}]({licence})"
        titre = titre.replace("|", "/")
        lignes[fichier] = f"| `{fichier}` | {titre} | {auteur} | {licence} | {page} |\n"
    open(CREDITS, "w", encoding="utf8").write(ENTETE + "".join(lignes[k] for k in sorted(lignes)))
    if os.path.exists(os.path.join(sortie, "infos_fsd50k.json")):
        shutil.copy(os.path.join(sortie, "infos_fsd50k.json"), os.path.join(RACINE, "outils/sons/infos_fsd50k.json"))
    print(len(fait["evenements"]), "évènements rangés ;", len(table["evenements"]), "dans la table ;", len(lignes), "fichiers crédités")

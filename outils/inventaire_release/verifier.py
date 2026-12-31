#!/usr/bin/env python3
"""Le vérificateur de contenu : rien de fait n'est oublié.

    python3 outils/inventaire_release/verifier.py [--noms FICHIER] [--git] [--rapport FICHIER]

Il cherche seul, dans les données et les scènes du dépôt, sans ouvrir Godot ni se fier à la
liste : mondes, lieux, scènes, boss, ennemis, bêtes, personnages, sorts, talents, armes et
objets, métiers, systèmes allumés sur la carte d'essai (voyages, événements…), effets,
musiques, quêtes du catalogue. Puis il compare à outils/inventaire_release/inventaire.json.

Rouge :
  - un contenu trouvé qu'aucune ligne ne couvre (son nom) ;
  - une ligne qu'aucune quête ne fait atteindre, alors que son état le demande ;
  - une ligne dont le contenu a disparu (un « famille:nom » qu'on ne trouve plus).
Une ligne couvre son « id » et sa liste « couvre » (« famille:nom »). Une ligne « réservé »
porte des empreintes (sha256 du nom, 16 signes) : ce qu'elle couvre n'est jamais écrit.

--noms FICHIER : un nom par ligne (les demandes, gardées à part) ; chacun doit se retrouver
dans un nom ou un id de l'inventaire, sinon il sort en rouge.
--contenu : seuls le contenu sans ligne et le contenu disparu sont rouges (avant une fusion,
avant une release) ; les lignes pas encore dans l'histoire sont dites, sans rougir.
--git : ce qui a existé dans main puis a disparu (mondes, lieux, scènes, données), sauf ce que
l'inventaire range dans « disparus_voulus ».
Code de sortie : 0 sans rouge, 1 sinon, 2 si le vérificateur lui-même est en panne.
"""
import argparse
import glob
import hashlib
import json
import os
import subprocess
import sys
import time

ICI = os.path.dirname(os.path.abspath(__file__))
RACINE = os.path.dirname(os.path.dirname(ICI))
DATA = os.path.join(RACINE, "scripts", "bdd", "data")
INVENTAIRE = os.path.join(ICI, "inventaire.json")

## Les états qui n'ont pas à passer par une quête.
SANS_QUETE = {"partout", "réservé", "refusé", "outil d'essai", "technique", "hors de la release", "à réunir", "plus tard"}


def empreinte(nom):
    return hashlib.sha256(nom.encode("utf-8")).hexdigest()[:16]


def lire(chemin):
    with open(chemin, encoding="utf-8") as f:
        return json.load(f)


def cles(d):
    return [k for k in d if not str(k).startswith("_")] if isinstance(d, dict) else []


def ids(liste):
    return [x["id"] for x in liste if isinstance(x, dict) and "id" in x] if isinstance(liste, list) else []


def basenames(motif):
    return [os.path.splitext(os.path.basename(p))[0] for p in glob.glob(os.path.join(RACINE, motif))]


def fichiers_suivis(prefixe):
    """Les chemins suivis par git (la copie légère n'a pas les images ni les sons)."""
    try:
        sortie = subprocess.run(["git", "-C", RACINE, "ls-files", "--", prefixe], capture_output=True, text=True, timeout=20)
        return sortie.stdout.split()
    except (OSError, subprocess.TimeoutExpired):
        return []


def systemes_allumes():
    base = lire(os.path.join(DATA, "systemes.json"))
    essai = lire(os.path.join(DATA, "essai", "systemes.json"))
    allumes = []
    for nom in sorted(set(cles(base)) | set(cles(essai))):
        valeur = essai.get(nom, base.get(nom))
        if isinstance(valeur, dict):
            valeur = valeur.get("allume", valeur.get("valeur"))
        if valeur is True:
            allumes.append(nom)
    return allumes


def chercher():
    """Tout ce qu'on trouve, sans la liste : {"famille:nom"}."""
    trouve = set()

    def ajouter(famille, noms):
        for nom in noms:
            trouve.add("%s:%s" % (famille, nom))

    ajouter("monde", cles(lire(os.path.join(DATA, "mondes.json"))))
    ajouter("monde", [n for n in os.listdir(os.path.join(DATA, "mondes"))
                      if os.path.isdir(os.path.join(DATA, "mondes", n)) and n != "temoin"])
    ajouter("scene_monde", basenames("scenes/mondes/*.tscn"))
    ajouter("scene_lieu", basenames("scenes/lieux/*.tscn"))
    ajouter("lieu", [n for n in basenames("scripts/bdd/data/lieux_vivants/*.json") if n != "commun"])
    ajouter("lieu", ids(lire(os.path.join(DATA, "lieux.json"))))
    ajouter("pnj", ids(lire(os.path.join(DATA, "pnjs.json"))))
    ajouter("pnj", ids(lire(os.path.join(DATA, "essai", "pnjs.json"))))
    ajouter("combat_final", [n for n in basenames("scripts/bdd/data/boss_final/*.json")
                             if n in ("air", "eau", "feu", "terre", "foudre", "sorcier")])
    ajouter("sort", ids(lire(os.path.join(DATA, "capacites.json"))))
    ajouter("talent", ids(lire(os.path.join(DATA, "talents.json")).get("branches", [])))
    ajouter("objet", ids(lire(os.path.join(DATA, "objets.json"))))
    ajouter("objet", ids(lire(os.path.join(DATA, "essai", "objets.json"))) if os.path.exists(os.path.join(DATA, "essai", "objets.json")) else [])
    ajouter("metier", cles(lire(os.path.join(DATA, "metiers.json"))))
    ajouter("systeme", systemes_allumes())
    ajouter("effet", basenames("scenes/effets/*.tscn"))
    ajouter("musique", sorted({p.split("/")[2] for p in fichiers_suivis("assets/musiques") if p.count("/") >= 3}))
    quetes = lire(os.path.join(DATA, "essai", "quetes.json"))
    ajouter("quete_catalogue", ids(quetes if isinstance(quetes, list) else quetes.get("quetes", [])))
    gardiens = lire(os.path.join(DATA, "gardiens_realistes.json")).get("gardiens", {})
    ajouter("gardien", cles(gardiens))
    ajouter("titre", ids(lire(os.path.join(DATA, "titres.json")).get("titres", [])))
    ajouter("fenetre", [n[len("fenetre_"):] for n in basenames("scripts/fenetre_*.gd")])
    ajouter("histoire", [n for n in basenames("scripts/bdd/data/essai/histoire/*.json") if n[:2].isdigit()])
    return trouve


def disparus_de_main(inventaire):
    """Ce qui a été ajouté à main puis supprimé : mondes, lieux, scènes, données."""
    voulus = set(inventaire.get("disparus_voulus", []))
    try:
        sortie = subprocess.run(["git", "-C", RACINE, "log", "main", "--diff-filter=D", "--name-only", "--format=",
                                 "--", "scenes/mondes", "scenes/lieux", "scripts/bdd/data/mondes", "scripts/bdd/data/lieux_vivants",
                                 "scripts/bdd/data/boss_final"], capture_output=True, text=True, timeout=40)
    except (OSError, subprocess.TimeoutExpired):
        return None
    partis = set()
    for chemin in sortie.stdout.split():
        if chemin.endswith((".tscn", ".json")) and not os.path.exists(os.path.join(RACINE, chemin)):
            partis.add(chemin)
    return sorted(p for p in partis if p not in voulus)


def main():
    debut = time.time()
    parseur = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    parseur.add_argument("--noms", help="un fichier de noms, un par ligne")
    parseur.add_argument("--git", action="store_true", help="aussi ce qui a disparu de main")
    parseur.add_argument("--rapport", help="écrire aussi le rapport dans ce fichier")
    parseur.add_argument("--contenu", action="store_true", help="rouge seulement pour un contenu sans ligne ou disparu")
    args = parseur.parse_args()
    try:
        inventaire = lire(INVENTAIRE)
        trouve = chercher()
    except (OSError, ValueError, KeyError) as erreur:
        print("VÉRIFICATEUR EN PANNE : %s" % erreur)
        return 2
    choses = inventaire["choses"]
    couvert = {}
    caches = set()  # les empreintes des lignes réservées
    for chose in choses:
        for nom in chose.get("couvre", []):
            couvert[nom] = chose["id"]
        for e in chose.get("empreintes", []):
            caches.add(e)

    def montre(nom):
        famille, _, court = nom.partition(":")
        return "une chose réservée" if empreinte(court) in caches or empreinte(nom) in caches else nom

    rouge = []
    sans_ligne = sorted(n for n in trouve if n not in couvert and empreinte(n.partition(":")[2]) not in caches)
    for n in sans_ligne:
        rouge.append("SANS LIGNE : %s" % montre(n))
    empreintes_vues = {empreinte(n.partition(":")[2]) for n in trouve} | {empreinte(n) for n in trouve}
    for chose in choses:
        for e in chose.get("empreintes", []):
            if e not in empreintes_vues:
                rouge.append("DISPARU : une chose réservée (ligne %s)" % chose["id"])
    familles = {n.partition(":")[0] for n in trouve}
    for nom, chose in sorted(couvert.items()):
        if nom.partition(":")[0] in familles and nom not in trouve:
            rouge.append("DISPARU : %s (ligne %s)" % (montre(nom), chose))
    hors_histoire = []
    for chose in choses:
        etat = chose.get("etat", "")
        if etat in SANS_QUETE:
            continue
        if not str(chose.get("quete", "")).strip():
            hors_histoire.append(chose["id"])
    a_dire = []
    for i in hors_histoire:
        (a_dire if args.contenu else rouge).append("SANS QUÊTE : %s" % i)
    if args.noms:
        connus = " ".join([c["id"] + " " + c.get("nom", "") for c in choses] + list(couvert)).lower()
        with open(args.noms, encoding="utf-8") as f:
            for ligne in f:
                nom = ligne.split("|")[0].strip()
                if nom and not nom.startswith("#") and nom.lower() not in connus:
                    rouge.append("DEMANDÉ, SANS LIGNE : %s" % nom)
    if args.git:
        partis = disparus_de_main(inventaire)
        if partis is None:
            print("git indisponible : la recherche des disparus est sautée")
        else:
            for p in partis:
                rouge.append("PARTI DE MAIN : %s" % montre(p))
    dans_histoire = sum(1 for c in choses if str(c.get("quete", "")).strip() and c.get("etat") not in SANS_QUETE)
    a_reunir = sum(1 for c in choses if c.get("etat") == "à réunir")
    lignes = [
        "INVENTAIRE : %d choses ; %d sur le chemin de l'histoire ; %d à y mettre ; %d à réunir ; %d noms trouvés dans les données"
        % (len(choses), dans_histoire, len(hors_histoire), a_reunir, len(trouve)),
    ] + rouge + (["(pas encore dans l'histoire : %d)" % len(a_dire)] if a_dire else []) + ["%s en %.1f s" % ("ROUGE : %d" % len(rouge) if rouge else "VERT", time.time() - debut)]
    texte = "\n".join(lignes)
    print(texte)
    if args.rapport:
        with open(args.rapport, "w", encoding="utf-8") as f:
            f.write(texte + "\n")
    return 1 if rouge else 0


if __name__ == "__main__":
    sys.exit(main())

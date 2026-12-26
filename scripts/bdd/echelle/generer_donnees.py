#!/usr/bin/env python3
"""Génère un jeu de données synthétique d'une taille N donnée, dans les trois
formats mesurés (JSON pour les dictionnaires, SQLite, et le JSON source dont
`gen_tres.gd` dérive les .tres — Godot doit écrire lui-même le format .tres,
Python ne peut pas).

Forme d'une entrée : volontairement générique (id, nom, catégorie, rareté,
quelques nombres, une description, des tags) — c'est la forme d'une ligne de
catalogue (objet/sort/gabarit) ET d'une ligne d'état du monde (instance posée,
PNJ vivant...), donc un bon gabarit pour mesurer "qu'est-ce qui casse quand le
nombre de lignes grandit", indépendamment de la nature exacte du contenu.

Usage :
    python3 generer_donnees.py <N> <dossier_sortie>

Graine fixe (20261226) pour reproductibilité : deux exécutions avec le même N
produisent exactement le même contenu.
"""
import json
import os
import random
import sqlite3
import sys

CATEGORIES = ["arme", "armure", "consommable", "materiau", "quete", "decor", "monture", "cle"]
RARETES = ["commun", "rare", "epique", "legendaire"]
ADJ = ["ancien", "rouille", "scintillant", "use", "robuste", "fragile", "grossier", "raffine", "massif", "delicat"]
NOMS = ["epee", "hache", "bouclier", "casque", "potion", "amulette", "anneau", "fiole", "parchemin", "gemme",
        "cuirasse", "arc", "dague", "masse", "lance", "botte", "gant", "cape", "minerai", "herbe",
        "torche", "corde", "filet", "tonneau", "coffre", "cle", "selle", "harnais", "pierre", "cristal"]
TAGS = ["craft", "butin", "vente", "quete", "rare", "ancien", "magique", "fragile", "empilable", "unique"]


def generer(n: int):
    rng = random.Random(20261226)
    entrees = []
    for i in range(1, n + 1):
        eid = f"ent_{i:07d}"
        categorie = CATEGORIES[i % len(CATEGORIES)]
        nom = f"{rng.choice(ADJ)} {rng.choice(NOMS)}"
        rarete = rng.choices(RARETES, weights=[60, 25, 12, 3])[0]
        degats = rng.randint(1, 60) if categorie == "arme" else 0
        armure = rng.randint(1, 40) if categorie == "armure" else 0
        entrees.append({
            "id": eid,
            "nom": nom,
            "type": categorie,
            "valeur": rng.randint(1, 500),
            "poids": round(rng.uniform(0.1, 20.0), 2),
            "rarete": rarete,
            "degats": degats,
            "armure": armure,
            "description": f"{nom.capitalize()} trouve dans les donjons du royaume, numero {i}.",
            "tags": rng.sample(TAGS, k=rng.randint(1, 3)),
        })
    return entrees


def ecrire_json(entrees, chemin):
    with open(chemin, "w", encoding="utf-8") as f:
        json.dump(entrees, f, ensure_ascii=False)


def ecrire_sqlite(entrees, chemin):
    if os.path.exists(chemin):
        os.remove(chemin)
    con = sqlite3.connect(chemin)
    cur = con.cursor()
    cur.execute("""CREATE TABLE entrees (
        id TEXT PRIMARY KEY, nom TEXT, type TEXT, valeur INTEGER, poids REAL,
        rarete TEXT, degats INTEGER, armure INTEGER, description TEXT, tags TEXT)""")
    cur.execute("CREATE INDEX idx_entrees_type_rarete ON entrees(type, rarete)")
    cur.executemany("INSERT INTO entrees VALUES (?,?,?,?,?,?,?,?,?,?)", [
        (e["id"], e["nom"], e["type"], e["valeur"], e["poids"], e["rarete"], e["degats"], e["armure"],
         e["description"], ",".join(e["tags"])) for e in entrees])
    con.commit()
    con.close()


def main():
    if len(sys.argv) != 3:
        print("Usage: generer_donnees.py <N> <dossier_sortie>", file=sys.stderr)
        sys.exit(1)
    n = int(sys.argv[1])
    out = sys.argv[2]
    os.makedirs(f"{out}/json", exist_ok=True)
    os.makedirs(f"{out}/sqlite", exist_ok=True)

    entrees = generer(n)
    ecrire_json(entrees, f"{out}/json/entrees.json")
    ecrire_sqlite(entrees, f"{out}/sqlite/catalogue.db")
    print(f"OK : {n} entrees -> {out}/json/entrees.json , {out}/sqlite/catalogue.db")


if __name__ == "__main__":
    main()

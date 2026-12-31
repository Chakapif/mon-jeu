#!/usr/bin/env python3
"""Lit les fiches de FSD50K (Freesound, UPF, publié sur Zenodo, copie Hugging Face) et garde
une ligne par son utile : licence CC0 ou CC-BY, classe utile. Rien n'est exécuté du jeu de données."""
import csv, json, os, sys, urllib.request
B = "https://huggingface.co/datasets/Fhrozen/FSD50k/resolve/ccf1acaff12f3f4a4c10052dddafbb6d22152c9b/"
D = "fsd50k"; os.makedirs(D, exist_ok=True)
def prendre(f):
    c = os.path.join(D, f.replace("/", "_"))
    if not os.path.exists(c):
        r = urllib.request.Request(B + f, headers={"User-Agent": "game-sound-fetch/1.0"})
        d = urllib.request.urlopen(r, timeout=100).read(); open(c + ".x", "wb").write(d); os.rename(c + ".x", c)
    return c
licences = {}
sortie = open(sys.argv[1], "w", encoding="utf8")
for part in ("dev", "eval"):
    infos = json.load(open(prendre(f"metadata/{part}_clips_info_FSD50K.json"), encoding="utf8"))
    for l in csv.DictReader(open(prendre(f"labels/{part}.csv"), encoding="utf8")):
        i = infos.get(l["fname"])
        if not i: continue
        u = i["license"]
        s = "0" if "zero" in u or "publicdomain" in u else "BY" if "/by/" in u else None
        licences[u] = licences.get(u, 0) + 1
        if s is None: continue
        t = lambda x: " ".join(str(x).split()).replace("\t", " ")
        sortie.write("\t".join([part, l["fname"], s, l["labels"], t(i["title"])[:70], t(i["uploader"]), ",".join(i["tags"])[:110], t(i["description"])[:160], u]) + "\n")
print(licences)

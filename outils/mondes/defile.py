"""Les falaises du défilé, seul passage entre la carte d'essai et les terres du Nord.

    python3 outils/mondes/defile.py                  place les falaises (lieux.json) et vérifie le chemin
    python3 outils/mondes/defile.py <dossier>        refait aussi les modèles, depuis les scans allégés

Les parois suivent la route « Le défilé » de relief.json. Le contrôle lit les vrais triangles de
collision : à hauteur d'homme, rien n'approche de l'axe à moins de LIBRE mètres."""
import json
import re
import struct
import sys
from io import BytesIO
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).parent))
from images import lire_relief  # noqa: E402

RACINE = Path(__file__).resolve().parents[2]
MODELES = RACINE / "assets/mondes_modeles"
NORD = RACINE / "scripts/bdd/data/mondes/nord"
LIBRE = 4.4
MUR = 507.0  # z : la muraille de la carte d'essai et ses tours ; aucune falaise ne la traverse
# modèle, côté (-1 ouest, 1 est), z, taille, écart en plus (m), tour en plus (degrés), enfoui (m)
PAROIS = [("falaise_fracturee", -1, 480, 1.35, 0.0, 4, 2.0), ("falaise_fracturee", 1, 476, 0.95, 0.0, -4, 1.5),
          ("falaise_fracturee", 1, 456, 1.5, 0.0, 0, 2.5), ("falaise_blocs", -1, 452, 1.9, 0.0, 6, 2.0),
          ("falaise_fracturee", -1, 419, 1.35, 0.0, -4, 2.5), ("falaise_blocs", 1, 420, 1.8, 0.0, 5, 2.0)]
# Plus au nord, le bras de mer et les deux reines : une falaise y cacherait celle de l'est.


def ouvrir(chemin):
    octets = Path(chemin).read_bytes()
    n = struct.unpack("<I", octets[12:16])[0]
    return json.loads(octets[20:20 + n]), octets[28 + n:]


def tableau(j, donnees, i):
    a = j["accessors"][i]
    v = j["bufferViews"][a["bufferView"]]
    sorte = {5123: "<u2", 5125: "<u4", 5126: "<f4"}[a["componentType"]]
    large = {"SCALAR": 1, "VEC2": 2, "VEC3": 3}[a["type"]]
    debut = v.get("byteOffset", 0) + a.get("byteOffset", 0)
    pas = v.get("byteStride", 0) or np.dtype(sorte).itemsize * large
    brut = np.lib.stride_tricks.as_strided(np.frombuffer(donnees, "u1", offset=debut)[:1], (a["count"], np.dtype(sorte).itemsize * large), (pas, 1))
    return np.ascontiguousarray(brut).view(sorte).reshape(a["count"], large)


def alleger(source, cible):
    """La forme seule : l'image et le relief vont à part, communs au modèle complet et au léger."""
    j, donnees = ouvrir(source)
    p = j["meshes"][0]["primitives"][0]
    noms = [k for k in ("POSITION", "NORMAL", "TEXCOORD_0") if k in p["attributes"]]
    blocs = [tableau(j, donnees, p["attributes"][k]) for k in noms] + [tableau(j, donnees, p["indices"])]
    acces, vues, corps = [], [], b""
    for nom, t in zip(noms + ["indices"], blocs):
        vues.append({"buffer": 0, "byteOffset": len(corps), "byteLength": t.nbytes, "target": 34963 if nom == "indices" else 34962})
        a = {"bufferView": len(vues) - 1, "count": len(t), "componentType": {"<f4": 5126, "<u2": 5123, "<u4": 5125}[t.dtype.str],
             "type": {1: "SCALAR", 2: "VEC2", 3: "VEC3"}[t.shape[1]]}
        if nom == "POSITION":
            a["min"], a["max"] = t.min(0).tolist(), t.max(0).tolist()
        acces.append(a)
        corps += t.tobytes() + b"\0" * (-t.nbytes % 4)
    nom = Path(cible).stem
    tete = json.dumps({"asset": {"version": "2.0"}, "scene": 0, "scenes": [{"nodes": [0]}], "nodes": [{"mesh": 0, "name": nom}],
                       "meshes": [{"name": nom, "primitives": [{"attributes": {k: i for i, k in enumerate(noms)}, "indices": len(noms)}]}],
                       "accessors": acces, "bufferViews": vues, "buffers": [{"byteLength": len(corps)}]}).encode()
    tete += b" " * (-len(tete) % 4)
    Path(cible).write_bytes(struct.pack("<III", 0x46546C67, 2, 28 + len(tete) + len(corps)) + struct.pack("<II", len(tete), 0x4E4F534A)
                            + tete + struct.pack("<II", len(corps), 0x004E4942) + corps)
    return j, donnees


def refaire(dossier):
    from PIL import Image
    for nom in ("falaise-fracturee", "falaise-blocs"):
        ici = nom.replace("-", "_")
        for suite in ("-loin", "-collision", ""):
            j, donnees = alleger(Path(dossier) / f"{nom}{suite}.glb", MODELES / f"{ici}{suite.replace('-', '_')}.glb")
        for image in j["images"]:
            v = j["bufferViews"][image["bufferView"]]
            o = v.get("byteOffset", 0)
            role = "relief" if image["name"].endswith("_r") else "couleur"
            Image.open(BytesIO(donnees[o:o + v["byteLength"]])).convert("RGB").save(MODELES / f"{ici}_{role}.webp", quality=88, method=6)


def axe():
    """La route du défilé, un point par mètre : x, z, vers le sud."""
    from fabriquer import courbe
    route = next(r for r in json.loads((NORD / "relief.json").read_text())["routes"] if r["_"].startswith("Le défilé"))
    return np.asarray(courbe(route["points"], 1.0))[:, :2]


def placer():
    ligne = axe()
    sol = lire_relief(RACINE / "assets/mondes/nord/relief.exr")
    hauteur = lambda x, z: float(sol[round((z + 512) / 2), round((x + 682) / 2)])
    fiches, pire = [], 99.0
    for n, (modele, cote, z, taille, plus, tour, enfoui) in enumerate(PAROIS, 1):
        i = int(np.argmin(np.abs(ligne[:, 1] - z)))
        a, b = ligne[max(i - 12, 0)], ligne[min(i + 12, len(ligne) - 1)]
        sens = (b - a) / np.hypot(*(b - a))
        sens = sens if sens[1] > 0 else -sens  # vers le sud
        dehors = np.array([sens[1], -sens[0]]) * cote  # vers l'est, ou vers l'ouest
        cap = np.degrees(np.arctan2(-dehors[0], -dehors[1])) + tour  # sa face (+Z) regarde le chemin
        j, donnees = ouvrir(MODELES / f"{modele}_collision.glb")
        points = tableau(j, donnees, j["meshes"][0]["primitives"][0]["attributes"]["POSITION"]) * taille
        c, s = np.cos(np.radians(cap)), np.sin(np.radians(cap))
        tourne = np.column_stack([points[:, 0] * c + points[:, 2] * s, points[:, 1], -points[:, 0] * s + points[:, 2] * c])
        bas = hauteur(*ligne[i]) - enfoui
        proche = tourne[tourne[:, 1] < enfoui + 5.0]
        ecart = 0.0
        while True:  # on recule la paroi jusqu'à laisser le chemin libre
            ici = ligne[i] + dehors * ecart
            loin = np.hypot(proche[:, None, 0] + ici[0] - ligne[None, :, 0], proche[:, None, 2] + ici[1] - ligne[None, :, 1]).min()
            if loin >= LIBRE + 0.8 + plus:
                break
            ecart += 0.25
        # Le sol peut descendre sous elle, vers la mer : son pied va jusqu'au plus bas, jamais en l'air.
        pied = tourne[tourne[:, 1] < 1.0][:, [0, 2]] + ici
        bas = min(bas, min(hauteur(*p) for p in pied) - 0.5)
        pire = min(pire, loin)
        assert tourne[:, 2].max() + ici[1] < MUR, f"paroi_{n} traverse la muraille : {tourne[:, 2].max() + ici[1]:.1f}"
        fiches.append({"id": f"paroi_{n}", "nom": "Une paroi du défilé", "genre": "lieu", "x": round(float(ici[0]), 1), "z": round(float(ici[1]), 1),
                       "cap_deg": round(float(cap), 1), "y": round(bas, 1), "sol": "air", "discret": True, "vu_m": 260, "pres_m": 70,
                       "modele": f"res://assets/mondes_modeles/{modele}.glb", "loin": f"res://assets/mondes_modeles/{modele}_loin.glb",
                       "corps": f"res://assets/mondes_modeles/{modele}_collision.glb",
                       "matiere": f"res://assets/mondes_modeles/{modele}.tres", "echelle": taille})
        print(f"paroi_{n} {modele} en ({ici[0]:.0f}, {ici[1]:.0f}), cap {cap:.0f}, à {loin:.1f} m de l'axe, haut {16 * taille - enfoui:.0f} m")
    chemin = NORD / "lieux.json"
    texte = re.sub(r'\t\{"id": "paroi_\d+".*\n', "", chemin.read_text())
    repere = '\t{"id": "libre_nord", '
    assert texte.count(repere) == 1
    texte = texte.replace(repere, "".join("\t" + json.dumps(f, ensure_ascii=False) + ",\n" for f in fiches) + repere)
    json.loads(texte)
    chemin.write_text(texte)
    print(f"chemin libre sur {pire:.1f} m de chaque côté de l'axe")
    assert pire >= LIBRE


if __name__ == "__main__":
    if len(sys.argv) > 1:
        refaire(sys.argv[1])
    placer()

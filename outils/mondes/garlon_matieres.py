"""Réunit les matières de Garlon et de son cheval, sans changer leur allure.

    python3 outils/mondes/garlon_matieres.py entree.glb sortie.glb     (numpy, scipy, Pillow)

Chaque matière coûte un dessin par image : 17 pour le cavalier, 6 pour l'homme à pied. Les images
sont rangées côte à côte dans une seule, sans changer de taille, et les couleurs unies y deviennent
une petite case. Il en reste quatre à cheval (l'homme, sa lance, le cheval, ce qui est découpé :
crins et drap) et trois à pied (l'homme, sa lance, son épée). Les images de couleur sont enregistrées
déjà multipliées par la teinte de leur matière. Les os et les gestes ne sont pas touchés ; la dague
et les rênes rejoignent la peau de leur voisin, au même endroit.

À la fin, il vérifie : même nombre de triangles, mêmes places dans trois gestes, mêmes couleurs.
"""
import io
import json
import struct
import sys

import numpy as np
from PIL import Image
from scipy.spatial import cKDTree

TYPES = {5126: "<f4", 5121: "u1", 5123: "<u2", 5125: "<u4"}
NOMBRES = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16}

# Chaque image réunie : sa taille, et la place (x, y) de chaque matière. Une matière sans image reçoit
# une case de CASE points. MARGE : autour de chacune, son bord recopié, pour qu'au loin les voisines
# ne se mélangent pas.
CASE = 32
MARGE = 16
PLANS = [
    {"nom": "homme", "taille": (2048, 2048), "relief": True, "coupe": False,
     "places": {"knight": (0, 0), "weapons": (1024, 0), "cloth": (0, 1024)}},
    # Les armes gardent leur nœud : on les cache. Même image que l'homme, sans relief.
    {"nom": "armes", "taille": (2048, 2048), "relief": False, "coupe": False, "image_de": "homme",
     "places": {"epee": (1024, 1024), "hampe": (1408, 1024), "fer": (1472, 1024)}},
    {"nom": "cheval", "taille": (2048, 1536), "relief": False, "coupe": False,
     "places": {"robe": (0, 0), "acier_use": (1776, 0), "cuir_selle": (1776, 544), "sabot": (1776, 832),
                "oeil": (1600, 1056), "oreille": (1680, 1056), "queue": (1760, 1056), "cuir_bride": (1840, 1056), "renes": (1920, 1056)}},
    {"nom": "decoupe", "taille": (2048, 1536), "relief": False, "coupe": True,
     "places": {"drap": (0, 0), "crins": (1776, 0), "fanons": (1776, 544)}},
]


def lire(chemin):
    octets = open(chemin, "rb").read()
    long = struct.unpack("<I", octets[12:16])[0]
    return json.loads(octets[20:20 + long]), octets[28 + long:]


def tableau(j, b, i):
    a = j["accessors"][i]
    v = j["bufferViews"][a["bufferView"]]
    n = NOMBRES[a["type"]]
    return np.frombuffer(b, TYPES[a["componentType"]], a["count"] * n, v.get("byteOffset", 0) + a.get("byteOffset", 0)).reshape(-1, n)


def matrice(n):
    if "matrix" in n:
        return np.array(n["matrix"], float).reshape(4, 4).T
    x, y, z, w = n.get("rotation", [0, 0, 0, 1])
    m = np.eye(4)
    m[:3, :3] = np.array([[1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)],
                          [2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)],
                          [2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)]]) * np.array(n.get("scale", [1, 1, 1]))
    m[:3, 3] = n.get("translation", [0, 0, 0])
    return m


def srgb(lin):
    lin = np.clip(lin, 0, 1)
    return np.where(lin <= 0.0031308, lin * 12.92, 1.055 * lin ** (1 / 2.4) - 0.055)


def lineaire(s):
    return np.where(s <= 0.04045, s / 12.92, ((s + 0.055) / 1.055) ** 2.4)


# --- Les images -----------------------------------------------------------------------------

def image_de(j, b, t):
    if t is None:
        return None
    t = j["textures"][t["index"]]
    k = t.get("source", t.get("extensions", {}).get("EXT_texture_webp", {}).get("source"))
    v = j["bufferViews"][j["images"][k]["bufferView"]]
    o = v.get("byteOffset", 0)
    return Image.open(io.BytesIO(b[o:o + v["byteLength"]]))


def dessin(j, b, m):
    """Couleur (sRGB, alpha), métal et rugosité, relief : trois images de la même taille."""
    p = m["pbrMetallicRoughness"]
    facteur = np.array(p.get("baseColorFactor", [1, 1, 1, 1]), float)
    couleur = image_de(j, b, p.get("baseColorTexture"))
    taille = couleur.size if couleur else (CASE, CASE)
    c = np.asarray(couleur.convert("RGBA"), float) / 255 if couleur else np.ones((CASE, CASE, 4))
    if not np.allclose(facteur, 1):
        c = np.concatenate([srgb(lineaire(c[..., :3]) * facteur[:3]), c[..., 3:] * facteur[3]], -1)
    mr = image_de(j, b, p.get("metallicRoughnessTexture"))
    mr = np.asarray(mr.convert("RGB").resize(taille, Image.LANCZOS), float) / 255 if mr else np.ones(c.shape[:2] + (3,))
    mr = mr * [0, p.get("roughnessFactor", 1), p.get("metallicFactor", 1)]
    r = image_de(j, b, m.get("normalTexture"))
    r = np.asarray(r.convert("RGB").resize(taille, Image.LANCZOS)) if r else np.full(c.shape[:2] + (3,), [128, 128, 255], np.uint8)
    return np.round(c * 255).astype(np.uint8), np.round(mr * 255).astype(np.uint8), r


def poser(grande, petite, x, y, marge=0):
    p = np.pad(petite, ((marge, marge), (marge, marge), (0, 0)), "edge")
    x, y = x - marge, y - marge
    p = p[max(-y, 0):grande.shape[0] - y, max(-x, 0):grande.shape[1] - x]
    x, y = max(x, 0), max(y, 0)
    grande[y:y + p.shape[0], x:x + p.shape[1]] = p


# --- Réunir ---------------------------------------------------------------------------------

def reunir(entree, sortie):
    j, b = lire(entree)
    b = bytes(b)
    par_nom = {m["name"]: k for k, m in enumerate(j["materials"])}
    inconnues = set(par_nom) - {n for p in PLANS for n in p["places"]}
    assert not inconnues, f"matières sans place : {inconnues}"
    noeuds, parent = j["nodes"], {}
    for k, n in enumerate(noeuds):
        for c in n.get("children", []):
            parent[c] = k

    vues, neufs, textures, images = [], [], [], []

    def ranger(octets, cible=None):
        vues.append((octets, cible))
        return len(vues) - 1

    def ajouter(t, genre, cible=None, bornes=False):
        t = np.ascontiguousarray(t)
        a = {"bufferView": ranger(t.tobytes(), cible), "componentType": {"f": 5126, "u1": 5121, "u2": 5123, "u4": 5125}["f" if t.dtype.kind == "f" else t.dtype.str[1:]],
             "count": len(t), "type": genre}
        if bornes:
            a["min"], a["max"] = t.reshape(len(t), -1).min(0).tolist(), t.reshape(len(t), -1).max(0).tolist()
        neufs.append(a)
        return len(neufs) - 1

    def texture(points):
        f = io.BytesIO()
        Image.fromarray(points).save(f, "WEBP", quality=95, method=6, exact=True, use_sharp_yuv=True)
        images.append({"mimeType": "image/webp", "bufferView": ranger(f.getvalue())})
        textures.append({"sampler": 0, "extensions": {"EXT_texture_webp": {"source": len(images) - 1}}})
        return {"index": len(textures) - 1}

    # Une seule image par plan ; « armes » dessine dans celle de l'homme.
    grandes, place_de = {}, {}
    for plan in PLANS:
        ici = [n for n in plan["places"] if n in par_nom]
        if not ici:
            continue
        l, h = plan["taille"]
        g = grandes.setdefault(plan.get("image_de", plan["nom"]), [np.zeros((h, l, 4), np.uint8), np.zeros((h, l, 3), np.uint8), np.full((h, l, 3), [128, 128, 255], np.uint8)])
        dessins = {n: dessin(j, b, j["materials"][par_nom[n]]) for n in ici}
        for marge in (MARGE, 0):  # les bords d'abord, les images par-dessus
            for n in ici:
                if marge == 0 or plan["nom"] != "homme":  # les siennes se touchent
                    for grande, petite in zip(g, dessins[n]):
                        poser(grande, petite, *plan["places"][n], marge)
        for n in ici:
            x, y = plan["places"][n]
            d = dessins[n]
            place_de[n] = (plan["nom"], x, y, d[0].shape[1], d[0].shape[0], l, h, "baseColorTexture" in j["materials"][par_nom[n]]["pbrMetallicRoughness"])
    faites = {n: [texture(c if any(p["nom"] == n and p["coupe"] for p in PLANS) else c[..., :3]), texture(mr), r] for n, (c, mr, r) in grandes.items()}
    matieres, rang = [], {}
    for plan in PLANS:
        if not any(v[0] == plan["nom"] for v in place_de.values()):
            continue
        t = faites[plan.get("image_de", plan["nom"])]
        m = {"name": plan["nom"], "doubleSided": True, "pbrMetallicRoughness": {"baseColorTexture": t[0], "metallicRoughnessTexture": t[1]}}
        if plan["relief"]:
            m["normalTexture"] = texture(t[2])
        if plan["coupe"]:
            m.update(alphaMode="MASK", alphaCutoff=0.5)
        rang[plan["nom"]] = len(matieres)
        matieres.append(m)

    # Les os des rênes s'ajoutent à ceux du cheval : une seule peau pour les deux.
    peaux = [{"joints": list(s["joints"]), "ibm": tableau(j, b, s["inverseBindMatrices"]).reshape(-1, 4, 4).transpose(0, 2, 1).astype(float)} for s in j["skins"]]
    vers = {k: (k, 0) for k in range(len(peaux))}
    if len(peaux) == 3:
        vers[2] = (1, len(peaux[1]["joints"]))
        peaux[1]["joints"] += peaux[2]["joints"]
        peaux[1]["ibm"] = np.concatenate([peaux[1]["ibm"], peaux[2]["ibm"]])
        peaux.pop()

    # Ce qui se dessine : (plan, peau ou nœud) -> morceaux.
    tas, premier = {}, {}
    for k, n in enumerate(noeuds):
        if "mesh" not in n:
            continue
        for q in j["meshes"][n["mesh"]]["primitives"]:
            nom = j["materials"][q["material"]]["name"]
            plan, x, y, l, h, L, H, a_une_image = place_de[nom]
            at = q["attributes"]
            p, nrm = tableau(j, b, at["POSITION"]).astype(float), tableau(j, b, at["NORMAL"]).astype(float)
            if a_une_image:
                uv = tableau(j, b, at["TEXCOORD_0"]).astype(float)
                assert uv.min() >= -1e-4 and uv.max() <= 1.0001, (nom, "image répétée")
            else:
                uv = np.full((len(p), 2), 0.5)
            uv = (np.array([x, y]) + np.clip(uv, 0.5 / np.array([l, h]), 1 - 0.5 / np.array([l, h])) * [l, h]) / [L, H]
            if plan == "armes":  # reste sur son nœud, sans peau
                clef, os_, poids = (plan, "noeud", k), None, None
            elif "skin" in n:
                s, decale = vers[n["skin"]]
                clef = (plan, "peau", s)
                os_, poids = tableau(j, b, at["JOINTS_0"]).astype(np.uint16) + decale, tableau(j, b, at["WEIGHTS_0"]).astype("<f4")
            else:  # tenue par un os : elle en prend la peau, au même endroit
                local, o = matrice(n), parent[k]
                while o not in peaux[0]["joints"]:
                    assert not any(c["target"].get("node") == o for a in j["animations"] for c in a["channels"]), "un nœud animé entre elle et son os"
                    local, o = matrice(noeuds[o]) @ local, parent[o]
                rang_os = peaux[0]["joints"].index(o)
                m = np.linalg.inv(peaux[0]["ibm"][rang_os]) @ local
                p = p @ m[:3, :3].T + m[:3, 3]
                nrm = nrm @ np.linalg.inv(m[:3, :3])
                nrm /= np.linalg.norm(nrm, axis=1, keepdims=True)
                clef = (plan, "peau", 0)
                os_, poids = np.zeros((len(p), 4), np.uint16), np.zeros((len(p), 4), "<f4")
                os_[:, 0], poids[:, 0] = rang_os, 1.0
            tas.setdefault(clef, []).append((p, nrm, uv, os_, poids, tableau(j, b, q["indices"]).ravel().astype(np.uint32)))
            if "skin" in n or plan == "armes":
                premier.setdefault(clef, k)
    maillages = []
    for n in noeuds:
        n.pop("mesh", None)
        n.pop("skin", None)
    for clef, morceaux in tas.items():
        debut = np.cumsum([0] + [len(m[0]) for m in morceaux])
        joint = lambda i: np.concatenate([m[i] for m in morceaux])
        at = {"POSITION": ajouter(joint(0).astype("<f4"), "VEC3", 34962, True), "NORMAL": ajouter(joint(1).astype("<f4"), "VEC3", 34962),
              "TEXCOORD_0": ajouter(joint(2).astype("<f4"), "VEC2", 34962)}
        if clef[1] == "peau":
            at["JOINTS_0"] = ajouter(joint(3).astype("<u2"), "VEC4", 34962)
            at["WEIGHTS_0"] = ajouter(joint(4), "VEC4", 34962)
        indices = np.concatenate([m[5] + d for m, d in zip(morceaux, debut)])
        n = noeuds[premier[clef]]
        maillages.append({"name": n["name"], "primitives": [{"attributes": at, "indices": ajouter(indices.reshape(-1, 1).astype("<u4"), "SCALAR", 34963), "material": rang[clef[0]]}]})
        n["mesh"] = len(maillages) - 1
        if clef[1] == "peau":
            n["skin"] = clef[2]

    # Les gestes : les mêmes nombres, recopiés.
    copies = {}

    def copier(i):
        if i not in copies:
            a = j["accessors"][i]
            copies[i] = ajouter(tableau(j, b, i), a["type"], None, "min" in a)
        return copies[i]

    for a in j["animations"]:
        for s in a["samplers"]:
            s["input"], s["output"] = copier(s["input"]), copier(s["output"])
    j["skins"] = [{"joints": s["joints"], "inverseBindMatrices": ajouter(s["ibm"].transpose(0, 2, 1).reshape(-1, 16).astype("<f4"), "MAT4")} for s in peaux]
    binaire, plans_vues = b"", []
    for octets, cible in vues:
        v = {"buffer": 0, "byteOffset": len(binaire), "byteLength": len(octets)}
        if cible:
            v["target"] = cible
        plans_vues.append(v)
        binaire += octets + b"\0" * (-len(octets) % 4)
    j.update(accessors=neufs, bufferViews=plans_vues, buffers=[{"byteLength": len(binaire)}], images=images, textures=textures,
             samplers=[{"magFilter": 9729, "minFilter": 9987}], materials=matieres, meshes=maillages,
             extensionsUsed=["EXT_texture_webp"], extensionsRequired=["EXT_texture_webp"])
    texte = json.dumps(j, separators=(",", ":"), ensure_ascii=False).encode()
    texte += b" " * (-len(texte) % 4)
    with open(sortie, "wb") as f:
        f.write(b"glTF" + struct.pack("<II", 2, 28 + len(texte) + len(binaire)) + struct.pack("<I", len(texte)) + b"JSON" + texte
                + struct.pack("<I", len(binaire)) + b"BIN\0" + binaire)


# --- Vérifier -------------------------------------------------------------------------------

def mondes(j, b, geste, t):
    """La place de chaque nœud à l'instant t du geste."""
    noeuds = [dict(n) for n in j["nodes"]]
    for c in geste["channels"]:
        s = geste["samplers"][c["sampler"]]
        temps, v = tableau(j, b, s["input"]).ravel(), tableau(j, b, s["output"]).astype(float)
        assert s.get("interpolation", "LINEAR") in ("LINEAR", "STEP")
        i = int(np.clip(np.searchsorted(temps, t) - 1, 0, max(len(temps) - 2, 0)))
        k = min(i + 1, len(temps) - 1)
        part = float(np.clip((t - temps[i]) / max(temps[k] - temps[i], 1e-9), 0, 1))
        a, z = v[i], v[k]
        if c["target"]["path"] == "rotation":
            z = z if a @ z >= 0 else -z
            r = a * (1 - part) + z * part
            r = r / np.linalg.norm(r)
        else:
            r = a * (1 - part) + z * part
        noeuds[c["target"]["node"]].pop("matrix", None)
        noeuds[c["target"]["node"]][c["target"]["path"]] = r.tolist()
    parent = {c: k for k, n in enumerate(noeuds) for c in n.get("children", [])}
    faits = {}

    def monde(k):
        if k not in faits:
            faits[k] = (monde(parent[k]) if k in parent else np.eye(4)) @ matrice(noeuds[k])
        return faits[k]
    return [monde(k) for k in range(len(noeuds))]


def releve(chemin, geste, quand):
    """Les coins de tous les triangles à cet instant, et la couleur au milieu de chacun."""
    j, b = lire(chemin)
    a = next(a for a in j["animations"] if a["name"] == geste)
    m = mondes(j, b, a, quand)
    coins, couleurs, lus = [], [], {}
    for k, n in enumerate(j["nodes"]):
        if "mesh" not in n:
            continue
        for q in j["meshes"][n["mesh"]]["primitives"]:
            at = q["attributes"]
            p = np.c_[tableau(j, b, at["POSITION"]).astype(float), np.ones(j["accessors"][at["POSITION"]]["count"])]
            if "skin" in n:
                s = j["skins"][n["skin"]]
                ibm = tableau(j, b, s["inverseBindMatrices"]).reshape(-1, 4, 4).transpose(0, 2, 1).astype(float)
                os_ = np.stack([m[o] @ ibm[i] for i, o in enumerate(s["joints"])])
                w = tableau(j, b, at["WEIGHTS_0"]).astype(float)
                p = np.einsum("nk,nkij,nj->ni", w, os_[tableau(j, b, at["JOINTS_0"]).astype(int)], p)
            else:
                p = p @ m[k].T
            tri = tableau(j, b, q["indices"]).ravel().astype(int).reshape(-1, 3)
            coins.append(p[tri][:, :, :3])
            if q["material"] not in lus:
                lus[q["material"]] = dessin(j, b, j["materials"][q["material"]])
            c, mr, _ = lus[q["material"]]
            if "TEXCOORD_0" in at:
                uv = tableau(j, b, at["TEXCOORD_0"]).astype(float)[tri].mean(1)
            else:
                uv = np.full((len(tri), 2), 0.5)
            x, y = (np.clip(uv, 0, 0.99999) * [c.shape[1], c.shape[0]]).astype(int).T
            couleurs.append(np.c_[c[y, x], mr[y, x][:, 1:]].astype(int))
    return np.concatenate(coins), np.concatenate(couleurs), len(j["materials"]), sum("mesh" in n for n in j["nodes"])


def verifier(avant, apres):
    j, _ = lire(avant)
    bon = True
    for a in j["animations"][:3]:
        p, c, m0, d0 = releve(avant, a["name"], 0.37)
        q, d, m1, d1 = releve(apres, a["name"], 0.37)
        assert len(p) == len(q), "des triangles manquent"
        # Le rang des triangles a changé : chacun retrouve le sien par sa place (six voisins, il y en a de doublés).
        grand = np.abs(p).max()
        _, voisins = cKDTree(q.mean(1)).query(p.mean(1), k=6)
        ecarts = np.abs(p[:, None] - q[voisins]).max(axis=(2, 3)) / grand
        teintes = np.abs(c[:, None] - d[voisins]).max(2)
        ecart, e = ecarts.min(1), np.where(ecarts < 1e-4, teintes, 999).min(1)
        bon &= bool((ecart < 1e-4).all())
        print(f"{a['name']} : {len(p)} triangles, {(ecart < 1e-4).mean():.2%} à la même place, "
              f"couleur à {np.percentile(e, 50):.0f} sur 255 près (au milieu), {np.percentile(e, 95):.0f} (95 %) ; matières {m0} -> {m1}")
    return bon


if __name__ == "__main__":
    reunir(sys.argv[1], sys.argv[2])
    sys.exit(0 if verifier(sys.argv[1], sys.argv[2]) else 1)

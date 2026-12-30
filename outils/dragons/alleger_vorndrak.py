"""Allège la peau de Vorndrak sans la trouer, et la remet sur ses os.

    gltfpack -i <modèle d'origine> -o leger.glb -si 0.075 -noq -km
    python3 outils/dragons/alleger_vorndrak.py leger.glb assets/dragons/vorndrak/dragon.glb assets/dragons/vorndrak/dragon_ferme.glb

Sans « -kn » : le modèle d'origine est en dix morceaux, et allégés chacun de son côté leurs bords
s'écartent (1 750 bords ouverts la première fois). L'image, la matière, les os et les gestes viennent du
modèle du jeu ; chaque point reprend les poids de l'ancienne peau à cet endroit, et deux points au même
endroit ont les mêmes : rien ne s'ouvre quand il bouge. S'arrête s'il reste un trou. Il faut numpy et scipy.
"""
import sys
from pathlib import Path

import numpy as np
from scipy.sparse import coo_matrix
from scipy.sparse.csgraph import connected_components
from scipy.spatial import cKDTree

sys.path.insert(0, str(Path(__file__).parent))
from animer_vorndrak import reunir  # noqa: E402
from gltf_outils import Glb  # noqa: E402


def souder(p):
    """Un numéro par endroit : les points jumeaux d'une couture ont le même."""
    paires = cKDTree(p).query_pairs(np.linalg.norm(np.ptp(p, axis=0)) * 1e-5, output_type="ndarray")
    n = len(p)
    return connected_components(coo_matrix((np.ones(len(paires)), (paires[:, 0], paires[:, 1])), (n, n)), directed=False)[1]


def bords_ouverts(tri, ou):
    f = ou[tri]
    f = f[(f[:, 0] != f[:, 1]) & (f[:, 1] != f[:, 2]) & (f[:, 0] != f[:, 2])]
    _, combien = np.unique(np.sort(np.concatenate([f[:, [0, 1]], f[:, [1, 2]], f[:, [2, 0]]]), 1), axis=0, return_counts=True)
    return int((combien == 1).sum())


def poids_repris(p, n, ou, jeu):
    """Au plus près sur l'ancienne peau, là où elle regarde du même côté."""
    at = jeu.j["meshes"][0]["primitives"][0]["attributes"]
    q, m = jeu.lire(at["POSITION"]).astype(float), jeu.lire(at["NORMAL"]).astype(float)
    os4, w = jeu.lire(at["JOINTS_0"]).astype(int), jeu.lire(at["WEIGHTS_0"]).astype(float)
    plein = np.zeros((len(q), os4.max() + 1))
    np.add.at(plein, (np.arange(len(q))[:, None], os4), w)
    _, un = np.unique(ou, return_index=True)
    nn = np.zeros((len(un), 3))
    np.add.at(nn, ou, n)
    nn /= np.maximum(np.linalg.norm(nn, axis=1, keepdims=True), 1e-9)
    loin, i = cKDTree(q).query(p[un], k=12)
    force = np.maximum(np.einsum("ikc,ic->ik", m[i], nn), 0.02) ** 2 / (loin + 1e-4) ** 2
    r = np.einsum("ik,ikb->ib", force / force.sum(1, keepdims=True), plein[i])
    quatre = np.argsort(-r, 1)[:, :4]
    v = np.take_along_axis(r, quatre, 1)
    v /= v.sum(1, keepdims=True)
    return quatre[ou].astype(np.uint8), v[ou].astype(np.float32)


def memes_os_dessus_dessous(p, ou, os4, w, noms):
    """Une aile est une peau fine à deux faces : au même endroit, dessus et dessous suivent les mêmes os. Sans
    cela, l'une passait au travers de l'autre dès qu'elle battait, et l'aile avait l'air trouée."""
    _, un = np.unique(ou, return_index=True)
    plein = np.zeros((len(un), len(noms)))
    np.add.at(plein, (np.arange(len(un))[:, None], os4[un]), w[un])
    part = plein[:, [o.startswith(("Forearm", "Hand", "Finger")) for o in noms]].sum(1)
    aile = np.where(part > 0.35)[0]
    loin, i = cKDTree(p[un][aile]).query(p[un][aile], k=48)
    force = np.exp(-(loin / 0.009) ** 2)
    melange = np.clip((part[aile] - 0.35) / 0.3, 0, 1)[:, None]
    for _ in range(3):
        doux = np.einsum("ik,ikb->ib", force / force.sum(1, keepdims=True), plein[aile[i]])
        plein[aile] += (doux - plein[aile]) * melange
    quatre = np.argsort(-plein, 1)[:, :4]
    v = np.take_along_axis(plein, quatre, 1)
    v /= v.sum(1, keepdims=True)
    return quatre[ou].astype(np.uint8), v[ou].astype(np.float32)


def main(leger, ancien, sortie):
    _, peau = reunir(leger)
    p, tri = peau["POSITION"], peau["tri"]
    n = peau["NORMAL"] / np.maximum(np.linalg.norm(peau["NORMAL"], axis=1, keepdims=True), 1e-9)
    ou = souder(p)
    trous = bords_ouverts(tri, ou)
    print(f"{len(tri)} triangles, {len(p)} points, {trous} bords ouverts")
    if trous:
        sys.exit("Il reste des trous : rien n'est écrit.")
    jeu = Glb(ancien)
    os4, w = poids_repris(p, n, ou, jeu)
    noms = [jeu.j["nodes"][k]["name"] for k in jeu.j["skins"][0]["joints"]]
    os4, w = memes_os_dessus_dessous(p, ou, os4.astype(int), w, noms)
    vieux, neuf = jeu.j, Glb()

    def octets(vue):
        v = vieux["bufferViews"][vue]
        d = v.get("byteOffset", 0)
        return neuf.vue(bytes(jeu.bin[d:d + v["byteLength"]]))

    repris = {}

    def accesseur(i):
        if i not in repris:
            a = vieux["accessors"][i]
            neuf.j["accessors"].append({**a, "bufferView": octets(a["bufferView"])})
            repris[i] = len(neuf.j["accessors"]) - 1
        return repris[i]

    for cle in ("asset", "extensionsUsed", "extensionsRequired", "samplers", "textures", "materials", "nodes", "scenes", "scene"):
        if cle in vieux:
            neuf.j[cle] = vieux[cle]
    neuf.j["images"] = [{**im, "bufferView": octets(im["bufferView"])} for im in vieux["images"]]
    prim = {**vieux["meshes"][0]["primitives"][0],
            "attributes": {"POSITION": neuf.ajouter(p, "VEC3", bornes=True), "NORMAL": neuf.ajouter(n, "VEC3"),
                           "TEXCOORD_0": neuf.ajouter(peau["TEXCOORD_0"], "VEC2"),
                           "JOINTS_0": neuf.ajouter(os4, "VEC4", 5121), "WEIGHTS_0": neuf.ajouter(w, "VEC4")},
            "indices": neuf.ajouter(tri.reshape(-1, 1), "SCALAR", 5125)}
    neuf.j["meshes"] = [{**vieux["meshes"][0], "primitives": [prim]}]
    neuf.j["skins"] = [{**s, "inverseBindMatrices": accesseur(s["inverseBindMatrices"])} for s in vieux["skins"]]
    neuf.j["animations"] = [{**a, "samplers": [{**s, "input": accesseur(s["input"]), "output": accesseur(s["output"])}
                                               for s in a["samplers"]]} for a in vieux["animations"]]
    neuf.ecrire(sortie)
    print(sortie, round(Path(sortie).stat().st_size / 1e6, 2), "Mo")


if __name__ == "__main__":
    main(*sys.argv[1:4])

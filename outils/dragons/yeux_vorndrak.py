"""Fabrique assets/dragons/vorndrak/yeux.glb : les deux yeux de Vorndrak, posés sous ses arcades.

    python3 outils/dragons/yeux_vorndrak.py assets/dragons/vorndrak/yeux.glb

Le modèle d'origine n'a pas d'yeux, seulement deux orbites. Les places sont dans son repère au repos
(X vers sa gauche, Y vers le haut, Z vers l'avant) ; vorndrak.tscn les attache à son crâne. UV : l'œil vu
de face, de coin à coin. Matière : yeux.gdshader ; réglages (« force ») dans vorndrak.tscn.
"""
import sys
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).parent))
from gltf_outils import Glb  # noqa: E402

CENTRE = np.array([.0346, .3428, .3532])
REGARD = np.array([.80, -.22, .56])      # un peu plus en avant et plus haut que l'orbite : il voit sa proie
LONG = np.array([-.020, -.019, .021])    # le long de l'arcade, vers le museau
TAILLE = np.array([.0098, .0049, .0036])  # demi-longueur, demi-hauteur, bombé
TOURS, RANGS = 28, 8


def oeil(cote):
    n = REGARD / np.linalg.norm(REGARD)
    l = LONG - n * (LONG @ n)
    l /= np.linalg.norm(l)
    h = np.cross(n, l)
    h *= np.sign(h[1])
    p, nn, uv = [], [], []
    for r in range(RANGS + 1):
        a = r / RANGS * np.pi / 2
        for t in range(TOURS + 1):
            b = t / TOURS * 2 * np.pi
            # Les deux coins pointus : une amande, pas une bille.
            x, y, z = np.sin(a) * np.cos(b), np.sin(a) * np.sin(b) * (1 - .35 * np.cos(b) ** 2 * np.sin(a)), np.cos(a)
            p.append(CENTRE + l * x * TAILLE[0] + h * y * TAILLE[1] + n * z * TAILLE[2])
            m = l * x / TAILLE[0] + h * y / TAILLE[1] + n * z / TAILLE[2]
            nn.append(m / np.linalg.norm(m))
            uv.append((.5 + x / 2, .5 - y / 2))
    tri = []
    for r in range(RANGS):
        for t in range(TOURS):
            a, b = r * (TOURS + 1) + t, (r + 1) * (TOURS + 1) + t
            tri += [(a, b, b + 1), (a, b + 1, a + 1)]
    p, nn, uv, tri = np.array(p), np.array(nn), np.array(uv), np.array(tri)
    if cote < 0:
        p, nn = p * (-1, 1, 1), nn * (-1, 1, 1)
    sens = np.cross(p[tri[:, 1]] - p[tri[:, 0]], p[tri[:, 2]] - p[tri[:, 0]])
    envers = np.einsum("ij,ij->i", sens, nn[tri[:, 1]]) < 0
    tri[envers] = tri[envers][:, ::-1]
    return p, nn, uv, tri


def main(sortie):
    g = Glb()
    morceaux = [oeil(1), oeil(-1)]
    p, n, uv = (np.concatenate([m[k] for m in morceaux]) for k in range(3))
    tri = np.concatenate([morceaux[0][3], morceaux[1][3] + len(morceaux[0][0])])
    g.j["materials"] = [{"name": "yeux", "emissiveFactor": [.6, .01, 0]}]
    prim = {"attributes": {"POSITION": g.ajouter(p, "VEC3", bornes=True), "NORMAL": g.ajouter(n, "VEC3"), "TEXCOORD_0": g.ajouter(uv, "VEC2")},
            "indices": g.ajouter(tri.reshape(-1, 1), "SCALAR", 5125), "material": 0}
    g.j["meshes"], g.j["nodes"] = [{"name": "Yeux", "primitives": [prim]}], [{"name": "Yeux", "mesh": 0}]
    g.j["scenes"], g.j["scene"] = [{"nodes": [0]}], 0
    g.ecrire(sortie)
    print(sortie, len(tri), "triangles")


if __name__ == "__main__":
    main(sys.argv[1])

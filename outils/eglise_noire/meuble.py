#!/usr/bin/env python3
"""meuble.py — Un meuble de l'église noire, allégé pour le jeu (licences : assets/lieux/eglise_noire/License.txt).

    python3 outils/eglise_noire/meuble.py <scene.gltf|.glb> <sortie.glb> <triangles_au_plus> [image_au_plus_px]

Garde les matières et leurs images (réduites à image_au_plus_px, 1024 par défaut) ; chaque maillage perd
des triangles à proportion de ce qu'il a (fast_simplification), ses coordonnées d'image suivent les
sommets gardés. Ne tourne ni ne met à l'échelle : la salle s'en charge (eglise.gd, « interieur »).
"""
import sys

import fast_simplification
import numpy as np
import trimesh
from PIL import Image


def reduire_image(image, cote):
    if image is None or max(image.size) <= cote:
        return image
    k = cote / max(image.size)
    return image.resize((max(1, round(image.size[0] * k)), max(1, round(image.size[1] * k))), Image.LANCZOS)


def alleger(maille, garder):
    if len(maille.faces) <= garder:
        return maille
    points = np.asarray(maille.vertices, dtype=np.float64)
    faces = np.asarray(maille.faces, dtype=np.int64)
    _, _, effondres = fast_simplification.simplify(points, faces, target_count=int(garder), return_collapses=True)
    nouveaux_points, nouvelles_faces, vers = fast_simplification.replay_simplification(points, faces, effondres)
    visuel = maille.visual
    if isinstance(visuel, trimesh.visual.TextureVisuals) and visuel.uv is not None:
        uv = np.zeros((len(nouveaux_points), 2))
        garde = vers >= 0
        uv[vers[garde]] = np.asarray(visuel.uv)[garde]  # le dernier sommet arrivé donne sa place d'image
        visuel = trimesh.visual.TextureVisuals(uv=uv, material=visuel.material)
    else:
        visuel = None
    return trimesh.Trimesh(nouveaux_points, nouvelles_faces, visual=visuel, process=False)


def main(source, sortie, plafond, cote=1024):
    scene = trimesh.load(source, force="scene")
    total = sum(len(g.faces) for g in scene.geometry.values() if hasattr(g, "faces"))
    part = min(1.0, plafond / max(total, 1))
    for nom, maille in list(scene.geometry.items()):
        if not hasattr(maille, "faces"):
            continue
        maille = alleger(maille, max(12, len(maille.faces) * part))
        matiere = getattr(maille.visual, "material", None)
        for cle in ("baseColorTexture", "normalTexture", "metallicRoughnessTexture", "emissiveTexture", "occlusionTexture", "image"):
            if matiere is not None and getattr(matiere, cle, None) is not None:
                setattr(matiere, cle, reduire_image(getattr(matiere, cle), cote))
        scene.geometry[nom] = maille
    apres = sum(len(g.faces) for g in scene.geometry.values() if hasattr(g, "faces"))
    scene.export(sortie, file_type="glb")
    bornes = scene.bounds
    print("meuble : %d triangles sur %d ; taille %s m" % (apres, total, np.round(bornes[1] - bornes[0], 2).tolist()))


if __name__ == "__main__":
    if len(sys.argv) not in (4, 5):
        sys.exit(__doc__)
    main(sys.argv[1], sys.argv[2], int(sys.argv[3]), int(sys.argv[4]) if len(sys.argv) == 5 else 1024)

"""tremplins_trouves.py <dossier des sources> [sortie] — Un tremplin monté avec des rochers déjà faits :
  f : le geyser, des rochers numérisés dressés autour d'une bouche de roche d'où sort la vapeur.
Rochers : rock_moss_set_01 et rock_moss_set_02 (Poly Haven, CC0), allégés, jamais redessinés.
Origine au sol, là où le héros est lancé ; il arrive de +Z."""
import glob
import os
import subprocess
import sys
import tempfile
import numpy as np
import trimesh
from PIL import Image
import maillage as M

HAUT = np.array([0, 1.0, 0])


def rochers(gltf, triangles):
    """Chaque rocher du lot, posé à l'origine, léger."""
    scene = trimesh.load(gltf, process=False)
    tous = []
    for noeud in scene.graph.nodes_geometry:
        place, nom = scene.graph[noeud]
        g = scene.geometry[nom]
        P = trimesh.transform_points(g.vertices, place)
        N = np.asarray(g.vertex_normals) @ np.linalg.inv(place[:3, :3])
        uv = np.asarray(g.visual.uv).copy()
        uv[:, 1] = 1 - uv[:, 1]  # trimesh retourne l'image
        m = dict(P=P, F=np.asarray(g.faces), N=N / np.linalg.norm(N, axis=1, keepdims=True), UV=uv)
        with tempfile.TemporaryDirectory() as d:
            M.ecrire(d + '/a.glb', [('r', m)])
            # -kv : sans lui, gltfpack jette les UV d'une matière sans image, et la roche sort unie
            subprocess.run([M.GLTFPACK, '-i', d + '/a.glb', '-o', d + '/b.glb', '-noq', '-kv', '-kn', '-km', '-si',
                            '%.5f' % min(1, triangles / len(m['F'])), '-se', '0.05'], check=True, stdout=subprocess.DEVNULL)
            m = M.lire(d + '/b.glb')[0][1]
        assert 'UV' in m and np.ptp(m['UV'], axis=0).min() > 0.02, nom + ' : la place dans l\'image est perdue'
        milieu = (m['P'].min(0) + m['P'].max(0)) / 2
        milieu[1] = m['P'][:, 1].min()
        m['P'] = m['P'] - milieu
        taille = np.ptp(m['P'], axis=0)
        print('  %s : %d triangles, %s m' % (nom, len(m['F']), taille.round(2)))
        tous.append((m, taille))
    return sorted(tous, key=lambda t: -t[1][1])


def poser(m, ou, echelle, tour, penche, dehors):
    base = M.tourner(np.cross(HAUT, dehors), penche) @ M.tourner(HAUT, tour)
    r = M.placer(m, base * echelle, ou)
    M.habiller(r, 0.35 + 0.65 * np.clip((r['P'][:, 1] + 0.05) / 0.45, 0, 1))
    r['C'][:, 1:3] = r['C'][:, :1]  # l'ombre du pied, en gris
    return r


def geyser(sources):
    hasard = np.random.default_rng(51)
    lots = [rochers(glob.glob(sources + '/rock_moss_set_0%d*.gltf' % k)[0], 1500) for k in (1, 2)]
    sortie = [[], []]
    # La couronne : les plus hauts au fond et sur les côtés, une entrée large du côté où l'on arrive.
    for k, angle in enumerate(np.radians([128, 158, 186, 214, 240, 268, 296, 322, 350, 18, 46])):
        lot = k % 2
        m, t = lots[lot][k // 2 % min(4, len(lots[lot]))]
        d = np.array([np.cos(angle), 0, np.sin(angle)])
        fond = 0.5 - 0.5 * np.sin(angle)  # 1 au fond (-Z), 0 à l'entrée
        haut = (1.1 + 1.5 * fond) * hasard.uniform(0.85, 1.15)
        e = np.clip(haut / t[1], 0.6, 2.2)
        r = 1.75 + 0.25 * e + hasard.uniform(-0.1, 0.25)
        sortie[lot].append(poser(m, d * r - HAUT * 0.16 * haut, e, hasard.random() * 6.28, hasard.uniform(0.20, 0.42), d))
    # Des plus petits, au ras de la bouche puis dehors.
    for k in range(20):
        lot, dedans = k % 2, k < 9
        angle = k * 2 * np.pi / 9 + hasard.uniform(-0.2, 0.2) if dedans else hasard.random() * 2 * np.pi
        m, t = lots[lot][int(hasard.integers(len(lots[lot])))]
        d = np.array([np.cos(angle), 0, np.sin(angle)])
        haut = hasard.uniform(0.28, 0.42) if dedans else hasard.uniform(0.3, 0.75)
        r = hasard.uniform(0.98, 1.15) if dedans else hasard.uniform(2.7, 4.0)
        if dedans or np.sin(angle) < 0.72:
            sortie[lot].append(poser(m, d * r - HAUT * haut * (0.5 if dedans else 0.3), haut / t[1], hasard.random() * 6.28,
                                     hasard.uniform(0.5, 1.0) if dedans else hasard.uniform(0, 0.4), d))
    a = np.linspace(0, 2 * np.pi, 41)[:-1]
    r = 0.98 + 0.10 * np.sin(a * 3 + 1) + 0.06 * np.sin(a * 7)
    k = np.arange(40)
    noir = M.normales(dict(P=np.concatenate([[[0, 0.03, 0]], np.stack([np.cos(a) * r, np.full(40, 0.03), np.sin(a) * r], 1)]),
                           F=np.stack([np.zeros(40, int), 1 + (k + 1) % 40, 1 + k], 1)))
    M.habiller(noir, 0.0)
    surfaces = [('rocher_1', M.reunir(sortie[0])), ('rocher_2', M.reunir(sortie[1])), ('gouffre', noir)]
    for nom, m in surfaces:
        m.pop('UV2')
    noir.pop('UV')
    return surfaces


if __name__ == '__main__':
    sources = sys.argv[1]
    dossier = sys.argv[2] if len(sys.argv) > 2 else os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..', 'assets', 'iles')
    s = geyser(sources)
    M.ecrire(dossier + '/tremplin_f.glb', s)
    print('tremplin_f : ' + ', '.join('%s %d' % (g, len(m['F'])) for g, m in s))
    for k in (1, 2):
        for genre, nom in (('diff', ''), ('nor_gl', '_relief')):
            Image.open('%s/textures/rock_moss_set_0%d_%s_1k.jpg' % (sources, k, genre)).convert('RGB').save(
                '%s/rocher_mousse_%d%s.webp' % (dossier, k, nom), quality=88, method=6)

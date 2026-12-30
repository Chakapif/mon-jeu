"""Donne à la bête posée la silhouette de la Cethiel du jeu, en gardant son relief.

    python3 silhouette.py <pose.npz> <cethiel_repos.npz> <os_cethiel.json> <sortie.npz>

Pour chaque sommet : l'os qui le porte, la direction depuis l'axe de cet os ; on mesure dans cette direction le rayon
de la peau de Cethiel (même os) et celui de la bête lissée ; le sommet est poussé du rapport des deux, lissé le long de
la peau. Les épines et les écailles gardent leur hauteur relative.
"""
import sys, json, numpy as np, scipy.sparse as sp
import bpy  # pour mathutils
from mathutils import Vector
from mathutils.bvhtree import BVHTree
d = dict(np.load(sys.argv[1])); c = np.load(sys.argv[2]); OS = json.load(open(sys.argv[3]))
V, F = d["V"].astype('f8'), d["F"]; noms = list(d["noms"]); J, Wt = d["joints"], d["wts"]
dom = np.array(noms)[J[:, 0]]
e = np.r_[F[:, [0, 1]], F[:, [1, 2]], F[:, [2, 0]]]
A = sp.coo_matrix((np.ones(len(e), 'f4'), (e[:, 0], e[:, 1])), shape=(len(V),) * 2).tocsr(); A = ((A + A.T) > 0).astype('f4')
Mx = sp.diags(1 / np.maximum(np.asarray(A.sum(1)).ravel(), 1)) @ A
Vs = V.copy()
for _ in range(int(sys.argv[5]) if len(sys.argv) > 5 else 60): Vs = 0.5 * Vs + 0.5 * (Mx @ Vs)
cV, cF, cW, cn = c["V"].astype('f8'), c["F"], c["W"], list(c["noms"])
peau = c["M"] == list(c["mats"]).index("corps")
s = np.ones(len(V)); ok = np.zeros(len(V), bool)
for b in sorted(set(dom)):
    if b not in OS or b not in cn: continue
    a, bb = np.array(OS[b][0]), np.array(OS[b][1]); ax = bb - a
    fb = peau & (cW[cF, cn.index(b)].max(1) > 0.05)
    if fb.sum() < 10: continue
    arbre = BVHTree.FromPolygons([Vector(x) for x in cV], cF[fb].tolist())
    idx = np.flatnonzero(dom == b)
    t = np.clip(((V[idx] - a) @ ax) / (ax @ ax), 0, 1); p = a + t[:, None] * ax
    r = Vs[idx] - p; rs = np.linalg.norm(r, axis=1); dirs = r / np.maximum(rs[:, None], 1e-9)
    for k, i in enumerate(idx):
        h = arbre.ray_cast(Vector(p[k]), Vector(dirs[k]), 6.0)
        if h[0] is not None and rs[k] > 1e-3:
            s[i] = h[3] / rs[k]; ok[i] = True
    print(b, len(idx), "touchés %.0f%%" % (100 * ok[idx].mean()), "rapport médian %.2f" % np.median(s[idx][ok[idx]]) if ok[idx].any() else "")
s = np.clip(s, 0.6, 2.6)
# là où rien n'est touché : le rapport médian de l'os ; puis lissage
for b in set(dom):
    i = dom == b
    if (i & ok).any(): s[i & ~ok] = np.median(s[i & ok])
for _ in range(int(sys.argv[6]) if len(sys.argv) > 6 else 80): s = 0.5 * s + 0.5 * (Mx @ s)
# la peau lissée de la bête est posée sur celle de Cethiel ; le relief (bête - bête lissée) est rajouté tel quel
Vn = V.copy()
for b in set(dom):
    if b not in OS: continue
    a, bb = np.array(OS[b][0]), np.array(OS[b][1]); ax = bb - a
    i = np.flatnonzero(dom == b)
    t = np.clip(((Vs[i] - a) @ ax) / (ax @ ax), 0, 1); p = a + t[:, None] * ax
    Vn[i] = p + (Vs[i] - p) * s[i, None] + (V[i] - Vs[i])
d["V"] = Vn.astype('f4'); d["echelle"] = s.astype('f4')
np.savez_compressed(sys.argv[4], **d)
print("silhouette faite", Vn.min(0).round(2), Vn.max(0).round(2))

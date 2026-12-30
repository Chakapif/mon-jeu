"""Recale la bête posée sur la peau de la Cethiel du jeu : sa forme lisse vient se poser sur la peau de Cethiel (os par
os, champ de déplacement lissé), puis son relief (écailles, épines) est rajouté par-dessus. Les petites pièces à part
(griffes, épines détachées) suivent le corps sans être écrasées sur la peau ; les pièces moyennes à part
(restes d'attache des ailes) sont jetées.

    [LISSE=40] [TOURS=8] [ESPACE=1 SIGMA=0.8 CELLULE=0.1] python3 recaler.py <pose.npz> <cethiel_repos.npz> <os_cethiel.json> <sortie.npz>
"""
import sys, os, json, numpy as np, scipy.sparse as sp
from scipy.sparse.csgraph import connected_components
from scipy.spatial import cKDTree
import bpy  # pour mathutils
from mathutils.bvhtree import BVHTree
d = dict(np.load(sys.argv[1])); c = np.load(sys.argv[2]); OS = json.load(open(sys.argv[3]))
V, F = d["V"].astype('f8'), d["F"]; noms = [str(x) for x in d["noms"]]
dom = np.array(noms)[d["joints"][:, 0]]
n = len(V)
I = np.concatenate([F[:, 0], F[:, 1], F[:, 2], F[:, 1], F[:, 2], F[:, 0]]); J = np.concatenate([F[:, 1], F[:, 2], F[:, 0], F[:, 0], F[:, 1], F[:, 2]])
A = sp.csr_matrix((np.ones(len(I)), (I, J)), (n, n)); A.data[:] = 1
deg = np.asarray(A.sum(1)).ravel(); Mlap = sp.diags(1 / np.maximum(deg, 1)) @ A
ncomp, lab = connected_components(A, directed=False)
taille = np.bincount(lab)[lab]
corps = taille >= int(os.environ.get("MIN_CORPS", "2000"))
jeter = (taille >= int(os.environ.get("MIN_JETER", "500"))) & ~corps
print("composantes", ncomp, "recalés", corps.sum(), "jetés", jeter.sum(), "/", n)
def lisser(X, k, lam=0.5):
    for _ in range(k): X = X + lam * (Mlap @ X - X)
    return X
# peau de Cethiel par os (corps seulement, sans les pièces de la matière « tete »)
CV, CF, CM, CW, cn = c["V"].astype('f8'), c["F"], c["M"], c["W"], [str(x) for x in c["noms"]]
cdom = np.array(cn)[CW.argmax(1)]; fdom = cdom[CF[:, 0]]
parent = {k: v[2] for k, v in OS.items()}
enfants = {}
for k, p in parent.items(): enfants.setdefault(p, []).append(k)
def voisins(b):
    s = {b}
    if parent.get(b): s.add(parent[b])
    s |= set(enfants.get(b, []))
    if b == "back1": s |= {"base"}
    if b.startswith("leg_front_upper"): s |= {"leg_front_shoulder" + b[-2:]}
    if b.startswith("leg_back_upper"): s |= {"leg_back_hip" + b[-2:]}
    return s
arbres = {}
def arbre(b):
    if b not in arbres:
        m = (CM == 0) & np.isin(fdom, list(voisins(b)))
        arbres[b] = BVHTree.FromPolygons([tuple(p) for p in CV], [tuple(f) for f in CF[m]]) if m.any() else None
    return arbres[b]
S = lisser(V.copy(), int(os.environ.get("LISSE", "40")))
D = V - S
def normales(X):
    fn = np.cross(X[F[:, 1]] - X[F[:, 0]], X[F[:, 2]] - X[F[:, 0]])
    vn = np.zeros_like(X)
    for k in range(3): np.add.at(vn, F[:, k], fn)
    return vn / np.maximum(np.linalg.norm(vn, axis=1, keepdims=True), 1e-9)
tours = int(os.environ.get("TOURS", "8"))
ESPACE = os.environ.get("ESPACE", "0") == "1"   # lissage du déplacement dans l'espace (pièces qui se touchent sans être soudées)
if ESPACE:
    from scipy import ndimage
    cel = float(os.environ.get("CELLULE", "0.1"))
    o0 = V.min(0) - 2.0; dims = np.ceil((V.max(0) + 2.0 - o0) / cel).astype(int) + 1
    def champ(P, dep, w, sigma):
        g = np.zeros((4,) + tuple(dims)); ij = np.clip(np.rint((P - o0) / cel).astype(int), 0, dims - 1)
        for c in range(3): np.add.at(g[c], tuple(ij.T), dep[:, c] * w)
        np.add.at(g[3], tuple(ij.T), w)
        for c in range(4): g[c] = ndimage.gaussian_filter(g[c], sigma / cel, mode="constant")
        q = ((P - o0) / cel).T
        num = np.stack([ndimage.map_coordinates(g[c], q, order=1) for c in range(3)], 1)
        den = ndimage.map_coordinates(g[3], q, order=1)[:, None]
        return num / np.maximum(den, 1e-6)
P = V.copy()   # place vraie des sommets : le champ y est posé et lu, pour que les pièces qui se touchent bougent ensemble
for t in range(tours):
    N = normales(S); dep = np.zeros_like(S); ok = np.zeros(n, bool)
    for b in np.unique(dom[corps]):
        T = arbre(b)
        if T is None: continue
        for i in np.flatnonzero(corps & (dom == b)):
            r = T.find_nearest(S[i], 3.0)
            if r[0] is None: continue
            p, nn = np.array(r[0]), np.array(r[1])
            if nn @ N[i] < 0.2: continue
            dep[i] = p - S[i]; ok[i] = True
    w = ok.astype('f8')
    if ESPACE:
        sig = max(float(os.environ.get("SIGMA", "0.8")) * (1 - t / tours), 2 * cel)
        dep = champ(P, dep, w, sig); S += dep * 0.8; P += dep * 0.8; k = sig
    else:
        k = max(int(200 * (1 - t / tours)), 10)
        num = lisser(dep * w[:, None], k, 0.8); den = lisser(w[:, None], k, 0.8)
        dep = num / np.maximum(den, 1e-6)
        S[corps] += dep[corps] * 0.8
    print("tour", t, "touchés %.0f%%" % (100 * ok[corps].mean()), "écart médian %.3f" % np.median(np.linalg.norm(dep[corps], axis=1)), "lissage", k)
Vn = V.copy()
if ESPACE:
    Vn = P   # toutes les pièces ont suivi le même champ
else:
    Vn[corps] = S[corps] + D[corps]
    # pièces à part : suivent le déplacement du sommet de corps le plus proche
    autres = ~corps & ~jeter
    if autres.any():
        _, k = cKDTree(V[corps]).query(V[autres]); dv = (Vn[corps] - V[corps])[k]; Vn[autres] = V[autres] + dv
gf = ~jeter[F].any(1)
for k in ("F", "COL", "MAT", "UV"):
    if k in d: d[k] = d[k][gf]
d["V"] = Vn.astype('f4'); np.savez_compressed(sys.argv[4], **d)
print("recalé", Vn.min(0).round(2), Vn.max(0).round(2))

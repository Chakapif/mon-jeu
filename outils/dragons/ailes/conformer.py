"""Pose une bête sur le squelette de Cethiel : chaque os de la base est mené sur l'os de même nom (direction, longueur, épaisseur).

    python3 conformer.py <lisse.npz> <os_cethiel.json> <sortie.npz>

Les repères de la base (épaule, coude, hanche, nuque...) sont relevés à la main sur ses vues ; les sommets suivent par
poids lissés le long de la peau. Les mêmes poids servent ensuite à la peau du jeu.
Les repères écrits ici sont ceux de la base B ; ceux de la base C restent à relever.
"""
import sys, json, numpy as np, scipy.sparse as sp
d = dict(np.load(sys.argv[1])); C = json.load(open(sys.argv[2]))
# repères de la base, dans son repère (x avant, y gauche, z haut), côté gauche ; le droit en miroir
P = {
    "epaule": (0.31, 0.0, -0.07), "garrot_g": (0.32, 0.085, -0.06), "coude": (0.32, 0.08, -0.165), "poignet": (0.352, 0.075, -0.275), "doigts": (0.43, 0.08, -0.30),
    "reins": (0.13, 0.0, -0.11), "hanche": (0.132, 0.07, -0.132), "genou": (0.154, 0.075, -0.21), "jarret": (0.10, 0.075, -0.275), "orteils": (0.18, 0.08, -0.30),
    "queue0": (0.03, 0.0, -0.15), "queue1": (-0.15, 0.0, -0.22), "queue2": (-0.33, 0.0, -0.24), "queue3": (-0.50, 0.0, -0.09),
    "cou1": (0.33, 0.0, -0.02), "cou2": (0.355, 0.0, 0.03), "nuque": (0.385, 0.0, 0.06), "museau": (0.50, 0.0, 0.072),
    "machoire0": (0.39, 0.0, 0.03), "menton": (0.462, 0.0, -0.011),
}
ROT = np.array([[0, 1, 0], [-1, 0, 0], [0, 0, 1.0]])   # (x avant, y gauche, z) -> (x gauche, y arrière, z), repère de Cethiel
bc = lambda p: ROT @ np.asarray(p, float)
OS = {  # nom chez Cethiel : (début, fin) dans la base, épaisseur relative
    "back1": ("epaule", "reins", 1.0), "back2": ("reins", "queue0", 1.0),
    "tail1": ("queue0", "queue1", 1.0), "tail2": ("queue1", "queue2", 1.0), "tail3": ("queue2", "queue3", 1.0),
    "neck1": ("epaule", "cou1", 1.3), "neck2": ("cou1", "cou2", 1.3), "neck3": ("cou2", "nuque", 1.2),
    "jaw_upper": ("nuque", "museau", 1.0), "jaw_lower": ("machoire0", "menton", 1.0),
    "leg_front_shoulder": ("epaule", "garrot_g", 1.1), "leg_front_upper": ("garrot_g", "coude", 1.3), "leg_front_lower": ("coude", "poignet", 1.3), "leg_front_foot": ("poignet", "doigts", 1.2),
    "leg_back_hip": ("reins", "hanche", 1.1), "leg_back_upper": ("hanche", "genou", 1.3), "leg_back_lower": ("genou", "jarret", 1.3), "leg_back_foot": ("jarret", "orteils", 1.2),
}
RAYON = {"back1": 0.09, "back2": 0.07, "base": 0.08, "neck1": 0.03, "neck2": 0.03, "neck3": 0.035, "jaw_upper": 0.04, "jaw_lower": 0.03,
         "tail1": 0.05, "tail2": 0.04, "tail3": 0.03, "leg_front_shoulder": 0.06, "leg_front_upper": 0.04, "leg_front_lower": 0.035, "leg_front_foot": 0.035,
         "leg_back_hip": 0.06, "leg_back_upper": 0.045, "leg_back_lower": 0.035, "leg_back_foot": 0.035}
LISTE = []
for n, (a, b, e) in OS.items():
    if n.startswith("leg_"):
        for cote, s in (("_L", 1), ("_R", -1)):
            m = lambda p: (p[0], p[1] * s, p[2])
            LISTE.append((n + cote, bc(m(P[a])), bc(m(P[b])), e, s))
    else:
        LISTE.append((n, bc(P[a]), bc(P[b]), e, 0))
EPAIS = float(np.linalg.norm(np.subtract(C["back1"][1], C["back1"][0])) / np.linalg.norm(bc(P["epaule"]) - bc(P["reins"])))

def repere(a, b):
    e1 = (b - a) / np.linalg.norm(b - a)
    lat = np.array([1.0, 0, 0]) if abs(e1[0]) < 0.8 else np.array([0, 0, 1.0])
    e2 = lat - (lat @ e1) * e1; e2 /= np.linalg.norm(e2)
    return np.stack([e1, e2, np.cross(e1, e2)])

T = []
for n, a, b, e, s in LISTE:
    ca, cb = np.array(C[n][0]), np.array(C[n][1])
    L = np.linalg.norm(cb - ca) / np.linalg.norm(b - a)
    M = repere(ca, cb).T @ np.diag([L, EPAIS * e, EPAIS * e]) @ repere(a, b)
    T.append((M, a, ca))
print("épaisseur x%.1f ; longueurs" % EPAIS, {n: round(float(np.linalg.norm(np.subtract(C[n][1], C[n][0])) / np.linalg.norm(b - a)), 1) for n, a, b, e, s in LISTE if not n.endswith("_R")})

def poids(Vc, F, iters):
    D = np.full((len(Vc), len(LISTE)), 1e9, 'f4')
    for j, (n, a, b, e, s) in enumerate(LISTE):
        v = b - a; t = np.clip(((Vc - a) @ v) / (v @ v), 0, 1)
        dist = np.linalg.norm(Vc - a - t[:, None] * v, axis=1) / RAYON.get(n.rstrip("_LR") if n.startswith("leg_") else n, 0.05)
        if s: dist = np.where(Vc[:, 0] * s > -0.005, dist, 1e9)
        D[:, j] = dist
    W = np.zeros_like(D); W[np.arange(len(Vc)), D.argmin(1)] = 1
    e = np.r_[F[:, [0, 1]], F[:, [1, 2]], F[:, [2, 0]]]
    A = sp.coo_matrix((np.ones(len(e), 'f4'), (e[:, 0], e[:, 1])), shape=(len(Vc),) * 2).tocsr(); A = ((A + A.T) > 0).astype('f4')
    M = sp.diags(1 / np.maximum(np.asarray(A.sum(1)).ravel(), 1)) @ A
    for _ in range(iters): W = 0.5 * W + 0.5 * (M @ W)
    return W

def deformer(Vc, W):
    out = np.zeros_like(Vc)
    for j, (M, a, ca) in enumerate(T):
        m = W[:, j] > 1e-5
        out[m] += W[m, j:j + 1] * (ca + (Vc[m] - a) @ M.T)
    return out / W.sum(1, keepdims=True)

Vs = d["Vs"].astype('f8') @ ROT.T
Ws = poids(Vs, d["Fs"], int(d.get("iters", 40)) if "iters" in d else 40)
Vn = deformer(Vs, Ws)
# la surface d'origine (pour cuire le relief et la couleur) suit avec les poids du plus proche sommet du solide
from scipy.spatial import cKDTree
V0 = d["V"].astype('f8') @ ROT.T
_, i = cKDTree(Vs).query(V0, k=3)
W0 = Ws[i].mean(1)
V0n = deformer(V0, W0)
k = np.argsort(-Ws, 1)[:, :4]; w = np.take_along_axis(Ws, k, 1); w /= w.sum(1, keepdims=True)
d.update(Vc=Vn.astype('f4'), Fc=d["Fs"], V0c=V0n.astype('f4'), joints=k.astype('u1'), wts=w.astype('f4'), noms=np.array([x[0] for x in LISTE]))
np.savez_compressed(sys.argv[3], **d)
print("posé : solide", Vn.min(0).round(2), Vn.max(0).round(2))

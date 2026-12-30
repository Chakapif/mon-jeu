"""Pose une bête sur les os de Cethiel d'après un fichier de repères ; peut copier des pattes sur d'autres os, et retirer une partie (la tête).

    python3 conformer2.py <base.npz> <reperes.json> <os_cethiel.json> <sortie.npz>
"""
import sys, json, numpy as np, scipy.sparse as sp
d = dict(np.load(sys.argv[1])); R = json.load(open(sys.argv[2])); C = json.load(open(sys.argv[3]))
P = R["points"]
ROT = np.array([[0, 1, 0], [-1, 0, 0], [0, 0, 1.0]])   # (x avant, y gauche, z) -> repère de Cethiel (x gauche, -y avant, z)
bc = lambda p: ROT @ np.asarray(p, float)
LISTE = []
for n, (a, b, e, r) in R["os"].items():
    if n.startswith("leg_"):
        for cote, s in (("_L", 1), ("_R", -1)):
            m = lambda p: (p[0], p[1] * s, p[2])
            LISTE.append((n + cote, bc(m(P[a])), bc(m(P[b])), e, r, s))
    else:
        LISTE.append((n, bc(P[a]), bc(P[b]), e, r, 0))
EPAIS = float(np.linalg.norm(np.subtract(C["back1"][1], C["back1"][0])) / np.linalg.norm(bc(P["epaule"]) - bc(P["reins"])))
def repere(a, b):
    e1 = (b - a) / np.linalg.norm(b - a)
    lat = np.array([1.0, 0, 0]) if abs(e1[0]) < 0.8 else np.array([0, 0, 1.0])
    e2 = lat - (lat @ e1) * e1; e2 /= np.linalg.norm(e2)
    return np.stack([e1, e2, np.cross(e1, e2)])
def transfo(n_cible, a, b, e):
    ca, cb = np.array(C[n_cible][0]), np.array(C[n_cible][1])
    L = np.linalg.norm(cb - ca) / np.linalg.norm(b - a)
    return repere(ca, cb).T @ np.diag([L, EPAIS * e, EPAIS * e]) @ repere(a, b), a, ca
V = d["V"].astype('f8') @ ROT.T; F = d["F"]
D = np.full((len(V), len(LISTE)), 1e9, 'f4')
for j, (n, a, b, e, r, s) in enumerate(LISTE):
    v = b - a; t = np.clip(((V - a) @ v) / (v @ v), 0, 1)
    dist = np.linalg.norm(V - a - t[:, None] * v, axis=1) / r
    if s: dist = np.where(V[:, 0] * s > -0.005, dist, 1e9)
    D[:, j] = dist
W = np.zeros_like(D); W[np.arange(len(V)), D.argmin(1)] = 1
e_ = np.r_[F[:, [0, 1]], F[:, [1, 2]], F[:, [2, 0]]]
A = sp.coo_matrix((np.ones(len(e_), 'f4'), (e_[:, 0], e_[:, 1])), shape=(len(V),) * 2).tocsr(); A = ((A + A.T) > 0).astype('f4')
M = sp.diags(1 / np.maximum(np.asarray(A.sum(1)).ravel(), 1)) @ A
for _ in range(int(R.get("diffusion", 40))): W = 0.5 * W + 0.5 * (M @ W)
noms = [x[0] for x in LISTE]
def poser(Vs, Ws, lst):
    out = np.zeros_like(Vs)
    for j, (n_cible, a, b, e) in enumerate(lst):
        Mx, a0, ca = transfo(n_cible, a, b, e)
        m = Ws[:, j] > 1e-5
        out[m] += Ws[m, j:j + 1] * (ca + (Vs[m] - a0) @ Mx.T)
    return out / Ws.sum(1, keepdims=True)
Vn = poser(V, W, [(n, a, b, e) for n, a, b, e, r, s in LISTE])
dom = np.array(noms)[W.argmax(1)]
# retirer (la tête de la base) : faces dont un sommet y est
ret = np.isin(dom, R.get("retirer", []))
garde = ~ret[F].any(1)
parts_V, parts_F, parts_UV, parts_W, parts_N = [Vn], [F[garde]], [d["UV"][garde]], [W], []
# copies : les sommets de la patte, posés sur d'autres os
copies = R.get("copies", {})
if copies:
    src = [j for j, n in enumerate(noms) if n.rstrip("LR").rstrip("_") in copies]
    sel = W[:, src].sum(1) > 0.5
    fsel = sel[F].all(1)
    idx = np.flatnonzero(sel); ren = -np.ones(len(V), int); ren[idx] = np.arange(len(idx))
    Wc = W[idx][:, src]; Wc /= Wc.sum(1, keepdims=True)
    lst = []
    for j in src:
        n, a, b, e, r, s = LISTE[j]; base = n.rstrip("LR").rstrip("_"); cote = n[len(base):]
        lst.append((copies[base] + cote, a, b, e * R.get("copie_epaisseur", 1.0)))
    Vcop = poser(V[idx], Wc, lst)
    off = sum(len(x) for x in parts_V)
    parts_V.append(Vcop); parts_F.append(ren[F[fsel]] + off); parts_UV.append(d["UV"][fsel])
    Wfull = np.zeros((len(idx), len(noms) + len(lst)), 'f4'); Wfull[:, len(noms):] = Wc
    parts_W[0] = np.c_[W, np.zeros((len(W), len(lst)), 'f4')]; parts_W.append(Wfull)
    noms = noms + [x[0] for x in lst]
    print("copie", len(idx), "sommets,", fsel.sum(), "faces ->", [x[0] for x in lst])
Vt = np.concatenate(parts_V); Ft = np.concatenate(parts_F); UVt = np.concatenate(parts_UV); Wt = np.concatenate(parts_W)
# ne garder que les sommets servis
u, inv = np.unique(Ft, return_inverse=True); Vt, Wt, Ft = Vt[u], Wt[u], inv.reshape(-1, 3)
k = np.argsort(-Wt, 1)[:, :4]; w = np.take_along_axis(Wt, k, 1); w /= w.sum(1, keepdims=True)
np.savez_compressed(sys.argv[4], V=Vt.astype('f4'), F=Ft.astype('i4'), UV=UVt, joints=k.astype('u1'), wts=w.astype('f4'), noms=np.array(noms), images=d["images"])
print("épaisseur x%.1f ; posé" % EPAIS, len(Vt), len(Ft), Vt.min(0).round(2), Vt.max(0).round(2))

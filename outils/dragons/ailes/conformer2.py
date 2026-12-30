"""Pose une bête sur les os de Cethiel d'après un fichier de repères ; peut copier des pattes sur d'autres os, et retirer une partie (la tête).

    python3 conformer2.py <base.npz> <reperes.json> <os_cethiel.json> <sortie.npz>
"""
import sys, json, numpy as np, scipy.sparse as sp
d = dict(np.load(sys.argv[1])); R = json.load(open(sys.argv[2])); C = json.load(open(sys.argv[3]))
P = R["points"]
BLENDER = R.get("repere") == "blender"   # repères déjà dans le repère de Cethiel (x gauche, -y avant, z haut)
ROT = np.eye(3) if BLENDER else np.array([[0, 1, 0], [-1, 0, 0], [0, 0, 1.0]])   # (x avant, y gauche, z) -> repère de Cethiel
bc = lambda p: ROT @ np.asarray(p, float)
LISTE = []
for n, (a, b, e, r) in R["os"].items():
    if n.startswith("leg_"):
        for cote, s in (("_L", 1), ("_R", -1)):
            m = (lambda p: (p[0] * s, p[1], p[2])) if BLENDER else (lambda p: (p[0], p[1] * s, p[2]))
            LISTE.append((n + cote, bc(m(P[a])), bc(m(P[b])), e, r, s))
    else:
        LISTE.append((n, bc(P[a]), bc(P[b]), e, r, 0))
EPAIS = float(np.linalg.norm(np.subtract(C["back1"][1], C["back1"][0])) / np.linalg.norm(bc(P["epaule"]) - bc(P["reins"])))
def repere(a, b):
    e1 = (b - a) / np.linalg.norm(b - a)
    lat = np.array([1.0, 0, 0]) if abs(e1[0]) < 0.8 else np.array([0, 0, 1.0])
    e2 = lat - (lat @ e1) * e1; e2 /= np.linalg.norm(e2)
    return np.stack([e1, e2, np.cross(e1, e2)])
def transfo(n_cible, a, b, e, retourne=False):
    ca, cb = np.array(C[n_cible][0]), np.array(C[n_cible][1])
    cb = ca + (cb - ca) * R.get("portion", {}).get(n_cible.rstrip("LR").rstrip("_"), 1.0)  # os plus long que la chair
    L = np.linalg.norm(cb - ca) / np.linalg.norm(b - a)
    tour = np.diag([1.0, -1, -1]) if retourne else np.eye(3)   # demi-tour autour de l'os : le dessus de la queue devient le dessus du cou
    return repere(ca, cb).T @ np.diag([L, EPAIS * e, EPAIS * e]) @ tour @ repere(a, b), a, ca
V = d["V"].astype('f8') @ ROT.T; F = d["F"]
D = np.full((len(V), len(LISTE)), 1e9, 'f4')
for j, (n, a, b, e, r, s) in enumerate(LISTE):
    v = b - a; t = np.clip(((V - a) @ v) / (v @ v), 0, 1)
    dist = np.linalg.norm(V - a - t[:, None] * v, axis=1) / r
    if s: dist = np.where(V[:, 0] * s > -0.005, dist, 1e9)
    D[:, j] = dist
if "douceur" in R:  # poids tirés de la seule place du sommet : deux pièces qui se chevauchent bougent ensemble
    W = np.exp(-(D - D.min(1, keepdims=True)) * float(R["douceur"])); W[D > 1e8] = 0; W /= W.sum(1, keepdims=True)
else:
    W = np.zeros_like(D); W[np.arange(len(V)), D.argmin(1)] = 1
e_ = np.r_[F[:, [0, 1]], F[:, [1, 2]], F[:, [2, 0]]]
A = sp.coo_matrix((np.ones(len(e_), 'f4'), (e_[:, 0], e_[:, 1])), shape=(len(V),) * 2).tocsr(); A = ((A + A.T) > 0).astype('f4')
M = sp.diags(1 / np.maximum(np.asarray(A.sum(1)).ravel(), 1)) @ A
for _ in range(int(R.get("diffusion", 40))): W = 0.5 * W + 0.5 * (M @ W)
noms = [x[0] for x in LISTE]
def poser(Vs, Ws, lst, retourne=False):
    out = np.zeros_like(Vs)
    for j, (n_cible, a, b, e) in enumerate(lst):
        Mx, a0, ca = transfo(n_cible, a, b, e, retourne)
        m = Ws[:, j] > 1e-5
        out[m] += Ws[m, j:j + 1] * (ca + (Vs[m] - a0) @ Mx.T)
    return out / Ws.sum(1, keepdims=True)
Vn = poser(V, W, [(n, a, b, e) for n, a, b, e, r, s in LISTE])
dom = np.array(noms)[W.argmax(1)]
# retirer (la tête de la base) : faces dont un sommet y est
ret = np.isin(dom, R.get("retirer", []))
garde = ~ret[F].any(1)
parts_V, parts_F, parts_UV, parts_W, parts_N = [Vn], [F[garde]], [d["UV"][garde]], [W], []
parts_M = [d["MAT"][garde]] if "MAT" in d else None
# copies : des parties de la base posées sur d'autres os (une patte sur l'autre paire, la queue pour le cou).
# Ancienne forme : {"source": "cible"} ; forme en groupes : [{"os": {...}, "epaisseur": x ou {cible: x}, "retourne": bool}]
copies = R.get("copies", {})
groupes = copies if isinstance(copies, list) else ([{"os": copies, "epaisseur": R.get("copie_epaisseur", 1.0),
                                                     "retourne": R.get("copie_retourne", False)}] if copies else [])
noms0 = list(noms)
for g in groupes:
    src = [j for j, n in enumerate(noms0) if n.rstrip("LR").rstrip("_") in g["os"]]
    sel = W[:, src].sum(1) > 0.5
    fsel = sel[F].all(1)
    idx = np.flatnonzero(sel); ren = -np.ones(len(V), int); ren[idx] = np.arange(len(idx))
    Wc = W[idx][:, src]; Wc /= Wc.sum(1, keepdims=True)
    lst = []
    for j in src:
        n, a, b, e, r, s = LISTE[j]; base = n.rstrip("LR").rstrip("_"); cote = n[len(base):]
        ep = g.get("epaisseur", 1.0); ep = ep.get(g["os"][base], 1.0) if isinstance(ep, dict) else ep
        lst.append((g["os"][base] + cote, a, b, e * ep))
    Vcop = poser(V[idx], Wc, lst, g.get("retourne", False))
    off = sum(len(x) for x in parts_V)
    parts_V.append(Vcop); parts_F.append(ren[F[fsel]] + off); parts_UV.append(d["UV"][fsel])
    if parts_M is not None: parts_M.append(d["MAT"][fsel])
    nW = parts_W[0].shape[1]
    Wfull = np.zeros((len(idx), nW + len(lst)), 'f4'); Wfull[:, nW:] = Wc
    parts_W = [np.c_[x, np.zeros((len(x), len(lst)), 'f4')] for x in parts_W]; parts_W.append(Wfull)
    noms = noms + [x[0] for x in lst]
    print("copie", len(idx), "sommets,", fsel.sum(), "faces ->", [x[0] for x in lst])
Vt = np.concatenate(parts_V); Ft = np.concatenate(parts_F); UVt = np.concatenate(parts_UV); Wt = np.concatenate(parts_W)
# ne garder que les sommets servis
u, inv = np.unique(Ft, return_inverse=True); Vt, Wt, Ft = Vt[u], Wt[u], inv.reshape(-1, 3)
k = np.argsort(-Wt, 1)[:, :4]; w = np.take_along_axis(Wt, k, 1); w /= w.sum(1, keepdims=True)
plus = {"MAT": np.concatenate(parts_M)} if parts_M is not None else {}
np.savez_compressed(sys.argv[4], V=Vt.astype('f4'), F=Ft.astype('i4'), UV=UVt, joints=k.astype('u1'), wts=w.astype('f4'), noms=np.array(noms), images=d["images"], **plus)
print("épaisseur x%.1f ; posé" % EPAIS, len(Vt), len(Ft), Vt.min(0).round(2), Vt.max(0).round(2))

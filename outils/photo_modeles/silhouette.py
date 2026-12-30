#!/usr/bin/env python3
"""silhouette.py <sortie.glb> : une silhouette humaine de 1,80 m, grise et mate, sans visage.

Faite par nous à partir de formes simples (segments et boules fondus ensemble) : aucun modèle
extérieur, donc aucune licence à vérifier. Sert d'échelle dans photo_modeles.py.
"""
import json, struct, sys
import numpy as np

PAS = 0.01
bas, haut = np.array([-0.40, -0.04, -0.20]), np.array([0.40, 1.86, 0.26])
n = np.ceil((haut - bas) / PAS).astype(int) + 1
P = np.stack(np.meshgrid(*[bas[i] + PAS * np.arange(n[i]) for i in range(3)], indexing="ij"), -1).astype(np.float32)


def os_(a, b, ra, rb):
    a, b = np.array(a), np.array(b)
    t = np.clip(((P - a) @ (b - a)) / ((b - a) @ (b - a)), 0, 1)
    return np.linalg.norm(P - (a + t[..., None] * (b - a)), axis=-1) - (ra + (rb - ra) * t)


def boule(c, r):
    q, r = P - np.array(c), np.array(r)
    k0, k1 = np.linalg.norm(q / r, axis=-1), np.linalg.norm(q / r**2, axis=-1)
    return k0 * (k0 - 1) / np.maximum(k1, 1e-6)


def fondre(a, b, k):
    h = np.clip(0.5 + 0.5 * (b - a) / k, 0, 1)
    return b + (a - b) * h - k * h * (1 - h)


# Le tronc et la tête, puis les membres.
D = boule((0, 1.29, 0.0), (0.165, 0.20, 0.108))
for f, k in ((boule((0, 1.09, 0.005), (0.135, 0.17, 0.095)), 0.05), (boule((0, 0.94, -0.01), (0.165, 0.125, 0.112)), 0.05),
             (os_((-0.145, 1.435, -0.01), (0.145, 1.435, -0.01), 0.052, 0.052), 0.06),
             (os_((0, 1.44, -0.012), (0, 1.60, 0.008), 0.058, 0.052), 0.04),
             (boule((0, 1.688, 0.018), (0.076, 0.112, 0.096)), 0.025)):
    D = fondre(f, D, k)
for s in (-1, 1):
    bras = os_((s * 0.19, 1.435, -0.01), (s * 0.235, 1.14, -0.02), 0.053, 0.040)
    bras = fondre(os_((s * 0.235, 1.14, -0.02), (s * 0.255, 0.89, 0.025), 0.041, 0.027), bras, 0.02)
    bras = fondre(boule((s * 0.258, 0.81, 0.04), (0.024, 0.088, 0.042)), bras, 0.025)
    jambe = os_((s * 0.092, 0.90, -0.005), (s * 0.105, 0.50, 0.005), 0.088, 0.056)
    jambe = fondre(os_((s * 0.105, 0.50, 0.005), (s * 0.112, 0.09, -0.02), 0.055, 0.037), jambe, 0.02)
    jambe = fondre(boule((s * 0.107, 0.34, -0.03), (0.050, 0.13, 0.050)), jambe, 0.04)
    jambe = fondre(os_((s * 0.112, 0.038, -0.045), (s * 0.128, 0.026, 0.135), 0.038, 0.027), jambe, 0.03)
    D = fondre(bras, D, 0.025)
    D = fondre(jambe, D, 0.02)

# La surface : un sommet par case traversée, une face par arête traversée.
dedans = D < 0
coins = [(i, j, k) for i in (0, 1) for j in (0, 1) for k in (0, 1)]
m = n - 1
prends = lambda T, c: T[c[0]:c[0] + m[0], c[1]:c[1] + m[1], c[2]:c[2] + m[2]]
somme, compte = np.zeros((*m, 3)), np.zeros(m)
for a in coins:
    for axe in range(3):
        if a[axe] == 0:
            b = tuple(1 if i == axe else a[i] for i in range(3))
            da, db = prends(D, a), prends(D, b)
            coupe = (da < 0) != (db < 0)
            t = np.where(coupe, da / np.where(coupe, da - db, 1), 0)
            for i in range(3):
                somme[..., i] += np.where(coupe, a[i] + (t if i == axe else 0), 0)
            compte += coupe
cases = np.argwhere(compte > 0)
numero = -np.ones(m, int)
numero[tuple(cases.T)] = np.arange(len(cases))
S = bas + PAS * (cases + somme[tuple(cases.T)] / compte[tuple(cases.T)][:, None])
G = np.stack(np.gradient(D, PAS), -1)
c = np.clip(np.round((S - bas) / PAS).astype(int), 0, n - 1)
N = G[tuple(c.T)]
N /= np.linalg.norm(N, axis=1, keepdims=True)
F = []
for axe in range(3):
    u, v = (axe + 1) % 3, (axe + 2) % 3
    suivant = np.roll(dedans, -1, axe)
    A = np.argwhere(dedans != suivant)
    A = A[(A[:, axe] < m[axe]) & (A[:, u] > 0) & (A[:, v] > 0) & (A[:, u] < m[u]) & (A[:, v] < m[v])]
    U, V = np.eye(3, dtype=int)[u], np.eye(3, dtype=int)[v]
    q = [numero[tuple((A - d).T)] for d in (U + V, V, 0 * U, U)]
    sens = dedans[tuple(A.T)]
    q = np.stack(q, 1)
    q[~sens] = q[~sens][:, ::-1]
    F += [q[:, [0, 1, 2]], q[:, [0, 2, 3]]]
F = np.concatenate(F)
assert (F >= 0).all()
S[:, 1] = (S[:, 1] - S[:, 1].min()) * 1.80 / np.ptp(S[:, 1])
face = np.cross(S[F[:, 1]] - S[F[:, 0]], S[F[:, 2]] - S[F[:, 0]])
assert (np.einsum("ij,ij->i", face, N[F[:, 0]]) > -1e-9).mean() > 0.99, "faces à l'envers"

p, no, f = S.astype("<f4").tobytes(), N.astype("<f4").tobytes(), F.astype("<u4").tobytes()
g = {"asset": {"version": "2.0", "generator": "silhouette.py (mon-jeu)"}, "scene": 0, "scenes": [{"nodes": [0]}],
     "nodes": [{"mesh": 0, "name": "silhouette_180"}],
     "meshes": [{"primitives": [{"attributes": {"POSITION": 0, "NORMAL": 1}, "indices": 2, "material": 0}]}],
     "materials": [{"name": "gris_mat", "pbrMetallicRoughness": {"baseColorFactor": [0.05, 0.05, 0.05, 1], "metallicFactor": 0, "roughnessFactor": 1}}],
     "buffers": [{"byteLength": len(p + no + f)}],
     "bufferViews": [{"buffer": 0, "byteOffset": 0, "byteLength": len(p)}, {"buffer": 0, "byteOffset": len(p), "byteLength": len(no)},
                     {"buffer": 0, "byteOffset": len(p + no), "byteLength": len(f)}],
     "accessors": [{"bufferView": 0, "componentType": 5126, "count": len(S), "type": "VEC3", "min": S.min(0).tolist(), "max": S.max(0).tolist()},
                   {"bufferView": 1, "componentType": 5126, "count": len(N), "type": "VEC3"},
                   {"bufferView": 2, "componentType": 5125, "count": F.size, "type": "SCALAR"}]}
j = json.dumps(g).encode()
j += b" " * (-len(j) % 4)
b = p + no + f
open(sys.argv[1], "wb").write(struct.pack("<4sII", b"glTF", 2, 28 + len(j) + len(b)) + struct.pack("<I4s", len(j), b"JSON") + j + struct.pack("<I4s", len(b), b"BIN\0") + b)
print(f"{len(S)} sommets, {len(F)} triangles, boîte {S.min(0).round(3)} {S.max(0).round(3)}")

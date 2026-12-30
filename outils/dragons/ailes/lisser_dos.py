"""Lisse fortement le solide près des coupes des ailes (dos, épaules), sans toucher aux pattes ni au ventre.

    python3 lisser_dos.py <solide.npz> <sortie.npz> [iterations]
"""
import sys, numpy as np, scipy.sparse as sp
from scipy.spatial import cKDTree
d = dict(np.load(sys.argv[1])); V, F = d["Vs"].astype('f8'), d["Fs"]; coupe = d["coupe"]
N = int(sys.argv[3]) if len(sys.argv) > 3 else 150
dist, _ = cKDTree(coupe).query(V, k=1)
w = np.clip((0.06 - dist) / 0.03, 0, 1)
w *= np.clip((V[:, 2] - (-0.12)) / 0.04, 0, 1)      # pas les pattes ni le ventre
e = np.r_[F[:, [0, 1]], F[:, [1, 2]], F[:, [2, 0]]]
A = sp.coo_matrix((np.ones(len(e)), (e[:, 0], e[:, 1])), shape=(len(V),) * 2).tocsr(); A = ((A + A.T) > 0).astype('f8')
deg = np.asarray(A.sum(1)).ravel(); M = sp.diags(1 / np.maximum(deg, 1)) @ A
for k in range(N):
    lam = 0.6 if k % 2 == 0 else -0.62  # Taubin : lisse sans trop rétrécir...
    if k < N * 0.6: lam = 0.6            # ...mais d'abord rétrécir les bosses
    V += (lam * w)[:, None] * (M @ V - V)
d["Vs"] = V.astype('f4'); d["poids_lisse"] = w.astype('f4')
np.savez_compressed(sys.argv[2], **d); print("lissé", (w > 0).sum(), "sommets")

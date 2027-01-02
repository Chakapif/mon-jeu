"""Surface F = 0 d'un champ en grille, par tétraèdres (six par case). Rend sommets et triangles tournés vers F > 0."""
import numpy as np
def tetra(F, lo, h, ilots=.01):
    dim = np.array(F.shape, "i8"); S = np.array([[0, 0, 0], [1, 0, 0], [1, 1, 0], [0, 1, 0], [0, 0, 1], [1, 0, 1], [1, 1, 1], [0, 1, 1]]); s = F < 0; m = np.zeros(dim - 1, "i1")
    for d in S: m += s[d[0]:dim[0] - 1 + d[0], d[1]:dim[1] - 1 + d[1], d[2]:dim[2] - 1 + d[2]]
    c = np.argwhere((m > 0) & (m < 8)); val = np.stack([F[tuple((c + d).T)] for d in S], 1); dimx = np.array([1, dim[0], dim[0] * dim[1]], "i8"); idc = (c[:, None] + S[None]).astype("i8") @ dimx; tri = []; ref = []
    for t in np.array([[0, 5, 1, 6], [0, 1, 2, 6], [0, 2, 3, 6], [0, 3, 7, 6], [0, 7, 4, 6], [0, 4, 5, 6]]):
        vv, idt = val[:, t], idc[:, t]; code = (vv < 0) @ np.array([1, 2, 4, 8])
        for cas in range(1, 15):
            k = code == cas
            if not k.any(): continue
            neg = [q for q in range(4) if cas >> q & 1]; pos = [q for q in range(4) if q not in neg]
            if len(neg) == 1: E = [[(neg[0], p) for p in pos]]
            elif len(pos) == 1: E = [[(q, pos[0]) for q in neg]]
            else: a, b = neg; p, q = pos; E = [[(a, p), (a, q), (b, q)], [(a, p), (b, q), (b, p)]]
            for e in E: tri.append(np.stack([np.stack([idt[k][:, i], idt[k][:, j]], 1) for i, j in e], 1)); ref.append(idt[k][:, [neg[0], pos[0]]])
    tri, ref = np.concatenate(tri), np.concatenate(ref); ar = np.sort(tri.reshape(-1, 2), 1); cle, inv = np.unique(ar[:, 0] * int(dim.prod() + 1) + ar[:, 1], return_inverse=True); inv = inv.ravel(); pr = np.zeros(len(cle), "i8"); pr[inv] = np.arange(len(ar)); ar = ar[pr]
    def pt(i): return np.stack([i % dim[0], i // dim[0] % dim[1], i // (dim[0] * dim[1])], 1)
    pa, pb = pt(ar[:, 0]), pt(ar[:, 1]); fa, fb = F[tuple(pa.T)], F[tuple(pb.T)]; V = np.asarray(lo) + (pa + (pb - pa) * (fa / (fa - fb))[:, None]) * h; Fa = inv.reshape(-1, 3)
    n = np.cross(V[Fa[:, 1]] - V[Fa[:, 0]], V[Fa[:, 2]] - V[Fa[:, 0]]); m = (n * (pt(ref[:, 1]) - pt(ref[:, 0]))).sum(1) < 0; Fa[m] = Fa[m][:, ::-1]
    Fa = Fa[(Fa[:, 0] != Fa[:, 1]) & (Fa[:, 1] != Fa[:, 2]) & (Fa[:, 0] != Fa[:, 2])]
    from scipy.sparse import coo_matrix; from scipy.sparse.csgraph import connected_components
    _, lab = connected_components(coo_matrix((np.ones(len(Fa) * 2), (np.r_[Fa[:, 0], Fa[:, 1]], np.r_[Fa[:, 1], Fa[:, 2]])), shape=(len(V), len(V))), directed=False); nb = np.bincount(lab[Fa[:, 0]]); Fa = Fa[nb[lab[Fa[:, 0]]] > nb.max() * ilots]
    u, inv = np.unique(Fa, return_inverse=True); return V[u], inv.reshape(-1, 3)
if __name__ == "__main__":  # contrôle : une sphère doit rendre son aire et son volume, tournée vers l'extérieur
    g = np.mgrid[-1:1:61j, -1:1:61j, -1:1:61j]; h = 2 / 60; V, F = tetra(np.sqrt((g ** 2).sum(0)) - .7, [-1, -1, -1], h); a, b, c = V[F[:, 0]], V[F[:, 1]], V[F[:, 2]]
    print("aire %.3f (attendu %.3f), volume %.4f (attendu %.4f)" % (np.linalg.norm(np.cross(b - a, c - a), axis=1).sum() / 2, 4 * np.pi * .49, (a * np.cross(b, c)).sum() / 6, 4 / 3 * np.pi * .343))

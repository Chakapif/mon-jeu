"""Moteur de sculpture : un corps décrit par des volumes, une peau d'écailles, des cornes, un squelette, des textures.
Repère de Blender : l'avant est -Y, le haut +Z, x de côté. Mètres."""
import math, os, sys, time
import numpy as np
from scipy.spatial import cKDTree
from scipy.ndimage import map_coordinates
from scipy.interpolate import PchipInterpolator
from skimage.measure import marching_cubes

T0 = time.time()


def dire(*m):
    print("[%4d s]" % (time.time() - T0), *m, flush=True)


# ---------- bruit ----------
_vol = np.random.default_rng(7).random((64, 64, 64)).astype("f4")


def bruit(P, taille, graine=0, octaves=1):
    P = np.asarray(P, "f4")
    s, a, tot = np.zeros(len(P), "f4"), 1.0, 0.0
    for o in range(octaves):
        q = P * (2 ** o / taille) + (graine * 7.31 + o * 13.7)
        i = np.floor(q)
        f = q - i
        q = (i + f * f * (3 - 2 * f)) % 64
        s += a * map_coordinates(_vol, q.T, order=1, mode="grid-wrap")
        tot += a
        a *= 0.5
    return s / tot * 2 - 1


def pas(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


# ---------- volumes ----------
def smin(a, b, k):
    if k <= 0:
        return np.minimum(a, b)
    h = np.maximum(k - np.abs(a - b), 0) / k
    return np.minimum(a, b) - h * h * k * 0.25


def smax(a, b, k):
    return -smin(-a, -b, k)


class Tube:
    """Tube dans le plan x=0. stations : (y, z, demi-largeur, haut, bas, carrure)."""

    def __init__(s, stations, k=0.3, n=500, x0=0.0):
        A = np.array(stations, float)
        c = np.r_[0, np.cumsum(np.hypot(*np.diff(A[:, :2], axis=0).T))]
        u = np.linspace(0, c[-1], n)
        s.A = np.stack([PchipInterpolator(c, A[:, j])(u) for j in range(6)], 1).astype("f4")
        s.C = s.A[:, :2]
        t = np.gradient(s.C, axis=0)
        s.T = t / np.linalg.norm(t, axis=1, keepdims=True)
        s.N = np.stack([-s.T[:, 1], s.T[:, 0]], 1)
        s.N *= np.sign(s.N[:, 1:2] + 1e-6)
        s.k, s.x0, s.long = k, x0, c[-1]
        s.arbre = cKDTree(s.C)
        m = s.A[:, 2:5].max()
        s.bas = np.array([x0 - s.A[:, 2].max(), s.C[:, 0].min() - .1, (s.C[:, 1] - s.A[:, 4]).min()]) - .1
        s.hautb = np.array([x0 + s.A[:, 2].max(), s.C[:, 0].max() + .1, (s.C[:, 1] + s.A[:, 3]).max()]) + .1

    def repere(s, y, z):
        y, z = np.broadcast_arrays(y, z)
        _, i = s.arbre.query(np.stack([y.ravel(), z.ravel()], 1), workers=-1)
        i = i.reshape(y.shape)
        dy, dz = y - s.C[i, 0], z - s.C[i, 1]
        return i, dy * s.N[i, 0] + dz * s.N[i, 1], dy * s.T[i, 0] + dz * s.T[i, 1]

    def __call__(s, X, Y, Z):
        i, v, a = s.repere(Y, Z)
        bout = np.where((i == 0) | (i == len(s.A) - 1), np.abs(a), 0).astype("f4")
        w, p = s.A[i, 2], s.A[i, 5]
        h = np.where(v > 0, s.A[i, 3], s.A[i, 4])
        x = np.abs(X - s.x0)
        r = ((x / w) ** p + (np.abs(v) / h) ** p) ** (1 / p) + 1e-5
        q = np.sqrt(x * x + v * v)
        d = np.where(r > 1, q * (1 - 1 / r), (r - 1) * np.minimum(w, h))
        return np.where(bout > 1e-4, np.sqrt(np.maximum(d, 0) ** 2 + bout ** 2) + np.minimum(d, 0), d).astype("f4")


class Chaine:
    """Suite d'articulations : (x, y, z, rayon). aplati : axe et facteur (>1 = plus mince dans cet axe)."""

    def __init__(s, pts, k=0.2, kk=0.12, aplati=None):
        s.P = np.array(pts, float)
        s.k, s.kk, s.ap = k, kk, aplati
        r = s.P[:, 3:4]
        s.bas, s.hautb = (s.P[:, :3] - r).min(0) - .1, (s.P[:, :3] + r).max(0) + .1

    def __call__(s, X, Y, Z):
        d = None
        e = np.ones(3) if s.ap is None else np.array(s.ap, float)
        for a, b in zip(s.P[:-1], s.P[1:]):
            A, B = a[:3] * e, b[:3] * e
            v = B - A
            n = v @ v + 1e-9
            t = np.clip(((X * e[0] - A[0]) * v[0] + (Y * e[1] - A[1]) * v[1] + (Z * e[2] - A[2]) * v[2]) / n, 0, 1)
            dd = np.sqrt((X * e[0] - A[0] - t * v[0]) ** 2 + (Y * e[1] - A[1] - t * v[1]) ** 2 + (Z * e[2] - A[2] - t * v[2]) ** 2) - (a[3] + (b[3] - a[3]) * t)
            d = dd if d is None else smin(d, dd, s.kk)
        return d.astype("f4")


def rot(ax=0, ay=0, az=0):
    ax, ay, az = np.radians([ax, ay, az])
    cx, sx, cy, sy, cz, sz = math.cos(ax), math.sin(ax), math.cos(ay), math.sin(ay), math.cos(az), math.sin(az)
    return np.array([[cz, -sz, 0], [sz, cz, 0], [0, 0, 1]]) @ np.array([[cy, 0, sy], [0, 1, 0], [-sy, 0, cy]]) @ np.array([[1, 0, 0], [0, cx, -sx], [0, sx, cx]])


class Oeuf:
    """Ellipsoïde tourné : muscle, arcade, ou creux (moins=True)."""

    def __init__(s, c, r, tourne=(0, 0, 0), k=0.2, moins=False):
        s.c, s.r, s.R, s.k, s.moins = np.array(c, float), np.array(r, float), rot(*tourne), k, moins
        m = np.abs(s.R) @ s.r
        s.bas, s.hautb = s.c - m - .08, s.c + m + .08

    def __call__(s, X, Y, Z):
        x, y, z = X - s.c[0], Y - s.c[1], Z - s.c[2]
        R = s.R
        a = (x * R[0, 0] + y * R[1, 0] + z * R[2, 0]) / s.r[0]
        b = (x * R[0, 1] + y * R[1, 1] + z * R[2, 1]) / s.r[1]
        c = (x * R[0, 2] + y * R[1, 2] + z * R[2, 2]) / s.r[2]
        k = np.sqrt(a * a + b * b + c * c)
        kk = np.sqrt((a / s.r[0]) ** 2 + (b / s.r[1]) ** 2 + (c / s.r[2]) ** 2) + 1e-6
        return (k * (k - 1) / kk).astype("f4")


def surface(volumes, h):
    """volumes : liste (nom, objet), dans l'ordre. Rend la peau (moitié x>=0 calculée, puis miroir)."""
    bas = np.min([v.bas for _, v in volumes if not getattr(v, "moins", False)], 0) - .15
    hau = np.max([v.hautb for _, v in volumes if not getattr(v, "moins", False)], 0) + .15
    X = np.arange(-3, int(hau[0] / h) + 2) * h
    Y = np.arange(bas[1], hau[1], h)
    Z = np.arange(bas[2], hau[2], h)
    D = np.full((len(X), len(Y), len(Z)), 0.6, "f4")
    for nom, v in volumes:
        m = v.k + .1
        sl = tuple(slice(max(0, np.searchsorted(g, v.bas[i] - m)), np.searchsorted(g, v.hautb[i] + m)) for i, g in enumerate((X, Y, Z)))
        if sl[0].stop <= sl[0].start:
            continue
        d = v(X[sl[0]][:, None, None].astype("f4"), Y[sl[1]][None, :, None].astype("f4"), Z[sl[2]][None, None, :].astype("f4"))
        D[sl] = smax(D[sl], -d, v.k) if getattr(v, "moins", False) else smin(D[sl], d, v.k)
    dire("grille", D.shape)
    V, F, _, _ = marching_cubes(D, 0.0, spacing=(h, h, h))
    V += [X[0], Y[0], Z[0]]
    # moitié x>=0, bord collé à x=0, puis miroir
    garde = (V[F][:, :, 0] > -h * .5).all(1)
    F = F[garde]
    u, inv = np.unique(F, return_inverse=True)
    V, F = V[u], inv.reshape(-1, 3)
    bord = V[:, 0] < h * .5
    V[bord, 0] = 0
    n = len(V)
    VM = V * [-1, 1, 1]
    F2 = F[:, ::-1] + n
    F2 = np.where(bord[F2 - n], F2 - n, F2)
    F = np.r_[F, F2]
    F = F[(F[:, 0] != F[:, 1]) & (F[:, 1] != F[:, 2]) & (F[:, 0] != F[:, 2])]
    V = np.r_[V, VM]
    u, inv = np.unique(F, return_inverse=True)
    V, F = V[u], inv.reshape(-1, 3)
    if np.einsum("ij,ij->i", V[F[:, 0]], np.cross(V[F[:, 1]], V[F[:, 2]])).sum() < 0:
        F = F[:, ::-1]
    # morceaux perdus : on garde le plus grand
    from scipy.sparse import coo_matrix
    from scipy.sparse.csgraph import connected_components
    g = coo_matrix((np.ones(len(F) * 2), (np.r_[F[:, 0], F[:, 1]], np.r_[F[:, 1], F[:, 2]])), shape=(len(V),) * 2)
    _, l = connected_components(g, False)
    gros = np.bincount(l).argmax()
    F = F[l[F[:, 0]] == gros]
    u, inv = np.unique(F, return_inverse=True)
    V, F = V[u], inv.reshape(-1, 3)
    V = lisser(V, F, 3)
    dire("peau", len(V), "points", len(F), "triangles")
    return V, F


def voisins(V, F):
    from scipy.sparse import coo_matrix
    i, j = np.r_[F[:, 0], F[:, 1], F[:, 2]], np.r_[F[:, 1], F[:, 2], F[:, 0]]
    g = coo_matrix((np.ones(len(i) * 2, "f4"), (np.r_[i, j], np.r_[j, i])), shape=(len(V),) * 2).tocsr()
    g.data[:] = 1
    d = np.asarray(g.sum(1)).ravel()
    return g, 1 / np.maximum(d, 1)


def lisser(V, F, n, x=None):
    g, inv = voisins(V, F)
    A = V if x is None else x
    for _ in range(n):
        A = .5 * A + .5 * ((g @ A) * (inv[:, None] if A.ndim > 1 else inv))
    return A


def normales(V, F):
    n = np.cross(V[F[:, 1]] - V[F[:, 0]], V[F[:, 2]] - V[F[:, 0]])
    N = np.stack([np.bincount(F.ravel(), np.repeat(n[:, j], 3), len(V)) for j in range(3)], 1)
    return N / (np.linalg.norm(N, axis=1, keepdims=True) + 1e-12)


# ---------- écailles ----------
def ecailles(V, taille, rng, etire=None, tours=3):
    """Écailles de taille variable. taille : par point (m). etire : (n,3) facteurs (<1 = écaille allongée dans l'axe).
    Rend : distance au bord (0 au bord, ~1 au centre), numéro, centre."""
    Q = V if etire is None else V * etire
    prob = 1 / taille ** 2
    # semis : un point au hasard par case, par classes de taille
    cl = np.round(np.log2(taille) * 2 + (rng.random(len(V)) - .5) * .6).astype(int)
    S = []
    for c in np.unique(cl):
        i = np.flatnonzero(cl == c)
        t = 2 ** (c / 2) * 1.0
        k = np.floor(Q[i] / t + rng.random(3)).astype(np.int64)
        k = k[:, 0] * 73856093 ^ k[:, 1] * 19349663 ^ k[:, 2] * 83492791
        p = rng.permutation(len(i))
        _, u = np.unique(k[p], return_index=True)
        S.append(i[p[u]])
    S = np.concatenate(S)
    C, tc = Q[S].copy(), taille[S].copy()
    ech = rng.choice(len(V), min(len(V), 900000), replace=False)
    for _ in range(tours):
        _, i = cKDTree(C).query(Q[ech], workers=-1)
        n = np.maximum(np.bincount(i, minlength=len(C)), 1)
        M = np.stack([np.bincount(i, Q[ech][:, j], len(C)) for j in range(3)], 1) / n[:, None]
        C = np.where((n > 2)[:, None], M, C)
        # deux centres trop proches : on en retire un
        d, j = cKDTree(C).query(C, k=2, workers=-1)
        jj = j[:, 1]
        moi = np.arange(len(C))
        ote = (d[:, 1] < .55 * tc) & (tc <= tc[jj]) & ((tc < tc[jj]) | (moi > jj))
        C, tc = C[~ote], tc[~ote]
    d, i = cKDTree(C).query(Q, k=3, workers=-1)
    ec = np.linalg.norm(C[i[:, 0]] - C[i[:, 1]], axis=1) + 1e-6
    b1 = (d[:, 1] ** 2 - d[:, 0] ** 2) / (2 * ec)
    ec2 = np.linalg.norm(C[i[:, 0]] - C[i[:, 2]], axis=1) + 1e-6
    b2 = (d[:, 2] ** 2 - d[:, 0] ** 2) / (2 * ec2)
    bord = np.clip(np.minimum(b1, b2) / (tc[i[:, 0]] * .5), 0, 1)
    dire(len(C), "écailles")
    return bord, i[:, 0], C[i[:, 0]], tc[i[:, 0]], Q


# ---------- pièces de corne (cornes, dents, griffes, piquants) ----------
class Pieces:
    """Cônes courbes à part, en deux finesses : une pour le détail, une pour le jeu."""

    def __init__(s):
        s.liste = []

    def corne(s, pts, rayons, matiere, os_, tour=(16, 8), aplati=1.0, cote=None, stries=.05, miroir=True, graine=0):
        pts = np.array(pts, float)
        s.liste.append((pts, np.array(rayons, float), matiere, os_, tour, aplati, cote, stries, graine))
        if miroir and abs(pts[:, 0]).max() > .01:
            o = os_.replace(".G", ".D")
            c = None if cote is None else np.array(cote) * [-1, 1, 1]
            s.liste.append((pts * [-1, 1, 1], np.array(rayons, float), matiere, o, tour, aplati, c, stries, graine + 50))

    def maille(s, fin):
        VV, FF, MM, OO, HH = [], [], [], [], []
        base = 0
        for pts, ray, mat, os_, (ntour, nlong), ap, cote, stries, graine in s.liste:
            nt, nl = (48, 60) if fin else (ntour, nlong)
            c = np.r_[0, np.cumsum(np.linalg.norm(np.diff(pts, axis=0), axis=1))]
            L = c[-1]
            c = c / L
            t = np.linspace(0, 1, nl + 1) ** .8
            f = PchipInterpolator(c, pts)
            C, R = f(t), PchipInterpolator(c, ray)(t)
            T = f.derivative()(t)
            T /= np.linalg.norm(T, axis=1, keepdims=True)
            ref = np.array([1, 0, 0.]) if cote is None else np.array(cote, float)
            A = ref - (T @ ref)[:, None] * T
            A /= np.linalg.norm(A, axis=1, keepdims=True) + 1e-9
            B = np.cross(T, A)
            an = np.arange(nt) / nt * 2 * np.pi
            rr = np.repeat(R[:, None], nt, 1)
            h = np.zeros_like(rr)
            if stries > 0:
                rng = np.random.default_rng(graine + 3)
                ph = rng.random(6) * 6
                h = np.zeros_like(rr)
                tt = t[:, None]
                for j, n in enumerate((5, 9, 14, 23)):
                    h += np.sin(an[None] * n + ph[j] + 1.5 * np.sin(tt * 7 + ph[j])) / (j + 2)
                h += 1.3 * np.sin(tt * L * 26 + ph[4] + .8 * np.sin(an[None] * 2 + ph[5])) * (1 - tt) ** .5
                rr = rr * (1 + stries * h * .5)
            P = C[:, None] + rr[:, :, None] * (np.cos(an)[None, :, None] * A[:, None] / ap + np.sin(an)[None, :, None] * B[:, None])
            P = P.reshape(-1, 3)
            i = np.arange(nl)[:, None] * nt
            j = np.arange(nt)[None]
            k = (j + 1) % nt
            Q = np.stack([i + j, i + k, i + nt + k, i + nt + j], -1).reshape(-1, 4)
            Fq = np.r_[Q[:, [0, 1, 2]], Q[:, [0, 2, 3]]]
            bout = np.array([C[-1] + T[-1] * R[-1] * .6])
            nP = len(P)
            P = np.r_[P, bout]
            d = nl * nt
            Fq = np.r_[Fq, np.stack([d + j[0], d + k[0], np.full(nt, nP)], 1)]
            VV.append(P)
            FF.append(Fq + base)
            base += len(P)
            MM += [mat] * len(P)
            OO += [os_] * len(P)
            HH.append(np.r_[np.stack([np.repeat(t, nt), h.ravel()], 1), [[1, 0]]])
        return np.concatenate(VV), np.concatenate(FF), np.array(MM), np.array(OO), np.concatenate(HH)

"""Sur le serveur : la caverne du Nord pour le jeu, d'une seule pièce : masse rocheuse, couloir, salle, bassin, puits de lumière, stalactites dans la même pierre.
  python3 caverne-jeu.py '<recette>'   repère : x vers l'est, y vers le nord (le fond), z vers le haut ; l'entrée est au sud. Sol du terrain à z = 0."""
import sys, os, json, time, subprocess, numpy as np
from scipy import ndimage; from scipy.spatial import cKDTree
ICI = os.path.dirname(os.path.abspath(__file__)); sys.path.insert(0, ICI); from surface import tetra
R = json.loads(sys.argv[1]); T0 = time.time(); D = os.environ.get("TMPDIR", "/tmp"); H = np.random.default_rng(R.get("graine", 1)); W = int(os.environ.get("FILS", 3))
def dire(*m): print("[%s %4ds]" % (R["nom"], time.time() - T0), *m, flush=True)
h = R.get("maille", .17); lo = np.array([-20., -20.5, -1.2]); hi = np.array([20., 20.5, 22.]); n = [int(np.ceil(v / h)) + 1 for v in hi - lo]; X, Y, Z = [lo[i] + np.arange(n[i]) * h for i in range(3)]; x, y, z = X[:, None, None], Y[None, :, None], Z[None, None]; dire("grille", n)
def bruit(t, g, dim=3, oct=4):
    r = np.random.default_rng(g); s = np.zeros(n[:dim], "f4"); a = 1.
    for o in range(oct): p = t / 2 ** o; m = [int(np.ceil(k * h / p)) + 4 for k in n[:dim]]; q = ndimage.spline_filter(r.standard_normal(m).astype("f4"), order=3, output="f4"); s += a * ndimage.affine_transform(q, [h / p] * dim, offset=1.5, output_shape=tuple(n[:dim]), order=3, prefilter=False, output="f4"); a *= .5
    return s / (np.abs(s).max() + 1e-6)
def union(F, G, k): e = np.clip(.5 + .5 * (F - G) / k, 0, 1); return F * (1 - e) + G * e - k * e * (1 - e)
B = bruit(5.5, 53, 3, 5); fin = bruit(.9, 54, 3, 3)
# des blocs : la roche casse en gros morceaux, avec des joints
w1, w2 = bruit(3, 51), bruit(3, 52); C = H.uniform(lo - 2, hi + 2, (int(np.prod(hi - lo + 4) / 11), 3)); ec = np.array([1, 1, 1.6]); K = cKDTree(C * ec); of = H.uniform(-.5, .5, len(C)); G = np.empty(n, "f4")
for k, c in enumerate(Z): P = np.stack([(X[:, None] + w1[:, :, k] * 1.3).ravel(), (Y[None] + w2[:, :, k] * 1.3).ravel(), np.full(n[0] * n[1], c)], 1) * ec; d, j = K.query(P, 2, workers=W); G[:, :, k] = (of[j[:, 0]] + .32 * np.exp(-(d[:, 1] - d[:, 0]) / .16)).reshape(n[0], n[1])
del w1, w2; dire("blocs")
# la masse, plus haute vers la falaise
haut = np.interp(Y, [-19, -13, 2, 19], [9.5, 13.5, 17.5, 19.5])[None, :, None] * (1 - .60 * np.abs(x / 19.5) ** 2.8); M = np.maximum(np.maximum(np.abs(x) - 17.6 - .05 * z * 0, np.maximum(-16.6 + .16 * z - y, y - 19.2)), (z - haut) * .85) + B * 1.5 + G * 1.15
# le vide : couloir, salle, recoin, puits de lumière
def boule(c, r): q = np.sqrt(((x - c[0]) / r[0]) ** 2 + ((y - c[1]) / r[1]) ** 2 + ((z - c[2]) / r[2]) ** 2); return ((q - 1) * min(r)).astype("f4")
axe = 1.6 * np.sin((y + 19) * .22) - 1.4; couloir = (np.sqrt(((x - axe) / 3.5) ** 2 + ((z - 2.3) / 4.1) ** 2) - 1) * 3.4; couloir = np.maximum(couloir, np.maximum(y + 5, -y - 24)); T = union(np.broadcast_to(couloir, n).astype("f4"), boule((1.2, 3.2, 2.6), (12.3, 11.2, 9.0)), 1.6); T = union(T, boule((-9.5, 8.5, 2.4), (5.6, 5.4, 4.6)), 1.2)
T += B * 1.15 + G * .62; P0 = R.get("puits", [5.0, 7.6]); T = union(T, (np.maximum(np.hypot(x - P0[0] - .10 * (z - 9), y - P0[1]) - 1.9, 6.5 - z) + B * .7 + G * .4).astype("f4"), .8)
s2 = bruit(2.6, 61, 2, 4); s3 = bruit(9, 62, 2, 2); sol = np.interp(Y, [-20.5, -17.5, -8.5, 20], [-.6, -.15, 1.35, 1.55])[None] + s2 * .20 + s3 * .18; lac = np.hypot((X[:, None] - 3.4) / 7.4, (Y[None] - 6.2) / 5.6) + s3 * .16; sol = np.where(lac < 1.25, np.minimum(sol, .30 + 1.25 * np.clip((lac - .55) / .55, 0, 1) ** 1.2 + s2 * .10), sol)
T = np.maximum(T, (sol[:, :, None] - z) * .9); F = np.maximum(M, -T).astype("f4") * .75; del M, T, G
# stalactites le long de trois fissures, sous le plafond de la salle, dans la même roche ; un gros pilier contre la paroi
def cone(px, py, z0, L, a, vers, doux):  # z0 : la racine ; vers : -1 pend, +1 monte
    m = a * 1.6 + .5; i = slice(*[int(np.clip((px + q * m - lo[0]) / h, 0, n[0])) for q in (-1, 1)]); j = slice(*[int(np.clip((py + q * m - lo[1]) / h, 0, n[1])) for q in (-1, 1)]); q = (z - z0) * vers; t = np.clip(q / L, 0, 1); g = fin[i, j]; r = a * ((1 - t) ** (.85 if vers < 0 else .6)) * (1 + .25 * g) + .05; d = np.hypot(x[i] - px - .06 * L * np.sin(z * .9 + px), y[:, j] - py - .05 * L * np.sin(z * .8 + py)); e = np.maximum(np.maximum(d - r, q - L), -q - .8) * .8; F[i, j] = union(F[i, j], e.astype("f4"), doux)
def plafond(px, py):
    i, j = int((px - lo[0]) / h), int((py - lo[1]) / h); c = F[i, j]; k = int((3.2 - lo[2]) / h)
    if c[k] < 0: return None
    while k < n[2] - 1 and c[k] > 0: k += 1
    return None if k >= n[2] - 2 else float(Z[k])
def plancher(px, py):
    i, j = int((px - lo[0]) / h), int((py - lo[1]) / h); c = F[i, j]; k = int((3.2 - lo[2]) / h)
    while k > 0 and c[k] > 0: k -= 1
    return float(Z[k])
nb = 0; L0 = []
for (ax, ay, an, nm) in ((-3, -2.5, .5, 15), (2, 2, 2.0, 16), (-5, 7, .15, 13), (7, 1, 1.1, 10)):
    for _ in range(nm):
        t, l = H.normal(0, 3.6), H.normal(0, .45); px, py = ax + np.cos(an) * t - np.sin(an) * l, ay + np.sin(an) * t + np.cos(an) * l; zp = plafond(px, py)
        if zp is None or zp < 4.8 or any(np.hypot(px - a, py - b) < .55 for a, b, _ in L0): continue
        li = zp - plancher(px, py); L = float(np.clip(H.lognormal(.05, .75), .5, min(5.2, li - 3.1)))
        if L < .45: continue
        cone(px, py, zp + .2, L + .2, .16 + .13 * L ** .8 * H.uniform(.8, 1.3), -1, .30); L0.append((px, py, L)); nb += 1
for (px, py, L) in sorted(L0, key=lambda q: -q[2])[:14]:
    if np.hypot(px + 1, py + 6) > 4.5: zs = plancher(px, py); cone(px + H.normal(0, .15), py + H.normal(0, .15), zs - .2, L * H.uniform(.25, .55) + .3, .22 + .16 * L ** .7, 1, .30)
for px, py, a in ((-9.2, 1.8, 1.15), (8.8, -3.4, .8)):
    zp = plafond(px, py)
    if zp: zs = plancher(px, py); m = (zp - zs) * .55; cone(px, py, zp + .3, m + .6, a * 1.25, -1, .7); cone(px, py, zs - .3, m + .6, a, 1, .7)
F += fin * .06; b = np.ones(n, bool); b[1:-1, 1:-1, 1:-1] = False; F[b] = np.maximum(F[b], .5 * h); V, Fa = tetra(F, lo, h, .2); Fa = Fa[(V[Fa][:, :, 2] > -.75).any(1)]; u, inv = np.unique(Fa, return_inverse=True); V, Fa = V[u], inv.reshape(-1, 3); dire("surface", len(Fa), "triangles,", nb, "stalactites ; plafond au milieu %s m, sol %.1f m" % (plafond(0, 3), plancher(-6, 0)))
print("[%s] sol du couloir, tous les 2 m :" % R["nom"], [round(plancher(float(1.6 * np.sin((q + 19) * .22) - 1.4), q), 2) for q in np.arange(-18, 2, 2.)], "libre au-dessus :", [round((plafond(float(1.6 * np.sin((q + 19) * .22) - 1.4), q) or 99) - 1, 1) for q in np.arange(-14, 2, 2.)])
R["genre"] = "caverne"; np.savez(D + "/c.npz", v=V.astype("f4"), f=Fa.astype("i4")); json.dump(R, open(D + "/r.json", "w")); del F, B, fin
r = subprocess.run(["blender", "-b", "-P", ICI + "/concretions-cuire.py", "--", D], capture_output=True, text=True); print("\n".join(l for l in r.stdout.splitlines() if l.startswith("[" + R["nom"])), flush=True)
if "SORTI" not in r.stdout: print("RATÉ", (r.stdout + r.stderr)[-2500:], flush=True)

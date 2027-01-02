"""Sur le serveur : stalactites, colonnes, draperies, orgues de basalte, glace, dalles, entrée de caverne, tronc géant, fabriqués ici (aucun modèle extérieur).
  python3 concretions.py '<recette>'  {"nom","genre":"plafond"|"sol"|"colonne"|"draperie"|"orgues"|"glace"|"dalle"|"entree"|"tronc","taille":[x,y] m,"haut":m,"nombre":n,"graine":1,"tris":6000,"loin":[1200],"image":1024}
Profil vrai d'une stalactite (Short et al., 2005) : z = 3/4 r^(4/3) - r^(2/3) - 1/3 ln r. Volume par champ de distance, puis surface, puis cuisson."""
import sys, os, json, time, subprocess, numpy as np
from scipy import ndimage
R = json.loads(sys.argv[1]); T0 = time.time(); D = os.environ.get("TMPDIR", "/tmp"); H = np.random.default_rng(R.get("graine", 1)); ICI = os.path.dirname(os.path.abspath(__file__)); sys.path.insert(0, ICI); from surface import tetra
def dire(*m): print("[%s %4ds]" % (R["nom"], time.time() - T0), *m, flush=True)
tx, ty = R["taille"]; tz = R["haut"]; h = R.get("maille", max(tx, ty, tz) / 165); n = [int(np.ceil(v / h)) + 1 for v in (tx + .5, ty + .5, tz + .5)]; lo = np.array([-tx / 2 - .25, -ty / 2 - .25, -.25]); dire("grille", n, "maille %.1f cm" % (h * 100)); X, Y, Z = [lo[i] + np.arange(n[i]) * h for i in range(3)]
def bruit(taille, graine, dim=3, oct=4):  # bruit fractal lisse, entre -1 et 1
    g = np.random.default_rng(graine); s = np.zeros(n[:dim], "f4"); a = 1.
    for o in range(oct):
        pas = taille / 2 ** o; m = [int(np.ceil(k * h / pas)) + 4 for k in n[:dim]]; z = ndimage.spline_filter(g.standard_normal(m).astype("f4"), order=3, output="f4")
        s += a * ndimage.affine_transform(z, [h / pas] * dim, offset=1.5, output_shape=tuple(n[:dim]), order=3, prefilter=False, output="f4"); a *= .5
    return s / (np.abs(s).max() + 1e-6)
ro = np.geomspace(.3, 20000, 20000); zz = .75 * ro ** (4 / 3) - ro ** (2 / 3) - np.log(ro) / 3; k = np.argmin(zz); ro, zz = ro[k:], zz[k:] - zz[k]
FINE = R.get('fine', .008)
def rayon(d, a): return FINE * np.clip(np.maximum(d, 0) / .02, 0, 1) ** .5 + a * np.interp(np.maximum(d, 0) / a, zz, ro)  # rayon à la distance d de la pointe
def union(F, G, k): e = np.clip(.5 + .5 * (F - G) / k, 0, 1); return F * (1 - e) + G * e - k * e * (1 - e)
F = np.full(n, 1e3, "f4"); B3 = bruit(.35, 11); fin = bruit(.09, 12, oct=3)
def pique(x, y, racine, pointe, a, fond, blunt=0.):
    vers = 1 if pointe > racine else -1; dr = float(rayon(abs(pointe - racine), a)) + blunt + .2; i0, i1 = [int(np.clip((x + s * dr - lo[0]) / h, 0, n[0])) for s in (-1, 1)]; j0, j1 = [int(np.clip((y + s * dr - lo[1]) / h, 0, n[1])) for s in (-1, 1)]
    if i1 - i0 < 2 or j1 - j0 < 2: return
    px, py = [c + H.normal(0, .02) * (Z - racine) + .018 * np.sin(Z * H.uniform(1.5, 4) + H.uniform(0, 6)) for c in (x, y)]; dx, dy = X[i0:i1, None, None] - px, Y[None, j0:j1, None] - py; d = np.sqrt(dx * dx + dy * dy); an = np.arctan2(dy, dx); q = (pointe - Z) * vers; b = B3[i0:i1, j0:j1]
    r = rayon(q, a) + (blunt * np.sqrt(np.clip(q / (blunt * 1.4), 0, 1)) if blunt else 0); r = r * (1 + .30 * b + .10 * np.cos(an * int(H.integers(3, 6)) + H.uniform(0, 6) + Z * 1.1 + 2 * b) + .05 * np.cos(an * int(H.integers(7, 12)) + H.uniform(0, 6) - Z * .7 + 3 * b) + .05 * np.sin(Z * H.uniform(5, 11) + H.uniform(0, 6) + 5 * b))
    G = np.where(q > 0, (d - r) * .85, np.sqrt(d * d + q * q)); F[i0:i1, j0:j1] = union(F[i0:i1, j0:j1], G.astype("f4"), fond)
def places(N):  # le long de fissures : l'eau suit les fentes du plafond
    L = []; t0 = 0
    while len(L) < N and t0 < 4000:
        a, x, y = H.uniform(0, np.pi), H.uniform(-tx, tx) * .38, H.uniform(-ty, ty) * .38
        for _ in range(int(H.integers(3, 9))):
            t0 += 1; t = H.normal(0, .3 * max(tx, ty)); p = (x + np.cos(a) * t + H.normal(0, .05), y + np.sin(a) * t + H.normal(0, .05))
            if abs(p[0]) < tx * .45 and abs(p[1]) < ty * .45 and all((p[0] - o[0]) ** 2 + (p[1] - o[1]) ** 2 > .012 for o in L): L.append(p)
    return L[:N]
pl = bruit(1.1, 5, 2, 5); bord = np.clip(1 - np.maximum(np.abs(X[:, None]) / (tx / 2), np.abs(Y[None]) / (ty / 2)), 0, 1); g, N = R["genre"], R.get("nombre", 30); rebord = (1 - np.clip(bord * 5, 0, 1)) * .3
if g == "plafond":
    F = ((tz - .32 + pl * .16 + rebord)[:, :, None] - Z).astype("f4") * .8
    for x, y in places(N): l = float(np.clip(H.lognormal(-1.1, .75), .08, .95)) * (tz - .35); pique(x, y, tz - .15, tz - .3 - l, 10 ** H.uniform(-5.2, -3.9), .05 + l * .06)
elif g == "sol":
    F = (Z - (.12 + pl * .1 - rebord)[:, :, None]).astype("f4") * .8
    for x, y in places(N): l = float(np.clip(H.lognormal(-1.2, .8), .06, .95)) * (tz - .2); pique(x, y, .05, .15 + l, 10 ** H.uniform(-5.4, -4.4), .06 + l * .06, H.uniform(.035, .06) + l * .035)
elif g == "colonne":
    m = tz * H.uniform(.42, .58)
    for s in range(max(1, N)):
        x, y = (0, 0) if s == 0 else (H.normal(0, .24), H.normal(0, .24)); q = 1 if s == 0 else H.uniform(.35, .8); pique(x, y, tz + .1, m - .5 * q, 6e-4 * q, .16); pique(x, y, -.1, m + .6 * q, 4e-4 * q, .18, .16 * q)
    for z0, sg in ((tz - .12, 1), (.12, -1)): F = union(F, (((z0 + sg * pl[:, :, None] * .08) - Z) * sg * .8 + (1 - np.clip(bord * 4, 0, 1))[:, :, None] * .35).astype("f4"), .3)
elif g == "draperie":
    for s in range(max(1, N)):
        y0 = (s - (N - 1) / 2) * ty * .6 / max(1, N); f1, f2, p1, p2 = H.uniform(1.4, 2.4), H.uniform(4, 7), H.uniform(0, 6), H.uniform(0, 6); am = H.uniform(.08, .16); ch = np.clip((tz - Z) / tz, 0, 1)
        ligne = y0 + (am * np.sin(X[:, None] * f1 + p1) + .05 * np.sin(X[:, None] * f2 + p2)) * (.35 + ch); bas = tz * (.18 + .3 * H.random() + .16 * np.sin(X * 1.3 + p2) + .07 * np.sin(X * 5 + p1)); ep = .02 + .035 * np.clip((Z - bas[:, None]) / tz, 0, 1)
        G = np.maximum(np.abs(Y[None, :, None] - ligne[:, None, :]) * .75 - ep[:, None, :] * (1 + .5 * fin), (bas[:, None, None] - Z) * .5); G = np.maximum(G, ((np.abs(X) - tx / 2 * H.uniform(.6, .95)) * .7)[:, None, None]); F = union(F, G.astype("f4"), .06)
        for _ in range(int(tx * 4)):
            x = H.uniform(-.42, .42) * tx; i = int((x - lo[0]) / h); z = float(bas[i]); pique(x, float(ligne[i, int(np.clip((z - lo[2]) / h, 0, n[2] - 1))]), z + .25, z - H.uniform(.03, .3), 10 ** H.uniform(-5.4, -4.6), .04)
    F = union(F, ((tz - .12 + pl[:, :, None] * .1 - Z) * .8 + rebord[:, :, None]).astype("f4"), .12)
GR = R.get("grain", [.006, .012])  # petit relief : fin, moyen
W = int(os.environ.get("FILS", 3))
def plans(C, axe, nb, a, b, l, tilt=.12):  # bloc convexe : nb faces de côté, deux ou trois faces en haut
    ax = np.array([H.normal(0, tilt), H.normal(0, tilt), 1.]); ax /= np.linalg.norm(ax); u = np.cross(ax, [1, 0, 0]); u /= np.linalg.norm(u); v = np.cross(ax, u); G = None; ph = H.uniform(0, 6)
    P = (X[:, None, None] - C[0], Y[None, :, None] - C[1], Z[None, None] - C[2]); dot = lambda q: (P[0] * q[0] + P[1] * q[1] + P[2] * q[2]).astype("f4")
    for i in range(nb): an = ph + (i + H.uniform(-.28, .28)) * 2 * np.pi / nb; q = np.cos(an) * u + np.sin(an) * v + ax * H.uniform(-.02, .22); q /= np.linalg.norm(q); g = dot(q) - H.uniform(.75, 1.05) * (a if abs(np.cos(an)) > .7 else b); G = g if G is None else np.maximum(G, g)
    for i in range(3): q = ax + H.normal(0, .55, 3); q /= np.linalg.norm(q); G = np.maximum(G, dot(q) - l * q @ ax * H.uniform(.82, 1.))
    return G
if g == "orgues":  # colonnes de basalte : cellules de Voronoï presque régulières, joints, têtes cassées
    from scipy.spatial import cKDTree
    s = R.get("pas", .9); I, J = np.meshgrid(np.arange(-40, 41), np.arange(-40, 41)); C = np.stack([(I + .5 * (J % 2)).ravel() * s, J.ravel() * s * .866], 1) + H.normal(0, s * .13, (81 * 81, 2)); C = C[(np.abs(C[:, 0]) < tx / 2 + 3 * s) & (np.abs(C[:, 1]) < ty / 2 + 3 * s)]; K = cKDTree(C); m = len(C); al = H.random(m)
    forme = R.get("forme", "falaise"); doux = np.sin(C[:, 0] * 1.9 / tx * 3 + 1) * .5 + np.sin(C[:, 0] * 5.1 / tx * 3 + 4) * .3
    if forme == "falaise": t = (C[:, 1] + ty / 2) / ty; haut = tz * np.clip(.08 + 1.35 * t + .18 * doux + .28 * (al - .5), .03, 1) * (1 - .06 * H.random(m)); bas = np.full(m, -9.); hors = (np.abs(C[:, 0]) > tx / 2 - s * .7) | (np.abs(C[:, 1]) > ty / 2 - s * .7)
    else: r = np.hypot(C[:, 0] / (tx / 2 - s * .7), C[:, 1] / (ty / 2 - s * .7)); haut = tz * (.93 - .10 * r ** 3) + s * .5 * (al - .5); bas = tz * (.86 * np.clip(r, 0, 1) ** 1.25 * (.72 + .4 * H.random(m))) + .1; hors = (r > 1) | (bas > haut - s * .4)
    haut[hors] = -50; bas[hors] = 50; jp = s * H.uniform(.7, 1.7, m); ph = H.random(m); seg = H.normal(0, .018 * s, (m, 64)); pen = H.normal(0, .10, (m, 2)); pl2 = bruit(1.2, 31, 2, 4); F[:] = 1e3
    XX, YY = np.meshgrid(X, Y, indexing="ij"); co = R.get("courbe", .012)
    E4 = np.empty((4,) + tuple(n), "f4"); H4 = np.empty_like(E4); J4 = np.empty_like(E4)
    for k, z in enumerate(Z):
        P = np.stack([(XX + co * (z - tz * .4) ** 2 * np.sin(YY * .3 + 1) + .05 * s * pl2).ravel(), (YY + co * .6 * (z - tz * .4) ** 2).ravel()], 1); d, j = K.query(P, 6, workers=W); d2 = d * d
        for a in range(4):
            c = j[:, a]; q = z / jp[c] + ph[c]; fr = np.abs(q - np.round(q)) * jp[c]; E4[a, :, :, k] = np.max([(d2[:, a] - d2[:, b]) / (2 * np.linalg.norm(C[c] - C[j[:, b]], axis=1)) for b in range(6) if b != a], 0).reshape(n[0], n[1])
            J4[a, :, :, k] = (.022 * s + .05 * s * np.exp(-(fr / (.035 * s)) ** 2) + seg[c, np.clip(np.round(q).astype(int), 0, 63)]).reshape(n[0], n[1]); tete = haut[c] + ((P - C[c]) * pen[c]).sum(1) - .10 * s * (d[:, a] / s) ** 2; H4[a, :, :, k] = np.maximum(z - tete, bas[c] + .5 * d[:, a] - z).reshape(n[0], n[1])
    plein = np.maximum(E4 - .01, H4).min(0) < 0; prof = ndimage.distance_transform_edt(ndimage.binary_closing(plein, iterations=2)).astype("f4") * h  # les fentes ne descendent pas au cœur : rien d'invisible à dessiner
    F[:] = np.maximum(E4 + J4 - 1.2 * np.maximum(0, prof - .16 * s), H4).min(0) * .9; del E4, H4, J4
elif g == "glace":
    for i in range(N): q = 1 if i == 0 else H.uniform(.3, .75); F = np.minimum(F, plans((0 if i == 0 else H.normal(0, tx * .2), 0 if i == 0 else H.normal(0, ty * .2), 0), 0, int(H.integers(5, 8)), tx * .27 * q, ty * .25 * q, tz * q, .10 if i == 0 else .28))
    F += bruit(.55, 41) * .05 + np.maximum(0, bruit(1.4, 42)) * .12
elif g == "dalle":
    for i in range(N): G = plans((0, 0, tz * .25) if i == 0 else (H.normal(0, tx * .25), H.normal(0, ty * .25), 0), 0, int(H.integers(5, 8)), tx * .44, ty * .42, tz * .55, .22); F = np.minimum(F, G)
    F = np.maximum(F, -(Z[None, None] - .02)).astype("f4") + bruit(.5, 43) * .05
elif g == "entree":  # masse rocheuse fracturée, percée d'une ouverture naturelle
    from scipy.spatial import cKDTree
    w1, w2 = bruit(2.6, 51), bruit(2.6, 52); C = H.uniform([-tx * .7, -ty * .7, -2], [tx * .7, ty * .7, tz + 2], (int(tx * ty * tz * 4 / 7), 3)) ; ech = np.array([1, 1, 1.7]); K = cKDTree(C * ech); of = H.uniform(-.5, .5, len(C)); G = np.zeros(n, "f4")
    for k, z in enumerate(Z): P = np.stack([(X[:, None] + w1[:, :, k]).ravel(), (Y[None] + w2[:, :, k]).ravel(), np.full(n[0] * n[1], z)], 1) * ech; d, j = K.query(P, 2, workers=W); G[:, :, k] = (of[j[:, 0]] + .30 * np.exp(-(d[:, 1] - d[:, 0]) / .10)).reshape(n[0], n[1])
    B = bruit(4.5, 53, 3, 5); x = X[:, None, None]; y = Y[None, :, None]; z = Z[None, None]; pr = R.get("trou", [2.6, 5.2])
    haut = tz * (.93 - .42 * np.abs(x / (tx / 2)) ** 2.4); M = np.maximum(np.maximum(np.abs(y + .25 * (z - tz * .3)) - ty * .36, np.abs(x) - tx * .46), z - haut) + B * 1.0 + G * .85
    v = np.sqrt((x / (pr[0] * (1 + .10 * y / ty))) ** 2 + (np.maximum(z - pr[1] * .35, 0) / (pr[1] * .65)) ** 2 ); T = (v - 1) * pr[0] * .9 + B * .7 + G * .55; F = np.maximum(M, -T).astype("f4") * .7
elif g == "tronc":  # pied d'arbre géant : cannelures, contreforts, racines
    R0 = R.get("rayon", 2.4); an = np.arctan2(Y[None], X[:, None])[:, :, None]; d = np.hypot(X[:, None], Y[None])[:, :, None]; z = Z[None, None]; k = [(int(c), H.uniform(0, 6), H.uniform(.5, 1)) for c in (5, 7, 11)]; to = .05 * z
    cote = sum(q * np.cos(c * (an + to) + p) for c, p, q in k) / 2.2; pied = np.exp(-np.maximum(z, 0) / (R0 * .55)); r = R0 * (1 - .012 * z) * (1 + .055 * cote) + R0 * .75 * pied * np.clip(.35 + .75 * cote, 0, 1.3) ** 1.6; F = ((d - r) * .7 + bruit(.8, 61) * .07 + bruit(2.5, 62) * .16).astype("f4")
if g in ("orgues", "glace", "dalle", "entree", "tronc"): F[:, :, :max(1, int((.25 - .0) / h) - 1)] = np.maximum(F[:, :, :max(1, int(.25 / h) - 1)], .3 * h) if R.get("coupe", True) else F[:, :, :max(1, int(.25 / h) - 1)]
F += fin * GR[0] + B3 * GR[1]; lim = np.ones(n, bool); lim[1:-1, 1:-1, 1:-1] = False; F[lim] = np.maximum(F[lim], .5 * h); V, Fa = tetra(F, lo, h); dire("surface :", len(Fa), "triangles")
np.savez(D + "/c.npz", v=V.astype("f4"), f=Fa.astype("i4")); json.dump(R, open(D + "/r.json", "w")); r = subprocess.run(["blender", "-b", "-P", ICI + "/concretions-cuire.py", "--", D], capture_output=True, text=True); L = [l for l in r.stdout.splitlines() if l.startswith("[" + R["nom"])]; print("\n".join(L), flush=True)
if "SORTI" not in r.stdout: print("RATÉ", (r.stdout + r.stderr)[-2500:], flush=True)

"""Les modèles du Ver et des ruines, calculés : tête, anneau, petite tête, colonnes, côtes. python3 outils/ver/fabriquer.py
Mêmes tailles que les anciens : tête et anneau de rayon 1, l'avant vers +Z ; colonne de rayon 1,1 et de 6 m."""
import os, json, struct
import numpy as np
S = os.path.join(os.environ["ATELIER"], "sorties", ""); PI = np.pi
def doux(a, b, x): t = np.clip((x - a) / (b - a), 0, 1); return t * t * (3 - 2 * t)

class Bruit:
    """Bruit de valeurs en 3D, doux, en octaves."""
    def __init__(s, graine): s.t = np.random.default_rng(graine).random((32, 32, 32)).astype("f4") * 2 - 1
    def un(s, p):
        i = np.floor(p).astype(int); f = p - i; f = f * f * (3 - 2 * f); r = 0
        for a in (0, 1):
            for b in (0, 1):
                for c in (0, 1):
                    r = r + s.t[(i[..., 0] + a) % 32, (i[..., 1] + b) % 32, (i[..., 2] + c) % 32] * (f[..., 0] if a else 1 - f[..., 0]) * (f[..., 1] if b else 1 - f[..., 1]) * (f[..., 2] if c else 1 - f[..., 2])
        return r
    def __call__(s, p, ech=1.0, oct=4, perte=.5):
        r, a, n = 0, 1.0, 0
        for o in range(oct): r = r + a * s.un(np.asarray(p) * ech + o * 7.3); n += a; a *= perte; ech *= 2.03
        return r / n

class Forme:
    def __init__(s): s.p, s.n, s.u, s.c, s.i, s.k = [], [], [], [], [], 0
    def ajouter(s, p, u, tri, c=None, n=None):
        p = p.reshape(-1, 3).astype("f8"); s.p.append(p); s.u.append(u.reshape(-1, 2)); s.i.append(np.asarray(tri).reshape(-1, 3) + s.k); s.k += len(p)
        s.c.append(np.ones((len(p), 4)) if c is None else np.concatenate([np.broadcast_to(np.asarray(c, float).reshape(-1, 3) if np.ndim(c) > 1 else np.asarray(c, float), (len(p), 3)), np.ones((len(p), 1))], 1)); s.n.append(n)
    def grille(s, p, u, c=None, ferme=True, envers=False):
        """p : [rangs, tour + 1, 3] ; la dernière colonne redouble la première (couture des UV)."""
        r, t = p.shape[:2]; a = np.arange(r * t).reshape(r, t); q = [a[:-1, :-1], a[:-1, 1:], a[1:, 1:], a[1:, :-1]]
        if envers: q = q[::-1]
        tri = np.concatenate([np.stack([q[0], q[1], q[2]], -1).reshape(-1, 3), np.stack([q[0], q[2], q[3]], -1).reshape(-1, 3)])
        d0 = np.gradient(p, axis=0)
        d1 = np.roll(p[:, :-1], -1, 1) - np.roll(p[:, :-1], 1, 1) if ferme else np.gradient(p, axis=1)
        if ferme: d1 = np.concatenate([d1, d1[:, :1]], 1)
        n = np.cross(d1, d0); n = -n if envers else n; n /= np.maximum(np.linalg.norm(n, axis=-1, keepdims=True), 1e-9)
        s.ajouter(p, u, tri, c, n.reshape(-1, 3))
    def finir(s): return np.concatenate(s.p), np.concatenate(s.n), np.concatenate(s.u), np.concatenate(s.c), np.concatenate(s.i)

def glb(nom, parts):
    """parts : {matière: Forme}. Un seul maillage, une surface par matière."""
    b = bytearray(); vues, acc, prims, mats = [], [], [], []
    def mettre(a, ty, comp, cible, bornes=False):
        b.extend(b"\0" * (-len(b) % 4)); vues.append({"buffer": 0, "byteOffset": len(b), "byteLength": a.nbytes, "target": cible}); b.extend(a.tobytes())
        d = {"bufferView": len(vues) - 1, "componentType": comp, "count": len(a), "type": ty}
        if bornes: d["min"], d["max"] = a.min(0).tolist(), a.max(0).tolist()
        acc.append(d); return len(acc) - 1
    total = 0
    for m, f in parts.items():
        p, n, u, c, i = f.finir(); total += len(i)
        prims.append({"attributes": {"POSITION": mettre(p.astype("<f4"), "VEC3", 5126, 34962, True), "NORMAL": mettre(n.astype("<f4"), "VEC3", 5126, 34962), "TEXCOORD_0": mettre(u.astype("<f4"), "VEC2", 5126, 34962), "COLOR_0": mettre(np.clip(c, 0, 1).astype("<f4"), "VEC4", 5126, 34962)}, "indices": mettre(i.astype("<u4").reshape(-1), "SCALAR", 5125, 34963), "material": len(mats)}); mats.append({"name": m, "pbrMetallicRoughness": {"metallicFactor": 0}})
    j = {"asset": {"version": "2.0", "generator": "fabriquer.py"}, "scene": 0, "scenes": [{"nodes": [0]}], "nodes": [{"mesh": 0, "name": nom}], "meshes": [{"name": nom, "primitives": prims}], "materials": mats, "accessors": acc, "bufferViews": vues, "buffers": [{"byteLength": len(b) + (-len(b) % 4)}]}
    b.extend(b"\0" * (-len(b) % 4)); t = json.dumps(j, separators=(",", ":")).encode(); t += b" " * (-len(t) % 4)
    open(S + nom + ".glb", "wb").write(struct.pack("<4sII", b"glTF", 2, 28 + len(t) + len(b)) + struct.pack("<I4s", len(t), b"JSON") + t + struct.pack("<I4s", len(b), b"BIN\0") + bytes(b)); print(nom, total, "triangles", len(b) // 1024, "Ko")

def hauteur(nom):
    h = np.load(S + nom + "_h.npy").astype("f4"); n = len(h)
    from scipy import ndimage as nd
    h = nd.gaussian_filter(h, n / 180, mode="wrap")
    def lire(u, v):  # v monte vers le haut de l'image dans Godot : ligne 0 en haut
        x, y = (np.mod(u, 1) * n).astype(int) % n, (np.mod(v, 1) * n).astype(int) % n; return h[y, x]
    return lire

# --- La peau : un anneau, une tête --------------------------------------------------------
TOUR = 2      # l'image fait deux fois le tour du corps
def bord_dechire(b, a, k): return .5 * b(np.stack([np.cos(a) * 2.2, np.sin(a) * 2.2, np.full_like(a, k)], -1), 1.6, 3)

def anneau(nom, tour, rangs):
    b, h = Bruit(11), hauteur("ecailles"); f = Forme(); a = np.linspace(0, 2 * PI, tour + 1); z = np.linspace(-.5, .5, rangs)
    A, Z = np.meshgrid(a, z); u, v = A / (2 * PI) * TOUR, .5 - Z * .5
    # Une plaque par anneau : elle s'évase vers l'arrière et recouvre la suivante.
    evase = doux(.5, -.42, Z) * .11 - doux(-.40, -.5, Z) * .20
    c = np.stack([np.cos(A), np.sin(A), Z * 0], -1); r = .93 + evase + .045 * b(c * 1.6 + 3, 1.0, 3) + .035 * h(u, v)
    r = r + .05 * bord_dechire(b, A, 3) * doux(-.1, -.45, Z)
    ombre = .45 + .55 * doux(-.5, -.36, Z) * (1 - .55 * doux(.34, .5, Z))
    f.grille(np.stack([np.cos(A) * r, np.sin(A) * r, Z], -1), np.stack([u, v], -1), np.repeat(ombre.reshape(-1, 1), 3, 1), envers=False); glb(nom, {"ecailles": f})

def dent(f, base, vers, dehors, long, epais, casse, g, b, cotes=8, rangs=7, chair=None):
    """Un croc courbe, strié, au bout parfois cassé, planté dans une gencive gonflée."""
    vers = vers / np.linalg.norm(vers); x = np.cross(vers, dehors); x /= np.linalg.norm(x); y = np.cross(x, vers)
    t = np.linspace(0, casse, rangs); a = np.linspace(0, 2 * PI, cotes + 1); T, A = np.meshgrid(t, a, indexing="ij")
    r = epais * np.where(T < .12, .9 + T, 1.0) * (1 - T ** 1.7) ** .75 * (1 + .05 * np.sin(A * 3 + g)); r = np.maximum(r, epais * .03)
    courbe = -.42 * long * T ** 2; p = base + vers * (T * long)[..., None] + y * courbe[..., None] + x * (np.cos(A) * r)[..., None] + y * (np.sin(A) * r * .72)[..., None]
    if casse < 1: p[-1] += vers * (.24 * long * b(np.stack([np.cos(a) * 3 + g, np.sin(a) * 3, a * 0], -1), 1.4, 2))[..., None]
    sale = np.clip(1.15 * T + .25 * b(np.stack([np.cos(A) + g * 9, np.sin(A), T * 3], -1), 1.5, 3), 0, 1); teinte = .48 + .60 * sale; col = np.stack([teinte, teinte * (.80 + .19 * sale), teinte * (.62 + .34 * sale)], -1)
    f.grille(p, np.stack([T * .55 + g * 3, A / (2 * PI) * .6 + g], -1), col.reshape(-1, 3), envers=True)
    if chair is not None:
        T2, A2 = np.meshgrid(np.array([-.12, .05, .15, .19]), a, indexing="ij"); gon = epais * np.interp(T2, [-.12, .05, .15, .19], [2.3, 1.75, 1.35, .98]) * (1 + .12 * np.sin(A2 * 2 + g * 20)); q = base + vers * (T2 * long)[..., None] + x * (np.cos(A2) * gon)[..., None] + y * (np.sin(A2) * gon * .85)[..., None]
        chair.grille(q, np.stack([A2 / (2 * PI) * .4 + g, T2 * 1.8 + g], -1), np.repeat(np.interp(T2, [-.12, .19], [.35, .95]).reshape(-1, 1), 3, 1), envers=True)
    if casse < 1:
        m = p[-1, :-1].mean(0) - vers * .05 * long; k = cotes; q = np.vstack([p[-1, :-1], m]); tri = [[(i + 1) % k, i, k] for i in range(k)]
        f.ajouter(q, np.stack([q @ x, q @ y], -1) * 1.5 + g, tri, np.r_[np.tile([.74, .66, .54], (k, 1)), [[.30, .22, .16]]], np.tile(vers, (k + 1, 1)))

def tete(nom, tour, fin, rangees):
    b, h, hc, H = Bruit(5), hauteur("ecailles"), hauteur("chair"), np.random.default_rng(5); peau, chair, os_ = Forme(), Forme(), Forme(); a = np.linspace(0, 2 * PI, tour + 1)
    # Dehors : trois colliers de plaques qui se chevauchent, puis des bourrelets fendus autour de la gueule.
    bords = [(-1.0, -.42, .97, 1.03), (-.52, .06, .93, 1.0), (-.04, .52, .86, .95), (.42, .92, .76, .84)]
    for k, (z0, z1, r0, r1) in enumerate(bords):  # z0 : arrière évasé ; z1 : avant, sous la plaque suivante
        n = max(int(fin * (z1 - z0)), 5); Z, A = np.meshgrid(np.linspace(0, 1, n), a, indexing="ij"); dech = bord_dechire(b, A, k * 3.1)
        z = z0 + (z1 - z0) * Z + dech * .16 * (1 - Z) ** 2; c = np.stack([np.cos(A), np.sin(A), z], -1); u, v = A / (2 * PI) * TOUR, .5 - z * .5
        cretes = .035 * np.maximum(np.cos(A * 7 + k + b(c, 1.1, 2) * 1.5), 0) ** 3 * (1 - Z)
        r = r1 * (1 - Z) ** 1.0 + r0 * Z + .06 * np.sin(Z * PI) + .05 * (1 - Z) ** 3 + cretes + .035 * h(u, v) + .05 * b(c * 1.7, 1.0, 3) - .13 * doux(.10, 0, Z)
        o = (.35 + .65 * doux(0, .16, Z)) * (1 - .6 * doux(.72, 1, Z)); peau.grille(np.stack([np.cos(A) * r, np.sin(A) * r, z], -1), np.stack([u, v], -1), np.repeat(o.reshape(-1, 1), 3, 1))
    # Les lèvres, la gueule et la gorge : de la chair, par un profil qui rentre.
    prof = np.array([[.80, .74], [.92, .80], [1.03, .81], [1.10, .74], [1.09, .64], [1.0, .575], [.86, .55], [.68, .52], [.50, .475], [.34, .41], [.18, .34], [.02, .26], [-.12, .16], [-.2, .02]])
    s = np.linspace(0, len(prof) - 1, max(int(fin * 1.6), 26)); zc = np.interp(s, range(len(prof)), prof[:, 0]); rc = np.interp(s, range(len(prof)), prof[:, 1])
    from scipy.ndimage import gaussian_filter1d as g1
    zc, rc = g1(zc, len(s) / 40), g1(rc, len(s) / 40); rc[-1] = 0; I, A = np.meshgrid(np.arange(len(s)), a, indexing="ij"); z, r = zc[I], rc[I]; q = I / (len(s) - 1)
    c = np.stack([np.cos(A), np.sin(A), z], -1); plis = np.cos(A * 15 + 6.5 * b(c * 1.3, 1, 2)) * .5 + .5; levre = doux(.02, .16, q) * doux(.44, .26, q)
    # Deux entailles anciennes ont ouvert la lèvre.
    fente = sum(np.exp(-((np.mod(A - o + PI, 2 * PI) - PI) / l) ** 2) for o, l in ((.9, .10), (3.75, .07))) * levre
    anneaux = np.maximum(np.sin(q * 46), 0) * .02 * doux(.4, .55, q); u, v = A / (2 * PI) * 4, q * 3.4
    r = r + (.045 * plis - .02) * levre - .03 * plis * doux(.4, .7, q) + anneaux + .03 * hc(u, v) + .035 * b(c * 2, 1, 3) * levre; r[-1] = 0; z = z - .16 * fente + .05 * b(c * 1.5 + 9, 1, 2) * levre
    o = np.clip(1.05 - 1.0 * doux(.36, .92, q), .05, 1) * (.65 + .35 * plis); o = o * (1 - .45 * fente); poudre = doux(.30, .06, q) * np.clip(.7 + .7 * b(c * 2.4 + 30, 1, 3), 0, 1); o = np.stack([o * (1 - .05 * poudre), o * (1 + .55 * poudre), o * (1 + .30 * poudre)], -1); chair.grille(np.stack([np.cos(A) * r, np.sin(A) * r, z], -1), np.stack([u, v], -1), o.reshape(-1, 3))
    # Les dents : trois rangs serrés, de tailles inégales, penchées vers la gorge ; certaines cassées ou parties.
    for z0, r0, n, l, e in rangees:
        for i in range(n):
            t = 2 * PI * (i + H.uniform(-.28, .28)) / n + z0 * 3; tire = H.random()
            if tire < .10: continue
            casse = H.uniform(.40, .66) if tire < .19 else 1.0; d = np.array([np.cos(t), np.sin(t), 0]); ll = l * H.uniform(.62, 1.2); vers = -d * H.uniform(.75, .95) + np.array([0, 0, H.uniform(.35, .75)]) + np.array([-np.sin(t), np.cos(t), 0]) * H.normal(0, .16)
            dent(os_, d * (r0 + .05) + np.array([0, 0, z0 + H.normal(0, .018)]), vers, np.array([0, 0, 1.0]), ll, e * H.uniform(.8, 1.2), casse, H.random(), b, 6 if tour < 80 else 9, 5 if tour < 80 else 7, chair)
    glb(nom, {"ecailles": peau, "chair": chair, "os": os_})

# --- Les ruines ------------------------------------------------------------------------------
def colonne(nom, graine, haut, penche=0.0):
    """Un fût de tambours empilés, cannelé, rongé par le sable du côté du vent, le sommet cassé."""
    b, H = Bruit(graine), np.random.default_rng(graine); f, s = Forme(), Forme(); tour = 96; a = np.linspace(0, 2 * PI, tour + 1); vent = 1.1; y0 = .62; tambours = []
    while y0 < haut: h = H.uniform(.95, 1.35); tambours.append((y0, min(y0 + h, haut + .3))); y0 += h
    # Le socle : une dalle à huit pans usée, puis un tore.
    def rang(prof, cote, u0, dy=0, dx=(0, 0), tourne=0.0, sommet=False, fut=False):
        n = len(prof); I, A = np.meshgrid(np.arange(n), a, indexing="ij"); y, r = prof[:, 0][I], prof[:, 1][I]; c = np.stack([np.cos(A), y * .9, np.sin(A)], -1)
        if cote: k = 2 * PI / cote; m = np.mod(A + k / 2, k) - k / 2; r = r * np.minimum(np.cos(k / 2) * 1.0 / np.cos(m) * 1.04, 1.02)
        o = np.ones_like(r)
        if fut:
            can = np.cos((A + tourne) * 18); usure = np.clip(.55 + .5 * np.cos(A - vent) + .7 * b(c * 1.2 + 5, 1, 3), 0, 1); creux = np.maximum(can, -.3); r = r - .055 * (1 - usure * .85) * (creux + .3); o = 1 - .35 * (1 - usure * .8) * (creux + .3) / 1.3
        r = r + .075 * b(c * 2.0, 1, 5, .55) - .16 * doux(.28, .75, b(c * 1.35 + 20, 1, 4)); eclat = b(c * 3.1 + 40, 1, 3); t = I / (n - 1); arete = np.minimum(t, 1 - t) * (prof[-1, 0] - prof[0, 0])
        r = r - .12 * np.exp(-(arete / .08) ** 2) * doux(.1, .6, eclat) - .022 * np.exp(-(arete / .02) ** 2); o = o * (1 - .6 * np.exp(-(arete / .04) ** 2))
        if sommet:  # cassé de biais
            cime = haut - .55 + .42 * np.cos(A - 2.2) + .5 * b(np.stack([np.cos(A) * 1.4, np.sin(A) * 1.4, A * 0 + 3], -1), 1.3, 4, .6); y = np.minimum(y, cime)
        x = np.cos(A) * r + dx[0]; z = np.sin(A) * r + dx[1]; bas = .55 + .45 * doux(0, 1.3, y); sable = doux(.3, 1.0, b(c * 1.1 + 60, 1, 4) + .9 * doux(1.4, 0, y)); tache = 1 - .42 * doux(.0, .75, b(np.stack([np.cos(A) * 2.2, y * .45 + 8, np.sin(A) * 2.2], -1), 1.3, 4)) * (1 - .6 * sable); o = o * tache; col = np.stack([o * bas * (1 + .06 * sable), o * bas * (1 - .02 * sable), o * bas * (1 - .16 * sable)], -1)
        p = np.stack([x + penche * y, y + dy, z], -1); f.grille(p[:, ::-1], np.stack([1 - A / (2 * PI) * 3 + u0, -y / 2.2 + u0], -1)[:, ::-1], col[:, ::-1].reshape(-1, 3)); return p, col
    rang(np.array([[-.3, 1.14], [.02, 1.14], [.2, 1.13], [.3, 1.1], [.34, .98]]), 8, .13); m = np.linspace(0, 1, 9); rang(np.stack([.33 + m * .3, .93 + .10 * np.sin(m * PI)], -1), 0, .41)
    for k, (bas, cime) in enumerate(tambours):
        t = np.linspace(0, 1, 15); ygal = bas + (cime - bas) * np.clip((t - .5) * 1.0 + .5 + .06 * np.sin((t - .5) * 2 * PI) * -1, 0, 1); gal = .93 - .10 * (ygal / 6.0); dernier = k == len(tambours) - 1
        p, col = rang(np.stack([ygal, gal], -1), 0, H.random(), dx=H.normal(0, .028, 2), tourne=H.normal(0, .05), sommet=dernier, fut=True)
        if dernier or True:  # le dessus : plat entre deux tambours, déchiré au sommet
            bord = p[-1, :-1]; cen = bord.mean(0); R = np.array([1, .8, .55, .3, 0.0])[:, None, None]; q = cen + (p[-1][None] - cen) * R; q[..., 1] += (.10 if dernier else .01) * b(q * 1.0, 2.6, 4) * (1 - R[..., 0]) * 2.2
            uv = q[..., [0, 2]] / 2.2; f.grille(q[:, ::-1], uv[:, ::-1], np.full((q.shape[0] * q.shape[1], 3), .92))
    # Le sable poussé contre le pied.
    n = 7; R, A = np.meshgrid(np.linspace(0, 1, n), a, indexing="ij"); large = 1.55 + .55 * np.cos(A - vent) + .25 * b(np.stack([np.cos(A), np.sin(A), A * 0], -1), 1.7, 3); r = .8 + (large - .8) * R; y = (.42 + .16 * np.cos(A - vent)) * (1 - R) ** 1.7 - .03 * R
    s.grille(np.stack([np.cos(A) * r, y, np.sin(A) * r], -1), np.stack([np.cos(A) * r, np.sin(A) * r], -1) / 2.2, np.ones((r.size, 3))); glb(nom, {"pierre": f, "sable": s})

def tambour(nom, graine):
    """Un tambour tombé, couché dans le sable (axe sur X)."""
    b = Bruit(graine); f = Forme(); a = np.linspace(0, 2 * PI, 57); t = np.linspace(0, 1, 13); I, A = np.meshgrid(t, a, indexing="ij"); x = (I - .5) * 1.5; c = np.stack([x, np.cos(A), np.sin(A)], -1); usure = np.clip(.5 + .8 * b(c * 1.3, 1, 3), 0, 1)
    ar = np.minimum(I, 1 - I) * 1.5; r = .86 - .05 * (1 - usure * .8) * np.maximum(np.cos(A * 18), -.3) + .08 * b(c * 2, 1, 5, .55) - .13 * np.exp(-(ar / .1) ** 2) * doux(-.2, .5, b(c * 3 + 9, 1, 3)); p = np.stack([x, np.cos(A) * r, np.sin(A) * r], -1); o = .6 + .4 * doux(-.8, .3, p[..., 1])
    f.grille(p, np.stack([A / (2 * PI) * 3, x / 2.2], -1), np.repeat(o.reshape(-1, 1), 3, 1))
    for bout, env in ((0, True), (-1, False)):
        cen = p[bout, :-1].mean(0); R = np.array([1, .7, .35, 0.0])[:, None, None]; q = cen + (p[bout][None] - cen) * R; q[..., 0] += .10 * b(q + 5, 2.2, 4) * (1 - R[..., 0]); f.grille(q, q[..., [1, 2]] / 2.2, np.full((q.shape[0] * q.shape[1], 3), .8), envers=env)
    glb(nom, {"pierre": f})

if __name__ == "__main__":
    anneau("anneau", 64, 12); tete("tete", 144, 26, [(1.0, .60, 26, .40, .050), (.80, .54, 22, .36, .046), (.58, .49, 18, .30, .042)]); tete("petite_tete", 64, 10, [(.98, .60, 12, .42, .075), (.72, .52, 9, .34, .07)])
    colonne("colonne_a", 21, 6.0); colonne("colonne_b", 34, 5.4, .015); colonne("colonne_basse", 47, 2.6); tambour("tambour", 8)

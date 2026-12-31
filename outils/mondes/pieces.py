"""Bâtit les pièces d'architecture des vues : pierres usées, colonnes, arbres géants, lames, chaîne, clocher, pont.
  SORTIE=<dossier> python3 pieces.py [nom...]   -> <dossier>/<nom>.glb (Python avec le module bpy de Blender), occlusion cuite dans la couleur des points.
Couleur des points : rouge = seconde matière, vert = ombre des creux. Pas de texture ici : Godot pose les matières scannées."""
import bpy, math, os, sys, time
import numpy as np
SORTIE = os.environ["SORTIE"]; os.makedirs(SORTIE, exist_ok=True)
T0 = time.time()

# --- bruit en volume, vectorisé
_P = np.random.default_rng(7).random((64, 64, 64)).astype("f")
def bruit(p):
    p = np.asarray(p, "f"); i = np.floor(p).astype(int); f = p - i; f = f * f * (3 - 2 * f); r = 0
    for a in (0, 1):
        for b in (0, 1):
            for c in (0, 1):
                w = (f[..., 0] if a else 1 - f[..., 0]) * (f[..., 1] if b else 1 - f[..., 1]) * (f[..., 2] if c else 1 - f[..., 2])
                r = r + w * _P[(i[..., 0] + a) % 64, (i[..., 1] + b) % 64, (i[..., 2] + c) % 64]
    return r * 2 - 1
def fbm(p, n=4):
    p = np.asarray(p, "f"); r = 0; k = 0.5
    for _ in range(n): r = r + bruit(p) * k; p = p * 2.03 + 11.3; k *= 0.5
    return r

class Tas:
    """Un tas de morceaux (points, faces, masque rouge) réunis en un seul modèle."""
    def __init__(s): s.v = []; s.f = []; s.r = []; s.n = 0
    def poser(s, v, f, rouge=0.0):
        v = np.asarray(v, "f"); f = np.asarray(f, int); s.v.append(v); s.f.append(f + s.n); s.n += len(v)
        s.r.append(np.full(len(v), rouge, "f") if np.isscalar(rouge) else np.asarray(rouge, "f"))
        return s

def tourne(v, axe, degres):
    a = math.radians(degres); c, d = math.cos(a), math.sin(a); v = np.array(v, "f"); i, j = {"x": (1, 2), "y": (2, 0), "z": (0, 1)}[axe]
    x = v[:, i] * c - v[:, j] * d; y = v[:, i] * d + v[:, j] * c; v[:, i] = x; v[:, j] = y; return v

def _gabarit(g):
    n = len(g); ids = {}; V = []; F = []
    def pt(i, j, k):
        if (i, j, k) not in ids: ids[(i, j, k)] = len(V); V.append((g[i], g[j], g[k]))
        return ids[(i, j, k)]
    m = n - 1
    for a in range(m):
        for b in range(m):
            for s in (0, m):
                q = [(a, b), (a + 1, b), (a + 1, b + 1), (a, b + 1)]
                for axe in range(3):
                    l = [pt(*((s, x, y) if axe == 0 else (y, s, x) if axe == 1 else (x, y, s))) for x, y in q]
                    F.append(l if s else l[::-1])
    return np.array(V, "f"), np.array(F)
_FIN = _gabarit([-1, -.94, -.7, -.35, 0, .35, .7, .94, 1]); _GROS = _gabarit([-1, -.9, 0, .9, 1])
_TRES = _gabarit(list(np.r_[-1, -.97, np.linspace(-.88, .88, 15), .97, 1]))
def bloc(taille, ou, arrondi=.06, usure=.03, graine=0, tour=0, gabarit=None, maille=1.3):
    V, F = gabarit or _FIN; h = np.array(taille, "f") / 2; r = min(arrondi, h.min() * .8); p = V * h
    q = np.clip(p, -(h - r), h - r); d = p - q; l = np.linalg.norm(d, axis=1, keepdims=True); d = d / np.maximum(l, 1e-6); p = q + d * r
    p = p + d * (fbm(p * maille + graine * 7.7, 4)[:, None] * usure * 2.2 - usure * .4)
    if tour: p = tourne(p, "z", tour)
    return p + np.array(ou, "f"), F

def tour(profil, segments=48, usure=0., graine=0, cannelures=0, creux=0.):
    """Profil [(rayon, z)…] tourné autour de z."""
    P = np.array(profil, "f"); m = len(P); a = np.linspace(0, 2 * math.pi, segments, endpoint=False); A, I = np.meshgrid(a, np.arange(m)); R = P[I, 0]; Z = P[I, 1]
    if cannelures: R = R * (1 - creux * (0.5 + 0.5 * np.cos(A * cannelures)) ** 2)
    v = np.stack([np.cos(A) * R, np.sin(A) * R, Z], -1).reshape(-1, 3)
    if usure: n = np.stack([np.cos(A), np.sin(A), 0 * A], -1).reshape(-1, 3); v = v + n * (fbm(v * 1.7 + graine, 4)[:, None] * usure)
    f = [(i * segments + j, i * segments + (j + 1) % segments, (i + 1) * segments + (j + 1) % segments, (i + 1) * segments + j) for i in range(m - 1) for j in range(segments)]
    return v, f
def lisser(profil, pas=.12):
    s = []
    for (r0, z0), (r1, z1) in zip(profil, profil[1:]):
        n = max(1, int(math.hypot(r1 - r0, z1 - z0) / pas)); s += [(r0 + (r1 - r0) * i / n, z0 + (z1 - z0) * i / n) for i in range(n)]
    return s + [profil[-1]]

def tube(points, rayons, segments=10):
    P = np.array(points, "f"); n = len(P); T = np.gradient(P, axis=0); T /= np.linalg.norm(T, axis=1, keepdims=True); u = np.cross(T, [0.13, 0.07, 1]); u /= np.linalg.norm(u, axis=1, keepdims=True); w = np.cross(T, u)
    a = np.linspace(0, 2 * math.pi, segments, endpoint=False); R = np.broadcast_to(np.asarray(rayons, "f"), n)
    v = (P[:, None] + (np.cos(a)[None, :, None] * u[:, None] + np.sin(a)[None, :, None] * w[:, None]) * R[:, None, None]).reshape(-1, 3)
    f = [(i * segments + j, i * segments + (j + 1) % segments, (i + 1) * segments + (j + 1) % segments, (i + 1) * segments + j) for i in range(n - 1) for j in range(segments)]
    return v, f

def sortir(nom, t, ao=True, distance=2.0, prises=48, lisse=True):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    v = np.concatenate(t.v); f = [tuple(int(i) for i in x) for g in t.f for x in g]; r = np.concatenate(t.r)
    m = bpy.data.meshes.new(nom); m.from_pydata(v.tolist(), [], f); m.update(); m.validate()
    o = bpy.data.objects.new(nom, m); bpy.context.collection.objects.link(o); bpy.context.view_layer.objects.active = o; o.select_set(True)
    bpy.ops.object.mode_set(mode="EDIT"); bpy.ops.mesh.select_all(action="SELECT"); bpy.ops.mesh.normals_make_consistent(inside=False); bpy.ops.object.mode_set(mode="OBJECT")
    if lisse: bpy.ops.object.shade_smooth_by_angle(angle=math.radians(48))
    c = m.color_attributes.new("Color", "FLOAT_COLOR", "POINT"); m.color_attributes.active_color = c; k = np.ones((len(v), 4), "f")
    if ao:
        S = bpy.context.scene; S.render.engine = "CYCLES"; S.cycles.device = "CPU"; S.cycles.samples = prises; S.render.threads_mode = "FIXED"; S.render.threads = int(os.environ.get("FILS", 6))
        w = bpy.data.worlds.new("m"); S.world = w; w.light_settings.distance = distance
        bpy.ops.object.bake(type="AO", target="VERTEX_COLORS"); c.data.foreach_get("color", k.ravel()); k = np.empty(len(v) * 4, "f"); c.data.foreach_get("color", k); k = k.reshape(-1, 4)
    s = np.stack([np.clip(r, 0, 1), 1 - k[:, 0], np.zeros(len(v)), np.ones(len(v))], -1).astype("f"); c.data.foreach_set("color", s.ravel())
    fic = "%s/%s.glb" % (SORTIE, nom)
    bpy.ops.export_scene.gltf(filepath=fic, export_format="GLB", export_vertex_color="ACTIVE", export_all_vertex_colors=False, export_materials="NONE", export_animations=False)
    print("%4d s  %-18s %7d faces  %.1f Mo  ombre moyenne %.2f" % (time.time() - T0, nom, len(m.polygons), os.path.getsize(fic) / 1e6, float(s[:, 1].mean())), flush=True)

# --- les pièces
def menhir(graine, haut, large, epais, pointe):
    rng = np.random.default_rng(graine); V, F = _TRES; p = V * np.array([large, epais, haut]) / 2; z = p[:, 2] / haut + .5
    q = np.clip(p, -np.array([large, epais, haut]) / 2 + .28, np.array([large, epais, haut]) / 2 - .28); d = p - q; p = q + d / np.maximum(np.linalg.norm(d, axis=1, keepdims=True), 1e-6) * .28
    k = (1 - pointe * z ** 1.6)[:, None]; p[:, :2] *= k; p[:, 0] += (z ** 2) * rng.uniform(-.35, .35); p[:, 2] += p[:, 0] * rng.uniform(-.5, .5) * (z > .8)
    n = p * [1, 1, .1]; n /= np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-6)
    p = p + n * (fbm(p * [1.1, 1.1, .5] + graine * 3.1, 5)[:, None] * .34 + np.abs(fbm(p * [3, 3, .8] + graine, 3))[:, None] * .10 - .05); p[:, 2] += haut / 2 - .5
    return Tas().poser(p, F)

def mur_cyclope(graine, long=16., haut=13., epais=2.4, ruine=0.):
    rng = np.random.default_rng(graine); t = Tas(); z = 0.; i = 0
    while z < haut:
        h = rng.uniform(1.15, 1.9) if z < 8 else rng.uniform(.8, 1.3); x = -long / 2 - rng.uniform(0, 1.2)
        while x < long / 2:
            l = rng.uniform(1.3, 3.6) * (1.15 if z < 4 else .9); i += 1
            if not (ruine and z > haut * (1 - ruine) * (0.7 + .5 * abs(bruit([x * .23, graine, 0.5])))):
                t.poser(*bloc((l - .012, epais + rng.uniform(-.30, .30), h - .010), (x + l / 2, rng.uniform(-.13, .13), z + h / 2), .045, .085, graine * 100 + i, rng.uniform(-1.1, 1.1), maille=1.7))
            x += l
        z += h
    return t

def colonne_egypte(brisee=False):
    t = Tas(); t.poser(*tour([(0, 0), (1.75, 0), (1.8, .1), (1.8, .45), (1.68, .6), (0, .6)], 64, .03, 3))
    p = lisser([(1.12, .6), (1.30, 1.3), (1.34, 2.2), (1.27, 5), (1.14, 8.2)], .1); v, f = tour(p, 96, .035, 5)
    a = np.arctan2(v[:, 1], v[:, 0]); z = v[:, 2]; r = np.hypot(v[:, 0], v[:, 1])
    # signes gravés en colonnes, bandes et joints des tambours
    col = np.abs(((a / (2 * math.pi) * 16) % 1) - .5) * 2; g = (np.abs(col - .97) < .05) * .02
    s = bruit(np.stack([np.floor(a / (2 * math.pi) * 64) * 5.1, np.floor(z * 5.5) * 3.7, 0 * z + 2.5], -1)); bande = (z > 2.4) & (z < 7.6) & (((z + .3) % 1.75) > .28); g += ((s > .12) & (col < .82) & bande) * .035
    g += (np.abs((z % 1.75) - .02) < .06) * .03; k = (r - g) / r; v[:, 0] *= k; v[:, 1] *= k
    if brisee: v[:, 2] = np.minimum(v[:, 2], 5.2 + bruit(np.stack([v[:, 0], v[:, 1], 0 * z], -1) * 1.3) * 1.1)
    t.poser(v, f)
    if not brisee:
        for i in range(5): t.poser(*tour([(1.16, 8.15 + i * .13), (1.22, 8.18 + i * .13), (1.22, 8.25 + i * .13), (1.16, 8.28 + i * .13)], 96, .01, i))
        c = lisser([(1.12, 8.8), (1.25, 9.3), (1.5, 9.9), (1.95, 10.5), (2.3, 10.75), (2.32, 10.9), (1.6, 10.95), (0, 10.95)], .09); v, f = tour(c, 128, .03, 9, 16, .05); t.poser(v, f)
        t.poser(*bloc((2.5, 2.5, 1.0), (0, 0, 11.4), .06, .03, 4))
    return t

def dalle_plafond():
    t = Tas(); i = 0
    for x in np.arange(-9, 9.1, 6): t.poser(*bloc((5.95, 2.4, 1.6), (x, 0, 0), .07, .05, 30 + x))
    return t

def cedre(graine, r0=2.6, haut=46., contreforts=7):
    rng = np.random.default_rng(graine); nz, na = 420, 260; z = np.r_[np.linspace(-.8, 9, 230), np.linspace(9.05, haut, nz - 230)]; a = np.linspace(0, 2 * math.pi, na, endpoint=False); A, Z = np.meshgrid(a, z)
    pieds = np.zeros_like(A)
    for _ in range(contreforts):
        c = rng.uniform(0, 2 * math.pi); l = rng.uniform(.16, .30); d = np.abs((A + .05 * np.sin(Z) - c + math.pi) % (2 * math.pi) - math.pi); pieds = np.maximum(pieds, np.exp(-(d / l) ** 2) * rng.uniform(.7, 1.3))
    base = np.exp(-np.maximum(Z, 0) / 2.1); R = r0 * (1 - Z / haut * .55) * (1 + .22 * np.exp(-np.maximum(Z, 0) / 6) + base * (.18 + .95 * pieds) + .10 * pieds * np.exp(-np.maximum(Z, 0) / 9))
    C = np.stack([np.cos(A) * r0, np.sin(A) * r0, Z], -1)
    cotes = np.abs(fbm(C * [1.5, 1.5, .10] + graine * 5, 4)); R += (.22 - cotes) * .85 * (.6 + .4 * base) + fbm(C * [.45, .45, .12] + graine, 3) * .5
    v = np.stack([np.cos(A) * R, np.sin(A) * R, Z], -1); v[..., 0] += np.sin(Z * .06 + graine) * .5 * np.maximum(Z, 0) / 10; v = v.reshape(-1, 3)
    f = [(i * na + j, i * na + (j + 1) % na, (i + 1) * na + (j + 1) % na, (i + 1) * na + j) for i in range(nz - 1) for j in range(na)]
    t = Tas().poser(v, f, np.clip((.15 - cotes).reshape(-1) * 0, 0, 1))
    for _ in range(9):  # branches mortes, hautes
        h = rng.uniform(25, haut * .92); c = rng.uniform(0, 2 * math.pi); l = rng.uniform(3, 9); s = np.linspace(0, 1, 14); dep = r0 * .7
        pts = np.stack([np.cos(c) * (dep + s * l), np.sin(c) * (dep + s * l), h - s * l * .22 + s ** 2 * l * .25 + np.sin(s * 5) * .12], -1); t.poser(*tube(pts, .34 * (1 - s) ** .8 + .03, 9))
    return t

def tronc_pont(graine=4, long=26., r0=1.7):
    n, na = 300, 160; x = np.linspace(-long / 2, long / 2, n); a = np.linspace(0, 2 * math.pi, na, endpoint=False); A, X = np.meshgrid(a, x); C = np.stack([X, np.cos(A) * r0, np.sin(A) * r0], -1)
    R = r0 * (1 - (X + long / 2) / long * .25) + (.22 - np.abs(fbm(C * [.10, 1.6, 1.6] + graine, 4))) * .6 + fbm(C * [.15, .5, .5], 3) * .4; R[0] *= .0; R[1] *= .82; R[-1] *= 0; R[-2] *= .8
    v = np.stack([X, np.cos(A) * R, np.sin(A) * R], -1).reshape(-1, 3); v[:, 2] = np.minimum(v[:, 2], r0 * .84 + .1 * fbm(v * .9, 3)) + r0 * .2
    f = [(i * na + j, i * na + (j + 1) % na, (i + 1) * na + (j + 1) % na, (i + 1) * na + j) for i in range(n - 1) for j in range(na)]
    haut = np.clip((v[:, 2] - r0 * .75) * 4, 0, 1); t = Tas().poser(v, f, haut)
    rng = np.random.default_rng(graine)
    for _ in range(7):
        c = rng.uniform(.3, 2.8); s = np.linspace(0, 1, 10); l = rng.uniform(1, 3.2); xx = rng.uniform(-9, 12)
        t.poser(*tube(np.stack([xx + s * l * .5, np.cos(c) * (r0 * .8 + s * l), np.sin(c) * (r0 * .8 + s * l) * .8 + r0 * .2], -1), .22 * (1 - s * .8), 9))
    return t

def maillon():
    t = Tas(); a = np.linspace(0, 2 * math.pi, 97); L, W, r = 1.35, .72, .27
    x = np.cos(a); y = np.sin(a); P = np.stack([np.sign(x) * np.abs(x) ** .75 * L, np.sign(y) * np.abs(y) ** .75 * W, 0 * a], -1); P = P[:-1]
    n = len(P); T = np.roll(P, -1, 0) - np.roll(P, 1, 0); T /= np.linalg.norm(T, axis=1, keepdims=True); u = np.stack([T[:, 1], -T[:, 0], 0 * T[:, 0]], -1); b = np.linspace(0, 2 * math.pi, 28, endpoint=False)
    v = (P[:, None] + (np.cos(b)[None, :, None] * u[:, None] + np.sin(b)[None, :, None] * np.array([0, 0, 1.])) * r).reshape(-1, 3); v = v + fbm(v * 2.6, 4)[:, None] * .035
    f = [(i * 28 + j, i * 28 + (j + 1) % 28, ((i + 1) % n) * 28 + (j + 1) % 28, ((i + 1) % n) * 28 + j) for i in range(n) for j in range(28)]
    return t.poser(v, f)

def sabre(courbe=.055, lame=.74, garde="ronde", manche=.27, large=.031):
    """Lame plantée : pointe en bas, à l'origine ; rouge = métal, vert calculé."""
    t = Tas(); n = 40; s = np.linspace(0, 1, n); z = s * lame; x = courbe * 4 * s * (1 - s) * .5; w = large * np.minimum(1, (s * 9) ** .6) * (.82 + .18 * s); e = .0068 * np.minimum(1, (s * 14) ** .7)
    sec = np.array([(-1, 0), (-.35, .72), (.62, 1), (1, .55), (1, -.55), (.62, -1), (-.35, -.72)])
    v = np.concatenate([np.stack([x + q[0] * w / 2, q[1] * e / 2, z], -1)[:, None] for q in sec], 1).reshape(-1, 3); k = len(sec)
    f = [(i * k + j, i * k + (j + 1) % k, (i + 1) * k + (j + 1) % k, (i + 1) * k + j) for i in range(n - 1) for j in range(k)]; t.poser(v, f, 1.)
    if garde == "ronde": p, q = tour([(.006, -.004), (.034, -.004), (.039, -.002), (.039, .002), (.034, .004), (.006, .004)], 40); p[:, 0] *= 1.0; p[:, 1] *= .92
    else: p, q = bloc((.19, .022, .018), (0, 0, 0), .006, .0, gabarit=_GROS)
    t.poser(p + [0, 0, lame], q, .55)
    p, q = tour(lisser([(.013, 0), (.0165, .01), (.0155, manche * .5), (.0165, manche * .95), (.017, manche), (.012, manche + .012), (0, manche + .013)], .006), 24); h = p[:, 2]; a = np.arctan2(p[:, 1], p[:, 0])
    tresse = np.maximum(np.abs(((a / math.pi + h * 21) % 1) - .5), np.abs(((a / math.pi - h * 21) % 1) - .5)); m = 1 + np.where((h > .02) & (h < manche * .94), (tresse > .33) * .16, 0); p[:, :2] *= m[:, None]; p[:, 1] *= .78; p[:, 0] -= courbe * .9 * h
    return t.poser(p + [0, 0, lame + .004], q, np.where(tresse > .33, 0., .25))

def naginata():
    t = sabre(.09, .55, "ronde", .02, .036); s = np.linspace(0, 1, 40); p, q = tube(np.stack([0 * s, 0 * s, .56 + s * 1.75], -1), .0155, 14); t.poser(p, q, 0.)
    for z in (.6, .7, 2.2): t.poser(*tour([(.0165, z), (.0185, z + .004), (.0185, z + .03), (.0165, z + .034)], 20), .55)
    return t

def pont(long=34., large=5.2, fleche=3.2):
    t = Tas(); rng = np.random.default_rng(5); h = lambda x: fleche * (1 - (2 * x / long) ** 2)
    n = int(long / .27); X = np.linspace(-long / 2, long / 2, n)
    for i, x in enumerate(X):
        v, f = bloc((.255, large + rng.uniform(-.1, .14), .09), (0, 0, 0), .012, .006, i, gabarit=_FIN, maille=3.); a = math.degrees(math.atan(-8 * fleche * x / long ** 2)); v = tourne(v, "y", -a); v = tourne(v, "z", rng.uniform(-.5, .5)); t.poser(v + [x, rng.uniform(-.03, .03), h(x) + rng.uniform(-.008, .008)], f)
    s = np.linspace(-long / 2, long / 2, 60)
    def poutre(y, z, l, e):
        v = []; k = 4
        for x in s: v += [(x, y - l / 2, h(x) + z - e / 2), (x, y + l / 2, h(x) + z - e / 2), (x, y + l / 2, h(x) + z + e / 2), (x, y - l / 2, h(x) + z + e / 2)]
        t.poser(v, [(i * k + j, i * k + (j + 1) % k, (i + 1) * k + (j + 1) % k, (i + 1) * k + j) for i in range(len(s) - 1) for j in range(k)])
    for c in (-1, 1):
        y = c * (large / 2 - .18); poutre(y, -.25, .3, .38); poutre(y, 1.12, .15, .13); poutre(y, .62, .07, .16); poutre(y, .2, .12, .12)
        for x in np.arange(-long / 2 + .3, long / 2, 2.4):
            t.poser(*bloc((.21, .21, 1.75), (x, y, h(x) + .6), .02, .01, x, gabarit=_FIN, maille=3.))
            t.poser(*(lambda v, f: (v + [x, y, h(x) + 1.47], f))(*tour(lisser([(.115, 0), (.12, .06), (.085, .09), (.085, .13), (.125, .2), (.13, .27), (.08, .36), (.02, .42), (0, .46)], .03), 24)), 1.)
    for x in np.arange(-12.6, 13, 4.2):
        for c in (-1, 0, 1): p, q = tour(lisser([(.21, -4), (.2, 0), (.19, h(x) - .3)], .4), 20, .02, x + c); t.poser(p + [x, c * 1.9, 0], q)
        t.poser(*bloc((.26, 4.9, .3), (x, 0, h(x) - .55), .03, .01, x))
    return t

def clocher():
    """Tour carrée d'une ville noyée : baies en arc, corniche, toit de pierre crevé."""
    t = Tas(); rng = np.random.default_rng(12); C = 6.4; H = 25.; ep = 1.1; z = 0.; i = 0
    def plein(u, z, face):
        for b, l, y0, y1 in ((0, 1.7, 0, 3.4), (-1.25, .85, 16.5, 20.6), (1.25, .85, 16.5, 20.6), (0, .45, 8, 10.5)):
            if y0 == 0 and face != 0: continue
            if abs(u - b) < l * (1 if z < y1 else math.sqrt(max(0, 1 - ((z - y1) / (l * 1.15)) ** 2))) and z > y0 and z < y1 + l * 1.15: return False
        return True
    while z < H:
        h = rng.uniform(.38, .56); large = C + (.5 if z < 1.2 or 14.8 < z < 15.6 else 0)
        for face in range(4):
            x = -large / 2 + (h * .4 if i % 2 else 0)
            while x < large / 2 - .15:
                l = min(rng.uniform(.5, 1.15), large / 2 - x); i += 1; u = x + l / 2
                casse = z > 20.5 + 4.5 * (.5 + .5 * math.sin(face * 1.9 + u * .55)) + bruit([u, face, z])
                if not casse and (plein(u, z + h / 2, face) if l < .5 else plein(x + .1, z + h / 2, face) and plein(x + l - .1, z + h / 2, face) and plein(u, z + h / 2, face)):
                    v, f = bloc((l - .02, ep, h - .02), (u, -large / 2 + ep / 2 + rng.uniform(-.035, .035), z + h / 2), .05, .02, i, gabarit=_gabarit([-1, -.92, -.3, .3, .92, 1]) if False else _MOYEN, maille=2.); t.poser(tourne(v, "z", face * 90), f)
                x += l
        z += h
    return t
_MOYEN = _gabarit([-1, -.9, -.3, .3, .9, 1])

def cloche():
    p = lisser([(0, 1.5), (.18, 1.5), (.42, 1.42), (.52, 1.2), (.56, .8), (.64, .4), (.82, .08), (.88, 0), (.84, -.02), (.76, .06), (.58, .45), (.5, .8), (.4, 1.3), (0, 1.36)], .05); t = Tas().poser(*tour(p, 72, .008))
    t.poser(*tube([(0, 0, 1.2), (0, 0, .6), (.02, 0, .1)], .05)); t.poser(*tour(lisser([(0, -.16), (.13, -.08), (.13, .06), (0, .14)], .03), 20)); return t

def maison(graine, long=9., prof=6., haut=5.6):
    """Maison de pierre éventrée : quatre murs, portes et fenêtres, haut mangé par la mer."""
    t = Tas(); rng = np.random.default_rng(graine); i = 0; trous = [(rng.uniform(-long / 2 + 1.4, long / 2 - 1.4), rng.uniform(.5, .75), 0 if k == 0 else 1.3 + 0 * k, 2.3) for k in range(3)]
    for face, (L, D) in enumerate(((long, prof), (prof, long), (long, prof), (prof, long))):
        z = 0.
        while z < haut * 1.5:
            h = rng.uniform(.26, .5); x = -L / 2
            while x < L / 2 - .1:
                l = min(rng.uniform(.35, .95), L / 2 - x); u = x + l / 2; i += 1; zc = z + h / 2
                top = haut * (.62 + .5 * bruit([u * .35 + graine, face * 3.3, graine])) + (max(0, (prof / 2 - abs(u)) * .9) if face % 2 else 0)
                trou = any(abs(u - b) < w + l * .2 and b0 < zc < b1 for b, w, b0, b1 in trous) if face % 2 == 0 else False
                if zc < top and not trou: v, f = bloc((l - .015, .75, h - .015), (u, -D / 2 + .37 + rng.uniform(-.05, .05), zc), .06, .03, i, rng.uniform(-1.5, 1.5), gabarit=_MOYEN, maille=2.); t.poser(tourne(v, "z", face * 90), f)
                x += l
            z += h
    for _ in range(26):  # pierres tombées
        s = rng.uniform(.25, .75, 3); t.poser(*(lambda v, f: (tourne(v, "x", rng.uniform(-40, 40)) , f))(*bloc(s, (0, 0, 0), .08, .04, i + _, rng.uniform(0, 90), gabarit=_MOYEN)))
        t.v[-1] += np.array([rng.uniform(-long * .7, long * .7), rng.choice([-1, 1]) * rng.uniform(prof / 2, prof * .85), .1], "f")
    return t

def miroir():
    t = Tas(); v, f = tour(lisser([(0, -.03), (.72, -.03), (.8, -.045), (.86, 0), (.8, .045), (.72, .03), (0, .03)], .04), 72); v = tourne(v, "x", 90); t.poser(v + [0, 0, 2.05], f, 1.)
    t.poser(*tour(lisser([(0, 0), (.55, 0), (.55, .08), (.3, .14), (.08, .3), (.065, .6), (.08, 1.05), (.12, 1.15), (.04, 1.2)], .04), 32)); return t

def sarcophage():
    t = Tas(); t.poser(*bloc((3.0, 1.5, 1.15), (0, 0, .57), .05, .02, 1, gabarit=_TRES)); v, f = bloc((3.1, 1.6, .5), (0, 0, 0), .12, .03, 2, gabarit=_TRES); v[:, 2] += np.where(v[:, 2] > 0, .18 * np.cos(v[:, 1] * 1.7), 0); v = tourne(v, "z", 9); v = tourne(v, "x", 5); t.poser(v + [.15, .22, 1.42], f)
    return t

def rempart(long=60., haut=17.):
    """La digue d'Ys : grand appareil, contreforts, une porte haute au milieu."""
    t = Tas(); rng = np.random.default_rng(3); z = 0.; i = 0
    while z < haut:
        h = rng.uniform(.9, 1.4); x = -long / 2
        while x < long / 2:
            l = rng.uniform(1.4, 3.4); u = x + l / 2; i += 1; arc = 3.6 * math.sqrt(max(0, 1 - (max(0, z + h / 2 - 8) / 4.2) ** 2)) if z + h / 2 < 12.2 else 0
            if abs(u) > arc + l * .25: t.poser(*bloc((l - .02, 4 + (1.4 if (abs(u) + 3) % 11 < 2.6 else 0), h - .02), (u, 0, z + h / 2), .12, .06, i, gabarit=_MOYEN))
            x += l
        z += h
    return t
def porte_bronze():
    t = Tas(); t.poser(*bloc((3.5, .3, 11.6), (1.75, 0, 5.8), .04, .02, 1, gabarit=_TRES), 1.)
    for z in np.arange(.8, 11.5, 1.55):
        t.poser(*bloc((3.5, .16, .26), (1.75, -.2, z), .03, .01, z, gabarit=_MOYEN), 1.)
        for x in np.arange(.35, 3.4, .56): v, f = tour([(.11, 0), (.1, .05), (.06, .09), (0, .1)], 14); t.poser(tourne(v, "x", 90) + [x, -.28, z], f, 1.)
    return t

def drakkar(long=21., large=4.6, creux=2.1, bordages=9):
    """Coque à clins ouverte, étrave et étambot relevés, membrures, mât rompu, bancs."""
    t = Tas(); n = 72; u = np.linspace(-1, 1, n); demi = large / 2 * np.power(np.clip(1 - np.abs(u) ** 2.6, 0, 1), .72); quille = .0 + 3.3 * np.abs(u) ** 7 + .35 * np.abs(u) ** 2; livet = creux + 2.9 * np.abs(u) ** 5 + .5 * u * u
    X = u * long / 2
    for c in (-1, 1):
        for b in range(bordages):
            a0, a1 = b / bordages, (b + 1.12) / bordages; L = []
            for a, d in ((a0, .055), (a1, .0), (a1, -.035), (a0, .02)):
                k = np.minimum(a, 1.); y = demi * np.sin(k * math.pi / 2) ** .75 + d * np.minimum(1, demi * 3); z = quille + (livet - quille) * k ** 1.55; L.append(np.stack([X, c * (y + .02), z], -1))
            v = np.stack(L, 1).reshape(-1, 3); v += fbm(v * [.6, 2, 2] + b, 3)[:, None] * .035
            trou = (b in (3, 4, 5)) and c == 1; f = [(i * 4 + j, i * 4 + (j + 1) % 4, (i + 1) * 4 + (j + 1) % 4, (i + 1) * 4 + j) for i in range(n - 1) for j in range(4) if not (trou and 44 <= i <= 50 + (b % 2) * 2)]
            t.poser(v, f)
    for s in (-1, 1):  # étrave et étambot : une crosse qui remonte et s'enroule
        w = np.linspace(.72, .995, 16); px = list(w * long / 2); pz = list(3.3 * w ** 7 + .35 * w ** 2 - .02); ang = math.atan2(pz[-1] - pz[-2], px[-1] - px[-2]); d = .07
        for i in range(74):  # la quille continue, se redresse, puis s'enroule vers l'intérieur
            c = i * d; ang += d * (.24 if c < 2.5 else 1 / max(.17, .62 - (c - 2.5) * .2)); px.append(px[-1] + math.cos(ang) * d); pz.append(pz[-1] + math.sin(ang) * d)
        k = np.linspace(0, 1, len(px)); t.poser(*tube(np.stack([s * np.array(px), 0 * k, np.array(pz)], -1), .17 + .05 * np.sin(k * math.pi) - .10 * k ** 2, 10))
    p = np.stack([X * .985, 0 * X, quille - .08], -1); t.poser(*tube(p, .15, 8))
    for x in np.arange(-7.6, 7.7, 1.05):
        i = int((x / (long / 2) + 1) / 2 * (n - 1)); a = np.linspace(-1, 1, 25); k = np.abs(a); y = np.sign(a) * demi[i] * np.sin(k * math.pi / 2) ** .75 * .95; z = quille[i] + (livet[i] - quille[i]) * k ** 1.55 + .07; t.poser(*tube(np.stack([0 * a + x, y, z], -1), .07, 6))
        if int(x * 7) % 3: t.poser(*bloc((.28, demi[i] * 1.75, .07), (x + .4, 0, quille[i] + 1.02), .015, .008, x, gabarit=_GROS))
    m, f = tour(lisser([(.21, .4), (.2, 2.6), (.18, 4.6)], .25), 14, .02, 5); haut = m[:, 2] > 4.3; m[haut, 2] += bruit(np.stack([m[haut, 0] * 9, m[haut, 1] * 9, 0 * m[haut, 0]], -1)) * .55; t.poser(m, f)
    t.poser(*tube([(.6, -3.4, 1.5), (.2, 0, 2.35), (-.3, 4.6, 3.05)], .11, 8))
    return t

def menhir_jeu(*a):
    global _TRES
    garde = _TRES; _TRES = _gabarit(list(np.r_[-1, -.95, np.linspace(-.8, .8, 9), .95, 1])); t = menhir(*a); _TRES = garde; return t
def maillon_jeu():
    t = Tas(); a = np.linspace(0, 2 * math.pi, 29)[:-1]; x, y = np.cos(a), np.sin(a); P = np.stack([np.sign(x) * np.abs(x) ** .75 * 1.35, np.sign(y) * np.abs(y) ** .75 * .72, 0 * a], -1); n = len(P); T = np.roll(P, -1, 0) - np.roll(P, 1, 0); T /= np.linalg.norm(T, axis=1, keepdims=True); u = np.stack([T[:, 1], -T[:, 0], 0 * x], -1); b = np.linspace(0, 2 * math.pi, 9)[:-1]; k = len(b)
    v = (P[:, None] + (np.cos(b)[None, :, None] * u[:, None] + np.sin(b)[None, :, None] * np.array([0, 0, 1.])) * .27).reshape(-1, 3); v = v + fbm(v * 2.6, 3)[:, None] * .05
    return t.poser(v, [(i * k + j, i * k + (j + 1) % k, ((i + 1) % n) * k + (j + 1) % k, ((i + 1) % n) * k + j) for i in range(n) for j in range(k)])
def stalactites(graine=1):
    """Un rideau de glace : colonnes serrées qui s'effilent, pour les cascades gelées."""
    t = Tas(); rng = np.random.default_rng(graine)
    for i in range(46):
        x = rng.uniform(-3, 3); r = rng.uniform(.16, .5); l = rng.uniform(4, 9.5) * (1 - abs(x) / 5.5); z = np.linspace(0, 1, 12); w = r * (1 - z) ** .55 * (1 + .25 * np.sin(z * 17 + i)) + .02
        p = np.stack([x + np.sin(z * 3 + i) * .06, rng.uniform(-.4, .5) + .5 * np.sin(z * 1.5), 9 - z * l], -1); t.poser(*tube(p, w, 7))
    return t

def linceul(graine=2, na=176, nz=150):
    """Un mort assis, tête basse, sous un manteau à capuche raidi par le gel ; le visage est un trou noir."""
    A, U = np.meshgrid(np.linspace(0, 2 * math.pi, na, endpoint=False), np.linspace(0, 1, nz)); front = np.cos(A)  # l'avant est +x
    Z = 1.22 * U ** .92; g = lambda c, l: np.exp(-((Z - c) / l) ** 2)
    RX = np.interp(Z, [0, .10, .30, .50, .72, .82, .90, 1.0, 1.10, 1.18, 1.22], [.56, .52, .42, .31, .24, .19, .155, .16, .145, .085, .0]); RY = np.interp(Z, [0, .10, .30, .50, .72, .80, .88, 1.0, 1.10, 1.18, 1.22], [.50, .46, .38, .32, .31, .22, .145, .145, .13, .08, .0])
    genoux = .20 * np.maximum(0, np.cos(A - .55)) ** 6 * g(.34, .13) + .20 * np.maximum(0, np.cos(A + .55)) ** 6 * g(.36, .13)
    plis = (np.cos(A * 11 + 2.1 * np.sin(Z * 5) + 1.3 * np.sin(A * 3)) * .5 + np.cos(A * 19 + 3 * np.sin(Z * 4 + 1)) * .3) * .040 * np.clip(1.25 - Z * 1.15, .10, 1)
    cx = .03 + .15 * np.clip((Z - .55) / .6, 0, 1) ** 1.3
    trou = np.clip((np.maximum(0, front) - .74) / .16, 0, 1) * np.clip((Z - .86) / .035, 0, 1) * np.clip((1.12 - Z) / .035, 0, 1)
    k = 1 + genoux / np.maximum(RX, .05) + plis / np.maximum(RX, .08); X = cx + front * RX * k * (1 - .78 * trou); Y = np.sin(A) * RY * k * (1 - .55 * trou); v = np.stack([X, Y, Z - .02], -1).reshape(-1, 3); v += fbm(v * 9 + graine, 3)[:, None] * .010
    f = [(i * na + j, i * na + (j + 1) % na, (i + 1) * na + (j + 1) % na, (i + 1) * na + j) for i in range(nz - 1) for j in range(na)]
    return Tas().poser(v, f)

PIECES = {
    "linceul": lambda: sortir("linceul", linceul(), distance=.25),
    "linceul-jeu": lambda: sortir("linceul-jeu", linceul(2, 92, 72), distance=.25),
    "drakkar": lambda: sortir("drakkar", drakkar(), distance=.8), "rideau": lambda: sortir("rideau", stalactites(), distance=.6), "maillon-jeu": lambda: sortir("maillon-jeu", maillon_jeu(), distance=.6),
    "menhir-jeu-1": lambda: sortir("menhir-jeu-1", menhir_jeu(1, 5.6, 2.0, 1.7, .06)), "menhir-jeu-2": lambda: sortir("menhir-jeu-2", menhir_jeu(2, 5.5, 2.0, 1.75, .04)), "menhir-jeu-3": lambda: sortir("menhir-jeu-3", menhir_jeu(5, 5.7, 2.0, 1.7, .08)),
    "menhir-1": lambda: sortir("menhir-1", menhir(1, 5.6, 2.0, 1.5, .28)), "menhir-2": lambda: sortir("menhir-2", menhir(2, 5.4, 2.1, 1.3, .18)), "menhir-3": lambda: sortir("menhir-3", menhir(5, 5.8, 1.9, 1.6, .36)),
    "mur-cyclope-1": lambda: sortir("mur-cyclope-1", mur_cyclope(1), distance=1.), "mur-cyclope-2": lambda: sortir("mur-cyclope-2", mur_cyclope(2), distance=1.), "mur-cyclope-3": lambda: sortir("mur-cyclope-3", mur_cyclope(3, ruine=.55), distance=1.),
    "colonne-egypte": lambda: sortir("colonne-egypte", colonne_egypte(), distance=.8), "colonne-brisee": lambda: sortir("colonne-brisee", colonne_egypte(True), distance=.8), "plafond": lambda: sortir("plafond", dalle_plafond(), distance=1.),
    "cedre-1": lambda: sortir("cedre-1", cedre(1), distance=2.5), "cedre-2": lambda: sortir("cedre-2", cedre(2, 3.3, 52, 9), distance=2.5), "cedre-3": lambda: sortir("cedre-3", cedre(3, 2.1, 42, 6), distance=2.5), "tronc-pont": lambda: sortir("tronc-pont", tronc_pont(), distance=1.5),
    "maillon": lambda: sortir("maillon", maillon(), distance=.6), "sabre-1": lambda: sortir("sabre-1", sabre(), distance=.02), "sabre-2": lambda: sortir("sabre-2", sabre(.085, .86, "ronde", .3, .034), distance=.02), "sabre-3": lambda: sortir("sabre-3", sabre(.02, .62, "ronde", .2, .03), distance=.02), "naginata": lambda: sortir("naginata", naginata(), distance=.02),
    "pont": lambda: sortir("pont", pont(), distance=.7), "clocher": lambda: sortir("clocher", clocher(), distance=1.), "cloche": lambda: sortir("cloche", cloche(), distance=.4),
    "maison-1": lambda: sortir("maison-1", maison(1), distance=1.), "maison-2": lambda: sortir("maison-2", maison(2, 11, 7, 7), distance=1.), "maison-3": lambda: sortir("maison-3", maison(3, 7, 5.5, 8), distance=1.),
    "miroir": lambda: sortir("miroir", miroir(), distance=.3), "sarcophage": lambda: sortir("sarcophage", sarcophage(), distance=.6), "rempart": lambda: sortir("rempart", rempart(), distance=1.5), "porte-bronze": lambda: sortir("porte-bronze", porte_bronze(), distance=.4),
}
for n in sys.argv[1:] or PIECES: PIECES[n]()

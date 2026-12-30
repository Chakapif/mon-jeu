"""Les petites choses brisées au bord du chemin : lances plantées, clôtures, charrette, gibet, palissade. Des blocs de bois
et de fer ; leurs matières sont celles du château (fiches .import). Lancer : python3 fabriquer.py <dossier de sortie>"""
import json, math, struct, sys
import numpy as np
H = np.random.default_rng(6)
FACES = [(0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3)]
def tourne(rx=0, ry=0, rz=0):
    cx, sx, cy, sy, cz, sz = math.cos(rx), math.sin(rx), math.cos(ry), math.sin(ry), math.cos(rz), math.sin(rz)
    return np.array([[cy, 0, sy], [0, 1, 0], [-sy, 0, cy]]) @ np.array([[1, 0, 0], [0, cx, -sx], [0, sx, cx]]) @ np.array([[cz, -sz, 0], [sz, cz, 0], [0, 0, 1]])
def pave(d, jeu=0.):
    x = np.array([[a, b, c] for a in (-1, 1) for b in (-1, 1) for c in (-1, 1)]) * np.array(d) / 2 + (H.normal(0, jeu, (8, 3)) if jeu else 0)
    return np.array([[x[q[i]] for i in k] for q in FACES for k in ((0, 1, 2), (0, 2, 3))])
class Objet:
    def __init__(s): s.t = {}
    def met(s, mat, tri, R=np.eye(3), p=(0, 0, 0)): s.t.setdefault(mat, []).append(tri @ R.T + np.array(p, float))
    def bloc(s, mat, d, p, jeu=.012, **r): s.met(mat, pave(d, jeu), tourne(**r), p)
    def rond(s, mat, r0, r1, h, p, n=7, **r):  # un tronc ou une hampe, du bas (r0) au haut (r1)
        a = np.arange(n) * math.tau / n; b = np.c_[np.cos(a) * r0, 0 * a, np.sin(a) * r0]; c = np.c_[np.cos(a) * r1, 0 * a + h, np.sin(a) * r1]; t = []
        for i in range(n): j = (i + 1) % n; t += [[b[i], c[i], c[j]], [b[i], c[j], b[j]], [c[i], [0, h, 0], c[j]], [b[i], b[j], [0, 0, 0]]]
        s.met(mat, np.array(t, float), tourne(**r), p)
    def ecrire(s, f):
        bn = b''; vues, acc, prim = [], [], []
        for k, (mat, l) in enumerate(s.t.items()):
            v = np.concatenate(l); n = np.cross(v[:, 1] - v[:, 0], v[:, 2] - v[:, 0]); n /= np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-9); q = np.repeat(abs(n).argmax(1), 3); P = v.reshape(-1, 3); uv = np.where((q == 0)[:, None], P[:, [2, 1]], np.where((q == 1)[:, None], P[:, [0, 2]], P[:, [0, 1]])) / 2
            for x, ty in ((P, 'VEC3'), (np.repeat(n, 3, 0), 'VEC3'), (uv, 'VEC2')):
                d = x.astype('<f4').tobytes(); vues.append(dict(buffer=0, byteOffset=len(bn), byteLength=len(d), target=34962)); acc.append(dict(bufferView=len(vues) - 1, componentType=5126, count=len(x), type=ty, **({'min': x.min(0).tolist(), 'max': x.max(0).tolist()} if x is P else {}))); bn += d
            prim.append(dict(attributes=dict(POSITION=3 * k, NORMAL=3 * k + 1, TEXCOORD_0=3 * k + 2), material=k))
        j = json.dumps(dict(asset=dict(version='2.0', generator='outils/bris/fabriquer.py'), scene=0, scenes=[dict(nodes=[0])], nodes=[dict(mesh=0, name='Bris')], meshes=[dict(name='Bris', primitives=prim)], materials=[dict(name=m) for m in s.t], accessors=acc, bufferViews=vues, buffers=[dict(byteLength=len(bn))]), separators=(',', ':')).encode(); j += b' ' * (-len(j) % 4)
        open(f, 'wb').write(struct.pack('<III', 0x46546C67, 2, 28 + len(j) + len(bn)) + struct.pack('<II', len(j), 0x4E4F534A) + j + struct.pack('<II', len(bn), 0x004E4942) + bn); print(f.split('/')[-1], sum(len(np.concatenate(l)) for l in s.t.values()), 'triangles')
S = sys.argv[1] + '/'
o = Objet(); o.rond('bois', .022, .018, 2.1, (0, -.25, 0), 6); o.rond('acier', .035, .004, .28, (0, 1.85, 0), 4); o.ecrire(S + 'lance.glb')
o = Objet(); o.rond('bois', .022, .022, 1.0, (0, -.2, 0), 6); o.rond('bois', .021, .016, .95, (.03, .78, 0), 6, rz=-2.0); o.rond('acier', .034, .004, .26, (.89, .385, 0), 4, rz=-2.0); o.ecrire(S + 'lance_brisee.glb')
def cloture(o, trous):
    for i in range(5): o.rond('bois', .075, .06, 1.25 - .3 * (i in trous), (i * 1.7 - 3.4, -.25, 0), 6, rz=H.normal(0, .09) + .5 * (i in trous), rx=H.normal(0, .08))
    for i in range(4):
        for y in (.45, .85):
            if i in trous: o.bloc('bois', (1.7, .1, .045), (i * 1.7 - 2.5, .16 if y < .6 else .3, .25), rz=.25 if y < .6 else -.3, ry=.2)
            else: o.bloc('bois', (1.85, .11, .045), (i * 1.7 - 2.55, y, .06), rz=H.normal(0, .035))
o = Objet(); cloture(o, (2,)); o.ecrire(S + 'cloture.glb')
o = Objet(); cloture(o, (0, 1, 3)); o.ecrire(S + 'cloture_brisee.glb')
def roue(o, p, R, manque=()):
    for i in range(12):
        if i in manque: continue
        a = i * math.tau / 12; q = np.array([math.cos(a) * .5, math.sin(a) * .5, 0]); o.met('bois', pave((.09, .28, .08)), R @ tourne(rz=a), R @ q + p)
        if i % 2 == 0: o.met('bois', pave((.46, .05, .05)), R @ tourne(rz=a), R @ (q * .5) + p)
o = Objet(); R = tourne(rz=.2, rx=.1)
for i in range(6): o.bloc('bois', (2.4 - .5 * (i == 4), .05, .2), R @ np.array((-.1 * (i == 4), .55, i * .22 - .55)), rz=.2 + H.normal(0, .02), rx=.1)
for z in (-.62, .62): o.bloc('bois', (2.5, .09, .08), R @ np.array((0, .5, z)), rz=.2, rx=.1); o.bloc('bois', (1.5, .28, .04), R @ np.array((-.4, .76, z)), rz=.2 + .1 * (z > 0), rx=.1)
o.rond('bois', .05, .04, 1.9, (1.0, .62, .45), 6, rz=-1.75); o.rond('bois', .05, .04, 1.1, (1.0, .62, -.45), 6, rz=-2.0)
roue(o, np.array((-.35, .5, .82)), tourne(rx=.1, rz=.2)); roue(o, np.array((-1.5, .06, -1.35)), tourne(rx=1.5, ry=.4), (2, 3, 7)); o.ecrire(S + 'charrette_brisee.glb')
o = Objet(); o.rond('bois', .13, .11, 4.4, (0, -.4, 0), 8, rz=.02); o.bloc('bois', (2.2, .17, .17), (.85, 3.85, 0), rz=-.02); o.bloc('bois', (1.2, .12, .12), (.45, 3.42, 0), rz=.8); o.rond('acier', .012, .012, 1.3, (1.75, 2.5, 0), 4)
for y in (2.45, 1.95, 1.45):
    for i in range(8): a = i * math.tau / 8; o.bloc('acier', (.27, .035, .02), (1.75 + math.cos(a) * .32, y, math.sin(a) * .32), 0, ry=math.pi / 2 - a)
for i in range(6): a = i * math.tau / 6; o.bloc('acier', (.025, 1.05, .025), (1.75 + math.cos(a) * .32, 1.95, math.sin(a) * .32), 0)
o.ecrire(S + 'gibet.glb')
o = Objet()
for i in range(9):
    h = 2.5 + H.normal(0, .18) - 1.2 * (i in (5, 6)); o.rond('bois', .15, .13, h, (i * .29 - 1.2, -.4, 0), 7, rx=H.normal(0, .05) + .35 * (i in (7, 8)))
    if i < 5: o.rond('bois', .13, .01, .35, (i * .29 - 1.2, h - .4, 0), 7)
o.ecrire(S + 'palissade.glb')
# La ferme brûlée : un soubassement de pierre, des poteaux noircis, un toit tombé, la cheminée debout. 9 m sur 6.
o = Objet()
def assise(o, x0, z0, x1, z1, hauts):
    n = len(hauts); dx, dz = (x1 - x0) / n, (z1 - z0) / n; L = math.hypot(dx, dz); a = -math.atan2(dz, dx)
    for i, h in enumerate(hauts):
        for k in range(int(h / .3)): o.bloc('pierre', (L * 1.02, .31, .48 + H.normal(0, .02)), (x0 + dx * (i + .5 + .25 * (k % 2)), k * .3 + .02, z0 + dz * (i + .5 + .25 * (k % 2))), .03, ry=a)
assise(o, -4.5, -3, 4.5, -3, (1.2, .9, .9, .6, .3, .6, .9, 1.2)); assise(o, -4.5, 3, 4.5, 3, (.9, .6, .3, 0, 0, .3, .6, .9)); assise(o, -4.5, -3, -4.5, 3, (1.2, 1.5, 1.8, 1.5, .9)); assise(o, 4.5, -3, 4.5, 3, (1.2, .9, .6, .3, .6))
for x, z, h, p in ((-4.5, -3, 3.1, .03), (-4.5, 3, 2.7, -.06), (4.5, -3, 2.9, .05), (4.5, 3, 1.5, .1), (0, -3, 2.6, -.04), (-1.6, 3, 1.9, .12)): o.rond('bois_brule', .13, .06, h, (x, 0, z), 7, rz=p, rx=H.normal(0, .05))
o.bloc('bois_brule', (4.6, .17, .17), (-2.25, 2.62, -3), rz=-.06)
for x, z, l, ry, rz in ((-1.5, .4, 5.2, .5, .42), (1.4, -.6, 4.6, -.7, .36), (2.4, 1.2, 4.0, 1.3, .2), (-.4, -1.4, 4.4, 2.6, .3), (.6, 1.6, 3.4, .1, .1)): o.bloc('bois_brule', (l, .16, .16), (x, abs(math.sin(rz)) * l / 2 + .08, z), .03, ry=ry, rz=rz)
for i in range(16): o.bloc('bois_brule', (H.uniform(.6, 1.9), .04, .16), (H.uniform(-3.6, 3.6), .06 + H.uniform(0, .12), H.uniform(-2.3, 2.3)), .01, ry=H.uniform(0, 3), rz=H.normal(0, .08))
for k in range(15): e = 1.5 - .055 * k; o.bloc('pierre', (e, .31, e * .8), (-3.3 + H.normal(0, .02), .15 + k * .3, 0), .035, ry=H.normal(0, .03))
o.ecrire(S + 'ferme_brulee.glb')
# Le puits : une margelle de pierres, deux poteaux, le treuil et un bout de toit.
o = Objet()
for k in range(3):
    for i in range(12): a = (i + .5 * (k % 2)) * math.tau / 12; o.bloc('pierre', (.47, .3, .3), (math.cos(a) * .82, k * .3 + .02, math.sin(a) * .82), .02, ry=math.pi / 2 - a)
for x in (-1.0, 1.0): o.rond('bois', .09, .08, 2.6, (x, -.3, 0), 7, rz=H.normal(0, .03))
o.rond('bois', .09, .09, 2.2, (1.1, 1.45, 0), 8, rz=math.pi / 2); o.bloc('bois', (2.5, .1, .1), (0, 2.28, 0))
for i in range(7): o.bloc('bois', (.3, .04, 1.05), (i * .34 - 1.05, 2.06, .42), rx=.55); i in (1, 4, 5) or o.bloc('bois', (.3, .04, 1.05), (i * .34 - 1.05, 2.06, -.42), rx=-.55)
o.ecrire(S + 'puits.glb')

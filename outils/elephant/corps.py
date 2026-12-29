"""Le corps de l'éléphant : celui de 0 A.D., arrondi, puis sculpté (plis, anneaux de la trompe, ongles).

Rend deux maillages au même endroit : « Elephant », celui du jeu, et « Fin », le détaillé,
dont le relief et la couleur sont cuits sur le premier.
"""
import bpy, bmesh, math, numpy as np
from mathutils import Vector
from lire_dae import lire

G = 'Elephantidae_'
ECH = np.array([0.58, 0.56, 0.509])      # un peu plus trapu : une bête de guerre
DEP = np.array([0.0, 0.35, 0.0])

def bruit3(p, graine=0):
    """Bruit de Perlin, de -1 à 1 environ, pour un tableau de points."""
    p = np.asarray(p, float) + graine * 17.31
    i = np.floor(p).astype(np.int64)
    f = p - i
    u = f * f * f * (f * (f * 6 - 15) + 10)
    def grad(dx, dy, dz):
        h = ((i[:, 0] + dx) * 73856093) ^ ((i[:, 1] + dy) * 19349663) ^ ((i[:, 2] + dz) * 83492791)
        h = (h ^ (h >> 13)) * 1274126177
        h = (h ^ (h >> 16)) & 0xffffffff
        a = (h & 0xffff) / 65536 * 2 * np.pi
        z = ((h >> 16) & 0xffff) / 32768 - 1
        r = np.sqrt(np.maximum(1 - z * z, 0))
        return (r * np.cos(a)) * (f[:, 0] - dx) + (r * np.sin(a)) * (f[:, 1] - dy) + z * (f[:, 2] - dz)
    def m(a, b, t):
        return a + (b - a) * t
    return 1.5 * m(m(m(grad(0, 0, 0), grad(1, 0, 0), u[:, 0]), m(grad(0, 1, 0), grad(1, 1, 0), u[:, 0]), u[:, 1]),
                   m(m(grad(0, 0, 1), grad(1, 0, 1), u[:, 0]), m(grad(0, 1, 1), grad(1, 1, 1), u[:, 0]), u[:, 1]), u[:, 2])

def doux(x, a, b):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)

def pli(p, large, graine=0, tord=0.35):
    """1 au fond d'un pli, 0 ailleurs : là où un bruit passe par zéro."""
    q = p + tord * np.c_[bruit3(p * 0.6, graine + 5), bruit3(p * 0.6, graine + 6), bruit3(p * 0.6, graine + 7)]
    n = bruit3(q, graine)
    return np.exp(-(n / large) ** 2)

def lire_corps(source):
    P, T, UV, W, os_ = lire(source)
    P = P * ECH + DEP
    os_ = {a[len(G):]: v * ECH + DEP for a, v in os_.items()}
    m = UV.mean(1)
    ivoire = (m[:, 0] > .83) & (m[:, 0] < .91) & (m[:, 1] > .06) & (m[:, 1] < .36)   # ses défenses : les nôtres les remplacent
    T, UV = T[~ivoire], UV[~ivoire]
    print('CAGE', len(P), 'points', len(T), 'faces', ivoire.sum(), 'faces de défense ôtées')
    return P, T, UV, W, os_

ZONES = {'trompe': 'Trunk_', 'oreille': 'Ear_', 'tete': ('Head', 'Maxila'), 'queue': 'Tail_', 'avant': ('Arm_', 'Forearm_', 'Hand_'), 'arriere': ('Leg_', 'Shin_', 'Foot_', 'Thigh_')}

def cage(source):
    P, T, UV, W, os_ = lire_corps(source)
    me = bpy.data.meshes.new('Cage')
    me.from_pydata(P.tolist(), [], T.tolist())
    uv = me.uv_layers.new(name='Photo')
    uv.data.foreach_set('uv', UV.reshape(-1))
    noms = sorted({a for w in W for a in w})
    ob = bpy.data.objects.new('Cage', me)
    bpy.context.scene.collection.objects.link(ob)
    for a in noms:
        g = ob.vertex_groups.new(name=a[len(G):])
        for i, w in enumerate(W):
            if w.get(a, 0) > 0.001:
                g.add([i], w[a], 'REPLACE')
    for z, prefixes in ZONES.items():
        at = me.attributes.new(z, 'FLOAT', 'POINT')
        at.data.foreach_set('value', [min(1.0, sum(v for a, v in w.items() if a[len(G):].startswith(prefixes))) for w in W])
    b = bmesh.new()
    b.from_mesh(me)
    bmesh.ops.delete(b, geom=[v for v in b.verts if not v.link_faces], context='VERTS')
    bmesh.ops.remove_doubles(b, verts=b.verts, dist=0.004)
    bmesh.ops.holes_fill(b, edges=[e for e in b.edges if e.is_boundary], sides=12)
    bmesh.ops.join_triangles(b, faces=b.faces, cmp_seam=False, cmp_sharp=False, cmp_uvs=True, cmp_vcols=False, cmp_materials=False,
                             angle_face_threshold=math.radians(45), angle_shape_threshold=math.radians(50))
    bmesh.ops.recalc_face_normals(b, faces=b.faces)
    print('QUADS', sum(len(f.verts) == 4 for f in b.faces), 'TRIANGLES', sum(len(f.verts) == 3 for f in b.faces), 'BORDS', sum(e.is_boundary for e in b.edges))
    b.to_mesh(me)
    b.free()
    # L'arrondi creuse : la cage est gonflée d'autant.
    n = len(me.vertices)
    but = np.zeros(n * 3); me.vertices.foreach_get('co', but); but = but.reshape(-1, 3)
    mod = ob.modifiers.new('s', 'SUBSURF')
    mod.levels = mod.render_levels = 2
    c = but.copy()
    for _ in range(5):
        dg = bpy.context.evaluated_depsgraph_get()
        q = np.zeros(len(ob.evaluated_get(dg).data.vertices) * 3)
        ob.evaluated_get(dg).data.vertices.foreach_get('co', q)
        c += (but - q.reshape(-1, 3)[:n]) * 0.6
        me.vertices.foreach_set('co', c.reshape(-1))
        me.update()
    return ob, os_

def arrondi(ob, niveau, nom):
    ob.modifiers['s'].levels = niveau
    e = ob.evaluated_get(bpy.context.evaluated_depsgraph_get())
    me = bpy.data.meshes.new_from_object(e, preserve_all_data_layers=True, depsgraph=bpy.context.evaluated_depsgraph_get())
    o = bpy.data.objects.new(nom, me)
    bpy.context.scene.collection.objects.link(o)
    for g in ob.vertex_groups:
        o.vertex_groups.new(name=g.name)
    me.polygons.foreach_set('use_smooth', [True] * len(me.polygons))
    return o

def lire_points(me):
    p, n = np.zeros(len(me.vertices) * 3), np.zeros(len(me.vertices) * 3)
    me.vertices.foreach_get('co', p)
    me.vertex_normals.foreach_get('vector', n)
    z = {}
    for k in ZONES:
        a = np.zeros(len(me.vertices)); me.attributes[k].data.foreach_get('value', a); z[k] = np.clip(a, 0, 1)
    return p.reshape(-1, 3), n.reshape(-1, 3), z

def boule(p, c, r):
    """1 au centre, 0 au bord ; des deux côtés du corps."""
    q = np.c_[np.abs(p[:, 0]), p[:, 1], p[:, 2]]
    d = np.sqrt((((q - np.array(c)) / np.array(r)) ** 2).sum(1))
    return 1 - doux(d, 0, 1)

def silhouette(p, n, z, os_, oeil):
    """Ce qui change le contour : pareil sur les deux maillages."""
    q = p.copy()
    t = os_['Head']
    # Deux bosses sur le crâne, la tempe creuse, l'arcade au-dessus de l'œil.
    q += n * (0.06 * boule(p, (0.24, t[1] - 0.25, 4.05), (0.3, 0.42, 0.4)))[:, None]
    q -= n * (0.05 * boule(p, (oeil[0], oeil[1] + 0.12, oeil[2] + 0.42), (0.4, 0.26, 0.26)))[:, None]
    q += n * (0.045 * boule(p, (oeil[0], oeil[1] - 0.03, oeil[2] + 0.13), (0.3, 0.2, 0.09)))[:, None]
    q += n * (0.03 * boule(p, (oeil[0], oeil[1], oeil[2] - 0.14), (0.3, 0.17, 0.08)))[:, None]
    q -= n * (0.035 * boule(p, (oeil[0], oeil[1], oeil[2]), (0.3, 0.1, 0.075)))[:, None]
    # Hanches et épaules : l'os se voit sous la peau.
    q += n * (0.05 * boule(p, (0.62, 1.35, 3.35), (0.4, 0.3, 0.3)))[:, None]
    q += n * (0.05 * boule(p, (0.75, -0.75, 2.6), (0.4, 0.28, 0.6)))[:, None]
    q -= n * (0.05 * boule(p, (0.85, 0.95, 2.75), (0.5, 0.3, 0.4)))[:, None]
    # Les pattes : de vraies colonnes, sans cheville pincée ni pied en cloche.
    for os_nom, zone, gros, fin in (('Hand_L', 'avant', 0.2, 0.95), ('Foot_L', 'arriere', 0.34, 1.1)):
        c = os_[os_nom]
        g = z[zone] * (gros * doux(p[:, 2], 0.08, 0.3) * (1 - doux(p[:, 2], 0.55, fin)) - 0.05 * (1 - doux(p[:, 2], 0.0, 0.16)))
        q[:, 0] += (p[:, 0] - np.sign(p[:, 0]) * c[0]) * g
        q[:, 1] += (p[:, 1] - c[1]) * g
    # Le bord des oreilles : usé, déchiré.
    o = z['oreille']
    loin = doux(o, 0.6, 1.0)
    q[:, 1] += loin * 0.05 * bruit3(p * [2, 5, 5], 3)
    q[:, 2] += loin * 0.05 * bruit3(p * [2, 6, 6], 4)
    q[:, 0] += loin * 0.05 * bruit3(p * [1, 3.2, 3.2], 9)
    # Rien n'est parfaitement lisse ni parfaitement droit.
    q += n * (0.016 * bruit3(p * 2.3, 11) + 0.008 * bruit3(p * 5.1, 12))[:, None] * (1 - o)[:, None]
    q += n * (0.014 * doux(o, 0.2, 0.7))[:, None]   # assez épaisse pour que ses deux faces ne se croisent pas
    return q

def axe_trompe(p, os_):
    """Où l'on est le long de la trompe (m), et l'angle autour."""
    A = np.array([os_['Head'] * [0, 1, 1] + [0, -0.35, -0.2]] + [os_[f'Trunk_{i}'] for i in range(1, 12)])
    A = np.vstack([A, A[-1] + (A[-1] - A[-2])])
    L = np.r_[0, np.cumsum(np.linalg.norm(np.diff(A, axis=0), axis=1))]
    s, d = np.zeros(len(p)), np.full(len(p), 9.0)
    for a, b, l in zip(A[:-1], A[1:], L):
        u = b - a
        t = np.clip(((p - a) @ u) / (u @ u), 0, 1)
        e = np.linalg.norm(p - a - t[:, None] * u, axis=1)
        m = e < d
        s[m], d[m] = l + t[m] * np.linalg.norm(u), e[m]
    return s, L[-1]

def sculpter(p, n, z, os_, oeil):
    """Les plis : (déplacement le long de la normale, creux de 0 à 1)."""
    d = np.zeros(len(p)); creux = np.zeros(len(p))
    def poser(masque, c, fond):
        nonlocal d, creux
        d -= masque * c * fond
        creux = np.maximum(creux, masque * c)
    trompe, tete, oreille = z['trompe'], z['tete'], z['oreille']
    av, ar = z['avant'], z['arriere']
    patte = np.clip(av + ar, 0, 1) * (1 - doux(p[:, 2], 1.7, 2.3))
    corps = np.clip(1 - trompe - tete - oreille - z['queue'], 0, 1) * (1 - 0.8 * patte)
    # Trompe : des anneaux serrés, plus marqués devant.
    s, long_ = axe_trompe(p, os_)
    m = doux(trompe, 0.15, 0.7)
    devant = 0.55 + 0.45 * doux(-n[:, 1], -0.4, 0.5)
    fin = 1 - 0.55 * s / long_
    q = np.c_[s * 13, p[:, 0] * 1.6, np.zeros(len(p))]
    poser(m * devant, pli(q, 0.24, 21, 0.25), 0.03 * fin)
    poser(m * devant, pli(np.c_[s * 29, p[:, 0] * 3, np.ones(len(p))], 0.28, 22, 0.25), 0.013 * fin)
    # Pattes : des plis couchés, surtout aux articulations.
    joint = np.maximum.reduce([av * boule(p * [0, 0, 1], (0, 0, 1.02), (1, 1, 0.42)), av * boule(p * [0, 0, 1], (0, 0, 0.4), (1, 1, 0.2)),
                               ar * boule(p * [0, 0, 1], (0, 0, 1.3), (1, 1, 0.4)), ar * boule(p * [0, 0, 1], (0, 0, 0.38), (1, 1, 0.22))])
    poser(patte * (0.35 + 0.65 * joint), pli(p * [1.5, 1.5, 8.5], 0.2, 23), 0.022)
    poser(patte * 0.7, pli(p * [4, 4, 13], 0.22, 24), 0.008)
    # Flancs : la peau pend, en longs plis presque droits, plus creux à l'aine et à l'aisselle.
    aisselle = boule(p, (0.75, -0.32, 2.05), (0.7, 0.5, 0.75))
    aine = boule(p, (0.75, 1.02, 1.95), (0.7, 0.5, 0.75))
    qb = np.c_[p[:, 0] * 1.0, p[:, 1] * 5.4 + p[:, 2] * 0.9, p[:, 2] * 1.15]
    poser(corps * (0.45 + 0.55 * np.maximum(aisselle, aine)), pli(qb, 0.17, 25, 0.5), 0.036)
    poser(corps * 0.6, pli(np.c_[p[:, 0] * 2, p[:, 1] * 9 - p[:, 2] * 2.5, p[:, 2] * 3.2], 0.2, 26), 0.009)
    poser(corps * 0.5, pli(np.c_[p[:, 0] * 2, p[:, 1] * 2.6, p[:, 2] * 8], 0.17, 27), 0.008)
    # Cou : des plis en collier.
    cou = np.clip(boule(p * [0, 1, 1], (0, -1.3, 2.9), (1, 0.45, 1.3)), 0, 1) * (1 - oreille)
    poser(cou, pli(np.c_[p[:, 0] * 1.2, p[:, 1] * 6.5, p[:, 2] * 1.2], 0.18, 28), 0.028)
    # Tête : des rides en travers du front, des cernes autour de l'œil.
    poser(tete * 0.85, pli(p * [1.8, 2.6, 7.5], 0.2, 29), 0.019)
    poser(tete * 0.6, pli(np.c_[p[:, 0] * 2, p[:, 1] * 9 + p[:, 2] * 4, p[:, 2] * 4], 0.18, 33), 0.011)
    e = np.c_[np.abs(p[:, 0]), p[:, 1], p[:, 2]] - oeil
    r = np.sqrt((e[:, 1] * 1.0) ** 2 + (e[:, 2] * 1.35) ** 2)
    cote = doux(np.abs(n[:, 0]), 0.25, 0.6) * (np.abs(p[:, 0]) > 0.1)
    cerne = cote * doux(r, 0.045, 0.075) * (1 - doux(r, 0.2, 0.36)) * (tete > 0.3)
    poser(cerne, pli(np.c_[r * 23, np.arctan2(e[:, 2], e[:, 1]) * 0.9, np.zeros(len(p))], 0.26, 30, 0.2), 0.016)
    # Oreilles : de gros plis qui partent de l'attache, et des veines.
    att = os_['Ear_1_L']
    a = np.arctan2(p[:, 2] - att[2], p[:, 1] - att[1])
    ro = np.hypot(p[:, 2] - att[2], p[:, 1] - att[1])
    poser(doux(oreille, 0.3, 0.8) * 0.8, pli(np.c_[a * 5.5, ro * 1.3, np.sign(p[:, 0])], 0.2, 31), 0.017)
    poser(doux(oreille, 0.3, 0.8) * 0.6, pli(np.c_[a * 12, ro * 5, np.sign(p[:, 0])], 0.2, 34), 0.007)
    veine = pli(np.c_[a * 3.2, ro * 2.2, np.sign(p[:, 0]) * 2], 0.1, 32)
    d += doux(oreille, 0.4, 0.9) * veine * 0.006
    # Ongles : cinq devant, quatre derrière.
    ongle = np.zeros(len(p))
    for os_nom, nb, dy in (('Hand_L', 5, 0.0), ('Foot_L', 4, 0.0)):
        c = os_[os_nom]
        for k in range(nb):
            ang = math.radians(-90 + (k - (nb - 1) / 2) * (37 if nb == 5 else 40))
            q = np.c_[np.abs(p[:, 0]) - c[0], p[:, 1] - c[1], p[:, 2]]
            an = np.arctan2(q[:, 1], q[:, 0])
            ec = np.abs((an - ang + np.pi) % (2 * np.pi) - np.pi)
            proche = np.hypot(q[:, 0], q[:, 1]) < 0.55
            f = np.sqrt((ec / 0.2) ** 2 + ((p[:, 2] - 0.065) / 0.075) ** 2)
            ongle = np.maximum(ongle, proche * (1 - doux(f, 0.72, 1.0)))
    d *= 1 - ongle
    creux *= 1 - ongle
    d += ongle * 0.009
    return d, np.clip(creux, 0, 1), ongle

def peau_fine(p, n, z, os_, oeil):
    """Où la peau est fine et rose : le bord des oreilles, le tour de l'œil, le bout de la trompe."""
    o, att = z['oreille'], os_['Ear_1_L']
    a, ro = np.arctan2(p[:, 2] - att[2], p[:, 1] - att[1]), np.hypot(p[:, 2] - att[2], p[:, 1] - att[1])
    case = ((a + np.pi) / (2 * np.pi) * 48).astype(int) % 48
    loin = np.zeros(48)
    np.maximum.at(loin, case[o > 0.6], ro[o > 0.6])
    bord = doux(o, 0.6, 0.9) * doux(ro - loin[case], -0.2, -0.03)
    r = np.hypot(p[:, 1] - oeil[1], (p[:, 2] - oeil[2]) * 1.35)
    tour = (1 - doux(r, 0.07, 0.2)) * doux(np.abs(n[:, 0]), 0.25, 0.6) * (z['tete'] > 0.3)
    s, long_ = axe_trompe(p, os_)
    return np.maximum.reduce([bord, tour * 0.8, doux(z['trompe'], 0.3, 0.8) * doux(s, long_ - 0.55, long_ - 0.05)])

def corps(source, uv_oeil=(0.864, 0.814), niveau=5):
    ob, os_ = cage(source)
    bas = arrondi(ob, 2, 'Elephant')
    haut = arrondi(ob, niveau, 'Fin')
    u = np.zeros(len(bas.data.loops) * 2); bas.data.uv_layers['Photo'].data.foreach_get('uv', u)
    k = int(np.argmin(np.linalg.norm(u.reshape(-1, 2) - uv_oeil, axis=1)))
    oeil = np.array(bas.data.vertices[bas.data.loops[k].vertex_index].co); oeil[0] = abs(oeil[0])
    print('OEIL', oeil.round(2))
    for o in (bas, haut):
        p, n, z = lire_points(o.data)
        q = silhouette(p, n, z, os_, oeil)
        o.data.vertices.foreach_set('co', q.reshape(-1))
        o.data.update()
        if o is haut:
            p, n, z = lire_points(o.data)
            d, creux, ongle = sculpter(p, n, z, os_, oeil)
            o.data.vertices.foreach_set('co', (p + n * d[:, None]).reshape(-1))
            for nom, val in (('creux', creux), ('ongle', ongle), ('fine', peau_fine(p, n, z, os_, oeil))):
                o.data.attributes.new(nom, 'FLOAT', 'POINT').data.foreach_set('value', val)
            o.data.update()
    bpy.data.objects.remove(ob, do_unlink=True)
    print('CORPS', len(bas.data.polygons), 'faces ; FIN', len(haut.data.polygons), 'boite', p.min(0).round(2), p.max(0).round(2))
    return bas, haut, os_, oeil

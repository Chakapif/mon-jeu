# Les gestes de l'éléphant, lus par fabriquer.py (qui fournit bpy, math, Vector, sc et arm).
# Une pose est {os: (tangage, lacet, roulis) en degrés, et au besoin x, y, z en mètres}.
# Tangage négatif : la patte va en avant, la tête se lève.
IPS = 30
sc.render.fps = IPS
for b in arm.pose.bones:
    b.rotation_mode = 'XYZ'

def geste(nom, duree, pose, boucle=True, pas=2):
    a = bpy.data.actions.new(nom)
    arm.animation_data_create()
    arm.animation_data.action = a
    n = round(duree * IPS)
    for f in range(0, n + 1, pas) if n % pas == 0 else list(range(0, n, pas)) + [n]:
        P = pose(f / n)
        for b in arm.pose.bones:
            r = P.get(b.name, (0, 0, 0))
            b.rotation_euler = [math.radians(x) for x in (r[0], r[1], r[2])]
            b.location = Vector((r[3], r[5], -r[4])) if len(r) > 3 else Vector()
            b.keyframe_insert('rotation_euler', frame=f)
            if len(r) > 3 or b.name in ('Corps',):
                b.keyframe_insert('location', frame=f)
    a.use_fake_user = True
    return a
S = lambda t, p=0: math.sin(2 * math.pi * (t + p))
C = lambda t, p=0: math.cos(2 * math.pi * (t + p))

def patte(P, q, c, phase, amp, duty, flex):
    """Un pas : appui (la patte recule) puis lancer (elle revient pliee)."""
    u = phase % 1
    if u < duty:
        h = -amp + 2 * amp * u / duty
        g = 0
    else:
        v = (u - duty) / (1 - duty)
        h = amp - 2 * amp * (v * v * (3 - 2 * v))
        g = math.sin(v * math.pi)
    s = 1 if q == 'Av' else 0.8
    P[q + 'Haut' + c] = (h - flex * 0.35 * g, 0, 0)
    P[q + 'Bas' + c] = (flex * g * s, 0, 0)
    P[q + 'Pied' + c] = (-h * 0.6 - flex * 0.3 * g, 0, 0)

def trompe(P, a, b=0):
    for i, x in enumerate(a):
        P['Trompe%d' % (i + 1)] = (x, 0, b * (i + 1) * 0.5)

def attente(t):
    P = {'Corps': (0, 0, 0.6 * S(t), 0, 0, 0.02 * S(t * 2)), 'Tete': (2 * S(t, 0.1), 3 * S(t), 0), 'Nacelle': (0, 0, -0.4 * S(t)), 'OreilleG': (0, -9 - 9 * S(t * 2), 0), 'OreilleD': (0, 9 + 9 * S(t * 2, 0.08), 0), 'Queue1': (0, 0, 8 * S(t * 2)), 'Queue2': (0, 0, 12 * S(t * 2, -0.1))}
    trompe(P, [-4 + 3 * S(t), -6 + 4 * S(t, -0.1), -8 + 5 * S(t, -0.2), -12 + 6 * S(t, -0.3)], 8 * S(t, 0.2))
    return P

def pas(amp, duty, flex, saut, tete, tr, oreille, course=False):

    def f(t):
        P = {'Corps': (2.4 * S(t, 0.1) if course else 0.9 * S(t * 2), 0, 1.8 * S(t, 0.2), 0, 0, saut * S(t * 2, 0.1) - 0.03), 'Tete': (tete + 3 * S(t * 2, 0.2), 0, -1.2 * S(t, 0.2)), 'Nacelle': (-0.8 * S(t * 2, 0.2), 0, -1.5 * S(t, 0.1)), 'OreilleG': (0, -oreille - 5 * S(t * 2), 0), 'OreilleD': (0, oreille + 5 * S(t * 2), 0), 'Queue1': (14 if course else 4, 0, 8 * S(t)), 'Queue2': (18 if course else 3, 0, 10 * S(t, -0.1))}
        O = [('Ar', 'G', 0), ('Av', 'G', 0.12 if course else 0.25), ('Ar', 'D', 0.5), ('Av', 'D', 0.62 if course else 0.75)]
        for q, c, p in O:
            patte(P, q, c, t - p + 0.5, amp, duty, flex)
        trompe(P, [x + 3 * S(t, -0.1 * i) for i, x in enumerate(tr)], 5 * S(t))
        return P
    return f

def cle(t, *L):
    for (a, x), (b, y) in zip(L, L[1:]):
        if t <= b:
            u = 0 if b == a else max(0, (t - a) / (b - a))
            u = u * u * (3 - 2 * u)
            return x + (y - x) * u
    return L[-1][1]

def annonce(t):
    haut = cle(t, (0, 0), (0.16, 1), (0.36, 1), (0.5, 0))
    bas = cle(t, (0.42, 0), (0.58, 1), (1, 1))
    g = max(0, math.sin((t - 0.5) / 0.5 * math.pi * 4)) if t > 0.5 else 0
    P = {'Corps': (-3 * haut + 3 * bas, 0, 0.8 * S(t * 2), 0, 0.12 * bas, 0.1 * bas), 'Tete': (-20 * haut + 16 * bas, 4 * S(t * 3) * haut, 0), 'Nacelle': (1.5 * haut - 1.5 * bas, 0, 0), 'OreilleG': (0, -38 * max(haut, bas) - 6 * S(t * 5), 0), 'OreilleD': (0, 38 * max(haut, bas) + 6 * S(t * 5), 0), 'Queue1': (22 * max(haut, bas), 0, 8 * S(t * 3)), 'Queue2': (16, 0, 0), 'AvHautG': (-24 * g + 10 * bas * (1 - g), 0, 0), 'AvBasG': (34 * g, 0, 0), 'AvPiedG': (-12 * g, 0, 0)}
    trompe(P, [-62 * haut + 28 * bas, -34 * haut + 22 * bas, -26 * haut + 26 * bas, -20 * haut + 30 * bas])
    return P

def sonne(t):
    P = {'Corps': (2 + 1.2 * S(t), 0, 3 * S(t), 0.1 * S(t), 0, 0.06 + 0.03 * S(t * 2)), 'Tete': (15 + 4 * S(t * 2), 11 * S(t, 0.15), 6 * S(t)), 'Nacelle': (0, 0, -3 * S(t, -0.1)), 'OreilleG': (0, 8 + 5 * S(t * 2), 0), 'OreilleD': (0, -8 - 5 * S(t * 2, 0.2), 0), 'Queue1': (0, 0, 6 * S(t)), 'AvHautG': (-9, 0, -4 * S(t)), 'AvBasG': (16, 0, 0), 'AvPiedG': (-7, 0, 0), 'AvHautD': (-6, 0, -4 * S(t)), 'AvBasD': (13, 0, 0), 'AvPiedD': (-7, 0, 0), 'ArHautG': (4, 0, -4 * S(t)), 'ArHautD': (6, 0, -4 * S(t))}
    trompe(P, [2, -8, -18, -30], 14 * S(t, -0.15))
    return P

def mort(t):
    g = cle(t, (0, 0), (0.34, 1), (1, 1))
    c = cle(t, (0.3, 0), (0.8, 1), (0.88, 0.965), (0.95, 1))
    p = g * (1 - c)
    P = {'Corps': (9 * p, 0, -86 * c, -0.55 * c, 0, -0.5 * p - 1.42 * c + 2.6 * c * (1 - c)), 'Tete': (-6 * p + 4 * c, -8 * c, -4 * c), 'Nacelle': (0, 0, -4 * c), 'OreilleG': (0, -14 * c, 20 * c), 'OreilleD': (0, 10 * c, 0), 'AvHautG': (-62 * p - 16 * c, 0, 8 * c), 'AvBasG': (96 * p + 20 * c, 0, 0), 'AvPiedG': (24 * p, 0, 0), 'AvHautD': (-52 * p - 30 * c, 0, 0), 'AvBasD': (92 * p + 26 * c, 0, 0), 'AvPiedD': (24 * p, 0, 0), 'ArHautG': (-26 * p + 14 * c, 0, 8 * c), 'ArBasG': (40 * p + 10 * c, 0, 0), 'ArPiedG': (-22 * p, 0, 0), 'ArHautD': (-26 * p + 24 * c, 0, 0), 'ArBasD': (40 * p + 18 * c, 0, 0), 'ArPiedD': (-22 * p, 0, 0)}
    trompe(P, [-34 * p - 14 * c, -26 * p - 12 * c, -20 * p - 16 * c, -16 * p - 22 * c], 10 * c)
    return P
geste('attente', 3.2, attente)
geste('marche', 1.3, pas(20, 0.68, 38, 0.03, 2, [-5, -7, -9, -12], 10))
geste('charge', 0.6, pas(30, 0.5, 52, 0.09, 12, [24, 20, 24, 26], 36, True))
geste('annonce', 2.6, annonce, False)
geste('sonne', 2.0, sonne)
geste('mort', 1.9, mort, False)
arm.animation_data.action = None
for b in arm.pose.bones:
    b.rotation_euler = (0, 0, 0)
    b.location = (0, 0, 0)

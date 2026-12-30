"""Ce que les bêtes partagent : points sur la peau, intérieur de la gueule, plis, dents, griffes."""
import numpy as np
from moteur import *


def sur(tube, u, ang, par_y=True):
    """Point de la peau : à la position y du corps (ou à la part u de sa longueur), à l'angle ang (0 flanc, 90 dos, -90 ventre)."""
    i = np.argmin(np.abs(tube.C[:, 0] - u)) if par_y else int(np.clip(u, 0, 1) * (len(tube.A) - 1))
    a = np.radians(ang)
    w, p = tube.A[i, 2], tube.A[i, 5]
    h = tube.A[i, 3] if ang >= 0 else tube.A[i, 4]
    r = 1 / ((abs(np.cos(a)) / w) ** p + (abs(np.sin(a)) / h) ** p) ** (1 / p)
    P = np.array([r * np.cos(a), *(tube.C[i] + tube.N[i] * r * np.sin(a))])
    n = np.array([np.cos(a) / w, *(tube.N[i] * np.sin(a) / h)])
    return P, n / np.linalg.norm(n), np.array([0, *tube.T[i]]), i


def zones_bete(V, N, corps, crane, machoire, y_gorge, cou, joints, ventre_x=1.6, cotes=None):
    """y_gorge : fond de la gueule ; cou : (y avant, y arrière) des plis ; joints : ((x, y, z), rayon)."""
    X, Y, Z = V.astype("f4").T
    ds, dj = crane(X, Y, Z), machoire(X, Y, Z)
    ic, vc, _ = crane.repere(Y, Z)
    im, vm, _ = machoire.repere(Y, Z)
    nc = N[:, 1] * crane.N[ic, 0] + N[:, 2] * crane.N[ic, 1]
    nm = N[:, 1] * machoire.N[im, 0] + N[:, 2] * machoire.N[im, 1]
    fond = pas(y_gorge, y_gorge - .3, Y)
    dans = pas(-.30, -.7, nc) * fond * pas(1.0, .78, np.abs(X) / crane.A[ic, 2]) * pas(.06, -.02, ds) * (vm > machoire.A[im, 3] * .3)
    dans = np.maximum(dans, pas(.30, .7, nm) * fond * pas(1.0, .78, np.abs(X) / machoire.A[im, 2]) * pas(.12, .05, dj) * (vc < -crane.A[ic, 4] * .3))
    dans *= np.maximum(pas(len(machoire.A) - 2, len(machoire.A) - 45, im) * (vm > 0), pas(1, 45, ic) * (vc < 0))      # les lèvres restent en peau
    i, v, _ = corps.repere(Y, Z)
    r = v / np.where(v > 0, corps.A[i, 3], corps.A[i, 4])
    w = bruit(V.astype("f4"), .8, 71, 2)
    ventre = pas(-.35, -.75, r) * pas(.0, -.6, N[:, 2]) * (np.abs(X) < ventre_x)
    s = i / len(corps.A) * corps.long
    pli = pas(cou[0], cou[0] + .4, Y) * pas(cou[1], cou[1] - .6, Y) * pas(.6, -.3, r) * (np.abs(X) < ventre_x) * .021 * np.sin(s * 23 + w * 8 + r * 3) * (.55 + .45 * bruit(V.astype("f4"), .45, 72, 2))
    for (x, y, z), R in joints:
        d = np.sqrt((np.abs(X) - x) ** 2 + (Y - y) ** 2 + (Z - z) ** 2)
        pli += pas(R * 1.5, R * .6, d) * .016 * np.sin((Z + .4 * Y) * 33 + w * 8) * (.6 + .4 * bruit(V.astype("f4"), .3, 73))
    dos = np.clip(.5 + .5 * r + .25 * N[:, 2], 0, 1)
    # rayures sombres du dos, déchirées ; côtes sous la peau des flancs
    b2 = bruit(V.astype("f4"), 1.1, 77, 3)
    raie = pas(.25, .75, np.sin(s * 5.2 + b2 * 3.2)) * pas(-.2, .5, r) * pas(-.35, .1, b2)
    if cotes:
        pli += .022 * np.sin((s - .35 * r) * 15) * pas(cotes[0], cotes[0] + .5, Y) * pas(cotes[1], cotes[1] - .7, Y) * pas(-.75, -.3, r) * pas(.55, .1, r) * (np.abs(X) < ventre_x * 1.6)
    return dict(gueule=np.clip(dans, 0, 1), ventre=ventre, pli=pli, dos=dos, r=r, raie=raie, fond=pas(y_gorge - 1.3, y_gorge - .1, Y))


def paupieres(volumes, c, r, dirn, colere=16, ouvert=.46):
    """Boule de paupière autour de l'oeil, fendue en amande penchée vers le nez."""
    c = np.array(c, float)
    d = np.array(dirn, float); d /= np.linalg.norm(d)
    az = np.degrees(np.arctan2(d[1], d[0]))
    volumes.append(("tete", Oeuf(c, (r * 1.24,) * 3, k=.05)))
    volumes.append(("tete", Oeuf(c + d * r * 1.0, (r * 1.0, r * 1.02, r * ouvert), (colere, 0, az), k=.015, moins=True)))


def dents(p, tube, ys, haut, os_, longueur, grosses, r, rayon=.05, bord=.84, creux=.72, g0=80):
    """haut=True : dents du crâne, vers le bas. grosses : ((y, bonus, largeur), …)."""
    for k, y in enumerate(ys):
        i = np.argmin(np.abs(tube.C[:, 0] - y))
        h = -tube.A[i, 4] * creux if haut else tube.A[i, 3] * creux
        c = tube.C[i] + tube.N[i] * h
        n = np.array([0, *(tube.N[i] * (-1 if haut else 1))])
        a = np.array([tube.A[i, 2] * bord, *c])
        t = np.array([0, *tube.T[i]])
        l = longueur + sum(b * np.exp(-((y - yy) / w) ** 2) for yy, b, w in grosses)
        l *= r.uniform(.78, 1.12)
        if r.random() < .06:
            l *= .45                      # dent cassée
        e = np.array([.02, 0, 0])
        q = rayon * (.75 + .25 * l / longueur)
        p.corne([a - n * .07, a + n * l * .5 + e - t * .015, a + n * l + t * l * .22], [q, q * .78, .006], "dent", os_, (8, 5), stries=.02, graine=g0 + k)


def orteils(volumes, griffes, nom, os_, pied, liste, z=.28, k=.10):
    """liste : (angle, longueur, rayon). L'angle 0 regarde devant."""
    for an, l, rr in liste:
        a = np.radians(an)
        d = np.array([np.sin(a), -np.cos(a)])
        c = np.array(pied[:2])
        q = [c + d * l * t for t in (.22, .50, .78, 1.0)]
        volumes.append((nom, Chaine([(*q[0], z, rr * 1.05), (*q[1], z * .95, rr * .88), (*q[2], z * .80, rr * .95), (*q[3], z * .55, rr * .72)], k=k, kk=.06)))
        griffes.append((os_, np.array([*(q[3] + d * rr * .15), z * .62]), np.array([*d, 0]), rr))


def poser_griffes(p, griffes, long=1.0, g0=60):
    h = np.array([0, 0, 1])
    for k, (os_, q, d, rr) in enumerate(griffes):
        L = rr * 1.9 * long
        p.corne([q - d * rr * .55, q + d * L * .35 + h * rr * .30, q + d * L * .78 + h * rr * .02, q + d * L - h * (q[2] - .02)], [rr * .60, rr * .54, rr * .32, .012], "griffe", os_, (10, 6), stries=.05, graine=g0 + k)


def chaine_os(noms, pts, parent, parts):
    return [(n, a, b, 1.0, parent if i == 0 else noms[i - 1], parts) for i, (n, a, b) in enumerate(zip(noms, pts[:-1], pts[1:]))]


def miroir(d):
    """Ajoute le côté droit à une pose donnée pour la gauche seulement (clé finissant par .GD)."""
    s = {}
    for k, v in d.items():
        if k.endswith(".GD"):
            s[k[:-3] + ".G"] = v
            s[k[:-3] + ".D"] = (v[0], -v[1], -v[2])
        else:
            s[k] = v
    return s


def geste(duree, *cles):
    return duree, [(t, miroir(p)) for t, p in cles]


def onde(noms, *val):
    """La même rotation pour toute une chaîne, avec un poids par os."""
    return {n: tuple(np.array(val[0], float) * k) for n, k in zip(noms, val[1] if len(val) > 1 else [1] * len(noms))}


QUEUE = ["queue%d" % i for i in range(5)]

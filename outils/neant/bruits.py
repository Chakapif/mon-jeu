"""Les hasards dessinés dont se servent les images du Néant. Tous se répètent sans couture."""
import numpy as np
from scipy.spatial import cKDTree


def bruit(cote, octaves, base, persistance=0.5, graine=0):
    """Un bruit de Perlin à plusieurs échelles, de 0 à 1."""
    hasard = np.random.default_rng(graine)
    y, x = np.mgrid[0:cote, 0:cote] / cote
    total = np.zeros((cote, cote))
    for octave in range(octaves):
        pas = base * 2 ** octave
        angle = hasard.uniform(0, 2 * np.pi, (pas, pas))
        gx, gy = np.cos(angle), np.sin(angle)
        fx, fy = x * pas, y * pas
        ix, iy = fx.astype(int), fy.astype(int)
        dx, dy = fx - ix, fy - iy
        u, v = (t ** 3 * (t * (t * 6 - 15) + 10) for t in (dx, dy))

        def coin(ax, ay):
            jx, jy = (ix + ax) % pas, (iy + ay) % pas
            return gx[jy, jx] * (dx - ax) + gy[jy, jx] * (dy - ay)
        total += persistance ** octave * ((coin(0, 0) * (1 - u) + coin(1, 0) * u) * (1 - v)
                                          + (coin(0, 1) * (1 - u) + coin(1, 1) * u) * v)
    total -= total.min()
    return total / total.max()


def semis(cote, jeu, graine):
    """cote x cote points à peu près réguliers, entre 0 et 1."""
    hasard = np.random.default_rng(graine)
    y, x = np.mgrid[0:cote, 0:cote]
    return ((np.stack([x, y], -1) + 0.5 + hasard.uniform(-jeu, jeu, (cote, cote, 2))) / cote).reshape(-1, 2) % 1.0


def cellules(points, qx, qy):
    """Des plaques, une par point : la distance au joint le plus proche, et le numéro de la plaque."""
    tous = np.concatenate([points + [i, j] for i in (-1, 0, 1) for j in (-1, 0, 1)])
    q = np.stack([qx.ravel(), qy.ravel()], 1)
    _, proches = cKDTree(tous).query(q, k=7)
    a = tous[proches[:, 0]]
    joint = np.full(len(q), 9.0)
    for i in range(1, 7):
        b = tous[proches[:, i]]
        vers = (b - a) / np.linalg.norm(b - a, axis=1)[:, None]
        joint = np.minimum(joint, (((a + b) / 2 - q) * vers).sum(1))
    return joint.reshape(qx.shape), (proches[:, 0] % len(points)).reshape(qx.shape)


def octets(image):
    return np.clip(image * 255 + 0.5, 0, 255).astype(np.uint8)

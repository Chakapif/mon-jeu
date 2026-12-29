"""matieres_feu.py : fabrique assets/boss_final/monde/croute[_relief].webp, la croûte de la lave.

Des plaques de lave figée, calculées ici (cellules de Voronoï tordues par un bruit, tout se répète sans
couture), dans la roche de basalte.webp (parois.py, à lancer avant). Sa hauteur est dans l'alpha :
lave.gdshader met le feu dans les creux.
"""
import os
import numpy as np
from PIL import Image
from scipy.ndimage import gaussian_filter, map_coordinates
from scipy.spatial import cKDTree

N = 1024
ICI = os.path.dirname(os.path.abspath(__file__))
SORTIE = os.path.join(ICI, '../../assets/boss_final/monde')
alea = np.random.default_rng(4)


def bruit(frequence, octaves=4):
    """Bruit lisse qui se répète, de -1 à 1."""
    total, force = np.zeros((N, N)), 1.0
    for _ in range(octaves):
        g = alea.standard_normal((frequence, frequence))
        y, x = np.mgrid[0:N, 0:N] * frequence / N
        total += force * map_coordinates(g, [y, x], order=3, mode='grid-wrap')
        frequence, force = frequence * 2, force * 0.5
    return total / np.abs(total).max()


def cellules(nombre, tordu):
    """Distance au bord de la cellule voisine (0 dans la fente), et le rang de la cellule."""
    sites = alea.random((nombre, 2))
    tous = np.concatenate([sites + [i, j] for i in (-1, 0, 1) for j in (-1, 0, 1)])
    y, x = np.mgrid[0:N, 0:N] / N
    p = np.stack([y + tordu[0], x + tordu[1]], -1).reshape(-1, 2)
    d, rang = cKDTree(tous).query(p, k=2)
    a, b = tous[rang[:, 0]], tous[rang[:, 1]]
    milieu = ((a + b) / 2 - p) * (b - a)
    bord = milieu.sum(1) / np.linalg.norm(b - a, axis=1)
    return bord.reshape(N, N), (rang[:, 0] % nombre).reshape(N, N)


def relief(hauteur, force):
    """Image de relief (OpenGL) d'une hauteur de 0 à 1."""
    dx = (np.roll(hauteur, -1, 1) - np.roll(hauteur, 1, 1)) * force
    dy = (np.roll(hauteur, -1, 0) - np.roll(hauteur, 1, 0)) * force
    n = np.stack([-dx, dy, np.ones_like(dx)], -1)
    n /= np.linalg.norm(n, axis=-1, keepdims=True)
    return Image.fromarray(((n * 0.5 + 0.5) * 255).round().astype(np.uint8))


def ranger(nom, couleur, hauteur, force):
    rgba = np.dstack([couleur, hauteur * 255]).round().clip(0, 255).astype(np.uint8)
    Image.fromarray(rgba, 'RGBA').save(f'{SORTIE}/{nom}.webp', quality=88, method=6, exact=True)
    relief(hauteur, force).save(f'{SORTIE}/{nom}_relief.webp', quality=90, method=6)


def etaler(a, bas=1, haut=99):
    x, y = np.percentile(a, [bas, haut])
    return ((a - x) / (y - x)).clip(0, 1)


os.makedirs(SORTIE, exist_ok=True)
roche = np.asarray(Image.open(f'{SORTIE}/basalte.webp'), float)
haut, roche = roche[..., 3] / 255, roche[..., :3] * 0.45 + roche[..., :3].mean() * 0.4

tordu = [0.036 * bruit(5) + 0.016 * bruit(22, 5), 0.036 * bruit(5) + 0.016 * bruit(22, 5)]
grand, qui = cellules(16, tordu)
petit, _ = cellules(120, [t * 0.6 for t in tordu])
niveau = alea.random(16)[qui]                      # chaque plaque flotte à sa hauteur
large = 0.016 * (0.35 + 1.5 * etaler(bruit(6, 3)))      # la fente s'ouvre ou se resserre
plaque = 1 - np.exp(-np.maximum(grand, 0) / large)
eclats = 1 - np.exp(-np.maximum(petit, 0) / (0.6 * large))
rides = np.sin((bruit(4, 3) * 5 + bruit(9, 2) * 1.5) * 2 * np.pi)  # la peau plissée de la lave qui a coulé
h = plaque * (0.50 + 0.28 * niveau + 0.22 * eclats + 0.025 * rides + 0.16 * bruit(20, 5))
h = etaler(gaussian_filter(h, 0.8, mode='wrap'), 0.2, 99.8)
teinte = roche.mean(-1, keepdims=True) * 0.6 + roche * 0.4
ranger('croute', teinte * (0.35 + 0.95 * h)[..., None] * 1.35, h, 11.0)
print({f: os.path.getsize(f'{SORTIE}/{f}') // 1024 for f in sorted(os.listdir(SORTIE))})

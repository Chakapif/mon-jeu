"""images.py — Les images des îles volantes, tirées de celles du dépôt ou calculées ici.
ouvrages.webp et son relief : bois (la moitié haute), corde, fer rouillé, toile. banniere.webp : une
bannière usée. filets.webp : l'eau (r filets, v gouttes) et la brume (b)."""
import os
import numpy as np
from PIL import Image
from scipy import ndimage

RACINE = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..', 'assets')


def nuage(h, w, rayon_y, rayon_x, hasard, puissance=1.0):
    """Du bruit qui se répète sans couture, étiré à volonté ; de 0 à 1."""
    b = ndimage.gaussian_filter(hasard.normal(size=(h, w)), (rayon_y, rayon_x), mode='wrap')
    rang = np.argsort(np.argsort(b.ravel())).reshape(h, w) / (h * w - 1.0)
    return rang ** puissance


def relief(hauteur, force):
    dx = (np.roll(hauteur, -1, 1) - np.roll(hauteur, 1, 1)) * force
    dy = (np.roll(hauteur, -1, 0) - np.roll(hauteur, 1, 0)) * force
    n = np.stack([-dx, dy, np.ones_like(dx)], -1)
    return n / np.linalg.norm(n, axis=-1, keepdims=True) * 0.5 + 0.5


def image(a):
    return Image.fromarray((np.clip(a, 0, 1) * 255 + 0.5).astype(np.uint8))


def ouvrages(dossier):
    hasard = np.random.default_rng(5)
    c = np.zeros((1024, 1024, 3))
    r = np.zeros((1024, 1024, 3)) + [0.5, 0.5, 1.0]
    c[:512] = np.asarray(Image.open(RACINE + '/chateau_nord/bois.webp').convert('RGB'))[:512] / 255.0
    c[:512] = np.clip(c[:512].mean(2, keepdims=True) * 0.55 + c[:512] * 0.45, 0, 1) * [1.12, 1.08, 1.0]  # du bois gris
    r[:512] = np.asarray(Image.open(RACINE + '/chateau_nord/bois_relief.webp').convert('RGB').resize((1024, 1024)))[:512] / 255.0
    x, y = np.meshgrid(np.arange(1024) / 1024, np.arange(64) / 64)
    # Corde : trois torons en biais, des fibres.
    t = np.mod(x * 24 + y * 1.5, 1.0)
    bombe = np.sqrt(np.clip(1 - (2 * t - 1) ** 2, 0, 1))
    fibres = nuage(64, 1024, 0.8, 1.2, hasard)
    h = bombe * 0.8 + fibres * 0.2
    c[512:576] = (np.array([0.30, 0.25, 0.185]) * (0.35 + 0.65 * bombe[..., None]) * (0.7 + 0.6 * fibres[..., None])
                  * (0.8 + 0.35 * nuage(64, 1024, 9, 30, hasard)[..., None]))
    r[512:576] = relief(h, 3.0)
    # Fer rouillé.
    taches, grain = nuage(64, 1024, 5, 7, hasard), nuage(64, 1024, 0.7, 0.7, hasard)
    rouille = np.clip((taches - 0.45) * 5 + (grain - 0.5) * 1.6, 0, 1)[..., None]
    c[576:640] = (np.array([0.10, 0.10, 0.105]) * (1 - rouille) + np.array([0.20, 0.105, 0.06]) * rouille) * (0.75 + 0.5 * grain[..., None])
    r[576:640] = relief(rouille[..., 0] * 0.6 + grain * 0.3, 1.6)
    # Toile écrue, sale, à gros fils.
    x, y = np.meshgrid(np.arange(1024), np.arange(384))
    trame = (np.sin(x * np.pi / 3) * np.sin(y * np.pi / 3 + (x // 3 % 2) * np.pi)) * 0.5 + 0.5
    sale = nuage(384, 1024, 26, 34, hasard)[..., None]
    c[640:] = np.array([0.36, 0.325, 0.26]) * (0.62 + 0.38 * trame[..., None]) * (0.45 + 0.7 * sale)
    r[640:] = relief(trame, 0.6)
    image(c).save(dossier + '/ouvrages.webp', quality=90, method=6)
    image(r).save(dossier + '/ouvrages_relief.webp', quality=92, method=6)


def banniere(dossier):
    """Une bannière déchirée : u de la hampe vers le bord libre, v de haut en bas."""
    hasard = np.random.default_rng(9)
    h, w = 768, 320
    x, y = np.meshgrid((np.arange(w) + 0.5) / w, (np.arange(h) + 0.5) / h)
    X, Y = np.meshgrid(np.arange(w), np.arange(h))
    trame = (np.sin(X * np.pi / 2.5) * np.sin(Y * np.pi / 2.5 + (X // 2 % 2) * np.pi)) * 0.5 + 0.5
    sale, plis = nuage(h, w, 40, 26, hasard), nuage(h, w, 60, 7, hasard)
    couleur = np.array([0.30, 0.055, 0.045]) * np.ones((h, w, 1))
    # Le motif, presque effacé : une chaîne de montagnes dont le pied se perd, trois étoiles rondes.
    lieux = [0.05, 0.15, 0.21, 0.34, 0.41, 0.47, 0.59, 0.67, 0.73, 0.81, 0.95]
    hauts = [0.470, 0.405, 0.420, 0.322, 0.366, 0.350, 0.278, 0.352, 0.340, 0.392, 0.470]
    crete = np.interp(x, lieux, hauts, left=1.0, right=1.0)
    pied = np.clip((0.485 - y - 0.02 * np.sin(x * 23)) / 0.085, 0, 1)
    trait = (y > crete) * pied * np.where(np.diff(crete, axis=1, append=1.0) < 0, 0.92, 0.45)
    trait = np.where((y > crete) & (y < 0.335 + 0.011 * np.sin(x * 85.0)), 1.15, trait)  # la neige
    for ici, haut, rond in ((0.22, 0.240, 0.0120), (0.56, 0.190, 0.0155), (0.82, 0.225, 0.0105)):
        trait = np.maximum(trait, (np.hypot((x - ici) * w / h, y - haut) < rond) * 1.15)
    use = np.clip(trait * 1.0 - (nuage(h, w, 3, 3, hasard) > 0.62) * 0.8, 0, 1)[..., None]
    couleur = couleur * (1 - use * 0.75) + np.array([0.40, 0.33, 0.20]) * use * 0.75
    ourlet = ((x < 0.035) | (x > 0.955) | (y < 0.02))[..., None]
    couleur = np.where(ourlet, np.array([0.20, 0.15, 0.09]), couleur)
    couleur = couleur * (0.72 + 0.28 * trame[..., None]) * (0.5 + 0.62 * sale[..., None]) * (0.75 + 0.4 * plis[..., None])
    couleur = couleur * (1 - 0.35 * np.clip(y - 0.55, 0, 1)[..., None] * 2)
    # Le bas part en lambeaux, des trous et une grande déchirure.
    dents = 0.86 - 0.42 * nuage(1, w, 0, 5, hasard)[0] ** 2.2 - 0.05 * nuage(1, w, 0, 1.2, hasard)[0]
    plein = y < dents[None, :]
    trous = nuage(h, w, 9, 6, hasard)
    plein &= ~(trous > 1.0 - 0.012 - 0.05 * np.clip(y - 0.3, 0, 1))
    coupe = 0.70 + 0.05 * np.sin(y * 31) + 0.02 * np.sin(y * 90)
    plein &= ~((np.abs(x - coupe) < 0.012 + 0.03 * np.clip(y - 0.45, 0, 1)) & (y > 0.45))
    a = ndimage.gaussian_filter(plein.astype(float), 0.8)
    image(np.concatenate([couleur, a[..., None]], -1)).save(dossier + '/banniere.webp', quality=90, method=6)


def filets(dossier):
    hasard = np.random.default_rng(12)
    n = 512
    fil = nuage(n, n, 60, 2.2, hasard) * 0.55 + nuage(n, n, 22, 1.0, hasard) * 0.3 + nuage(n, n, 90, 9, hasard) * 0.35
    fil = (fil - fil.min()) / (fil.max() - fil.min())
    goutte = np.clip(nuage(n, n, 5.0, 0.9, hasard, 3.0) * 0.8 + nuage(n, n, 14, 14, hasard) * 0.45 - 0.2, 0, 1)
    brume = sum(p * nuage(n, n, s, s * 1.3, hasard) for p, s in ((0.5, 42), (0.28, 18), (0.15, 8), (0.07, 3)))
    image(np.stack([fil, goutte, brume], -1)).save(dossier + '/filets.webp', quality=93, method=6)


def fabriquer(dossier):
    ouvrages(dossier)
    banniere(dossier)
    filets(dossier)

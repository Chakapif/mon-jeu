"""Le relief et les images du pont des mille sabres.

    python3 outils/mondes/pont_des_sabres_images.py <dossier des originaux> <racine du jeu>

Les originaux (couleur et relief de trois matières, un ciel) viennent de Poly Haven ; leurs adresses
sont dans assets/lieux/pont_des_sabres/SOURCES.md. Le relief, la lune, les ondes de l'eau et le bruit
sont calculés ici. Le plan : une rivière le long de z, le pont en travers le long de x, une plaine
inondée de chaque côté, des collines tout autour. Hauteurs en mètres, zéro au bout du pont.
"""
import os
import sys

import cv2
import numpy as np
from PIL import Image

sys.path.insert(0, os.path.dirname(__file__))
from images import ecrire_matieres, ecrire_relief  # noqa: E402

BRUT, JEU = sys.argv[1], sys.argv[2]
LIEU = os.path.join(JEU, "assets/lieux/pont_des_sabres")
MONDE = os.path.join(JEU, "assets/mondes/pont_des_sabres")
os.makedirs(LIEU, exist_ok=True)
os.makedirs(MONDE, exist_ok=True)

COTE = 256            # m
EAU = -0.30           # comme « niveau_eau » de monde.json
LIT = -1.70           # le fond de la rivière


def fondu(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def bruit(x, z, graine, frequence, octaves=4):
    """Un bruit lisse, de -1 à 1 environ."""
    total, force = 0, 0.5
    for o in range(octaves):
        cases = np.random.default_rng(graine + o).random((256, 256)) * 2 - 1
        u, v = x * frequence * 2 ** o + 1000.5, z * frequence * 2 ** o + 1000.5
        i, j = np.floor(u).astype(int), np.floor(v).astype(int)
        a, b = u - i, v - j
        a, b = a * a * (3 - 2 * a), b * b * (3 - 2 * b)
        i, j = i % 256, j % 256
        k, m = (i + 1) % 256, (j + 1) % 256
        total = total + force * ((cases[j, i] * (1 - a) + cases[j, k] * a) * (1 - b) + (cases[m, i] * (1 - a) + cases[m, k] * a) * b)
        force /= 2
    return total


def relief():
    axe = np.arange(COTE + 1) - COTE / 2
    x, z = np.meshgrid(axe, axe)
    # La plaine : des flaques de quelques centimètres et des îlots qui affleurent.
    plaine = EAU - 0.10 + bruit(x, z, 20, 0.045) * 0.75 + bruit(x, z, 30, 0.2, 2) * 0.12
    # La rivière serpente, sauf sous le pont.
    milieu = np.sin(z / 31.0) * 7.0 * fondu(14, 50, np.abs(z))
    rive = np.abs(x - milieu) + bruit(x, z, 40, 0.08, 3) * 3.0 * fondu(5, 14, np.abs(z))
    h = plaine * fondu(12.5, 17.0, rive) + LIT * (1 - fondu(12.5, 17.0, rive))
    # Les deux bouts du pont se posent au sec.
    bout = (1 - fondu(3.2, 9, np.abs(z))) * fondu(14.5, 16.8, np.abs(x)) * (1 - fondu(21, 28, np.abs(x)))
    h = h * (1 - bout) + bout * (-0.02 + bruit(x, z, 30, 0.2, 2) * 0.04)
    # Un îlot pour arriver.
    ilot = 1 - fondu(4, 13, np.hypot(x + 52, z - 14))
    h = h * (1 - ilot) + ilot * 0.45
    # Les collines ferment la plaine ; la vallée reste plus ouverte le long de la rivière.
    ouvert = 1 - fondu(14, 34, np.abs(x - milieu))
    loin = np.maximum(np.maximum(np.abs(x) - 66, np.abs(z) - 50 - 34 * ouvert), 0)
    loin = np.where((np.abs(x) > 66) & (np.abs(z) > 50), np.hypot(np.abs(x) - 66, np.abs(z) - 50) * (1 - ouvert) + loin * ouvert, loin)
    cretes = 1 - np.abs(bruit(x, z, 50, 0.018))
    h = h + fondu(0, 62, loin) * (20 + 24 * cretes + 14 * bruit(x, z, 60, 0.02)) + fondu(0, 20, loin) * bruit(x, z, 70, 0.07) * 2.6
    return x, z, h.astype("f4")


x, z, h = relief()
ecrire_relief(os.path.join(MONDE, "relief.exr"), h)
pente = np.degrees(np.arctan(np.hypot(*np.gradient(h))))
taches = bruit(x, z, 80, 0.05)
boue = 1 - fondu(EAU - 0.02, EAU + 0.22, h + taches * 0.1)
roche = np.clip(fondu(24, 38, pente) + fondu(0.25, 0.55, taches) * fondu(2, 9, h), 0, 1)
herbe = fondu(EAU + 0.1, EAU + 0.5, h) * fondu(-0.05, 0.35, bruit(x, z, 90, 0.06)) * (1 - roche)
ecrire_matieres(os.path.join(MONDE, "matieres.png"), boue, roche, herbe, 0 * h)
marche = (np.abs(x) < 64) & (np.abs(z) < 48)
print("relief : de %.1f à %.1f m ; dans la plaine %.2f à %.2f m, %d %% sous l'eau, pente %.0f degrés au plus" % (
    h.min(), h.max(), h[marche].min(), h[marche].max(), 100 * (h[marche] < EAU).mean(), pente[marche].max()))


def reduire(nom, sorte, taille):
    image = cv2.imread(os.path.join(BRUT, nom, "%s_%s.jpg" % (nom, sorte)))[:, :, ::-1]
    return Image.fromarray(cv2.resize(image, (taille, taille), interpolation=cv2.INTER_AREA))


for nom, vers, taille in (("old_planks_02", "bois", 1024), ("rusty_metal_02", "fer", 512),
                          ("forest_leaves_02", "sol", 1024)):
    reduire(nom, "Diffuse", taille).save(os.path.join(LIEU, vers + ".webp"), quality=88, method=6)
    reduire(nom, "nor_gl", taille).save(os.path.join(LIEU, vers + "_relief.webp"), quality=90, method=6)


# Le ciel : sa lune à lui est effacée, la nôtre est dans pont_ciel.gdshader. Racine carrée d'un
# demi : la nuit garde ses nuances dans une image ordinaire.
ciel = cv2.imread(os.path.join(BRUT, "qwantani_moon_noon_puresky", "qwantani_moon_noon_puresky.hdr"), -1)
halo = np.zeros(ciel.shape[:2], "u1")
cv2.circle(halo, (1231, 166), 150, 1, -1)
flou = cv2.GaussianBlur(np.minimum(ciel, 0.5), (0, 0), 3)
lignes = np.stack([np.median(flou[k][halo[k] == 0], 0) if (halo[k] == 0).any() else flou[k].mean(0) for k in range(len(flou))])
poids = cv2.GaussianBlur(halo.astype("f4"), (0, 0), 45)[:, :, None]
poids = np.clip(poids * 1.6, 0, 1)
etoiles = np.maximum(ciel - cv2.GaussianBlur(np.minimum(ciel, 1.0), (0, 0), 4), 0)
etoiles[cv2.dilate(halo, np.ones((9, 9), "u1")) > 0] = 0
fond = np.minimum(ciel, 0.6) * (1 - poids) + lignes[:, None] * poids
fond = np.maximum(fond, np.minimum(etoiles, 2.0))
Image.fromarray((np.sqrt(np.clip(fond / 2, 0, 1)) * 255 + np.random.default_rng(1).random(fond.shape)).clip(0, 255).astype("u1")[:, :, ::-1]
                ).save(os.path.join(LIEU, "ciel.webp"), quality=92, method=6)

# La lune : le disque vu de face, ses mers grises et quelques cratères clairs.
n = 512
u, v = np.meshgrid(np.linspace(-1, 1, n), np.linspace(-1, 1, n))
r = np.hypot(u, v)
bombe = 1 + 0.35 * r ** 2
mers = fondu(-0.02, 0.22, bruit(u * bombe * 60, v * bombe * 60, 101, 0.022, 5))
grain = bruit(u * bombe * 60, v * bombe * 60, 111, 0.16, 4)
clair = np.clip(0.80 - 0.34 * mers + 0.16 * grain, 0.2, 0.95) * (1 - 0.18 * r ** 4)
disque = np.stack([clair * 0.95, clair * 0.91, clair * 0.80, 1 - fondu(0.965, 0.995, r)], -1)
Image.fromarray((np.clip(disque, 0, 1) * 255 + 0.5).astype("u1"), "RGBA").save(os.path.join(LIEU, "lune.webp"), quality=92, method=6)


def sans_couture(n, graine, centre, large):
    """Un bruit qui se répète sans raccord, autour d'une taille de motif."""
    f = np.hypot(*np.meshgrid(np.fft.fftfreq(n) * n, np.fft.fftfreq(n) * n))
    onde = np.fft.fft2(np.random.default_rng(graine).normal(size=(n, n))) * np.exp(-((np.log(f + 1e-3) - np.log(centre)) / large) ** 2)
    image = np.fft.ifft2(onde).real
    return image / image.std()


nuances = sans_couture(256, 3, 5, 1.0)
Image.fromarray((np.clip(0.5 + nuances * 0.18, 0, 1) * 255).astype("u1")).save(os.path.join(LIEU, "bruit.webp"), quality=90, method=6)
vagues = sans_couture(512, 9, 14, 0.8)
gx = (np.roll(vagues, -1, 1) - np.roll(vagues, 1, 1)) * 2.2
gy = (np.roll(vagues, 1, 0) - np.roll(vagues, -1, 0)) * 2.2
normale = np.stack([-gx, -gy, np.ones_like(gx)], -1)
normale /= np.linalg.norm(normale, axis=-1, keepdims=True)
Image.fromarray(((normale * 0.5 + 0.5) * 255 + 0.5).astype("u1")).save(os.path.join(LIEU, "ondes.webp"), quality=92, method=6)
print("images :", ", ".join("%s %d Ko" % (f, os.path.getsize(os.path.join(LIEU, f)) // 1024) for f in sorted(os.listdir(LIEU)) if f.endswith(".webp")))

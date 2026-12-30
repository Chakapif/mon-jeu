"""Dessine la bande de signes du halo divin (scripts/halo_divin.gd) :

    python3 outils/signes_halo.py assets/effets/halo_divin/signes.png

Vert : les signes, qui luisent ; rouge : tout ce qui est creusé, les filets compris. Il faut numpy,
scipy et Pillow.
"""
import os
import sys

import numpy as np
from PIL import Image, ImageDraw
from scipy.ndimage import gaussian_filter

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "neant"))
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from bruits import octets  # noqa: E402
from controle_signes import verifier  # noqa: E402


# Des lunes, des vagues, des ronds et des points : une écriture inventée, choisie à la main. Avant
# d'y ajouter un signe, le regarder à l'endroit, à l'envers, en miroir et en tout petit : rien qui
# rappelle une vraie rune, un emblème ou un chiffre.
def lune(y, r, ouverte):
    """Un arc de 220 degrés. ouverte : où est l'ouverture (0 à droite, 90 en bas, 180 à gauche, 270 en haut)."""
    return ("trait", [(r * np.cos(np.radians(ouverte + a)), y + r * np.sin(np.radians(ouverte + a))) for a in range(70, 291, 10)])


def rond(y, r):
    return ("trait", [(r * np.cos(np.radians(a)), y + r * np.sin(np.radians(a))) for a in range(0, 371, 10)])


def vague(y, creux=5):
    return ("trait", [(x, y + creux * np.sin(x / 18 * np.pi)) for x in range(-19, 20)])


def point(x, y, r=5):
    return ("point", (x, y, r))


SIGNES = [
    [lune(-18, 18, 270), rond(24, 9)],
    [vague(-32), rond(0, 13), vague(32)],
    [lune(0, 20, 0), point(0, -38), point(0, 38)],
    [rond(-24, 14), point(0, -24, 4), vague(8), vague(28)],
    [lune(-22, 17, 90), lune(22, 17, 270), point(0, 0)],
    [point(0, -36), lune(0, 19, 180), vague(34)],
    [rond(20, 17), rond(20, 6), point(0, -24)],
    [rond(-26, 12), point(0, 4), point(0, 28)],
    [vague(-34), vague(-16), lune(20, 19, 270)],
    [lune(24, 18, 90), point(0, 26), point(0, -8), point(0, -32)],
    [rond(-28, 10), lune(16, 20, 90), point(0, 18, 4)],
]


def en_lignes(signe):
    """Le même signe pour controle_signes.py : un point devient un petit trait, et y va vers le haut."""
    return [[(u, -v) for u, v in quoi] if sorte == "trait" else [(quoi[0] - quoi[2], -quoi[1]), (quoi[0] + quoi[2], -quoi[1])]
            for sorte, quoi in signe]


def dessiner_la_bande(vers, large=2048, haut=256, signes=34):
    hasard = np.random.default_rng(77)
    fin = 2                                             # dessinée deux fois trop grande
    calques = [Image.new("L", (large * fin, haut * fin), 0) for _ in range(2)]
    filets, traits = (ImageDraw.Draw(c) for c in calques)

    def ligne(calque, points, epais):
        calque.line([(x * fin, y * fin) for x, y in points], fill=255, width=epais * fin, joint="curve")

    def disque(calque, x, y, r):
        calque.ellipse(((x - r) * fin, (y - r) * fin, (x + r) * fin, (y + r) * fin), fill=255)
    for y, epais in ((40, 4), (52, 7), (204, 7), (216, 4)):
        ligne(filets, [(0, y), (large, y)], epais)
    pas = large / signes
    suite = [i for _ in range(signes // len(SIGNES) + 1) for i in hasard.permutation(len(SIGNES))]
    for i in range(signes):
        x = (i + .5) * pas
        if i % 9 == 4:                                  # un losange, de loin en loin
            for demi_l, demi_h, epais in ((27, 52, 7), (12, 24, 5)):
                ligne(traits, [(x, 128 - demi_h), (x + demi_l, 128), (x, 128 + demi_h), (x - demi_l, 128), (x, 128 - demi_h)], epais)
            continue
        for sorte, quoi in SIGNES[suite[i]]:
            if sorte == "trait":
                ligne(traits, [(x + u, 128 + v) for u, v in quoi], 6)
                for u, v in (quoi[0], quoi[-1]):        # des bouts ronds
                    disque(traits, x + u, 128 + v, 3)
            else:
                disque(traits, x + quoi[0], 128 + quoi[1], quoi[2])
    usure = gaussian_filter(hasard.normal(0, 1, (haut, large)), 14, mode="wrap")
    usure = np.clip(.9 + 1.6 * usure / np.abs(usure).max(), .10, 1)
    f, t = (np.clip(gaussian_filter(np.asarray(c.resize((large, haut), Image.LANCZOS)) / 255., 1.1, mode="wrap") * usure, 0, 1)
            for c in calques)
    Image.fromarray(octets(np.stack([np.maximum(f * .8, t), t, t * 0], -1))).save(vers)


if len(sys.argv) > 1:
    verifier({f"signe {i + 1}": en_lignes(s) for i, s in enumerate(SIGNES)}, "signes_halo.py, ")
    dessiner_la_bande(sys.argv[1])

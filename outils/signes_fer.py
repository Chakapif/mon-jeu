#!/usr/bin/env python3
"""Dessine les signes flottants et les pointeurs de la carte d'essai (assets/interface/signes/).

    nice -n 19 python3 outils/signes_fer.py [nom ...]

Fer forgé, laiton, cuir et gemme sont calculés ici : aucune image reprise ailleurs. Seule la
police Cinzel (licence OFL, déjà dans le dépôt) donne la forme du « ? ».

Un signe est une planche de quatre gris, que scripts/signes/signe.gdshader colore :
  R, la lumière sur le fer ; G, ce qui brille (braise des fentes, ou facettes de la gemme) ;
  B, l'ordre dans lequel il s'effrite ; A, la distance au bord (0,5 : le bord même).
Un pointeur est une image ordinaire : trois objets en relief, éclairés du même côté.
"""
import os
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFont
from scipy import ndimage as nd

ICI = os.path.dirname(os.path.abspath(__file__))
SORTIE = os.path.join(ICI, "..", "assets", "interface", "signes")
CINZEL = os.path.join(ICI, "..", "assets", "polices", "cinzel", "Cinzel[wght].ttf")
COTE = 256        # pixels d'un signe
FIN = 4           # dessiné quatre fois plus grand, puis réduit
PORTEE = 0.09     # distance au bord gardée dans A, en part du côté
POINTEUR = 128    # pixels d'un pointeur : la plus grande taille demandée par curseurs.json

LUMIERE = np.array([-0.52, 0.62, 0.59])


def bruit(cote, *couches, graine=0):
    """Somme de bruits lisses : (grain en part du côté, force)."""
    hasard = np.random.default_rng(graine)
    somme = np.zeros((cote, cote))
    for grain, force in couches:
        n = max(int(round(1 / grain)), 2) + 3
        image = nd.zoom(hasard.random((n, n)), cote / (n - 3), order=3)[:cote, :cote]
        somme += force * (image - 0.5) * 2
    return somme


def ciel(r):
    """Ce que le métal reflète dans la direction [r] : ciel froid, horizon noir, sol brun."""
    haut = r[..., 1]
    gris = np.where(haut > 0, 0.16 + 0.55 * np.clip(haut, 0, 1) ** 0.8, 0.05 + 0.13 * np.clip(-haut, 0, 1))
    vers = (r * LUMIERE).sum(-1)
    return gris + 1.5 * np.clip(vers, 0, 1) ** 14 + 0.35 * np.clip(vers, 0, 1) ** 3


def relief(hauteur):
    """Les normales d'une hauteur donnée en pixels."""
    gy, gx = np.gradient(hauteur)
    n = np.dstack([-gx, gy, np.ones_like(gx)])
    return n / np.linalg.norm(n, axis=-1, keepdims=True)


def fer(hauteur, graine=1):
    """La lumière sur un fer martelé et rayé de cette forme."""
    cote = hauteur.shape[0]
    martele = bruit(cote, (0.045, 1.0), (0.018, 0.45), graine=graine)
    raye = nd.gaussian_filter(np.random.default_rng(graine + 9).random((cote, cote)), (0.7, 7)) - 0.5
    n = relief(hauteur + martele * cote * 0.0045 + raye * cote * 0.004)
    reflet = 2 * n[..., 2:3] * n - np.array([0, 0, 1.0])
    mat = np.clip((n * LUMIERE).sum(-1), 0, 1)
    sale = np.clip(0.8 + bruit(cote, (0.12, 0.35), (0.03, 0.2), graine=graine + 3), 0.35, 1.2)
    return (0.55 * ciel(reflet) + 0.42 * mat + 0.05) * sale


def bord(masque):
    """Distance au bord en pixels : positive dedans, négative dehors."""
    return nd.distance_transform_edt(masque) - nd.distance_transform_edt(~masque)


def ranger(nom, rouge, vert, bleu, distance):
    grand = COTE * FIN
    a = np.clip(0.5 + distance / (2 * PORTEE * grand), 0, 1)
    planche = np.dstack([np.clip(c, 0, 1) for c in (rouge, vert, bleu, a)])
    image = Image.fromarray((planche * 255).astype("uint8"), "RGBA")
    # Chaque gris est réduit à part : A n'est pas une transparence, il ne doit pas peser sur les autres.
    petits = [c.resize((COTE, COTE), Image.LANCZOS) for c in image.split()]
    Image.merge("RGBA", petits).save(os.path.join(SORTIE, nom + ".png"), optimize=True)


def forger(nom, masque, graine, biseau=0.045):
    """Une lettre de fer : une arête au milieu, comme une lame, et des fentes où la braise reste."""
    cote = masque.shape[0]
    d = bord(masque)
    dedans = np.clip(d, 0, None)
    pente = np.minimum(dedans, biseau * cote)
    hauteur = nd.gaussian_filter(pente * 0.95, cote * 0.0016)
    # Des fentes irrégulières, plus larges au cœur : là où deux bruits se croisent.
    trace = np.abs(bruit(cote, (0.13, 1.0), (0.05, 0.45), (0.02, 0.15), graine=graine + 20))
    fente = np.clip(1 - trace / 0.085, 0, 1) * np.clip(dedans / (0.014 * cote), 0, 1)
    hauteur = hauteur - fente * cote * 0.006
    lumiere = fer(hauteur, graine) * np.clip(0.55 + dedans / (0.02 * cote), 0, 1) * (1 - 0.75 * fente)
    chaud = np.clip(fente + 0.5 * nd.gaussian_filter(fente, cote * 0.01)
                    + 0.22 * np.clip(bruit(cote, (0.1, 1.0), graine=graine + 40), 0, 1), 0, 1)
    ordre = bruit(cote, (0.09, 0.8), (0.03, 0.55), (0.012, 0.3), graine=graine + 60)
    ordre = (ordre - ordre.min()) / np.ptp(ordre)
    ranger(nom, lumiere, chaud, ordre, d)


def polygone(points, grand):
    image = Image.new("L", (grand, grand), 0)
    ImageDraw.Draw(image).polygon([(x * grand, y * grand) for x, y in points], fill=255)
    return image


def appel():
    """« ! » : une lame qui pointe vers le bas, et un losange sous elle."""
    g = COTE * FIN
    lame = [(0.5, 0.075), (0.555, 0.115), (0.625, 0.10), (0.598, 0.20), (0.575, 0.36), (0.548, 0.54), (0.5, 0.695),
            (0.452, 0.54), (0.425, 0.36), (0.402, 0.20), (0.375, 0.10), (0.445, 0.115)]
    losange = [(0.5, 0.745), (0.572, 0.835), (0.5, 0.925), (0.428, 0.835)]
    forme = np.maximum(np.asarray(polygone(lame, g)), np.asarray(polygone(losange, g)))
    forger("appel", nd.gaussian_filter(forme.astype(float), g * 0.004) > 127, 3)


def question():
    """« ? » : celui de Cinzel, le point remplacé par le même losange."""
    g = COTE * FIN
    image = Image.new("L", (g, g), 0)
    police = ImageFont.truetype(CINZEL, int(g * 0.98))
    police.set_variation_by_axes([900])
    ImageDraw.Draw(image).text((g * 0.5, g * 0.84), "?", font=police, fill=255, anchor="ms")
    pixels = np.asarray(image).copy()
    morceaux, combien = nd.label(pixels > 127)
    bas = max(range(1, combien + 1), key=lambda i: nd.center_of_mass(morceaux == i)[0])
    pixels[morceaux == bas] = 0
    reste = np.argwhere(pixels > 127)
    milieu = 0.5 - reste[:, 1].mean() / g
    pixels = np.roll(pixels, (int((0.075 - reste[:, 0].min() / g) * g), int(milieu * g)), (0, 1))
    pied = np.argwhere(pixels > 127)
    pied = pied[pied[:, 0] > pied[:, 0].max() - g * 0.02][:, 1].mean() / g
    losange = [(pied + x, y) for x, y in [(0, 0.745), (0.072, 0.835), (0, 0.925), (-0.072, 0.835)]]
    pixels = np.maximum(pixels, np.asarray(polygone(losange, g)))
    forger("question", nd.gaussian_filter(pixels.astype(float), g * 0.003) > 127, 7)


def gemme():
    """Le butin : une pierre taillée en losange, sertie dans du fer forgé."""
    g = COTE * FIN
    y, x = (np.mgrid[0:g, 0:g] / g - 0.5) * 2
    y = -y
    pierre = np.abs(x) / 0.46 + np.abs(y) / 0.70
    angle = (np.arctan2(y / 0.70, x / 0.46) / (2 * np.pi)) % 1
    # Trois couronnes de facettes décalées autour d'une petite table : chacune renvoie un
    # autre bout du ciel, d'où des éclats clairs et des trous noirs côte à côte.
    hasard = np.random.default_rng(12)
    couronne = np.digitize(pierre + 0.05 * np.abs(((angle * 8) % 1) - 0.5), [0.34, 0.60, 0.80])
    case = np.floor((angle * 16 + couronne * 0.5) % 16).astype(int)
    case[couronne == 0] = 0
    numero = couronne * 16 + case
    eclats = hasard.random(64) ** 2.1
    penche = hasard.normal(0, 0.6, (64, 2))
    fond = eclats[numero] * 0.62 + 0.10
    fond = fond * (1 + penche[numero][..., 0] * x * 1.3 + penche[numero][..., 1] * y * 1.3)
    # Le jour entre par le haut à gauche et ressort au fond, en bas à droite.
    fond += 0.30 * np.clip(x * 0.65 - y * 0.75, 0, 1) + 0.12 * np.clip(bruit(g, (0.16, 1.0), (0.05, 0.7), graine=5), -1, 1)
    arete = np.hypot(*np.gradient(numero.astype(float))) > 0
    arete = np.clip(nd.gaussian_filter(arete.astype(float), 1.6) * 3, 0, 1)
    fond += 0.22 * arete
    fond *= np.clip(1.25 - pierre ** 3, 0.25, 1)
    fond = nd.gaussian_filter(np.clip(fond, 0, 1), 1.5)
    # Deux vrais reflets, blancs quelle que soit la pierre : ils vont sur le gris du métal.
    reflet = np.exp(-(((x + 0.13) / 0.05) ** 2 + ((y - 0.24) / 0.10) ** 2) * 1.2) * 0.75
    reflet += np.exp(-(((x - 0.16) / 0.03) ** 2 + ((y + 0.20) / 0.05) ** 2)) * 0.35
    bosse = bruit(g, (0.09, 0.5), (0.03, 0.4), graine=31) * 0.035
    monture = (pierre >= 0.84 + bosse * 0.4) & (pierre < 1.12 + bosse)
    griffes = np.zeros((g, g), bool)
    for cx, cy, l, h in [(0, 0.78, 0.10, 0.20), (0, -0.80, 0.09, 0.19), (0.53, 0, 0.17, 0.10), (-0.53, 0, 0.17, 0.10)]:
        griffes |= (np.abs(x - cx) / l) ** 0.8 + (np.abs(y - cy) / h) ** 0.8 < 1.0
    metal = monture | griffes
    d = np.clip(bord(metal), 0, 0.035 * g)
    lumiere = fer(nd.gaussian_filter(d * 0.95, 3), 11) * metal * np.clip(0.45 + d / (0.012 * g), 0, 1)
    ombre = 1 - 0.65 * np.exp(-np.clip(-bord(metal), 0, None) / (0.018 * g))  # la monture sur la pierre
    ordre = bruit(g, (0.09, 0.8), (0.03, 0.55), graine=71)
    ranger("gemme", np.where(metal, lumiere, reflet), np.where(metal, 0, fond * ombre),
           (ordre - ordre.min()) / np.ptp(ordre), bord((pierre < 0.9) | metal))


def feu_follet():
    """Le butin en fumée : une goutte de lumière qui s'étire vers le haut."""
    g = COTE * FIN
    y, x = np.mgrid[0:g, 0:g] / g
    haut = np.clip((0.86 - y) / 0.74, 0, 1)
    large = 0.235 * np.sqrt(np.clip(haut, 0, 1)) * (1 - haut) ** 0.75 * 1.75
    penche = 0.5 + 0.045 * np.sin(haut * 4.2) * haut
    masque = (np.abs(x - penche) < large) & (y > 0.12) & (y < 0.86)
    forger("feu_follet", masque, 13)


def entaille():
    """Derrière un coup critique : une déchirure de lame, claire au cœur, fumée autour."""
    l, h = 512, 256
    y, x = np.mgrid[0:h, 0:l]
    x, y = x / l * 2 - 1, y / h * 2 - 1
    dechire = bruit(l, (0.03, 0.6), (0.012, 0.5), graine=17)[:h]
    fume = bruit(l, (0.11, 0.8), (0.045, 0.5), graine=23)[:h]
    trait = np.zeros((h, l))
    for pente, centre, epais, force, court in [(-0.42, 0.02, 0.085, 1.0, 1.0), (-0.36, 0.30, 0.040, 0.65, 0.72)]:
        ligne = pente * x + centre + 0.10 * x * x
        large = epais * np.clip(1 - np.abs(x / court) ** 1.7, 0, 1)
        trait = np.maximum(trait, force * np.clip(1 - np.abs(y - ligne + dechire * 0.03) / np.maximum(large, 1e-4), 0, 1))
    coeur = np.clip(trait * 1.5, 0, 1) ** 0.8
    ombre = nd.gaussian_filter(trait, 13) * 2.4 * (0.75 + 0.6 * fume)
    voile = np.clip(np.maximum(coeur, ombre * 0.75), 0, 1)
    voile *= np.clip((1 - np.abs(x)) / 0.12, 0, 1) * np.clip((1 - np.abs(y)) / 0.12, 0, 1)
    pixels = np.dstack([coeur, coeur, coeur, voile])
    Image.fromarray((pixels * 255).astype("uint8"), "RGBA").save(os.path.join(SORTIE, "entaille.png"), optimize=True)


DESSINS = {"entaille": entaille, "appel": appel, "question": question, "gemme": gemme, "feu_follet": feu_follet}

if __name__ == "__main__":
    os.makedirs(SORTIE, exist_ok=True)
    for nom in sys.argv[1:] or DESSINS:
        DESSINS[nom]()
        print("fait :", nom)

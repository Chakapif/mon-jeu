"""Dessine les images des passages du Néant, dans assets/boss_final/neant :

  bruit.png       filaments et volutes, pour tout ce qui ondule (rouge et vert : filaments,
                  bleu : volutes douces, transparence : nuages)
  gravure.png     la bande gravée des pierres (rouge : ce qui est creusé, vert : les signes,
                  qui luisent). Une écriture inventée, sans aucune vraie rune : voir SIGNES.
  lieu_*.jpg      ce qu'on devine derrière chaque passage

    python3 outils/neant/images_portail.py <ciels> assets/boss_final/neant
    python3 outils/neant/images_portail.py - assets/boss_final/neant      la gravure seulement

<ciels> : un dossier avec trois panoramas de https://polyhaven.com/hdris (CC0), l'image
« tonemapped » de chacun : seal_point_rocks.jpg, quarry_cloudy.jpg et goegap.jpg. La lave et
le Néant sont calculés. Il faut numpy, scipy et Pillow. Environ une minute.
"""
import sys

import numpy as np
from PIL import Image, ImageDraw
from scipy.ndimage import gaussian_filter, map_coordinates

from bruits import bruit, cellules, octets, semis

CIELS, SORTIE = sys.argv[1], sys.argv[2]
Image.MAX_IMAGE_PIXELS = None


# --- Le bruit ------------------------------------------------------------------------

def dessiner_le_bruit(n=1024):
    y, x = (np.mgrid[0:n, 0:n] + 0.5) / n
    nuages, autres = bruit(n, 6, 4, 0.55, 31), bruit(n, 6, 4, 0.55, 32)

    def tordre(image, force, a, b):
        qx, qy = x + (a - .5) * force, y + (b - .5) * force
        return image[(qy * n).astype(int) % n, (qx * n).astype(int) % n]
    volutes = tordre(bruit(n, 6, 5, 0.5, 33), .5, nuages, autres)
    fines = tordre(bruit(n, 5, 7, 0.5, 34), .35, autres, nuages)

    def filaments(image, finesse, force):
        return np.clip(1 - np.abs(image - np.median(image)) * finesse, 0, 1) ** force
    canaux = [gaussian_filter(filaments(volutes, 7, 1.5), 1.0, mode="wrap"),
              gaussian_filter(filaments(fines, 9, 2), .7, mode="wrap"),
              gaussian_filter(volutes, 3, mode="wrap"), nuages]
    Image.fromarray(octets(np.stack(canaux, -1)), "RGBA").save(f"{SORTIE}/bruit.png")


# --- La gravure ----------------------------------------------------------------------

# Des lunes, des vagues, des cercles et des points : une écriture inventée. Jamais de fût droit
# avec des traits obliques, ni flèche, éclair, croix, crochet ou losange : tout cela est, ou
# rappelle, une vraie rune nordique, et plusieurs ont servi d'emblème aux nazis.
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
    [lune(0, 20, 0), point(4, 0), point(0, -38), point(0, 38)],
    [rond(-24, 14), point(0, -24, 4), vague(8), vague(28)],
    [lune(-22, 17, 90), lune(22, 17, 270), point(0, 0)],
    [point(0, -36), lune(0, 19, 180), vague(34)],
    [rond(20, 17), rond(20, 6), point(-12, -24), point(12, -24)],
    [lune(-26, 15, 0), lune(10, 19, 0), point(0, 40)],
    [vague(-34), vague(-16), lune(20, 19, 270)],
    [lune(24, 18, 90), point(0, 26), point(0, -8), point(0, -32)],
    [rond(-28, 10), lune(16, 20, 90), point(0, 18, 4)],
]


def dessiner_la_gravure(large=2048, haut=256, signes=34):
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
        if i % 9 == 4:                                  # deux cercles, de loin en loin
            for forme in (rond(0, 26), rond(0, 13), point(0, 0, 4)):
                if forme[0] == "trait":
                    ligne(traits, [(x + u, 128 + v) for u, v in forme[1]], 7 if forme[1][0][0] > 20 else 5)
                else:
                    disque(traits, x + forme[1][0], 128 + forme[1][1], forme[1][2])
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
    Image.fromarray(octets(np.stack([np.maximum(f * .8, t), t, t * 0], -1))).save(f"{SORTIE}/gravure.png")


# --- Les lieux -----------------------------------------------------------------------

COTE = 768
HORIZON = -0.12                                         # un peu sous le milieu
Y, X = np.mgrid[1:-1:COTE * 1j, -1:1:COTE * 1j]
VERS_X, VERS_Y = X * np.tan(np.radians(50)), (Y - HORIZON) * np.tan(np.radians(50))
CAP, SITE = np.arctan(VERS_X), np.arctan2(VERS_Y, np.hypot(VERS_X, 1))    # en radians


def photo(nom):
    image = Image.open(f"{CIELS}/{nom}.jpg").convert("RGB").resize((4096, 2048), Image.LANCZOS)
    return (np.asarray(image) / 255.0) ** 2.2


def voir(panorama, tour, site, cap=CAP):
    """Ce panorama, tourné de « tour » (0 à 1), à cette hauteur du regard."""
    u = ((tour + cap / (2 * np.pi)) % 1) * panorama.shape[1]
    v = np.clip(.5 - site / np.pi, 0, .9995) * panorama.shape[0]
    return np.stack([map_coordinates(panorama[..., k], [v, u], order=1, mode="grid-wrap") for k in range(3)], -1)


def teindre(image, sombre, clair, contraste):
    """Garde les ombres et les lumières de la photo, avec deux couleurs à nous."""
    clarte = image @ np.array([.25, .6, .15])
    bas, haut = np.percentile(clarte, [2, 99.5])
    clarte = np.clip((clarte - bas) / (haut - bas), 0, 1)[..., None] ** contraste
    return np.array(sombre) * (1 - clarte) + np.array(clair) * clarte


def lisse(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def tache(sigma, graine):
    b = gaussian_filter(np.random.default_rng(graine).normal(0, 1, (COTE, COTE)), sigma, mode="wrap")
    return b / np.abs(b).max()


def nuee(graine, sigma=90):
    return sum(tache(sigma / 2 ** i, graine + i) * .6 ** i for i in range(6))[..., None]


SOL = lisse(.0, -.03, SITE)[..., None]                  # 1 sous l'horizon
LOIN = np.abs(SITE)[..., None]                          # l'écart à l'horizon


def air(carriere):
    """Rien que des nuages d'orage, au-dessus et au-dessous."""
    haut = voir(carriere, .30, np.abs(SITE) * .9 + .16)
    bas = voir(carriere, .74, np.abs(SITE) * .8 + .16)
    brume = np.exp(-LOIN * 9) * .5
    return teindre(haut * (1 - SOL) + bas * .8 * SOL, (.012, .018, .028), (.34, .41, .48), 1.5) * (1 - brume) \
        + np.array((.20, .26, .32)) * brume


def eau(rochers):
    """La mer démontée, sous un ciel bas."""
    ciel = teindre(voir(rochers, .10, np.abs(SITE) * .9 + .01), (.015, .024, .034), (.26, .33, .38), 1.4)
    vagues = voir(rochers, .10, -.004 - np.clip(-SITE, 0, 2) ** 1.25 * .135, CAP * .55)
    return ciel * (1 - SOL) + teindre(vagues, (.003, .014, .022), (.30, .42, .46), 1.6) * SOL


def feu(carriere, n=1024):
    """Un lac de lave qui se fend, sous la fumée."""
    y, x = (np.mgrid[0:n, 0:n] + 0.5) / n
    wx, wy = ((bruit(n, 5, 4, 0.55, g) - 0.5) * 0.16 for g in (1, 2))
    vx, vy = ((bruit(n, 5, 8, 0.6, g) - 0.5) * 0.05 for g in (4, 5))
    grandes, _ = cellules(semis(4, 0.42, 3), x + wx, y + wy)
    petites, _ = cellules(semis(11, 0.45, 6), x + wx * 0.6 + vx, y + wy * 0.6 + vy)
    fond = 1 / np.maximum(-VERS_Y, .012)                # la distance au sol
    gx, gz = VERS_X * fond * .16 + .2, fond * .16

    def au_sol(image, echelle, decale):
        return map_coordinates(np.clip(image, 0, 1), [(gz * echelle + decale) * n % n, (gx * echelle + decale) * n % n],
                               order=1, mode="grid-wrap")
    larges, fines = au_sol(grandes * 17.5, 1, .0), au_sol(petites * 35, 2.3, .3)
    pres = np.exp(-fond * .10)
    braise = ((np.exp(-larges * 11) + .30 * np.exp(-fines * 9)) * pres + .22 * (1 - pres))[..., None]
    lave = (.010 + .012 * fines)[..., None] * np.array((1, .72, .6)) + braise * np.array((1.0, .24, .03)) \
        + np.clip(braise - .75, 0, 1) * np.array((.6, .7, .25))
    fumee = teindre(voir(carriere, .55, np.abs(SITE) * .9 + .12), (.008, .005, .005), (.20, .072, .036), 1.5)
    return fumee * (.45 + 1.3 * np.exp(-LOIN * 3.5)) * (1 - SOL) + lave * SOL \
        + np.array((.75, .20, .035)) * np.exp(-LOIN * 13) * .55


def terre(desert):
    """Un désert dans la poussière."""
    sol = teindre(voir(desert, .60, SITE), (.028, .016, .009), (.40, .27, .15), 1.15) * (1 - SOL * .25)
    ciel = np.array((.17, .108, .058)) * (1.0 - .55 * lisse(.0, .8, SITE)[..., None]) * (1 + .55 * nuee(21, 120))
    poussiere = np.clip(np.exp(-LOIN * 3.2) * (.75 + .5 * nuee(5)), 0, 1) * .6
    return (sol * SOL + (sol * .55 + ciel * .6) * (1 - SOL)) * (1 - poussiere) + np.array((.27, .175, .098)) * poussiere


def foudre(carriere):
    """Une masse noire. Les éclairs sont dans le shader."""
    haut = voir(carriere, .05, np.abs(SITE) * .75 + .14)
    bas = voir(carriere, .42, np.abs(SITE) * .7 + .15)
    brume = np.exp(-LOIN * 9) * .4
    return teindre(haut * (1 - SOL) + bas * .6 * SOL, (.005, .006, .013), (.17, .17, .25), 1.9) * (1 - brume) \
        + np.array((.07, .07, .12)) * brume


def neant():
    """Des étoiles, et un astre mort devant une lueur."""
    dx, dy = X - .10, Y - .16
    r, angle, rayon = np.hypot(dx, dy)[..., None], np.arctan2(dy, dx)[..., None], .34
    grande, petite = nuee(40, 110), nuee(60, 60)
    image = np.array((.030, .028, .062)) * np.clip(.35 + 1.2 * grande, 0, 2) \
        + np.array((.06, .035, .085)) * np.clip(petite * grande * 3, 0, 1)
    hasard = np.random.default_rng(8)
    etoiles = np.zeros((COTE, COTE))
    for _ in range(620):
        etoiles[hasard.integers(1, COTE - 1), hasard.integers(1, COTE - 1)] = hasard.pareto(1.6) * .16
    image = image + np.clip(gaussian_filter(etoiles, .62) * 2.4, 0, 1)[..., None] * np.array((.85, .9, 1))
    lueur = np.exp(-np.abs(r - rayon) * 60) * (.35 + .75 * np.clip(np.cos(angle - 2.3), 0, 1) ** 2) \
        + np.exp(-np.clip(r - rayon, 0, 9) * 14) * .16 * (1 + grande)
    return image * lisse(rayon - .012, rayon + .004, r) + np.array((.62, .66, 1.0)) * lueur * lisse(rayon - .02, rayon, r)


def garder(nom, image, large=110):
    """Le bord droit rejoint le gauche : très de côté, on voit la suite et non une couture."""
    part = lisse(0, 1, np.arange(large) / large)[None, :, None]
    image = image.copy()
    image[:, -large:] = image[:, -large:] * (1 - part) + image[:, large - 1::-1][:, :large] * part
    Image.fromarray(octets(np.clip(image, 0, 1) ** (1 / 2.2))).save(f"{SORTIE}/lieu_{nom}.jpg", quality=90)


dessiner_la_gravure()
if CIELS == "-":
    sys.exit()
dessiner_le_bruit()
carriere = photo("quarry_cloudy")
garder("air", air(carriere))
garder("feu", feu(carriere))
garder("foudre", foudre(carriere))
garder("eau", eau(photo("seal_point_rocks")))
garder("terre", terre(photo("goegap")))
garder("neant", neant())

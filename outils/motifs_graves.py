"""Les motifs gravés dans la pierre du combat final : portails, pierres de la foudre, signe du Sorcier, autels.

Une écriture inventée, choisie à la main, jamais tirée au hasard : des échelles, des peignes, des
portes, des cadres, des créneaux et des chevrons par deux. Chacun est une liste de lignes brisées, en points
(x, y) de -1 à 1, y vers le haut.

Avant d'en ajouter un, le regarder à l'endroit, à l'envers, en miroir et en tout petit. Pas de fût
avec une branche oblique, de flèche, d'éclair, de Z ou de N, de crochet, de croix, de losange à
pieds, ni rien qui se lise comme un chiffre ; des chevrons toujours par deux, jamais un seul sur une hampe. Regarder aussi deux motifs voisins, puis lancer outils/controle_signes.py, qui refuse les lettres
runiques connues ; les outils qui dessinent ces motifs le font aussi.
"""
import math

ECHELLE = [[(-.8, -1), (-.8, 1)], [(.8, -1), (.8, 1)], [(-.8, .6), (.8, .6)], [(-.8, 0), (.8, 0)], [(-.8, -.6), (.8, -.6)]]
PEIGNE = [[(-.9, -1), (-.9, 1), (.9, 1), (.9, -1)], [(0, 1), (0, -.2)]]
CHEVRONS = [[(-.9, 1), (0, .3), (.9, 1)], [(-.9, .35), (0, -.35), (.9, .35)], [(-.9, -1), (.9, -1)]]
CADRES = [[(-.9, -1), (-.9, 1), (.9, 1), (.9, -1), (-.9, -1)], [(-.3, -.5), (-.3, .5), (.3, .5), (.3, -.5), (-.3, -.5)]]
PORTES = [[(-.9, -1), (-.9, 1), (.9, 1), (.9, -1)], [(-.35, -1), (-.35, .4), (.35, .4), (.35, -1)]]
COLONNES = [[(-.9, -1), (-.9, 1)], [(0, -.5), (0, .5)], [(.9, -1), (.9, 1)]]
PALIERS = [[(-.3, 1), (.3, 1)], [(-.5, .33), (.5, .33)], [(-.7, -.33), (.7, -.33)], [(-.95, -1), (.95, -1)]]
GRILLE = [[(-.9, -1), (-.9, 1), (.9, 1), (.9, -1), (-.9, -1)], [(-.4, .35), (.4, .35)], [(-.4, -.35), (.4, -.35)]]
CRENEAUX = [[(-.95, -1), (-.95, 1), (-.4, 1), (-.4, .2), (.4, .2), (.4, 1), (.95, 1), (.95, -1), (-.95, -1)]]

# La marque frappée sur la hache du bûcheron (outils/objets/outillage.py) : trois entailles, de plus en plus courtes.
ENTAILLES = [[(1, 1), (-1, 1)], [(1, 0), (-.5, 0)], [(1, -1), (-.05, -1)]]

# Le revers des pièces d'or et d'argent (outils/objets/pieces.py) : une petite tour, sa porte et ses trois créneaux.
# Un seul contour fermé, dans le sens des aiguilles d'une montre.
TOUR = [[(-.6, -1), (-.6, .25), (-.9, .25), (-.9, 1), (-.45, 1), (-.45, .65), (-.22, .65), (-.22, 1), (.22, 1), (.22, .65), (.45, .65),
         (.45, 1), (.9, 1), (.9, .25), (.6, .25), (.6, -1), (.22, -1), (.22, -.45), (-.22, -.45), (-.22, -1), (-.6, -1)]]

MOTIFS = [ECHELLE, CHEVRONS, PORTES, PALIERS, COLONNES, PEIGNE, CADRES, GRILLE, CRENEAUX]


# --- Les autels -------------------------------------------------------------------------
# Une écriture plus ancienne, un peu de travers : surtout des courbes, avec des lunes, des
# vagues et deux cadres. Les mêmes règles s'appliquent.

def courbe(x, bas, haut, creux, n=8):
    """Un long trait courbé, du bas vers le haut. creux : de combien il bombe, vers la droite si positif."""
    return [(x + creux * math.sin(math.pi * (i / n) ** 1.15), bas + (haut - bas) * i / n) for i in range(n + 1)]


def tiret(x, y, long, pente=0.):
    return [(x, y), (x + long, y + pente)]


def anneau(x, y, r, debut=0, fin=360, n=10):
    angles = [math.radians(debut + (fin - debut) * i / n) for i in range(n + 1)]
    return [(x + r * math.cos(a), y + r * .62 * math.sin(a)) for a in angles]


def spirale(y, r, tours=1.7, n=20):
    points = []
    for i in range(n + 1):
        a, reste = math.radians(-60 + 360 * tours * i / n), r * (1 - .78 * i / n)
        points.append((reste * math.cos(a), y + reste * .72 * math.sin(a)))
    return points


def vague(y, n=12):
    return [(-.85 + 1.7 * i / n, y - .1 * math.sin(2 * math.pi * i / n)) for i in range(n + 1)]


COMETE = [courbe(-.55, -1, .95, -.3), tiret(-.05, .5, .8, .1), tiret(.05, -.35, .55, -.06)]
RIDES = [courbe(-.75, -.75, .8, .3), courbe(-.2, -1, .55, .34), courbe(.4, -.6, 1, .3)]
ASTRE = [courbe(.5, -1, .9, .32), anneau(-.35, .35, .42), tiret(-.7, -.55, .7, .06)]
SPIRALE = [spirale(.25, .85), tiret(-.55, -.78, 1., .07)]
MAREE = [anneau(0, -.15, .8, 200, 345), anneau(0, .25, .55, 195, 340), tiret(-.15, .75, .5, .08)]
LUNE = [anneau(0, .3, .75, 50, 320), tiret(-.6, -.5, .9, .06), tiret(-.35, -.85, .7, -.05)]
LAC = [vague(.75), anneau(.05, .02, .55, n=12), vague(-.72)]
VIEILLE_PORTE = [[(-.8, -1), (-.72, .85), (.78, .95), (.85, -.9)], [(-.3, -.95), (-.34, .3), (.3, .38), (.33, -1)]]
VIEUX_CADRE = [[(-.75, -.9), (-.82, .9), (.72, .98), (.8, -.82), (-.75, -.9)], tiret(-.32, .28, .6, .05), tiret(-.25, -.3, .55, -.04)]

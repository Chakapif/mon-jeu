"""Les motifs gravés dans la pierre du combat final : portails, pierres de la foudre, signe du Sorcier.

Une écriture inventée, choisie à la main, jamais tirée au hasard : des échelles, des peignes, des
portes, des cadres, des créneaux et des chevrons par deux. Chacun est une liste de lignes brisées, en points
(x, y) de -1 à 1, y vers le haut.

Avant d'en ajouter un, le regarder à l'endroit, à l'envers, en miroir et en tout petit. Pas de fût
avec une branche oblique, de flèche, d'éclair, de Z ou de N, de crochet, de croix, de losange à
pieds, ni rien qui se lise comme un chiffre ; des chevrons toujours par deux, jamais un seul sur une hampe. Regarder aussi deux motifs voisins.
"""

ECHELLE = [[(-.8, -1), (-.8, 1)], [(.8, -1), (.8, 1)], [(-.8, .6), (.8, .6)], [(-.8, 0), (.8, 0)], [(-.8, -.6), (.8, -.6)]]
PEIGNE = [[(-.9, -1), (-.9, 1), (.9, 1), (.9, -1)], [(0, 1), (0, -.2)]]
CHEVRONS = [[(-.9, 1), (0, .3), (.9, 1)], [(-.9, .35), (0, -.35), (.9, .35)], [(-.9, -1), (.9, -1)]]
CADRES = [[(-.9, -1), (-.9, 1), (.9, 1), (.9, -1), (-.9, -1)], [(-.3, -.5), (-.3, .5), (.3, .5), (.3, -.5), (-.3, -.5)]]
PORTES = [[(-.9, -1), (-.9, 1), (.9, 1), (.9, -1)], [(-.35, -1), (-.35, .4), (.35, .4), (.35, -1)]]
COLONNES = [[(-.9, -1), (-.9, 1)], [(0, -.5), (0, .5)], [(.9, -1), (.9, 1)]]
PALIERS = [[(-.3, 1), (.3, 1)], [(-.5, .33), (.5, .33)], [(-.7, -.33), (.7, -.33)], [(-.95, -1), (.95, -1)]]
GRILLE = [[(-.9, -1), (-.9, 1), (.9, 1), (.9, -1), (-.9, -1)], [(-.4, .35), (.4, .35)], [(-.4, -.35), (.4, -.35)]]
CRENEAUX = [[(-.95, -1), (-.95, 1), (-.4, 1), (-.4, .2), (.4, .2), (.4, 1), (.95, 1), (.95, -1), (-.95, -1)]]

MOTIFS = [ECHELLE, CHEVRONS, PORTES, PALIERS, COLONNES, PEIGNE, CADRES, GRILLE, CRENEAUX]

"""allees.py : où l'on marche dans la cour. Sert aux pavés (etals.py) et à la terre battue (sol_images.py)."""
import math

# De la grande porte à la grande tour, puis ce qui en part : (x, z) de part et d'autre, largeur (m).
ALLEES = [
	([(57.5, -10), (66, -10), (74, -7.5), (84, -3.2), (95.6, 0)], 3.4),
	([(76, -8.0), (78.5, -11.6), (81, -12.6)], 2.4),  # vers Isaure et Thibault
	([(93.7, -28.4), (93.7, -20), (92.6, -10), (91, -2)], 2.2),  # la porte de gauche
	([(93.7, 28.4), (93.7, 20), (92.6, 10), (91, 1)], 2.2),  # la porte de droite
	([(92.8, 13), (86, 17.4), (80, 18.6), (80, 20.6)], 2.0),  # la forge
	([(93.3, -17), (98.2, -17)], 2.4),  # l'arène
]
PLACETTES = [(80.5, -12.0, 6.6, 1.9), (66.2, -1.7, 2.6, 1.3), (80, 20.2, 4.2, 1.2)]  # x, z, demi-longueur, demi-largeur


def _distance(x, z):
	"""Négative sur les pavés, positive dehors (m)."""
	mieux = 99.0
	for points, large in ALLEES:
		for (ax, az), (bx, bz) in zip(points, points[1:]):
			t = max(0, min(1, ((x - ax) * (bx - ax) + (z - az) * (bz - az)) / ((bx - ax) ** 2 + (bz - az) ** 2)))
			mieux = min(mieux, math.hypot(x - ax - t * (bx - ax), z - az - t * (bz - az)) - large / 2)
	for cx, cz, a, b in PLACETTES:
		mieux = min(mieux, max(abs(x - cx) - a, abs(z - cz) - b))
	return mieux

"""Fait hurler toute la foule ensemble, avec les cris de gobelins déjà dans le jeu.

	blender --background --factory-startup --python outils/mines_decor/hurlement.py -- <racine du jeu>

Dix-huit voix, plus graves ou plus aiguës, partent presque au même instant.
Ses 400 ms les plus fortes sont à -10 dB, contre -16 dB pour les autres sons des mines.
Les cris viennent d'un seul enregistrement CC0 : assets/sons/mines/License.txt.
"""

import os
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import sons  # noqa: E402

NOM = "gobelins_hurlement"
CRIS = ["gobelins_cri_%d" % i for i in range(1, 7)]
VOIX = 18
DUREE_S = 1.5
DEPART_S = 0.07  # entre la première voix et la dernière
TONS = (0.72, 1.2)
CIBLE_DB = -10.0


def au_ton(x, ton):
	"""Plus grave et plus long, ou plus aigu et plus court."""
	return np.interp(np.arange(0.0, len(x) - 1.0, ton), np.arange(len(x)), x).astype(np.float32)


def le_plus_fort(x, debit, duree):
	"""Là où le cri est lancé : la fenêtre la plus forte, prise un peu avant."""
	n = min(int(duree * debit), len(x) - 1)
	cumul = np.concatenate([[0.0], np.cumsum(x.astype(np.float64) ** 2)])
	debut = int(np.argmax(cumul[n:] - cumul[:-n]))
	return x[debut:debut + n]


def principal(racine):
	hasard = np.random.default_rng(12)
	dossier = os.path.join(racine, sons.SONS)
	cris = []
	for nom in CRIS:
		x, debit = sons.lire(os.path.join(dossier, nom + ".ogg"))
		cris.append(x.mean(1))
	total = np.zeros((int(DUREE_S * debit), 2), dtype=np.float32)
	for i in range(VOIX):
		ton = TONS[0] + (TONS[1] - TONS[0]) * i / (VOIX - 1)
		voix = le_plus_fort(au_ton(cris[i % len(cris)], ton), debit, DUREE_S)
		voix = voix / np.sqrt((voix ** 2).mean())
		depart = int(hasard.uniform(0.0, DEPART_S) * debit)
		place = hasard.uniform(0.15, 0.85)
		bout = voix[:len(total) - depart]
		total[depart:depart + len(bout), 0] += bout * np.cos(place * np.pi / 2.0)
		total[depart:depart + len(bout), 1] += bout * np.sin(place * np.pi / 2.0)
	total = sons.filtrer(total, debit, bas=90.0)
	entree, sortie = int(0.012 * debit), int(0.45 * debit)
	total[:entree] *= np.linspace(0.0, 1.0, entree, dtype=np.float32)[:, None]
	total[-sortie:] *= (np.cos(np.linspace(0.0, np.pi, sortie)) * 0.5 + 0.5).astype(np.float32)[:, None]
	for _ in range(6):
		total = sons.limiter(total * (10 ** (CIBLE_DB / 20.0) / sons.fort(total, debit)), debit)
	sons.ecrire(total, debit, os.path.join(dossier, NOM + ".ogg"))


if __name__ == "__main__":
	principal(*sys.argv[sys.argv.index("--") + 1:])

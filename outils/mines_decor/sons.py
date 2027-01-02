"""Coupe, met au même volume et boucle les sons des mines.

	blender --background --factory-startup --python outils/mines_decor/sons.py -- <dossier des originaux> <racine du jeu> [nom...]

Les fichiers téléchargés sont seulement lus. Volumes visés, pris sur les sons déjà dans le jeu :
un événement a ses 400 ms les plus fortes à -16 dB, une boucle d'ambiance -22 dB en moyenne, une
musique -13 dB. Les pointes sont rabattues à -2,5 dB. Un événement est en une voie, pour venir d'un endroit.
Pages, auteurs et licences : assets/sons/mines/License.txt et assets/musiques/mines/License.txt.
"""

import functools
import os
import sys

import aud
import numpy as np

PLAFOND = 10 ** (-2.5 / 20.0)  # l'ogg dépasse un peu : à l'arrivée, jamais plus de 0 dB
SONS, MUSIQUES = "assets/sons/mines", "assets/musiques/mines"

# nom -> fichier, début et fin (s). La coupe se cale d'elle-même sur le calme le plus proche.
EVENEMENTS = {
	"tambour_geant_coup": ("son-tambour-geant/tambour-geant.mp3", 0.2, 1.72),
	"tambour_geant_annonce": ("son-tambour-geant/tambour-geant.mp3", 0.2, 6.0),
	"tambours_annonce": ("son-tambours-macleod/big-drumming.mp3", 0.6, 6.25),
	"gobelins_cri_1": ("son-gobelins-sauvages/gobelins-melee.mp3", 0.3, 2.3),
	"gobelins_cri_2": ("son-gobelins-sauvages/gobelins-melee.mp3", 2.6, 4.75),
	"gobelins_cri_3": ("son-gobelins-sauvages/gobelins-melee.mp3", 5.35, 7.0),
	"gobelins_cri_4": ("son-gobelins-sauvages/gobelins-melee.mp3", 13.1, 14.6),
	"gobelins_cri_5": ("son-gobelins-sauvages/gobelins-melee.mp3", 20.3, 22.6),
	"gobelins_cri_6": ("son-gobelins-sauvages/gobelins-melee.mp3", 25.6, 27.5),
	"troll_grognement_1": ("son-troll-grognements/troll-grognements.mp3", 1.05, 4.35),
	"troll_grognement_2": ("son-troll-grognements/troll-grognements.mp3", 9.55, 10.75),
	"troll_grognement_3": ("son-troll-grognements/troll-grognements.mp3", 11.15, 13.5),
	"troll_grognement_4": ("son-troll-grognements/troll-grognements.mp3", 15.95, 17.8),
	"troll_grognement_5": ("son-troll-grognements/troll-grognements.mp3", 20.45, 23.65),
	"troll_grognement_6": ("son-troll-grognements/troll-grognements.mp3", 26.9, 29.8),
	"troll_grognement_court_1": ("son-troll-grognements/troll-grognements.mp3", 4.95, 5.95),
	"troll_grognement_court_2": ("son-troll-grognements/troll-grognements.mp3", 6.4, 7.15),
	"troll_voix_1": ("son-troll-voix-humaine/troll-voix-humaine.mp3", 0.45, 1.75),
	"troll_voix_2": ("son-troll-voix-humaine/troll-voix-humaine.mp3", 1.75, 3.95),
	"troll_voix_3": ("son-troll-voix-humaine/troll-voix-humaine.mp3", 5.95, 7.4),
	"demon_rugissement_1": ("son-demon-rugissements-judy/demon-rugissements.mp3", 0.1, 5.9),
	"demon_rugissement_2": ("son-demon-rugissements-judy/demon-rugissements.mp3", 6.7, 10.0),
	"demon_rugissement_3": ("son-demon-rugissements-judy/demon-rugissements.mp3", 11.75, 14.2),
	"demon_rugissement_4": ("son-demon-rugissements-judy/demon-rugissements.mp3", 18.4, 20.4),
	"demon_rugissement_long": ("son-demon-rugissements-judy/demon-rugissements.mp3", 33.1, 36.4),
	"demon_feu_1": ("son-demon-souffle-de-feu/demon-souffle-de-feu.mp3", 3.8, 7.95),
	"demon_feu_2": ("son-demon-souffle-de-feu/demon-souffle-de-feu.mp3", 9.0, 13.2),
	"demon_feu_3": ("son-demon-souffle-de-feu/demon-souffle-de-feu.mp3", 14.4, 18.7),
	"demon_feu_4": ("son-demon-souffle-de-feu/demon-souffle-de-feu.mp3", 25.0, 29.2),
	"porte_belier_1": ("son-porte-belier-chateau/belier-porte-de-chateau.mp3", 0.3, 1.35),
	"porte_belier_2": ("son-porte-belier-chateau/belier-porte-de-chateau.mp3", 1.35, 2.95),
	"porte_belier_3": ("son-porte-belier-chateau/belier-porte-de-chateau.mp3", 4.15, 5.2),
	"porte_belier_4": ("son-porte-belier-chateau/belier-porte-de-chateau.mp3", 14.3, 15.5),
	"porte_belier_5": ("son-porte-belier-chateau/belier-porte-de-chateau.mp3", 19.2, 20.5),
	"porte_coup_1": ("son-porte-belier-lourde/belier-porte-lourde.wav", 0.65, 1.6),
	"porte_coup_2": ("son-porte-belier-lourde/belier-porte-lourde.wav", 2.1, 3.2),
	"porte_coup_3": ("son-porte-belier-lourde/belier-porte-lourde.wav", 3.65, 4.8),
	"porte_coup_4": ("son-porte-belier-lourde/belier-porte-lourde.wav", 6.85, 7.9),
	"porte_coup_5": ("son-porte-belier-lourde/belier-porte-lourde.wav", 9.8, 10.49),
	"porte_brisee": ("son-porte-brisee/porte-en-bois-brisee.mp3", 0.15, 2.95),
	"feu_rafale": ("son-rafale-eteint-torche/rafale.wav", 0.0, 2.4),
	"caverne_goutte_1": ("son-caverne-goutte/caverne-goutte.mp3", 13.95, 14.6),
	"caverne_goutte_2": ("son-caverne-goutte/caverne-goutte.mp3", 14.95, 15.6),
	"caverne_goutte_3": ("son-caverne-goutte/caverne-goutte.mp3", 16.2, 16.9),
	"caverne_goutte_4": ("son-caverne-goutte/caverne-goutte.mp3", 18.55, 19.3),
	"caverne_goutte_5": ("son-caverne-goutte/caverne-goutte.mp3", 19.8, 20.6),
	"caverne_goutte_6": ("son-caverne-goutte/caverne-goutte.mp3", 23.9, 24.6),
	"fouet_claquement": ("son-fouet-claquement/fouet-claquement.wav", 0.0, 1.2),
	"fouet_sec": ("son-fouet-koenig/fouet-koenig.ogg", 0.1, 0.85),
	"fouet_serie_1": ("son-fouet-serie/fouet-serie.mp3", 6.85, 7.8),
	"fouet_serie_2": ("son-fouet-serie/fouet-serie.mp3", 8.65, 9.45),
	"fouet_serie_3": ("son-fouet-serie/fouet-serie.mp3", 9.7, 10.5),
	"fouet_serie_4": ("son-fouet-serie/fouet-serie.mp3", 11.45, 12.35),
	"fouet_serie_5": ("son-fouet-serie/fouet-serie.mp3", 13.95, 14.8),
	"fouet_tournoie": ("son-fouet-serie/fouet-serie.mp3", 0.0, 5.1),
}

# nom -> fichier, début, durée, raccord (s), puis on ne garde que de tel à tel grave ou aigu (Hz).
# Un bruit sans rythme : un long fondu suffit.
BOUCLES = {
	"feu_crepitement_boucle": ("son-flammes-crepitement/flammes-crepitement.wav", 0.0, 10.4, 1.0, 40.0, None),
	"feu_grondement_boucle": ("son-flammes-grondement/flammes-grondement.mp3", 2.0, 20.0, 2.0, 70.0, None),
	"caverne_grondement_boucle": ("son-caverne-grondement-boucle/caverne-grondement-boucle.wav", 0.0, 5.9, 1.0, 40.0, None),
	"caverne_vraie_boucle": ("son-vraie-grotte/vraie-grotte.mp3", None, 60.0, 3.0, 40.0, 3000.0),
	"gobelins_foule_boucle": ("son-gobelins-sauvages/gobelins-melee.mp3", 0.4, 22.0, 1.5, 40.0, None),
}

# nom -> fichier, durée mini et maxi, début possible (s), grave et aigu gardés (Hz), dossier,
# moyenne visée (dB), battements par minute s'ils sont connus : la boucle tombe alors sur une mesure entière.
RYTHMES = {
	"tambour_geant_boucle": ("son-tambour-geant/tambour-geant.mp3", 10.0, 20.0, (0.2, 8.0), 35.0, None, SONS, -22.0, None),
	"tambours_loin_boucle": ("son-tambours-macleod/big-drumming.mp3", 24.0, 50.0, (7.0, 150.0), 70.0, 900.0, SONS, -22.0, 104.0),
	"demon_boucle": ("son-musique-clash-defiant/clash-defiant.mp3", 90.0, 150.0, (0.0, 200.0), 25.0, None, MUSIQUES, -13.0, 170.0),
}


def db(valeur):
	return 20.0 * np.log10(max(float(valeur), 1e-7))


@functools.lru_cache(2)
def lire(chemin):
	son = aud.Sound(chemin)
	return np.array(son.data(), dtype=np.float32), int(son.specs[0])


def filtrer(x, debit, bas=None, haut=None):
	"""Retire ce qui est sous [bas] Hz et étouffe au-dessus de [haut] Hz."""
	hz = np.fft.rfftfreq(len(x), 1.0 / debit)
	garde = np.ones_like(hz)
	if bas:
		garde *= 1.0 / np.sqrt(1.0 + (bas / np.maximum(hz, 1e-3)) ** 8)
	if haut:
		garde *= 1.0 / np.sqrt(1.0 + (hz / haut) ** 4)
	return np.fft.irfft(np.fft.rfft(x, axis=0) * garde[:, None], len(x), axis=0).astype(np.float32)


def fort(x, debit):
	"""Le niveau des 400 ms les plus fortes. Un son plus court est compté comme s'il durait 400 ms."""
	fenetre = int(debit * 0.4)
	cumul = np.concatenate([[0.0], np.cumsum((x.astype(np.float64) ** 2).mean(1))])
	if len(x) <= fenetre:
		return np.sqrt(cumul[-1] / fenetre)
	return np.sqrt((cumul[fenetre:] - cumul[:-fenetre]).max() / fenetre)


def limiter(x, debit):
	"""Rabat les pointes sans les écraser : le volume baisse 5 ms avant et remonte après."""
	pointe = np.abs(x).max(1)
	if pointe.max() <= PLAFOND:
		return x
	voulu = np.minimum(1.0, PLAFOND / np.maximum(pointe, 1e-6))
	large = int(debit * 0.005)
	borde = np.pad(voulu, large, constant_values=1.0)
	mini = np.lib.stride_tricks.sliding_window_view(borde, 2 * large + 1).min(1)
	doux = np.convolve(np.pad(mini, large, mode="edge"), np.ones(2 * large + 1) / (2 * large + 1), "valid")
	return x * np.minimum(doux, voulu)[:, None].astype(np.float32)


def ecrire(x, debit, chemin, debit_voulu=112000):
	os.makedirs(os.path.dirname(chemin), exist_ok=True)
	voies = x.shape[1]
	aud.Sound.buffer(np.ascontiguousarray(x, dtype=np.float32), debit).write(chemin, debit, voies, aud.FORMAT_FLOAT32, aud.CONTAINER_OGG, aud.CODEC_VORBIS, 96000 if voies == 1 else debit_voulu)


def caler(m, debit, instant, portee=0.12):
	"""Le moment le plus calme autour de [instant]."""
	pas = int(debit * 0.01)
	debut = max(0, int((instant - portee) * debit))
	bout = m[debut:int((instant + portee) * debit)]
	n = len(bout) // pas
	if n < 3:
		return max(0, min(len(m), int(instant * debit)))
	return debut + int(np.argmin((bout[:n * pas].reshape(n, pas) ** 2).mean(1))) * pas


def evenement(x, debit, debut, fin):
	m = filtrer(x.mean(1, keepdims=True), debit, bas=35.0)
	a, b = caler(m[:, 0], debit, debut), caler(m[:, 0], debit, fin)
	m = m[a:b].copy()
	# Rien d'inutile devant : le son part au plus 15 ms après l'appel.
	e = np.abs(m[:, 0])
	premier = int(np.argmax(e > e.max() * 10 ** (-32 / 20)))
	m = m[max(0, premier - int(debit * 0.015)):]
	entree, sortie = int(debit * 0.004), int(min(0.25 * debit, len(m) * 0.25))
	m[:entree] *= np.linspace(0.0, 1.0, entree, dtype=np.float32)[:, None]
	m[-sortie:] *= (np.cos(np.linspace(0.0, np.pi, sortie)) * 0.5 + 0.5).astype(np.float32)[:, None]
	for _ in range(3):  # la pointe rabattue, le niveau se reprend
		m = limiter(m * (10 ** (-16.0 / 20.0) / fort(m, debit)), debit)
	return m


def boucler(x, debit, debut, duree, raccord, pareil=False):
	"""La fin se fond dans le début : le premier point suit exactement le dernier."""
	a, n, k = int(debut * debit), int(duree * debit), int(raccord * debit)
	sortie = x[a:a + n].copy()
	part = np.linspace(0.0, 1.0, k, dtype=np.float32)[:, None]
	monte, descend = (part, 1.0 - part) if pareil else (np.sin(part * np.pi / 2.0), np.cos(part * np.pi / 2.0))
	sortie[:k] = sortie[:k] * monte + x[a + n:a + n + k] * descend
	return sortie


def couture_au_calme(x, debit):
	"""Fait commencer la boucle à son instant le plus calme : l'ogg se trompe un peu au premier point d'un son fort."""
	pas = int(debit * 0.005)
	n = len(x) // pas
	e = (x[:n * pas] ** 2).reshape(n, pas, -1).mean((1, 2))
	e = e + np.roll(e, 1) + np.roll(e, -1)
	i = int(np.argmin(e)) * pas
	autour = np.abs(np.take(x, np.arange(i - pas, i + pas), axis=0, mode="wrap")).max(1)
	return np.roll(x, -(i - pas + int(np.argmin(autour))), axis=0)


def passage_calme(x, debit, duree):
	"""Le passage le plus régulier : pas de pas, pas de choc au milieu d'une ambiance."""
	m = x.mean(1)
	n = len(m) // debit
	e = np.array([db(np.sqrt((m[i * debit:(i + 1) * debit] ** 2).mean())) for i in range(n)])
	large = int(duree) + 1
	return float(min(range(5, n - large - 5), key=lambda i: e[i:i + large].max() - np.median(e[i:i + large])))


def traits(x, debit, pas):
	"""Ce qu'on entend à chaque instant : la force de 32 bandes, des graves aux aigus."""
	m = x.mean(1)
	taille = 4096
	n = (len(m) - taille) // pas
	bords = np.unique(np.geomspace(3, taille // 2, 33).astype(int))
	sortie = np.empty((n, len(bords) - 1), dtype=np.float32)
	fenetre = np.hanning(taille).astype(np.float32)
	for i in range(n):
		s = np.abs(np.fft.rfft(m[i * pas:i * pas + taille] * fenetre)) ** 2
		sortie[i] = np.log10(np.add.reduceat(s, bords[:-1])[:len(bords) - 1] + 1e-4)
	return sortie


def trouver_la_reprise(x, debit, mini, maxi, debuts, rythme):
	"""Deux moments qui se ressemblent le plus : la boucle va de l'un à l'autre."""
	pas = debit // 50
	f = traits(x, debit, pas)
	fenetre = 100 if maxi < 60 else 200  # 2 ou 4 s qui doivent se ressembler
	mieux = (1e9, 0, 0)
	mesure = 4.0 * 60.0 / rythme if rythme else 0.0
	for ecart in range(int(mini * 50), min(int(maxi * 50), len(f) - fenetre - 1)):
		if rythme and abs(ecart / 50.0 - round(ecart / 50.0 / mesure) * mesure) > 0.021:
			continue
		d = np.concatenate([[0.0], np.cumsum(((f[:-ecart] - f[ecart:]) ** 2).mean(1), dtype=np.float64)])
		moyenne = (d[fenetre:] - d[:-fenetre]) / fenetre
		a, b = int(debuts[0] * 50), int(debuts[1] * 50)
		if len(moyenne) <= a:
			continue
		i = a + int(np.argmin(moyenne[a:b]))
		if moyenne[i] < mieux[0]:
			mieux = (float(moyenne[i]), i, ecart)
	_, i, ecart = mieux
	# Au point près : le décalage où les deux ondes se superposent.
	m = x.mean(1)
	a, n = i * pas, ecart * pas
	modele = m[a:a + debit * 2]
	marge = pas * 2
	autre = m[max(0, a + n - marge):a + n + len(modele) + marge]
	taille = len(autre) + len(modele)
	accord = np.fft.irfft(np.fft.rfft(autre, taille) * np.conj(np.fft.rfft(modele, taille)), taille)[:2 * marge]
	n += int(np.argmax(accord)) - marge
	deux = m[a + n:a + n + len(modele)]
	ressemblance = float((modele[:len(deux)] * deux).sum() / np.sqrt((modele[:len(deux)] ** 2).sum() * (deux ** 2).sum()))
	return a / debit, n / debit, mieux[0], ressemblance


def moyenne_a(x, debit, cible):
	for _ in range(3):
		x = limiter(x * (10 ** (cible / 20.0) / np.sqrt((x ** 2).mean())), debit)
	return x


def principal(source, racine, *choisis):
	for nom, (fichier, debut, fin) in EVENEMENTS.items():
		if choisis and nom not in choisis:
			continue
		x, debit = lire(os.path.join(source, fichier))
		son = evenement(x, debit, debut, fin)
		ecrire(son, debit, os.path.join(racine, SONS, nom + ".ogg"))
	for nom, (fichier, debut, duree, raccord, grave, aigu) in BOUCLES.items():
		if choisis and nom not in choisis:
			continue
		x, debit = lire(os.path.join(source, fichier))
		x = filtrer(x, debit, grave, aigu)
		if debut is None:
			debut = passage_calme(x, debit, duree + raccord)
			print("BOUCLE %s prise à %.0f s" % (nom, debut))
		ecrire(couture_au_calme(moyenne_a(boucler(x, debit, debut, duree, raccord), debit, -22.0), debit), debit, os.path.join(racine, SONS, nom + ".ogg"))
	for nom, (fichier, mini, maxi, debuts, grave, aigu, dossier, cible, rythme) in RYTHMES.items():
		if choisis and nom not in choisis:
			continue
		x, debit = lire(os.path.join(source, fichier))
		debut, duree, ecart, accord = trouver_la_reprise(x, debit, mini, maxi, debuts, rythme)
		print("BOUCLE %s de %.2f s, longue de %.2f s, écart %.3f, ondes pareilles à %.0f %%" % (nom, debut, duree, ecart, accord * 100.0))
		x = filtrer(x, debit, grave, aigu)
		son = boucler(x, debit, debut, duree, 0.12, accord > 0.6)
		son = moyenne_a(son, debit, cible)
		if dossier == SONS:  # la musique garde son premier temps
			son = couture_au_calme(son, debit)
		ecrire(son, debit, os.path.join(racine, dossier, nom + ".ogg"), 160000 if dossier == MUSIQUES else 112000)


if __name__ == "__main__":
	principal(*sys.argv[sys.argv.index("--") + 1:])

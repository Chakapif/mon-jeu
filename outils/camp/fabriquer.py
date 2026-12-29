"""fabriquer.py : tente, bannière, feu de camp, cloche et son portique, or perdu, terrier.

  python3 outils/camp/fabriquer.py <photos 1k> <dossier de stone_fire_pit> [banque/camp] [pièce…]

Chaque .glb porte ses images et a la taille de l'objet qu'il remplace, à l'échelle 1 :
il suffit de changer le chemin et l'échelle là où l'ancien est chargé. Photos et foyer de
pierres : Poly Haven (CC0). Le reste est fabriqué ici.
"""
import os
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

ICI = os.path.dirname(os.path.abspath(__file__))
sys.path[:0] = [os.path.join(ICI, "../maison"), os.path.join(ICI, "../canon")]
from fabriquer_canon import lire  # noqa: E402
from formes import Hasard, Piece, bruit, ecrire  # noqa: E402

PHOTOS = {  # matière : photo, taille, saturation, couleur, mètres
	"bois": ("rough_wood", 512, 0.8, (0.70, 0.62, 0.54), (0.9, 1.5)),
	"toile": ("hessian_230", 512, 0.45, (0.80, 0.74, 0.66), (0.35, 0.35)),
	"roche": ("mossy_rock", 512, 0.28, (0.92, 0.92, 0.92), (1.1, 1.1)),
	"fer": ("rusty_metal_04", 256, 0.35, (0.42, 0.38, 0.36), (0.8, 0.8)),
	"terre": ("brown_mud_dry", 512, 0.6, (0.62, 0.56, 0.52), (1.3, 1.3)),
}


def preparer(source, noms):
	habits = {}
	for m in noms:
		if m not in PHOTOS:
			continue
		nom, taille, saturation, couleur, metres = PHOTOS[m]
		c, r, a = (np.asarray(Image.open(f"{source}/{nom}_{x}.jpg").convert("RGB"), float) / 255 for x in ("Diffuse", "nor_gl", "arm"))
		gris = c.mean(2, keepdims=True)
		c = (gris + (c - gris) * saturation) * couleur * (0.35 + 0.65 * a[..., :1])
		image = lambda x: Image.fromarray((np.clip(x, 0, 1) * 255).astype(np.uint8)).resize((taille, taille), Image.LANCZOS)
		habits[m] = {"image": image(c), "relief": image(r), "metres": metres}
	return habits


# --- La tente : deux pans de toile sur des planches croisées, à la mode du Nord -------------

LT, HT, LGT = 1.5, 2.05, 5.0  # demi-largeur, hauteur du faîte, longueur


def tente():
	p = Piece("Tente", 3)
	nz, nt = 20, 9
	z, t = np.meshgrid(np.linspace(-LGT / 2, LGT / 2, nz + 1), np.linspace(0, 1, nt + 1), indexing="ij")
	for s in (-1, 1):
		entre = np.sin(np.pi * ((z + LGT / 2) / (LGT / 4) % 1)) ** 2  # quatre attaches le long du bas
		creux = 0.13 * np.sin(np.pi * t) * (0.6 + 0.4 * np.sin(np.pi * (z / LGT + 0.5)))
		x = s * (LT * t - creux) + s * 0.02
		y = HT * (1 - t) - 0.05 * np.sin(np.pi * (z / LGT + 0.5)) * (1 - t) - creux * 0.5 + 0.10 * entre * t ** 6
		P = np.stack([x, y, z], -1)
		plis = 0.03 * bruit(np.stack([z * 1.0, t * 0.25 + s, z * 0], -1), 0.22, 5 + s) * t + 0.02 * bruit(P, 0.5, 9)
		P[..., 0] += s * plis
		clair = (1 - 0.45 * t ** 5) * (0.92 + 0.16 * bruit(P, 0.8, 3))
		p.grille("toile", P, np.stack([z, t * np.hypot(LT, HT)], -1), clair, retourner=s < 0)
	for bout, profond in ((-1, 0.0), (1, 0.0)):  # les pignons : fermé derrière, entrouvert devant
		zb = bout * (LGT / 2 - 0.05)
		n = 8
		for s in (-1, 1):
			u, v = np.meshgrid(np.linspace(0, 1, n + 1), np.linspace(0, 1, n + 1), indexing="ij")
			ouvert = 0.0 if bout < 0 else 0.62  # devant, chaque pan est ramené vers son bord
			bord = LT * v - 0.13 * np.sin(np.pi * v)
			dedans = bord * ouvert * v ** 0.5
			x = s * (dedans + (bord - dedans) * u)
			P = np.stack([x, HT * (1 - v) - 0.03, zb + 0.05 * np.sin(u * 14) * (ouvert > 0) * v + 0.02 * bruit(np.stack([x, v, x], -1), 0.4, 7)], -1)
			p.grille("toile", P, np.stack([x, v * HT], -1), (0.9 - 0.4 * v ** 4), retourner=(s * bout) > 0)
		haut = 0.42
		for s in (-1, 1):  # les planches se croisent au-dessus du faîte
			a, b = np.array([s * (LT + 0.05), -0.05, zb + bout * (0.05 + 0.03 * s)]), np.array([0, HT, zb + bout * (0.05 + 0.03 * s)])
			c = b + (b - a) / np.linalg.norm(b - a) * haut
			p.poutre("bois", a, c, 0.15, 0.045, arete=0.012, tordu=0.01, pas=0.5, ton=0.95)
	for x, y in ((0, HT - 0.02), (-LT, 0.03), (LT, 0.03)):  # la perche du faîte et celles du bas
		p.rondin("bois", (x, y, -LGT / 2 - 0.22), (x, y, LGT / 2 + 0.22), 0.042, 7, 0.7, 0.9, 0.012)
	for s in (-1, 1):  # les piquets
		for k in range(5):
			zk = -LGT / 2 + LGT / 4 * k
			p.rondin("bois", (s * (LT + 0.10), 0.16, zk), (s * (LT - 0.02), -0.12, zk), 0.022, 5, 1, 0.8, 0.003)
	p.plaque("terre", (-LT + 0.1, 0.015, LGT / 2 - 0.1), (2 * LT - 0.2, 0, 0), (0, 0, -LGT + 0.2), 4, 6, ton=0.7)
	p.ombre_boite((-4, -0.4, -5), (4, 0.0, 5))
	return p


# --- La bannière ---------------------------------------------------------------------------

def etoffe(source):
	"""Une étoffe rouge sombre, trois coups de griffe, le bas en lambeaux."""
	L, H = 256, 512
	h = Hasard(12)
	c = np.asarray(Image.open(f"{source}/hessian_230_Diffuse.jpg").convert("L").resize((L, L)), float) / 255
	c = np.concatenate([c, c])[..., None] ** 1.2 * np.array([0.42, 0.075, 0.06])
	x, y = np.meshgrid(np.arange(L) / L, np.arange(H) / H)
	sale = 0.72 + 0.3 * bruit(np.stack([x * 1.6, y * 3, x * 0], -1), 0.4, 3) - 0.35 * np.clip(y - 0.55, 0, 1)
	c *= sale[..., None]
	signe = Image.new("L", (L * 3, H * 3), 0)
	d = ImageDraw.Draw(signe)
	for k, (x0, y0, y1) in enumerate(((0.30, 0.20, 0.60), (0.50, 0.15, 0.68), (0.70, 0.20, 0.60))):
		s = np.linspace(0, 1, 24)
		mx = (x0 + 0.05 * np.sin(s * 2.6) - 0.10 * s) * L * 3
		my = (y0 + (y1 - y0) * s) * H * 3
		w = 0.036 * np.sin(np.pi * np.clip(s * 0.93 + 0.05, 0, 1)) ** 0.7 * L * 3
		d.polygon([(a - b, e) for a, b, e in zip(mx, w, my)] + [(a + b, e) for a, b, e in reversed(list(zip(mx, w, my)))], fill=255)
	s = np.asarray(signe.resize((L, H), Image.LANCZOS), float) / 255
	s *= np.clip(0.75 + 0.8 * bruit(np.stack([x * 9, y * 18, x * 0], -1), 0.9, 8), 0.15, 1)
	c = c * (1 - s[..., None]) + np.array([0.56, 0.50, 0.40]) * (0.6 + 0.5 * c[..., :1]) * s[..., None]
	bas = 0.90 + 0.05 * bruit(np.stack([x * 9, x * 0, x * 0], -1), 1.0, 4) + 0.045 * bruit(np.stack([x * 31, x * 0, x * 0], -1), 1.0, 6)
	fentes = np.ones_like(x)
	for _ in range(5):
		x0, haut, l = h.entre(0.08, 0.92), h.entre(0.70, 0.86), h.entre(0.012, 0.03)
		fentes *= ~((np.abs(x - x0 - 0.02 * np.sin(y * 20)) < l * np.clip((y - haut) * 6, 0, 1)) & (y > haut))
	a = ((y < bas) * fentes * (np.abs(x - 0.5) < 0.485 + 0.012 * bruit(np.stack([y * 22, y * 0, y * 0], -1), 1.0, 5)))
	return Image.fromarray((np.clip(np.concatenate([c, a[..., None]], -1), 0, 1) * 255).astype(np.uint8), "RGBA")


def banniere():
	p = Piece("Banniere", 5)
	H, y0, L, B = 3.35, 3.05, 0.98, 1.95
	p.rondin("bois", (0, -0.25, 0), (0.02, H, 0), 0.042, 8, 0.6, 0.95, 0.012, True, 0.25)
	p.rondin("bois", (-L / 2 - 0.08, y0 + 0.02, 0.05), (L / 2 + 0.08, y0 - 0.01, 0.05), 0.026, 6, 0.4, 0.9, 0.008)
	for s in (-1, 1):  # la corde qui la serre
		p.rondin("toile", (s * 0.055, y0 - 0.05, -0.03 * s), (-s * 0.055, y0 + 0.07, 0.07), 0.013, 5, 1, 0.8, 0)
	p.pierre("fer", (0.02, H + 0.13, 0), (0.07, 0.30, 0.028), 0, 2, 0.45, 0.02, 0.9)
	n, m = 9, 15
	u, v = np.meshgrid(np.linspace(0, 1, n + 1), np.linspace(0, 1, m + 1), indexing="ij")
	z = 0.085 + 0.055 * np.sin(u * 7.5 + v * 1.6) * (0.25 + v) + 0.10 * v ** 2 * np.sin(u * 3 + 0.6)
	P = np.stack([(u - 0.5) * L * (1 - 0.05 * v), y0 - v * B - 0.02 * np.cos(u * 25) * (v < 0.01), z], -1)
	p.grille("etoffe", P, np.stack([u, v], -1), 0.9 + 0.1 * np.sin(u * 7.5 + v * 1.6 + 1), retourner=True)
	return p


# --- Le feu de camp ------------------------------------------------------------------------

def feu():
	p = Piece("Feu", 6)
	for k in range(8):
		w = k * 2 * np.pi / 8 + p.h.entre(-0.2, 0.2)
		pied, l = p.h.entre(0.34, 0.44), p.h.entre(0.05, 0.12)
		a = np.array([pied * np.cos(w), 0.10, pied * np.sin(w)])
		b = np.array([-l * np.cos(w + 0.4), p.h.entre(0.42, 0.56), -l * np.sin(w + 0.4)])
		p.rondin("bois", a, b, p.h.entre(0.026, 0.045), 7, 0.25, p.h.entre(0.10, 0.22), 0.018, True, 0.3)
	for k in range(4):  # des bûches tombées, encore brunes d'un bout
		w = k * 1.7 + 0.5
		p.rondin("bois", (0.40 * np.cos(w), 0.12, 0.40 * np.sin(w)), (0.05 * np.cos(w + 2), 0.13, 0.05 * np.sin(w + 2)), 0.045, 7, 0.3, 0.3, 0.012)
	return p


# --- La cloche et son portique -------------------------------------------------------------

def tour_de(p, matiere, profil, m=28, ton=1.0):
	"""Une forme tournée : profil [(rayon, y)], de haut en bas pour un dehors, de bas en haut pour un dedans."""
	w = np.linspace(0, 2 * np.pi, m + 1)
	R, Y = np.array(profil, float).T
	P = np.stack([R[:, None] * np.cos(w), np.repeat(Y[:, None], m + 1, 1), R[:, None] * np.sin(w)], -1)
	s = np.concatenate([[0], np.cumsum(np.hypot(np.diff(R), np.diff(Y)))])
	UV = np.stack(np.broadcast_arrays(w[None] * 0.35, s[:, None]), -1)
	p.grille(matiere, P, UV, ton(P) if callable(ton) else ton, retourner=True, boucle=True)


def cloche():
	"""L'axe du balancier est à l'origine ; la cloche pend dessous."""
	p = Piece("Cloche", 8)
	vieux = lambda P: 0.80 + 0.2 * bruit(P, 0.12, 4) - 0.25 * np.clip(bruit(P * [1, 0.35, 1], 0.2, 9), 0, 1)
	dehors = [(0.03, -0.20), (0.13, -0.205), (0.205, -0.235), (0.245, -0.29), (0.258, -0.33), (0.268, -0.335), (0.268, -0.352), (0.262, -0.36),
		(0.272, -0.45), (0.288, -0.58), (0.312, -0.70), (0.348, -0.82), (0.362, -0.85), (0.374, -0.855), (0.378, -0.875), (0.374, -0.89),
		(0.412, -0.95), (0.455, -1.005), (0.478, -1.04), (0.476, -1.065), (0.455, -1.075)]
	tour_de(p, "bronze", dehors, 28, vieux)
	tour_de(p, "bronze", [(0.455, -1.075), (0.415, -1.03), (0.34, -0.90), (0.27, -0.66), (0.235, -0.40), (0.02, -0.27)], 20, 0.45)
	for w in np.arange(4) * np.pi / 2 + np.pi / 4:  # les anses
		c, s = np.cos(w), np.sin(w)
		p.poutre("bronze", (0.13 * c, -0.21, 0.13 * s), (0.07 * c, -0.09, 0.07 * s), 0.05, 0.035, arete=0.01, tordu=0.002, pas=1, ton=0.8)
	p.poutre("bois", (-0.42, 0.0, 0), (0.42, 0.0, 0), 0.20, 0.20, arete=0.03, tordu=0.008, ton=0.85)  # le mouton
	for x in (-0.13, 0.13):
		for z in (-0.108, 0.108):
			p.poutre("fer", (x, 0.10, z), (x * 0.85, -0.235, z * 0.7), 0.045, 0.014, arete=0.003, tordu=0.002, pas=1, ton=1.0)
		p.poutre("fer", (x, 0.107, -0.115), (x, 0.107, 0.115), 0.045, 0.014, vers=(0, 1, 0), arete=0.003, tordu=0, pas=1, ton=1.0)
	for s in (-1, 1):
		p.rondin("fer", (s * 0.40, 0, 0), (s * 0.90, 0, 0), 0.026, 8, 1, 1.0, 0)
	p.rondin("fer", (0, -0.27, 0), (0, -1.00, 0), 0.016, 6, 1, 0.9, 0)  # le battant
	p.pierre("fer", (0, -1.02, 0), (0.12, 0.15, 0.12), 0, 3, 0.95, 0.0, 0.9)
	return p


def portique():
	"""Les mêmes bois que cloche.gd : poutre à 2,70 m, poteaux à 0,95 m du milieu."""
	p = Piece("Portique", 9)
	H, E = 2.7, 0.95
	for s in (-1, 1):
		p.poutre("bois", (s * E, 0, 0), (s * E, H - 0.05, 0), 0.21, 0.21, arete=0.03, tordu=0.012)
		p.poutre("bois", (s * E, 0.1, -0.68), (s * E, 0.1, 0.68), 0.24, 0.2, vers=(0, 1, 0), arete=0.03, tordu=0.01)
		for z in (-1, 1):
			p.poutre("bois", (s * E, 0.16, z * 0.60), (s * E, 0.90, z * 0.06), 0.12, 0.12, vers=(1, 0, 0), arete=0.018, tordu=0.008)
		p.poutre("bois", (s * (E - 0.06), 2.12, 0), (s * (E - 0.52), H - 0.06, 0), 0.12, 0.13, arete=0.018, tordu=0.008)
		for y in (0.24, 2.50):
			for z in (-0.112, 0.112):
				p.poutre("fer", (s * E - 0.115, y, z), (s * E + 0.115, y, z), 0.06, 0.012, arete=0.003, tordu=0, pas=1, ton=1.0)
	p.poutre("bois", (-E - 0.36, H + 0.02, 0), (E + 0.36, H + 0.02, 0), 0.25, 0.25, arete=0.035, tordu=0.014)
	for s in (-1, 1):  # un petit toit de planches
		c = np.array([0, H + 0.27, s * 0.24])
		p.poutre("bois", c - [E + 0.42, 0, 0], c + [E + 0.42, 0, 0], 0.56, 0.035, vers=(0, 0.86, s * 0.5), arete=0.008, tordu=0.012, pas=0.4, ton=0.7)
	for s in (-1, 1):
		p.poutre("bois", (s * E, H + 0.1, 0), (s * E, H + 0.36, 0), 0.1, 0.1, arete=0.012, tordu=0)
	p.ombre_boite((-3, -0.4, -3), (3, 0, 3))
	return p


# --- L'or perdu et le terrier --------------------------------------------------------------

def piece_d_or(p, ou, incline, rayon, metal):
	"""Une pièce battue à la main : un disque épais, pas tout à fait rond."""
	n = 11
	w = np.linspace(0, 2 * np.pi, n + 1)
	r = rayon * (1 + 0.07 * np.sin(w * 3 + p.h.entre(0, 6)))
	r[-1] = r[0]
	e = rayon * 0.11
	ax, az = incline
	M = np.array([[1, 0, 0], [0, np.cos(ax), -np.sin(ax)], [0, np.sin(ax), np.cos(ax)]]) @ np.array([[np.cos(az), -np.sin(az), 0], [np.sin(az), np.cos(az), 0], [0, 0, 1]])
	ton = p.h.entre(0.7, 1.1)
	rang = lambda f, y: np.stack([r * f * np.cos(w), np.full(n + 1, y), r * f * np.sin(w)], -1) @ M.T + ou
	P = np.stack([rang(0.0, e * 0.7), rang(0.72, e * 0.7), rang(0.80, e * 1.15), rang(1.0, e), rang(1.0, -e)])
	T = np.stack([np.full(n + 1, ton), np.full(n + 1, ton), np.full(n + 1, ton * 1.05), np.full(n + 1, ton * 0.9), np.full(n + 1, ton * 0.5)])
	p.grille(metal, P, P[..., [0, 2]], T, retourner=True)


def or_perdu():
	"""Une bourse crevée et ses pièces, large de 50 cm : elle se voit dans l'herbe."""
	p = Piece("Or", 14)
	k, m = 9, 15
	v, w = np.linspace(0, 1, k), np.linspace(0, 2 * np.pi, m)
	profil = np.array([[0.02, 0.0], [0.095, 0.012], [0.125, 0.055], [0.12, 0.10], [0.085, 0.145], [0.042, 0.172], [0.038, 0.185], [0.062, 0.215], [0.075, 0.225]])
	P = np.array([[(r * np.cos(a) * 1.15, y, r * np.sin(a)) for a in w] for r, y in profil])
	plis = 0.012 * np.sin(w * 7)[None] * np.clip(np.abs(np.arange(k) - 2) / 4, 0.2, 1)[:, None]
	P[..., [0, 2]] *= (1 + plis / 0.1)[..., None]
	c, s = np.cos(1.05), np.sin(1.05)  # couchée sur le côté
	P = P @ np.array([[c, -s, 0], [s, c, 0], [0, 0, 1]]).T
	P[..., 1] = np.maximum(P[..., 1] - P[..., 1].min(), 0.0)
	P[..., 0] += 0.14
	P[:, -1] = P[:, 0]
	p.grille("toile", P, np.stack(np.broadcast_arrays(w[None] * 0.1, v[:, None] * 0.35), -1), 0.55, boucle=True)
	for i in range(34):
		loin = p.h.entre(0, 1) ** 0.6
		a = p.h.entre(0, 2 * np.pi)
		x, z = -0.10 + 0.23 * loin * np.cos(a), 0.20 * loin * np.sin(a)
		tas = max(0.0, 1 - loin * 1.2)
		piece_d_or(p, np.array([x, 0.008 + p.h.entre(0, 0.075) * tas, z]), (p.h.entre(-0.5, 0.5) * (0.3 + tas), p.h.entre(-0.5, 0.5) * (0.3 + tas)),
			p.h.entre(0.026, 0.036), "argent" if i % 4 == 3 else "or")
	p.ombre_boite((-1, -0.3, -1), (1, 0.0, 1))
	return p


def terrier():
	"""Un trou sous la terre retournée, ouvert vers +z : mêmes places que terrier.gd."""
	p = Piece("Terrier", 17)
	n, m = 14, 30
	v, w = np.linspace(0.0, 1.0, n), np.linspace(0, 2 * np.pi, m)
	y, r = np.sin(v * np.pi / 2), np.cos(v * np.pi / 2)
	P = np.stack([1.75 * r[:, None] * np.cos(w), np.repeat(0.92 * y[:, None], m, 1), -0.6 + 1.35 * r[:, None] * np.sin(w)], -1)
	P[..., [0, 2]] += 0.16 * np.stack([bruit(P, 0.6, 2), bruit(P, 0.6, 3)], -1)
	P[..., 1] = P[..., 1] * (1 + 0.22 * bruit(P, 0.7, 4)) + 0.05 * bruit(P, 0.22, 5) - 0.06
	P[:, -1] = P[:, 0]
	p.grille("terre", P, np.stack([P[..., 0] + P[..., 2] * 0.3, P[..., 2] * 0.9 - P[..., 1]], -1), 0.95, retourner=False, boucle=True)
	matiere, points, uv, T, ton, boucle = p.morceaux[-1]
	M = points[T].mean(1)  # le trou : la terre y est ôtée
	T = T[(np.hypot(M[:, 0] / 0.60, (M[:, 1] - 0.22) / 0.62) > 1) | (M[:, 2] < 0)]
	p.morceaux[-1] = (matiere, points, uv, T, ton, boucle)
	q = np.linspace(-1, 1, 9)
	a, b = np.meshgrid(q, q, indexing="ij")
	c = np.stack([a * np.sqrt(1 - b * b / 2), b * np.sqrt(1 - a * a / 2)], -1)
	p.grille("noir", np.stack([c[..., 0] * 0.72, 0.24 + c[..., 1] * 0.66, np.full_like(a, 0.36) - 0.7 * (1 - (c ** 2).sum(-1).clip(0, 1))], -1), c, 1.0)
	for k in range(9):  # l'arche de pierres
		t = np.pi * (k + 0.5) / 9
		g = p.h.entre(0.30, 0.44)
		p.pierre("roche", (0.76 * np.cos(t), 0.10 + 0.74 * np.sin(t), 0.44 - 0.16 * np.sin(t) + p.h.entre(-0.06, 0.08)), (g * 1.15, g * 0.85, g * 1.1),
			t + p.h.entre(-0.4, 0.4), 3, 0.42, 0.13, vrille=0.4)
	for x, z, g in ((-1.25, 0.55, 0.42), (1.2, 0.5, 0.38), (-0.95, 0.85, 0.24), (0.95, 0.9, 0.2), (1.45, -0.5, 0.5), (-1.5, -0.6, 0.46), (0.3, 1.0, 0.13), (-0.2, 0.95, 0.1)):
		p.pierre("roche", (x, g * 0.22, z), (g * 1.2, g * 0.8, g), p.h.entre(0, 3), 3, 0.45, 0.15, vrille=0.3)
	for k in range(7):  # des racines pendent devant le noir
		x = p.h.entre(-0.45, 0.45)
		haut = 0.12 + 0.72 * np.sqrt(1 - (x / 0.8) ** 2)
		p.rondin("bois", (x, haut, 0.34), (x + p.h.entre(-0.12, 0.12), haut - p.h.entre(0.18, 0.45), 0.44), 0.014, 5, 0.12, 0.5, 0.02, False, 0.7)
	p.ombre_boite((-4, -0.4, -4), (4, -0.02, 4))
	return p


METAUX = {
	"bronze": {"couleur": (0.27, 0.19, 0.10), "metal": 0.75, "rugueux": 0.52},
	"or": {"couleur": (0.72, 0.50, 0.17), "metal": 0.85, "rugueux": 0.38},
	"argent": {"couleur": (0.55, 0.54, 0.50), "metal": 0.85, "rugueux": 0.42},
	"noir": {"couleur": (0.012, 0.010, 0.008), "rugueux": 1.0},
}
PIECES = {"tente": tente, "banniere": banniere, "feu_de_camp": feu, "cloche": cloche, "portique": portique, "or_perdu": or_perdu, "terrier": terrier}


def patine(matiere, P, N, clair):
	"""Le vert-de-gris coule sur le bronze ; l'or et l'argent sont ternes dans les creux."""
	C = np.ones((len(P), 3))
	if matiere == "bronze":
		vert = np.clip(bruit(P * [1, 0.3, 1], 0.10, 21) * 1.2 + 0.7 * (1 - clair), 0, 0.85)
		C = C * (1 - vert[:, None]) + vert[:, None] * np.array([0.62, 1.0, 0.95])
	elif matiere in ("or", "argent"):
		C *= (0.55 + 0.45 * np.clip(bruit(P, 0.018, 5) + 0.6, 0, 1))[:, None]
	return C


def foyer(dossier):
	"""Le cercle de pierres, ses cendres au ras du sol."""
	P, N, UV, T = lire(dossier, "stone_fire_pit_1k.gltf", "stone_fire_pit.bin")["stone_fire_pit"]
	image = lambda x: Image.open(f"{dossier}/textures/stone_fire_pit_{x}_1k.jpg").convert("RGB")
	return (P * 0.95 + [0.01, 0.13, 0], N, UV, np.ones_like(P), T), {"image": image("diff").resize((1024, 1024)), "relief": image("nor_gl").resize((512, 512))}


if __name__ == "__main__":
	photos, pierres = sys.argv[1:3]
	dossier = sys.argv[3] if len(sys.argv) > 3 else "banque/camp"
	for nom in sys.argv[4:] or PIECES:
		piece = PIECES[nom]()
		rendu = piece.finir(portee=0.35, salir=patine)
		habits = {**METAUX, **preparer(photos, rendu)}
		if nom == "feu_de_camp":
			rendu["foyer"], habits["foyer"] = foyer(pierres)
		if nom == "banniere":
			habits["etoffe"] = {"image": etoffe(photos), "deux_faces": True, "decoupe": True}
		for m in ("toile", "or", "argent"):
			habits.setdefault(m, {})["deux_faces"] = True
		n = ecrire(f"{dossier}/{nom}.glb", rendu, piece.nom, habits)
		P = np.concatenate([x[0] for x in rendu.values()])
		print(f"{nom} : {n} triangles, {os.path.getsize(f'{dossier}/{nom}.glb') // 1024} Ko, de {np.round(P.min(0), 2)} à {np.round(P.max(0), 2)}", flush=True)

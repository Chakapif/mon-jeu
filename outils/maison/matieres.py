"""matieres.py : prépare les images de la maison, à partir de photos de Poly Haven (CC0).

  python3 outils/maison/matieres.py <dossier des photos 1k> [assets/maison]

Le dossier contient <nom>_Diffuse.jpg, <nom>_nor_gl.jpg et <nom>_arm.jpg. Chaque matière
donne deux images : la couleur (l'ombre des creux y est mêlée) et le relief.
"""
import sys

import numpy as np
from PIL import Image, ImageFilter

# matière : photo, taille de l'image, saturation, couleur multipliée, contraste
MATIERES = {
	"bois": ("rough_wood", 1024, 0.85, (0.92, 0.88, 0.84), 1.05),
	"planches": ("dark_wooden_planks", 1024, 0.8, (0.98, 0.92, 0.86), 1.05),
	"torchis": ("yellow_plaster_02", 512, 0.62, (1.34, 1.32, 1.36), 1.1),
	"chaume": ("thatch_roof_angled", 1024, 0.55, (1.02, 0.92, 0.76), 1.08),
	"muret": ("rustic_stone_wall_02", 1024, 0.42, (0.74, 0.76, 0.79), 1.1),
	"roche": ("mossy_rock", 512, 0.28, (0.92, 0.92, 0.92), 1.0),
	"bardeaux": ("roof_slates_02", 1024, 0.55, (0.66, 0.64, 0.62), 1.15),
}
FONDU = 60     # points mêlés au bord d'une image rognée
FISSURES = 0.5  # part effacée des fissures du torchis


def photo(nom):
	return np.asarray(Image.open(nom).convert("RGB"), float) / 255


def rogner(image, debut, fin):
	"""Garde une bande de l'image et mêle son bord droit au gauche : elle se répète sans trait."""
	bande = image[:, debut:fin + FONDU].copy()
	k = np.linspace(0, 1, FONDU)[None, :, None]
	bande[:, :FONDU] = bande[:, :FONDU] * k + bande[:, -FONDU:] * (1 - k)
	return bande[:, :-FONDU]


def preparer(source, sortie):
	for nom, (origine, taille, saturation, teinte, contraste) in MATIERES.items():
		couleur, relief, arm = (photo(f"{source}/{origine}_{x}.jpg") for x in ("Diffuse", "nor_gl", "arm"))
		if nom == "torchis":  # entre les deux poteaux de la photo
			couleur, relief, arm = (rogner(x, 422, 780) for x in (couleur, relief, arm))
			doux = np.asarray(Image.fromarray((couleur * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(14)), float) / 255
			couleur = couleur * (1 - FISSURES) + doux * FISSURES  # des fissures plus discrètes
			relief = relief * (1 - FISSURES) + np.array([0.5, 0.5, 1.0]) * FISSURES
			arm = arm * (1 - FISSURES) + FISSURES
		gris = couleur.mean(2, keepdims=True)
		couleur = (gris + (couleur - gris) * saturation) * teinte
		couleur = (couleur - couleur.mean()) * contraste + couleur.mean()
		couleur = couleur * (0.35 + 0.65 * arm[..., :1])
		large = taille // 2 if nom == "torchis" else taille
		Image.fromarray((np.clip(couleur, 0, 1) * 255).astype(np.uint8)).resize((large, taille), Image.LANCZOS).save(
			f"{sortie}/{nom}.webp", quality=86, method=6)
		t = min(taille, 512) if nom in ("roche", "bardeaux") else taille
		Image.fromarray((relief * 255).astype(np.uint8)).resize((t // 2 if nom == "torchis" else t, t), Image.LANCZOS).save(
			f"{sortie}/{nom}_relief.webp", quality=88, method=6)
		print(f"{nom} : {origine}, couleur moyenne {np.round(couleur.mean((0, 1)) * 255).astype(int)}")


if __name__ == "__main__":
	preparer(sys.argv[1], sys.argv[2] if len(sys.argv) > 2 else "assets/maison")

"""matieres.py <dossier des images Poly Haven> : les images de la Forteresse du Nord.

Prend les images d'origine (domaine public, voir assets/chateau_nord/SOURCES.md), règle
leur teinte une fois pour toutes, et les écrit dans assets/chateau_nord/. Dans le jeu,
une matière ordinaire de Godot suffit alors : aucun shader.
    python3 outils/chateau_nord/matieres.py ~/images_poly_haven [pierre sable ...]
"""
import os
import sys

import numpy as np
from PIL import Image

ICI = os.path.dirname(os.path.abspath(__file__))
SORTIE = os.path.join(ICI, "..", "..", "assets", "chateau_nord")
PLUS_CLAIR = 1.12  # les couleurs de points assombrissent ensuite de 1 / 1,12 au moins

# nom : image d'origine, saturation, teinte (linéaire), contraste, rangées gardées
MATIERES = {
	"pierre": ("japanese_stone_wall", 0.5, (0.62, 0.65, 0.70), 1.15, None),
	"moellon": ("castle_wall_varriation", 0.3, (0.62, 0.65, 0.68), 1.1, None),
	"ardoise": ("roof_slates_03", 0.4, (0.62, 0.66, 0.74), 1.1, (68, 1022)),  # sans la rangée du faîte
	"bois": ("dark_wooden_planks", 0.7, (0.75, 0.68, 0.62), 1.1, None),
	"sable": ("dry_mud_field_001", 0.8, (0.95, 0.86, 0.76), 1.1, None),
	"toile": ("hessian_230", 0.6, (0.66, 0.60, 0.50), 1.1, None),
	"cuir": ("brown_leather", 0.8, (0.62, 0.50, 0.40), 1.1, None),
}


def vers_lineaire(c):
	return np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4)


def vers_srgb(c):
	c = np.clip(c, 0, 1)
	return np.where(c <= 0.0031308, c * 12.92, 1.055 * c ** (1 / 2.4) - 0.055)


def lire(chemin, rangees):
	image = Image.open(chemin).convert("RGB")
	if rangees:
		image = image.crop((0, rangees[0], image.width, rangees[1])).resize((1024, 1024), Image.LANCZOS)
	return image


def main(source, voulues):
	for nom, (origine, saturation, teinte, contraste, rangees) in MATIERES.items():
		if voulues and nom not in voulues:
			continue
		couleur = vers_lineaire(np.asarray(lire(f"{source}/{origine}_Diffuse.jpg", rangees)) / 255.0)
		creux = np.asarray(lire(f"{source}/{origine}_arm.jpg", rangees))[..., :1] / 255.0
		gris = couleur @ np.array([0.3, 0.59, 0.11])
		couleur = gris[..., None] + (couleur - gris[..., None]) * saturation
		couleur = np.clip(couleur, 0, 1) ** contraste * np.array(teinte) * PLUS_CLAIR * (0.7 + 0.3 * creux)
		Image.fromarray((vers_srgb(couleur) * 255 + 0.5).astype("uint8")).save(f"{SORTIE}/{nom}.webp", quality=86, method=6)
		relief = lire(f"{source}/{origine}_nor_gl.jpg", rangees).resize((512, 512), Image.LANCZOS)
		relief.save(f"{SORTIE}/{nom}_relief.webp", quality=88, method=6)
		print(nom, "moyenne linéaire", couleur.mean(axis=(0, 1)).round(3))


if __name__ == "__main__":
	main(os.path.expanduser(sys.argv[1]), sys.argv[2:])

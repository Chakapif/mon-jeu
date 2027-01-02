"""Le sol des mines : une masse de roche, où sont creusés le tombeau, la salle et les galeries.

    python3 outils/mines/relief.py

Relit les places dans scripts/bdd/data/mondes/mines/ (monde.json, assauts_lieu.json) et écrit
assets/mondes/mines/relief.exr et matieres.png. À relancer après avoir déplacé une galerie.
Le sol creusé est à 0 partout : les ennemis et le héros marchent à plat.
"""
import json
import sys
from pathlib import Path

import numpy as np

RACINE = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(RACINE / "outils/mondes"))
from images import ecrire_matieres, ecrire_relief  # noqa: E402

DONNEES = RACINE / "scripts/bdd/data/mondes/mines"
IMAGES = RACINE / "assets/mondes/mines"
ROCHE_M = 16.0        # hauteur de la roche au-dessus du sol
GALERIE_M = 8.0       # demi-largeur d'une galerie, avant ses irrégularités
IRREGULIER_M = 1.5    # une paroi avance ou recule d'autant, jamais vers le milieu
SALLES = [(-30, 0, 30, 60), (-50, -70, 50, 0)]  # x et z du coin nord-ouest, puis du coin sud-est


def distance_au_chemin(x, z, points):
    loin = np.full(x.shape, np.inf)
    for (ax, az), (bx, bz) in zip(points, points[1:]):
        dx, dz = bx - ax, bz - az
        part = np.clip(((x - ax) * dx + (z - az) * dz) / (dx * dx + dz * dz), 0, 1)
        loin = np.minimum(loin, np.hypot(x - ax - part * dx, z - az - part * dz))
    return loin


def main():
    terrain = json.loads((DONNEES / "monde.json").read_text("utf-8"))["terrain"]
    routes = json.loads((DONNEES / "assauts_lieu.json").read_text("utf-8"))["routes"]
    cote = round(terrain["cote_m"] / terrain["pas_m"]) + 1
    bord = terrain["cote_m"] / 2
    ligne = np.linspace(-bord, bord, cote)
    x, z = np.meshgrid(ligne + terrain["centre"][0], ligne + terrain["centre"][1])

    creuse = np.zeros(x.shape, bool)
    for ouest, nord, est, sud in SALLES:
        creuse |= (x >= ouest) & (x <= est) & (z >= nord) & (z <= sud)
    bosses = IRREGULIER_M * (np.sin(x * 0.31 + z * 0.17) * np.sin(z * 0.23 - x * 0.11) + 1) / 2
    for route in routes.values():
        creuse |= distance_au_chemin(x, z, route["points"]) <= GALERIE_M + bosses
    IMAGES.mkdir(parents=True, exist_ok=True)
    ecrire_relief(IMAGES / "relief.exr", np.where(creuse, 0.0, ROCHE_M))
    rien = np.zeros(x.shape)
    ecrire_matieres(IMAGES / "matieres.png", rien, np.where(creuse, 0.0, 1.0), rien, rien)
    print(f"{cote} x {cote} points, {creuse.mean():.1%} de creusé")


if __name__ == "__main__":
    main()

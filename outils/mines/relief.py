"""Le sol des mines : une masse de roche, où sont creusés le tombeau, la salle et les galeries.

    python3 outils/mines/relief.py

Relit les places dans scripts/bdd/data/mondes/mines/ (monde.json, assauts_lieu.json) et écrit
assets/mondes/mines/relief.exr et matieres.png. À relancer après avoir déplacé une galerie.
Le sol creusé est à 0 partout : le grand escalier et le pont sont posés dessus par
scripts/mines/lieu_galeries.gd. Seul le vide sous le pont descend.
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
ROCHE_M = 32.0        # hauteur de la roche au-dessus du sol
PAROI_M = 2.0         # elle monte d'un coup, sur une case
GALERIE_M = 8.0       # demi-largeur d'une galerie, avant ses irrégularités
IRREGULIER_M = 2.5    # une paroi recule d'autant, jamais vers le milieu
SALLES = [(-30, 0, 30, 60), (-50, -70, 50, 0)]  # x et z du coin nord-ouest, puis du coin sud-est
VIDE = (-44, -104, 44, -76)  # sous le pont de la galerie du nord : LIEU_VIDE dans lieu_galeries.gd
VIDE_M = 40.0         # sa profondeur : plus bas que « hors_carte_y »
# Le passage de côté, entre la galerie de l'est et la salle, et sa demi-largeur.
BOYAUX = [([(84, -40), (74, -57), (48, -57)], 4.0)]


def distance_au_chemin(x, z, points):
    loin = np.full(x.shape, np.inf)
    for (ax, az), (bx, bz) in zip(points, points[1:]):
        dx, dz = bx - ax, bz - az
        part = np.clip(((x - ax) * dx + (z - az) * dz) / (dx * dx + dz * dz), 0, 1)
        loin = np.minimum(loin, np.hypot(x - ax - part * dx, z - az - part * dz))
    return loin


def distance_au_rectangle(x, z, rectangle):
    """Dehors : la distance au bord. Dedans : la même, en négatif."""
    ouest, nord, est, sud = rectangle
    dx = np.maximum(ouest - x, x - est)
    dz = np.maximum(nord - z, z - sud)
    return np.hypot(np.maximum(dx, 0), np.maximum(dz, 0)) + np.minimum(np.maximum(dx, dz), 0)


def main():
    terrain = json.loads((DONNEES / "monde.json").read_text("utf-8"))["terrain"]
    routes = json.loads((DONNEES / "assauts_lieu.json").read_text("utf-8"))["routes"]
    cote = round(terrain["cote_m"] / terrain["pas_m"]) + 1
    bord = terrain["cote_m"] / 2
    ligne = np.linspace(-bord, bord, cote)
    x, z = np.meshgrid(ligne + terrain["centre"][0], ligne + terrain["centre"][1])
    bosses = (np.sin(x * 0.31 + z * 0.17) * np.sin(z * 0.23 - x * 0.11) + 1) / 2

    salles = np.minimum.reduce([distance_au_rectangle(x, z, salle) for salle in SALLES])
    galeries = np.minimum.reduce(
        [distance_au_chemin(x, z, route["points"]) - GALERIE_M for route in routes.values()]
        + [distance_au_chemin(x, z, points) - large for points, large in BOYAUX])
    vide = distance_au_rectangle(x, z, VIDE)
    # Combien il manque pour toucher une paroi : 0 sur le sol, plus d'une case dans la roche.
    roche = np.minimum.reduce([salles, galeries - IRREGULIER_M * bosses, vide - IRREGULIER_M * bosses])
    hauteurs = np.clip(roche / PAROI_M, 0, 1) * (ROCHE_M + 5 * bosses)
    # Ses deux bords nord et sud touchent le sol du pont ; à l'est et à l'ouest, la paroi continue.
    fond = np.clip(-vide / PAROI_M, 0, 1)
    hauteurs = np.where(fond > 0, -VIDE_M * fond, hauteurs)
    IMAGES.mkdir(parents=True, exist_ok=True)
    ecrire_relief(IMAGES / "relief.exr", hauteurs)

    rien = np.zeros(x.shape)
    dalles = np.clip(1 - np.minimum(salles, distance_au_rectangle(x, z, (-8, -76, 8, -70))) / PAROI_M, 0, 1)
    gravats = np.clip(0.75 * bosses - 0.25, 0, 1) * (1 - dalles)
    ecrire_matieres(IMAGES / "matieres.png", rien, np.where(roche > 0, 1.0, gravats), rien, dalles)
    print(f"{cote} x {cote} points, {(roche <= 0).mean():.1%} de creusé, {(fond > 0).mean():.1%} de vide")


if __name__ == "__main__":
    main()

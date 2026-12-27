"""Fabrique assets/dragons/na3ee1/dragon.glb : le modele d'origine plus son vol.

    python3 outils/dragons/animer_volant.py <fichier telecharge sur poly.pizza>

Le modele a un squelette mais aucune animation, et sa pose de repos est
dissymetrique. On part de l'aile gauche recopiee en miroir sur la droite, puis
on fabrique deux boucles : `vol` (un battement) et `plane` (vol plane).
Toutes les rotations sont exprimees dans les axes du monde : X vers la gauche
du dragon, Y vers le haut, Z vers la tete.
"""
import sys
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).parent))
from gltf_outils import Glb, q_axe, q_mul  # noqa: E402

X, Y, Z = (1, 0, 0), (0, 1, 0), (0, 0, 1)
BATTEMENT = 2.8   # secondes par battement : lent, l'animal est enorme
PLANE = 4.0


def miroir(g, pose):
    """Recopie tous les os `.L` sur les os `.R`."""
    nouvelle = dict(pose)
    for i, n in enumerate(g.j["nodes"]):
        nom = n.get("name", "")
        if ".L" in nom:
            j = g.noeud(nom.replace(".L", ".R"))
            t, r, e = pose[i]
            nouvelle[j] = (t * np.array([-1, 1, 1]), r * np.array([1, -1, -1, 1]), e)
    return nouvelle


def ailes(monte, coude, doigts, repli):
    """Rotations des deux ailes, en degres.

    `monte` : l'aile entiere (epaule). `coude` et `doigts` : en plus, par
    rapport au segment precedent. `repli` : le bout part vers l'arriere.
    """
    rot = {}
    for cote, s in (("L", 1), ("R", -1)):
        rot["Arm." + cote] = q_axe(Z, s * monte)
        rot["Forearm." + cote] = q_mul(q_axe(Y, s * repli), q_axe(Z, s * (44 + coude)))
        for doigt in range(1, 5):
            for segment, part in ((2, 0.45), (3, 0.55)):
                rot[f"Finger{doigt}.{cote}.00{segment}"] = q_axe(Z, s * doigts * part)
    return rot


def corps(phase, force):
    """Cou et queue qui ondulent, pattes repliees, gueule presque fermee."""
    rot = {"Jaw.002": q_axe(X, -22)}
    for k in range(1, 8):
        a = phase - k * 0.6
        rot[f"Tail.00{k}"] = q_mul(q_axe(Y, force * 2.2 * np.sin(a * 1.0 + 1.3)),
                                   q_axe(X, force * 3.5 * np.sin(a)))
    # Le cou s'allonge vers l'avant ; la tete compense pour rester stable.
    for k, base in ((6, 7), (7, 9), (8, 8), (9, 2)):
        rot[f"Spine.00{k}"] = q_axe(X, base + force * 2.5 * np.sin(phase - (k - 5) * 0.7))
    rot["SkullControl"] = q_axe(X, -16 - force * 4.0 * np.sin(phase - 2.8))
    for cote in "LR":
        rot["Thigh." + cote] = q_axe(X, 38 + force * 3 * np.sin(phase - 1.0))
        rot["Shin." + cote] = q_axe(X, 14)
        rot["Foot." + cote] = q_axe(X, 25)
    return rot


def soulever(g, pose, metres):
    i = g.noeud("Root")
    parent = g.monde(pose)[g.parents()[i]][:3, :3]
    t, r, e = pose[i]
    nouvelle = dict(pose)
    nouvelle[i] = (t + np.linalg.solve(parent, np.array([0.0, metres, 0.0])), r, e)
    return nouvelle


def phase_lourde(t):
    """Angle du battement : la descente (la poussee) est plus rapide."""
    u = 2 * np.pi * t / BATTEMENT
    return u + 0.35 * np.sin(u)


def fabriquer(source, sortie):
    g = Glb(source)
    for m in g.j["materials"]:
        m["doubleSided"] = True  # on voit les ailes par dessous
    base = miroir(g, g.repos())
    os_animes = list(g.j["skins"][0]["joints"])

    def vol(t):
        p = phase_lourde(t)
        # cos(p) : l'aile est en haut a p=0, en bas a p=pi.
        monte = 4 + 34 * np.cos(p)
        coude = 16 * np.cos(p - 0.8)
        doigts = 22 * np.cos(p - 1.5)
        repli = 14 * max(0.0, -np.sin(p))  # replie pendant la remontee
        pose = g.tourner(base, {**ailes(monte, coude, doigts, repli), **corps(p, 1.0)})
        return soulever(g, pose, -0.35 * np.cos(p - 0.5))

    def plane(t):
        p = 2 * np.pi * t / PLANE
        pose = g.tourner(base, {**ailes(9 + 2.5 * np.sin(p), 0 + 1.5 * np.sin(p - 0.8),
                                        3 * np.sin(p - 1.6), 0), **corps(p, 0.45)})
        return soulever(g, pose, 0.12 * np.sin(p))

    g.j["animations"] = []
    g.animer("vol", BATTEMENT, vol, os_animes, ips=20)
    g.animer("plane", PLANE, plane, os_animes, ips=12)
    g.ecrire(sortie)
    return g


if __name__ == "__main__":
    ici = Path(__file__).resolve().parents[2]
    fabriquer(sys.argv[1], ici / "assets/dragons/na3ee1/dragon.glb")

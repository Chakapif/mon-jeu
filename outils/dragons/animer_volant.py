"""Fabrique assets/dragons/na3ee1/dragon.glb : le modele d'origine plus ses gestes.

    python3 outils/dragons/animer_volant.py [fichier telecharge sur poly.pizza]

Sans fichier, on repart de dragon.glb lui-meme : ses gestes sont refaits.

Le modele a un squelette mais aucune animation, et sa pose de repos est
dissymetrique. On part de l'aile gauche recopiee en miroir sur la droite, puis
on fabrique trois boucles : `vol` (un battement), `plane` (vol plane) et `pose`
(campe au sol sur ses pattes et ses poignets, ailes repliees, il respire). Puis
un geste sans retour, `meurt` : campe, il s'effondre et reste couche.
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
SOUFFLE = 4.0     # une respiration, au sol
CHUTE = 1.5       # le temps de s'effondrer

# Une aile gauche au sol : ou se plante le poignet, de quel cote sort le coude, et vers
# ou part chacun des quatre doigts, segment par segment.
CAMPEE = ((3.7, 0.26, 1.2), (0.6, 1.0, -0.7), [
    ((-0.1, 0.12, -1), (-0.15, 0.1, -1)), ((-0.12, 0.38, -1), (-0.2, 0.2, -1)),
    ((-0.15, 0.7, -1), (-0.25, 0.3, -1)), ((-0.18, 1.05, -1), (-0.3, 0.4, -1))])
ETALEE = ((6.2, 0.3, 1.4), (0.2, 0.55, -1.0), [
    ((0.35, 0.0, -1), (-0.1, -0.02, -1)), ((0.0, 0.05, -1), (-0.25, -0.03, -1)),
    ((-0.35, 0.1, -1), (-0.4, -0.05, -1)), ((-0.8, 0.18, -1), (-0.6, -0.08, -1))])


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


def lieu(g, pose, os_):
    return g.monde(pose)[g.noeud(os_)][:3, 3]


def pointer(g, pose, os_, bout, vers):
    """Tourne `os_` pour que `bout` parte dans la direction `vers`."""
    a = lieu(g, pose, bout) - lieu(g, pose, os_)
    b = np.asarray(vers, float)
    axe = np.cross(a, b)
    norme = np.linalg.norm(axe)
    if norme < 1e-9:
        return pose
    return g.tourner(pose, {os_: q_axe(axe / norme, np.degrees(np.arctan2(norme, a @ b)))})


def poser_l_aile(g, pose, cote, aile):
    """Plante le poignet d'une aile au sol. `aile` : CAMPEE ou ETALEE."""
    poignet, sortie, doigts = aile
    sens = np.array([1 if cote == "L" else -1, 1, 1])
    epaule, coude, main = (lieu(g, pose, f"{n}.{cote}") for n in ("Arm", "Forearm", "Claw"))
    but = np.array(poignet) * sens
    haut, bas = np.linalg.norm(coude - epaule), np.linalg.norm(main - coude)
    distance = np.linalg.norm(but - epaule)
    axe = (but - epaule) / distance
    # Le coude : la ou les deux os se rejoignent, du cote voulu.
    le_long = (haut ** 2 - bas ** 2 + distance ** 2) / (2 * distance)
    dehors = np.array(sortie, float) * sens
    dehors -= axe * (dehors @ axe)
    coude = epaule + axe * le_long + dehors / np.linalg.norm(dehors) * np.sqrt(haut ** 2 - le_long ** 2)
    pose = pointer(g, pose, f"Arm.{cote}", f"Forearm.{cote}", coude - epaule)
    pose = pointer(g, pose, f"Forearm.{cote}", f"Claw.{cote}", but - lieu(g, pose, f"Forearm.{cote}"))
    for doigt, segments in enumerate(doigts, 1):
        for k, vers in enumerate(segments, 1):
            pose = pointer(g, pose, f"Finger{doigt}.{cote}.00{k}", f"Finger{doigt}.{cote}.00{k + 1}", np.array(vers) * sens)
    return pose


def souffle(phase):
    """Au sol, seuls le cou, la gueule et la queue bougent : les appuis ne glissent pas."""
    rot = {"Jaw.002": q_axe(X, -17 + 2.5 * np.sin(phase)),
           "SkullControl": q_axe(X, -3.0 * np.sin(phase - 1.8))}
    for k in range(1, 8):
        rot[f"Tail.00{k}"] = q_axe(Y, 2.2 * np.sin(phase - k * 0.6))
    for k in range(6, 10):
        rot[f"Spine.00{k}"] = q_axe(X, 1.6 * np.sin(phase - (k - 5) * 0.5))
    return rot


def coucher(g, pose):
    """Ventre au sol, pattes en arriere, le cou et la tete dans l'herbe."""
    rot = {"Jaw.002": q_axe(X, -18), "SkullControl": q_mul(q_axe(Y, 8), q_axe(X, -75))}
    for k, bas in ((5, 14), (6, 29), (7, 30), (8, 14), (9, 0)):
        rot[f"Spine.00{k}"] = q_mul(q_axe(Y, 7), q_axe(X, bas))
    for k in range(1, 5):
        rot[f"Tail.00{k}"] = q_axe(X, -7)
    for cote in "LR":
        rot["Thigh." + cote] = q_axe(X, 75)
        rot["Shin." + cote] = q_axe(X, 10)
    pose = soulever(g, g.tourner(pose, rot), -1.4)
    for cote in "LR":
        pose = poser_l_aile(g, pose, cote, ETALEE)
    return pose


def entre(a, b, part):
    """Pose a mi-chemin de deux autres (0 : `a`, 1 : `b`)."""
    pose = {}
    for i, (t, r, e) in a.items():
        t2, r2, _ = b[i]
        r = r + ((r2 if r @ r2 >= 0 else -r2) - r) * part
        pose[i] = (t + (t2 - t) * part, r / np.linalg.norm(r), e)
    return pose


def oublier_les_gestes(g):
    """Retire les animations deja fabriquees, qui sont a la fin du fichier."""
    gestes = g.j.pop("animations", [])
    if not gestes:
        return
    premier = min(min(s["input"], s["output"]) for a in gestes for s in a["samplers"])
    vue = g.j["accessors"][premier]["bufferView"]
    del g.bin[g.j["bufferViews"][vue]["byteOffset"]:]
    del g.j["accessors"][premier:], g.j["bufferViews"][vue:]


def phase_lourde(t):
    """Angle du battement : la descente (la poussee) est plus rapide."""
    u = 2 * np.pi * t / BATTEMENT
    return u + 0.15 * np.sin(u)


def fabriquer(source, sortie):
    g = Glb(source)
    oublier_les_gestes(g)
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

    campe = poser_l_aile(g, poser_l_aile(g, base, "L", CAMPEE), "R", CAMPEE)
    couche = coucher(g, base)

    g.animer("vol", BATTEMENT, vol, os_animes, ips=20)
    g.animer("plane", PLANE, plane, os_animes, ips=12)
    g.animer("pose", SOUFFLE, lambda t: g.tourner(campe, souffle(2 * np.pi * t / SOUFFLE)),
             os_animes, ips=12)
    # Il tombe de plus en plus vite, et ne bouge plus.
    g.animer("meurt", CHUTE, lambda t: entre(campe, couche, (t / CHUTE) ** 2), os_animes, ips=20)
    g.ecrire(sortie)
    return g


if __name__ == "__main__":
    ici = Path(__file__).resolve().parents[2]
    dragon = ici / "assets/dragons/na3ee1/dragon.glb"
    fabriquer(sys.argv[1] if len(sys.argv) > 1 else dragon, dragon)

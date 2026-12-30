"""Fabrique assets/dragons/na3ee1/dragon.glb : le modele d'origine plus ses gestes.

    python3 outils/dragons/animer_volant.py [fichier telecharge sur poly.pizza]

Sans fichier, on repart de dragon.glb lui-meme : ses gestes sont refaits.

Le modele a un squelette mais aucune animation, et sa pose de repos est
dissymetrique. On part de l'aile gauche recopiee en miroir sur la droite, puis
on fabrique trois boucles : `vol` (un battement), `plane` (vol plane) et `pose`
(campe au sol sur ses pattes et ses poignets, ailes repliees, il respire). Puis
deux gestes sans retour, `mord` (campe, il leve la tete puis la jette au sol, la
gueule se ferme a la derniere image) et `meurt` (campe, il s'effondre et reste
couche), et deux autres boucles : `essouffle`, la tete dans l'herbe apres `mord`,
et `pietine`, un poignet et la patte d'en face se levent tour a tour quand il pivote.
Son feu : `inspire` (il recule la tete, puis la jette en avant, gueule ouverte, a la
derniere image), `brule` (boucle : il souffle) et `crache` (la gueule vers le ciel,
cinq a-coups, puis il se recampe).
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
MORSURE = 1.1     # la derniere image est le coup ; le jeu l'accorde a son annonce
HALETE = 1.1      # une respiration, la tete au sol
PAS = 1.0         # deux pas sur place : un de chaque cote
INSPIRE = 1.8     # comme la morsure : la derniere image est le coup
BRULE = 0.4       # un tremblement, pendant qu'il souffle
CRACHE = 2.5
CRACHATS = (0.24, 0.36, 0.48, 0.6, 0.72)  # quand part chaque boule (dragon.gd les connait)

# Le cou, de la base au crane (degres vers le bas), puis le crane, puis de quel cote vont
# le cou et le crane (le modele regarde un peu a gauche), et la gueule (0 : grande
# ouverte, -22 : fermee).
LEVEE = ((-20, -22, -14, 6, 24), 26, (-3, -8), 4)
TENDUE = ((8, 15, 18, 16, 14), -30, (-4, -1), 4)  # en route vers le sol, encore ouverte
MORDUE = ((13, 19, 22, 19, 17), -37, (-4, -1), -20)
RECULEE = ((-23, -15, -1, 16, 28), 39, (-4, -15), -20)
SOUFFLEE = ((-1, 2, 10, 18, 22), 5, (-4, -3), 4)
AU_CIEL = ((-6, -13, -16, -14, -11), 1, (-5, -8), 4)
A_COUP = ((-4, -10, -13, -11, -8), 5, (-5, -8), 0)  # au moment ou une boule part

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


def tendre_le_cou(g, pose, geste, souffle_=0.0):
    """Seuls le cou, le crane et la gueule bougent. `souffle_` : de 0 a 1, il halete."""
    bas, crane, (cou, cote), gueule = geste
    rot = {"Jaw.002": q_axe(X, gueule + 14.0 * souffle_),
           "SkullControl": q_mul(q_axe(Y, cote), q_axe(X, crane + 3.0 * souffle_))}
    for k, degres in zip(range(5, 10), bas):
        # En soufflant, le dos du cou monte et redescend, la tete reste ou elle est.
        rot[f"Spine.00{k}"] = q_mul(q_axe(Y, cou), q_axe(X, degres + souffle_ * {5: -3.0, 8: 4.0}.get(k, 0.0)))
    return g.tourner(pose, rot)


def lever_les_appuis(g, base, gauche, droite):
    """Campe, de 0 (au sol) a 1 : le poignet gauche et la patte droite, puis l'inverse."""
    rot = {}
    for cote, part in (("L", droite), ("R", gauche)):
        rot["Thigh." + cote] = q_axe(X, 10 * part)
        rot["Shin." + cote] = q_axe(X, -40 * part)
    pose = g.tourner(base, rot)
    (x, y, z), coude, doigts = CAMPEE
    for cote, part in (("L", gauche), ("R", droite)):
        pose = poser_l_aile(g, pose, cote, ((x, y + 0.45 * part, z), coude, doigts))
    return pose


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

    campe_souffle = g.tourner(campe, souffle(0.0))
    levee, tendue, mordue = (tendre_le_cou(g, campe, geste) for geste in (LEVEE, TENDUE, MORDUE))

    def mord(t):
        u = t / MORSURE
        if u < 0.5:  # il la leve, sans a-coup
            v = u / 0.5
            return entre(campe_souffle, levee, v * v * (3 - 2 * v))
        if u < 0.8:  # il la tient : c'est la que l'on comprend
            return levee
        if u < 0.93:
            return entre(levee, tendue, ((u - 0.8) / 0.13) ** 2)
        return entre(tendue, mordue, (u - 0.93) / 0.07)

    g.animer("mord", MORSURE, mord, os_animes, ips=30)
    g.animer("essouffle", HALETE, lambda t: tendre_le_cou(g, campe, MORDUE, 0.5 - 0.5 * np.cos(2 * np.pi * t / HALETE)),
             os_animes, ips=12)

    reculee, soufflee, au_ciel, a_coup = (tendre_le_cou(g, campe, geste) for geste in (RECULEE, SOUFFLEE, AU_CIEL, A_COUP))

    def inspire(t):
        u = t / INSPIRE
        if u < 0.4:
            v = u / 0.4
            return entre(campe_souffle, reculee, v * v * (3 - 2 * v))
        if u < 0.85:  # il prend son souffle
            return reculee
        return entre(reculee, soufflee, ((u - 0.85) / 0.15) ** 2)

    def crache(t):
        u = t / CRACHE
        if u < 0.2:
            v = u / 0.2
            return entre(campe_souffle, au_ciel, v * v * (3 - 2 * v))
        if u > 0.8:
            v = (u - 0.8) / 0.2
            return entre(au_ciel, campe_souffle, v * v * (3 - 2 * v))
        coup = max(max(0.0, 1.0 - abs(u - quand) / 0.04) for quand in CRACHATS)
        return entre(au_ciel, a_coup, coup)

    g.animer("inspire", INSPIRE, inspire, os_animes, ips=30)
    g.animer("brule", BRULE, lambda t: tendre_le_cou(g, campe, SOUFFLEE, 0.25 - 0.25 * np.cos(2 * np.pi * t / BRULE)),
             os_animes, ips=20)
    g.animer("crache", CRACHE, crache, os_animes, ips=30)

    def pietine(t):
        a = 2 * np.pi * t / PAS
        leve = lever_les_appuis(g, base, max(0.0, np.sin(a)), max(0.0, -np.sin(a)))
        return g.tourner(leve, souffle(a))

    g.animer("pietine", PAS, pietine, os_animes, ips=20)
    # Il tombe de plus en plus vite, et ne bouge plus.
    g.animer("meurt", CHUTE, lambda t: entre(campe, couche, (t / CHUTE) ** 2), os_animes, ips=20)
    g.ecrire(sortie)
    return g


if __name__ == "__main__":
    ici = Path(__file__).resolve().parents[2]
    dragon = ici / "assets/dragons/na3ee1/dragon.glb"
    fabriquer(sys.argv[1] if len(sys.argv) > 1 else dragon, dragon)

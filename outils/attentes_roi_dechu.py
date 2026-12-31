"""Compose les attentes du Sorcier : assets/boss_final/roi_dechu/attentes.glb.

    python3 outils/attentes_roi_dechu.py <prises.glb> assets/boss_final/roi_dechu/attentes.glb

« prises.glb » : son corps, avec deux gestes libres déjà posés dessus : « arme » (Mesh2Motion, « One Hand
Weapon Idle », CC0) et « calme1 » (Rocketbox de Microsoft, « m_idle_neutral_01 », MIT). Ici on les ralentit,
on y ajoute un regard qui balaie, l'épée qui se relève, et une autre pose : les deux mains sur l'épée plantée.
Ensuite : outils/gestes_roi_dechu.gd les range avec les autres. Il faut numpy.
"""
import sys
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).parent / "dragons"))
from gltf_outils import Glb, mat_q, q_mat  # noqa: E402

IPS = 30
MAINS = {"r": np.array([0.0, 1.17, .40]), "l": np.array([.02, 1.335, .39])}  # sur la poignée ; la lame entre dans le sol


def axe(a, degres):
    a = np.asarray(a, float) / np.linalg.norm(a)
    k = np.array([[0, -a[2], a[1]], [a[2], 0, -a[0]], [-a[1], a[0], 0]])
    r = np.radians(degres)
    return np.eye(3) + np.sin(r) * k + (1 - np.cos(r)) * k @ k


def vers(a, b):
    a, b = a / np.linalg.norm(a), b / np.linalg.norm(b)
    v = np.cross(a, b)
    return np.eye(3) if np.linalg.norm(v) < 1e-8 else axe(v, np.degrees(np.arctan2(np.linalg.norm(v), a @ b)))


def doux(t, a, b):
    x = np.clip((t - a) / (b - a), 0, 1)
    return x * x * (3 - 2 * x)


class Corps:
    """Une pose : pour chaque os, de combien il a tourné depuis le repos, dans le monde."""

    def __init__(s, g):
        s.g = g
        n = g.j["nodes"]
        s.os = list(g.j["skins"][0]["joints"])
        s.nom = {i: n[i]["name"] for i in s.os}
        s.pere = {c: i for i, x in enumerate(n) for c in x.get("children", [])}
        inverses = g.lire(g.j["skins"][0]["inverseBindMatrices"]).reshape(-1, 4, 4).transpose(0, 2, 1)
        s.repos = {s.nom[i]: np.linalg.inv(m.astype(float)) for i, m in zip(s.os, inverses)}
        s.ordre = []
        reste = list(s.os)
        while reste:  # les pères d'abord
            for i in list(reste):
                if s.pere.get(i) not in reste:
                    s.ordre.append(i)
                    reste.remove(i)

    def lire(s, geste, t):
        w = s.g.monde(s.g.echantillonner(geste, t))
        u = lambda m: m[:3, :3] / np.linalg.norm(m[:3, :3], axis=0)
        return {s.nom[i]: u(w[i]) @ u(s.repos[s.nom[i]]).T for i in s.os}, w[s.os[[s.nom[i] for i in s.os].index("hips")]][:3, 3].copy()

    def places(s, d, hanches):
        p = {}
        for i in s.ordre:
            nom, pere = s.nom[i], s.nom.get(s.pere.get(i))
            if nom == "hips":
                p[nom] = hanches
            elif pere is None:
                p[nom] = s.repos[nom][:3, 3]
            else:
                p[nom] = p[pere] + d[pere] @ (s.repos[nom][:3, 3] - s.repos[pere][:3, 3])
        return p

    def tourner(s, d, os, r):
        """L'os et tout ce qui en pend."""
        for i in s.ordre:
            j = i
            while j is not None and s.nom.get(j) != os:
                j = s.pere.get(j)
            if j is not None:
                d[s.nom[i]] = r @ d[s.nom[i]]


def regarder(c, d, cote, bas=0.0):
    for os, part in (("spine", .12), ("chest", .23), ("head", .65)):
        c.tourner(d, os, axe((0, 1, 0), cote * part) @ axe((1, 0, 0), bas * part))


def planter(c, d, h):
    """Les deux mains sur la poignée ; elles ne bougent plus, le corps respire derrière."""
    p = c.places(d, h)
    for k, s in (("r", -1), ("l", 1)):
        epaule, but = p["upperarm." + k], MAINS[k]
        l1, l2 = .363, .296
        v = but - epaule
        dist = min(np.linalg.norm(v), l1 + l2 - .004)
        v = v / np.linalg.norm(v)
        dehors = np.array([s * .85, -.55, -.15])
        dehors -= v * (dehors @ v)
        dehors /= np.linalg.norm(dehors)
        x = (l1 ** 2 - l2 ** 2 + dist ** 2) / (2 * dist)
        coude = epaule + v * x + dehors * np.sqrt(max(l1 ** 2 - x ** 2, 0))
        cote = np.array([s, 0, 0.0])
        d["upperarm." + k] = vers(cote, coude - epaule)
        d["lowerarm." + k] = vers(cote, but - coude)
        d["hand." + k] = axe((0, 1, 0), 112) @ axe((1, 0, 0), 90) if k == "r" else axe((0, 1, 0), -112) @ axe((0, 0, 1), -8)


def composer(c):
    def garde(t, long):
        d, h = c.lire("arme", (t % long) / long * 2.6)
        regarder(c, d, 0, 5)  # le menton un peu bas : il toise
        return d, h

    def garde_regard(t, long):
        d, h = garde(t, 4.4)
        regarder(c, d, 38 * (doux(t, .5, 2.0) - doux(t, 3.2, 5.2)) - 30 * (doux(t, 3.2, 5.2) - doux(t, 6.0, 7.3)), 0)
        return d, h

    def garde_epee(t, long):
        d, h = garde(t, 4.4)
        k = doux(t, .4, 2.2) - doux(t, 3.8, 5.4)
        c.tourner(d, "upperarm.r", axe((1, .25, 0), -34 * k))
        c.tourner(d, "lowerarm.r", axe((1, 0, 0), -30 * k))
        regarder(c, d, -14 * k, 6 * k)
        return d, h

    def plantee(t, long):
        d, h = c.lire("calme1", t % 11.667)
        regarder(c, d, 0, 7)
        planter(c, d, h)
        return d, h

    def plantee_regard(t, long):
        d, h = c.lire("calme1", t % 11.667)
        regarder(c, d, 34 * (doux(t, .5, 2.1) - doux(t, 3.4, 5.5)) - 34 * (doux(t, 3.4, 5.5) - doux(t, 6.4, 7.8)), 7)
        planter(c, d, h)
        return d, h
    return {"garde": (4.4, garde), "garde_regard": (7.6, garde_regard), "garde_epee": (5.8, garde_epee),
            "plantee": (11.667, plantee), "plantee_regard": (8.2, plantee_regard)}


def main(source, sortie):
    g = Glb(source)
    c = Corps(g)
    neuf = Glb()
    neuf.j["nodes"] = [{k: v for k, v in n.items() if k not in ("mesh", "skin")} for n in g.j["nodes"]]
    neuf.j["scenes"], neuf.j["scene"] = g.j["scenes"], g.j.get("scene", 0)
    peau = g.j["skins"][0]
    neuf.j["skins"] = [{**{k: v for k, v in peau.items() if k != "inverseBindMatrices"},
                        "inverseBindMatrices": neuf.ajouter(g.lire(peau["inverseBindMatrices"]), "MAT4")}]
    # Un seul triangle, pour que Godot en fasse un squelette.
    neuf.j["meshes"] = [{"name": "rien", "primitives": [{"attributes": {
        "POSITION": neuf.ajouter(np.eye(3) * .01, "VEC3", bornes=True), "JOINTS_0": neuf.ajouter(np.zeros((3, 4)), "VEC4", 5121),
        "WEIGHTS_0": neuf.ajouter(np.tile([1.0, 0, 0, 0], (3, 1)), "VEC4")}}]}]
    neuf.j["nodes"].append({"name": "rien", "mesh": 0, "skin": 0})
    neuf.j["scenes"][neuf.j["scene"]]["nodes"] = [*neuf.j["scenes"][neuf.j["scene"]]["nodes"], len(neuf.j["nodes"]) - 1]
    neuf.j["animations"] = []
    utiles = [i for i in c.ordre if not c.nom[i].startswith(("cape", "root"))]
    haut = g.monde(g.repos())
    for nom, (long, geste) in composer(c).items():
        temps = np.linspace(0, long, int(round(long * IPS)) + 1)
        tours, hanches = {i: [] for i in utiles}, []
        for t in temps:
            d, h = geste(t, long)
            for i in utiles:
                r = lambda j: d[c.nom[j]] @ c.repos[c.nom[j]][:3, :3] if j in c.nom and c.nom[j] != "root" else haut[j][:3, :3] / np.linalg.norm(haut[j][:3, :3], axis=0)
                q = mat_q(r(c.pere[i]).T @ r(i))
                if tours[i] and q @ tours[i][-1] < 0:
                    q = -q
                tours[i].append(q)
            p = c.pere[next(i for i in utiles if c.nom[i] == "hips")]
            hanches.append((np.linalg.inv(haut[p]) @ np.r_[h, 1])[:3])
        a = {"name": nom, "samplers": [], "channels": []}
        entree = neuf.ajouter(temps[:, None], "SCALAR", bornes=True)
        pistes = [(i, "rotation", tours[i], "VEC4") for i in utiles] + [(next(i for i in utiles if c.nom[i] == "hips"), "translation", hanches, "VEC3")]
        for i, quoi, v, genre in pistes:
            a["samplers"].append({"input": entree, "output": neuf.ajouter(np.array(v), genre), "interpolation": "LINEAR"})
            a["channels"].append({"sampler": len(a["samplers"]) - 1, "target": {"node": i, "path": quoi}})
        neuf.j["animations"].append(a)
    neuf.ecrire(sortie)
    print(sortie, Path(sortie).stat().st_size // 1000, "Ko", [(x, round(l, 1)) for x, (l, _) in composer(c).items()])


if __name__ == "__main__":
    main(*sys.argv[1:3])

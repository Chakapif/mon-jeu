"""Fabrique assets/dragons/cethiel/boss.glb a partir des fichiers Collada d'origine.

    python3 outils/dragons/convertir_boss.py <dossier des .dae et du .png>

Les quatre animations d'origine sont reprises ; les attaques du boss sont
fabriquees ici, os par os. Sortie : un seul fichier, tete vers +Z, pieds a y=0,
garrot a `GARROT` metres.
"""
import sys
import xml.etree.ElementTree as ET
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).parent))
from gltf_outils import Glb, decomposer, q_axe, q_mul  # noqa: E402

NS = {"c": "http://www.collada.org/2005/11/COLLADASchema"}
GARROT = 4.0
ORIGINES = {"attente": "dragon_idle", "marche": "dragon_walk",
            "attaque": "dragon_attack", "mort": "dragon_die"}
X, Y, Z = (1, 0, 0), (0, 1, 0), (0, 0, 1)


def flottants(el):
    return np.array(el.text.split(), float)


def source(racine, ref):
    s = next(s for s in racine.iter("{%s}source" % NS["c"]) if s.get("id") == ref.lstrip("#"))
    noms = s.find("c:Name_array", NS)
    if noms is not None:
        return noms.text.split()
    pas = int(s.find(".//c:accessor", NS).get("stride", "1"))
    return flottants(s.find("c:float_array", NS)).reshape(-1, pas)


def entrees(el):
    return {i.get("semantic"): (i.get("source"), int(i.get("offset", 0)))
            for i in el.findall("c:input", NS)}


def convertir(dossier, sortie):
    r = ET.parse(dossier / "dragon.dae").getroot()
    mesh = r.find(".//c:mesh", NS)
    tri = mesh.find("c:triangles", NS)
    ent = entrees(tri)
    largeur = max(o for _, o in ent.values()) + 1
    idx = flottants(tri.find("c:p", NS)).astype(int).reshape(-1, largeur)
    positions = source(r, entrees(mesh.find("c:vertices", NS))["POSITION"][0])
    normales = source(r, ent["NORMAL"][0])
    uvs = source(r, ent["TEXCOORD"][0])

    peau = r.find(".//c:skin", NS)
    j_ent = entrees(peau.find("c:joints", NS))
    noms = source(r, j_ent["JOINT"][0])
    ibm = source(r, j_ent["INV_BIND_MATRIX"][0]).reshape(-1, 4, 4)
    forme = flottants(peau.find("c:bind_shape_matrix", NS)).reshape(4, 4)
    vw = peau.find("c:vertex_weights", NS)
    poids = source(r, entrees(vw)["WEIGHT"][0])[:, 0]
    nb = flottants(vw.find("c:vcount", NS)).astype(int)
    v = flottants(vw.find("c:v", NS)).astype(int).reshape(-1, 2)
    joints4, poids4, k = np.zeros((len(nb), 4), int), np.zeros((len(nb), 4)), 0
    for i, n in enumerate(nb):
        paires = sorted(v[k:k + n].tolist(), key=lambda p: -poids[p[1]])[:4]
        k += n
        for c, (j, w) in enumerate(paires):
            joints4[i, c], poids4[i, c] = j, poids[w]
        poids4[i] /= poids4[i].sum()

    g = Glb()
    g.j.update({"nodes": [], "scenes": [{"nodes": [0]}], "scene": 0})
    g.j["nodes"].append({"name": "Orientation", "children": []})

    def ajouter_noeud(el, parent):
        t, q, s = decomposer(flottants(el.find("c:matrix", NS)).reshape(4, 4))
        i = len(g.j["nodes"])
        g.j["nodes"].append({"name": el.get("sid") or el.get("name"), "translation": t.tolist(),
                             "rotation": q.tolist(), "scale": s.tolist()})
        g.j["nodes"][parent].setdefault("children", []).append(i)
        for enfant in el.findall("c:node", NS):
            if enfant.get("type") == "JOINT":
                ajouter_noeud(enfant, i)

    armature = next(n for n in r.find(".//c:visual_scene", NS).findall("c:node", NS)
                    if n.get("name") == "Armature")
    ajouter_noeud(armature, 0)

    # Un sommet glTF par triplet (position, normale, uv) distinct.
    cles, inverse = np.unique(idx[:, [ent["VERTEX"][1], ent["NORMAL"][1], ent["TEXCOORD"][1]]],
                              axis=0, return_inverse=True)
    pos = (np.c_[positions[cles[:, 0]], np.ones(len(cles))] @ forme.T)[:, :3]
    uv = uvs[cles[:, 2]].copy()
    uv[:, 1] = 1.0 - uv[:, 1]
    attributs = {
        "POSITION": g.ajouter(pos, "VEC3", bornes=True),
        "NORMAL": g.ajouter(normales[cles[:, 1]], "VEC3"),
        "TEXCOORD_0": g.ajouter(uv, "VEC2"),
        "JOINTS_0": g.ajouter(joints4[cles[:, 0]], "VEC4", 5121),
        "WEIGHTS_0": g.ajouter(poids4[cles[:, 0]], "VEC4")}
    png = (dossier / "dragon.png").read_bytes()
    g.j["images"] = [{"name": "dragon", "mimeType": "image/png", "bufferView": g.vue(png)}]
    g.j["textures"] = [{"source": 0}]
    g.j["materials"] = [{"name": "Ecailles", "doubleSided": True, "pbrMetallicRoughness": {
        "baseColorTexture": {"index": 0}, "metallicFactor": 0.0, "roughnessFactor": 0.9}}]
    g.j["meshes"] = [{"name": "dragon", "primitives": [
        {"attributes": attributs, "material": 0,
         "indices": g.ajouter(inverse.reshape(-1, 1), "SCALAR", 5123)}]}]
    g.j["nodes"].append({"name": "Maillage", "mesh": 0, "skin": 0})
    g.j["scenes"][0]["nodes"].append(len(g.j["nodes"]) - 1)
    g.j["skins"] = [{"joints": [g.noeud(n) for n in noms],
                     "inverseBindMatrices": g.ajouter(ibm.transpose(0, 2, 1).reshape(-1, 16), "MAT4")}]
    os_animes = list(g.j["skins"][0]["joints"])

    # Animations d'origine : une matrice locale par os et par cle.
    brutes = {}
    for nom, fichier in ORIGINES.items():
        a = ET.parse(dossier / (fichier + ".dae")).getroot()
        echantillons = {s.get("id"): s for s in a.iter("{%s}sampler" % NS["c"])}
        pistes = {}
        for c in a.iter("{%s}channel" % NS["c"]):
            os_nom = c.get("target").split("/")[0].replace("Armature_", "", 1)
            e = entrees(echantillons[c.get("source").lstrip("#")])
            temps = source(a, e["INPUT"][0])[:, 0]
            mats = source(a, e["OUTPUT"][0]).reshape(-1, 4, 4)
            pistes[os_nom] = (temps - temps[0], [decomposer(m) for m in mats])
        brutes[nom] = pistes

    # Passage en Y vers le haut, tete vers +Z, pieds au sol, a la bonne taille.
    haut = q_axe(X, -90)

    def orienter(rotation, echelle, position):
        g.j["nodes"][0].update({"rotation": rotation.tolist(), "scale": [echelle] * 3,
                                "translation": [float(c) for c in position]})

    orienter(haut, 1.0, (0, 0, 0))
    repos = g.monde(g.repos())
    axe = repos[g.noeud("neck3")][:3, 3] - repos[g.noeud("tail2")][:3, 3]
    tour = q_mul(q_axe(Y, -np.degrees(np.arctan2(axe[0], axe[2]))), haut)
    orienter(tour, 1.0, (0, 0, 0))

    for nom, pistes in brutes.items():
        duree = float(max(t[-1] for t, _ in pistes.values()))

        def pose_a(t, pistes=pistes):
            pose = g.repos()
            for os_nom, (temps, trs) in pistes.items():
                i = g.noeud(os_nom)
                k = int(np.clip(np.searchsorted(temps, t, "right") - 1, 0, len(temps) - 1))
                k2 = min(k + 1, len(temps) - 1)
                u = 0 if k2 == k else np.clip((t - temps[k]) / (temps[k2] - temps[k]), 0, 1)
                q0, q1 = trs[k][1], trs[k2][1]
                q = q0 + (q1 * (1 if np.dot(q0, q1) >= 0 else -1) - q0) * u
                pose[i] = (trs[k][0] + (trs[k2][0] - trs[k][0]) * u, q / np.linalg.norm(q),
                           trs[k][2] + (trs[k2][2] - trs[k][2]) * u)
            return pose
        g.animer(nom, duree, pose_a, os_animes, ips=24)

    # Echelle : le garrot (attache des ailes) a GARROT metres, pieds a zero.
    debout = g.echantillonner("attente", 0.0)
    s = np.vstack([m[0] for m in g.triangles(debout)])
    garrot = g.monde(debout)[g.noeud("back1")][1, 3]
    echelle = GARROT / (garrot - s[:, 1].min())
    milieu = g.monde(debout)[g.noeud("back1")][:3, 3]
    orienter(tour, echelle, (-milieu[0] * echelle, -s[:, 1].min() * echelle, -milieu[2] * echelle))

    impacts = attaques(g, os_animes)
    g.j["scenes"][0]["extras"] = impacts
    g.ecrire(sortie)
    return g, impacts


def lisse(u):
    u = float(np.clip(u, 0, 1))
    return u * u * (3 - 2 * u)


def paliers(t, points):
    """Interpolation douce entre des couples (instant, valeur)."""
    for (t0, v0), (t1, v1) in zip(points, points[1:]):
        if t <= t1:
            return v0 + (v1 - v0) * lisse((t - t0) / (t1 - t0))
    return points[-1][1]


def attaques(g, os_animes):
    debout = g.echantillonner("attente", 0.0)
    ech = g.j["nodes"][0]["scale"][0]

    def abaisser(pose, metres):
        # L'os racine est exprime dans le repere d'origine : Z vers le haut.
        i = g.noeud("base")
        t, r, e = pose[i]
        pose = dict(pose)
        pose[i] = (t - np.array([0, 0, metres / ech]), r, e)
        return pose

    def cou(a, b, c, lacet=(0, 0, 0)):
        return {n: q_mul(q_axe(Y, l), q_axe(X, p))
                for n, p, l in zip(("neck1", "neck2", "neck3"), (a, b, c), lacet)}

    def gueule(ouverture):
        return {"jaw_lower": q_axe(X, ouverture), "jaw_upper": q_axe(X, -ouverture * 0.35)}

    def patte(cote, haut, bas, pied):
        return {"leg_front_upper_" + cote: q_axe(X, haut),
                "leg_front_lower_" + cote: q_axe(X, bas),
                "leg_front_foot_" + cote: q_axe(X, pied)}

    def ailes(angle):
        return {"wing_lower_L": q_axe(Z, angle), "wing_lower_R": q_axe(Z, -angle)}

    # Coup de patte : lever haut, tenir, frapper.
    impact = 1.3

    def coup(t):
        h = paliers(t, [(0, 0), (0.8, 1), (1.1, 1.08), (impact, -0.12), (1.5, 0), (2.0, 0)])
        choc = paliers(t, [(0, 0), (1.1, 0), (impact, 1), (1.9, 0)])
        levee = max(h, 0)
        rot = {**patte("R", -75 * h, 70 * levee, 25 * levee),
               **cou(-12 * levee + 12 * choc, -6 * levee + 8 * choc, 8 * choc),
               **gueule(25 * levee), **ailes(20 * levee)}
        return abaisser(g.tourner(debout, rot), 0.35 * choc)
    g.animer("coup_de_pied", 2.0, coup, os_animes)

    # Recul de la tete, tres visible, gueule ouverte ; puis le souffle.
    def recul(t):
        u = lisse(t / 1.6)
        tremble = np.sin(t * 38) * 2.5 * lisse((t - 1.2) / 1.0)
        rot = {**cou(-38 * u, -30 * u + tremble, -8 * u - tremble), **gueule(42 * u),
               **ailes(30 * u), "back1": q_axe(X, -8 * u)}
        return abaisser(g.tourner(debout, rot), 0.3 * u)
    g.animer("recul_tete", 3.0, recul, os_animes)

    def crache(t):
        v = np.sin(t * 2 * np.pi * 4)
        rot = {**cou(28 + v, 4, -18 - v), **gueule(45 + 2 * v), **ailes(18), "back1": q_axe(X, 5)}
        return abaisser(g.tourner(debout, rot), 0.25)
    g.animer("crache", 1.0, crache, os_animes)

    # Tete de gauche a droite, corps ramasse.
    def balance(t):
        env = paliers(t, [(0, 0), (0.4, 1), (3.0, 1)])
        a = np.sin(t * 2 * np.pi) * env
        rot = {**cou(14 * env, 6 * env, 0, lacet=(26 * a, 22 * a, 18 * a)), **gueule(10 * env),
               **patte("L", -18 * env, 34 * env, -16 * env),
               **patte("R", -18 * env, 34 * env, -16 * env),
               "tail1": q_axe(Y, -18 * a), "tail2": q_axe(Y, -14 * a)}
        return abaisser(g.tourner(debout, rot), 0.55 * env)
    g.animer("balance_tete", 3.0, balance, os_animes)

    # Charge : la marche trois fois plus vite, tete baissee.
    marche = next(a for a in g.j["animations"] if a["name"] == "marche")
    pas = float(g.lire(marche["samplers"][0]["input"])[-1, 0])

    def charge(t):
        pose = g.echantillonner("marche", min(t * 3.0, pas))
        return abaisser(g.tourner(pose, {**cou(34, 14, -22), **gueule(14), **ailes(-8)}), 0.2)
    g.animer("charge", pas / 3.0, charge, os_animes, ips=45)

    # Essouffle : tete basse, gueule ouverte, respiration lourde.
    def essouffle(t):
        v = np.sin(t / 1.6 * 2 * np.pi)
        rot = {**cou(26 + 4 * v, 20 + 3 * v, -10), **gueule(20 + 9 * v), **ailes(-6 - 5 * v)}
        return abaisser(g.tourner(debout, rot), 0.3 + 0.12 * v)
    g.animer("essouffle", 1.6, essouffle, os_animes)

    # Instant du coup de l'attaque d'origine : la gueule au plus loin devant.
    instants = np.linspace(0, 1.7, 69)
    avant = [g.monde(g.echantillonner("attaque", t))[g.noeud("jaw_upper")][2, 3] for t in instants]
    return {"impact_attaque": round(float(instants[int(np.argmax(avant))]), 2),
            "impact_coup_de_pied": impact}


if __name__ == "__main__":
    ici = Path(__file__).resolve().parents[2]
    g, impacts = convertir(Path(sys.argv[1]), ici / "assets/dragons/cethiel/boss.glb")
    print("impacts", impacts)

"""Fabrique assets/dragons/cethiel/boss_resculpte.glb : la nouvelle peau de Cethiel sur l'ancien squelette.

    python3 outils/dragons/resculpter.py <peau.glb> [sortie.glb]

Sans sortie, écrit boss_resculpte.glb ; Cethiel HD s'écrit à part : boss_hd.glb.

Le fichier part de boss.glb : ses os, ses noms et ses gestes sont repris au nombre près. Seule la peau change
(sculpture faite par outils/dragons/sculpture/). Deux corrections, dans ce fichier seulement :
- « recul_tete » : la gueule s'ouvre moins, le nouveau museau est plus long ;
- les pattes restent sur le sol quand le corps s'abaisse (elles se plient au lieu de s'enfoncer).
Affiche de combien les pattes passent sous le sol, avant et après, et la place de la gueule pour la scène.
"""
import io
import sys
from pathlib import Path

import numpy as np
from PIL import Image

sys.path.insert(0, str(Path(__file__).parent))
import gltf_outils as go  # noqa: E402
from gltf_outils import mat_q, q_axe, q_inv, q_mul  # noqa: E402

DOSSIER = Path(__file__).resolve().parents[2] / "assets/dragons/cethiel"
GUEULE_RECUL = 0.6     # part de l'ouverture d'origine
PATTES = [p + c for p in ("leg_front_", "leg_back_") for c in "LR"]
# geste : pattes tenues exactement à leur place ; les autres ne sont que retenues au sol
TENUES = {"recul_tete": "tout", "crache": "tout", "essouffle": "tout",
          "coup_de_pied": ["leg_front_L", "leg_back_L", "leg_back_R"],
          "balance_tete": ["leg_back_L", "leg_back_R"]}
CHARGE_BAISSE = 0.2    # m, dans convertir_boss.py
IPS = {"charge": 45}


class Glb(go.Glb):
    """Le même, mais chaque donnée n'est lue qu'une fois, d'un bloc : la nouvelle peau a 65 000 triangles."""

    def lire(self, i):
        self.lues = getattr(self, "lues", {})
        if i not in self.lues:
            a = self.j["accessors"][i]
            v = self.j["bufferViews"][a["bufferView"]]
            n, t = go.TAILLES[a["type"]], go.TYPES[a["componentType"]]
            if v.get("byteStride") or a.get("normalized"):
                self.lues[i] = super().lire(i)
            else:
                self.lues[i] = np.frombuffer(bytes(self.bin[(d := v.get("byteOffset", 0) + a.get("byteOffset", 0)):d + a["count"] * n * t().itemsize]), t).reshape(a["count"], n)
        return self.lues[i]


def os_de(patte, segment):
    return patte[:-1] + segment + "_" + patte[-1]


def rot(m):
    return mat_q(m[:3, :3] / np.linalg.norm(m[:3, :3], axis=0))


def entre(a, b):
    """Plus courte rotation qui mène la direction a sur la direction b."""
    a, b = a / np.linalg.norm(a), b / np.linalg.norm(b)
    q = np.array([*np.cross(a, b), 1.0 + a @ b])
    return q / np.linalg.norm(q)


def melange(a, b, u):
    b = b if np.dot(a, b) >= 0 else -b
    q = a + (b - a) * u
    return q / np.linalg.norm(q)


def poser_patte(g, pose, patte, but, pied):
    """Plie la patte (deux os) pour que la cheville soit en `but`, le pied tourné comme `pied`."""
    haut, bas, bout = (g.noeud(os_de(patte, s)) for s in ("upper", "lower", "foot"))
    m = g.monde(pose)
    a, b, c = (m[i][:3, 3] for i in (haut, bas, bout))
    lo, li = np.linalg.norm(b - a), np.linalg.norm(c - b)
    d = np.clip(np.linalg.norm(but - a), abs(lo - li) + 0.01, lo + li - 0.01)
    n = np.cross(b - a, c - b)
    n = n / np.linalg.norm(n) if np.linalg.norm(n) > 1e-4 else np.array([1.0, 0, 0])
    pli = lambda x: np.arccos(np.clip((x * x - lo * lo - li * li) / (2 * lo * li), -1, 1))
    delta = np.degrees(pli(d) - pli(np.linalg.norm(c - a)))
    pose = g.tourner(pose, {os_de(patte, "lower"): q_axe(n, delta)})
    c = g.monde(pose)[bout][:3, 3]
    pose = g.tourner(pose, {os_de(patte, "upper"): entre(c - a, but - a)})
    return g.tourner(pose, {os_de(patte, "foot"): q_mul(pied, q_inv(rot(g.monde(pose)[bout])))})


def corriger(g, nom):
    debout = g.echantillonner("attente", 0.0)
    m0 = g.monde(debout)
    anim = next(a for a in g.j["animations"] if a["name"] == nom)
    temps = g.lire(anim["samplers"][0]["input"])[:, 0]
    tenues = PATTES if TENUES.get(nom) == "tout" else TENUES.get(nom, [])

    def pose_a(t):
        pose = g.echantillonner(nom, t)
        if nom == "recul_tete":
            for machoire in ("jaw_lower", "jaw_upper"):
                i = g.noeud(machoire)
                pose[i] = (pose[i][0], melange(debout[i][1], pose[i][1], GUEULE_RECUL), pose[i][2])
        m = g.monde(pose)
        for patte in PATTES:
            i = g.noeud(os_de(patte, "foot"))
            ici, repos = m[i][:3, 3], m0[i][:3, 3]
            if nom == "charge":
                pose = poser_patte(g, pose, patte, ici + [0, CHARGE_BAISSE, 0], rot(m[i]))
            elif patte in tenues:
                pose = poser_patte(g, pose, patte, repos, rot(m0[i]))
            elif ici[1] < repos[1] + 0.3:
                pres = np.clip((repos[1] + 0.3 - ici[1]) / 0.3, 0, 1)
                but = np.array([ici[0], max(ici[1], repos[1]), ici[2]])
                pose = poser_patte(g, pose, patte, but, melange(rot(m[i]), rot(m0[i]), pres))
        return pose

    poses = [pose_a(t) for t in temps]
    g.j["animations"].remove(anim)
    g.animer(nom, float(temps[-1]), lambda t: poses[int(np.argmin(np.abs(temps - t)))],
             list(g.j["skins"][0]["joints"]), ips=IPS.get(nom, 20))


def liaison(g):
    """Du repère des sommets au monde, au repos : la même matrice pour tous les os."""
    monde = g.monde(g.repos())
    peau = g.j["skins"][0]
    ibm = g.lire(peau["inverseBindMatrices"]).reshape(-1, 4, 4).transpose(0, 2, 1)
    m = np.array([monde[j] @ ibm[k] for k, j in enumerate(peau["joints"])])
    assert np.abs(m - m[0]).max() < 0.02, "le repos n'est pas la pose de la peau : %.3f" % np.abs(m - m[0]).max()
    return m[0]


def image(source, i, moitie):
    im = source.j["images"][i]
    v = source.j["bufferViews"][im["bufferView"]]
    octets = bytes(source.bin[v.get("byteOffset", 0):v.get("byteOffset", 0) + v["byteLength"]])
    if moitie:
        p = Image.open(io.BytesIO(octets)).convert("RGB")
        f = io.BytesIO()
        p.resize((p.width // 2, p.height // 2), Image.LANCZOS).save(f, "JPEG", quality=88)
        octets = f.getvalue()
    return octets


def chausser(ancien, pos, joints, poids):
    """Remet les semelles à la hauteur de celles de boss.glb (au repos, elles sont au-dessus de zéro), et raccourcit
    les orteils arrière, qui plongeaient dans le sol quand le talon se lève."""
    pos, monde = pos.copy(), ancien.monde(ancien.repos())
    for patte in PATTES:
        i = ancien.noeud(os_de(patte, "foot"))
        w = (poids * (joints == ancien.j["skins"][0]["joints"].index(i))).sum(1)
        if "front" in patte:
            pos[:, 1] += w * 0.12
        else:
            loin = np.maximum(pos[:, 2] - monde[i][2, 3], 0)
            pos[:, 2] -= w * np.maximum(loin - 0.5, 0) * 0.22
            pos[:, 1] += w * (0.03 + 0.15 * np.minimum(loin, 0.5) + 0.11 * np.maximum(loin - 0.5, 0))
    return pos


def greffer(ancien, source):
    """Un fichier neuf : nœuds, os et gestes de `ancien`, maillage et images de `source`."""
    g = Glb()
    g.j["nodes"], g.j["scenes"], g.j["scene"] = ancien.j["nodes"], ancien.j["scenes"], 0
    peau = ancien.j["skins"][0]
    g.j["skins"] = [{"joints": peau["joints"], "inverseBindMatrices": g.ajouter(ancien.lire(peau["inverseBindMatrices"]), "MAT4")}]
    au_monde, vers = liaison(source), np.linalg.inv(liaison(ancien))
    tourne = (vers @ au_monde)[:3, :3]
    tourne /= np.cbrt(np.linalg.det(tourne))
    rang = {ancien.j["nodes"][n]["name"]: k for k, n in enumerate(peau["joints"])}
    vieux = [rang[source.j["nodes"][n]["name"]] for n in source.j["skins"][0]["joints"]]
    g.j.update({"images": [], "textures": [], "materials": [], "meshes": [{"name": "cethiel", "primitives": []}]})
    for m in source.j["materials"]:
        def texture(t, nom, moitie=False):
            g.j["images"].append({"name": m["name"] + "_" + nom, "mimeType": "image/jpeg",
                                  "bufferView": g.vue(image(source, source.j["textures"][t["index"]]["source"], moitie))})
            g.j["textures"].append({"source": len(g.j["images"]) - 1})
            return {"index": len(g.j["textures"]) - 1}
        pbr = m["pbrMetallicRoughness"]
        matiere = texture(pbr["metallicRoughnessTexture"], "matiere", True)
        g.j["materials"].append({"name": m["name"], "normalTexture": texture(m["normalTexture"], "relief"), "occlusionTexture": matiere,
            "pbrMetallicRoughness": {"baseColorTexture": texture(pbr["baseColorTexture"], "couleur"), "metallicRoughnessTexture": matiere, "metallicFactor": 0.0}})
    maille = next(n for n in source.j["nodes"] if "skin" in n)["mesh"]
    for p in source.j["meshes"][maille]["primitives"]:
        a = p["attributes"]
        pos, nor = source.lire(a["POSITION"]), source.lire(a["NORMAL"])
        joints = np.array(vieux)[source.lire(a["JOINTS_0"]).astype(int)]
        pos = chausser(ancien, (np.c_[pos, np.ones(len(pos))] @ au_monde.T)[:, :3], joints, source.lire(a["WEIGHTS_0"]))
        g.j["meshes"][0]["primitives"].append({"material": p["material"],
            "indices": g.ajouter(source.lire(p["indices"]), "SCALAR", 5125),
            "attributes": {
                "POSITION": g.ajouter((np.c_[pos, np.ones(len(pos))] @ vers.T)[:, :3], "VEC3", bornes=True),
                "NORMAL": g.ajouter(nor @ tourne.T, "VEC3"),
                "TEXCOORD_0": g.ajouter(source.lire(a["TEXCOORD_0"]), "VEC2"),
                "JOINTS_0": g.ajouter(joints, "VEC4", 5121),
                "WEIGHTS_0": g.ajouter(source.lire(a["WEIGHTS_0"]), "VEC4")}})
    for a in ancien.j["animations"]:
        neuf, faits = {"name": a["name"], "samplers": [], "channels": a["channels"]}, {}
        for s in a["samplers"]:
            for cle in ("input", "output"):
                if s[cle] not in faits:
                    faits[s[cle]] = g.ajouter(ancien.lire(s[cle]), ancien.j["accessors"][s[cle]]["type"], bornes=cle == "input")
            neuf["samplers"].append({**s, "input": faits[s["input"]], "output": faits[s["output"]]})
        g.j.setdefault("animations", []).append(neuf)
    return g


def sous_le_sol(g, nom):
    """Le point le plus bas des pattes (os des pieds) pendant le geste, en mètres."""
    duree = float(g.lire(next(a for a in g.j["animations"] if a["name"] == nom)["samplers"][0]["input"])[-1, 0])
    pieds = [g.j["skins"][0]["joints"].index(g.noeud(os_de(p, "foot"))) for p in PATTES]
    choix = [np.isin(g.lire(p["attributes"]["JOINTS_0"])[np.arange(g.j["accessors"][p["attributes"]["JOINTS_0"]]["count"]),
             g.lire(p["attributes"]["WEIGHTS_0"]).argmax(1)], pieds) for p in g.j["meshes"][0]["primitives"]]
    return min(min(s[c][:, 1].min() for (s, *_), c in zip(g.triangles(g.echantillonner(nom, t)), choix) if c.any())
               for t in np.linspace(0, duree, 9))


def main():
    ancien, source = Glb(DOSSIER / "boss.glb"), Glb(sys.argv[1])
    g = greffer(ancien, source)
    noms = ["coup_de_pied", "recul_tete", "crache", "balance_tete", "charge", "essouffle"]
    avant = {n: sous_le_sol(g, n) for n in noms + ["attente", "marche"]}
    for nom in noms:
        corriger(g, nom)
    # l'ancien contenu des gestes corrigés ne sert plus : on recopie ce qui reste
    g = greffer_propre(g)
    for nom in avant:
        print("%-13s point le plus bas des pattes : %+.2f m avant, %+.2f m après" % (nom, avant[nom], sous_le_sol(g, nom)))
    g.ecrire(Path(sys.argv[2]) if len(sys.argv) > 2 else DOSSIER / "boss_resculpte.glb")
    print("triangles : %d avant, %d après" % tuple(sum(x.j["accessors"][p["indices"]]["count"] // 3 for p in x.j["meshes"][0]["primitives"]) for x in (ancien, g)))
    # la gueule, au milieu des deux mâchoires ouvertes du geste « crache », son +Z vers l'avant
    pose = g.echantillonner("crache", 0.0)
    monde = g.monde(pose)
    bouts = []
    for os_ in ("jaw_upper", "jaw_lower"):
        k = g.j["skins"][0]["joints"].index(g.noeud(os_))
        q = []
        for (s, *_), p in zip(g.triangles(pose), g.j["meshes"][0]["primitives"]):
            j, w = g.lire(p["attributes"]["JOINTS_0"]), g.lire(p["attributes"]["WEIGHTS_0"])
            q.append(s[(j[np.arange(len(j)), w.argmax(1)] == k)])
        q = np.concatenate(q)
        bouts.append(q[q[:, 2] > q[:, 2].max() - 0.6].mean(0))
    place = np.eye(4)
    place[:3, 3] = (bouts[0] + bouts[1]) / 2 - [0, 0, 0.4]
    place[0, 3] = 0.0
    local = np.linalg.inv(monde[g.noeud("jaw_upper")]) @ place
    print("gueule en", place[:3, 3].round(2), "; GUEULE :=", [round(float(x), 6) for x in local[:3, :4].T.ravel()])


def greffer_propre(g):
    """Le même fichier, sans les données devenues inutiles."""
    n = Glb()
    n.j.update({k: v for k, v in g.j.items() if k not in ("buffers", "bufferViews", "accessors")})
    faits = {}

    def copie(i):
        if i not in faits:
            a = g.j["accessors"][i]
            faits[i] = n.ajouter(g.lire(i), a["type"], a["componentType"], "min" in a)
        return faits[i]
    for p in n.j["meshes"][0]["primitives"]:
        p["indices"] = copie(p["indices"])
        p["attributes"] = {k: copie(v) for k, v in p["attributes"].items()}
    n.j["skins"][0]["inverseBindMatrices"] = copie(n.j["skins"][0]["inverseBindMatrices"])
    for a in n.j["animations"]:
        for s in a["samplers"]:
            s["input"], s["output"] = copie(s["input"]), copie(s["output"])
    for im in n.j["images"]:
        v = g.j["bufferViews"][im["bufferView"]]
        im["bufferView"] = n.vue(bytes(g.bin[v["byteOffset"]:v["byteOffset"] + v["byteLength"]]))
    return n


if __name__ == "__main__":
    main()

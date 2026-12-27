"""Lecture, ecriture, pose et rendu d'un modele glTF binaire a squelette.

Sert aux outils des dragons : fabriquer des animations et les regarder sans
ouvrir Godot (numpy et Pillow seulement).
"""
import json
import struct

import numpy as np

TYPES = {5120: np.int8, 5121: np.uint8, 5122: np.int16, 5123: np.uint16,
         5125: np.uint32, 5126: np.float32}
TAILLES = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16}


# --- quaternions (x, y, z, w) -------------------------------------------------

def q_axe(axe, degres):
    a = np.radians(degres) / 2.0
    axe = np.asarray(axe, float) / np.linalg.norm(axe)
    return np.array([*(axe * np.sin(a)), np.cos(a)])


def q_mul(a, b):
    ax, ay, az, aw = a
    bx, by, bz, bw = b
    return np.array([aw * bx + ax * bw + ay * bz - az * by,
                     aw * by - ax * bz + ay * bw + az * bx,
                     aw * bz + ax * by - ay * bx + az * bw,
                     aw * bw - ax * bx - ay * by - az * bz])


def q_inv(q):
    return np.array([-q[0], -q[1], -q[2], q[3]])


def q_mat(q):
    x, y, z, w = q / np.linalg.norm(q)
    return np.array([
        [1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)],
        [2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)],
        [2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)]])


def mat_q(m):
    t = np.trace(m)
    if t > 0:
        s = np.sqrt(t + 1.0) * 2
        q = [(m[2, 1] - m[1, 2]) / s, (m[0, 2] - m[2, 0]) / s,
             (m[1, 0] - m[0, 1]) / s, s / 4]
    else:
        i = int(np.argmax(np.diag(m)))
        j, k = (i + 1) % 3, (i + 2) % 3
        s = np.sqrt(1.0 + m[i, i] - m[j, j] - m[k, k]) * 2
        q = [0.0] * 4
        q[i] = s / 4
        q[j] = (m[j, i] + m[i, j]) / s
        q[k] = (m[k, i] + m[i, k]) / s
        q[3] = (m[k, j] - m[j, k]) / s
    return np.array(q) / np.linalg.norm(q)


def trs_mat(t, r, s):
    m = np.eye(4)
    m[:3, :3] = q_mat(r) * s
    m[:3, 3] = t
    return m


def decomposer(m):
    s = np.linalg.norm(m[:3, :3], axis=0)
    return m[:3, 3].copy(), mat_q(m[:3, :3] / s), s


# --- fichier ------------------------------------------------------------------

class Glb:
    def __init__(self, chemin=None):
        self.j = {"asset": {"version": "2.0"}, "buffers": [{"byteLength": 0}],
                  "bufferViews": [], "accessors": []}
        self.bin = bytearray()
        if chemin:
            b = open(chemin, "rb").read()
            n = struct.unpack("<I", b[12:16])[0]
            self.j = json.loads(b[20:20 + n])
            self.bin = bytearray(b[28 + n:])

    def lire(self, i):
        a = self.j["accessors"][i]
        v = self.j["bufferViews"][a["bufferView"]]
        n = TAILLES[a["type"]]
        t = TYPES[a["componentType"]]
        taille = n * t().itemsize
        debut = v.get("byteOffset", 0) + a.get("byteOffset", 0)
        pas = v.get("byteStride") or taille
        brut = np.frombuffer(bytes(self.bin), np.uint8, offset=debut,
                             count=pas * (a["count"] - 1) + taille)
        lignes = [brut[k * pas:k * pas + taille] for k in range(a["count"])]
        r = np.concatenate(lignes).view(t).reshape(a["count"], n)
        if a.get("normalized"):
            r = r / np.iinfo(t).max
        return r

    def vue(self, octets):
        while len(self.bin) % 4:
            self.bin.append(0)
        self.j["bufferViews"].append(
            {"buffer": 0, "byteOffset": len(self.bin), "byteLength": len(octets)})
        self.bin += octets
        return len(self.j["bufferViews"]) - 1

    def ajouter(self, donnees, genre, composant=5126, bornes=False):
        d = np.asarray(donnees, TYPES[composant])
        a = {"bufferView": self.vue(d.tobytes()), "componentType": composant,
             "count": len(d), "type": genre}
        if bornes:
            a["min"] = np.atleast_1d(d.min(axis=0)).tolist()
            a["max"] = np.atleast_1d(d.max(axis=0)).tolist()
        self.j["accessors"].append(a)
        return len(self.j["accessors"]) - 1

    def ecrire(self, chemin):
        while len(self.bin) % 4:
            self.bin.append(0)
        self.j["buffers"] = [{"byteLength": len(self.bin)}]
        t = json.dumps(self.j, separators=(",", ":")).encode()
        t += b" " * (-len(t) % 4)
        with open(chemin, "wb") as f:
            f.write(struct.pack("<III", 0x46546C67, 2, 28 + len(t) + len(self.bin)))
            f.write(struct.pack("<II", len(t), 0x4E4F534A) + t)
            f.write(struct.pack("<II", len(self.bin), 0x004E4942) + bytes(self.bin))

    # --- squelette -------------------------------------------------------

    def noeud(self, nom):
        return next(i for i, n in enumerate(self.j["nodes"]) if n.get("name") == nom)

    def parents(self):
        return {e: i for i, n in enumerate(self.j["nodes"]) for e in n.get("children", [])}

    def repos(self):
        """Pose de repos : {noeud: (translation, rotation, echelle)}."""
        pose = {}
        for i, n in enumerate(self.j["nodes"]):
            if "matrix" in n:
                pose[i] = decomposer(np.array(n["matrix"], float).reshape(4, 4).T)
            else:
                pose[i] = (np.array(n.get("translation", [0, 0, 0]), float),
                           np.array(n.get("rotation", [0, 0, 0, 1]), float),
                           np.array(n.get("scale", [1, 1, 1]), float))
        return pose

    def monde(self, pose):
        parents = self.parents()
        cache = {}

        def calc(i):
            if i not in cache:
                m = trs_mat(*pose[i])
                cache[i] = calc(parents[i]) @ m if i in parents else m
            return cache[i]
        for i in pose:
            calc(i)
        return cache

    def echantillonner(self, anim, instant, base=None):
        """Pose a l'instant donne d'une animation (nom)."""
        pose = dict(base or self.repos())
        a = next(a for a in self.j["animations"] if a["name"] == anim)
        for c in a["channels"]:
            s = a["samplers"][c["sampler"]]
            temps = self.lire(s["input"])[:, 0]
            val = self.lire(s["output"])
            k = int(np.clip(np.searchsorted(temps, instant, "right") - 1, 0, len(temps) - 1))
            k2 = min(k + 1, len(temps) - 1)
            u = 0.0
            if k2 != k:
                u = float(np.clip((instant - temps[k]) / (temps[k2] - temps[k]), 0, 1))
            v0, v1 = val[k].astype(float), val[k2].astype(float)
            quoi = c["target"]["path"]
            if quoi == "rotation" and np.dot(v0, v1) < 0:
                v1 = -v1
            v = v0 + (v1 - v0) * u
            if quoi == "rotation":
                v = v / np.linalg.norm(v)
            n = c["target"]["node"]
            t, r, e = pose[n]
            pose[n] = (v if quoi == "translation" else t,
                       v if quoi == "rotation" else r,
                       v if quoi == "scale" else e)
        return pose

    def tourner(self, pose, rotations):
        """Ajoute des rotations exprimees dans les axes du MONDE, os par os.

        `rotations` : {nom d'os: quaternion}. Les enfants suivent leur parent.
        """
        parents = self.parents()
        monde = self.monde(pose)
        nouvelle = dict(pose)
        for nom, q in rotations.items():
            i = self.noeud(nom)
            p = np.array([0, 0, 0, 1.0])
            if i in parents:
                m = monde[parents[i]][:3, :3]
                p = mat_q(m / np.linalg.norm(m, axis=0))
            t, r, e = pose[i]
            nouvelle[i] = (t, q_mul(q_mul(q_mul(q_inv(p), q), p), r), e)
        return nouvelle

    def animer(self, nom, duree, pose_a, os_animes, ips=20):
        """Fabrique l'animation `nom` a partir de `pose_a(t)`."""
        temps = np.linspace(0.0, duree, int(round(duree * ips)) + 1)
        poses = [pose_a(t) for t in temps]
        entree = self.ajouter(temps[:, None], "SCALAR", bornes=True)
        anim = {"name": nom, "samplers": [], "channels": []}
        for i in os_animes:
            for quoi, k, genre in (("translation", 0, "VEC3"), ("rotation", 1, "VEC4"),
                                   ("scale", 2, "VEC3")):
                v = np.array([p[i][k] for p in poses])
                if k == 1:
                    for n in range(1, len(v)):
                        if np.dot(v[n], v[n - 1]) < 0:
                            v[n] = -v[n]
                anim["samplers"].append({"input": entree, "output": self.ajouter(v, genre),
                                         "interpolation": "LINEAR"})
                anim["channels"].append({"sampler": len(anim["samplers"]) - 1,
                                         "target": {"node": i, "path": quoi}})
        self.j.setdefault("animations", []).append(anim)

    # --- sommets ---------------------------------------------------------

    def triangles(self, pose):
        """Sommets poses (monde), uv, indices et couleur par primitive."""
        monde = self.monde(pose)
        sortie = []
        for i, n in enumerate(self.j["nodes"]):
            if "mesh" not in n:
                continue
            for prim in self.j["meshes"][n["mesh"]]["primitives"]:
                at = prim["attributes"]
                p = self.lire(at["POSITION"]).astype(float)
                ph = np.c_[p, np.ones(len(p))]
                if "skin" in n:
                    sk = self.j["skins"][n["skin"]]
                    ibm = self.lire(sk["inverseBindMatrices"]).reshape(-1, 4, 4).transpose(0, 2, 1)
                    mats = np.array([monde[j] @ ibm[k] for k, j in enumerate(sk["joints"])])
                    js = self.lire(at["JOINTS_0"]).astype(int)
                    w = self.lire(at["WEIGHTS_0"]).astype(float)
                    w = w / w.sum(axis=1, keepdims=True)
                    m = np.einsum("vk,vkab->vab", w, mats[js])
                    s = np.einsum("vab,vb->va", m, ph)[:, :3]
                else:
                    s = (ph @ monde[i].T)[:, :3]
                uv = self.lire(at["TEXCOORD_0"]) if "TEXCOORD_0" in at else None
                idx = (self.lire(prim["indices"])[:, 0] if "indices" in prim
                       else np.arange(len(s))).reshape(-1, 3)
                mat = self.j["materials"][prim["material"]] if "material" in prim else {}
                pbr = mat.get("pbrMetallicRoughness", {})
                sortie.append((s, uv, idx, pbr.get("baseColorFactor", [0.8, 0.8, 0.8, 1])))
        return sortie


# --- rendu --------------------------------------------------------------------

def rendre(morceaux, oeil, cible, taille=(640, 420), ouverture=40.0, texture=None,
           fond=(135, 175, 220)):
    """Image (tableau uint8) vue depuis `oeil` vers `cible`."""
    l, h = taille
    img = np.zeros((h, l, 3)) + np.array(fond)
    prof = np.full((h, l), np.inf)
    av = np.asarray(cible, float) - oeil
    av /= np.linalg.norm(av)
    dr = np.cross(av, [0, 1, 0])
    dr /= np.linalg.norm(dr)
    ha = np.cross(dr, av)
    f = h / 2 / np.tan(np.radians(ouverture) / 2)
    soleil = np.array([0.4, 0.8, 0.45])
    soleil /= np.linalg.norm(soleil)
    for s, uv, idx, couleur in morceaux:
        r = s - oeil
        z = r @ av
        xy = np.c_[l / 2 + f * (r @ dr) / z, h / 2 - f * (r @ ha) / z]
        base = np.array(couleur[:3]) ** (1 / 2.2) * 255
        for tri in idx:
            if (z[tri] < 0.1).any():
                continue
            a, b, c = xy[tri]
            det = (b[1] - c[1]) * (a[0] - c[0]) + (c[0] - b[0]) * (a[1] - c[1])
            if abs(det) < 1e-9:
                continue
            x0, y0 = np.maximum(np.floor(xy[tri].min(axis=0)).astype(int), 0)
            x1 = min(int(np.ceil(xy[tri][:, 0].max())), l - 1)
            y1 = min(int(np.ceil(xy[tri][:, 1].max())), h - 1)
            if x1 < x0 or y1 < y0:
                continue
            gx, gy = np.meshgrid(np.arange(x0, x1 + 1) + 0.5, np.arange(y0, y1 + 1) + 0.5)
            u = ((b[1] - c[1]) * (gx - c[0]) + (c[0] - b[0]) * (gy - c[1])) / det
            v = ((c[1] - a[1]) * (gx - c[0]) + (a[0] - c[0]) * (gy - c[1])) / det
            w = 1 - u - v
            dedans = (u >= -1e-6) & (v >= -1e-6) & (w >= -1e-6)
            d = 1 / (u / z[tri[0]] + v / z[tri[1]] + w / z[tri[2]])
            zone = prof[y0:y1 + 1, x0:x1 + 1]
            voir = dedans & (d < zone)
            if not voir.any():
                continue
            zone[voir] = d[voir]
            n = np.cross(s[tri[1]] - s[tri[0]], s[tri[2]] - s[tri[0]])
            n /= np.linalg.norm(n) + 1e-12
            eclat = 0.45 + 0.6 * abs(n @ soleil)
            if texture is not None and uv is not None:
                t = u[..., None] * uv[tri[0]] + v[..., None] * uv[tri[1]] + w[..., None] * uv[tri[2]]
                th, tl = texture.shape[:2]
                px = texture[(t[..., 1] % 1 * th).astype(int) % th,
                             (t[..., 0] % 1 * tl).astype(int) % tl]
                teinte = px[voir][:, :3] * eclat
            else:
                teinte = base * eclat
            img[y0:y1 + 1, x0:x1 + 1][voir] = teinte
    return np.clip(img, 0, 255).astype(np.uint8)

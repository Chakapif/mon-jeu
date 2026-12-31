#!/usr/bin/env python3
"""matieres.py mesurer modele.glb [...]        : lumière renvoyée par chaque matière d'un modèle, pesée par la surface vraiment visible.
matieres.py relever entree.glb sortie.glb [cible=6] : relève les zones trop sombres, dans les images de couleur du modèle. Voir LISEZMOI.md.
Lancer avec python3 -I. Lit GLB et glTF (PNG, JPEG, WebP) ; ne lit pas les mailles compressées (Draco, meshopt). N'écrase jamais l'entrée."""
import io, json, os, struct, sys
from pathlib import Path
import numpy as np
from PIL import Image
W = np.array([.2126, .7152, .0722])
lin = lambda x: np.where(x <= .04045, x / 12.92, ((x + .055) / 1.055) ** 2.4)
rev = lambda x: np.where(x <= .0031308, x * 12.92, 1.055 * np.maximum(x, 1e-9) ** (1 / 2.4) - .055)
TYPES = {5120: "i1", 5121: "u1", 5122: "<i2", 5123: "<u2", 5125: "<u4", 5126: "<f4"}; NB = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16}


def a_cote(f, uri):
    """Les octets d'un fichier cité par le modèle. Refusé s'il n'est pas dans le dossier du modèle : un modèle piégé ferait lire un autre fichier."""
    racine = Path(f).resolve().parent; cible = (racine / uri).resolve()
    if not cible.is_relative_to(racine): sys.exit(f"chemin refusé, hors du dossier du modèle : {uri}")
    return cible.read_bytes()


class Modele:
    def __init__(self, f):
        b = memoryview(open(f, "rb").read()); self.f = f
        if b[:4] == b"glTF":
            n = struct.unpack("<I", b[12:16])[0]; self.j = json.loads(bytes(b[20:20 + n])); tampons = [b[28 + n:]]
        else:
            self.j = json.loads(bytes(b)); tampons = [a_cote(f, x["uri"]) for x in self.j["buffers"]]
        self.vues = [tampons[v["buffer"]][v.get("byteOffset", 0):v.get("byteOffset", 0) + v["byteLength"]] for v in self.j.get("bufferViews", [])]; self.im = {}

    def acces(self, i):
        a = self.j["accessors"][i]; v = self.j["bufferViews"][a["bufferView"]]; t = np.dtype(TYPES[a["componentType"]]); k = NB[a["type"]]; p = v.get("byteStride", t.itemsize * k)
        o = np.frombuffer(self.vues[a["bufferView"]], "u1")[a.get("byteOffset", 0):]; r = np.lib.stride_tricks.as_strided(o, (a["count"], t.itemsize * k), (p, 1)).copy().view(t).astype(float)
        return r / np.iinfo(t).max if a.get("normalized") else r

    def placees(self):
        """[(maille, matrice 3 x 3)] : chaque maille à l'échelle où on la voit (le nœud, ou l'os pour un corps animé)"""
        N = self.j.get("nodes", []); monde = {}
        def matrice(n):
            if "matrix" in n: return np.array(n["matrix"], float).reshape(4, 4).T[:3, :3]
            x, y, z, w = n.get("rotation", [0, 0, 0, 1]); R = np.array([[1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)], [2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)], [2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)]])
            return R * n.get("scale", [1, 1, 1])
        pile = [(i, np.eye(3)) for i in set(range(len(N))) - {c for n in N for c in n.get("children", [])}]
        while pile: i, P = pile.pop(); monde[i] = P @ matrice(N[i]); pile += [(c, monde[i]) for c in N[i].get("children", [])]
        out = []
        for i, n in enumerate(N):
            if "mesh" not in n: continue
            M = monde[i]
            if "skin" in n:
                s = self.j["skins"][n["skin"]]; M = monde[s["joints"][0]]
                if "inverseBindMatrices" in s: M = M @ self.acces(s["inverseBindMatrices"])[0].reshape(4, 4).T[:3, :3]
            out.append((self.j["meshes"][n["mesh"]], M))
        return out or [(x, np.eye(3)) for x in self.j["meshes"]]

    def source(self, t):
        t = self.j["textures"][t["index"]]; return t["source"] if "source" in t else next(e["source"] for e in t["extensions"].values() if "source" in e)

    def image(self, i):
        """L'image entière en octets (4096 x 4096 : 67 Mo). Deux gardées au plus. Pas de réduction : elle mêlerait les morceaux d'un atlas à son fond noir."""
        if i not in self.im:
            while len(self.im) > 1: self.im.pop(next(iter(self.im)))
            x = self.j["images"][i]; d = self.vues[x["bufferView"]] if "bufferView" in x else a_cote(self.f, x["uri"])
            self.im[i] = np.asarray(Image.open(io.BytesIO(d)).convert("RGBA"))
        return self.im[i]


def mesurer(f, tirages=40000):
    m = Modele(f); hasard = np.random.default_rng(1); par = {}
    for maille, M3 in m.placees():
        for p in maille["primitives"]:
            if p.get("extensions", {}).get("KHR_draco_mesh_compression"): sys.exit("maille compressée (Draco) : exporter sans compression pour mesurer")
            v = m.acces(p["attributes"]["POSITION"]) @ M3.T; t = (m.acces(p["indices"]).astype(int).ravel() if "indices" in p else np.arange(len(v))).reshape(-1, 3)
            aire = np.linalg.norm(np.cross(v[t[:, 1]] - v[t[:, 0]], v[t[:, 2]] - v[t[:, 0]]), axis=1) / 2
            if aire.sum() > 0: par.setdefault(p.get("material"), []).append((p, t, aire))
    total = sum(a.sum() for l in par.values() for _, _, a in l); print("%s\n%-26s %8s %8s %15s %9s %6s %13s  %s" % (f, "matière", "surface", "lumière", "5e à 95e cent.", "< 1,3 %", "métal", "normal", "avis"))
    for k, l in par.items():
        mat = m.j["materials"][k] if k is not None else {}; ex = mat.get("extensions", {})
        if "KHR_materials_pbrSpecularGlossiness" in ex or {"specularTexture", "specularColorTexture"} & set(ex.get("KHR_materials_specular", {})): print("%-26s format reflet : passer d'abord metal_vrai.py" % mat.get("name", "sans nom")[:26]); continue
        pb = mat.get("pbrMetallicRoughness", {}); fond = np.array(pb.get("baseColorFactor", [1, 1, 1, 1])); s = sum(a.sum() for _, _, a in l); L, M = [], []
        for p, t, a in l:
            n = max(200, int(tirages * a.sum() / s)); q = hasard.choice(len(t), n, p=a / a.sum()); r = hasard.random((n, 2)); r = np.where(r.sum(1, keepdims=True) > 1, 1 - r, r); poids = np.c_[1 - r.sum(1), r]
            def lire(tex):
                uv = m.acces(p["attributes"]["TEXCOORD_%d" % tex.get("texCoord", 0)]); e = tex.get("extensions", {}).get("KHR_texture_transform", {}); uv = uv * e.get("scale", [1, 1]) + e.get("offset", [0, 0])
                u = (uv[t[q]] * poids[..., None]).sum(1) % 1; i = m.image(m.source(tex)); return i[np.minimum((u[:, 1] * i.shape[0]).astype(int), i.shape[0] - 1), np.minimum((u[:, 0] * i.shape[1]).astype(int), i.shape[1] - 1)] / 255
            c = np.ones((n, 4)) * fond
            if "baseColorTexture" in pb: x = lire(pb["baseColorTexture"]); c = np.c_[lin(x[:, :3]), x[:, 3]] * fond
            if "COLOR_0" in p["attributes"]: c[:, :3] *= (m.acces(p["attributes"]["COLOR_0"])[t[q]] * poids[..., None]).sum(1)[:, :3]
            g = np.full(n, pb.get("metallicFactor", 1.0)); g = g * lire(pb["metallicRoughnessTexture"])[:, 2] if "metallicRoughnessTexture" in pb else g
            vu = c[:, 3] > mat.get("alphaCutoff", .5) if mat.get("alphaMode") == "MASK" else np.ones(n, bool); L.append((c[:, :3] @ W)[vu]); M.append(g[vu])
        L, M = np.concatenate(L), np.concatenate(M)
        if not len(L): continue
        med, metal = 100 * np.median(L), np.median(M); noir = 100 * (L < .013).mean()
        bas, haut = (45, 100) if metal > .5 else (3.2, 87); avis = "TROP SOMBRE" if med < (45 if metal > .5 else 1.3) else "TROP CLAIR" if med > haut else "sombre : à voir dans le jeu" if med < bas else "bon, mais des zones trop sombres" if noir > 25 and metal <= .5 else "bon"
        print("%-26s %6.0f %% %6.1f %% %6.1f à %4.1f %% %7.0f %% %6.2f %6s à %3d %%  %s" % (mat.get("name", "sans nom")[:26], 100 * s / total, med, *(100 * np.percentile(L, [5, 95])), noir, metal, ("%g" % bas).replace(".", ","), haut, avis))
        if any("COLOR_0" in p["attributes"] for p, _, _ in l): print("    ATTENTION, couleurs par sommet : bien plus sombre dans le jeu, à vérifier")


def flou(a, r=7):
    for _ in range(2):
        for ax in (0, 1):
            a = np.moveaxis(a, ax, 0); q = np.pad(a, ((r + 1, r),) + ((0, 0),) * (a.ndim - 1), mode="edge").cumsum(0); a = np.moveaxis((q[2 * r + 1:] - q[:-2 * r - 1]) / (2 * r + 1), 0, ax)
    return a


def relever(e, s, cible=6.0):
    """Le gain suit la clarté moyenne de chaque zone : le grain garde son contraste ; ce qui est au-dessus de la cible (peau, métal clair) ne bouge pas."""
    if os.path.abspath(e) == os.path.abspath(s): sys.exit("la sortie doit être un autre fichier que l'entrée")
    m = Modele(e); j = m.j; T = float(cible) / 100; faites = set()
    if open(e, "rb").read(4) != b"glTF" or len(j["buffers"]) > 1: sys.exit("relever ne prend que des .glb")
    for mat in j["materials"]:
        if mat.get("extras", {}).get("releve"): sys.exit("déjà relevé : repartir du modèle d'origine")
        pb = mat.setdefault("pbrMetallicRoughness", {}); t = pb.get("baseColorTexture"); em = mat.get("emissiveFactor")
        if t and m.source(t) not in faites:
            i = m.source(t); faites.add(i); r = j["images"][i]["bufferView"]; brut = Image.open(io.BytesIO(m.vues[r])); alpha = brut.mode in ("RGBA", "LA", "PA") or "transparency" in brut.info; genre = j["images"][i]["mimeType"].split("/")[1]
            m.im.clear(); p = np.asarray(brut.convert("RGBA")).copy(); del brut; e_ = max(1, int(np.ceil(max(p.shape[:2]) / 2048))); H, L_ = p.shape[0] // e_, p.shape[1] // e_; k = np.zeros((H, L_), "f4"); som = np.zeros((H, L_), "f4"); clair = lambda x: (lin(x[..., :3].astype("f4") / 255) @ W.astype("f4")); av, ap = np.zeros(1000), np.zeros(1000)
            for y in range(0, H, 128):
                x = p[y * e_:min(y + 128, H) * e_, :L_ * e_]; L = clair(x); q = (x[..., 3] > 89) & (L > .0004); f = (L.shape[0] // e_, e_, L_, e_); k[y:y + 128] = q.reshape(f).mean((1, 3)); som[y:y + 128] = (L * q).reshape(f).mean((1, 3))
            lo = flou(som) / np.maximum(flou(k), 1e-3); del som, k; gs, nb = 0.0, 0
            for y in range(0, p.shape[0], 128):
                x = p[y:y + 128]; L = clair(x); q = (x[..., 3] > 89) & (L > .0004); l = lo[np.minimum(np.arange(y, y + x.shape[0]) // e_, H - 1)][:, np.minimum(np.arange(x.shape[1]) // e_, L_ - 1)]; l = np.where(q, .75 * l + .25 * L, l)
                g = np.clip((T / np.maximum(l, .0015)) ** .8, 1, 6); c = np.clip(lin(x[..., :3].astype("f4") / 255) * g[..., None], 0, 1); av += np.histogram(L[q], 1000, (0, 1))[0]; ap += np.histogram((c @ W)[q], 1000, (0, 1))[0]; gs += g[q].sum(); nb += q.sum(); p[y:y + 128, :, :3] = (rev(c) * 255).round().clip(0, 255)
            med = lambda h: 100 * np.interp(h.sum() / 2, h.cumsum(), np.arange(1, 1001) / 1000); print("%s : %.1f %% -> %.1f %%, gain moyen %.1f" % (mat.get("name"), med(av), med(ap), gs / max(nb, 1)))
            o = io.BytesIO(); z = Image.fromarray(p, "RGBA")
            z.convert("RGBA" if alpha else "RGB").save(o, genre.upper(), **({"quality": 93, "method": 6, "exact": True} if genre == "webp" else {"quality": 94, "subsampling": 0} if genre == "jpeg" else {})); m.vues[r] = o.getvalue()
        elif em and max(em) > 0 and not t and min(pb.get("baseColorFactor", [1, 1, 1])[:3]) > .5:  # verre qui luit : l'export a perdu sa teinte et laissé un fond blanc
            pb["baseColorFactor"] = [round(.45 * v / max(em), 4) for v in em] + [1]; x = mat.get("extensions", {}).get("KHR_materials_emissive_strength")
            if x and "flam" not in mat.get("name", "").lower(): x["emissiveStrength"] = min(x["emissiveStrength"], .75)
            print(mat.get("name"), ": fond blanc remplacé par sa teinte", pb["baseColorFactor"][:3])
        mat.setdefault("extras", {})["releve"] = cible
    out = b""
    for v, d in zip(j["bufferViews"], m.vues): out += b"\0" * (-len(out) % 4); v["byteOffset"] = len(out); v["byteLength"] = len(d); out += d
    out += b"\0" * (-len(out) % 4); j["buffers"][0]["byteLength"] = len(out); J = json.dumps(j, separators=(",", ":")).encode(); J += b" " * (-len(J) % 4)
    open(s, "wb").write(struct.pack("<III", 0x46546C67, 2, 28 + len(J) + len(out)) + struct.pack("<II", len(J), 0x4E4F534A) + J + struct.pack("<II", len(out), 0x004E4942) + out); print(s, os.path.getsize(s) // 1024, "Ko")


a = sys.argv[1:]
if len(a) >= 2 and a[0] == "mesurer": [mesurer(f) for f in a[1:]]
elif len(a) in (3, 4) and a[0] == "relever": relever(a[1], a[2], float(a[3].split("=")[-1]) if len(a) > 3 else 6.0)
else: sys.exit(__doc__)

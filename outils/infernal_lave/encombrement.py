"""encombrement.py modele.glb : largeur et hauteur vraies, en mètres, par geste, et penché comme sous une porte."""
import json, struct, sys
import numpy as np
b = open(sys.argv[1], "rb").read(); n = struct.unpack("<I", b[12:16])[0]; G = json.loads(b[20:20 + n]); B = b[28 + n:]; T = {5121: "u1", 5125: "<u4", 5126: "<f4"}; NB = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16}
def lire(i): a = G["accessors"][i]; v = G["bufferViews"][a["bufferView"]]; k = NB[a["type"]]; return np.frombuffer(B, T[a["componentType"]], a["count"] * k, v["byteOffset"]).reshape(-1, k).astype(float)
def rot(q): x, y, z, w = q / np.linalg.norm(q); return np.array([[1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)], [2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)], [2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)]])
N = G["nodes"]; per = {c: i for i, q in enumerate(N) for c in q.get("children", [])}; P = G["meshes"][0]["primitives"][0]["attributes"]; X, J, W = lire(P["POSITION"]), lire(P["JOINTS_0"]).astype(int), lire(P["WEIGHTS_0"]); S = G["skins"][0]; I = lire(S["inverseBindMatrices"]).reshape(-1, 4, 4).transpose(0, 2, 1); X = np.c_[X, np.ones(len(X))]; noms = [N[j]["name"] for j in S["joints"]]
def pose(an, t, plie=None):
    tr = [[np.array(q.get(k, d), float) for k, d in (("translation", [0, 0, 0]), ("rotation", [0, 0, 0, 1]), ("scale", [1, 1, 1]))] for q in N]
    for c in (an["channels"] if an else []):
        s = an["samplers"][c["sampler"]]; h = lire(s["input"])[:, 0]; v = lire(s["output"]); k = min(np.searchsorted(h, t), len(h) - 1); tr[c["target"]["node"]][("translation", "rotation", "scale").index(c["target"]["path"])] = v[k]
    fait = {}
    def de(i):
        if i not in fait:
            m = np.eye(4); m[:3, :3] = rot(tr[i][1]) * tr[i][2]; m[:3, 3] = tr[i][0]; m = de(per[i]) @ m if i in per else m
            if plie and N[i]["name"] in plie: a = np.radians(plie[N[i]["name"]]); r = np.array([[1, 0, 0], [0, np.cos(a), -np.sin(a)], [0, np.sin(a), np.cos(a)]]); m = m.copy(); m[:3, :3] = r @ m[:3, :3]
            fait[i] = m
        return fait[i]
    M = np.stack([de(j) for j in S["joints"]]) @ I; return np.einsum("nk,nkij,nj->ni", W, M[J], X)[:, :3]
dom = np.array(noms)[J[np.arange(len(J)), W.argmax(1)]]; bras = np.array([d.startswith(("upperarm", "lowerarm", "wrist", "hand")) for d in dom])
def dit(nom, x): print("%-26s largeur %.2f m, sans les bras %.2f m, épaisseur sans les bras %.2f m, haut %.2f m, sol %.2f m" % (nom, np.ptp(x[:, 0]), np.ptp(x[~bras, 0]), np.ptp(x[~bras, 2]), x[:, 1].max(), x[:, 1].min()))
A = {a["name"]: a for a in G["animations"]}; dit("sans geste", pose(None, 0)); fin = lambda a: max(lire(s["input"]).max() for s in a["samplers"])
for g in ("Repos", "Marche", "Ecrase"):
    l = [pose(A[g], t) for t in np.linspace(0, fin(A[g]), 9)]; print("%-26s largeur au plus %.2f m, haut au plus %.2f m, sol au plus bas %.2f m, au plus haut %.2f m" % (g, max(np.ptp(x[:, 0]) for x in l), max(x[:, 1].max() for x in l), min(x[:, 1].min() for x in l), max(x[:, 1].min() for x in l)))
l = [pose(A["Marche"], t, {"spine": 40, "chest": 35, "head": -25}) for t in np.linspace(0, fin(A["Marche"]), 9)]; print("penché en marchant         largeur au plus %.2f m, haut au plus %.2f m, épaisseur de profil %.2f m, sans les bras %.2f m" % (max(np.ptp(x[:, 0]) for x in l), max(x[:, 1].max() for x in l), max(np.ptp(x[:, 2]) for x in l), max(np.ptp(x[~bras, 2]) for x in l)))
l = [pose(A["Marche"], t) for t in np.linspace(0, fin(A["Marche"]), 9)]; print("droit en marchant          épaisseur de profil %.2f m, sans les bras %.2f m" % (max(np.ptp(x[:, 2]) for x in l), max(np.ptp(x[~bras, 2]) for x in l)))

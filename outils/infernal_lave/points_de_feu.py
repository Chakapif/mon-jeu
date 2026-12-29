"""points_de_feu.py modele.glb feu.jpg sortie.json [nombre] : où naissent les flammes de l'infernal.
Les endroits les plus chauds de son corps, par vagues de plus en plus serrées : le jeu n'en garde que les premiers (« nombre »,
et moins encore de loin), qui doivent donc couvrir tout son corps à eux seuls.
Chacun : son os, sa place et sa direction dans le repère de cet os, sa taille (1 : la plus grande)."""
import json, struct, sys
import numpy as np
from PIL import Image
from scipy.spatial import cKDTree
b = open(sys.argv[1], "rb").read(); n = struct.unpack("<I", b[12:16])[0]; G = json.loads(b[20:20 + n]); B = b[28 + n:]; T = {5121: "u1", 5125: "<u4", 5126: "<f4"}; NB = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16}; N = int(sys.argv[4]) if len(sys.argv) > 4 else 72
def lire(i): a = G["accessors"][i]; v = G["bufferViews"][a["bufferView"]]; k = NB[a["type"]]; return np.frombuffer(B, T[a["componentType"]], a["count"] * k, v["byteOffset"]).reshape(-1, k).astype(float)
p = G["meshes"][0]["primitives"][0]; A = p["attributes"]; X, NO, UV, J, W = [lire(A[k]) for k in ("POSITION", "NORMAL", "TEXCOORD_0", "JOINTS_0", "WEIGHTS_0")]; F = lire(p["indices"]).astype(int).reshape(-1, 3)
S = G["skins"][0]; I = lire(S["inverseBindMatrices"]).reshape(-1, 4, 4).transpose(0, 2, 1); noms = [G["nodes"][j]["name"] for j in S["joints"]]; im = np.asarray(Image.open(sys.argv[2]).convert("RGB")).astype(float).max(2) / 255; h, l = im.shape
aire = np.linalg.norm(np.cross(X[F[:, 1]] - X[F[:, 0]], X[F[:, 2]] - X[F[:, 0]]), axis=1) / 2; r = np.random.default_rng(5); t = r.choice(len(F), 60000, p=aire / aire.sum()); c = r.dirichlet([1, 1, 1], len(t)); mix = lambda a: np.einsum("nk,nkj->nj", c, a[F[t]])
x, no, uv = mix(X), mix(NO), mix(UV); no /= np.linalg.norm(no, axis=1, keepdims=True); feu = im[np.clip((uv[:, 1] * h).astype(int), 0, h - 1), np.clip((uv[:, 0] * l).astype(int), 0, l - 1)]; chaud = np.clip((feu - .3) / .6, 0, 1); os_ = J[F[t, np.argmax(c, 1)], W[F[t, np.argmax(c, 1)]].argmax(1)].astype(int)
k = cKDTree(x); masse = np.array([chaud[v].mean() for v in k.query_ball_point(x, .055)])  # une coulée large brûle plus haut qu'une fente
note = masse * (.55 + .45 * np.clip(no[:, 1] + .4, 0, 1)) * (chaud > .2) * np.where(x[:, 1] < .12, 0, 1); note = np.sqrt(note) * np.array([{"chest": 1.7, "spine": 1.4, "epaule.l": 1.2, "epaule.r": 1.2, "head": 1.1}.get(noms[k], 1.) for k in os_]); choisis = []  # le buste et le dos d'abord
for jusqu_a, ecart in ((6, .42), (24, .2), (48, .13), (N, .09)):
    libre = note > .15
    for i in choisis: libre &= np.linalg.norm(x - x[i], axis=1) > ecart
    for i in np.argsort(-note):
        if len(choisis) >= min(jusqu_a, N): break
        if libre[i]: choisis.append(i); libre &= np.linalg.norm(x - x[i], axis=1) > ecart
o = os_; res = []
for i in choisis: m = I[o[i]]; res.append({"os": noms[o[i]], "place": (m[:3, :3] @ x[i] + m[:3, 3]).round(4).tolist(), "sens": (m[:3, :3] @ no[i]).round(3).tolist(), "taille": round(float(np.clip(note[i] / note[choisis].max(), .22, 1)), 2)})
json.dump(res, open(sys.argv[3], "w"), separators=(",", ":")); from collections import Counter; print(len(res), "flammes :", dict(Counter(q["os"] for q in res))); print("tailles", [q["taille"] for q in res][::6])

"""passe.py modele.glb [sortie.glb] : ajoute le geste « Passe » (franchir une porte de côté, accroupi, épaule gauche devant).
Sur place, en boucle, il avance vers +Z. Donne sa largeur en travers, sa hauteur et la vitesse qui colle à ses pas."""
import json, os, struct, sys
import numpy as np
F = sys.argv[1]; b = open(F, "rb").read(); n = struct.unpack("<I", b[12:16])[0]; G = json.loads(b[20:20 + n]); B = b[28 + n:]; T = {5121: "u1", 5125: "<u4", 5126: "<f4"}; NB = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16}
R = dict(ecart=.52, pas=.16, baisse=.56, buste=14., thorax=10., tete=60., bras=50., coude=-25., duree=1.0, leve=.07, genou_dehors=4.); R.update(json.loads(os.environ.get("PASSE", "{}")))
def lire(i): a = G["accessors"][i]; v = G["bufferViews"][a["bufferView"]]; k = NB[a["type"]]; return np.frombuffer(B, T[a["componentType"]], a["count"] * k, v["byteOffset"]).reshape(-1, k).astype(float)
def mq(q): x, y, z, w = np.array(q) / np.linalg.norm(q); return np.array([[1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)], [2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)], [2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)]])
def qm(m):
    k = int(np.argmax([m[0, 0], m[1, 1], m[2, 2], np.trace(m)])); q = np.zeros(4)
    if k == 3: q[:] = m[2, 1] - m[1, 2], m[0, 2] - m[2, 0], m[1, 0] - m[0, 1], 1 + np.trace(m)
    else: i, j, l = k, (k + 1) % 3, (k + 2) % 3; q[i], q[j], q[l], q[3] = 1 + 2 * m[i, i] - np.trace(m), m[j, i] + m[i, j], m[l, i] + m[i, l], m[l, j] - m[j, l]
    return q / np.linalg.norm(q)
def rot(axe, d): a = np.radians(d); c, s = np.cos(a), np.sin(a); return {"x": np.array([[1, 0, 0], [0, c, -s], [0, s, c]]), "y": np.array([[c, 0, s], [0, 1, 0], [-s, 0, c]]), "z": np.array([[c, -s, 0], [s, c, 0], [0, 0, 1]])}[axe]
V3 = lambda *a: np.array(a, float)
def vers(a, c):
    a, c = a / np.linalg.norm(a), c / np.linalg.norm(c); x = np.cross(a, c); k = np.array([[0, -x[2], x[1]], [x[2], 0, -x[0]], [-x[1], x[0], 0]]); return np.eye(3) + k + k @ k / (1 + a @ c)
N = G["nodes"]; S = G["skins"][0]; nom = {q["name"]: i for i, q in enumerate(N)}; per = {c: i for i, q in enumerate(N) for c in q.get("children", [])}; J = S["joints"]; I = lire(S["inverseBindMatrices"]).reshape(-1, 4, 4).transpose(0, 2, 1); RB = {N[j]["name"]: np.linalg.inv(m)[:3, :3] for j, m in zip(J, I)}; PB = {N[j]["name"]: np.linalg.inv(m)[:3, 3] for j, m in zip(J, I)}
ordre = []; 
def suivre(i): ordre.append(N[i]["name"]); [suivre(c) for c in N[i].get("children", []) if c in J]
suivre(nom["root"]); pere = {o: N[per[nom[o]]]["name"] for o in ordre if o != "root"}; ech = N[nom["Rig_Infernal"]].get("scale", [1])[0]
P = G["meshes"][0]["primitives"][0]["attributes"]; X, JO, W = lire(P["POSITION"]), lire(P["JOINTS_0"]).astype(int), lire(P["WEIGHTS_0"]); X = np.c_[X, np.ones(len(X))]; noms = [N[j]["name"] for j in J]
def pose(t):
    f = 2 * np.pi * t; d = {o: np.eye(3) for o in ordre}; d["hips"] = rot("y", -90) @ rot("x", 6); d["spine"] = rot("x", R["buste"]) @ rot("z", 3 * np.sin(f)); d["chest"] = rot("x", R["thorax"]); d["head"] = rot("y", R["tete"]) @ rot("x", -R["buste"])
    pli = R["buste"] + R["thorax"] + 6
    hanche = V3(0, PB["hips"][1] - R["baisse"], 0); Dh = rot("x", 6)
    for c, s, monte in ((".l", 1, 1), (".r", -1, -1)):  # les pieds s'écartent puis se rejoignent ; celui qui avance est levé
        h = hanche + Dh @ (PB["upperleg" + c] - PB["hips"]); but = V3(s * (R["ecart"] + R["pas"] * np.sin(f)), PB["foot" + c][1] + R["leve"] * max(0., monte * np.cos(f)), PB["foot" + c][2])
        u = PB["lowerleg" + c] - PB["upperleg" + c]; w = PB["foot" + c] - PB["lowerleg" + c]; a, b_ = np.linalg.norm(u), np.linalg.norm(w); v = but - h; l = min(np.linalg.norm(v), (a + b_) * .995); e = v / np.linalg.norm(v)
        g = V3(s * R["genou_dehors"], .35, 1.); g -= e * (g @ e); g /= np.linalg.norm(g); ca = np.clip((a * a + l * l - b_ * b_) / (2 * a * l), -1, 1); genou = h + a * (e * ca + g * np.sqrt(1 - ca * ca)); cheville = h + e * l
        Q1 = vers(u, genou - h); Q2 = vers(w, cheville - genou); d["upperleg" + c] = Dh.T @ Q1; d["lowerleg" + c] = Q1.T @ Q2; d["foot" + c] = Q2.T
        d["upperarm" + c] = rot("x", -pli * .9) @ rot("z", s * R["bras"]); d["lowerarm" + c] = rot("z", s * R["coude"]) @ rot("x", -8)
    D = {"root": np.eye(3)}; A = {"root": np.zeros(3)}
    for o in ordre[1:]: p = pere[o]; D[o] = D[p] @ d[o]; A[o] = A[p] + D[p] @ (PB[o] - PB[p])
    M = np.stack([np.r_[np.c_[D[o] @ RB[o], A[o]], [[0, 0, 0, 1]]] for o in noms]) @ I; x = np.einsum("nk,nkij,nj->ni", W, M[JO], X)[:, :3]
    return d, D, A, x
H = 36; img = [pose(k / H) for k in range(H)]; bas = [x[:, 1].min() for *_, x in img]; cx = np.mean([(x[:, 0].min() + x[:, 0].max()) / 2 for *_, x in img]); cz = np.mean([(x[:, 2].min() + x[:, 2].max()) / 2 for *_, x in img])
x = [q[3] - [cx, b_, cz] for q, b_ in zip(img, bas)]; pied = {c: np.array([q[2]["foot" + c] - [cx, b_, cz] for q, b_ in zip(img, bas)]) for c in (".l", ".r")}
pas = np.zeros(H); dt = R["duree"] / H
for k in range(H): c = min((".l", ".r"), key=lambda c: pied[c][k][1]); pas[k] = -(pied[c][(k + 1) % H][2] - pied[c][k][2]) / dt
top = [noms[JO[np.argmax(q[:, 1]), 0]] for q in x]
print("Passe : largeur en travers %.2f m, haut %.2f m (%s), longueur %.2f m, vitesse des pas %.2f m/s" % (ech * max(np.ptp(q[:, 0]) for q in x), ech * max(q[:, 1].max() for q in x), max(set(top), key=top.count), ech * max(np.ptp(q[:, 2]) for q in x), ech * np.mean(pas)))
if len(sys.argv) > 2:
    def vue(t, genre): 
        global B; t = np.asarray(t, "<f4"); B += b"\0" * (-len(B) % 4); G["bufferViews"].append({"buffer": 0, "byteOffset": len(B), "byteLength": t.nbytes}); B += t.tobytes(); a = {"bufferView": len(G["bufferViews"]) - 1, "componentType": 5126, "count": len(t), "type": genre}
        if genre == "SCALAR": a["min"], a["max"] = [float(t.min())], [float(t.max())]
        G["accessors"].append(a); return len(G["accessors"]) - 1
    G["animations"] = [a for a in G["animations"] if a["name"] != "Passe"]; h = vue(np.arange(H + 1) * dt, "SCALAR"); ss, cc = [], []
    for o in ordre:
        p = pere.get(o); q = np.array([qm((RB[p].T if p else np.eye(3)) @ img[k % H][0][o] @ RB[o]) for k in range(H + 1)])
        for k in range(1, H + 1): q[k] *= 1 if q[k] @ q[k - 1] >= 0 else -1
        ss.append({"input": h, "interpolation": "LINEAR", "output": vue(q, "VEC4")}); cc.append({"sampler": len(ss) - 1, "target": {"node": nom[o], "path": "rotation"}})
        l = np.array([img[k % H][2]["hips"] - [cx, bas[k % H], cz] if o == "hips" else (RB[p].T @ (PB[o] - PB[p]) if p else np.zeros(3)) for k in range(H + 1)]); l = l @ RB["root"] if o == "hips" else l
        ss.append({"input": h, "interpolation": "LINEAR", "output": vue(l, "VEC3")}); cc.append({"sampler": len(ss) - 1, "target": {"node": nom[o], "path": "translation"}})
    G["animations"].append({"name": "Passe", "samplers": ss, "channels": cc}); B += b"\0" * (-len(B) % 4); G["buffers"][0]["byteLength"] = len(B); j = json.dumps(G, separators=(",", ":")).encode(); j += b" " * (-len(j) % 4)
    with open(sys.argv[2], "wb") as s: s.write(struct.pack("<4sII", b"glTF", 2, 28 + len(j) + len(B)) + struct.pack("<I4s", len(j), b"JSON") + j + struct.pack("<I4s", len(B), b"BIN\0") + B)

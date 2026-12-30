"""images_a_part.py modele.glb dossier : sort les images du modèle à côté de lui, sinon Godot en garde deux copies.
Ses fentes prennent feu_vert.jpg ; dans le jeu, scripts/infernal_feu.gd met la couleur choisie."""
import json, os, struct, sys
b = open(sys.argv[1], "rb").read(); D = sys.argv[2]; n = struct.unpack("<I", b[12:16])[0]; G = json.loads(b[20:20 + n]); B = b[28 + n:]
sorties = {"teinte": "pierre.jpg", "normale": "pierre_relief.jpg", "etat": "pierre_rugosite.jpg", "lave": "feu_vert.jpg"}; partis = set()
for i in G["images"]:
    v = G["bufferViews"][i.pop("bufferView")]; partis.add(v["byteOffset"]); i.pop("mimeType"); i["uri"] = sorties[i["name"]]
    if i["name"] != "lave": open(os.path.join(D, i["uri"]), "wb").write(B[v["byteOffset"]:v["byteOffset"] + v["byteLength"]])
garde = [k for k, v in enumerate(G["bufferViews"]) if v["byteOffset"] not in partis]; rang = {k: r for r, k in enumerate(garde)}; N = b""; vues = []
for k in garde:
    v = G["bufferViews"][k]; N += b"\0" * (-len(N) % 4); vues.append({**v, "byteOffset": len(N)}); N += B[v["byteOffset"]:v["byteOffset"] + v["byteLength"]]
for a in G["accessors"]: a["bufferView"] = rang[a["bufferView"]]
G["bufferViews"] = vues; N += b"\0" * (-len(N) % 4); G["buffers"][0]["byteLength"] = len(N); j = json.dumps(G, separators=(",", ":")).encode(); j += b" " * (-len(j) % 4)
open(os.path.join(D, "infernal_lave.glb"), "wb").write(struct.pack("<4sII", b"glTF", 2, 28 + len(j) + len(N)) + struct.pack("<I4s", len(j), b"JSON") + j + struct.pack("<I4s", len(N), b"BIN\0") + N)

"""Positions du prédateur à chaque image d'un geste (calcul direct du squelette) -> npz."""
import sys, numpy as np
sys.path.insert(0, str(__import__("pathlib").Path(__file__).resolve().parents[1]))
import gltf_outils as go
g = go.Glb(sys.argv[1]); nom = sys.argv[2]; n_img = int(sys.argv[4])
a = next(x for x in g.j["animations"] if x["name"] == nom)
fin = max(float(g.lire(s["input"])[-1, 0]) for s in a["samplers"])
print("duree", nom, fin)
out = {"duree": fin}
for f, t in enumerate(np.linspace(0, fin, n_img, endpoint=False)):
    for k, (s, uv, idx, col) in enumerate(g.triangles(g.echantillonner(nom, float(t)))):
        out[f"f{f}_{k}"] = s
    print(f, round(float(t),3), out[f"f{f}_0"].mean(0).round(1))
np.savez(sys.argv[3], **out)

"""Sommets du prédateur : bruts (tels que modelés) et posés (Idle t=0), par primitive -> npz."""
import sys, numpy as np
sys.path.insert(0, str(__import__("pathlib").Path(__file__).resolve().parents[1]))
import gltf_outils as go
g = go.Glb(sys.argv[1])
print([a["name"] for a in g.j["animations"]])
print("noeuds avec maillage", [(n.get("name"), "skin" in n) for n in g.j["nodes"] if "mesh" in n])
sorties = {}
for nom, pose in (("brut", g.repos()), ("idle", g.echantillonner("rig|Idle", 0.0)), ("walk0", g.echantillonner("rig|walk", 0.0))):
    for k, (s, uv, idx, col) in enumerate(g.triangles(pose)):
        sorties[f"{nom}_{k}_pos"] = s; sorties[f"{nom}_{k}_idx"] = idx
        if uv is not None: sorties[f"{nom}_{k}_uv"] = uv
        print(nom, k, s.shape, s.min(0).round(1), s.max(0).round(1))
k = 0
for i, n in enumerate(g.j["nodes"]):
    if "mesh" not in n: continue
    for prim in g.j["meshes"][n["mesh"]]["primitives"]:
        sorties[f"mat_{k}"] = np.array(g.j["materials"][prim.get("material", 0)]["name"]); 
        sorties[f"raw_{k}"] = g.lire(prim["attributes"]["POSITION"]).astype(float); k += 1
np.savez(sys.argv[2], **sorties)

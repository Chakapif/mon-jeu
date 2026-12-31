#!/usr/bin/env python3
"""reposer.py entree.glb sortie.glb geste metres : à la fin d'une mort, descend encore le corps pour que son torse repose au sol.

au_sol.py arrête la chute dès que le premier point touche : un coude raide suffit alors à tenir tout le corps en l'air.
Ici, le bassin descend de « metres » de plus pendant la seconde moitié du geste. Le reste du modèle ne change pas."""
import json
import os
import struct
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from au_sol import Pose, acc, lire  # noqa: E402


def reposer(entree, sortie, geste, metres):
    j, tampon = lire(entree)
    anim = next(a for a in j["animations"] if a["name"] == geste)
    pose = Pose(j, tampon, anim)

    def profondeur(n):
        return 1 + profondeur(pose.par[n]) if n in pose.par else 0

    mobiles = [c for c in anim["channels"] if c["target"]["path"] == "translation"
               and j["accessors"][anim["samplers"][c["sampler"]]["input"]]["count"] > 2]
    canal = min(mobiles, key=lambda c: profondeur(c["target"]["node"]))
    os_ = canal["target"]["node"]
    s = anim["samplers"][canal["sampler"]]
    assert s.get("interpolation", "LINEAR") == "LINEAR"
    temps = acc(j, tampon, s["input"]).ravel()
    valeurs = acc(j, tampon, s["output"]).astype("<f4").copy()
    part = np.clip((temps / temps[-1] - 0.5) / 0.5, 0, 1)
    part = part * part * (3 - 2 * part)
    parent = pose.mondes(temps[-1])[pose.par[os_]][:3, :3] if os_ in pose.par else np.eye(3)
    valeurs += (part[:, None] * (np.linalg.inv(parent) @ np.array([0, -metres, 0]))[None]).astype("<f4")

    tampon += b"\0" * (-len(tampon) % 4)
    j["bufferViews"].append({"buffer": 0, "byteOffset": len(tampon), "byteLength": valeurs.nbytes})
    tampon += valeurs.tobytes()
    j["accessors"].append({"bufferView": len(j["bufferViews"]) - 1, "componentType": 5126, "count": len(valeurs), "type": "VEC3"})
    s["output"] = len(j["accessors"]) - 1
    j["buffers"][0]["byteLength"] = len(tampon)
    texte = json.dumps(j, separators=(",", ":")).encode()
    texte += b" " * (-len(texte) % 4)
    with open(sortie, "wb") as f:
        f.write(struct.pack("<4sII", b"glTF", 2, 28 + len(texte) + len(tampon)))
        f.write(struct.pack("<I4s", len(texte), b"JSON") + texte + struct.pack("<I4s", len(tampon), b"BIN\0") + tampon)
    return j["nodes"][os_].get("name")


if __name__ == "__main__":
    print(sys.argv[2], ":", sys.argv[3], "descendu de", sys.argv[4], "m par", reposer(sys.argv[1], sys.argv[2], sys.argv[3], float(sys.argv[4])))

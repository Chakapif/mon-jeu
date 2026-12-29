"""imports.py : dit à Godot de reprendre, pour chaque pièce, les matières de la Forteresse du Nord.

    python3 outils/grand_siege/imports.py      puis un import du projet

Écrit un .import à côté de chaque modèle qui n'en a pas. Godot complète le reste.
"""
import glob
import json
import os
import struct

ICI = os.path.dirname(os.path.abspath(__file__))
DOSSIER = os.path.abspath(os.path.join(ICI, "../../assets/mondes/grand_siege"))
MATIERES = "res://assets/chateau_nord/%s.tres"

for chemin in sorted(glob.glob(DOSSIER + "/*.glb")):
	if os.path.exists(chemin + ".import"):
		continue
	with open(chemin, "rb") as f:
		octets = f.read()
	noms = [m["name"] for m in json.loads(octets[20:20 + struct.unpack("<I", octets[12:16])[0]]).get("materials", [])]
	blocs = ",\n".join('"%s": {\n"use_external/enabled": true,\n"use_external/fallback_path": "%s",\n"use_external/path": "%s"\n}' % (n, MATIERES % n, MATIERES % n) for n in noms)
	with open(chemin + ".import", "w") as f:
		f.write('[remap]\n\nimporter="scene"\nimporter_version=1\ntype="PackedScene"\n\n[deps]\n\nsource_file="res://assets/mondes/grand_siege/%s"\n\n[params]\n\nanimation/import=false\n_subresources={%s}\n'
			% (os.path.basename(chemin), '\n"materials": {\n%s\n}\n' % blocs if noms else ""))
	print(os.path.basename(chemin), noms)

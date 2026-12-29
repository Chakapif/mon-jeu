"""Range les modèles fabriqués dans le jeu, en partageant leurs matières.

    python3 outils/objets/ranger.py <dossier de fabriquer.py> assets/objets [potion_vie casque …]

Chaque modèle sort de Blender avec ses propres images. Elles sont les mêmes d'un objet à l'autre :
ici, chacune n'est écrite qu'une fois, dans <arrivée>/matieres, et tous les modèles la citent.
"""
import json
import os
import re
import struct
import sys


def lire(fichier):
	with open(fichier, "rb") as f:
		donnees = f.read()
	n = struct.unpack("<I", donnees[12:16])[0]
	return json.loads(donnees[20:20 + n]), donnees[28 + n:]


def ecrire(fichier, fiche, contenu):
	texte = json.dumps(fiche, separators=(",", ":"), ensure_ascii=False).encode()
	texte += b" " * (-len(texte) % 4)
	contenu += b"\0" * (-len(contenu) % 4)
	with open(fichier, "wb") as f:
		f.write(struct.pack("<III", 0x46546C67, 2, 28 + len(texte) + len(contenu)))
		f.write(struct.pack("<II", len(texte), 0x4E4F534A) + texte + struct.pack("<II", len(contenu), 0x004E4942) + contenu)


def ranger(depart, arrivee, deja):
	fiche, contenu = lire(depart)
	vues, sorties = fiche["bufferViews"], set()
	morceau = lambda i: contenu[vues[i].get("byteOffset", 0):vues[i].get("byteOffset", 0) + vues[i]["byteLength"]]
	for image in fiche.get("images", []):
		vue = image.pop("bufferView")
		sorties.add(vue)
		nom = re.sub(r"^forge_\d+_", "", image["name"]) + (".jpg" if image.pop("mimeType") == "image/jpeg" else ".png")
		if deja.setdefault(nom, morceau(vue)) != morceau(vue):
			raise SystemExit("%s : deux images différentes du même nom, %s" % (depart, nom))
		image["name"] = nom.split(".")[0]
		image["uri"] = "matieres/" + nom
	# Les autres morceaux se resserrent, et tout ce qui les cite suit.
	nouveau, gardees, neuf = {}, [], b""
	for i, vue in enumerate(vues):
		if i in sorties:
			continue
		nouveau[i] = len(gardees)
		neuf += b"\0" * (-len(neuf) % 4)
		gardees.append({**vue, "byteOffset": len(neuf)})
		neuf += morceau(i)
	for acces in fiche["accessors"]:
		acces["bufferView"] = nouveau[acces["bufferView"]]
	fiche["bufferViews"], fiche["buffers"] = gardees, [{"byteLength": len(neuf)}]
	ecrire(arrivee, fiche, neuf)


if __name__ == "__main__":
	depart, arrivee, voulus = sys.argv[1], sys.argv[2], sys.argv[3:]
	os.makedirs(os.path.join(arrivee, "matieres"), exist_ok=True)
	images = {}
	for nom in sorted(os.listdir(depart)):
		if nom.endswith(".glb") and (not voulus or nom[:-4] in voulus):
			ranger(os.path.join(depart, nom), os.path.join(arrivee, nom), images)
	for nom, contenu in images.items():
		with open(os.path.join(arrivee, "matieres", nom), "wb") as f:
			f.write(contenu)
	print("%d images partagées, %d Ko" % (len(images), sum(map(len, images.values())) // 1024))

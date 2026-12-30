"""emballer_gltf.py : un modèle .gltf de Poly Haven (avec son .bin et ses images) devient un seul .glb.

    python3 outils/plus_de_cartoon/emballer_gltf.py <modele.gltf> <sortie.glb> [côté des images, 512]

Les images sont réduites (un petit objet vu de près n'a pas besoin de plus) et réécrites en JPEG.
Rien d'autre ne change : formes, matières et repères restent ceux de l'original.
"""
import io
import json
import os
import struct
import sys

from PIL import Image


def emballer(depart, arrivee, cote=512):
	dossier = os.path.dirname(os.path.abspath(depart))
	with open(depart, encoding="utf-8") as f:
		fiche = json.load(f)
	contenu = bytearray()
	for tampon in fiche["buffers"]:
		with open(os.path.join(dossier, tampon["uri"]), "rb") as f:
			contenu += f.read()
	assert len(fiche["buffers"]) == 1, "un seul .bin attendu"
	for image in fiche.get("images", []):
		photo = Image.open(os.path.join(dossier, image.pop("uri")))
		photo.thumbnail((cote, cote), Image.LANCZOS)
		sortie = io.BytesIO()
		photo.convert("RGB").save(sortie, "JPEG", quality=88)
		contenu += b"\0" * (-len(contenu) % 4)
		fiche["bufferViews"].append({"buffer": 0, "byteOffset": len(contenu), "byteLength": len(sortie.getvalue())})
		contenu += sortie.getvalue()
		image["bufferView"] = len(fiche["bufferViews"]) - 1
		image["mimeType"] = "image/jpeg"
	contenu += b"\0" * (-len(contenu) % 4)
	fiche["buffers"] = [{"byteLength": len(contenu)}]
	texte = json.dumps(fiche, separators=(",", ":"), ensure_ascii=False).encode()
	texte += b" " * (-len(texte) % 4)
	with open(arrivee, "wb") as f:
		f.write(struct.pack("<III", 0x46546C67, 2, 28 + len(texte) + len(contenu)))
		f.write(struct.pack("<II", len(texte), 0x4E4F534A) + texte + struct.pack("<II", len(contenu), 0x004E4942) + bytes(contenu))
	print("%s : %d Ko" % (arrivee, os.path.getsize(arrivee) // 1024))


if __name__ == "__main__":
	emballer(sys.argv[1], sys.argv[2], int(sys.argv[3]) if len(sys.argv) > 3 else 512)

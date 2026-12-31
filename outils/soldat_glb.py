#!/usr/bin/env python3
"""Fait un .glb d'une archive glTF de la banque (scene.gltf, scene.bin, textures/).

Hors liste.

    python3 -I outils/soldat_glb.py <archive.zip> <sortie.glb> [--cote 1024]

Les images sont réduites à --cote pixels et passent en JPEG (PNG si elles ont de la
transparence) : le dépôt reste léger. Les noms des objets et l'animation ne changent pas.
Sert aux armes du Soldat du futur (assets/soldat/).
"""
import argparse
import io
import json
import struct
import sys
import tempfile
import zipfile
from pathlib import Path

from PIL import Image


def _image(octets: bytes, cote: int) -> tuple[bytes, str]:
    image = Image.open(io.BytesIO(octets))
    image.load()
    if max(image.size) > cote:
        image = image.resize((cote, cote * image.size[1] // image.size[0]), Image.LANCZOS)
    sortie = io.BytesIO()
    if image.mode in ("RGBA", "LA", "P"):
        image.save(sortie, "PNG", optimize=True)
        return sortie.getvalue(), "image/png"
    image.convert("RGB").save(sortie, "JPEG", quality=88)
    return sortie.getvalue(), "image/jpeg"


def _aligne(octets: bytes, remplir: bytes) -> bytes:
    return octets + remplir * ((4 - len(octets) % 4) % 4)


def _dedans(racine: Path, chemin: Path, quoi: str) -> Path:
    """Le chemin résolu, s'il reste dans le dossier extrait ; sinon l'outil s'arrête."""
    cible = chemin.resolve()
    if not cible.is_relative_to(racine.resolve()):
        sys.exit(f"chemin refusé, hors du dossier extrait ({quoi}) : {chemin}")
    return cible


def fabriquer(archive: Path, sortie: Path, cote: int) -> None:
    with tempfile.TemporaryDirectory() as dossier, zipfile.ZipFile(archive) as zf:
        racine = Path(dossier)
        for nom in zf.namelist():
            _dedans(racine, racine / nom, "nom dans l'archive")
        zf.extractall(racine)
        gltf_chemin = next(racine.rglob("*.gltf"))
        base = gltf_chemin.parent
        gltf = json.loads(gltf_chemin.read_text())
        if len(gltf.get("buffers", [])) != 1:
            sys.exit("un seul fichier .bin est prévu")
        binaire = bytearray(_dedans(racine, base / gltf["buffers"][0]["uri"], "buffers[0].uri").read_bytes())
        for image in gltf.get("images", []):
            donnees, type_mime = _image(_dedans(racine, base / image.pop("uri"), "images[].uri").read_bytes(), cote)
            while len(binaire) % 4:
                binaire.append(0)
            gltf["bufferViews"].append({"buffer": 0, "byteOffset": len(binaire), "byteLength": len(donnees)})
            image["bufferView"] = len(gltf["bufferViews"]) - 1
            image["mimeType"] = type_mime
            binaire += donnees
    binaire = _aligne(bytes(binaire), b"\0")
    gltf["buffers"] = [{"byteLength": len(binaire)}]
    texte = _aligne(json.dumps(gltf, separators=(",", ":")).encode(), b" ")
    sortie.parent.mkdir(parents=True, exist_ok=True)
    with open(sortie, "wb") as f:
        f.write(struct.pack("<III", 0x46546C67, 2, 12 + 8 + len(texte) + 8 + len(binaire)))
        f.write(struct.pack("<II", len(texte), 0x4E4F534A) + texte)
        f.write(struct.pack("<II", len(binaire), 0x004E4942) + binaire)
    print(f"{sortie} : {sortie.stat().st_size // 1024} Ko")


if __name__ == "__main__":
    lecteur = argparse.ArgumentParser()
    lecteur.add_argument("archive", type=Path)
    lecteur.add_argument("sortie", type=Path)
    lecteur.add_argument("--cote", type=int, default=1024)
    a = lecteur.parse_args()
    fabriquer(a.archive, a.sortie, a.cote)

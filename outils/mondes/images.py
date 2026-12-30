"""Les images d'un monde : relief.exr (hauteurs en mètres) et matieres.png.

    from images import ecrire_relief, lire_relief, ecrire_matieres
    ecrire_relief("assets/mondes/gnipa/relief.exr", hauteurs)   # tableau numpy, carré, en mètres
    ecrire_matieres("assets/mondes/gnipa/matieres.png", terre, roche, vegetation, speciale)  # de 0 à 1

La première ligne du tableau est le nord, la première colonne l'ouest. L'EXR est écrit ici,
en 32 bits et un seul canal : le PNG et l'EXR 16 bits perdraient des centimètres, et aucune
bibliothèque EXR n'est installée d'office avec Python.
"""
import struct
import zlib

import numpy as np
from PIL import Image


def _attribut(nom, genre, valeur):
    return nom.encode() + b"\0" + genre.encode() + b"\0" + struct.pack("<i", len(valeur)) + valeur


def ecrire_relief(chemin, hauteurs):
    h = np.ascontiguousarray(hauteurs, dtype="<f4")
    if h.ndim != 2 or h.shape[0] != h.shape[1]:
        raise ValueError(f"le relief doit être carré, pas {h.shape}")
    if not np.isfinite(h).all():
        raise ValueError("le relief contient une hauteur qui n'est pas un nombre")
    haut, large = h.shape
    boite = struct.pack("<4i", 0, 0, large - 1, haut - 1)
    canal = b"Y\0" + struct.pack("<iB3xii", 2, 0, 1, 1) + b"\0"  # 2 : nombre à virgule de 32 bits
    tete = b"\x76\x2f\x31\x01" + struct.pack("<i", 2)
    tete += _attribut("channels", "chlist", canal) + _attribut("compression", "compression", b"\2")
    tete += _attribut("dataWindow", "box2i", boite) + _attribut("displayWindow", "box2i", boite)
    tete += _attribut("lineOrder", "lineOrder", b"\0") + _attribut("pixelAspectRatio", "float", struct.pack("<f", 1))
    tete += _attribut("screenWindowCenter", "v2f", struct.pack("<2f", 0, 0))
    tete += _attribut("screenWindowWidth", "float", struct.pack("<f", 1)) + b"\0"
    blocs = []
    for y in range(haut):
        brut = np.frombuffer(h[y].tobytes(), np.uint8)
        melange = np.concatenate([brut[0::2], brut[1::2]]).astype(np.int16)
        ecarts = melange.copy()
        ecarts[1:] = (melange[1:] - melange[:-1] + 128) % 256
        serre = zlib.compress(ecarts.astype(np.uint8).tobytes(), 9)
        if len(serre) >= brut.size:
            serre = brut.tobytes()
        blocs.append(struct.pack("<2i", y, len(serre)) + serre)
    debut = len(tete) + 8 * haut
    table = b""
    for bloc in blocs:
        table += struct.pack("<Q", debut)
        debut += len(bloc)
    with open(chemin, "wb") as f:
        f.write(tete + table + b"".join(blocs))


def lire_relief(chemin):
    """Relit un fichier écrit par ecrire_relief()."""
    octets = open(chemin, "rb").read()
    i = 8
    large = haut = 0
    while octets[i]:
        fin = octets.index(b"\0", i)
        nom = octets[i:fin].decode()
        fin = octets.index(b"\0", fin + 1)
        taille = struct.unpack_from("<i", octets, fin + 1)[0]
        if nom == "dataWindow":
            _, _, x, y = struct.unpack_from("<4i", octets, fin + 5)
            large, haut = x + 1, y + 1
        i = fin + 5 + taille
    i += 1 + 8 * haut
    h = np.empty((haut, large), "<f4")
    for y in range(haut):
        _, taille = struct.unpack_from("<2i", octets, i)
        serre = octets[i + 8:i + 8 + taille]
        i += 8 + taille
        if taille < large * 4:
            ecarts = np.frombuffer(zlib.decompress(serre), np.uint8).astype(np.int64)
            ecarts[1:] -= 128
            melange = (np.cumsum(ecarts) % 256).astype(np.uint8)
            brut = np.empty(large * 4, np.uint8)
            brut[0::2], brut[1::2] = melange[:large * 2], melange[large * 2:]
            serre = brut.tobytes()
        h[y] = np.frombuffer(serre, "<f4")
    return h


def ecrire_matieres(chemin, terre, roche, vegetation, speciale):
    couches = np.stack([terre, roche, vegetation, speciale], axis=-1)
    Image.fromarray((np.clip(couches, 0, 1) * 255 + 0.5).astype(np.uint8), "RGBA").save(chemin, optimize=True)

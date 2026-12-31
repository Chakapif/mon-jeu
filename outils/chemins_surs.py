"""chemins_surs.py : un modèle ne fait lire que les fichiers de son dossier. Une bibliothèque, pas une commande."""
import json
import struct
import sys
from pathlib import Path
from urllib.parse import unquote


def verifier_chemins(f, racine):
    """Tout fichier cité par le modèle doit être dans [racine] : une archive piégée ferait entrer un autre fichier de l'ordinateur."""
    with open(f, "rb") as h:
        b = h.read(20)
        j = json.loads(h.read(struct.unpack("<I", b[12:16])[0])) if b[:4] == b"glTF" else json.loads(b + h.read())
    racine = Path(racine).resolve()
    for x in j.get("buffers", []) + j.get("images", []):
        u = unquote(x.get("uri", ""))
        if u and not u.startswith("data:") and not (Path(f).resolve().parent / u).resolve().is_relative_to(racine):
            sys.exit(f"chemin refusé, hors du dossier du modèle : {u}")

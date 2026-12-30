"""Les réglages du poste pour les outils en Python : lire("MON_JEU_CACHE"). Voir reglages.exemple."""
import os
import pathlib
import re

ICI = pathlib.Path(__file__).resolve().parent
A_SOI = pathlib.Path(os.environ.get("MON_JEU_REGLAGES") or pathlib.Path.home() / ".config/mon-jeu/outils.conf")


def lire(nom):
    """La variable d'environnement, sinon le fichier du poste, sinon l'exemple du dépôt."""
    if os.environ.get(nom):
        return os.path.expanduser(os.environ[nom])
    for fichier in (A_SOI, ICI / "reglages.exemple"):
        trouve = re.search(rf"^{nom}=(.*)$", fichier.read_text(encoding="utf-8"), re.M) if fichier.exists() else None
        if trouve:
            return os.path.expanduser(trouve[1].strip())
    raise KeyError(nom)

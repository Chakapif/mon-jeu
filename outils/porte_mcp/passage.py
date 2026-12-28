"""Ce qui relie le serveur MCP au jeu : trois fichiers du dossier messages/.

Le pendant de scripts/passage_fichiers.gd, qui décrit ces fichiers. Pour changer de
passage (un port local, par exemple), une classe avec les mêmes trois fonctions suffit :
annonce(), demander(), lire_image().
"""
import json
import os
import pathlib
import re
import shutil
import subprocess
import time
import uuid

RACINE = pathlib.Path(__file__).resolve().parents[2]
PAS_OUVERTE = "La porte du jeu est fermée : le jeu doit être lancé avec --terminal, sur la carte d'essai."


class Ferme(Exception):
    """Le jeu ne peut pas répondre ; le message dit pourquoi."""


def dossiers_possibles():
    """Où Godot range user://messages : sous Linux, et sous Windows vu de WSL."""
    projet = (RACINE / "project.godot").read_text(encoding="utf-8")
    nom = re.search(r'^config/name="(.*)"$', projet, re.M).group(1)
    donnees = pathlib.Path(os.environ.get("XDG_DATA_HOME") or pathlib.Path.home() / ".local/share")
    bases = [donnees / "godot"]
    if os.environ.get("APPDATA"):
        bases.append(pathlib.Path(os.environ["APPDATA"]) / "Godot")
    elif shutil.which("cmd.exe") and shutil.which("wslpath"):
        try:
            windows = subprocess.run(["cmd.exe", "/c", "echo %APPDATA%"], capture_output=True, timeout=10,
                                     cwd=os.path.dirname(shutil.which("cmd.exe")),  # un dossier de Windows
                                     stdin=subprocess.DEVNULL).stdout.decode(errors="replace").strip()
            linux = subprocess.run(["wslpath", "-u", windows], capture_output=True, text=True, timeout=10,
                                   stdin=subprocess.DEVNULL).stdout.strip()
            bases.append(pathlib.Path(linux) / "Godot")
        except (OSError, subprocess.SubprocessError):
            pass  # pas de Windows joignable : reste le dossier de Linux
    return [base / "app_userdata" / nom / "messages" for base in bases]


class PassageFichiers:
    INTERVALLE = 0.05  # s entre deux lectures de la réponse

    def __init__(self, dossier=None):
        self._dossiers = [pathlib.Path(dossier)] if dossier else dossiers_possibles()

    def _ouvert(self):
        """(dossier, annonce) du jeu ouvert le plus récemment, ou (None, None)."""
        trouves = []
        for dossier in self._dossiers:
            try:
                fichier = dossier / "porte.json"
                annonce = json.loads(fichier.read_text(encoding="utf-8"))
                if annonce.get("ouverte"):
                    trouves.append((fichier.stat().st_mtime, dossier, annonce))
            except (OSError, ValueError):
                pass  # absent, ou en train d'être écrit : on relira
        return max(trouves, key=lambda t: t[0])[1:] if trouves else (None, None)

    def annonce(self):
        """Ce que le jeu annonce, ou None si sa porte est fermée."""
        return self._ouvert()[1]

    def demander(self, action, parametres, delai=20.0):
        """Envoie une demande et attend sa réponse : {"ok", "texte", "donnees"}."""
        dossier, annonce = self._ouvert()
        if dossier is None:
            raise Ferme(PAS_OUVERTE)
        reponses = dossier / "porte_reponses.jsonl"
        lu = reponses.stat().st_size if reponses.exists() else 0
        demande = {"id": uuid.uuid4().hex, "secret": annonce["secret"], "action": action, "parametres": parametres}
        with open(dossier / "porte_demandes.jsonl", "ab") as fichier:
            fichier.write(json.dumps(demande, ensure_ascii=False).encode() + b"\n")
        fin = time.monotonic() + delai
        while time.monotonic() < fin:
            time.sleep(self.INTERVALLE)
            try:
                with open(reponses, "rb") as fichier:
                    fichier.seek(lu)
                    nouveau = fichier.read()
            except OSError:
                continue  # le jeu est en train d'y écrire
            entier = nouveau[:nouveau.rfind(b"\n") + 1]
            lu += len(entier)
            for ligne in entier.splitlines():
                reponse = json.loads(ligne)
                if reponse["id"] == demande["id"]:
                    return reponse
        raise Ferme(f"Le jeu n'a pas répondu en {delai:.0f} s : fermé, ou figé ? "
                    "L'action a pu être faite quand même : relis l'état avant de recommencer.")

    def lire_image(self, nom):
        """Les octets d'une capture annoncée par le jeu."""
        dossier = self._ouvert()[0]
        if dossier is None or not re.fullmatch(r"capture_\d+_\d+\.png", nom):
            raise Ferme(PAS_OUVERTE if dossier is None else "Nom d'image inattendu")
        return (dossier / nom).read_bytes()

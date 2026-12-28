#!/usr/bin/env python3
"""Vérifie le serveur MCP avec un faux jeu, par le vrai protocole (stdio) :
<venv>/bin/python outils/porte_mcp/test_serveur.py"""
import base64
import json
import pathlib
import sys
import tempfile
import threading
import time
import unittest

import anyio
from mcp import Client
from mcp.client.stdio import StdioServerParameters

from passage import PassageFichiers, dossiers_possibles

ICI = pathlib.Path(__file__).resolve().parent
SECRET = "secret-du-test"
ACTIONS = [
    {"nom": "etat", "description": "lire", "lecture": True, "parametres": {}},
    {"nom": "plafonner", "description": "changer", "lecture": False, "parametres": {
        "niveau": {"type": "entier", "description": "le niveau", "min": 1.0, "max": 60.0},
        "ou": {"type": "texte", "description": "où", "defaut": "sac"}}},
    {"nom": "capture", "description": "image", "lecture": True, "parametres": {}}]

# Le vrai serveur, dont Python note tout ce qu'il lance, ouvre au réseau ou écrit.
SURVEILLE = """
import os, runpy, sys
serveur, journal = sys.argv[1], os.open(sys.argv[2], os.O_CREAT | os.O_WRONLY)
ecrire = os.O_WRONLY | os.O_RDWR | os.O_CREAT | os.O_TRUNC | os.O_APPEND
def noter(nom, details):
    if nom == "open" and (not isinstance(details[0], (str, bytes)) or not details[2] & ecrire):
        return
    if nom == "open" or nom in ("socket.bind", "socket.connect", "subprocess.Popen", "os.system", "os.exec",
            "os.posix_spawn", "os.fork", "os.forkpty", "os.remove", "os.rename", "os.mkdir", "os.rmdir"):
        os.write(journal, f"{nom} {details[0] if details else ''}\\n".encode())
sys.addaudithook(noter)
sys.path.insert(0, os.path.dirname(serveur))
import passage
passage.dossiers_possibles()
sys.argv = [serveur] + sys.argv[3:]
runpy.run_path(serveur, run_name="__main__")
"""


class FauxJeu(threading.Thread):
    """Répond comme scripts/porte_mcp.gd."""

    def __init__(self, dossier):
        super().__init__(daemon=True)
        self.dossier = pathlib.Path(dossier)
        self.recues, self.fini = [], False
        self.ouvrir(ACTIONS)

    def ouvrir(self, actions):
        (self.dossier / "porte.json").write_text(json.dumps(
            {"version": 1, "ouverte": True, "secret": SECRET, "actions": actions}))

    def fermer(self):
        (self.dossier / "porte.json").write_text('{"ouverte": false}')

    def run(self):
        demandes, lu = self.dossier / "porte_demandes.jsonl", 0
        while not self.fini:
            time.sleep(0.02)
            lignes = demandes.read_text().splitlines() if demandes.exists() else []
            for ligne in lignes[lu:]:
                demande = json.loads(ligne)
                self.recues.append(demande)
                self.repondre(demande)
            lu = len(lignes)

    def repondre(self, demande):
        ok, donnees = demande["secret"] == SECRET, {}
        if demande["action"] == "capture":
            (self.dossier / "capture_1_002.png").write_bytes(b"une image")
            donnees = {"image": "capture_1_002.png"}
        elif demande["action"] == "plafonner":
            ok = demande["parametres"]["niveau"] != 13
            donnees = {"changes": 8}
        with open(self.dossier / "porte_reponses.jsonl", "a") as fichier:
            fichier.write(json.dumps({"id": "un-autre", "ok": True, "texte": "pas pour toi", "donnees": {}}) + "\n")
            fichier.write(json.dumps({"id": demande["id"], "ok": ok, "texte": "réponse à " + demande["action"],
                                      "donnees": donnees}) + "\n")


class TestServeur(unittest.TestCase):
    def avec_client(self, essai, lancement=(str(ICI / "serveur.py"),)):
        async def tout():
            with tempfile.TemporaryDirectory() as dossier:
                jeu = FauxJeu(dossier)
                jeu.start()
                messages = []

                async def noter(message):
                    messages.append(message)
                serveur = StdioServerParameters(command=sys.executable, args=[*lancement, "--dossier", dossier])
                async with Client(serveur, message_handler=noter, mode="legacy") as client:
                    await essai(client, jeu, messages)
                jeu.fini = True
                jeu.join()
        anyio.run(tout)

    def test_les_actions_deviennent_des_outils(self):
        async def essai(client, _jeu, _messages):
            outils = {o.name: o for o in (await client.list_tools()).tools}
            self.assertEqual(set(outils), {"porte", "etat", "plafonner", "capture"})
            self.assertTrue(outils["etat"].annotations.read_only_hint)
            self.assertFalse(outils["plafonner"].annotations.read_only_hint)
            schema = outils["plafonner"].input_schema
            self.assertEqual(schema["required"], ["niveau"])
            self.assertEqual(schema["properties"]["niveau"],
                             {"type": "integer", "description": "le niveau", "minimum": 1, "maximum": 60})
        self.avec_client(essai)

    def test_un_appel_attend_sa_reponse(self):
        async def essai(client, jeu, _messages):
            reponse = await client.call_tool("plafonner", {"niveau": 60})
            self.assertFalse(reponse.is_error)
            self.assertEqual(reponse.content[0].text, 'réponse à plafonner\n{"changes": 8}')
            self.assertEqual(jeu.recues[0]["parametres"], {"niveau": 60})
            self.assertTrue((await client.call_tool("plafonner", {"niveau": 13})).is_error)
        self.avec_client(essai)

    def test_une_capture_arrive_en_image(self):
        async def essai(client, _jeu, _messages):
            image = (await client.call_tool("capture", {})).content[1]
            self.assertEqual(base64.b64decode(image.data), b"une image")
        self.avec_client(essai)

    def test_le_jeu_se_ferme_puis_se_rouvre(self):
        async def essai(client, jeu, messages):
            await client.list_tools()
            await anyio.sleep(2.5)  # le serveur a vu la liste une fois
            jeu.fermer()
            with anyio.fail_after(10):
                while not any("ToolListChanged" in type(m).__name__ for m in messages):
                    await anyio.sleep(0.1)
            self.assertEqual([o.name for o in (await client.list_tools()).tools], ["porte"])
            reponse = await client.call_tool("etat", {})
            self.assertTrue(reponse.is_error)
            self.assertIn("--terminal", reponse.content[0].text)
            jeu.ouvrir(ACTIONS)
            self.assertIn("plafonner", (await client.call_tool("porte", {})).content[0].text)
        self.avec_client(essai)

    def test_il_ne_lance_rien_n_ecoute_rien_et_n_ecrit_que_ses_demandes(self):
        async def essai(client, jeu, _messages):
            await client.list_tools()
            await client.call_tool("plafonner", {"niveau": 60})
            await client.call_tool("capture", {})
            self.dossier = jeu.dossier
        with tempfile.NamedTemporaryFile() as journal:
            self.avec_client(essai, ("-B", "-c", SURVEILLE, str(ICI / "serveur.py"), journal.name))
            self.assertEqual(set(journal.read().decode().splitlines()), {f"open {self.dossier / 'porte_demandes.jsonl'}"})


class TestPassage(unittest.TestCase):
    def test_le_dossier_de_windows_est_trouve_depuis_wsl(self):
        with tempfile.TemporaryDirectory() as dossier:
            disque = pathlib.Path(dossier) / "disque c"
            (disque / "Users/quelqu un/AppData/Roaming").mkdir(parents=True)
            montages = pathlib.Path(dossier) / "mounts"
            montages.write_text("/dev/sdd / ext4 rw 0 0\ndrivers /usr/lib/wsl/drivers 9p ro,aname=drivers;fmask=222 0 0\n"
                                "C:\\134 " + str(disque).replace(" ", "\\040") + " 9p rw,noatime,aname=drvfs;path=C:\\ 0 0\n")
            trouves = dossiers_possibles(montages)
            self.assertEqual(len(trouves), 2)
            self.assertTrue(trouves[1].is_relative_to(disque / "Users/quelqu un/AppData/Roaming/Godot/app_userdata"))
            self.assertEqual(len(dossiers_possibles(dossier + "/absent")), 1)

    def test_sans_reponse_le_message_est_honnete(self):
        with tempfile.TemporaryDirectory() as dossier:
            FauxJeu(dossier)  # annonce, mais ne répond pas
            with self.assertRaisesRegex(Exception, "a pu être faite"):
                PassageFichiers(dossier).demander("etat", {}, delai=0.3)

    def test_un_nom_d_image_ne_sort_pas_du_dossier(self):
        with tempfile.TemporaryDirectory() as dossier:
            FauxJeu(dossier)
            with self.assertRaisesRegex(Exception, "inattendu"):
                PassageFichiers(dossier).lire_image("../porte.json")


if __name__ == "__main__":
    unittest.main()

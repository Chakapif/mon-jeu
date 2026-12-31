"""Pilote un Firefox sans fenêtre, pour les tests de la page. Protocole Marionette, livré avec Firefox : rien à installer.

Il faut `firefox`, ou son chemin dans la variable FIREFOX."""
import base64
import json
import os
import pathlib
import shutil
import socket
import subprocess
import time

FIREFOX = os.environ.get("FIREFOX") or shutil.which("firefox")


class Firefox:
    def __init__(self, dossier, taille=(1500, 950)):
        with socket.socket() as s:
            s.bind(("127.0.0.1", 0))
            port = s.getsockname()[1]
        profil = pathlib.Path(dossier) / "profil"
        profil.mkdir()
        (profil / "user.js").write_text(f'user_pref("marionette.port", {port});\nuser_pref("app.update.enabled", false);\n'
                                        'user_pref("datareporting.policy.dataSubmissionEnabled", false);\n')
        self.programme = subprocess.Popen([FIREFOX, "--headless", "--no-remote", "--marionette", "--profile", str(profil), "about:blank"],
                                          stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, env=os.environ | {"MOZ_HEADLESS": "1"})
        for _ in range(120):
            try:
                self.prise = socket.create_connection(("127.0.0.1", port), timeout=60)
                break
            except OSError:
                time.sleep(0.25)
        self.flux, self.n = self.prise.makefile("rb"), 0
        self.lire()
        self.dire("WebDriver:NewSession")
        self.dire("WebDriver:SetWindowRect", width=taille[0], height=taille[1])

    def lire(self):
        taille = b""
        while (c := self.flux.read(1)) != b":":
            taille += c
        return json.loads(self.flux.read(int(taille)))

    def dire(self, nom, **options):
        self.n += 1
        message = json.dumps([0, self.n, nom, options]).encode()
        self.prise.sendall(str(len(message)).encode() + b":" + message)
        _, _, erreur, reponse = self.lire()
        if erreur:
            raise RuntimeError(f"{nom} : {erreur['error']} : {erreur['message']}")
        return reponse

    def aller(self, adresse):
        self.dire("WebDriver:Navigate", url=adresse)

    def js(self, texte, *arguments):
        return self.dire("WebDriver:ExecuteScript", script=texte, args=list(arguments))["value"]

    def attendre(self, texte, *arguments, delai=20):
        fin = time.monotonic() + delai
        while not (v := self.js(texte, *arguments)):
            if time.monotonic() > fin:
                raise AssertionError(f"jamais vrai : {texte}")
            time.sleep(0.1)
        return v

    def souris(self, *etapes):
        """Des gestes de souris : ("va", x, y), ("appuie",), ("lache",)."""
        noms = {"appuie": "pointerDown", "lache": "pointerUp"}
        actions = [{"type": "pointerMove", "x": round(e[1]), "y": round(e[2]), "duration": 60} if e[0] == "va" else {"type": noms[e[0]], "button": 0} for e in etapes]
        self.dire("WebDriver:PerformActions", actions=[{"type": "pointer", "id": "souris", "parameters": {"pointerType": "mouse"}, "actions": actions}])
        self.dire("WebDriver:ReleaseActions")

    def cliquer(self, x, y):
        self.souris(("va", x, y), ("appuie",), ("lache",))

    def tirer(self, x, y, x2, y2):
        self.souris(("va", x, y), ("appuie",), ("va", (x + x2) / 2, (y + y2) / 2), ("va", x2, y2), ("lache",))

    def ecrire(self, texte):
        actions = [a for c in texte for a in ({"type": "keyDown", "value": c}, {"type": "keyUp", "value": c})]
        self.dire("WebDriver:PerformActions", actions=[{"type": "key", "id": "clavier", "actions": actions}])

    def photo(self, fichier):
        pathlib.Path(fichier).write_bytes(base64.b64decode(self.dire("WebDriver:TakeScreenshot", full=False)["value"]))

    def fermer(self):
        self.flux.close()
        self.prise.close()
        self.programme.terminate()
        self.programme.wait(30)

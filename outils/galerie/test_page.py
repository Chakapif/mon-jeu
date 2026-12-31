#!/usr/bin/env python3
"""Vérifie dans Firefox qu'aucune réponse ne se perd : python3 outils/galerie/test_page.py

Dossier temporaire et sujet d'exemple. Un relais, entre la page et la galerie, provoque les pannes.
Sans Firefox, ces tests sont sautés."""
import http.server
import json
import os
import pathlib
import queue
import shutil
import signal
import socket
import subprocess
import tempfile
import threading
import time
import unittest
import urllib.error
import urllib.request

from test_galerie import SUJET, lancer, port_libre

AIDES = """
const bandeau = document.getElementById("panne");
const dors = (ms) => new Promise((f) => setTimeout(f, ms));
const quand = async (vrai) => { while (!vrai()) await dors(50); };
const carte = (n) => document.querySelectorAll("#candidats .carte")[n - 1];
const clic = (n, choix) => carte(n).querySelector(`[data-choix="${choix}"]`).click();
const ecrire = (n, texte) => { const t = carte(n).querySelector("textarea"); t.focus(); t.value = texte; t.dispatchEvent(new Event("input")); };
const dire = (nom) => fetch("/dire", { method: "POST", body: JSON.stringify({ nom,
  panne: bandeau.hidden ? "" : bandeau.textContent,
  change: !document.getElementById("change").hidden, titre: document.getElementById("titre").textContent,
  textes: [...document.querySelectorAll("#candidats textarea")].map((t) => t.value),
  gardes: Object.keys(localStorage).filter((k) => k.startsWith("galerie:")).length }) });
const rater = (e) => fetch("/dire", { method: "POST", body: JSON.stringify({ nom: "erreur " + (e.message ?? e.reason) }) });
addEventListener("error", rater);
addEventListener("unhandledrejection", rater);
quand(() => %s).then(async () => { %s });
"""


class Relais(http.server.BaseHTTPRequestHandler):
    def envoyer(self, code, corps, genre):
        self.send_response(code)
        self.send_header("Content-Type", genre)
        self.send_header("Content-Length", str(len(corps)))
        self.send_header("Cache-Control", "no-store")
        self.end_headers()
        self.wfile.write(corps)

    def transmettre(self, corps=None):
        demande = urllib.request.Request(self.server.galerie + self.path, data=corps,
                                         headers={"Content-Type": "application/json"})
        try:
            with urllib.request.build_opener(urllib.request.ProxyHandler({})).open(demande, timeout=10) as r:
                return r.status, r.read(), r.headers["Content-Type"]
        except urllib.error.HTTPError as e:
            with e:
                return e.code, e.read(), e.headers["Content-Type"]

    def do_GET(self):
        if self.path == "/essai.js":
            return self.envoyer(200, (AIDES % (self.server.depart, self.server.essai)).encode(), "text/javascript")
        code, corps, genre = self.transmettre()
        if self.path == "/":
            corps = corps.replace(b"</head>", b'<script src="/essai.js" defer></script></head>')
        self.envoyer(code, corps, genre)

    def do_POST(self):
        corps = self.rfile.read(int(self.headers["Content-Length"]))
        if self.path == "/dire":
            self.server.dits.put(json.loads(corps))
            return self.envoyer(200, b"ok", "text/plain")
        self.server.envois.append(json.loads(corps))
        if self.server.refuse:
            return self.envoyer(400, b'{"erreur": "panne d\'essai"}', "application/json")
        reponse = self.transmettre(corps)
        if self.server.coupures > 0:  # enregistré, mais la page n'en sait rien
            self.server.coupures -= 1
            self.close_connection = True
            return
        self.envoyer(*reponse)

    def log_message(self, *_):
        pass


@unittest.skipUnless(shutil.which("firefox"), "Firefox n'est pas installé ici")
class Page(unittest.TestCase):
    def setUp(self):
        self.addCleanup(signal.signal, signal.SIGTERM, signal.signal(signal.SIGTERM, self.couper))
        self.dossier = pathlib.Path(tempfile.mkdtemp(prefix="galerie-page-"))
        self.addCleanup(shutil.rmtree, self.dossier, ignore_errors=True)
        port = port_libre()
        r = lancer(self.dossier / "donnees", port, "demarrer")
        self.assertEqual(r.returncode, 0, r.stderr)
        self.addCleanup(lancer, self.dossier / "donnees", port, "arreter")
        self.relais = http.server.ThreadingHTTPServer(("127.0.0.1", 0), Relais)
        self.relais.daemon_threads = True
        self.relais.galerie, self.relais.essai = f"http://127.0.0.1:{port}", ""
        self.relais.dits, self.relais.envois, self.relais.refuse, self.relais.coupures = queue.Queue(), [], False, 0
        threading.Thread(target=self.relais.serve_forever, daemon=True).start()
        self.addCleanup(self.relais.server_close)
        self.addCleanup(self.relais.shutdown)
        self.firefox = None
        self.addCleanup(self.fermer)

    def ouvrir(self, essai, depart="carte(1)"):
        self.relais.depart, self.relais.essai = depart, essai
        profil = self.dossier / "profil"
        profil.mkdir(exist_ok=True)
        self.commandes = port_libre()
        (profil / "user.js").write_text(f'user_pref("marionette.port", {self.commandes});\n')
        self.firefox = subprocess.Popen(
            ["firefox", "--headless", "--no-remote", "--marionette", "--profile", str(profil),
             f"http://localhost:{self.relais.server_address[1]}/"],
            stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)

    def quitter(self):
        """Ferme Firefox comme l'utilisateur : par « Quitter », pas en tuant le programme."""
        with socket.create_connection(("127.0.0.1", self.commandes), timeout=30) as prise:
            flux = prise.makefile("rb")

            def lire():
                taille = b""
                while (c := flux.read(1)) != b":":
                    taille += c
                return json.loads(flux.read(int(taille)))
            lire()
            for n, (nom, options) in enumerate((("WebDriver:NewSession", {}),
                                                ("Marionette:Quit", {"flags": ["eAttemptQuit"]}))):
                message = json.dumps([0, n, nom, options]).encode()
                prise.sendall(str(len(message)).encode() + b":" + message)
                self.assertIsNone(lire()[2])
        self.firefox.wait(30)
        self.firefox = None

    def couper(self, *_):
        """Essai coupé, par « timeout » par exemple : ferme quand même Firefox et la galerie d'essai."""
        self.doCleanups()
        os._exit(143)

    def fermer(self):
        if self.firefox:
            self.firefox.terminate()
            self.firefox.wait(30)
            self.firefox = None

    def dit(self, nom):
        d = self.relais.dits.get(timeout=60)
        self.assertEqual(d["nom"], nom)
        return d

    def lignes(self, combien):
        """Attend ce nombre de lignes, puis laisse à un doublon le temps d'arriver."""
        fichier, fin = self.dossier / "donnees" / "reponses.jsonl", time.monotonic() + 30
        while len(fichier.read_text(encoding="utf-8").splitlines()) < combien and time.monotonic() < fin:
            time.sleep(0.2)
        time.sleep(5)
        lignes = [json.loads(l) for l in fichier.read_text(encoding="utf-8").splitlines()]
        self.assertEqual(len(lignes), combien, lignes)
        return lignes

    def test_envoi_repete(self):
        """Deux réponses de la galerie se perdent en route : la page renvoie, une seule ligne est écrite."""
        self.relais.coupures = 2
        self.ouvrir("""clic(1, "prends"); await quand(() => !bandeau.hidden); await dire("panne");
                       await quand(() => bandeau.hidden && !Object.keys(localStorage).some((k) => k.startsWith("galerie:envoi:")));
                       await dire("fini");""")
        self.assertIn("pas encore enregistrée", self.dit("panne")["panne"])
        self.assertEqual(self.dit("fini")["gardes"], 0)
        ligne, = self.lignes(1)
        self.assertEqual((ligne["candidat"], ligne["reponse"]), ("1", "prends"))
        self.assertGreaterEqual(len(self.relais.envois), 3)
        self.assertEqual({e["envoi"] for e in self.relais.envois}, {ligne["envoi"]})

    def test_page_rechargee(self):
        """Refusés, un choix et un texte survivent à la page rechargée, puis partent seuls, une fois."""
        self.relais.refuse = True
        self.ouvrir("""if (!sessionStorage.essai) {
                         sessionStorage.essai = 1; ecrire(2, "trop claire"); clic(1, "peut-etre");
                         await quand(() => bandeau.textContent.startsWith("2 ")); await dire("avant"); location.reload();
                       } else { await quand(() => bandeau.textContent.startsWith("2 ")); await dire("après"); }""")
        for moment in ("avant", "après"):
            d = self.dit(moment)
            self.assertIn("pas encore enregistrées", d["panne"])
            self.assertEqual(d["textes"], ["", "trop claire"])
        self.relais.refuse = False
        self.assertEqual({(l["candidat"], l["reponse"], l.get("texte")) for l in self.lignes(2)},
                         {("1", "peut-etre", None), ("2", "commentaire", "trop claire")})

    def test_page_fermee(self):
        """Refusé, puis Firefox fermé : le choix part à la prochaine ouverture."""
        self.relais.refuse = True
        self.ouvrir("""clic(2, "non"); await quand(() => !bandeau.hidden); await dors(1000); await dire("refusé");""")
        self.dit("refusé")
        self.quitter()
        self.relais.refuse = False
        self.ouvrir("""await dire("rouvert");""")
        self.dit("rouvert")
        ligne, = self.lignes(1)
        self.assertEqual((ligne["candidat"], ligne["reponse"]), ("2", "non"))

    def test_sujet_change_sous_ses_yeux(self):
        """Pendant qu'il écrit, le sujet affiché ne change pas ; sa réponse vaut pour ce qu'il voyait."""
        fiche = self.dossier / "donnees" / "sujets" / SUJET / "sujet.json"
        self.ouvrir("""ecrire(1, "j'écris"); await dire("écrit"); await quand(() => !document.getElementById("change").hidden); await dors(3000);
                       await dire("changé"); clic(1, "prends");""")
        titre = self.dit("écrit")["titre"]
        fiche.write_text(fiche.read_text(encoding="utf-8").replace(titre, "Un autre titre"), encoding="utf-8")
        d = self.dit("changé")
        self.assertEqual((d["titre"], d["change"], d["textes"][0]), (titre, True, "j'écris"))
        prise = self.lignes(2)[-1]
        self.assertEqual((prise["reponse"], prise["vu"]["titre"]), ("prends", titre))

    def test_brouillon_sans_sujet(self):
        """Un brouillon vide « null », laissé par une ancienne page, est oublié ; celui d'un vrai sujet part."""
        self.ouvrir("""if (!sessionStorage.essai) {
                         sessionStorage.essai = 1;
                         localStorage.setItem("galerie:brouillon:null/", JSON.stringify({ texte: "", image: null }));
                         localStorage.setItem("galerie:brouillon:%s/2", JSON.stringify({ texte: "gardé", image: null }));
                         location.reload();
                       } else { await dire("rechargé"); await dors(5000); await dire("après"); }""" % SUJET)
        self.dit("rechargé")
        self.relais.envois.clear()  # la première page, elle, a pu envoyer le brouillon en se fermant
        d = self.dit("après")
        self.assertEqual((d["gardes"], d["panne"]), (0, ""))
        self.assertNotIn("null", {e["sujet"] for e in self.relais.envois})
        self.assertEqual([(l["candidat"], l["texte"]) for l in self.lignes(1)], [("2", "gardé")])

    def test_rien_sans_sujet_affiche(self):
        """Sans sujet affiché, une zone de texte ne garde rien et n'envoie rien."""
        shutil.rmtree(self.dossier / "donnees" / "sujets" / SUJET)
        self.ouvrir("""const t = document.getElementById("remarque"); t.value = ""; t.dispatchEvent(new Event("input"));
                       await dors(4000); await dire("vide");""",
                    depart='document.getElementById("compte").textContent.startsWith("Aucun")')
        self.assertEqual(self.dit("vide")["gardes"], 0)
        self.assertEqual(self.relais.envois, [])


if __name__ == "__main__":
    unittest.main()

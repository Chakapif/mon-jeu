#!/usr/bin/env python3
"""Vérifie le plan du monde, son service et sa page : python3 outils/plan_du_monde/test_plan.py

Tout se passe dans un dossier temporaire et sur un port libre : ni ton plan, ni ta page ne sont touchés.
Sans Firefox, les essais de la page sont sautés. PLAN_PHOTOS=<dossier> garde des images de ce qui est vu."""
import json
import math
import os
import pathlib
import shutil
import socket
import subprocess
import sys
import tempfile
import time
import unittest
import urllib.error
import urllib.request

import marionnette
from dessiner_schema import PLAN as PARTAGE

ICI = pathlib.Path(__file__).resolve().parent
OUVREUR = urllib.request.build_opener(urllib.request.ProxyHandler({}))


def aire(a):
    return abs(sum(p[0] * q[1] - q[0] * p[1] for p, q in zip(a, a[1:]))) / 2


class Donnees(unittest.TestCase):
    """Ce que le plan promet : surfaces, frontières, eau, nombres."""

    @classmethod
    def setUpClass(cls):
        cls.objets = json.loads((PARTAGE / "monde.geojson").read_text(encoding="utf-8"))["features"]
        cls.par = lambda _, **k: [o for o in cls.objets if all(o["properties"].get(c) == v for c, v in k.items())]

    def test_surfaces(self):
        a = {o["properties"]["nom"]: aire(o["geometry"]["coordinates"][0]) / 1e6 for o in self.par(couche="regions")}
        self.assertEqual(len(a), 7)
        self.assertAlmostEqual(sum(a.values()), 45.4, delta=0.3)
        for nom, v in a.items():
            self.assertAlmostEqual(v, 45.4 / 7, delta=0.07, msg=nom)

    def test_frontieres_partagees(self):
        """Deux régions voisines ont les mêmes points : ni trou, ni recouvrement."""
        cotes = {}
        for o in self.par(couche="regions"):
            r = [tuple(c) for c in o["geometry"]["coordinates"][0]]
            for p, q in zip(r, r[1:]):
                cotes[p, q] = cotes.get((p, q), 0) + 1
        self.assertEqual(set(cotes.values()), {1})
        cote = [p for p, q in cotes if (q, p) not in cotes]
        self.assertGreater(min(math.hypot(*c) for c in cote), 2500, "un trou au milieu des terres")

    def test_nombres(self):
        for genre, n in {"ville": 7, "village": 24, "hameau": 53, "port": 6, "sommet": 7, "ile-pirate": 13, "elfes": 2}.items():
            self.assertEqual(len(self.par(genre=genre)), n, genre)
        for region, n in {"Arvance": 6, "Hrafnar": 2, "Haeryong": 5, "Tsurugikawa": 3, "Iarou": 3, "Arzour": 4, "Mornuit": 1}.items():
            self.assertEqual(len(self.par(genre="village", region=region)), n, region)
        self.assertEqual(len({o["id"] for o in self.objets}), len(self.objets))

    def test_iles_et_passages(self):
        """Les routes de mer passent : ni sur une île, ni sur la terre."""
        from PIL import Image, ImageDraw
        im = Image.new("1", (4096, 4096))
        d = ImageDraw.Draw(im)
        pts = lambda a: [((x + 4096) / 2, (4096 - y) / 2) for x, y in a]
        for o in self.par(couche="regions"):
            d.polygon(pts(o["geometry"]["coordinates"][0]), fill=1)
        for o in self.par(genre="ile-pirate"):
            x, y = o["geometry"]["coordinates"]
            ile = pts([(x + u, y + v) for u, v in o["properties"]["contour"]])
            self.assertFalse(any(im.getpixel((min(4095, int(a)), min(4095, int(b)))) for a, b in ile), o["id"])
            d.polygon(ile, fill=1)
        for o in self.par(matiere="mer"):
            l = o["geometry"]["coordinates"][1:-1]
            touche = sum(im.getpixel((min(4095, int(a)), min(4095, int(b)))) for a, b in pts(l))
            self.assertLessEqual(touche, 2, o["id"])

    def test_sources(self):
        """Chaque fiche renvoie à un passage qui existe dans le carnet."""
        import importlib.machinery
        import importlib.util
        charge = importlib.machinery.SourceFileLoader("plan", str(ICI / "plan"))
        plan = importlib.util.module_from_spec(importlib.util.spec_from_loader("plan", charge))
        sys.dont_write_bytecode = True
        charge.exec_module(plan)
        sources = {s for o in self.objets for s in o["properties"]["sources"]}
        sources |= {c["source"] for c in json.loads((PARTAGE / "conflits.json").read_text(encoding="utf-8"))}
        self.assertEqual([s for s in sorted(sources) if not (plan.lire_source(s) or {}).get("lignes")], [])

    def test_qui_vit_ou(self):
        """La fiche d'une montagne s'accorde avec ce qui est posé dessus."""
        def dans(a, c):
            return sum((p[1] > c[1]) != (q[1] > c[1]) and c[0] < (q[0] - p[0]) * (c[1] - p[1]) / (q[1] - p[1]) + p[0] for p, q in zip(a, a[1:])) % 2
        for ident, mot in {"salle-1": "nains", "salle-2": "nains", "salle-3": "nains", "ermites": "ermites", "salle-abandonnee": "abandonnée"}.items():
            c = next(o for o in self.objets if o["id"] == ident)["geometry"]["coordinates"]
            sur = [o["properties"]["habitants"] for o in self.par(matiere="montagne") if dans(o["geometry"]["coordinates"][0], c)]
            self.assertTrue(sur and mot in sur[0], (ident, sur))

    def test_conflits(self):
        ids = {o["id"] for o in self.objets}
        for c in json.loads((PARTAGE / "conflits.json").read_text(encoding="utf-8")):
            for de, a, _ in c["liens"]:
                self.assertLessEqual({de, a}, ids)


class Service(unittest.TestCase):
    def setUp(self):
        self.dossier = pathlib.Path(tempfile.mkdtemp(prefix="plan-"))
        self.addCleanup(shutil.rmtree, self.dossier, ignore_errors=True)
        with socket.socket() as s:
            s.bind(("127.0.0.1", 0))
            self.port = s.getsockname()[1]
        self.donnees = self.dossier / "donnees"
        self.env = os.environ | {"PLAN_DOSSIER": str(self.donnees), "PLAN_PORT": str(self.port)}
        self.lancer("demarrer")
        self.addCleanup(self.lancer, "arreter")

    def lancer(self, *commande):
        r = subprocess.run([str(ICI / "plan"), *commande], env=self.env, capture_output=True, text=True, timeout=60)
        self.assertEqual(r.returncode, 0, r.stderr)
        return r.stdout

    def demander(self, chemin, corps=None, **entetes):
        d = urllib.request.Request(f"http://127.0.0.1:{self.port}{chemin}", headers={"Content-Type": "application/json"} | entetes,
                                   data=json.dumps(corps).encode() if corps is not None else None)
        with OUVREUR.open(d, timeout=60) as r:
            return json.load(r)

    def objet(self, ident):
        return next((o for o in self.demander("/api/plan")["objets"] if o["id"] == ident), None)

    def lignes(self):
        j = self.donnees / "journal.jsonl"
        return [json.loads(l) for l in j.read_text(encoding="utf-8").splitlines()] if j.exists() else []

    def bouger(self, envoi="essai-0001"):
        o = self.objet("ville-hrafnar")
        o["geometry"]["coordinates"] = [100, 2600]
        return self.demander("/api/geste", {"envoi": envoi, "quoi": "Déplacer Hrafnar", "changements": [{"id": o["id"], "apres": o}]})

    def test_geste_annuler_relancer(self):
        avant = self.objet("ville-hrafnar")["geometry"]["coordinates"]
        self.assertEqual(self.bouger()["annulable"], "Déplacer Hrafnar")
        self.bouger()  # le même envoi, répété : une seule ligne
        ligne, = self.lignes()
        self.assertEqual((ligne["changements"][0]["avant"]["geometry"]["coordinates"], ligne["changements"][0]["apres"]["geometry"]["coordinates"]), (avant, [100, 2600]))
        with open(self.donnees / "journal.jsonl", "a") as f:
            f.write('{"n": 2, "heu')  # une panne en pleine écriture
        self.lancer("arreter")
        self.lancer("demarrer")
        self.assertEqual(self.objet("ville-hrafnar")["geometry"]["coordinates"], [100, 2600])
        self.assertIsNone(self.demander("/api/geste", {"envoi": "essai-0002", "annuler": True})["annulable"])
        self.assertEqual(self.objet("ville-hrafnar")["geometry"]["coordinates"], avant)
        self.assertEqual(self.demander("/api/geste", {"envoi": "essai-0003", "annuler": True})["changements"], [])

    def test_refus(self):
        o = self.objet("ville-hrafnar")
        for abime in ({"geometry": {"type": "Point", "coordinates": [1, None]}}, {"id": "autre"}, {"properties": {"id": "ville-hrafnar"}}):
            with self.assertRaises(urllib.error.HTTPError) as e:
                self.demander("/api/geste", {"envoi": "essai-0004", "quoi": "x", "changements": [{"id": o["id"], "apres": o | abime}]})
            self.assertEqual(e.exception.code, 400)
            e.exception.close()
        for entete in ({"Origin": "http://ailleurs.example"}, {"Host": "ailleurs.example"}):
            with self.assertRaises(urllib.error.HTTPError) as e:
                self.demander("/api/plan", **entete)
            self.assertEqual(e.exception.code, 403)
            e.exception.close()
        self.assertEqual(self.lignes(), [])

    def test_se_relance_seul(self):
        gardien = int((self.donnees / "serveur.pid").read_text())
        enfant = int(pathlib.Path(f"/proc/{gardien}/task/{gardien}/children").read_text().split()[0])
        os.kill(enfant, 9)
        for _ in range(100):
            time.sleep(0.2)
            try:
                self.assertEqual(self.demander("/api/sante")["plan"], str(self.donnees))
                return
            except OSError:
                pass
        self.fail("le service n'est pas revenu")

    def test_image(self):
        self.bouger()
        r = self.demander("/api/image", {})
        self.assertEqual(pathlib.Path(r["fichier"]).read_bytes()[:8], b"\x89PNG\r\n\x1a\n")


@unittest.skipUnless(marionnette.FIREFOX, "Firefox n'est pas installé ici")
class Page(Service):
    test_geste_annuler_relancer = test_refus = test_se_relance_seul = test_image = None

    def setUp(self):
        super().setUp()
        self.ff = marionnette.Firefox(self.dossier)
        self.addCleanup(self.ff.fermer)
        self.ouvrir()

    def ouvrir(self):
        self.ff.aller(f"http://localhost:{self.port}/")
        self.ff.attendre("return document.body.dataset.pret === 'oui'")
        self.ff.js("window.erreurs = []; addEventListener('error', (e) => erreurs.push(e.message)); addEventListener('unhandledrejection', (e) => erreurs.push(String(e.reason)));")

    def tearDown(self):
        self.assertEqual(self.ff.js("return window.erreurs ?? []"), [])

    def outil(self, mode):
        self.ff.js("document.querySelector(`[data-mode=${arguments[0]}]`).click()", mode)

    def photo(self, nom):
        if os.environ.get("PLAN_PHOTOS"):
            self.ff.photo(pathlib.Path(os.environ["PLAN_PHOTOS"]) / f"{nom}.png")

    def attendre_lignes(self, n):
        fin = time.monotonic() + 15
        while len(self.lignes()) < n and time.monotonic() < fin:
            time.sleep(0.1)
        self.assertEqual(len(self.lignes()), n, [l["quoi"] for l in self.lignes()])
        return self.lignes()

    def test_deplacer_puis_annuler(self):
        self.photo("1-depart")
        distances = self.ff.js("return document.querySelector('#distances').textContent")
        x, y = self.ff.js(
            "const e = [...document.querySelectorAll('.lieu.ville')].find((v) => v.textContent === 'Hrafnar').getBoundingClientRect(); return [e.x + 14, e.y + 14];")
        self.outil("deplacer")
        self.ff.tirer(x, y, x + 60, y + 30)
        ligne = self.attendre_lignes(1)[0]
        self.assertTrue(ligne["quoi"].startswith("Déplacer Hrafnar de"), ligne["quoi"])
        self.assertGreaterEqual(len([c for c in ligne["changements"] if c["id"].startswith(("chemin", "caravane"))]), 3, "les routes ne suivent pas")
        self.assertNotEqual(self.ff.js("return document.querySelector('#distances').textContent"), distances)
        self.photo("2-deplace")
        self.ff.attendre("return !document.querySelector('#annuler').disabled")
        self.ff.js("document.querySelector('#annuler').click()")
        self.attendre_lignes(2)
        self.ff.attendre("return document.querySelector('#distances').textContent === arguments[0]", distances)

    def test_ajouter_dessiner_noter_mesurer(self):
        self.outil("ajouter")
        self.ff.cliquer(980, 520)
        self.attendre_lignes(1)
        self.ff.js("const n = document.querySelector('#fiche .nom'); n.value = 'Le vieux moulin'; n.dispatchEvent(new Event('change'))")
        self.attendre_lignes(2)
        self.outil("zone")
        for p in ((700, 400), (780, 400), (780, 470), (700, 400)):
            self.ff.cliquer(*p)
        self.assertEqual(self.attendre_lignes(3)[2]["changements"][0]["apres"]["geometry"]["type"], "Polygon")
        self.outil("note")
        self.ff.cliquer(860, 640)
        self.attendre_lignes(4)
        self.ff.ecrire("Ici, un pont")
        self.assertEqual(self.attendre_lignes(5)[4]["changements"][0]["apres"]["properties"]["note"], "Ici, un pont")
        self.outil("mesurer")
        self.ff.cliquer(700, 500)
        self.ff.cliquer(900, 500)
        self.assertRegex(self.ff.attendre("return document.querySelector('.mesure')?.textContent"), r"(km|m), .* s en courant")
        self.photo("3-ajouts")
        self.ouvrir()  # tout est encore là après un rechargement
        self.assertIn("Le vieux moulin", self.ff.js("return document.querySelector('#carte').textContent"))
        self.assertIn("Ici, un pont", self.ff.js("return document.querySelector('#carte').textContent"))

    def test_frontiere(self):
        """Tirer un point d'une frontière change les deux régions, et leurs surfaces."""
        avant = self.ff.js("return document.querySelector('#surfaces').textContent")
        self.outil("deplacer")
        x, y = self.ff.js("""for (let y = 420; y < 700; y += 12) for (let x = 760; x < 1050; x += 12) {
          const e = document.elementFromPoint(x, y); if (e.tagName === "path" && e.closest(".leaflet-sol-pane")) return [x, y]; }""")
        self.ff.cliquer(x, y)
        self.ff.attendre("return document.querySelectorAll('.marker-icon:not(.marker-icon-middle)').length > 3")
        self.photo("4-frontiere")
        nom = self.ff.js("return document.querySelector('#fiche .nom').value")
        plan = {o["id"]: o for o in self.demander("/api/plan")["objets"]}
        moi, autres = f"region-{nom.lower()}", set()
        for i, o in plan.items():
            if o["properties"]["couche"] == "regions" and i != f"region-{nom.lower()}":
                autres |= {tuple(c) for c in o["geometry"]["coordinates"][0]}
        partages = [c for c in plan[moi]["geometry"]["coordinates"][0] if tuple(c) in autres]
        ecran = self.ff.js("""const r = document.querySelector('#carte').getBoundingClientRect();
          return [...document.querySelectorAll('.marker-icon:not(.marker-icon-middle)')].map((e) => { const b = e.getBoundingClientRect(); return [b.x + b.width / 2, b.y + b.height / 2]; })
            .filter(([x, y]) => x > r.x + 20 && x < r.right - 380 && y > 120 && y < r.bottom - 20);""")
        self.assertTrue(partages and ecran)
        for n, (x, y) in enumerate(ecran[:8]):
            self.ff.tirer(x, y, x + 14, y + 9)
            if n == 0:  # même un point collé à un autre : le geste est enregistré, et on peut continuer
                self.assertGreater(len(self.attendre_lignes(1)[0]["changements"]), 0)
                self.assertGreater(self.ff.js("return document.querySelectorAll('.marker-icon').length"), 3)
            fin = time.monotonic() + 3
            # Un point caché sous un lieu fait bouger ce lieu : on cherche un point libre, sur une frontière.
            while not (bons := [l for l in self.lignes() if l["changements"][0]["id"] == moi and len(l["changements"]) > 1]) and time.monotonic() < fin:
                time.sleep(0.1)
            if bons:
                break
        self.assertTrue(bons, "la région voisine n'a pas suivi")
        ligne = bons[0]
        apres = [{tuple(c) for c in q["apres"]["geometry"]["coordinates"][0]} for q in ligne["changements"]]
        neuf = apres[0] - {tuple(c) for c in ligne["changements"][0]["avant"]["geometry"]["coordinates"][0]}
        self.assertTrue(neuf and neuf <= apres[1])
        self.assertNotEqual(self.ff.js("return document.querySelector('#surfaces').textContent"), avant)

    def test_panne(self):
        """Le service tombe : le geste attend dans la page, puis part seul, une fois, sans F5."""
        self.lancer("arreter")
        self.outil("ajouter")
        self.ff.cliquer(980, 520)
        self.ff.attendre("return !document.querySelector('#panne').hidden")
        self.photo("5-panne")
        self.lancer("demarrer")
        self.attendre_lignes(1)
        self.ff.attendre("return document.querySelector('#panne').hidden")
        self.assertEqual(self.ff.js("return JSON.parse(localStorage.getItem('plan:file')).length"), 0)

    def test_fiche_couches_image(self):
        self.ff.js("[...document.querySelectorAll('.lieu.ville')].find((v) => v.textContent === 'Hrafnar').click()")
        self.assertIn("corbeaux", self.ff.attendre("const c = document.querySelector('#fiche .carnet'); return c && c.textContent"))
        for c in ("sous-terre", "conflits"):
            self.ff.js("document.querySelector(`#couches [name=${arguments[0]}]`).click()", c)
        self.photo("6-fiche-et-couches")
        self.ff.js("document.querySelector('#fiche .fermer').click()")
        for _ in range(4):
            self.ff.js("document.querySelector('.leaflet-control-zoom-in').click()")
            time.sleep(0.5)
        self.photo("8-de-pres")
        self.ff.js("document.querySelector('#image').click()")
        self.ff.attendre("const i = document.querySelector('#grande-image img'); return !document.querySelector('#grande-image').hidden && i.complete && i.naturalWidth > 500", delai=60)
        self.photo("7-image")


if __name__ == "__main__":
    unittest.main(verbosity=2)

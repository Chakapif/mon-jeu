#!/usr/bin/env python3
"""Vérifie qu'un import qui n'écrit plus rien est arrêté (cote-serveur/jeu.py, attendre_import) : python3 outils/serveur/test_import_fige.py"""
import importlib.util, os, pathlib, shutil, subprocess, sys, tempfile, time, unittest

ICI = pathlib.Path(__file__).resolve().parent / 'cote-serveur'


class TestImportFige(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory(); self.avant = os.getcwd(); b = pathlib.Path(self.tmp.name, 'bin'); b.mkdir()
        for f in ('jeu.py', 'limites'): shutil.copy(ICI / f, b / f)
        s = importlib.util.spec_from_file_location('jeu_essai', b / 'jeu.py'); self.j = importlib.util.module_from_spec(s); s.loader.exec_module(self.j)
        self.j.FIGE_IMPORT = 2; self.sortie = os.path.join(self.tmp.name, 'sortie.txt')

    def tearDown(self): os.chdir(self.avant); self.tmp.cleanup()

    def lancer(self, script):
        f = open(self.sortie, 'a'); p = subprocess.Popen([sys.executable, '-c', script], stdout=f, stderr=f); f.close(); return p

    def test_fige_est_arrete(self):
        p = self.lancer('import time\nprint("un", flush=True)\ntime.sleep(60)')
        t = time.time(); c = self.j.attendre_import(p, self.sortie, time.time() + 50)
        self.assertIsNone(c); self.assertLess(time.time() - t, 15); self.assertIsNotNone(p.poll())

    def test_qui_parle_n_est_pas_fige(self):
        p = self.lancer('import time\nfor i in range(5):\n    print(i, flush=True); time.sleep(1)\n')
        self.assertEqual(self.j.attendre_import(p, self.sortie, time.time() + 50), 0)

    def test_duree_depassee(self):
        p = self.lancer('import time\nwhile True:\n    print(1, flush=True); time.sleep(.5)\n')
        with self.assertRaises(subprocess.TimeoutExpired): self.j.attendre_import(p, self.sortie, time.time() + 3)
        p.kill(); p.wait()


if __name__ == '__main__':
    unittest.main()

#!/usr/bin/env python3
"""Vérifie, dans un dossier jetable, qu'un lot joue ses tests courts d'abord et qu'au premier rouge ses longs s'arrêtent
(cote-serveur/jeu.py) : python3 outils/serveur/test_lots.py"""
import importlib.util, json, os, pathlib, shutil, sys, tempfile, unittest

ICI = pathlib.Path(__file__).resolve().parent / 'cote-serveur'


class TestLots(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory(); self.avant = os.getcwd(); b = pathlib.Path(self.tmp.name, 'bin'); b.mkdir()
        for f in ('jeu.py', 'limites'): shutil.copy(ICI / f, b / f)
        s = importlib.util.spec_from_file_location('jeu_essai', b / 'jeu.py'); self.j = importlib.util.module_from_spec(s); s.loader.exec_module(self.j)
        j = self.j; j.subprocess.run = lambda *a, **k: type('R', (), dict(returncode=0, stdout='', stderr=''))()   # aucun systemctl
        self.ids = []; lot = 'lot-1'
        for n, (t, duree) in enumerate([('test_court_a', 60), ('test_long_x', 1800), ('test_court_b', 60), ('test_long_y', 1800)]):
            i = f'{100 + n:06d}-p'; self.ids.append(i); os.makedirs(f'{j.TAC}/{i}')
            d = dict(id=i, nom=t, lot='000100-' + lot, nb=4, genre='tache', cmd=['jeu-test', f'scripts/{t}.gd'], duree=duree, proprietaire='p', mem=2048, fils=1, prio=4, cle=None, depose=0, limite=0)
            j.ecrire(f'{j.TAC}/{i}/demande.json', json.dumps(d)); open(f'{j.TAC}/{i}/sortie.txt', 'w').close()
            open(f'{j.ATT}/4-{100 + n:06d}-{i}', 'w').close()
        lot = '000100-' + lot; os.makedirs(f'{j.LOT}/{lot}'); self.lot = lot; self.stop(True)

    def stop(self, oui): self.j.ecrire(f'{self.j.LOT}/{self.lot}.json', json.dumps(dict(ids=self.ids, proprietaire='p', debut=0, stop_au_rouge=oui)))

    def tearDown(self): os.chdir(self.avant); self.tmp.cleanup()

    def code(self, i): return self.j.lire(f'{self.j.TAC}/{i}/code')

    def ordre(self, D): return [d['nom'] for d in sorted(D, key=lambda d: (4, self.j.ordre_dans_le_rang(d, d['id'][:6]), int(d['id'][:6])))]

    def test_les_courts_d_abord(self):
        self.assertEqual(self.ordre([self.j.dem(i) for i in self.ids]), ['test_court_a', 'test_court_b', 'test_long_x', 'test_long_y'])

    def test_un_ancien_lot_n_est_pas_double_par_un_nouveau(self):
        j = self.j; D = [j.dem(i) for i in self.ids[1:2]]   # l'ancien lot : il lui reste un long
        for n, t in ((200, 'test_court_neuf_1'), (201, 'test_court_neuf_2')):
            D.append(dict(id=f'{n:06d}-q', nom=t, lot='000199-tests-q', nb=2, genre='tache', cmd=['jeu-test', f'scripts/{t}.gd'], duree=60,
                          proprietaire='q', mem=1, fils=1, prio=4, cle=None, depose=0, limite=0))
        D.append(dict(id='000150-r', nom='seule', lot=None, nb=1, genre='tache', cmd=['sh'], duree=3000, proprietaire='r', mem=1, fils=1))
        self.assertEqual(self.ordre(D), ['test_long_x', 'seule', 'test_court_neuf_1', 'test_court_neuf_2'])

    def test_au_premier_rouge_les_longs_s_arretent(self):
        j = self.j; a, x, b, y = self.ids
        os.rename(f'{j.ATT}/4-000101-{x}', f'{j.ENC}/{x}')   # un long déjà parti
        os.unlink(f'{j.ATT}/4-000100-{a}'); j.finir(a, 1)
        self.assertEqual(self.code(a), '1')
        self.assertEqual(self.code(y), '75', 'le long en file ne part pas : jamais lancé, ni vert ni rouge')
        self.assertTrue(os.path.exists(f'{j.TAC}/{x}/arret'), 'le long parti est arrêté (130 à sa fin)')
        self.assertIsNone(self.code(b), 'un court du lot joue quand même')
        self.assertTrue(os.path.exists(f'{j.ATT}/4-000102-{b}'))
        self.assertIn('LONGS ARRÊTÉS', j.lire(j.JOURNAL))

    def test_sans_l_option_rien_ne_s_arrete(self):
        j = self.j; a, x, b, y = self.ids; self.stop(False)
        os.unlink(f'{j.ATT}/4-000100-{a}'); j.finir(a, 1)
        self.assertIsNone(self.code(y)); self.assertTrue(os.path.exists(f'{j.ATT}/4-000103-{y}'))

    def test_un_vert_ou_un_non_joue_n_arrete_rien(self):
        j = self.j; a, x, b, y = self.ids
        for c in (0, 75, 130, 143):
            j.finir(a, c); self.assertIsNone(self.code(y), c)


if __name__ == '__main__':
    unittest.main()

#!/usr/bin/env python3
"""Essaie l'envoyeur sans rien envoyer : un faux GitHub et un faux gh, dans un dossier jetable.

  python3 outils/serveur/envoyeur/test_envoyeur.py

Les cages ne sont pas essayées ici : elles le sont sur le serveur, à blanc (voir ENVOYEUR.md).
"""
import importlib.util
import io
import json
import os
import pathlib
import subprocess
import sys
import tarfile
import tempfile
import unittest
from unittest import mock

ICI = pathlib.Path(__file__).resolve().parent
NOM, COURRIEL = "auteur", "auteur@" + "exemple.org"
# Écrits en deux morceaux, pour que ce fichier passe lui-même les contrôles.
OUTIL = "Clau" + "de"
PRIVES = {
    "clé ou mot de passe": "cle = gh" + "p_" + "a1" * 18,
    "clé ou mot de passe (adresse)": "https://moi:" + "motdepasse1@" + "exemple.org/x",
    "adresse de courriel": "quelqu.un@" + "exemple.fr",
    "adresse de machine": "ssh 192.168." + "1.20",
    "dossier personnel": "/ho" + "me/marie/jeu",
    "mot privé": "demande à Zébulon",
    "mot privé (collé)": "var campZebulon2 = 1",
    "mot privé (majuscules)": "ZEBULON_ICI",
    "mot privé (deux mots)": "vu avec anne-lise hier"}
FAUX_GH = r'''#!/usr/bin/env python3
import json, os, pathlib, subprocess, sys
ici = pathlib.Path(__file__).resolve().parent
etat = ici / "prs.json"
prs = json.loads(etat.read_text()) if etat.exists() else []
a = sys.argv[1:]
with open(ici / "gh.jsonl", "a") as f: f.write(json.dumps(a) + "\n")
assert a[-2:] == ["-R", "Chakapif/mon-jeu"], a
def tete(b): return subprocess.run(["git", "-C", ici / "github.git", "rev-parse", "refs/heads/" + b], capture_output=True, text=True).stdout.strip()
def option(n): return a[a.index(n) + 1]
def titre(): return next(x for x in a if x.startswith("--title="))[8:]
def jointes(): return [[x, pathlib.Path(x.split("#")[0]).read_bytes()[:4].hex()] for i, x in enumerate(a) if a[i - 1] == "--attach"]
if a[:2] == ["pr", "list"]: print(json.dumps([dict(p, headRefOid=tete(p["headRefName"])) for p in prs if p["headRefName"] == option("--head")]))
elif a[:2] == ["pr", "create"]: prs.append(dict(number=len(prs) + 1, state="OPEN", isDraft="--draft" in a, isCrossRepository=False, url="adresse", baseRefName="main", mergeable="MERGEABLE", headRefName=option("--head"), titre=titre(), texte=open(option("--body-file")).read(), images=jointes()))
elif a[1] in ("edit", "ready", "merge"):
    p = prs[int(a[2]) - 1]
    if a[1] == "edit": p.update(titre=titre(), texte=open(option("--body-file")).read(), images=jointes())
    elif a[1] == "ready": p["isDraft"] = False
    else: assert option("--match-head-commit") == tete(p["headRefName"]); p["state"] = "MERGED"
elif a[1] == "view" and a[0] == "pr" and int(a[2]) <= len(prs): p = prs[int(a[2]) - 1]; print(json.dumps(dict(p, headRefOid=tete(p["headRefName"]))))
elif a[1] == "view": print(json.dumps(dict(number=int(a[2]), title="lue")))
etat.write_text(json.dumps(prs))
'''


def charger(chemin):
    spec = importlib.util.spec_from_file_location(chemin.stem, chemin)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


E = charger(ICI / "envoyeur.py")
VERIFIER = charger(ICI.parents[1] / "depot/verifier_prive.py")


def git(dossier, *arguments, entree=None, **identite):
    env = dict(os.environ, GIT_CONFIG_GLOBAL="/dev/null", GIT_CONFIG_SYSTEM="/dev/null", **identite)
    return subprocess.run(["git", "-C", dossier, *arguments], env=env, input=entree, check=True, capture_output=True, text=True).stdout.strip()


class Agents:
    """La place d'agents.py : la « cage » se contente de se mettre dans la copie."""

    def __init__(self, jeu, base):
        self.jeu, self.base = jeu, base

    def portee(self):
        return []

    def cage(self, sujet):
        return ["env", "-C", str(self.jeu / "agents" / sujet / "copie")]

    def fiche(self, sujet):
        return dict(base=self.base)


class TestEnvoyeur(unittest.TestCase):
    def setUp(self):
        dossier = tempfile.TemporaryDirectory()
        self.addCleanup(dossier.cleanup)
        self.jeu = pathlib.Path(dossier.name)
        self.github, self.copie = self.jeu / "github.git", self.jeu / "agents/lac/copie"
        (self.jeu / "agents/lac/reponses").mkdir(parents=True)
        subprocess.run(["git", "init", "-q", "--bare", "-b", "main", self.github], check=True)
        subprocess.run(["git", "init", "-q", "--bare", "-b", "main", self.jeu / "depot/mon-jeu.git"], check=True)
        subprocess.run(["git", "clone", "-q", self.github, self.copie], check=True, capture_output=True)
        git(self.copie, "config", "user.name", NOM)
        git(self.copie, "config", "user.email", COURRIEL)
        git(self.copie, "checkout", "-q", "-b", "main")
        self.commit("jeu.gd", "extends Node\n# écrit par " + PRIVES["adresse de courriel"] + "\n", "Début")
        git(self.copie, "push", "-q", "origin", "main")
        self.base = git(self.copie, "rev-parse", "HEAD")
        git(self.copie, "checkout", "-q", "-b", "chantier-lac")
        (self.jeu / "gh").write_text(FAUX_GH)
        (self.jeu / "gh").chmod(0o755)
        envois = self.jeu / "envois"
        for nom, valeur in dict(JEU=self.jeu, ENVOIS=envois, DEPOT=envois / "depot.git", GH=self.jeu / "gh", ADRESSE=str(self.github),
                                cage=lambda commande, reseau=False: commande, dehors=lambda: dict(os.environ)).items():
            remplacant = mock.patch.object(E, nom, valeur)
            remplacant.start()
            self.addCleanup(remplacant.stop)
        E.preparer_depot()
        self.regler()
        E.ecrire(E.ENVOIS / "ouverts.json", '["lac"]')
        self.numero = 0

    def regler(self, mots=("Zébulon", "Anne Lise"), **plus):
        prives = self.jeu / "prives.json"
        prives.write_text(json.dumps(dict(mots=mots, auteur=dict(nom=NOM, courriel=COURRIEL), **plus)))
        self.empreintes = subprocess.run([sys.executable, "-I", ICI / "envoyeur.py", "empreintes", prives], check=True, capture_output=True, text=True).stdout
        with mock.patch("sys.stdin", io.StringIO(self.empreintes)), mock.patch("builtins.print"):
            E.regler()

    def commit(self, nom, contenu, message="Le lac brille", **identite):
        chemin = self.copie / nom
        chemin.parent.mkdir(parents=True, exist_ok=True)
        chemin.write_bytes(contenu if isinstance(contenu, bytes) else contenu.encode())
        git(self.copie, "add", "-A")
        git(self.copie, "commit", "-q", "-m", message, **identite)
        return git(self.copie, "rev-parse", "HEAD")

    def demander(self, sujet="lac", **demande):
        self.numero += 1
        return E.repondre(dict(sujet=sujet, cle=f"{self.numero:012x}", demande=demande), Agents(self.jeu, self.base), VERIFIER)

    def refuse(self, morceau, **demande):
        reponse = self.demander(**demande)
        self.assertIn(morceau, reponse.get("erreur", "ACCEPTÉ : " + str(reponse)))
        self.assertIn("REFUSÉ", self.journal()[-1])
        self.assertEqual([], [x for x in (E.ENVOIS / "travail").iterdir()])
        return reponse["erreur"]

    def accepte(self, **demande):
        reponse = self.demander(**demande)
        self.assertNotIn("erreur", reponse)
        self.assertIn("ACCEPTÉ", self.journal()[-1])
        return reponse

    def journal(self):
        return (E.ENVOIS / "journal.txt").read_text().splitlines()

    def en_ligne(self, branche="chantier-lac"):
        return subprocess.run(["git", "-C", self.github, "rev-parse", "-q", "--verify", f"refs/heads/{branche}"], capture_output=True, text=True).stdout.strip()

    def recommencer(self):
        git(self.copie, "reset", "-q", "--hard", self.base)

    # ---- les branches
    def test_une_branche_propre_part_puis_avance(self):
        premier = self.commit("lac.gd", "extends Node\n")
        self.assertIn("rien n'est parti", self.accepte(quoi="branche", a_blanc=True)["mot"])
        self.assertEqual("", self.en_ligne())
        self.assertEqual(1, self.accepte(quoi="branche")["commits"])
        self.assertEqual(premier, self.en_ligne())
        self.assertIn("a déjà", self.accepte(quoi="branche")["mot"])
        self.commit("lac.gd", "extends Node\nvar eau = 1\n")
        second = self.commit("lac.gd", "extends Node\nvar eau = 2\n")
        self.assertEqual(2, self.accepte(quoi="branche")["commits"])
        self.assertEqual(second, self.en_ligne())

    def test_ce_qui_est_prive_ne_part_pas(self):
        for quoi, texte in PRIVES.items():
            for ou, faire in {"fichier": lambda: self.commit("lac.gd", "extends Node\n" + texte + "\n"),
                              "message": lambda: self.commit("lac.gd", "extends Node\n", "Le lac\n\n" + texte)}.items():
                with self.subTest(quoi, ou=ou):
                    self.recommencer()
                    faire()
                    erreur = self.refuse(quoi.split(" (")[0], quoi="branche")
                    self.assertNotIn(texte, erreur + "\n".join(self.journal()))
        self.assertEqual("", self.en_ligne())

    def test_efface_ensuite_reste_refuse(self):
        self.commit("lac.gd", PRIVES["dossier personnel"] + "\n")
        self.commit("lac.gd", "extends Node\n")
        self.refuse("lac.gd, ligne 1 : dossier personnel", quoi="branche")

    def test_une_ligne_deja_publique_ne_bloque_pas(self):
        self.commit("jeu.gd", (self.copie / "jeu.gd").read_text() + "var eau = 1\n")
        git(self.copie, "mv", "jeu.gd", "jeu2.gd")
        git(self.copie, "commit", "-q", "-m", "Renommé")
        self.accepte(quoi="branche")

    def test_messages_et_mode_d_emploi(self):
        for message in ("Le lac\n\nCo-Author" + "ed-By: x", f"Fait avec {OUTIL}", "Aide d'une I" + "A"):
            with self.subTest(message):
                self.recommencer()
                self.commit("lac.gd", "extends Node\n", message)
                self.refuse("mention d'une IA", quoi="branche")
        self.recommencer()
        self.commit("outils/serveur/AGENTS.md", f"Les agents du serveur tournent avec {OUTIL}, une I" + "A.\n", "Mode d'emploi du serveur, j'ai relu")
        self.accepte(quoi="branche")

    def test_noms_de_fichier(self):
        for nom in ("DEMANDES.md", ".env", "cle/id_rsa", "notes/zebulon.md", ".github/workflows/x.yml", ".gitmodules"):
            with self.subTest(nom):
                self.recommencer()
                self.commit(nom, "rien\n")
                self.assertNotIn("zebulon", self.refuse("sortir" if ".git" not in nom else "réglages de GitHub", quoi="branche"))

    def test_gros_fichier_binaire_et_lien(self):
        with mock.patch.object(E, "FICHIER_MAX", 1000):
            self.commit("gros.bin", b"\0" * 1001)
            self.refuse("0 Mo", quoi="branche")
        self.recommencer()
        self.commit("lac.glb", b"glTF\0\0\0" + b'{"source":"' + PRIVES["dossier personnel"].encode() + b'/lac.blend"}\0')
        self.refuse("dossier personnel dans le fichier", quoi="branche")
        self.recommencer()
        os.symlink("../../secret", self.copie / "lien")
        self.commit("lac.gd", "extends Node\n")
        self.refuse("lien qui sort", quoi="branche")

    def test_autre_auteur(self):
        self.commit("lac.gd", "extends Node\n", GIT_AUTHOR_NAME="agent")
        self.refuse("auteur habituel (auteur)", quoi="branche")
        self.recommencer()
        self.commit("lac.gd", "extends Node\n", GIT_COMMITTER_EMAIL="agent@serveur.invalid")
        self.refuse("auteur habituel (enregistré par)", quoi="branche")

    def test_noms_de_branche(self):
        self.commit("lac.gd", "extends Node\n")
        for nom in ("main", "chantier-autre", "chantier-lac;id", "chantier-lac\n", "--force", "+chantier-lac", "chantier-lac/../main", "Jeanzantest", 3):
            with self.subTest(nom):
                self.refuse("nom de branche refusé", quoi="branche", branche=nom)
        self.refuse("n'existe pas dans ta copie", quoi="branche", branche="chantier-lac-2")
        (self.jeu / "agents/lac-gele").mkdir()
        self.refuse("autre agent", quoi="branche", branche="chantier-lac-gele")
        self.refuse("autre agent", quoi="branche", branche="chantier-lac-gele-2")
        git(self.copie, "branch", "chantier-lac-rive")
        self.assertEqual("chantier-lac-rive", self.accepte(quoi="branche", branche="chantier-lac-rive")["branche"])

    def test_ferme(self):
        self.commit("lac.gd", "extends Node\n")
        with mock.patch("builtins.print"):
            E.fermer()
            for demande in (dict(quoi="branche"), dict(quoi="pr", titre="Le lac", texte="x"), dict(quoi="prete")):
                self.refuse("pas encore ouverts", **demande)
            self.accepte(quoi="branche", a_blanc=True)
            self.accepte(quoi="lire", genre="pr", numero=1038)
            E.ouvrir("tous")
        self.accepte(quoi="branche")

    def test_branche_vide_et_histoire_reecrite(self):
        self.refuse("rien de neuf", quoi="branche")
        self.commit("lac.gd", "extends Node\n")
        premier = self.accepte(quoi="branche")["commit"]
        self.recommencer()
        self.commit("lac.gd", "extends Node3D\n")
        self.refuse("ne prolonge pas", quoi="branche")
        self.assertEqual(premier, self.en_ligne())

    def test_histoire_etrangere(self):
        git(self.copie, "checkout", "-q", "--orphan", "ailleurs")
        self.commit("lac.gd", "extends Node\n")
        git(self.copie, "branch", "-f", "chantier-lac", "ailleurs")
        self.refuse("histoire du dépôt", quoi="branche")

    def test_branche_d_un_autre_puis_confiee(self):
        tete = self.commit("lac.gd", "extends Node\n")
        git(self.copie, "push", "-q", "origin", "chantier-lac", "chantier-lac:chantier-rivage")
        self.commit("lac.gd", "extends Node\nvar eau = 1\n")
        self.refuse("pas été envoyée par toi", quoi="branche")
        E.confier(E.Envoyeur(Agents(self.jeu, self.base), VERIFIER), "chantier-lac", "lac")
        self.assertEqual(tete, E.lire_json(E.ENVOIS / "branches.json", {})["chantier-lac"]["tete"])
        self.accepte(quoi="branche")
        git(self.copie, "branch", "chantier-rivage")
        self.refuse("nom de branche refusé", quoi="branche", branche="chantier-rivage")
        E.confier(E.Envoyeur(Agents(self.jeu, self.base), VERIFIER), "chantier-rivage", "lac")
        self.accepte(quoi="branche", branche="chantier-rivage")

    def test_on_n_adopte_pas_la_branche_d_un_autre_auteur(self):
        self.commit("lac.gd", "extends Node\n", GIT_AUTHOR_NAME="Chakapif")
        git(self.copie, "push", "-q", "origin", "chantier-lac")
        with self.assertRaisesRegex(E.Refus, "autre auteur"):
            E.confier(E.Envoyeur(Agents(self.jeu, self.base), VERIFIER), "chantier-lac", "lac")

    def test_un_crochet_qui_refuse_arrete_tout(self):
        self.commit("lac.gd", "extends Node\n")
        for crochet in (self.github / "hooks/pre-receive", E.DEPOT / "hooks/pre-push"):
            with self.subTest(crochet.name):
                crochet.parent.mkdir(exist_ok=True)
                crochet.write_text("#!/bin/sh\nexit 1\n")
                crochet.chmod(0o755)
                self.refuse("a refusé l'envoi", quoi="branche")
                self.assertEqual("", self.en_ligne())
                crochet.unlink()

    def test_reglages_absents(self):
        self.commit("lac.gd", "extends Node\n")
        self.assertNotIn("bulon", self.empreintes)
        self.regler(mots=())
        self.refuse("liste des mots privés est vide", quoi="branche")
        (E.ENVOIS / "reglages.json").unlink()
        self.refuse("liste des mots privés est vide", quoi="lire", genre="pr", numero=1)

    # ---- les PR
    def test_pr_ouverte_mise_a_jour_et_prete(self):
        self.refuse("pas été envoyée par toi", quoi="pr", titre="Le lac", texte="Il brille.")
        self.commit("lac.gd", "extends Node\n")
        self.accepte(quoi="branche")
        self.refuse("pas encore de PR", quoi="prete")
        titre = "--web $(id) ; le lac"
        faite = self.accepte(quoi="pr", titre=titre, texte="Il brille.\n")
        self.assertEqual((1, True), (faite["pr"], faite["brouillon"]))
        self.assertEqual(1, self.accepte(quoi="pr", titre=titre, texte="Il brille mieux.\n")["pr"])
        self.accepte(quoi="prete")
        pr = json.loads((self.jeu / "prs.json").read_text())
        self.assertEqual((1, titre, "Il brille mieux.\n", False), (len(pr), pr[0]["titre"], pr[0]["texte"], pr[0]["isDraft"]))
        pr[0]["state"] = "MERGED"
        (self.jeu / "prs.json").write_text(json.dumps(pr))
        self.refuse("fermée ou fusionnée", quoi="pr", titre="Le lac", texte="Encore.")

    def test_titre_et_texte_refuses(self):
        for quoi, texte in dict(PRIVES, **{"mention d'une IA": f"Fait avec {OUTIL}"}).items():
            with self.subTest(quoi):
                self.refuse(quoi.split(" (")[0], quoi="pr", titre="Le lac", texte="Il brille.\n" + texte)
                self.refuse(quoi.split(" (")[0], quoi="pr", titre=texte, texte="Il brille.")
        self.refuse("titre d'une ligne", quoi="pr", titre="a\nb", texte="x")
        self.refuse("il faut un texte", quoi="pr", titre="a", texte="")

    def test_images(self):
        try:
            from PIL import Image, PngImagePlugin
        except ImportError:
            self.skipTest("PIL manque ici")
        (self.copie / ".git/info/exclude").write_text("*.png\n")
        etiquettes = PngImagePlugin.PngInfo()
        etiquettes.add_text("Source", PRIVES["dossier personnel"])
        Image.new("RGB", (8, 8), "blue").save(self.copie / "lac.png", pnginfo=etiquettes)
        (self.copie / "faux.png").write_text("rien")
        self.assertIn(b"marie", (self.copie / "lac.png").read_bytes())
        lac = dict(chemin="lac.png", legende="Le lac, de jour")
        lue = E.subprocess.run([sys.executable, "-I", "-c", E.REFAIRE], input=(self.copie / "lac.png").read_bytes(), capture_output=True).stdout
        self.assertTrue(lue.startswith(b"\x89PNG") and b"marie" not in lue)
        self.assertEqual(1, self.accepte(quoi="pr", titre="Le lac", texte="x", images=[lac], a_blanc=True)["images"])
        for morceau, image in {"ce n'est pas une image": dict(lac, chemin="faux.png"), "illisible": dict(lac, chemin="--help"),
                               "légende": dict(lac, legende="a#b"), "mot privé": dict(lac, legende="Zébulon"), "chemin": "lac.png"}.items():
            self.refuse(morceau, quoi="pr", titre="Le lac", texte="x", images=[image])
        self.refuse("dix images", quoi="pr", titre="Le lac", texte="x", images=[lac] * 11)
        self.commit("lac.gd", "extends Node\n")
        self.accepte(quoi="branche")
        self.accepte(quoi="pr", titre="Le lac", texte="x", images=[lac])
        self.assertEqual("89504e47", json.loads((self.jeu / "prs.json").read_text())[0]["images"][0][1])

    def test_lire_et_demandes_inconnues(self):
        self.assertEqual("lue", self.accepte(quoi="lire", genre="issue", numero=297)["lu"]["title"])
        for numero in ("297; id", -1, True, "--web", None):
            self.refuse("son numéro", quoi="lire", genre="pr", numero=numero)
        self.refuse("son numéro", quoi="lire", genre="repo", numero=3)
        self.refuse("demande inconnue", quoi="effacer")
        self.refuse("demande inconnue", quoi=["branche"])
        with self.assertRaises(RuntimeError):
            E.gh("pr", "merge", "1")
        with self.assertRaises(RuntimeError):
            E.gh("repo", "delete")

    # ---- la fusion, éteinte
    def test_fusion(self):
        tete = self.commit("lac.gd", "extends Node\n")
        self.accepte(quoi="branche")
        self.accepte(quoi="pr", titre="Le lac", texte="x")
        demande = dict(quoi="fusionner", numero=1, lots=["12"])
        self.refuse("éteinte", **demande)
        self.regler(fusion=True, integrateurs=["autre"])
        self.refuse("réservée", **demande)
        self.regler(integrateurs=["lac"])
        self.refuse("éteinte", **demande)
        self.refuse("brouillon", **demande, a_blanc=True)
        self.regler(fusion=True, integrateurs=["lac"])
        erreur = self.refuse("brouillon", **demande)
        self.assertIn("images ne sont pas acceptées", erreur)
        self.assertIn("lot 12 introuvable", erreur)
        self.accepte(quoi="prete")
        E.accepter("1", tete)
        lot, tache = self.jeu / "lots/000012-tests-lac", self.jeu / "taches/000013-t"
        lot.mkdir(parents=True)
        tache.mkdir(parents=True)
        lot.with_suffix(".json").write_text(json.dumps(dict(ids=["000013-t"])))
        (tache / "demande.json").write_text(json.dumps(dict(nom="t", commit=self.base, cmd=["jeu-test", "t"])))
        self.refuse("pas les tests de ce commit", **demande)
        (tache / "demande.json").write_text(json.dumps(dict(nom="t", commit=tete, cmd=["jeu-test", "t"])))
        self.refuse("pas vert, ou pas fini", **demande)
        (lot / "t.fin").write_text("0 3 10Mo 000013-t\n")
        (lot / "t.log").write_text("ECHEC : x\n")
        self.refuse("pas vert, ou pas fini", **demande)
        (lot / "t.log").write_text("OK\n")
        (tache / "demande.json").write_text(json.dumps(dict(nom="t", commit=tete[:12] + ", dossier du PC", cmd=["jeu-test", "t"])))
        self.assertIn("rien n'est fusionné", self.accepte(**demande, a_blanc=True)["mot"])
        self.accepte(**demande)
        self.assertEqual("MERGED", json.loads((self.jeu / "prs.json").read_text())[0]["state"])

    # ---- autour
    def test_une_panne_ne_dit_rien_de_prive(self):
        with mock.patch.object(E, "relire_github", side_effect=RuntimeError(PRIVES["dossier personnel"])):
            erreur = self.demander(quoi="branche")["erreur"]
        self.assertIn("masqué", erreur)
        self.assertIn("PANNE", self.journal()[-1])
        self.assertNotIn("marie", erreur + self.journal()[-1])

    def test_nom_de_la_machine(self):
        with mock.patch.object(E.socket, "gethostname", return_value="tour-du-lac.maison"):
            self.commit("lac.gd", "# essayé sur tour-du-lac\n")
            self.refuse("mot privé", quoi="branche")

    def test_traiter_repond_dans_l_ordre_et_vide_la_boite(self):
        for rang, cle in enumerate(("a" * 12, "b" * 12)):
            E.ecrire(E.ENVOIS / "demandes" / f"{rang}-{cle}.json", json.dumps(dict(sujet="lac", cle=cle, demande=dict(quoi="rien"))))
        with mock.patch.object(E, "charger", side_effect=lambda nom: VERIFIER if nom == "verifier_prive" else Agents(self.jeu, self.base)):
            E.traiter()
        self.assertEqual(["a" * 12 + ".json", "b" * 12 + ".json"], sorted(x.name for x in (self.jeu / "agents/lac/reponses").iterdir()))
        self.assertEqual([], list((E.ENVOIS / "demandes").iterdir()))

    def test_poser_gh(self):
        archive = self.jeu / "gh.tar.gz"
        with tarfile.open(archive, "w:gz") as sortie:
            fiche = tarfile.TarInfo("gh_2.108.0_linux_amd64/bin/gh")
            fiche.size = 4
            sortie.addfile(fiche, io.BytesIO(b"prog"))
        with self.assertRaises(SystemExit):
            E.poser_gh(archive, "0" * 64)
        with mock.patch("builtins.print"):
            E.poser_gh(archive, E.hashlib.sha256(archive.read_bytes()).hexdigest())
        self.assertEqual((b"prog", 0o700), (E.GH.read_bytes(), E.GH.stat().st_mode & 0o777))


if __name__ == "__main__":
    unittest.main()

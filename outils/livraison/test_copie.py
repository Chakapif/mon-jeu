"""test_copie.py : ce que fabriquer.py met dans la copie d'export, sans Godot et sans rien exporter.
Un petit projet git jetable : seuls les fichiers suivis partent, jamais un fichier privé qui traîne,
ni ce que dehors.txt laisse dehors ; un fichier suivi modifié, ou ni .git ni --liste : refus.
Lancer : python3 -I outils/livraison/test_copie.py"""

import os, re, subprocess, sys, tempfile
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import fabriquer as f

ok = faux = 0


def voir(cond, quoi):
    global ok, faux
    print(("OK    " if cond else "ECHEC ") + quoi)
    ok, faux = ok + bool(cond), faux + (not cond)


def ecrire(racine, rel, texte="x"):
    p = racine / rel
    p.parent.mkdir(parents=True, exist_ok=True)
    p.write_text(texte)


def git(racine, *a):
    subprocess.run(["git", "-C", str(racine), *a], check=True, capture_output=True,
                   env={**os.environ, "GIT_AUTHOR_NAME": "essai", "GIT_AUTHOR_EMAIL": "essai@exemple.invalid",
                        "GIT_COMMITTER_NAME": "essai", "GIT_COMMITTER_EMAIL": "essai@exemple.invalid"})


def refuse(fonction):
    try:
        fonction()
    except SystemExit:
        return True
    return False


H = "0123456789abcdef0123456789abcdef"

with tempfile.TemporaryDirectory(prefix="test-copie-") as t:
    t = Path(t)
    projet = t / "projet"
    suivis = ["project.godot", "scripts/jeu.gd", "assets/arbre.png", "assets/arbre.png.import",
              "scripts/bdd/data/reglages.json", "outils/terrain_modifications.json",
              # ce que dehors.txt laisse dehors, même suivi
              "LISEZMOI.md", "assets/CREDITS.md", "scripts/test_jeu.gd", "scripts/test_jeu.gd.uid",
              "scripts/bdd/test_bdd.gd", "banque/gros.bin", "outils/outil.py", "docs/a.txt",
              "scripts/bench.gd", "scenes/bench.tscn", "scripts/banc_vagues.gd", "scripts/parties_d_essai/p.json",
              "scripts/bdd/data/a_tester.json", "scripts/bdd/data/fiches_essais/f.json", ".gitignore"]
    for rel in suivis:
        ecrire(projet, rel)
    ecrire(projet, "assets/arbre.png.import", '[remap]\npath.s3tc="res://.godot/imported/arbre.png-%s.s3tc.ctex"\n' % H)
    git(projet, "init", "-q")
    git(projet, "add", "-A")
    git(projet, "commit", "-qm", "depart")
    # Ce qui traîne sur le disque sans être suivi : ne part jamais.
    prives = ["assets/prive_essai.txt", "scripts/bdd/data/prive_essai.json", "notes.txt", "build/x.zip"]
    for rel in prives:
        ecrire(projet, rel, "PRIVE-ESSAI-7731")
    ecrire(projet, ".godot/imported/arbre.png-%s.s3tc.ctex" % H)
    ecrire(projet, ".godot/imported/arbre.png-%s.md5" % H)
    ecrire(projet, ".godot/imported/prive.png-%s.s3tc.ctex" % H.upper().lower()[::-1], "PRIVE-ESSAI-7731")
    ecrire(projet, ".godot/uid_cache.bin")

    dehors, garder = f.lister_dehors()
    copie = t / "copie"
    f.copier_projet(str(projet), str(copie), dehors, garder, f.fichiers_suivis(projet, ""))
    partis = sorted(str(p.relative_to(copie)) for p in copie.rglob("*") if p.is_file() and ".godot" not in p.parts)
    attendus = ["assets/arbre.png", "assets/arbre.png.import", "outils/terrain_modifications.json",
                "project.godot", "scripts/bdd/data/reglages.json", "scripts/jeu.gd"]
    voir(partis == attendus, "seuls les fichiers suivis et pas dehors partent : " + ", ".join(partis))
    voir(not any((copie / p).exists() for p in prives), "aucun fichier privé non suivi dans la copie")
    voir(not any("PRIVE-ESSAI-7731" in p.read_text(errors="ignore") for p in copie.rglob("*") if p.is_file()),
         "la marque du faux fichier privé n'est nulle part dans la copie")
    voir(sorted(os.listdir(copie / ".godot/imported")) == ["arbre.png-%s.md5" % H, "arbre.png-%s.s3tc.ctex" % H]
         and (copie / ".godot/uid_cache.bin").exists(),
         "le cache d'import est repris, seulement pour les fichiers copiés : " + ", ".join(os.listdir(copie / ".godot/imported")))
    voir(os.stat(projet / "scripts/jeu.gd").st_ino == os.stat(copie / "scripts/jeu.gd").st_ino,
         "un script est un lien dur (rien ne se copie pour rien)")
    voir(os.stat(projet / "project.godot").st_ino != os.stat(copie / "project.godot").st_ino,
         "project.godot est une vraie copie (on le réécrit)")

    # Un dossier que l'éditeur ignore : ses fichiers partent tels quels.
    monde = t / "monde"
    for rel in ["assets/mondes/.gdignore", "assets/mondes/nord/relief.exr", "assets/mondes/nord/chemins.res", "assets/mondes/nord/c.json", "assets/arbre.png"]:
        ecrire(monde, rel)
    voulus = f.rouvrir_les_dossiers_ignores(str(monde))
    voir(voulus == ["assets/mondes/nord/c.json", "assets/mondes/nord/chemins.res", "assets/mondes/nord/relief.exr"]
         and not (monde / "assets/mondes/.gdignore").exists(), "un dossier ignoré par l'éditeur est rouvert : " + ", ".join(voulus))
    voir('importer="keep"' in (monde / "assets/mondes/nord/relief.exr.import").read_text()
         and not (monde / "assets/mondes/nord/chemins.res.import").exists() and not (monde / "assets/arbre.png.import").exists(),
         "une image y garde ses octets, une ressource n'en a pas besoin, le reste du projet ne change pas")

    # La réserve : ce que rien ne charge reste dehors ; au moindre doute, il part.
    jeu = t / "reserve"
    for rel in ["pack/seul.ogg", "pack/nomme.ogg", "pack/serie_1.ogg", "pack/commente.ogg", "pack/table_bois.png", "pack/planche.png", "utile/x.png"]:
        ecrire(jeu, "assets/" + rel)
    ecrire(jeu, "assets/pack/table.gltf", '{"images": [{"uri": "planche.png"}], "buffers": []}')
    ecrire(jeu, "assets/pack/piece.gltf.glb")
    ecrire(jeu, "assets/pack/piece_texture.png")  # l'image sortie d'un modèle au nom à deux points
    ecrire(jeu, "assets/pack/seul.ogg.import", 'uid="uid://seul"')
    ecrire(jeu, "scripts/jeu.gd", 'var a := "nomme"\nvar b := "res://assets/pack/serie_%d.ogg" % 1\nvar c := load("res://assets/pack/table.gltf")\nvar d := load("res://assets/pack/piece.gltf.glb")\n# commente.ogg\n')
    ecrire(jeu, "scripts/d.json", '{"_doc": "commente et seul ne chargent rien", "x": 1}')
    sys.path.insert(0, str(f.ICI))
    import reserve
    seuls = reserve.jamais_charges(str(jeu), ["assets/pack"])
    voir(seuls == ["assets/pack/commente.ogg", "assets/pack/seul.ogg"], "la réserve, seulement ce que rien ne charge : " + ", ".join(seuls))

    # Le nom du jeu ne s'écrit qu'à un endroit : project.godot. Le dossier des parties, lui, ne le suit pas.
    voir(f.NOM_AFFICHE and f.NOM.isalnum() and f.NOM.isascii(), "le nom vient de project.godot : « %s », fichiers « %s »" % (f.NOM_AFFICHE, f.NOM))
    ailleurs = [f"{p.name}:{n}" for p in f.ICI.iterdir() if p.is_file() and p.suffix in (".py", ".md", ".txt", ".cfg", ".sh", ".gd") and p.name != "test_copie.py"
                for n, l in enumerate(p.read_text(errors="replace").splitlines(), 1)
                if (f.NOM_AFFICHE in l or f.NOM in l) and not re.search(r"(?i)parties|share/|get_user_data_dir", l)]
    voir(ailleurs == [], "aucun outil de livraison n'écrit le nom lui-même : %s" % (", ".join(ailleurs) or "aucun"))
    voir(all("@" not in f.nommer(m) for m in ("@NOM@", "@FICHIER@", "@PARTIES@")), "les pages reçoivent le nom et le dossier des parties")
    voir(f.DOSSIER_PARTIES == "Skydown", "le dossier des parties des joueurs, qui ne change plus jamais : « %s »" % f.DOSSIER_PARTIES)
    for exe, attendu in (("Skydown.exe", ["Skydown.exe", "Skydown.pck"]), ("Skydown.x86_64", ["jeu-1/Skydown.pck", "jeu-1/Skydown.x86_64"])):
        d = Path(t) / exe / "jeu-1"
        ecrire(d, exe)
        ecrire(d, "Skydown.pck")
        f.zipper(str(d), str(d) + ".zip", exe)
        voir(sorted(f.zipfile.ZipFile(str(d) + ".zip").namelist()) == attendu, "une fois extrait, un seul dossier : %s" % ", ".join(attendu))
    for exe in ("Skydown.exe", "Skydown.x86_64"):
        d = Path(t) / ("fini-" + exe) / "jeu-1"
        for x in (exe, "Skydown.pck", "LISEZMOI.txt", "discord.txt", "Licences/licence-001.txt"):
            ecrire(d, x)
        f.zipper(str(d), str(d) + ".zip", exe)
        juste = f.ce_qui_est_de_trop(str(d) + ".zip")
        ecrire(d, "override.cfg")
        (d / "discord.txt").unlink()
        f.zipper(str(d), str(d) + ".zip", exe)
        voir(juste == [] and f.ce_qui_est_de_trop(str(d) + ".zip") == ["override.cfg", "discord.txt (absent)"],
             "un zip fini ne contient que le jeu (%s) : un override.cfg oublié se voit" % exe)
    import release
    release.LOG = None
    ici = Path(t) / "page"
    ici.mkdir()
    voir(release.installation("pre-alpha-essai", ici) and "@" not in re.sub(r"\S+@\S+\.\w+", "", (ici / "INSTALLATION.md").read_text(encoding="utf-8")), "la page d'installation : aucun mot resté entre @")
    voir(not re.findall(r"@[A-Z_]+@", f.nommer((f.ICI / "LISEZMOI.txt").read_text(encoding="utf-8"))), "LISEZMOI.txt : pareil")
    note = Path(t) / "note.md"
    note.write_text("Windows : `abc123`\n[À REMPLIR : la preuve]\n", encoding="utf-8")
    voir(release.notes_ecrites(note, {"x-windows.zip": "abc123"}, ici) and not release.notes_ecrites(note, {"x-linux.zip": "def456"}, ici), "des notes écrites à la main donnent la somme de chaque zip, sinon refus")
    import relire_brouillon as rb
    c, z = "8" * 40, {"x-windows.zip": "a" * 64, "INSTALLATION.md": "b" * 64}
    page = "Somme : " + "a" * 64 + ", code : https://github.com/x/y/tree/v-1"
    bon = {"tag_name": "v-1", "draft": True, "target_commitish": c, "body": page,
           "assets": [{"name": n, "state": "uploaded", "digest": "sha256:" + h} for n, h in z.items()]}
    voir(rb.juger("v-1", c, z, bon, "", {"INSTALLATION.md": "rien"}) == [] and rb.juger("v-1", c, z, dict(bon, target_commitish="main"), c, {}) == [], "un brouillon juste, avec ou sans étiquette déjà posée : on peut publier")
    for quoi, change, pose, textes, mot in (
            ("un mot à remplir dans la page", {"body": page + " [À REMPLIR : la preuve]"}, "", {}, "à remplir dans la page"),
            ("un mot à remplir dans un fichier", {}, "", {"INSTALLATION.md": "@ADRESSE@"}, "à remplir dans INSTALLATION.md"),
            ("la tête de main au lieu du commit", {"target_commitish": "main"}, "", {}, "l'étiquette n'existe pas"),
            ("une étiquette sur un autre commit", {}, "9" * 40, {}, "les paquets viennent de"),
            ("un fichier absent", {"assets": bon["assets"][:1]}, "", {}, "INSTALLATION.md manque"),
            ("un fichier de trop", {"assets": bon["assets"] + [{"name": "autre.zip", "state": "uploaded", "digest": ""}]}, "", {}, "autre.zip est de trop"),
            ("une somme fausse", {"assets": [dict(bon["assets"][0], digest="sha256:" + "c" * 64), bon["assets"][1]]}, "", {}, "somme fausse"),
            ("une somme que GitHub ne donne pas", {"assets": [dict(bon["assets"][0], digest=None), bon["assets"][1]]}, "", {}, "inconnue de GitHub"),
            ("un envoi coupé", {"assets": [dict(bon["assets"][0], state="starter"), bon["assets"][1]]}, "", {}, "pas arrivé en entier"),
            ("une page déjà publiée", {"draft": False}, "", {}, "déjà publiée"),
            ("la somme absente de la page", {"body": "https://github.com/x/y/tree/v-1"}, "", {}, "ne donne pas la somme")):
        f_ = rb.juger("v-1", c, z, dict(bon, **change), pose, textes)
        voir(len(f_) == 1 and mot in f_[0], f"brouillon refusé : {quoi}")
    boite = Path(t) / "boite"
    ecrire(boite, "Skydown.txt", "Le code : https://github.com/Chakapif/mon-jeu")
    propre = f.restes_du_nom(boite)
    ecrire(boite, "MonJeu3D.txt", "Mon Jeu 3D, dans %APPDATA%\\mon-jeu")
    voir(propre == [] and len(f.restes_du_nom(boite)) == 3, "l'ancien nom se voit dans un paquet, l'adresse du dépôt passe")

    # --liste : la liste dit ce qui est suivi (la file n'a pas de .git).
    liste = t / "liste.txt"
    liste.write_text("project.godot\nscripts/jeu.gd\n")
    copie2 = t / "copie2"
    f.copier_projet(str(projet), str(copie2), dehors, garder, f.fichiers_suivis(projet, str(liste)))
    partis2 = sorted(str(p.relative_to(copie2)) for p in copie2.rglob("*") if p.is_file() and ".godot" not in p.parts)
    voir(partis2 == ["project.godot", "scripts/jeu.gd"], "avec --liste, seulement la liste : " + ", ".join(partis2))

    # Refus.
    (projet / "scripts/jeu.gd").write_text("modifié sans être enregistré")
    voir(refuse(lambda: f.fichiers_suivis(projet, "")), "un fichier suivi modifié : refus")
    sans_git = t / "sans-git"
    ecrire(sans_git, "project.godot")
    voir(refuse(lambda: f.fichiers_suivis(sans_git, "")), "ni .git ni --liste : refus")

# Les œuvres sans titre à l'écran (CREDITS.md) : leur fichier de licence part sans leur titre, la licence MIT entière.
assets = f.ICI.parent.parent / "assets"
credits = (assets / "CREDITS.md").read_text(encoding="utf-8")
discrets = f.dossiers_sans_titre(credits)
voir(bool(discrets), "des œuvres gardent leur titre pour elles : %d dossier(s)" % len(discrets))
for d in sorted(discrets):
    for p in (assets / d).rglob("*"):
        if not f.LICENCE_FICHIER.search("/" + p.name):
            continue
        entier = p.read_bytes()
        livre = f.texte_sans_titre(entier)
        voir(b"sketchfab" not in livre and b'"' not in livre.replace(b'"Software"', b"").replace(b'"AS IS"', b""), f"{d} : ni titre ni page dans ce qui part")
        voir((b"MIT License" in entier) == (b"IN THE\nSOFTWARE." in livre or b"IN THE SOFTWARE." in livre), f"{d} : la licence MIT part en entier, s'il y en a une")

print(f"{ok} OK, {faux} ECHEC")
sys.exit(1 if faux else 0)

#!/usr/bin/env python3
"""photo_modeles.py : une planche de modèles .glb, photographiés par Godot dans la lumière de la carte d'essai.

  python3 outils/photo_modeles/photo_modeles.py sortie.jpg modele1.glb[:option=valeur…] modele2.glb …

Options d'un modèle (toutes facultatives) :
  :haut=3        sa hauteur en mètres      :long=12       ou sa longueur (dragon, ver)
  :angle=25      0 : de face ; 90 : de profil ; 25 sinon
  :anim=Idle@0.5 une animation et son instant, en secondes
  :zoom=3:vise=0.9   un détail (0 : les pieds, 1 : le sommet), sans la silhouette
  :axe=-90,0,0   redresse un modèle couché      :nom=Démon 1   le texte sous la photo
  :sans=Sol,Socle    cache des morceaux du fichier (leurs noms sont dans la réponse)
Options de la planche : --case=520x480  --colonnes=4  --sans-temoin
  --separees   une image par modèle, pour la galerie : sortie-1.jpg, sortie-2.jpg… (prends --case=960x720)
  --halo       les matières qui éclairent débordent un peu, avec les réglages du jeu
  --studio     les lampes de l'outil au lieu de la lumière du jeu
  --sombre     de nuit, avec une lumière froide de dos : pour un modèle noir ou lumineux (lampes de l'outil)
  --sans-feu   les lampes de l'outil, sans la lueur orange en bas à gauche
  --reflets    avec --studio : le ciel plus clair dans les reflets du métal, la lumière ambiante inchangée
  --clair      un jour clair et neutre (lampes de l'outil, sans feu) : pour comparer des modèles entre eux
  --godot=<chemin>   sinon GODOT_BIN, puis « godot » dans le PATH
À droite de chaque modèle, pour l'échelle : une silhouette humaine de 1,80 m, faite par silhouette.py.
Le même modèle peut revenir plusieurs fois (autre angle, autre geste).

Une petite fenêtre de Godot s'ouvre et se ferme seule : l'image a besoin de la carte graphique. Rien n'est écrit dans
le dépôt, et ta sauvegarde n'est pas touchée. Il faut numpy, et un dépôt avec ses images (assets/).
"""
import json, os, re, shutil, struct, subprocess, sys, tempfile

ICI = os.path.dirname(os.path.realpath(__file__))
DEPOT = os.path.dirname(os.path.dirname(ICI))
sys.path.insert(0, ICI)
sys.dont_write_bytecode = True
import lumiere_jeu


def finir(texte, code=2):
    print(texte, file=sys.stderr)
    sys.exit(code)


def lire(mots):
    planche = {"case": [520, 480], "colonnes": 4, "heros": True, "modeles": []}
    planche["jeu"] = not [m for m in mots if m in ("--studio", "--sombre", "--sans-feu", "--clair")]
    noms, godot = [], os.environ.get("GODOT_BIN") or shutil.which("godot") or ""
    for mot in mots:
        if mot == "--sans-temoin":
            planche["heros"] = False
        elif mot in ("--separees", "--halo", "--sombre", "--sans-feu", "--clair", "--reflets"):
            planche[mot[2:]] = True
        elif mot == "--studio":
            pass  # déjà lu plus haut
        elif mot.startswith("--godot="):
            godot = os.path.expanduser(mot[8:])
        elif re.fullmatch(r"--case=\d+x\d+", mot):
            planche["case"] = [int(n) for n in mot[7:].split("x")]
        elif re.fullmatch(r"--colonnes=[1-9]\d*", mot):
            planche["colonnes"] = int(mot[11:])
        elif mot.startswith("--"):
            finir("option inconnue : " + mot)
        else:
            noms.append(mot)
    if len(noms) < 2:
        finir(__doc__)
    if not os.path.isfile(godot):
        finir("Godot introuvable : --godot=<chemin>, ou la variable GODOT_BIN")
    sortie = os.path.abspath(noms[0])
    if not sortie.endswith(".jpg"):
        finir("la sortie doit finir par .jpg")
    for mot in noms[1:]:
        chemin, *options = mot.split(":")
        chemin = os.path.abspath(os.path.expanduser(chemin))
        if not chemin.endswith((".glb", ".scn")) or not os.path.isfile(chemin):
            finir("pas un fichier .glb (ou .scn d'habiller_comme_le_jeu.gd) : " + chemin)
        dossier, base = os.path.basename(os.path.dirname(chemin)), os.path.basename(chemin)[:-4]
        fiche = {"chemin": chemin, "nom": dossier if base in ("modele", "scene") else base}
        for option in options:
            cle, _, valeur = option.partition("=")
            if cle == "anim":
                nom, _, instant = valeur.rpartition("@") if "@" in valeur else (valeur, "", "0")
                fiche["anim"], fiche["instant"] = nom, float(instant)
            elif cle == "axe":
                fiche["axe"] = [float(n) for n in valeur.split(",")]
            elif cle == "sans":
                fiche["sans"] = valeur.split(",")
            elif cle == "nom":
                fiche["nom"] = valeur
            elif cle in ("haut", "long", "angle", "zoom", "vise"):
                fiche[cle] = float(valeur)
            else:
                finir("option inconnue pour %s : %s" % (base, option))
        planche["modeles"].append(fiche)
    return sortie, planche, godot


def poser(chemin, la):
    """Copie un modèle dans le studio. Des images WebP non déclarées : Godot les ignore et le modèle sort blanc. On déclare."""
    if chemin.endswith(".scn"):  # déjà habillé dans le jeu, images comprises
        shutil.copyfile(chemin, la)
        return
    with open(chemin, "rb") as f:
        tete = f.read(20)
        if tete[:4] != b"glTF":
            finir("pas un vrai .glb : " + chemin)
        gltf = json.loads(f.read(struct.unpack("<I", tete[12:16])[0]))
        webp = any(i.get("mimeType") == "image/webp" for i in gltf.get("images", []))
        if not webp or "EXT_texture_webp" in gltf.get("extensionsUsed", []):
            shutil.copyfile(chemin, la)
            return
        for x in gltf.get("textures", []):
            if "source" in x:
                x.get("extensions", {}).pop("EXT_texture_webp", None)  # reste d'un autre fichier
        gltf.setdefault("extensionsUsed", []).append("EXT_texture_webp")
        texte, reste = json.dumps(gltf).encode(), f.read()
        texte += b" " * (-len(texte) % 4)
        with open(la, "wb") as g:
            g.write(tete[:8] + struct.pack("<II", 20 + len(texte) + len(reste), len(texte)) + tete[16:20] + texte + reste)


def main():
    sortie, planche, godot = lire(sys.argv[1:])
    with tempfile.TemporaryDirectory(prefix="photo-modeles-") as studio:
        for f in ("project.godot", "studio.gd"):
            shutil.copyfile(ICI + "/" + f, studio + "/" + f)
        for f in ("roche.webp", "roche_relief.webp"):
            shutil.copyfile(DEPOT + "/assets/matieres/" + f, studio + "/" + f)
        for d in ("modeles", "demandes", "donnees"):
            os.mkdir(studio + "/" + d)
        if planche["heros"]:
            subprocess.run([sys.executable, ICI + "/silhouette.py", studio + "/silhouette.glb"], check=True, stdout=subprocess.DEVNULL)
        if planche["jeu"]:
            try:
                lumiere_jeu.poser(DEPOT, studio)
            except (ValueError, OSError) as e:
                finir("La lumière du jeu n'a pas pu être lue (%s). Avec --studio, l'outil s'en passe." % e, 7)
        poses = {}
        for fiche in planche["modeles"]:
            chemin = fiche.pop("chemin")
            if chemin not in poses:
                poses[chemin] = "%d%s" % (len(poses), chemin[-4:])
                poser(chemin, studio + "/modeles/" + poses[chemin])
            fiche["fichier"] = poses[chemin]
        with open(studio + "/demandes/planche.json", "w", encoding="utf-8") as f:
            json.dump(planche, f, ensure_ascii=False)
        r = subprocess.run([godot, "--path", studio, "--rendering-method", "gl_compatibility", "--audio-driver", "Dummy",
                            "--resolution", "320x180", "-s", "res://studio.gd"], stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                           text=True, errors="replace", env=dict(os.environ, XDG_DATA_HOME=studio + "/donnees"))
        lignes = [l for l in r.stdout.splitlines() if re.match(r"\[|   morceaux|BILAN|carte|SCRIPT ERROR|ERROR", l)]
        print("\n".join(lignes[:60]))
        if not os.path.isfile(studio + "/demandes/planche.jpg"):
            finir("PAS DE PLANCHE. Fin de la réponse de Godot :\n" + r.stdout[-2000:], 7)
        if planche.get("separees"):
            for n in range(len(planche["modeles"])):
                shutil.copyfile("%s/demandes/planche-%d.jpg" % (studio, n + 1), "%s-%d.jpg" % (sortie[:-4], n + 1))
                print("image : %s-%d.jpg" % (sortie[:-4], n + 1))
        else:
            shutil.copyfile(studio + "/demandes/planche.jpg", sortie)
            print("image : " + sortie)
        sys.exit(1 if any(l.startswith("[ECHEC]") for l in lignes) else 0)


if __name__ == "__main__":
    main()

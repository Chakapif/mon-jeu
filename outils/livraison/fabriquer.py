#!/usr/bin/python3 -I
"""fabriquer.py <linux|windows|tous> <dossier de sortie> [--version v] [--projet dossier] [--travail dossier] : le jeu des joueurs en zip, prêt à dézipper et double-cliquer, fait par Godot 4.8 et ses modèles d'export officiels (somme vérifiée).

Travaille dans une copie (liens durs, .godot recopié) : le projet ne change pas. Dans la copie :
réglages d'export (presets.cfg), dossiers de coulisses retirés (dehors.txt). Godot exporte avec
l'interrupteur « joueurs » ; le zip contient un seul dossier, le jeu, son .pck et LISEZMOI.txt.
Tout ce qui se passe est écrit dans <sortie>/fabriquer.log (heure, étape, valeurs), ratés compris.

Modèles d'export : $MODELES_EXPORT, sinon les dossiers habituels de Godot (export_templates/4.8.stable).
Chaque fichier doit avoir la somme SHA512 de modeles-4.8.stable.sha512 (tirée de l'archive officielle
Godot_v4.8-stable_export_templates.tpz, elle-même vérifiée contre SHA512-SUMS.txt de la release).
Godot : $GODOT, sinon « godot » ; il doit dire 4.8.stable.
"""
import hashlib, os, re, shutil, subprocess, sys, tempfile, time, zipfile
from pathlib import Path

ICI = Path(__file__).resolve().parent
VERSION_GODOT = "4.8.stable"
NOM = "MonJeu3D"
CIBLES = {
    "linux": ("Linux", "linux_release.x86_64", NOM + ".x86_64"),
    "windows": ("Windows", "windows_release_x86_64.exe", NOM + ".exe"),
}
LOG = None


def noter(*m):
    ligne = time.strftime("%Y-%m-%d %H:%M:%S ") + " ".join(str(x) for x in m)
    print(ligne, flush=True)
    if LOG:
        with open(LOG, "a") as f:
            f.write(ligne + "\n")


def arreter(m):
    noter("ECHEC :", m)
    sys.exit(1)


def sha512(p):
    h = hashlib.sha512()
    with open(p, "rb") as f:
        for b in iter(lambda: f.read(1 << 20), b""):
            h.update(b)
    return h.hexdigest()


def taille(p):
    return f"{os.path.getsize(p) / 1e6:.1f} Mo"


def trouver_modeles(fichiers):
    sommes = {}
    for l in (ICI / "modeles-4.8.stable.sha512").read_text().split("\n"):
        if l.strip():
            s, n = l.split()
            sommes[os.path.basename(n)] = s
    lieux = [os.environ.get("MODELES_EXPORT", "")]
    for base in (os.environ.get("XDG_DATA_HOME", ""), os.path.expanduser("~/.local/share"),
                 os.environ.get("APPDATA", "")):
        if base:
            lieux.append(os.path.join(base, "godot", "export_templates", VERSION_GODOT))
    for lieu in filter(None, lieux):
        if all(os.path.isfile(os.path.join(lieu, f)) for f in fichiers):
            for f in fichiers:
                s = sha512(os.path.join(lieu, f))
                if s != sommes.get(f):
                    arreter(f"modèle d'export {lieu}/{f} : somme SHA512 fausse ({s[:16]}…), pas un modèle officiel {VERSION_GODOT}")
                noter("modèle d'export vérifié (SHA512 officielle) :", os.path.join(lieu, f))
            return lieu
        noter("modèles d'export absents de", lieu)
    arreter("aucun dossier de modèles d'export 4.8.stable complet : donner MODELES_EXPORT=<dossier>")


def lister_dehors():
    dehors, garder = [], []
    for l in (ICI / "dehors.txt").read_text().split("\n"):
        l = l.split("#")[0].strip()
        if l.startswith("+"):
            garder.append(l[1:].strip())
        elif l:
            dehors.append(l)
    return dehors, garder


def copier_projet(projet, copie, dehors, garder):
    """Liens durs pour tout (rien n'est écrit dedans en place), vraie copie de .godot (Godot y écrit)."""
    t = time.time()
    for racine, dossiers, fichiers in os.walk(projet):
        rel = os.path.relpath(racine, projet)
        rel = "" if rel == "." else rel
        for d in list(dossiers):
            r = os.path.join(rel, d)
            if r in (".git", ".godot"):
                dossiers.remove(d)
            elif r in dehors and not any(g.startswith(r + "/") for g in garder):
                dossiers.remove(d)
        os.makedirs(os.path.join(copie, rel), exist_ok=True)
        for f in fichiers:
            r = os.path.join(rel, f)
            haut = rel.split(os.sep)[0] if rel else ""
            if (r in dehors or haut in dehors or (rel == "" and f.endswith(".md"))) and r not in garder:
                continue
            try:
                os.link(os.path.join(racine, f), os.path.join(copie, r))
            except OSError:
                shutil.copy2(os.path.join(racine, f), os.path.join(copie, r))
    if os.path.isdir(os.path.join(projet, ".godot")):
        shutil.copytree(os.path.join(projet, ".godot"), os.path.join(copie, ".godot"), symlinks=True)
    else:
        noter("attention : pas de .godot dans le projet, Godot va tout importer (long)")
    noter(f"copie d'export prête en {time.time() - t:.0f} s :", copie)


## Le dossier des parties des joueurs : fixe, il ne change jamais d'une version à l'autre.
## Choix provisoire (31/12) : %APPDATA%\\mon-jeu sous Windows, ~/.local/share/mon-jeu sous Linux.
DOSSIER_PARTIES = "mon-jeu"
## Ajouté en tête des autoloads de la copie : copie des parties avant un changement de version.
AUTOLOADS = [("Versions", "*res://scripts/livraison/versions.gd")]


def regler_projet(copie, version):
    """project.godot de la copie : version, dossier de parties fixe, autoloads des joueurs en tête."""
    p = copie / "project.godot"
    t = p.read_text(encoding="utf-8")
    poser = {
        "application": [("config/version", f'"{version}"'), ("config/use_custom_user_dir", "true"),
                        ("config/custom_user_dir_name", f'"{DOSSIER_PARTIES}"')],
        "autoload": [(n, f'"{c}"') for n, c in AUTOLOADS],
    }
    for section, cles in poser.items():
        if f"\n[{section}]\n" not in "\n" + t:
            t += f"\n[{section}]\n"
        for cle, val in cles:
            t = re.sub(rf"(?m)^{re.escape(cle)}=.*\n", "", t)
        debut = ("\n" + t).index(f"\n[{section}]\n") + len(f"[{section}]\n")
        bloc = "".join(f"{cle}={val}\n" for cle, val in cles)
        if section == "application":
            debut = t.index("\n", t.index("config/name=", debut)) + 1 if "config/name=" in t[debut:] else debut
        t = t[:debut] + bloc + t[debut:]
        noter(f"project.godot de la copie, [{section}] :", ", ".join(f"{c}={v}" for c, v in cles))
    p.write_text(t, encoding="utf-8")


def zipper(dossier, zip_chemin, executable):
    t = time.time()
    racine = os.path.basename(dossier)
    with zipfile.ZipFile(zip_chemin, "w", zipfile.ZIP_DEFLATED, compresslevel=6, allowZip64=True) as z:
        for f in sorted(os.listdir(dossier)):
            p = os.path.join(dossier, f)
            info = zipfile.ZipInfo.from_file(p, racine + "/" + f)
            info.compress_type = zipfile.ZIP_DEFLATED
            info.external_attr = ((0o755 if f == executable else 0o644) | 0o100000) << 16
            with open(p, "rb") as src, z.open(info, "w", force_zip64=True) as dst:
                shutil.copyfileobj(src, dst, 1 << 20)
    noter(f"zip fait en {time.time() - t:.0f} s :", zip_chemin, taille(zip_chemin))


def main(a):
    global LOG
    if len(a) < 2 or a[0] not in ("linux", "windows", "tous"):
        print(__doc__)
        return 2
    cibles = list(CIBLES) if a[0] == "tous" else [a[0]]
    sortie = Path(a[1]).resolve()
    version = a[a.index("--version") + 1] if "--version" in a else "essai-" + time.strftime("%Y%m%d-%H%M")
    projet = Path(a[a.index("--projet") + 1]).resolve() if "--projet" in a else ICI.parent.parent
    sortie.mkdir(parents=True, exist_ok=True)
    LOG = sortie / "fabriquer.log"
    noter("départ :", " ".join(a), "| projet", projet, "| version", version)
    godot = os.environ.get("GODOT", "godot")
    v = subprocess.run([godot, "--headless", "--version"], capture_output=True, text=True)
    noter("Godot :", godot, "->", v.stdout.strip() or v.stderr.strip()[-200:])
    if not v.stdout.strip().startswith(VERSION_GODOT):
        arreter(f"Godot n'est pas {VERSION_GODOT}")
    modeles = trouver_modeles([CIBLES[c][1] for c in cibles])
    dehors, garder = lister_dehors()
    noter("dehors :", ", ".join(dehors), "| gardés :", ", ".join(garder) or "rien")
    travail = Path(tempfile.mkdtemp(prefix="livraison-", dir=a[a.index("--travail") + 1] if "--travail" in a else None))
    try:
        copie = travail / "jeu"
        copier_projet(str(projet), str(copie), dehors, garder)
        exclure = ", ".join(d + ("/*" if (projet / d).is_dir() else "") for d in dehors
                            if not any(g.startswith(d + "/") for g in garder))
        num = "".join(ch for ch in version if ch.isdigit() or ch == ".").strip(".") or "0"
        num = ".".join((num.split(".") + ["0"] * 4)[:4]) if num.count(".") < 4 else num
        presets = (ICI / "presets.cfg").read_text().replace("@EXCLURE@", exclure)
        presets = presets.replace("@VERSION_NUM@", num if all(p.isdigit() for p in num.split(".")) else "0.0.0.0")
        (copie / "export_presets.cfg").write_text(presets)
        regler_projet(copie, version)
        donnees = travail / "donnees"
        (donnees / "godot" / "export_templates").mkdir(parents=True)
        os.symlink(modeles, donnees / "godot" / "export_templates" / VERSION_GODOT)
        env = dict(os.environ, XDG_DATA_HOME=str(donnees), MON_JEU_RELANCE="non")
        rate = []
        for c in cibles:
            preset, _, exe = CIBLES[c]
            nom_dossier = f"{NOM}-{version}-{c}"
            dossier = travail / "sortie" / nom_dossier
            dossier.mkdir(parents=True)
            t = time.time()
            noter(f"export {preset} : départ")
            log_godot = sortie / f"godot-{c}.log"
            with open(log_godot, "w") as lg:
                r = subprocess.run([godot, "--headless", "--path", str(copie), "--export-release", preset,
                                    str(dossier / exe)], stdout=lg, stderr=subprocess.STDOUT, env=env)
            texte = log_godot.read_text(errors="replace")
            erreurs = [l for l in texte.split("\n") if "ERROR" in l]
            noter(f"export {preset} : code {r.returncode}, {time.time() - t:.0f} s, {len(erreurs)} ligne(s) ERROR (voir {log_godot.name})")
            for l in erreurs[:15]:
                noter("  ", l.strip()[:300])
            pck = dossier / (NOM + ".pck")
            if r.returncode != 0 or not (dossier / exe).is_file() or not pck.is_file():
                noter(f"ECHEC : export {preset} sans {exe} ou sans {pck.name}")
                rate.append(c)
                continue
            noter(f"export {preset} :", exe, taille(dossier / exe), "|", pck.name, taille(pck))
            lisez = ICI / "LISEZMOI.txt"
            if lisez.is_file():
                shutil.copy(lisez, dossier / "LISEZMOI.txt")
            z = sortie / f"{nom_dossier}.zip"
            zipper(str(dossier), str(z), exe)
            if os.path.getsize(z) >= 2 * 1024 ** 3:
                noter("ATTENTION :", z.name, "dépasse 2 Gio, la limite d'un fichier d'une release GitHub")
            h = hashlib.sha256()
            with open(z, "rb") as f:
                for b in iter(lambda: f.read(1 << 20), b""):
                    h.update(b)
            noter("sha256", h.hexdigest(), z.name)
            shutil.rmtree(dossier)
        noter("fin :", "ratés : " + ", ".join(rate) if rate else "tout est fait")
        return 1 if rate else 0
    finally:
        shutil.rmtree(travail, ignore_errors=True)
        noter("copie d'export effacée :", travail)


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))

#!/usr/bin/python3 -I
"""release.py <étiquette> --zips <dossier> --sortie <dossier> [--depuis <étiquette d'avant>] [--notes <fichier>] : le dossier prêt à verser d'une release.

Une étiquette donne sa release : les deux zip de fabriquer.py (Windows, Linux), NOTES.md (ce qui est entré
depuis l'étiquette d'avant, en mots simples), INSTALLATION.md, CREDITS.txt, SHA256SUMS.txt, et verser.sh :
la seule commande à lancer, par l'intégrateur, là où gh est connecté. verser.sh crée la release en
BROUILLON (invisible des joueurs) et refuse tout le reste : publier, changer une release publiée, un fichier
de plus de 2 Gio, un fichier dont la somme a changé. Rien n'est envoyé par release.py.

Les notes : le titre de chaque fusion de main entre les deux étiquettes (git log --first-parent), sans ce
qui ne regarde que nous (essais, tests, outils, documents), sans ce qui en dirait trop (mots_retires.json) et avec les
noms remplacés (noms.json). Ce qui est retiré est écrit dans A-RELIRE.txt, avec la raison.
Tout ce qui se passe est écrit dans <sortie>/release.log.
"""
import hashlib, json, os, re, shutil, subprocess, sys, time, zipfile
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from fabriquer import NOM, ce_qui_est_de_trop, nommer  # le nom du jeu, lu dans project.godot

ICI = Path(__file__).resolve().parent
PROJET = ICI.parent.parent
DEPOT = "Chakapif/mon-jeu"
LIMITE = 2 * 1024 ** 3  # docs.github.com, « About releases » : chaque fichier sous 2 Gio
LOG = None
## Ce qui ne regarde que nous : une ligne qui le dit ne va pas dans les notes.
COULISSES = re.compile(r"\btests?\b|(?<!d')\bessais?\b|\.uid|\.md\b|CARTE_D_ESSAI|outils?\b|\bF1\b|"
                       r"« À tester »|journal|(^|\s)/[a-z]+|\bPR\b|train-|\blot\b|intégr|chantier", re.I)
## Ce qu'on enlève d'un titre avant de le garder.
POLIR = [(re.compile(r"^Réunir( :)?\s+(le |la |les |l')?", re.I), ""), (re.compile(r"\s*\(carte d'essai\)"), "")]


def noter(*m):
    ligne = time.strftime("%Y-%m-%d %H:%M:%S ") + " ".join(str(x) for x in m)
    print(ligne, flush=True)
    if LOG:
        with open(LOG, "a") as f:
            f.write(ligne + "\n")


def git(*a):
    r = subprocess.run(["git", "-C", str(PROJET), *a], capture_output=True, text=True)
    if r.returncode:
        noter("git a refusé :", " ".join(a), r.stderr.strip()[-300:])
        sys.exit(1)
    return r.stdout


def titres(depuis, etiquette):
    """Le titre de chaque fusion entrée dans main entre les deux étiquettes."""
    plage = f"{depuis}..{etiquette}" if depuis else etiquette
    sortie = git("log", "--first-parent", "--format=%H%x1f%s%x1f%b%x1e", plage)
    vus = []
    for bloc in sortie.split("\x1e"):
        if "\x1f" not in bloc:
            continue
        _h, sujet, corps = bloc.strip("\n").split("\x1f", 2)
        titre = corps.strip().split("\n")[0].strip() if sujet.startswith("Merge pull request") else sujet.strip()
        if titre and titre not in vus:
            vus.append(titre)
    return vus


def notes(etiquette, depuis, sortie):
    noms = json.loads((ICI / "noms.json").read_text()).get("lisibles", {})
    surprises = json.loads((ICI / "mots_retires.json").read_text()).get("mots", [])
    motif_surprise = re.compile("|".join(re.escape(m) for m in surprises), re.I) if surprises else None
    motif_noms = re.compile("|".join(re.escape(m) for m in sorted(noms, key=len, reverse=True)), re.I) if noms else None
    gardes, retires = [], []
    for t in titres(depuis, etiquette):
        if motif_surprise and motif_surprise.search(t):
            retires.append(f"mot retiré ({motif_surprise.search(t).group(0)}) : {t}")
            continue
        if COULISSES.search(t):
            retires.append(f"coulisses ({COULISSES.search(t).group(0)}) : {t}")
            continue
        for motif, par in POLIR:
            t = motif.sub(par, t).strip()
        if not t:
            continue
        if motif_noms:
            t = motif_noms.sub(lambda m: noms[m.group(0).lower()], t)
        gardes.append(t[0].upper() + t[1:])
    texte = [f"# {NOM} {etiquette}", "",
             "Une pré-alpha : le jeu n'est pas fini, des choses vont changer ou casser. Merci d'essayer !", "",
             "## Télécharger", "",
             f"- **Windows** : `{NOM}-{etiquette}-windows.zip`",
             f"- **Linux** : `{NOM}-{etiquette}-linux.zip`", "",
             "Comment l'ouvrir : voir INSTALLATION.md, ou le fichier LISEZMOI.txt dans le zip.",
             "Tes parties sont gardées d'une version à l'autre (une copie est faite avant d'en changer).", ""]
    texte += ["## Ce qui a changé" + (f" depuis {depuis}" if depuis else ""), ""]
    texte += [f"- {t}" for t in gardes] or ["- Des corrections et des réglages." if depuis else "- Première version à télécharger."]
    texte += ["", "## Le code", "",
              f"Le jeu est libre (AGPL v3). Le code de cette version : https://github.com/{DEPOT}/tree/{etiquette}",
              "Les auteurs des modèles, des sons et des images : Échap > Crédits dans le jeu, et CREDITS.txt."]
    (sortie / "NOTES.md").write_text("\n".join(texte) + "\n")
    (sortie / "A-RELIRE.txt").write_text(
        "Lignes retirées des notes (relire avant de sortir du brouillon) :\n" + "\n".join(retires) + "\n")
    noter(f"notes : {len(gardes)} lignes gardées, {len(retires)} retirées (A-RELIRE.txt)")


def notes_ecrites(fichier, zips_sommes, sortie):
    """Le texte écrit à la main, à la place des notes tirées de git. Il doit donner les sommes de ces zips-là. Ce qui reste
    « [À REMPLIR » passe dans un brouillon, que personne ne voit ; relire_brouillon.py le refuse avant de publier."""
    t = Path(fichier).read_text(encoding="utf-8")
    absentes = [n for n, h in zips_sommes.items() if h not in t.lower()]
    if absentes:
        noter("REFUS : les notes ne donnent pas la somme de", ", ".join(absentes))
        return False
    (sortie / "NOTES.md").write_text(t, encoding="utf-8")
    trous = re.findall(r"\[À REMPLIR[^\]]{0,60}", t)
    noter("notes :", f"écrites à la main, {len(t.splitlines())} lignes ;", f"{len(trous)} endroit(s) à remplir avant de publier" if trous else "complètes")
    return True


def en_mots(octets):
    """1234567890 -> « 1,2 Go » ; 123456789 -> « 124 Mo »."""
    return (f"{octets / 1e9:.1f} Go" if octets >= 1e9 else f"{octets / 1e6:.0f} Mo").replace(".", ",")


def installation(etiquette, sortie):
    """La page d'installation : sa version, l'adresse de la release, et les tailles lues dans les zips."""
    page = ICI / "INSTALLATION.md"
    t = nommer(page.read_text()) if page.is_file() else ""
    t = t.replace("@VERSION@", etiquette).replace("@ADRESSE@", f"https://github.com/{DEPOT}/releases/tag/{etiquette}")
    for c in ("windows", "linux"):
        z = sortie / f"{NOM}-{etiquette}-{c}.zip"
        zip_, place = ("pas dans cette version",) * 2
        if z.is_file():
            zip_ = en_mots(z.stat().st_size)
            with zipfile.ZipFile(z) as f:
                place = en_mots(sum(i.file_size for i in f.infolist()))
        t = t.replace(f"@ZIP_{c.upper()}@", zip_).replace(f"@PLACE_{c.upper()}@", place)
    reste = sorted(set(re.findall(r"@[A-Z_]+@", t)))
    if reste:
        noter("REFUS : INSTALLATION.md garde", ", ".join(reste))
    (sortie / "INSTALLATION.md").write_text(t)
    noter("INSTALLATION.md :", "depuis " + str(page) if t else "ATTENTION, page absente")
    return bool(t) and not reste


def credits(sortie, zips):
    """CREDITS.txt : la liste rangée par auteur écrite par le jeu à l'export (AUTEURS.txt, à côté des zip)."""
    if (zips / "AUTEURS.txt").is_file():
        shutil.copy(zips / "AUTEURS.txt", sortie / "CREDITS.txt")
        noter("CREDITS.txt : AUTEURS.txt de l'export")
        return
    noter("REFUS : AUTEURS.txt absent à côté des zip (fabriquer.py l'écrit)")
    sys.exit(3)


VERSER = r'''#!/bin/bash
# verser.sh : crée la release @TAG@ de @DEPOT@ en BROUILLON, avec les fichiers de ce dossier, et rien d'autre.
# Aucune option. Il refuse : une release déjà publiée, un fichier de plus de 2 Gio, une somme fausse.
# Une release brouillon déjà là reçoit les fichiers à nouveau (toujours brouillon). Publier se fait à la main,
# sur l'accord de l'utilisateur, jamais ici.
set -euo pipefail
cd "$(dirname "$0")"
TAG=@TAG@; DEPOT=@DEPOT@; FICHIERS=(@FICHIERS@)
journal() { echo "$(date '+%F %T') $*" | tee -a verser.log; }
[ $# -eq 0 ] || { journal "REFUS : verser.sh ne prend aucune option ($*)"; exit 2; }
command -v gh >/dev/null || { journal "REFUS : gh introuvable"; exit 2; }
for f in "${FICHIERS[@]}"; do
	[ -f "$f" ] || { journal "REFUS : $f manque"; exit 3; }
	[ "$(stat -c %s "$f" 2>/dev/null || stat -f %z "$f")" -lt @LIMITE@ ] || { journal "REFUS : $f dépasse 2 Gio"; exit 3; }
done
! grep -qE '@[A-Z_]+@' NOTES.md INSTALLATION.md || { journal "REFUS : un mot entre @ est resté dans NOTES.md ou INSTALLATION.md"; exit 3; }
(sha256sum -c SHA256SUMS.txt 2>/dev/null || shasum -a 256 -c SHA256SUMS.txt) >/dev/null || { journal "REFUS : somme fausse (SHA256SUMS.txt)"; exit 3; }
gh api "repos/$DEPOT/git/ref/tags/$TAG" >/dev/null || { journal "REFUS : l'étiquette $TAG n'est pas sur GitHub"; exit 4; }
if etat=$(gh release view "$TAG" --repo "$DEPOT" --json isDraft --jq .isDraft 2>/dev/null); then
	[ "$etat" = true ] || { journal "REFUS : la release $TAG est déjà publiée, verser.sh n'y touche pas"; exit 5; }
	journal "brouillon $TAG déjà là : fichiers remplacés, notes réécrites, il reste brouillon"
	gh release upload "$TAG" --repo "$DEPOT" --clobber "${FICHIERS[@]}"
	gh release edit "$TAG" --repo "$DEPOT" --draft=true --notes-file NOTES.md
else
	journal "création du brouillon $TAG"
	gh release create "$TAG" --repo "$DEPOT" --draft --verify-tag --title "@TITRE@" --notes-file NOTES.md "${FICHIERS[@]}"
fi
journal "fait : brouillon $TAG, $(gh release view "$TAG" --repo "$DEPOT" --json url --jq .url)"
'''


def main(a):
    global LOG
    if len(a) < 1 or "--zips" not in a or "--sortie" not in a:
        print(__doc__)
        return 2
    etiquette = a[0]
    zips = Path(a[a.index("--zips") + 1])
    sortie = Path(a[a.index("--sortie") + 1])
    depuis = a[a.index("--depuis") + 1] if "--depuis" in a else ""
    sortie.mkdir(parents=True, exist_ok=True)
    LOG = sortie / "release.log"
    noter("départ :", " ".join(a))
    if not re.fullmatch(r"[A-Za-z0-9._-]+", etiquette):
        noter("REFUS : étiquette illisible :", etiquette)
        return 2
    ecrites = a[a.index("--notes") + 1] if "--notes" in a else ""
    if not ecrites:  # sinon l'étiquette peut venir après : verser.sh vérifie qu'elle est sur GitHub
        git("rev-parse", "--verify", etiquette + "^{commit}")
    fichiers = []
    for c in ("windows", "linux"):
        z = zips / f"{NOM}-{etiquette}-{c}.zip"
        if not z.is_file():
            noter("ATTENTION : zip absent :", z)
            continue
        if z.stat().st_size >= LIMITE:
            noter("REFUS :", z.name, "dépasse 2 Gio : à couper (fabriquer.py) avant de verser")
            return 3
        trop = ce_qui_est_de_trop(z)
        if trop:
            noter("REFUS :", z.name, "ne contient pas juste le jeu :", ", ".join(trop[:12]))
            return 3
        # Un lien dur quand c'est possible : 2,4 Go de moins sur le disque (les zips ne sont jamais réécrits).
        (sortie / z.name).unlink(missing_ok=True)
        try:
            os.link(z, sortie / z.name)
        except OSError:
            shutil.copy(z, sortie / z.name)
        fichiers.append(z.name)
        noter("zip :", z.name, f"{z.stat().st_size / 1e6:.1f} Mo")
    if not fichiers:
        noter("REFUS : aucun zip pour", etiquette)
        return 3
    if ecrites:
        sommes = {}
        for n in fichiers:
            with open(sortie / n, "rb") as f:
                sommes[n] = hashlib.file_digest(f, "sha256").hexdigest()
        if not notes_ecrites(ecrites, sommes, sortie):
            return 3
    else:
        notes(etiquette, depuis, sortie)
    if not installation(etiquette, sortie):
        return 3
    credits(sortie, zips)
    fichiers += ["INSTALLATION.md", "CREDITS.txt"]
    with open(sortie / "SHA256SUMS.txt", "w") as s:
        for f in fichiers:
            h = hashlib.sha256()
            with open(sortie / f, "rb") as src:
                for b in iter(lambda: src.read(1 << 20), b""):
                    h.update(b)
            s.write(f"{h.hexdigest()}  {f}\n")
    fichiers.append("SHA256SUMS.txt")
    v = (VERSER.replace("@TAG@", etiquette).replace("@DEPOT@", DEPOT).replace("@LIMITE@", str(LIMITE))
         .replace("@FICHIERS@", " ".join(fichiers)).replace("@TITRE@", f"{NOM} {etiquette} (pré-alpha)"))
    (sortie / "verser.sh").write_text(v)
    os.chmod(sortie / "verser.sh", 0o755)
    noter("prêt à verser :", sortie, "| commande de l'intégrateur :", f"bash {sortie.name}/verser.sh")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))

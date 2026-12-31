#!/usr/bin/python3 -I
"""fabriquer.py <linux|windows|tous> <dossier de sortie> [--version v] [--projet dossier] [--travail dossier] [--liste fichiers] [--strict] [--sans-essai] : le jeu des joueurs en zip, prêt à dézipper et double-cliquer, fait par Godot 4.8 et ses modèles d'export officiels (somme vérifiée).

Travaille dans une copie (liens durs, .godot recopié) : le projet ne change pas. Dans la copie :
réglages d'export (presets.cfg), dossiers de coulisses retirés (dehors.txt). Godot exporte avec
l'interrupteur « joueurs » ; le zip contient un seul dossier, le jeu, son .pck et LISEZMOI.txt.
La version Linux est ensuite jouée (essayer_paquet.sh : sol de chaque monde, chaque carte, partie rouverte, codes de
sortie) ; un seul raté est un contrôle rouge. --sans-essai le saute, et le dit.
Tout ce qui se passe est écrit dans <sortie>/fabriquer.log (heure, étape, valeurs), ratés compris.

Modèles d'export : $MODELES_EXPORT (un dossier, ou l'archive officielle .tpz, vérifiée), sinon les dossiers habituels de Godot (export_templates/4.8.stable).
Chaque fichier doit avoir la somme SHA512 de modeles-4.8.stable.sha512 (tirée de l'archive officielle
Godot_v4.8-stable_export_templates.tpz, elle-même vérifiée contre SHA512-SUMS.txt de la release).
Godot : $GODOT, sinon « godot » ; il doit dire 4.8.stable.
"""
import fnmatch, hashlib, json, os, re, shutil, struct, subprocess, sys, tempfile, time, unicodedata, zipfile
from pathlib import Path

ICI = Path(__file__).resolve().parent
VERSION_GODOT = "4.8.stable"
## Le nom du jeu : un seul endroit, project.godot, « config/name ». Titre de la fenêtre et accueil le lisent
## eux-mêmes ; ici, il donne le nom des fichiers et des dossiers (sans espace ni accent) et des pages.
NOM_AFFICHE = re.search(r'(?m)^config/name="([^"]+)"', (ICI.parent.parent / "project.godot").read_text(encoding="utf-8")).group(1)
NOM = "".join(ch for ch in unicodedata.normalize("NFKD", NOM_AFFICHE) if ch.isascii() and ch.isalnum())


def nommer(texte):
    """@NOM@ : le nom comme il se lit ; @FICHIER@ : celui des fichiers ; @PARTIES@ : le dossier des parties."""
    return texte.replace("@NOM@", NOM_AFFICHE).replace("@FICHIER@", NOM).replace("@PARTIES@", DOSSIER_PARTIES).replace("@DISCORD@", DISCORD)


## Le Discord des testeurs : ce lien part dans « discord.txt », à côté du programme, et dans les pages. Un seul endroit.
DISCORD = "https://discord.gg/wgwTphCmxU"

CIBLES = {
    "linux": ("Linux", "linux_release.x86_64", NOM + ".x86_64"),
    "windows": ("Windows", "windows_release_x86_64.exe", NOM + ".exe"),
}
LOG = None
## Les contrôles rouges (coulisses ou noms dans le paquet, erreurs d'export) ; avec --strict, un seul arrête tout.
ROUGES = []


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


## L'archive officielle Godot_v4.8-stable_export_templates.tpz : SHA512-SUMS.txt de la release 4.8-stable.
TPZ_SHA512 = "1a9f118018565249d83751c9278940b08c1c00bf5c02951a55741a122cefed497fe7178832ec3818b3887f7adab03b0e4f07b0526080325292d2a08679f7e307"


def depuis_le_tpz(tpz, fichiers, dossier):
    """MODELES_EXPORT=<archive .tpz> : somme officielle vérifiée, puis seulement les fichiers utiles sortis."""
    t = time.time()
    s = sha512(tpz)
    if s != TPZ_SHA512:
        arreter(f"{tpz} : somme SHA512 fausse ({s[:16]}…), pas l'archive officielle {VERSION_GODOT}")
    noter(f"archive officielle vérifiée (SHA512, {time.time() - t:.0f} s) :", tpz)
    os.makedirs(dossier, exist_ok=True)
    with zipfile.ZipFile(tpz) as z:
        for f in fichiers:
            with z.open("templates/" + f) as src, open(os.path.join(dossier, f), "wb") as dst:
                shutil.copyfileobj(src, dst, 1 << 20)
            os.chmod(os.path.join(dossier, f), 0o755)
    noter("sortis de l'archive :", ", ".join(fichiers))
    return dossier


def trouver_modeles(fichiers, travail=None):
    sommes = {}
    for l in (ICI / "modeles-4.8.stable.sha512").read_text().split("\n"):
        if l.strip():
            s, n = l.split()
            sommes[os.path.basename(n)] = s
    lieux = [os.environ.get("MODELES_EXPORT", "")]
    if lieux[0].endswith(".tpz") and os.path.isfile(lieux[0]):
        lieux[0] = depuis_le_tpz(lieux[0], fichiers, tempfile.mkdtemp(prefix="modeles-", dir=travail))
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
    """dehors.txt : un chemin ou un motif (fnmatch) par ligne ; « + chemin » : gardé quand même."""
    dehors, garder = [], []
    for l in (ICI / "dehors.txt").read_text().split("\n"):
        l = l.split("#")[0].strip()
        if l.startswith("+"):
            garder.append(l[1:].strip())
        elif l:
            dehors.append(l)
    return dehors, garder


def est_dehors(rel, dehors, garder):
    if rel in garder:
        return False
    for m in dehors:
        if rel == m or rel.startswith(m + "/") or fnmatch.fnmatchcase(rel, m):
            return True
    return False


## Réécrits par Godot pendant l'import ou l'export : jamais un lien dur vers le projet.
RECOPIES = (".import", ".uid", ".godot", ".cfg")


def fichiers_suivis(projet, liste):
    """Seulement ce que git suit : rien de ce qui traîne sur le disque (un fichier privé, un essai) ne part.
    --liste <fichier> (git ls-tree -r --name-only <commit>, pour une copie sans .git), sinon git ls-files ;
    sinon on refuse. Un fichier suivi modifié et pas enregistré : on refuse aussi."""
    if liste:
        noms = [l for l in Path(liste).read_text().split("\n") if l]
        noter(f"fichiers suivis : {len(noms)}, d'après {liste}")
        return set(noms)
    if not (projet / ".git").exists():
        arreter("ni .git ni --liste : on ne sait pas ce que git suit, rien ne part")
    r = subprocess.run(["git", "-C", str(projet), "status", "--porcelain", "--untracked-files=no"], capture_output=True, text=True)
    if r.returncode or r.stdout.strip():
        arreter("des fichiers suivis sont modifiés sans être enregistrés : " + r.stdout.strip()[:300])
    tete = subprocess.run(["git", "-C", str(projet), "describe", "--tags", "--always", "--dirty"], capture_output=True, text=True).stdout.strip()
    noms = subprocess.run(["git", "-C", str(projet), "ls-files", "-z"], capture_output=True, text=True).stdout.split("\0")
    noter(f"fichiers suivis : {len([n for n in noms if n])}, git ls-files à {tete}")
    return set(n for n in noms if n)


def copier_projet(projet, copie, dehors, garder, suivis):
    """Seulement les fichiers suivis par git. Liens durs (rien n'y est écrit en place), vraie copie de .godot
    (le cache d'import : il ne part que pour ce qui est suivi) et de RECOPIES."""
    t = time.time()
    n = laisses = absents = 0
    for racine, dossiers, fichiers in os.walk(projet):
        rel = os.path.relpath(racine, projet)
        rel = "" if rel == "." else rel
        for d in list(dossiers):
            r = os.path.join(rel, d)
            if r in (".git", ".godot") or (est_dehors(r, dehors, garder) and not any(g.startswith(r + "/") for g in garder)):
                dossiers.remove(d)
        os.makedirs(os.path.join(copie, rel), exist_ok=True)
        for f in fichiers:
            r = os.path.join(rel, f)
            if r not in suivis:
                absents += 1
                continue
            if est_dehors(r, dehors, garder):
                laisses += 1
                continue
            src, dst = os.path.join(racine, f), os.path.join(copie, r)
            if f.endswith(RECOPIES):
                shutil.copy2(src, dst)
            else:
                try:
                    os.link(src, dst)
                except OSError:
                    shutil.copy2(src, dst)
            n += 1
    if os.path.isdir(os.path.join(projet, ".godot")):
        copier_cache(os.path.join(projet, ".godot"), os.path.join(copie, ".godot"), copie)
    else:
        noter("attention : pas de .godot dans le projet, Godot va tout importer (long)")
    noter(f"copie d'export prête en {time.time() - t:.0f} s : {n} fichiers, {laisses} laissés dehors, "
          f"{absents} pas suivis par git (jamais copiés) :", copie)


## Ce que Godot range tout seul dans le paquet, sans import : le reste a besoin de sa ligne « keep ».
SANS_IMPORT = (".res", ".tres", ".tscn", ".scn", ".gd", ".gdshader", ".gdshaderinc", ".json", ".txt", ".import", ".uid")


def laisser_la_reserve(copie, sortie):
    """Ce que rien dans le jeu ne charge, dans les dossiers de reserve.txt : hors de la copie, jamais du projet."""
    sys.path.insert(0, str(ICI))
    import reserve
    seuls = reserve.jamais_charges(str(copie), reserve.dossiers())
    poids = 0
    for r in seuls:
        poids += os.path.getsize(copie / r)
        for p in (copie / r, copie / (r + ".import")):
            if p.is_file():
                p.unlink()
    (sortie / "reserve-laissee.txt").write_text("\n".join(seuls) + "\n")
    noter(f"réserve laissée hors du paquet : {len(seuls)} fichiers que rien ne charge, {poids / 1e6:.1f} Mo (reserve-laissee.txt)")
    return seuls


def rouvrir_les_dossiers_ignores(copie):
    """Un dossier avec un .gdignore (assets/mondes) est lu tel quel par le jeu, octet par octet, et l'éditeur ne
    le voit pas : l'export le laissait dehors sans rien dire, et le sol des mondes était plat chez les joueurs.
    Dans la copie : le .gdignore s'en va, et chaque fichier garde ses octets (« keep », le réglage de Godot pour
    « exporter tel quel »). Rend leurs chemins, à retrouver dans le paquet (controler_pck)."""
    voulus = []
    for racine, dossiers, fichiers in os.walk(copie):
        dossiers[:] = [d for d in dossiers if d != ".godot"]
        if ".gdignore" not in fichiers:
            continue
        os.unlink(os.path.join(racine, ".gdignore"))
        for r2, _d, f2 in os.walk(racine):
            for f in f2:
                p = os.path.join(r2, f)
                if f == ".gdignore" or f.endswith((".import", ".uid")):
                    continue
                voulus.append(os.path.relpath(p, copie))
                if not f.endswith(SANS_IMPORT):
                    Path(p + ".import").write_text('[remap]\n\nimporter="keep"\n')
    noter(f"dossiers que l'éditeur ignore, rouverts dans la copie : {len(voulus)} fichiers gardés tels quels")
    return sorted(voulus)


## « res://.godot/imported/arbre.png-<md5 du chemin>.s3tc.ctex » : la clé va jusqu'au md5 (le .md5 et
## les variantes du même fichier ont la même).
IMPORTE = re.compile(r'"res://\.godot/imported/([^"/]+-[0-9a-f]{32})')
CLE_IMPORTE = re.compile(r'^(.+-[0-9a-f]{32})')


def copier_cache(source, cible, copie):
    """Le cache d'import, seulement pour les fichiers de la copie : rien d'un fichier privé, d'un banc ou d'un
    test resté dans le cache n'entre (il ne part pas, et le disque ne se remplit pas pour rien). Une vraie copie :
    Godot y réécrit. Ce qui manque, l'import de la copie le refait."""
    gardes = set()
    for racine, _, fichiers in os.walk(copie):
        for f in fichiers:
            if f.endswith(".import"):
                gardes.update(IMPORTE.findall(Path(racine, f).read_text(errors="ignore")))
    importes = os.path.join(source, "imported")
    shutil.copytree(source, cible, symlinks=True, ignore=lambda d, _: ["imported"] if d == source else [])
    os.makedirs(os.path.join(cible, "imported"), exist_ok=True)
    n = laisses = 0
    for f in os.listdir(importes) if os.path.isdir(importes) else []:
        cle = CLE_IMPORTE.match(f)
        if cle and cle.group(1) in gardes:
            shutil.copy2(os.path.join(importes, f), os.path.join(cible, "imported", f))
            n += 1
        else:
            laisses += 1
    noter(f"cache d'import repris : {n} fichiers, {laisses} laissés (sources absentes de la copie)")


## Fichiers qu'on peut relire et réécrire comme du texte.
TEXTES = (".gd", ".tscn", ".tres", ".json", ".jsonl", ".gdshader", ".gdshaderinc", ".import", ".cfg",
          ".godot", ".txt", ".gltf", ".csv", ".uid", ".md")


def variantes(remplacer):
    """{mot: nouveau} -> [(MOT, NOUVEAU), (Mot, Nouveau), (mot, nouveau)], le plus long d'abord."""
    paires = []
    for a, b in sorted(remplacer.items(), key=lambda x: -len(x[0])):
        paires += [(a.upper(), b.upper()), (a.capitalize(), b.capitalize()), (a.lower(), b.lower())]
    return paires


def remplacer_noms(copie, remplacer):
    """Dans la copie seulement : chaque mot de noms.json, dans les textes et dans les noms de fichiers.
    Un fichier réécrit est d'abord délié : le projet (lien dur) ne change jamais."""
    if not remplacer:
        return
    paires = variantes(remplacer)
    motif = re.compile("|".join(re.escape(a) for a in remplacer), re.I)
    textes = renommes = 0
    restes = []
    for racine, dossiers, fichiers in os.walk(copie, topdown=False):
        if os.path.relpath(racine, copie).split(os.sep)[0] == ".godot":
            continue
        for f in fichiers:
            p = os.path.join(racine, f)
            if f.endswith(TEXTES):
                t = open(p, encoding="utf-8", errors="surrogateescape").read()
                if motif.search(t):
                    for a, b in paires:
                        t = t.replace(a, b)
                    os.unlink(p)
                    open(p, "w", encoding="utf-8", errors="surrogateescape").write(t)
                    textes += 1
                    if motif.search(t):
                        restes.append(os.path.relpath(p, copie) + " (texte, casse mélangée)")
            else:
                with open(p, "rb") as fb:
                    if motif.search(fb.read().decode("latin-1")):
                        restes.append(os.path.relpath(p, copie) + " (binaire)")
        for f in fichiers + dossiers:
            if motif.search(f):
                nouveau = f
                for a, b in paires:
                    nouveau = nouveau.replace(a, b)
                os.rename(os.path.join(racine, f), os.path.join(racine, nouveau))
                renommes += 1
                noter("  renommé :", os.path.relpath(os.path.join(racine, f), copie), "->", nouveau)
    noter(f"noms remplacés ({', '.join(remplacer)}) : {textes} textes réécrits, {renommes} fichiers renommés")
    for r in restes:
        noter("  ATTENTION, le mot reste dans :", r)
    return restes


def lire_pck(chemin, detail=False):
    """Les chemins rangés dans un .pck de Godot 4 (format 2 ou 3) ; detail : [(chemin, position, taille, md5)]."""
    with open(chemin, "rb") as f:
        if f.read(4) != b"GDPC":
            return None
        version, _ma, _mi, _pa = struct.unpack("<4I", f.read(16))
        drapeaux, = struct.unpack("<I", f.read(4))
        base, = struct.unpack("<Q", f.read(8))
        if version >= 3:
            dossier, = struct.unpack("<Q", f.read(8))
            f.seek(dossier)
        else:
            f.read(16 * 4)
        if drapeaux & 1:
            return None  # dossier chiffré
        nombre, = struct.unpack("<I", f.read(4))
        entrees = []
        for _ in range(nombre):
            longueur, = struct.unpack("<I", f.read(4))
            nom = f.read(longueur).rstrip(b"\0").decode("utf-8", "replace")
            position, taille_f = struct.unpack("<QQ", f.read(16))
            md5 = f.read(16).hex()
            f.read(4 if version >= 2 else 0)
            entrees.append((nom, base + position, taille_f, md5))
        return entrees if detail else [e[0] for e in entrees]


def peser(pck, copie, sortie, c):
    """Ce qui pèse dans le paquet : poids-<c>.txt. Par dossier d'origine, les plus gros fichiers, les doublons
    (même contenu), les images de 4096 points ou plus, et les fichiers que rien ne nomme (jamais ouverts ?)."""
    entrees = lire_pck(pck, detail=True)
    if not entrees:
        return
    par_chemin = {e[0].removeprefix("res://"): e for e in entrees}
    # Fichier importé -> sa source (le .import le dit) ; sinon lui-même.
    source_de = {}
    for rel in par_chemin:
        if rel.endswith(".import") and (copie / rel).is_file():
            t = (copie / rel).read_text(errors="replace")
            for m in re.finditer(r'"res://(\.godot/imported/[^"]+)"', t):
                source_de[m.group(1)] = rel[:-7]
    poids, fichiers = {}, {}
    for rel, (_n, _p, t, _m) in par_chemin.items():
        src = source_de.get(rel, rel.removesuffix(".remap"))
        fichiers[src] = fichiers.get(src, 0) + t
        cle = "/".join(src.split("/")[:2]) if not src.startswith(".godot") else ".godot (autres)"
        poids[cle] = poids.get(cle, 0) + t
    total = sum(e[2] for e in entrees)
    lignes = [f"Paquet {c} : {total / 1e6:.1f} Mo, {len(entrees)} fichiers", "", "== Par dossier d'origine (Mo)"]
    lignes += [f"{v / 1e6:9.1f}  {k}" for k, v in sorted(poids.items(), key=lambda x: -x[1])[:60]]
    lignes += ["", "== Les 60 plus gros (Mo, source)"]
    lignes += [f"{v / 1e6:9.1f}  {k}" for k, v in sorted(fichiers.items(), key=lambda x: -x[1])[:60]]
    # Doublons : même md5 dans le paquet.
    par_md5 = {}
    for rel, (_n, _p, t, m) in par_chemin.items():
        if t > 65536:
            par_md5.setdefault(m, []).append(rel)
    doubles = sorted(((par_chemin[v[0]][2] * (len(v) - 1), v) for v in par_md5.values() if len(v) > 1), reverse=True)
    lignes += ["", f"== Doublons (même contenu) : {sum(d for d, _ in doubles) / 1e6:.1f} Mo de trop"]
    lignes += [f"{d / 1e6:9.1f}  " + " = ".join(source_de.get(x, x) for x in v) for d, v in doubles[:40]]
    # Grandes images : en-tête GST2 des .ctex (largeur, hauteur).
    grandes = []
    with open(pck, "rb") as f:
        for rel, (_n, position, t, _m) in par_chemin.items():
            if rel.endswith(".ctex"):
                f.seek(position)
                tete = f.read(16)
                if tete[:4] == b"GST2":
                    _v, largeur, hauteur = struct.unpack("<III", tete[4:16])
                    if max(largeur, hauteur) >= 4096:
                        grandes.append((t, largeur, hauteur, source_de.get(rel, rel)))
    lignes += ["", f"== Images de 4096 points ou plus : {len(grandes)}, {sum(g[0] for g in grandes) / 1e6:.1f} Mo"]
    lignes += [f"{t / 1e6:9.1f}  {l}x{h}  {src}" for t, l, h, src in sorted(grandes, reverse=True)[:60]]
    # Jamais nommés : ni leur chemin ni leur uid dans un texte du jeu (un chemin fabriqué échappe à ce compte).
    textes = []
    for racine, _d, fs in os.walk(copie):
        if os.path.relpath(racine, copie).startswith(".godot"):
            continue
        for x in fs:
            if x.endswith((".gd", ".tscn", ".tres", ".json", ".godot", ".gdshader", ".gdshaderinc", ".cfg")):
                textes.append(open(os.path.join(racine, x), errors="replace").read())
    tout = "\n".join(textes)
    seuls = []
    for src, t in fichiers.items():
        if t < 1_000_000 or src.startswith(".godot") or src.endswith((".gd", ".json", ".tscn", ".tres")):
            continue
        uid = ""
        if (copie / (src + ".import")).is_file():
            m = re.search(r'uid="(uid://[^"]+)"', (copie / (src + ".import")).read_text(errors="replace"))
            uid = m.group(1) if m else ""
        if src not in tout and os.path.basename(src) not in tout and (not uid or uid not in tout):
            seuls.append((t, src))
    lignes += ["", f"== Que rien ne nomme (peut-être jamais ouverts) : {len(seuls)}, {sum(t for t, _ in seuls) / 1e6:.1f} Mo"]
    lignes += [f"{t / 1e6:9.1f}  {src}" for t, src in sorted(seuls, reverse=True)[:80]]
    (sortie / f"poids-{c}.txt").write_text("\n".join(lignes) + "\n")
    noter(f"poids {c} (poids-{c}.txt) : doublons {sum(d for d, _ in doubles) / 1e6:.0f} Mo, grandes images "
          f"{sum(g[0] for g in grandes) / 1e6:.0f} Mo, jamais nommés {sum(t for t, _ in seuls) / 1e6:.0f} Mo")
    for k, v in sorted(poids.items(), key=lambda x: -x[1])[:8]:
        noter(f"   {v / 1e6:7.1f} Mo  {k}")


## Les noms d'avant : aucun ne doit rester dans ce que reçoit un joueur, sauf l'adresse du dépôt, qui n'a pas changé.
ANCIEN_NOM = re.compile(rb"(?<!Chakapif/)mon[ _-]?jeu[ _-]?3d|(?<!Chakapif/)mon-jeu", re.I)


def restes_du_nom(dossier, copie=None):
    """L'ancien nom dans [dossier], le paquet lui-même : noms des fichiers, textes, .pck et programme (UTF-8 et
    UTF-16). Les scripts sont compressés dans le .pck : on lit aussi ceux de [copie], sans leurs commentaires."""
    vus = []
    for p in sorted(Path(dossier).rglob("*")):
        if ANCIEN_NOM.search(str(p.relative_to(dossier)).encode()):
            vus.append(f"{p.name} (son nom)")
        if p.is_file():
            o = p.read_bytes()
            for m in list(ANCIEN_NOM.finditer(o))[:3]:
                vus.append(f"{p.name} : …{o[max(0, m.start() - 40):m.end() + 20]!r}")
            if p.suffix == ".exe" and any(n.encode("utf-16-le") in o for n in ("Mon Jeu 3D", "MonJeu3D")):
                vus.append(f"{p.name} (fiche du programme)")
    for p in sorted(Path(copie).rglob("*.gd")) if copie else []:
        for n, ligne in enumerate(p.read_text(encoding="utf-8", errors="replace").splitlines(), 1):
            m = ANCIEN_NOM.search(ligne.encode())
            if m and "#" not in ligne.encode()[:m.start()].decode(errors="replace"):
                vus.append(f"{p.relative_to(copie)}:{n}")
    return vus


def controler_pck(pck, remplacer, sortie, c, voulus=()):
    """Ce qui est dans le paquet : liste écrite à côté, coulisses et noms cherchés."""
    chemins = lire_pck(pck)
    if chemins is None:
        noter("ATTENTION : contenu du .pck illisible (format inconnu)")
        ROUGES.append(f"{c} : contenu du .pck illisible")
        return
    (sortie / f"contenu-{c}.txt").write_text("\n".join(sorted(chemins)) + "\n")
    interdits = [p for p in chemins if re.search(r"(^|/)(test_[^/]*|outils/(?!terrain_modifications)|docs/|banque/|[^/]*\.md$|override\.cfg$|amorce_pilote|pilote_paquet)", p.removeprefix("res://"))]
    noter(f"paquet {c} : {len(chemins)} fichiers (contenu-{c}.txt) ; coulisses trouvées : {len(interdits)}")
    for p in interdits[:20]:
        noter("  ATTENTION, coulisse dans le paquet :", p)
    dedans_du_pck = {p.removeprefix("res://").removesuffix(".remap") for p in chemins}
    manquent = [v for v in voulus if v not in dedans_du_pck]
    noter(f"paquet {c} : fichiers lus tels quels (mondes) : {len(voulus) - len(manquent)} sur {len(voulus)}")
    for v in manquent[:20]:
        noter("  ATTENTION, le jeu le lit et il n'est pas dans le paquet :", v)
    if manquent:
        ROUGES.append(f"{c} : {len(manquent)} fichier(s) des mondes absents du paquet")
    if interdits:
        ROUGES.append(f"{c} : {len(interdits)} coulisse(s) dans le paquet")
    if remplacer:
        motif = re.compile(b"|".join(re.escape(a.encode()) for a in remplacer), re.I)
        dedans = [p for p in chemins if motif.search(p.encode())]
        with open(pck, "rb") as f:
            vus = len(motif.findall(f.read()))
        noter(f"paquet {c} : noms à remplacer dans les chemins : {len(dedans)} ; dans les octets (hors parties compressées) : {vus}")
        for p in dedans[:20]:
            noter("  ATTENTION, nom dans un chemin :", p)
        if dedans:
            ROUGES.append(f"{c} : {len(dedans)} nom(s) à remplacer dans les chemins du paquet")


## Le dossier des parties des joueurs : fixe, il ne change jamais d'une version à l'autre.
## NE CHANGE PLUS JAMAIS (fixé le 31/12) : %APPDATA%\\Skydown sous Windows, ~/.local/share/Skydown sous Linux.
## Même si le jeu change de nom : sinon chaque joueur perdrait sa partie. Il est écrit à part du nom (NOM_AFFICHE),
## et test_copie.py comme le paquet joué (pilote_paquet.gd) rougissent s'il bouge.
DOSSIER_PARTIES = "Skydown"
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
    p.unlink()  # jamais écrire dans un lien dur vers le projet
    p.write_text(t, encoding="utf-8")


LICENCE_FICHIER = re.compile(r"(^|/)(licen[cs]e[^/]*|credits[^/]*|sources\.md|ofl\.txt|copying[^/]*|notice[^/]*)$", re.I)
## Ce qu'une ligne de assets/CREDITS.md ne doit pas dire. « Non commercial » passe, auteur cité : le jeu est gratuit.
LICENCE_A_VOIR = re.compile(r"\bND\b|no.deriv|standard|editorial|inconnu|\?", re.I)


def credits_dans_la_copie(projet, copie):
    """Les crédits lus par le jeu (scripts/livraison/credits.gd) : res://credits/*.txt, car les .md ne partent pas."""
    if not (copie / "scripts/livraison/credits.gd").is_file():
        arreter("pas d'écran des crédits (scripts/livraison/credits.gd) : nos licences demandent de citer les auteurs dans le jeu")
    (copie / "credits").mkdir(exist_ok=True)
    for src, dst in (("assets/CREDITS.md", "assets.txt"), ("assets/icones/CREDITS.md", "icones.txt"),
                     ("assets/sons/provisoires/CREDITS.md", "sons.txt")):
        if (projet / src).is_file():
            shutil.copy(projet / src, copie / "credits" / dst)
        else:
            arreter(f"crédits introuvables : {src}")
    noter("crédits du jeu rangés dans res://credits/")


def godot_composants(copie, godot, env, cible):
    """Licence de Godot et de ses composants, écrite par Godot lui-même (licences_godot.gd)."""
    script = copie / "livraison_licences_godot.gd"
    shutil.copy(ICI / "licences_godot.gd", script)
    r = subprocess.run([godot, "--headless", "--path", str(copie), "--script", "res://" + script.name, "--", str(cible),
                        str(cible.parent / "AUTEURS.txt")],
                       capture_output=True, text=True, env=env)
    script.unlink()
    noter("licences des composants de Godot :", "écrites" if cible.is_file() else "RATÉES " + r.stdout[-300:] + r.stderr[-300:])


## La marque de scripts/livraison/credits.gd (SANS_TITRE) : l'œuvre garde son auteur, sa page et sa licence, pas son titre.
SANS_TITRE = "(à l’écran : sans titre)"


def dossiers_sans_titre(credits):
    """Les dossiers de assets/ dont une ligne de CREDITS.md porte la marque."""
    return {m.group(1) for l in credits.split("\n") if SANS_TITRE in l for m in [re.match(r"\| `([^/`]+)/", l)] if m}


def texte_sans_titre(texte):
    """D'un fichier de licence d'un tel dossier, le seul texte de licence à livrer (MIT) ; rien s'il n'y en a pas :
    l'auteur, la page et la licence des autres sont dans AUTEURS.txt."""
    m = re.search(rb"MIT License.*?DEALINGS IN THE\s+SOFTWARE\.\n?", texte, re.S)
    return m.group(0) if m else b""


def licences(projet, dossier, godot, env, sortie):
    """Le dossier Licences du paquet : celle du jeu, celles de Godot, et chaque fichier de licence de assets/.
    Écrit aussi sortie/credits-a-verifier.txt : licences douteuses et auteurs manquants."""
    lic = dossier / "Licences"
    lic.mkdir()
    shutil.copy(projet / "LICENSE", lic / "LICENCE-DU-JEU.txt")
    shutil.copy(ICI / "GODOT.txt", lic / "GODOT.txt")
    composants = sortie / "GODOT-COMPOSANTS.txt"
    if composants.is_file():
        shutil.copy(composants, lic / "GODOT-COMPOSANTS.txt")
    else:
        noter("ATTENTION : pas de GODOT-COMPOSANTS.txt dans Licences/")
    # À plat, des noms qui ne disent rien du jeu : licence-01.txt… (un texte identique n'est gardé qu'une fois).
    # Les chemins de nos dossiers ne quittent pas le paquet (rien ne doit trahir ce qu'il contient).
    credits = (projet / "assets/CREDITS.md").read_text(encoding="utf-8") if (projet / "assets/CREDITS.md").is_file() else ""
    discrets = dossiers_sans_titre(credits)
    vus, n = {}, 0
    for racine, _d, fichiers in sorted(os.walk(projet / "assets")):
        for f in sorted(fichiers):
            rel = os.path.relpath(os.path.join(racine, f), projet)
            if not LICENCE_FICHIER.search(rel) or f.endswith(".import") or f.lower() == "credits.md":
                continue
            texte = open(os.path.join(racine, f), "rb").read()
            if rel.split(os.sep)[1] in discrets:
                texte = texte_sans_titre(texte)
                if not texte:
                    continue
            cle = hashlib.sha256(texte).hexdigest()
            if cle in vus:
                continue
            n += 1
            vus[cle] = f"licence-{n:03d}.txt"
            (lic / vus[cle]).write_bytes(texte)
    auteurs = sortie / "AUTEURS.txt"
    if auteurs.is_file():
        shutil.copy(auteurs, lic / "AUTEURS.txt")
    else:
        noter("ATTENTION : pas de AUTEURS.txt (crédits rangés par auteur) dans Licences/")
    noter(f"licences : {n} textes différents de assets/, à plat dans Licences/ (licence-001.txt…)")
    a_voir = []
    for l in credits.split("\n"):
        cases = [c.strip() for c in l.strip().strip("|").split("|")] if l.startswith("| ") else []
        if len(cases) < 3 or cases[0].startswith("---") or cases[0] == "Élément":
            continue
        element = cases[0].split(" — ")[0]
        if not cases[1] or cases[1] in ("?", "-"):
            a_voir.append(f"AUTEUR MANQUANT : {element}")
        if LICENCE_A_VOIR.search(cases[2]):
            a_voir.append(f"LICENCE À VOIR ({cases[2][:80]}) : {element}")
    # Les dossiers de modèles et de sons que CREDITS.md ne nomme pas, sans fichier de licence au-dessus d'eux.
    for racine, _d, fichiers in os.walk(projet / "assets"):
        rel = os.path.relpath(racine, projet / "assets")
        if not any(f.endswith((".glb", ".gltf", ".fbx", ".obj", ".ogg", ".wav", ".mp3", ".res")) for f in fichiers):
            continue
        morceaux = rel.split(os.sep)
        nomme = any("/".join(morceaux[:i]) in credits for i in range(1, len(morceaux) + 1))
        licence_au_dessus = any(LICENCE_FICHIER.search(g) for i in range(1, len(morceaux) + 1)
                                for g in os.listdir(projet / "assets" / os.sep.join(morceaux[:i])))
        if not nomme and not licence_au_dessus:
            a_voir.append(f"NI DANS CREDITS.md NI LICENCE À CÔTÉ : assets/{rel}")
        elif not nomme and len(morceaux) == 1:
            # Sa licence part dans Licences/, mais l'écran des crédits ne lit que CREDITS.md.
            a_voir.append(f"PAS DANS LES CRÉDITS DU JEU (licence à côté seulement) : assets/{rel}")
    (sortie / "credits-a-verifier.txt").write_text("\n".join(a_voir) + "\n")
    noter(f"crédits à vérifier : {len(a_voir)} (credits-a-verifier.txt)")
    for x in a_voir:
        noter("  ", x)


def zipper(dossier, zip_chemin, executable):
    """Windows : rien autour, car « Extraire tout » crée déjà un dossier au nom du zip ; un de plus cachait le jeu.
    Linux : un seul dossier, sinon une extraction à la main éparpille tout."""
    t = time.time()
    racine = "" if executable.endswith(".exe") else os.path.basename(dossier) + "/"
    tous = sorted(os.path.relpath(os.path.join(r, f), dossier) for r, _d, fs in os.walk(dossier) for f in fs)
    with zipfile.ZipFile(zip_chemin, "w", zipfile.ZIP_DEFLATED, compresslevel=6, allowZip64=True) as z:
        for f in tous:
            p = os.path.join(dossier, f)
            info = zipfile.ZipInfo.from_file(p, racine + f)
            info.compress_type = zipfile.ZIP_DEFLATED
            info.external_attr = ((0o755 if f == executable else 0o644) | 0o100000) << 16
            with open(p, "rb") as src, z.open(info, "w", force_zip64=True) as dst:
                shutil.copyfileobj(src, dst, 1 << 20)
    noter(f"zip fait en {time.time() - t:.0f} s :", zip_chemin, taille(zip_chemin))


def ce_qui_est_de_trop(zip_chemin):
    """Dans un zip fini, tout ce qui n'est pas le jeu : programme, .pck, LISEZMOI.txt, discord.txt, Licences/. Un réglage
    « override.cfg » laissé par un essai ferait jouer un pilote chez le joueur."""
    with zipfile.ZipFile(zip_chemin) as z:
        noms = [n for n in z.namelist() if not n.endswith("/")]
    haut = os.path.commonpath(noms) if len(noms) > 1 else ""  # Linux : un dossier autour ; Windows : aucun
    voulus = {NOM + ".pck", "LISEZMOI.txt", "discord.txt", NOM + (".exe" if NOM + ".exe" in noms else ".x86_64")}
    dedans = [n[len(haut):].lstrip("/") for n in noms]
    return [n for n in dedans if n not in voulus and not n.startswith("Licences/")] + [f"{v} (absent)" for v in sorted(voulus - set(dedans))]


def jouer_le_paquet(z, sortie):
    """Le contrôle de chaque fabrication, dans le jeu exporté lui-même (essayer_paquet.sh) : le sol de chaque monde,
    chaque carte ouverte et quittée, le menu, la partie rouverte, et le code de sortie à chaque fois."""
    t = time.time()
    rapport = sortie / "paquet"
    r = subprocess.run(["bash", str(ICI / "essayer_paquet.sh"), str(z), str(rapport)], stdout=subprocess.DEVNULL)
    journal = rapport / "essai-paquet.log"
    lignes = journal.read_text(errors="replace").split("\n") if journal.is_file() else []
    noter(f"paquet joué : code {r.returncode}, {time.time() - t:.0f} s ({journal})")
    for l in lignes:
        if "ECHEC" in l or "BILAN" in l:
            noter("  ", l[:300])
    if r.returncode != 0:
        ROUGES.append("le paquet joué rate son contrôle (paquet/essai-paquet.log)")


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
    dehors, garder = lister_dehors()
    noter("dehors :", ", ".join(dehors), "| gardés :", ", ".join(garder) or "rien")
    travail = Path(tempfile.mkdtemp(prefix="livraison-", dir=a[a.index("--travail") + 1] if "--travail" in a else None))
    try:
        # Les modèles sortis de l'archive vont dans la copie d'export : effacés avec elle à la fin.
        modeles = trouver_modeles([CIBLES[c][1] for c in cibles], str(travail))
        copie = travail / "jeu"
        copier_projet(str(projet), str(copie), dehors, garder,
                      fichiers_suivis(projet, a[a.index("--liste") + 1] if "--liste" in a else ""))
        exclure = ", ".join(d + ("/*" if (projet / d).is_dir() else "") for d in dehors
                            if not any(g.startswith(d + "/") for g in garder))
        num = "".join(ch for ch in version if ch.isdigit() or ch == ".").strip(".") or "0"
        num = ".".join((num.split(".") + ["0"] * 4)[:4]) if num.count(".") < 4 else num
        presets = nommer((ICI / "presets.cfg").read_text()).replace("@EXCLURE@", exclure)
        presets = presets.replace("@VERSION_NUM@", num if all(p.isdigit() for p in num.split(".")) else "0.0.0.0")
        (copie / "export_presets.cfg").write_text(presets)
        regler_projet(copie, version)
        voulus = rouvrir_les_dossiers_ignores(str(copie))
        noms = json.loads((ICI / "noms.json").read_text()).get("remplacer", {})
        credits_dans_la_copie(projet, copie)
        restes = remplacer_noms(str(copie), noms) or []
        textes_restes = [r for r in restes if "(texte" in r]
        if textes_restes:
            ROUGES.append(f"{len(textes_restes)} texte(s) où un nom reste : {textes_restes[:3]}")
        laisser_la_reserve(copie, sortie)
        donnees = travail / "donnees"
        (donnees / "godot" / "export_templates").mkdir(parents=True)
        os.symlink(modeles, donnees / "godot" / "export_templates" / VERSION_GODOT)
        env = dict(os.environ, XDG_DATA_HOME=str(donnees), MON_JEU_RELANCE="non")
        t = time.time()
        with open(sortie / "godot-import.log", "w") as lg:
            r = subprocess.run([godot, "--headless", "--path", str(copie), "--import"], stdout=lg,
                               stderr=subprocess.STDOUT, env=env)
        noter(f"import de la copie : code {r.returncode}, {time.time() - t:.0f} s (godot-import.log)")
        godot_composants(copie, godot, env, sortie / "GODOT-COMPOSANTS.txt")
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
            if erreurs:
                ROUGES.append(f"export {preset} : {len(erreurs)} ligne(s) ERROR")
            pck = dossier / (NOM + ".pck")
            if r.returncode != 0 or not (dossier / exe).is_file() or not pck.is_file():
                noter(f"ECHEC : export {preset} sans {exe} ou sans {pck.name}")
                rate.append(c)
                continue
            noter(f"export {preset} :", exe, taille(dossier / exe), "|", pck.name, taille(pck))
            controler_pck(pck, noms, sortie, c, voulus)
            try:
                peser(pck, copie, sortie, c)
            except Exception as e:  # une pesée ratée n'arrête pas la livraison
                noter("ATTENTION : pesée du paquet ratée :", repr(e)[:300])
            licences(projet, dossier, godot, env, sortie)
            lisez = ICI / "LISEZMOI.txt"
            if lisez.is_file():
                (dossier / "LISEZMOI.txt").write_text(nommer(lisez.read_text(encoding="utf-8")), encoding="utf-8")
            restes = restes_du_nom(dossier, copie)
            noter(f"paquet {c} : ancien nom du jeu : {len(restes)} reste(s)")
            for x in restes[:20]:
                noter("  ATTENTION, ancien nom :", x)
            if restes:
                ROUGES.append(f"{c} : l'ancien nom du jeu est encore dans le paquet")
            (dossier / "discord.txt").write_text(DISCORD + "\n", encoding="utf-8")  # le jeu le lit : une ligne, le lien
            trous = re.findall(r"@[A-Z_]+@", "".join((dossier / x).read_text(encoding="utf-8") for x in ("LISEZMOI.txt", "discord.txt") if (dossier / x).is_file()))
            if trous:
                noter("ATTENTION : LISEZMOI.txt garde", ", ".join(trous))
                ROUGES.append(f"{c} : un mot à remplacer est resté dans LISEZMOI.txt : {', '.join(trous)}")
            z = sortie / f"{nom_dossier}.zip"
            zipper(str(dossier), str(z), exe)
            trop = ce_qui_est_de_trop(z)
            noter(f"zip {c} : de trop ou absent : {', '.join(trop[:12]) or 'rien'}")
            if trop:
                ROUGES.append(f"{c} : le zip ne contient pas juste le jeu : {', '.join(trop[:5])}")
            if c == "windows" and NOM_AFFICHE.encode("utf-16-le") not in (dossier / exe).read_bytes():
                noter("ATTENTION : la fiche du programme Windows ne dit pas le nom du jeu")
                ROUGES.append("windows : la fiche du programme ne porte pas le nom du jeu")
            if os.path.getsize(z) >= 2 * 1024 ** 3:
                noter("ATTENTION :", z.name, "dépasse 2 Gio, la limite d'un fichier d'une release GitHub")
            h = hashlib.sha256()
            with open(z, "rb") as f:
                for b in iter(lambda: f.read(1 << 20), b""):
                    h.update(b)
            noter("sha256", h.hexdigest(), z.name)
            shutil.rmtree(dossier)
            if c == "linux" and "--sans-essai" not in a:
                jouer_le_paquet(z, sortie)
        if "linux" not in cibles or "--sans-essai" in a:
            noter("ATTENTION : paquet pas joué (essayer_paquet.sh ne joue que la version Linux) : à faire avant de livrer")
        for r in ROUGES:
            noter("ROUGE :", r)
        if "--strict" in a and ROUGES:
            noter(f"ECHEC : {len(ROUGES)} contrôle(s) rouge(s), --strict : rien n'est livré")
            for z in sortie.glob("*.zip"):
                z.unlink()
            return 1
        noter("fin :", "ratés : " + ", ".join(rate) if rate else "tout est fait")
        return 1 if rate else 0
    finally:
        shutil.rmtree(travail, ignore_errors=True)
        noter("copie d'export effacée :", travail)


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))

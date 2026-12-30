#!/usr/bin/python3 -I
"""L'envoyeur : porte sur GitHub le travail des agents du serveur. Mode d'emploi : ENVOYEUR.md, à côté.

Il tourne hors de la cage des agents, qui ne voient ni lui, ni son dossier (envois/), ni la connexion à GitHub.
Rien de ce qu'un agent fournit n'est exécuté ici : sa branche sort de sa cage en paquet git, elle est rangée dans un
dépôt propre à l'envoyeur, contrôlée, puis envoyée telle quelle, sans jamais forcer.

  recevoir <sujet> <clé>       (guichet) range la demande lue sur l'entrée standard, puis rend la main
  traiter                      (unité jeu-envoi-*) traite les demandes rangées, une à la fois
  journal [n] | etat           ce qui a été accepté ou refusé ; les réglages en service, sans rien de privé
  empreintes <réglages.json>   (sur le PC) transforme les mots privés en empreintes salées, à donner à « regler »
  regler                       lit ces réglages sur l'entrée standard
  ouvrir tous | <sujet…>       (lanceur) ces agents peuvent envoyer pour de vrai ; les autres, seulement à blanc
  fermer                       (lanceur) plus aucun envoi
  adopter <branche> <sujet>    (lanceur) confie à un agent une branche à nous, déjà sur GitHub
  accepter <PR> <commit>       (lanceur) les images de cette PR, à ce commit, sont acceptées
  poser-gh <archive> <sha256>  (lanceur) pose le gh de l'envoyeur, si l'archive officielle a bien cette empreinte
"""
import fcntl
import hashlib
import hmac
import importlib.util
import io
import json
import os
import pwd
import re
import secrets
import socket
import subprocess
import sys
import tarfile
import threading
import time
import unicodedata
from datetime import datetime
from pathlib import Path
from zoneinfo import ZoneInfo

ICI = Path(__file__).resolve().parent
JEU = ICI.parent                     # le dossier du serveur : bin/ (ici), agents/, depot/, envois/
ENVOIS = JEU / "envois"
DEPOT = ENVOIS / "depot.git"
GH = ICI / "envoyeur-gh"             # le gh de l'envoyeur ; celui de la machine ne change pas
GITHUB = "Chakapif/mon-jeu"          # le seul dépôt, écrit ici et nulle part ailleurs
ADRESSE = f"https://github.com/{GITHUB}.git"
FICHIER_MAX = 50_000_000
PAQUET_MAX = 400_000_000
IMAGE_MAX = 10_000_000
COMMITS_MAX = 300
CLE = re.compile(r"[0-9a-f]{12}")
SUJET = re.compile(r"[a-z0-9][a-z0-9-]{1,40}")
BRANCHE = re.compile(r"chantier-[a-z0-9][a-z0-9-]{1,80}")
COMMIT = re.compile(r"[0-9a-f]{40}")
VIDE = "4b825dc642cb6eb9a060e54bf8d69288fbee4904"   # l'arbre vide de git


class Refus(Exception):
    """Demande refusée : chaque raison est montrable, sans jamais recopier ce qui a été trouvé."""

    def __init__(self, *raisons):
        super().__init__("\n".join(raisons))
        self.raisons = list(raisons)


def charger(nom):
    spec = importlib.util.spec_from_file_location(nom, ICI / f"{nom}.py")
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def lire_json(chemin, defaut):
    try:
        return json.loads(Path(chemin).read_text(encoding="utf-8"))
    except FileNotFoundError:
        return defaut


def ecrire(chemin, contenu, mode=0o600):
    provisoire = f"{chemin}.{secrets.token_hex(4)}.tmp"
    with open(os.open(provisoire, os.O_WRONLY | os.O_CREAT | os.O_EXCL, mode), "wb") as fichier:
        fichier.write(contenu if isinstance(contenu, bytes) else contenu.encode())
    os.replace(provisoire, chemin)


def heure():
    return datetime.now(ZoneInfo("Europe/Paris")).strftime("%d/%m %H:%M:%S")


# ---------- ce qui ne doit pas sortir ----------

# En plus des règles du dépôt (outils/depot/verifier_prive.py), pour tout ce qui part.
CLES = re.compile(r"\bhf_[A-Za-z]{30}|\bAIza[\w-]{35}|\bxox[abeprs]-[\w-]{10}|\beyJ[\w-]{10,}\.eyJ[\w-]{10,}\.|://[^\s/:@]+:[^\s/@]{6,}@")
# Pour les noms de branche, les messages, les titres et les textes de PR seulement : un mode d'emploi a le droit d'en parler.
OUTILS = re.compile(r"(?i:co-authored-by|claude|anthropic|chat-?gpt|\bgpt-?\d|openai|copilot|gemini|\bllm\b"
                    r"|intelligence artificielle|artificial intelligence|\bgenerated (?:with|by)\b)|\bIA\b|\bI\.A\.|\bAI\b|\U0001F916")


def normaliser(texte):
    sans_accent = "".join(c for c in unicodedata.normalize("NFKD", texte) if not unicodedata.combining(c))
    return sans_accent.casefold()


def mots(texte):
    """Les mots d'un texte, en minuscules et sans accents : « camp_deZoe2 » donne aussi « zoe »."""
    trouves = []
    for bloc in re.findall(r"[^\W_]+", unicodedata.normalize("NFC", texte)):
        morceaux = re.findall(r"[^\W\d_]+", bloc)
        morceaux += [m for morceau in morceaux for m in re.findall(r"[^\W\d_]?[a-zß-ÿ]+", morceau)]
        trouves.append([normaliser(x) for x in dict.fromkeys([bloc, *morceaux])])   # le mot entier d'abord
    return trouves


def empreinte(sel, mot):
    return hmac.new(bytes.fromhex(sel), mot.encode(), hashlib.sha256).hexdigest()


class Controle:
    def __init__(self, reglages, prive):
        if not reglages.get("empreintes") or not reglages.get("sel"):
            raise Refus("la liste des mots privés est vide : rien ne part tant que le lanceur ne l'a pas remplie")
        auteur = reglages.get("auteur") or {}
        if not auteur.get("nom") or not auteur.get("courriel"):
            raise Refus("l'auteur habituel des commits n'est pas réglé : rien ne part")
        self.auteur = (auteur["nom"], auteur["courriel"])
        self.sel, self.interdits = reglages["sel"], set(reglages["empreintes"])
        self.longueur = int(reglages.get("longueur", 1))
        self.regles = [(quoi, re.compile(motif)) for quoi, motif in prive.INTERDITS.items()] + [("clé ou mot de passe", CLES)]
        self.binaires = [(quoi, re.compile(regle.pattern, re.ASCII)) for quoi, regle in self.regles
                         if quoi in ("clé ou mot de passe", "dossier personnel")]
        self.noms = prive.NOMS
        self.connus = {}
        machine = normaliser(socket.gethostname())   # le nom de la machine et celui du compte se lisent sur place
        self.sur_place = {x for x in (machine, machine.split(".")[0], normaliser(pwd.getpwuid(os.getuid()).pw_name)) if len(x) > 2} - {"localhost"}
        self.composes = [re.compile(rf"(?<![^\W_]){re.escape(x)}(?![^\W_])") for x in self.sur_place if not x.isalnum()]

    def interdit(self, mot):
        if mot not in self.connus:
            self.connus[mot] = mot in self.sur_place or empreinte(self.sel, mot) in self.interdits
        return self.connus[mot]

    def mot_prive(self, texte):
        groupes = mots(texte)
        entiers = [g[0] for g in groupes]
        return (any(self.interdit(mot) for g in groupes for mot in g)
                or any(regle.search(normaliser(texte)) for regle in self.composes)
                or any(self.interdit(" ".join(entiers[i:i + n])) for n in range(2, self.longueur + 1) for i in range(len(entiers) - n + 1)))

    def ligne(self, texte):
        """Ce qui est privé dans une ligne : la nature de la chose, jamais la chose."""
        texte = re.sub(rf"(?<![\w.+-]){re.escape(self.auteur[1])}(?![\w-])", " ", texte)
        trouves = [quoi for quoi, regle in self.regles if regle.search(texte)] + (["mot privé"] if self.mot_prive(texte) else [])
        return list(dict.fromkeys(trouves))

    def texte(self, ou, texte):
        """Un message de commit, un titre ou un texte de PR."""
        return [f"{ou}, ligne {numero} : {quoi}" for numero, ligne in enumerate(texte.splitlines(), 1)
                for quoi in self.ligne(ligne) + (["mention d'une IA ou d'un outil"] if OUTILS.search(ligne) else [])]

    def binaire(self, donnees):
        """Une image ou un modèle peut porter un chemin, une clé ou un nom dans ses étiquettes."""
        lisible = "\n".join(m.decode() for m in re.findall(rb"[ -~]{8,}", donnees))
        trouves = [quoi for quoi, regle in self.binaires if regle.search(lisible)]
        prive = any(len(mot) > 4 and self.interdit(mot) for groupe in mots(lisible) for mot in groupe)
        return list(dict.fromkeys(trouves)) + (["mot privé"] if prive else [])

    def montrable(self, texte, maxi=200):
        """Pour le journal et les réponses : une seule ligne, et rien si elle contient du privé."""
        propre = "".join(c if c.isprintable() else " " for c in str(texte))
        return "(masqué : contient du privé)" if self.ligne(propre) else propre[:maxi]


# ---------- git et gh ----------

def cage(commande, reseau=False):
    """Une cage pour nos propres lectures : le dépôt de l'envoyeur, ceux du serveur en lecture, rien d'autre."""
    cloison = ["bwrap", "--die-with-parent", "--new-session", "--unshare-user", "--unshare-pid", "--unshare-ipc", "--unshare-uts",
               "--hostname", "serveur", "--ro-bind", "/usr", "/usr"]
    for cible, nom in (("usr/bin", "/bin"), ("usr/sbin", "/sbin"), ("usr/lib", "/lib"), ("usr/lib64", "/lib64")):
        cloison += ["--symlink", cible, nom]
    for nom in ("ld.so.cache", "ssl", "pki", "crypto-policies", "alternatives", "hosts", "nsswitch.conf", "host.conf", "gai.conf"):
        cloison += ["--ro-bind-try", f"/etc/{nom}", f"/etc/{nom}"]
    for nom in ("passwd", "group"):
        cloison += ["--ro-bind", f"{JEU}/etc/{nom}", f"/etc/{nom}"]
    cloison += ["--ro-bind", os.path.realpath("/etc/resolv.conf"), "/etc/resolv.conf"] if reseau else ["--unshare-net"]
    cloison += ["--proc", "/proc", "--dev", "/dev", "--tmpfs", "/tmp", "--tmpfs", str(JEU)]
    for dossier in ("depot", "outils", "envois/travail"):
        cloison += ["--ro-bind", f"{JEU}/{dossier}", f"{JEU}/{dossier}"]
    cloison += ["--bind", str(DEPOT), str(DEPOT), "--chdir", str(DEPOT), "--clearenv"]
    for nom, valeur in dict(HOME="/tmp", PATH=f"{JEU}/outils/python/bin:/usr/bin", LANG="C.UTF-8", GIT_TERMINAL_PROMPT="0").items():
        cloison += ["--setenv", nom, valeur]
    return [*cloison, "--", *commande]


def git(*arguments, entree=None, reseau=False, codes=(0,)):
    fini = subprocess.run(cage(["git", "--git-dir", str(DEPOT), *arguments], reseau), input=entree, capture_output=True, timeout=900)
    if fini.returncode not in codes:
        raise RuntimeError(f"git {arguments[0]} : {fini.stderr.decode(errors='replace')[-300:]}")
    return fini.stdout


def mots_de(*arguments, **options):
    return git(*arguments, **options).decode().split()


def dehors():
    """L'environnement des deux seules commandes qui se servent de la connexion : git push et gh."""
    garde = {nom: os.environ[nom] for nom in ("HOME", "XDG_RUNTIME_DIR", "DBUS_SESSION_BUS_ADDRESS") if nom in os.environ}
    return dict(garde, PATH="/usr/bin", LANG="C.UTF-8", GIT_CONFIG_GLOBAL="/dev/null", GIT_CONFIG_SYSTEM="/dev/null", GIT_TERMINAL_PROMPT="0",
                GH_PROMPT_DISABLED="1", GH_NO_UPDATE_NOTIFIER="1", NO_COLOR="1")


GH_PERMIS = {("pr", "list"), ("pr", "view"), ("pr", "create"), ("pr", "edit"), ("pr", "ready"), ("issue", "view")}


def gh(objet, verbe, *arguments, fusion=False):
    if (objet, verbe) not in GH_PERMIS and not (fusion and (objet, verbe) == ("pr", "merge")):
        raise RuntimeError(f"gh {objet} {verbe} n'est pas dans la liste")
    fini = subprocess.run([str(GH), objet, verbe, *arguments, "-R", GITHUB], env=dehors(), cwd=ENVOIS / "travail",
                          stdin=subprocess.DEVNULL, capture_output=True, text=True, timeout=600)
    if fini.returncode:
        raise RuntimeError(f"gh {objet} {verbe} : {fini.stderr.strip()[-300:]}")
    return fini.stdout


def pousser(commit, branche):
    """Sans --force ni --no-verify : GitHub ou un crochet qui refuse arrête l'envoi. La connexion passe de gh à git sans que nous la voyions."""
    return subprocess.run(["git", "--git-dir", str(DEPOT), "-c", "credential.helper=", "-c", f"credential.helper=!'{GH}' auth git-credential",
                           "push", "--porcelain", ADRESSE, f"{commit}:refs/heads/{branche}"], env=dehors(), cwd=ENVOIS,
                          stdin=subprocess.DEVNULL, capture_output=True, text=True, timeout=1800)


def preparer_depot():
    for dossier in (ENVOIS, ENVOIS / "demandes", ENVOIS / "travail"):
        dossier.mkdir(mode=0o700, exist_ok=True)
    if not DEPOT.exists():
        subprocess.run(["git", "init", "-q", "--bare", "--template=", str(DEPOT)], env=dehors(), check=True)
        (DEPOT / "objects/info").mkdir(exist_ok=True)
        (DEPOT / "objects/info/alternates").write_text(f"{JEU}/depot/mon-jeu.git/objects\n")   # rien n'est copié deux fois


def relire_github():
    git("fetch", "-q", "--prune", "--no-tags", "--no-write-fetch-head", ADRESSE, "+refs/heads/*:refs/remotes/origin/*", reseau=True)


def sur_github(branche):
    return git("for-each-ref", "--format=%(objectname)", f"refs/remotes/origin/{branche}").decode().strip() or None


# ---------- contrôler une branche ----------

def changements(commit, parents):
    """{chemin: (mode, contenu, [contenus d'avant])} : ce que ce commit apporte lui-même, une fusion comprise."""
    vus = []
    for parent in parents or [VIDE]:
        champs = git("diff-tree", "-r", "-M", "-z", "--raw", "--no-abbrev", parent, commit).decode("utf-8", "surrogateescape").split("\0")
        ici, i = {}, 0
        while i < len(champs) and champs[i].startswith(":"):
            _, mode, avant, apres, etat = champs[i].split(" ")
            i += 3 if etat[0] in "RC" else 2
            ici[champs[i - 1]] = (mode, apres, avant)
        vus.append(ici)
    communs = set(vus[0]).intersection(*vus[1:])
    return {nom: (vus[0][nom][0], vus[0][nom][1], [v[nom][2] for v in vus]) for nom in sorted(communs)}


def contenus(empreintes):
    demandes = list(dict.fromkeys(empreintes))
    flux, lus, i = git("cat-file", "--batch", entree="\n".join(demandes).encode() + b"\n"), {}, 0
    for demande in demandes:
        fin = flux.index(b"\n", i)
        taille = int(flux[i:fin].split()[2])
        lus[demande] = flux[fin + 1:fin + 1 + taille]
        i = fin + 2 + taille
    return lus


def tailles(empreintes):
    if not empreintes:
        return {}
    sortie = git("cat-file", "--batch-check=%(objectname) %(objectsize)", entree="\n".join(empreintes).encode() + b"\n").decode()
    return {nom: int(taille) for nom, taille in (ligne.split() for ligne in sortie.splitlines())}


def controler_fichiers(controle, commit, parents):
    raisons, court = [], commit[:9]
    change = {nom: x for nom, x in changements(commit, parents).items() if x[1].strip("0")}   # un fichier effacé n'apporte rien
    mesures = tailles([x[1] for x in change.values() if x[0] != "160000"])
    for nom, (mode, apres, avants) in change.items():   # un par un : les gros modèles ne restent pas en mémoire
        visible = nom.encode("utf-8", "surrogateescape").decode("utf-8", "replace")
        ou = f"{court}, {controle.montrable(visible)}"
        if controle.noms.search(visible) or controle.ligne(visible):
            raisons.append(f"{ou} : ce nom de fichier ne doit pas sortir")
        if nom.startswith(".github/") or nom == ".gitmodules" or mode == "160000":
            raisons.append(f"{ou} : réglages de GitHub et sous-modules ne partent pas du serveur")
        if mode == "160000":
            continue
        if mesures[apres] > FICHIER_MAX:
            raisons.append(f"{ou} : {mesures[apres] / 1e6:.0f} Mo, {FICHIER_MAX // 10**6} au plus")
            continue
        lus = contenus([apres, *(a for a in avants if a.strip("0"))])
        neuf = lus[apres]
        if mode == "120000" and (neuf.startswith(b"/") or b".." in neuf.split(b"/")):
            raisons.append(f"{ou} : lien qui sort du dépôt")
        if b"\0" in neuf[:8000]:
            raisons += [f"{ou} : {quoi} dans le fichier" for quoi in controle.binaire(neuf)]
            continue
        deja = {ligne for a in avants for ligne in lus.get(a, b"").splitlines()}
        raisons += [f"{ou}, ligne {numero} : {quoi}" for numero, ligne in enumerate(neuf.splitlines(), 1) if ligne not in deja
                    for quoi in controle.ligne(ligne.decode("utf-8", "replace"))]
    return raisons


def controler_commit(controle, commit):
    entete, _, message = git("cat-file", "commit", commit).decode("utf-8", "replace").partition("\n\n")
    champs = [ligne.split(" ", 1) for ligne in entete.splitlines() if not ligne.startswith(" ")]
    raisons, court = [], commit[:9]
    signature = re.compile(rf"{re.escape(controle.auteur[0])} <{re.escape(controle.auteur[1])}> \d+ [+-]\d{{4}}")
    for role, clair in (("author", "auteur"), ("committer", "enregistré par")):
        if [bool(signature.fullmatch(c[1])) for c in champs if c[0] == role] != [True]:
            raisons.append(f"{court} : ce commit n'est pas au nom de l'auteur habituel ({clair})")
    if any(c[0] not in ("tree", "parent", "author", "committer") for c in champs):
        raisons.append(f"{court} : en-tête de commit inattendu")
    raisons += controle.texte(f"{court}, message", message)
    return raisons + controler_fichiers(controle, commit, [c[1] for c in champs if c[0] == "parent"])


def controler_branche(controle, commit):
    """Tous les commits que GitHub n'a pas encore. Rend leur nombre."""
    neufs = mots_de("rev-list", "--reverse", commit, "--not", "--remotes=origin")
    if len(neufs) > COMMITS_MAX:
        raise Refus(f"{len(neufs)} commits d'un coup, {COMMITS_MAX} au plus")
    if raisons := [r for c in neufs for r in controler_commit(controle, c)]:
        raise Refus(*raisons)
    return len(neufs)


# Refaire l'image en ne gardant que ses points : ni étiquettes, ni autre fichier caché derrière.
REFAIRE = """import io, sys
from PIL import Image
Image.MAX_IMAGE_PIXELS = 40_000_000
lue = Image.open(io.BytesIO(sys.stdin.buffer.read()), formats=["PNG", "JPEG", "WEBP"])
png = lue.format == "PNG"
nue = lue.convert("RGBA" if png and "A" in lue.getbands() else "RGB")
neuve = Image.new(nue.mode, nue.size)
neuve.paste(nue)
sortie = io.BytesIO()
neuve.save(sortie, "PNG") if png else neuve.save(sortie, "JPEG", quality=90)
sys.stdout.buffer.write(sortie.getvalue())
"""


# ---------- les demandes ----------

class Envoyeur:
    def __init__(self, agents=None, prive=None):
        self.agents = agents or charger("agents")
        self.reglages = lire_json(ENVOIS / "reglages.json", {})
        self.controle = Controle(self.reglages, prive or charger("verifier_prive"))
        self.branches = lire_json(ENVOIS / "branches.json", {})

    def retenir(self, branche, sujet, tete):
        self.branches[branche] = dict(sujet=sujet, tete=tete, heure=heure())
        ecrire(ENVOIS / "branches.json", json.dumps(self.branches, indent=1))

    def nom_de_branche(self, sujet, demande):
        """« chantier-<sujet> », « chantier-<sujet>-<suite> », ou une branche que le lanceur lui a confiée."""
        branche = demande.get("branche") or f"chantier-{sujet}"
        if not isinstance(branche, str) or not BRANCHE.fullmatch(branche):
            raise Refus("nom de branche refusé : chantier-, puis des minuscules, des chiffres et des tirets")
        if self.branches.get(branche, {}).get("sujet") != sujet:
            if not f"{branche}-".startswith(f"chantier-{sujet}-"):
                raise Refus(f"nom de branche refusé : « chantier-{sujet} », ou « chantier-{sujet}-2 » pour repartir au propre")
            autres = [d.name for d in (JEU / "agents").iterdir() if d.name.startswith(f"{sujet}-")]   # l'agent « lac » et l'agent « lac-gele »
            if any(f"{branche}-".startswith(f"chantier-{autre}-") for autre in autres):
                raise Refus("cette branche est celle d'un autre agent")
        self.nom_montrable(branche)
        return branche

    def nom_montrable(self, branche):
        if self.controle.ligne(branche) or OUTILS.search(branche):
            raise Refus("ce nom de branche contient un mot qui ne doit pas sortir")

    def ouvert(self, sujet):
        ouverts = lire_json(ENVOIS / "ouverts.json", [])
        if "tous" not in ouverts and sujet not in ouverts:
            raise Refus("les envois ne sont pas encore ouverts pour toi : essaie avec --a-blanc, et attends le mot du lanceur")

    def a_lui(self, sujet, branche):
        fiche = self.branches.get(branche)
        if not fiche or fiche["sujet"] != sujet:
            raise Refus("cette branche n'a pas été envoyée par toi : le lanceur peut te la confier")
        return fiche

    def dans_sa_cage(self, sujet, *commande):
        """La copie de l'agent n'est lue que depuis SA cage : un lien ou un réglage piégé n'y atteint que ce qu'il voit déjà."""
        return [*self.agents.portee(), *self.agents.cage(sujet), *commande]

    def recopier(self, commande, sortie, maxi, duree=600):
        """Recopie ce qu'une commande de sa cage écrit, sans dépasser « maxi ». Rend son code, ou None si elle a dépassé."""
        programme, recu = subprocess.Popen(commande, stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL), 0
        arret = threading.Timer(duree, programme.kill)
        arret.start()
        with programme:
            while bloc := programme.stdout.read1(1 << 20):
                recu += len(bloc)
                if recu > maxi:
                    programme.kill()
                    break
                sortie.write(bloc)
        arret.cancel()
        if recu > maxi:
            return None
        return programme.returncode

    def sortir_la_branche(self, sujet, branche, cle):
        lue = subprocess.run(self.dans_sa_cage(sujet, "git", "--no-optional-locks", "rev-parse", "--verify", "-q", f"refs/heads/{branche}^{{commit}}"),
                             stdin=subprocess.DEVNULL, capture_output=True, timeout=120)
        tete = lue.stdout[:100].decode(errors="replace").strip()
        if not COMMIT.fullmatch(tete):
            raise Refus(f"la branche {branche} n'existe pas dans ta copie")
        connus = [c for c in (self.agents.fiche(sujet).get("base"), self.branches.get(branche, {}).get("tete")) if c]
        if tete in connus:
            return tete
        paquet = ENVOIS / "travail" / f"{cle}.bundle"
        with open(paquet, "wb") as sortie:
            code = self.recopier(self.dans_sa_cage(sujet, "git", "--no-optional-locks", "bundle", "create", "-q", "-", f"refs/heads/{branche}",
                                                   "--not", *connus), sortie, PAQUET_MAX)
        if code is None:
            raise Refus(f"paquet trop gros : {PAQUET_MAX // 10**6} Mo au plus")
        if code:
            raise Refus("le paquet de cette branche ne se fait pas dans ta copie (git bundle), ou prend plus de dix minutes")
        if mots_de("bundle", "list-heads", str(paquet)) != [tete, f"refs/heads/{branche}"]:
            raise Refus("le paquet ne contient pas exactement cette branche")
        git("-c", "fetch.fsckObjects=true", "-c", "transfer.fsckObjects=true", "fetch", "-q", "--no-tags", "--no-write-fetch-head", str(paquet),
            f"+refs/heads/{branche}:refs/attente/{cle}")
        return mots_de("rev-parse", f"refs/attente/{cle}^{{commit}}")[0]

    def branche(self, sujet, demande, cle):
        branche = self.nom_de_branche(sujet, demande)
        relire_github()
        distante = sur_github(branche)
        if distante:
            self.a_lui(sujet, branche)
        elif branche in self.branches:
            raise Refus(f"{branche} a déjà été envoyée puis retirée de GitHub (fusionnée ?) : repars d'une branche neuve")
        tete = self.sortir_la_branche(sujet, branche, cle)
        if tete == distante:
            return dict(branche=branche, commit=tete, commits=0, mot="GitHub a déjà ce commit")
        if distante and mots_de("merge-base", distante, tete, codes=(0, 1)) != [distante]:
            raise Refus("ta branche ne prolonge pas celle de GitHub : on ne réécrit jamais une histoire envoyée")
        base = mots_de("merge-base", tete, "refs/remotes/origin/main", codes=(0, 1))
        if not base:
            raise Refus("cette branche ne part pas de l'histoire du dépôt")
        neufs = controler_branche(self.controle, tete)
        if not mots_de("rev-list", "-n1", tete, "--not", "refs/remotes/origin/main"):
            raise Refus("rien de neuf dans cette branche : pas de branche vide sur GitHub")
        effaces = git("diff", "--name-only", "-z", "--no-renames", "--diff-filter=D", base[0], tete).count(b"\0")
        reponse = dict(branche=branche, commit=tete, commits=neufs, fichiers_supprimes=effaces)
        if demande.get("a_blanc") is True:
            return dict(reponse, mot="à blanc : tout est bon, rien n'est parti")
        fini = pousser(tete, branche)
        try:
            relire_github()
            arrive = sur_github(branche) == tete   # la réponse a pu se perdre alors que l'envoi est bien arrivé
        except (RuntimeError, subprocess.TimeoutExpired):
            arrive = fini.returncode == 0
        if not arrive:
            raise Refus("GitHub ou un crochet a refusé l'envoi : " + self.controle.montrable(fini.stderr.strip()[-300:], 300))
        self.retenir(branche, sujet, tete)
        return reponse

    def images(self, sujet, demandees, cle):
        """Les images sortent de la cage de l'agent, sont refaites sans leurs étiquettes, et attendent dans travail/."""
        if not isinstance(demandees, list) or len(demandees) > 10:
            raise Refus("dix images au plus")
        pretes = []
        for numero, image in enumerate(demandees, 1):
            chemin, legende = (image.get("chemin"), image.get("legende")) if isinstance(image, dict) else (None, None)
            if not isinstance(chemin, str) or not chemin or "\0" in chemin:
                raise Refus(f"image {numero} : il manque son chemin")
            if not isinstance(legende, str) or not legende.strip() or len(legende) > 150 or not legende.isprintable() or "#" in legende:
                raise Refus(f"image {numero} : il faut une légende d'une ligne, 150 lettres au plus, sans dièse")
            if raisons := self.controle.texte(f"légende {numero}", legende):
                raise Refus(*raisons)
            lue = io.BytesIO()
            if self.recopier(self.dans_sa_cage(sujet, "cat", "--", chemin), lue, IMAGE_MAX, 60) != 0:
                raise Refus(f"image {numero} : illisible, ou plus de {IMAGE_MAX // 10**6} Mo")
            refaite = subprocess.run(cage(["python3", "-I", "-c", REFAIRE]), input=lue.getvalue(), capture_output=True, timeout=120)
            if refaite.returncode or not refaite.stdout:
                raise Refus(f"image {numero} : ce n'est pas une image PNG, JPEG ou WebP lisible")
            nom = f"{cle}.{numero}." + ("png" if refaite.stdout.startswith(b"\x89PNG") else "jpg")
            ecrire(ENVOIS / "travail" / nom, refaite.stdout)
            pretes += ["--attach", f"{nom}#{legende.strip()}"]
        return pretes

    def pr_ouverte(self, branche):
        """La PR ouverte de cette branche, ou None. Une branche dont la PR est fermée ne ressert pas."""
        champs = "number,state,isDraft,headRefOid,isCrossRepository,url"
        toutes = [p for p in json.loads(gh("pr", "list", "--head", branche, "--state", "all", "--json", champs)) if not p["isCrossRepository"]]
        ouvertes = [p for p in toutes if p["state"] == "OPEN"]
        if toutes and not ouvertes:
            raise Refus(f"la PR {toutes[0]['number']} de cette branche est fermée ou fusionnée : repars d'une branche neuve")
        return ouvertes[0] if ouvertes else None

    def pr(self, sujet, demande, cle):
        branche, titre, texte = self.nom_de_branche(sujet, demande), demande.get("titre"), demande.get("texte")
        if not isinstance(titre, str) or not titre.strip() or len(titre) > 200 or not titre.isprintable():
            raise Refus("il faut un titre d'une ligne, 200 lettres au plus")
        if not isinstance(texte, str) or not texte.strip() or len(texte) > 60000:
            raise Refus("il faut un texte, 60 000 lettres au plus")
        if raisons := self.controle.texte("titre", titre) + self.controle.texte("texte de la PR", texte):
            raise Refus(*raisons)
        jointes = self.images(sujet, demande.get("images") or [], cle)
        if demande.get("a_blanc") is True:
            return dict(branche=branche, images=len(jointes) // 2, mot="à blanc : titre, texte et images sont bons, rien n'est parti")
        self.a_lui(sujet, branche)
        ouverte = self.pr_ouverte(branche)
        corps = f"{cle}.md"
        ecrire(ENVOIS / "travail" / corps, texte)
        if ouverte:
            gh("pr", "edit", str(ouverte["number"]), f"--title={titre}", "--body-file", corps, *jointes)
        else:
            gh("pr", "create", "--draft", "--base", "main", "--head", branche, f"--title={titre}", "--body-file", corps, *jointes)
            ouverte = self.pr_ouverte(branche)
        return dict(branche=branche, pr=ouverte["number"], adresse=ouverte["url"], brouillon=ouverte["isDraft"], images=len(jointes) // 2)

    def prete(self, sujet, demande, cle):
        branche = self.nom_de_branche(sujet, demande)
        fiche = self.a_lui(sujet, branche)
        ouverte = self.pr_ouverte(branche)
        if not ouverte:
            raise Refus("cette branche n'a pas encore de PR")
        if ouverte["headRefOid"] != fiche["tete"]:
            raise Refus("la PR n'est pas au commit que tu as envoyé : quelqu'un d'autre y a touché, préviens le lanceur")
        if ouverte["isDraft"]:
            gh("pr", "ready", str(ouverte["number"]))
        return dict(branche=branche, pr=ouverte["number"], brouillon=False)

    def lire(self, sujet, demande, cle):
        numero = demande.get("numero")
        if type(numero) is not int or not 0 < numero < 10**6 or demande.get("genre") not in ("pr", "issue"):
            raise Refus("donne « pr » ou « issue », et son numéro")
        champs = "number,title,state,author,labels,body,comments,url"
        if demande["genre"] == "pr":
            champs += ",isDraft,headRefName,headRefOid,baseRefName,mergeable,files,reviews"
        return {demande["genre"]: numero, "lu": json.loads(gh(demande["genre"], "view", str(numero), "--json", champs))}

    def fusionner(self, sujet, demande, cle):
        """Éteinte tant que « fusion » n'est pas à vrai dans les réglages, et réservée aux intégrateurs nommés là."""
        blanc = demande.get("a_blanc") is True
        if self.reglages.get("fusion") is not True and not blanc:
            raise Refus("la fusion depuis le serveur est éteinte")
        if sujet not in self.reglages.get("integrateurs", []):
            raise Refus("la fusion est réservée aux intégrateurs")
        numero = demande.get("numero")
        if type(numero) is not int or not 0 < numero < 10**6:
            raise Refus("donne le numéro de la PR")
        champs = "number,state,isDraft,isCrossRepository,baseRefName,headRefName,headRefOid,mergeable"
        pr = json.loads(gh("pr", "view", str(numero), "--json", champs))
        tete = pr["headRefOid"]
        manques = {"elle n'est pas ouverte": pr["state"] != "OPEN", "elle est en brouillon": pr["isDraft"],
                   "elle ne va pas dans main": pr["baseRefName"] != "main",
                   "sa branche n'est pas une branche chantier- à nous": pr["isCrossRepository"] or not pr["headRefName"].startswith("chantier-"),
                   "GitHub ne la dit pas fusionnable (conflit, ou calcul en cours)": pr["mergeable"] != "MERGEABLE",
                   "ses images ne sont pas acceptées à ce commit": lire_json(ENVOIS / "acceptees.json", {}).get(str(numero)) != tete}
        if raisons := [mot for mot, manque in manques.items() if manque] + lots_verts(demande.get("lots"), tete):
            raise Refus(*(f"PR {numero} : {raison}" for raison in raisons))
        if blanc:
            return dict(pr=numero, mot="à blanc : elle peut entrer, rien n'est fusionné")
        gh("pr", "merge", str(numero), "--merge", "--match-head-commit", tete, fusion=True)
        return dict(pr=numero, commit=tete, mot="fusionnée")


def lots_verts(lots, tete):
    """Chaque lot de tests nommé doit porter sur ce commit, être fini, et n'avoir ni échec ni erreur de script."""
    if not isinstance(lots, list) or not lots or not all(isinstance(x, str) and re.fullmatch(r"\d{1,6}", x) for x in lots):
        return ["donne les numéros de ses lots de tests"]
    raisons = []
    for lot in lots:
        trouves = list((JEU / "lots").glob(f"{lot.zfill(6)}-*.json"))
        if len(trouves) != 1:
            raisons.append(f"lot {lot} introuvable")
            continue
        dossier = trouves[0].with_suffix("")
        demandes = [lire_json(JEU / "taches" / tache / "demande.json", {}) for tache in json.loads(trouves[0].read_text())["ids"]]
        # déposé par un agent du serveur, le commit est noté « 12 lettres, puis d'où il part »
        essayes = {str(d.get("commit")).split(",")[0] for d in demandes}
        if not demandes or not all(len(c) >= 12 and tete.startswith(c) for c in essayes) or any((d.get("cmd") or [""])[0] != "jeu-test" for d in demandes):
            raisons.append(f"lot {lot} : ce ne sont pas les tests de ce commit")
        elif not all(test_vert(dossier, d["nom"]) for d in demandes):
            raisons.append(f"lot {lot} : un test n'est pas vert, ou pas fini")
    return raisons


def test_vert(dossier, nom):
    fin, texte = dossier / f"{nom}.fin", dossier / f"{nom}.log"
    return (fin.exists() and texte.exists() and fin.read_text().split()[:1] == ["0"]
            and not re.search(r"[EÉ]CHEC|SCRIPT ERROR", texte.read_text(errors="replace")))


VERBES = {"branche": Envoyeur.branche, "pr": Envoyeur.pr, "prete": Envoyeur.prete, "lire": Envoyeur.lire, "fusionner": Envoyeur.fusionner}


def noter(*champs):
    with open(os.open(ENVOIS / "journal.txt", os.O_WRONLY | os.O_CREAT | os.O_APPEND, 0o600), "a", encoding="utf-8") as journal:
        journal.write(" · ".join([heure(), *map(str, champs)]) + "\n")


def repondre(demande, agents=None, prive=None):
    """Traite une demande : une réponse pour l'agent et une ligne au journal, quoi qu'il arrive."""
    sujet, cle, corps = demande["sujet"], demande["cle"], demande["demande"]
    quoi, controle = corps.get("quoi"), None
    if not isinstance(quoi, str) or quoi not in VERBES:
        quoi = "demande"
    try:
        envoyeur = Envoyeur(agents, prive)
        controle = envoyeur.controle
        if quoi not in VERBES:
            raise Refus("demande inconnue ; possibles : " + ", ".join(VERBES))
        if quoi in ("branche", "pr", "prete") and corps.get("a_blanc") is not True:
            envoyeur.ouvert(sujet)
        reponse = VERBES[quoi](envoyeur, sujet, corps, cle)
        noter(sujet, quoi, "ACCEPTÉ", *(f"{nom} {reponse[nom]}" for nom in ("branche", "commit", "commits", "pr", "issue", "images") if nom in reponse),
              *([reponse["mot"]] if "mot" in reponse else []))
    except Refus as refus:
        reponse = dict(erreur="refusé :\n" + "\n".join(refus.raisons[:40]), refus=refus.raisons[:40])
        reste = f" (et {len(refus.raisons) - 4} de plus)" if len(refus.raisons) > 4 else ""
        noter(sujet, quoi, "REFUSÉ", " ; ".join(refus.raisons[:4]) + reste)
    except (Exception, SystemExit) as panne:
        mot = controle.montrable(panne, 300) if controle else ""
        reponse = dict(erreur=f"l'envoyeur n'a pas pu finir ; regarde sur GitHub ce qui est arrivé avant de recommencer. {type(panne).__name__} : {mot}")
        noter(sujet, quoi, "PANNE", type(panne).__name__, mot)
    finally:
        for reste in (ENVOIS / "travail").glob(f"{cle}.*"):
            reste.unlink()
    return reponse


def recevoir(sujet, cle):
    if not SUJET.fullmatch(sujet) or not CLE.fullmatch(cle):
        sys.exit("envoyeur : sujet ou clé refusés")
    brut = sys.stdin.buffer.read(400_001)
    if len(brut) > 400_000:
        sys.exit("envoyeur : demande trop longue")
    try:
        demande = json.loads(brut)
    except ValueError:
        demande = None
    if not isinstance(demande, dict):
        sys.exit("envoyeur : demande illisible")
    preparer_depot()
    ecrire(ENVOIS / "demandes" / f"{time.time_ns()}-{cle}.json", json.dumps(dict(sujet=sujet, cle=cle, demande=demande)))
    subprocess.run(["systemd-run", "--user", "--quiet", "--collect", f"--unit=jeu-envoi-{cle}.service", "--slice=jeu.slice", "-p", "MemoryMax=4G",
                    "-p", "MemorySwapMax=0", "-p", "RuntimeMaxSec=7200", "--", "/usr/bin/python3", "-I", str(ICI / "envoyeur.py"), "traiter"], check=True)


def verrou():
    fichier = open(ENVOIS / "verrou", "a")
    fcntl.flock(fichier, fcntl.LOCK_EX)
    return fichier


def traiter():
    with verrou():   # un envoi à la fois
        for chemin in sorted((ENVOIS / "demandes").glob("*.json")):
            demande = lire_json(chemin, {})
            reponse = repondre(demande)
            if (reponses := JEU / "agents" / demande["sujet"] / "reponses").is_dir():
                ecrire(reponses / f"{demande['cle']}.json", json.dumps(reponse, ensure_ascii=False))
            chemin.unlink()
            git("update-ref", "-d", f"refs/attente/{demande['cle']}")


# ---------- côté lanceur ----------

def journal(nombre="40"):
    chemin = ENVOIS / "journal.txt"
    print("\n".join(chemin.read_text(encoding="utf-8").splitlines()[-int(nombre):]) if chemin.exists() else "rien encore")


def etat():
    reglages = lire_json(ENVOIS / "reglages.json", {})
    print(f"mots privés : {len(reglages.get('empreintes', []))} ; auteur réglé : {'oui' if reglages.get('auteur') else 'non'} ; "
          f"gh de l'envoyeur : {'posé' if GH.exists() else 'absent'} ; "
          f"fusion : {'ALLUMÉE' if reglages.get('fusion') is True else 'éteinte'} ; intégrateurs : {', '.join(reglages.get('integrateurs', [])) or 'aucun'}")
    print("envois ouverts pour :", ", ".join(lire_json(ENVOIS / "ouverts.json", [])) or "personne", "; demandes en attente :", len(list((ENVOIS / "demandes").glob("*.json"))))
    for branche, fiche in lire_json(ENVOIS / "branches.json", {}).items():
        print(f"  {branche} ({fiche['sujet']}) {fiche['tete'][:9]}, {fiche['heure']}")


def empreintes(chemin):
    """Sur le PC. Les mots eux-mêmes ne partent jamais : seulement leurs empreintes, avec un sel neuf à chaque fois."""
    reglages, sel = json.loads(Path(chemin).expanduser().read_text(encoding="utf-8")), secrets.token_hex(16)
    suites = sorted({" ".join(re.findall(r"[^\W_]+", normaliser(mot))) for mot in reglages.get("mots", [])} - {""})
    demander = lambda nom: subprocess.run(["git", "config", nom], capture_output=True, text=True, check=True).stdout.strip()
    auteur = reglages.get("auteur") or dict(nom=demander("user.name"), courriel=demander("user.email"))   # celui du dépôt où l'on se trouve
    print(json.dumps(dict(sel=sel, empreintes=[empreinte(sel, s) for s in suites], longueur=max([s.count(" ") + 1 for s in suites], default=1),
                          auteur=auteur, fusion=reglages.get("fusion") is True, integrateurs=reglages.get("integrateurs", []))))


def regler():
    reglages = json.load(sys.stdin)
    if set(reglages) != {"sel", "empreintes", "longueur", "auteur", "fusion", "integrateurs"}:
        sys.exit("envoyeur : réglages inattendus, passe d'abord par « empreintes »")
    preparer_depot()
    ecrire(ENVOIS / "reglages.json", json.dumps(reglages))
    etat()


def ouvrir(*sujets):
    if not sujets or not all(SUJET.fullmatch(s) for s in sujets):
        sys.exit("envoyeur : ouvrir tous, ou des sujets")
    preparer_depot()
    ecrire(ENVOIS / "ouverts.json", json.dumps(sujets))
    noter("lanceur", "ouvrir", "ACCEPTÉ", *sujets)
    etat()


def fermer():
    preparer_depot()
    ecrire(ENVOIS / "ouverts.json", "[]")
    noter("lanceur", "fermer", "ACCEPTÉ")
    etat()


def adopter(branche, sujet):
    preparer_depot()
    with verrou():
        try:
            confier(Envoyeur(), branche, sujet)
        except Refus as refus:
            sys.exit(f"envoyeur : {refus}")
    print(f"{branche} est confiée à {sujet}")


def confier(envoyeur, branche, sujet):
    if not SUJET.fullmatch(sujet) or not BRANCHE.fullmatch(branche):
        raise Refus("sujet ou nom de branche refusé")
    envoyeur.nom_montrable(branche)
    relire_github()
    if not (tete := sur_github(branche)):
        raise Refus(f"{branche} n'est pas sur GitHub")
    auteurs = set(git("log", "--format=%an <%ae>", tete, "--not", "refs/remotes/origin/main").decode().splitlines())
    if auteurs != {"{} <{}>".format(*envoyeur.controle.auteur)}:
        raise Refus("cette branche porte des commits d'un autre auteur, ou aucun commit à elle")
    envoyeur.retenir(branche, sujet, tete)
    noter("lanceur", "adopter", "ACCEPTÉ", f"branche {branche}", f"commit {tete}", f"confiée à {sujet}")


def accepter(numero, commit):
    if not re.fullmatch(r"\d{1,6}", numero) or not COMMIT.fullmatch(commit):
        sys.exit("envoyeur : accepter <numéro de PR> <commit entier>")
    preparer_depot()
    acceptees = lire_json(ENVOIS / "acceptees.json", {})
    acceptees[str(int(numero))] = commit
    ecrire(ENVOIS / "acceptees.json", json.dumps(acceptees, indent=1))
    noter("lanceur", "accepter", "ACCEPTÉ", f"pr {int(numero)}", f"commit {commit}")


def poser_gh(archive, attendue):
    donnees = Path(archive).read_bytes()
    if hashlib.sha256(donnees).hexdigest() != attendue:
        sys.exit("envoyeur : l'archive n'a pas l'empreinte attendue, rien n'est posé")
    with tarfile.open(fileobj=io.BytesIO(donnees)) as lue:
        programme = next(m for m in lue.getmembers() if m.isfile() and re.fullmatch(r"gh_[\d.]+_linux_amd64/bin/gh", m.name))
        ecrire(GH, lue.extractfile(programme).read(), 0o700)
    print(f"{GH.name} est posé")


COMMANDES = {"recevoir": recevoir, "traiter": traiter, "journal": journal, "etat": etat, "empreintes": empreintes, "regler": regler,
             "ouvrir": ouvrir, "fermer": fermer,
             "adopter": adopter, "accepter": accepter, "poser-gh": poser_gh}
if __name__ == "__main__":
    os.umask(0o077)
    if len(sys.argv) < 2 or sys.argv[1] not in COMMANDES:
        sys.exit(__doc__)
    COMMANDES[sys.argv[1]](*sys.argv[2:])

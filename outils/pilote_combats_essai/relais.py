#!/usr/bin/env python3
"""relais.py <partie.json, ou « neuve »> <dernière quête> <à la fois>
STRICT=1 : toutes les étapes se jouent (etapes=toutes), et une seule pas faite : « FINI, MAIS PAS RÉUSSI ».
JOUEURS=1 : la version des joueurs, sans nos outils (joueurs=1) ; chaque départ écrit « VERSION | des joueurs ;
systèmes éteints : … », et s'arrête si ce n'est pas elle.
DEBUG_EX=2 : l'exemplaire 2 joue avec --debug, tout le journal du jeu allumé, comme dans le paquet.
CURIEUX=1 : avant chaque quête, le héros visite (pilote_curieux.gd) ; un relais qui rouvre le jeu refait
d'abord les visites d'avant. Un seul exemplaire : le jeu ne se ferme jamais ; mort, il se relève et continue ;
bloqué, c'est rouge et fini. MOURIR=<étapes> : là, il se laisse tuer une fois, pour de vrai.
VITE=1 : godot reçoit --fixed-fps 60, même pas de temps sans attendre l'horloge ; pour chercher les pannes,
la preuve se joue à vitesse normale. Chaque départ l'écrit.

La chaîne par relais : plusieurs exemplaires jouent la même quête depuis la même partie, héros réel,
sans aucune commande. Le premier qui la passe donne sa partie enregistrée aux autres, pour la suivante.
Mort ou arrêté : il repart de la dernière quête passée. Tout reste : une sortie et un journal par départ
(essais/), la partie d'après chaque quête et son empreinte (relais/).
S'arrête quand la dernière quête est passée, après ESSAIS départs ratés sur une même quête (40), ou après
quatre arrêts de suite sans mort sur la même étape : l'outil est à corriger."""
import glob, hashlib, os, re, shutil, signal, subprocess, sys, time

partie, derniere, ensemble = sys.argv[1], sys.argv[2], int(sys.argv[3])  # la dernière : un nombre, ou « 10b »
ESSAIS, DUREE_S = int(os.environ.get("ESSAIS", 40)), float(os.environ.get("DUREE_S", 7200))
VUS = re.compile(r"pilote : (étape |VERSION \||les dragons|autre carte|abri :|soin|MORT|module .* étape|TRAVERS|ERREUR|aucun chemin|partie gardée|acculé|traversée relue|ÉTAPES PAS FAITES)|^TRAVERSEE|^MORT|SCRIPT ERROR|TOURNE EN ROND|ATTENTE DU JEU|ERREUR DU JEU|^CURIEUX|^FOUILLE|^ATTENTE VUE|^ÉTAPE VUE|^BUTE|^PAS DE CÔTÉ|^ERROR: (?!.*(leaked at exit|still in use at exit|ObjectDB))|^RELEVÉ|^PORTE PRISE|^MONTÉ PAR|relevé sur|mort : retour au château")
BLOC = os.environ.get("BLOC", "") == "1"  # tout d'un trait : chacun joue jusqu'au bout, un mort repart du même départ
MUET_S = float(os.environ.get("MUET_S", 330))
NOM = os.environ.get("NOM", "")  # plusieurs relais dans le même essai (meute.py) : chacun ses dossiers
ESS, REL = f"essais{NOM}", f"relais{NOM}"
os.makedirs(ESS, exist_ok=True)
os.makedirs(REL, exist_ok=True)
debut_de_tout = time.time()


def empreinte(f):
    if f == "neuve":
        return "partie neuve"
    return hashlib.sha256(open(f, "rb").read()).hexdigest()[:12]


def rang(ident):
    m = re.match(r"(\d+)(b?)_", ident)
    return (int(m[1]), m[2]) if m else (0, "")


def dire(t):
    print(f"{int(time.time() - debut_de_tout) // 60:3d} min | {t}", flush=True)


NEUVE = partie == "neuve"
BUT = rang(derniere + "_")
if BUT == (0, ""):
    sys.exit(f"dernière quête inconnue : {derniere}")
STRICT = os.environ.get("STRICT", "") == "1"
VITE = os.environ.get("VITE", "") == "1"
JOUEURS = os.environ.get("JOUEURS", "") == "1"
CURIEUX = os.environ.get("CURIEUX", "") == "1"
MOURIR = os.environ.get("MOURIR", "")  # « 06_l_eglise_noire/messe,09_… » : là, il se laisse tuer une fois
LAMBIN = os.environ.get("LAMBIN", "")  # « 02_la_porte/os_des_morts » : là, il attend cinq minutes et demie dans la cour
tete = {"rang": rang(re.sub(r"^apres_", "", os.environ.get("APRES", "0_"))), "f": f"{REL}/depart.json", "debut": f"{REL}/depart.json"}
if NEUVE:
    tete["f"] = tete["debut"] = "neuve"
else:
    shutil.copy(partie, tete["f"])
RIEN = ((0, ""), -1)
pas_faites = {}
departs, rates, arrets = 0, 0, []
en_cours = {}


def lancer(n):
    global departs
    departs += 1
    d = f"{ESS}/{n}/{departs:03d}"
    os.makedirs(d, exist_ok=True)
    neuve = tete["f"] == "neuve"
    if not neuve:
        shutil.copy(tete["f"], f"{d}/depart.json")
    env = dict(os.environ, XDG_DATA_HOME=f"/tmp/{REL}-{departs}")
    os.makedirs(env["XDG_DATA_HOME"], exist_ok=True)
    f = open(f"{d}/sortie.txt", "wb")
    p = subprocess.Popen(["godot", *(["--fixed-fps", "60"] if VITE else []), "--headless", "--path", ".", "-s", "res://outils/pilote_alpha.gd", "--", "acc=1", "traversee=arbalete",
                          *(["garder=1"] if neuve else [f"partie=res://{d}/depart.json", "reprise=relais"]), *(["etapes=toutes"] if STRICT else []), *(["joueurs=1"] if JOUEURS else []), *(["curieux=1"] if CURIEUX else []), *([f"mourir={MOURIR}"] if MOURIR else []), *([f"lambin={LAMBIN}"] if LAMBIN else []), *(["--debug"] if os.environ.get("DEBUG_EX", "") == str(n) else []), f"jusqu_a={derniere}", f"journal=res://{d}/journal.txt",
                          f"table=res://{d}/table.md"], stdout=f, stderr=subprocess.STDOUT, env=env, start_new_session=True)
    en_cours[n] = {"p": p, "d": d, "t": time.time(), "lu": 0, "rang": tete["rang"], "fin": 0}
    dire(f"DÉPART | {n} | départ {departs} | de {tete['f']} (empreinte {empreinte(tete['f'])}){' | --debug, tout le journal du jeu' if os.environ.get("DEBUG_EX", "") == str(n) else ''}{' | HORLOGE RAPIDE (--fixed-fps 60) : pour chercher, pas une preuve' if VITE else ''}")


def fermer(n):
    c = en_cours.pop(n)
    try:
        os.killpg(c["p"].pid, signal.SIGKILL)
    except ProcessLookupError:
        pass
    c["p"].wait()
    shutil.rmtree(f"/tmp/{REL}-{c['d'][-3:].lstrip('0')}", ignore_errors=True)


def garder():
    subprocess.run(["tar", "cf", f"essai{NOM}.tar", ESS, REL], stderr=subprocess.DEVNULL)


# Ce que cette preuve a joué : le jeu, l'outil et les modules, écrits par le dépôt, et l'empreinte des scripts eux-mêmes.
scripts = sorted(glob.glob("outils/pilote_combats/**/*.gd", recursive=True) + glob.glob("outils/pilote_alpha.*") + glob.glob("outils/pilote_choses.gd"))
somme = hashlib.sha256(b"".join(open(f, "rb").read() for f in scripts)).hexdigest()[:12]
ecrit = open("outils/pilote_assemblage.txt").read().strip() if os.path.exists("outils/pilote_assemblage.txt") else "pas écrit par le dépôt"
dire(f"ASSEMBLAGE | {ecrit} | {len(scripts)} scripts du pilote, empreinte {somme} | STRICT={int(STRICT)} JOUEURS={int(JOUEURS)} VITE={int(VITE)} CURIEUX={int(CURIEUX)}")
fini = ""
while not fini:
    for n in range(1, ensemble + 1):
        if n not in en_cours:
            lancer(n)
            time.sleep(4)
    time.sleep(4)
    for n in list(en_cours):
        if n not in en_cours:
            continue
        c = en_cours[n]
        t = open(f"{c['d']}/sortie.txt", errors="replace").read()
        fin = t.rfind("\n") + 1
        for l in t[c["lu"]:fin].splitlines():
            if VUS.search(l):
                print(f"{n:02d} {l[:230]}", flush=True)
        c["lu"] = fin
        c["pas"] = re.findall(r"^ÉTAPES PAS FAITES \| (\S+) \| (.*)$", t, re.M)
        # La dernière quête gagnée, dite par le pilote : la 13, la 16 et la 17 finissent en plein combat, où le
        # jeu n'enregistre pas. Sans ceci, une victoire repartait à zéro (048534, 048538).
        if "gagne" not in c and any(rang(q) >= BUT for q in re.findall(r"^TRAVERSEE \|(?:[^|]*\|){3} (\S+) \| réussie", t, re.M)):
            c["gagne"] = time.time()
        # Une quête de plus passée ?
        for f in sorted(glob.glob(f"{c['d']}/alpha_parties/apres_*_*.json"), key=lambda x: rang(os.path.basename(x)[6:])):
            r = rang(os.path.basename(f)[6:])
            if r > c["rang"]:
                c["rang"] = r
                if BLOC:
                    garde = f"{REL}/{n}-{c['d'][-3:]}-{os.path.basename(f)}"
                    shutil.copy(f, garde)
                    dire(f"QUÊTE PASSÉE | {os.path.basename(f)[6:-5]} | exemplaire {n}, {c['d']}, {time.time() - c['t']:.0f} s après son départ | gardée : {garde} (empreinte {empreinte(garde)})")
                    garder()
            if r > tete["rang"] and not BLOC:
                time.sleep(1)
                garde = REL + "/" + os.path.basename(f)
                shutil.copy(f, garde)
                tete.update(rang=r, f=garde, debut=garde, calme=RIEN, ratees=0)
                rates, arrets = 0, []
                pas_faites.update(dict(c["pas"]))
                dire(f"RELAIS | quête {os.path.basename(f)[6:-5]} passée par l'exemplaire {n}, {c['d']}, {time.time() - c['t']:.0f} s après son départ | empreinte {empreinte(garde)}")
                garder()
        # La même quête, plus loin (dragons repartis, veille de la gorge) : les reprises partent de là.
        for calme in sorted(glob.glob(f"{c['d']}/alpha_parties/calme_*.json")):
            quete, rang_c = re.match(r"calme_(.+)_(\d+)\.json", os.path.basename(calme)).groups()
            rang_c = int(rang_c)
            # Seulement une partie de la quête qui suit la dernière passée (047004 : celle du village,
            # quête 11, prise pour la suite de la 11).
            if not BLOC and c["rang"] == tete["rang"] and rang(quete) > tete["rang"] and (rang(quete), rang_c) > tete.get("calme", RIEN):
                time.sleep(1)
                garde = f"{REL}/calme_{quete}_{rang_c:02d}.json"
                shutil.copy(calme, garde)
                tete.update(f=garde, calme=(rang(quete), rang_c), ratees=0)
                dire(f"PARTIE AU CALME | {n} | {c['d']} | étape n° {rang_c} | les reprises partent de {garde} (empreinte {empreinte(garde)})")
                garder()
        mort = None if CURIEUX else re.search(r"^MORT \|.*|MORT n° 1 \|.*", t, re.M)  # le curieux se relève dans le jeu, qui ne se ferme pas
        arret = re.search(r"TRAVERSÉE ARRÊTÉE.*", t)
        if "gagne" in c and c["rang"] < BUT and time.time() - c["gagne"] < (12 if c["p"].poll() is not None else 90):
            continue  # il écrit sa partie, relit son journal et s'arrête
        if "gagne" in c or ((BLOC or tete["rang"] >= BUT) and c["rang"] >= BUT):
            for _ in range(20):  # qu'il relise son journal et finisse seul
                if c["p"].poll() is not None:
                    break
                time.sleep(3)
            if c["rang"] < BUT:
                dire(f"QUÊTE PASSÉE, SANS PARTIE GARDÉE | {derniere} | {c['d']} | elle finit en plein combat, le jeu n'enregistre pas ; rien ne peut repartir d'après elle")
            relu = [l for l in open(f"{c['d']}/sortie.txt", errors="replace") if "traversée relue" in l or "TRAVERSÉE REFUSÉE" in l]
            pas_faites.update(dict(c["pas"]))
            manque = " ; ".join(pas_faites.values())
            erreurs, pilote = {}, {}
            for f in glob.glob(f"{ESS}/*/*/sortie.txt"):
                lue = open(f, errors="replace").read()
                for l, ou in re.findall(r"^((?:SCRIPT ERROR|ERROR): (?!.*(?:leaked at exit|still in use at exit|ObjectDB)).*)\n((?:\s+.*\n){0,6})", lue, re.M):
                    lieu = (re.findall(r"res://[^)\s]+:\d+", ou) or ["?"])[0]
                    de = pilote if lieu.startswith("res://outils/") else erreurs  # le pilote qui se trompe n'est pas le jeu
                    de[f"{l[:170]} ({lieu})"] = de.get(f"{l[:170]} ({lieu})", 0) + 1
            for l, k in pilote.items():
                dire(f"ERREUR DU PILOTE, pas du jeu | {k} fois | {l}")
            for l, k in erreurs.items():
                dire(f"ERREUR DE SCRIPT OU DU MOTEUR | {k} fois | {l}")
            if any("TRAVERSÉE REFUSÉE" in l for l in relu):
                manque = (manque + " ; " if manque else "") + "traversée refusée, une aide au journal"
            if erreurs:
                manque = (manque + " ; " if manque else "") + f"{len(erreurs)} erreur(s) de script ou du moteur, ci-dessus"
            fini = f"FINI{', MAIS PAS RÉUSSI : ' + manque if manque else ', TOUTES LES ÉTAPES FAITES'} | la quête {derniere} est passée | {c['d']} | {''.join(relu).strip()[:200]}"
            break
        # Muet : ni le journal ni la sortie n'ont une ligne de plus (047172, un quart d'heure). Un pilote qui
        # attend écrit un battement toutes les trente secondes ; cinq minutes et demie sans rien, c'est un figé.
        ecrits = [os.path.getmtime(f) for f in (f"{c['d']}/journal.txt", f"{c['d']}/sortie.txt") if os.path.exists(f)]
        if not mort and not arret and c["p"].poll() is None and time.time() - max(ecrits + [c["t"] + 60]) > MUET_S:
            bout = ""
            if os.path.exists(f"{c['d']}/journal.txt"):
                bout = open(f"{c['d']}/journal.txt", errors="replace").read()[-300:].strip().split("\n")[-1]
            etape = (re.findall(r"pilote : étape (\S+) \(", t) or ["?"])[-1]
            # Figé où ? Ce signal fait écrire à Godot la pile du moteur et celle des scripts, avant qu'on le tue (050129).
            temps_cpu = open(f"/proc/{c['p'].pid}/stat").read().rsplit(")", 1)[1].split()[11:13] if os.path.exists(f"/proc/{c['p'].pid}/stat") else []
            c["p"].send_signal(signal.SIGSEGV)
            time.sleep(10)
            pile = open(f"{c['d']}/sortie.txt", errors="replace").read()[len(t):]
            print("\n".join(f"{n:02d} PILE | {l[:200]}" for l in pile.splitlines()[:60]), flush=True)
            dire(f"FIGÉ | {n} | {c['d']} | calcul du programme (tics) {temps_cpu} ; sa pile : {len(pile.splitlines())} lignes dans sa sortie")
            dire(f"MUET | {n} | {c['d']} | {etape} | plus une ligne depuis {MUET_S:.0f} s ; la dernière : {bout[:230]}")
            rates += 1
            arrets = (arrets + [etape])[-4:]
            if CURIEUX:
                fini = f"ROUGE | figé à {etape} ; le jeu n'est pas rouvert"
            fermer(n)
            garder()
            if not fini and len(arrets) == 4 and len(set(arrets)) == 1:
                fini = f"CALÉ | quatre arrêts de suite à {etape}, sans mort"
            break
        if mort or c["p"].poll() is not None or arret or time.time() - c["t"] > DUREE_S:
            time.sleep(4)
            quoi = "MORT" if mort else "ARRÊT" if arret else "TROP LONG" if c["p"].poll() is None else "SORTI"
            etape = (re.findall(r"pilote : étape (\S+) \(", t) or ["?"])[-1]
            dire(f"{quoi} | {n} | {c['d']} | {etape} | {time.time() - c['t']:.0f} s | {(mort or arret).group(0)[:330] if (mort or arret) else t[-200:].strip()}")
            rates += 1
            tete["ratees"] = tete.get("ratees", 0) + 1
            if tete["ratees"] >= 4 and tete["f"] != tete["debut"]:
                dire(f"RETOUR AU DÉBUT | quatre départs ratés depuis {tete['f']} : on reprend {tete['debut']}")
                tete.update(f=tete["debut"], calme=((99, ""), 99), ratees=0)
            arrets = (arrets + [etape] if quoi != "MORT" else [])[-4:]
            if CURIEUX:
                fini = f"ROUGE | {quoi} à {etape} ; le jeu n'est pas rouvert, il effacerait un blocage"
            fermer(n)
            garder()
            if not fini and len(arrets) == 4 and len(set(arrets)) == 1:
                fini = f"CALÉ | quatre arrêts de suite à {etape}, sans mort"
            elif not fini and rates >= ESSAIS:
                fini = f"CALÉ | {rates} départs ratés après {tete['f']}"
            break
        if c["rang"] < tete["rang"]:
            dire(f"PASSE LE RELAIS | {n} | {c['d']} reprend à la suite")
            fermer(n)
for n in list(en_cours):
    fermer(n)
garder()
dire(fini)
dire("PARTIES | " + " ; ".join(f"{os.path.basename(f)} {empreinte(f)}" for f in sorted(glob.glob(f"{REL}/*.json"), key=os.path.getmtime)))

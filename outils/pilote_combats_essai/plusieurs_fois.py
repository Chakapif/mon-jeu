#!/usr/bin/env python3
"""plusieurs_fois.py <partie.json> <quête> <fois> <à la fois> [mots pour le pilote…]

La même quête jouée plusieurs fois depuis la même partie enregistrée par le pilote (héros réel),
chaque fois dans son propre dossier de données, sans commande ni aide. S'arrête à la première mort
de chaque partie. ESSAI CIBLÉ : il compte ce qui passe, il ne prouve pas la traite.
REPRISES=<k> devant : morte ou arrêtée, la partie repart de sa dernière quête finie, k fois au plus sans
en finir une de plus (une chaîne : elle cherche ce qui bloque plus loin).
Résultats dans essais/<n>.txt ; à la fin, une ligne « FOIS | n | … » par partie et le compte."""
import glob, os, re, signal, subprocess, sys, time

partie, quete, fois, ensemble = sys.argv[1], int(sys.argv[2]), int(sys.argv[3]), int(sys.argv[4])
os.makedirs("essais", exist_ok=True)
DUREE_S = float(os.environ.get("DUREE_S", 3000))  # par partie
REPRISES = int(os.environ.get("REPRISES", 0))
departs, ratees = {}, {}   # partie -> d'où elle repart ; fois sans finir une quête de plus
VUS = re.compile(r"pilote : (étape |quête |navire|les dragons|soin|combat : |abri|portail|MORT|module|TRAVERS|trappe|ERREUR)|^TRAVERSEE|SCRIPT ERROR|\[navire\]|\[histoire\] (passage|cale)")
en_cours, resultats = {}, {}
print(f"ESSAI CIBLÉ | quête {quete}, {fois} fois, depuis {partie} (partie d'un pilote) | ne prouve pas la traite", flush=True)


def lancer(n):
    env = dict(os.environ, XDG_DATA_HOME=f"/tmp/essai-{n}")
    os.makedirs(env["XDG_DATA_HOME"], exist_ok=True)
    os.makedirs(f"essais/{n}", exist_ok=True)
    f = open(f"essais/{n}.txt", "ab")
    return subprocess.Popen(["godot", "--headless", *(["--fixed-fps", "60"] if os.environ.get("VITE") else []), "--path", ".", "-s", "res://outils/pilote_alpha.gd", "--", "acc=1", "traversee=arbalete",
                             f"partie=res://{departs.get(n, partie)}", "reprise=essai", f"jusqu_a={quete}", f"journal=res://essais/{n}/journal{ratees.get(n, 0)}-{int(time.time())}.txt",
                             f"table=res://essais/{n}/table.md", *sys.argv[5:]], stdout=f, stderr=subprocess.STDOUT, env=env, start_new_session=True)


def fermer(p):
    try:
        os.killpg(p.pid, signal.SIGKILL)
    except ProcessLookupError:
        pass


def lire(n):
    t = open(f"essais/{n}.txt", errors="replace").read()[de.get(n, 0):]
    passees = re.findall(r"module \S+ : (\d+) s, \d+ images, étape passée", t)
    etapes = re.findall(r"pilote : étape (\S+) \(", t)
    mort = re.search(r"MORT n° 1 \|.*", t)
    finie = re.search(rf"^TRAVERSEE \|.*\| {quete:02d}_\S* \| réussie.*", t, re.M)
    arret = re.search(r"TRAVERSÉE ARRÊTÉE.*", t)
    return "FINIE" if finie else "MORT" if mort else "ARRÊT" if arret else "?", (etapes[-1] if etapes else "?"), len(passees), \
        ("à bord " + str(len(re.findall(r"étape soeur : à bord ;", t))) + " fois, raté " + str(len(re.findall(r"reparti au large|retombé", t)))), \
        (mort or arret).group(0)[:260] if (mort or arret) else ""


suivants = list(range(1, fois + 1))
de, commence = {}, time.time()
lus = {}
while suivants or en_cours:
    while suivants and len(en_cours) < ensemble:
        n = suivants.pop(0)
        en_cours[n] = (lancer(n), time.time())
        time.sleep(3)
    time.sleep(5)
    for n, (p, debut) in list(en_cours.items()):
        t = open(f"essais/{n}.txt", errors="replace").read()
        fin = t.rfind("\n") + 1
        for l in t[lus.get(n, 0):fin].splitlines():
            if VUS.search(l):
                print(f"{n:02d} {l[:230]}", flush=True)
        lus[n] = fin
        if "MORT n° 1 " in t[de.get(n, 0):fin]:
            time.sleep(2)
            fermer(p)
        if p.poll() is not None or time.time() - debut > DUREE_S:
            fermer(p)
            p.wait()
            resultats[n] = lire(n)
            subprocess.run(["tar", "cf", "essai.tar", "essais"], stderr=subprocess.DEVNULL)
            gardees = sorted((os.path.getmtime(x), x) for x in glob.glob(f"essais/{n}/alpha_parties/apres_*_*.json"))
            finie = resultats[n][0] == "FINIE"
            if REPRISES and not finie and time.time() - commence < DUREE_S:
                neuve = gardees[-1][1] if gardees else partie
                ratees[n] = 0 if neuve != departs.get(n, partie) else ratees.get(n, 0) + 1
                departs[n] = neuve
                if ratees[n] <= REPRISES:
                    print(f"REPRISE | {n} | {' | '.join(map(str, resultats[n]))} | repart de {os.path.basename(neuve)} ({ratees[n]} sur {REPRISES})", flush=True)
                    de[n] = len(open(f"essais/{n}.txt", errors="replace").read())
                    en_cours[n] = (lancer(n), time.time())
                    continue
            print(f"FOIS | {n} | {' | '.join(map(str, resultats[n]))} | {time.time() - debut:.0f} s", flush=True)
            del en_cours[n]
print("COMPTE | " + ", ".join(f"{k} {sum(1 for r in resultats.values() if r[0] == k)}" for k in ("FINIE", "MORT", "ARRÊT", "?")), flush=True)

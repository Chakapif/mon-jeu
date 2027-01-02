#!/usr/bin/env python3
"""Joué sur nebula. LES TRAITES : toute l'histoire à l'arbalète, partie neuve, sans commande ni aide. Une mort : la traite est perdue
(l'histoire recommence), et une autre partie neuve part aussitôt, dans son propre dossier de données. Chaque traite est comptée, perdue ou non.
usage : traites-serveur.py <commit> <traites au plus> <à la fois> <secondes en tout>"""
import os, re, shutil, signal, subprocess, sys, time

commit, plus, ensemble, duree = sys.argv[1], int(sys.argv[2]), int(sys.argv[3]), int(sys.argv[4])
VUS = re.compile(r"pilote : (étape \S+ \(|quête |MORT|TRAVERS|TOURNE|partie gardée|abri n°|portail|fuite|ERREUR|courses chez|mangé|navire, )|^TRAVERSEE|^MORT|^TOURNE|SCRIPT ERROR")
debut, en_cours, lus, n, finie = time.time(), {}, {}, 0, False
os.makedirs("traites", exist_ok=True)


def fermer(p):
    try:
        os.killpg(p.pid, signal.SIGKILL)
    except ProcessLookupError:
        pass
    p.wait()


def garder():
    subprocess.run(["tar", "cf", "sortie.tar", "traites"], stderr=subprocess.DEVNULL)


while not finie and time.time() - debut < duree and (en_cours or n < plus):
    while len(en_cours) < ensemble and n < plus:
        n += 1
        d = f"traites/{n}"
        os.makedirs(d, exist_ok=True)
        # Un dossier du projet par traite : le pilote range ses parties dans res://alpha_parties.
        proj = f"/tmp/projet-{n}"
        shutil.rmtree(proj, ignore_errors=True)
        os.makedirs(proj)
        for x in os.listdir("."):
            if x not in ("traites", "alpha_parties", "sortie.tar"):
                os.symlink(os.path.abspath(x), f"{proj}/{x}")
        env = dict(os.environ, XDG_DATA_HOME=f"/tmp/donnees-{n}")
        shutil.rmtree(env["XDG_DATA_HOME"], ignore_errors=True)
        os.makedirs(env["XDG_DATA_HOME"])
        p = subprocess.Popen(["godot", "--headless", "--path", proj, "-s", "res://outils/pilote_alpha.gd", "--", "acc=1", "traversee=arbalete",
                              f"commit={commit}", f"essai=traite{n}"], stdout=open(f"{d}/sortie.txt", "wb"), stderr=subprocess.STDOUT,
                             env=env, start_new_session=True)
        en_cours[n], lus[n] = (p, time.time(), proj), [0, time.time()]
        print(f"TRAITE {n} | part | {commit} | partie neuve", flush=True)
        time.sleep(5)
    time.sleep(5)
    for k, (p, t0, proj) in list(en_cours.items()):
        with open(f"traites/{k}/sortie.txt", "rb") as f:
            f.seek(lus[k][0])
            neuf = f.read()
        neuf = neuf[:neuf.rfind(b"\n") + 1]
        if neuf:
            lus[k] = [lus[k][0] + len(neuf), time.time()]
        morte = False
        for l in neuf.decode("utf8", "replace").replace("\0", "").splitlines():
            if VUS.search(l):
                print(f"{k:02d} {l[:240]}", flush=True)
            morte |= "pilote : MORT n° 1 " in l
        if morte:
            time.sleep(3)
        fige = time.time() - lus[k][1] > 1200 or lus[k][0] > 300_000_000
        if morte or fige or p.poll() is not None:
            fermer(p)
            t = open(f"traites/{k}/sortie.txt", errors="replace").read()
            q = re.findall(r"^TRAVERSEE \|[^|]*\|[^|]*\|[^|]*\| *(\S+) *\| *réussie", t, re.M)
            finie = any(x.startswith("18_") for x in q) and not morte
            for x in ("alpha_parties", "alpha_journal.txt", "alpha_table.md"):
                if os.path.exists(f"{proj}/{x}"):
                    shutil.move(f"{proj}/{x}", f"traites/{k}/{x}")
            fin = "TOUTE L'HISTOIRE, SANS MOURIR" if finie else "morte" if morte else "figée" if fige else "arrêtée"
            print(f"FIN DE TRAITE {k} | {commit} | {fin} | quêtes passées : {', '.join(q) or 'aucune'} | {time.time() - t0:.0f} s", flush=True)
            del en_cours[k]
            garder()
for k, (p, t0, proj) in en_cours.items():
    fermer(p)
    for x in ("alpha_parties", "alpha_journal.txt"):
        if os.path.exists(f"{proj}/{x}"):
            shutil.move(f"{proj}/{x}", f"traites/{k}/{x}")
garder()
sys.exit(0 if finie else 1)

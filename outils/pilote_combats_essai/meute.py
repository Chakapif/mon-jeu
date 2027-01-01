#!/usr/bin/env python3
"""meute.py <nom>:<partie.json>:<dernière quête>[:VAR=valeur…] …   plusieurs héros dans un seul essai, chacun son relais.
Chaque héros a ses dossiers (essais-<nom>, relais-<nom>) ; chaque ligne commence par [nom]. Un héros parti quatre
secondes après l'autre. Promettre 4 Go et 2 fils par héros. Rouge si l'un d'eux n'a pas tout fait."""
import os, subprocess, sys, threading, time

fins = {}


def suivre(nom, p):
    for l in p.stdout:
        print(f"[{nom}] {l.rstrip()}", flush=True)
        if "| FINI, TOUTES" in l:
            fins[nom] = True
    p.wait()


fils = []
for mot in sys.argv[1:]:
    nom, partie, derniere, *reste = mot.split(":")
    env = dict(os.environ, NOM=f"-{nom}", **dict(r.split("=", 1) for r in reste))
    p = subprocess.Popen([sys.executable, "outils/pilote_combats_essai/relais.py", partie, derniere, "1"], stdout=subprocess.PIPE, stderr=subprocess.STDOUT, env=env, text=True, errors="replace")
    f = threading.Thread(target=suivre, args=(nom, p))
    f.start()
    fils.append((nom, f))
    time.sleep(4)
for nom, f in fils:
    f.join()
for nom, _ in fils:
    print(f"MEUTE | {nom} | {'VERT' if fins.get(nom) else 'ROUGE'}", flush=True)
sys.exit(0 if all(fins.get(n) for n, _ in fils) else 1)

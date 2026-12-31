#!/usr/bin/env python3
"""lancer_essai.py <quête> [mots pour le pilote…] : l'essai ciblé d'un combat de l'histoire.

1. fabrique la partie au début de la quête (partie_au_debut.gd, « /histoire N », dit en tête) ;
2. le pilote de l'alpha la joue en traversée (héros mortel, aucune aide), jusqu'à la fin de cette
   quête (jusqu_a=N), sans autre commande ;
3. journal et table dans pilote_combats_qNN_journal.txt et pilote_combats_qNN_table.md.
S'arrête de lui-même à la première SCRIPT ERROR, à la première mort du héros, après 180 s sans rien écrire, ou à --duree ;
ferme toujours le Godot qu'il a ouvert (finally, et sur SIGTERM)."""
import os, signal, subprocess, sys, time, selectors

SILENCE_S = 180
n = int(sys.argv[1]); mots = sys.argv[2:]
partie = f"user://pilote_combats_q{n:02d}.json"
copie = f"res://pilote_combats_q{n:02d}.json"  # user:// ne passe pas d'un Godot à l'autre sur le serveur
journal = f"res://pilote_combats_q{n:02d}_journal.txt"
table = f"res://pilote_combats_q{n:02d}_table.md"
enfants = []


def fermer(*_):
    for p in enfants:
        if p.poll() is None:
            try:
                os.killpg(p.pid, signal.SIGTERM)
                p.wait(10)
            except Exception:
                try:
                    os.killpg(p.pid, signal.SIGKILL)
                except Exception:
                    pass
    reste = [p.pid for p in enfants if p.poll() is None]
    print(f"[lancer_essai] fermé ; encore vivants : {reste or 'aucun'}", flush=True)


def jouer(commande, nom):
    print(f"[lancer_essai] {nom} : {' '.join(commande)}", flush=True)
    p = subprocess.Popen(commande, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, start_new_session=True)
    enfants.append(p)
    sel = selectors.DefaultSelector(); sel.register(p.stdout, selectors.EVENT_READ)
    vu = time.time(); tampon = b""
    while True:
        if not sel.select(timeout=5):
            if p.poll() is not None:
                break
            if time.time() - vu > SILENCE_S:
                print(f"[lancer_essai] ARRÊT : {nom} n'a rien écrit depuis {SILENCE_S} s", flush=True)
                fermer(); return 124
            continue
        bloc = os.read(p.stdout.fileno(), 65536)
        if not bloc:
            break
        vu = time.time(); tampon += bloc
        *lignes, tampon = tampon.split(b"\n")
        for l in lignes:
            t = l.decode("utf-8", "replace")
            print(t, flush=True)
            if "SCRIPT ERROR" in t:
                print(f"[lancer_essai] ARRÊT : première SCRIPT ERROR dans {nom}", flush=True)
                fermer(); return 99
            if "pilote : MORT n°" in t:
                # Un essai ciblé : la mort à l'étape visée dit ce qu'il fallait savoir ; la suite
                # (relevé en quête 1) rejouerait toute l'histoire pour rien.
                time.sleep(2)
                print(f"[lancer_essai] ARRÊT : première mort du héros, l'essai ciblé s'arrête là", flush=True)
                fermer(); return 98
    p.wait()
    print(f"[lancer_essai] {nom} : code {p.returncode}", flush=True)
    return p.returncode


signal.signal(signal.SIGTERM, lambda *_: (fermer(), sys.exit(143)))
try:
    print(f"[lancer_essai] ESSAI CIBLÉ, quête {n} : partie FABRIQUÉE par /histoire {n} (outils/pilote_combats_essai/partie_au_debut.gd), "
          f"puis jouée par le pilote en traversée jusqu'à la fin de la quête {n} ; il trouve des pannes, il ne prouve rien.", flush=True)
    code = jouer(["godot", "--headless", "--path", ".", "-s", "res://outils/pilote_combats_essai/partie_au_debut.gd", "--",
                  f"quete={n}", f"partie={partie}", f"copie={copie}"], "fabrication")
    if code == 0:
        code = jouer(["godot", "--headless", "--path", ".", "-s", "res://outils/pilote_alpha.gd", "--", "acc=4", "traversee=arc",
                      f"partie={copie}", f"jusqu_a={n}", f"journal={journal}", f"table={table}", *mots], "pilote")
    sys.exit(code)
finally:
    fermer()

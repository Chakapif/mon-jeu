#!/usr/bin/env python3
"""lectures.py : ce qu'un programme ouvre vraiment dans le projet, pendant qu'il tourne.

  python3 lectures.py --sortie lus.json -- godot --headless --path . --script res://scripts/test_x.gd
(installé dans bin/dans-cage, lancé par jeu-test : la version de la branche essayée n'y est pour rien)

Le programme est lancé tel quel (même sortie, même code de sortie). Pendant ce temps, Linux (inotify, sans droit
particulier) dit chaque fichier et chaque dossier ouvert sous le dossier courant, hors .git et .godot (un modèle importé
s'ouvre par son « .import », qui, lui, est noté). lus.json : {"fichiers": [...], "dossiers": [...], "complet": true}.
« complet » est faux si un événement a pu se perdre (file d'inotify pleine, trop de dossiers à suivre) : alors on ne
s'en sert pas pour sauter un test. Les dossiers créés pendant le lancement sont suivis eux aussi.
"""
import os, sys, json, errno, ctypes, select, struct, threading, subprocess

IN_OPEN, IN_CREATE, IN_ISDIR, IN_Q_OVERFLOW = 0x20, 0x100, 0x40000000, 0x4000
SAUTE = {'.git', '.godot', '__pycache__'}


class Guet:
    def __init__(s, racine):
        s.racine = os.path.abspath(racine); s.libc = ctypes.CDLL(None, use_errno=True)
        s.fd = s.libc.inotify_init1(os.O_NONBLOCK | os.O_CLOEXEC)
        if s.fd < 0: raise OSError(ctypes.get_errno(), 'inotify_init1')
        s.dossiers = {}; s.fichiers = set(); s.ouverts = set(); s.complet = True
        for d, ds, _ in os.walk(s.racine):
            ds[:] = [x for x in ds if x not in SAUTE]
            s.suivre(d)

    def suivre(s, d):
        w = s.libc.inotify_add_watch(s.fd, os.fsencode(d), IN_OPEN | IN_CREATE)
        if w < 0: s.complet = False; return
        s.dossiers[w] = os.path.relpath(d, s.racine)

    def lire(s):
        try: b = os.read(s.fd, 1 << 16)
        except BlockingIOError: return False
        k = 0
        while k < len(b):
            w, m, _, n = struct.unpack_from('iIII', b, k); nom = b[k + 16:k + 16 + n].rstrip(b'\0').decode('utf-8', 'replace'); k += 16 + n
            if m & IN_Q_OVERFLOW: s.complet = False; continue
            d = s.dossiers.get(w)
            if d is None: continue
            p = os.path.normpath(os.path.join(d, nom)) if nom else d
            if m & IN_CREATE:
                if m & IN_ISDIR and nom not in SAUTE: s.suivre(os.path.join(s.racine, p))
                continue
            if m & IN_ISDIR: s.ouverts.add(p)
            else: s.fichiers.add(p)
        return True

    def tout(s):
        while s.lire(): pass


def main(a):
    if '--' not in a or a[:1] != ['--sortie']: print(__doc__); return 2
    sortie = a[1]; cmd = a[a.index('--') + 1:]
    try: g = Guet('.'); g.tout(); g.fichiers.clear(); g.ouverts.clear()   # ce que le guet a ouvert lui-même en se posant
    except OSError:   # pas d'inotify : le programme tourne quand même, et la liste dit qu'elle ne sait rien
        c = subprocess.call(cmd)
        with open(sortie, 'w', encoding='utf-8') as f: json.dump(dict(fichiers=[], dossiers=[], complet=False), f)
        return c
    fin = threading.Event()
    def guetter():
        while not fin.is_set():
            select.select([g.fd], [], [], 0.5); g.tout()
        g.tout()
    t = threading.Thread(target=guetter, daemon=True); t.start()
    try: c = subprocess.call(cmd)
    finally:
        fin.set(); t.join(10)
        with open(sortie, 'w', encoding='utf-8') as f:
            json.dump(dict(fichiers=sorted(g.fichiers), dossiers=sorted(g.ouverts), complet=g.complet,
                           suivis=len(g.dossiers)), f, ensure_ascii=False, indent=0)
    return c


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))

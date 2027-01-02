#!/usr/bin/env python3
"""mesurer_import.py [fois] [mode…] : importe le projet entier, sans .godot au départ, plusieurs fois de suite,
et dit combien d'imports se figent. Un import qui n'écrit aucune ligne pendant FIGE secondes est figé : arrêté, compté.
  modes : « fils » (comme project.godot), « un_fil » (editor/import/use_multiple_threads=false par override.cfg,
  project.godot n'est pas touché). Par défaut : dix de chaque, l'un après l'autre.
Une ligne par import, puis « IMPORT : … » pour chaque mode. Les dernières lignes d'un figé sont gardées dans figes/."""
import os, select, shutil, signal, subprocess, sys, time

FIGE = 120


def un_import(mode, k, effacer=True):
    if effacer: shutil.rmtree('.godot', ignore_errors=True)
    if mode == 'un_fil':
        with open('override.cfg', 'w') as f: f.write('[editor]\n\nimport/use_multiple_threads=false\n')
    elif os.path.exists('override.cfg'): os.unlink('override.cfg')
    t0 = time.time(); dernier = t0; L = []
    p = subprocess.Popen(['godot', '--headless', '--path', '.', '--import'], stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                         stdin=subprocess.DEVNULL, start_new_session=True)
    fige = False
    while True:
        r, _, _ = select.select([p.stdout], [], [], 5)
        if r:
            l = p.stdout.readline()
            if not l: break
            dernier = time.time(); L.append(l.decode('utf-8', 'replace').rstrip()); del L[:-40]
        if time.time() - dernier > FIGE:
            fige = True; os.killpg(p.pid, signal.SIGKILL); break
    code = p.wait(); d = time.time() - t0
    if fige:
        os.makedirs('figes', exist_ok=True)
        with open(f'figes/{mode}-{k}.txt', 'w') as f: f.write('\n'.join(L) + '\n')
    n = sum(1 for _ in os.scandir('.godot/imported')) if os.path.isdir('.godot/imported') else 0
    print(f'{mode:7} {k:2d}  {"FIGÉ" if fige else "fini"}  code {code:4d}  {d:6.0f} s  {n} fichiers importés'
          + (f'  dernière ligne : {L[-1][:160] if L else "aucune"}' if fige else ''), flush=True)
    return fige, d


def ouvrir():
    """Le jeu s'ouvre-t-il, sons compris : sons_charges.gd charge chaque son et la scène principale."""
    r = subprocess.run(['godot', '--headless', '--path', '.', '--script', 'res://outils/serveur/sons_charges.gd'], capture_output=True,
                       text=True, errors='replace', stdin=subprocess.DEVNULL, timeout=600)
    L = [l for l in r.stdout.splitlines() if l.startswith('SONS')] or ['SONS : aucune réponse, code %d' % r.returncode]
    print('  ' + L[-1], flush=True); return r.returncode == 0


def rouvrir(fois):
    """Des imports complets jusqu'au premier figé (fois au plus) ; Godot tué, relancé sans rien effacer : la suite passe-t-elle ?"""
    for k in range(1, fois + 1):
        fige, _ = un_import('fils', k)
        if not fige: continue
        f2, _ = un_import('rouvert', k, effacer=False)
        ok = not f2 and ouvrir()
        print(f'IMPORT : rouvrir suffit {"oui" if ok else "non"}, figés sur {k} ({"la suite passe, le jeu s" + chr(39) + "ouvre, sons compris" if ok else "relancé : " + ("figé encore" if f2 else "le jeu ne s" + chr(39) + "ouvre pas bien")})', flush=True)
        return 0
    print(f'IMPORT : aucun figé sur {fois} ; le jeu après le dernier :', flush=True); ouvrir(); return 0


def main(a):
    if a and a[0] == 'rouvrir': return rouvrir(int(a[1]) if len(a) > 1 else 10)
    fois = int(a[0]) if a and a[0].isdigit() else 10; modes = [x for x in a if not x.isdigit()] or ['fils', 'un_fil']
    R = {}
    for m in modes:
        R[m] = [un_import(m, k + 1) for k in range(fois)]
    if os.path.exists('override.cfg'): os.unlink('override.cfg')
    for m, L in R.items():
        ok = sorted(d for f, d in L if not f)
        print(f'IMPORT : {m}, {sum(f for f, _ in L)} figé(s) sur {len(L)} ; finis en '
              + (f'{ok[0]:.0f} à {ok[-1]:.0f} s, médiane {ok[len(ok) // 2]:.0f} s' if ok else 'aucun'))
    return 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))

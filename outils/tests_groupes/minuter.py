#!/usr/bin/env python3
"""minuter.py scripts/test_x.gd [arguments du test…] : joue un test comme jeu-test, chaque ligne précédée de ses
secondes depuis le départ ; à la fin, une ligne par partie (« === nom === », « -- nom -- ») : durée, [OK], [ECHEC].
Sert à couper un long test en morceaux de moins de cinq minutes, et à compter ses vérifications avant et après."""
import re, subprocess, sys, time

PARTIE = re.compile(r'^\s*(?:===|--)\s*(.+?)\s*(?:===|--)\s*$')


def main(a):
    if not a: print(__doc__); return 2
    f = a[0]; t = open(f, encoding='utf-8').read()
    m = re.search(r'^##.*godot .*--fixed-fps +([0-9]+)', t, re.M)
    c = ['godot-tour', '--headless', *(['--fixed-fps', m[1]] if m else []), '--path', '.', '--script', 'res://' + f, *(['--', *a[1:]] if a[1:] else [])]
    t0 = time.time(); P = [['(début)', t0, 0, 0]]; erreurs = 0
    p = subprocess.Popen(c, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, errors='replace')
    for l in p.stdout:
        d = time.time() - t0; print(f'[{d:7.1f}] {l}', end='', flush=True); x = PARTIE.match(l)
        if x and not x[1].lower().startswith(('terminé', 'tout est')) and 'échec' not in x[1]: P.append([x[1], time.time(), 0, 0])
        if '[OK]' in l: P[-1][2] += 1
        if '[ECHEC]' in l or '[ÉCHEC]' in l: P[-1][3] += 1
        if 'SCRIPT ERROR:' in l or 'Invalid call' in l: erreurs += 1
    code = p.wait(); fin = time.time()
    print(f'\nMINUTÉ {f} {" ".join(a[1:])} : code {code}, {fin - t0:.0f} s, {sum(x[2] for x in P)} [OK], {sum(x[3] for x in P)} rouge(s), {erreurs} erreur(s) de script')
    for i, (n, d, ok, ko) in enumerate(P):
        print(f'MINUTÉ  {(P[i + 1][1] if i + 1 < len(P) else fin) - d:7.1f} s  {ok:4d} ok  {ko:3d} échec  {n}')
    return code


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))

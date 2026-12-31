#!/usr/bin/env python3
"""coeurs.py : combien de cœurs une partie seule occupe vraiment, et lesquels de ses fils travaillent.

  python3 -I outils/fluidite/coeurs.py <siege|cour|lande> [secondes] [godot]

Lance partie.gd sans fenêtre, à la vraie vitesse du jeu (60 images par seconde au plus), et lit dans /proc le temps de calcul
de chaque fil entre « DEBUT » et « FIN ». 1,00 = un cœur occupé sans arrêt. Rien de la carte graphique : sans fenêtre, le
dessin n'est pas compté. Linux seulement.
"""
import os, subprocess, sys, time

TIC = os.sysconf("SC_CLK_TCK")


def fils(pid):
    """{numéro du fil: (nom, secondes de calcul)}"""
    vus = {}
    for t in os.listdir(f"/proc/{pid}/task"):
        try:
            with open(f"/proc/{pid}/task/{t}/stat") as f:
                s = f.read()
        except OSError:
            continue  # le fil vient de finir
        nom, reste = s[s.index("(") + 1:s.rindex(")")], s[s.rindex(")") + 2:].split()
        vus[t] = (nom, (int(reste[11]) + int(reste[12])) / TIC)
    return vus


def main():
    if len(sys.argv) < 2:
        sys.exit(__doc__)
    endroit, secondes, godot = sys.argv[1], sys.argv[2] if len(sys.argv) > 2 else "20", sys.argv[3] if len(sys.argv) > 3 else "godot"
    p = subprocess.Popen([godot, "--headless", "--max-fps", "60", "--path", ".", "-s", "res://outils/fluidite/partie.gd", "--", endroit, secondes],
                         stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, errors="replace")
    vrai = p.pid
    debut = fin = None
    for ligne in p.stdout:
        if ligne.startswith(("RES", "MOTEUR", "SCRIPT ERROR", "partie.gd")):
            print(ligne.rstrip(), flush=True)
        if ligne.startswith("DEBUT"):
            enfants = subprocess.run(["pgrep", "-P", str(p.pid)], capture_output=True, text=True).stdout.split()
            candidats = [p.pid] + [int(e) for e in enfants]  # « godot » peut être un petit script qui lance le vrai
            vrai = max(candidats, key=lambda q: sum(s for _, s in fils(q).values()))
            debut = (time.monotonic(), fils(vrai))
        elif ligne.startswith("FIN"):
            fin = (time.monotonic(), fils(vrai))
    p.wait()
    if not debut or not fin:
        sys.exit("COEURS : la partie n'est pas allée au bout")
    duree = fin[0] - debut[0]
    parts = sorted(((s - debut[1].get(t, (n, 0))[1]) / duree, n, t) for t, (n, s) in fin[1].items())[::-1]
    print(f"COEURS {endroit} : {sum(x for x, _, _ in parts):.2f} cœurs occupés en moyenne pendant {duree:.0f} s, "
          f"dont {next((x for x, _, t in parts if int(t) == vrai), 0):.2f} par le fil principal ; {len(parts)} fils, {os.cpu_count()} cœurs dans la machine")
    for part, nom, t in parts[:12]:
        if part >= 0.005:
            print(f"  {part:.2f}  {nom}{' (principal)' if int(t) == vrai else ''}")
    sys.exit(p.returncode)


if __name__ == "__main__":
    main()

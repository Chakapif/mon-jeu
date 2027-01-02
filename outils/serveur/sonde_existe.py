#!/usr/bin/env python3
"""Dans la cage : lance sonde_existe.gd sous lectures.py et dit si les trois chemins demandés sont dans lus.json."""
import json, os, subprocess, sys
L = 'outils/serveur/cote-serveur/dans-cage/lectures.py'
subprocess.run(['python3', '-I', L, '--sortie', '/tmp/lus-sonde.json', '--', 'godot-tour', '--headless', '--path', '.',
                '--script', 'res://outils/serveur/sonde_existe.gd'], check=False)
lus = json.load(open('/tmp/lus-sonde.json'))
vus = [p for p in ('outils/serveur/test_empreintes.py', 'outils/serveur/cote-serveur/jeu.py', 'outils/serveur/envoyeur')
       if p in lus['fichiers'] or p in lus.get('dossiers', [])]
print(f"lus : {len(lus['fichiers'])} fichiers, {len(lus.get('dossiers', []))} dossiers, complet {lus.get('complet')} ; "
      f"chemins seulement demandés et vus par inotify : {vus or 'aucun'}")
sys.exit(0 if not vus else 1)

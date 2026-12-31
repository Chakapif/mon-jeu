#!/bin/bash
# Sur le serveur : prépare les sons de choix.json et les range dans sons.tar.
set -e
python3 outils/sons/preparer.py outils/sons/choix.json sortie "$@"
tar -C sortie -cf sons.tar . && ls -l sons.tar

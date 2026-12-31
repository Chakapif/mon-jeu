#!/bin/sh
# fin_de_tour.sh — À ajouter au contrôle de fin de tour d'un agent du serveur (celui qui dit
# « ta branche a du travail qui n'est pas sur GitHub »). Dans la copie de l'agent : ce que sa
# branche apporte de neuf (mondes, lieux, boss, sorts, objets…) a-t-il sa ligne ?
#   sh outils/inventaire_release/fin_de_tour.sh
# Une minute au plus ; en panne, il prévient et laisse passer (toujours code 0).
cd "$(dirname "$0")/../.." || exit 0
sortie=$(timeout 60 python3 -I outils/inventaire_release/verifier.py --contenu 2>&1)
code=$?
case $code in
	0) echo "inventaire : tout ce que ta branche apporte a sa ligne." ;;
	1) echo "inventaire : ce que ta branche apporte n'est pas dans outils/inventaire_release/inventaire.json :"
	   echo "$sortie" | grep -E "^(SANS LIGNE|DISPARU)" ;;
	*) echo "inventaire : vérificateur en panne ou trop lent (code $code), rien n'est bloqué." ;;
esac
exit 0

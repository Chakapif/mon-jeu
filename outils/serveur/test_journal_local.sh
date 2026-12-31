#!/usr/bin/env bash
# test_journal_local.sh : l'ordre des lignes de journal-local quand le jour, le mois ou l'année change.
# Sans connexion ni attente. Code 1 si un cas est faux.
eval "$(sed -n '/^dans_l_ordre()/,/^}/p' "$(dirname "$(readlink -f "$0")")/journal-local")"
rate=0
# verifier <mois du poste> <quoi> <attendu> <lignes...>
verifier() {
	local mois=$1 quoi=$2 attendu=$3 lu; shift 3
	date() { echo "$mois"; }
	lu=$(printf '%s\n' "$@" | dans_l_ordre | cut -c16- | paste -sd' ')
	unset -f date
	if [ "$lu" = "$attendu" ]; then echo "OK    $quoi"; else echo "RATÉ  $quoi : « $lu » au lieu de « $attendu »"; rate=1; fi
}
verifier 01 "nouvel an, et une ligne en double" "a b c" "31/12 23:58:32 a" "01/01 00:00:05 b" "31/12 23:58:32 a" "01/01 00:41:00 c"
verifier 12 "le serveur a changé d'année, pas encore le poste" "a b" "01/01 00:00:01 b" "31/12 23:59:59 a"
verifier 02 "changement de mois" "a b" "01/02 00:00:01 b" "31/01 23:59:00 a"
verifier 06 "plusieurs jours du même mois" "a b c" "12/06 09:00:00 c" "02/06 10:00:00 a" "03/06 09:00:00 b"
verifier 06 "même seconde : l'ordre du serveur" "partie finie" "12/06 09:00:00 partie" "12/06 09:00:00 finie"
exit $rate

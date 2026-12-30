#!/usr/bin/env bash
# Démarre le serveur MCP du jeu ; prépare d'abord son environnement Python s'il manque.
#
#   outils/porte_mcp/lancer.sh [options de serveur.py]
#   outils/porte_mcp/lancer.sh --preparer               prépare l'environnement, ne démarre rien
#
# Claude Code le lance tout seul (.mcp.json, à la racine du dépôt). L'environnement est dans
# ~/.venvs/porte-mcp, refait quand requirements.txt change ; son journal est à côté.
# La sortie standard est réservée au protocole : tout le reste va dans l'erreur standard.
set -euo pipefail
ici=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
venv=$HOME/.venvs/porte-mcp
journal=$venv.log

pret() { [ -x "$venv/bin/python" ] && cmp -s "$ici/requirements.txt" "$venv/installe.txt"; }

preparer() {
	if command -v flock > /dev/null; then flock 9; fi # deux lancements à la fois : un seul prépare
	if pret; then return; fi
	if python3 -c 'import ensurepip' 2> /dev/null; then
		python3 -m venv --clear "$venv"
	elif command -v virtualenv > /dev/null; then # Debian et Ubuntu sans le paquet python3-venv
		virtualenv --quiet --clear --python python3 "$venv"
	else
		echo "Il manque de quoi créer un environnement Python : installe le paquet python3-venv, ou virtualenv."
		return 1
	fi
	"$venv/bin/python" -I -m pip install --quiet --no-input --disable-pip-version-check -r "$ici/requirements.txt"
	cp "$ici/requirements.txt" "$venv/installe.txt"
}

if ! pret; then
	mkdir -p "$(dirname "$venv")"
	echo "porte_mcp : première installation dans $venv, une minute environ" >&2
	# À part, sourde aux signaux : si Claude Code se lasse d'attendre, elle finit quand même.
	(trap '' HUP INT TERM; set -e; preparer) < /dev/null > "$journal" 2>&1 9> "$venv.verrou" &
	if ! wait $!; then
		tail -n 20 "$journal" >&2
		exit 1
	fi
fi
if [ "${1:-}" = --preparer ]; then
	echo "porte_mcp : environnement prêt dans $venv" >&2
	exit
fi
exec "$venv/bin/python" "$ici/serveur.py" "$@"

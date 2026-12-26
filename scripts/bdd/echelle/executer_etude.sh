#!/bin/bash
# Rejoue l'étude d'échelle : pour chaque taille N donnée, génère le jeu de
# données dans les trois formats puis mesure chaque approche (6 exécutions
# --headless, la première systématiquement écartée — piège connu de ce
# projet : le premier lancement de Godot après une modification de fichiers
# reconstruit le cache .godot et est anormalement lent).
#
# Usage :
#   GODOT=/chemin/vers/Godot_v4.8-stable_linux.x86_64 ./executer_etude.sh [N...]
#   (par défaut : 1000 10000 100000 1000000)
#
# Préalable : ./telecharger_sqlite.sh (une fois) pour installer l'extension
# godot-sqlite dans bench/addons/ (non commitée, voir ce script).
#
# Résultat : resultats/<approche>_n<N>.jsonl (une ligne JSON par exécution).
set -euo pipefail

ICI="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BENCH="$ICI/bench"
RESULTATS="$ICI/resultats"
GODOT="${GODOT:?Définir GODOT=chemin/vers/le/binaire Godot --headless}"

if [ "$#" -eq 0 ]; then
    ECHELLES=(1000 10000 100000 1000000)
else
    ECHELLES=("$@")
fi

mkdir -p "$RESULTATS"

run_one() {
    local script_name="$1"; shift
    local out_file="$1"; shift
    "$GODOT" --headless --path "$BENCH" --script "res://${script_name}" -- "$@" \
        < /dev/null 2>/dev/null | grep "^RESULT_JSON:" | sed 's/^RESULT_JSON://' >> "$out_file"
}

# Chauffe le cache .godot une bonne fois pour toutes (sans quoi la toute
# première exécution de la boucle ci-dessous absorberait seule tout ce coût).
# --editor --quit force la passe d'import (scan, classes globales, GDExtensions) ;
# --quit seul ne la déclenche pas et laisse échouer la détection de la classe SQLite.
echo "Préchauffage du cache .godot (une fois)..."
"$GODOT" --headless --path "$BENCH" --editor --quit < /dev/null > /dev/null 2>&1 || true

for n in "${ECHELLES[@]}"; do
    sous_dossier="n${n}"
    dossier_n="$BENCH/data/${sous_dossier}"
    echo "=== N=${n} : génération des données ==="
    mkdir -p "$dossier_n"
    python3 "$ICI/generer_donnees.py" "$n" "$dossier_n"

    if [[ " ${APPROCHES:-tres} " == *" tres "* ]]; then
    t0=$(date +%s)
    "$GODOT" --headless --path "$BENCH" --script res://gen_tres.gd -- "$sous_dossier" \
        < /dev/null > "$RESULTATS/gen_tres_n${n}.log" 2>&1
    t1=$(date +%s)
    echo "  .tres généré en $((t1 - t0))s"
    fi

    for approche in ${APPROCHES:-dict binaire tres sqlite}; do
        out="$RESULTATS/${approche}_n${n}.jsonl"
        : > "$out"
        if [ "$approche" = binaire ]; then
            # passe de conversion JSON -> binaire, hors mesure
            rm -rf "$dossier_n/bin"
            "$GODOT" --headless --path "$BENCH" --script res://bench_binaire.gd -- "$sous_dossier" "$n" \
                < /dev/null > /dev/null 2>&1
        fi
        echo "  -- ${approche} (6 exécutions, 1ère écartée) --"
        for i in 1 2 3 4 5 6; do
            run_one "bench_${approche}.gd" "$out" "$sous_dossier" "$n"
        done
        nb=$(wc -l < "$out")
        echo "     ${nb} lignes de résultat"
    done
done

echo "Terminé. Résultats bruts dans $RESULTATS/*.jsonl"
echo "Prochaine étape : python3 $ICI/analyser_resultats.py"

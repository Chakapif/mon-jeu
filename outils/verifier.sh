#!/usr/bin/env bash
# =============================================================================
# outils/verifier.sh — la seule commande a lancer pour savoir si le projet
# est en bon etat.
#
# Usage :
#   outils/verifier.sh [--paralleles N]
#
# N Godot tournent en meme temps pour les controles 4 a 6. Sans l'option : 3 si
# GODOT_BIN est le lanceur godot-tour (il surveille la memoire et fait attendre
# les suivants), sinon 1, l'un apres l'autre. Le bilan s'affiche dans le meme
# ordre quel que soit N.
#
# Elle enchaine 6 controles et s'arrete avec un code de sortie non nul des
# qu'un controle echoue :
#   1. Import du projet par Godot (erreurs/avertissements comptes)
#   2. Chargement de la scene principale (ecran d'accueil) et des deux cartes
#   3. Demarrage reel de chacune pendant quelques centaines d'images
#   4. Tous les fichiers de test "test_*.gd" trouves dans le depot
#   5. Verification de syntaxe de tous les .gd du projet
#   6. Invariants geometriques du monde (outils/verifier_monde.gd)
#
# Voir outils/README_verification.md pour le detail de chaque controle et
# comment en ajouter un.
#
# Variables d'environnement optionnelles :
#   GODOT_BIN=/chemin/vers/godot  -> force le binaire Godot a utiliser.
#   VERIF_DELAI=600               -> limite de temps, en secondes, de CHAQUE
#                                    lancement de Godot (machine lente : monter).
#   VERIF_JOURNAUX=dossier        -> y garde les journaux, meme si tout est vert,
#                                    avec un resume.txt (commit, etat de la copie).
#   VERIF_DUREES=fichier          -> lignes "secondes ./chemin/du/test.gd" : les
#                                    tests les plus longs partent en premier.
#   XDG_DATA_HOME=dossier         -> donnees (user://) communes a tous les tests,
#                                    lances alors l'un apres l'autre. Sans elle,
#                                    chaque test a les siennes, vides.
# =============================================================================

set -uo pipefail

usage() { echo "Usage : outils/verifier.sh [--paralleles N]  (N >= 1)" >&2; exit 2; }

PARALLELES=""
while [[ $# -gt 0 ]]; do
	case "$1" in
	--paralleles) [[ $# -ge 2 ]] || usage; PARALLELES="$2"; shift 2 ;;
	--paralleles=*) PARALLELES="${1#*=}"; shift ;;
	*) usage ;;
	esac
	[[ "$PARALLELES" =~ ^[1-9][0-9]*$ ]] || usage
done

# --- Localisation --------------------------------------------------------

OUTILS_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
RACINE="$(cd "$OUTILS_DIR/.." && pwd)"
cd "$RACINE" || exit 1

DEBUT_GLOBAL=$SECONDS
NB_CONTROLES=0
NB_ECHECS=0
DETAILS_ECHECS=()

# --- Petits outils d'affichage --------------------------------------------

# Enleve les codes couleur ANSI que Godot ecrit dans ses logs, pour que nos
# grep/affichages restent lisibles.
sans_ansi() {
	sed -E 's/\x1b\[[0-9;]*m//g'
}

ligne_controle() {
	# $1 = numero, $2 = total, $3 = intitule -> affiche l'entete avant de lancer
	printf "[%s/%s] %-55s" "$1" "$2" "$3"
}

verdict() {
	# $1 = "OK" ou "ECHEC", $2 = details courts
	if [[ "$1" == "OK" ]]; then
		printf "OK    (%s)\n" "$2"
	else
		printf "ECHEC (%s)\n" "$2"
	fi
}

enregistrer_resultat() {
	# $1 = ok (0/1 au sens shell, 0 = succes), $2 = intitule pour le resume en cas d'echec
	NB_CONTROLES=$((NB_CONTROLES + 1))
	if [[ "$1" -ne 0 ]]; then
		NB_ECHECS=$((NB_ECHECS + 1))
		DETAILS_ECHECS+=("$2")
	fi
}

# --- Localisation de Godot --------------------------------------------------

trouver_godot() {
	if [[ -n "${GODOT_BIN:-}" ]]; then
		if [[ -x "$GODOT_BIN" ]]; then
			echo "$GODOT_BIN"
			return 0
		fi
		echo "ERREUR : GODOT_BIN='$GODOT_BIN' n'est pas un executable valide." >&2
		return 1
	fi
	for nom in godot4 godot Godot godot4.8 "Godot_v4.8-stable_linux.x86_64"; do
		if command -v "$nom" >/dev/null 2>&1; then
			command -v "$nom"
			return 0
		fi
	done
	cat >&2 <<'EOF'
ERREUR : impossible de trouver Godot.

Ce script a besoin d'un Godot 4.8 executable. Deux solutions :
  - installe Godot 4.8 et assure-toi que la commande "godot" est dans le PATH ;
  - ou indique le chemin exact avec la variable d'environnement GODOT_BIN :
      GODOT_BIN=/chemin/vers/Godot_v4.8-stable_linux.x86_64 outils/verifier.sh
EOF
	return 1
}

GODOT="$(trouver_godot)" || exit 1

# --- Lancement de Godot : toujours avec une limite de temps ------------------

# Large expres : un test normal prend au plus quelques minutes, meme sur une
# machine tres chargee. Elle ne sert qu'a couper ce qui ne finirait jamais (un
# script en erreur avant son quit(), par exemple).
DELAI="${VERIF_DELAI:-600}"
if ! [[ "$DELAI" =~ ^[1-9][0-9]*$ ]]; then
	echo "ERREUR : VERIF_DELAI='$DELAI' doit etre un nombre entier de secondes." >&2
	exit 1
fi
if ! command -v timeout >/dev/null 2>&1; then
	echo "ERREUR : la commande 'timeout' (coreutils) est introuvable." >&2
	exit 1
fi

# godot-tour tient lui-meme la limite : l'attente de son tour n'y compte pas.
# --foreground : Ctrl-C continue d'arreter Godot.
if [[ "$(basename "$GODOT")" == godot-tour ]]; then
	GODOT_LIMITE=(env GODOT_DUREE_MAX="$DELAI" GODOT_ATTENTE_MAX="${GODOT_ATTENTE_MAX:-3600}" "$GODOT")
	PARALLELES="${PARALLELES:-3}"
	CODE_ATTENTE=75
else
	GODOT_LIMITE=(timeout --foreground --kill-after=10 "$DELAI" "$GODOT")
	PARALLELES="${PARALLELES:-1}"
	CODE_ATTENTE=""
fi
if [[ -n "${XDG_DATA_HOME:-}" && $PARALLELES -gt 1 ]]; then
	echo "XDG_DATA_HOME est defini : donnees communes, donc un seul test a la fois." >&2
	PARALLELES=1
fi

# $1 = code de sortie de Godot, $2 = duree en secondes. 124 : arrete par
# timeout ; 137 : il a fallu le tuer (ou un kill exterieur, avant le delai).
delai_depasse() {
	[[ $1 -eq 124 || ($1 -eq 137 && $2 -ge $DELAI) ]]
}

raison_code() {
	if delai_depasse "$1" "$2"; then
		echo "limite de temps de ${DELAI}s depassee"
	elif [[ "$1" == "$CODE_ATTENTE" ]]; then
		echo "jamais lance : trop d'attente dans godot-tour"
	else
		echo "code=$1"
	fi
}

# --- Journaux ---------------------------------------------------------------

# Supprimes seulement si tout est vert : apres un echec (ou une interruption),
# les chemins affiches doivent encore pouvoir s'ouvrir. Avec VERIF_JOURNAUX, ils
# sont toujours gardes.
etat_copie() {
	git rev-parse HEAD 'HEAD^{tree}' 2>/dev/null
	git status --porcelain 2>/dev/null
}
if [[ -n "${VERIF_JOURNAUX:-}" ]]; then
	mkdir -p "$VERIF_JOURNAUX" || exit 1
	DOSSIER_TMP="$(mktemp -d "$(cd "$VERIF_JOURNAUX" && pwd)/$(date +%Y%m%d-%H%M%S)-XXXX")" || exit 1
	COPIE_DEBUT="$(etat_copie)"
else
	DOSSIER_TMP="$(mktemp -d)"
fi

# Une passe verte sur une copie propre du debut a la fin prouve que ce commit
# (et tout commit qui a le meme arbre) est bon.
ecrire_resume() {
	local copie="propre"
	[[ "$(wc -l <<<"$COPIE_DEBUT")" -eq 2 && "$(etat_copie)" == "$COPIE_DEBUT" ]] ||
		copie="MODIFIEE ou hors de git (ne prouve rien pour ce commit)"
	{
		if [[ $1 -eq 0 ]]; then echo "resultat : VERT"; else echo "resultat : ECHEC ou interruption (code $1)"; fi
		echo "commit : $(sed -n 1p <<<"$COPIE_DEBUT")"
		echo "arbre : $(sed -n 2p <<<"$COPIE_DEBUT")"
		echo "copie : $copie"
		echo "duree : $((SECONDS - DEBUT_GLOBAL))s, $PARALLELES a la fois"
	} >"$DOSSIER_TMP/resume.txt"
}

nettoyer() {
	local code=$?
	[[ -z "${VERIF_JOURNAUX:-}" ]] || ecrire_resume "$code"
	if [[ $code -eq 0 && -z "${VERIF_JOURNAUX:-}" ]]; then
		rm -rf "$DOSSIER_TMP"
	else
		echo "Journaux conserves dans : $DOSSIER_TMP"
	fi
}
trap nettoyer EXIT

# --- Plusieurs Godot a la fois (controles 4 a 6) -----------------------------
# Chaque travail ecrit son journal, puis "code duree" dans <journal>.fin. Les
# lancer (avancer) et les lire (attendre) sont separes : l'ordre du bilan ne
# depend pas de l'ordre de fin.
TRAVAUX=()  # journaux, dans l'ordre de lancement
SUIVANT=0   # le prochain a lancer
declare -A ARGS_TRAVAIL=() PID=()

# Le chemin entier : deux fichiers de meme nom ne partagent pas leur journal.
journal() { local f="${2#./}"; echo "$DOSSIER_TMP/$1${f//\//_}.log"; }

# $1 = journal, puis les arguments de Godot (un par ligne : aucun n'en contient).
ajouter() {
	[[ -z "${ARGS_TRAVAIL[$1]:-}" ]] || { echo "ERREUR : deux lancements pour le journal $1" >&2; exit 1; }
	TRAVAUX+=("$1")
	ARGS_TRAVAIL["$1"]="$(printf '%s\n' "${@:2}")"
}

# Chaque travail a son propre user:// : deux tests en meme temps ne doivent pas
# lire la sauvegarde l'un de l'autre, ni celle du joueur.
executer() {
	local log="$1" donnees="" args debut=$SECONDS enfant code
	mapfile -t args <<<"${ARGS_TRAVAIL[$log]}"
	if [[ -z "${XDG_DATA_HOME:-}" ]]; then
		donnees="$log.donnees"
		mkdir -p "$donnees"
		export XDG_DATA_HOME="$donnees"
	fi
	"${GODOT_LIMITE[@]}" "${args[@]}" >"$log" 2>&1 </dev/null &
	enfant=$!
	trap 'kill "$enfant" 2>/dev/null' TERM
	wait "$enfant"
	code=$?
	[[ -z "$donnees" || $code -ne 0 ]] || rm -rf "$donnees"
	echo "$code $((SECONDS - debut))" >"$log.fin"
}

# Oublie les travaux finis, puis en lance tant qu'il reste de la place.
avancer() {
	local log
	for log in "${!PID[@]}"; do
		if ! kill -0 "${PID[$log]}" 2>/dev/null; then
			# Tue de l'exterieur : un echec, pas une attente sans fin.
			[[ -s "$log.fin" ]] || echo "1 0" >"$log.fin"
			unset "PID[$log]"
		fi
	done
	while [[ $SUIVANT -lt ${#TRAVAUX[@]} && ${#PID[@]} -lt $PARALLELES ]]; do
		log="${TRAVAUX[$SUIVANT]}"
		executer "$log" &
		PID["$log"]=$!
		SUIVANT=$((SUIVANT + 1))
	done
}

# Attend la fin du travail $1, puis donne CODE et DUREE.
attendre() {
	avancer
	while [[ ! -s "$1.fin" ]]; do
		wait -n 2>/dev/null  # la fin de n'importe lequel
		avancer
	done
	read -r CODE DUREE <"$1.fin"
}

interrompre() {
	kill "${PID[@]}" 2>/dev/null
	wait
	exit 130
}
trap interrompre INT TERM

# --- Scene principale, lue depuis project.godot (jamais modifie) -----------

SCENE_PRINCIPALE="$(grep -oE 'run/main_scene="res://[^"]+"' project.godot | sed -E 's/.*="(res:\/\/[^"]+)"/\1/')"
if [[ -z "$SCENE_PRINCIPALE" ]]; then
	SCENE_PRINCIPALE="res://scenes/main.tscn"
fi

echo "============================================================"
echo " VERIFICATION DU PROJET — mon-jeu"
echo "============================================================"
echo "Godot utilise : $GODOT"
echo "Scene principale : $SCENE_PRINCIPALE"
echo ""

TOTAL_CONTROLES=6

# =============================================================================
# 1. Import du projet
# =============================================================================
ligne_controle 1 "$TOTAL_CONTROLES" "Import du projet"
DEBUT=$SECONDS
LOG_IMPORT="$DOSSIER_TMP/import.log"
"${GODOT_LIMITE[@]}" --headless --path "$RACINE" --import >"$LOG_IMPORT" 2>&1
CODE_IMPORT=$?
sans_ansi <"$LOG_IMPORT" >"$LOG_IMPORT.clean"
NB_ERREURS_IMPORT=$(grep -cE "ERROR:|SCRIPT ERROR:" "$LOG_IMPORT.clean" || true)
NB_AVERT_IMPORT=$(grep -cE "WARNING:" "$LOG_IMPORT.clean" || true)
DUREE=$((SECONDS - DEBUT))
if [[ $CODE_IMPORT -eq 0 && $NB_ERREURS_IMPORT -eq 0 ]]; then
	verdict OK "${DUREE}s, ${NB_ERREURS_IMPORT} erreur(s), ${NB_AVERT_IMPORT} avertissement(s)"
	enregistrer_resultat 0 ""
else
	verdict ECHEC "${DUREE}s, ${NB_ERREURS_IMPORT} erreur(s), ${NB_AVERT_IMPORT} avertissement(s), $(raison_code "$CODE_IMPORT" "$DUREE")"
	echo "      -> log complet : $LOG_IMPORT"
	grep -E "ERROR:|SCRIPT ERROR:" "$LOG_IMPORT.clean" | sed 's/^/      -> /' | head -10
	enregistrer_resultat 1 "Import du projet (voir $LOG_IMPORT)"
fi

# =============================================================================
# 2. Chargement de la scene principale et des deux cartes
# =============================================================================
# La scene principale est l'ecran d'accueil : les cartes sont a controler a part.
SCENES=("$SCENE_PRINCIPALE")
for s in res://scenes/main.tscn res://scenes/essai.tscn; do
	[[ "$s" != "$SCENE_PRINCIPALE" && -f "${s#res://}" ]] && SCENES+=("$s")
done

ligne_controle 2 "$TOTAL_CONTROLES" "Chargement des scenes"
DEBUT=$SECONDS
LOG_SCENE="$DOSSIER_TMP/scene.log"
CODE_SCENE=0
: >"$LOG_SCENE"
for s in "${SCENES[@]}"; do
	SCENE_PRINCIPALE="$s" "${GODOT_LIMITE[@]}" --headless --path "$RACINE" --script res://outils/verif_chargement_scene.gd >>"$LOG_SCENE" 2>&1 || CODE_SCENE=$?
done
DUREE=$((SECONDS - DEBUT))
if [[ $CODE_SCENE -eq 0 ]] && ! grep -q "SCRIPT ERROR:" "$LOG_SCENE"; then
	verdict OK "${DUREE}s, ${#SCENES[@]} scene(s)"
	enregistrer_resultat 0 ""
else
	verdict ECHEC "${DUREE}s, $(raison_code "$CODE_SCENE" "$DUREE")"
	sans_ansi <"$LOG_SCENE" | sed 's/^/      -> /'
	enregistrer_resultat 1 "Chargement des scenes (voir $LOG_SCENE)"
fi

# =============================================================================
# 3. Demarrage reel du jeu pendant quelques centaines d'images
# =============================================================================
NB_IMAGES=300
ligne_controle 3 "$TOTAL_CONTROLES" "Demarrage du jeu (${NB_IMAGES} images par scene)"
DEBUT=$SECONDS
LOG_JEU="$DOSSIER_TMP/jeu.log"
CODE_JEU=0
: >"$LOG_JEU"
for s in "${SCENES[@]}"; do
	echo "== $s" >>"$LOG_JEU"
	"${GODOT_LIMITE[@]}" --headless --path "$RACINE" --quit-after "$NB_IMAGES" "$s" >>"$LOG_JEU" 2>&1 || CODE_JEU=$?
done
sans_ansi <"$LOG_JEU" >"$LOG_JEU.clean"
NB_ERREURS_JEU=$(grep -cE "ERROR:|SCRIPT ERROR:" "$LOG_JEU.clean" || true)
DUREE=$((SECONDS - DEBUT))
if [[ $CODE_JEU -eq 0 && $NB_ERREURS_JEU -eq 0 ]]; then
	verdict OK "${DUREE}s, 0 erreur de script"
	enregistrer_resultat 0 ""
else
	verdict ECHEC "${DUREE}s, ${NB_ERREURS_JEU} erreur(s) de script, $(raison_code "$CODE_JEU" "$DUREE")"
	grep -E "^== |ERROR:|SCRIPT ERROR:" "$LOG_JEU.clean" | sed 's/^/      -> /' | head -20
	enregistrer_resultat 1 "Demarrage du jeu (voir $LOG_JEU)"
fi

# =============================================================================
# Preparation des controles 4 a 6
# =============================================================================
# N'importe quel fichier "test_*.gd", ou qu'il soit dans le depot (hors
# .git, .godot et tout autre dossier cache), est considere comme un test et
# execute. Rien a modifier ici pour en ajouter : il suffit de fusionner la
# branche qui l'apporte.
#
# On cherche depuis "." (le script a deja fait "cd $RACINE" plus haut), pour
# que l'exclusion "*/.*" ne porte que sur les segments caches a l'interieur
# du depot. Chercher depuis "$RACINE" en absolu serait dangereux : si le
# depot lui-meme est checkout sous un chemin contenant un segment cache
# (ex. un worktree Claude Code dans .claude/worktrees/...), ce meme motif
# exclurait alors tout le projet. L'exclusion "*/.*" couvre d'un coup .git/,
# .godot/, et tout dossier de travail isole comme .claude/worktrees/, qui
# contient des copies entieres du depot declarant les memes class_name et
# faisait auparavant croire a des conflits de classes qui n'existent pas
# dans le vrai projet.
mapfile -t FICHIERS_TEST < <(find . -type f -name "test_*.gd" \
	-not -path "*/.*" | sort)
# Meme logique d'exclusion pour la verification de syntaxe.
mapfile -t FICHIERS_GD < <(find . -type f -name "*.gd" \
	-not -path "*/.*" | sort)
LOG_MONDE="$DOSSIER_TMP/monde.log"

# Les tests les plus longs d'abord si VERIF_DUREES les donne, sinon dans l'ordre.
while read -r _ f; do
	[[ -n "$f" ]] || continue
	# Le pas de temps fixe que demande la ligne "## ... godot ... --fixed-fps 60"
	# de l'en-tete : sans lui, une machine chargee fausse le test.
	images="$(sed -nE 's/^##.*godot .*--fixed-fps +([0-9]+).*/\1/p' "$f" | head -n 1)"
	ajouter "$(journal "" "$f")" --headless ${images:+--fixed-fps "$images"} --path "$RACINE" --script "res://${f#./}"
done < <(printf '%s\n' "${FICHIERS_TEST[@]}" |
	awk -v durees="${VERIF_DUREES:-/dev/null}" '
		BEGIN { while ((getline ligne < durees) > 0) { split(ligne, c, " "); t[c[2]] = c[1] } }
		{ print t[$0] + 0, $0 }' | sort -s -k1,1nr)
for f in "${FICHIERS_GD[@]}"; do
	ajouter "$(journal syntaxe_ "$f")" --headless --path "$RACINE" --check-only --script "res://${f#./}"
done
ajouter "$LOG_MONDE" --headless --path "$RACINE" --script res://outils/verifier_monde.gd

# =============================================================================
# 4. Tests automatiques decouverts par convention de nommage (test_*.gd)
# =============================================================================
ligne_controle 4 "$TOTAL_CONTROLES" "Tests automatiques (test_*.gd)"
if [[ ${#FICHIERS_TEST[@]} -eq 0 ]]; then
	verdict OK "0 fichier trouve — rien a lancer pour l'instant"
	enregistrer_resultat 0 ""
else
	echo ""
	NB_TESTS_ECHOUES=0
	TESTS_ECHOUES=()
	for f in "${FICHIERS_TEST[@]}"; do
		CHEMIN_RES="res://${f#./}"
		LOG_TEST="$(journal "" "$f")"
		# Le nom est ecrit avant le lancement : on voit quel test bloque.
		printf "         %-45s " "$CHEMIN_RES"
		attendre "$LOG_TEST"
		CODE_TEST=$CODE
		sans_ansi <"$LOG_TEST" >"$LOG_TEST.clean"
		# Une erreur de script arrete la fonction en cours sans compter les
		# controles sautes, une erreur du moteur annule ce que le jeu demandait :
		# le test peut sortir en code 0. Celles qui sont permises sont ecrites dans
		# outils/erreurs_permises.txt.
		ERREURS_TEST="$("$OUTILS_DIR/erreurs_de_test.sh" "$f" "$LOG_TEST.clean" 2>&1)"
		CODE_ERREURS=$?
		if [[ $CODE_TEST -eq 0 && $CODE_ERREURS -eq 0 ]]; then
			printf "[OK]    (%ss)\n" "$DUREE"
			[[ -z "$ERREURS_TEST" ]] || head -10 <<<"$ERREURS_TEST" | sed 's/^/                 -> /'
		else
			RAISON="$(raison_code "$CODE_TEST" "$DUREE")"
			[[ $CODE_ERREURS -eq 0 ]] || RAISON+=", erreurs du moteur ou de script"
			printf "[ECHEC] (%ss, %s)\n" "$DUREE" "$RAISON"
			[[ -z "$ERREURS_TEST" ]] || head -10 <<<"$ERREURS_TEST" | sed 's/^/                 -> /'
			tail -15 "$LOG_TEST.clean" | sed 's/^/                 -> /'
			echo "                 -> log complet : $LOG_TEST"
			NB_TESTS_ECHOUES=$((NB_TESTS_ECHOUES + 1))
			TESTS_ECHOUES+=("$CHEMIN_RES : $RAISON")
		fi
	done
	if [[ $NB_TESTS_ECHOUES -eq 0 ]]; then
		enregistrer_resultat 0 ""
	else
		enregistrer_resultat 1 "$NB_TESTS_ECHOUES test(s) sur ${#FICHIERS_TEST[@]} en echec$(printf '\n      * %s' "${TESTS_ECHOUES[@]}")"
	fi
fi

# =============================================================================
# 5. Verification de syntaxe de tous les .gd du projet
# =============================================================================
ligne_controle 5 "$TOTAL_CONTROLES" "Syntaxe de tous les .gd (${#FICHIERS_GD[@]} fichiers)"
NB_SYNTAXE_ECHOUEE=0
DETAIL_SYNTAXE=""
DUREE_SYNTAXE=0
for f in "${FICHIERS_GD[@]}"; do
	CHEMIN_RES="res://${f#./}"
	LOG_SYNTAXE="$(journal syntaxe_ "$f")"
	attendre "$LOG_SYNTAXE"
	CODE_SYNTAXE=$CODE
	DUREE_SYNTAXE=$((DUREE_SYNTAXE + DUREE))
	if [[ $CODE_SYNTAXE -ne 0 ]]; then
		NB_SYNTAXE_ECHOUEE=$((NB_SYNTAXE_ECHOUEE + 1))
		DETAIL_SYNTAXE+="$(printf "\n      -> %s (%s) :\n" "$CHEMIN_RES" "$(raison_code "$CODE_SYNTAXE" "$DUREE")")"
		DETAIL_SYNTAXE+="$(sans_ansi <"$LOG_SYNTAXE" | grep -E "ERROR:|SCRIPT ERROR:" | sed 's/^/         /')"
	fi
done
DUREE=$DUREE_SYNTAXE  # la somme : plusieurs tournent en meme temps
if [[ $NB_SYNTAXE_ECHOUEE -eq 0 ]]; then
	verdict OK "${DUREE}s"
	enregistrer_resultat 0 ""
else
	verdict ECHEC "${DUREE}s, $NB_SYNTAXE_ECHOUEE fichier(s) en erreur sur ${#FICHIERS_GD[@]}"
	echo -e "$DETAIL_SYNTAXE"
	enregistrer_resultat 1 "$NB_SYNTAXE_ECHOUEE fichier(s) .gd en erreur de syntaxe"
fi

# =============================================================================
# 6. Invariants geometriques du monde
# =============================================================================
# On exige sa ligne "RESUME", pour qu'un arret premature ne passe pas pour un
# succes, et 0 controle ignore : un controle qui n'a pas pu se faire (noeud
# renomme, fichier absent) n'est pas un controle reussi.
ligne_controle 6 "$TOTAL_CONTROLES" "Invariants du monde (verifier_monde.gd)"
attendre "$LOG_MONDE"
CODE_MONDE=$CODE
sans_ansi <"$LOG_MONDE" >"$LOG_MONDE.clean"
RESUME_MONDE="$(grep -E "^RESUME :" "$LOG_MONDE.clean" | sed 's/^RESUME : //')"
if [[ $CODE_MONDE -eq 0 && "$RESUME_MONDE" == *" 0 controle(s) ignore(s)" ]] && ! grep -q "SCRIPT ERROR:" "$LOG_MONDE.clean"; then
	verdict OK "${DUREE}s, ${RESUME_MONDE}"
	enregistrer_resultat 0 ""
else
	verdict ECHEC "${DUREE}s, $(raison_code "$CODE_MONDE" "$DUREE"), ${RESUME_MONDE:-pas de resume}"
	grep -E -A1 "^\[ECHEC\]|^\[IGNORE\]|SCRIPT ERROR:" "$LOG_MONDE.clean" | sed 's/^/      -> /' | head -20
	enregistrer_resultat 1 "Invariants du monde (relancer outils/verifier_monde.gd pour le detail)"
fi

# =============================================================================
# Verdict final
# =============================================================================
DUREE_TOTALE=$((SECONDS - DEBUT_GLOBAL))
echo ""
echo "------------------------------------------------------------"
if [[ $NB_ECHECS -eq 0 ]]; then
	echo "RESULTAT : TOUT EST VERT ($NB_CONTROLES/$NB_CONTROLES controles, 0 echec, ${DUREE_TOTALE}s)"
	echo "------------------------------------------------------------"
	exit 0
else
	echo "RESULTAT : ECHEC ($((NB_CONTROLES - NB_ECHECS))/$NB_CONTROLES controles OK, $NB_ECHECS echec(s), ${DUREE_TOTALE}s)"
	echo ""
	echo "Controles en echec :"
	for d in "${DETAILS_ECHECS[@]}"; do
		[[ -n "$d" ]] && echo "  - $d"
	done
	echo "------------------------------------------------------------"
	exit 1
fi

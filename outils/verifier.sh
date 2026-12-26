#!/usr/bin/env bash
# =============================================================================
# outils/verifier.sh — la seule commande a lancer pour savoir si le projet
# est en bon etat.
#
# Usage :
#   outils/verifier.sh [--paralleles N]
#
# Apres l'import, les controles sont independants : N lancements de Godot
# tournent en meme temps (3 par defaut ; 1 = l'un apres l'autre). Le bilan est
# affiche dans le meme ordre quel que soit N.
#
# Elle enchaine 6 controles et s'arrete avec un code de sortie non nul des
# qu'un controle echoue :
#   1. Import du projet par Godot (erreurs/avertissements comptes)
#   2. Chargement de la scene principale (scenes/main.tscn)
#   3. Demarrage reel du jeu pendant quelques centaines d'images
#   4. Tous les fichiers de test "test_*.gd" trouves dans le depot
#   5. Verification de syntaxe de tous les .gd du projet
#   6. Invariants geometriques du monde (outils/verifier_monde.gd)
#
# Voir outils/README_verification.md pour le detail de chaque controle et
# comment en ajouter un.
#
# Variable d'environnement optionnelle :
#   GODOT_BIN=/chemin/vers/godot  -> force le binaire Godot a utiliser.
#   VERIF_DELAI=600               -> limite de temps, en secondes, de CHAQUE
#                                    lancement de Godot (machine lente : monter).
#   VERIF_MEMOIRE_MIN_MO=1536     -> avec N > 1, memoire libre en dessous de
#                                    laquelle on attend avant de lancer le suivant.
#   VERIF_JOURNAUX=...            -> ou garder les journaux et le resume des
#                                    dix dernieres passes
#                                    (~/.cache/mon-jeu-tests/journaux).
# =============================================================================

set -uo pipefail

# --- Options -----------------------------------------------------------------

usage() { echo "Usage : outils/verifier.sh [--paralleles N]  (N >= 1, 3 par defaut)" >&2; exit 2; }

PARALLELES=3
while [[ $# -gt 0 ]]; do
	case "$1" in
	--paralleles) [[ $# -ge 2 ]] || usage; PARALLELES="$2"; shift 2 ;;
	--paralleles=*) PARALLELES="${1#*=}"; shift ;;
	*) usage ;;
	esac
done
[[ "$PARALLELES" =~ ^[1-9][0-9]*$ ]] || usage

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

# --foreground : Ctrl-C continue d'arreter Godot.
godot_limite() {
	timeout --foreground --kill-after=10 "$DELAI" "$GODOT" "$@"
}

# $1 = code de sortie de godot_limite, $2 = duree en secondes. 124 : arrete par
# timeout ; 137 : il a fallu le tuer (ou un kill exterieur, avant le delai).
delai_depasse() {
	[[ $1 -eq 124 || ($1 -eq 137 && $2 -ge $DELAI) ]]
}

raison_code() {
	if delai_depasse "$1" "$2"; then
		echo "limite de temps de ${DELAI}s depassee"
	else
		echo "code=$1"
	fi
}

# --- Journaux ---------------------------------------------------------------

# Les journaux sont gardes, verts ou non, avec un resume : une passe verte sur
# un contenu identique (meme "arbre", copie propre) peut servir de preuve. Pas
# sous /tmp, souvent en memoire vive.
NB_PASSES_GARDEES=10
BASE_JOURNAUX="${VERIF_JOURNAUX:-${XDG_CACHE_HOME:-$HOME/.cache}/mon-jeu-tests/journaux}"

etat_git() {
	COMMIT="$(git -C "$RACINE" rev-parse HEAD 2>/dev/null)" || COMMIT=""
	ARBRE="$(git -C "$RACINE" rev-parse 'HEAD^{tree}' 2>/dev/null)" || ARBRE=""
	MODIFS="$(git -C "$RACINE" status --porcelain 2>/dev/null)"
}
etat_git
COMMIT_DEBUT="$COMMIT"
ARBRE_DEBUT="$ARBRE"
MODIFS_DEBUT="$MODIFS"
HEURE_DEBUT="$(date '+%Y-%m-%d %H:%M:%S')"

NOM_PASSE="${COMMIT_DEBUT:0:12}"
NOM_PASSE="${NOM_PASSE:-sans-git}-$(date +%Y%m%d-%H%M%S)"
mkdir -p "$BASE_JOURNAUX" || exit 1
DOSSIER_TMP="$BASE_JOURNAUX/$NOM_PASSE"
mkdir "$DOSSIER_TMP" 2>/dev/null || {
	DOSSIER_TMP="$DOSSIER_TMP-$$"
	mkdir "$DOSSIER_TMP" || exit 1
}
RESULTAT_PASSE="INTERROMPUE"

# La copie n'est "propre" que si elle l'etait du debut a la fin, au meme commit.
ecrire_resume() {
	local copie="propre"
	etat_git
	if [[ -z "$COMMIT_DEBUT" ]]; then
		copie="inconnue (pas un depot git)"
	elif [[ -n "$MODIFS_DEBUT$MODIFS" || "$COMMIT" != "$COMMIT_DEBUT" ]]; then
		copie="MODIFIEE (ne prouve rien pour ce commit)"
	fi
	{
		echo "resultat : $RESULTAT_PASSE"
		echo "commit : ${COMMIT_DEBUT:-inconnu}"
		echo "arbre : ${ARBRE_DEBUT:-inconnu}"
		echo "copie : $copie"
		echo "debut : $HEURE_DEBUT"
		echo "duree : $((SECONDS - DEBUT_GLOBAL))s"
		echo "paralleles : $PARALLELES"
		echo "godot : $GODOT"
		if [[ -n "$MODIFS_DEBUT$MODIFS" ]]; then
			echo ""
			echo "--- fichiers modifies ou non suivis ---"
			printf '%s\n' "$MODIFS_DEBUT" "$MODIFS" | grep . | sort -u
		fi
		echo ""
		echo "--- bilan ---"
		cat "$DOSSIER_TMP/bilan.txt"
	} >"$DOSSIER_TMP/resume.txt"
}

terminer() {
	# Rend la sortie normale et attend que tee ait tout ecrit.
	exec >&3 3>&-
	wait "$PID_TEE" 2>/dev/null
	ecrire_resume
	# Les dossiers user:// pesent lourd et ne prouvent rien.
	[[ "$RESULTAT_PASSE" != "VERT" ]] || rm -rf "$DOSSIER_TMP"/*.xdg
	ls -1dt "$BASE_JOURNAUX"/*-????????-??????* 2>/dev/null |
		tail -n +$((NB_PASSES_GARDEES + 1)) |
		while IFS= read -r vieux; do rm -rf -- "$vieux"; done
	echo "Journaux et resume : $DOSSIER_TMP"
}
exec 3>&1
# tee survit a Ctrl-C : le script finit d'ecrire son resume.
exec > >(trap '' INT; exec tee "$DOSSIER_TMP/bilan.txt" >&3)
PID_TEE=$!
trap terminer EXIT

# --- File d'attente des lancements de Godot ---------------------------------
# Chaque travail ecrit son journal, puis "code duree" dans <journal>.fin. Les
# lancer (file_lancer) et les lire (attendre) sont separes : l'ordre du bilan
# ne depend pas de l'ordre de fin.

MEMOIRE_MIN_MO="${VERIF_MEMOIRE_MIN_MO:-1536}"
ATTENTE_MEMOIRE_MAX="${VERIF_ATTENTE_MEMOIRE:-600}"
TRAVAUX=()   # journaux, dans l'ordre de lancement
declare -A ARGS_TRAVAIL=() SEUL=() PID=()
SUIVANT=0

# $1 = journal, puis les arguments de Godot (un par ligne : aucun n'en contient).
file_ajouter() {
	local log="$1"
	shift
	TRAVAUX+=("$log")
	ARGS_TRAVAIL["$log"]="$(printf '%s\n' "$@")"
}

# Un travail a son propre user:// : deux tests en meme temps ne doivent pas
# lire la sauvegarde l'un de l'autre (ni celle du joueur).
executer() {
	local log="$1" args debut=$SECONDS code enfant
	mapfile -t args <<<"${ARGS_TRAVAIL[$log]}"
	export XDG_DATA_HOME="$log.xdg"
	export SCENE_PRINCIPALE
	mkdir -p "$XDG_DATA_HOME"
	# Pas godot_limite : $! doit etre timeout lui-meme, pas un shell autour.
	timeout --foreground --kill-after=10 "$DELAI" "$GODOT" "${args[@]}" >"$log" 2>&1 </dev/null &
	enfant=$!
	# timeout retransmet le signal a Godot.
	trap 'kill "$enfant" 2>/dev/null' TERM
	wait "$enfant"
	code=$?
	echo "$code $((SECONDS - debut))" >"$log.fin"
}

memoire_libre_mo() {
	awk '/^MemAvailable:/ {print int($2 / 1024)}' /proc/meminfo 2>/dev/null
}

en_cours() {
	local log n=0
	for log in "${!PID[@]}"; do
		if [[ -e "$log.fin" ]] || ! kill -0 "${PID[$log]}" 2>/dev/null; then
			unset "PID[$log]"
		else
			n=$((n + 1))
		fi
	done
	NB_EN_COURS=$n
}

# Lance autant de travaux que la place et la memoire le permettent.
file_avancer() {
	local log libre autre
	while [[ $SUIVANT -lt ${#TRAVAUX[@]} ]]; do
		log="${TRAVAUX[$SUIVANT]}"
		en_cours
		[[ $NB_EN_COURS -lt $PARALLELES ]] || return 0
		# Un travail "seul" (il mesure des durees) ne partage pas la machine.
		for autre in "${!PID[@]}"; do
			[[ -z "${SEUL[$autre]:-}" ]] || return 0
		done
		[[ -z "${SEUL[$log]:-}" || $NB_EN_COURS -eq 0 ]] || return 0
		if [[ $PARALLELES -gt 1 ]]; then
			libre="$(memoire_libre_mo)"
			if [[ -n "$libre" && $libre -lt $MEMOIRE_MIN_MO ]]; then
				[[ -n "$DEBUT_ATTENTE" ]] || {
					DEBUT_ATTENTE=$SECONDS
					echo "(memoire libre ${libre} Mo < ${MEMOIRE_MIN_MO} Mo : attente)" >&2
				}
				# Si rien de nous ne tourne et que la memoire ne revient pas,
				# on continue un par un plutot que de ne jamais finir.
				[[ $NB_EN_COURS -eq 0 && $((SECONDS - DEBUT_ATTENTE)) -ge $ATTENTE_MEMOIRE_MAX ]] || return 0
			else
				DEBUT_ATTENTE=""
			fi
		fi
		executer "$log" &
		PID["$log"]=$!
		SUIVANT=$((SUIVANT + 1))
	done
}
DEBUT_ATTENTE=""

# Attend la fin du travail $1, puis donne CODE et DUREE.
attendre() {
	file_avancer
	while [[ ! -s "$1.fin" ]]; do
		file_avancer
		if [[ -n "${PID[$1]:-}" ]] && ! kill -0 "${PID[$1]}" 2>/dev/null && [[ ! -s "$1.fin" ]]; then
			echo "1 0" >"$1.fin"  # tue de l'exterieur : un echec, pas une attente sans fin
		fi
		[[ -s "$1.fin" ]] || sleep 0.2
	done
	read -r CODE DUREE <"$1.fin"
}

interrompre() {
	kill "${PID[@]}" 2>/dev/null
	wait "${PID[@]}" 2>/dev/null  # pas "wait" seul : tee attend la fin du script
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
godot_limite --headless --path "$RACINE" --import >"$LOG_IMPORT" 2>&1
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
# Preparation des controles 2 a 6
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

NB_IMAGES=300
LOG_SCENE="$DOSSIER_TMP/scene.log"
LOG_JEU="$DOSSIER_TMP/jeu.log"
LOG_MONDE="$DOSSIER_TMP/monde.log"

journal_test() { echo "$DOSSIER_TMP/$(basename "$1").log"; }
journal_syntaxe() { local f="${1#./}"; echo "$DOSSIER_TMP/syntaxe_${f//\//_}.log"; }

file_ajouter "$LOG_SCENE" --headless --path "$RACINE" --script res://outils/verif_chargement_scene.gd
file_ajouter "$LOG_JEU" --headless --path "$RACINE" --quit-after "$NB_IMAGES"
# Un test qui mesure des durees porte la ligne "# verification: seul" : il
# tourne sans rien a cote, pour que la charge ne le fasse pas echouer.
ajouter_tests() {  # $1 = 1 : les tests "seul", 0 : les autres
	local f seul
	for f in "${FICHIERS_TEST[@]}"; do
		seul=0
		grep -q "^# verification: seul" "$f" && seul=1
		[[ $seul -eq $1 ]] || continue
		[[ $seul -eq 0 ]] || SEUL["$(journal_test "$f")"]=1
		file_ajouter "$(journal_test "$f")" --headless --path "$RACINE" --script "res://${f#./}"
	done
}
ajouter_tests 0
for f in "${FICHIERS_GD[@]}"; do
	file_ajouter "$(journal_syntaxe "$f")" --headless --path "$RACINE" --check-only --script "res://${f#./}"
done
file_ajouter "$LOG_MONDE" --headless --path "$RACINE" --script res://outils/verifier_monde.gd
ajouter_tests 1  # en dernier : attendre leur tour ne retient personne

# =============================================================================
# 2. Chargement de la scene principale
# =============================================================================
ligne_controle 2 "$TOTAL_CONTROLES" "Chargement de ${SCENE_PRINCIPALE#res://}"
attendre "$LOG_SCENE"
CODE_SCENE=$CODE
if [[ $CODE_SCENE -eq 0 ]] && ! grep -q "SCRIPT ERROR:" "$LOG_SCENE"; then
	verdict OK "${DUREE}s"
	enregistrer_resultat 0 ""
else
	verdict ECHEC "${DUREE}s, $(raison_code "$CODE_SCENE" "$DUREE")"
	sans_ansi <"$LOG_SCENE" | sed 's/^/      -> /'
	enregistrer_resultat 1 "Chargement de ${SCENE_PRINCIPALE#res://} (voir $LOG_SCENE)"
fi

# =============================================================================
# 3. Demarrage reel du jeu pendant quelques centaines d'images
# =============================================================================
ligne_controle 3 "$TOTAL_CONTROLES" "Demarrage du jeu (${NB_IMAGES} images)"
attendre "$LOG_JEU"
CODE_JEU=$CODE
sans_ansi <"$LOG_JEU" >"$LOG_JEU.clean"
NB_ERREURS_JEU=$(grep -cE "ERROR:|SCRIPT ERROR:" "$LOG_JEU.clean" || true)
if [[ $CODE_JEU -eq 0 && $NB_ERREURS_JEU -eq 0 ]]; then
	verdict OK "${DUREE}s, 0 erreur de script"
	enregistrer_resultat 0 ""
else
	verdict ECHEC "${DUREE}s, ${NB_ERREURS_JEU} erreur(s) de script, $(raison_code "$CODE_JEU" "$DUREE")"
	grep -E "ERROR:|SCRIPT ERROR:" "$LOG_JEU.clean" | sed 's/^/      -> /' | head -10
	enregistrer_resultat 1 "Demarrage du jeu (voir $LOG_JEU)"
fi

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
		LOG_TEST="$(journal_test "$f")"
		# Le nom est ecrit avant le lancement : on voit quel test bloque.
		printf "         %-45s " "$CHEMIN_RES"
		attendre "$LOG_TEST"
		CODE_TEST=$CODE
		sans_ansi <"$LOG_TEST" >"$LOG_TEST.clean"
		# Une erreur de script arrete la fonction en cours sans compter les
		# controles sautes : le test peut sortir en code 0. On ne cherche pas
		# "ERROR:" seul, certains tests en provoquent expres.
		NB_ERREURS_TEST=$(grep -c "SCRIPT ERROR:" "$LOG_TEST.clean" || true)
		if [[ $CODE_TEST -eq 0 && $NB_ERREURS_TEST -eq 0 ]]; then
			printf "[OK]    (%ss)\n" "$DUREE"
		else
			RAISON="$(raison_code "$CODE_TEST" "$DUREE"), ${NB_ERREURS_TEST} erreur(s) de script"
			printf "[ECHEC] (%ss, %s)\n" "$DUREE" "$RAISON"
			grep -A1 "SCRIPT ERROR:" "$LOG_TEST.clean" | head -10 | sed 's/^/                 -> /'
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
	LOG_SYNTAXE="$(journal_syntaxe "$f")"
	attendre "$LOG_SYNTAXE"
	CODE_SYNTAXE=$CODE
	DUREE_SYNTAXE=$((DUREE_SYNTAXE + DUREE))
	if [[ $CODE_SYNTAXE -ne 0 ]]; then
		NB_SYNTAXE_ECHOUEE=$((NB_SYNTAXE_ECHOUEE + 1))
		DETAIL_SYNTAXE+="$(printf "\n      -> %s (%s) :\n" "$CHEMIN_RES" "$(raison_code "$CODE_SYNTAXE" "$DUREE")")"
		DETAIL_SYNTAXE+="$(sans_ansi <"$LOG_SYNTAXE" | grep -E "ERROR:|SCRIPT ERROR:" | sed 's/^/         /')"
	fi
done
DUREE=$DUREE_SYNTAXE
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
	RESULTAT_PASSE="VERT"
	exit 0
else
	echo "RESULTAT : ECHEC ($((NB_CONTROLES - NB_ECHECS))/$NB_CONTROLES controles OK, $NB_ECHECS echec(s), ${DUREE_TOTALE}s)"
	echo ""
	echo "Controles en echec :"
	for d in "${DETAILS_ECHECS[@]}"; do
		[[ -n "$d" ]] && echo "  - $d"
	done
	echo "------------------------------------------------------------"
	RESULTAT_PASSE="ECHEC"
	exit 1
fi

#!/usr/bin/env bash
# =============================================================================
# outils/a_froid/a_froid.sh — le jeu comme chez quelqu'un qui vient de le récupérer
# =============================================================================
#   outils/a_froid/a_froid.sh [--court] [--depuis <ancien commit>] [commit] [dépôt]
#     --depuis : une mise à jour, comme un joueur qui fait « git pull » : clone de l'ancien, import,
#               partie jouée ; puis le nouveau dans le même clone, import de ce qui change (mesuré),
#               réouverture de la partie, quêtes 1 et 2 sur une partie neuve
#     --court : partie neuve, carte d'essai, quête 11 par son bouton, grand siège, retour, fermeture,
#               réouverture, erreurs du journal ; sans le tour de toutes les cartes ni la découverte
#     commit  : main par défaut ; une branche, un commit ou une réf du dépôt (refs/locales/x)
#     dépôt   : https://github.com/Chakapif/mon-jeu par défaut ; sur le serveur, sans réseau :
#               file://$JEU/depot/mon-jeu.git (le même main, recopié de GitHub)
# Clone neuf (rien d'importé d'avance), premier import de Godot, puis trois lancements, avec de
# vraies touches et de vrais clics (joueur_a_froid.gd, gardé hors du clone) : partie neuve sur la
# carte d'essai, quête 11 par son bouton, grand siège, retour, fermeture ; réouverture de la partie ;
# la chaîne des dix-huit quêtes ; chaque carte du menu ; la découverte jusqu'au grand siège. Données de jeu neuves (XDG_DATA_HOME vide), aucun réglage d'ici.
# Échoue sur : fichier manquant, erreur de script ou de ressource, chemin de notre PC, import
# qui laisse des erreurs, carte qui ne s'ouvre pas, partie qui ne se rouvre pas.
# Les avertissements sans effet sont listés, pas comptés.
# A_FROID_RENDU=aucun : parties sans image (--headless), bien plus vite sans carte graphique.
# Variables : A_FROID_SORTIE (un dossier où recopier les journaux à la fin), GODOT_BIN (godot), A_FROID_DOSSIER (/tmp/a_froid), A_FROID_RENDU (forward_plus,
# le réglage du projet ; gl_compatibility pour aller plus vite), A_FROID_ETAPES ("premier retour cartes").
# Tout va au journal $A_FROID_DOSSIER/a_froid.log, avec l'heure. Dernière ligne :
#   A_FROID <commit> : PASSE   ou   A_FROID <commit> : ÉCHEC — <quoi>
# Code 0 si PASSE, 1 sinon.
set -uo pipefail
ICI=$(cd "$(dirname "$0")" && pwd)
COURT=; [ "${1:-}" = --court ] && { COURT=1; shift; }
DEPUIS=; [ "${1:-}" = --depuis ] && { DEPUIS=$2; shift 2; }
BRANCHE=${1:-main}
DEPOT=${2:-https://github.com/Chakapif/mon-jeu}
GODOT=${GODOT_BIN:-godot}
D=${A_FROID_DOSSIER:-/tmp/a_froid}
RENDU=${A_FROID_RENDU:-forward_plus}
if [ -n "$COURT" ]; then ETAPES=${A_FROID_ETAPES:-premier jeanzantest retour}; else ETAPES=${A_FROID_ETAPES:-premier jeanzantest retour chaine cartes decouverte}; fi
mkdir -p "$D"; J=$D/a_froid.log; : > "$J"
[ -z "${A_FROID_SORTIE:-}" ] || trap 'mkdir -p "$A_FROID_SORTIE"; cp "$D"/*.txt "$J" "$A_FROID_SORTIE"/ 2>/dev/null' EXIT
C=$D/clone
journal() { printf '[%s] %s\n' "$(date +%H:%M:%S)" "$*" | tee -a "$J"; }
RAISONS=()
rater() { RAISONS+=("$*"); journal "ECHEC : $*"; }

# 1. Le clone
journal "a_froid : dépôt $DEPOT, $BRANCHE, ${COURT:+mode court, }étapes $ETAPES, Godot $GODOT, rendu $RENDU, dossier $D"
rm -rf "$C" "$D/donnees"
t=$(date +%s)
if ! git -c safe.directory='*' clone --no-checkout --branch main --single-branch "$DEPOT" "$C" >> "$J" 2>&1; then
	rater "le clone ne se fait pas"; journal "A_FROID ? : ÉCHEC — clone impossible"; exit 1
fi
if [ "$BRANCHE" = main ]; then cible=origin/main
elif git -C "$C" rev-parse --verify -q "$BRANCHE^{commit}" > /dev/null; then cible=$BRANCHE   # déjà dans l'histoire de main
elif git -C "$C" -c safe.directory='*' fetch -q origin "$BRANCHE" >> "$J" 2>&1; then cible=FETCH_HEAD
else rater "$BRANCHE introuvable dans $DEPOT"; journal "A_FROID $BRANCHE : ÉCHEC — introuvable"; exit 1
fi
NOUVEAU=$(git -C "$C" rev-parse "$cible^{commit}")
if [ -n "$DEPUIS" ]; then
	ETAPES=${A_FROID_ETAPES:-premier}; APRES="retour chaine"; export A_FROID_JUSQU_A=${A_FROID_JUSQU_A:-2}
	git -C "$C" rev-parse --verify -q "$DEPUIS^{commit}" > /dev/null || git -C "$C" -c safe.directory='*' fetch -q origin "$DEPUIS" >> "$J" 2>&1
	cible=$DEPUIS
fi
git -C "$C" checkout -q --detach "$cible" >> "$J" 2>&1 || { rater "checkout de $cible"; exit 1; }
COMMIT=$(git -C "$C" rev-parse --short=9 HEAD)
journal "MESURE : clone $COMMIT en $(( $(date +%s) - t )) s ; .git $(du -sh "$C/.git" | cut -f1), en tout $(du -sh "$C" | cut -f1), $(git -C "$C" ls-files | wc -l) fichiers"
journal "commit : $(git -C "$C" log -1 --format='%H %ci %s')"

# 2. Ce qui se voit sans Godot (casse, Windows, chemins, uid, import)
python3 -I "$ICI/verifier_clone.py" "$C" > "$D/statique.txt" 2>&1 || rater "contrôle des fichiers : $(grep -c ' ECHEC ' "$D/statique.txt") échec(s), voir statique.txt"
grep -E 'ECHEC|MESURE|BILAN' "$D/statique.txt" | tee -a "$J"

# Lignes de Godot : ce qui casse, ce qu'il faut seulement savoir
ENVIRONNEMENT='X11|XInput|xrandr|Xvfb|GLX|EGL|libdecor|wayland|ALSA|PulseAudio|pulse|audio|dbus|DBus|joypad|Joypad|udev|vulkan_context|lavapipe|llvmpipe|software render|Vulkan|screen_get|DisplayServer|portal|xdg-desktop|IME|ibus|accesskit|AccessKit|tts|Unable to initialize|RID allocations of type .* were leaked at exit|were never freed|RendererDummy'
trier() {   # trier <sortie> <nom> : ECHEC si erreur rouge de script ou de ressource
	local s=$1 n=$2 e a
	e=$(grep -E 'SCRIPT ERROR|Parse Error|Failed loading resource|Failed to load|Cannot open file|Can.t open|Resource file not found|No loader found|Cannot load|Invalid UID|Unrecognized UID|ERROR:' "$s" | grep -vE "$ENVIRONNEMENT" | sort | uniq -c | sort -rn)
	a=$(grep -E 'WARNING:|ERROR:' "$s" | grep -E "$ENVIRONNEMENT" | sort | uniq -c | sort -rn)
	w=$(grep -E 'WARNING:' "$s" | grep -vE "$ENVIRONNEMENT" | sort | uniq -c | sort -rn)
	if [ -n "$e" ]; then rater "$n : $(printf '%s\n' "$e" | wc -l) erreur(s) rouge(s)"; printf '%s\n' "$e" | head -40 | sed "s/^/    [$n] ERREUR /" | tee -a "$J"; fi
	[ -z "$w" ] || { journal "$n : $(printf '%s\n' "$w" | wc -l) avertissement(s) (sans effet sur la partie)"; printf '%s\n' "$w" | head -25 | sed "s/^/    [$n] AVERTISSEMENT /" | tee -a "$J"; }
	[ -z "$a" ] || { journal "$n : lignes du poste (écran, son, pilote), pas du jeu :"; printf '%s\n' "$a" | head -10 | sed "s/^/    [$n] POSTE /" | tee -a "$J"; }
	if grep -q 'A_FROID' "$s"; then grep 'A_FROID' "$s" | sed "s/^/    [$n] /" >> "$J"; fi
	grep -E 'A_FROID.*\[ECHEC\]' "$s" | while read -r l; do journal "ECHEC : $n : ${l#*\[ECHEC\] }"; done
	grep -qE 'A_FROID.*\[ECHEC\]' "$s" && RAISONS+=("$n : $(grep -cE 'A_FROID.*\[ECHEC\]' "$s") pas raté(s) : $(grep -E 'A_FROID.*\[ECHEC\]' "$s" | head -1 | sed 's/.*\[ECHEC\] //')")
}

# 3. Le premier import, comme l'éditeur à la première ouverture
export XDG_DATA_HOME=$D/donnees XDG_CONFIG_HOME=$D/config XDG_CACHE_HOME=$D/cache
mkdir -p "$XDG_DATA_HOME" "$XDG_CONFIG_HOME" "$XDG_CACHE_HOME"
journal "premier import…"
t=$(date +%s)
timeout 7200 "$GODOT" --headless --path "$C" --import > "$D/import.txt" 2>&1; c=$?
journal "MESURE : premier import en $(( $(date +%s) - t )) s, code $c, ${FILS:-?} fils ; .godot $(du -sh "$C/.godot" 2>/dev/null | cut -f1), $(find "$C/.godot/imported" -type f 2>/dev/null | wc -l) fichiers importés"
[ "$c" = 0 ] || rater "l'import rend le code $c"
[ -d "$C/.godot/imported" ] || rater "l'import n'a rien écrit dans .godot/imported"
trier "$D/import.txt" import
python3 -I "$ICI/verifier_clone.py" "$C" --apres-import > "$D/apres_import.txt" 2>&1
grep -E 'créé par|réécrit par|après import' "$D/apres_import.txt" | head -40 | tee -a "$J"

# 4. Jouer (le pilote d'abord relu : une faute à lui n'est pas une faute du jeu)
"$GODOT" --headless --path "$C" --check-only --script "$ICI/joueur_a_froid.gd" > "$D/pilote.txt" 2>&1 || { journal "ECHEC du pilote lui-même (pas du jeu) :"; head -5 "$D/pilote.txt" | tee -a "$J"; }
jouer() {
for etape in "$@"; do
	journal "lancement : $etape"
	# la chaîne part d'une partie neuve, à elle
	if [ "$etape" = chaine ]; then export XDG_DATA_HOME=$D/donnees_chaine; mkdir -p "$XDG_DATA_HOME"; else export XDG_DATA_HOME=$D/donnees; fi
	t=$(date +%s)
	if [ "$RENDU" = aucun ]; then rendu=(--headless); else rendu=(--rendering-method "$RENDU"); fi
	timeout --kill-after=20 2400 "$GODOT" --path "$C" --resolution 1280x720 "${rendu[@]}" \
		--script "$ICI/joueur_a_froid.gd" -- "etape=$etape" ${A_FROID_JUSQU_A:+jusqu_a=$A_FROID_JUSQU_A} 2>&1 | tee "$D/$etape.txt" \
		| sed -un -e 's/^A_FROID [^ ]* *[0-9.]* s \[OK\] \(.*\)/[froid] \1 : passe/p' -e 's/^A_FROID [^ ]* *[0-9.]* s \[ECHEC\] \(.*\)/[froid] \1 : NE PASSE PAS/p' -e 's/^A_FROID [^ ]* *[0-9.]* s \(CHAÎNE \(:\|BLOQUE\).*\)/[froid] \1/p' -e 's/^A_FROID [^ ]* *[0-9.]* s \[SANS IMAGE\] \(.*\)/[froid] \1 : pas vérifiable sans image/p' -e 's/^\(SCRIPT ERROR.*\)/[froid] erreur rouge : \1/p' \
		| tee -a "$J"; c=${PIPESTATUS[0]}
	journal "MESURE : $etape en $(( $(date +%s) - t )) s, code $c"
	trier "$D/$etape.txt" "$etape"
	grep -q "FIN étape $etape\|BILAN avant « Quitter »" "$D/$etape.txt" || rater "$etape : le jeu s'est arrêté avant la fin (code $c), voir $etape.txt"
	[ "$c" = 0 ] || [ "$c" = 1 ] || rater "$etape : Godot rend le code $c"
	if [ "$etape" = premier ] && ! grep -q 'BILAN avant « Quitter »' "$D/$etape.txt"; then
		rater "premier : pas arrivé jusqu'à « Quitter »"
	fi
done
}
jouer $ETAPES
# 5. La mise à jour : le nouveau dans le même clone, comme « git pull »
if [ -n "$DEPUIS" ]; then
	# comme « git pull » chez lui : ce que son import a écrit peut bloquer la mise à jour
	if ! git -C "$C" checkout -q --detach "$NOUVEAU" > "$D/maj.txt" 2>&1; then
		journal "AVERTISSEMENT : « git pull » refusé chez lui tant que ces fichiers écrits par son import sont là :"
		grep -E '^\s' "$D/maj.txt" | head -30 | sed 's/^/    MAJ /' | tee -a "$J"
		git -C "$C" checkout -q -f --detach "$NOUVEAU" >> "$J" 2>&1 || rater "mise à jour vers $NOUVEAU impossible"
	fi
	COMMIT="$(git -C "$C" rev-parse --short=9 "$DEPUIS") → $(git -C "$C" rev-parse --short=9 HEAD)"
	journal "mise à jour : $COMMIT, $(git -C "$C" diff --stat "$DEPUIS" HEAD | tail -1)"
	t=$(date +%s)
	timeout 7200 "$GODOT" --headless --path "$C" --import > "$D/import_maj.txt" 2>&1; c=$?
	journal "MESURE : import de la mise à jour en $(( $(date +%s) - t )) s, code $c, ${FILS:-?} fils"
	[ "$c" = 0 ] || rater "l'import de la mise à jour rend le code $c"
	trier "$D/import_maj.txt" import_maj
	jouer $APRES
fi
[ -f "$D/chaine.txt" ] && grep -h 'A_FROID.* CHAÎNE \(:\|BLOQUE\)' "$D/chaine.txt" | sed 's/^A_FROID [^ ]* *[0-9.]* s /    /' | tee -a "$J"
[ -f "$D/premier.txt" ] && grep -h 'A_FROID.* SOL ' "$D/premier.txt" | sed 's/^A_FROID [^ ]* *[0-9.]* s /    /' | tee -a "$J"
journal "parties écrites : $(cd "$XDG_DATA_HOME" 2>/dev/null && find . -name '*.json' | head -20 | tr '\n' ' ')"

if [ ${#RAISONS[@]} = 0 ]; then
	journal "A_FROID $COMMIT : PASSE"; exit 0
fi
journal "A_FROID $COMMIT : ÉCHEC — $(printf '%s ; ' "${RAISONS[@]}" | head -c 900)"
exit 1

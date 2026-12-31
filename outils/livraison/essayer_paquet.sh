#!/bin/bash
# essayer_paquet.sh <…-linux.zip> <dossier du rapport> : la version Linux, dans un dossier neuf, sans Godot,
# sans dépôt ni réglages à nous : elle s'ouvre seule (comme un double-clic), puis, pilotée (pilote_paquet.gd),
# commence une partie, se ferme par Échap > Quitter, se rouvre et retrouve la partie, change de carte et
# revient ; seulement des touches et des clics (pilote_paquet.gd). Ensuite, sans dessin : le sol de chaque
# monde, chaque carte ouverte et quittée. La partie rouverte se compare, fiche par fiche, à son fichier.
# Joué à chaque fabrication (fabriquer.py) : un seul raté, un seul code de sortie qui n'est pas 0, et c'est rouge.
# Tout est écrit dans <rapport>/essai-paquet.log ; code 0 si tout est OK. Ferme tout ce qu'il ouvre.
set -uo pipefail
zip="$(realpath "$1")"; rapport="$(mkdir -p "$2" && realpath "$2")"; ici="$(cd "$(dirname "$0")" && pwd)"
log="$rapport/essai-paquet.log"; : > "$log"
noter() { echo "$(date '+%F %T') $*" | tee -a "$log"; }
neuf="$(mktemp -d /tmp/essai-paquet-XXXXXX)"; pids=()
fermer() { for p in "${pids[@]}"; do kill -9 "$p" 2>/dev/null; done; pkill -9 -f "$neuf/" 2>/dev/null; rm -rf "$neuf"; noter "fermé : dossier neuf effacé, rien ne reste ($(pgrep -f "$neuf/" | wc -l) processus)"; }
trap fermer EXIT; trap 'noter "arrêt demandé"; exit 130' INT TERM
mkdir -p "$neuf/maison" "$neuf/jeu"
python3 -I -c "import zipfile,sys; z=zipfile.ZipFile(sys.argv[1]); [z.extract(i, sys.argv[2]) for i in z.infolist()]" "$zip" "$neuf/jeu"
dossier="$(ls -d "$neuf"/jeu/*/ | head -1)"; exe="$(ls "$dossier"/*.x86_64 | head -1)"; chmod +x "$exe"
# PROGRAMME=<linux_debug des modèles d'export> : les mêmes contrôles avec le programme d'essai. Le programme livré n'écrit plus
# « SCRIPT ERROR » : sans ça, « 0 erreur de script » ne prouve rien, seul le code de sortie compte (051514).
[ -z "${PROGRAMME:-}" ] || { cp "$PROGRAMME" "$exe" && noter "PROGRAMME D'ESSAI à la place du programme livré : les erreurs de script s'écrivent"; }
noter "dézippé dans $dossier : $(ls "$dossier" | tr '\n' ' ')"
# Un joueur : son dossier à lui, aucun Godot, aucun réglage, aucun dépôt.
export JOUEUR_HOME="$neuf/maison"
command -v godot >/dev/null && noter "(le Godot du serveur existe, mais le jeu ne le voit pas : PATH=/usr/bin:/bin)"
lancer() {  # lancer <nom> <durée max> <arguments…>
	local nom=$1 duree=$2; shift 2
	( cd "$dossier" && exec timeout --kill-after=10 "$duree" xvfb-run -a -s "-screen 0 1280x720x24 +extension GLX -nolisten tcp" \
		bash -c 'exec env -i HOME="$JOUEUR_HOME" PATH=/usr/bin:/bin LANG=fr_FR.UTF-8 DISPLAY="$DISPLAY" XAUTHORITY="${XAUTHORITY:-}" \
			USER="$(basename "$JOUEUR_HOME")" HOSTNAME=PC-SALON-7QX XDG_RUNTIME_DIR=/tmp LIBGL_ALWAYS_SOFTWARE=1 VK_ICD_FILENAMES=/usr/share/vulkan/icd.d/lvp_icd.x86_64.json "$@"' _ \
		"$exe" --audio-driver Dummy "$@" ) > "$rapport/$nom.txt" 2>&1 &
	pids+=($!); wait $!; local c=$?
	local e; e=$(grep -cE "SCRIPT ERROR|Invalid call" "$rapport/$nom.txt")
	noter "$nom : code $c, $e erreur(s) de script$([ -n "${PROGRAMME:-}" ] || echo " (le programme livré les tait)"), $(wc -l < "$rapport/$nom.txt") lignes ($nom.txt)"
	grep -E "SCRIPT ERROR|ERROR:|Segmentation fault|Aborted" "$rapport/$nom.txt" | head -8 | while read -r l; do noter "   $l"; done
	return $c
}
# 1) Comme un double-clic : rien d'autre que le jeu, 90 s, puis on le ferme.
lancer ouverture 90; c=$?
[ $c = 124 ] && noter "OK ouverture : le jeu tient 90 s ouvert sans planter" || noter "ECHEC ouverture : le jeu s'est arrêté seul (code $c)"
parties="$neuf/maison/.local/share/Skydown"
noter "dossier des parties après l'ouverture : $(ls "$parties" 2>/dev/null | tr '\n' ' ')"
# 2) et 3) Piloté, au clavier et à la souris seulement : « Jouer », quelques pas, Échap > Quitter ; puis
# rouvrir, « Continuer », Échap > Changer de carte > Autres mondes > un autre monde, et retour par
# « Continuer ». Photos : <rapport>/*.jpg.
# Le jeu exporté ignore --script : le pilote entre par override.cfg (réglage de Godot lu à côté du jeu),
# posé seulement pendant ces deux tours, puis retiré. Le paquet ne change pas.
cp "$ici/pilote_paquet.gd" "$neuf/pilote_paquet.gd"
printf '[autoload]\n\nPilote="*%s"\n' "$neuf/pilote_paquet.gd" > "$dossier/override.cfg"
lancer premier 1500 -- --pilote=premier --rapport="$rapport/pilote.txt" --photos="$rapport"; c1=$?
noter "parties après le premier tour : $(ls "$parties" 2>/dev/null | tr '\n' ' ')"
lancer second 2400 -- --pilote=second --rapport="$rapport/pilote.txt" --photos="$rapport"; c2=$?
lancer cartes 2400 --headless -- --pilote=cartes --rapport="$rapport/pilote.txt"; c3=$?
# Une partie déjà longue, dans une autre maison : partie_avancee.json, écrite par notre pilote d'essai (niveau 46,
# quatre quêtes finies, sac, coffre). Deux fois : la seconde relit ce que le jeu vient d'écrire.
export JOUEUR_HOME="$neuf/maison-avancee"; mkdir -p "$JOUEUR_HOME/.local/share/Skydown"
cp "$ici/partie_avancee.json" "$JOUEUR_HOME/.local/share/Skydown/sauvegarde.json"
lancer avancee 1500 -- --pilote=avancee --rapport="$rapport/pilote.txt" --photos="$rapport"; c4=$?
lancer avancee-relue 1500 -- --pilote=avancee --rapport="$rapport/pilote.txt"; c5=$?
# Une partie de la pré-alpha d'avant (la -j, 31/12 : niveau 60, douze quêtes finies, écrite par notre pilote) : rien ne s'y perd.
export JOUEUR_HOME="$neuf/maison-j"; mkdir -p "$JOUEUR_HOME/.local/share/Skydown"
cp "$ici/partie_de_la_j.json" "$JOUEUR_HOME/.local/share/Skydown/sauvegarde.json"
lancer partie-j 1500 -- --pilote=avancee --rapport="$rapport/pilote.txt" --photos="$rapport"; c7=$?
# Une partie à la quête 13, devant le montreur de bêtes (écrite par notre pilote) : chaque bête, chaque modèle, chaque scène 3D à part.
export JOUEUR_HOME="$neuf/maison-montreur"; mkdir -p "$JOUEUR_HOME/.local/share/Skydown"
cp "$ici/partie_au_montreur.json" "$JOUEUR_HOME/.local/share/Skydown/sauvegarde.json"
lancer montreur 1800 -- --pilote=montreur --rapport="$rapport/pilote.txt" --photos="$rapport"; c9=$?
[ $c9 = 0 ] || echo "$(date +%T) ECHEC tour montreur : code $c9, arrêté après « $(grep -aoE "\[pilote\] [^ ]+( [^ ]+){0,3} vient" "$rapport/montreur.txt" | tail -1 | cut -c10-) »" >> "$rapport/pilote.txt"
# Un testeur, au compte plein d'accents : ses commandes, son archive. Elle s'ouvre ensuite, et ni son nom, ni sa machine,
# ni ses dossiers ne doivent y être (outils/dossiers_de_test/controler_archive.py).
compte="Élodie Müller"; export JOUEUR_HOME="$neuf/$compte"; mkdir -p "$JOUEUR_HOME/Documents"
lancer testeur 1800 -- --tour=testeur --rapport="$rapport/pilote.txt" --photos="$rapport"; c6=$?
mapfile -t archives < <(find "$JOUEUR_HOME" -name '*dossier-de-test*.zip' | sort)
if [ ${#archives[@]} = 1 ] && python3 -I "$ici/../dossiers_de_test/controler_archive.py" testeur 1 "message du pilote" "$compte" "PC-SALON-7QX" "$JOUEUR_HOME" "$(id -un)" "$(cat /etc/hostname 2>/dev/null)" "${archives[@]}" | tee -a "$log"; [ "${PIPESTATUS[0]}" = 0 ] && [ ${#archives[@]} = 1 ]; then
	echo "$(date +%T) OK l'archive du testeur : $(basename "${archives[0]}"), rien de privé dedans" >> "$rapport/pilote.txt"
else
	echo "$(date +%T) ECHEC l'archive du testeur : ${#archives[@]} trouvée(s), ou son contenu ne va pas" >> "$rapport/pilote.txt"
fi
# Chaque autre monde, chez un testeur : le chat, puis l'archive à la fermeture. Là où il n'y a pas de chat : « Aucun message ».
c8=0; mondes=$(grep -aoE "les autres mondes : .*" "$rapport/pilote.txt" | head -1 | cut -d: -f2 | tr -d ' ' | tr ',' ' ')
[ -n "$mondes" ] || { c8=1; noter "ECHEC : la liste des autres mondes manque"; }
for m in $mondes; do
	export JOUEUR_HOME="$neuf/$m/$compte"; mkdir -p "$JOUEUR_HOME/Documents"
	lancer "carte-$m" 900 -- --tour=carte --monde-essaye="$m" --rapport="$rapport/pilote.txt" || c8=1
	mapfile -t archives < <(find "$JOUEUR_HOME" -name '*dossier-de-test*.zip' | sort); mot="message du pilote"; grep -aq "« $m » : pas de chat" "$rapport/pilote.txt" && mot="Aucun message"
	if [ ${#archives[@]} = 1 ] && python3 -I "$ici/../dossiers_de_test/controler_archive.py" "$m" 0 "$mot" "$compte" "PC-SALON-7QX" "$JOUEUR_HOME" "$(id -un)" "$(cat /etc/hostname 2>/dev/null)" "${archives[@]}" >> "$log"; then
		echo "$(date +%T) OK « $m » : l'archive se fait à la fermeture, rien de privé dedans" >> "$rapport/pilote.txt"
	else echo "$(date +%T) ECHEC « $m » : ${#archives[@]} archive(s), ou son contenu ne va pas" >> "$rapport/pilote.txt"; fi
done
rm -f "$dossier/override.cfg"
[ -s "$rapport/pilote.txt" ] || noter "ECHEC : le pilote n'a pas démarré (override.cfg pas lu ?)"
cat "$rapport/pilote.txt" >> "$log" 2>/dev/null
noter "versions.log : $(cat "$parties/avant/versions.log" 2>/dev/null | tr '\n' '|')"
ok=$(grep -c " OK " "$rapport/pilote.txt" 2>/dev/null); ko=$(grep -c " ECHEC " "$rapport/pilote.txt" 2>/dev/null)
erreurs=$(cat "$rapport"/carte-*.txt "$rapport"/{ouverture,premier,second,cartes,avancee,avancee-relue,partie-j,montreur,testeur}.txt 2>/dev/null | grep -cE "SCRIPT ERROR|Invalid call")
plats=$(cat "$rapport"/carte-*.txt "$rapport"/{ouverture,premier,second,cartes,avancee,avancee-relue,partie-j,montreur,testeur}.txt 2>/dev/null | grep -cE "n'a pas de relief|relief.exr de .* fait|SHADER ERROR|No loader found|Cannot open file|Failed loading resource|Resource file not found")
[ "$plats" = 0 ] || noter "ECHEC : $plats ligne(s) de sol plat, d'image en faute ou de fichier absent dans les journaux du jeu"
noter "BILAN : pilote $ok OK, $ko ECHEC ; $erreurs erreur(s) de script$([ -n "${PROGRAMME:-}" ] && echo ", vues par le programme d'essai" || echo ", mais le programme livré les tait") ; codes de sortie : premier $c1, second $c2, cartes $c3, avancée $c4, relue $c5, partie de la -j $c7, montreur $c9, testeur $c6, ses cartes $c8 (139 : le jeu a planté)"
[ "$ko" = 0 ] && [ "$ok" -gt 0 ] && [ "$erreurs" = 0 ] && [ $c = 124 ] && [ "$plats" = 0 ] \
	&& [ "$c1" = 0 ] && [ "$c2" = 0 ] && [ "$c3" = 0 ] && [ "$c4" = 0 ] && [ "$c5" = 0 ] && [ "$c6" = 0 ] && [ "$c7" = 0 ] && [ "$c8" = 0 ] && [ "$c9" = 0 ]

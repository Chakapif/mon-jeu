#!/bin/bash
# essai_reel.sh <dossier du rapport> [cas…] : ferme le vrai jeu, avec une fenêtre (écran virtuel), et ouvre ce qu'il a
# rangé. Compte « Élodie Müller » (accents et espace) dans un dossier neuf ; on cherche ensuite son nom, la machine, les
# dossiers et l'onglet privé dans tous les octets des archives. À lancer dans une copie du projet, sur le serveur.
# Cas : quitter croix mort accueil plantage muette vingt plein ferme jeu jeanzantest. Sans rien : tous. Code 0 si tout est OK.
set -uo pipefail
ici="$(cd "$(dirname "$0")" && pwd)"; projet="$(cd "$ici/../.." && pwd)"
rapport="$(mkdir -p "$1" && realpath "$1")"; shift
cas=("$@"); [ $# = 0 ] && cas=(quitter croix mort accueil plantage muette vingt plein ferme jeu jeanzantest)
neuf="$(mktemp -d)"; echecs=0
[ -e "$projet/override.cfg" ] && { echo "override.cfg existe déjà dans $projet"; exit 2; }
trap 'rm -f "$projet/override.cfg"; rm -rf "$neuf"' EXIT
printf '[autoload]\n\nPilote="*res://outils/dossiers_de_test/pilote_fermeture.gd"\n' > "$projet/override.cfg"
dire() { echo "[essai réel] $1 $2"; [ "$1" = OK ] || echecs=$((echecs+1)); }
compte="Élodie Müller"; machine="PC-SALON-7QX"
lancer() {  # lancer <nom> <maison> <options du pilote…>
	local nom=$1 maison=$2 debut code; shift 2
	mkdir -p "$maison/Documents" "$rapport/$nom"
	debut=$(date +%s%3N)
	timeout --kill-after=10 1200 xvfb-run -a -s "-screen 0 1280x720x24 +extension GLX -nolisten tcp" env -u MON_JEU_RELANCE \
		HOME="$maison" USER="$compte" LOGNAME="$compte" USERNAME="$compte" HOSTNAME="$machine" COMPUTERNAME="$machine" XDG_DATA_HOME="$maison/.local/share" \
		XDG_CONFIG_HOME="$maison/.config" XDG_CACHE_HOME="$maison/.cache" LIBGL_ALWAYS_SOFTWARE=1 \
		bash -c '[ -n "$1" ] && trap "" XFSZ; shift; exec "$@"' _ "${PLEIN:-}" \
		godot --path "$projet" --rendering-method gl_compatibility --audio-driver Dummy -- --dossier-de-test --photos="$rapport/$nom" "$@" \
		2>&1 | cat > "$rapport/$nom/sortie.txt"
	code=${PIPESTATUS[0]}
	grep '^\[fermeture\]\|dossier de test\]' "$rapport/$nom/sortie.txt" | sed 's/^\[PARTIE\] //'
	python3 -I -c 'import glob,json,sys,zipfile
for z in glob.glob(sys.argv[1] + "/**/*.zip", recursive=True):
    p = json.loads(zipfile.ZipFile(z).read("partie.json")); print("[essai réel] partie.json :", {k: p[k] for k in ("titre", "duree_s", "fermeture", "morts", "cartes", "messages", "captures")})' "$maison"
	grep -q '^\[fermeture\] ECHEC' "$rapport/$nom/sortie.txt" && dire ECHEC "$nom : le pilote a vu un échec"
	grep -q 'SCRIPT ERROR' "$rapport/$nom/sortie.txt" && { dire ECHEC "$nom : erreur de script"; grep -A3 'SCRIPT ERROR' "$rapport/$nom/sortie.txt" | head -8; }
	local clic; clic=$(grep -o 'fermer à [0-9]*' "$rapport/$nom/sortie.txt" | grep -o '[0-9]*')
	[ -n "$clic" ] && echo "[essai réel] $nom : le programme a disparu $(( $(date +%s%3N) - clic )) ms après « Fermer »"
	return $code
}
archives() { find "$1" -name '*dossier-de-test*.zip' | sort; }
controler() {  # controler <nom> <maison> <nombre d'archives> <captures> <mot attendu dans messages.txt>
	local nom=$1 maison=$2; local -a z; mapfile -t z < <(archives "$maison")
	[ ${#z[@]} = "$3" ] && dire OK "$nom : $3 archive(s)" || dire ECHEC "$nom : ${#z[@]} archive(s), $3 attendue(s)"
	[ ${#z[@]} = 0 ] && return
	python3 -I - "$nom" "$4" "$5" "$compte" "$machine" "$maison" "$(id -un)" "$(cat /etc/hostname 2>/dev/null || echo)" "${z[@]}" <<'PY' || echecs=$((echecs+1))
import os, re, sys, unicodedata, zipfile
nom, captures, mot, compte, machine, maison, moi, ici, *zips = sys.argv[1:]
dedans = {}
for c in zips:
    with zipfile.ZipFile(c) as z:
        for n in z.namelist():
            dedans[os.path.basename(c) + ":" + n] = z.read(n)
interdits = {compte, unicodedata.normalize("NFD", compte), "Müller", "Muller", "lodie", machine, maison, os.path.basename(maison), "secret de l onglet deux"}
entiers = {m for m in (moi, ici) if len(m) >= 3}
restes = []
for n, octets in dedans.items():
    texte = (n + "\n" + octets.decode("utf-8", "replace")).lower()
    restes += [(n, m) for m in interdits if m and (m.lower() in texte or m.lower().encode() in octets.lower())]
    if not n.endswith(".jpg"):
        restes += [(n, "(compte ou machine du serveur)") for m in entiers if re.search(r"(?<![A-Za-z0-9])" + re.escape(m.lower()) + r"(?![A-Za-z0-9])", texte)]
images = [n for n in dedans if ":captures/" in n]
textes = "".join(o.decode() for n, o in dedans.items() if n.endswith(":messages.txt"))
ok = not restes and len(images) == int(captures) and mot in textes
print("[essai réel]", "OK" if ok else "ECHEC", f"{nom} : {len(restes)} reste(s) {restes[:3]}, {len(images)} capture(s) sur {captures}, message attendu {'là' if mot in textes else 'ABSENT'},",
      " + ".join(f"{os.path.getsize(c)/1e6:.2f} Mo" for c in zips), "|", ", ".join(sorted({n.split(':', 1)[1] for n in dedans if ':captures/' not in n})))
sys.exit(not ok)
PY
	mkdir -p "$rapport/$nom/archives"; cp "${z[@]}" "$rapport/$nom/archives/"
}
for c in "${cas[@]}"; do
	echo "=== $c"; m="$neuf/$c/$compte"
	case $c in
	quitter|croix|mort) lancer $c "$m" --fermeture=$c; dire "$([ $? = 0 ] && echo OK || echo ECHEC)" "$c : le jeu s'est fermé"; controler $c "$m" 1 1 "message numero 0" ;;
	accueil) lancer $c "$m" --fermeture=accueil; dire "$([ $? = 0 ] && echo OK || echo ECHEC)" "accueil : le jeu s'est fermé"; controler $c "$m" 1 0 "Aucun message" ;;
	muette) lancer $c "$m" --fermeture=quitter --messages=0 --captures=0; dire "$([ $? = 0 ] && echo OK || echo ECHEC)" "muette : le jeu s'est fermé"; controler $c "$m" 1 0 "Aucun message" ;;
	vingt) lancer $c "$m" --fermeture=quitter --captures=20; dire "$([ $? = 0 ] && echo OK || echo ECHEC)" "vingt : le jeu s'est fermé"; controler $c "$m" 1 20 "capture 19" ;;
	jeu) lancer $c "$m" --fermeture=quitter --carte-essayee=jeu; dire "$([ $? = 0 ] && echo OK || echo ECHEC)" "carte de jeu : le jeu s'est fermé"; controler $c "$m" 1 1 "message numero 0" ;;
	jeanzantest) lancer $c "$m" --fermeture=quitter --carte-essayee=jeanzantest; dire "$([ $? = 0 ] && echo OK || echo ECHEC)" "Jeanzantest : le jeu s'est fermé"; controler $c "$m" 1 0 "Aucun message" ;;
	plantage) lancer $c-1 "$m" --fermeture=plantage; [ "$(archives "$m" | wc -l)" = 0 ] && dire OK "plantage : aucune archive, le jeu a été coupé" || dire ECHEC "plantage : une archive déjà ?"
		sleep 26; lancer $c-2 "$m" --fermeture=regarder; controler $c "$m" 1 1 "message numero 0" ;;
	plein)  # au moment de fermer, aucun fichier ne dépasse plus 20 Ko (prlimit) : comme un disque plein
		PLEIN=1 lancer $c "$m" --fermeture=quitter --plein=20000; dire "$([ $? = 0 ] && echo OK || echo ECHEC)" "disque plein : le jeu s'est fermé quand même"
		[ "$(archives "$m" | wc -l)" = 0 ] && [ -z "$(find "$m" -name '*.partiel')" ] && dire OK "disque plein : rien à moitié écrit" || dire ECHEC "disque plein : il reste un morceau" ;;
	ferme) mkdir -p "$m/Documents"; chmod 500 "$m/Documents"
		lancer $c "$m" --fermeture=quitter; dire "$([ $? = 0 ] && echo OK || echo ECHEC)" "« Documents » interdit : le jeu s'est fermé"; chmod 700 "$m/Documents"
		archives "$m" | sed "s|$neuf||"; controler $c "$m" 1 1 "message numero 0" ;;
	esac
done
echo "[essai réel] $([ $echecs = 0 ] && echo "TOUT EST OK" || echo "$echecs ECHEC(S)")"
[ $echecs = 0 ]

#!/usr/bin/env bash
# montage.sh : colle des films de « filmer » bout a bout, un titre de 3 s avant chacun.
#   outils/films/montage.sh <sortie> <film>="Titre" [<film>="Titre" ...]
#   ex. : outils/films/montage.sh esprits griffon="1. Le Griffon (air)" kraken="2. Le Kraken (eau)"
# <sortie> et <film> : des noms, sans dossier ni .mp4, dans outils/films/videos/ (ou VIDEOS=<dossier>).
# Il faut ffmpeg (ou FFMPEG=<chemin>) et une police TrueType (POLICE=<fichier.ttf>).
# Les films ne sont pas reencodes : rapide, et sans perte.
set -eu
ici="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
[[ $# -ge 2 ]] || { sed -n '2,7p' "$0"; exit 2; }
VIDEOS="${VIDEOS:-$ici/videos}"
FFMPEG="${FFMPEG:-ffmpeg}"
POLICE="${POLICE:-$(ls "$ici"/../../assets/polices/alegreya/Alegreya[[]*.ttf | head -1)}"
command -v "$FFMPEG" >/dev/null || { echo "ffmpeg introuvable : installe-le, ou FFMPEG=<chemin>"; exit 2; }
[[ -f "$POLICE" ]] || { echo "police introuvable : POLICE=<fichier.ttf>"; exit 2; }
sortie="$1"; shift
[[ "$sortie" =~ ^[a-z][a-z0-9_-]*$ ]] || { echo "nom invalide : $sortie"; exit 2; }
travail="$(mktemp -d)"; trap 'rm -rf -- "$travail"' EXIT
cp -- "$POLICE" "$travail/police.ttf" # ffmpeg refuse les crochets dans un nom de police
n=0
for morceau in "$@"; do
	film="${morceau%%=*}"; titre="${morceau#*=}"
	[[ -s "$VIDEOS/$film.mp4" ]] || { echo "film absent : $film"; exit 3; }
	n=$((n + 1))
	printf '%s' "$titre" > "$travail/$n.txt"
	# Le titre, sur la premiere image du film, assombrie.
	nice "$FFMPEG" -hide_banner -loglevel error -y -i "$VIDEOS/$film.mp4" -frames:v 1 "$travail/$n.png"
	nice "$FFMPEG" -hide_banner -loglevel error -y -loop 1 -framerate 30 -t 3 -i "$travail/$n.png" \
		-f lavfi -t 3 -i anullsrc=r=48000:cl=stereo \
		-vf "eq=brightness=-0.25:saturation=0.5,drawtext=fontfile=$travail/police.ttf:textfile=$travail/$n.txt:fontsize=56:fontcolor=white:borderw=3:bordercolor=black:x=(w-text_w)/2:y=(h-text_h)/2,scale=out_range=tv:out_color_matrix=bt709,format=yuv420p" \
		-c:v libx264 -threads 2 -preset medium -crf 21 -colorspace bt709 -color_range tv -video_track_timescale 15360 \
		-c:a aac -b:a 160k "$travail/$n.mp4"
	printf "file '%s'\nfile '%s'\n" "$travail/$n.mp4" "$VIDEOS/$film.mp4" >> "$travail/liste.txt"
done
nice "$FFMPEG" -hide_banner -loglevel error -y -f concat -safe 0 -i "$travail/liste.txt" -c copy \
	-movflags +faststart "$travail/fini.mp4"
mv "$travail/fini.mp4" "$VIDEOS/$sortie.mp4"
"$FFMPEG" -hide_banner -i "$VIDEOS/$sortie.mp4" 2>&1 | grep -E "Duration" || true
ls -lh "$VIDEOS/$sortie.mp4"

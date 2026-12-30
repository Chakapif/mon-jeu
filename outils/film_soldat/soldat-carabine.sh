o=outils/film_soldat
if [ ! -f assets/soldat/carabine.glb ]; then
python3 $o/alleger.py '$BANQUE/f4b56daae8957b8a/fps_animated_carbine.zip' assets/soldat/carabine.glb 2048 | tail -1
python3 $o/renomme.py assets/soldat/carabine.glb arms=1024
godot --headless --path . --import > import.txt 2>&1; grep -aE "ERROR|carabine" import.txt | head -20
ls -la assets/soldat | grep carab
fi
bash $o/p.sh armes

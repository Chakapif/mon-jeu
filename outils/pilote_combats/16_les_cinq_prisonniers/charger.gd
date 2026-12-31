extends SceneTree
## =============================================================================
## charger.gd — Les modules des quêtes 16 à 18 se compilent-ils ? (dix secondes)
## =============================================================================
##   godot --headless --path . -s res://outils/pilote_combats/16_les_cinq_prisonniers/charger.gd
## Charge chaque fichier, sans jouer : « CHARGÉ » ou « ECHEC » par fichier, puis quitte.

const FICHIERS := [
	"res://outils/pilote_combats/16_les_cinq_prisonniers/mains.gd",
	"res://outils/pilote_combats/16_les_cinq_prisonniers/montee.gd",
	"res://outils/pilote_combats/16_les_cinq_prisonniers/sorcier.gd",
	"res://outils/pilote_combats/16_les_cinq_prisonniers/air.gd",
	"res://outils/pilote_combats/16_les_cinq_prisonniers/eau.gd",
	"res://outils/pilote_combats/16_les_cinq_prisonniers/feu.gd",
	"res://outils/pilote_combats/16_les_cinq_prisonniers/terre.gd",
	"res://outils/pilote_combats/16_les_cinq_prisonniers/foudre.gd",
	"res://outils/pilote_combats/16_les_cinq_prisonniers.gd",
	"res://outils/pilote_combats/17_morvan.gd",
	"res://outils/pilote_combats/18_le_nord_s_endort.gd",
]


func _initialize() -> void:
	var rates := 0
	for chemin: String in FICHIERS:
		var script := load(chemin) as GDScript
		var bon := script != null and script.can_instantiate()
		if not bon:
			rates += 1
		print("%s %s" % ["CHARGÉ" if bon else "ECHEC", chemin])
	print("modules : %d sur %d se compilent" % [FICHIERS.size() - rates, FICHIERS.size()])
	quit(1 if rates > 0 else 0)

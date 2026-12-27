extends SceneTree
## =============================================================================
## test_dragon_vie.gd — Trois vols de combat suffisent-ils à tuer le dragon vert ?
## =============================================================================
##   godot --headless --path . -s res://scripts/test_dragon_vie.gd
##
## Calcul sur les données de la carte d'essai : un joueur de niveau 1 (sans bonus
## de dégâts) agit la moitié de chaque vol et lance la plus forte capacité prête.
## Les explosions ne comptent pas.


func _initialize() -> void:
	var capacites := {}
	for fichier in ["res://scripts/bdd/data/capacites.json", "res://scripts/bdd/data/essai/capacites.json"]:
		for fiche in JSON.parse_string(FileAccess.get_file_as_string(fichier)):
			capacites.get_or_add(fiche["id"], {}).merge(fiche, true)
	var vol: float = JSON.parse_string(FileAccess.get_file_as_string(
			"res://scripts/bdd/data/vol.json"))["duree_combat"]
	var vie: int = JSON.parse_string(FileAccess.get_file_as_string(
			"res://scripts/bdd/data/dragon_combat.json"))["points_de_vie"]

	var pret := {}
	var temps := 0.0
	var agi := 0.0
	var total := 0
	while temps < vol and agi < vol / 2.0:
		var choix := {}
		for id in capacites:
			var fiche: Dictionary = capacites[id]
			if fiche.has("degats") and pret.get(id, 0.0) <= temps \
					and fiche["degats"] > choix.get("degats", 0):
				choix = fiche
		if choix.is_empty():
			temps += 0.05
			continue
		var geste: float = choix["duree_action"] + choix.get("incantation_s", 0.0)
		total += int(choix["degats"])
		pret[choix["id"]] = temps + float(choix["delai_recharge"])
		temps += geste
		agi += geste
	var reussi := 3 * total >= vie
	print("%s trois vols : %d dégâts par vol, %d en tout, pour %d de vie"
			% ["[OK]" if reussi else "[ECHEC]", total, 3 * total, vie])
	quit(0 if reussi else 1)

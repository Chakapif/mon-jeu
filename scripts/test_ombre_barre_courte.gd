extends "res://scripts/test_boss_final_sorcier.gd"
## =============================================================================
## test_ombre_barre_courte.gd — Ton ombre, née d'un héros qui sait peu de sorts
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_ombre_barre_courte.gd
## Depuis que tout s'apprend dans l'arbre, la barre copiée peut être vide, ou sans parade. L'ombre
## naît quand même, rejoint le héros et l'attaque autant qu'avant ; sans parade, elle ne lève pas de
## bouclier. À l'arc, ses flèches partent ; celles qui touchent se comptent, sans juger.
## Et un coup doré non paré ne dit rien à l'écran pendant ce combat, seulement au journal.

const BancTalents := preload("res://scripts/banc_talents.gd")
const CoupDore := preload("res://scripts/coup_dore.gd")
## « comme avant » : les six sorts d'un héros d'avant l'arbre, parade comprise, pour comparer.
const BARRES := {"comme avant": ["coup_puissant", "blocage", "dash", "lancer_poignards", "boule_de_feu", "foudre"], "vide": [], "un seul sort": ["coup_puissant"],
	"pleine, sans parade": ["coup_puissant", "dash", "soin", "boule_de_feu", "roulade", "lancer_poignards"]}


func _morceau() -> Array:
	return ["ton_ombre"]


func _tester_ton_ombre() -> void:
	var joueur := root.get_node("Joueur")
	for arme: String in ["epee", "arc"]:
		joueur.inventaire.ajouter(arme)
		joueur.equiper("arme", arme)
		for nom: String in BARRES:
			print("\n-- %s, barre %s --" % [arme, nom])
			BancTalents.savoir(joueur, BARRES[nom])
			await _une_ombre(BARRES[nom])
	await _le_message()


func _une_ombre(sorts: Array) -> void:
	await _dresser(0)
	var barre: Array = _personnage.sorts.obtenir_barre().filter(func(id: String) -> bool: return id != "")
	_verifier(barre.size() == sorts.size() and sorts.all(func(id: String) -> bool: return id in barre), "la barre du héros : %s" % [barre])
	var magie: Node3D = _sorcier.magies["ombre"]
	_verifier(magie.lancer_le_grand() and magie.ombres.size() == 1, "elle se détache du joueur")
	var ombre: CharacterBody3D = magie.ombres[0]
	print("        elle sait : %s" % [ombre.sorts.map(func(s: Dictionary) -> String: return str(s["id"]))])
	_verifier(not ombre.sorts.is_empty(), "elle a au moins un coup")
	_poser(Vector3(9.0, 0.0, 12.0))
	var vie := _personnage.obtenir_pv()
	var garde := false
	var depart := ombre.global_position
	var loin := 0.0
	var coups := [0]
	ombre.coup_donne.connect(func() -> void: coups[0] += 1)
	var vues := {}
	for i in 60 * 12:
		await physics_frame
		for tir: Node in get_nodes_in_group("projectiles_ennemis"):
			vues[tir.get_instance_id()] = [tir.global_position - HAUT, snappedf(_plat(tir.global_position - _joueur.global_position), 0.1)]
		garde = garde or ombre.bouclier_leve()
		loin = maxf(loin, _plat(ombre.global_position - depart))
	print("        en 12 s : %d coups, %d de vie prise, %.1f m de marche ; héros en %s, ombre en %s ; tirs, où ils finissent : %s" % [coups[0],
		vie - _personnage.obtenir_pv(), loin, _joueur.global_position - HAUT, ombre.global_position - HAUT, vues.values()])
	_verifier(coups[0] >= 2, "elle attaque : %d coups en 12 s" % coups[0])
	_verifier(not garde or "blocage" in sorts, "sans parade chez le héros, elle ne lève pas de bouclier")


func _plat(ecart: Vector3) -> float:
	return (ecart * Vector3(1, 0, 1)).length()


# Le combat final en cours, et le même coup hors de lui.
func _le_message() -> void:
	print("\n-- Un coup doré non paré --")
	BancTalents.savoir(root.get_node("Joueur"), [])
	var lignes: Array[String] = []
	root.get_node("Debug").ligne_notee.connect(func(ligne: String) -> void: lignes.append(ligne))
	_neant.free()
	_neant = null
	_sorcier = null
	for final: bool in [true, false]:
		var signe := Node.new()
		if final:
			signe.add_to_group(CoupDore.COMBAT_FINAL)
		root.add_child(signe)
		if _joueur.has_meta(CoupDore.DIT):
			_joueur.remove_meta(CoupDore.DIT)
		_combat.interrompre()
		lignes.clear()
		_verifier(CoupDore.toucher(_joueur, "essai", "un ennemi", false), "%s : étourdi" % ["combat final" if final else "ailleurs"])
		_verifier(lignes.any(func(l: String) -> bool: return "dit à l'écran : la parade" in l) != final
			and lignes.any(func(l: String) -> bool: return "pendant le combat final" in l) == final,
			"%s %s" % ["rien à l'écran, une ligne au journal" if final else "dit à l'écran", lignes])
		signe.free()
		await _secondes(2.0)

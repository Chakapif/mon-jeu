extends "res://scripts/test_boss_final_sorcier.gd"
## =============================================================================
## test_ombre_barre_courte.gd — Ton ombre, née d'un héros qui sait peu de sorts
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_ombre_barre_courte.gd
## Depuis que tout s'apprend dans l'arbre, la barre copiée peut être vide, ou sans parade. L'ombre
## naît quand même, rejoint le héros et le blesse ; sans parade, elle ne lève pas de bouclier.
## Et un coup doré non paré ne dit rien à l'écran pendant ce combat, seulement au journal.

const BancTalents := preload("res://scripts/banc_talents.gd")
const CoupDore := preload("res://scripts/coup_dore.gd")
const BARRES := {"vide": [], "un seul sort": ["coup_puissant"],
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
	for i in 60 * 12:
		await physics_frame
		garde = garde or ombre.bouclier_leve()
		loin = maxf(loin, _plat(ombre.global_position - depart))
	_verifier(_personnage.obtenir_pv() < vie, "en 12 s, elle blesse le héros (%d), après %.1f m de marche" % [vie - _personnage.obtenir_pv(), loin])
	_verifier(not garde, "le héros ne sait pas parer : elle non plus")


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

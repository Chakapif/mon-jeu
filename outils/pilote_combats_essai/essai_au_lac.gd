extends "res://outils/pilote_alpha.gd"
## essai_au_lac.gd — Une partie fabriquée, ouverte à l'étape « dragon » de la 16 : les deux dragons de l'histoire
## sont-ils au lac ? Dit leur état à l'ouverture, puis du bord du lac, où le héros va à pied. ESSAI CIBLÉ.

const RIVE := Vector3(67.0, 0.0, -98.0)
const Coulisses := preload("res://scripts/coulisses.gd")


func _jouer_l_histoire() -> void:
	_cle_en_cours = _histoire.deroulement.cle_de_l_etape()
	await _attendre(6.0)
	_dire("à l'ouverture")
	var balise := Node3D.new()
	_scene.add_child(balise)
	balise.global_position = _au_sol(RIVE)
	await _aller_vers(balise, 4.0, 120.0)
	_dire("arrivé au lac")
	await _attendre(25.0)
	_dire("au lac depuis 25 s")
	quit(0)


func _dire(quand: String) -> void:
	var vus: PackedStringArray = []
	var la := 0
	for e: Node in root.find_children("*", "Node3D", true, false):
		var d: Variant = e.get("donnees")
		if not (e.name == "BossDragon" or e.name.begins_with("DragonVolant") or d is Dictionary and str(d.get("id", "")) in ["dragon_boss", "vorndrak"]):
			continue
		var cache: bool = Coulisses.y_est(e) or not (e as Node3D).is_visible_in_tree() or not e.can_process()
		la += int(not cache)
		vus.append("%s en %s : %s" % [e.name, _arrondi((e as Node3D).global_position), "caché, hors du jeu" if cache else "PRÉSENT"])
	print("AU LAC | %s | héros en %s | %s | duel en cours : %s | %s" % [quand, _arrondi(_joueur.global_position), "aucun dragon présent" if la == 0 else "FAUTE : %d dragon(s) présent(s)" % la,
		"OUI" if get_first_node_in_group("duel_dragons") != null and get_first_node_in_group("duel_dragons").can_process() and la > 0 else "non", " ; ".join(vus) if not vus.is_empty() else "aucun nœud de dragon"])

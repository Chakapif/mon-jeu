extends "res://outils/pilote_alpha.gd"
## essai_orages.gd — Quête 7 : le gardien, avec la tour de guet entre eux. Le héros est POSÉ une fois derrière
## la tour, là où celui de 051808 est mort (déclaré) ; ensuite, le pilote joue seul, avec ses touches.
## À l'écran de sortie : en combien de temps il revoit le gardien. ESSAI CIBLÉ, NE PROUVE PAS UNE QUÊTE.

const DERRIERE := Vector3(-114.4, 1.0, 56.6)


func _jouer_l_histoire() -> void:
	print("ESSAI CIBLÉ | le gardien des orages, tour entre eux | héros posé une fois | NE PROUVE PAS UNE QUÊTE")
	_guetter()
	await super()


func _guetter() -> void:
	var lieu: Node = null
	while lieu == null or str(lieu.get("etape")) != "combat":
		await _attendre(0.5)
		for n: Node in get_nodes_in_group(&"lieux_vivants"):
			if str(n.get("id")) == "orages":
				lieu = n
	await _attendre(5.0)
	_joueur.global_position = _au_sol(DERRIERE) + Vector3.UP * 0.2
	_joueur.velocity = Vector3.ZERO
	var depuis := _temps
	print("ORAGES | posé derrière la tour en %s, gardien en %s" % [_arrondi(_joueur.global_position), _arrondi(lieu.gardien.global_position)])
	var vu := 0
	while _temps - depuis < 40.0 and vu < 4:
		await _attendre(0.25)
		if not is_instance_valid(lieu.gardien) or _joueur.get_node("CombatJoueur").get("mort") == true:
			break
		var rayon := PhysicsRayQueryParameters3D.create(_joueur.global_position + Vector3.UP, lieu.gardien.global_position + Vector3.UP * 1.5)
		rayon.exclude = [_joueur.get_rid()]
		var choc := _joueur.get_world_3d().direct_space_state.intersect_ray(rayon)
		vu = vu + 1 if choc.is_empty() or choc["collider"] is CharacterBody3D else 0
	print("ORAGES | %s en %.1f s, héros en %s" % ["revu" if vu >= 4 else "PAS REVU", _temps - depuis, _arrondi(_joueur.global_position)])

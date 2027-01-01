extends "res://scripts/mondes/labyrinthe/piege.gd"
## =============================================================================
## boule.gd — La boule de pierre : on retire la cale, il marche sur la dalle, elle dévale
## =============================================================================
## Le premier des cinq pièges du labyrinthe (piege.gd dit ce qu'ils ont en commun). La
## boule attend au fond d'une impasse, calée ; la dalle est dans la case d'après. La cale
## retirée (le geste), un pied sur la dalle la lâche : elle dévale le couloir et fauche les
## jambes de Talos, qui tombe à genoux. Sous le héros, elle part pareil, et c'est lui
## qu'elle écrase s'il ne l'esquive pas.
##
## La boule est le rocher qui roule du jeu (rocher_roulant.gd), et son allure aussi :
## provisoire, en attendant une vraie boule de tombeau choisie en galerie.

const ROCHER := preload("res://scenes/essais/rocher_roulant.tscn")
const Roule := preload("res://scripts/mondes/labyrinthe/pieges/boule_qui_roule.gd")

var boule: RigidBody3D

var _cale: MeshInstance3D


func _batir() -> void:
	boule = ROCHER.instantiate()
	boule.set_script(Roule)
	monde.add_child(boule)
	boule.poser($Mecanisme.to_global(Vector3(0.0, 0.0, -float(fiche["fond_m"]))))
	var devant: float = boule.rayon() - float(fiche["fond_m"])
	# Deux pierres la tiennent de chaque côté, la cale de bronze devant.
	for cote: float in [-1.0, 1.0]:
		var pierre := MeshInstance3D.new()
		var bloc := BoxMesh.new()
		bloc.size = Vector3(0.7, 0.9, 2.6)
		pierre.mesh = bloc
		pierre.position = Vector3(cote * (boule.rayon() + 0.2), 0.45, -float(fiche["fond_m"]))
		pierre.material_override = _pierre
		$Mecanisme.add_child(pierre)
	_cale = MeshInstance3D.new()
	var coin := PrismMesh.new()
	coin.size = Vector3(2.2, 0.8, 1.1)
	_cale.mesh = coin
	_cale.position = Vector3(0.0, 0.4, devant + 0.25)
	_cale.material_override = _metal
	$Mecanisme.add_child(_cale)


func _ou_est_le_geste() -> Vector3:
	return Vector3(0.0, 0.0, boule.rayon() - float(fiche["fond_m"]) + 0.6)


# La cale est jetée de côté : plus rien ne retient la boule que la dalle.
func _armer() -> void:
	var jet := create_tween().set_parallel()
	jet.tween_property(_cale, "position", _cale.position + Vector3(2.9, -0.15, 0.4), 0.35)
	jet.tween_property(_cale, "rotation", Vector3(0.0, 0.9, 1.3), 0.35)


func _partir(_sous: String) -> void:
	boule.epargnes = [combat.cible]
	boule.arrete.connect(_sur_arret)
	boule.lancer(sens(), float(fiche["vitesse_m_s"]))


func _physics_process(delta: float) -> void:
	super(delta)
	if etat != Etat.PARTI or not is_instance_valid(boule) or not boule.roule:
		return
	for pied: Vector3 in combat.pieds():
		var ecart := (pied - boule.global_position) * Vector3(1, 0, 1)
		if ecart.length() < boule.rayon() + float(fiche["fauche_m"]) and prendre_talos():
			_noter("la boule lui fauche les jambes, après %.0f m" % boule.bilan["metres"])
			_eclater()
			return


func _sur_arret(bilan: Dictionary) -> void:
	if etat == Etat.PARTI:
		_noter("la boule s'arrête après %.0f m : %d héros et %d ennemi(s) écrasés" % [bilan["metres"], bilan["heros"], bilan["ennemis"]])
		_eclater()


func _eclater() -> void:
	if is_instance_valid(boule):
		Poussiere.souffler(monde, monde.to_local(boule.global_position), Vector3.ONE * boule.rayon() * 0.7, 22, 2.6)
		_sonner_ici("rocher_casse", boule.global_position)
		boule.queue_free()
	boule = null
	finir()


func _sonner_ici(son: String, ou: Vector3) -> void:
	var sons := get_node_or_null("/root/Sons")
	if sons != null:
		sons.jouer(son, ou)


func retirer() -> void:
	if is_instance_valid(boule):
		boule.queue_free()
	super()

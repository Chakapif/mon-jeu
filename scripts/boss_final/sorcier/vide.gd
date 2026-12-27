extends "res://scripts/boss_final/sorcier/magie.gd"
## =============================================================================
## vide.gd — La magie du vide : il n'y a plus de haut ni de bas
## =============================================================================
## Rouge, l'IMPLOSION : un point aspire, puis éclate. Jaune, l'ORBE : il avale les tirs
## et vient sur le joueur ; paré, il repart sur le Sorcier. Son grand sort, la
## BASCULE, revient tout le temps : c'est sorcier_neant.gd qui tient son horloge et
## terrain.gd qui retourne les dalles.

var _visee: CharacterBody3D
var _centre: Vector3
var _coeur: MeshInstance3D
var _depart: Vector3
var _rendu: MeshInstance3D  # l'orbe paré, qui repart sur lui


func annoncer(sorte: String) -> void:
	_visee = cible()
	var boule := SphereMesh.new()
	boule.radius = 0.5
	boule.height = 1.0
	if sorte == "rouge":
		_centre = sous(_visee)
		rond(reglages["implosion"]["rayon"], Color(couleur("rouge"), 0.4)).global_position = _centre
		_coeur = dessiner(boule, Color.BLACK)
		_coeur.global_position = _centre + Vector3.UP
		sorcier.jouer("Spell2")
		return
	boule.radius = reglages["orbe"]["rayon"]
	boule.height = boule.radius * 2.0
	_depart = sorcier.global_position + Vector3.UP * sorcier.taille * 0.7
	_coeur = dessiner(boule, couleur("jaune"))
	_coeur.global_position = _depart
	sorcier.jouer("Staff_Attack")


func suivre(sorte: String, part: float, delta: float) -> void:
	if sorte == "rouge":
		_coeur.scale = Vector3.ONE * lerpf(0.5, 3.0, part)
		_aspirer(delta)
	elif OutilsJoueur.vivant(_visee):
		# Il arrive toujours pile à la fin de l'annonce, où que coure le joueur.
		_coeur.global_position = _depart.lerp(_visee.global_position + Vector3.UP, part * part)
		_avaler_les_tirs()


func frapper(sorte: String) -> void:
	if sorte == "rouge":
		effacer_les_dessins()
		_imploser()
	else:
		_livrer_l_orbe()


func couper() -> void:
	super()
	if is_instance_valid(_rendu):
		_rendu.queue_free()  # son voyage s'arrête avec lui


# --- Rouge : l'implosion -----------------------------------------------------------

func _aspirer(delta: float) -> void:
	var fiche: Dictionary = reglages["implosion"]
	for joueur in vivants():
		var vers: Vector3 = (_centre - joueur.global_position) * Vector3(1, 0, 1)
		if vers.length() > 0.5 and vers.length() < float(fiche["portee_aspiration"]):
			joueur.move_and_collide(vers.normalized() * float(fiche["aspiration"]) * delta)


func _imploser() -> void:
	var fiche: Dictionary = reglages["implosion"]
	EffetsSorts.explosion(sorcier.get_parent(), _centre, fiche["rayon"])
	sonner("implosion", _centre)
	for joueur in vivants():
		if ((joueur.global_position - _centre) * Vector3(1, 0, 1)).length() <= float(fiche["rayon"]):
			punir(joueur, fiche["erreur"])


# --- Jaune : l'orbe ------------------------------------------------------------------

func _avaler_les_tirs() -> void:
	for tir: Node3D in get_tree().get_nodes_in_group("projectiles_joueur"):
		if tir.global_position.distance_to(_coeur.global_position) <= float(reglages["orbe"]["avale_a"]):
			tir.queue_free()
			_coeur.scale *= 1.15


func _livrer_l_orbe() -> void:
	sonner("orbe", _coeur.global_position)
	if not OutilsJoueur.vivant(_visee):
		effacer_les_dessins()
	elif pare(_visee):
		sorcier.noter("orbe paré")
		_rendu = _coeur
		_dessins.erase(_rendu)
		var retour := _rendu.create_tween()
		retour.tween_property(_rendu, "global_position",
			sorcier.global_position + Vector3.UP * sorcier.taille * 0.5, reglages["orbe"]["retour_s"])
		retour.tween_callback(_rendre_l_orbe)
	else:
		effacer_les_dessins()
		punir(_visee, reglages["orbe"]["erreur"])


func _rendre_l_orbe() -> void:
	EffetsSorts.explosion(sorcier.get_parent(), _rendu.global_position, sorcier.taille * 0.5)
	_rendu.queue_free()
	sorcier.jouer("RecieveHit")
	sorcier.subir_degats(ceili(sorcier.personnage.obtenir_pv_max() * float(reglages["orbe"]["part_de_vie"])))

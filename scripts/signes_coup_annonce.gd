extends Node
## =============================================================================
## signes_coup_annonce.gd — Le cercle, le geste et les sons d'un gros coup
## =============================================================================
## Posé par coup_annonce.gd, dont il suit les signaux. Le cercle a exactement la
## taille de ce qui touche ; il se remplit jusqu'à l'impact.

const Etourdissement := preload("res://scripts/etourdissement.gd")
const SigneEtourdi := preload("res://scripts/signe_etourdi.gd")
const EffetsDanger := preload("res://scripts/effets_danger.gd")
const EffetsHeros := preload("res://scripts/effets_heros/effets_heros.gd")

var _ennemi: CharacterBody3D
var _coup: Node
var _cercle: Node3D
var _relief: Node3D  # le sol qui cède, avec « effets_heros »


func _ready() -> void:
	_coup = get_parent()
	_ennemi = _coup.get_parent()
	_coup.commence.connect(_sur_debut)
	_coup.fini.connect(_sur_fin)
	_coup.ouvert.connect(_sur_ouvert)


func _sur_debut() -> void:
	var fiche: Dictionary = _coup.fiche
	var couleur := Color(str(Catalogue.reglages_controles()["annonces"]["parable" if fiche["parable"] else "imparable"]))
	_cercle = Node3D.new()
	_cercle.name = "Cercle"
	_cercle.top_level = true
	_ennemi.add_child(_cercle, true)
	_cercle.global_position = _coup.centre
	var zone: MeshInstance3D = EffetsDanger.disque(_cercle, fiche["rayon_m"], Color(couleur, 0.2))
	if EffetsHeros.actifs():
		_relief = EffetsHeros.annoncer(zone, _coup.centre, fiche["rayon_m"], fiche["annonce_s"], fiche["parable"])
	else:
		zone.create_tween().tween_property(zone.material_override, "albedo_color:a", 0.75, fiche["annonce_s"])
	# L'arme retombe à l'instant de l'impact.
	var geste: String = fiche.get("geste", _ennemi.anim_attaque)
	_ennemi._jouer(geste, true)
	var frappes: Dictionary = _ennemi.reglages_animation().get("frappes", {})
	_ennemi.lecteur.speed_scale = float(frappes.get(geste, fiche["annonce_s"])) / float(fiche["annonce_s"])
	_son("coup_annonce", _ennemi.global_position + Vector3.UP)


func _sur_fin(abattu: bool) -> void:
	for zone in _cercle.get_children():
		if zone == _relief:
			continue
		zone.remove_from_group("annonce_sol")
		zone.queue_free()
	if _relief != null:
		_relief.frapper() if abattu else _relief.annuler()
		_relief = null
	if not abattu:
		_cercle.queue_free()
		return
	if EffetsHeros.actifs():
		EffetsHeros.jouer(_ennemi.get_parent(), "choc_sol", _coup.centre + Vector3.UP * 0.1, Vector3.UP, _coup.centre.y)
	else:
		EffetsDanger.poussiere_ronde(_cercle, 0.4, _coup.fiche["rayon_m"], 0.8)
	get_tree().create_timer(1.5, false, true).timeout.connect(_cercle.queue_free)
	_son("coup_annonce_impact", _coup.centre)


# Il a manqué son coup : c'est le moment de frapper fort. Il titube ; sans
# « etourdi_sans_etoiles », des étoiles tournent au-dessus de lui.
func _sur_ouvert(duree: float) -> void:
	var titube := SigneEtourdi.actif()
	var signe: Node3D = Node3D.new() if titube else Etourdissement.creer_etoiles(false)
	signe.name = "Ouvert"  # là tant que le moment dure
	_ennemi.add_child(signe)
	var dure := signe.create_tween()
	if titube:
		SigneEtourdi.montrer(_ennemi, duree)
		dure.tween_interval(duree)
	else:
		signe.position = Vector3.UP * (_ennemi.collision.position.y * 2.0 + 0.3)
		signe.scale = Vector3.ONE * 1.6
		dure.tween_property(signe, "rotation:y", duree * 5.0, duree)
	dure.tween_callback(signe.queue_free)


func _son(evenement: String, ou: Vector3) -> void:
	var sons := get_node_or_null("/root/Sons")
	if sons != null:
		sons.jouer(evenement, ou)

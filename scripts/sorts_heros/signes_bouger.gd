extends Node
## =============================================================================
## signes_bouger.gd — Charge, téléportation, bouclier, soin et brûlure du feu, en réaliste
## =============================================================================
## À la place de signes_talents.gd quand « beaux_sorts » est allumé. Suit les signaux de
## sorts_talents.gd ; les recettes sont dans effets_sorts_heros.gd. Rien ici ne touche au jeu.
## La roulade n'est pas ici : c'est une esquive, dessinée avec le dash par effets_heros.gd.

const Anciens := preload("res://scripts/signes_talents.gd")
const CoupDonne := preload("res://scripts/coup_donne.gd")
const Effets := preload("res://scripts/sorts_heros/effets_sorts_heros.gd")
const ElanCharge := preload("res://scripts/elan_charge.gd")
const CORPS := "Knight"  # le modèle du héros, sous player.tscn

var _sorts: Node
var _combat: Node
var _joueur: CharacterBody3D
var _effets: Node:  # créé au premier besoin : beaux_sorts.gd naît après le héros
	get:
		if not is_instance_valid(_effets):
			_effets = Effets.de(self)
		return _effets
var _coque: MeshInstance3D
var _matiere_coque: ShaderMaterial
var _appel: Node3D             # la lumière du soin, pendant l'incantation
var _retour: Node3D            # les cristaux où il peut revenir
var _depart := Vector3.ZERO
var _laboure := Vector3.INF    # jusqu'où la charge a déjà marqué le sol


func _ready() -> void:
	name = "Signes"
	_sorts = get_parent()
	_combat = _sorts.get_parent()
	_joueur = _combat.get_parent()
	var elan := ElanCharge.new()
	elan.avec_poussiere = false
	_sorts.add_child.call_deferred(elan)
	_sorts.charge_commencee.connect(_sur_charge.bind(true))
	_sorts.charge_finie.connect(_sur_charge.bind(false))
	_sorts.heurte.connect(func(point: Vector3, sens: Vector3) -> void: _effets.heurter(_monde(), point, sens))
	_sorts.teleporte.connect(_sur_teleportation)
	_sorts.retour_change.connect(_sur_retour)
	_sorts.bulle_levee.connect(_lever_la_coque)
	_sorts.bulle_touchee.connect(_frapper_la_coque)
	_sorts.bulle_finie.connect(_briser_la_coque)
	_sorts.soigne.connect(func() -> void: _effets.faire_fleurir(_joueur))
	get_node("/root/Joueur").coup_donne.connect(_sur_blessure)


func _monde() -> Node3D:
	return _joueur.get_parent()


func _process(_delta: float) -> void:
	if _matiere_coque != null and _sorts.protege():
		_matiere_coque.set_shader_parameter("fin", clampf(1.0 - _sorts.reste_de_bulle() / Anciens.COQUE_FIN_S, 0.0, 1.0))
	var soigne: bool = _combat.incante() and _combat._incantation["effet"] == "soin"
	if soigne and not is_instance_valid(_appel):
		_appel = _effets.appeler_la_vie(_joueur, float(_combat._incantation["incantation_s"]))
	elif not soigne and is_instance_valid(_appel):
		_appel.duree = minf(_appel.duree, _appel.age + 0.35)  # ce qui est parti finit d'arriver
		_appel = null
	if _laboure != Vector3.INF and _joueur.global_position.distance_to(_laboure) > float(_effets.sorts["charge"]["pas_m"]):
		_labourer()


func _sur_charge(commence: bool) -> void:
	if commence:
		_laboure = _joueur.global_position
		_effets.s_elancer(_monde(), _laboure, -_combat._devant())
	elif _laboure != Vector3.INF:
		_labourer()
		_laboure = Vector3.INF


# Un sort de feu qui entame un corps le roussit.
func _sur_blessure(cible: Node3D, sort: String, _voulu: int, pris: int, evite: String, _critique: bool) -> void:
	if (pris > 0 or evite == CoupDonne.MANNEQUIN) and Catalogue.obtenir_capacite(sort).get("element", "") == "feu":
		_effets.roussir(cible)


func _labourer() -> void:
	var ici := _joueur.global_position
	if ici.distance_to(_laboure) > 0.3:
		_effets.labourer(_monde(), _laboure, ici)
	_laboure = ici


func _sur_teleportation(depart: Vector3, arrivee: Vector3, _au_retour: bool) -> void:
	_depart = depart
	var corps: Node3D = _joueur.get_node(CORPS)
	_effets.laisser_sa_forme(corps, depart, arrivee)
	_effets.arriver(_joueur, corps, arrivee)


func _sur_retour(possible: bool) -> void:
	if is_instance_valid(_retour):
		_effets.lacher_le_retour(_retour)
	_retour = null
	if possible:
		_retour = _effets.marquer_le_retour(_monde(), _depart, float(Catalogue.obtenir_capacite(_sorts.TELEPORTATION)["retour_s"]))


# --- Le bouclier magique : la coque de signes_talents.gd, dans une autre glace ---------------

func _lever_la_coque() -> void:
	if _coque != null:
		_coque.queue_free()
	_matiere_coque = _effets.matiere_de_coque()
	_coque = MeshInstance3D.new()
	_coque.name = "BouclierMagique"
	_coque.mesh = _effets.souffler_la_coque()
	_coque.material_override = _matiere_coque
	_coque.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_coque.position = Anciens.COQUE_CENTRE
	_coque.scale = Anciens.COQUE_TAILLE
	_joueur.add_child(_coque)
	_animer("leve", 0.0, 1.0, float(_effets.sorts["bouclier"]["leve_s"]))
	_effets.lever_la_coque(_joueur)


func _frapper_la_coque() -> void:
	if _coque == null:
		return
	_matiere_coque.set_shader_parameter("frappe", _d_ou_vient_le_coup())
	_animer("coup", 1.0, 0.0, 0.7)
	_effets.ecailler(_monde(), _coque.global_position - Vector3.UP * 0.6, 12, false)


# Du plus proche ennemi : c'est lui qui frappe, presque toujours.
func _d_ou_vient_le_coup() -> Vector3:
	var pres: Node3D = null
	for ennemi: Node3D in get_tree().get_nodes_in_group("ennemis"):
		if not ennemi.est_vivant():
			continue
		if pres == null or ennemi.global_position.distance_squared_to(_joueur.global_position) < pres.global_position.distance_squared_to(_joueur.global_position):
			pres = ennemi
	if pres == null:
		return Vector3(0.0, 0.1, 1.0)
	return (_coque.to_local(pres.global_position + Vector3.UP * 1.3)).normalized()


# Éclatée par un coup, elle part au loin ; finie, elle tombe autour de lui.
func _briser_la_coque(eclatee: bool) -> void:
	if _coque == null:
		return
	var coque := _coque
	var ici := coque.global_position
	_coque = null
	coque.reparent(_monde())
	coque.global_position = ici
	var duree := 0.8 if eclatee else 0.6
	_matiere_coque.set_shader_parameter("force", 1.6 if eclatee else 0.35)
	_matiere_coque.set_shader_parameter("efface", duree)
	_animer("eclate", 0.001, duree, duree).tween_callback(coque.queue_free)
	_matiere_coque = null
	_effets.ecailler(_monde(), ici - Vector3.UP * 0.6, int(_effets.sorts["bouclier"]["eclats"]) if eclatee else 14, eclatee)


func _animer(reglage: String, de: float, a: float, duree: float) -> Tween:
	var matiere := _matiere_coque
	var anime := _joueur.create_tween()
	anime.tween_method(func(v: float) -> void: matiere.set_shader_parameter(reglage, v), de, a, duree)
	return anime

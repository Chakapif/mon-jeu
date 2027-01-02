extends "res://scripts/herse.gd"
## =============================================================================
## lieu_porte.gd — Les deux battants de la porte du tombeau
## =============================================================================
## Les règles sont celles de la herse (herse.gd) : seuls les ennemis s'y heurtent, elle
## s'use et cède pareil. Ici, seulement ce qu'on voit : elle claque au début d'une manche,
## s'écarte devant le héros, et vole en éclats. Son cadre de pierre est dans lieu_salle.gd.

const PORTE := preload("res://assets/mines/decor/porte_naine.glb")
const GRANDE_OUVERTE := 95.0   # degrés, vers le dehors
const CLAQUE_S := 0.25         # pour se fermer
const OUVRE_S := 0.6
const APPROCHE_M := 7.0        # la première fois, elle s'ouvre devant le héros

var _battants: Array[Node3D] = []
var _ouverte := 0.0            # de 0 (fermée) à 1
var _deja_ouverte := false     # avant la première manche, elle est fermée

@onready var _heros: Node3D = _vagues.get_node("../Player")


func _construire() -> void:
	_grille = PORTE.instantiate()
	_grille.name = "Grille"
	_grille.rotation.y = PI / 2.0  # les poignées du côté du tombeau
	_grille.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	for pierre: String in ["Cadre", "Tympan"]:
		_grille.get_node(pierre).free()
	add_child(_grille)
	var hasard := RandomNumberGenerator.new()
	hasard.seed = 7
	for nom: String in ["BattantGauche", "BattantDroit"]:
		var battant: Node3D = _grille.get_node(nom)
		_battants.append(battant)
		for piece: Node3D in battant.get_children():
			# Enfoncée vers le tombeau, et de travers.
			var pli := Basis.from_euler(Vector3(hasard.randf_range(0.02, 0.09), 0.0, hasard.randf_range(-0.05, 0.05)))
			var pousse := Vector3(hasard.randf_range(-0.05, 0.05), 0.0, hasard.randf_range(0.05, 0.3))
			_barreaux.append({"noeud": piece, "droit": piece.transform, "seuil": hasard.randf_range(0.05, 0.6),
				"tordu": Transform3D(pli * piece.basis, piece.position + pousse)})


func _process(delta: float) -> void:
	super(delta)
	var voulue := _ouverture_voulue()
	if _ouverte != voulue:
		_ouvrir(move_toward(_ouverte, voulue, delta / (CLAQUE_S if voulue < _ouverte else OUVRE_S)))


func _ouverture_voulue() -> float:
	var heros := to_local(_heros.global_position)
	match etat:
		Etat.BAISSEE:  # juste le temps qu'il passe
			return 0.8 if absf(heros.x) < 2.2 and absf(heros.z) < _large / 2.0 + 0.2 and absf(heros.y) < _haute else 0.0
		Etat.LEVEE:
			_deja_ouverte = _deja_ouverte or heros.length() < APPROCHE_M or _quelqu_un_passe()
			return float(_deja_ouverte)
	return _ouverte


func _quelqu_un_passe() -> bool:
	return get_tree().get_nodes_in_group("ennemis").any(func(e: Node3D) -> bool:
		return distance(e.global_position) < 1.0)


func _ouvrir(part: float) -> void:
	_ouverte = part
	_battants[0].rotation_degrees.y = GRANDE_OUVERTE * part
	_battants[1].rotation_degrees.y = -GRANDE_OUVERTE * part


func _baisser() -> void:
	_deja_ouverte = true
	super()


# Les planches basculent vers le tombeau, restent un moment au sol, puis s'enfoncent.
func _tomber_en_morceaux() -> void:
	_ouvrir(0.0)
	var chute := _bouger().set_parallel()
	for barreau in _barreaux:
		var noeud: Node3D = barreau["noeud"]
		var duree := 0.35 + noeud.position.y * 0.09
		var ou := Vector3(noeud.position.x + randf_range(-0.4, 0.4), randf_range(0.08, 0.2), randf_range(0.6, 2.2) + noeud.position.y * 0.35)
		chute.tween_property(noeud, "position", ou, duree).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		chute.tween_property(noeud, "rotation", Vector3(PI / 2.0, randf_range(-0.5, 0.5), 0.0), duree)
	chute.chain().tween_interval(5.0)
	chute.chain().tween_property(_grille, "position:y", -0.6, 1.5)
	chute.chain().tween_callback(func() -> void: _grille.visible = false)

extends StaticBody3D
## =============================================================================
## dalle.gd — Une dalle suspendue : elle s'allume, porte, puis tombe
## =============================================================================
## Celles du chemin de mémoire et de l'échiquier. Tombée, elle ne porte plus personne ;
## revenir() la remet. Rien ne clignote : elle s'éclaire et s'éteint doucement.

const Formes := preload("res://scripts/boss_final/foudre/formes.gd")
const Calques := preload("res://scripts/calques.gd")
const EPAISSEUR := 0.4
const FONDU_S := 0.18
const CHUTE_S := 0.7

var case := Vector2i.ZERO
var tombee := false

var _cote := 3.0
var _pas := 3.0
var _lumiere: StandardMaterial3D
var _bord: MeshInstance3D
var _lueur := 0.0
var _voulue := 0.0
var _corps: Node3D
var _depuis_la_chute := 0.0


## [param cote] : ce qu'on voit ; [param pas] : ce qui porte. La dalle porte jusqu'au
## milieu du joint, pour qu'on coure d'une dalle à l'autre sans rien sentir.
func _init(cote := 3.0, pas := 3.0) -> void:
	_cote = cote
	_pas = pas
	collision_layer = Calques.DECOR
	collision_mask = 0


func _ready() -> void:
	var forme := BoxShape3D.new()
	forme.size = Vector3(_pas, EPAISSEUR, _pas)
	var collision := CollisionShape3D.new()
	collision.name = "Forme"
	collision.shape = forme
	collision.position.y = -EPAISSEUR / 2.0
	add_child(collision)
	_corps = Node3D.new()
	add_child(_corps)
	var dalle := Formes.modele("Dalle3", Formes.pierre(Formes.couleur("case")))
	dalle.scale = Vector3(_cote / Formes.DALLE_M, 1.0, _cote / Formes.DALLE_M)
	dalle.rotation.y = (case.x * 3 + case.y) % 4 * PI / 2.0
	_corps.add_child(dalle)
	# La foudre sort du sillon et couvre la pierre.
	var nappe := PlaneMesh.new()
	nappe.size = Vector2.ONE * (_cote - 0.2)
	_lumiere = Formes.lumineuse(Color(Formes.couleur("case"), 0.0))
	var lumiere := Formes.maille(nappe, _lumiere)
	lumiere.position.y = 0.02
	_corps.add_child(lumiere)
	var demi := _cote / 2.0 - 0.28
	_bord = Formes.sillon([PackedVector2Array([Vector2(-demi, -demi), Vector2(demi, -demi), Vector2(demi, demi),
		Vector2(-demi, demi), Vector2(-demi, -demi)])], 0.09, Formes.couleur("case"))
	_bord.position.y = 0.03
	_corps.add_child(_bord)
	_peindre()


## De 0 (sombre) à 1.
func eclairer(force: float) -> void:
	_voulue = force


func lueur() -> float:
	return _voulue


func tomber() -> void:
	if tombee:
		return
	tombee = true
	_depuis_la_chute = 0.0
	(get_node("Forme") as CollisionShape3D).set_deferred("disabled", true)


## Elle a l'air solide, mais ne porte personne : qui marche dessus passe au travers.
func creuser() -> void:
	(get_node("Forme") as CollisionShape3D).set_deferred("disabled", true)


func revenir() -> void:
	tombee = false
	_corps.position.y = 0.0
	_corps.scale = Vector3.ONE
	show()
	(get_node("Forme") as CollisionShape3D).set_deferred("disabled", false)


func _process(delta: float) -> void:
	if tombee and visible:
		_depuis_la_chute += delta
		_corps.position.y = -9.0 * _depuis_la_chute * _depuis_la_chute
		_corps.scale = Vector3.ONE * maxf(1.0 - _depuis_la_chute / CHUTE_S, 0.02)
		visible = _depuis_la_chute < CHUTE_S
	if _lueur != _voulue:
		_lueur = move_toward(_lueur, _voulue, delta / FONDU_S)
		_peindre()


func _peindre() -> void:
	_lumiere.albedo_color.a = _lueur * 0.75
	Formes.charger(_bord, Formes.RIEN, lerpf(0.4, 1.0, _lueur))

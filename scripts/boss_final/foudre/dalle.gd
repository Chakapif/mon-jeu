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
var _matiere: StandardMaterial3D
var _bord: StandardMaterial3D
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
	_matiere = Formes.metal(0.2)
	_matiere.emission_enabled = true
	_matiere.emission = Formes.couleur("case")
	var dalle := Formes.boite(Vector3(_cote, EPAISSEUR, _cote), _matiere)
	dalle.position.y = -EPAISSEUR / 2.0
	_corps.add_child(dalle)
	_bord = Formes.lumineuse(Color(Formes.couleur("case"), 0.35))
	for i in 4:
		var bord := Formes.boite(Vector3(_cote, 0.05, 0.08), _bord)
		bord.position = Vector3(0, 0.01, _cote / 2.0 - 0.04).rotated(Vector3.UP, i * PI / 2.0)
		bord.rotation.y = i * PI / 2.0
		_corps.add_child(bord)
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
	_matiere.emission_energy_multiplier = _lueur * 1.6
	_bord.albedo_color.a = lerpf(0.35, 1.0, _lueur)

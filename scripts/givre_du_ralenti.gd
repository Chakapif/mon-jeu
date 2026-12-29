extends Node3D
## =============================================================================
## givre_du_ralenti.gd — Un ennemi ralenti : le givre lui prend le corps
## =============================================================================
## Posé par signes_controles.gd, à la place du disque bleu, là où le système
## « effets_heros » est allumé. Visible : le givre gagne le corps. Caché : il fond.
## Même matière que la fiole de givre (effets_lances/givre_corps.gd), avec de quoi se voir
## de loin : de la neige sur les épaules et une brume froide aux pieds, qui le suit et ne
## ressemble à aucune zone. Ne change rien au jeu. Réglages : « ralenti » dans
## bdd/data/effets_lances.json.

const GivreCorps := preload("res://scripts/effets_lances/givre_corps.gd")
const MATIERE := preload("res://scripts/effets_lances/givre_corps.gdshader")
const NUAGES := preload("res://assets/effets/objets_lances/nuages.tres")
const Formes := preload("res://scripts/effets_lances/formes.gd")
const BRUME := preload("res://scripts/sorts_heros/brume_froide.gdshader")
const CHEMIN := "res://scripts/bdd/data/effets_lances.json"
const LOIN := 1000.0  # secondes : la fin n'est pas encore connue

static var _reglages := {}

var _matiere := ShaderMaterial.new()
var _brume: MultiMeshInstance3D  # à côté, pas dessous : elle se dissipe quand le givre fond
var _age := 0.0
var _fond_dans := 0.0  # secondes avant de rendre au corps ses matières


func _init() -> void:
	name = "Givre"
	_matiere.shader = MATIERE
	_matiere.set_shader_parameter("nuages", NUAGES)
	_matiere.set_shader_parameter("fond_s", GivreCorps.FOND_S)
	for nom: String in ["neige", "voile"]:
		_matiere.set_shader_parameter(nom, reglages()[nom])


static func reglages() -> Dictionary:
	if _reglages.is_empty():
		_reglages = JSON.parse_string(FileAccess.get_file_as_string(CHEMIN))["ralenti"]
	return _reglages


## Les petites volutes, en rond autour des pieds. [param ampleur] : plus de 1 pour un gros corps.
static func volutes(ampleur: float) -> MultiMeshInstance3D:
	var r: Dictionary = reglages()["brume"]
	var matiere := ShaderMaterial.new()
	matiere.shader = BRUME
	matiere.set_shader_parameter("nuages", NUAGES)
	matiere.set_shader_parameter("fond_s", GivreCorps.FOND_S)
	var quoi: Array[Dictionary] = []
	var nombre := int(r["nombre"])
	for i in nombre:
		var tirage := fposmod(i * 0.618, 1.0)
		var ecart := Vector3.RIGHT.rotated(Vector3.UP, TAU * i / nombre) * float(r["rayon_m"]) * lerpf(0.7, 1.15, tirage) * ampleur
		ecart.y = 0.14 * ampleur
		quoi.append({"place": Vector3.ZERO, "vers": ecart, "retard": tirage, "teinte": Color(Color(str(r["couleur"])), r["opacite"]),
			"base": Vector3.ONE * float(r["taille_m"]) * lerpf(0.8, 1.2, tirage) * ampleur})
	var brume := Formes.nuee(QuadMesh.new(), matiere, quoi, (float(r["rayon_m"]) + float(r["taille_m"])) * 1.5 * ampleur)
	brume.name = "BrumeFroide"
	return brume


func _ready() -> void:
	var epaisseur: Variant = get_parent().get("rayon_corps")
	_brume = volutes(clampf((float(epaisseur) if epaisseur != null else 0.0) / 0.6, 1.0, 3.0))
	_brume.visible = false
	get_parent().add_child.call_deferred(_brume)
	visibility_changed.connect(_sur_changement)
	_sur_changement()


func _process(delta: float) -> void:
	_age += delta
	_donner("age", _age)
	if visible:
		return
	_fond_dans -= delta
	if _fond_dans <= 0.0:
		_brume.visible = false
		set_process(false)


func _donner(nom: String, valeur: float) -> void:
	_matiere.set_shader_parameter(nom, valeur)
	_brume.material_override.set_shader_parameter(nom, valeur)


func _sur_changement() -> void:
	var corps := get_parent().get_node_or_null(GivreCorps.NOM)
	if visible:
		if corps == null:
			corps = GivreCorps.new()
			get_parent().add_child(corps)
		if corps._matiere != null and corps._matiere != _matiere:
			return  # la fiole ou un autre sort l'a déjà givré
		if not is_processing() or _fond_dans <= 0.0:
			_age = 0.0
			_donner("age", 0.0)
		_donner("fin_a", LOIN)
		_brume.visible = true
		corps.prendre(_matiere, LOIN)
		_fond_dans = GivreCorps.FOND_S
		set_process(true)
	elif corps != null and corps._matiere == _matiere:
		_donner("fin_a", _age)
		corps.prendre(_matiere, 0.0)

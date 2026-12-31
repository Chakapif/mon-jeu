extends Node
## =============================================================================
## lueur_dague.gd — Une belle dague sent venir les squelettes
## =============================================================================
## Sous Player, avec le système « styles » (main.gd). Un secret : rien dans le jeu n'en
## parle, ni texte, ni son. Chiffres : « lueur_dague » de bdd/data/styles.json.
## L'arme change de modèle quand elle change de main : elle est relue à chaque passage.

const ENTRE_DEUX_S := 0.3
const COULEUR := Color(0.35, 0.65, 1.0)
const FORCE := 0.55

var force := 0.0  # de 0 (éteinte) à 1
var _voulue := 0.0
var _attente := 0.0
var _matiere := StandardMaterial3D.new()

@onready var _heros: Node3D = get_parent()
@onready var _joueur: Node = get_node("/root/Joueur")
@onready var _fiche: Dictionary = Styles.reglages()["lueur_dague"]


func _init() -> void:
	name = "LueurDague"
	_matiere.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_matiere.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_matiere.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_matiere.albedo_color = Color(COULEUR, 0.0)


func _process(delta: float) -> void:
	_attente -= delta
	if _attente <= 0.0:
		_attente = ENTRE_DEUX_S
		_regarder()
	force = move_toward(force, _voulue, delta / float(_fiche["fondu_s"]))
	_matiere.albedo_color.a = force * FORCE


func _regarder() -> void:
	if not _est_belle(_joueur.personnage.equipement.obtenir("arme")):
		force = 0.0
		_voulue = 0.0
		return
	_voulue = 1.0 if _un_squelette_approche() else 0.0
	_poser(force > 0.0 or _voulue > 0.0)


func _est_belle(arme: String) -> bool:
	return Styles.sans_rarete(arme) in Styles.reglages()["dagues"] \
		and Catalogue.obtenir_objet(arme).get("rarete", "") in _fiche["raretes"]


func _un_squelette_approche() -> bool:
	for ennemi: Node3D in get_tree().get_nodes_in_group("ennemis"):
		if ennemi.donnees.get("famille", "") == _fiche["famille"] and ennemi.est_vivant() \
				and _heros.global_position.distance_to(ennemi.global_position) <= float(_fiche["rayon_m"]):
			return true
	return false


# Un autre éclat (le coup encaissé, le givre) garde sa place.
func _poser(allumee: bool) -> void:
	for tenu: Node in _heros.find_children("Equipement_arme", "BoneAttachment3D", true, false):
		for maille: MeshInstance3D in tenu.find_children("*", "MeshInstance3D", true, false):
			if maille.material_overlay == null and allumee:
				maille.material_overlay = _matiere
			elif maille.material_overlay == _matiere and not allumee:
				maille.material_overlay = null

extends Fantome
## =============================================================================
## fantome_eau.gd — Le fantôme du Kraken, avec le Sorcier : la tentacule
## =============================================================================
## La seule attaque apprise sur sa plateforme : une tentacule se dresse, une bande
## rouge suit le joueur, se fixe « verrou_s » avant le coup, et la tentacule s'y
## abat. On en sort au dash, ou d'un pas de côté.

const Kraken := preload("res://scripts/boss_final/eau/kraken.gd")
const ROUGE := Color(1.0, 0.15, 0.1)
const HAUTEUR_TOUCHEE := 3.0  # un saut n'évite rien

var _fiche: Dictionary
var _bras: Node3D
var _bande: MeshInstance3D
var _matiere: StandardMaterial3D
var _coup: Tween  # la tentacule qui s'abat


func _ready() -> void:
	super()
	_fiche = ReglagesBossFinal.lire("eau")["fantome"]
	_bras = Kraken.modele(Kraken.TENTACULE, float(_fiche["hauteur_m"]))
	_bras.top_level = true
	var spectre := StandardMaterial3D.new()
	spectre.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	spectre.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	spectre.albedo_color = Color(0.45, 0.9, 1.0, 0.45)
	for maille: MeshInstance3D in _bras.find_children("*", "MeshInstance3D", true, false):
		maille.material_override = spectre
	add_child(_bras)
	_matiere = StandardMaterial3D.new()
	_matiere.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_matiere.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var dalle := BoxMesh.new()
	dalle.size = Vector3(float(_fiche["largeur_m"]), 0.06, float(_fiche["longueur_m"]))
	dalle.material = _matiere
	_bande = MeshInstance3D.new()
	_bande.mesh = dalle
	_bande.top_level = true
	_bande.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_bande)
	_montrer(false)


## Vrai si [param point] (monde) est sous la tentacule.
func sous_la_tentacule(point: Vector3) -> bool:
	var ici := _bande.global_transform.affine_inverse() * point
	return absf(ici.x) <= float(_fiche["largeur_m"]) / 2.0 \
		and absf(ici.z) <= float(_fiche["longueur_m"]) / 2.0 and absf(ici.y) <= HAUTEUR_TOUCHEE


func _annoncer(joueur: Node3D) -> void:
	_montrer(true)
	_viser(joueur)
	_bras.reset_physics_interpolation()
	_bande.reset_physics_interpolation()


# La bande est centrée sur le joueur, la tentacule plantée à son bout, du côté du
# fantôme.
func _viser(joueur: Node3D) -> void:
	var vers := joueur.global_position - global_position
	vers.y = 0.0
	vers = vers.normalized() if vers.length() > 0.5 else Vector3.FORWARD
	_bande.global_transform = Transform3D(Basis.looking_at(-vers),
		joueur.global_position + Vector3.UP * 0.08)
	_bras.global_transform = Transform3D(Basis.looking_at(-vers),
		joueur.global_position - vers * float(_fiche["longueur_m"]) / 2.0)


func _physics_process(delta: float) -> void:
	if _attente > 0.0 and is_instance_valid(cible):
		var verrou := float(_fiche["verrou_s"])
		if _attente > verrou:
			_viser(cible)
			_bras.rotate_object_local(Vector3.BACK, sin(_attente * 5.0) * 0.12)
		_matiere.albedo_color = Color(ROUGE, 0.25 if _attente > verrou \
			else lerpf(0.65, 0.3, _attente / verrou))
	super(delta)


func _frapper(_joueur: Node3D) -> void:
	var duree := float(_fiche["balayage_s"])
	_coup = create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	_coup.tween_property(_bras, "rotation:x", _bras.rotation.x + PI / 2.0, 0.15)
	for joueur: Node3D in get_tree().get_nodes_in_group("joueur"):
		if sous_la_tentacule(joueur.global_position):
			Punitions.pour(self).appliquer(joueur, "eau", "fantome_kraken")
	await get_tree().create_timer(duree, false, true).timeout


func _effacer() -> void:
	_montrer(false)


# Une tentacule de 5 m, debout.
func _silhouette() -> Node3D:
	if _coup != null:
		_coup.kill()
	_bras.scale = Vector3.ONE * 5.0 / float(_fiche["hauteur_m"])
	return _bras


func _montrer(oui: bool) -> void:
	_bras.visible = oui
	_bande.visible = oui

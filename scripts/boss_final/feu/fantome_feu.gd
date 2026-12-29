extends Fantome
## =============================================================================
## fantome_feu.gd — Le fantôme du Phénix, avec le Sorcier : le coup d'aile
## =============================================================================
## La seule attaque apprise sur sa plateforme : après son cri, un anneau jaune se
## resserre sur le joueur. Bouclier levé quand il se ferme : rien. Sinon il est
## projeté en l'air.

const Phenix := preload("res://scripts/boss_final/feu/phenix.gd")
const Attaques := preload("res://scripts/boss_final/feu/attaques_feu.gd")

var _reglages: Dictionary
var _oiseau: Phenix
var _anneau: MeshInstance3D
var _depart := Vector3.ZERO
var _envol: Tween  # après le coup, il repart vers le ciel


func _ready() -> void:
	super()
	_reglages = ReglagesBossFinal.lire("feu")
	_oiseau = Phenix.new()
	_oiseau.top_level = true
	add_child(_oiseau)
	_oiseau.preparer(float(_reglages["phenix"]["envergure_m"]),
		Color(_reglages["vies"][0]["couleur"]), Color(_reglages["vies"][0]["couleur_bord"]), 0.45)
	_oiseau.a_un_reflet = false
	var tore := TorusMesh.new()
	tore.inner_radius = 0.9
	tore.outer_radius = 1.1
	var jaune := StandardMaterial3D.new()
	jaune.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	jaune.albedo_color = Color(_reglages["attaques"]["couleur_jaune"])
	tore.material = jaune
	_anneau = MeshInstance3D.new()
	_anneau.mesh = tore
	_anneau.top_level = true
	_anneau.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_anneau)
	_effacer()


func _annoncer(joueur: Node3D) -> void:
	_oiseau.visible = true
	_anneau.visible = true
	_oiseau.pose = Phenix.Pose.PLANE
	_depart = global_position + Vector3.UP * float(_reglages["fantome"]["hauteur_m"])
	_oiseau.global_position = _depart
	_oiseau.se_tourner(joueur.global_position - _depart)
	_oiseau.reset_physics_interpolation()
	_tenir_l_anneau(joueur, 0.0)
	_anneau.reset_physics_interpolation()


func _physics_process(delta: float) -> void:
	if _attente > 0.0 and is_instance_valid(cible):
		var duree := annonce_s if annonce_s > 0.0 \
			else float(ReglagesBossFinal.lire("commun")["fantome"]["annonce_s"])
		_tenir_l_anneau(cible, clampf(1.0 - _attente / duree, 0.0, 1.0))
		var approche := float(_reglages["fantome"]["approche_s"])
		if _attente < approche:
			_oiseau.pose = Phenix.Pose.FLECHE
			_oiseau.global_position = _depart.lerp(cible.global_position + Vector3.UP,
				1.0 - _attente / approche)
	super(delta)


func _tenir_l_anneau(joueur: Node3D, part: float) -> void:
	_anneau.global_transform = Transform3D(
		Basis.from_euler(Vector3(part * 3.0, part * 5.0, 0.0)).scaled(Vector3.ONE * lerpf(6.0, 1.6, part)),
		joueur.global_position + Vector3.UP * 0.9)


func _frapper(joueur: Node3D) -> void:
	_anneau.visible = false
	if joueur.get_node("CombatJoueur").bloque_le_coup():
		Punitions.pour(self).payer_la_parade(joueur, "eau", "fantome_phenix", self)
	elif Punitions.pour(self).appliquer(joueur, "eau", "fantome_phenix"):
		Attaques.projeter(joueur, float(_reglages["fantome"]["projette"]))
	# Il repart vers le ciel.
	_oiseau.pose = Phenix.Pose.PLANE
	_envol = create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	_envol.tween_property(_oiseau, "global_position", _depart + Vector3.UP * 20.0, 0.6)
	await get_tree().create_timer(0.6, false, true).timeout


func _effacer() -> void:
	_oiseau.visible = false
	_anneau.visible = false


# La moitié du vrai, ailes ouvertes.
func _silhouette() -> Node3D:
	if _envol != null:
		_envol.kill()
	_oiseau.pose = Phenix.Pose.PLANE
	_oiseau.scale = Vector3.ONE * 0.5
	return _oiseau

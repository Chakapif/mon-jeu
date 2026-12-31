extends Fantome
## =============================================================================
## fantome_feu.gd — Le fantôme du Phénix, avec le Sorcier : le coup d'aile
## =============================================================================
## La seule attaque apprise sur sa plateforme : après son cri, une lumière pâle monte du
## sol autour du joueur. Bouclier levé quand l'oiseau frappe : rien. Sinon il est projeté
## en l'air.

const Phenix := preload("res://scripts/boss_final/feu/phenix.gd")
const Attaques := preload("res://scripts/boss_final/feu/attaques_feu.gd")
const Annonce := preload("res://scripts/effets_zone/annonce.gd")
const CoupDore := preload("res://scripts/coup_dore.gd")

var _reglages: Dictionary
var _oiseau: Phenix
var _lumiere: Annonce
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
	_effacer()


func _annoncer(joueur: Node3D) -> void:
	_oiseau.visible = true
	_oiseau.pose = Phenix.Pose.PLANE
	_depart = global_position + Vector3.UP * float(_reglages["fantome"]["hauteur_m"])
	_oiseau.global_position = _depart
	_oiseau.se_tourner(joueur.global_position - _depart)
	_oiseau.reset_physics_interpolation()
	_lumiere = Annonce.sous(self, "phenix", joueur, _depart)


func _physics_process(delta: float) -> void:
	if _attente > 0.0 and is_instance_valid(cible):
		var duree := annonce_s if annonce_s > 0.0 \
			else float(ReglagesBossFinal.lire("commun")["fantome"]["annonce_s"])
		if is_instance_valid(_lumiere):
			_lumiere.accompagner(cible, clampf(1.0 - _attente / duree, 0.0, 1.0))
		var approche := float(_reglages["fantome"]["approche_s"])
		if _attente < approche:
			_oiseau.pose = Phenix.Pose.FLECHE
			_oiseau.global_position = _depart.lerp(cible.global_position + Vector3.UP,
				1.0 - _attente / approche)
	super(delta)


func _frapper(joueur: Node3D) -> void:
	if is_instance_valid(_lumiere):
		_lumiere.frapper()
	if joueur.get_node("CombatJoueur").bloque_le_coup():
		Punitions.pour(self).payer_la_parade(joueur, "eau", "fantome_phenix", self)
	elif Punitions.pour(self).appliquer(joueur, "eau", "fantome_phenix"):
		CoupDore.toucher(joueur, "fantôme du Phénix", "Phénix", false)
		Attaques.projeter(joueur, float(_reglages["fantome"]["projette"]))
	# Il repart vers le ciel.
	_oiseau.pose = Phenix.Pose.PLANE
	_envol = create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	_envol.tween_property(_oiseau, "global_position", _depart + Vector3.UP * 20.0, 0.6)
	await get_tree().create_timer(0.6, false, true).timeout


func _effacer() -> void:
	_oiseau.visible = false
	if is_instance_valid(_lumiere) and _lumiere.age < 0.0:
		_lumiere.annuler()


# La moitié du vrai, ailes ouvertes.
func _silhouette() -> Node3D:
	if _envol != null:
		_envol.kill()
	_oiseau.pose = Phenix.Pose.PLANE
	_oiseau.scale = Vector3.ONE * 0.5
	return _oiseau

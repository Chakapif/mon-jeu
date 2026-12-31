extends "res://scripts/boss_final/decor/portail_ancien.gd"
## =============================================================================
## portail_arche.gd — Le dessin d'une arche d'esprit, éteinte ou allumée (arche.gd)
## =============================================================================
## Éteinte : la pierre, le signe de l'esprit sur la clef, et ce qu'il a laissé dessus (plumes,
## glaçons, braises, sable, éclats), et une lueur froide pour rester visible à contre-jour.
## Il peut y en avoir dix à la fois : de loin, et pour l'ombre, un modèle bien plus léger.
## Réglages : « arches » dans decor.json.

const RANGS := ["air", "eau", "feu", "terre", "foudre"]     # comme dans emblemes.png
const ENFOUIE_M := 0.17        # le seuil a disparu sous la cendre, et les socles dépassent à peine
const PART_PIERRES := 0.65     # la part de l'allumage où les gravures s'embrasent

var _fiche: Dictionary = ReglagesBossFinal.lire("decor")["arches"]
var _depot: ShaderMaterial
var _animation: Tween
var _avance := 0.0


func _ready() -> void:
	duree_ouverture = _fiche["allumage_s"]
	super()
	visible = true


func ouvrir() -> void:
	noter("s'ouvre")
	_animer(1.0, duree_ouverture * (1.0 - _avance))
	_animation.tween_callback(ouvert.emit)
	_jouer(sons_ouverture)
	set_process(true)


func fermer() -> void:
	if _avance == 0.0:
		if _animation != null and _animation.is_running():
			noter("ne se ferme pas", "allumée dans cette image, elle finit de s'allumer")
		return
	noter("se ferme")
	_animer(0.0, duree_fermeture)
	_animation.tween_callback(_eteindre)


## Allumée, ou en train de s'allumer.
func allumee() -> bool:
	return _avance > 0.0 or (_animation != null and _animation.is_running())


func _eteindre() -> void:
	_jouer(sons_fermeture)
	set_process(false)
	ferme.emit()


func _animer(vers: float, duree: float) -> void:
	if _animation != null:
		_animation.kill()
	_animation = create_tween()
	_animation.tween_method(_montrer, _avance, vers, duree)


func _dresser_le_cadre() -> void:
	var propre: Dictionary = _fiche[lieu]
	_pierre.set_shader_parameter("emblemes", load(DOSSIER + "emblemes.png"))
	_pierre.set_shader_parameter("signe", float(RANGS.find(lieu)))
	_pierre.set_shader_parameter("depot", Color(str(propre["poussiere"])))
	_pierre.set_shader_parameter("part_depot", propre["part_poussiere"])
	_pierre.set_shader_parameter("brule", propre["brule"])
	_pierre.set_shader_parameter("part_mousse", propre["mousse"])
	_pierre.set_shader_parameter("montage", 1.0)
	_pierre.set_shader_parameter("veille", Color(str(_fiche["veille"])))
	_pierre.set_shader_parameter("enfouie", ENFOUIE_M)
	_pierre.set_shader_parameter("cendre", Color(str(ReglagesBossFinal.lire("decor")["sol"]["pierre"])))
	_depot = _faire("arche_depot", {"genre": RANGS.find(lieu), "bruit": load(DOSSIER + "bruit.png"),
		"veille": Color(str(_fiche["veille"])),
		"couleur": Color(str(propre["couleur"])), "bout": Color(str(propre["bout"]))})
	var loin: float = _fiche["loin_m"]
	_poser(_maillage("portail"), _pierre, Vector3.DOWN * ENFOUIE_M).visibility_range_end = loin
	_poser(_maillage("portail_loin"), _pierre, Vector3.DOWN * ENFOUIE_M).visibility_range_begin = loin
	_poser(_maillage("portail_loin"), _pierre, Vector3.DOWN * ENFOUIE_M).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	_poser(_maillage("depot_" + lieu), _depot, Vector3.DOWN * ENFOUIE_M)


# Les gravures d'abord, des pieds jusqu'à la clef, puis la nappe s'ouvre.
func _montrer(avance: float) -> void:
	_avance = avance
	_pierre.set_shader_parameter("allumage", clampf(avance / PART_PIERRES, 0.0, 1.0))
	_nappe.set_shader_parameter("ouverture", clampf((avance - PART_PIERRES) / (1.0 - PART_PIERRES), 0.0, 1.0))
	_depot.set_shader_parameter("eveil", avance)
	_voiles[0].visible = avance > PART_PIERRES
	_voiles[1].visible = avance > 0.0
	_lumiere.visible = avance > 0.0 and not endormi
	_lumiere.light_energy = float(_reglages["lumiere"]) * avance
	_eclairer(avance)


func _eclairer(force: float) -> void:
	super(force)
	if _avance == 0.0:
		_pierre.set_shader_parameter("eveil", 0.0)

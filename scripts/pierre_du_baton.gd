extends Node3D
## =============================================================================
## pierre_du_baton.gd — La pierre bleue du bâton : elle luit, bat, et s'éveille au sort
## =============================================================================
## Posée sur l'arme que le héros tient (butin_joueur.gd). La matière du modèle dit où est la
## pierre (outils/armes/fabriquer.py, « pierre ») ; ici, sa force, une petite lumière sans
## ombre et quelques grains. Valeurs : « pierres » de data/heros.json, par nom de modèle.
## Bleu : la magie du héros. Une annonce de danger n'est jamais de cette couleur.

const NOM := "PierreDuBaton"
## Le bâton a sa couche : si près, la lampe blanchirait le fer et cacherait la pierre.
const COUCHE := 1 << 18

static var _grain: GradientTexture2D

var _fiche := {}
var _matieres: Array[StandardMaterial3D] = []
var _lampe := OmniLight3D.new()
var _grains := GPUParticles3D.new()
var _arbre: Node  # l'arbre d'animation du héros : il sait quand un sort se lance
var _temps := 0.0
var _eveil := 0.0  # 0 : au repos, 1 : en plein sort


## Allume la pierre de [param arme], s'il y en a une. [param joueur] : qui la tient.
static func poser(arme: Node3D, joueur: Node) -> void:
	var fiches: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(HerosVisible.chemin_fiches)).get("pierres", {})
	var nom := arme.scene_file_path.get_file().get_basename()
	if not fiches.has(nom):
		return
	var pierre: Node3D = load("res://scripts/pierre_du_baton.gd").new()
	pierre.name = NOM
	pierre._preparer(arme, fiches[nom], joueur)
	arme.add_child(pierre)
	joueur.get_node("/root/Debug").noter("heros", "pierre du bâton : allumée (%s)" % nom)


## Son éveil, de 0 (au repos) à 1 (en plein sort).
func eveil() -> float:
	return _eveil


func _preparer(arme: Node3D, fiche: Dictionary, joueur: Node) -> void:
	_fiche = fiche
	_arbre = joueur.find_child("ArbreAnimation", true, false)
	var place: Array = fiche["place"]
	position = Vector3(place[0], place[1], place[2])
	for maille: MeshInstance3D in arme.find_children("*", "MeshInstance3D", true, false) + ([arme] if arme is MeshInstance3D else []):
		for i in maille.mesh.get_surface_count():
			var matiere := maille.get_active_material(i) as StandardMaterial3D
			if matiere != null and matiere.emission_enabled:
				var sienne: StandardMaterial3D = matiere.duplicate()  # les autres bâtons gardent la leur
				maille.set_surface_override_material(i, sienne)
				_matieres.append(sienne)
		maille.layers = COUCHE
	_lampe.light_cull_mask &= ~COUCHE
	_lampe.light_color = Color(str(fiche["couleur"]))
	_lampe.omni_range = fiche["portee_m"]
	_lampe.omni_attenuation = 0.9
	_lampe.light_specular = 0.2
	_lampe.shadow_enabled = false
	_lampe.distance_fade_enabled = true
	_lampe.distance_fade_begin = float(fiche["eteinte_a_m"]) * 0.7
	_lampe.distance_fade_length = float(fiche["eteinte_a_m"]) * 0.3
	add_child(_lampe)
	_preparer_les_grains()
	add_child(_grains)
	_regler()


# De la poussière de lumière : minuscule, lente, qui s'éteint en montant. Aucun halo.
func _preparer_les_grains() -> void:
	var regles := ParticleProcessMaterial.new()
	regles.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	regles.emission_sphere_radius = _fiche["taille_m"]
	regles.direction = Vector3.UP
	regles.spread = 60.0
	regles.initial_velocity_min = 0.03
	regles.initial_velocity_max = 0.12
	regles.gravity = Vector3(0.0, 0.06, 0.0)
	regles.scale_min = 0.4
	regles.scale_max = 1.0
	var vie := Gradient.new()
	vie.offsets = PackedFloat32Array([0.0, 0.2, 1.0])
	vie.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 0.8), Color(1, 1, 1, 0)])
	var teintes := GradientTexture1D.new()
	teintes.gradient = vie
	regles.color_ramp = teintes
	var matiere := StandardMaterial3D.new()
	matiere.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	matiere.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	matiere.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	matiere.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	matiere.vertex_color_use_as_albedo = true
	matiere.albedo_color = Color(str(_fiche["couleur"])).lightened(0.35)
	matiere.albedo_texture = _image_du_grain()
	var carre := QuadMesh.new()
	carre.size = Vector2.ONE * 0.014
	carre.material = matiere
	_grains.process_material = regles
	_grains.draw_pass_1 = carre
	_grains.amount = int(_fiche["grains"])
	_grains.lifetime = 1.8
	_grains.local_coords = false
	_grains.visibility_aabb = AABB(Vector3.ONE * -1.5, Vector3.ONE * 3.0)
	_grains.visibility_range_end = _fiche["eteinte_a_m"]
	_grains.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


static func _image_du_grain() -> Texture2D:
	if _grain == null:
		var fondu := Gradient.new()
		fondu.set_color(0, Color.WHITE)
		fondu.set_color(1, Color(1.0, 1.0, 1.0, 0.0))
		_grain = GradientTexture2D.new()
		_grain.width = 16
		_grain.height = 16
		_grain.fill = GradientTexture2D.FILL_RADIAL
		_grain.fill_from = Vector2(0.5, 0.5)
		_grain.fill_to = Vector2(1.0, 0.5)
		_grain.gradient = fondu
	return _grain


func _process(delta: float) -> void:
	_temps += delta
	var voulu := float(_arbre.etat_de_l_arme()["sort"]) if is_instance_valid(_arbre) else 0.0
	_eveil = move_toward(_eveil, voulu, delta / float(_fiche["monte_s" if voulu > _eveil else "retombe_s"]))
	_regler()


func _regler() -> void:
	# Un cœur : il se gonfle vite et retombe lentement.
	var part := fposmod(_temps / float(_fiche["battement_s"]), 1.0)
	var coeur := smoothstep(0.0, 0.3, part) * (1.0 - smoothstep(0.3, 1.0, part))
	var force := _force(_fiche["lueur"], coeur)
	for matiere in _matieres:
		matiere.emission_energy_multiplier = force
	_lampe.light_energy = _force(_fiche["lampe"], coeur)
	_grains.speed_scale = 1.0 + 1.5 * _eveil


func _force(forces: Array, coeur: float) -> float:
	return lerpf(lerpf(forces[0], forces[1], coeur), forces[2], smoothstep(0.0, 1.0, _eveil))

extends Node3D
## =============================================================================
## pierre_du_baton.gd — La pierre bleue du bâton : elle luit, fume, bat, et s'éveille au sort
## =============================================================================
## Posée sur l'arme que le héros tient (butin_joueur.gd). La matière du modèle dit où est la
## pierre (outils/armes/fabriquer.py, « pierre ») ; ici, sa force, une petite lumière sans
## ombre et une fumée magique. Valeurs : « pierres » de data/heros.json, par nom de modèle.
## Bleu : la magie du héros. Une annonce de danger n'est jamais de cette couleur.

const NOM := "PierreDuBaton"
## Le bâton a sa couche : si près, la lampe blanchirait le fer et cacherait la pierre.
const COUCHE := 1 << 18

const PLANCHE := preload("res://assets/effets/unity_labs/fumee_8x8.webp")

## Pour comparer en image (outils/photo_armes.gd) : une autre des « forces », "" pour celle des données.
static var force_voulue := ""

var _fiche := {}
var _matieres: Array[StandardMaterial3D] = []
var _lampe := OmniLight3D.new()
var _fumee := CPUParticles3D.new()
var _voile: StandardMaterial3D  # la matière de la fumée
var _avant := Vector3.INF  # où était la pierre à l'image précédente
var _vitesse := Vector3.ZERO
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
	_fiche = fiche.duplicate()
	var force: String = force_voulue if force_voulue != "" else str(fiche["force"])
	_fiche.merge(fiche["forces"][force], true)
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
	_preparer_la_fumee()
	add_child(_fumee)
	_regler()


# Une fumée fine et bleutée qui monte lentement en s'enroulant autour de la pierre. Elle
# suit le bâton sans traîner (elle vit dans les axes de la pierre, gardés droits) : en
# courant, en frappant, au dos. Planche d'images et shader : ceux de la fumée du draugr.
func _preparer_la_fumee() -> void:
	var f: Dictionary = _fiche["fumee"]
	# Une matière éclairée comme le reste : la fumée prend la lumière (le soleil, la lampe de la
	# pierre) au lieu d'en faire. Planche d'images de 8 × 8, jouée par chaque bouffée.
	_voile = StandardMaterial3D.new()
	_voile.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_voile.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	_voile.billboard_keep_scale = true
	_voile.particles_anim_h_frames = 8
	_voile.particles_anim_v_frames = 8
	_voile.particles_anim_loop = true
	_voile.albedo_texture = PLANCHE
	_voile.vertex_color_use_as_albedo = true
	_voile.roughness = 1.0
	_voile.metallic_specular = 0.0
	_voile.cull_mode = BaseMaterial3D.CULL_DISABLED
	_voile.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA  # tout contre l'œil, elle s'efface
	_voile.distance_fade_min_distance = f["efface_pres_m"][0]
	_voile.distance_fade_max_distance = f["efface_pres_m"][1]
	_fumee.mesh = QuadMesh.new()
	_fumee.material_override = _voile
	_fumee.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_fumee.local_coords = false  # elle reste où elle est née : elle traîne quand il court
	_fumee.amount = int(f["nombre"])
	_fumee.lifetime = f["duree_s"]
	_fumee.preprocess = f["duree_s"]  # déjà là quand il prend le bâton
	_fumee.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	_fumee.emission_sphere_radius = f["rayon_m"]
	_fumee.direction = Vector3.UP
	_fumee.initial_velocity_min = f["montee_m_s"][0]
	_fumee.initial_velocity_max = f["montee_m_s"][1]
	_fumee.gravity = Vector3.UP * float(f["montee_m_s"][0])
	_fumee.tangential_accel_min = f["tourbillon"] * 0.5
	_fumee.tangential_accel_max = f["tourbillon"]
	_fumee.radial_accel_min = -float(f["resserre"])  # elle reste autour de la pierre au lieu de s'étaler
	_fumee.radial_accel_max = -float(f["resserre"]) * 0.5
	_fumee.spread = 20.0
	_fumee.damping_min = 0.05
	_fumee.damping_max = 0.15
	_fumee.angle_max = 360.0
	_fumee.angular_velocity_min = -35.0
	_fumee.angular_velocity_max = 35.0
	_fumee.anim_speed_min = 0.6
	_fumee.anim_speed_max = 0.9
	_fumee.scale_amount_min = f["taille_m"][0]
	_fumee.scale_amount_max = f["taille_m"][1]
	var courbe := Curve.new()
	courbe.max_value = 2.0
	courbe.add_point(Vector2(0.0, 0.4))
	courbe.add_point(Vector2(1.0, 1.8))
	_fumee.scale_amount_curve = courbe
	var fondu := Gradient.new()
	fondu.offsets = PackedFloat32Array([0.0, 0.2, 0.6, 1.0])
	fondu.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 0.9), Color(1, 1, 1, 0.5), Color(1, 1, 1, 0)])
	_fumee.color_ramp = fondu
	_fumee.visibility_range_end = _fiche["eteinte_a_m"]


func _process(delta: float) -> void:
	if is_inside_tree() and delta > 0.0:
		var ici := global_position
		if _avant != Vector3.INF:
			var vitesse := (ici - _avant) / delta
			if vitesse.length() > 25.0:  # déplacé d'un coup : ce n'est pas une course
				vitesse = Vector3.ZERO
			_vitesse = _vitesse.lerp(vitesse, minf(1.0, delta * 10.0))
		_avant = ici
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
	var f: Dictionary = _fiche["fumee"]
	_voile.albedo_color = Color(Color(str(f["couleur"])), _force(f["opacite"], coeur))
	# Pendant un sort, ce qui se voit : sa lumière porte plus loin sur lui et autour, et la
	# fumée sort plus vite, plus grosse et plus claire (la pierre, elle, est déjà au plus vif).
	var sort := smoothstep(0.0, 1.0, _eveil)
	_lampe.omni_range = lerpf(_fiche["portee_m"], _fiche["portee_sort_m"], sort)
	_fumee.speed_scale = lerpf(1.0, f["vitesse_au_sort"], sort)
	_fumee.tangential_accel_min = f["tourbillon"] * 0.5 * lerpf(1.0, f["tourne_au_sort"], sort)
	_fumee.tangential_accel_max = f["tourbillon"] * lerpf(1.0, f["tourne_au_sort"], sort)
	# Une bouffée garde une part de la vitesse du bâton : en courant, la traînée reste d'un tenant.
	var montee: float = (float(f["montee_m_s"][0]) + float(f["montee_m_s"][1])) / 2.0
	var depart := Vector3.UP * montee + _vitesse * float(f["suit"])
	_fumee.direction = depart.normalized()
	_fumee.initial_velocity_min = maxf(0.0, depart.length() - montee * 0.4)
	_fumee.initial_velocity_max = depart.length() + montee * 0.4
	_fumee.scale_amount_min = f["taille_m"][0] * lerpf(1.0, f["grossit_au_sort"], sort)
	_fumee.scale_amount_max = f["taille_m"][1] * lerpf(1.0, f["grossit_au_sort"], sort)
	if is_inside_tree():  # droite, quoi que fasse le bâton : la fumée monte toujours
		_fumee.global_basis = Basis()


func _force(forces: Array, coeur: float) -> float:
	return lerpf(lerpf(forces[0], forces[1], coeur), forces[2], smoothstep(0.0, 1.0, _eveil))

extends Node3D
## =============================================================================
## tentacule.gd — Une vraie tentacule, accrochée à un corps : elle se lève et frappe
## =============================================================================
## Elle ne sait rien de l'eau ni du combat. On lui donne un modèle à os, posé là où elle
## s'accroche, puis un point, un moment et une forme de coup :
##   tentacule.preparer(modele, reglages)     « tentacules » dans ossature.json
##   tentacule.haut = Vector3.UP              là où elle se dresse ; peut être à l'envers
##   tentacule.frapper(point, 2.5, "ecraser") l'impact arrive dans 2,5 s exactement
## [param point] : un Vector3 du monde, ou un Callable qui le donne (elle suit sa cible).
##
## ECRASER : elle se dresse au-dessus du point, recule, et s'abat dessus.
## BALAYER : elle s'écarte d'un côté du point et le traverse de part en part.
## ENLACER : elle tourne autour du point et se resserre jusqu'au moment donné.
##
## Au repos, c'est l'animation du modèle qui joue. Pendant un coup, on pose nous-mêmes
## chaque os le long d'une courbe : SplineIK3D, de Godot, garde la longueur des os, alors
## qu'ici elle doit s'allonger. distance() lit la même courbe : ce qu'elle touche est
## exactement ce qu'on voit.

## Le coup est arrivé, au point visé (monde).
signal impact(point: Vector3)
## Elle est revenue contre le corps : on peut s'en servir de nouveau.
signal revenue

# La lueur couve sous la peau, comme chez les bêtes des grands fonds : des plaques molles, un
# fin réseau de veines qui bat du corps vers le bout, les ventouses, et le bord. L'image du
# modèle n'a que quatre couleurs : UV.x dit si l'on est sur le dos (0,015), le ventre (0,04),
# le flanc (0,08) ou le bout d'une ventouse (0,11). Le bras du vieux poulpe, lui, porte cela
# dans UV2 (ventre, ventouse), et il est en mètres : « peau_vraie ».
const LUEUR := "shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, fog_disabled;
uniform sampler2D bruit : filter_linear_mipmap, repeat_enable;
uniform vec4 couleur : source_color = vec4(1.0, 0.8, 0.2, 1.0);
uniform float force = 0.0;
uniform bool peau_vraie = false;
varying vec3 ici;
varying vec3 face;
void vertex() {
	ici = VERTEX * (peau_vraie ? 0.98 : 100.0);
	face = NORMAL * NORMAL;
}
void fragment() {
	float ventre = peau_vraie ? smoothstep(0.3, 0.8, UV2.x) : step(0.025, UV.x);
	float ventouse = peau_vraie ? smoothstep(0.35, 0.8, UV2.y) : step(0.095, UV.x);
	float bord = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.5);
	vec3 poids = face / max(face.x + face.y + face.z, 0.001);
	vec4 large = texture(bruit, ici.zy * 0.11) * poids.x + texture(bruit, ici.xz * 0.11) * poids.y + texture(bruit, ici.xy * 0.11) * poids.z;
	vec4 fin = texture(bruit, ici.zy * 0.43) * poids.x + texture(bruit, ici.xz * 0.43) * poids.y + texture(bruit, ici.xy * 0.43) * poids.z;
	float bat = 0.65 + 0.35 * sin(ici.z * 1.6 - TIME * 7.0);
	float plaque = smoothstep(0.42, 0.75, large.r);
	float veine = pow(clamp(fin.b * 1.15, 0.0, 1.0), 7.0) + 0.6 * pow(clamp(large.b * 1.1, 0.0, 1.0), 9.0);
	float feu = veine * mix(0.5, 1.0, plaque) * bat + plaque * mix(0.07, 0.20, ventre) + bord * mix(0.25, 0.8, large.b);
	feu = mix(feu, 0.30 + 0.35 * fin.r + 0.4 * bord, ventouse);
	vec3 teinte = mix(couleur.rgb * vec3(0.75, 0.35, 0.3), couleur.rgb, smoothstep(0.1, 0.55, feu));
	teinte = mix(teinte, vec3(1.0, 0.95, 0.85), 0.5 * smoothstep(0.75, 1.3, feu));
	ALBEDO = teinte * feu * 1.25;
	ALPHA = clamp(force * 1.3, 0.0, 1.0) * clamp(0.35 + feu, 0.0, 1.0);
}"
const PORTEE_VUE := 100.0    # au moins sa plus longue portée : au-delà de sa boîte, on ne la verrait plus
const BRUIT := preload("res://assets/effets/effets_zone/bruit.png")
const RETARD_DU_BOUT_S := 0.7
const PASSAGES_DE_PLUS := 4  # pour remettre d'équerre un os écrasé ; presque toujours, aucun
const LAMPES := [0.6, 1.0]  # où elles sont sur la tentacule, du corps au bout


## Range les os du modèle le long de « points » (monde), un point par os.
class Plieur extends SkeletonModifier3D:
	var os: Array[int] = []
	var points := PackedVector3Array()
	var grosseurs := PackedFloat32Array()
	var repos: Array[Transform3D] = []

	func _process_modification_with_delta(_delta: float) -> void:
		var squelette := get_skeleton()
		if squelette == null or os.size() < 2 or points.size() < os.size():
			return
		var vers := squelette.global_transform.affine_inverse()
		var sens := PackedVector3Array()
		for i in os.size():
			sens.append((vers * points[mini(i + 1, os.size() - 1)] - vers * points[maxi(i - 1, 0)]).normalized())
		# Le repère suit la courbe sans se tordre, à partir de celui du premier os.
		var tourne := Quaternion.IDENTITY
		var parent := squelette.get_bone_parent(os[0])
		var avant := squelette.get_bone_global_pose(parent) if parent >= 0 else Transform3D.IDENTITY
		for i in os.size():
			var de := mini(i, os.size() - 2)
			var axe := (repos[de + 1].origin - repos[de].origin).normalized()
			var actuel := tourne * axe
			if not sens[i].is_zero_approx() and actuel.dot(sens[i]) > -0.999:
				tourne = Quaternion(actuel, sens[i]) * tourne
			# Dans sa longueur, chaque os s'étire autant que la courbe : sinon elle fait des
			# bosses. Là où elle tourne, non : un os étiré déforme de travers ceux qui le
			# suivent. En travers, il grossit.
			var etire := (vers * points[de + 1]).distance_to(vers * points[de]) \
				/ maxf(repos[de + 1].origin.distance_to(repos[de].origin), 0.0001)
			var droite := minf(sens[i].dot(sens[maxi(i - 1, 0)]), sens[i].dot(sens[mini(i + 1, os.size() - 1)]))
			var long := (repos[i].basis.inverse() * axe).abs()
			var taille := Vector3.ONE * grosseurs[i]
			taille[long.max_axis_index()] = lerpf(grosseurs[i], etire, smoothstep(0.93, 0.99, droite))
			# La pose par rapport à l'os d'avant. set_bone_global_pose() la calcule aussi, mais
			# perd en précision après un os étiré, et Godot écrit une erreur par os et par image.
			var ici := avant.affine_inverse() * Transform3D(
				Basis(tourne) * repos[i].basis * Basis.from_scale(taille), vers * points[i])
			var equerre := ici.basis.orthonormalized().orthonormalized()
			# Dans un virage, la déformation d'un os passe au suivant et grossit : vers le bout, ce
			# repère peut être presque à plat. Deux passages n'y suffisent plus : on continue.
			for encore in PASSAGES_DE_PLUS:
				if equerre.is_orthonormal():
					break
				equerre = equerre.orthonormalized()
			# Tout à fait à plat, il n'a plus de sens : l'os garde celui de son animation.
			var tour := equerre.get_rotation_quaternion() if equerre.is_orthonormal() \
				else squelette.get_bone_pose_rotation(os[i])
			var grandeur := ici.basis.get_scale()
			squelette.set_bone_pose_position(os[i], ici.origin)
			squelette.set_bone_pose_rotation(os[i], tour)
			squelette.set_bone_pose_scale(os[i], grandeur)
			avant *= Transform3D(Basis(tour) * Basis.from_scale(grandeur), ici.origin)


## Là où elle se dresse et d'où elle s'abat.
var haut := Vector3.UP
## Le geste du modèle qu'elle joue au repos (une partie de son nom).
var geste_repos := "Idle"
## Jusqu'où elle s'allonge, en mètres : « portee_m », sauf si son corps en décide autrement.
var portee := 0.0

var _reglages: Dictionary
var _lecteur: AnimationPlayer
var _squelette: Skeleton3D
var _plieur: Plieur
var _parts: Array[float] = []     # la place de chaque os, de 0 (accroche) à 1 (bout)
var _lueur: ShaderMaterial
var _halo: MultiMeshInstance3D    # sa lumière dans l'eau ou dans l'air, vue de loin
var _halo_matiere: StandardMaterial3D
var _lampes: Array[OmniLight3D] = []  # et ce qu'elle éclaire autour d'elle
var _cible: Variant = null        # Vector3 ou Callable ; null : au repos
var _forme := ""
var _options := {}
var _restant := 0.0               # secondes avant l'impact ; négatif : après
var _duree := 1.0
var _depart := Vector3.ZERO       # son bout, au moment où elle quitte le repos
var _vise := Vector3.ZERO
var _frappe := false
var _temps := 0.0
var _grosseur := 1.0
var _chute_s := 0.0               # le temps de retomber, une fois morte ; 0 : vivante
var _chute := 0.0
var _sens_de_chute := PackedVector3Array()


## [param bras] : le modèle, à sa taille, avec un squelette dont les os se suivent de
## l'accroche jusqu'au bout.
func preparer(bras: Node3D, valeurs: Dictionary) -> void:
	_reglages = valeurs
	portee = float(valeurs["portee_m"])
	add_child(bras)
	_temps = randf() * 10.0
	_lecteur = bras.find_children("*", "AnimationPlayer", true, false)[0]
	_lecteur.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_PHYSICS
	_squelette = bras.find_children("*", "Skeleton3D", true, false)[0]
	_squelette.modifier_callback_mode_process = Skeleton3D.MODIFIER_CALLBACK_MODE_PROCESS_PHYSICS
	_plieur = Plieur.new()
	_squelette.add_child(_plieur)
	_plieur.os = _chaine()
	var long := 0.0
	for i in _plieur.os.size():
		var ici := _squelette.get_bone_global_rest(_plieur.os[i])
		if i > 0:
			long += ici.origin.distance_to(_plieur.repos[i - 1].origin)
		_plieur.repos.append(ici)
		_parts.append(long)
	for i in _parts.size():
		_parts[i] /= maxf(long, 0.0001)
	_lueur = ShaderMaterial.new()
	_lueur.shader = Shader.new()
	_lueur.shader.code = LUEUR
	_lueur.set_shader_parameter("bruit", BRUIT)
	for maille: MeshInstance3D in bras.find_children("*", "MeshInstance3D", true, false):
		_lueur.set_shader_parameter("peau_vraie",
			maille.mesh.surface_get_format(0) & Mesh.ARRAY_FORMAT_TEX_UV2 != 0)
		maille.material_overlay = _lueur
		maille.extra_cull_margin = PORTEE_VUE  # elle s'allonge loin de sa boîte
	_preparer_la_lumiere()
	_au_repos()


# La plus longue suite d'os, du premier au dernier : la tentacule elle-même.
func _chaine() -> Array[int]:
	var meilleure: Array[int] = []
	for os in _squelette.get_bone_count():
		if not _squelette.get_bone_children(os).is_empty():
			continue
		var suite: Array[int] = []
		var ici := os
		while ici >= 0:
			suite.push_front(ici)
			ici = _squelette.get_bone_parent(ici)
		if suite.size() > meilleure.size():
			meilleure = suite
	# La racine et le premier os sont au même endroit : on garde le second.
	while meilleure.size() > 2 and _squelette.get_bone_global_rest(meilleure[0]).origin \
			.is_equal_approx(_squelette.get_bone_global_rest(meilleure[1]).origin):
		meilleure.remove_at(0)
	return meilleure


# Un rond de lumière douce sur chaque os, et deux lampes.
func _preparer_la_lumiere() -> void:
	var degrade := Gradient.new()
	degrade.set_color(0, Color.WHITE)
	degrade.set_color(1, Color(1.0, 1.0, 1.0, 0.0))
	degrade.add_point(0.35, Color(1.0, 1.0, 1.0, 0.3))
	var rond := GradientTexture2D.new()
	rond.gradient = degrade
	rond.fill = GradientTexture2D.FILL_RADIAL
	rond.fill_from = Vector2(0.5, 0.5)
	rond.fill_to = Vector2(1.0, 0.5)
	_halo_matiere = StandardMaterial3D.new()
	_halo_matiere.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_halo_matiere.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_halo_matiere.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_halo_matiere.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	_halo_matiere.billboard_keep_scale = true
	_halo_matiere.albedo_texture = rond
	_halo_matiere.disable_fog = true
	var carre := QuadMesh.new()
	carre.material = _halo_matiere
	_halo = MultiMeshInstance3D.new()
	_halo.multimesh = MultiMesh.new()
	_halo.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	_halo.multimesh.mesh = carre
	_halo.multimesh.instance_count = _parts.size()
	_halo.top_level = true
	_halo.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_halo)
	for part in LAMPES:
		var lampe := OmniLight3D.new()
		lampe.omni_range = float(_reglages["lampe_m"])
		lampe.top_level = true
		lampe.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		add_child(lampe)
		_lampes.append(lampe)


# [param force] : 0 éteinte, 1 au moment du coup.
func _eclairer(force: float) -> void:
	_lueur.set_shader_parameter("force", force)
	_halo.visible = force > 0.01
	for lampe in _lampes:
		lampe.visible = force > 0.01
		lampe.light_energy = force * float(_reglages["lampe_force"])
	if force <= 0.01:
		return
	_halo_matiere.albedo_color.a = force * float(_reglages["halo_force"])
	var large := float(_reglages["halo_m"])
	_halo.multimesh.custom_aabb = AABB(accroche(), Vector3.ZERO).grow(PORTEE_VUE * 1.5)
	for i in _parts.size():
		# Près du corps, rien : c'est la tentacule qu'on doit regarder, pas lui.
		var taille := large * smoothstep(0.1, 0.5, _parts[i]) + 0.01
		_halo.multimesh.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * taille), _plieur.points[i]))
	for n in LAMPES.size():
		_lampes[n].global_position = _plieur.points[roundi(LAMPES[n] * (_parts.size() - 1))]


# --- S'en servir --------------------------------------------------------------

func libre() -> bool:
	return _cible == null


## Peut-elle s'allonger jusque-là ?
func atteint(point: Vector3) -> bool:
	return accroche().distance_to(point) <= portee


## Là où elle tient au corps (monde).
func accroche() -> Vector3:
	return _squelette.global_transform * _plieur.repos[0].origin


## [param dans] : secondes avant l'impact. [param options] : « couleur » (elle s'allume
## en se levant), « vers » (sens du balayage, monde), « largeur_m » (de chaque côté du
## point), « rayon_m » (l'enlacement, au début), « serre_m » (à la fin).
func frapper(point: Variant, dans: float, forme: String, options := {}) -> void:
	_depart = bout()
	_cible = point
	_forme = forme
	_options = options
	_duree = maxf(dans, 0.1)
	_restant = _duree
	_frappe = false
	_vise = _lire_la_cible()
	var teinte := Color(options.get("couleur", Color.WHITE))
	_lueur.set_shader_parameter("couleur", teinte)
	_halo_matiere.albedo_color = teinte
	for lampe in _lampes:
		lampe.light_color = teinte
	_plieur.active = true
	_poser_les_os()


## Elle lâche tout et retourne contre le corps.
func renoncer() -> void:
	if _cible != null and not _frappe:
		_frappe = true
		_restant = -float(_reglages["tient_s"])


## Secondes avant l'impact ; négatif après, INF au repos.
func restant() -> float:
	return INF if _cible == null else _restant


## Morte, elle ne tient plus rien : elle s'amollit et retombe, l'accroche d'abord.
func tomber(duree: float) -> void:
	_plieur.points = _os_du_monde()
	_cible = null
	_eclairer(0.0)
	_sens_de_chute.clear()
	for i in range(1, _plieur.points.size()):
		_sens_de_chute.append(_plieur.points[i] - _plieur.points[i - 1])
	_plieur.grosseurs.resize(_parts.size())
	_plieur.grosseurs.fill(1.0)
	_plieur.influence = 1.0
	_plieur.active = true
	_chute_s = duree
	_chute = 0.0


# Où est chacun de ses os, en ce moment.
func _os_du_monde() -> PackedVector3Array:
	if _plieur.active and _plieur.influence > 0.5:
		return _plieur.points.duplicate()
	var points := PackedVector3Array()
	for os in _plieur.os:
		points.append(_squelette.global_transform * _squelette.get_bone_global_pose(os).origin)
	return points


# Chaque os garde sa longueur et tourne vers le bas ; le bout suit avec du retard.
func _retomber(delta: float) -> void:
	_chute += delta
	var points := PackedVector3Array([accroche()])
	for i in _sens_de_chute.size():
		var part := _parts[i + 1]
		var mou := smoothstep(0.0, 1.0, (_chute - part * RETARD_DU_BOUT_S) / _chute_s) * lerpf(0.45, 0.95, part)
		var sens := _sens_de_chute[i].normalized()
		var bas := -haut + haut.cross(sens) * 0.18 * sin(part * 5.0 + _temps * 0.8)
		points.append(points[i] + sens.slerp(bas.normalized(), mou) * _sens_de_chute[i].length())
	_plieur.points = points


## Vrai pendant qu'elle fend l'espace : c'est là qu'elle blesse.
func fend() -> bool:
	return _cible != null and absf(_restant) <= _demi_coup()


## Son bout, en ce moment (monde).
func bout() -> Vector3:
	if _cible == null:
		return _squelette.global_transform * _squelette.get_bone_global_pose(_plieur.os[-1]).origin
	return _plieur.points[-1]


## Mètres entre ce point (monde) et sa peau ; négatif dedans, INF au repos.
func distance(point: Vector3) -> float:
	if _cible == null:
		return INF
	var pres := INF
	for i in range(1, _plieur.points.size()):
		var la := Geometry3D.get_closest_point_to_segment(point, _plieur.points[i - 1], _plieur.points[i])
		pres = minf(pres, la.distance_to(point) - _plieur.grosseurs[i]
			* lerpf(float(_reglages["rayon_accroche_m"]), float(_reglages["rayon_bout_m"]), _parts[i]))
	return pres


## 1 : vive ; 0 : figée ; entre les deux : molle, elle pend.
func animer(allure: float) -> void:
	_lecteur.speed_scale = allure


func _demi_coup() -> float:
	return float(_reglages["balaie_s"]) / 2.0 if _forme == "balayer" else 0.02


func _lire_la_cible() -> Vector3:
	return _cible.call() if _cible is Callable else _cible


# --- Bouger ---------------------------------------------------------------------

func _au_repos() -> void:
	_cible = null
	_plieur.influence = 0.0
	_plieur.active = false
	_eclairer(0.0)
	for nom in _lecteur.get_animation_list():
		if geste_repos in nom:
			_lecteur.get_animation(nom).loop_mode = Animation.LOOP_LINEAR
			if _lecteur.current_animation != nom:
				_lecteur.play(nom, 0.2)
				_lecteur.seek(randf() * 2.0)
			return


func _physics_process(delta: float) -> void:
	_temps += delta
	if _chute_s > 0.0:
		_retomber(delta)
		return
	if _cible == null:
		return
	_restant -= delta
	if _restant > 0.0:
		_vise = _lire_la_cible()
		if accroche().distance_to(_vise) > portee * 1.2:
			renoncer()  # sa cible a disparu, ou s'est sauvée : elle ne la suit pas au bout du monde
	elif not _frappe:
		_frappe = true
		impact.emit(_vise)
	var fini := -_restant - float(_reglages["tient_s"])
	var revient := float(_reglages["revient_s"])
	if fini >= revient:
		_au_repos()
		revenue.emit()
		return
	# Elle quitte son animation en douceur, et la retrouve de même.
	var part := smoothstep(0.0, 1.0, minf((_duree - _restant) / float(_reglages["quitte_s"]), 1.0))
	if fini > 0.0:
		part = 1.0 - smoothstep(0.0, 1.0, fini / revient)
	_plieur.influence = part
	_grosseur = lerpf(1.0, float(_reglages["grossit"]), part)
	_poser_les_os()
	# Allumée dès qu'elle se lève, brûlante quand elle frappe.
	var annonce := clampf(1.0 - _restant / _duree, 0.0, 1.0)
	_eclairer(part * lerpf(0.6, 1.0, annonce * annonce) if _options.has("couleur") else 0.0)


# Chaque os suit la même courbe avec un petit retard : l'accroche part la première, le
# bout arrive le dernier, comme un fouet.
func _poser_les_os() -> void:
	var points := PackedVector3Array()
	points.resize(_parts.size())
	_plieur.grosseurs.resize(_parts.size())
	var ici := accroche()
	var cote := haut.cross(_vise - ici).normalized()
	for i in _parts.size():
		var part := _parts[i]
		var quand := _restant - float(_reglages["fouet_s"]) * (1.0 - part)
		var courbe := _courbe(ici, quand)
		points[i] = ici.bezier_interpolate(courbe[0], courbe[1], courbe[2], part)
		if _forme == "enlacer":
			points[i] = _s_enrouler(ici, points[i], part, _restant)
		# Vivante : une ondulation, qui s'éteint quand elle frappe.
		points[i] += cote * sin(_temps * 3.1 - part * 5.0) * part \
			* clampf(absf(quand) / 0.5, 0.0, 1.0) * float(_reglages["ondule_m"])
		# Elle sort du corps comme au repos, sans grossir, puis se plie : sinon son
		# premier anneau pivote et montre sa coupe.
		var libre_ici := smoothstep(0.0, float(_reglages["part_tenue"]), part)
		points[i] = (_squelette.global_transform * _plieur.repos[i].origin).lerp(points[i], libre_ici)
		_plieur.grosseurs[i] = lerpf(1.0, _grosseur, libre_ici)
	_plieur.points = points


# [première poignée, seconde poignée, bout] : sa forme à cet instant.
func _courbe(ici: Vector3, quand: float) -> Array:
	var vers := _vise - ici
	var loin := maxf(vers.length(), 1.0)
	var droit := vers / loin
	var a_plat := (vers - haut * vers.dot(haut)).normalized()
	if a_plat.is_zero_approx():
		a_plat = droit
	var arche := maxf(loin * float(_reglages["arche"]), float(_reglages["leve_m"]))
	# Dressée : elle monte, puis se penche vers ce qu'elle vise.
	var debout := [ici + haut * arche * 1.1, _vise + haut * arche * 1.5 - a_plat * loin * 0.35,
		_vise + haut * arche - a_plat * loin * 0.12]
	# Abattue : presque droite, le bout sur le point.
	var pose := [ici + droit * loin * 0.35 + haut * arche * 0.35,
		_vise - droit * loin * 0.3 + haut * arche * 0.25, _vise]
	if _forme == "balayer":
		var cote: Vector3 = _options.get("vers", haut.cross(droit)).normalized()
		var large := float(_options.get("largeur_m", 7.0))
		var glisse := cote * large * clampf(-quand / _demi_coup(), -1.0, 1.0)
		pose = [ici + droit * loin * 0.35 + glisse * 0.15, _vise - droit * loin * 0.3 + glisse * 0.7,
			_vise + droit * float(_reglages["depasse_m"]) + glisse]
		debout = [ici + haut * arche * 0.7 - cote * large * 0.2,
			_vise + haut * arche * 0.8 - droit * loin * 0.3 - cote * large * 1.5,
			_vise + haut * arche * 0.35 - cote * large * 1.7]
	elif _forme == "enlacer":
		debout = pose
	var leve := _duree * float(_reglages["part_leve"])
	var coup := float(_reglages["coup_s"]) + (_demi_coup() if _forme == "balayer" else 0.0)
	if quand > _duree - leve:
		var repos := [ici + (_depart - ici) * 0.35, ici + (_depart - ici) * 0.7, _depart]
		return _entre(repos, debout, smoothstep(0.0, 1.0, (_duree - quand) / leve))
	if quand > coup:
		# Juste avant de partir, elle recule encore : on la sent s'armer.
		var elan := (haut - a_plat) * smoothstep(coup + 0.5, coup, quand) * arche * 0.18
		return [debout[0], debout[1] + elan, debout[2] + elan]
	if quand > _demi_coup():
		var part := 1.0 - (quand - _demi_coup()) / maxf(coup - _demi_coup(), 0.01)
		var elan := (haut - a_plat) * arche * 0.18
		return _entre([debout[0], debout[1] + elan, debout[2] + elan], pose, part * part)
	return pose


static func _entre(a: Array, b: Array, part: float) -> Array:
	return [a[0].lerp(b[0], part), a[1].lerp(b[1], part), a[2].lerp(b[2], part)]


# Le dernier tiers fait le tour de la cible, de plus en plus serré.
func _s_enrouler(ici: Vector3, sans: Vector3, part: float, quand: float) -> Vector3:
	const ENTREE := 0.6
	var annonce := clampf(1.0 - quand / _duree, 0.0, 1.0)
	var arrive := smoothstep(0.0, float(_reglages["part_leve"]), annonce)
	var rayon := lerpf(float(_options.get("rayon_m", 6.0)), float(_options.get("serre_m", 1.8)), annonce)
	var x := (ici - _vise).normalized()
	var z := haut.cross(x).normalized()
	if z.is_zero_approx():
		z = x.cross(Vector3.RIGHT).normalized()
	var y := x.cross(z)
	var angle := annonce * 2.0
	var boucle := Vector3.ZERO
	if part < ENTREE:  # du corps jusqu'à l'entrée de la boucle
		var entree := _vise + (x * cos(angle) + z * sin(angle)) * rayon
		# Elle arrive en arc, par-dessus : tendue tout droit, elle aurait l'air d'une perche.
		var arc := haut * maxf(rayon, ici.distance_to(entree) * 0.28)
		boucle = ici.bezier_interpolate(ici.lerp(entree, 0.3) + arc, ici.lerp(entree, 0.8) + arc,
			entree, part / ENTREE)
	else:
		var tour := (part - ENTREE) / (1.0 - ENTREE)
		angle += tour * TAU * 1.3
		boucle = _vise + (x * cos(angle) + z * sin(angle)) * rayon + y * tour * rayon * 0.5
	return sans.lerp(boucle, arrive)

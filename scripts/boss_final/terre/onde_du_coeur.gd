extends Node3D
## =============================================================================
## onde_du_coeur.gd — Le cœur bat trop fort : une vague de chair à parer
## =============================================================================
## Le cœur enfle et se dore, puis la chair du sol se lève en vague, l'or sur la crête, et
## traverse toute la salle. Elle éclaire les parois en passant. Elle touche au passage, pas
## avant : bouclier levé à cet instant, elle ne fait rien. Ni le dash ni le saut n'y échappent.

const Formes := preload("res://scripts/boss_final/terre/formes_ver.gd")
const Annonces := preload("res://scripts/boss_final/terre/annonces_ver.gd")
const CHAIR := preload("res://scripts/boss_final/terre/onde_de_chair.gdshader")
const LUEUR := preload("res://scripts/boss_final/terre/onde_lueur.gdshader")
const Gestes := preload("res://scripts/boss_final/terre/gestes.gd")
## Plus près de la caméra, la vague s'efface : elle ne remplit jamais l'écran.
const PRES_M := 2.5
const LOIN_M := 8.0
const TOUR := 96    # tranches de la vague
const PROFIL := 10  # points du pied à la crête, et autant pour redescendre

var salle: Node3D
var reglages: Dictionary
## Où est la vague, en mètres du cœur.
var front := 0.0

var _temps := 0.0
var _parti := false
var _touches: Array = []
var _vague: MeshInstance3D
var _lueur: MeshInstance3D
var _lumiere: OmniLight3D


func commencer() -> void:
	var haut := float(reglages["hauteur"])
	_vague = Formes.maille(_enrouler(), _habit(CHAIR))
	_vague.custom_aabb = AABB(Vector3(-1.0, 0.0, -1.0) * salle.rayon, Vector3(2.0 * salle.rayon, haut, 2.0 * salle.rayon))
	var rideau := CylinderMesh.new()
	rideau.top_radius = 1.0
	rideau.bottom_radius = 1.0
	rideau.height = haut
	rideau.radial_segments = 64
	rideau.cap_top = false
	rideau.cap_bottom = false
	_lueur = Formes.maille(rideau, _habit(LUEUR))
	_lueur.position.y = haut / 2.0 + 0.6
	for piece: MeshInstance3D in [_vague, _lueur]:
		piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(piece)
	_lumiere = OmniLight3D.new()
	_lumiere.light_color = Annonces.EffetZone.couleur_du_geste("parer")
	_lumiere.light_energy = 0.0
	_lumiere.position.y = haut
	add_child(_lumiere)
	_placer()


func avancer(delta: float) -> bool:
	_temps += delta
	var annonce := float(reglages["annonce_s"])
	var jaune := Annonces.EffetZone.couleur_du_geste("parer")
	if _temps < annonce:
		var part := _temps / annonce
		salle.battre(0.45 * part * part, salle.couleur_de_repos().lerp(jaune, minf(part * 2.0, 1.0)), 1.0 + 2.5 * part)
		return false
	if not _parti:
		_parti = true
		front = float(reglages["depart_m"])
		salle.son("battement", global_position)
	front += float(reglages["allure"]) * delta
	salle.battre(maxf(0.45 - (_temps - annonce) * 3.0, 0.0), jaune.lerp(salle.couleur_de_repos(), minf((_temps - annonce) * 2.0, 1.0)))
	_placer()
	for joueur in salle.exposes():
		if not joueur in _touches and distance_de(joueur) <= front:
			_touches.append(joueur)
			salle.juger(joueur, "onde", "parée" if Gestes.pare(joueur) else "")
	return front >= salle.rayon


## Mètres entre le cœur et le corps de ce héros.
func distance_de(joueur: Node3D) -> float:
	var ici := to_local(joueur.global_position)
	return Vector2(ici.x, ici.z).length() - 0.35


## Secondes avant qu'il touche ce héros ; INF s'il est passé.
func arrive_dans(joueur: Node3D) -> float:
	if joueur in _touches:
		return INF
	return maxf(float(reglages["annonce_s"]) - _temps, 0.0) \
		+ (distance_de(joueur) - maxf(front, float(reglages["depart_m"]))) / float(reglages["allure"])


func _placer() -> void:
	_vague.visible = _parti
	_lueur.visible = _parti
	_vague.material_override.set_shader_parameter("front", front)
	_lueur.scale = Vector3(maxf(front, 0.01), 1.0, maxf(front, 0.01))
	if _parti:
		_lumiere.omni_range = front + 8.0
		_lumiere.light_energy = 3.0


func _habit(shader: Shader) -> ShaderMaterial:
	var habit := ShaderMaterial.new()
	habit.shader = shader
	Annonces.teinter(habit, "parer")
	habit.set_shader_parameter("pres_m", PRES_M)
	habit.set_shader_parameter("loin_m", LOIN_M)
	return habit


# La bande enroulée que le shader met en forme : UV.x le tour, UV.y de 0 à 2.
static func _enrouler() -> ArrayMesh:
	var outil := SurfaceTool.new()
	outil.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in TOUR:
		for k in PROFIL * 2:
			for coin: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 0), Vector2(1, 1), Vector2(0, 1)]:
				var uv := Vector2((i + coin.x) / TOUR, (k + coin.y) / PROFIL)
				outil.set_uv(uv)
				outil.set_normal(Vector3.UP)
				outil.add_vertex(Vector3(cos(uv.x * TAU), uv.y, sin(uv.x * TAU)))
	return outil.commit()

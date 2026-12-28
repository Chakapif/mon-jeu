extends Node3D
## =============================================================================
## onde_du_coeur.gd — Le cœur bat trop fort : un mur de lumière à parer
## =============================================================================
## Le cœur enfle et jaunit, puis un mur jaune en part et traverse toute la salle. Il
## éclaire les parois en passant. Il touche au passage, pas avant : bouclier levé à cet
## instant, il ne fait rien. Ni le dash ni le saut n'y échappent.

const Formes := preload("res://scripts/boss_final/terre/formes_ver.gd")
const Gestes := preload("res://scripts/boss_final/terre/gestes.gd")
## Plus près de la caméra, le mur s'efface : il ne remplit jamais l'écran.
const PRES_M := 2.5
const LOIN_M := 8.0

var salle: Node3D
var reglages: Dictionary
## Où est le mur, en mètres du cœur.
var front := 0.0

var _temps := 0.0
var _parti := false
var _touches: Array = []
var _murs: Array = []
var _lumiere: OmniLight3D


func commencer() -> void:
	var jaune := Formes.couleur("parer")
	var haut := float(reglages["hauteur"])
	# Trois épaisseurs, de la plus vive devant à la plus pâle derrière.
	for i in 3:
		var rideau := CylinderMesh.new()
		rideau.top_radius = 1.0
		rideau.bottom_radius = 1.0
		rideau.height = haut * (1.0 - 0.2 * i)
		rideau.radial_segments = 48
		rideau.cap_top = false
		rideau.cap_bottom = false
		var matiere: StandardMaterial3D = Formes.matiere(Color(jaune, 0.6 - 0.17 * i), 1.3 - 0.35 * i).duplicate()
		matiere.cull_mode = BaseMaterial3D.CULL_DISABLED
		matiere.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
		matiere.distance_fade_min_distance = PRES_M
		matiere.distance_fade_max_distance = LOIN_M
		var mur := Formes.maille(rideau, matiere)
		mur.position.y = rideau.height / 2.0
		mur.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mur)
		_murs.append(mur)
	_lumiere = OmniLight3D.new()
	_lumiere.light_color = jaune
	_lumiere.light_energy = 0.0
	_lumiere.position.y = haut
	add_child(_lumiere)
	_placer()


func avancer(delta: float) -> bool:
	_temps += delta
	var annonce := float(reglages["annonce_s"])
	var jaune := Formes.couleur("parer")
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
	for i in _murs.size():
		var r := maxf(front - 0.55 * i, 0.01)
		_murs[i].visible = _parti and r > 1.0
		_murs[i].scale = Vector3(r, 1.0, r)
	if _parti:
		_lumiere.omni_range = front + 8.0
		_lumiere.light_energy = 3.0

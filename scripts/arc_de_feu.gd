extends Node3D
## =============================================================================
## arc_de_feu.gd — Une bande de sol en feu le long d'une ligne
## =============================================================================
## Commun à tout ce qui met le feu. poser() donne les points de la ligne et
## l'heure où chacun s'enflamme (d'ici là, le sol est annoncé en rouge) ;
## avancer() fait vivre le dessin ; touche() dit si un trajet passe dans le feu.
## Ne tue personne. Tout est dessiné par la carte graphique : un ruban au sol,
## les flammes et la fumée en MultiMesh.

const AUCUNE_FIN := 1.0e9

const SOL := """
shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix, depth_draw_never;
uniform float temps;
uniform float force = 1.0;
varying vec2 monde;
void vertex() {
	monde = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}
void fragment() {
	float h = UV.x;
	float bord = abs(UV.y - 0.5) * 2.0;
	if (temps < h) {
		float reste = clamp((h - temps) / 5.0, 0.0, 1.0);
		float bat = step(0.5, fract((1.0 - reste) * (1.0 - reste) * 12.0 + temps));
		ALBEDO = vec3(1.0, 0.02, 0.02);
		ALPHA = (bord > 0.8 ? 0.9 : 0.35 + 0.3 * bat) * force;
	} else {
		float n = sin(monde.x * 1.3 + temps * 3.1) * sin(monde.y * 1.1 - temps * 2.3)
				+ sin((monde.x + monde.y) * 0.6 + temps * 4.7);
		ALBEDO = mix(vec3(0.7, 0.07, 0.0), vec3(1.0, 0.75, 0.1), clamp(n * 0.4 + 0.4, 0.0, 1.0));
		ALPHA = (bord > 0.85 ? 0.6 : 0.92) * force;
	}
}
"""

const FLAMME := """
shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix, depth_draw_never;
uniform float temps;
uniform float force = 1.0;
uniform vec3 bas : source_color;
uniform vec3 haut : source_color;
uniform float opacite;
void vertex() {
	float g = INSTANCE_CUSTOM.r * 6.283;
	float pousse = clamp((temps - INSTANCE_CUSTOM.g) * 4.0, 0.0, 1.0);
	float e = 0.75 + 0.35 * sin(temps * 6.0 + g) + 0.15 * sin(temps * 11.0 + g * 2.0);
	vec3 v = VERTEX * vec3(1.0, e, 1.0) * pousse;
	v.x += sin(temps * 3.0 + g + VERTEX.y) * 0.25 * (VERTEX.y + 1.0) * pousse;
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1],
			INV_VIEW_MATRIX[2], MODEL_MATRIX[3])
			* mat4(vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0),
			vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0),
			vec4(0.0, 0.0, 1.0, 0.0), vec4(0.0, 0.0, 0.0, 1.0));
	VERTEX = v;
}
void fragment() {
	float y = 1.0 - UV.y;
	float x = abs(UV.x - 0.5) * 2.0;
	float forme = clamp((1.0 - y) * 1.3 - x * x * (0.6 + y), 0.0, 1.0);
	ALBEDO = mix(bas, haut, y);
	ALPHA = clamp(forme * 2.0, 0.0, 1.0) * opacite * force;
}
"""

const Calques := preload("res://scripts/calques.gd")
const HAUTEUR_BARRAGE := 10.0
const TAILLE_FLAMME := Vector2(3.5, 4.5)

static var _codes := {}

## Vrai : on ne traverse pas la bande allumée (calque Calques.FEU).
var bloquant := false
## Un mur bas : hauteur (m) de ses flammes, avec sa barrière juste dessous. 0 : le grand feu.
var hauteur := 0.0
var _formes: Array[CollisionShape3D] = []
var _rang_des_formes := PackedInt32Array()   # point qui allume chaque forme

## Un autre dessin que celui d'ici (effets_dragons/mur.gd). Ce qui brûle ne change pas.
var allure: Node3D

## Heure (celle de l'appelant) où tout s'éteint.
var fin := AUCUNE_FIN
var debut := 0.0        ## le premier point s'allume
var entier := 0.0       ## le dernier point s'allume
var points := PackedVector3Array()
var heures := PackedFloat32Array()
## Demi-largeur de la bande en chaque point.
var demis := PackedFloat32Array()
var _bords := PackedVector3Array()   # les deux bords dessinés de chaque point
var _coupures := {}
var _fumee := PackedByteArray()

var _matieres: Array[ShaderMaterial] = []
var _fondu := 0.4       ## secondes pour disparaître, après "fin"
var _noeuds: Array[Node] = []


func _ready() -> void:
	top_level = true


func libre() -> bool:
	return points.is_empty()


## "bords" : deux points au sol par point (bord intérieur, bord extérieur).
## "coupures" : indices où la ligne est interrompue avant ce point.
## "fumee" : vrai pour les points qui fument (la fumée ne doit pas cacher la sortie).
func poser(les_points: PackedVector3Array, les_bords: PackedVector3Array,
		les_heures: PackedFloat32Array, coupures: Dictionary, fumee: PackedByteArray) -> void:
	retirer()
	points = les_points
	heures = les_heures
	fin = AUCUNE_FIN
	_fondu = 0.4
	_fumee = fumee
	if points.is_empty():
		return
	debut = heures[0]
	entier = heures[0]
	for h in heures:
		debut = minf(debut, h)
		entier = maxf(entier, h)
	demis.resize(points.size())
	_bords = les_bords
	_coupures = coupures
	if allure != null:
		for i in points.size():
			demis[i] = Vector2(les_bords[i * 2].x - les_bords[i * 2 + 1].x, les_bords[i * 2].z - les_bords[i * 2 + 1].z).length() / 2.0
		if bloquant:
			_barrer(coupures)
		allure.poser(self, coupures, fumee)
		return
	var sommets := PackedVector3Array()
	var uv := PackedVector2Array()
	var indices := PackedInt32Array()
	for i in points.size():
		var a := les_bords[i * 2]
		var b := les_bords[i * 2 + 1]
		demis[i] = Vector2(a.x - b.x, a.z - b.z).length() / 2.0
		for k in 3:
			var p: Vector3 = [a, points[i], b][k]
			sommets.append(p + Vector3.UP * 0.35)
			uv.append(Vector2(heures[i], k * 0.5))
		if i > 0 and not coupures.has(i):
			var v := (i - 1) * 3
			for k in 2:
				indices.append_array(PackedInt32Array(
						[v + k, v + k + 3, v + k + 4, v + k, v + k + 4, v + k + 1]))
	if not indices.is_empty():
		var tableaux := []
		tableaux.resize(Mesh.ARRAY_MAX)
		tableaux[Mesh.ARRAY_VERTEX] = sommets
		tableaux[Mesh.ARRAY_TEX_UV] = uv
		tableaux[Mesh.ARRAY_INDEX] = indices
		var forme := ArrayMesh.new()
		forme.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, tableaux)
		var ruban := MeshInstance3D.new()
		ruban.mesh = forme
		ruban.material_override = _matiere(SOL)
		ruban.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(ruban)
		_noeuds.append(ruban)
	var hasard := RandomNumberGenerator.new()
	hasard.seed = points.size()
	var flammes: Array = []
	var fumees: Array = []
	for i in points.size():
		var travers := les_bords[i * 2 + 1] - les_bords[i * 2]
		for k in 2:
			var t := hasard.randf_range(0.5, 1.5)
			var p := points[i] + travers * (k * 0.45 - 0.22 + hasard.randf_range(-0.12, 0.12))
			var taille := Vector3(t, t * hasard.randf_range(0.8, 1.6), 1.0)
			var milieu := 2.0 * t
			if hauteur > 0.0:
				# FLAMME étire de 0,25 à 1,25 fois : la pointe danse autour de "hauteur".
				milieu = hauteur * hasard.randf_range(0.46, 0.54)
				taille = Vector3(t * 0.6, milieu * 2.0 / TAILLE_FLAMME.y, 1.0)
			flammes.append([Transform3D(Basis().scaled(taille), p + Vector3.UP * milieu),
					Color(hasard.randf(), heures[i], 0)])
		if fumee[i] == 1 and i % 3 == 0:
			var au_dessus := hasard.randf_range(8.0, 13.0) if hauteur <= 0.0 else hauteur + hasard.randf_range(2.0, 3.5)
			fumees.append([Transform3D(Basis().scaled(Vector3.ONE * (1.0 if hauteur <= 0.0 else 0.5)),
					points[i] + Vector3.UP * au_dessus), Color(hasard.randf(), heures[i] + 0.5, 0)])
	if bloquant:
		_barrer(coupures)
	_nuee(flammes, TAILLE_FLAMME, Color(1.0, 0.85, 0.2), Color(0.9, 0.1, 0.0), 0.9)
	_nuee(fumees, Vector2(6.0, 6.0), Color(0.18, 0.14, 0.12), Color(0.1, 0.1, 0.1), 0.3)


func retirer() -> void:
	if allure != null:
		allure.retirer()
	for noeud in _noeuds:
		noeud.queue_free()
	_noeuds.clear()
	_matieres.clear()
	_formes.clear()
	_rang_des_formes = PackedInt32Array()
	points = PackedVector3Array()
	heures = PackedFloat32Array()
	_bords = PackedVector3Array()
	_coupures = {}
	fin = AUCUNE_FIN


## Disparaît à l'heure "a", en "fondu" secondes.
func eteindre(a: float, fondu := 0.4) -> void:
	if a < fin:
		fin = a
		_fondu = maxf(fondu, 0.01)


## Brûle-t-il encore ou va-t-il brûler ?
func actif(temps: float) -> bool:
	return not libre() and temps < fin


func avancer(temps: float) -> void:
	if libre():
		return
	for k in _formes.size():
		_formes[k].disabled = temps < heures[_rang_des_formes[k]] or temps >= fin
	var force := clampf(1.0 - (temps - fin) / _fondu, 0.0, 1.0)
	if allure != null:
		allure.avancer(temps, force)
	for matiere in _matieres:
		matiere.set_shader_parameter("temps", temps)
		matiere.set_shader_parameter("force", force)
	if force <= 0.0:
		retirer()


## Vrai si le trajet "avant"-"ici" passe dans la bande dessinée, rentrée de
## "marge" mètres, "delai" secondes après son allumage (les flammes poussent),
## à moins de "hauteur" mètres du sol. Ce qu'on ne voit pas ne brûle pas. En pente, le
## sol d'un mur bas est le plus haut des deux points : il brûle ainsi à "hauteur" au moins.
func touche(avant: Vector3, ici: Vector3, temps: float, marge: float, delai: float,
		hauteur: float) -> bool:
	if temps >= fin:
		return false
	var a := Vector2(avant.x, avant.z)
	var b := Vector2(ici.x, ici.z)
	for i in range(1, points.size()):
		var sol := maxf(points[i - 1].y, points[i].y) if self.hauteur > 0.0 else points[i].y
		if _coupures.has(i) or temps < maxf(heures[i - 1], heures[i]) + delai \
				or ici.y - sol >= hauteur or ici.y - points[i].y < -4.0:
			continue
		var quad := _zone_du_troncon(i, marge)
		if Geometry2D.is_point_in_polygon(b, quad) or Geometry2D.is_point_in_polygon(a, quad):
			return true
		for k in 4:
			if Geometry2D.segment_intersects_segment(a, b, quad[k], quad[(k + 1) % 4]) != null:
				return true
	return false


# Le morceau de ruban entre les points i-1 et i, vu du dessus et rentré de
# "marge" sur les côtés et aux bouts.
func _zone_du_troncon(i: int, marge: float) -> PackedVector2Array:
	var coins: Array[Vector2] = []
	for j: int in [i - 1, i]:
		var milieu := Vector2(points[j].x, points[j].z)
		var part := maxf(0.0, 1.0 - marge / maxf(demis[j], 0.01))
		for k in 2:
			var bord := _bords[j * 2 + k]
			coins.append(milieu.lerp(Vector2(bord.x, bord.z), part))
	var long := Vector2(points[i].x - points[i - 1].x, points[i].z - points[i - 1].z)
	var retrait := long.normalized() * minf(marge, long.length())
	if i - 1 == 0 or _coupures.has(i - 1):
		coins[0] += retrait
		coins[1] += retrait
	if i == points.size() - 1 or _coupures.has(i + 1):
		coins[2] -= retrait
		coins[3] -= retrait
	return PackedVector2Array([coins[0], coins[1], coins[3], coins[2]])


## Feu allumé ou annoncé à moins de "marge" mètres.
func menace(point: Vector3, temps: float, marge: float) -> bool:
	if temps >= fin:
		return false
	for i in points.size():
		if Vector2(point.x - points[i].x, point.z - points[i].z).length() <= demis[i] + marge:
			return true
	return false


# Une boîte d'un point au suivant, éteinte tant que le feu n'y est pas.
func _barrer(coupures: Dictionary) -> void:
	var corps := StaticBody3D.new()
	corps.collision_layer = Calques.FEU
	corps.add_to_group("murs_de_feu")  # la bulle du magicien les traverse (pouvoirs.gd)
	corps.collision_mask = 0
	for i in range(1, points.size()):
		if coupures.has(i):
			continue
		var a := points[i - 1]
		var b := points[i]
		var forme := CollisionShape3D.new()
		var boite := BoxShape3D.new()
		var plat := Vector2(b.x - a.x, b.z - a.z).length()
		var bas := minf(a.y, b.y) - 2.0
		# Celle d'un mur bas s'arrête sous ce que touche() brûle, même là où elle dépasse sur
		# le tronçon voisin : debout dessus, on brûle, en pente aussi.
		var haut := minf(a.y, b.y) + hauteur - 0.1 if hauteur > 0.0 else maxf(a.y, b.y) + HAUTEUR_BARRAGE - 2.0
		boite.size = Vector3(1.0, haut - bas, plat + 1.0)
		forme.shape = boite
		forme.position = Vector3((a.x + b.x) / 2.0, (bas + haut) / 2.0, (a.z + b.z) / 2.0)
		forme.rotation.y = atan2(b.x - a.x, b.z - a.z)
		forme.disabled = true
		corps.add_child(forme)
		_formes.append(forme)
		_rang_des_formes.append(i)
	add_child(corps)
	_noeuds.append(corps)


func _matiere(source: String) -> ShaderMaterial:
	if not _codes.has(source):
		var code := Shader.new()
		code.code = source
		_codes[source] = code
	var matiere := ShaderMaterial.new()
	matiere.shader = _codes[source]
	_matieres.append(matiere)
	return matiere


func _nuee(instances: Array, taille: Vector2, bas: Color, haut: Color, opacite: float) -> void:
	if instances.is_empty():
		return
	var forme := QuadMesh.new()
	forme.size = taille
	var nuee := MultiMesh.new()
	nuee.transform_format = MultiMesh.TRANSFORM_3D
	nuee.use_custom_data = true
	nuee.mesh = forme
	nuee.instance_count = instances.size()
	for i in instances.size():
		nuee.set_instance_transform(i, instances[i][0])
		nuee.set_instance_custom_data(i, instances[i][1])
	var matiere := _matiere(FLAMME)
	matiere.set_shader_parameter("bas", bas)
	matiere.set_shader_parameter("haut", haut)
	matiere.set_shader_parameter("opacite", opacite)
	var noeud := MultiMeshInstance3D.new()
	noeud.multimesh = nuee
	noeud.material_override = matiere
	noeud.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(noeud)
	_noeuds.append(noeud)


## Une brèche : le feu disparaît à moins de [param rayon] mètres de [param centre]. Le
## reste brûle comme avant, jusqu'à la même heure.
func percer(centre: Vector3, rayon: float) -> void:
	var gardes: Array[int] = []
	for i in points.size():
		if Vector2(points[i].x - centre.x, points[i].z - centre.z).length() > rayon:
			gardes.append(i)
	if gardes.size() == points.size():
		return
	if gardes.is_empty():
		retirer()
		return
	var les_points := PackedVector3Array()
	var les_bords := PackedVector3Array()
	var les_heures := PackedFloat32Array()
	var fumee := PackedByteArray()
	var coupures := {}
	for k in gardes.size():
		var i := gardes[k]
		if _coupures.has(i) or k > 0 and gardes[k - 1] != i - 1:
			coupures[k] = true
		les_points.append(points[i])
		les_bords.append(_bords[i * 2])
		les_bords.append(_bords[i * 2 + 1])
		les_heures.append(heures[i])
		fumee.append(_fumee[i])
	var jusqu_a := fin
	var fondu := _fondu
	poser(les_points, les_bords, les_heures, coupures, fumee)
	eteindre(jusqu_a, fondu)

extends Node3D
## =============================================================================
## reseau_courants.gd — Des courants sous l'eau, comme un réseau de routes
## =============================================================================
## Le plan (données) donne des carrefours et des branches. Chaque branche est une
## Curve3D de Godot ; au carrefour, toutes partent dans le même sens, donc on
## passe de l'une à l'autre sans à-coup. Le réseau est centré sur la boule d'eau.
##
## Une branche peut être déviée vers l'extérieur : annoncer() lève une grosse
## forme rouge au-dessus d'elle, et « annonce_s » secondes plus tard elle part
## hors de la boule, pendant « duree_deviation_s ».
##
## Un plan peut dire que des courants sont plus forts que d'autres (« force », de 0 à
## 1) : large, rapide, plein de bulles, ou mince et lent. À un carrefour, le plus fort
## emporte tout ce qui se laisse porter. « bascules » donne les carrefours où deux
## sorties échangent leur force : une seule bascule à la fois mène à la gueule, et
## basculer() passe à la suivante.
##
## Ce script ne connaît ni joueur ni oursin : voir conduite.gd et oursins.gd.

signal branche_deviee(branche: int)
signal branche_retablie(branche: int)
signal bascule(ouverte: int)

const RUBAN := "shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never;
uniform vec4 couleur : source_color = vec4(0.6, 0.95, 1.0, 0.55);
uniform float vitesse = 9.0;
uniform float presence = 1.0;
uniform float force = 1.0;  // mince et pâle, ou large
void fragment() {
	// UV.y avance en mètres dans le sens du courant : la pointe du chevron est devant.
	float bord = abs(UV.x - 0.5) * 2.0 / mix(0.35, 1.0, force);
	float onde = fract((UV.y + bord * 2.6 - TIME * vitesse) / 6.0);
	float chevron = smoothstep(0.0, 0.08, onde) * (1.0 - smoothstep(0.3, 0.42, onde));
	float rive = smoothstep(0.82, 0.95, bord);
	ALBEDO = mix(couleur.rgb, vec3(1.0), chevron * 0.5);
	ALPHA = couleur.a * presence * (0.16 + 0.84 * max(chevron * (1.0 - rive * 0.5), rive * 0.7))
		* mix(0.6, 1.0, force) * step(bord, 1.0);
}"
## Chaque bulle glisse jusqu'à la place de la suivante, puis recommence.
const BULLES := "shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never;
uniform vec4 couleur : source_color = vec4(0.85, 1.0, 1.0, 0.5);
uniform float vitesse = 9.0;
uniform float pas = 5.0;
uniform float presence = 1.0;
uniform float force = 1.0;
void vertex() {
	// Faible : peu de bulles, petites, serrées au milieu.
	float taille = INSTANCE_CUSTOM.x * mix(0.7, 1.0, force) * step(INSTANCE_CUSTOM.y, mix(0.3, 1.0, force));
	VERTEX = VERTEX * taille + vec3(-INSTANCE_CUSTOM.zw * (1.0 - mix(0.3, 1.0, force)),
		fract(TIME * vitesse / pas) * pas);
}
void fragment() {
	float bord = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	ALBEDO = couleur.rgb;
	ALPHA = couleur.a * presence * (0.25 + 0.75 * bord);
}"
## Dans l'encre : second passage sur les rubans, sans brouillard. On n'en voit que
## les bouts tout près d'une lueur du plancton.
const RUBAN_ECLAIRE := "shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, fog_disabled;
uniform vec4 couleur : source_color = vec4(0.3, 0.7, 1.0, 0.8);
uniform vec4 lueurs[24];
uniform float portee = 11.0;
varying float eclat;
void vertex() {
	vec3 ici = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	eclat = 0.0;
	for (int i = 0; i < 24; i++) {
		float pres = 1.0 - clamp(distance(ici, lueurs[i].xyz) / portee, 0.0, 1.0);
		eclat = max(eclat, lueurs[i].w * pres);
	}
}
void fragment() {
	float rive = smoothstep(0.75, 0.95, abs(UV.x - 0.5) * 2.0);
	ALBEDO = couleur.rgb;
	ALPHA = couleur.a * eclat * (0.35 + 0.65 * rive);
}"
const PAS_BULLES := 5.0
const BULLES_PAR_PAS := 5


class Branche:
	var de: int
	var vers: int
	var sorte := "courant"  # ou "but" : elle finit dans le but, les oursins n'y vont que poussés
	var poids := 1.0        # part des oursins qui la choisissent
	var attrait := 0.0      # mètres d'avance auprès d'un joueur qui ne touche à rien ;
							# négatif : de retard, pour n'y entrer que si on le veut
	var normale: Curve3D
	var deviee: Curve3D
	var est_deviee := false
	var annonce := -1.0     # secondes avant le coup (-1 : aucun)
	var reste := 0.0        # secondes de déviation restantes
	var occupee := 0.0      # > 0 : quelqu'un est dedans
	var force := 1.0
	var fond := false       # une fois dedans, plus rien ne sépare de la gueule
	var boite: AABB
	var boite_deviee: AABB
	var ruban: Node3D
	var ruban_devie: Node3D
	var forme: Node3D

	func courbe() -> Curve3D:
		return deviee if est_deviee else normale


var reglages: Dictionary
var rayon_boule := 75.0
var branches: Array[Branche] = []
var noeuds: Array = []       # [{"position": Vector3, "sens": Vector3}]
var sorties: Array = []      # pour chaque carrefour, les branches qui en partent
var _matieres := {}
var _vers_le_but := {}       # branche -> son chemin, déjà calculé
var _couleurs := {}          # matière -> sorte de courant
## [[courant vers la gueule, courant qui l'évite], ...], un par carrefour.
var bascules: Array = []
## Celle qui mène à la gueule en ce moment.
var ouverte := 0


## [param plan] : "carrefours" (angle, rayon, hauteur, sens) et "branches".
func construire(plan: Dictionary, valeurs: Dictionary, rayon_de_la_boule: float) -> void:
	reglages = valeurs
	rayon_boule = rayon_de_la_boule
	for fiche in plan["carrefours"]:
		var angle := deg_to_rad(fiche["angle"])
		var sens := deg_to_rad(fiche.get("sens", float(fiche["angle"]) + 90.0))
		noeuds.append({
			"position": Vector3(cos(angle) * fiche["rayon"], fiche["hauteur"], sin(angle) * fiche["rayon"]),
			"sens": Vector3(cos(sens), 0.0, sin(sens))})
		sorties.append([])
	bascules = plan.get("bascules", []).map(func(paire: Array) -> Array: return paire.map(
		func(i: float) -> int: return int(i)))
	var a_forces: bool = not bascules.is_empty()
	for fiche in plan["branches"]:
		var b := Branche.new()
		b.de = int(fiche["de"])
		b.vers = int(fiche["vers"])
		b.sorte = fiche.get("sorte", "courant")
		b.poids = fiche.get("poids", 1.0)
		b.attrait = fiche.get("attrait_m", 0.0)
		b.normale = _courbe(noeuds[b.de]["position"], noeuds[b.de]["sens"],
			noeuds[b.vers]["position"], noeuds[b.vers]["sens"])
		b.boite = _boite(b.normale)
		b.force = fiche.get("force", 1.0)
		b.fond = fiche.get("fond", b.sorte == "but")
		b.ruban = _ruban(b.normale, "but" if b.sorte == "but" else "courant",
			str(branches.size()) if a_forces else "")
		sorties[b.de].append(branches.size())
		branches.append(b)
	_ouvrir(0)


func _courbe(a: Vector3, sens_a: Vector3, b: Vector3, sens_b: Vector3) -> Curve3D:
	var c := Curve3D.new()
	c.bake_interval = 1.0
	var poignee := a.distance_to(b) * 0.38
	c.add_point(a, Vector3.ZERO, sens_a * poignee)
	c.add_point(b, -sens_b * poignee, Vector3.ZERO)
	return c


func _boite(courbe: Curve3D) -> AABB:
	var points := courbe.get_baked_points()
	var boite := AABB(points[0], Vector3.ZERO)
	for p in points:
		boite = boite.expand(p)
	return boite.grow(float(reglages["rayon_sortie_m"]) + 1.0)


func longueur(branche: int) -> float:
	return branches[branche].courbe().get_baked_length()


func point(branche: int, distance: float) -> Vector3:
	return branches[branche].courbe().sample_baked(distance, true)


func tangente(branche: int, distance: float) -> Vector3:
	var c := branches[branche].courbe()
	var fin := c.get_baked_length()
	var s := clampf(distance, 0.5, fin - 0.5)
	return (c.sample_baked(s + 0.5, true) - c.sample_baked(s - 0.5, true)).normalized()


func suivantes(branche: int) -> Array:
	return sorties[branches[branche].vers]


## Les courants à suivre de [param depuis], compris, jusqu'à une branche « but » :
## le moins de carrefours possible. [depuis] seul s'il n'y en a pas.
func chemin_vers_le_but(depuis: int) -> Array:
	if _vers_le_but.has(depuis):
		return _vers_le_but[depuis]
	var file: Array = [[depuis]]
	var vues := {depuis: true}
	var trouve: Array = [depuis]
	while not file.is_empty():
		var route: Array = file.pop_front()
		if branches[route[-1]].sorte == "but":
			trouve = route
			break
		for i: int in suivantes(route[-1]):
			if not vues.has(i):
				vues[i] = true
				file.append(route + [i])
	_vers_le_but[depuis] = trouve
	return trouve


# --- La force des courants ----------------------------------------------------

## Ce que porte ce courant, comparé au plus fort : 1, ou moins.
func facteur(branche: int) -> float:
	return lerpf(float(reglages.get("part_du_faible", 1.0)), 1.0, branches[branche].force)


## À ce carrefour, la sortie qui emporte ce qui se laisse porter.
func la_plus_forte(carrefour: int) -> int:
	var meilleure: int = sorties[carrefour][0]
	for i: int in sorties[carrefour]:
		if branches[i].force > branches[meilleure].force:
			meilleure = i
	return meilleure


## Mètres jusqu'au bout du courant de la gueule, en suivant toujours le plus fort, si
## cette bascule-là y menait ; INF s'il n'y arrive jamais.
func metres_vers_la_gueule(branche: int, distance: float, si_ouverte: int) -> float:
	var metres := longueur(branche) - distance
	var ici := branche
	for _n in branches.size():
		if branches[ici].sorte == "but":
			return metres
		var suivante := la_plus_forte(branches[ici].vers)
		for rang in bascules.size():
			if suivante in bascules[rang]:
				suivante = bascules[rang][0 if rang == si_ouverte else 1]
		ici = suivante
		metres += longueur(ici)
	return INF


## Vrai si ce courant finit dans la gueule, sans autre carrefour où en être détourné.
func au_fond(branche: int) -> bool:
	return branches[branche].fond


## Le courant de la gueule change de carrefour.
func basculer() -> void:
	if bascules.size() > 1:
		_ouvrir((ouverte + 1) % bascules.size())
		bascule.emit(ouverte)


## Le point du carrefour où se séparent les deux courants de cette bascule.
func point_de_bascule(rang: int) -> Vector3:
	return noeuds[branches[bascules[rang][0]].de]["position"]


func _ouvrir(rang: int) -> void:
	ouverte = rang
	for i in bascules.size():
		branches[bascules[i][0]].force = 1.0 if i == rang else 0.0
		branches[bascules[i][1]].force = 0.0 if i == rang else 1.0
	for i in branches.size():
		_montrer_la_force(i)


# L'eau change d'allure d'un coup ; le courant, lui, grossit ou s'amincit en un instant.
func _montrer_la_force(branche: int) -> void:
	for nom in ["%d" % branche, "%d_bulles" % branche]:
		var m: ShaderMaterial = _matieres.get(nom)
		if m == null:
			continue
		var force := branches[branche].force
		m.set_shader_parameter("vitesse", float(reglages["vitesse_ruban"]) * lerpf(0.4, 1.8, force))
		var avant = m.get_shader_parameter("force")
		if avant == null or not is_inside_tree():
			m.set_shader_parameter("force", force)
		elif avant != force:
			create_tween().tween_property(m, "shader_parameter/force", force, 0.4)


## Le courant où se trouve [param ici] (repère du réseau), ou {} hors de tout
## courant. [param direction] départage deux courants qui se touchent ;
## [param actuelle] est un peu favorisée : on ne saute pas de l'un à l'autre.
## [param libre] : il ne touche à rien, les courants qui attirent l'emportent.
func plus_proche(ici: Vector3, direction: Vector3, actuelle := -1, libre := false) -> Dictionary:
	var trouve := {}
	var meilleure := INF
	for i in branches.size():
		var b := branches[i]
		if not (b.boite_deviee if b.est_deviee else b.boite).has_point(ici):
			continue
		var s := b.courbe().get_closest_offset(ici)
		var p := point(i, s)
		var ecart := p.distance_to(ici)
		if ecart > float(reglages["rayon_sortie_m"] if i == actuelle else reglages["rayon_m"]):
			continue
		var t := tangente(i, s)
		var note := ecart + (1.0 - t.dot(direction)) * 2.0
		if i == actuelle:
			note -= 0.8
		var attrait := b.attrait
		if not bascules.is_empty():
			attrait += b.force * float(reglages.get("attrait_du_fort_m", 0.0))
		if libre and attrait > 0.0 or attrait < 0.0 and i != actuelle:
			note -= attrait
		# Au bout d'une branche, ou avant son début : celle qui continue passe avant.
		if s < 0.05 or s > longueur(i) - 0.05:
			note += 1.0
		if note < meilleure - 0.001:
			meilleure = note
			trouve = {"branche": i, "distance": s, "point": p, "tangente": t, "ecart": ecart}
	return trouve


## Quelqu'un est dans cette branche : elle ne se rétablit pas sous lui.
func occuper(branche: int) -> void:
	branches[branche].occupee = 0.2


# --- La déviation -------------------------------------------------------------

## Lève la forme au-dessus de [param branche] ; le coup part après [param delai]
## secondes (par défaut « annonce_s »). Faux si elle est déjà visée ou déviée.
func annoncer(branche: int, delai := -1.0) -> bool:
	var b := branches[branche]
	if b.annonce >= 0.0 or b.est_deviee:
		return false
	b.annonce = delai if delai >= 0.0 else float(reglages["annonce_s"])
	if b.forme == null:
		b.forme = _forme_annonce(branche)
	b.forme.visible = true
	b.forme.scale = Vector3(1.0, 0.05, 1.0)
	return true


func devier(branche: int) -> void:
	var b := branches[branche]
	b.annonce = -1.0
	if b.est_deviee:
		return
	if b.deviee == null:
		b.deviee = _courbe_vers_dehors(b)
		b.boite_deviee = _boite(b.deviee)
	if b.ruban_devie == null:
		b.ruban_devie = _ruban(b.deviee, "danger")
	b.est_deviee = true
	b.reste = float(reglages["duree_deviation_s"])
	b.ruban.visible = false
	b.ruban_devie.visible = true
	branche_deviee.emit(branche)


func retablir(branche: int) -> void:
	var b := branches[branche]
	b.annonce = -1.0
	if b.forme != null:
		b.forme.visible = false
	if not b.est_deviee:
		return
	b.est_deviee = false
	b.ruban.visible = true
	b.ruban_devie.visible = false
	branche_retablie.emit(branche)


func _courbe_vers_dehors(b: Branche) -> Curve3D:
	var depart: Vector3 = noeuds[b.de]["position"]
	var sens: Vector3 = noeuds[b.de]["sens"]
	var dehors := Vector3(depart.x, 0.0, depart.z).normalized()
	dehors = (dehors * 0.9 + sens * 0.6 + Vector3.UP * 0.3).normalized()
	# Jusqu'à « sortie_m » mètres au-delà du bord de la boule.
	var genou := depart + sens * 14.0
	var sur_le_trait := genou.dot(dehors)
	var fin := rayon_boule + float(reglages["sortie_m"])
	var reste := -sur_le_trait + sqrt(maxf(
		sur_le_trait * sur_le_trait - genou.length_squared() + fin * fin, 1.0))
	return _courbe(depart, sens, genou + dehors * reste, dehors)


func avancer(delta: float) -> void:
	for i in branches.size():
		var b := branches[i]
		b.occupee = maxf(b.occupee - delta, 0.0)
		if b.annonce >= 0.0:
			b.annonce -= delta
			_montrer_annonce(b)
			if b.annonce <= 0.0:
				devier(i)
		elif b.est_deviee:
			b.reste -= delta
			if b.reste <= 0.0 and b.occupee <= 0.0:
				retablir(i)


# --- Ce qu'on voit ------------------------------------------------------------

## 0 : courants invisibles ; 1 : pleine lumière.
func regler_presence(part: float) -> void:
	for nom in _matieres:
		_matieres[nom].set_shader_parameter("presence", part)


## Dans le noir : [param lueurs] (24 Vector4 : point du monde, force de 0 à 1)
## éclairent les rubans à [param portee] mètres autour d'elles.
func eclairer(lueurs: Array, portee: float) -> void:
	for nom in _matieres:
		if nom.ends_with("_bulles"):
			continue
		var m: ShaderMaterial = _matieres[nom]
		if m.next_pass == null:
			var clair := ShaderMaterial.new()
			clair.shader = Shader.new()
			clair.shader.code = RUBAN_ECLAIRE
			clair.set_shader_parameter("couleur", Color(reglages["couleurs"][_couleurs[nom]]))
			m.next_pass = clair
		m.next_pass.set_shader_parameter("lueurs", lueurs)
		m.next_pass.set_shader_parameter("portee", portee)


func eteindre() -> void:
	for nom in _matieres:
		_matieres[nom].next_pass = null


func matiere(nom: String) -> ShaderMaterial:
	return _matieres.get(nom)


# [param seule] : le nom de sa propre matière, pour un courant dont la force change.
func _matiere(sorte: String, bulles: bool, seule := "") -> ShaderMaterial:
	var nom := (sorte if seule == "" else seule) + ("_bulles" if bulles else "")
	if not _matieres.has(nom):
		var m := ShaderMaterial.new()
		m.shader = Shader.new()
		m.shader.code = BULLES if bulles else RUBAN
		m.set_shader_parameter("couleur", Color(reglages["couleurs"][sorte]))
		m.set_shader_parameter("vitesse", float(reglages["vitesse_ruban"]))
		_matieres[nom] = m
		_couleurs[nom] = sorte
	return _matieres[nom]


# Une route de chevrons sous le trajet, et des bulles tout autour.
func _ruban(courbe: Curve3D, sorte: String, seule := "") -> Node3D:
	var chemin := Path3D.new()
	chemin.curve = courbe
	chemin.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(chemin)
	var fin := courbe.get_baked_length()
	var points := PackedVector3Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	var bulles := MultiMesh.new()
	bulles.transform_format = MultiMesh.TRANSFORM_3D
	bulles.use_custom_data = true
	bulles.mesh = _maillage_bulle()
	bulles.instance_count = int(fin / PAS_BULLES) * BULLES_PAR_PAS
	var demi := float(reglages["largeur_ruban"]) / 2.0
	var bas := Vector3.DOWN * float(reglages["ruban_sous_le_trajet_m"])
	var tranches := ceili(fin / 2.0)
	for n in tranches + 1:
		var s := fin * n / tranches
		var cadre := _cadre(courbe, s)
		points.append(cadre.origin - cadre.basis.x * demi + bas)
		points.append(cadre.origin + cadre.basis.x * demi + bas)
		uvs.append(Vector2(0.0, s))
		uvs.append(Vector2(1.0, s))
		if n > 0:
			var k := n * 2
			indices.append_array([k - 2, k - 1, k, k - 1, k + 1, k])
	for n in bulles.instance_count:
		var cadre := _cadre(courbe, (n / BULLES_PAR_PAS) * PAS_BULLES)
		var rang := n % BULLES_PAR_PAS
		var angle := rang * 2.4
		var loin := float(reglages["rayon_m"]) * (0.55 + 0.45 * fposmod(rang * 0.37, 1.0))
		var place := Vector2(cos(angle), sin(angle)) * loin
		cadre.origin += cadre.basis * Vector3(place.x, place.y, rang * 0.9)
		bulles.set_instance_transform(n, cadre)
		bulles.set_instance_custom_data(n, Color(0.5 + fposmod(rang * 0.61, 1.0),
			fposmod(n * 0.618, 1.0), place.x, place.y))
	var tableau := []
	tableau.resize(Mesh.ARRAY_MAX)
	tableau[Mesh.ARRAY_VERTEX] = points
	tableau[Mesh.ARRAY_TEX_UV] = uvs
	tableau[Mesh.ARRAY_INDEX] = indices
	var maillage := ArrayMesh.new()
	maillage.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, tableau)
	var route := MeshInstance3D.new()
	route.mesh = maillage
	route.material_override = _matiere(sorte, false, seule)
	route.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	chemin.add_child(route)
	var nuee := MultiMeshInstance3D.new()
	nuee.multimesh = bulles
	nuee.material_override = _matiere(sorte, true, seule)
	nuee.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	chemin.add_child(nuee)
	return chemin


# Repère au point [param s] : Z dans le sens du courant, X à l'horizontale.
func _cadre(courbe: Curve3D, s: float) -> Transform3D:
	var fin := courbe.get_baked_length()
	var milieu := clampf(s, 0.5, fin - 0.5)
	var z := (courbe.sample_baked(milieu + 0.5, true)
		- courbe.sample_baked(milieu - 0.5, true)).normalized()
	var x := Vector3.UP.cross(z).normalized()
	return Transform3D(Basis(x, z.cross(x), z), courbe.sample_baked(s, true))


static func _maillage_bulle() -> Mesh:
	var bulle := SphereMesh.new()
	bulle.radius = 0.22
	bulle.height = 0.44
	bulle.radial_segments = 8
	bulle.rings = 4
	return bulle


# Une grosse corne rouge, plantée au-dessus de l'entrée de la branche.
func _forme_annonce(branche: int) -> Node3D:
	var pivot := Node3D.new()
	pivot.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var corne := CylinderMesh.new()
	corne.top_radius = 0.4
	corne.bottom_radius = 2.6
	corne.height = float(reglages["hauteur_forme_m"])
	corne.radial_segments = 12
	var matiere_corne := StandardMaterial3D.new()
	matiere_corne.albedo_color = Color(reglages["couleurs"]["danger"])
	matiere_corne.emission_enabled = true
	matiere_corne.emission = matiere_corne.albedo_color
	matiere_corne.emission_energy_multiplier = 0.8
	corne.material = matiere_corne
	var visuel := MeshInstance3D.new()
	visuel.mesh = corne
	visuel.position.y = corne.height / 2.0
	pivot.add_child(visuel)
	add_child(pivot)
	pivot.position = branches[branche].normale.sample_baked(float(reglages["forme_a_m"]), true) \
		+ Vector3.UP * (float(reglages["rayon_m"]) + 1.0)
	return pivot


# Elle se dresse, se balance, puis s'abat dans les deux derniers dixièmes.
func _montrer_annonce(b: Branche) -> void:
	var ecoule := float(reglages["annonce_s"]) - b.annonce
	var debout := clampf(ecoule / 0.7, 0.05, 1.0)
	b.forme.scale = Vector3(1.0, debout, 1.0)
	b.forme.rotation.z = sin(ecoule * 5.0) * 0.12
	if b.annonce < 0.2:
		b.forme.rotation.z = lerpf(PI * 0.75, 0.0, maxf(b.annonce, 0.0) / 0.2)

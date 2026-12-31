extends Node3D
## =============================================================================
## effet_zone.gd — Une zone d'attaque en trois temps : l'annonce, le coup, le reste
## =============================================================================
## Purement visuel : l'attaque décide de la zone, du moment et des dégâts. Rien n'est
## dessiné ni rempli : le sol lui-même prévient. Il se fend, se soulève, se tord ou noircit,
## dans la matière du boss, et un liseré suit le bord exact : braise sombre et déchirée, il
## faut sortir ; une lumière or pâle qui monte du sol, il faut parer. Une scène par
## coup dans scenes/effets_zone/ : ombre, vide, neant, griffe (Sauron), et annonce, sans
## rien après le coup, pour tous les autres. Réglages : bdd/data/effets_zone.json.
##
##     var effet := preload("res://scenes/effets_zone/annonce.tscn").instantiate()
##     effet.boss = "kraken"           # sa matière : une ligne de « matieres »
##     effet.geste = "parer"           # ou « esquiver », ou « aucun » : pas de bord
##     effet.relief = effet.relief_du_monde(self)  # dehors : tout suit le terrain
##     add_child(effet)
##     effet.annoncer(dalle.global_transform, zones, morceaux, boss.global_position)
##     effet.suivre(part)              # à chaque image, de 0 à 1
##     effet.frapper(morceaux_autour)  # le coup tombe ; l'effet s'efface ensuite tout seul
##     effet.annuler()                 # ou bien l'attaque est coupée
##
## Un sol fait de morceaux irréguliers (gestes/dalle.gd) : annoncer_morceaux(), à la place.
##
## [param zones] : chacune une liste de plans verticaux tournés vers l'extérieur, comme
## dans gestes/dalle.gd. [param morceaux] : le sol frappé, en polygones convexes. Les deux
## dans le repère donné en premier. Seul ce sol est peint : le bord dessiné est le bord
## qui blesse. Pour un sol plein, rond(), bande() et cone() donnent les deux.

const SolBrise := preload("res://scripts/effets_zone/sol_brise.gd")
const Roche := preload("res://scripts/effets_zone/roche.gd")
const Terrain := preload("res://scripts/effets_zone/terrain.gd")
const Pics := preload("res://scripts/effets_zone/pics.gd")
const SOL := preload("res://scripts/effets_zone/annonces/sol.gdshader")
const BORD_DEHORS := preload("res://scripts/effets_zone/annonces/bord_dehors.gdshader")
const PLAQUES := preload("res://scripts/effets_zone/annonces/plaques.gdshader")
const PLAQUES_SIMPLES := preload("res://scripts/effets_zone/annonces/plaques_simple.gdshader")
const GRAVATS := preload("res://scripts/effets_zone/annonces/gravats.gdshader")
const VOLUTES := preload("res://scripts/effets_zone/annonces/volutes.gdshader")
const LUEUR := preload("res://scripts/effets_zone/annonces/lueur.gdshader")
const FLAMMES := preload("res://scripts/effets_zone/annonces/flammes.gdshader")
const RAIS := preload("res://scripts/effets_zone/annonces/rais.gdshader")
const COLONNES := preload("res://scripts/effets_zone/annonces/colonnes.gdshader")
const GERBES := preload("res://scripts/effets_zone/annonces/gerbes.gdshader")  # du sable qui gicle : le Ver
const GRAINS := preload("res://scripts/effets_zone/annonces/grains.gdshader")
const RESTE := preload("res://scripts/effets_zone/reste.gdshader")
const SOL_BRISE := preload("res://scripts/effets_zone/sol_brise.gdshader")
const POUSSIERE := preload("res://scripts/effets_zone/poussiere.gdshader")
const ECLATS := preload("res://scripts/effets_zone/eclats.gdshader")
const BLOCS_LEVES := preload("res://scripts/effets_zone/blocs_leves.gdshader")
const POINT_NOIR := preload("res://scripts/effets_zone/point_noir.gdshader")
const POUSSIERE_ASPIREE := preload("res://scripts/effets_zone/poussiere_aspiree.gdshader")
const PIERRES_ASPIREES := preload("res://scripts/effets_zone/pierres_aspirees.gdshader")
const PENOMBRE := preload("res://scripts/effets_zone/penombre.gdshader")
const FUMEE := preload("res://assets/effets/unity_labs/fumee_8x8.webp")
const BRUIT := preload("res://assets/effets/effets_zone/bruit.png")
const MOTIFS := ["rien", "poussiere", "croute", "fentes", "givre", "vagues", "rides", "vent", "arcs", "etoiles"]  # comme dans matiere.gdshaderinc
const GESTES := ["esquiver", "parer", "aucun"]  # comme dans lisere.gdshaderinc
const CHEMIN_REGLAGES := "res://scripts/bdd/data/effets_zone.json"
const AU_SOL := 0.08
const BORDS_MAX := 48  # comme dans annonce.gdshaderinc et reste.gdshader
const TOUR_DU_TROU := 0.6  # largeur de sol qui rougeoie autour d'un trou

@export var style := "ombre"
## Qui frappe : sa ligne dans « matieres ». Sans la sienne, un ennemi a celle de « pierre ».
@export var boss := "sorcier"
## Ce que le joueur doit faire : « esquiver », « parer », ou « aucun ». Vide : comme dit la fiche.
@export var geste := ""
## Faux : la zone n'est qu'un signe qui suit sa cible (annonce.gd, sous()), pas l'endroit
## frappé ; le code qui frappe décide seul de l'étourdissement doré (coup_dore.gd).
var etourdit := true

## La couleur du sol qui part : Color, ou Callable(point du repère) -> Color. Rien : celle du
## terrain de ce boss (« terrain » dans « matieres »).
var teinte_du_sol: Variant
var epaisseur_du_sol := 1.0
## Un sol qui n'est pas plat : Callable(point du monde) -> hauteur du sol, dans le monde.
var relief := Callable()
## La hauteur du plus haut des pics, comme dans l'attaque. 0 : celle des réglages.
var hauteur := 0.0
## Une arène ronde : son milieu dans le monde, puis son rayon. Au-delà, rien ne se dessine.
## Négatif : pas de limite.
var limite := Vector4(0.0, 0.0, 0.0, -1.0)
## « vers_le_centre » : le milieu du coup, dans le monde, quand l'attaque le connaît. Sinon,
## celui du sol frappé, qui n'est pas le même au bord d'un trou.
var milieu_du_coup := Vector3.INF
## Vrai pour un sol qui se casse lui-même (gestes/dalle_en_morceaux.gd) : au coup, l'annonce
## s'efface et le laisse tomber, sans blocs à elle ni bord de trou. Il s'annonce seul aussi : ses
## propres pierres se soulèvent et rougeoient, donc ni peinture, ni plaques, ni lueur par-dessus.
var sol_casse_seul := false

var fiche := {}
var pieces: Array = []    # les morceaux du sol, une fois découpés (sol_brise.gd)
var origine := Vector3.ZERO  # d'où vient le coup, dans le repère de la zone
var portee := 1.0            # de là au point le plus loin
var age := -1.0              # secondes depuis le coup

var _nappe: MeshInstance3D
var _blocs: MeshInstance3D   # ses morceaux : soulevés pendant l'annonce, puis envolés
var _annonce: Array[GeometryInstance3D] = []  # tout ce qui prévient, nappe comprise
var _tour: MeshInstance3D
var _grains: Array[MultiMeshInstance3D] = []  # éclats et fumée
var _zones: Array = []
var _contours: Array[PackedVector2Array] = []  # le bord exact de ce qui est frappé
var _entiers: Array = []     # les morceaux donnés tels quels : annoncer_morceaux()
var _mesure := Callable()    # et la distance à leur contour
var _garder_entiers := true  # faux : annoncer_contour() les redécoupe
var _mesures := {}
var _tache := -1
var _coupe := {}          # ce que rend le fil : la nappe et les blocs
var _part := 0.0
var _terrain := {}        # l'image du relief et son cadre, pour les shaders
var _pics: Array[MultiMeshInstance3D] = []
var _lampe: OmniLight3D
static var _fiches := {}


func _init() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE
	top_level = true


func _exit_tree() -> void:
	_attendre()


## Un rond en zone et en sol : [zones, morceaux], pour ce qui n'a pas de dalle.
static func rond(rayon: float, cotes := 48) -> Array:
	var contour := PackedVector3Array()
	var plans: Array[Plane] = []
	for i in cotes:
		contour.append(Vector3(rayon, 0.0, 0.0).rotated(Vector3.UP, -TAU * i / cotes))
		var normale := Vector3.RIGHT.rotated(Vector3.UP, -TAU * (i + 0.5) / cotes)
		plans.append(Plane(normale, rayon * cos(PI / cotes)))
	return [[plans], [contour]]


## Un rond à plat (x, z), et plusieurs polygones réunis en un seul contour : pour annoncer_contour().
static func disque(centre: Vector2, rayon: float, cotes := 48) -> PackedVector2Array:
	var points := PackedVector2Array()
	for i in cotes:
		points.append(centre + Vector2.from_angle(TAU * i / cotes) * rayon)
	return points


static func reunir(polygones: Array) -> Array[PackedVector2Array]:
	var ensemble: Array[PackedVector2Array] = []
	for polygone: PackedVector2Array in polygones:
		var neuf := polygone
		var a_part: Array[PackedVector2Array] = []
		for autre in ensemble:
			var fusion := Geometry2D.merge_polygons(neuf, autre)
			if fusion.size() == 1:
				neuf = fusion[0]
			else:
				a_part.append(autre)  # séparés ; un trou au milieu serait oublié
		a_part.append(neuf)
		ensemble = a_part
	return ensemble


## Un rectangle posé devant celui qui frappe : [zones, morceaux].
static func bande(depart: Vector3, sens: Vector3, largeur: float, longueur: float) -> Array:
	var travers := sens.cross(Vector3.UP).normalized() * largeur / 2.0
	return _en_zone([depart - travers, depart + travers, depart + travers + sens * longueur, depart - travers + sens * longueur])


## Une part de disque devant celui qui frappe, de moins d'un demi-tour : [zones, morceaux].
static func cone(depart: Vector3, sens: Vector3, angle_deg: float, rayon: float) -> Array:
	var points := [depart]
	var parts := maxi(ceili(angle_deg / 8.0), 2)
	for i in parts + 1:
		points.append(depart + sens.rotated(Vector3.UP, deg_to_rad(angle_deg) * (0.5 - float(i) / parts)) * rayon)
	return _en_zone(points)


# Un polygone convexe à plat, en zone et en sol.
static func _en_zone(points: Array) -> Array:
	var milieu := Vector3.ZERO
	for point: Vector3 in points:
		milieu += point / points.size()
	var plans: Array[Plane] = []
	for i in points.size():
		var normale: Vector3 = (points[(i + 1) % points.size()] - points[i]).cross(Vector3.UP).normalized()
		if normale.dot(points[i] - milieu) < 0.0:
			normale = -normale
		plans.append(Plane(normale, points[i]))
	return [[plans], [PackedVector3Array(points)]]


## De quoi suivre le vrai sol, par des rayons vers le bas : pour « relief ».
static func relief_du_monde(quelqu_un: Node3D, masque := 1) -> Callable:
	return Terrain.du_monde(quelqu_un, masque)


## La même zone, plus grande : le sol qui rougeoie autour du trou.
static func elargir(zone: Array, marge := TOUR_DU_TROU) -> Array[Plane]:
	var grande: Array[Plane] = []
	for bord: Plane in zone:
		grande.append(Plane(bord.normal, bord.d + marge))
	return grande


func annoncer(repere: Transform3D, zones: Array, morceaux: Array, depuis: Vector3) -> void:
	_contours.assign(zones.map(SolBrise.contour))
	_commencer(repere, zones, morceaux, depuis)


## Comme annoncer(), pour un sol déjà en morceaux, chacun en PackedVector2Array (x, z) dans
## [param repere] : ce sont eux qui s'allument, leur contour qui porte le liseré, et eux qui
## partent au coup. [param zones] : la forme du sort lui-même, comme la ligne du rayon.
func annoncer_morceaux(repere: Transform3D, zones: Array, morceaux: Array, depuis: Vector3) -> void:
	_entiers = SolBrise.tels_quels(morceaux)
	_contours = SolBrise.contours(_entiers)
	_mesure = SolBrise.mesure_du_contour(_contours)
	var sol := []
	for morceau: PackedVector2Array in morceaux:
		var points := PackedVector3Array()
		for point in morceau:
			points.append(Vector3(point.x, 0.0, point.y))
		sol.append(points)
	_commencer(repere, zones, sol, depuis)


## Comme annoncer(), pour une zone au bord quelconque : [param boucles], des polygones à plat
## (x, z), pas forcément convexes. Le sol y est découpé en morceaux, comme d'habitude.
func annoncer_contour(repere: Transform3D, boucles: Array[PackedVector2Array], depuis: Vector3) -> void:
	_garder_entiers = false
	annoncer_morceaux(repere, [], boucles, depuis)


func _commencer(repere: Transform3D, zones: Array, morceaux: Array, depuis: Vector3) -> void:
	global_transform = repere
	_zones = zones
	fiche = _lire(style)
	if geste == "":
		geste = fiche["geste"]
	origine = (repere.affine_inverse() * depuis) * Vector3(1, 0, 1)
	if fiche["vers_le_centre"]:
		origine = (repere.affine_inverse() * milieu_du_coup) * Vector3(1, 0, 1) if milieu_du_coup.is_finite() else _centre(morceaux)
	portee = 0.1
	for morceau: PackedVector3Array in morceaux:
		for point in morceau:
			portee = maxf(portee, (point * Vector3(1, 0, 1)).distance_to(origine))
	_mesures = _mesurer_la_zone()
	if relief.is_valid():
		_terrain = Terrain.lever(morceaux, hauteur_ici)
	_nappe = image(null, _peinture(_shader_du_sol()))
	_nappe.visible = not (sol_casse_seul and _shader_du_sol() == SOL)  # une spirale, elle, reste
	_annonce = [_nappe]
	_tache = WorkerThreadPool.add_task(_decouper.bind(morceaux), true, "sol d'une zone")
	_preparer()
	suivre(0.0)


func suivre(part: float) -> void:
	_part = part
	if _tache >= 0 and WorkerThreadPool.is_task_completed(_tache):
		_recevoir()
	for noeuds: Array in [_annonce, _pics]:
		for noeud: GeometryInstance3D in noeuds:
			noeud.material_override.set_shader_parameter("part", part)
	_allumer()
	_suivre(part)


## Pour un coup qui ne dit quoi faire qu'au dernier moment : annoncé avec le geste « aucun »,
## il prend enfin son bord. Le sol, lui, continue où il en est.
func reveler(quel_geste: String) -> void:
	geste = quel_geste
	for noeud in _annonce:
		_dire_le_geste(noeud.material_override)
	if not pieces.is_empty():  # sinon, le bord viendra avec le sol
		_finir_le_bord()


## [param autour] : le sol qui reste au bord du trou (elargir()), dans le même repère ; après
## annoncer_morceaux(), les morceaux voisins, en PackedVector2Array.
func frapper(autour: Array = []) -> void:
	_recevoir()
	suivre(1.0)
	age = 0.0
	if fiche["casse"] or sol_casse_seul:
		for noeud in _annonce:
			noeud.visible = false
		_annonce.clear()
	if _casse():
		_blocs.material_override = matiere(SOL_BRISE)
		_blocs.visible = true
		if not autour.is_empty():
			var reste := SolBrise.nappe(autour.map(_piece_entiere), AU_SOL * 0.5) if _entiers.is_empty() \
				else SolBrise.nappe_entiere(SolBrise.tels_quels(autour), AU_SOL * 0.5, _contours, false)
			_tour = image(SolBrise.maillage(reste), matiere(RESTE))
			_donner_les_bords(_tour.material_override)
	for sorte in ["eclats", "fumee"]:
		if fiche.has(sorte) and not pieces.is_empty():
			_soulever(fiche[sorte], sorte == "fumee")
	_frapper()
	_process(0.0)
	# Doré : qui est dedans sans parer est étourdi (coup_dore.gd, même réglage que la couleur).
	if geste == "parer" and etourdit:
		load("res://scripts/coup_dore.gd").zone_frappe(self, "zone %s%s" % [style, "" if str(boss) == "" else ", " + str(boss)])


func annuler() -> void:
	queue_free()


## Ce que l'effet dure encore après le coup.
func duree_apres() -> float:
	return maxf(maxf(fiche["chute_s"] if _casse() else 0.0, fiche["reste_s"]), _fin_des_pics() if not _pics.is_empty() else 0.0)


# Vrai si c'est à elle de faire partir le sol.
func _casse() -> bool:
	return fiche["casse"] and not sol_casse_seul


func _fin_des_pics() -> float:
	return float(fiche["onde_s"]) + float(_ses_pics()["tient_s"]) + float(_ses_pics()["defait_s"]) * 1.4


# --- À écrire dans une allure ----------------------------------------------------------

func _preparer() -> void:
	pass


## Ce qui peint le sol pendant l'annonce.
func _shader_du_sol() -> Shader:
	return SOL


## Le sol vient d'être découpé : « pieces » est rempli.
func _sol_pret() -> void:
	pass


func _suivre(_part_de_l_annonce: float) -> void:
	pass


func _frapper() -> void:
	pass


## Après le coup, à chaque image ; « age » dit depuis quand.
func _apres() -> void:
	pass


# --- Outils ---------------------------------------------------------------------------

func image(forme: Mesh, avec: Material) -> MeshInstance3D:
	var noeud := MeshInstance3D.new()
	noeud.mesh = forme
	noeud.material_override = avec
	noeud.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(noeud)
	return noeud


## Une matière déjà aux couleurs du coup.
func matiere(shader: Shader) -> ShaderMaterial:
	var nouvelle := ShaderMaterial.new()
	nouvelle.shader = shader
	for nom in ["allure", "onde_s", "reste_s", "vers_le_centre"]:
		nouvelle.set_shader_parameter(nom, fiche[nom])
	nouvelle.set_shader_parameter("duree_s", fiche["chute_s"])
	nouvelle.set_shader_parameter("couleur", Color(fiche["couleur"]))
	nouvelle.set_shader_parameter("magie", Color(fiche["magie"]))
	nouvelle.set_shader_parameter("bruit", BRUIT)
	nouvelle.set_shader_parameter("origine", Vector2(origine.x, origine.z))
	nouvelle.set_shader_parameter("portee", portee)
	nouvelle.set_shader_parameter("limite", limite)
	for nom: String in _terrain:
		nouvelle.set_shader_parameter(nom, _terrain[nom])
	return nouvelle


## Un carré que son shader tourne vers la caméra.
func carre(shader: Shader) -> MeshInstance3D:
	var noeud := image(carre_nu(), matiere(shader))
	noeud.custom_aabb = AABB(Vector3.ONE * -8.0, Vector3.ONE * 16.0)
	return noeud


## De quoi baisser la lumière du décor : le réglage « force », de 0 à 1.
func penombre() -> MeshInstance3D:
	var noeud := image(carre_nu(), matiere(PENOMBRE))
	noeud.material_override.render_priority = -2
	noeud.custom_aabb = AABB(Vector3.ONE * -500.0, Vector3.ONE * 1000.0)
	return noeud


## Des grains qui filent en spirale vers un point, depuis [param jusqu_a] mètres autour.
func aspirer(forme: Mesh, shader: Shader, nombre: int, jusqu_a: float) -> MultiMeshInstance3D:
	var semis := MultiMesh.new()
	semis.transform_format = MultiMesh.TRANSFORM_3D
	semis.use_custom_data = true
	semis.mesh = forme
	semis.instance_count = nombre
	for i in nombre:
		semis.set_instance_transform(i, Transform3D.IDENTITY)
		semis.set_instance_custom_data(i, Color(randf(), randf(), randf(), randf()))
	var noeud := MultiMeshInstance3D.new()
	noeud.multimesh = semis
	noeud.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	noeud.custom_aabb = AABB(Vector3.ZERO, Vector3.ZERO).grow(jusqu_a + 3.0)
	noeud.material_override = matiere(shader)
	noeud.material_override.set_shader_parameter("aspiration_m", jusqu_a)
	noeud.material_override.set_shader_parameter("pierre", _couleur_du_sol())
	add_child(noeud)
	return noeud


static func carre_nu() -> QuadMesh:
	var un := QuadMesh.new()
	un.size = Vector2.ONE
	return un


## Un éclat de pierre cassé, large de 1 : le même bloc de roche que partout, en petit.
static func caillou() -> ArrayMesh:
	return Roche.bloc(2)


func _process(delta: float) -> void:
	if age < 0.0:
		return
	age += delta
	for noeuds: Array in [_annonce, [_blocs, _tour], _grains, _pics]:
		for noeud: GeometryInstance3D in noeuds:
			if noeud != null:
				noeud.material_override.set_shader_parameter("age", age)
	_allumer()
	if _blocs != null and age > float(fiche["chute_s"]) + 0.3:
		_blocs.visible = false
	for foret in _pics:
		foret.visible = age < _fin_des_pics()
	_apres()
	if age > duree_apres() + 0.3:
		queue_free()


# --- L'annonce --------------------------------------------------------------------------

## La ligne de ce boss, ou celle de la pierre.
static func matiere_de(qui: String) -> Dictionary:
	var toutes := _lire("matieres")
	var sienne: Dictionary = toutes.get(qui, toutes["pierre"])
	return (toutes[sienne["comme"]] as Dictionary).merged(sienne, true) if sienne.has("comme") else sienne


# Comment le sol travaille : comme le dit ce coup, sinon comme chez ce boss.
func _travail() -> Dictionary:
	return (_lire("sol") as Dictionary).merged(fiche.get("sol", matiere_de(boss)["sol"]), true)


# Celle du coup, sauf si la matière casse autrement : la neige, en petits bouts.
func _taille_d_un_morceau() -> float:
	return float(_travail().get("morceau_m", fiche["morceau_m"]))


func _couleur_du_sol() -> Color:
	if teinte_du_sol == null:
		return Color(matiere_de(boss).get("terrain", "524f63"))
	return teinte_du_sol.call(origine) if teinte_du_sol is Callable else teinte_du_sol


# Une matière qui sait où est le bord, quoi faire et de qui ça vient.
func _peinture(shader: Shader) -> ShaderMaterial:
	var peinture := matiere(shader)
	_donner_les_bords(peinture)
	_dire_le_geste(peinture)
	peinture.set_shader_parameter("pierre", _couleur_du_sol())
	var sienne := matiere_de(boss)
	for nom in ["fond", "poudre", "lueur"]:
		peinture.set_shader_parameter(nom, Color(sienne[nom]))
	peinture.set_shader_parameter("autour", Color(sienne.get("autour", sienne["lueur"])))
	peinture.set_shader_parameter("rayonne", sienne.get("rayonne", 0.0))
	if sienne.has("flanc"):
		peinture.set_shader_parameter("flanc", Color(sienne["flanc"]))
	var couleurs: Dictionary = _lire("gestes")[geste]
	var en_or := float(couleurs.get("veines_or", 0.0))
	if en_or > 0.0 and shader in [PLAQUES, PLAQUES_SIMPLES, LUEUR]:
		# Ce qui se lève au-dessus des fentes en reçoit l'or ; le sol, lui, fait le partage (sol.gdshader).
		peinture.set_shader_parameter("lueur", Color(couleurs["vif"]))
		peinture.set_shader_parameter("autour", Color(couleurs["lisere"]).darkened(0.4))
		peinture.set_shader_parameter("rayonne", maxf(sienne.get("rayonne", 0.0), en_or))
	for couche in ["depot", "fil"]:
		var r: Array = sienne[couche]
		peinture.set_shader_parameter(couche + "_motif", MOTIFS.find(r[0]))
		peinture.set_shader_parameter(couche, Color(r[1]))
		peinture.set_shader_parameter(couche + "_force", r[2])
	var travail := _travail()
	for nom: String in travail:
		peinture.set_shader_parameter(nom, travail[nom])
	peinture.set_shader_parameter("souleve", travail["leve_m"] > 0.0)
	return peinture


func _dire_le_geste(peinture: ShaderMaterial) -> void:
	var couleurs: Dictionary = _lire("gestes")[geste]
	peinture.set_shader_parameter("geste", GESTES.find(geste))
	# Sur un sol clair, l'or pâle se perdrait : il fonce autour de son cœur blanc.
	var clair := smoothstep(0.3, 0.45, _couleur_du_sol().get_luminance())
	peinture.set_shader_parameter("lisere", Color(couleurs["lisere"]).lerp(Color(couleurs.get("sur_clair", couleurs["lisere"])), clair))
	peinture.set_shader_parameter("lisere_vif", Color(couleurs["vif"]))
	peinture.set_shader_parameter("clair", clair)
	for nom in ["epais_m", "eclaire_m", "flammes_m", "rais_m", "rais_couvre", "brise", "veines_or"]:
		peinture.set_shader_parameter(nom, couleurs.get(nom, 0.0))
	peinture.set_shader_parameter("epais_min_m", fiche.get("braise_min_m", 0.012))


# Le sol est découpé : ce qui s'en soulève, ce qui roule dessus, ce qui en monte.
func _finir_l_annonce() -> void:
	var travail := _travail()
	var surface := 0.0
	for piece: Array in pieces:
		surface += absf(SolBrise._aire(piece[0]))
	if travail["leve_m"] > 0.0 and not sol_casse_seul:
		_blocs.material_override = _peinture(PLAQUES if _lire("sol")["relit_ecran"] else PLAQUES_SIMPLES)
		_blocs.material_override.render_priority = 1  # par-dessus le trou noir qu'ils laissent
		_blocs.visible = true
		_annonce.append(_blocs)
	if travail["lueur_m"] > 0.0 and not sol_casse_seul:
		var lueur := image(SolBrise.maillage(SolBrise.rideaux(pieces, [], true)), _peinture(LUEUR))
		lueur.material_override.set_shader_parameter("haut_m", travail["lueur_m"])
		lueur.material_override.render_priority = 1
		_annonce.append(lueur)
	_annonce.append(_semer(caillou(), GRAVATS, surface * float(travail["gravats_par_m2"]), not travail["glisse"]))
	if travail["pierres_au_bord"] > 0:
		var au_bord := _semer(caillou(), GRAVATS, travail["pierres_au_bord"], true, _coins_du_bord())
		var a_part := {"glisse": false, "saute_m": 0.05, "taille_m": 0.5}
		for nom: String in a_part:
			au_bord.material_override.set_shader_parameter(nom, a_part[nom])
		_annonce.append(au_bord)
	var volutes := _semer(carre_nu(), VOLUTES, surface * float(travail["poussiere_par_m2"]))
	volutes.material_override.set_shader_parameter("planche", FUMEE)
	volutes.material_override.render_priority = 2
	_annonce.append(volutes)
	var r: Dictionary = matiere_de(boss)["grains"]
	var volants := _semer(carre_nu(), GRAINS, r["nombre"])
	volants.material_override.set_shader_parameter("teinte", Color(r["teinte"]))
	for nom in ["brille", "monte_m", "file_m", "taille_m", "etire"]:
		volants.material_override.set_shader_parameter(nom, r[nom])
	_annonce.append(volants)
	_annonce.append_array(_son_volume(surface))
	_finir_le_bord()
	if not _ses_pics().is_empty():
		_pics = Pics.planter(self, _ses_pics(), hauteur if hauteur > 0.0 else float(_ses_pics()["hauteur"]))
	for noeud in _annonce:
		noeud.custom_aabb = _nappe.mesh.get_aabb().grow(3.0)


# Ce qui se dresse sur la zone selon la matière du boss : des colonnes, des blocs qui flottent.
func _son_volume(surface: float) -> Array[GeometryInstance3D]:
	var volume: Array[GeometryInstance3D] = []
	var sienne := matiere_de(boss)
	if sienne.has("colonnes"):
		var c: Dictionary = sienne["colonnes"]
		var colonnes := _semer(carre_nu(), GERBES if c.has("gerbe") else COLONNES, minf(surface * float(c["par_m2"]), c["max"]))
		if c.has("gerbe"):
			colonnes.material_override.set_shader_parameter("gerbe", float(c["gerbe"]))
		else:
			colonnes.material_override.set_shader_parameter("planche", FUMEE)
		colonnes.material_override.set_shader_parameter("teinte", Color(c["teinte"]))
		for nom in ["hauteur_m", "large_m", "opacite", "tourbillon"]:
			colonnes.material_override.set_shader_parameter(nom, c[nom])
		volume.append(colonnes)
	if sienne.has("blocs"):
		var b: Dictionary = sienne["blocs"]
		var places := []
		for i in ceili(minf(surface * float(b["par_m2"]), b["max"])):
			var ici := _au_hasard()
			places.append([ici, (ici - origine).normalized()])
		volume.append_array(lever_des_blocs(places, {"taille_m": b["bloc_m"], "monte_m": b["monte_m"],
				"pierre": Color(b["roche"]), "magie": Color(b["dessous"])}))
	return volume


# Ce qui monte du bord : à parer, des flammes ou des rayons, leurs étincelles et leur lampe.
func _finir_le_bord() -> void:
	var g: Dictionary = _lire("gestes")[geste]
	var dehors := float(g.get("dehors_m", 0.0))
	if dehors > 0.0 and _nappe.visible and _entiers.is_empty():  # des morceaux entiers ont déjà un bord cassé
		var eclate := image(SolBrise.maillage(SolBrise.couronne(_contours, dehors, AU_SOL)), _peinture(BORD_DEHORS))
		for noeud: MeshInstance3D in [_nappe, eclate]:
			noeud.material_override.set_shader_parameter("dehors_m", dehors)
		_annonce.append(eclate)
	for sorte: Array in [["flammes_m", FLAMMES], ["rais_m", RAIS]]:
		if float(g.get(sorte[0], 0.0)) > 0.0:
			var montent := image(SolBrise.maillage(SolBrise.rideaux([], _contours, false)), _peinture(sorte[1]))
			montent.material_override.render_priority = 2
			_annonce.append(montent)
	if int(g["etincelles"]) > 0:
		var grains := _semer(carre_nu(), GRAINS, g["etincelles"], true, _le_long_du_bord(int(g["etincelles"])))
		for nom in ["teinte", "brille", "monte_m", "file_m", "taille_m", "etire"]:
			grains.material_override.set_shader_parameter(nom, Color(g["lisere"]) if nom == "teinte" else g["grain"][nom])
		_annonce.append(grains)
	if float(g["lampe"]) > 0.0:
		_lampe = lampe(Color(g["lisere"]), portee * 1.5 + float(g["lampe_m"]))
		_lampe.position = _centre([_coins()]) + Vector3.UP * float(g["lampe_haut_m"])


# La lampe du bord : elle monte avec l'annonce, brûle au coup, puis s'éteint.
func _allumer() -> void:
	if _lampe != null:
		var bat := 0.88 + 0.12 * sin(_part * 40.0)
		_lampe.light_energy = float(_lire("gestes")[geste]["lampe"]) * bat * smoothstep(0.0, 0.05, _part) * lerpf(0.55, 1.0, _part) * (1.0 - smoothstep(0.05, 0.45, age))


## Une vraie lumière, éteinte : son énergie est à régler. Sans ombre, pour rester légère.
func lampe(teinte: Color, loin: float) -> OmniLight3D:
	var une := OmniLight3D.new()
	une.light_color = teinte
	une.omni_range = loin
	une.omni_attenuation = 1.2
	une.light_specular = 0.6
	une.light_energy = 0.0
	add_child(une)
	return une


func _ses_pics() -> Dictionary:
	return fiche.get("pics", matiere_de(boss).get("pics", {}))


## Beaucoup de fois la même forme, en un dessin. [param places] : [Transform3D, Color].
func semer_des_formes(forme: Mesh, places: Array, habit: Material) -> MultiMeshInstance3D:
	var semis := MultiMesh.new()
	semis.transform_format = MultiMesh.TRANSFORM_3D
	semis.use_custom_data = true
	semis.mesh = forme
	semis.instance_count = places.size()
	for i in places.size():
		semis.set_instance_transform(i, places[i][0])
		semis.set_instance_custom_data(i, places[i][1])
	var noeud := MultiMeshInstance3D.new()
	noeud.multimesh = semis
	noeud.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	noeud.material_override = habit
	noeud.custom_aabb = AABB(origine, Vector3.ZERO).grow(portee + 5.0)
	add_child(noeud)
	return noeud


## Des blocs arrachés au sol, à [param places] : [point, sens], comme le veut
## blocs_leves.gdshader. [param reglages] : ce qui change dans ce shader.
func lever_des_blocs(places: Array, reglages: Dictionary) -> Array[MultiMeshInstance3D]:
	var habit := matiere(BLOCS_LEVES)
	habit.set_shader_parameter("pierre", _couleur_du_sol())
	for nom: String in reglages:
		habit.set_shader_parameter(nom, reglages[nom])
	var tas := []
	for i in Roche.FORMES:
		tas.append([])
	for i in places.size():
		var ici: Vector3 = places[i][0]
		var sens: Vector3 = places[i][1]
		tas[i % Roche.FORMES].append([Transform3D(Basis.IDENTITY, Vector3(ici.x, hauteur_ici(ici), ici.z)),
			Color(ici.distance_to(origine) / portee, randf(), sens.x, sens.z)])
	var leves: Array[MultiMeshInstance3D] = []
	for i in Roche.FORMES:
		if not tas[i].is_empty():
			leves.append(semer_des_formes(Roche.bloc(i), tas[i], habit))
	return leves


## Le plus de mètres jusqu'à un bord, parmi les zones qui contiennent [param point].
func jusqu_au_bord(point: Vector3) -> float:
	if not _entiers.is_empty():
		var plat := Vector2(point.x, point.z)
		var dedans := _entiers.any(func(piece: Array) -> bool: return Geometry2D.is_point_in_polygon(plat, piece[0]))
		return float(_mesure.call(plat).x) * (1.0 if dedans else -1.0)
	var mieux := -INF
	for zone: Array in _zones:
		var ici := INF
		for bord: Plane in zone:
			ici = minf(ici, -bord.distance_to(point))
		mieux = maxf(mieux, ici)
	return mieux


# Des points espacés pareil sur tout le contour.
func _le_long_du_bord(nombre: int) -> PackedVector3Array:
	var traits := []
	var tour := 0.0
	for coins in _contours:
		for i in coins.size():
			var suivant := coins[(i + 1) % coins.size()]
			traits.append([coins[i], suivant])
			tour += coins[i].distance_to(suivant)
	var points := PackedVector3Array()
	for bout: Array in traits:
		var combien := maxi(roundi(nombre * (bout[0] as Vector2).distance_to(bout[1]) / maxf(tour, 0.01)), 1)
		for n in combien:
			var ici: Vector2 = (bout[0] as Vector2).lerp(bout[1], (n + randf()) / combien)
			points.append(Vector3(ici.x, 0.0, ici.y))
	return points


# Les angles des zones, l'une après l'autre.
func _coins() -> PackedVector3Array:
	var coins := PackedVector3Array()
	for contour in _contours:
		for point in contour:
			coins.append(Vector3(point.x, 0.0, point.y))
	return coins


## La hauteur du sol à cet endroit, dans le repère de la zone.
func hauteur_ici(point: Vector3) -> float:
	if not relief.is_valid():
		return 0.0
	var la := global_transform * (point * Vector3(1, 0, 1))
	return (global_transform.affine_inverse() * Vector3(la.x, relief.call(la), la.z)).y


# Là où une fente rejoint le bord, et aux angles : les pierres s'y arrachent.
func _coins_du_bord() -> PackedVector3Array:
	var coins := PackedVector3Array()
	if not _entiers.is_empty():
		return _coins()  # le bord est fait de leurs angles
	for piece: Array in pieces:
		for point: Vector2 in piece[0]:
			var ici := Vector3(point.x, 0.0, point.y)
			for zone: Array in _zones:
				var dedans := INF
				for bord: Plane in zone:
					dedans = minf(dedans, bord.d - bord.normal.dot(ici))
				if absf(dedans) < 0.03:
					coins.append(ici)
	return coins


# Des grains semés sur le sol frappé, ou autour de [param places]. INSTANCE_CUSTOM : tirage,
# distance à celui qui frappe, deux tirages.
func _semer(forme: Mesh, shader: Shader, nombre: float, sur_place := true, places := PackedVector3Array()) -> MultiMeshInstance3D:
	var combien := mini(ceili(nombre), int(_lire("sol")["grains_max"])) if not pieces.is_empty() else 0
	var noeud := aspirer(forme, shader, combien, portee)
	noeud.material_override = _peinture(shader)
	var depart := float(_mesures["depart_m"])
	for i in combien:
		var ici := _au_hasard() if sur_place else Vector3.ZERO
		if not places.is_empty():
			ici = places[i % places.size()] + Vector3(randf_range(-0.3, 0.3), 0.0, randf_range(-0.3, 0.3))
		if sur_place:
			ici.y = hauteur_ici(ici)
		var loin := (ici.distance_to(origine) - depart) / maxf(portee - depart, 0.01)
		noeud.multimesh.set_instance_transform(i, Transform3D(Basis.IDENTITY, ici))
		noeud.multimesh.set_instance_custom_data(i, Color(randf(), clampf(loin, 0.0, 1.0), randf(), randf()))
	return noeud


# Un point pris sur le sol peint.
func _au_hasard() -> Vector3:
	var points: PackedVector2Array = pieces.pick_random()[0]
	var place := points[randi() % points.size()].lerp(points[randi() % points.size()], randf())
	return Vector3(place.x, 0.0, place.y)


# Des grains tirés au hasard sur tout le sol frappé.
func _soulever(r: Dictionary, en_fumee: bool) -> void:
	var semis := MultiMesh.new()
	semis.transform_format = MultiMesh.TRANSFORM_3D
	semis.use_custom_data = true
	semis.mesh = carre_nu() if en_fumee else caillou()
	semis.instance_count = int(r["nombre"])
	for i in semis.instance_count:
		var ici := _au_hasard()
		semis.set_instance_transform(i, Transform3D(Basis.IDENTITY, ici + Vector3.UP * 0.05))
		semis.set_instance_custom_data(i, Color(ici.distance_to(origine) / portee,
			randf(), randf(), float(r["taille"]) * randf_range(0.6, 1.3)))
	var noeud := MultiMeshInstance3D.new()
	noeud.multimesh = semis
	noeud.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	noeud.custom_aabb = AABB(origine, Vector3.ZERO).grow(portee + 4.0)
	noeud.material_override = matiere(POUSSIERE if en_fumee else ECLATS)
	noeud.material_override.set_shader_parameter("vie_s", r["vie_s"])
	if en_fumee:
		noeud.material_override.set_shader_parameter("opacite", r.get("opacite", 1.0))
		noeud.material_override.set_shader_parameter("planche", FUMEE)
	else:
		noeud.material_override.set_shader_parameter("pierre", _couleur_du_sol())
		if matiere_de(boss).has("cassure"):
			noeud.material_override.set_shader_parameter("roche", Color(matiere_de(boss)["cassure"]))
	add_child(noeud)
	_grains.append(noeud)


# Dans un fil : rien ici ne touche à la scène.
func _decouper(morceaux: Array) -> void:
	if _entiers.is_empty():
		var trouves := SolBrise.decouper(morceaux, _taille_d_un_morceau())
		_coupe = {"pieces": trouves, "nappe": SolBrise.nappe(trouves, AU_SOL)}
	else:
		var gardes := _entiers if _garder_entiers else SolBrise.decouper(morceaux, _taille_d_un_morceau())
		_coupe = {"pieces": gardes, "nappe": SolBrise.nappe_entiere(gardes, AU_SOL, _contours)}
	if _casse() or _travail()["leve_m"] > 0.0:
		_coupe["blocs"] = SolBrise.blocs(_coupe["pieces"], epaisseur_du_sol * float(_travail().get("epaisseur_m", 1.0)), teinte_du_sol if teinte_du_sol != null else _couleur_du_sol())


func _attendre() -> void:
	if _tache >= 0:
		WorkerThreadPool.wait_for_task_completion(_tache)
		_tache = -1


func _recevoir() -> void:
	if _tache < 0:
		return
	_attendre()
	pieces = _coupe["pieces"]
	_nappe.mesh = SolBrise.maillage(_coupe["nappe"])
	if _coupe.has("blocs"):
		_blocs = image(SolBrise.maillage(_coupe["blocs"]), matiere(SOL_BRISE))
		# Les morceaux volent plus loin que leur maillage au repos.
		_blocs.custom_aabb = _blocs.mesh.get_aabb().grow(12.0)
		_blocs.visible = false
	_coupe = {}
	_finir_l_annonce()
	_sol_pret()


func _donner_les_bords(a: ShaderMaterial) -> void:
	for nom: String in _mesures:
		a.set_shader_parameter(nom, _mesures[nom])


# Tout ce que les shaders savent de la forme de la zone.
func _mesurer_la_zone() -> Dictionary:
	var bords := PackedVector4Array()
	var longs := PackedVector2Array()  # pour dessiner le long du contour
	var tour := 0.0
	var depart := INF
	if not _entiers.is_empty():
		for boucle in _contours:
			for n in boucle.size():
				tour += boucle[n].distance_to(boucle[(n + 1) % boucle.size()])
				depart = minf(depart, Vector2(origine.x, origine.z).distance_to(Geometry2D.get_closest_point_to_segment(
					Vector2(origine.x, origine.z), boucle[n], boucle[(n + 1) % boucle.size()])))
		bords.resize(BORDS_MAX)
		longs.resize(BORDS_MAX)
		return {"nombre": 0, "bords": bords, "longs": longs, "tour_m": tour, "par_morceaux": true,
			"depart_m": 0.0 if jusqu_au_bord(origine) > 0.0 or _contours.is_empty() else depart}
	for i in _contours.size():
		var contour := _contours[i]
		tour = 0.0
		for n in contour.size():
			var vers := contour[(n + 1) % contour.size()] - contour[n]
			if bords.size() == BORDS_MAX or vers.length() < 0.001:
				continue
			var normale := Vector2(vers.y, -vers.x).normalized()
			bords.append(Vector4(normale.x, normale.y, normale.dot(contour[n]), i))
			longs.append(Vector2(vers.normalized().dot(contour[n]), tour))
			tour += vers.length()
		depart = minf(depart, maxf(-_jusqu_au_contour(contour, Vector2(origine.x, origine.z)), 0.0))
	var nombre := bords.size()
	bords.resize(BORDS_MAX)
	longs.resize(BORDS_MAX)
	return {"nombre": nombre, "bords": bords, "longs": longs, "tour_m": tour, "disque": _en_disque(_contours),
		"depart_m": depart if _contours.size() > 0 else 0.0}


# Un seul contour, tous ses angles à la même distance du milieu : (x, z, rayon), le rayon
# étant celui des côtés, un cheveu en dedans des angles. Sinon, un rayon négatif.
static func _en_disque(contours: Array[PackedVector2Array]) -> Vector3:
	var non := Vector3(0.0, 0.0, -1.0)
	if contours.size() != 1 or contours[0].size() < 24:
		return non
	var milieu := Vector2.ZERO
	for point in contours[0]:
		milieu += point / contours[0].size()
	var rayon := milieu.distance_to(contours[0][0])
	for i in contours[0].size():
		if absf(milieu.distance_to(contours[0][i]) - rayon) > 0.002 * rayon \
				or absf(contours[0][i].distance_to(contours[0][i - 1]) - TAU * rayon / contours[0].size()) > 0.02 * rayon:
			return non
	return Vector3(milieu.x, milieu.y, rayon * cos(PI / contours[0].size()))


static func _jusqu_au_contour(contour: PackedVector2Array, point: Vector2) -> float:
	var pres := INF
	for n in contour.size():
		var vers := contour[(n + 1) % contour.size()] - contour[n]
		if vers.length() > 0.001:
			pres = minf(pres, Vector2(vers.y, -vers.x).normalized().dot(contour[n] - point))
	return pres


static func _piece_entiere(morceau: PackedVector3Array) -> Array:
	var plat := PackedVector2Array()
	for point in morceau:
		plat.append(Vector2(point.x, point.z))
	var loin := PackedFloat32Array()
	loin.resize(plat.size() + 1)
	loin.fill(1.0)
	return [plat, Vector2.ZERO, 0.0, loin]


static func _centre(morceaux: Array) -> Vector3:
	var cadre := AABB(morceaux[0][0], Vector3.ZERO) if not morceaux.is_empty() else AABB()
	for morceau: PackedVector3Array in morceaux:
		for point in morceau:
			cadre = cadre.expand(point)
	return cadre.get_center() * Vector3(1, 0, 1)


## La couleur qui dit quoi faire (« gestes »), pour ce qui n'est pas une zone : le bord d'un
## corps qui va frapper, une vague. [param laquelle] : « lisere », ou « vif » pour le cœur.
static func couleur_du_geste(quel_geste: String, laquelle := "lisere") -> Color:
	return Color(_lire("gestes")[quel_geste][laquelle])


static func _lire(nom: String) -> Dictionary:
	if _fiches.is_empty():
		_fiches = JSON.parse_string(FileAccess.get_file_as_string(CHEMIN_REGLAGES))
	return _fiches[nom]

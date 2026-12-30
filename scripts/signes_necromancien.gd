extends Node3D
## =============================================================================
## signes_necromancien.gd — Ce qu'on voit des sorts du nécromancien
## =============================================================================
## Posé sur lui par necromanciens.gd ; ne décide de rien (necromancien.gd). Le sol
## prévient, dans la matière commune à tous (effets_zone.json, ligne « necromancien ») :
## os et cendre, lueur vert sourd. Ceux qu'il a relevés ont les yeux de cette couleur.

const EffetZone := preload("res://scripts/effets_zone/effet_zone.gd")
const Annonce := preload("res://scenes/effets_zone/annonce.tscn")
const TombeOuverte := preload("res://scripts/tombe_ouverte.gd")
## Peu de bouffées, et petites : de grands carrés transparents coûtent cher à dessiner.
const Poussiere := preload("res://scripts/poussiere_de_pierre.gd")
const SQUELETTE := preload("res://assets/creatures/squelettes/squelette-archer.glb")
const VERT := Color(0.42, 0.62, 0.33)
const HAUTEUR_CRANE := 0.9     # m
const HAUTEUR_MAIN := 2.0      # m : d'où part le crâne
const SOMMET := 3.5            # m : le haut de sa course
const SOUS_TERRE := 1.7        # m
const ONDE_M := 9.0

var _lui: CharacterBody3D
var _zones: Array[Node3D] = []
var _crane: Node3D
var _depart := Vector3.ZERO
var _duree := 1.0
var _lampe: OmniLight3D
var _lueur: OmniLight3D  # au ras des tombes qui s'ouvrent


static func poser(lui: CharacterBody3D) -> void:
	var signes: Node3D = (load("res://scripts/signes_necromancien.gd") as GDScript).new()
	signes.name = "Signes"
	signes._lui = lui
	lui.sort_commence.connect(signes._sur_debut)
	lui.sort_fini.connect(signes._sur_fin)
	lui.add_child(signes)
	if float(lui.donnees.get("fumee", 0.0)) <= 0.0:  # le mage draugr a déjà sa fumée bleue
		yeux_verts(lui)


func _ready() -> void:
	_lampe = OmniLight3D.new()
	_lampe.light_color = VERT
	_lampe.light_energy = 0.0
	_lampe.omni_range = 6.0
	_lampe.position = Vector3(0.0, HAUTEUR_MAIN, 0.0)
	add_child(_lampe)
	_lueur = _lampe.duplicate()
	_lueur.top_level = true
	add_child(_lueur)


func _process(_delta: float) -> void:
	if _zones.is_empty():
		return
	var part := clampf(1.0 - _lui.reste / _duree, 0.0, 1.0)
	_lampe.light_energy = part * 2.5
	_lueur.light_energy = part * 3.0 if _crane == null else 0.0
	for zone in _zones:
		zone.suivre(part)
	if _crane == null:
		return
	# Il monte, plane, puis tombe droit sur le milieu : au sol quand le coup s'abat.
	var ou := _depart.lerp(_zones[0].global_position, smoothstep(0.0, 0.85, part))
	ou.y = lerpf(_depart.y, _zones[0].global_position.y, part * part) + SOMMET * 4.0 * part * (1.0 - part)
	_crane.global_position = ou
	_crane.look_at(ou + (_zones[0].global_position - _depart) * Vector3(1, 0, 1) + Vector3(0.01, 0, 0), Vector3.UP, true)
	_crane.rotate_object_local(Vector3.RIGHT, part * 1.1)


func _sur_debut(sort: int, duree: float, lieux: Array[Vector3]) -> void:
	_duree = duree
	var releve: bool = sort == _lui.Magie.RELEVER
	var relief := EffetZone.relief_du_monde(_lui)
	for lieu in lieux:
		if releve:  # rien à esquiver : la terre s'ouvre, c'est tout
			var tombe := TombeOuverte.new()
			_lui.add_child(tombe)
			tombe.ouvrir(lieu, relief, VERT)
			_zones.append(tombe)
			continue
		var zone := Annonce.instantiate()
		zone.boss = "necromancien"
		zone.geste = "esquiver"
		zone.relief = relief
		_lui.add_child(zone)
		var sol := EffetZone.rond(float(_lui._reglages["crane"]["rayon_m"]))
		zone.annoncer(Transform3D(Basis.IDENTITY, lieu), sol[0], sol[1], _lui.global_position)
		_zones.append(zone)
	if releve:
		_eclairer_les_tombes(lieux)
		return
	_depart = _lui.global_position + Vector3.UP * HAUTEUR_MAIN
	_crane = _tete_en_feu()
	_crane.top_level = true
	_lui.add_child(_crane)
	_crane.global_position = _depart


# Une seule lampe basse pour toutes : la lueur sort de terre.
func _eclairer_les_tombes(lieux: Array[Vector3]) -> void:
	var milieu := Vector3.ZERO
	for lieu in lieux:
		milieu += lieu / lieux.size()
	var loin := 0.0
	for lieu in lieux:
		loin = maxf(loin, lieu.distance_to(milieu))
	_lueur.global_position = milieu + Vector3.UP * 0.35
	_lueur.omni_range = loin + 2.5


func _sur_fin(_sort: int, abouti: bool) -> void:
	for zone in _zones:
		if abouti:
			zone.frapper()
		else:
			zone.annuler()
	if _crane != null:
		_crane.queue_free()
		_crane = null
	if abouti and not _zones.is_empty():
		for zone in _zones:
			var demi: float = zone.portee * 0.6
			Poussiere.souffler(zone, Vector3.UP * 0.2, Vector3(demi, 0.1, demi), 6, 0.8, Vector3.ZERO, 1.2, Poussiere.TERRE)
	_zones.clear()
	var fondu := create_tween().set_parallel()
	fondu.tween_property(_lampe, "light_energy", 0.0, 0.4)
	fondu.tween_property(_lueur, "light_energy", 0.0, 0.9)


# Une vraie tête de squelette, sans casque, prise sur le corps de l'archer. Elle garde sa
# couleur d'os ; le feu vert couve dessous et brille dans les orbites.
static func _tete_en_feu() -> Node3D:
	var crane := Node3D.new()
	var corps := SQUELETTE.instantiate()
	var tete: Mesh = (corps.find_children("Head", "MeshInstance3D", true, false)[0] as MeshInstance3D).mesh
	var boite := tete.get_aabb()
	crane.scale = Vector3.ONE * HAUTEUR_CRANE / boite.size.y
	for nom: String in ["Head", "Eyes"]:
		var maille := MeshInstance3D.new()
		maille.mesh = (corps.find_children(nom, "MeshInstance3D", true, false)[0] as MeshInstance3D).mesh
		maille.position = -boite.get_center()
		crane.add_child(maille)
		if nom == "Eyes":
			_verdir(maille)
			continue
		var os := (maille.mesh.surface_get_material(0) as BaseMaterial3D).duplicate() as BaseMaterial3D
		os.emission_enabled = true
		os.emission = VERT
		os.emission_texture = os.albedo_texture
		os.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
		os.emission_energy_multiplier = 0.9
		maille.material_override = os
	corps.free()
	var lampe := OmniLight3D.new()
	lampe.light_color = VERT
	lampe.light_energy = 2.0
	lampe.omni_range = 5.0
	crane.add_child(lampe)
	return crane


## Il sort de terre en [param duree] secondes, les yeux verts.
static func lever(releve: CharacterBody3D, duree: float) -> void:
	yeux_verts(releve)
	var corps: Node3D = releve.modele_racine
	corps.position.y = -SOUS_TERRE
	releve.create_tween().tween_property(corps, "position:y", 0.0, duree).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


## Marche aussi si les morceaux du corps sont réunis et cachés : les yeux se remontrent,
## un rien devant ceux du corps.
static func yeux_verts(ennemi: CharacterBody3D) -> void:
	for yeux: MeshInstance3D in ennemi.modele_racine.find_children("*Eyes*", "MeshInstance3D", true, false):
		_verdir(yeux)
		yeux.visible = true


# Des yeux, et parfois leur halo : une seconde surface, à plat devant eux.
static func _verdir(yeux: MeshInstance3D) -> void:
	var oeil := StandardMaterial3D.new()
	oeil.albedo_color = VERT
	oeil.emission_enabled = true
	oeil.emission = VERT
	oeil.emission_energy_multiplier = 2.5
	oeil.grow = true
	oeil.grow_amount = 0.004
	yeux.set_surface_override_material(0, oeil)
	if yeux.mesh.get_surface_count() < 2:
		return
	var fondu := Gradient.new()
	fondu.set_color(0, Color(VERT, 0.6))
	fondu.set_color(1, Color(VERT, 0.0))
	var lueur := GradientTexture2D.new()
	lueur.gradient = fondu
	lueur.fill = GradientTexture2D.FILL_RADIAL
	lueur.fill_from = Vector2(0.5, 0.5)
	lueur.fill_to = Vector2(1.0, 0.5)
	var halo := StandardMaterial3D.new()
	halo.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	halo.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	halo.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	halo.cull_mode = BaseMaterial3D.CULL_DISABLED
	halo.albedo_texture = lueur
	yeux.set_surface_override_material(1, halo)


## Sa mort : une onde de cendre s'écarte de lui, et la lueur quitte les siens.
static func liberer(lui: CharacterBody3D, siens: Array) -> void:
	Poussiere.souffler(lui, Vector3.UP * 0.3, Vector3(ONDE_M, 0.2, ONDE_M) * 0.6, 16, 1.1)
	var eclair := OmniLight3D.new()
	eclair.light_color = VERT
	eclair.light_energy = 5.0
	eclair.omni_range = ONDE_M + 3.0
	eclair.position = Vector3(0.0, 1.5, 0.0)
	lui.add_child(eclair)
	var fondu := eclair.create_tween()
	fondu.tween_property(eclair, "light_energy", 0.0, 0.9)
	fondu.tween_callback(eclair.queue_free)
	for releve: CharacterBody3D in siens:
		Poussiere.souffler(releve, Vector3.UP * 0.8, Vector3(0.4, 0.7, 0.4), 3, 0.7)

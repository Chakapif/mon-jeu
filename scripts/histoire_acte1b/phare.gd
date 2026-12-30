extends Node3D
## =============================================================================
## phare.gd — Quête 4, « Le phare » : la côte aux épaves, la porte murée, le feu
## =============================================================================
## Histoire de la carte d'essai (scripts/histoire_acte1b/). Réglages : la clé « phare »
## de data/essai/histoire/acte1b/lieux.json. Fait en formes simples et sombres, en attendant un
## modèle : une tour de pierre, son escalier du dedans cassé, une rampe dehors, et le feu.
## Le gardien s'est muré dedans. Il a écrit la même phrase sur tout le mur. Il attend,
## debout, le front contre la pierre ; le feu allumé, il se retourne.
##
## Repère : la porte vers +x (les terres), la mer vers -x. y = 0 au pied de la tour.
## Ce qui est fait reste fait : la mémoire du monde du héros (fait:phare_ouvert,
## fait:phare_allume, mort:gardien_phare).
## Au journal, « [histoire] » : passage : phare, porte murée ouverte, sommet du phare,
## phare allumé, gardien abattu ; geste : … ; phare : … (ce qui se construit, ce qui manque).

const GesteTenu := preload("res://scripts/histoire_acte1b/geste_tenu.gd")
const Apparition := preload("res://scripts/apparition.gd")
const PlaceDeCombat := preload("res://scripts/place_de_combat.gd")
const Calques := preload("res://scripts/calques.gd")

const QUETE := "04_le_phare"


## À la place de navigation_ennemis.gd : la tour n'est pas dans la carte des chemins. Elle
## répond comme une carte des chemins pas encore prête : tout point est praticable.
class SansChemins extends Node:
	func est_prete() -> bool:
		return false

	func chemin(_de: Vector3, _a: Vector3) -> PackedVector3Array:
		return PackedVector3Array()

	func point_praticable(point: Vector3) -> Vector3:
		return point

	func au_plus_pres(point: Vector3) -> Vector3:
		return point

	func mene_a(_de: Vector3, _a: Vector3) -> bool:
		return false

	func par_un_passage(_route: PackedVector3Array) -> bool:
		return false

	func passages_sur(_route: PackedVector3Array) -> Array:
		return []


var reglages: Dictionary
var hauteur := 15.0
var porte_ouverte := false
var allume := false
var gardien: CharacterBody3D        # debout et vivant, sinon null
var foyer: GesteTenu
var porte: GesteTenu

var _pierre: StandardMaterial3D
var _pierres_porte: Array[Node3D] = []
var _mur_porte: StaticBody3D
var _feu: Node3D
var _faisceau: Node3D
var _passages := {}                 # étape -> déjà noté
var _rivage_leve := false
var _bougie: OmniLight3D
var _temps := 0.0
var _etape := ""
var _gardien_leve := false                    # celle de la quête 4 en cours, "" sinon
var _proche := false


func _init(les_reglages: Dictionary) -> void:
	name = "Phare"
	add_to_group(&"histoire_phare")  # /lieu phare (emmene_moi.json)
	reglages = les_reglages
	hauteur = float(reglages["tour"]["hauteur_m"])


func _ready() -> void:
	var matieres: Dictionary = reglages.get("matieres", {})
	_pierre = _matiere(reglages["tour"]["pierre"], matieres.get("pierre", []))
	var memoire = _memoire()
	porte_ouverte = memoire.sait("fait:phare_ouvert")
	allume = memoire.sait("fait:phare_allume")
	_batir_la_tour()
	_batir_la_porte()
	_batir_la_rampe()
	_batir_le_sommet()
	_ecrire_sur_le_mur()
	_poser_le_gardien()
	_poser_les_epaves()
	if allume:
		_allumer(false)
	_noter("phare : bâti en %s, porte %s, feu %s" % [get_node("/root/Debug").lieu(global_position),
		"ouverte" if porte_ouverte else "murée", "allumé" if allume else "éteint"])


## Sa place : sur la côte, au sec. [param monde] sert à chercher le sol.
static func chercher_sa_place(monde: Node3D, fiche: Dictionary) -> Vector3:
	var x := float(fiche["x"])
	var z := float(fiche["z"])
	var eau := float(fiche["eau_y"])
	var recul := 0.0
	while recul <= float(fiche["loin_m"]):
		var y: Variant = PlaceDeCombat.terrain(monde, Vector3(x + recul, 80.0, z))
		if y != null and float(y) > eau + 0.6:
			return Vector3(x + recul, float(y) - 0.15, z)
		recul += float(fiche["pas_m"])
	return Vector3(x + recul, 0.0, z)


# --- Ce que le héros fait ---------------------------------------------------------

## Appelé par acte1b.gd deux fois par seconde : l'étape en cours de la quête 4
## ("" : elle n'est pas en cours), et le héros.
func suivre(etape: String, heros: Node3D) -> void:
	_etape = etape
	if foyer != null:
		foyer.permis = etape == "allumer" and not allume
	if heros == null:
		return
	var local := to_local(heros.global_position)
	var proche := Vector2(local.x, local.z).length() < 22.0
	if proche != _proche:
		_proche = proche
		_noter("phare : le héros %s" % ("arrive" if proche else "s'en va"))
	if etape in ["cote", "porte"] and not _rivage_leve and Vector2(local.x, local.z).length() < float(reglages["rivage"]["vient_m"]):
		_lever_le_rivage()
	match etape:
		"cote":
			if proche:
				_passage("cote", "phare")
		"porte":
			if porte_ouverte:
				_passage("porte", "porte murée ouverte")
		"sommet":
			if local.y > hauteur - 1.0 and Vector2(local.x, local.z).length() < float(reglages["tour"]["rayon_m"]) + 0.6:
				_passage("sommet", "sommet du phare")
		"allumer":
			if allume:
				_passage("allumer", "phare allumé")
		"gardien":
			if _memoire().est_mort("gardien_phare"):
				_passage("gardien", "gardien abattu")
			elif not _gardien_leve:
				_gardien_leve = true
				_lever_le_gardien()


func _passage(etape: String, texte: String) -> void:
	if _passages.has(etape):
		return
	_passages[etape] = true
	_noter("passage : %s" % texte)


# --- La tour ----------------------------------------------------------------------

func _batir_la_tour() -> void:
	var tour: Dictionary = reglages["tour"]
	var r := float(tour["rayon_m"])
	var ep := float(tour["epaisseur_m"])
	var n := int(tour["pans"])
	var corde := 2.0 * r * sin(PI / n) * 1.08
	var corps := StaticBody3D.new()
	corps.name = "Tour"
	corps.collision_layer = Calques.DECOR
	add_child(corps)
	for i in n:
		var a := TAU * i / n
		var radial := Vector3(cos(a), 0.0, sin(a))
		if i == 0:  # la porte : un linteau au-dessus, le mur muré dans le vide
			var h_porte := float(reglages["porte"]["hauteur_m"])
			_bloc(corps, Vector3(ep, hauteur - h_porte, corde), radial * r + Vector3.UP * (h_porte + (hauteur - h_porte) / 2.0), -a)
			continue
		_bloc(corps, Vector3(ep, hauteur, corde), radial * r + Vector3.UP * hauteur / 2.0, -a)
	# Le sol du dedans, et l'escalier cassé : des marches qui ne mènent nulle part.
	var sol := MeshInstance3D.new()
	var disque := CylinderMesh.new()
	disque.top_radius = r
	disque.bottom_radius = r
	disque.height = 0.1
	sol.mesh = disque
	sol.material_override = _pierre
	sol.position.y = 0.05
	add_child(sol)
	for i in 5:
		var a := PI * 0.8 + i * 0.32
		var marche := Vector3(cos(a), 0.0, sin(a)) * (r - 0.9) + Vector3.UP * (0.25 + i * 0.32)
		_bloc(corps, Vector3(1.1, 0.25, 0.7), marche, -a)
	var debris := [Vector3(-0.6, 0.12, 0.9), Vector3(0.3, 0.1, 1.4), Vector3(-1.2, 0.1, -0.2)]
	for d: Vector3 in debris:
		_bloc(corps, Vector3(0.7, 0.22, 0.45), d, d.x * 2.0)


func _batir_la_porte() -> void:
	var tour: Dictionary = reglages["tour"]
	var fiche: Dictionary = reglages["porte"]
	var r := float(tour["rayon_m"])
	var corde := 2.0 * r * sin(PI / int(tour["pans"]))
	var h := float(fiche["hauteur_m"])
	if not porte_ouverte:
		_mur_porte = StaticBody3D.new()
		_mur_porte.name = "PorteMuree"
		_mur_porte.collision_layer = Calques.DECOR
		add_child(_mur_porte)
		var forme := CollisionShape3D.new()
		var boite := BoxShape3D.new()
		boite.size = Vector3(float(tour["epaisseur_m"]), h, corde)
		forme.shape = boite
		forme.position = Vector3(r, h / 2.0, 0.0)
		_mur_porte.add_child(forme)
		var nombre := int(fiche["pierres"])
		var rangs := maxi(1, roundi(sqrt(nombre)))
		var par_rang := ceili(float(nombre) / rangs)
		var matiere := _matiere([0.3, 0.29, 0.28], reglages.get("matieres", {}).get("muree", []))
		for i in nombre:
			var rang := floori(float(i) / par_rang)
			var col := i % par_rang
			var pierre := MeshInstance3D.new()
			var cube := BoxMesh.new()
			cube.size = Vector3(float(tour["epaisseur_m"]) * 0.9, h / rangs * 0.92, corde / par_rang * 0.92)
			pierre.mesh = cube
			pierre.material_override = matiere
			pierre.position = Vector3(r + randf_range(-0.04, 0.04), h / rangs * (rang + 0.5), corde / par_rang * (col + 0.5) - corde / 2.0)
			pierre.rotation.x = randf_range(-0.05, 0.05)
			_mur_porte.add_child(pierre)
			_pierres_porte.append(pierre)
	porte = GesteTenu.new("la porte murée", "abattre le mur", float(fiche["tenir_s"]) * int(fiche["pierres"]),
		float(fiche["portee_m"]), Vector3(1.4, h, corde))
	porte.position = Vector3(r + 0.6, 0.0, 0.0)
	add_child(porte)
	if porte_ouverte:
		porte.fini = true
		porte.remove_from_group(&"clic_droit")
		porte.set_physics_process(false)
	porte.avance.connect(_abattre_jusqu_a)
	porte.fait.connect(_ouvrir_la_porte)


# Les pierres tombent vers le dedans, une à une : c'est de l'intérieur qu'on a muré.
func _abattre_jusqu_a(part: float) -> void:
	var restent := ceili(_pierres_porte.size() * (1.0 - part))
	while _pierres_porte.size() > restent:
		var pierre: Node3D = _pierres_porte.pop_back()
		var tombe := pierre.create_tween()
		tombe.tween_property(pierre, "position", pierre.position + Vector3(-1.2, 0.0, randf_range(-0.5, 0.5)), 0.25)
		tombe.tween_property(pierre, "position:y", 0.12, 0.2).set_ease(Tween.EASE_IN)
		tombe.parallel().tween_property(pierre, "rotation", Vector3(randf_range(-1, 1), randf_range(-1, 1), 0.0), 0.2)


func _ouvrir_la_porte() -> void:
	_abattre_jusqu_a(1.0)
	porte_ouverte = true
	_memoire().noter("fait:phare_ouvert")
	if _mur_porte != null:
		for forme in _mur_porte.get_children():
			if forme is CollisionShape3D:
				forme.queue_free()
	_noter("phare : la porte murée est ouverte")


# Dehors, autour de la tour, jusqu'en haut : il n'y a plus d'autre chemin.
func _batir_la_rampe() -> void:
	var fiche: Dictionary = reglages["rampe"]
	var R := float(fiche["rayon_m"])
	var tours := float(fiche["tours"])
	var n := int(fiche["marches"])
	var depart := deg_to_rad(float(fiche["depart_deg"]))
	var k := hauteur / (tours * TAU)
	var longueur := sqrt(pow(TAU * R * tours / n, 2.0) + pow(hauteur / n, 2.0))
	var corps := StaticBody3D.new()
	corps.name = "Rampe"
	corps.collision_layer = Calques.DECOR
	add_child(corps)
	var bois := _matiere([0.3, 0.28, 0.26], reglages.get("matieres", {}).get("bois", []))
	for i in n:
		var t := (i + 0.5) / n
		var a := depart + t * tours * TAU
		var radial := Vector3(cos(a), 0.0, sin(a))
		var tangente := Vector3(-R * sin(a), k, R * cos(a)).normalized()
		var base := Basis(radial, tangente.cross(radial), tangente)
		var centre := radial * R + Vector3.UP * (t * hauteur - 0.15)
		_bloc_oriente(corps, Vector3(float(fiche["largeur_m"]), 0.3, longueur * 1.12), Transform3D(base, centre), bois)


func _batir_le_sommet() -> void:
	var r := float(reglages["tour"]["rayon_m"]) + float(reglages["tour"]["epaisseur_m"]) / 2.0
	var corps := StaticBody3D.new()
	corps.name = "Sommet"
	corps.collision_layer = Calques.DECOR
	add_child(corps)
	var forme := CollisionShape3D.new()
	var cylindre := CylinderShape3D.new()
	cylindre.radius = r
	cylindre.height = 0.4
	forme.shape = cylindre
	forme.position.y = hauteur - 0.2
	corps.add_child(forme)
	var dalle := MeshInstance3D.new()
	var disque := CylinderMesh.new()
	disque.top_radius = r
	disque.bottom_radius = r
	disque.height = 0.4
	dalle.mesh = disque
	dalle.material_override = _pierre
	dalle.position.y = hauteur - 0.2
	add_child(dalle)
	# Le foyer : une vasque de fer, une cage, un toit. Éteint, c'est du fer froid.
	var fer := _matiere([0.07, 0.07, 0.075])
	var vasque := MeshInstance3D.new()
	var coupe := CylinderMesh.new()
	coupe.top_radius = 0.7
	coupe.bottom_radius = 0.35
	coupe.height = 0.6
	vasque.mesh = coupe
	vasque.material_override = fer
	vasque.position.y = hauteur + 0.5
	add_child(vasque)
	for i in 6:
		var a := TAU * i / 6.0
		var montant := MeshInstance3D.new()
		var barre := BoxMesh.new()
		barre.size = Vector3(0.08, 2.6, 0.08)
		montant.mesh = barre
		montant.material_override = fer
		montant.position = Vector3(cos(a) * 1.9, hauteur + 1.3, sin(a) * 1.9)
		add_child(montant)
	var toit := MeshInstance3D.new()
	var cone := CylinderMesh.new()
	cone.top_radius = 0.05
	cone.bottom_radius = 2.3
	cone.height = 1.2
	toit.mesh = cone
	toit.material_override = fer
	toit.position.y = hauteur + 3.2
	add_child(toit)
	foyer = GesteTenu.new("le feu du phare", "allumer le feu", float(reglages["sommet"]["foyer_tenir_s"]),
		float(reglages["sommet"]["portee_m"]), Vector3(1.4, 1.0, 1.4))
	foyer.position.y = hauteur
	foyer.permis = false
	add_child(foyer)
	if allume:
		foyer.fini = true
		foyer.remove_from_group(&"clic_droit")
	foyer.fait.connect(_allumer.bind(true))


# --- Le mur du dedans ------------------------------------------------------------

func _ecrire_sur_le_mur() -> void:
	var fiche: Dictionary = reglages["ecrit"]
	var r := float(reglages["tour"]["rayon_m"]) - float(reglages["tour"]["epaisseur_m"]) / 2.0 - 0.02
	var n := int(reglages["tour"]["pans"])
	var hasard := RandomNumberGenerator.new()
	hasard.seed = 4  # la même main, le même mur, à chaque partie
	for i in int(fiche["fois"]):
		var a := hasard.randf_range(TAU / n * 0.7, TAU - TAU / n * 0.7)  # pas sur la porte
		var y := hasard.randf_range(float(fiche["de_y"]), float(fiche["a_y"]))
		var place := Vector3(cos(a) * r, y, sin(a) * r)
		var ecrit := Label3D.new()
		ecrit.text = str(fiche["texte"])
		ecrit.font_size = hasard.randi_range(26, 52)
		ecrit.pixel_size = 0.004
		ecrit.modulate = Color(0.78, 0.76, 0.7, hasard.randf_range(0.45, 0.85))
		ecrit.outline_size = 0
		ecrit.double_sided = false
		ecrit.shaded = true
		add_child(ecrit)
		ecrit.position = place
		ecrit.look_at(to_global(place * 2.0 - Vector3(0.0, y, 0.0)), Vector3.UP)
		ecrit.rotate_object_local(Vector3.FORWARD, hasard.randf_range(-0.12, 0.12))
	# Une bougie, presque finie, au pied du mur.
	var bougie := OmniLight3D.new()
	bougie.light_color = Color(1.0, 0.7, 0.4)
	bougie.light_energy = 0.9
	bougie.omni_range = 5.0
	bougie.position = Vector3(-r + 0.5, 0.3, 0.4)
	add_child(bougie)
	_bougie = bougie


# --- Le gardien ----------------------------------------------------------------------

# Avant le feu : debout, le front contre le mur. Il ne voit personne. Frappé, il se défend.
func _poser_le_gardien() -> void:
	if allume or _memoire().est_mort("gardien_phare"):
		return
	var r := float(reglages["tour"]["rayon_m"]) - float(reglages["tour"]["epaisseur_m"]) / 2.0 - 0.45
	_creer_le_gardien(Vector3(-r, 0.1, 0.0))
	gardien.distance_detection = 0.0
	if gardien.get("modele_racine") != null:
		gardien.modele_racine.global_rotation.y = -PI / 2.0 + float(gardien.get("decalage_orientation"))


# Le feu allumé : il se retourne, il sort, et il monte. Il arrive par la rampe, derrière
# le héros : en haut, là où elle finit.
func _lever_le_gardien() -> void:
	var a := deg_to_rad(float(reglages["rampe"]["depart_deg"]))
	var place := Vector3(cos(a), 0.0, sin(a)) * (float(reglages["tour"]["rayon_m"]) - 0.4) + Vector3.UP * (hauteur + 0.15)
	if gardien == null or not is_instance_valid(gardien):
		_creer_le_gardien(place)
	else:
		gardien.global_position = to_global(place)
		gardien.reset_physics_interpolation()
	gardien.distance_detection = float(reglages["gardien"].get("voit_m", 40.0))
	_noter("phare : le gardien se retourne, %s, en %s" % [get_node("/root/Debug").id_de(gardien),
		get_node("/root/Debug").lieu(gardien.global_position)])


func _creer_le_gardien(place: Vector3) -> void:
	gardien = Apparition.creer(str(reglages["gardien"]["pnj"]))
	gardien.set_meta("origine", "le phare")
	gardien.position = to_global(place)
	get_parent().add_child(gardien, true)
	gardien.route = null
	var sans_chemins := SansChemins.new()
	gardien.add_child(sans_chemins)
	gardien._navigation = sans_chemins
	gardien.distance_abandon = 0.0
	gardien.hauteur_abandon = 0.0
	gardien.reapparition = 0.0
	if gardien.get("personnage") != null:
		gardien.personnage.definir_nom(str(reglages["gardien"]["nom"]))
	gardien.mort.connect(_sur_mort_du_gardien)
	gardien.tree_exiting.connect(func() -> void: gardien = null)


# Entre les épaves, des morts debout qui regardent la mer. Ils ne voient le héros que de près.
func _lever_le_rivage() -> void:
	_rivage_leve = true
	var fiche: Dictionary = reglages["rivage"]
	var debout := 0
	for un: Dictionary in fiche["morts"]:
		var ou := to_global(Vector3(float(un["x"]), 0.0, float(un["z"])))
		var sol: Variant = PlaceDeCombat.terrain(self, ou + Vector3.UP * 60.0)
		if sol == null or float(sol) < float(reglages["eau_y"]) + 0.2:
			continue
		var mort := Apparition.creer(str(un["pnj"]))
		mort.set_meta("origine", "la côte aux épaves")
		mort.position = Vector3(ou.x, float(sol) + 0.1, ou.z)
		get_parent().add_child(mort, true)
		mort.reapparition = 0.0
		mort.distance_detection = float(fiche["voit_m"])
		if mort.get("modele_racine") != null:
			mort.modele_racine.global_rotation.y = -PI / 2.0 + float(mort.get("decalage_orientation"))
		debout += 1
	_noter("phare : %d morts debout sur la grève, tournés vers la mer" % debout)


# Abattu avant le feu, de dos, contre son mur : c'est un choix, et le monde s'en souvient.
func _sur_mort_du_gardien() -> void:
	var memoire = _memoire()
	memoire.noter("mort:gardien_phare")
	gardien = null
	if not allume:
		memoire.noter("choix:gardien", "de_dos")
		_noter("phare : le gardien est à terre, frappé contre son mur, avant le feu")
		return
	_noter("phare : le gardien est à terre")
	if _etape == "gardien":
		_passage("gardien", "gardien abattu")


# --- Le feu ------------------------------------------------------------------------

func _allumer(maintenant: bool) -> void:
	allume = true
	var fiche: Dictionary = reglages["feu"]
	var couleur := Color(fiche["couleur"][0], fiche["couleur"][1], fiche["couleur"][2])
	_feu = Node3D.new()
	_feu.name = "Feu"
	_feu.position.y = hauteur + 1.1
	add_child(_feu)
	var flamme := MeshInstance3D.new()
	var boule := SphereMesh.new()
	boule.radius = 0.45
	boule.height = 1.1
	flamme.mesh = boule
	var lueur := StandardMaterial3D.new()
	lueur.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	lueur.albedo_color = couleur
	lueur.emission_enabled = true
	lueur.emission = couleur
	lueur.emission_energy_multiplier = 4.0
	flamme.material_override = lueur
	_feu.add_child(flamme)
	var lumiere := OmniLight3D.new()
	lumiere.light_color = couleur
	lumiere.light_energy = float(fiche["energie"])
	lumiere.omni_range = float(fiche["portee_m"])
	lumiere.shadow_enabled = true
	_feu.add_child(lumiere)
	_faisceau = Node3D.new()
	_faisceau.name = "Faisceau"
	_feu.add_child(_faisceau)
	var spot := SpotLight3D.new()
	spot.light_color = couleur
	spot.light_energy = float(fiche["energie"]) * 2.0
	spot.spot_range = float(fiche["faisceau_m"])
	spot.spot_angle = 9.0
	_faisceau.add_child(spot)
	if maintenant:
		var son := str(fiche.get("son", ""))
		if son != "" and has_node("/root/Sons"):
			get_node("/root/Sons").jouer(son, _feu.global_position)
		_noter("phare : le feu est allumé")


func _process(delta: float) -> void:
	_temps += delta
	if _bougie != null:  # elle tremble, presque finie
		_bougie.light_energy = 0.9 * (0.75 + 0.15 * sin(_temps * 7.3) + 0.1 * sin(_temps * 17.9 + 1.3))
	if _faisceau != null:
		_faisceau.rotate_y(TAU * delta / float(reglages["feu"]["tour_s"]))


# --- Les épaves --------------------------------------------------------------------

func _poser_les_epaves() -> void:
	var bois := _matiere(reglages["bois"], reglages.get("matieres", {}).get("bois", []))
	var posees := 0
	for fiche: Dictionary in reglages["epaves"]:
		var epave := _poser_une_epave(fiche, bois, self)
		if epave != null:
			posees += 1
			epave.name = "Epave%d" % posees
	_noter("phare : %d épaves sur %d posées" % [posees, reglages["epaves"].size()])


## Une coque échouée, d'après sa fiche (modele, x, z, cap_deg, long_m, penche_deg,
## enfonce_m), autour de [param repere]. Sans son modèle : une coque en planches.
static func _poser_une_epave(fiche: Dictionary, bois: Material, repere: Node3D) -> Node3D:
	var chemin := str(fiche.get("modele", ""))
	var modele: Variant = load(chemin) if ResourceLoader.exists(chemin) else null
	var coque: Node3D
	if modele is PackedScene:
		coque = (modele as PackedScene).instantiate()
	else:
		coque = Node3D.new()
		var forme := MeshInstance3D.new()
		var boite := PrismMesh.new()
		boite.size = Vector3(3.0, 2.0, 10.0)
		forme.mesh = boite
		forme.rotation.z = PI
		forme.position.y = 1.0
		coque.add_child(forme)
	var porteur := Node3D.new()
	porteur.name = "Epave"
	repere.add_child(porteur)
	porteur.add_child(coque)
	var boite := _boite_de(coque)
	var long := maxf(boite.size.x, boite.size.z)
	if long > 0.01 and float(fiche.get("long_m", 0.0)) > 0.0:  # 0 : le modèle est déjà à l'échelle
		coque.scale = Vector3.ONE * float(fiche["long_m"]) / long
	coque.position = -boite.get_center() * coque.scale.x + Vector3.UP * boite.size.y * coque.scale.x / 2.0
	if fiche.get("repeindre", true):
		for maille in coque.find_children("*", "MeshInstance3D", true, false):
			(maille as MeshInstance3D).material_override = bois
	var place := repere.to_global(Vector3(float(fiche["x"]), 0.0, float(fiche["z"])))
	var sol: Variant = PlaceDeCombat.terrain(repere, Vector3(place.x, 80.0, place.z))
	porteur.global_position = Vector3(place.x, (float(sol) if sol != null else place.y) - float(fiche["enfonce_m"]), place.z)
	porteur.rotation = Vector3(0.0, deg_to_rad(float(fiche["cap_deg"])), deg_to_rad(float(fiche["penche_deg"])))
	return porteur


static func _boite_de(racine: Node3D) -> AABB:
	var boite := AABB()
	var premiere := true
	for maille in racine.find_children("*", "MeshInstance3D", true, false):
		var m := maille as MeshInstance3D
		if m.mesh == null:
			continue
		var la := _vers_racine(racine, m) * m.mesh.get_aabb()
		boite = la if premiere else boite.merge(la)
		premiere = false
	return boite


static func _vers_racine(racine: Node3D, noeud: Node3D) -> Transform3D:
	var t := Transform3D.IDENTITY
	var n: Node = noeud
	while n != null and n != racine:
		if n is Node3D:
			t = (n as Node3D).transform * t
		n = n.get_parent()
	return t


# --- Outils -----------------------------------------------------------------------

func _bloc(corps: StaticBody3D, taille: Vector3, centre: Vector3, tour_y: float) -> void:
	_bloc_oriente(corps, taille, Transform3D(Basis(Vector3.UP, tour_y), centre), _pierre)


func _bloc_oriente(corps: StaticBody3D, taille: Vector3, ou: Transform3D, matiere: Material) -> void:
	var forme := CollisionShape3D.new()
	var boite := BoxShape3D.new()
	boite.size = taille
	forme.shape = boite
	forme.transform = ou
	corps.add_child(forme)
	var vue := MeshInstance3D.new()
	var cube := BoxMesh.new()
	cube.size = taille
	vue.mesh = cube
	vue.material_override = matiere
	vue.transform = ou
	corps.add_child(vue)


## [param images] : [texture, relief, échelle], posées sur le monde (triplanaire) : sans
## UV, une forme simple garde la taille du grain.
func _matiere(teinte: Array, images: Array = []) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(teinte[0], teinte[1], teinte[2])
	m.roughness = 1.0
	if images.size() >= 1 and ResourceLoader.exists(str(images[0])):
		m.albedo_texture = load(str(images[0]))
		m.uv1_triplanar = true
		m.uv1_world_triplanar = true
		var echelle := float(images[2]) if images.size() >= 3 else 0.5
		m.uv1_scale = Vector3.ONE * echelle
		if images.size() >= 2 and ResourceLoader.exists(str(images[1])):
			m.normal_enabled = true
			m.normal_texture = load(str(images[1]))
	return m


func _memoire():
	return get_node("/root/Joueur").histoire


func _noter(message: String) -> void:
	get_node("/root/Debug").noter("histoire", message)

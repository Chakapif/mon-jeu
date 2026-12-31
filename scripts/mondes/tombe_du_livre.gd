extends "res://scripts/mondes/monde_visite.gd"
## =============================================================================
## tombe_du_livre.gd — La tombe du Livre : une salle à colonnes ensablée, noire, un seul rayon
## =============================================================================
## Derrière le portail de Naneferkaptah (quête 12, data/essai/histoire/acte3/scenes.json).
## Carnet : docs/conception/2026-12-29-mondes-mythiques.md, monde 3. Premier jet, choix
## provisoires : on arrive dans le noir, face au rayon qui tombe d'un trou du plafond sur une
## forêt de colonnes à moitié enfouies dans le sable. Quatre morts y attendent.
##
## La règle : la lumière rend les morts mortels. Hors du rayon, un mort est épargné (ennemi.gd,
## epargner()) : ni ciblé, ni blessé, sans barre ; il frappe quand même. Dans le rayon, il prend
## corps. Le premier mort, en venant vers le héros, passe dedans : la règle s'apprend seule.
##
##     dans_la_lumiere(point)   vrai si ce point du monde est dans le rayon
##
## Tout est bâti ici, sans modèle trouvé : salle, colonnes, sable et rayon sont des formes
## simples, en attendant les pièces choisies en galerie. Réglages : data/mondes/tombe_du_livre/.
## Au journal (« tombe_du_livre ») : la salle bâtie, chaque mort qui prend corps ou le perd.

const Calques := preload("res://scripts/calques.gd")
const RAYON := preload("res://scripts/mondes/rayon_de_poussiere.gdshader")
const SABLE := "res://assets/chateau_nord/sable.webp"
const SABLE_RELIEF := "res://assets/chateau_nord/sable_relief.webp"
const PIERRE := "res://assets/matieres/roche.webp"
const PIERRE_RELIEF := "res://assets/matieres/roche_relief.webp"
const MUR := "res://assets/matieres/mur.webp"
const MUR_RELIEF := "res://assets/matieres/mur_relief.webp"
const OMBRE := "dans le noir, les coups le traversent"

var colonnes: Array[Node3D] = []
var rayon: MeshInstance3D
var lumiere: SpotLight3D

var _haut := Vector3.ZERO     # le trou du plafond, d'où part le rayon (repère de la salle)
var _bas := Vector3.ZERO      # là où il touche le sable
var _largeur := 2.0
var _marge := 0.4
var _dans := {}               # ennemi -> dans la lumière à la dernière image
var _montree := false         # un mort a déjà pris corps sous les yeux du héros
var _hasard := RandomNumberGenerator.new()
var _sable: StandardMaterial3D
var _pierre: StandardMaterial3D
var _mur: StandardMaterial3D


func _init() -> void:
	nom = "tombe_du_livre"


func _ready() -> void:
	_donnees = Monde.reglages(nom)
	_hasard.seed = 1302  # la même salle à chaque visite
	_sable = _matiere(SABLE, SABLE_RELIEF, Color("b59a72"), 0.33)
	_pierre = _matiere(PIERRE, PIERRE_RELIEF, Color("a08a6c"), 0.45)
	_mur = _matiere(MUR, MUR_RELIEF, Color("8a7860"), 0.4)
	_poser_les_reperes()
	_lire_le_rayon()
	_batir_la_salle()
	_dresser_les_colonnes()
	_faire_tomber_le_rayon()
	tracer_les_chemins()
	noter("salle bâtie : %d colonnes, un rayon de %.1f m qui tombe en (%.1f, %.1f)" % [colonnes.size(), _largeur, _bas.x, _bas.z])


## Le sable est plat partout où l'on marche : seuls les tas au pied des colonnes montent.
func hauteur(_x: float, _z: float) -> float:
	return 0.0


# --- La règle -------------------------------------------------------------------

## Vrai si [param point] (dans le monde) est dans le rayon ; [param marge] l'élargit.
func dans_la_lumiere(point: Vector3, marge := 0.0) -> bool:
	var ici := to_local(point)
	var part := clampf((_haut.y - ici.y) / maxf(_haut.y - _bas.y, 0.01), 0.0, 1.0)
	var axe := _haut.lerp(_bas, part)
	# Le rayon s'ouvre un peu en descendant, comme son cône de lumière.
	var large := _largeur * lerpf(0.85, 1.0, part) + marge
	return Vector2(ici.x - axe.x, ici.z - axe.z).length() <= large


func _physics_process(_delta: float) -> void:
	for ennemi: Variant in ennemis:
		if not is_instance_valid(ennemi) or not ennemi.est_vivant():
			continue
		var torse: Vector3 = ennemi.global_position + Vector3.UP
		var avant: bool = _dans.get(ennemi, false)
		var dedans := dans_la_lumiere(torse, _marge if avant else 0.0)
		_dans[ennemi] = dedans
		var voulu := "" if dedans else OMBRE
		if ennemi.epargne == voulu:
			continue
		ennemi.epargner(voulu)
		if dedans and not _montree and _heros != null:
			_montree = true
			noter("la règle se montre : %s prend corps dans le rayon, à %.0f m du héros" % [ennemi.name, _heros.global_position.distance_to(torse)])


func _ennemi_ne(ennemi: CharacterBody3D) -> void:
	_dans[ennemi] = false
	ennemi.epargner(OMBRE)
	# Mort, il n'a plus d'ombre à craindre : son corps se fouille comme les autres.
	ennemi.mort.connect(func() -> void: ennemi.epargner(""))


# --- La salle -------------------------------------------------------------------

func _poser_les_reperes() -> void:
	for id: String in reperes:
		var place: Array = _donnees[id]
		var repere := get_node(reperes[id]) as Node3D
		repere.position = Vector3(float(place[0]), 0.0, float(place[1]))
		repere.rotation = Vector3.ZERO  # face au fond, vers -z


func _batir_la_salle() -> void:
	var salle: Dictionary = _donnees["salle"]
	var demi := float(salle["largeur_m"]) / 2.0
	var devant := float(salle["devant_z"])
	var fond := float(salle["fond_z"])
	var haut := float(salle["hauteur_m"])
	var mur := float(salle["mur_m"])
	var long := devant - fond
	var milieu := (devant + fond) / 2.0
	var corps := StaticBody3D.new()
	corps.name = "Salle"
	corps.collision_layer = Calques.DECOR
	corps.collision_mask = 0
	add_child(corps)
	# Le sable, puis les quatre murs et le plafond percé d'un trou au-dessus du rayon.
	_bloc(corps, "Sable", Vector3(demi * 2.0 + mur * 2.0, 1.0, long + mur * 2.0), Vector3(0.0, -0.5, milieu), _sable)
	_bloc(corps, "MurGauche", Vector3(mur, haut, long), Vector3(-demi - mur / 2.0, haut / 2.0, milieu), _mur)
	_bloc(corps, "MurDroit", Vector3(mur, haut, long), Vector3(demi + mur / 2.0, haut / 2.0, milieu), _mur)
	_bloc(corps, "MurDevant", Vector3(demi * 2.0 + mur * 2.0, haut, mur), Vector3(0.0, haut / 2.0, devant + mur / 2.0), _mur)
	_bloc(corps, "MurDuFond", Vector3(demi * 2.0 + mur * 2.0, haut, mur), Vector3(0.0, haut / 2.0, fond - mur / 2.0), _mur)
	var lumiere_fiche: Dictionary = _donnees["rayon"]
	var trou := Vector2(float(lumiere_fiche["haut"][0]), float(lumiere_fiche["haut"][1]))
	var cote := float(lumiere_fiche["rayon_m"]) * 1.7
	var dalle := 1.2
	var y := haut + dalle / 2.0
	var gauche := trou.x - cote / 2.0
	var droite := trou.x + cote / 2.0
	var proche := trou.y + cote / 2.0
	var loin := trou.y - cote / 2.0
	_bloc(corps, "PlafondDevant", Vector3(demi * 2.0, dalle, devant - proche), Vector3(0.0, y, (devant + proche) / 2.0), _mur)
	_bloc(corps, "PlafondFond", Vector3(demi * 2.0, dalle, loin - fond), Vector3(0.0, y, (loin + fond) / 2.0), _mur)
	_bloc(corps, "PlafondGauche", Vector3(gauche + demi, dalle, cote), Vector3((gauche - demi) / 2.0, y, trou.y), _mur)
	_bloc(corps, "PlafondDroit", Vector3(demi - droite, dalle, cote), Vector3((droite + demi) / 2.0, y, trou.y), _mur)
	# La grande porte du fond, fermée : c'est là que le rayon devra mener (les disques de bronze).
	_bloc(corps, "Porte", Vector3(4.6, 6.2, 0.6), Vector3(0.0, 3.1, fond + 0.3), _pierre)
	_bloc(corps, "Linteau", Vector3(6.4, 0.9, 1.0), Vector3(0.0, 6.6, fond + 0.5), _pierre)
	# Le sable poussé contre les murs par le vent d'avant : de longues congères basses.
	for i in 10:
		var cote_x := -1.0 if i % 2 == 0 else 1.0
		var z := lerpf(devant - 4.0, fond + 4.0, floorf(i / 2.0) / 4.0) + _hasard.randf_range(-2.0, 2.0)
		_tas(Vector3(cote_x * (demi - 1.2), 0.0, z), Vector3(_hasard.randf_range(2.2, 3.2), _hasard.randf_range(0.5, 1.1), _hasard.randf_range(4.0, 7.0)))


func _dresser_les_colonnes() -> void:
	var fiche: Dictionary = _donnees["colonnes"]
	var r := float(fiche["rayon_m"])
	var haut := float(_donnees["salle"]["hauteur_m"])
	var enfouies: Array = fiche["enfouies_m"]
	var cassees := {}
	for c: Array in fiche["cassees"]:
		cassees[Vector2(float(c[0]), float(c[1]))] = float(c[2])
	for x: float in fiche["rangs_x"]:
		for z: float in fiche["rangs_z"]:
			var ici := Vector3(x, 0.0, z)
			if dans_la_lumiere(to_global(ici + Vector3.UP), r + 0.6):
				continue
			var reste: float = cassees.get(Vector2(x, z), haut)
			colonnes.append(_colonne(ici, r, reste, haut, _hasard.randf_range(float(enfouies[0]), float(enfouies[1]))))


func _colonne(ici: Vector3, r: float, reste: float, haut: float, enfouie: float) -> Node3D:
	var colonne := StaticBody3D.new()
	colonne.name = "Colonne%d" % colonnes.size()
	colonne.collision_layer = Calques.DECOR
	colonne.collision_mask = 0
	colonne.position = ici
	add_child(colonne)
	var entiere := reste >= haut
	var fut := reste - (1.3 if entiere else 0.0)
	_cylindre(colonne, r * 0.96, r, fut, Vector3(0.0, fut / 2.0, 0.0), _pierre, true)
	if entiere:
		# Un chapiteau évasé sous un tailloir carré, qui porte le plafond.
		_cylindre(colonne, r * 1.45, r * 0.96, 0.9, Vector3(0.0, fut + 0.45, 0.0), _pierre, false)
		_bloc(colonne, "Tailloir", Vector3(r * 3.1, 0.4, r * 3.1), Vector3(0.0, haut - 0.2, 0.0), _pierre)
	else:
		# Le haut tombé à côté, couché dans le sable.
		var tombe := Vector3(_hasard.randf_range(-1.0, 1.0), 0.0, _hasard.randf_range(-1.0, 1.0)).normalized()
		var morceau := minf(haut - reste, 3.2)
		_cylindre(colonne, r * 0.94, r * 0.96, morceau, tombe * (r + morceau / 2.0 + 0.4) + Vector3.UP * (r * 0.75), _pierre, true,
			Basis(Vector3.UP, atan2(tombe.x, tombe.z)) * Basis(Vector3.RIGHT, PI / 2.0))
	# Le sable monté contre son pied : on y marche.
	var pied := _cylindre(colonne, r + 0.05, r + enfouie * 2.6, enfouie, Vector3(0.0, enfouie / 2.0, 0.0), _sable, true)
	pied.name = "Sable"
	return colonne


# Le trou est en haut du plafond (1,2 m d'épaisseur) : le rayon part de là.
func _lire_le_rayon() -> void:
	var fiche: Dictionary = _donnees["rayon"]
	var haut := float(_donnees["salle"]["hauteur_m"]) + 1.2
	_haut = Vector3(float(fiche["haut"][0]), haut, float(fiche["haut"][1]))
	_bas = Vector3(float(fiche["bas"][0]), 0.0, float(fiche["bas"][1]))
	_largeur = float(fiche["rayon_m"])
	_marge = float(fiche["marge_m"])


func _faire_tomber_le_rayon() -> void:
	var fiche: Dictionary = _donnees["rayon"]
	var couleur := Color(str(fiche["couleur"]))
	var sens := (_bas - _haut).normalized()
	var longueur := _haut.distance_to(_bas)
	var vers := Basis.looking_at(sens, Vector3.FORWARD if absf(sens.y) < 0.99 else Vector3.RIGHT)
	# La lumière elle-même : un cône étroit qui éclaire le sable, les colonnes et les morts.
	lumiere = SpotLight3D.new()
	lumiere.name = "Rayon"
	lumiere.light_color = couleur
	lumiere.light_energy = float(fiche["energie"])
	lumiere.spot_range = longueur + 4.0
	lumiere.spot_angle = rad_to_deg(atan(_largeur * 1.05 / longueur))
	lumiere.spot_angle_attenuation = 0.35
	lumiere.spot_attenuation = 0.2
	lumiere.shadow_enabled = true
	lumiere.position = _haut
	lumiere.basis = vers
	add_child(lumiere)
	# Ce qu'il rallume autour de lui, à peine : le sable renvoie un peu de chaleur.
	var renvoi := OmniLight3D.new()
	renvoi.name = "Renvoi"
	renvoi.light_color = couleur.darkened(0.2)
	renvoi.light_energy = 6.0
	renvoi.omni_range = 26.0
	renvoi.omni_attenuation = 1.1
	renvoi.position = _bas + Vector3.UP * 1.6
	add_child(renvoi)
	# Le rayon qu'on voit dans l'air, et sa poussière.
	var cone := CylinderMesh.new()
	cone.top_radius = _largeur * 0.85
	cone.bottom_radius = _largeur
	cone.height = longueur
	cone.cap_top = false
	cone.cap_bottom = false
	cone.radial_segments = 32
	var voile := ShaderMaterial.new()
	voile.shader = RAYON
	voile.set_shader_parameter("couleur", couleur)
	rayon = MeshInstance3D.new()
	rayon.name = "Voile"
	rayon.mesh = cone
	rayon.material_override = voile
	rayon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	rayon.position = (_haut + _bas) / 2.0
	rayon.basis = Basis(Quaternion(Vector3.DOWN, sens))
	add_child(rayon)
	add_child(_poussiere(couleur, int(fiche["poussiere"]), longueur, sens))


func _poussiere(couleur: Color, nombre: int, longueur: float, sens: Vector3) -> CPUParticles3D:
	var grains := CPUParticles3D.new()
	grains.name = "Poussiere"
	grains.amount = nombre
	grains.lifetime = 9.0
	grains.preprocess = 9.0
	grains.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	grains.emission_box_extents = Vector3(_largeur * 0.7, longueur / 2.0, _largeur * 0.7)
	grains.direction = Vector3.UP
	grains.spread = 180.0
	grains.gravity = Vector3(0.0, -0.015, 0.0)
	grains.initial_velocity_min = 0.02
	grains.initial_velocity_max = 0.08
	grains.scale_amount_min = 0.012
	grains.scale_amount_max = 0.035
	var grain := QuadMesh.new()
	grain.size = Vector2.ONE
	var matiere := StandardMaterial3D.new()
	matiere.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	matiere.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	matiere.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	# Tourné vers l'appareil, Godot oublie la taille de chaque grain si on ne la garde pas : un
	# grain d'un mètre fait des carreaux blancs dans le rayon.
	matiere.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	matiere.billboard_keep_scale = true
	matiere.albedo_color = Color(couleur, 0.4)
	grain.material = matiere
	grains.mesh = grain
	grains.position = (_haut + _bas) / 2.0
	grains.basis = Basis(Quaternion(Vector3.DOWN, sens))
	return grains


# --- Les formes -----------------------------------------------------------------

func _matiere(image: String, relief: String, teinte: Color, par_metre: float) -> StandardMaterial3D:
	var matiere := StandardMaterial3D.new()
	matiere.albedo_color = teinte
	matiere.albedo_texture = load(image)
	matiere.normal_enabled = true
	matiere.normal_texture = load(relief)
	matiere.roughness = 0.97
	matiere.uv1_triplanar = true
	matiere.uv1_scale = Vector3.ONE * par_metre
	return matiere


func _bloc(corps: StaticBody3D, quoi: String, taille: Vector3, ou: Vector3, matiere: Material) -> MeshInstance3D:
	var maille := MeshInstance3D.new()
	maille.name = quoi
	var boite := BoxMesh.new()
	boite.size = taille
	maille.mesh = boite
	maille.material_override = matiere
	maille.position = ou
	corps.add_child(maille)
	var forme := CollisionShape3D.new()
	forme.name = quoi + "Forme"
	forme.shape = BoxShape3D.new()
	forme.shape.size = taille
	forme.position = ou
	corps.add_child(forme)
	return maille


func _cylindre(corps: StaticBody3D, haut_r: float, bas_r: float, taille: float, ou: Vector3, matiere: Material, dur: bool,
		pente := Basis.IDENTITY) -> MeshInstance3D:
	var maille := MeshInstance3D.new()
	var tube := CylinderMesh.new()
	tube.top_radius = haut_r
	tube.bottom_radius = bas_r
	tube.height = taille
	tube.radial_segments = 24
	maille.mesh = tube
	maille.material_override = matiere
	maille.transform = Transform3D(pente, ou)
	corps.add_child(maille)
	if dur:
		var forme := CollisionShape3D.new()
		forme.shape = tube.create_convex_shape()
		forme.transform = maille.transform
		corps.add_child(forme)
	return maille


# Un tas de sable bas et allongé, sans collision : on y enfonce un peu le pied.
func _tas(ou: Vector3, taille: Vector3) -> void:
	var tas := MeshInstance3D.new()
	tas.name = "Congere"
	var dome := SphereMesh.new()
	dome.radius = 0.5
	dome.height = 1.0
	dome.is_hemisphere = true
	tas.mesh = dome
	tas.material_override = _sable
	tas.position = ou
	tas.scale = taille
	add_child(tas)

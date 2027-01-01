extends Path3D
## =============================================================================
## dragon.gd — Un gros dragon qui tourne en rond au-dessus du joueur
## =============================================================================
## À poser dans une carte : ajouter `scenes/dragon_volant.tscn` n'importe où
## dans la scène. Il trouve le joueur par son groupe, et le décor autour de lui.
## Le retirer suffit à l'enlever.
## Ses attaques sont dans dragon_attaques.gd (nœud "Attaques"), sa vie et son
## corps à frapper dans dragon_combat.gd (nœud "Combat").
##
## Le cercle est ce Path3D ; le dragon le suit avec un PathFollow3D. Le centre du
## cercle rattrape le joueur en douceur, et l'altitude monte devant le relief,
## les arbres, le château et les nœuds du groupe `GROUPE_OBSTACLES`.
##
## Un nœud de ce groupe est posé au centre horizontal de l'obstacle et porte les
## métadonnées "rayon" (m) et "sommet" (altitude monde du point le plus haut).

## Tout ce qui dépend du modèle est ici. Pour en changer : ajouter une entrée et
## choisir son nom dans `modele`.
const MODELES := {
	"na3ee1": {
		"scene": "res://assets/dragons/na3ee1/dragon.glb",
		"battement": "vol",
		"plane": "plane",       ## ailes tendues ; pas en vol normal
		"pose": "pose",         ## campé au sol, ailes repliées
		"pietine": "pietine",   ## campé, il lève ses appuis tour à tour, pour pivoter
		"mord": "mord",         ## campé, il jette sa tête au sol à la dernière image
		"essouffle": "essouffle", ## puis il l'y laisse, et halète
		"inspire": "inspire",   ## campé, il recule la tête, puis la jette en avant, gueule ouverte
		"brule": "brule",       ## puis il souffle
		"crache": "crache",     ## campé, la gueule vers le ciel, un à-coup par boule de feu
		"crachats": [0.24, 0.36, 0.48, 0.6, 0.72],  ## la part de ce geste où part chacune
		"meurt": "meurt",       ## campé, il s'effondre
		"envergure": 14.6,      ## à l'échelle 1
		"centre": 2.5,          ## hauteur du milieu du corps : c'est lui qui suit le cercle
		"museau": ["Head.005", 0.0159],   ## l'os, et où est sa pointe au bout de lui
		"menton": ["Jaw.002", 0.0151],
		"orientation_deg": 0.0, ## tour à ajouter pour que la tête regarde vers +Z
	},
	## Le corps réaliste de Vorndrak (système « corps_vorndrak »). Fait par
	## outils/dragons/animer_vorndrak.py, puis sa peau refermée par alleger_vorndrak.py.
	"vorndrak": {
		"scene": "res://assets/dragons/vorndrak/vorndrak.tscn",  ## dragon_ferme.glb, et ses yeux
		"battement": "vol",
		"plane": "pique",       ## il fond ailes en arrière
		"sol": "sol",           ## debout, après le piqué
		"souffle": "souffle",   ## mêmes battements, cou tendu et gueule ouverte
		"mort": "mort",         ## chute, choc, puis il s'affaisse
		"mort_choc_s": 4.0,     ## le moment du choc dans ce geste
		"envergure": 2.5,
		"centre": 0.4,
		"gueule": Vector3(0.0, 0.27, 0.4),  ## gueule ouverte, dans le modèle
		"orientation_deg": 0.0,
	},
}
const SYSTEME_CORPS := "corps_vorndrak"
## Sa peau : data/peau_vorndrak.json.
const Peau := preload("res://scripts/peau_vorndrak.gd")
const GROUPE_OBSTACLES := "obstacles_volants"
const GROUPE_JOUEUR := "joueur"
## Lumières et voiles qu'on traverse (le dôme magique) : rien à survoler.
const GROUPE_TRAVERSE := &"pas_un_obstacle"
## Voisins du joueur qui bougent : ce ne sont pas des obstacles.
const IGNORES := ["Player", "Ennemis", "BulleEnnemis", "Pnjs"]
const CASE := 10.0
const DEMI_CARTE := 260.0
const Monde := preload("res://scripts/monde/monde.gd")

## Lues aussi par montrer.gd : dans le jeu exporté, get_property_default_value() rend vide (051737).
const MODELE_DEFAUT := "na3ee1"
const ENVERGURE_DEFAUT := 28.0

@export var modele := MODELE_DEFAUT
@export_group("Vol")
## Envergure à l'écran, en mètres.
@export var envergure := ENVERGURE_DEFAUT
## Altitude au-dessus du joueur, en mètres.
@export var hauteur := 30.0
## Rayon du cercle, en mètres.
@export var rayon := 40.0
## Durée d'un tour, en secondes.
@export var duree_tour := 25.0
## Distance minimale entre le milieu du corps et ce qui est dessous.
@export var garde := 12.0
@export var inclinaison_deg := 20.0
@export_group("Battements")
## 1 = un battement toutes les 2,8 s.
@export var vitesse_battement := 1.0
@export_group("Incendie")
## Groupe du nœud vers lequel le feu pousse le joueur.
@export var mur_vers: StringName = &"boss"
## Groupe de secours si le premier est absent ou mort. Vide : le bord du lac.
@export var mur_secours: StringName = &""
## Zone libre autour d'une cible qui n'est pas le boss (0 : "arrivee_m" des données).
@export var mur_arret_m := 0.0
@export_group("")

## Où se tient le centre du cercle par rapport au joueur (duel_dragons.gd l'envoie au loin).
var ecart := Vector3.ZERO
## Vrai : il ne tourne plus, il plane à sa place sur le cercle.
var sur_place := false
var _joueur: Node3D
var _suiveur := PathFollow3D.new()
var _animation: AnimationPlayer
var _fiche: Dictionary
var _centre := Vector3.ZERO
var _vitesse := Vector3.ZERO
var _altitude_voulue := 0.0
var _attente_mesure := 0.0
var _sommets := PackedFloat32Array()
@onready var _etendue := Monde.etendue(Rect2(-DEMI_CARTE, -DEMI_CARTE, 2.0 * DEMI_CARTE, 2.0 * DEMI_CARTE))
@onready var _cote := int(_etendue.size.x / CASE)
var _penche := Node3D.new()
var _pose_imposee := Transform3D.IDENTITY
var _poids_pose := 0.0
var _naturel: SkeletonModifier3D  # système « vol_naturel »


func _ready() -> void:
	_construire_cercle()
	_construire_dragon()
	set_process(false)
	# Le joueur et le décor doivent être en place avant d'être cherchés.
	await get_tree().process_frame
	if not is_inside_tree():
		return  # la carte s'est refermée aussitôt
	_joueur = get_tree().get_first_node_in_group(GROUPE_JOUEUR) as Node3D
	if _joueur == null:
		push_error("dragon.gd : aucun nœud dans le groupe « %s », le dragon reste au sol."
				% GROUPE_JOUEUR)
		return
	relever_obstacles()
	_centre = _joueur.global_position
	_centre.y = _altitude_cible()
	_altitude_voulue = _centre.y
	global_position = _centre
	set_process(true)


func _construire_cercle() -> void:
	# Quatre arcs de Bézier : la constante donne un cercle à 0,03 % près.
	var c := Curve3D.new()
	var t := rayon * 0.5523
	for i in 5:
		var a := i * PI / 2.0
		var point := Vector3(cos(a), 0.0, sin(a)) * rayon
		var tangente := Vector3(-sin(a), 0.0, cos(a)) * t
		c.add_point(point, -tangente, tangente)
	curve = c
	_suiveur.rotation_mode = PathFollow3D.ROTATION_Y
	_suiveur.use_model_front = true
	add_child(_suiveur)


## Le corps de ce dragon sur cette carte : le nom d'une entrée de MODELES. L'arène du
## montreur prend le même (montrer.gd).
static func corps_du_jeu(voulu: String) -> String:
	return "vorndrak" if Catalogue.systeme_actif(SYSTEME_CORPS) else voulu


static func echelle_du_corps(corps: String, large: float) -> float:
	return large / float(MODELES[corps]["envergure"])


func _construire_dragon() -> void:
	# Le virage va vers la droite du dragon : il penche de ce côté.
	_penche.name = "Inclinaison"
	_penche.rotation.z = deg_to_rad(inclinaison_deg)
	_suiveur.add_child(_penche)
	modele = corps_du_jeu(modele)
	_fiche = MODELES[modele]
	var dragon: Node3D = load(_fiche["scene"]).instantiate()
	if modele == "vorndrak":
		Peau.habiller(dragon, "", "dans le ciel")
	var echelle := echelle_du_corps(modele, envergure)
	dragon.scale = Vector3.ONE * echelle
	dragon.position.y = -_fiche["centre"] * echelle
	dragon.rotation.y = deg_to_rad(_fiche["orientation_deg"])
	_penche.add_child(dragon)
	_animation = dragon.find_children("*", "AnimationPlayer", true, false)[0]
	for geste: String in ["battement", "plane", "sol", "souffle", "pose", "pietine", "essouffle", "brule"]:
		if _sait(geste):
			_animation.get_animation(_fiche[geste]).loop_mode = Animation.LOOP_LINEAR
	_animation.play(_fiche["battement"], -1, vitesse_battement)
	if Catalogue.systeme_actif("vol_naturel"):
		_rendre_naturel(dragon)


# Pour l'œil seulement : virages penchés, battements irréguliers, tête et queue.
func _rendre_naturel(dragon: Node3D) -> void:
	_naturel = (load("res://scripts/vol_naturel.gd") as GDScript).new()
	_naturel.corps = _penche
	_naturel.modele = dragon
	_naturel.animation = _animation
	_naturel.battements = [_fiche["battement"], _fiche.get("souffle", "")]
	_naturel.preparer(dragon.find_children("*", "Skeleton3D", true, false)[0])


## Repeint ce dragon seul : {matière du modèle : couleur}. [param lueur] : part de sa
## couleur qu'il garde même à l'ombre. Le métal d'origine, lui, renvoie celle du ciel.
func teindre(couleurs: Dictionary, lueur: float) -> void:
	var matieres := []
	for forme: MeshInstance3D in _penche.find_children("*", "MeshInstance3D", true, false):
		for i in forme.mesh.get_surface_count():
			var origine: BaseMaterial3D = forme.mesh.surface_get_material(i)
			if not couleurs.has(origine.resource_name):
				continue
			var matiere: BaseMaterial3D = origine.duplicate()
			matiere.albedo_color = Color(str(couleurs[origine.resource_name]))
			matiere.metallic = 0.0
			matiere.roughness = 0.7
			matiere.emission_enabled = true
			matiere.emission = matiere.albedo_color
			matiere.emission_energy_multiplier = lueur
			forme.set_surface_override_material(i, matiere)
			matieres.append(matiere)
	# Gardées par son corps, mort compris : parties avant ses formes, le moteur les cherche
	# encore (« material is null »).
	_penche.set_meta(&"matieres", matieres)


func _process(delta: float) -> void:
	delta = minf(delta, 0.1)
	if not sur_place:
		_suiveur.progress_ratio = fposmod(_suiveur.progress_ratio + delta / duree_tour, 1.0)

	_attente_mesure -= delta
	if _attente_mesure <= 0.0:
		_attente_mesure = 0.25
		_altitude_voulue = _altitude_cible()

	# Ressort amorti : la vitesse du centre ne saute jamais.
	var but := _joueur.global_position + ecart
	_vitesse.x += (6.25 * (but.x - _centre.x) - 5.0 * _vitesse.x) * delta
	_vitesse.z += (6.25 * (but.z - _centre.z) - 5.0 * _vitesse.z) * delta
	_vitesse.y += (1.44 * (_altitude_voulue - _centre.y) - 2.4 * _vitesse.y) * delta
	_centre += _vitesse * delta
	global_position = _centre
	# Dernier filet, si le joueur file droit sur une montagne.
	var dragon := _suiveur.global_position
	var plancher := sommet_sous(dragon, envergure / 2.0) + garde * 0.5
	if dragon.y < plancher:
		_centre.y += plancher - dragon.y
		_vitesse.y = maxf(_vitesse.y, 0.0)
		global_position = _centre

	_appliquer_pose()
	if _naturel != null:
		_naturel.avancer(delta)


## Où il est sur son cercle, par rapport au centre.
func place_sur_le_cercle() -> Vector3:
	return _suiveur.global_position - global_position


## Permet aux attaques de sortir le corps du cercle : poids 0 = sur le cercle,
## 1 = à la pose imposée (monde, tête vers +Z). Le cercle continue dessous.
func imposer(pose: Transform3D, poids: float) -> void:
	_pose_imposee = pose
	_poids_pose = clampf(poids, 0.0, 1.0)
	_appliquer_pose()


func _appliquer_pose() -> void:
	var sur_le_cercle := Transform3D(Basis(Vector3.BACK, deg_to_rad(inclinaison_deg)))
	if _poids_pose <= 0.0:
		_penche.transform = sur_le_cercle
		return
	_penche.global_transform = (_suiveur.global_transform * sur_le_cercle) \
			.interpolate_with(_pose_imposee, _poids_pose)


## Milieu du corps.
func corps() -> Node3D:
	return _penche


## Où est le bout de son « museau » ou de son « menton », dans le monde.
func pointe(nom: String) -> Vector3:
	var squelette: Skeleton3D = _penche.find_children("*", "Skeleton3D", true, false)[0]
	var os: Transform3D = squelette.get_bone_global_pose(squelette.find_bone(_fiche[nom][0]))
	return squelette.global_transform * os * Vector3(0.0, _fiche[nom][1], 0.0)


## Ailes tendues, pour le piqué.
func planer() -> void:
	_animation.play(_fiche["plane"], 0.4)


## Au sol, sur ses pattes et ses poignets, ailes repliées. Un autre corps : debout, s'il sait.
func se_camper() -> void:
	for geste: String in ["pose", "sol"]:
		if _sait(geste):
			_animation.play(_fiche[geste], 0.6)
			return


## Campé, il pivote sur place, jusqu'au prochain se_camper().
func pietiner() -> void:
	if _sait("pietine"):
		_animation.play(_fiche["pietine"], 0.2)


## Campé, un geste qui annonce un coup (« mord », « inspire » ou « crache ») et finit dans
## [param en_s] secondes.
func menacer(geste: String, en_s: float) -> void:
	if _sait(geste):
		_animation.play(_fiche[geste], 0.15, _animation.get_animation(_fiche[geste]).length / en_s)


## La part de « crache » où part la boule de rang [param i].
func quand_crache(i: int) -> float:
	var parts: Array = _fiche.get("crachats", [0.5])
	return parts[mini(i, parts.size() - 1)]


## Après « inspire », il souffle son feu, jusqu'au prochain geste.
func bruler() -> void:
	if _sait("brule"):
		_animation.play(_fiche["brule"], 0.05)


## La tête au sol, il reprend son souffle, jusqu'au prochain se_camper(). Après une
## morsure, elle y est déjà ; sinon, elle y descend.
func s_essouffler() -> void:
	if _sait("essouffle"):
		_animation.play(_fiche["essouffle"], 0.1 if _animation.assigned_animation == _fiche.get("mord", "") else 0.5)


## Campé, il s'effondre et reste couché. Durée du geste, en secondes ; 0 s'il ne l'a pas,
## et gesir() le couche alors.
func s_effondrer() -> float:
	if not _sait("meurt"):
		return 0.0
	var duree := _animation.get_animation(_fiche["meurt"]).length
	# Ce geste part de la tête haute : déjà en bas, elle y retourne sans se dresser.
	var en_bas: bool = _animation.current_animation in [_fiche.get("essouffle", ""), _fiche.get("brule", "")]
	_animation.play(_fiche["meurt"], duree if en_bas else 0.1)
	return duree


## Retour au battement, l'allure de tout le reste.
func battre() -> void:
	if _fiche.has("souffle") and _animation.current_animation == _fiche["souffle"]:
		_changer_en_plein_battement(_fiche["battement"])
	elif _animation.current_animation != _fiche["battement"]:
		_animation.play(_fiche["battement"], 0.4, vitesse_battement)


# --- Les gestes que tous les corps n'ont pas : sans eux, rien ne change ---------------------

# Vrai si ce corps a ce geste, dans sa fiche et dans son modèle.
func _sait(geste: String) -> bool:
	return _fiche.has(geste) and _animation.has_animation(_fiche[geste])


## Gueule ouverte, jusqu'au prochain battre().
func souffler() -> void:
	if _fiche.has("souffle") and _animation.current_animation == _fiche["battement"]:
		_changer_en_plein_battement(_fiche["souffle"])


## Debout sur ses pattes, après le piqué.
func se_poser() -> void:
	if _fiche.has("sol"):
		_animation.play(_fiche["sol"], 0.35)


## Il tombe, et touche le sol dans [param chute_s] secondes.
func mourir(chute_s: float) -> void:
	if _fiche.has("mort"):
		_animation.speed_scale = 1.0
		_animation.play(_fiche["mort"], 0.3, float(_fiche["mort_choc_s"]) / maxf(chute_s, 0.1))


## Au sol pour de bon. Le corps qui a un geste de mort finit de s'affaisser ; l'autre se fige.
func gesir() -> void:
	if not _fiche.has("mort"):
		_animation.pause()
		return
	if _animation.current_animation != _fiche["mort"]:  # tombé sans chute
		_animation.play(_fiche["mort"])
	_animation.seek(maxf(_animation.current_animation_position, float(_fiche["mort_choc_s"])))


# « vol » et « souffle » ont la même durée : les ailes continuent là où elles en étaient.
func _changer_en_plein_battement(nom: String) -> void:
	var ou := _animation.current_animation_position
	_animation.play(nom, 0.35, vitesse_battement)
	_animation.seek(ou)


## Place de la gueule ouverte, par rapport au milieu du corps.
func gueule_locale() -> Vector3:
	if not _fiche.has("gueule"):
		return Vector3.BACK * envergure * 0.25
	return (Vector3(_fiche["gueule"]) - Vector3.UP * float(_fiche["centre"])) * envergure / float(_fiche["envergure"])


## Hauteur du milieu du corps quand les pattes touchent le sol.
func hauteur_posee() -> float:
	return _fiche["centre"] * envergure / _fiche["envergure"]


## La même, mort. L'ancien corps n'a pas de geste couché : on l'enfonce un peu.
func hauteur_couchee() -> float:
	return hauteur_posee() * (1.0 if _fiche.has("mort") else 0.6)


## Plus haute des deux : au-dessus du joueur, ou au-dessus des obstacles que le
## dragon va survoler dans les huit prochaines secondes.
func _altitude_cible() -> float:
	var voulue := _joueur.global_position.y + hauteur + ecart.y
	var avance := Vector3(_vitesse.x, 0.0, _vitesse.z)
	var longueur := curve.get_baked_length()
	for seconde in 9:
		var p := curve.sample_baked(fposmod(
				_suiveur.progress + longueur * seconde / duree_tour, longueur))
		p += _centre + avance * minf(seconde, 2.0)
		voulue = maxf(voulue, sommet_sous(p, envergure / 2.0) + garde)
	return voulue


## Altitude du plus haut obstacle à moins de `marge` mètres (à la case près).
func sommet_sous(point: Vector3, marge: float) -> float:
	var haut := 0.0
	for x in range(_indice(point.x - marge, 0), _indice(point.x + marge, 0) + 1):
		for z in range(_indice(point.z - marge, 1), _indice(point.z + marge, 1) + 1):
			haut = maxf(haut, _sommets[x * _cote + z])
	for noeud in get_tree().get_nodes_in_group(GROUPE_OBSTACLES):
		var ecart: Vector3 = noeud.global_position - point
		if Vector2(ecart.x, ecart.z).length() <= marge + float(noeud.get_meta("rayon", 0.0)):
			haut = maxf(haut, float(noeud.get_meta("sommet", 0.0)))
	return haut


# [param axe] : 0 pour x, 1 pour z.
func _indice(v: float, axe: int) -> int:
	return clampi(int((v - _etendue.position[axe]) / CASE), 0, _cote - 1)


## Note, pour chaque case de la carte, l'altitude du plus haut élément du décor.
func relever_obstacles() -> void:
	_sommets.resize(_cote * _cote)
	_sommets.fill(0.0)
	if _joueur == null:
		return
	# La carte est la scène qui contient le joueur.
	var carte := _joueur.get_parent()
	for forme in carte.find_children("*", "GeometryInstance3D", true, false):
		if not _est_du_decor(forme, carte):
			continue
		if forme is MultiMeshInstance3D and forme.multimesh != null:
			var boite: AABB = forme.multimesh.mesh.get_aabb()
			for i in forme.multimesh.instance_count:
				_noter(forme.global_transform
						* forme.multimesh.get_instance_transform(i) * boite)
		elif forme is MeshInstance3D and forme.mesh != null:
			var boite: AABB = forme.global_transform * forme.get_aabb()
			if maxf(boite.size.x, boite.size.z) <= 4.0 * CASE:
				_noter(boite)
				continue
			# Grand maillage (le relief) : sommet par sommet.
			var vers_monde: Transform3D = forme.global_transform
			for s in forme.mesh.get_surface_count():
				for v: Vector3 in forme.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]:
					var ici := vers_monde * v
					var place := _indice(ici.x, 0) * _cote + _indice(ici.z, 1)
					_sommets[place] = maxf(_sommets[place], ici.y)


# Faux pour ce dragon, les personnages, l'interface et ce qui bouge.
func _est_du_decor(forme: Node, carte: Node) -> bool:
	var noeud := forme
	while noeud != carte and noeud != null:
		if noeud == self or noeud is CharacterBody3D or noeud is CanvasLayer \
				or noeud.is_in_group(GROUPE_TRAVERSE) \
				or (noeud.get_parent() == carte and String(noeud.name) in IGNORES):
			return false
		noeud = noeud.get_parent()
	return true


func _noter(boite: AABB) -> void:
	for x in range(_indice(boite.position.x, 0), _indice(boite.end.x, 0) + 1):
		for z in range(_indice(boite.position.z, 1), _indice(boite.end.z, 1) + 1):
			_sommets[x * _cote + z] = maxf(_sommets[x * _cote + z], boite.end.y)

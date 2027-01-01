extends CanvasLayer
## =============================================================================
## longue_vue.gd — L'outil de MJ : voler, viser un point, zoomer sans fin, l'envoyer
## =============================================================================
## Système « longue_vue » (data/systemes.json), réglages data/longue_vue.json. Elle
## a sa place à elle dans le profil, à côté de l'arme, qui reste équipée. Elle s'allume et
## s'éteint : un appui sur V, sur sa case de la barre ou un clic sur elle la prend en main,
## même du fond du sac ; un autre la range. Un seul chemin pour tous ces gestes :
## Joueur.basculer_la_longue_vue(). Allumée, elle le reste d'une carte à l'autre. Une
## attaque la range (type "outil", aucun dégât : ni coup ni sort avec elle). Il y en a deux,
## à la même place et avec ce même code : la divine, et celle du marchand (« modeles »,
## longue_vue.json), sans vol, au zoom borné, et qu'un coup reçu fait lâcher : c'est écrit.
## Enfant de la carte, posé par main.gd. Tant qu'elle est en main, vol_mj.gd
## permet de voler, et la souris se comporte comme avec une arme : curseur visible, clic
## gauche maintenu pour tourner la vue. En vol, ce clic tourne aussi le héros : on va où
## l'on regarde. La souris ne tourne la vue sans rien maintenir, curseur caché, que
## pendant la visée (camera_rig.gd, vue_libre) ; ensuite il revient où il était.
##
## Clic droit bref : celui du jeu, là où est le curseur (fouiller, ouvrir, parler,
## choisir une cible). S'il n'y a rien là, le corps à portée le plus proche est fouillé.
##
## Clic droit maintenu « attente_visee » secondes : la visée, jusqu'au relâchement (ou
## Échap). L'ouvrir relève toute la carte, et l'image s'arrête un instant : un clic bref
## ne le fait pas. Le jeu entier est en pause, comme quand on écrit dans le chat ; seule
## la visée continue. Le joueur est intouchable, l'interface est cachée. Un point rouge
## est au centre ; le bandeau dit ce qu'il touche. Clic gauche : capture et saisie du
## terminal de test, dont chaque message reçoit alors contexte_terminal() ; la vue ne
## bouge plus jusqu'à l'envoi, même clic droit relâché.
##
## La pause est levée une seule fois, en fermant, et seulement si c'est la nôtre
## (_pause_posee) : jamais celle du menu ni de l'écran de fin. Fermée pendant qu'on
## écrit, la visée la laisse au terminal.
##
## Le zoom, gardé d'une visée à l'autre, est un grossissement, multiplié par
## « pas_zoom » à chaque cran. La vue part de l'œil (_origine), le long du regard :
##   - au-dessus de 1, l'angle de la caméra se ferme jusqu'à la limite de Godot
##     (1 degré), puis la caméra avance vers le point visé sans l'atteindre ;
##   - en dessous de 1, elle recule du point visé (_pivot) et passe au-dessus.
## Revenir en arrière refait le même chemin. Tourner la souris en vue reculée
## choisit un autre point : zoomer descend alors vers lui.
##
## Le jeu a sa propre caméra : celle-ci est une deuxième, rien n'est à y remettre.

const Arbres := preload("res://scripts/arbres.gd")
const Calques := preload("res://scripts/calques.gd")
const FonduArbres := preload("res://scripts/fondu_arbres.gd")
const Dome := preload("res://scripts/dome_magique.gd")
const VolMJ := preload("res://scripts/vol_mj.gd")
const Monde := preload("res://scripts/monde/monde.gd")
const ToucheFouiller := preload("res://scripts/touche_fouiller.gd")
const OBJET := "longue_vue"
const ACTION := "longue_vue"  # la touche
const CHEMIN_REGLAGES := "res://scripts/bdd/data/longue_vue.json"
const VISIBLES := Calques.DECOR | Calques.PERSONNAGES | Calques.ARBRES
const FOV_MIN := 1.0           # limite de Camera3D
const DISTANCE_MIN := 0.02     # la vue fait alors un tiers de millimètre
const DISTANCE_MAX := 1.0e6    # la carte entière fait moins d'un pixel
const DISTANCE_CIEL := 1000.0  # point visé quand le regard ne touche rien
const RECUL_CIEL := 10.0       # et pivot si l'on dézoome alors
const PORTEE := 3000.0         # plus que la diagonale de la carte
const TANGAGE_MAX := 89.0
const PAS_MAX := 1.0 / 30.0    # une image lente (l'ouverture) ne fait pas sauter la vue
const JAMAIS_VU := 1000000.0   # mètres : plus loin que tout
const BRUME_PARTIE := 1.0e7    # mètres : la brume commence après tout ce qui se dessine
const AIDE := "Molette : zoom   ·   Relâcher le clic droit : quitter"
const AIDE_ENVOI := "Clic gauche : envoyer une remarque   ·   "  # avec le terminal

var reglages: Dictionary  # longue_vue.json
var joueur: CharacterBody3D
var camera: Camera3D
## Ce que touche le point rouge : {position, distance, nom, chemin}, ou {} (ciel).
var vise := {}

var _tenue := false         # la longue-vue est en main
var _pv := 0                # la vie au dernier changement
var _pv_max := 0            # et la vie au plus
var _appui := -1.0          # secondes depuis l'appui droit qui peut viser ; -1 : aucun
var _image_appui := 0       # l'image de cet appui
var _lieu_appui: Vector2    # et où était le curseur
var _clic_rendu := false    # le clic en cours est rendu au jeu : le laisser passer
var _pause_posee := false   # la pause en cours est la nôtre
var _jeu: Camera3D          # la caméra du jeu
var _part := 0.0            # de la caméra du jeu (0) à la visée (1)
var _pose: Transform3D      # la caméra de la visée, une fois arrivée
var _angle := 70.0          # et son angle
var _regard_ouvert: Vector2 # _lacet et _tangage à l'ouverture
var _cran := 0.0            # zoom : pas_zoom puissance _cran
var _origine: Vector3       # d'où part le regard
var _lacet := 0.0
var _tangage := 0.0
var _cran_ancre := 0.0      # en dessous, la vue passe peu à peu au-dessus
var _pivot: Vector3
var _recul := 0.0           # de _origine au pivot
var _fov := 70.0
var _sensibilite := 0.003
var _exclus: Array[RID] = []
var _decor: Array[Dictionary] = []  # ce qui se voit : {noeud, indice, maillage, repere}
var _centres := PackedVector3Array()
var _rayons := PackedFloat32Array()
var _a_relever := []        # le décor qui reste à relever, le dernier d'abord
var _arbre_suivant := 0           # où l'on en est dans un paquet d'arbres
var _avant := {}            # ce que la visée change, à remettre
var _texte: Label

static var _modeles := {}
## La mesure de l'avant et de l'après (mesure_fluidite.gd) : la brume éteinte, comme autrefois.
static var brume_eteinte := false


## Ce que permet la longue-vue [param id] (« modeles », longue_vue.json) : {"vol": bool}, et
## au besoin "zoom_min" et "zoom_max", en grossissement. Sans eux, le zoom est sans fin.
static func sorte(id: String) -> Dictionary:
	if _modeles.is_empty():
		_modeles = JSON.parse_string(FileAccess.get_file_as_string(CHEMIN_REGLAGES))["modeles"]
	return _modeles.get(id, {"vol": false})


## Les réglages communs, et par-dessus ceux de cette carte à part, si elle en a.
static func lire_les_reglages(monde: String) -> Dictionary:
	var fiche: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(CHEMIN_REGLAGES))
	var a_elle := CHEMIN_REGLAGES.get_base_dir().path_join(Monde.PREFIXE + monde).path_join(CHEMIN_REGLAGES.get_file())
	if monde != "" and FileAccess.file_exists(a_elle):
		fiche.merge(JSON.parse_string(FileAccess.get_file_as_string(a_elle)), true)
	return fiche


## Appelé par main.gd.
static func poser(carte: Node3D) -> void:
	var fiche := lire_les_reglages(Monde.ouvert)
	(carte.get_node("Terrain/Sol") as CollisionObject3D).collision_layer |= Calques.SOL
	var joueur_de_la_carte: CharacterBody3D = carte.get_node("Player")
	var vol := VolMJ.new()
	vol.name = "VolMJ"
	vol.reglages = fiche
	joueur_de_la_carte.add_child(vol)
	var longue_vue := new()
	longue_vue.name = "LongueVue"
	longue_vue.reglages = fiche
	longue_vue._cran = fiche["crans_au_depart"]
	longue_vue.joueur = joueur_de_la_carte
	carte.add_child(longue_vue)


## Le point rouge, cerné de noir puis de blanc : visible sur tous les fonds.
class PointRouge extends Control:
	func _draw() -> void:
		draw_circle(Vector2.ZERO, 5.0, Color.WHITE, true, -1.0, true)
		draw_circle(Vector2.ZERO, 4.0, Color.BLACK, true, -1.0, true)
		draw_circle(Vector2.ZERO, 3.0, Color.RED, true, -1.0, true)


func _ready() -> void:
	layer = 90  # sous le terminal (100)
	visible = false
	var point := PointRouge.new()
	point.name = "PointRouge"
	point.set_anchors_preset(Control.PRESET_CENTER)
	point.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(point)
	var cadre := PanelContainer.new()
	cadre.name = "Bandeau"
	cadre.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cadre.theme_type_variation = &"BandeauVue"
	add_child(cadre)
	cadre.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP, Control.PRESET_MODE_MINSIZE, 8)
	cadre.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_texte = Label.new()
	_texte.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cadre.add_child(_texte)
	camera = Camera3D.new()
	camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(camera)
	set_process(false)
	joueur.get_node("VolMJ").change.connect(_voiler_les_sorts.unbind(1))
	var donnees := get_node("/root/Joueur")
	donnees.personnage.equipement.change.connect(_suivre_la_main)
	donnees.longue_vue_change.connect(_suivre_la_main)
	donnees.personnage.pv_change.connect(_sur_pv_change)
	_pv = donnees.personnage.obtenir_pv()
	_pv_max = donnees.personnage.obtenir_pv_max()
	donnees.barre_change.connect(_suivre_la_main)  # la touche affichée
	_dire_la_place(donnees)
	set_process_unhandled_input(false)
	_suivre_la_main()
	_reprendre.call_deferred()  # la carte finit de s'ouvrir, et l'objet donné au départ arrive


func _exit_tree() -> void:
	var donnees := get_node("/root/Joueur")
	donnees.retenir_la_longue_vue()
	_tenue = false
	donnees.longue_vue_en_main = false  # _reprendre() la remettra, sur la carte d'après
	fermer()


func _reprendre() -> void:
	if is_inside_tree() and get_node("/root/Joueur").reprendre_la_longue_vue():
		_noter("reprise : elle était en main sur la carte d'avant")


## « V », la vraie touche du clavier.
static func touche() -> String:
	# Le chat ouvert retire leurs touches à toutes les actions (terminal_test.gd) : celle du projet.
	var evenements := InputMap.action_get_events(ACTION)
	if evenements.is_empty():
		evenements.assign(ProjectSettings.get_setting("input/" + ACTION)["events"])
	return preload("res://scripts/noms_de_touches.gd").de_l_evenement(evenements[0]) if not evenements.is_empty() else "?"


# La touche marche aussi l'arme en main : c'est elle qui la prend.
func _unhandled_key_input(evenement: InputEvent) -> void:
	if not evenement.is_action_pressed(ACTION):
		return
	var donnees := get_node("/root/Joueur")
	get_viewport().set_input_as_handled()
	if not donnees.basculer_la_longue_vue():
		_noter("%s : pas prise, %s" % [touche(), "il est mort" if not donnees.personnage.est_vivant() else "il n'en a pas"])
		if donnees.personnage.est_vivant():
			_message("Tu n'as pas de longue-vue")


# Un coup reçu n'en range aucune (« un_coup_la_range », longue_vue.json). Pas compté quand sa
# vie au plus baisse avec sa tenue.
func _sur_pv_change(pv: int, pv_max: int) -> void:
	var un_coup := pv < _pv and (pv_max == _pv_max or pv < pv_max)
	_pv = pv
	_pv_max = pv_max
	if not _tenue:
		return
	var donnees := get_node("/root/Joueur")
	if pv <= 0:
		donnees.tenir_la_longue_vue(false, "Tu es mort")
	elif un_coup and sorte(donnees.longue_vue_portee()).get("un_coup_la_range", true):
		donnees.tenir_la_longue_vue(false, "Un coup reçu")


# Une partie d'avant la tenait à la place de l'arme : ce qui a changé, une fois.
func _dire_la_place(donnees: Node) -> void:
	if not donnees.longue_vue_deplacee:
		return
	donnees.longue_vue_deplacee = false
	var phrase := "Ta longue-vue a maintenant sa place à elle, dans ton profil (C) : ton arme reste équipée. %s : regarder." % touche()
	_noter("passée de l'emplacement de l'arme au sien")
	get_node("/root/Sauvegarde").demander_sauvegarde()
	await get_tree().create_timer(1.0).timeout  # la carte finit de s'ouvrir
	_message(phrase)


func _message(texte: String) -> void:
	var chat := get_tree().get_first_node_in_group("terminal")
	if chat != null:
		chat.noter(texte, Color("#fff0b0"))
	else:
		get_parent().get_node("ButinJoueur").message(texte)


# La longue-vue vient d'être prise ou quittée, dans le sac ou par la barre d'objets.
func _suivre_la_main() -> void:
	if not is_inside_tree():  # la carte se ferme
		return
	var donnees := get_node("/root/Joueur")
	if _tenue == donnees.longue_vue_en_main:
		return
	_tenue = donnees.longue_vue_en_main
	var sienne: String = donnees.longue_vue_portee()
	var raison: String = donnees.longue_vue_raison
	_noter("en main : %s" % sienne if _tenue else "rangée, l'arme revient" + (" : " + raison.to_lower() if raison != "" else ""))
	_appui = -1.0
	if _tenue:
		get_parent().get_node("Boutique").fermer()
		set_process(true)
		_message("Longue-vue en main. %sClic droit maintenu : regarder. %s : la ranger" % [
			"Espace maintenu : voler. " if sorte(sienne)["vol"] else "", touche()])
	else:
		if raison != "":
			_message("%s : longue-vue rangée. %s : la reprendre" % [raison, touche()])
		fermer()
		joueur.camera_rig.gauche_tourne_le_heros = false
	joueur.get_node("CombatJoueur").longue_vue_en_main = _tenue
	joueur.get_node("VolMJ").tenir(_tenue, sorte(sienne)["vol"])
	set_process_unhandled_input(_tenue)
	_voiler_les_sorts()


func _voiler_les_sorts() -> void:
	var vol := joueur.get_node("VolMJ")
	get_parent().get_node("Hud").bloquer_sorts(vol.actif())


func _notification(quoi: int) -> void:
	if quoi == NOTIFICATION_PAUSED:
		_appui = -1.0  # le menu ou le chat s'ouvre avant la visée : le clic est perdu
	elif quoi == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		_appui = -1.0
		if not _terminal_ouvert():
			fermer()


func est_ouverte() -> bool:
	return visible


func ouvrir() -> void:
	# Ni en pause, ni pendant une scène qui retient le joueur (dans le canon, par exemple).
	# Les plateformes du boss final le portent aussi (nage, courants) : là, il regarde comme ailleurs.
	var boss := get_tree().get_first_node_in_group("boss_final")
	if est_ouverte() or get_tree().paused or joueur.get_node("RetourAuSpawn").en_cours() \
			or not (joueur.is_physics_processing() or VolMJ.en_vol(joueur) or boss != null and boss.en_cours()):
		return
	_appui = -1.0
	if not camera.current:  # sinon, la visée d'avant finit de se fermer
		_jeu = get_viewport().get_camera_3d()
	var rig: Node3D = joueur.camera_rig
	rig.vue_libre = true  # cache le curseur
	if not rig.clic_gauche:
		rig.position_curseur = _lieu_appui  # il y reviendra
	var combat: Node = joueur.get_node("CombatJoueur")
	_avant = {"intouchable": combat.intouchable, "chevalier": joueur.knight.visible,
		"calques": [], "portees": [], "fondus": [], "ennemis": {}}
	combat.intouchable = true
	var carte := get_parent()
	carte.move_child(self, -1)  # après le menu : son _input passe avant le sien
	for calque: CanvasLayer in carte.find_children("*", "CanvasLayer", true, false):
		if calque != self and calque.visible:
			calque.visible = false
			_avant["calques"].append(calque)
	_tout_montrer(carte)
	_relever_le_decor(carte)
	_exclus = [joueur.get_rid()]
	var murs := carte.get_node_or_null("Terrain/MursInvisibles") as CollisionObject3D
	if murs != null:
		_exclus.append(murs.get_rid())

	_sensibilite = rig.sensibilite
	_fov = _jeu.fov
	_origine = _oeil()
	var regard := _jeu.global_basis.get_euler()
	_lacet = regard.y
	_tangage = regard.x
	_regard_ouvert = Vector2(_lacet, _tangage)
	add_to_group("contexte_terminal")
	visible = true
	# Le zoom de la dernière visée, refait depuis l'œil.
	var crans := _cran
	_cran = 0.0
	_placer()
	zoomer(crans)
	camera.make_current()
	_mettre_en_pause()
	_noter("visée ouverte en " + get_node("/root/Debug").lieu(joueur.global_position))


# Pour le fichier de partie : la fiche de l'essai y cherche la visée.
func _noter(message: String) -> void:
	get_node("/root/Debug").noter("longue_vue", message)


## Face à une meurtrière, l'œil passe dans l'embrasure, comme la caméra (camera_rig.gd) :
## on regarde par la fente, pas dans la pierre.
func _oeil() -> Vector3:
	var oeil := joueur.global_position + Vector3.UP * float(reglages["hauteur_yeux"])
	var avance: float = Catalogue.reglage("camera_meurtriere_m")
	var rig: Node3D = joueur.camera_rig
	if avance <= 0.0 or rig == null:
		return oeil
	var devant := -rig.global_basis.z
	devant.y = 0.0
	devant = devant.normalized()
	var ceinture := joueur.global_position + Vector3.UP * 0.6
	var touche := joueur.get_world_3d().direct_space_state.intersect_ray(
		PhysicsRayQueryParameters3D.create(ceinture, ceinture + devant * avance, Calques.CRENEAUX))
	if touche.is_empty() or not rig._est_une_meurtriere(touche):
		return oeil
	return oeil + devant * avance


# Tout le jeu, comme le terminal ; ce nœud-ci continue, et garde la souris.
func _mettre_en_pause() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	joueur.camera_rig.souris_gardee = true
	_pause_posee = true
	get_tree().paused = true


func _lever_la_pause() -> void:
	if _pause_posee:
		_pause_posee = false
		if _terminal_ouvert():
			_terminal().reprendre_la_pause()  # il la lèvera à la fin de la saisie
		elif not get_parent().get_node("MenuPause").est_ouvert() \
				and not joueur.has_node("RetourAuSpawn/EcranFin"):
			get_tree().paused = false
	joueur.camera_rig.souris_gardee = false
	process_mode = Node.PROCESS_MODE_INHERIT


func fermer() -> void:
	if not est_ouverte():
		return
	visible = false
	remove_from_group("contexte_terminal")
	for calque in _avant["calques"]:
		if is_instance_valid(calque):
			calque.visible = true
	for portee: Array in _avant["portees"]:
		if is_instance_valid(portee[0]):
			portee[0].visibility_range_begin = portee[1]
			portee[0].visibility_range_end = portee[2]
	for fondu: Array in _avant["fondus"]:
		FonduArbres.poser_bornes(fondu[0], fondu[1])
	_decor.clear()
	_centres.clear()
	_rayons.clear()
	_a_relever.clear()
	if is_instance_valid(joueur):
		joueur.knight.visible = _avant["chevalier"]
		joueur.get_node("CombatJoueur").intouchable = _avant["intouchable"]
		# Le jeu regarde maintenant là où l'on visait.
		joueur.camera_rig.tourner(angle_difference(_regard_ouvert.x, _lacet),
			_tangage - _regard_ouvert.y, true)
		_lever_la_pause()
		joueur.camera_rig.vue_libre = false  # le curseur revient où il était
		# Une autre fenêtre passée devant pendant une remarque : la caméra a déjà lâché la
		# souris, et la visée l'a reprise ensuite. Elle la rend elle-même.
		if not joueur.camera_rig.en_rotation():
			joueur.camera_rig.souris.mouse_mode = Input.MOUSE_MODE_VISIBLE
		_noter("visée fermée : %s" % ("la pause reste" if get_tree().paused else "le jeu reprend"))
	_avant = {}


# Le décor ne s'efface plus : ni au loin (distance d'affichage, brouillard), ni
# tout près (les arbres devant la caméra du jeu, fondu_arbres.gd).
func _tout_montrer(carte: Node) -> void:
	_montrer_en_detail(carte)
	for ennemi: Node in get_tree().get_nodes_in_group("ennemis"):
		_avant["ennemis"][ennemi.get_instance_id()] = true
	# Ces matériaux gardent leur mode : en changer recompilerait leur shader.
	for matiere: Material in joueur.get_node("FonduArbres").materiaux:
		_avant["fondus"].append([matiere, FonduArbres.bornes(matiere)])
		FonduArbres.poser_bornes(matiere, Vector2(0.0, 0.001))
	camera.environment = null
	var monde := carte.get_node_or_null("WorldEnvironment") as WorldEnvironment
	# Dans un monde à part (passage_monde.gd), la caméra du jeu porte l'ambiance de ce monde : son ciel, sa brume.
	var air: Environment = _jeu.environment
	if air == null and monde != null:
		air = monde.environment
	if air != null and (_jeu.environment != null or air.fog_enabled or air.volumetric_fog_enabled):
		camera.environment = air.duplicate()
		vider_la_brume(camera.environment)
		camera.environment.volumetric_fog_enabled = false


# La même image que sans brume. L'éteindre (fog_enabled) ferait refabriquer les matières de tout ce qu'on
# voit : Godot en garde une version avec, une sans. De 1,5 à 2,9 s d'arrêt sur un vrai PC, à chaque endroit neuf.
# La brume « de distance » s'éloigne au lieu de s'éclaircir : sa force, elle, ferait recalculer les reflets du ciel.
static func vider_la_brume(air: Environment) -> void:
	if brume_eteinte:
		air.fog_enabled = false
		return
	if air.fog_mode == Environment.FOG_MODE_DEPTH:
		air.fog_depth_end = BRUME_PARTIE * 2.0
		air.fog_depth_begin = BRUME_PARTIE
	else:
		air.fog_density = 0.0
	air.fog_height_density = 0.0
	air.fog_sky_affect = 0.0


# Grossi vingt fois, un corps lointain se voit de près : son détail reste, et la version simple
# qui le remplace au loin (visibility_range_begin) ne se dessine plus.
func _montrer_en_detail(racine: Node) -> void:
	for dessin: GeometryInstance3D in racine.find_children("*", "GeometryInstance3D", true, false):
		if dessin.visibility_range_end > 0.0 or dessin.visibility_range_begin > 0.0:
			_avant["portees"].append([dessin, dessin.visibility_range_begin, dessin.visibility_range_end])
			if dessin.visibility_range_begin > 0.0:
				dessin.visibility_range_begin = JAMAIS_VU
			dessin.visibility_range_end = 0.0


func _process(delta: float) -> void:
	var rig: Node3D = joueur.camera_rig
	if est_ouverte():
		# Le curseur est au terminal pendant la saisie, puis de nouveau à nous.
		var curseur := Input.MOUSE_MODE_VISIBLE if _terminal_ouvert() else Input.MOUSE_MODE_CAPTURED
		if rig.souris.mouse_mode != curseur:
			rig.souris.mouse_mode = curseur
		if not _ecrit() and not Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
			fermer()
	else:
		rig.gauche_tourne_le_heros = VolMJ.en_vol(joueur)
		_suivre_l_appui(delta)
	_part = move_toward(_part, float(est_ouverte()), minf(delta, PAS_MAX) / float(reglages["duree_visee"]))
	if est_ouverte():
		_poursuivre_le_releve()
		_placer()
		_montrer_les_ennemis()
	elif camera.current:
		if _part > 0.0:
			_cadrer()
		else:
			_jeu.make_current()
	elif not _tenue:
		set_process(false)


# Relâché avant « attente_visee » : un clic bref. Le delta de l'image de l'appui
# raconte l'image d'avant : il ne compte pas (comme dans appui.gd).
func _suivre_l_appui(delta: float) -> void:
	if _appui < 0.0:
		return
	if not Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
		_appui = -1.0
		_rendre_le_clic()
	elif Engine.get_process_frames() != _image_appui:
		_appui += delta
		if _appui >= float(reglages["attente_visee"]):
			_appui = -1.0
			ouvrir()


# Le clic repart du curseur, et chaque script du jeu y répond comme d'habitude. S'il n'y a
# rien là, le corps à portée le plus proche est fouillé.
func _rendre_le_clic() -> void:
	if camera.current:  # la vue revient d'une visée : le jeu n'est pas encore à l'écran
		_part = 0.0
		_jeu.make_current()
	var corps := _corps_sans_viser(_lieu_appui)
	if corps != null:
		_noter("clic droit bref : fouille " + get_node("/root/Debug").id_et_lieu(corps))
		get_parent().get_node("ButinJoueur").fouiller(corps)
		return
	_noter("clic droit bref : rendu au jeu")
	_clic_rendu = true
	for enfonce: bool in [true, false]:
		var clic := InputEventMouseButton.new()
		clic.button_index = MOUSE_BUTTON_RIGHT
		clic.pressed = enfonce
		clic.position = _lieu_appui
		clic.global_position = _lieu_appui
		get_viewport().push_input(clic, true)
	_clic_rendu = false


# Le corps à portée le plus proche du héros, si rien n'attend le clic à ce point.
func _corps_sans_viser(point: Vector2) -> Node3D:
	var butin := get_parent().get_node_or_null("ButinJoueur")
	if butin == null:
		return null
	var dialogue := get_parent().get_node("Dialogue")
	var sous: Node3D = butin.corps_sous(point)
	var objet := ToucheFouiller.sous(self, point)
	var personnage: Node3D = dialogue.personnage_sous(point)
	if sous != null and butin.a_portee(sous) or objet != null and objet.a_portee() \
			or personnage != null and dialogue._a_portee(personnage) \
			or joueur.get_node("Ciblage").ennemi_sous(point) != null:
		return null
	var proche: Node3D = null
	for corps: Node3D in butin._corps_marques():
		if butin.a_portee(corps) and (proche == null or butin._distance(corps) < butin._distance(proche)):
			proche = corps
	return proche


# Le clic droit attend de savoir s'il est bref ou tenu. Le gauche garde son rôle : tourner
# la vue, choisir une cible.
func _unhandled_input(evenement: InputEvent) -> void:
	var clic := evenement as InputEventMouseButton
	if clic == null or not clic.pressed or _clic_rendu or clic.button_index != MOUSE_BUTTON_RIGHT:
		return
	_appui = 0.0
	_image_appui = Engine.get_process_frames()
	_lieu_appui = clic.position
	get_viewport().set_input_as_handled()


# Pendant la visée. Le terminal passe avant (il reste le dernier enfant de la
# racine). Rien ne descend plus jusqu'au jeu, sauf ce qui est relâché : l'interface
# attend la fin d'un clic commencé avant.
func _input(evenement: InputEvent) -> void:
	if not est_ouverte() or _terminal_ouvert():
		return
	if _ecrit():
		pass  # la saisie s'ouvre à l'image suivante
	elif evenement is InputEventMouseMotion:
		tourner(evenement.relative)
	elif evenement.is_pressed() and not evenement.is_echo():
		var clic := evenement as InputEventMouseButton
		if clic != null:
			var crans := clic.factor if clic.factor > 0.0 else 1.0
			match clic.button_index:
				MOUSE_BUTTON_WHEEL_UP:
					zoomer(crans)
				MOUSE_BUTTON_WHEEL_DOWN:
					zoomer(-crans)
				MOUSE_BUTTON_LEFT:
					_capturer()
		elif evenement.is_action_pressed("pause"):
			fermer()
	if evenement.is_pressed() or evenement is InputEventMouseMotion:
		get_viewport().set_input_as_handled()


func _terminal() -> Node:
	return get_tree().get_first_node_in_group("terminal")


func _terminal_ouvert() -> bool:
	var terminal := _terminal()
	return terminal != null and terminal.est_ouvert()


# Du clic gauche à la fin de la saisie : la vue ne bouge plus.
func _ecrit() -> bool:
	var terminal := _terminal()
	return terminal != null and terminal.saisie_en_cours()


func _capturer() -> void:
	_part = 1.0  # l'image montre la visée, pas le chemin vers elle
	_poursuivre_le_releve(true)  # le nom envoyé est le bon, même cliqué aussitôt
	_placer()
	var terminal := _terminal()
	var prise: bool = terminal != null and terminal.capturer_et_commenter({}, true)
	var point := "le ciel" if vise.is_empty() else "%s en %s" % [vise["nom"], get_node("/root/Debug").lieu(vise["position"])]
	_noter(("remarque sur %s" if prise else "remarque impossible sur %s") % point)


## Ajouté par le terminal à chaque message envoyé pendant la visée.
func contexte_terminal() -> Dictionary:
	var ciel := vise.is_empty()
	return {
		"point_vise": null if ciel else _en_liste(vise["position"]),
		"objet_vise": null if ciel else {"nom": vise["nom"], "chemin": vise["chemin"]},
		"position_camera": _en_liste(_pose.origin),
		"zoom": zoom(),
	}


static func _en_liste(p: Vector3) -> Array:
	return [snappedf(p.x, 0.01), snappedf(p.y, 0.01), snappedf(p.z, 0.01)]


# --- Zoom et regard -----------------------------------------------------------

## Grossissement : 1 à l'œil nu, 2 pour deux fois plus gros, 0,5 pour deux fois
## plus loin.
func zoom() -> float:
	return pow(reglages["pas_zoom"], _cran)


## [param crans] positif : plus près. Les bornes sont celles où il n'y a plus rien à
## voir, ou celles de la longue-vue tenue.
func zoomer(crans: float) -> void:
	if _cran >= 0.0:
		_ancrer()
	var pas := log(reglages["pas_zoom"])
	# Les limites de la carte (le siège en a) et celles de cette longue-vue : la plus stricte gagne.
	var bornes := sorte(get_node("/root/Joueur").longue_vue_portee())
	var loin := DISTANCE_MAX if reglages["recul_max_m"] <= 0.0 else maxf(reglages["recul_max_m"], _recul)
	var pres: float = minf(bornes.get("zoom_max", INF), _zoom_de_l_angle() * maxf(_recul / DISTANCE_MIN, 1.0))
	if reglages["grossissement_max"] > 0.0:
		pres = minf(pres, reglages["grossissement_max"])
	_cran = clampf(_cran + crans, log(maxf(bornes.get("zoom_min", 0.0), _recul / loin)) / pas, log(pres) / pas)
	_placer()


# Le grossissement à partir duquel l'angle ne se ferme plus.
func _zoom_de_l_angle() -> float:
	return tan(deg_to_rad(_fov) / 2.0) / tan(deg_to_rad(FOV_MIN) / 2.0)


# Note, avant de zoomer, le point autour duquel la vue reculera.
func _ancrer() -> void:
	_cran_ancre = 0.0
	_recul = RECUL_CIEL if vise.is_empty() else maxf(vise["distance"], DISTANCE_MIN)
	_pivot = _origine + _direction(_tangage) * _recul


## Déplacement de la souris, en pixels. La vue tourne autant à l'écran quel que
## soit le zoom.
func tourner(pixels: Vector2) -> void:
	var angle := -pixels * _sensibilite / maxf(zoom(), 1.0)
	if _cran >= 0.0:
		_lacet = wrapf(_lacet + angle.x, -PI, PI)
		_tangage = _borner(_tangage + angle.y)
		_placer()
		return
	# En vue reculée, la caméra tourne sur elle-même et choisit un autre pivot.
	var ici := _pose.origin
	var distance := ici.distance_to(_pivot)
	_tangage = _borner(_pose.basis.get_euler().x + angle.y)
	_lacet = wrapf(_lacet + angle.x, -PI, PI)
	var regard := _direction(_tangage)
	var touche := _lancer(ici, regard, distance)
	if not touche.is_empty():
		distance = touche["distance"]
	_pivot = ici + regard * distance
	_recul = distance * zoom()
	_origine = _pivot - regard * _recul
	_cran_ancre = _cran
	_placer()


static func _borner(tangage: float) -> float:
	return clampf(tangage, deg_to_rad(-TANGAGE_MAX), deg_to_rad(TANGAGE_MAX))


func _direction(tangage: float) -> Vector3:
	return Basis.from_euler(Vector3(tangage, _lacet, 0.0)) * Vector3.FORWARD


# Place la visée selon le regard et le zoom, puis relève ce qu'elle touche.
func _placer() -> void:
	var grossi := zoom()
	var tangage := _tangage
	var distance: float
	if _cran >= 0.0:
		vise = _lancer(_origine, _direction(tangage), 0.0)
		distance = DISTANCE_CIEL if vise.is_empty() else vise["distance"]
		var cible := _origine + _direction(tangage) * distance
		var limite := _zoom_de_l_angle()
		_angle = rad_to_deg(2.0 * atan(tan(deg_to_rad(_fov) / 2.0) / minf(grossi, limite)))
		if grossi > limite:
			distance = maxf(distance * limite / grossi, minf(DISTANCE_MIN, distance))
			_pose.origin = cible - _direction(tangage) * distance
		else:
			_pose.origin = _origine
	else:
		distance = _recul / grossi
		tangage = _tangage_recule(distance)
		_angle = _fov
		_pose.origin = _pivot - _direction(tangage) * distance
	_pose.basis = Basis.from_euler(Vector3(tangage, _lacet, 0.0))
	camera.near = clampf(distance * 0.05, 0.001, 0.05) if _cran >= 0.0 \
		else clampf(distance * 0.002, 0.05, 50.0)
	camera.far = distance + PORTEE + DISTANCE_CIEL
	if _cran < 0.0:
		vise = _lancer(_pose.origin, _direction(tangage), distance)
	joueur.knight.visible = _avant["chevalier"] \
		and _pose.origin.distance_to(joueur.global_position) > 4.0
	_cadrer()
	_ecrire_le_bandeau()


# Les ennemis existent aussi là où l'on regarde (bulle_ennemis.gd).
func _montrer_les_ennemis() -> void:
	var bulle := get_parent().get_node_or_null("BulleEnnemis")
	if bulle != null:
		bulle.montrer_autour(vise.get("position", joueur.global_position))
	for ennemi: Node in get_tree().get_nodes_in_group("ennemis"):
		if not _avant["ennemis"].has(ennemi.get_instance_id()):
			_avant["ennemis"][ennemi.get_instance_id()] = true
			_montrer_en_detail(ennemi)


# La caméra, quelque part entre celle du jeu et la visée : elle part et arrive en
# douceur.
func _cadrer() -> void:
	if _part == 1.0:
		camera.global_transform = _pose
		camera.fov = _angle
		return
	var part := smoothstep(0.0, 1.0, _part)
	camera.global_transform = _jeu.get_global_transform_interpolated().interpolate_with(_pose, part)
	camera.fov = _jeu.fov * pow(_angle / _jeu.fov, part)


# En reculant, la vue s'élève jusqu'à « plongee_degres » ; plus vite si le terrain
# passerait devant.
func _tangage_recule(distance: float) -> float:
	var part := smoothstep(0.0, 1.0, (_cran_ancre - _cran) / float(reglages["crans_de_plongee"]))
	var tangage := lerpf(_tangage, minf(_tangage, -deg_to_rad(reglages["plongee_degres"])), part)
	if part == 0.0:
		return tangage
	var espace := joueur.get_world_3d().direct_space_state
	for essai in 10:
		var vers := -_direction(tangage)
		var rayon := PhysicsRayQueryParameters3D.create(_pivot + vers * minf(0.05, distance),
			_pivot + vers * minf(distance, PORTEE), Calques.SOL)
		if espace.intersect_ray(rayon).is_empty():
			break
		tangage = lerpf(tangage, deg_to_rad(-TANGAGE_MAX), 0.25)
	return tangage


# --- Ce que touche le regard --------------------------------------------------

# Le plus proche d'un corps physique et d'un dessin : feuillages, rochers des
# collines et eau n'ont pas de corps. [param distance] : où l'on s'attend à toucher
# (de très haut, le rayon ne part pas de la caméra, trop loin pour être exact).
func _lancer(depuis: Vector3, regard: Vector3, distance: float) -> Dictionary:
	var avance := maxf(distance - PORTEE, 0.0)
	depuis += regard * avance
	var rayon := PhysicsRayQueryParameters3D.create(depuis, depuis + regard * PORTEE * 2.0,
		VISIBLES, _exclus)
	var corps := joueur.get_world_3d().direct_space_state.intersect_ray(rayon)
	var touche := {}
	if not corps.is_empty():
		touche = {"position": corps.position, "distance": depuis.distance_to(corps.position),
			"noeud": corps.collider, "indice": -1, "pied": corps.position}
	var dessin := _dessin_touche(depuis, regard, touche.get("distance", INF))
	if not dessin.is_empty():
		touche = dessin
	if touche.is_empty():
		return {}
	touche["distance"] += avance
	touche.merge(_nommer(touche["noeud"], touche["indice"], touche["pied"]))
	return touche


# Relève une fois tout ce qui se voit, avec une sphère autour de chacun. En fenêtre,
# RenderingServer.instances_cull_ray ferait ce tri, mais il ne rend rien en
# --headless (les tests) et ne dit pas quel arbre d'un paquet est touché.
func _relever_le_decor(carte: Node) -> void:
	_decor.clear()
	_centres.clear()
	_rayons.clear()
	_arbre_suivant = 0
	_a_relever = carte.find_children("*", "MultiMeshInstance3D", true, false) \
		+ carte.find_children("*", "MeshInstance3D", true, false)
	# Vue de haut : la caméra tourne autour du point visé dès l'ouverture, il le faut juste.
	_poursuivre_le_releve(_cran < 0.0)


# Un peu par image (« releve_ms_par_image ») : la carte entière d'un coup arrêtait l'image à
# chaque ouverture. En attendant, le point rouge connaît déjà tout ce qui a un corps.
func _poursuivre_le_releve(tout := false) -> void:
	var fin := Time.get_ticks_usec() + int(float(reglages["releve_ms_par_image"]) * 1000.0)
	while not _a_relever.is_empty() and (tout or Time.get_ticks_usec() < fin):
		if _relever_un_noeud(_a_relever[-1], INF if tout else float(fin)):
			_a_relever.pop_back()
			_arbre_suivant = 0


# Faux : un paquet d'arbres pas fini à l'heure dite, à reprendre à l'arbre suivant.
func _relever_un_noeud(noeud: Variant, fin: float) -> bool:
	if not is_instance_valid(noeud):
		return true  # parti entre deux images
	if noeud is MeshInstance3D:
		if noeud.mesh != null and noeud.skin == null and not _a_part(noeud, get_parent()):
			_relever(noeud, -1, noeud.mesh, noeud.global_transform)
		return true
	var paquet := noeud as MultiMeshInstance3D
	if paquet.multimesh == null or paquet.multimesh.mesh == null \
			or paquet.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY \
			or paquet.is_in_group(Dome.PAS_UN_OBSTACLE):
		return true
	# Vide en --headless pour un paquet fabriqué en jeu (les îles).
	var tampon := paquet.multimesh.buffer
	var instances := paquet.multimesh.instance_count
	if tampon.is_empty():
		return true
	while _arbre_suivant < instances:
		_relever(paquet, _arbre_suivant, paquet.multimesh.mesh,
			paquet.global_transform * Arbres.lire_dans(tampon, instances, _arbre_suivant))
		_arbre_suivant += 1
		if _arbre_suivant % 32 == 0 and Time.get_ticks_usec() >= fin:
			return _arbre_suivant >= instances
	return true


# Le sol a une collision identique à son dessin ; les personnages ont leur corps. On
# regarde à travers le dôme.
func _a_part(noeud: Node, carte: Node) -> bool:
	while noeud != null and noeud != carte:
		if noeud is CharacterBody3D or noeud is Skeleton3D or noeud.is_in_group(Dome.PAS_UN_OBSTACLE) \
				or noeud is CollisionObject3D and noeud.collision_layer & Calques.SOL != 0:
			return true
		noeud = noeud.get_parent()
	return false


func _relever(noeud: Node3D, indice: int, maillage: Mesh, repere: Transform3D) -> void:
	if absf(repere.basis.determinant()) < 1.0e-9:
		return  # un arbre coupé (arbres.gd)
	var boite := repere * maillage.get_aabb()
	_decor.append({"noeud": noeud, "indice": indice, "maillage": maillage, "repere": repere})
	_centres.append(boite.get_center())
	_rayons.append(boite.size.length() / 2.0)


func _dessin_touche(depuis: Vector3, regard: Vector3, distance_max: float) -> Dictionary:
	var trouve := {}
	for i in _centres.size():
		var vers := _centres[i] - depuis
		var le_long := vers.dot(regard)
		var rayon := _rayons[i]
		if le_long < -rayon or le_long - rayon > distance_max \
				or vers.length_squared() - le_long * le_long > rayon * rayon:
			continue
		var element := _decor[i]
		if not is_instance_valid(element["noeud"]) or not element["noeud"].is_visible_in_tree():
			continue
		var repere: Transform3D = element["repere"]
		var retour := repere.affine_inverse()
		var maille: TriangleMesh = element["maillage"].generate_triangle_mesh()
		if maille == null:
			continue
		var choc := maille.intersect_ray(retour * depuis, (retour.basis * regard).normalized())
		if choc.is_empty():
			continue
		var position: Vector3 = repere * (choc["position"] as Vector3)
		var distance := depuis.distance_to(position)
		if distance < distance_max:
			distance_max = distance
			trouve = {"position": position, "distance": distance,
				"noeud": element["noeud"], "indice": element["indice"], "pied": repere.origin}
	return trouve


# Le nom lisible et le chemin dans la carte du nœud touché.
func _nommer(touche: Node, indice: int, pied: Vector3) -> Dictionary:
	var carte := get_parent()
	if indice >= 0:
		# Dessiné par nature.gd à la place d'un objet de la carte : c'est lui qu'on nomme.
		if touche.get_parent().has_method("objet_de_la_carte"):
			var objet: Array = touche.get_parent().objet_de_la_carte(pied)
			if not objet.is_empty():
				return _nommer(objet[0], objet[1], pied)
		# Un arbre d'un paquet : le corps de son tronc, s'il en a un, a un nom à lui.
		for voisin in touche.get_parent().get_children():
			if voisin is StaticBody3D and Vector2(voisin.global_position.x - pied.x,
					voisin.global_position.z - pied.z).length() < 0.05:
				return _nommer(voisin, -1, pied)
	# Un maillage d'un modèle importé : le nœud utile est celui posé dans la scène.
	var noeud := touche
	var parent := touche
	while parent != null and parent != carte:
		if parent.scene_file_path.get_extension() in ["glb", "gltf"]:
			noeud = parent
		parent = parent.get_parent()
	while noeud != null and noeud != carte:
		if noeud.has_method("est_vivant") and noeud.get("personnage") is Personnage:
			return {"nom": noeud.personnage.obtenir_nom(), "chemin": _chemin(noeud, -1)}
		if "id_pnj" in noeud:
			return {"nom": Catalogue.obtenir_pnj(noeud.id_pnj).get("nom", "personnage"),
				"chemin": _chemin(noeud, -1)}
		for motif: Array in reglages["noms"]:
			if String(noeud.name).contains(motif[0]):
				return {"nom": motif[1], "chemin": _chemin(noeud, indice if noeud == touche else -1)}
		noeud = noeud.get_parent()
	return {"nom": String(touche.name), "chemin": _chemin(touche, indice)}


func _chemin(noeud: Node, indice: int) -> String:
	return String(get_parent().get_path_to(noeud)) + ("[%d]" % indice if indice >= 0 else "")


func _ecrire_le_bandeau() -> void:
	var grossi := zoom()
	var aide := (AIDE_ENVOI if _terminal() != null else "") + AIDE
	var fois := "zoom ×%s" % (str(roundi(grossi)) if grossi >= 10.0 else String.num(grossi, 2 if grossi >= 0.1 else 5))
	if vise.is_empty():
		_texte.text = "ciel   ·   %s\n%s" % [fois, aide]
		return
	var p: Vector3 = vise["position"]
	_texte.text = "x %.2f   y %.2f   z %.2f   ·   %.1f m   ·   %s (%s)   ·   %s\n%s" % [
		p.x, p.y, p.z, _oeil().distance_to(p), vise["nom"], String(vise["chemin"]).get_file(), fois, aide]

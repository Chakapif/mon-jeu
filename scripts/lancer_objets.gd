extends Node3D
## =============================================================================
## lancer_objets.gd — Lancer un objet du sac : bombes, fiole, aimant
## =============================================================================
## Créé par main.gd si le système « objets_a_lancer » est actif. L'objet vient de
## la barre d'objets (Alt + 1 à 6) ou d'un clic droit dans le sac :
##   - touche gardée : l'arc et le rond d'arrivée suivent la souris, et l'objet
##     part au relâchement ;
##   - appui bref, ou clic : il part vers la cible, sinon droit devant.
## Le héros peut courir, sauter et incanter en même temps.
##
## Ici on décide ; objet_lance.gd vole, effet_objet.gd agit, effets_objets.gd et
## apercu_lancer.gd montrent (effets réalistes : dossier effets_lances/).
## Réglages : data/objets_a_lancer.json.

const ObjetLance := preload("res://scripts/objet_lance.gd")
const EffetObjet := preload("res://scripts/effet_objet.gd")
const EffetsObjets := preload("res://scripts/effets_objets.gd")
const ApercuLancer := preload("res://scripts/apercu_lancer.gd")
const Projectile := preload("res://scripts/projectile.gd")
const Calques := preload("res://scripts/calques.gd")
const SYSTEME := "objets_a_lancer"
const CHEMIN := "res://scripts/bdd/data/objets_a_lancer.json"
const EFFETS_LANCES := "res://scripts/effets_lances/effets_lances.gd"
const VUE := 200.0        # mètres que voit la souris
const TROP_PRES := 1.5    # une cible qui fonce sur le héros : jamais dans son dos
const DIT := "viser_explique"  # dans le « compte » de la sauvegarde : combien de fois on l'a dit

signal lance(cle: String)
## L'objet est arrivé. [param touches] : [nœud, dégâts, distance].
signal arrive_sur(cle: String, point: Vector3, touches: Array)

static var _reglages := {}

var _lanceur: Node3D
var _combat: Node
var _donnees: Node   # l'autoload Joueur
var _dire: Callable  # montre un message au joueur
var _apercu: ApercuLancer
var _touche := -1    # case de la barre dont la touche est enfoncée, -1 sinon
var _vise := ""      # objet dont on garde la touche
var _depuis := 0.0
var _souris := Vector2.INF
var _prets: Array = []  # modèles et effets déjà lus : le premier lancer ne saccade pas


static func reglages() -> Dictionary:
	if _reglages.is_empty():
		_reglages = JSON.parse_string(FileAccess.get_file_as_string(CHEMIN))
	return _reglages


## La touche réglée pour cette case de la barre d'objets (0 : la première) : « Alt + 1 ».
static func touche(case_barre: int) -> String:
	for evenement in InputMap.action_get_events("objet_%d" % (case_barre + 1)):
		if evenement is InputEventKey:
			var morceaux: PackedStringArray = []
			for avec: Array in [[evenement.ctrl_pressed, "Ctrl"], [evenement.alt_pressed, "Alt"], [evenement.shift_pressed, "Maj"]]:
				if avec[0]:
					morceaux.append(avec[1])
			morceaux.append(OS.get_keycode_string(evenement.physical_keycode if evenement.physical_keycode != KEY_NONE else evenement.keycode))
			return " + ".join(morceaux)
	return "sa touche"


static func comment_viser(case_barre: int) -> String:
	return "Maintiens %s pour viser" % touche(case_barre)


## Le champ « lancer » de l'objet, {} s'il ne se lance pas sur cette carte.
static func fiche(cle: String) -> Dictionary:
	return Catalogue.obtenir_objet(cle).get("lancer", {}) if Catalogue.systeme_actif(SYSTEME) else {}


func configurer(lanceur: Node3D, hud: CanvasLayer, dire: Callable) -> void:
	name = "LancerObjets"
	_lanceur = lanceur
	_combat = lanceur.get_node("CombatJoueur")
	_donnees = get_node("/root/Joueur")
	_dire = dire
	_apercu = ApercuLancer.new()
	add_child(_apercu)
	hud.objet_utilise.connect(utiliser)
	for objet in Catalogue.lister_objets():
		for chemin: String in [objet["modele"], objet["lancer"].get("effet_visuel", "")]:
			if not objet["lancer"].is_empty() and chemin != "":
				_prets.append(load(chemin))
	_prets.append(load(EffetsObjets.FUMEE))
	# Chargé seulement ici : une carte sans « beaux_sorts » ne lit aucune de ses images.
	var beaux := get_tree().get_first_node_in_group("beaux_sorts")
	if beaux != null:
		add_child((load(EFFETS_LANCES) as GDScript).new(beaux))


# Avant l'interface : hud.gd n'annonce que l'objet, pas la touche ni son
# relâchement.
func _input(evenement: InputEvent) -> void:
	if evenement is InputEventMouse:
		_souris = evenement.position
		return
	if not evenement is InputEventKey or evenement.echo:
		return
	for i in _donnees.barre_objets.size():
		var action := "objet_%d" % (i + 1)
		if evenement.is_action_pressed(action):
			_touche = i
		elif i == _touche and evenement.is_action_released(action):
			_touche = -1
			_lacher(i)


## Appelé par la barre et le sac. Ce qui ne se lance pas est ignoré.
func utiliser(cle: String) -> void:
	if fiche(cle).is_empty() or not _donnees.inventaire.possede(cle):
		return
	if _donnees.attente_objet > 0.0:
		_dire.call("Prochain lancer dans %d s" % ceili(_donnees.attente_objet))
	elif _combat.mains_libres():
		if _touche >= 0 and _donnees.barre_objets[_touche] == cle:
			_vise = cle
			_depuis = 0.0
		else:
			_vers_la_cible(cle)
			_expliquer(_donnees.barre_objets.find(cle))


func _process(delta: float) -> void:
	if _vise == "":
		return
	if not _combat.mains_libres():
		annuler()
		return
	_depuis += delta
	if _depuis >= float(reglages()["appui_long_s"]):
		_apercu.montrer(_chemin(_but_de_la_souris()), fiche(_vise)["rayon"])


func _lacher(case_barre: int) -> void:
	var cle := _vise
	var visait := _depuis >= float(reglages()["appui_long_s"])
	annuler()
	if cle == "" or not _combat.mains_libres():
		return
	if visait:
		get_node("/root/Sauvegarde").compte[DIT] = int(reglages()["viser_dit_fois"])  # il sait
		_lancer(cle, _chemin(_but_de_la_souris()))
	else:
		_vers_la_cible(cle)
		_expliquer(case_barre)


# Rien à l'écran ne dit qu'on peut viser : on le dit les premières fois qu'un objet de la barre part
# sans être visé. Ensuite, l'info-bulle de sa case suffit. Qui a déjà visé n'en a pas besoin.
func _expliquer(case_barre: int) -> void:
	var compte: Dictionary = get_node("/root/Sauvegarde").compte
	var fois := int(compte.get(DIT, 0))
	if case_barre < 0 or fois >= int(reglages()["viser_dit_fois"]):
		return
	compte[DIT] = fois + 1
	_dire.call(comment_viser(case_barre))
	get_node("/root/Debug").noter("objets", "expliqué comment viser, fois n° %d" % (fois + 1))


## Rien ne part, rien n'est dépensé.
func annuler() -> void:
	_vise = ""
	_apercu.cacher()


# En pause ou hors de la fenêtre, le relâchement ne nous parvient pas.
func _notification(quoi: int) -> void:
	if quoi in [NOTIFICATION_PAUSED, NOTIFICATION_WM_WINDOW_FOCUS_OUT] and _apercu != null:
		_touche = -1
		annuler()


func _depart() -> Vector3:
	return _lanceur.global_position + Vector3.UP * float(reglages()["hauteur_depart"])


func _chemin(but: Vector3, arret := false) -> PackedVector3Array:
	return ObjetLance.calculer(_lanceur.get_parent(), _depart(), but, reglages(), arret)


# Vers la cible, là où elle sera à l'arrivée ; sans cible, devant le héros.
func _vers_la_cible(cle: String) -> void:
	var cible: Node3D = _lanceur.get_node("Ciblage").cible_actuelle()
	var ici := _lanceur.global_position
	if cible == null:
		_lancer(cle, _chemin(ici + _lanceur.devant() * float(reglages()["sans_cible"])))
		return
	var ecart := cible.global_position - ici
	ecart.y = 0.0
	if ecart.length() > float(reglages()["portee"]):
		_dire.call("Trop loin")
		return
	var vol := maxf(ecart.length() / float(reglages()["vitesse"]), reglages()["duree_min_s"])
	var course: Vector3 = cible.velocity if cible is CharacterBody3D else Vector3.ZERO
	var but := cible.global_position + Vector3(course.x, 0.0, course.z) * vol
	if (but - ici).dot(ecart.normalized()) < TROP_PRES:
		but = ici + ecart.normalized() * minf(TROP_PRES, ecart.length())
		but.y = cible.global_position.y
	_lancer(cle, _chemin(but + Vector3.UP * ObjetLance.RETRAIT, true))


# Le sol ou le mur sous la souris, jamais plus loin que la portée. Ni les ennemis
# (le rond sauterait de l'un à l'autre), ni les arbres (la caméra les traverse).
func _but_de_la_souris() -> Vector3:
	var ecran := get_viewport().get_visible_rect().size
	var point := _souris
	if point == Vector2.INF or Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		point = ecran / 2.0
	var camera := get_viewport().get_camera_3d()
	var oeil := camera.project_ray_origin(point)
	var loin := oeil + camera.project_ray_normal(point) * VUE
	var requete := PhysicsRayQueryParameters3D.create(oeil, loin, Calques.DECOR, [_lanceur.get_rid()])
	var vu := get_world_3d().direct_space_state.intersect_ray(requete)
	var but: Vector3 = vu.get("position", loin)
	var ici := _lanceur.global_position
	var ecart := Vector3(but.x - ici.x, 0.0, but.z - ici.z)
	var portee := float(reglages()["portee"])
	if ecart.length() <= portee:
		return but
	return ici + ecart.normalized() * portee


func _lancer(cle: String, chemin: PackedVector3Array) -> void:
	if not _donnees.inventaire.retirer(cle):
		return
	_donnees.attente_objet = 0.0 if _combat.sans_recharge else float(reglages()["recharge_s"])
	_combat.geste_de_lancer(chemin[-1] - chemin[0], reglages()["geste_s"])
	get_node("/root/Sons").jouer("lancer_objet")
	var objet := Catalogue.obtenir_objet(cle)
	var lancer: Dictionary = objet["lancer"]
	var vol := ObjetLance.new()
	vol.chemin = chemin
	vol.son = cle
	vol.chemin_modele = objet["modele"]
	vol.couleur = Color(str(lancer["couleur"]))
	vol.effet = lancer["effet"]
	# Les dégâts sont ceux du moment du lancer.
	vol.arrive.connect(_sur_arrivee.bind(cle, EffetObjet.degats(_donnees.personnage, lancer), chemin[0]))
	_lanceur.get_parent().add_child(vol)
	lance.emit(cle)
	get_tree().call_group(&"retour_sur", &"sur_une_attaque", "objet lancé : %s" % cle)  # sa protection de retour tombe
	get_node("/root/Sauvegarde").demander_sauvegarde()


func _sur_arrivee(point: Vector3, cle: String, coup: int, depuis: Vector3) -> void:
	var lancer: Dictionary = Catalogue.obtenir_objet(cle)["lancer"]
	var monde: Node3D = _lanceur.get_parent()
	EffetsObjets.montrer(monde, lancer, point, reglages()["effets_max"])
	get_node("/root/Debug").annoncer_coup(cle)
	var touches := EffetObjet.appliquer(monde, lancer, coup, point, depuis)
	Projectile.journaliser(get_tree(), cle, null, touches)
	arrive_sur.emit(cle, point, touches)

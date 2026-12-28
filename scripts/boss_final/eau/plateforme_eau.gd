extends PlateformeElement
## =============================================================================
## plateforme_eau.gd — Le Kraken, dans sa boule d'eau
## =============================================================================
## Un combat d'observation : on conduit dans un circuit de courants, et il faut
## garder un œil sur tout, les courants, les deux oursins et la gueule.
##   - Deux oursins tournent autour de lui, face à face (oursins_en_orbite.gd). Un
##     dash dans le dos de l'un d'eux l'envoie dans la gueule. Un par tour au plus.
##   - Un seul courant mène derrière un oursin ; un autre mène à la gueule.
##   - Gueule ouverte, il aspire. Ralentir ou lancer un sort fait glisser vers elle ;
##     un dash en fait sortir ; avalé, l'esprit de l'eau nous ramène.
##   - Des obstacles à parer ou à dasher (obstacles.gd).
## Trois phases, trois oursins chacune :
##   0. TENTACULES : elles balaient, attrapent, et dévient les courants ;
##   1. ENCRE : le même circuit, 5 s pour se repérer, puis le noir : de mémoire ;
##   2. TOURBILLON : un entonnoir, il aspire sans arrêt. Pousser un oursin fait
##      remonter d'un cran.
## Au troisième oursin tout s'arrête : 11 s de SILENCE pour frapper (l'examen des
## dégâts). Raté : un seul oursin suffit ensuite à rouvrir le silence.
##
## Tous les nombres : data/boss_final/eau.json ; la conduite et les courants se
## règlent dans data/gestes/courant.json, avec l'essai du geste.

signal phase_commencee(phase: int)
signal silence_ouvert
signal oursin_avale

enum Etat { ATTENTE, CONDUITE, SILENCE, VAINCU }

const Reseau := preload("res://scripts/boss_final/eau/reseau_courants.gd")
const Conduite := preload("res://scripts/boss_final/eau/conduite.gd")
const Oursins := preload("res://scripts/boss_final/eau/oursins_en_orbite.gd")
const Obstacles := preload("res://scripts/boss_final/eau/obstacles.gd")
const BouleDEau := preload("res://scripts/boss_final/eau/boule_d_eau.gd")
const Kraken := preload("res://scripts/boss_final/eau/kraken.gd")
const Encre := preload("res://scripts/boss_final/eau/encre.gd")
const Coups := preload("res://scripts/boss_final/eau/coups.gd")
const Autel := preload("res://scripts/boss_final/eau/autel_eau.gd")
const BarreBoss := preload("res://scripts/barre_boss.gd")
const GESTE := "res://scripts/bdd/data/gestes/courant.json"
const TOURBILLON := 2

var fiche: Dictionary
var geste: Dictionary
var etat := Etat.ATTENTE
var phase := 0
## Oursins avalés depuis le début de cette phase, et combien il en faut.
var avales := 0
var voulus := 3
var reseau: Node3D
var oursins: Node3D
var obstacles: Node3D
var kraken: Node3D
var encre: Node3D
var coups: Node3D
var examen: ExamenDegats
var autel: Node3D
var conduites: Node3D
## Le circuit de ce combat, tourné dans un sens ou dans l'autre : tiré une fois au
## départ, il ne change plus. -1 : au hasard.
var miroir := -1
var hasard := RandomNumberGenerator.new()

var _boule: MeshInstance3D
var _barre: CanvasLayer
var _reprise := false
var _suivis := {}         # conduite -> ce qu'on sait d'elle (voir _suivre)
var _meneur: Node3D       # celui qui heurte un oursin en ce moment
var _rouge := 0.0
var _jaune := 0.0
var _crispation := 0.0
var _rates := {}          # erreurs sans prix : combien de fois


func _ready() -> void:
	fiche = ReglagesBossFinal.lire("eau")
	geste = JSON.parse_string(FileAccess.get_file_as_string(GESTE))
	hasard.randomize()
	if miroir < 0:
		miroir = randi() % 2
	_boule = BouleDEau.new(float(fiche["rayon_boule_m"]))
	add_child(_boule)
	_poser_les_courants(fiche["plan"])
	kraken = Kraken.new()
	add_child(kraken)
	kraken.preparer(fiche["kraken"])
	kraken.position = _vecteur(fiche["kraken"]["place"])
	encre = Encre.new()
	add_child(encre)
	encre.preparer(fiche["encre"], _boule.ambiance)
	coups = Coups.new()
	add_child(coups)
	coups.preparer(fiche["coups"])
	coups.touche.connect(_sur_touche)
	coups.lance.connect(kraken.frapper_vers)
	obstacles = Obstacles.new()
	add_child(obstacles)
	obstacles.preparer(fiche["obstacles"], self)
	obstacles.hasard = hasard
	obstacles.passe.connect(func(_joueur: Node3D, sorte: String) -> void:
		_noter("obstacle jaune paré" if sorte == "jaune" else "obstacle rouge traversé"))
	obstacles.cogne.connect(_sur_obstacle)
	conduites = Node3D.new()
	conduites.name = "Conduites"
	add_child(conduites)
	examen = ExamenDegats.new()
	add_child(examen)
	examen.fini.connect(_sur_examen_fini)
	examen.seuil_atteint.connect(examen.fermer)
	var depart: Dictionary = fiche["depart"]
	var devant: Vector3 = reseau.tangente(int(depart["branche"]), depart["distance_m"])
	get_node(ARRIVEE).transform = Transform3D(Basis.looking_at(Vector3(devant.x, 0.0, devant.z)),
		reseau.point(int(depart["branche"]), depart["distance_m"]))


func _exit_tree() -> void:
	arreter()


func demarrer(les_joueurs: Array, les_acquis: Array) -> void:
	super(les_joueurs, les_acquis)
	# Touché : la bulle éclate, le vent en refait une. Même durée que l'étourdi.
	punitions.regler("air", "tentacule", {"etourdi_s": 2.0})
	punitions.regler("air", "etreinte", {"etourdi_s": 2.0})
	var vie: Dictionary = fiche["vie"]
	var seuil := ExamenDegats.seuil_pour(self, float(fiche["silence"]["a_frapper_s"]))
	var points_de_vie := roundi(3.0 * seuil / float(vie["part_du_joueur"]))
	kraken.reveiller(points_de_vie, get_node("/root/Joueur").personnage.obtenir_niveau())
	kraken.cible.mort.connect(_sur_mort)
	_barre = BarreBoss.new()
	add_child(_barre)
	_barre.definir(fiche["kraken"]["nom"], points_de_vie)
	_barre.visible = true
	kraken.cible.personnage.pv_change.connect(func(pv: int, _max: int) -> void: _barre.actualiser(pv))
	punitions.commencee.connect(func(_joueur: Node3D, esprit: String, erreur: String, majeure: bool) -> void:
		_noter("%s punition, %s/%s" % ["grosse" if majeure else "petite", esprit, erreur]))
	coups.pare.connect(func(_joueur: Node3D) -> void: _noter("étreinte parée"))
	for joueur in joueurs:
		_embarquer(joueur)
	_commencer_phase()


func arreter() -> void:
	if not en_cours:
		return
	super()
	examen.annuler()
	coups.tout_effacer()
	obstacles.tout_effacer()
	for conduite in _suivis.keys():
		_debarquer(conduite)
	if is_instance_valid(_barre):
		_barre.visible = false
	if kraken.cible != null:
		kraken.cible.touchable = false


# --- Les joueurs --------------------------------------------------------------

func _embarquer(joueur: Node3D) -> void:
	var conduite := Conduite.new()
	conduites.add_child(conduite)
	# "chute" et "porte" : secondes restantes ; "vue" : dernière branche où l'on a
	# choisi de dévier ou non ; "traine" : temps passé hors de tout courant.
	_suivis[conduite] = {"ambiance": _camera(joueur).environment, "chute": -1.0, "porte": -1.0,
		"duree": 1.0, "de": Vector3.ZERO, "vers": [0, 0.0], "vue": -1, "carrefours": 0, "traine": 0.0}
	var reglages: Dictionary = geste["conduite"].merged(fiche["conduite"], true)
	reglages["penche_deg"] = fiche["aspiration"]["penche_deg"]
	reglages["recul_aspire_m"] = fiche["aspiration"]["recul_camera_m"]
	conduite.prendre(joueur, reseau, reglages)
	conduite.ejecte.connect(_sur_ejection.bind(conduite))
	joueur.get_node("CombatJoueur").capacite_lancee.connect(_sur_capacite.bind(conduite))
	_camera(joueur).environment = _boule.ambiance


func _debarquer(conduite: Node3D) -> void:
	var joueur = conduite.joueur
	if is_instance_valid(joueur) and joueur.is_inside_tree():
		joueur.get_node("CombatJoueur").capacite_lancee.disconnect(_sur_capacite)
		_camera(joueur).environment = _suivis[conduite]["ambiance"]
	conduite.rendre()
	_suivis.erase(conduite)
	conduite.queue_free()


func _camera(joueur: Node3D) -> Camera3D:
	return joueur.get_node("CameraPivot/PitchPivot/SpringArm3D/Camera3D")


## Vrai si ce joueur conduit : ni en train de tomber, ni porté.
func conduit(conduite: Node3D) -> bool:
	return _suivis[conduite]["chute"] < 0.0 and _suivis[conduite]["porte"] < 0.0


# La foudre éclaire toute la boule. Un dash arrache à la gueule.
func _sur_capacite(capacite: Dictionary, conduite: Node3D) -> void:
	if capacite.get("id", "") == "foudre":
		encre.eclairer(float(fiche["encre"]["eclair_s"]))
	if capacite.get("effet", "") == "dash" and etat == Etat.CONDUITE and conduit(conduite):
		_echapper(conduite)


func _mener(conduite: Node3D, delta: float) -> void:
	var joueur = conduite.joueur
	if not is_instance_valid(joueur) or not joueur.get_node("CombatJoueur").est_vivant():
		_debarquer(conduite)
		return
	var suivi: Dictionary = _suivis[conduite]
	if suivi["chute"] >= 0.0:
		joueur.velocity.y -= joueur.gravite * delta
		joueur.move_and_slide()
		suivi["chute"] -= delta
		if suivi["chute"] < 0.0:
			conduite.montrer_bulle(true)
			_camera(joueur).environment = _boule.ambiance
			_ramener(conduite, float(fiche["chute"]["remonte_s"]))
		return
	if suivi["porte"] >= 0.0:
		_avancer_le_porte(conduite, suivi, delta)
		return
	_aspirer(conduite, delta)
	conduite.avancer(delta)
	if etat != Etat.CONDUITE:
		return
	_meneur = conduite
	oursins.heurter(conduite)
	suivi["traine"] = suivi["traine"] + delta if conduite.branche < 0 else 0.0
	_choisir_une_deviation(conduite, suivi)
	if _dans_la_gueule(conduite):
		_punir_et_sortir(conduite, "avale")


# --- L'aspiration -------------------------------------------------------------

## Mètres par seconde vers la gueule, sur ce joueur, en ce moment.
func force_d_aspiration(conduite: Node3D) -> float:
	if etat != Etat.CONDUITE or not kraken.gueule_ouverte or conduite.fonce():
		return 0.0
	var reglage: Dictionary = fiche["aspiration"]
	var force := float(fiche["phases"][phase]["aspiration"])
	if phase == TOURBILLON:
		force *= 1.0 + float(reglage["plus_par_oursin"]) * avales
	if conduite.branche >= 0 and not conduite.joueur.get_node("CombatJoueur").incante():
		force *= lerpf(1.0, float(reglage["dans_un_courant"]), conduite.part_d_allure())
	return force


# Il monte et retombe en douceur : on se sent pris, puis lâché.
func _aspirer(conduite: Node3D, delta: float) -> void:
	var pleine := float(fiche["phases"][phase]["aspiration"])
	var force := force_d_aspiration(conduite)
	var vers: Vector3 = (kraken.gueule() - conduite.joueur.global_position).normalized() * force
	var pas := delta / float(fiche["aspiration"]["monte_en_s"])
	conduite.aspiration = conduite.aspiration.move_toward(vers, 2.0 * maxf(pleine, force) * pas)
	conduite.tire = move_toward(conduite.tire, clampf(force / pleine, 0.0, 1.0), pas)


# Vers la gueule, ou hors de tout courant pendant qu'il aspire : le dash remonte dans
# le courant qui s'en éloigne.
func _echapper(conduite: Node3D) -> void:
	var vers := [-1, float(fiche["aspiration"]["sortie_m"])]
	if conduite.branche >= 0:
		if reseau.branches[conduite.branche].sorte != "but":
			return
		vers[0] = _sortie(conduite.branche)
	elif not kraken.gueule_ouverte:
		return
	elif phase == TOURBILLON:
		vers = [_cran_au_dessus(conduite), 2.0]
	else:
		vers = _courant_le_plus_proche(conduite)
	if vers[0] < 0:
		return
	_noter("échappé à la gueule, au dash")
	_porter(conduite, vers[0], vers[1], float(fiche["aspiration"]["echappe_s"]))


# Au carrefour d'où part ce courant, celui qui ne va pas à la gueule.
func _sortie(branche: int) -> int:
	for i: int in reseau.sorties[reseau.branches[branche].de]:
		if reseau.branches[i].sorte != "but":
			return i
	return -1


# [courant, mètres] ; jamais un qui mène à la gueule, ou qui sort de la boule.
func _courant_le_plus_proche(conduite: Node3D) -> Array:
	var ici: Vector3 = reseau.to_local(conduite.joueur.global_position)
	var trouve := [-1, 0.0]
	var pres := INF
	for i in reseau.branches.size():
		if reseau.branches[i].sorte == "but" or reseau.branches[i].est_deviee:
			continue
		var s: float = reseau.branches[i].courbe().get_closest_offset(ici)
		var loin: float = reseau.point(i, s).distance_to(ici)
		if loin < pres:
			pres = loin
			trouve = [i, minf(s + 8.0, reseau.longueur(i) - 1.0)]
	return trouve


# Porté d'un point à un autre par une grosse vague, puis relancé dans un courant.
func _porter(conduite: Node3D, branche: int, distance: float, duree: float) -> void:
	var suivi: Dictionary = _suivis[conduite]
	suivi["de"] = reseau.to_local(conduite.joueur.global_position)
	suivi["vers"] = [branche, distance]
	suivi["duree"] = duree
	suivi["porte"] = duree
	suivi["vue"] = branche
	suivi["traine"] = 0.0


func _avancer_le_porte(conduite: Node3D, suivi: Dictionary, delta: float) -> void:
	suivi["porte"] -= delta
	var but: Vector3 = reseau.point(suivi["vers"][0], suivi["vers"][1])
	var part := smoothstep(0.0, 1.0, 1.0 - maxf(suivi["porte"], 0.0) / float(suivi["duree"]))
	conduite.joueur.velocity = Vector3.ZERO
	conduite.joueur.global_position = reseau.to_global(suivi["de"].lerp(but, part)) \
		+ Vector3.UP * sin(part * PI) * 4.0
	conduite.suivre_le_joueur()
	if suivi["porte"] < 0.0:
		conduite.placer(suivi["vers"][0], suivi["vers"][1])


# Au point de départ de la phase, les uns derrière les autres.
func _ramener(conduite: Node3D, duree: float) -> void:
	var depart: Dictionary = fiche["depart_tourbillon" if phase == TOURBILLON else "depart"]
	_porter(conduite, int(depart["branche"]),
		float(depart["distance_m"]) + 6.0 * conduite.get_index(), duree)


# --- Les erreurs --------------------------------------------------------------

func _sur_touche(joueur: Node3D, coup: String) -> void:
	for conduite in _suivis:
		if conduite.joueur == joueur and conduit(conduite):
			punitions.appliquer(joueur, "air", "etreinte" if coup == "etreinte" else "tentacule")


func _sur_ejection(conduite: Node3D) -> void:
	_punir_et_sortir(conduite, "encre" if phase == 1 else "courant_devie")


# Obstacle heurté : un peu de vie, et surtout de l'allure.
func _sur_obstacle(joueur: Node3D, sorte: String) -> void:
	_noter("obstacle %s heurté" % sorte)
	var combat := joueur.get_node("CombatJoueur")
	combat.stats.blesser(ceili(get_node("/root/Joueur").personnage.pv_max_sans_equipement()
		* float(fiche["choc"]["part_vie"])))
	for conduite in _suivis:
		if conduite.joueur == joueur:
			_ralentir(conduite)


func _ralentir(conduite: Node3D) -> void:
	conduite.cogner(float(fiche["choc"]["allure"]), float(fiche["choc"]["duree_s"]))


# L'erreur de l'eau : on tombe hors de la boule, et l'esprit nous y ramène.
func _punir_et_sortir(conduite: Node3D, erreur: String) -> void:
	if not conduit(conduite):
		return
	punitions.appliquer(conduite.joueur, "eau", erreur)
	if not conduite.joueur.get_node("CombatJoueur").est_vivant():
		return  # pas assez de vie pour payer : l'eau ne le ramène pas
	_suivis[conduite]["chute"] = float(fiche["chute"]["tombe_s"])
	conduite.montrer_bulle(false)
	_camera(conduite.joueur).environment = _suivis[conduite]["ambiance"]
	# Dehors tout de suite : on tombe à côté de la boule, pas dedans.
	var ici: Vector3 = to_local(conduite.joueur.global_position)
	var dehors := Vector3(ici.x, 0.0, ici.z).normalized()
	if dehors == Vector3.ZERO:
		dehors = Vector3.FORWARD
	conduite.joueur.global_position = to_global(dehors * (float(fiche["rayon_boule_m"]) + 6.0))
	conduite.joueur.velocity = dehors * 8.0
	conduite.joueur.reset_physics_interpolation()


## Une ligne dans le journal de partie : « [boss eau] phase 1 : oursin avalé (2 sur 3) ».
func _noter(texte: String) -> void:
	get_node("/root/Debug").noter("boss eau", "phase %d : %s" % [phase + 1, texte])


# Une erreur qui ne coûte que du temps : l'esprit l'explique quand même.
func _dire_sans_prix(erreur: String, trace: String) -> void:
	_noter(trace)
	_rates[erreur] = _rates.get(erreur, 0) + 1
	punitions.voix.dire("eau", erreur, _rates[erreur])


func _dans_la_gueule(conduite: Node3D) -> bool:
	var pres := float(fiche["kraken"]["gueule_m"])
	if conduite.branche >= 0 and reseau.branches[conduite.branche].sorte == "but" \
			and conduite.distance > reseau.longueur(conduite.branche) - pres:
		return true
	return kraken.gueule_ouverte \
		and conduite.joueur.global_position.distance_to(kraken.gueule()) < pres


# --- Le déroulement -----------------------------------------------------------

func _physics_process(delta: float) -> void:
	if not en_cours:
		return
	if etat == Etat.CONDUITE:
		reseau.avancer(delta)
		oursins.avancer(delta)
		_avancer_la_gueule()
		_avancer_les_coups(delta)
		_avancer_l_encre()
		obstacles.avancer(delta, _suivis.keys())
	coups.avancer(delta)
	for conduite in _suivis.keys():
		_mener(conduite, delta)
	_se_taire_si_pret()
	if etat == Etat.SILENCE:
		_se_crisper(delta)
	encre.avancer(delta, reseau, 1.0 if etat == Etat.CONDUITE else 0.2)
	var premier := _premier()
	if premier != null:
		kraken.regarder(premier.joueur.global_position)
		# Une seule barre à la fois : celle du cadre de cible, dès qu'on le vise.
		_barre.visible = etat != Etat.VAINCU \
			and premier.joueur.get_node("Ciblage").cible_actuelle() != kraken.cible


func _premier() -> Node3D:
	return null if _suivis.is_empty() else _suivis.keys()[0]


func _commencer_phase() -> void:
	etat = Etat.CONDUITE
	avales = 0
	voulus = 1 if _reprise else int(fiche["vie"]["oursins_par_phase"])
	var reglage: Dictionary = fiche["phases"][phase]
	if phase == TOURBILLON and not _reprise:
		_ouvrir_le_tourbillon()
	_regler_la_conduite()
	kraken.yeux_allumes = false
	_rouge = 0.0
	_jaune = 0.0
	for conduite in _suivis:
		conduite.courants_en_marche = true
		_ramener(conduite, float(fiche["rebond_s"]))
	if phase == 1:
		encre.noircir(0.0)
		encre.cracher(float(reglage["memoire_s"]), kraken.position, float(fiche["rayon_boule_m"]))
	oursins.tourner(_plan()["oursins"], float(reglage["horloge_s"]))
	_noter("commence" + (", après un silence raté" if _reprise else ""))
	phase_commencee.emit(phase)


func _plan() -> Dictionary:
	return fiche["plan_tourbillon" if phase == TOURBILLON else "plan"]


# Tous de la même couleur : c'est à leur tracé qu'on reconnaît où ils mènent.
func _poser_les_courants(plan: Dictionary) -> void:
	var aspect: Dictionary = geste["courants"].duplicate(true)
	aspect["couleurs"]["but"] = aspect["couleurs"]["courant"]
	reseau = Reseau.new()
	add_child(reseau)
	reseau.construire(_dans_l_autre_sens(plan) if miroir == 1 else plan, aspect, float(fiche["rayon_boule_m"]))
	oursins = Oursins.new()
	add_child(oursins)
	oursins.preparer(reseau, fiche["oursins"])
	oursins.au_but.connect(_sur_oursin_arrive)
	oursins.pousse.connect(_sur_oursin_pousse)
	oursins.cogne.connect(func(_rang: int, conduite: Node3D) -> void:
		_noter("oursin heurté sans dash")
		_ralentir(conduite))


# Le même circuit vu dans un miroir : il tourne dans l'autre sens.
static func _dans_l_autre_sens(plan: Dictionary) -> Dictionary:
	var autre := plan.duplicate(true)
	for carrefour: Dictionary in autre["carrefours"]:
		var angle := float(carrefour["angle"])
		carrefour["sens"] = -float(carrefour.get("sens", angle + 90.0))
		carrefour["angle"] = -angle
	return autre


# Les courants se resserrent en entonnoir autour de lui ; il avale son encre.
func _ouvrir_le_tourbillon() -> void:
	reseau.queue_free()
	oursins.queue_free()
	_poser_les_courants(fiche["plan_tourbillon"])
	for conduite in _suivis:
		conduite.reseau = reseau
		conduite.branche = -1
	encre.noircir(0.0)
	encre.aspirer(_vecteur(fiche["kraken"]["place_tourbillon"]), float(fiche["rayon_boule_m"]))
	kraken.create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS).tween_property(
		kraken, "position", _vecteur(fiche["kraken"]["place_tourbillon"]), 1.5)


func _regler_la_conduite() -> void:
	var reglage: Dictionary = fiche["phases"][phase]
	var plus := 1.0 + float(reglage.get("plus_vite_par_oursin", 0.0)) * avales
	var silence: Dictionary = fiche["silence"]
	for conduite in _suivis:
		conduite.reglages["vitesse_courant"] = float(reglage["vitesse_courant"]) * plus
		for nom in ["vitesse_nage", "freinage", "recul_camera_m", "camera_haut_m"]:
			conduite.reglages[nom] = silence[nom] if etat != Etat.CONDUITE \
				else fiche["conduite"].get(nom, geste["conduite"][nom])
	oursins.allure = plus  # ils gardent leur avance sur le joueur


# Elle suit l'horloge des oursins : les yeux s'allument, puis elle s'ouvre quand ils
# passent devant elle. Celui qui arrive est attendu. Au tourbillon, toujours ouverte.
func _avancer_la_gueule() -> void:
	var temps: Dictionary = fiche["gueule"]
	var demi_tour: float = oursins.tour_s() / oursins.liste.size()
	var depuis := fposmod(oursins.horloge - float(temps["ouvre_apres_s"]), demi_tour)
	var ouverte: bool = phase == TOURBILLON or depuis < float(temps["ouverte_s"]) \
		or kraken.gueule_ouverte and oursins.en_course()
	kraken.yeux_allumes = ouverte or depuis >= demi_tour - float(temps["yeux_s"])
	kraken.ouvrir_gueule(ouverte)


func _avancer_les_coups(delta: float) -> void:
	var reglage: Dictionary = fiche["phases"][phase]
	_rouge += delta
	_jaune += delta
	if float(reglage["rouge_toutes_les_s"]) > 0.0 and _rouge >= float(reglage["rouge_toutes_les_s"]):
		for conduite in _suivis:
			if a_viser(conduite) and obstacles.permis(conduite, "dash", float(fiche["coups"]["annonce_s"])):
				_rouge = 0.0
				coups.balayer(conduite)
	if not coups.jaune_permis() or float(reglage["jaune_toutes_les_s"]) <= 0.0:
		return
	var tour := _jaune >= float(reglage["jaune_toutes_les_s"])
	for conduite in _suivis:
		# Celui qui traîne hors des courants se fait attraper sans attendre.
		if a_viser(conduite) and (tour or _suivis[conduite]["traine"] > float(fiche["traine_s"])) \
				and obstacles.permis(conduite, "blocage", float(fiche["coups"]["annonce_s"])):
			_jaune = 0.0
			_suivis[conduite]["traine"] = 0.0
			coups.etreindre(conduite)


## On ne vise pas quelqu'un qui ne peut rien faire.
func a_viser(conduite: Node3D) -> bool:
	return conduit(conduite) and not punitions.en_cours(conduite.joueur)


# Une tentacule vise un des courants du prochain carrefour, une fois sur N. Jamais le
# trajet des oursins : il reste toujours un bon choix.
func _choisir_une_deviation(conduite: Node3D, suivi: Dictionary) -> void:
	var un_sur := int(fiche["phases"][phase]["un_carrefour_sur"])
	var ici: int = conduite.branche
	if un_sur <= 0 or ici < 0 or ici == suivi["vue"] or not a_viser(conduite) \
			or reseau.longueur(ici) - conduite.distance > float(geste["deviation"]["vue_avant_m"]):
		return
	suivi["vue"] = ici
	var choix: Array = reseau.suivantes(ici).filter(func(i: int) -> bool:
		return reseau.branches[i].sorte != "but" and not trajet_des_oursins(i))
	if choix.is_empty() or reseau.suivantes(ici).size() < 2:
		return
	suivi["carrefours"] += 1
	if suivi["carrefours"] % un_sur == 0:
		reseau.annoncer(choix[hasard.randi() % choix.size()])


## Vrai si les oursins passent par ce courant.
func trajet_des_oursins(branche: int) -> bool:
	return _plan()["oursins"].any(func(etape: Array) -> bool: return int(etape[0]) == branche)


# Le plancton, et les oursins qu'on ne voit que de près.
func _avancer_l_encre() -> void:
	var reglage: Dictionary = fiche["encre"]
	var yeux: Array = []
	for conduite in _suivis:
		if phase == 1:
			encre.suivre(conduite.joueur, float(reglage["trainee_joueur_s"]))
		yeux.append(reseau.to_local(conduite.joueur.global_position))
	oursins.montrer_pres_de(yeux, INF if encre.noir < 0.5 else float(reglage["oursin_visible_a_m"]))


# --- Les oursins --------------------------------------------------------------

func _sur_oursin_pousse(_rang: int) -> void:
	_noter("oursin poussé")
	# Un seul geste, deux effets : il descend vers la gueule, on remonte d'un cran.
	if phase == TOURBILLON and etat == Etat.CONDUITE and _meneur != null:
		_porter(_meneur, _courant_d_avant(_meneur), 2.0, float(fiche["rebond_s"]))


# La descente qui l'a amené là : il devra la refaire, l'autre oursin est donc hors de
# portée avant un tour.
func _courant_d_avant(conduite: Node3D) -> int:
	if conduite.branche >= 0:
		for i in reseau.branches.size():
			if reseau.branches[i].sorte == "descend" and reseau.branches[i].vers == reseau.branches[conduite.branche].de:
				return i
	return _cran_au_dessus(conduite)


# Le courant de l'étage du dessus qui commence le plus près de ce joueur.
func _cran_au_dessus(conduite: Node3D) -> int:
	var ici: Vector3 = reseau.to_local(conduite.joueur.global_position)
	# Au milieu d'une descente, le début de ce courant-là n'est pas l'étage du dessus.
	var niveau := ici.y
	if conduite.branche >= 0:
		niveau = maxf(niveau, reseau.point(conduite.branche, 0.0).y)
	var meilleur := -1
	var note := INF
	for i in reseau.branches.size():
		var depart: Vector3 = reseau.point(i, 0.0)
		if reseau.branches[i].sorte != "descend":
			continue
		# D'abord l'étage : le plus bas de ceux qui sont au-dessus, sinon le plus haut.
		var monte := depart.y - niveau
		var ici_note := (monte if monte > 2.0 else 1000.0 - depart.y) * 100.0 \
			+ Vector2(depart.x - ici.x, depart.z - ici.z).length()
		if ici_note < note:
			note = ici_note
			meilleur = i
	return meilleur


func _sur_oursin_arrive(_rang: int) -> void:
	if etat != Etat.CONDUITE or avales >= voulus:
		return
	if not kraken.gueule_ouverte:
		_dire_sans_prix("oursin_manque", "oursin perdu, gueule fermée")
		return
	avales += 1
	if not _reprise:
		kraken.perdre(float(fiche["vie"]["part_par_oursin"]))
	kraken.avaler()
	_noter("oursin avalé (%d sur %d)" % [avales, voulus])
	oursin_avale.emit()
	_regler_la_conduite()
	_se_taire_si_pret()


# --- Le silence ---------------------------------------------------------------

# Il attend que tout le monde soit là : pas de temps perdu à remonter d'une chute.
func _se_taire_si_pret() -> void:
	if etat == Etat.CONDUITE and avales >= voulus and _suivis.keys().all(conduit):
		_ouvrir_le_silence()


## La vie sous laquelle il ne descend pas pendant le silence de cette phase.
func plancher() -> int:
	return roundi(kraken.cible.personnage.obtenir_pv_max() * (1.0 - (phase + 1) / 3.0))


func _ouvrir_le_silence() -> void:
	etat = Etat.SILENCE
	_crispation = 0.0
	coups.tout_effacer()
	obstacles.tout_effacer()
	for rang in oursins.liste.size():
		oursins.retirer(rang)
	for i in reseau.branches.size():
		reseau.retablir(i)
	for conduite in _suivis:
		conduite.courants_en_marche = false
	_regler_la_conduite()
	encre.noircir(float(fiche["encre"]["noir_silence"]) if phase == 1 else 0.0)
	kraken.ouvrir_gueule(false)
	kraken.se_taire(true)
	kraken.cible.plancher = plancher()
	examen.ouvrir(kraken.cible, float(fiche["silence"]["duree_s"]))
	# Après un silence raté, il ne manque que le reste.
	examen.seuil = maxf(kraken.cible.personnage.obtenir_pv() - plancher(), 1.0)
	silence_ouvert.emit()


func _se_crisper(delta: float) -> void:
	var silence: Dictionary = fiche["silence"]
	_crispation -= delta
	if _crispation > 0.0:
		return
	_crispation = float(silence["crispation_toutes_les_s"])
	for conduite in _suivis:
		if a_viser(conduite) and examen.restant > float(fiche["coups"]["annonce_s"]) \
				and conduite.joueur.global_position.distance_to(kraken.global_position) < 25.0:
			coups.crisper(conduite, float(silence["crispation_m"]))


func _sur_examen_fini(_reussi: bool) -> void:
	# À zéro, c'est sa mort qui décide de la suite (_sur_mort).
	if etat != Etat.SILENCE or kraken.cible.personnage.obtenir_pv() <= 0:
		return
	coups.tout_effacer()
	kraken.se_taire(false)
	kraken.crier()
	_reprise = kraken.cible.personnage.obtenir_pv() > plancher()
	var part := roundi(examen.avance() * 100.0)
	if _reprise:
		_dire_sans_prix("silence_rate", "silence raté, %d %% du seuil" % part)
	else:
		_noter("silence réussi")
		phase += 1
	_commencer_phase()


func _sur_mort() -> void:
	etat = Etat.VAINCU
	_noter("vaincu")
	punitions.voix.dire(element, "vaincu", 1)
	coups.tout_effacer()
	kraken.mourir()
	encre.noircir(0.0)
	_boule.ambiance.ambient_light_energy = 1.4
	_boule.ambiance.fog_density *= 0.3
	_barre.visible = false
	autel = Autel.new()
	autel.couleur = Color(ReglagesBossFinal.lire("ossature")["couleurs"][element])
	autel.position = kraken.position
	autel.touche.connect(func(_joueur: Node3D) -> void:
		_noter("autel touché")
		autel_touche.emit(element))
	add_child(autel)
	autel.ouvrir()
	miniboss_vaincu.emit()


static func _vecteur(liste: Array) -> Vector3:
	return Vector3(liste[0], liste[1], liste[2])

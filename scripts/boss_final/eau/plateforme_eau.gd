extends PlateformeElement
## =============================================================================
## plateforme_eau.gd — Le Kraken, dans sa boule d'eau
## =============================================================================
## Un combat d'observation : on conduit dans un circuit de courants, et il faut
## garder un œil sur tout, les courants, les deux oursins et la gueule.
##   - Deux oursins attendent, de part et d'autre de lui (oursins_a_frapper.gd). On les
##     frappe pour les faire avancer jusque dans sa gueule. Un par tour au plus.
##   - Un seul carrefour envoie l'oursin dans la gueule : celui dont le courant fort y
##     mène. Ce courant emporte aussi le joueur, à lui d'en sortir à temps.
##   - De temps en temps deux tentacules frappent les deux carrefours, et le courant
##     de la gueule passe à l'autre. Rien d'autre ne change les courants.
##   - Gueule ouverte, il aspire. Ralentir ou lancer un sort fait glisser vers elle ;
##     un dash en fait sortir ; avalé, l'esprit de l'eau nous ramène.
##   - Des obstacles à parer ou à dasher (obstacles.gd).
## Trois phases, trois oursins chacune :
##   0. TENTACULES : elles balaient, attrapent, et changent les courants ;
##   1. ENCRE : le même circuit, 5 s pour se repérer, puis le noir : de mémoire. Aucune
##      tentacule ne frappe : le dernier circuit vu est le bon ;
##   2. TOURBILLON : un entonnoir, il aspire sans arrêt. Le coup qui envoie l'oursin
##      dans la gueule fait remonter le joueur.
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
const Oursins := preload("res://scripts/boss_final/eau/oursins_a_frapper.gd")
const Obstacles := preload("res://scripts/boss_final/eau/obstacles.gd")
const BouleDEau := preload("res://scripts/boss_final/eau/boule_d_eau.gd")
const Monde := preload("res://scripts/boss_final/eau/monde_eau.gd")
const Kraken := preload("res://scripts/boss_final/eau/kraken.gd")
const Encre := preload("res://scripts/boss_final/eau/encre.gd")
const Coups := preload("res://scripts/boss_final/eau/coups.gd")
const Autel := preload("res://scripts/boss_final/eau/autel_eau.gd")
const BarreBoss := preload("res://scripts/barre_boss.gd")
const CoupDonne := preload("res://scripts/coup_donne.gd")
const Kill := preload("res://scripts/commande_kill.gd")
const Aide := preload("res://scripts/boss_final/commun/aide.gd")
const CombatsDynamiques := preload("res://scripts/combats_dynamiques.gd")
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

var monde: Monde  # le fond, les rayons : rien que pour l'œil
var _boule: MeshInstance3D
var _barre: CanvasLayer
var _reprise := false
var _depuis_la_phrase := INF  # secondes depuis qu'une phrase s'est écrite à l'écran
var _suivis := {}         # conduite -> ce qu'on sait d'elle (voir _suivre)
var _gestes: Array = []   # coups de mêlée en train de partir (voir _avancer_les_gestes)
var _rouge := 0.0
var _jaune := 0.0
var _bascule := 0.0       # secondes depuis que les courants ont changé
var _gueule := 0.0        # secondes depuis que la gueule s'est ouverte
var _depuis_avale := INF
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
	monde = Monde.new()
	add_child(monde)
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
	coups.preparer(fiche["coups"], kraken)
	coups.touche.connect(_sur_touche)
	coups.bascule.connect(_sur_bascule)
	obstacles = Obstacles.new()
	add_child(obstacles)
	obstacles.preparer(fiche["obstacles"], self)
	obstacles.hasard = hasard
	obstacles.passe.connect(func(joueur: Node3D, sorte: String) -> void:
		_noter("obstacle jaune paré" if sorte == "jaune" else "obstacle rouge traversé")
		if sorte == "jaune":
			punitions.payer_une_part(joueur, float(fiche["choc"]["part_vie"]), "eau/obstacle"))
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
	kraken.reveiller(points_de_vie, ExamenDegats.niveau_du_combat(self))
	kraken.cible.mort.connect(_sur_mort)
	kraken.cible.fin_gagnee = gagner
	_barre = BarreBoss.new()
	add_child(_barre)
	_barre.definir(fiche["kraken"]["nom"], points_de_vie)
	_barre.visible = true
	kraken.cible.personnage.pv_change.connect(func(pv: int, _max: int) -> void: _barre.actualiser(pv))
	punitions.commencee.connect(func(_joueur: Node3D, esprit: String, erreur: String, majeure: bool) -> void:
		_noter("%s punition, %s/%s" % ["grosse" if majeure else "petite", esprit, erreur]))
	coups.pare.connect(func(joueur: Node3D) -> void:
		_noter("étreinte parée")
		punitions.payer_la_parade(joueur, "air", "etreinte"))
	_noter("corps du Kraken : %s" % ("l'ancien modèle" if Kraken.vieux_poulpe().is_empty() else "le vieux poulpe"))
	for joueur in joueurs:
		_embarquer(joueur)
	monde.arriver()
	_commencer_phase()


func arreter() -> void:
	if not en_cours:
		return
	super()
	monde.partir()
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
	# "chute" et "porte" : secondes restantes ; "traine" : temps passé hors de tout courant.
	_suivis[conduite] = {"ambiance": _camera(joueur).environment, "chute": -1.0, "porte": -1.0,
		"duree": 1.0, "de": Vector3.ZERO, "vers": [0, 0.0], "traine": 0.0}
	var reglages: Dictionary = geste["conduite"].merged(fiche["conduite"], true)
	reglages["penche_deg"] = fiche["aspiration"]["penche_deg"]
	reglages["recul_aspire_m"] = fiche["aspiration"]["recul_camera_m"]
	conduite.prendre(joueur, reseau, reglages)
	conduite.ejecte.connect(_sur_ejection.bind(conduite))
	conduite.a_noter.connect(_noter)
	joueur.get_node("CombatJoueur").capacite_lancee.connect(_sur_capacite.bind(conduite))
	_camera(joueur).environment = _boule.ambiance


func _debarquer(conduite: Node3D) -> void:
	var joueur = conduite.joueur
	if is_instance_valid(joueur) and joueur.is_inside_tree():
		joueur.get_node("CombatJoueur").capacite_lancee.disconnect(_sur_capacite)
		_traverser_les_oursins(joueur, false)
		_camera(joueur).environment = _suivis[conduite]["ambiance"]
	conduite.rendre()
	_suivis.erase(conduite)
	conduite.queue_free()


# Un oursin se frappe, il ne se heurte pas : son corps ne retient pas le joueur, qui
# le rattrape à chaque coup (avant, il butait dessus comme sur un mur invisible).
# Les sorts et les clics le trouvent toujours : seul ce joueur passe au travers.
func _traverser_les_oursins(joueur: Node3D, oui: bool) -> void:
	if not is_instance_valid(joueur):
		return
	for e in oursins.elans:
		if oui:
			joueur.add_collision_exception_with(e.cible)
		elif is_instance_valid(e.cible):
			joueur.remove_collision_exception_with(e.cible)
	if oui:
		_noter("les oursins ne retiennent pas %s : %d traversables" % [joueur.name, oursins.elans.size()])


func _camera(joueur: Node3D) -> Camera3D:
	return joueur.get_node("CameraPivot/PitchPivot/SpringArm3D/Camera3D")


## Vrai si ce joueur conduit : ni en train de tomber, ni porté.
func conduit(conduite: Node3D) -> bool:
	return _suivis[conduite]["chute"] < 0.0 and _suivis[conduite]["porte"] < 0.0


# La foudre éclaire toute la boule. Un dash arrache à la gueule.
func _sur_capacite(capacite: Dictionary, conduite: Node3D) -> void:
	if capacite.get("id", "") == "foudre":
		encre.eclairer(float(fiche["encre"]["eclair_s"]))
	if capacite.get("effet", "") == "frappe" and etat == Etat.CONDUITE and not capacite.get("cible_obligatoire", false):
		_gestes.append({"conduite": conduite, "fiche": capacite, "age": 0.0})
	if capacite.get("effet", "") in CombatsDynamiques.ESQUIVES and etat == Etat.CONDUITE and conduit(conduite):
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
	# Le coup automatique ne lance pas un oursin : c'est au joueur de choisir l'instant.
	var seul: Node = joueur.get_node_or_null("CombatJoueur/CoupAutomatique")
	var vise: int = oursins.rang_de(joueur.get_node("Ciblage").cible_actuelle())
	if seul != null and vise >= 0 and oursins.attend(vise):
		seul.engagee = false
	suivi["traine"] = suivi["traine"] + delta if conduite.branche < 0 else 0.0
	_passe_les_oursins(conduite, suivi)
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

# Passé à côté d'un oursin qui l'attendait, sans le frapper : c'est un échec aussi, le
# premier qu'on fait quand on ne sait pas quoi en faire.
func _passe_les_oursins(conduite: Node3D, suivi: Dictionary) -> void:
	var avant: Dictionary = suivi.get("oursins", {})
	var maintenant := {}
	for rang in oursins.liste.size():
		var o = oursins.liste[rang]
		if oursins.elans[rang].etat != Oursins.Etat.ATTEND or o.branche != conduite.branche or not o.noeud.visible:
			continue
		var devant: bool = conduite.distance < o.distance
		var pres: bool = conduite.joueur.global_position.distance_to(o.noeud.global_position) < 12.0
		maintenant[rang] = devant
		if avant.get(rang, false) and not devant and pres:
			_noter("oursin %d passé sans être frappé, courant %d" % [rang, conduite.branche])
			Aide.dire(self, conduite.joueur, "eau/oursin")
	suivi["oursins"] = maintenant


func _sur_touche(joueur: Node3D, coup: String) -> void:
	for conduite in _suivis:
		if conduite.joueur == joueur and conduit(conduite):
			punitions.appliquer(joueur, "air", "etreinte" if coup == "etreinte" else "tentacule", kraken)
			Aide.dire(self, joueur, "eau/etreinte" if coup == "etreinte" else "eau/tentacule")


func _sur_ejection(conduite: Node3D) -> void:
	_punir_et_sortir(conduite, "encre" if phase == 1 else "courant_devie")


# Obstacle heurté : un peu de vie, et surtout de l'allure. Jaune, il étourdit aussi
# (obstacles.gd, par CoupDore).
func _sur_obstacle(joueur: Node3D, sorte: String) -> void:
	_noter("obstacle %s heurté" % sorte)
	Aide.dire(self, joueur, "eau/obstacle_" + sorte)
	var combat := joueur.get_node("CombatJoueur")
	Punitions.annoncer("tourbillon", "obstacle " + sorte)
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
	punitions.appliquer(conduite.joueur, "eau", erreur, kraken)
	if erreur == "avale":
		Aide.dire(self, conduite.joueur, "eau/avale")
	if not conduite.joueur.get_node("CombatJoueur").est_vivant():
		return  # pas assez de vie pour payer : l'eau ne le ramène pas
	_suivis[conduite]["chute"] = float(fiche["chute"]["tombe_s"])
	conduite.dire_porte(false)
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


func _ecrire(quoi: String) -> void:
	var phrases: Dictionary = fiche["phrases"]
	if _depuis_la_phrase >= float(phrases["phrase_entre_s"]):
		_depuis_la_phrase = 0.0
		a_dire.emit(phrases[quoi])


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
	_depuis_la_phrase += delta
	if etat == Etat.CONDUITE:
		reseau.avancer(delta)
		_avancer_les_gestes(delta)
		oursins.avancer(delta)
		_avancer_la_gueule(delta)
		_avancer_la_bascule(delta)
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
	monde.montrer(1.0 - encre.noir)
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
	kraken.allonger(float(reglage.get("portee_m", ReglagesBossFinal.lire("ossature")["tentacules"]["portee_m"])))
	kraken.yeux_allumes = false
	_rouge = 0.0
	_jaune = 0.0
	_bascule = 0.0
	_gueule = 0.0
	_depuis_avale = INF
	for conduite in _suivis:
		conduite.courants_en_marche = true
		_ramener(conduite, float(fiche["rebond_s"]))
	if phase == 1:
		encre.noircir(0.0)
		encre.cracher(float(reglage["memoire_s"]), kraken.position, float(fiche["rayon_boule_m"]))
	oursins.attendre(_plan()["oursins"])
	for conduite in _suivis:
		_traverser_les_oursins(conduite.joueur, true)
	_noter("commence" + (", après un silence raté" if _reprise else ""))
	phase_commencee.emit(phase)


func _plan() -> Dictionary:
	return fiche["plan_tourbillon" if phase == TOURBILLON else "plan"]


# Tous de la même couleur : c'est à leur tracé qu'on reconnaît où ils mènent.
func _poser_les_courants(plan: Dictionary) -> void:
	var aspect: Dictionary = geste["courants"].duplicate(true)
	aspect["couleurs"]["but"] = aspect["couleurs"]["courant"]
	aspect.merge(fiche["courants"], true)
	reseau = Reseau.new()
	add_child(reseau)
	reseau.construire(_dans_l_autre_sens(plan) if miroir == 1 else plan, aspect, float(fiche["rayon_boule_m"]))
	oursins = Oursins.new()
	add_child(oursins)
	oursins.preparer(reseau, fiche["oursins"])
	oursins.au_but.connect(_sur_oursin_arrive)
	oursins.touche.connect(_sur_oursin_touche)
	oursins.engage.connect(_sur_oursin_engage)
	oursins.depasse.connect(func(_rang: int, _conduite: Node3D) -> void:
		_dire_sans_prix("oursin_manque", "oursin dépassé, il retourne à sa place")
		_ecrire("depasse"))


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
	oursins.vitesse_courant = float(reglage["vitesse_courant"]) * plus


# Elle s'ouvre à intervalles réguliers pour aspirer : les yeux s'allument, puis elle
# s'ouvre. Un oursin arrive : toujours ouverte. Au tourbillon aussi.
func _avancer_la_gueule(delta: float) -> void:
	var temps: Dictionary = fiche["gueule"]
	_gueule = fposmod(_gueule + delta, float(temps["toutes_les_s"]))
	var avant := float(temps["toutes_les_s"]) - float(temps["ouverte_s"]) - _gueule
	var ouverte: bool = phase == TOURBILLON or avant <= 0.0 or oursins.arrive()
	kraken.yeux_allumes = ouverte or avant <= float(temps["yeux_s"])
	kraken.ouvrir_gueule(ouverte)


# --- Les courants changent ----------------------------------------------------

func _avancer_la_bascule(delta: float) -> void:
	_bascule += delta
	_depuis_avale += delta
	var toutes := float(fiche["phases"][phase]["bascule_toutes_les_s"])
	if toutes <= 0.0 or _bascule < toutes or not bascule_permise():
		return
	var points := range(reseau.bascules.size()).map(func(rang: int) -> Vector3:
		return reseau.to_global(reseau.point_de_bascule(rang)))
	if coups.basculer(points):
		_bascule = 0.0
		_noter("deux tentacules se lèvent sur les carrefours")


## Il ne change pas les courants sous le nez du joueur : à l'impact, il a passé le carrefour
## depuis « passe_s » (une parade ou l'aspiration peuvent le retarder d'ici là), ou il lui
## reste « repit_s » secondes pour voir et choisir. Ni quand un
## oursin va déjà tout seul dans la gueule, ni pour en offrir deux dans le même tour.
func bascule_permise() -> bool:
	if oursins.en_chemin() or coups.bascule_en_cours() or not _suivis.keys().all(conduit):
		return false
	var annonce := float(fiche["coups"]["annonce_s"])
	if _au_carrefour(annonce - float(fiche["bascule"]["passe_s"]), annonce + float(fiche["bascule"]["repit_s"])):
		return false
	return _depuis_avale + _prochain_avale((reseau.ouverte + 1) % reseau.bascules.size()) >= tour_s()


# Un joueur peut-il arriver à un des deux carrefours entre ces deux instants (secondes d'ici) ?
func _au_carrefour(debut: float, fin: float) -> bool:
	var carrefours: Array = reseau.bascules.map(func(paire: Array) -> int: return reseau.branches[paire[0]].de)
	for conduite in _suivis:
		for route: Array in obstacles.routes(conduite, fin):
			for etape: Array in route:
				if etape[1] > debut and etape[1] < fin and reseau.branches[etape[0]].de in carrefours:
					return true
	return false


## Secondes pour faire le tour du circuit.
func tour_s() -> float:
	return _plan()["tour"].reduce(func(total: float, i: float) -> float:
		return total + reseau.longueur(int(i)), 0.0) / oursins.vitesse_courant


# Au plus tôt, si cette bascule-là menait à la gueule.
func _prochain_avale(ouverte: int) -> float:
	var metres := INF
	for o in oursins.liste:
		if o.branche >= 0:
			metres = minf(metres, reseau.metres_vers_la_gueule(o.branche, o.distance, ouverte))
	return metres / oursins.vitesse_courant


# Pendant l'annonce, une parade ou l'aspiration ont pu retarder le joueur : si le carrefour
# est maintenant juste devant lui, le coup ne change rien, et le Kraken recommencera.
func _sur_bascule() -> void:
	if _au_carrefour(0.0, float(fiche["bascule"]["repit_s"])):
		_bascule = float(fiche["phases"][phase]["bascule_toutes_les_s"])
		_noter("les courants tiennent bon")
		return
	reseau.basculer()
	_noter("les courants changent")


func _avancer_les_coups(delta: float) -> void:
	var reglage: Dictionary = fiche["phases"][phase]
	_rouge += delta
	_jaune += delta
	if float(reglage["rouge_toutes_les_s"]) > 0.0 and _rouge >= float(reglage["rouge_toutes_les_s"]):
		for conduite in _suivis:
			if a_viser(conduite) and obstacles.permis(conduite, "dash", float(fiche["coups"]["annonce_s"])) \
					and coups.balayer(conduite):
				_rouge = 0.0
	if not coups.jaune_permis() or float(reglage["jaune_toutes_les_s"]) <= 0.0:
		return
	var tour := _jaune >= float(reglage["jaune_toutes_les_s"])
	for conduite in _suivis:
		# Celui qui traîne hors des courants se fait attraper sans attendre.
		if a_viser(conduite) and (tour or _suivis[conduite]["traine"] > float(fiche["traine_s"])) \
				and obstacles.permis(conduite, "blocage", float(fiche["coups"]["annonce_s"])) \
				and coups.etreindre(conduite):
			_jaune = 0.0
			_suivis[conduite]["traine"] = 0.0


## On ne vise pas quelqu'un qui ne peut rien faire.
func a_viser(conduite: Node3D) -> bool:
	return conduit(conduite) and not punitions.en_cours(conduite.joueur)


# Le plancton, et les oursins qu'on ne voit que de près.
func _avancer_l_encre() -> void:
	var reglage: Dictionary = fiche["encre"]
	var yeux: Array = []
	var vises: Array = []
	for conduite in _suivis:
		vises.append(conduite.joueur.get_node("CombatJoueur").cible_du_sort())
		if phase == 1:
			encre.suivre(conduite.joueur, float(reglage["trainee_joueur_s"]))
		yeux.append(reseau.to_local(conduite.joueur.global_position))
	oursins.montrer_pres_de(yeux, INF if encre.noir < 0.5 else float(reglage["oursin_visible_a_m"]), vises)


# --- Les oursins --------------------------------------------------------------

# À cette vitesse, un coup d'épée parti trop tôt passerait à côté : il touche dès que
# l'oursin est à portée de lame pendant le geste.
func _avancer_les_gestes(delta: float) -> void:
	for geste: Dictionary in _gestes.duplicate():
		geste["age"] += delta
		var attaque: Dictionary = geste["fiche"]
		var conduite = geste["conduite"]
		if not is_instance_valid(conduite) or not conduit(conduite) \
				or geste["age"] > float(attaque["delai_impact"]) + 0.05 \
				or not conduite.joueur.get_node("CombatJoueur").en_action():
			_gestes.erase(geste)
			continue
		if geste["age"] < float(fiche["oursins"]["lame_apres_s"]):
			continue
		var portee: float = float(attaque["portee"]) + conduite.joueur.get_node("CombatJoueur").allonge
		for elan in oursins.elans:
			var ecart: float = conduite.joueur.global_position.distance_to(elan.cible.global_position)
			if elan.cible.touchable and ecart <= portee + elan.cible.rayon_corps:
				_gestes.erase(geste)
				get_node("/root/Debug").annoncer_coup(attaque["id"])
				var heros: Personnage = get_node("/root/Joueur").personnage
				CoupDonne.porter(elan.cible, heros.degats_de(int(attaque["degats"]),
					conduite.joueur.get_node("CombatJoueur").bonus_degats, heros.caracteristique_de(attaque)))
				break


func _sur_oursin_touche(rang: int, sort: String) -> void:
	var attaque := Catalogue.obtenir_capacite(sort)
	if etat != Etat.CONDUITE:
		return
	var frappeur: Node3D = null
	for conduite in _suivis:
		if frappeur == null or conduite.joueur.get_node("Ciblage").cible_actuelle() == oursins.elans[rang].cible:
			frappeur = conduite
	if frappeur == null:
		return
	if attaque.is_empty():  # le coup automatique n'a pas de fiche : il soutient, sans lancer
		var seul: Node = frappeur.joueur.get_node_or_null("CombatJoueur/CoupAutomatique")
		if seul != null and oursins.soutenir(rang, frappeur, seul.attente()):
			_noter("oursin soutenu au coup automatique : rejoint dans %.1f s, à %.1f m devant" % [
				oursins.elans[rang].duree, oursins.ecart(rang, frappeur)])
		return
	if oursins.attend(rang):
		_noter("oursin lancé, à %s" % attaque["nom"].to_lower())
	else:
		_noter("oursin relancé, à %s, à %.1f m devant" % [attaque["nom"].to_lower(), oursins.ecart(rang, frappeur)])
	oursins.frapper(rang, frappeur, attaque)


# Il va tout seul dans la gueule. Un seul geste, deux effets : dans l'entonnoir, il
# descend et le joueur remonte.
func _sur_oursin_engage(_rang: int, conduite: Node3D) -> void:
	_noter("oursin dans le courant de la gueule")
	if phase == TOURBILLON and etat == Etat.CONDUITE and is_instance_valid(conduite) \
			and conduite in _suivis and conduit(conduite):
		_porter(conduite, _courant_d_avant(conduite), 2.0, float(fiche["rebond_s"]))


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
	avales += 1
	_depuis_avale = 0.0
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
	_gestes.clear()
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


## Le combat finit ici, gagné, où qu'il en soit (/kill). Il se tait d'abord : plus rien
## n'attaque ni n'emporte le joueur.
func gagner() -> void:
	if not en_cours or etat == Etat.VAINCU:
		return
	if etat != Etat.SILENCE:
		_ouvrir_le_silence()
	Kill.achever(kraken.cible)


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

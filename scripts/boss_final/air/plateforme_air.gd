extends PlateformeElement
## =============================================================================
## plateforme_air.gd — La plateforme de l'air : trois îlots, un Griffon
## =============================================================================
## Racine de scenes/boss_final/air/plateforme.tscn. Elle monte le terrain et relie
## les morceaux ; chacun a son script :
##   griffon.gd      ce qu'il attaque et quand     ilot.gd         un îlot
##   serres.gd       celui qui ne bouge pas        courant_air.gd  d'un îlot à l'autre
##   onde.gd         la rafale et ses abris        esprit_vent.gd  remonte celui qui tombe
##   autel_air.gd    la fin
##
## Le sens de chaque îlot : les murs des RUINES arrêtent la rafale, le ROC coince
## le bec au piqué, le NID rend de la mana, mais le Griffon y revient et il faut l'en
## déloger. Tout ce qui tourne à la mi-vie est sous « Manege ».
## Nombres : scripts/bdd/data/boss_final/air.json.

const Autel := preload("res://scripts/boss_final/air/autel_air.gd")
const Coups := preload("res://scripts/boss_final/air/coups.gd")
const Courant := preload("res://scripts/boss_final/air/courant_air.gd")
const EspritVent := preload("res://scripts/boss_final/air/esprit_vent.gd")
const Frappe := preload("res://scripts/boss_final/air/frappe.gd")
const Griffon := preload("res://scripts/boss_final/air/griffon.gd")
const Onde := preload("res://scripts/boss_final/air/onde.gd")
const Ilot := preload("res://scripts/boss_final/air/ilot.gd")
const Monde := preload("res://scripts/boss_final/air/monde_air.gd")
const Serres := preload("res://scripts/boss_final/air/serres.gd")
const DecorTransparent := preload("res://scripts/boss_final/commun/decor_transparent.gd")
## Où l'on est reposé, et où le Griffon s'incline : à côté du centre (autel).
const A_COTE := 3.5

var reglages: Dictionary
var monde: Monde  # les nuages et les sommets : rien que pour l'œil
var manege: Node3D
var ilots := {}       # usage -> Ilot
var courants: Array[Courant] = []
var griffon: Griffon
var serres: Serres
var onde: Onde
var esprit: EspritVent
var autel: Autel
## Degrés par seconde, en ce moment.
var rotation_actuelle := 0.0

var _rotation_voulue := 0.0
var _dernier_ilot := {}   # joueur -> Ilot
var _remonte_depuis := {} # joueur -> secondes
var _causes := {}         # joueur -> pourquoi il va tomber
var _mana := {}           # joueur -> fraction de point pas encore rendue
var _epargnes: Array = [] # ceux que la rafale en cours laisse tranquilles
var _fois := {}           # erreur sans punition -> combien de fois
var _termine := false


func _ready() -> void:
	reglages = ReglagesBossFinal.lire("air")
	monde = Monde.new()
	add_child(monde)
	manege = Node3D.new()
	manege.name = "Manege"
	add_child(manege)
	_poser_les_ilots()
	_poser_les_courants()
	onde = Onde.new()
	onde.name = "Onde"
	onde.vitesse = float(reglages["rafale"]["vitesse_m_s"])
	onde.portee = float(reglages["arene"]["ecart_m"]) + ilots["ruines"].rayon + 1.0
	manege.add_child(onde)
	autel = Autel.new()
	autel.fiche = reglages["autel"]
	ilots["nid"].add_child(autel)
	autel.touche.connect(func(_joueur: Node3D) -> void:
		Coups.son(autel, reglages["sons"]["autel"])
		autel_touche.emit(element))
	esprit = EspritVent.new()
	esprit.name = "EspritDuVent"
	esprit.retour = _place_de_retour
	add_child(esprit)
	esprit.repose.connect(func(joueur: Node3D) -> void: _remonte_depuis[joueur] = 0.0)
	griffon = Griffon.new()
	griffon.name = "Griffon"
	griffon.arene = self
	griffon.reglages = reglages
	griffon.position.y = float(reglages["griffon"]["altitude_m"])
	add_child(griffon)
	# Les murs des Ruines pâlissent quand ils le cachent : ils restent des abris.
	var voile := DecorTransparent.new()
	voile.name = "MursTransparents"
	var r: Dictionary = reglages["arene"]["murs_transparents"]
	voile.transparence = float(r["transparence"])
	voile.marge_m = float(r["marge_m"])
	voile.hauteur_visee = float(r["hauteur_visee_m"])
	voile.suivre(griffon, ilots["ruines"].murs, "air")
	add_child(voile)
	get_node("/root/Debug").noter("boss air", "murs des Ruines à %d %% de leur hauteur, %d pans qui pâlissent devant le Griffon" % [
		roundi(100.0 * ilots["ruines"].hauteur_murs), ilots["ruines"].murs.size()])
	griffon.mi_vie.connect(func() -> void:
		_rotation_voulue = float(reglages["arene"]["rotation_deg_s"]))
	# Les abris se voient dès l'annonce : c'est là qu'il faut courir.
	griffon.annonce.connect(func(attaque: String) -> void:
		if attaque == "rafale":
			onde.preparer(ilots["ruines"], _presents()))
	griffon.abandonnee.connect(func(_attaque: String) -> void: onde.annuler())
	# Épargné quand elle commence, épargné jusqu'au bout.
	griffon.souffle_commence.connect(func() -> void:
		_epargnes = joueurs.filter(epargne)
		onde.partir())
	griffon.vaincu.connect(_sur_vaincu)
	griffon.incline.connect(autel.allumer)
	serres = Serres.new()
	serres.name = "Serres"
	serres.arene = self
	serres.griffon = griffon
	serres.reglages = reglages
	add_child(serres)
	serres.tombees.connect(griffon.sur_serres)
	serres.retirees.connect(griffon.sur_serres_retirees)
	# Coups dorés des serres : ils étourdissent dans Coups.jaune (CoupDore).
	serres.tombees.connect(func(joueur: Node3D, _jaune: bool, touche: bool, paree: bool) -> void:
		if touche and not paree:
			_dire("nid" if au_nid(joueur) else "serres"))
	var depart: Ilot = ilots[reglages["arene"]["depart"]]
	var place := get_node(ARRIVEE) as Node3D
	place.position = depart.position + Vector3.UP * 0.1
	# Le héros arrive face au centre (il regarde vers -Z du repère).
	place.rotation.y = atan2(depart.position.x, depart.position.z)


func _poser_les_ilots() -> void:
	var fiches: Dictionary = reglages["arene"]["ilots"]
	for usage: String in fiches:
		var ilot := Ilot.new()
		ilot.installer(usage, float(fiches[usage]["rayon_m"]), reglages["fissures"],
			Color(reglages["arene"]["teinte_ilots"]))
		ilot.hauteur_murs = float(reglages["arene"].get("hauteur_murs", 1.0))
		var angle := deg_to_rad(float(fiches[usage]["angle_deg"]))
		ilot.position = Vector3(cos(angle), 0.0, sin(angle)) * float(reglages["arene"]["ecart_m"])
		ilots[usage] = ilot
		manege.add_child(ilot)


func _poser_les_courants() -> void:
	for de: Ilot in ilots.values():
		for vers: Ilot in ilots.values():
			if de == vers:
				continue
			var courant := Courant.new()
			courant.installer(de, vers, reglages["courants"])
			courant.libre = func(joueur: Node3D) -> bool: return not en_courant(joueur) and not esprit.porte(joueur)
			courant.emporte.connect(func(joueur: Node3D) -> void: Coups.son(joueur, reglages["sons"]["courant"]))
			manege.add_child(courant)
			courants.append(courant)


func demarrer(les_joueurs: Array, les_acquis: Array) -> void:
	super(les_joueurs, les_acquis)
	for courant in courants:
		courant.joueurs = joueurs
	for joueur in joueurs:
		_dernier_ilot[joueur] = ilot_le_plus_proche(joueur.global_position)
	monde.arriver(joueurs)
	griffon.reveiller(joueurs)


func arreter() -> void:
	if en_cours:
		monde.partir()
	super()
	griffon.endormir()
	serres.tout_oublier()
	onde.annuler()
	for courant in courants:
		courant.tout_lacher()
	esprit.tout_lacher()


# --- Ce que les autres scripts demandent ------------------------------------------

func _presents() -> Array:
	return joueurs.filter(func(j: Variant) -> bool: return is_instance_valid(j))


## Ceux que le Griffon peut viser : vivants, et pas aux mains de l'Esprit du vent.
func disponibles() -> Array:
	if not en_cours:
		return []
	return joueurs.filter(func(j: Variant) -> bool:
		return is_instance_valid(j) and Coups.vivant(j) and not esprit.porte(j) and not punitions.en_cours(j))


## Vrai s'il vient d'être remonté : pas le temps de choisir, l'attaque l'épargne.
func epargne(joueur: Node3D) -> bool:
	return punitions.en_cours(joueur) or punitions.protege(joueur) \
		or _remonte_depuis.get(joueur, INF) < float(reglages["arene"]["repit_retour_s"])


func en_courant(joueur: Node3D) -> bool:
	return courants.any(func(c: Courant) -> bool: return c.porte(joueur))


func au_nid(joueur: Node3D) -> bool:
	return ilots["nid"].contient(joueur.global_position) and not en_courant(joueur)


## Derrière un mur des Ruines, le seul abri contre la rafale.
func a_l_abri(joueur: Node3D) -> bool:
	return ilots["ruines"].contient(joueur.global_position) and not en_courant(joueur) \
		and onde.abrite(joueur.global_position)


## Vrai si l'îlot où cette action appelle le joueur est debout.
func possible(action: String) -> bool:
	return ilots[{"pique": "roc", "rafale": "ruines", "nid": "nid"}[action]].solide()


## Toutes les zones annoncées au sol disparaissent sans tomber.
func effacer_les_zones() -> void:
	if is_inside_tree():
		get_tree().call_group("frappes_air", "annuler")


func le_plus_proche(point: Vector3, parmi: Array) -> Node3D:
	var meilleur: Node3D = parmi[0]
	for joueur: Node3D in parmi:
		if joueur.global_position.distance_to(point) < meilleur.global_position.distance_to(point):
			meilleur = joueur
	return meilleur


func ilot_le_plus_proche(point: Vector3) -> Ilot:
	var meilleur: Ilot = null
	for ilot: Ilot in ilots.values():
		if ilot.present and (meilleur == null
				or ilot.distance_au_centre(point) < meilleur.distance_au_centre(point)):
			meilleur = ilot
	return meilleur


## Le sol à viser sous un joueur : dans un courant, là où il va arriver ; en l'air,
## l'îlot le plus proche. Jamais au ras du vide.
func sol_vise(joueur: Node3D) -> Vector3:
	for courant in courants:
		if courant.porte(joueur):
			return courant.arrivee()
	return ilot_le_plus_proche(joueur.global_position).sol_sous(joueur.global_position,
		float(reglages["pique"]["bord_m"]))


## Une ombre qui suit [param joueur] puis tombe (frappe.gd).
func lancer_frappe(joueur: Node3D, fiche: Dictionary, jaune := false, griffes := false) -> Frappe:
	var frappe := Frappe.new()
	frappe.preparer(joueur, fiche)
	frappe.jaune = jaune
	frappe.griffes = griffes
	# Les serres sont sur le joueur lui-même, même au bord ou dans un courant.
	frappe.viseur = _sous_les_pieds if griffes else sol_vise
	frappe.touchables = func() -> Array:
		return disponibles().filter(func(j: Node3D) -> bool: return not epargne(j) and not en_courant(j))
	frappe.add_to_group("frappes_air")
	manege.add_child(frappe)
	return frappe


func _sous_les_pieds(joueur: Node3D) -> Vector3:
	return Vector3(joueur.global_position.x, global_position.y, joueur.global_position.z)


## Où le Griffon s'incline : au Nid, à côté de l'autel.
func place_du_salut() -> Vector3:
	return place_au_nid(A_COTE)


## Au Nid, à [param ecart] mètres de l'autel, sur le côté : ni là où les courants
## déposent, ni derrière l'autel, qui arrêterait les flèches de ceux qui arrivent.
func place_au_nid(ecart: float) -> Vector3:
	var nid: Ilot = ilots["nid"]
	return nid.to_global(nid.position.normalized().rotated(Vector3.UP, PI / 2.0) * ecart)


# --- Les attaques, côté joueurs ---------------------------------------------------

## Le Griffon vient de toucher le sol.
func sur_impact(point: Vector3, ilot: Ilot, coince: bool, touches: Array) -> void:
	for joueur: Node3D in touches:
		var fuite := ((joueur.global_position - point) * Vector3(1, 0, 1)).normalized()
		if fuite == Vector3.ZERO:
			fuite = ((point - global_position) * Vector3(1, 0, 1)).normalized()
		_punir(joueur, "pique", fuite * 14.0 + Vector3.UP * 7.0)
	if coince:
		return
	ilot.fissurer(point)
	Coups.son(ilot, reglages["sons"]["fissure"])
	# Pas de punition, mais l'ouverture est perdue : l'Esprit le dit.
	if touches.is_empty():
		_dire("hors_du_roc")


## L'onde avance : appelée à chaque image tant qu'elle dure. Elle ne frappe qu'en
## passant sur un joueur. Faux quand elle a fini sa course.
func souffler(delta: float) -> bool:
	var fiche: Dictionary = reglages["rafale"]
	for joueur: Node3D in onde.avancer(delta, _presents()):
		if not joueur in disponibles() or joueur in _epargnes or epargne(joueur):
			continue
		var fuite := ((joueur.global_position - global_position) * Vector3(1, 0, 1)).normalized()
		_punir(joueur, "rafale", fuite * float(fiche["poussee_m_s"]) + Vector3.UP * float(fiche["elan_m_s"]))
	return onde.en_route


# Une erreur sans prix de l'Esprit : seulement un indice, de plus en plus clair.
func _dire(erreur: String) -> void:
	_fois[erreur] = _fois.get(erreur, 0) + 1
	punitions.voix.dire(element, erreur, _fois[erreur])


# Le prix est à Punitions ; le voyage, à l'Esprit du vent.
func _punir(joueur: Node3D, erreur: String, elan: Vector3) -> void:
	_causes.erase(joueur)
	if not punitions.appliquer(joueur, element, erreur, griffon) or not punitions.en_cours(joueur):
		return
	for courant in courants:
		courant.lacher(joueur)
	esprit.prendre(joueur, elan, _duree_de_punition())


func _duree_de_punition() -> float:
	var fiches: Dictionary = ReglagesBossFinal.lire("commun")["punitions"]
	return float(fiches["mineure" if element in acquis else "majeure"]["duree_s"])


# --- À chaque image ----------------------------------------------------------------

func _physics_process(delta: float) -> void:
	rotation_actuelle = move_toward(rotation_actuelle, _rotation_voulue,
		float(reglages["arene"]["rotation_deg_s"]) / float(reglages["arene"]["rotation_elan_s"]) * delta)
	manege.rotation.y = wrapf(manege.rotation.y + deg_to_rad(rotation_actuelle) * delta, -PI, PI)
	if not en_cours:
		return
	for joueur in joueurs:
		if not is_instance_valid(joueur):
			continue
		_remonte_depuis[joueur] = _remonte_depuis.get(joueur, INF) + delta
		if not Coups.vivant(joueur) or esprit.porte(joueur) or en_courant(joueur):
			continue
		_suivre(joueur, delta)


func _suivre(joueur: Node3D, delta: float) -> void:
	for ilot: Ilot in ilots.values():
		if ilot.contient(joueur.global_position):
			_dernier_ilot[joueur] = ilot
			_causes.erase(joueur)
	if au_nid(joueur) and not _termine:
		_rendre_de_la_mana(joueur, delta)
	if to_local(joueur.global_position).y > -float(reglages["arene"]["chute_m"]):
		if not _dernier_ilot[joueur].present:
			_causes[joueur] = "ilot_effondre"
		return
	# Il est tombé. Déjà protégé, ou combat fini : remonté sans rien perdre.
	var elan: Vector3 = joueur.velocity.limit_length(12.0)
	if not _termine:
		_punir(joueur, _causes.get(joueur, "chute"), elan)
	if Coups.vivant(joueur) and not esprit.porte(joueur):
		esprit.prendre(joueur, elan, float(reglages["arene"]["repose_s"]))


func _rendre_de_la_mana(joueur: Node3D, delta: float) -> void:
	var stats := joueur.get_node("StatsVitales")
	var total: float = _mana.get(joueur, 0.0) + stats.mana_max * float(reglages["nid"]["mana_part_s"]) * delta
	stats.restaurer_mana(int(total))
	_mana[joueur] = total - int(total)


# Sur son dernier îlot s'il est solide, sinon sur le Roc, qui ne tombe jamais.
func _place_de_retour(joueur: Node3D) -> Vector3:
	var ilot: Ilot = _dernier_ilot.get(joueur, ilots["roc"])
	if not ilot.solide():
		ilot = ilots["roc"]
	return ilot.to_global(-ilot.position.normalized() * A_COTE + Vector3.UP * 0.1)


func _sur_vaincu() -> void:
	_termine = true
	_rotation_voulue = 0.0
	serres.tout_oublier()
	onde.annuler()
	for ilot: Ilot in ilots.values():
		ilot.reparer()  # l'autel est au Nid : il doit être là
	punitions.voix.dire(element, "vaincu", 1)
	miniboss_vaincu.emit()

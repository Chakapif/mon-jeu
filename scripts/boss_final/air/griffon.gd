extends Node3D
## =============================================================================
## griffon.gd — Le miniboss de l'air : ce qu'il décide et quand
## =============================================================================
## Il tourne au centre de l'arène, puis choisit entre trois actions, chacune
## annoncée d'avance par sa posture (corps_griffon.gd). Chacune appelle le
## joueur sur un autre îlot, et chaque tour les contient toutes les trois :
##
##   FLECHE   il monte tout droit ; à la moitié son ombre apparaît sous un joueur
##            et le suit ; juste avant l'impact elle se fixe, rouge.
##     sur le Roc  -> PLANTE : le bec coincé un moment
##     ailleurs    -> REBOND : aucune ouverture, l'îlot se fissure
##   AILES    il ouvre les ailes ; RAFALE : l'onde part, un mur des Ruines l'arrête
##   COUVE    posé au Nid, ailes refermées : rien ne le blesse, et il finit par
##            reprendre de la vie. Il y reste jusqu'à ce qu'on vienne : il se défend
##            d'un coup de serres ; paré -> SONNE, on peut frapper
##
##   SERRES   il griffe : au Nid, ou celui qui ne bouge plus (serres.gd). Il lâche
##            alors ce qu'il préparait, et le recommencera.
##
## Un seul état, donc une seule attaque à la fois : en changer efface les zones au
## sol. Ce qu'on voit est dans le corps, les ombres, l'onde et l'arène.

## « pique », « rafale » ou « nid » commence.
signal annonce(attaque: String)
## Il y renonce pour griffer quelqu'un, ou faute de joueur.
signal abandonnee(attaque: String)
## La moitié de l'annonce est passée : c'est le moment de partir.
signal presse(attaque: String)
## Il touche le sol. [param coince] : le bec est pris dans le Roc.
signal impact(point: Vector3, ilot: Node3D, coince: bool)
signal degage
## Paré au Nid : il est par terre, on peut frapper.
signal deloge
signal souffle_commence
signal souffle_fini
signal mi_vie
## Presque battu : ses annonces deviennent plus courtes.
signal accelere
signal vaincu
## Posé, tête basse : l'autel peut s'allumer.
signal incline

enum Etat { ENDORMI, VOL, FLECHE, PLANTE, REBOND, AILES, RAFALE, SERRES, COUVE, SONNE, VAINCU }

const ACTIONS := ["pique", "rafale", "nid"]

const Cible := preload("res://scripts/boss_final/air/cible_griffon.gd")
const Corps := preload("res://scripts/boss_final/air/corps_griffon.gd")
const Coups := preload("res://scripts/boss_final/air/coups.gd")
const Frappe := preload("res://scripts/boss_final/air/frappe.gd")
## Du milieu du corps à ses pattes, posé.
const HAUTEUR_POSE := 1.9
const ALLURE_DRESSE := 5.0  # mètres par seconde
const MONTEE_S := 1.4  # le temps de prendre de la hauteur, bien visible
const DESCENTE_S := 1.4  # du ciel au Nid
## Marge pour que l'ombre du piqué passe avant les serres si tout tombe ensemble.
const PRIORITE_S := 0.1
## Où il se pose au Nid, du centre de l'îlot vers l'extérieur.
const PLACE_AU_NID := 4.2

var arene: Node3D      # plateforme_air.gd
var reglages: Dictionary
var etat := Etat.ENDORMI
var cible: Cible
var corps: Corps
var tirage := RandomNumberGenerator.new()
## Les actions déjà commencées, dans l'ordre.
var historique: Array[String] = []

var _temps := 0.0        # depuis le début de l'état
var _attente := 0.0      # avant la prochaine annonce
var _presse := false
var _ombre: Frappe       # celle du piqué
var _depart := Vector3.ZERO
var _point := Vector3.ZERO  # où il est posé, dans le repère des îlots
var _sac: Array[String] = []  # ce qu'il reste à faire dans ce tour
var _proie: Node3D       # celui qu'il griffe
var _au_nid := false     # il griffe pour défendre son Nid
var _soin := 0.0         # fraction de point de vie pas encore reprise
var _tour := 0.0
var _dresse := 0.0       # de combien il est dressé au-dessus de sa pose
var _mi_vie_passee := false
var _accelere := false
var _annonce_s := 0.0    # celle de l'attaque en cours


func _ready() -> void:
	corps = Corps.new(reglages["griffon"])
	add_child(corps)
	tirage.randomize()


## Sa vie est fixée ici : elle dépend du niveau et du nombre de joueurs.
func reveiller(joueurs: Array) -> void:
	var fiche: Dictionary = reglages["griffon"]
	var vie := ExamenDegats.vie_pour(self, float(fiche["vie_s"]))
	var niveau := 1
	for joueur: Node3D in joueurs:
		niveau = maxi(niveau, joueur.get_node("/root/Joueur").personnage.obtenir_niveau())
	cible = Cible.new({"nom": fiche["nom"], "niveau": niveau, "points_de_vie": vie,
		"rayon_corps": fiche["rayon_corps_m"], "famille": "griffon"})
	cible.touchable = true
	cible.protection = _ce_qui_le_protege
	cible.apparence = corps
	add_child(cible)
	cible.arrete.connect(corps.briller)
	cible.personnage.pv_change.connect(_sur_pv)
	cible.mort.connect(_sur_mort)
	_attente = float(fiche["entree_s"])
	_passer(Etat.VOL)


func endormir() -> void:
	if cible != null:
		cible.touchable = false
	if etat != Etat.VAINCU:
		_passer(Etat.ENDORMI)


## Vrai s'il peut tout lâcher pour griffer [param joueur] : jamais une fois l'ombre
## du piqué au sol, l'onde partie, ou lui-même par terre. Attendre l'onde derrière
## un mur, ce n'est pas rester sans rien faire.
func peut_griffer(joueur: Node3D) -> bool:
	match etat:
		Etat.VOL:
			return true
		Etat.FLECHE:
			# Son ombre arrive : elle passe avant.
			return _temps < _annonce_s - float(reglages["pique"]["presse_s"]) - PRIORITE_S
		Etat.AILES:
			return not arene.a_l_abri(joueur)
		Etat.COUVE:
			return not arene.au_nid(joueur)  # là, il se défend de lui-même
	return false


## Il lâche ce qu'il préparait et vient sur [param joueur].
func griffer(joueur: Node3D) -> void:
	_abandonner()
	_attaquer_aux_serres(joueur, false)


func defend_le_nid() -> bool:
	return etat == Etat.SERRES and _au_nid


## Ses serres sont tombées (serres.gd).
func sur_serres(joueur: Node3D, jaune: bool, touche: bool, parees: bool) -> void:
	if not defend_le_nid():
		_attente = 0.0
		_passer(Etat.VOL)
	elif parees or (not jaune and not touche and arene.au_nid(joueur)):
		_passer(Etat.SONNE)
		corps.poser("sonne", 0.25)
		Coups.son(self, reglages["sons"]["impact"])
		Punitions.noter("Griffon délogé du Nid")
		deloge.emit()
	else:
		_reprendre()  # il a eu le dernier mot : il s'envole


## Sa proie s'est écartée à temps.
func sur_serres_retirees(_joueur: Node3D) -> void:
	if defend_le_nid():
		_passer(Etat.COUVE)
		_temps = DESCENTE_S  # il y est déjà : il se referme
	else:
		_attente = 0.0
		_passer(Etat.VOL)


# --- Le combat ------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	_temps += delta
	match etat:
		Etat.ENDORMI:
			_planer(delta)
		Etat.VOL:
			_planer(delta)
			_attente -= delta
			if _attente <= 0.0 and not arene.disponibles().is_empty():
				_annoncer(_choisir())
		Etat.FLECHE:
			_monter(delta)
		Etat.PLANTE:
			_rester_pose()
			if _temps >= float(reglages["pique"]["plante_s"]):
				degage.emit()
				# Il s'arrache et enchaîne : pas de temps mort.
				_attente = 0.0
				_passer(Etat.VOL)
		Etat.REBOND:
			if _temps >= float(reglages["pique"]["rebond_s"]):
				_reprendre()
		Etat.AILES:
			_ouvrir_les_ailes(delta)
		Etat.RAFALE:
			if not arene.souffler(delta):
				souffle_fini.emit()
				_reprendre()
		Etat.SERRES:
			_fondre_sur_la_proie(delta)
		Etat.COUVE:
			_couver(delta)
		Etat.SONNE:
			_rester_pose()
			if _temps >= float(reglages["nid"]["sonne_s"]):
				degage.emit()
				_reprendre()
		Etat.VAINCU:
			_se_poser()
	_porter_la_cible()


func _passer(nouvel: Etat) -> void:
	etat = nouvel
	_temps = 0.0
	_presse = false
	_ombre = null
	# Une seule attaque à la fois : ce qui était annoncé au sol ne tombera pas.
	arene.effacer_les_zones()
	corps.montrer_le_soin(false)
	_regler_la_cible()
	if etat == Etat.VOL or etat == Etat.ENDORMI:
		_dresse = 0.0
		corps.poser("vol", 0.6)


# Ce que ses dégâts deviennent, et s'il est au sol.
func _regler_la_cible() -> void:
	if cible == null:
		return
	var cas := "vol"
	match etat:
		Etat.PLANTE:
			cas = "plante"
		Etat.SONNE:
			cas = "sonne"
		Etat.REBOND, Etat.VAINCU:
			cas = "pose"
		Etat.COUVE:
			cas = "couve" if _presse else "vol"
		Etat.SERRES:
			cas = "pose" if _au_nid else "vol"
	cible.au_sol = cas != "vol"
	cible.facteur = reglages["griffon"]["facteurs"][cas]


# Pour /kill. Refermé sur son Nid, rien ne passe tant que personne n'y monte.
func _ce_qui_le_protege() -> String:
	if cible.facteur > 0.0:
		return ""
	var defense := DESCENTE_S + float(reglages["nid"]["defense_s"])
	if arene.disponibles().any(func(j: Node3D) -> bool: return arene.au_nid(j)):
		return "ailes refermées sur son Nid, à refaire dans %d s" % maxi(ceili(defense - _temps), 1)
	return "ailes refermées sur son Nid : monte sur le Nid, à refaire %d s après" % ceili(float(reglages["nid"]["defense_s"]))


func _reprendre() -> void:
	_attente = float(reglages["griffon"]["entre_deux_s"])
	_passer(Etat.VOL)


# Chaque tour contient les trois actions, donc les trois îlots, dans un ordre
# mélangé. Jamais deux fois de suite la même : il faut toujours changer d'îlot.
# Une action impossible (son îlot est tombé) attend qu'il revienne.
func _choisir() -> String:
	if _sac.is_empty():
		_sac.assign(reglages["griffon"]["ouverture"] if historique.is_empty() else _melanger())
	for action in _sac:
		if arene.possible(action):
			_sac.erase(action)
			return action
	for action: String in ACTIONS:
		if arene.possible(action) and (historique.is_empty() or action != historique.back()):
			return action
	return "pique"  # le Roc ne tombe jamais


func _melanger() -> Array:
	var tour := ACTIONS.duplicate()
	for i in range(tour.size() - 1, 0, -1):
		var j := tirage.randi_range(0, i)
		var garde: String = tour[i]
		tour[i] = tour[j]
		tour[j] = garde
	if tour[0] == historique.back():
		tour.append(tour.pop_front())
	return tour


func _annoncer(attaque: String) -> void:
	historique.append(attaque)
	_depart = position
	_annonce_s = duree_annonce(attaque)
	match attaque:
		"pique":
			_passer(Etat.FLECHE)
			corps.poser("fleche", 0.5)
		"rafale":
			_passer(Etat.AILES)
			corps.poser("ailes", 0.5)
		"nid":
			_point = arene.manege.to_local(arene.place_au_nid(PLACE_AU_NID))
			_passer(Etat.COUVE)
			corps.poser("vol", 0.3)
	Coups.son(self, reglages["sons"]["cri_" + attaque])
	Punitions.noter("Griffon : %s" % attaque)
	annonce.emit(attaque)


## Ce qui commence garde sa durée, même si sa vie passe le seuil entre-temps.
func duree_annonce(attaque: String) -> float:
	if _accelere and attaque != "nid":
		return float(reglages["griffon"]["acceleration"]["annonce_s"])
	return float(reglages[attaque]["annonce_s"])


# Ce qu'il préparait reviendra en premier, avec son annonce entière.
func _abandonner() -> void:
	if etat in [Etat.FLECHE, Etat.AILES, Etat.COUVE]:
		var attaque: String = historique.pop_back()
		_sac.push_front(attaque)
		abandonnee.emit(attaque)


# Personne à attaquer (tous aux mains de l'Esprit du vent) : il attend.
func _renoncer() -> void:
	_abandonner()
	_attente = 0.0
	_passer(Etat.VOL)


func _rester_pose() -> void:
	# Pour griffer il se dresse sur ses pattes de derrière : plus bas, elles s'enfonceraient.
	var voulue := float(reglages["serres"]["dresse_m"]) if etat == Etat.SERRES else 0.0
	_dresse = move_toward(_dresse, voulue, ALLURE_DRESSE * get_physics_process_delta_time())
	global_position = arene.manege.to_global(_point) + Vector3.UP * (HAUTEUR_POSE + _dresse)


# --- Au Nid ---------------------------------------------------------------------

func _couver(delta: float) -> void:
	var fiche: Dictionary = reglages["nid"]
	var pose: Vector3 = arene.manege.to_global(_point) + Vector3.UP * HAUTEUR_POSE
	if _temps < DESCENTE_S:
		var part := smoothstep(0.0, 1.0, _temps / DESCENTE_S)
		global_position = arene.to_global(_depart).lerp(pose, part) + Vector3.UP * sin(part * PI) * 3.0
		_regarder(delta)
		return
	_rester_pose()
	_regarder(delta)
	if not _presse:
		_presse = true
		_regler_la_cible()
		corps.poser("couve", 0.35)
		presse.emit("nid")
	var intrus: Array = arene.disponibles().filter(func(j: Node3D) -> bool:
		return arene.au_nid(j) and not arene.epargne(j))
	var soigne: bool = intrus.is_empty() and _temps >= float(fiche["annonce_s"]) and float(fiche["soin_part_s"]) > 0.0 \
		and cible.personnage.obtenir_pv() < cible.personnage.obtenir_pv_max()
	corps.montrer_le_soin(soigne)
	if soigne:
		_soin += cible.personnage.obtenir_pv_max() * float(fiche["soin_part_s"]) * delta
		cible.personnage.modifier_pv(int(_soin))
		_soin -= int(_soin)
	elif not intrus.is_empty() and _temps >= DESCENTE_S + float(fiche["defense_s"]):
		_attaquer_aux_serres(arene.le_plus_proche(global_position, intrus), true)


# --- Les serres -----------------------------------------------------------------

func _attaquer_aux_serres(joueur: Node3D, au_nid: bool) -> void:
	_proie = joueur
	_au_nid = au_nid
	_passer(Etat.SERRES)
	corps.poser("serres", 0.3)
	arene.serres.lancer(joueur)


# Au Nid, il se dresse sur place. Ailleurs il vient au-dessus de sa proie, un peu
# vers le centre pour rester devant elle, et tombe avec le coup.
func _fondre_sur_la_proie(delta: float) -> void:
	if not is_instance_valid(_proie):
		_renoncer()
		return
	if _au_nid:
		_rester_pose()
	else:
		var fiche: Dictionary = reglages["serres"]
		var vers_le_centre: Vector3 = ((arene.global_position - _proie.global_position) * Vector3(1, 0, 1)).normalized()
		var chute := smoothstep(float(fiche["annonce_s"]) - 0.35, float(fiche["annonce_s"]), _temps)
		var but := _proie.global_position + vers_le_centre * 4.0 + Vector3.UP * lerpf(6.5, 3.0, chute)
		global_position = global_position.lerp(but, 1.0 - exp(-6.0 * delta))
	var vers := _proie.global_position - global_position
	rotation.y = lerp_angle(rotation.y, atan2(vers.x, vers.z), 1.0 - exp(-8.0 * delta))


# --- Le piqué -------------------------------------------------------------------

func _monter(delta: float) -> void:
	var fiche: Dictionary = reglages["pique"]
	var vise := _viser()
	if vise == null:
		_renoncer()
		return
	if not _presse and _temps >= _annonce_s - float(fiche["presse_s"]):
		_presse = true
		_ombre = arene.lancer_frappe(vise, {"annonce_s": _annonce_s - _temps,
			"verrou_s": fiche["verrou_s"], "rayon_m": fiche["rayon_m"]})
		_ombre.coloree.connect(_sur_piquer)
		_ombre.abattue.connect(_sur_impact)
		presse.emit("pique")
	if is_instance_valid(_ombre) and _ombre.est_coloree:
		# Il tombe, du haut du ciel jusqu'au point marqué.
		var part := 1.0 - _ombre.restant / float(fiche["verrou_s"])
		var sol: Vector3 = _ombre.global_position + Vector3.UP * HAUTEUR_POSE
		global_position = _depart.lerp(sol, clampf(part * part, 0.0, 1.0))
		return
	# D'abord droit vers le ciel, au centre : on lit la flèche. Puis au-dessus de lui.
	var haut := float(reglages["griffon"]["altitude_fleche_m"])
	var but := Vector3(_depart.x, haut, _depart.z)
	if _temps > MONTEE_S:
		var au_dessus: Vector3 = arene.to_local(vise.global_position)
		but = Vector3(au_dessus.x, haut, au_dessus.z)
	position = position.lerp(but, 1.0 - exp(-3.0 * delta))


# Le joueur visé : toujours le même tant qu'il est disponible.
func _viser() -> Node3D:
	var permis: Array = arene.disponibles()
	if is_instance_valid(_ombre):
		if _ombre.cible in permis or _ombre.est_coloree:
			return _ombre.cible
		if not permis.is_empty():
			_ombre.cible = permis[0]
	if permis.is_empty():
		return null
	return arene.le_plus_proche(global_position, permis)


func _sur_piquer(_frappe: Node3D) -> void:
	_depart = global_position
	corps.poser("chute", 0.12)


func _sur_impact(frappe: Node3D, touches: Array) -> void:
	var ilot: Node3D = arene.ilot_le_plus_proche(frappe.global_position)
	var coince: bool = ilot.usage == "roc"
	_point = arene.manege.to_local(frappe.global_position)
	_point.y = 0.0
	_ombre = null
	global_position = arene.manege.to_global(_point) + Vector3.UP * HAUTEUR_POSE
	corps.poser("plante" if coince else "vol", 0.1)
	_passer(Etat.PLANTE if coince else Etat.REBOND)
	Coups.son(self, reglages["sons"]["impact"])
	arene.sur_impact(global_position, ilot, coince, touches)
	impact.emit(global_position, ilot, coince)


# --- La rafale ------------------------------------------------------------------

func _ouvrir_les_ailes(delta: float) -> void:
	var fiche: Dictionary = reglages["rafale"]
	if arene.disponibles().is_empty():
		_renoncer()
		return
	position = position.lerp(Vector3.UP * float(fiche["altitude_m"]), 1.0 - exp(-3.0 * delta))
	_regarder(delta)
	if not _presse and _temps >= _annonce_s - float(fiche["presse_s"]):
		_presse = true
		presse.emit("rafale")
	if _temps >= _annonce_s:
		_passer(Etat.RAFALE)
		corps.poser("souffle", 0.12)
		Coups.son(self, reglages["sons"]["rafale"])
		souffle_commence.emit()


# --- Voler, se poser ------------------------------------------------------------

func _planer(delta: float) -> void:
	_tour += delta * 0.8
	var but := Vector3(cos(_tour) * 4.0, float(reglages["griffon"]["altitude_m"]) + sin(_tour * 1.7) * 0.6,
		sin(_tour) * 4.0)
	position = position.lerp(but, 1.0 - exp(-2.5 * delta))
	_regarder(delta)


# Il fait face au joueur le plus proche.
func _regarder(delta: float) -> void:
	var permis: Array = arene.disponibles()
	if permis.is_empty():
		return
	var vers: Vector3 = arene.le_plus_proche(global_position, permis).global_position - global_position
	rotation.y = lerp_angle(rotation.y, atan2(vers.x, vers.z), 1.0 - exp(-5.0 * delta))


func _se_poser() -> void:
	var but: Vector3 = arene.place_du_salut() + Vector3.UP * HAUTEUR_POSE
	var duree := float(reglages["salut_s"])
	var part := smoothstep(0.0, 1.0, clampf(_temps / duree, 0.0, 1.0))
	global_position = _depart.lerp(but, part) + Vector3.UP * sin(part * PI) * 5.0
	if _temps >= duree and not _presse:
		_presse = true
		corps.poser("salut", 0.8)
		Coups.son(self, reglages["sons"]["salut"])
		var vers: Vector3 = arene.global_position - global_position
		rotation.y = atan2(vers.x, vers.z)
		incline.emit()


# La cible a son propre repère (dragon_cible.gd) : ses pieds sous le corps.
func _porter_la_cible() -> void:
	if cible != null:
		cible.global_position = global_position + Vector3.DOWN * (HAUTEUR_POSE if cible.au_sol else 1.0)


# --- Sa vie ---------------------------------------------------------------------

func _sur_pv(pv: int, pv_max: int) -> void:
	if not _mi_vie_passee and pv > 0 and pv <= pv_max * float(reglages["griffon"]["part_mi_vie"]):
		_mi_vie_passee = true
		mi_vie.emit()
	if not _accelere and pv > 0 and pv <= pv_max * float(reglages["griffon"]["acceleration"]["sous_part"]):
		_accelere = true
		Punitions.noter("Griffon : il accélère")
		accelere.emit()


func _sur_mort() -> void:
	_depart = global_position
	_passer(Etat.VAINCU)
	corps.poser("vol", 0.4)
	vaincu.emit()

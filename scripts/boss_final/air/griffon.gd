extends Node3D
## =============================================================================
## griffon.gd — Le miniboss de l'air : ce qu'il décide et quand
## =============================================================================
## Il tourne au centre de l'arène, puis choisit entre deux attaques, chacune
## annoncée cinq secondes par sa posture (corps_griffon.gd) :
##
##   FLECHE   il monte tout droit ; à la moitié son ombre apparaît sous un joueur
##            et le suit ; juste avant l'impact elle se fixe, rouge.
##     sur le Roc  -> PLANTE : le bec coincé 5 s, avec un sursaut au milieu
##     ailleurs    -> REBOND : aucune ouverture, l'îlot se fissure
##   AILES    il ouvre les ailes ; RAFALE : hors des Ruines, on est emporté
##
## Ses serres, elles, visent celui qui ne bouge pas (serres.gd). Il décide des
## dégâts ; ce qu'on voit est dans le corps, les ombres et l'arène.

## « pique » ou « rafale » commence.
signal annonce(attaque: String)
## La moitié de l'annonce est passée : c'est le moment de partir.
signal presse(attaque: String)
## Il touche le sol. [param coince] : le bec est pris dans le Roc.
signal impact(point: Vector3, ilot: Node3D, coince: bool)
signal degage
signal souffle_commence
signal souffle_fini
signal mi_vie
signal vaincu
## Posé, tête basse : l'autel peut s'allumer.
signal incline

enum Etat { ENDORMI, VOL, FLECHE, PLANTE, REBOND, AILES, RAFALE, VAINCU }

const Cible := preload("res://scripts/boss_final/air/cible_griffon.gd")
const Corps := preload("res://scripts/boss_final/air/corps_griffon.gd")
const Coups := preload("res://scripts/boss_final/air/coups.gd")
const Frappe := preload("res://scripts/boss_final/air/frappe.gd")
const VieSelonNiveau := preload("res://scripts/vie_selon_niveau.gd")
## Du milieu du corps à ses pattes, posé.
const HAUTEUR_POSE := 1.9
const MONTEE_S := 1.4  # le temps de prendre de la hauteur, bien visible

var arene: Node3D      # plateforme_air.gd
var reglages: Dictionary
var etat := Etat.ENDORMI
var cible: Cible
var corps: Corps
var tirage := RandomNumberGenerator.new()
## Les attaques déjà lancées, dans l'ordre.
var historique: Array[String] = []

var _temps := 0.0        # depuis le début de l'état
var _attente := 0.0      # avant la prochaine annonce
var _presse := false
var _ombre: Frappe       # celle du piqué
var _depart := Vector3.ZERO
var _point := Vector3.ZERO  # où il se plante, dans le repère des îlots
var _tour := 0.0
var _mi_vie_passee := false


func _ready() -> void:
	corps = Corps.new(reglages["griffon"])
	add_child(corps)
	tirage.randomize()


## Sa vie est fixée ici : elle dépend du niveau et du nombre de joueurs.
func reveiller(joueurs: Array) -> void:
	var fiche: Dictionary = reglages["griffon"]
	var vie := 0
	var niveau := 1
	for joueur: Node3D in joueurs:
		vie += VieSelonNiveau.vie_pour(joueur, float(fiche["vie_s"]))
		niveau = maxi(niveau, joueur.get_node("/root/Joueur").personnage.obtenir_niveau())
	cible = Cible.new({"nom": fiche["nom"], "niveau": niveau, "points_de_vie": vie,
		"rayon_corps": fiche["rayon_corps_m"], "famille": "griffon"})
	cible.touchable = true
	cible.apparence = corps
	add_child(cible)
	cible.personnage.pv_change.connect(_sur_pv)
	cible.mort.connect(_sur_mort)
	_attente = float(fiche["entree_s"])
	_passer(Etat.VOL)


func endormir() -> void:
	_oublier_l_ombre()
	if cible != null:
		cible.touchable = false
	if etat != Etat.VAINCU:
		_passer(Etat.ENDORMI)


## Secondes avant que le piqué tombe sur [param joueur], connues dès l'annonce
## (INF : pas pour lui).
func impact_sur(joueur: Node3D) -> float:
	if etat != Etat.FLECHE or _viser() != joueur:
		return INF
	return float(reglages["pique"]["annonce_s"]) - _temps


## Vrai s'il a de quoi lancer ses serres.
func peut_griffer() -> bool:
	return etat in [Etat.VOL, Etat.FLECHE, Etat.REBOND, Etat.AILES, Etat.RAFALE]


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
			global_position = arene.manege.to_global(_point) + Vector3.UP * HAUTEUR_POSE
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
			arene.souffler()
			if _temps >= float(reglages["rafale"]["duree_s"]):
				souffle_fini.emit()
				_reprendre()
		Etat.VAINCU:
			_se_poser()
	_porter_la_cible()


func _passer(nouvel: Etat) -> void:
	etat = nouvel
	_temps = 0.0
	_presse = false
	if cible != null:
		var facteurs: Dictionary = reglages["griffon"]["facteurs"]
		cible.au_sol = etat in [Etat.PLANTE, Etat.REBOND, Etat.VAINCU]
		cible.facteur = facteurs["plante" if etat == Etat.PLANTE else "pose" if cible.au_sol else "vol"]
	if etat == Etat.VOL or etat == Etat.ENDORMI:
		corps.poser("vol", 0.6)


func _reprendre() -> void:
	_attente = float(reglages["griffon"]["entre_deux_s"])
	_passer(Etat.VOL)


# Les premières sont écrites ; ensuite au hasard, jamais trop de fois la même.
# Sans les Ruines, pas de rafale : il n'y aurait aucun abri.
func _choisir() -> String:
	var ouverture: Array = reglages["griffon"]["ouverture"]
	var choix: String = ouverture[historique.size()] if historique.size() < ouverture.size() \
		else ["pique", "rafale"][tirage.randi_range(0, 1)]
	var suite := int(reglages["griffon"]["suite_max"])
	if historique.size() >= suite and historique.slice(-suite).all(func(a: String) -> bool: return a == choix):
		choix = "rafale" if choix == "pique" else "pique"
	return "pique" if not arene.abri_debout() else choix


func _annoncer(attaque: String) -> void:
	historique.append(attaque)
	_depart = position
	if attaque == "pique":
		_passer(Etat.FLECHE)
		corps.poser("fleche", 0.5)
	else:
		_passer(Etat.AILES)
		corps.poser("ailes", 0.5)
	Coups.son(self, reglages["sons"]["cri_" + attaque])
	annonce.emit(attaque)


# Personne à attaquer (tous aux mains de l'Esprit du vent) : il attend.
func _renoncer() -> void:
	_oublier_l_ombre()
	_attente = 0.0
	_passer(Etat.VOL)


# --- Le piqué -------------------------------------------------------------------

func _monter(delta: float) -> void:
	var fiche: Dictionary = reglages["pique"]
	var vise := _viser()
	if vise == null:
		_renoncer()
		return
	if not _presse and _temps >= float(fiche["annonce_s"]) - float(fiche["presse_s"]):
		_presse = true
		_ombre = arene.lancer_frappe(vise, {"annonce_s": float(fiche["annonce_s"]) - _temps,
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


func _oublier_l_ombre() -> void:
	if is_instance_valid(_ombre):
		_ombre.queue_free()
	_ombre = null


# --- La rafale ------------------------------------------------------------------

func _ouvrir_les_ailes(delta: float) -> void:
	var fiche: Dictionary = reglages["rafale"]
	if arene.disponibles().is_empty():
		_renoncer()
		return
	position = position.lerp(Vector3.UP * float(reglages["griffon"]["altitude_m"]), 1.0 - exp(-3.0 * delta))
	_regarder(delta)
	if not _presse and _temps >= float(fiche["annonce_s"]) - float(fiche["presse_s"]):
		_presse = true
		presse.emit("rafale")
	if _temps >= float(fiche["annonce_s"]):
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


func _sur_mort() -> void:
	_oublier_l_ombre()
	_depart = global_position
	_passer(Etat.VAINCU)
	corps.poser("vol", 0.4)
	vaincu.emit()

extends Node3D
## =============================================================================
## maison_attaquee.gd — Les ennemis cassent la maison pour atteindre le héros
## =============================================================================
## Système « maison_attaquee », posé par construction.gd ; réglages : « attaque » dans
## data/construction.json. Sans lui, une pièce close est un abri et ils renoncent.
##
## Le héros dedans, leurs chemins traversent les murs : par une porte ouverte sinon par une
## porte fermée, sinon par un mur ("detour_m"). Arrêtés, ils frappent. Une pièce frappée
## se fend, puis tombe avec le toit qu'elle portait ; ses matériaux sont perdus. Une
## charge (éléphant) la casse d'un coup. Laissée tranquille, elle se remet seule.
##
## Le héros parti, ils ne touchent à rien.

## Une pièce est tombée ([param piece] : "mur" ou "porte"). [param perdues] : combien ne
## tiennent plus, elle comprise.
signal tombee(piece: String, perdues: int)
signal coffre_attaque

const Plan := preload("res://scripts/plan_maison.gd")
const Navigation := preload("res://scripts/navigation_ennemis.gd")
const Bulle := preload("res://scripts/bulle_monde.gd")
const Poussiere := preload("res://scripts/poussiere_de_pierre.gd")
const GardeDuCoffre := preload("res://scripts/garde_du_coffre.gd")
const Fissures := preload("res://scripts/fissures.gd")
const CRANS := 3          # une pièce se fend deux fois, puis tombe
const NOMS := {"mur": "un mur", "porte": "la porte"}

var reglages: Dictionary
var maison: Node3D        # maison.gd

var _usure := {}          # place -> part de la solidité perdue, de 0 à 1
var _calme := {}          # place -> secondes depuis le dernier coup
var _fissures := {}       # place -> MeshInstance3D
var _tombent := {}        # place -> vrai : elle tombe à la fin de cette image
var _trous := {}          # place -> passage laissé par une pièce tombée
var _cles: Array[String] = []
var _garde: Node          # garde_du_coffre.gd, tant que la maison a un coffre


func _init() -> void:
	name = "Attaque"


func _ready() -> void:
	add_to_group(Navigation.OUVERTURES)


func _process(delta: float) -> void:
	for ou: Vector3i in _calme.keys():
		_calme[ou] += delta
		if _calme[ou] >= float(reglages["se_refait_s"]):
			_oublier(ou)


# --- Les coups -----------------------------------------------------------------------

## Un ennemi arrêté par cette pièce la frappe (ennemi.gd). Seul, il met "tient_s" secondes
## à la casser ; à deux, deux fois moins. Faux s'il n'a pas à le faire : il rentre chez lui,
## ou il longe ce mur en allant vers la porte.
func forcer(ou: Vector3i, delta: float, ennemi: Node3D) -> bool:
	if not ou.z in Plan.BORDS or _tombent.has(ou) or maison.porte_ouverte(ou) or not _heros_dedans() \
			or ennemi.etat == ennemi.Etat.RETOUR or not _cle(ou) in ennemi._navigation.passages_sur(ennemi._chemin):
		return false
	var piece: String = maison.plan.pieces[ou]["piece"]
	var avant := floori(_usure.get(ou, 0.0) * CRANS)
	_usure[ou] = _usure.get(ou, 0.0) + delta / float(reglages["tient_s"][piece])
	_calme[ou] = 0.0
	if _usure[ou] >= 1.0:
		_laisser_tomber(ou, maison.repere_du_bord(ou).origin - ennemi.global_position)
	elif floori(_usure[ou] * CRANS) > avant:
		_fendre(ou)
	return true


## Une charge : la pièce tombe d'un coup. Vrai si c'est fait.
func encaisser(ou: Vector3i, force: int, direction: Vector3) -> bool:
	if force <= 0 or not ou.z in Plan.BORDS or _tombent.has(ou) or not _heros_tout_pres(ou):
		return false
	_laisser_tomber(ou, direction)
	return true


## Vrai s'il lui manque de la solidité : elle ne se reprend pas en plein combat.
func abimee(ou: Vector3i) -> bool:
	return _usure.has(ou) or is_instance_valid(_garde) and ou == maison.plan.place_du_meuble("coffre") \
		and _garde.cible.pv < _garde.cible.pv_max


## La part de solidité qu'il lui reste, de 1 à 0.
func solidite(ou: Vector3i) -> float:
	return 1.0 - _usure.get(ou, 0.0)


## De combien elle s'est abîmée : de 0 (rien ne se voit) à CRANS - 1.
func cran(ou: Vector3i) -> int:
	return mini(floori(_usure.get(ou, 0.0) * CRANS), CRANS - 1)


func _heros() -> Node3D:
	return get_tree().get_first_node_in_group("joueur") as Node3D


func _heros_dedans() -> bool:
	return _heros() != null and maison.se_force(_heros().global_position)


func _heros_tout_pres(ou: Vector3i) -> bool:
	return _heros() != null and Bulle.distance_a_plat(_heros().global_position, Plan.centre(ou)) <= float(reglages["charge_heros_m"])


## Le coffre de la maison (maison.gd) : des ennemis s'en prennent à lui. Détruit, il ne perd
## rien : son contenu est celui du coffre du château, et se retrouve dans le suivant.
func garder_le_coffre(coffre: Node3D) -> void:
	var garde := GardeDuCoffre.new()
	garde.reglages = reglages["coffre"]
	garde.maison = maison
	garde.attaque_commencee.connect(func() -> void:
		_noter("le coffre est attaqué")
		coffre_attaque.emit())
	garde.detruit.connect(_detruire_le_coffre.bind(coffre.get_meta("place")), CONNECT_DEFERRED)
	coffre.add_child(garde)
	_garde = garde


func _detruire_le_coffre(ou: Vector3i) -> void:
	if not maison.plan.pieces.has(ou):
		return
	var repere: Transform3D = maison.repere_du_meuble("coffre", ou, maison.plan.pieces[ou]["tour"], maison.plan.niveau(ou))
	_poussiere(repere, 1.5, 10)
	_son("arbre_tombe", repere.origin)
	maison.plan.pieces.erase(ou)
	_noter("le coffre est détruit, %d case(s) d'objets gardée(s)" % get_node("/root/Sauvegarde").coffre.places_prises())
	tombee.emit("coffre", 1)


# --- Se fendre, tomber, se remettre ------------------------------------------------------

func _fendre(ou: Vector3i) -> void:
	_effacer_les_fissures(ou)
	if not maison.montrer_l_usure(ou):
		_tracer_les_fissures(ou)
	var repere: Transform3D = maison.repere_du_bord(ou)
	_son("coup_de_pioche", repere.origin)
	_poussiere(repere, 1.0, 6)
	_eclats(repere, -repere.basis.z, 7)
	_noter("%s se fend (%d sur %d)" % [_nom(ou), cran(ou), CRANS])


func _tracer_les_fissures(ou: Vector3i) -> void:
	var hasard := RandomNumberGenerator.new()
	hasard.seed = hash(ou)
	# Une porte se fend sur son battant, plus mince que le mur.
	var porte: bool = maison.plan.pieces[ou]["piece"] == "porte"
	var demi: float = maison.PASSAGE.x / 2.0 if porte else Plan.CASE / 2.0 - 0.15
	var haut := 2.4 if porte else 3.2
	var epaisseur: float = 0.1 if porte else maison.EPAISSEUR_MUR / 2.0
	var depart := PackedVector2Array()  # huit fentes, toutes du même point
	depart.resize(10)
	depart.fill(Vector2(hasard.randf_range(-0.5, 0.5), haut))
	var vue := Fissures.tracer(hasard, depart, Fissures.eventail, Vector2(1.7, 3.6) * (0.5 + 0.4 * cran(ou)),
		Rect2(-demi, 0.1, demi * 2.0, haut + 0.3), func(_hauteur: float) -> float: return epaisseur)
	add_child(vue)
	vue.global_transform = maison.repere_du_bord(ou)
	_fissures[ou] = vue


# Pas tout de suite : l'ennemi regarde encore ce qui l'arrête.
func _laisser_tomber(ou: Vector3i, vers: Vector3) -> void:
	_tombent[ou] = true
	_tomber.call_deferred(ou, vers)


func _tomber(ou: Vector3i, vers: Vector3) -> void:
	_tombent.erase(ou)
	if not maison.plan.pieces.has(ou):
		return  # reprise par le joueur entre-temps
	var nom := _nom(ou)
	var piece: String = maison.plan.pieces[ou]["piece"]
	var repere: Transform3D = maison.repere_du_bord(ou)
	_eclats(repere, vers, 34)
	_poussiere(repere, 2.0, 12)
	_son("arbre_tombe", repere.origin)
	_trous[ou] = _passage(ou, piece)
	var perdues: Array[Vector3i] = maison.plan.casser(ou)
	for autre in perdues:
		_oublier(autre)
	_noter("%s tombe, %d pièce(s) perdue(s)" % [nom, perdues.size()])
	tombee.emit(piece, perdues.size())


func _oublier(ou: Vector3i) -> void:
	var se_voyait := cran(ou) > 0
	_usure.erase(ou)
	_calme.erase(ou)
	_effacer_les_fissures(ou)
	if se_voyait and maison.plan.pieces.has(ou):
		maison.montrer_l_usure(ou)
		_noter("%s se remet" % _nom(ou))


func _effacer_les_fissures(ou: Vector3i) -> void:
	if _fissures.has(ou):
		_fissures[ou].queue_free()
		_fissures.erase(ou)


func _nom(ou: Vector3i) -> String:
	return NOMS[maison.plan.pieces[ou]["piece"]]


func _noter(texte: String) -> void:
	get_node("/root/Debug").noter("maison", texte)


func _son(evenement: String, ou: Vector3) -> void:
	var sons := get_node_or_null("/root/Sons")
	if sons != null:
		sons.jouer(evenement, ou)


func _poussiere(repere: Transform3D, large: float, bouffees: int) -> void:
	var nuage := Poussiere.souffler(self, Vector3.ZERO, Vector3(1.1, 1.3, 0.3), bouffees, large, Vector3.ZERO, 2.0, Poussiere.TERRE)
	nuage.global_transform = repere.translated_local(Vector3.UP * 1.5)


# Des morceaux du mur, dans le sens du coup.
func _eclats(repere: Transform3D, vers: Vector3, combien: int) -> void:
	var pierres := CPUParticles3D.new()
	pierres.mesh = maison.debris()
	pierres.amount = combien
	pierres.lifetime = 1.4
	pierres.one_shot = true
	pierres.explosiveness = 0.95
	pierres.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	pierres.emission_box_extents = Vector3(Plan.CASE * 0.42, 1.4, 0.15)
	pierres.direction = repere.basis.inverse() * vers.normalized() + Vector3.UP * 0.4
	pierres.spread = 30.0
	pierres.gravity = Vector3.DOWN * 16.0
	pierres.initial_velocity_min = 1.5
	pierres.initial_velocity_max = 5.0
	pierres.angular_velocity_min = -250.0
	pierres.angular_velocity_max = 250.0
	pierres.scale_amount_min = 0.5
	pierres.scale_amount_max = 1.2
	add_child(pierres)
	pierres.global_transform = repere.translated_local(Vector3.UP * 1.8)
	pierres.finished.connect(pierres.queue_free)
	pierres.emitting = true


# --- Les chemins des ennemis --------------------------------------------------------------

## La maison a changé (maison.gd, redessiner()).
func actualiser() -> void:
	for ou: Vector3i in _usure.keys():
		if not maison.plan.pieces.has(ou):
			_oublier(ou)
	for ou: Vector3i in _trous.keys():
		if maison.plan.pieces.has(ou) or not Plan.cases_de(ou).any(maison.plan.a_un_sol):
			_trous.erase(ou)  # rebâtie, ou plus de maison ici
	ouvrir_les_chemins()


## Pour la carte des chemins, toute la maison est pleine (maison.gd, ajouter_aux_chemins()) :
## on y passe par des raccourcis, un par mur d'une pièce close. Appelé aussi par une carte
## qui vient de naître (navigation_ennemis.gd).
func ouvrir_les_chemins() -> void:
	var passages := {}
	for ou: Vector3i in maison.plan.pieces:
		if ou.z in Plan.BORDS and maison.borde_une_piece_close(ou):
			passages[ou] = _passage(ou, maison.plan.pieces[ou]["piece"])
	passages.merge(_trous)
	var cles: Array[String] = []
	for ou: Vector3i in passages:
		cles.append(_cle(ou))
	for ou: Vector3i in _fissures:
		_fissures[ou].visible = not maison.porte_ouverte(ou)
	for navigation: Node in get_tree().get_nodes_in_group(Navigation.GROUPE):
		for cle in _cles:
			if not cle in cles:
				navigation.fermer_passage(cle)
		for ou: Vector3i in passages:
			var p: Dictionary = passages[ou]
			navigation.ouvrir_passage(_cle(ou), p["milieu"], p["travers"], p["cote"],
				0.0 if _trous.has(ou) else p["detour"])
			# Un mur se casse, mais la porte d'abord. Certaines cartes de chemins n'ont pas de murs.
			if not _trous.has(ou) and maison.plan.pieces[ou]["piece"] == "mur" and navigation.has_method("murer"):
				navigation.murer(_cle(ou))
	_cles = cles


func _cle(ou: Vector3i) -> String:
	return "maison %s" % ou


func _passage(ou: Vector3i, piece: String) -> Dictionary:
	var repere: Transform3D = maison.repere_du_bord(ou)
	var detour: Dictionary = reglages["detour_m"]
	var large: float = maison.PASSAGE.x if piece == "porte" else Plan.CASE
	return {"milieu": repere.origin, "travers": repere.basis.z * maison.EPAISSEUR_MUR / 2.0,
		"cote": repere.basis.x * large / 2.0,
		"detour": float(detour["mur"]) if piece == "mur" else 0.0 if maison.porte_ouverte(ou) else float(detour["porte"])}

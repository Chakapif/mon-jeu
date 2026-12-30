extends Node
## =============================================================================
## couvee.gd — Un moment du combat : Cethiel appelle deux créatures à elle
## =============================================================================
## Un gardien et un voleur de runes, une seule fois, dans le moment qui porte « couvee »
## (duel_dragons.json, « moments »). Le gardien vivant, la roche de Cethiel reste fermée, quoi
## qu'on fasse. Le voleur abattu près d'elle, gardien tombé, ses runes éclatent sur elle et
## l'ouvrent : plus il en portait, plus longtemps.
## « corps » (« dragonnets » du même fichier) dit qui ils sont :
##   infernaux  elle crache ses météorites, et ils sortent de deux cratères (infernal_de_cethiel.gd) ;
##   petits     deux petits dragons, à ses côtés (dragonnet.gd).
## Système « dragonnets » : éteint, ce moment n'existe pas (moments_dragons.gd).

const Dragonnet := preload("res://scripts/dragonnet.gd")
const Meteorite := preload("res://scripts/meteorite.gd")
const SYSTEME := "dragonnets"
const OUVRE := "runes volées"
const REESSAIE_S := 0.5   # elle n'a pas pu cracher (héros étourdi, coincé entre des feux) : elle recommence
const ESSAIS := 4         # puis deux météorites tombent à côté d'elle, sans salve
const SOUS_LE_HEROS := 0  # rang de la boule qui vise le héros : personne n'en sort

var duel: Node                # duel_dragons.gd
var _petits: Array[Node3D] = []
var _dans := -1.0             # secondes avant qu'ils arrivent
var _fauches := []            # par la charge en cours
var _attendus := []           # les rôles qui sortiront des prochains cratères
var _chutes: Array[Node3D] = []  # les météorites tombées sans salve
var _essais := 0
var _calme := 0.0             # secondes avant qu'un des deux infernaux puisse frapper


func _ready() -> void:
	name = "Couvee"
	duel.moments.passe.connect(_sur_un_moment)


static func active() -> bool:
	return Catalogue.systeme_actif(SYSTEME)


func vivants() -> Array:
	return _petits.filter(func(p: Variant) -> bool: return is_instance_valid(p) and p.est_vivant())


func _de(role: int) -> Node3D:
	for petit: Node3D in vivants():
		if petit.role == role:
			return petit
	return null


## Le gardien vit : rien n'ouvre la roche de sa mère.
func protege() -> bool:
	return _de(Dragonnet.Role.GARDIEN) != null


## Celui que le héros a intérêt à abattre d'abord, ou null.
func a_abattre() -> Node3D:
	var gardien := _de(Dragonnet.Role.GARDIEN)
	return gardien if gardien != null else _de(Dragonnet.Role.VOLEUR)


func _sur_un_moment(_rang: int, _nom: String) -> void:
	_renvoyer()
	if duel.moments.en_cours().get("couvee", false):
		_dans = float(duel.reglages["passage_s"])


func _renvoyer() -> void:
	_dans = -1.0
	_attendus.clear()
	_chutes.clear()  # plus personne n'en sortira
	_essais = 0
	var partants := vivants()
	_petits.clear()
	for petit: Node3D in partants:
		petit.partir()
	if not partants.is_empty():
		duel.noter("les petits s'en vont (%d)" % partants.size())


func _physics_process(delta: float) -> void:
	if not is_instance_valid(duel.cethiel) or not duel.cethiel.est_vivant() or not duel.cethiel.en_combat():
		if _dans > 0.0 or not _petits.is_empty() or not _attendus.is_empty() or not _chutes.is_empty():
			_renvoyer()
		return
	_calme -= delta
	if _dans > 0.0:
		_dans -= delta
		if _dans <= 0.0:
			if duel.reglages["dragonnets"]["corps"] == "infernaux":
				_cracher()
			else:
				_appeler()
	elif not _attendus.is_empty() and not duel.cethiel._salve.en_cours():
		_recommencer()  # la salve s'est arrêtée avant leurs cratères
	_faucher()


# --- Des infernaux, sortis des cratères ----------------------------------------------------

func _cracher() -> void:
	var salve: Node = duel.cethiel._salve
	if not salve.tombee.is_connected(_sur_une_boule_tombee):
		salve.tombee.connect(_sur_une_boule_tombee)
	if not salve.en_cours() and salve.lancer():
		_attendus = [Dragonnet.Role.GARDIEN, Dragonnet.Role.VOLEUR]
		duel.noter("Cethiel crache ses météorites : deux infernaux vont en sortir")
		return
	_recommencer()


func _recommencer() -> void:
	_essais += 1
	if _essais < ESSAIS and _attendus.size() != 1:
		_attendus.clear()
		_dans = REESSAIE_S
		return
	if _attendus.is_empty():
		_attendus = [Dragonnet.Role.GARDIEN, Dragonnet.Role.VOLEUR]
	duel.noter("pas la place pour ses météorites : elles tombent à côté d'elle")
	while not _attendus.is_empty():
		var role: int = _attendus.pop_front()
		var ou := _a_cote_d_elle(role)
		var chute := Meteorite.lancer(duel.cethiel.get_parent(), ou, _reglages_du_cratere().merged({"annonce_s": duel.reglages["meteorites"]["annonce"]}, true))
		_chutes.append(chute)
		chute.tombee.connect(func(_touches: Array) -> void:
			if _chutes.has(chute):
				_chutes.erase(chute)
				_faire_sortir(role, ou))


func _sur_une_boule_tombee(rang: int, centre: Vector3) -> void:
	if rang != SOUS_LE_HEROS and not _attendus.is_empty():
		_ouvrir_le_cratere(_attendus.pop_front(), centre)


# Le cratère des météorites de la carte, sans sa chute : la boule de Cethiel vient de tomber là.
func _ouvrir_le_cratere(role: int, ou: Vector3) -> void:
	Meteorite.lancer(duel.cethiel.get_parent(), ou, _reglages_du_cratere().merged({"annonce_s": 0.0, "blesse": []}, true))
	_faire_sortir(role, ou)


func _reglages_du_cratere() -> Dictionary:
	var fiche: Dictionary = duel.reglages["dragonnets"]["infernaux"]
	return {"rayon_m": fiche["cratere_m"], "cratere_s": fiche["cratere_s"], "part_de_vie": duel.reglages["dragonnets"]["morsure_part"]}


func _faire_sortir(role: int, ou: Vector3) -> void:
	# load : son script connaît le duel, qui connaît la couvée.
	var infernal: Node3D = load("res://scripts/duel_dragons/infernal_de_cethiel.gd").faire_surgir(duel, role, ou)
	_petits.append(infernal)
	duel.noter("un infernal sort d'un cratère : le %s" % infernal._nom_du_role())


## Un seul frappe à la fois : à deux, ils n'attaquent pas plus souvent qu'un seul.
func a_son_tour() -> bool:
	return _calme <= 0.0


func a_frappe(_zone: Dictionary) -> void:
	_calme = float(duel.reglages["dragonnets"]["infernaux"]["repos_s"])


# --- Ou deux petits dragons ------------------------------------------------------------------

func _a_cote_d_elle(role: int) -> Vector3:
	var mere: Node3D = duel.cethiel
	var cote: Vector3 = mere.avant().cross(Vector3.UP) * (float(mere.rayon_corps) + 2.0) * (1.0 if role == Dragonnet.Role.GARDIEN else -1.0)
	return duel.attaques._sol(mere.global_position + cote + Vector3.UP * 4.0)


func _appeler() -> void:
	var mere: Node3D = duel.cethiel
	for role: int in [Dragonnet.Role.GARDIEN, Dragonnet.Role.VOLEUR]:
		_petits.append(Dragonnet.faire_surgir(duel, role, _a_cote_d_elle(role) + Vector3.UP))
	duel.attaques._jouer_son("rugissement", mere.global_position)
	duel.noter("Cethiel appelle deux petits : un gardien et un voleur de runes")


# Attirée sur eux, la charge de leur mère les renverse.
func _faucher() -> void:
	var mere: Node3D = duel.cethiel
	if mere.phase != mere.Phase.CHARGE:
		_fauches.clear()
		return
	for petit: Node3D in vivants():
		if not petit in _fauches and mere.distance_bord(petit.global_position) < 1.0:
			_fauches.append(petit)
			duel.noter("la charge de Cethiel fauche le %s" % petit._nom_du_role())
			petit.fauche()


## Appelé par un petit qui meurt, ses runes encore sur lui.
func tombe(petit: Node3D) -> void:
	if _dans < 0.0 and not petit in _petits:
		return
	duel.noter("le %s tombe" % petit._nom_du_role())
	if petit.role != Dragonnet.Role.VOLEUR or petit.portees == 0 or protege():
		return
	var fiche: Dictionary = duel.reglages["dragonnets"]
	if duel.cethiel.distance_bord(petit.global_position) > float(fiche["eclate_a_m"]):
		duel.noter("ses runes éclatent trop loin d'elle")
		return
	duel.coups.se_blesser("cethiel", float(fiche["blesse_part_par_rune"]) * petit.portees, OUVRE)
	duel.ouvrir_la_roche(float(fiche["ouvre_s_par_rune"]) * petit.portees, OUVRE)


## Ce qu'ils annoncent au sol : [zone, dans combien de secondes].
func menaces() -> Array:
	var liste := vivants().filter(func(p: Node3D) -> bool: return p.menace()).map(
			func(p: Node3D) -> Array: return [p.dans_la_zone, p.dans_combien()])
	for chute: Node3D in _chutes:
		liste.append([chute.dans_la_zone, maxf(float(chute.reglages["annonce_s"]) - chute.temps, 0.0)])
	return liste

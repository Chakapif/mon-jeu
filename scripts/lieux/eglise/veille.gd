extends Node
## =============================================================================
## veille.gd — Un Veillé : du bois tant qu'on le regarde, et debout dès qu'on ne le voit plus
## =============================================================================
## Posé sur un ennemi ordinaire, il le tient à la place de son comportement (« gestes »
## d'ennemi.gd). Vu à l'écran (regard.gd), il est figé et nos coups ricochent.
##
## Hors de la vue, il va se mettre entre la lampe et le héros : c'est son ombre qui frappe.
## Elle s'allonge sur le plancher et sur le mur d'en face, lève le bras, puis l'abat sur
## toute sa longueur. Il est donc toujours possible de la voir venir en tournant le dos à la
## lampe, et de lui-même en la regardant.
##
## Vu à la fin de son geste, ou juste après, le bras planté dans le plancher, il est fendu :
## tous les coups passent, un moment. Vu trop tôt, il reste dur, le bras à demi levé.
##
## Réglages : « veille » de data/lieux_vivants/eglise_noire.json.

const CHOC := preload("res://scenes/effets_zone/choc.tscn")
const Effets := preload("res://scripts/effets_sorts.gd")
const GestesRepris := preload("res://scripts/lieux/gestes_repris.gd")
const RegleDegats := preload("res://scripts/regle_degats.gd")
const GROUPE := &"veilles_de_l_eglise"
const ASSISE := "banc/Sit_Chair_Idle"
const NOM_DU_COUP := "ombre abattue"
const BLOQUE_S := 0.3

enum Temps { ASSIS, RODE, LEVE, PLANTE, FENDU }

signal temps_change(nouveau: Temps)

var temps := Temps.ASSIS
var vu := false
var regles: Dictionary
## Où il se lèvera : faux tant que personne n'est entré assez loin.
var eveille := false

var _corps: CharacterBody3D
var _lieu: Node3D
var _reste := 0.0
var _recharge := 0.0
var _hors_de_vue := 0.0   # secondes depuis qu'on ne le voit plus
var _depart := Vector3.ZERO
var _sens := Vector3.BACK
var _longueur := 0.0
var _effet: Node3D
var _bloque := 0.0
var _cote := 1.0
var _detour := 0.0


func preparer(corps: CharacterBody3D, lieu: Node3D, attente_s: float) -> void:
	_corps = corps
	_lieu = lieu
	regles = lieu.fiche["veille"]
	_recharge = attente_s
	name = "Veille"
	corps.add_child(self)
	corps.add_to_group(GROUPE)
	corps.gestes.insert(0, self)
	corps.inebranlable = true
	corps.route = null
	corps.vitesse = regles["vitesse"]
	corps.coup_subi = _encaisser
	corps.mort.connect(_oublier_le_coup)
	GestesRepris.charger(corps.lecteur, corps.modele_racine, "banc", ["Sit_Chair_Idle"], ["Sit_Chair_Idle"])
	corps.lecteur.play(ASSISE)
	corps.lecteur.advance(0.0)
	corps.lecteur.speed_scale = 0.0
	corps.modele_racine.position.y = regles["assis_y_m"]


# --- Pour le lieu, le pilote et les tests -----------------------------------------------------

func tombe_dans() -> float:
	return _reste if temps == Temps.LEVE else INF


func frappe() -> bool:
	return temps == Temps.LEVE


## Ce que son ombre touchera : le même calcul que les dégâts.
func touche(point: Vector3) -> bool:
	if temps != Temps.LEVE:
		return false
	var ecart := point - _depart
	if absf(ecart.y) > 2.0:
		return false
	ecart.y = 0.0
	var loin := ecart.dot(_sens)
	return loin >= 0.0 and loin <= _longueur and (ecart - _sens * loin).length() <= float(regles["ombre_large_m"]) / 2.0


func tient() -> bool:
	return true


func annuler() -> bool:
	return false


# --- À chaque image -----------------------------------------------------------------------------

## Appelé par ennemi.gd. Toujours vrai : il ne décide de rien lui-même.
func tenir(delta: float) -> bool:
	vu = _lieu.voit(_corps)
	_hors_de_vue = 0.0 if vu else _hors_de_vue + delta
	# Il attend un instant après avoir quitté l'écran : jamais un pas au bord de l'image.
	var libre := _hors_de_vue >= float(regles["attend_s"])
	_corps.velocity = Vector3(0.0, 0.0 if _corps.is_on_floor() else _corps.velocity.y - _corps.gravite * delta, 0.0)
	match temps:
		Temps.ASSIS:
			# Assis, il ne tombe pas : sinon sa chute s'accumule et il passe au travers du plancher en se levant.
			_corps.velocity = Vector3.ZERO
			if eveille and libre and _lieu.heros != null:
				_se_lever()
			return true
		Temps.RODE:
			_recharge = maxf(_recharge - delta, 0.0)
			if libre:
				_roder(delta)
			else:
				_figer()
		Temps.LEVE:
			_lever(delta, libre)
		Temps.PLANTE:
			_figer()
			_reste -= delta
			if vu:
				_se_fendre()
			elif _reste <= 0.0:
				_reprendre()
		Temps.FENDU:
			_figer()
			_reste -= delta
			if _reste <= 0.0:
				_reprendre()
	_corps.move_and_slide()
	return true


func _se_lever() -> void:
	_corps.velocity = Vector3.ZERO
	_corps.modele_racine.position.y = 0.0
	# Devant son banc, pas dedans.
	_corps.global_position += _corps.modele_racine.global_basis.z.normalized() * float(regles["devant_le_banc_m"])
	_passer(Temps.RODE)
	_lieu.regle("levé")
	_lieu.noter("un Veillé s'est levé, sans être vu")


# Vers sa place : sur la ligne de la lampe au héros, du côté de la lampe.
func _roder(delta: float) -> void:
	var heros: Node3D = _lieu.heros
	if heros == null:
		_figer()
		return
	var but: Vector3 = _lieu.place_pour_frapper(self, _corps, heros)
	var vers := but - _corps.global_position
	vers.y = 0.0
	if vers.length() <= float(regles["en_place_m"]):
		_corps.lecteur.speed_scale = 0.0
		_corps._regarder(_a_plat(heros.global_position - _corps.global_position))
		if _recharge <= 0.0 and _lieu.peut_frapper(self):
			_commencer(heros)
		return
	var sens := vers.normalized()
	if _detour > 0.0:
		_detour -= delta
		sens = sens.rotated(Vector3.UP, _cote * PI / 2.6)
	_corps._jouer(_corps.anim_poursuite)
	_corps.velocity.x = sens.x * _corps.vitesse
	_corps.velocity.z = sens.z * _corps.vitesse
	_corps._regarder(sens)
	# Un poteau ou un banc devant lui : il le contourne, d'un côté puis de l'autre.
	_bloque = _bloque + delta if _corps.is_on_wall() else 0.0
	if _bloque > BLOQUE_S:
		_bloque = 0.0
		_detour = 0.5
		_cote = -_cote


func _commencer(heros: Node3D) -> void:
	_sens = _a_plat(heros.global_position - _corps.global_position).normalized()
	_depart = _corps.global_position
	_longueur = _lieu.jusqu_au_mur(_depart, _sens, float(regles["ombre_longue_m"]))
	_reste = regles["annonce_s"]
	_passer(Temps.LEVE)
	_effet = CHOC.instantiate()
	_effet.boss = regles["matiere"]
	_effet.geste = "esquiver"
	_effet.forme = regles["trace"]
	_lieu.add_child(_effet)
	var zone: Array = _effet.bande(Vector3.ZERO, _sens, regles["ombre_large_m"], _longueur)
	_effet.annoncer(Transform3D(Basis.IDENTITY, _depart), zone[0], zone[1], _depart)
	_corps._regarder(_sens)
	_corps._jouer(_corps.anim_attaque, true)
	_cadence_du_geste()
	get_node("/root/Sons").jouer("coup_annonce", _depart)
	_ecrire("lève son ombre vers le héros : %.1f m de long, %.1f s pour en sortir" % [_longueur, _reste])
	get_node("/root/Debug").noter_attaque(_corps, NOM_DU_COUP, _reste + 0.3)


# Vu trop tôt, son geste s'arrête où il en est et reprendra ; vu tard, il est fendu.
func _lever(delta: float, libre: bool) -> void:
	if vu and 1.0 - _reste / float(regles["annonce_s"]) >= float(regles["fend_des_part"]):
		_oublier_le_coup()
		_se_fendre()
		return
	if not libre:
		_figer()
		return
	_cadence_du_geste()
	_reste -= delta
	if is_instance_valid(_effet):
		_effet.suivre(1.0 - maxf(_reste, 0.0) / float(regles["annonce_s"]))
	if _reste <= 0.0:
		_abattre()


func _abattre() -> void:
	if is_instance_valid(_effet):
		_effet.frapper()
	_effet = null
	var touches := 0
	for heros: Node3D in get_tree().get_nodes_in_group("joueur"):
		var combat := heros.get_node_or_null("CombatJoueur")
		if combat == null or not combat.est_vivant() or not touche(heros.global_position):
			continue
		touches += 1
		var maximum: int = get_node("/root/Joueur").personnage.pv_max_sans_equipement()
		get_node("/root/Debug").annoncer_attaque(_corps, NOM_DU_COUP)
		var degats := roundi(maximum * _corps.force * RegleDegats.avant_armure(
			float(regles["degats_part"]), _corps.rarete_de_reference()))
		combat.recevoir_degats(degats, true, _corps.personnage.obtenir_nom())
		_ecrire("son ombre touche le héros : %d dégâts avant armure, il lui reste %d" % [degats, get_node("/root/Joueur").personnage.obtenir_pv()])
	get_node("/root/Sons").jouer("coup_annonce_impact", _depart)
	_lieu.regle("touché" if touches > 0 else "esquivé")
	if touches == 0:
		_ecrire("son ombre s'abat sans toucher : esquivée")
	_reste = regles["plante_s"]
	_passer(Temps.PLANTE)


func _se_fendre() -> void:
	_reste = regles["fendu_s"]
	_passer(Temps.FENDU)
	_lieu.regle("fendu")
	_ecrire("vu le bras planté : fendu %.1f s, les coups passent" % _reste)
	get_node("/root/Sons").jouer("rocher_casse", _corps.global_position)
	_lieu.eclats(_corps.global_position + Vector3.UP * 1.3, 10)


func _reprendre() -> void:
	_recharge = regles["recharge_s"]
	_passer(Temps.RODE)


# --- Ce qu'il encaisse ----------------------------------------------------------------------------

func _encaisser(_ennemi: Node, montant: int) -> int:
	if temps == Temps.FENDU:
		_ecrire("fendu, il encaisse %d (vie %d)" % [montant, _corps.personnage.obtenir_pv() - montant])
		return montant
	_lieu.regle("ricoché")
	_ecrire("figé, le coup ricoche (%d perdus)" % montant)
	var point := _corps.global_position + Vector3.UP * 1.3
	Effets.etincelle(_lieu, point)
	get_node("/root/Sons").jouer("blocage", point)
	return 0


func _oublier_le_coup() -> void:
	if is_instance_valid(_effet):
		_ecrire("son ombre s'efface avant de s'abattre")
		_effet.annuler()
	_effet = null


# Retiré de la carte en plein geste : son ombre part avec lui.
func _exit_tree() -> void:
	if is_instance_valid(_effet):
		_effet.queue_free()


## Une ligne au journal de partie : ce qu'il fait, où il est.
func _ecrire(quoi: String) -> void:
	var ici: Vector3 = _lieu.to_local(_corps.global_position)
	_lieu.noter("Veillé %d %s, à (%.1f ; %.1f)" % [_lieu.veilles.find(self) + 1, quoi, ici.x, ici.z])


func _figer() -> void:
	_corps.lecteur.speed_scale = 0.0


# Le bras touche le sol quand l'annonce finit, quelle que soit sa durée.
func _cadence_du_geste() -> void:
	_corps.lecteur.speed_scale = float(regles["impact_s"]) / float(regles["annonce_s"])


func _passer(nouveau: Temps) -> void:
	temps = nouveau
	temps_change.emit(nouveau)


func _a_plat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)

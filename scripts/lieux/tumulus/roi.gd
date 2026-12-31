extends Node
## =============================================================================
## roi.gd — Le roi du tumulus : il ne suit que sa couronne
## =============================================================================
## Posé sur un ennemi ordinaire, il le tient à la place de son comportement (« gestes »
## d'ennemi.gd). Il marche vers sa couronne et frappe là où elle est : dans la main d'un
## voleur, sur un tombeau. De face il encaisse presque tout ; de dos, ou l'arme prise dans
## la pierre, plus rien ne le protège. S'il la trouve par terre, il la remet : il s'en
## prend alors au héros, coup d'épée à parer puis coup à esquiver. Une parade, ou assez de
## coups, et elle tombe de nouveau.
##
## Trois temps (« acte ») : seul contre son voleur ; puis sa garde se relève et le protège
## tant qu'un tombeau tient ; puis seul de nouveau, il fait tomber la voûte (voute.gd).
##
## Un mort ne meurt pas du premier coup. Il s'écroule, sa couronne s'éteint, puis il se
## relève sans elle, une fois. Plus rien ne l'appâte : il enchaîne trois coups sur le héros,
## et son arme reste prise après le dernier. Une parade coupe la suite.
##
## Réglages : « roi » de data/lieux_vivants/tumulus.json.

const CHOC := preload("res://scenes/effets_zone/choc.tscn")
const Annonce := preload("res://scripts/effets_zone/annonce.gd")
const Effets := preload("res://scripts/effets_sorts.gd")
const GestesRepris := preload("res://scripts/lieux/gestes_repris.gd")
const Porteur := preload("res://scripts/lieux/porteur.gd")
const RegleDegats := preload("res://scripts/regle_degats.gd")
const CoupDore := preload("res://scripts/coup_dore.gd")
const LueurDAnnonce := preload("res://scripts/lieux/lueur_d_annonce.gd")
const Voute := preload("res://scripts/lieux/tumulus/voute.gd")
const GARDES := &"gardes_du_tumulus"
const ASSISE := "trone/Sit_Chair_Idle"
const DETOUR_S := 0.55
const ENFERME_M := 1.5     # moins de place que cela de tous les côtés : il saute par-dessus
const SAUT_HAUT_M := 1.1   # un tombeau, sa dalle comprise, fait 0,98 m
const Calques := preload("res://scripts/calques.gd")

enum Temps { ASSIS, SE_LEVE, CHERCHE, ANNONCE, COINCE, RAMASSE, RECULE, APPELLE, EBRANLE, TOMBE }

## Il change de temps de combat : 2, sa garde se relève ; 3, il est seul ; 4, il s'est relevé.
signal acte_change(acte: int)

var temps := Temps.ASSIS
var acte := 1
var acte_du := 1         # celui où il passera dès qu'il aura les mains libres
var voute := Voute.new()
var coiffe := false      # sa couronne est sur sa tête
var regles: Dictionary
## Le combat lui-même, pour les tests : ce qu'il annonce en ce moment, "" sinon.
var coup := ""
var centre := Vector3.ZERO

var _roi: CharacterBody3D
var _couronne: Node3D
var _lieu: Node3D
var _trone: Transform3D
var _reste := 0.0
var _annonce_s := 1.0
var _sens := Vector3.BACK
var _effet: Node3D
var _lueur: Node3D       # celle du coup annoncé, dans le noir
var _attache: BoneAttachment3D
var _double := false
var _dernier := ""
var _suite := 0          # où il en est de ses coups, couronne en tête
var _fremit := false     # à terre, il a commencé à bouger
var _vise: Node3D        # celui que suit un coup à parer
var _perdu := 0.0        # part de vie perdue depuis qu'il l'a remise
var _place := Vector3.INF  # d'où il a donné son dernier coup
var _sur_place := 0        # coups donnés de là
var _ouvert := false     # arme prise dans un tombeau, ou sonné : rien ne le protège
var _fendre_dans := 0.0
var _ebranler_dans := 0.0
var _longueur := 0.0     # de la fente annoncée, jusqu'au mur
var _bloque := 0.0
var _detour := 0.0
var _cote := 1.0
var _sens_du_detour := Vector3.BACK
var _masque := -1        # ce qui l'arrête d'ordinaire, le temps d'un saut ; -1 : il ne saute pas
var _libre := 0.0        # secondes de marche sans obstacle
var _detours := 0        # de suite : chacun dure plus longtemps que le précédent
var _debout: Tween       # son corps qui quitte l'assise : arrêté s'il se rassoit avant la fin
var _traces: Array = []  # ses annonces et leurs restes au sol, effacés s'il est retiré (sans type : un effacé y reste)


func preparer(roi: CharacterBody3D, couronne: Node3D, lieu: Node3D, trone: Transform3D) -> void:
	_roi = roi
	_couronne = couronne
	_lieu = lieu
	_trone = trone
	regles = lieu.fiche["roi"]
	name = "Cerveau"
	roi.add_child(self)
	roi.gestes.insert(0, self)
	roi.inebranlable = true
	LueurDAnnonce.epargner(roi.modele_racine)
	roi.route = null  # la salle est ronde et vide : tout droit
	roi.vitesse = regles["vitesse"]
	roi.coup_subi = _encaisser
	roi.mort.connect(_sur_mort)
	GestesRepris.charger(roi.lecteur, roi.modele_racine, "trone", ["Sit_Chair_Idle", "Sit_Chair_StandUp", "PickUp"], ["Sit_Chair_Idle"])
	_prendre_ses_gestes(["2H_Melee_Attack_Slice", "1H_Melee_Attack_Slice_Diagonal", "Dodge_Backward", "Taunt_Longer"])
	voute.salle_m = lieu.fiche["butte"]["salle_m"]
	voute.lueur = lieu.fiche["lueur"]
	voute.blesser = _blesser_les_heros.bind(false, "voûte")
	lieu.add_child(voute)
	roi.tree_exiting.connect(voute.queue_free)
	# Le tumulus rendormi le remplace par un neuf : son coup annoncé ne doit pas rester au sol, les
	# dalles levées, les éclats en l'air et le bord doré autour du héros (vu sur la photo du 30/12).
	roi.tree_exiting.connect(_oublier_son_coup)
	_s_asseoir()


# Des gestes de son propre fichier, qu'ennemi.gd ne charge pas.
func _prendre_ses_gestes(noms: Array) -> void:
	var siens := AnimationLibrary.new()
	for autre: AnimationPlayer in _roi.modele_racine.find_children("*", "AnimationPlayer", true, false):
		for nom: String in noms:
			if autre.has_animation(nom) and not siens.has_animation(nom):
				siens.add_animation(nom, autre.get_animation(nom))
	_roi.lecteur.add_animation_library("roi", siens)


# --- Ce que le lieu lui demande ----------------------------------------------------------

func se_lever() -> void:
	if temps != Temps.ASSIS:
		return
	_passer(Temps.SE_LEVE, regles["se_leve_s"])
	_geste("trone/Sit_Chair_StandUp", 1.0)
	_roi.epargner("")
	_debout = _roi.create_tween()
	_debout.tween_property(_roi.modele_racine, "position", Vector3.ZERO, 0.45)  # ses pieds restent au sol
	_noter("se lève")
	_montrer_sa_vie(true)
	_aviver(1.2)


## Ce que le coup annoncé touche : le même calcul que les dégâts.
func touche(point: Vector3) -> bool:
	var ecart := point - centre
	if coup == "" or absf(ecart.y) > 2.5:
		return false
	ecart.y = 0.0
	var r: Dictionary = regles[coup]
	match coup:
		"fendre":
			var devant := ecart.dot(_sens)
			return devant >= 0.0 and devant <= _longueur and (ecart - _sens * devant).length() <= float(r["largeur_m"]) / 2.0
		"faucher":
			return ecart.length() <= float(r["rayon_m"]) and rad_to_deg(_sens.angle_to(ecart)) <= float(r["angle_deg"]) / 2.0
	return ecart.length() <= float(r["rayon_m"])


## Vrai si le coup annoncé se pare au bouclier.
func se_pare() -> bool:
	return coup == "trancher"


## Secondes avant que le coup tombe, INF s'il n'annonce rien.
func tombe_dans() -> float:
	return _reste if temps == Temps.ANNONCE else INF


## Vrai quand rien ne le protège : son arme est prise dans un tombeau, ou il est sonné.
func a_decouvert() -> bool:
	return temps == Temps.COINCE and _ouvert


# --- À chaque image ------------------------------------------------------------------------

## Appelé par ennemi.gd. Toujours vrai : il ne décide de rien lui-même.
func tenir(delta: float) -> bool:
	_roi.velocity = Vector3(0.0, 0.0 if _roi.is_on_floor() else _roi.velocity.y - _roi.gravite * delta, 0.0)
	_reste = maxf(_reste - delta, 0.0)
	_fendre_dans = maxf(_fendre_dans - delta, 0.0)
	_ebranler_dans = maxf(_ebranler_dans - delta, 0.0)
	match temps:
		Temps.ASSIS:
			_montrer_sa_vie(false)  # sa barre revient d'elle-même quand sa vie change
			return true
		Temps.EBRANLE:
			# L'arme touche le sol : elle y reste, et la voûte lâche ses pierres une à une.
			if _reste <= 0.0 and _roi.lecteur.speed_scale > 0.0:
				_roi.lecteur.speed_scale = 0.0
				get_node("/root/Sons").jouer("coup_annonce_impact", _roi.global_position)
				voute.s_ebranler(regles["ebranler"], _lieu.heros)
			elif _reste <= 0.0 and not voute.en_cours():
				_roi.lecteur.speed_scale = 1.0
				_passer(Temps.CHERCHE)
				_reculer()  # il est resté là longtemps : il arrache son arme et se dégage
		Temps.SE_LEVE, Temps.COINCE, Temps.APPELLE:
			if _reste <= 0.0:
				_roi.lecteur.speed_scale = 1.0
				_passer(Temps.CHERCHE)
		Temps.TOMBE:
			# Le coup le rejette en arrière pendant qu'il tombe.
			var r: Dictionary = regles["releve"]
			if _reste < INF and _reste > float(r["a_terre_s"]) - float(r["rejete_s"]):
				_roi.velocity.x = _sens.x * float(r["rejete_m"]) / float(r["rejete_s"])
				_roi.velocity.z = _sens.z * float(r["rejete_m"]) / float(r["rejete_s"])
			if _reste <= 0.0:
				_se_relever()
			elif _reste <= float(regles["releve"]["signe_s"]) and not _fremit:
				_fremir()
		Temps.CHERCHE:
			_chercher(delta)
		Temps.ANNONCE:
			if se_pare():
				centre = _roi.global_position
				_effet.accompagner(_vise, 1.0 - _reste / _annonce_s)
				_roi._regarder(_vise.global_position - centre)
			else:
				_effet.suivre(1.0 - _reste / _annonce_s)
			_lueur.suivre(1.0 - _reste / _annonce_s)
			if se_pare():
				_lueur.aller(centre)
			_avancer_dans_le_coup()
			if _reste <= 0.0:
				_abattre()
		Temps.RAMASSE:
			if not _couronne.libre():
				_passer(Temps.CHERCHE)  # on la lui a prise sous le nez
			elif _reste <= 0.0:
				_se_coiffer()
		Temps.RECULE:
			if _masque >= 0:
				_sauter(delta)
				return true
			_roi.velocity.x = _sens.x * float(regles["recul_vitesse"])
			_roi.velocity.z = _sens.z * float(regles["recul_vitesse"])
			if _reste <= 0.0:
				_roi.lecteur.speed_scale = 1.0
				_passer(Temps.CHERCHE)
	_roi.move_and_slide()
	return true


# Pour controles_ennemi.gd, comme coup_annonce.gd.
func tient() -> bool:
	return true


func annuler() -> bool:
	return false


func _chercher(delta: float) -> void:
	if acte_du > acte:
		_changer_d_acte()
		return
	if acte == 4:
		_enrager(delta)
		return
	if acte == 3 and _ebranler_dans <= 0.0 and _lieu.heros != null:
		if _sur_place > 0:
			_reculer()  # d'abord prendre du champ
		else:
			_ebranler()
		return
	if _sur_place >= int(regles["coups_sur_place"]):
		_reculer()
		return
	if coiffe:
		_poursuivre(delta)
		return
	var but := _couronne.global_position
	if _couronne.porteur != null:
		but = _couronne.porteur.get_parent().global_position
	var loin := _a_plat(but)
	if _lieu.un_garde_annonce():
		_approcher(delta, but)
		return
	var portee: float = regles["portee_m"]
	if _couronne.en_vol:
		_marcher(delta, but)
	elif _couronne.porteur != null:
		if loin > portee:
			_fendre_ou_marcher(delta, but)
		elif _dernier != "faucher" and _lieu.tirage.randf() < 0.4:
			_annoncer("faucher", _roi.global_position, but)
		else:
			_annoncer("abattre", but, but)
	elif _lieu.tombeau_a_ecraser(_couronne) != null:
		if loin > portee:
			_marcher(delta, but)
		else:
			_annoncer("abattre", but, but)
	elif loin > float(regles["pres_de_la_couronne_m"]):
		_marcher(delta, but)
	else:
		_passer(Temps.RAMASSE, regles["ramasse_s"])
		_geste("trone/PickUp", regles["ramasse_s"])


# Il a sa couronne : c'est au voleur qu'il en veut.
func _poursuivre(delta: float) -> void:
	var heros: Node3D = _lieu.heros
	if heros == null:
		return
	if _lieu.un_garde_annonce():
		_approcher(delta, heros.global_position)
		return
	var suite: Array = regles["suite_coiffe"]
	var prochain: String = suite[_suite % suite.size()]
	if _a_plat(heros.global_position) > float(regles[prochain]["part_a_m"]):
		_fendre_ou_marcher(delta, heros.global_position)
		return
	_suite += 1
	_vise = heros
	_annoncer(prochain, heros.global_position, heros.global_position)


# Relevé, sans couronne à suivre : trois coups de suite, puis son arme reste prise.
func _enrager(delta: float) -> void:
	var heros: Node3D = _lieu.heros
	if heros == null:
		return
	if _suite == 0 and _sur_place >= int(regles["coups_sur_place"]):
		_reculer()
		return
	var r: Dictionary = regles["releve"]
	if _a_plat(heros.global_position) > float(r["part_a_m"]):
		_marcher(delta, heros.global_position)
		return
	_vise = heros
	_annoncer(r["suite"][_suite], heros.global_position, heros.global_position)


# Un garde a levé son arme : lui s'avance sans frapper, un seul coup à la fois.
func _approcher(delta: float, but: Vector3) -> void:
	if _a_plat(but) > float(regles["pas_s_arrete_a_m"]):
		_marcher(delta, but)
	else:
		_roi._regarder(but - _roi.global_position)
		_roi._jouer(_roi.anim_repos)


# Dès le deuxième temps, fuir ne suffit plus : de loin, il fend le sol jusqu'au mur.
func _fendre_ou_marcher(delta: float, but: Vector3) -> void:
	if acte >= 2 and _fendre_dans <= 0.0 and _a_plat(but) > float(regles["fendre"]["des_m"]):
		_fendre_dans = regles["fendre"]["tous_les_s"]
		_annoncer("fendre", but, but)
	else:
		_marcher(delta, but)


func _changer_d_acte() -> void:
	acte = acte_du
	_sur_place = 0
	_ebranler_dans = regles["ebranler"]["d_abord_s"]
	_passer(Temps.APPELLE, regles["appel_s"])
	_geste("roi/Taunt_Longer", regles["appel_s"])
	_aviver(regles["appel_s"])
	_noter("temps %d" % acte)
	acte_change.emit(acte)


# Le coup qui devait le tuer : il s'écroule, et tout s'éteint.
func _s_ecrouler() -> void:
	_annuler()
	acte = 4
	_suite = 0
	_sur_place = 0
	_ouvert = false
	_lieu.eteindre_la_couronne(_roi.global_position + _roi.modele_racine.global_basis.z * 1.2)
	if coiffe:
		coiffe = false
		_attache.queue_free()
	if _lieu.heros != null:
		_sens = _roi.global_position - _lieu.heros.global_position
		_sens.y = 0.0
		_sens = _sens.normalized() if _sens.length() > 0.1 else -_roi.modele_racine.global_basis.z
		_roi._regarder(-_sens)
	_passer(Temps.TOMBE, regles["releve"]["a_terre_s"])
	_geste("ennemi/" + _roi.anim_mort)
	_fremit = false
	_noter("s'écroule")
	acte_change.emit(acte)


# Le signe, pour qui regarde encore : le bleu revient au sol, et le corps bouge à peine.
func _fremir() -> void:
	_fremit = true
	_lieu.rallumer_le_feu_bleu()
	_rembobiner(0.03)


# Sa chute à l'envers, d'où elle en est.
func _rembobiner(allure: float) -> void:
	var clip: String = "ennemi/" + _roi.anim_mort
	if _roi.lecteur.has_animation(clip):
		_roi.lecteur.speed_scale = allure
		_roi.lecteur.play_backwards(clip)


func _se_relever() -> void:
	_passer(Temps.SE_LEVE, regles["releve"]["se_leve_s"])
	_rembobiner(_roi.lecteur.current_animation_position / float(regles["releve"]["se_leve_s"]) if _roi.lecteur.is_playing() else 1.0)
	_roi.personnage.definir_pv(roundi(_roi.pv_max * float(regles["releve"]["vie_part"])))
	_aviver(2.0)
	get_node("/root/Sons").jouer("coup_annonce", _roi.global_position)
	_lieu.regle("relevé")
	_noter("se relève")


func _ebranler() -> void:
	var r: Dictionary = regles["ebranler"]
	_ebranler_dans = r["tous_les_s"]
	_passer(Temps.EBRANLE, r["leve_s"])
	_geste("ennemi/2H_Melee_Attack_Chop", 0.0, float(r["impact_s"]) / float(r["leve_s"]))
	_aviver(r["leve_s"])
	get_node("/root/Sons").jouer("coup_annonce", _roi.global_position)
	_noter("ébranle la voûte")
	get_node("/root/Debug").noter_attaque(_roi, "voûte",
		float(r["leve_s"]) + float(r["pierres"]) * float(r["espace_s"]) + float(r["annonce_s"]) + 0.3)


# Du roi au mur de la salle, dans la direction [param sens].
func _jusqu_au_mur(sens: Vector3) -> float:
	var ici: Vector3 = _roi.global_position - _lieu.global_position
	ici.y = 0.0
	var rayon := float(_lieu.fiche["butte"]["salle_m"]) - 0.4
	var devant := ici.dot(sens)
	return -devant + sqrt(maxf(devant * devant - ici.length_squared() + rayon * rayon, 0.0))


func _marcher(delta: float, but: Vector3) -> void:
	var vers := but - _roi.global_position
	vers.y = 0.0
	var sens := vers.normalized()
	_detour = maxf(_detour - delta, 0.0)
	if _detour > 0.0:
		sens = _sens_du_detour
	_roi.velocity.x = sens.x * _roi.vitesse
	_roi.velocity.z = sens.z * _roi.vitesse
	_roi._regarder(sens)
	_roi._jouer(_roi.anim_poursuite)
	# Un tombeau en travers : il le contourne par où la place est libre.
	var reelle := _roi.get_real_velocity()
	if Vector2(reelle.x, reelle.z).length() < _roi.vitesse * 0.35:
		_bloque += delta
		_libre = 0.0
	else:
		_bloque = 0.0
		_libre += delta
		if _libre > 1.5:
			_detours = 0
	if _bloque > 0.3:
		_contourner(vers.normalized())


# Pris dans un angle, à droite comme à gauche tout est bouché : il cherche plus large, au
# besoin derrière lui, et s'écarte plus longtemps à chaque nouvel échec.
func _contourner(vers: Vector3) -> void:
	_bloque = 0.0
	_cote = -_cote
	_detours += 1
	_detour = DETOUR_S * minf(1.0 + 0.5 * (_detours - 1), 3.0)
	var voulu: float = _roi.vitesse * _detour
	var mieux := -1.0
	for angle: float in [0.7, -0.7, 1.25, -1.25, 1.9, -1.9, 2.5, -2.5, PI]:
		var sens := vers.rotated(Vector3.UP, _cote * angle)
		var libre := _place_libre(sens, voulu)
		if libre > mieux + 0.3:
			mieux = libre
			_sens_du_detour = sens
		if libre >= voulu * 0.8:
			return


# --- Ses coups --------------------------------------------------------------------------------

# On reste collé à lui : il se dégage, face au héros, du côté où la place est libre.
func _reculer() -> void:
	_sur_place = 0
	_place = Vector3.INF
	var heros: Node3D = _lieu.heros
	if heros == null:
		return
	var loin_de_lui := _roi.global_position - heros.global_position
	loin_de_lui.y = 0.0
	loin_de_lui = loin_de_lui.normalized() if loin_de_lui.length() > 0.1 else -_roi.modele_racine.global_basis.z
	var saut: float = regles["recul_vitesse"] * regles["recul_s"]
	var mieux := -1.0
	for angle: float in [0.0, 0.7, -0.7, 1.4, -1.4, 2.0, -2.0]:
		var sens := loin_de_lui.rotated(Vector3.UP, angle)
		var libre := _place_libre(sens, saut)
		if libre > mieux + 0.3:
			mieux = libre
			_sens = sens
		if libre >= saut * 0.8:
			break
	_roi._regarder(-loin_de_lui)
	_passer(Temps.RECULE, regles["recul_s"])
	if mieux < ENFERME_M:
		_prendre_son_elan()
	_geste("roi/Dodge_Backward", regles["recul_s"])


# Enfermé entre un tombeau, le mur et le héros, aucun pas ne le sort de là : d'un bond, il
# passe par-dessus, jusqu'à la première place vide vers le milieu de la salle.
func _prendre_son_elan() -> void:
	if _masque >= 0:
		return
	var milieu: Vector3 = _lieu.global_position - _roi.global_position
	milieu.y = 0.0
	milieu = milieu.normalized() if milieu.length() > 0.5 else Vector3.BACK
	for loin: float in [3.0, 4.0, 5.0]:
		for angle: float in [0.0, 0.5, -0.5, 1.0, -1.0, 1.5, -1.5]:
			var saut := milieu.rotated(Vector3.UP, angle) * loin
			if _est_libre(_roi.global_position + saut):
				_sens = saut / float(regles["recul_s"])
				_masque = _roi.collision_mask
				_roi.collision_mask = 0
				_noter("saute par-dessus")
				return


func _est_libre(ici: Vector3) -> bool:
	if _lieu.global_position.distance_to(ici) > float(_lieu.fiche["butte"]["salle_m"]) - 1.4:
		return false
	var place := PhysicsShapeQueryParameters3D.new()
	place.shape = _roi.collision.shape
	place.transform = Transform3D(Basis.IDENTITY, ici + _roi.collision.position + Vector3.UP * 0.15)
	place.collision_mask = Calques.OBSTACLES | Calques.PERSONNAGES
	place.exclude = [_roi.get_rid()]
	return _roi.get_world_3d().direct_space_state.intersect_shape(place, 1).is_empty()


# Rien ne l'arrête en l'air, et le sol de la salle est plat : sa hauteur ne change pas.
func _sauter(delta: float) -> void:
	_roi.global_position += _sens * minf(delta, _reste + delta)
	_roi.modele_racine.position.y = sin(PI * clampf(_reste / float(regles["recul_s"]), 0.0, 1.0)) * SAUT_HAUT_M
	if _reste <= 0.0:
		_retomber()
		_roi.lecteur.speed_scale = 1.0
		_passer(Temps.CHERCHE)


func _retomber() -> void:
	if _masque < 0:
		return
	_roi.collision_mask = _masque
	_masque = -1
	_roi.modele_racine.position.y = 0.0


# Mètres avant le premier obstacle, dans cette direction.
func _place_libre(sens: Vector3, au_plus: float) -> float:
	var choc := KinematicCollision3D.new()
	var d_ici := _roi.global_transform.translated(Vector3.UP * 0.1)
	return choc.get_travel().length() if _roi.test_move(d_ici, sens * au_plus, choc) else au_plus


# Il entre dans son coup : sans ce pas, il frapperait sur place tant qu'on revient à sa portée.
func _avancer_dans_le_coup() -> void:
	if coup != "abattre" and coup != "trancher":
		return
	var vers := (_vise.global_position if se_pare() else centre) - _roi.global_position
	vers.y = 0.0
	var reste := vers.length() - float(regles["pas_s_arrete_a_m"])
	if reste > 0.0:
		var pas := vers.normalized() * minf(reste / maxf(_reste, 0.05), float(regles["pas_vitesse"]))
		_roi.velocity.x = pas.x
		_roi.velocity.z = pas.z


func _annoncer(quoi: String, ou: Vector3, vers: Vector3, vite := false) -> void:
	coup = quoi
	_dernier = quoi
	_sur_place = _sur_place + 1 if _place.distance_to(_roi.global_position) < 1.0 else 1
	_place = _roi.global_position
	var r: Dictionary = regles[quoi]
	_annonce_s = regles["double_annonce_s"] if vite else r["annonce_s"]
	_sens = vers - _roi.global_position
	_sens.y = 0.0
	_sens = _sens.normalized() if _sens.length() > 0.1 else _roi.modele_racine.global_basis.z
	_roi._regarder(_sens)
	if quoi != "abattre":
		ou = _roi.global_position  # il balaie autour de lui
	centre = Vector3(ou.x, _lieu.sol_de_la_salle(), ou.z)
	_longueur = _jusqu_au_mur(_sens)
	_eteindre_l_annonce()
	_lueur = _eclairer_la_zone(quoi, r)
	_garder_la_trace(_lueur)
	if quoi == "trancher":
		_effet = Annonce.sous(_lieu, "pierre", _vise, _roi.global_position)
		_garder_la_trace(_effet)
	else:
		_montrer_la_zone(quoi, r)
	_passer(Temps.ANNONCE, _annonce_s)
	_geste(("ennemi/" if String(r["clip"]) == _roi.anim_attaque else "roi/") + String(r["clip"]), 0.0, float(r["impact_s"]) / _annonce_s)
	_aviver(_annonce_s)
	get_node("/root/Sons").jouer("coup_annonce", _roi.global_position)
	_noter("%s annoncé" % quoi)
	get_node("/root/Debug").noter_attaque(_roi, quoi, _annonce_s + 0.3)


# Une lampe, deux pour la longue fente : un même mur n'en reçoit que huit à la fois.
func _eclairer_la_zone(quoi: String, r: Dictionary) -> Node3D:
	var points := [centre]
	var rayon: float = r.get("rayon_m", 0.0)
	match quoi:
		"faucher":
			points = [centre + _sens * rayon * 0.5]
			rayon *= 0.75
		"fendre":
			rayon = clampf(_longueur / 4.0, float(r["largeur_m"]), 4.0)
			points = [1.0, 3.0].map(func(part: float) -> Vector3: return centre + _sens * _longueur * part / 4.0)
	return LueurDAnnonce.poser(_lieu, points, rayon, _lieu.fiche["lueur"], quoi == "trancher")


func _eteindre_l_annonce() -> void:
	if is_instance_valid(_lueur):
		_lueur.finir()
	_lueur = null


func _montrer_la_zone(quoi: String, r: Dictionary) -> void:
	_effet = CHOC.instantiate()
	_garder_la_trace(_effet)
	_effet.boss = "pierre"
	_effet.geste = "esquiver"
	_effet.forme = {"abattre": "cratere", "faucher": "sillons", "fendre": "entailles"}[quoi]
	# Pas de relief : le sol de la salle est plat, et vu d'en haut le monde s'arrête au toit.
	_lieu.add_child(_effet)
	var forme: Array
	match quoi:
		"abattre": forme = _effet.rond(float(r["rayon_m"]))
		"faucher": forme = _effet.cone(Vector3.ZERO, _sens, r["angle_deg"], r["rayon_m"])
		"fendre": forme = _effet.bande(Vector3.ZERO, _sens, r["largeur_m"], _longueur)
	_effet.annoncer(Transform3D(Basis.IDENTITY, centre), forme[0], forme[1], _roi.global_position)


func _abattre() -> void:
	var r: Dictionary = regles[coup]
	_effet.frapper()
	_effet = null
	_eteindre_l_annonce()
	_roi.coup_donne.emit()
	get_node("/root/Sons").jouer("coup_annonce_impact", centre)
	if _blesser_les_heros(touche, float(r["degats_part"]), se_pare(), coup) and (coiffe or acte == 4):
		coup = ""
		if acte == 4:
			_suite = 0
			_sonner()
		else:
			_perdre_sa_couronne()
		return
	if acte == 4:
		_enchainer(r)
		return
	for garde: Node3D in get_tree().get_nodes_in_group(GARDES):
		if garde.est_vivant() and touche(garde.global_position):
			garde.subir_degats(roundi(garde.pv_max * float(_lieu.fiche["gardes"]["coup_du_roi_part"])))
			_noter("%s : son garde est dessous" % coup)
	var casse: bool = coup == "abattre" and _lieu.frappe_ici(centre, r["rayon_m"])
	# Affaibli, il redouble une fois avant de souffler : s'écarter du premier coup ne suffit plus.
	if not se_pare() and coup != "fendre" and not casse and not _double and _vie() < float(regles["double_sous"]):
		var proie: Node3D = _lieu.heros if coiffe else _couronne.porteur.get_parent() if _couronne.porteur != null else null
		if proie != null and _a_plat(proie.global_position) <= float(regles["double_portee_m"]):
			_double = true
			_annoncer("abattre", proie.global_position, proie.global_position, true)
			return
	_double = false
	var fige := coup == "abattre" or coup == "fendre"
	coup = ""
	_ouvert = casse
	_passer(Temps.COINCE, regles["coince_s"] if casse else float(r["repos_s"]) * (float(regles["seul_repos"]) if acte == 3 else 1.0))
	if fige:
		_roi.lecteur.speed_scale = 0.0  # l'arme plantée
	if casse:
		_noter("arme prise dans le tombeau")


func _enchainer(r: Dictionary) -> void:
	coup = ""
	_suite = (_suite + 1) % (regles["releve"]["suite"] as Array).size()
	_ouvert = _suite == 0
	_passer(Temps.COINCE, regles["releve"]["prise_s"] if _ouvert else regles["releve"]["entre_s"])
	if _ouvert:
		_roi.lecteur.speed_scale = 0.0
		_noter("arme prise dans le sol")


# [param dessous] dit qui est pris. Vrai si le bouclier d'un héros a arrêté le coup.
# Parable, c'est un coup doré : non paré, il étourdit (coup_dore.gd).
func _blesser_les_heros(dessous: Callable, part: float, parable: bool, quoi: String) -> bool:
	var rarete: String = _roi.rarete_de_reference()
	var touches := 0
	var pare := false
	for heros: Node3D in get_tree().get_nodes_in_group("joueur"):
		var combat := heros.get_node_or_null("CombatJoueur")
		if combat == null or not combat.est_vivant() or not dessous.call(heros.global_position):
			continue
		pare = pare or parable and combat.bouclier_leve()
		touches += 1
		var maximum: int = get_node("/root/Joueur").personnage.pv_max_sans_equipement()
		get_node("/root/Debug").annoncer_attaque(_roi, quoi)
		combat.recevoir_degats(roundi(maximum * _roi.force * RegleDegats.avant_armure(part, rarete)), not parable, _roi.personnage.obtenir_nom())
		if parable:
			CoupDore.toucher(heros, quoi, _roi, combat.bouclier_leve())
		var porteur := heros.get_node_or_null("Porteur")
		if porteur != null and porteur.porte() == _couronne:
			porteur.lacher(_sens * 2.0)
	_lieu.regle("paré" if pare else "touché" if touches > 0 else "esquivé")
	return pare


# --- Sa couronne -----------------------------------------------------------------------------

func _se_coiffer() -> void:
	_couronne.prenable = false
	_attache = BoneAttachment3D.new()
	_attache.bone_name = "head"
	_roi.modele_racine.find_children("*", "Skeleton3D", true, false)[0].add_child(_attache)
	_couronne.reparent(_attache, false)
	_couronne.transform = Transform3D(Basis.IDENTITY, Vector3(0.0, regles["tete_m"], 0.03))
	_perdu = 0.0
	_roi.lecteur.speed_scale = 1.0
	coiffe = true
	_suite = 0
	_passer(Temps.CHERCHE)
	_aviver(1.0)
	_lieu.regle("coiffé")
	_noter("a remis sa couronne")


func _perdre_sa_couronne() -> void:
	if not coiffe or not _roi.est_vivant():
		return
	_annuler()
	coiffe = false
	var heros: Node3D = _lieu.heros
	var vers := Vector3.BACK if heros == null else heros.global_position - _roi.global_position
	vers.y = 0.0
	_lieu.faire_rouler_la_couronne(_roi.global_position + vers.normalized() * float(regles["couronne_vole_m"]))
	_attache.queue_free()
	_sonner()
	_lieu.regle("décoiffé")
	_noter("sa couronne tombe")


func _sonner() -> void:
	_ouvert = true
	_passer(Temps.COINCE, regles["sonne_s"])
	_geste("ennemi/" + _roi.anim_touche, regles["sonne_s"])


# --- Ce qu'il encaisse --------------------------------------------------------------------------

func _encaisser(_ennemi: Node, montant: int) -> int:
	if temps in [Temps.ASSIS, Temps.SE_LEVE, Temps.APPELLE, Temps.TOMBE]:
		_aviver(0.4)
		return 0
	var part := _part_encaissee()
	if part < 1.0:
		var point: Vector3 = _roi.global_position + Vector3.UP * 1.5 + _roi.modele_racine.global_basis.z.normalized() * 0.6
		Effets.etincelle(_lieu, point)
		get_node("/root/Sons").jouer("blocage", point)
	var pris := maxi(roundi(montant * part), 1)
	if acte < 4 and pris >= _roi.personnage.obtenir_pv():
		pris = _roi.personnage.obtenir_pv() - 1
		if temps != Temps.TOMBE:
			_passer(Temps.TOMBE, INF)  # plus rien ne le touche en attendant qu'il s'écroule
			_s_ecrouler.call_deferred()
	if coiffe:
		_perdu += float(pris) / _roi.pv_max
		if _perdu >= float(regles["decoiffe_apres_part"]) and pris < _roi.personnage.obtenir_pv():
			_perdre_sa_couronne.call_deferred()
	_lieu.regle("à découvert" if part == 1.0 else "protégé" if acte == 2 else "de face")
	return pris


# Dans le deuxième temps, sa garde le protège de partout : il faut lui prendre son arme.
func _part_encaissee() -> float:
	if a_decouvert():
		return 1.0
	if acte == 2:
		return regles["garde_part"]
	if acte == 4:
		return regles["releve"]["part"]
	if temps == Temps.COINCE or temps == Temps.RAMASSE:
		return regles["repos_part"] if acte == 1 else regles["seul_part"]
	if coiffe:
		return regles["coiffe_part"]
	return regles["de_face_part"] if _de_face() else regles["de_dos_part"]


func _de_face() -> bool:
	if _lieu.heros == null:
		return false
	var vers: Vector3 = _lieu.heros.global_position - _roi.global_position
	vers.y = 0.0
	return rad_to_deg(_roi.modele_racine.global_basis.z.angle_to(vers)) < float(regles["face_deg"])


# --- Outils --------------------------------------------------------------------------------------

func _passer(nouveau: Temps, duree := 0.0) -> void:
	temps = nouveau
	_reste = duree
	_bloque = 0.0
	if nouveau == Temps.CHERCHE and _roi.etat == _roi.Etat.REPOS:
		_roi._changer_etat(_roi.Etat.POURSUITE)


func _s_asseoir() -> void:
	_annuler()
	# Rassis juste après s'être levé : sans cela, la fin du geste debout le remonterait d'un
	# mètre, assis dans le vide, la tête au plafond.
	if _debout != null:
		_debout.kill()
		_debout = null
	coiffe = false
	acte = 1
	acte_du = 1
	_roi.global_transform = _trone
	_roi.modele_racine.rotation = Vector3.ZERO
	_roi.modele_racine.position = Vector3(0.0, -float(regles["assis_plus_bas_m"]), -float(regles["assis_recul_m"]))
	_montrer_sa_vie(false)
	_roi.reset_physics_interpolation()
	_roi.velocity = Vector3.ZERO
	_sur_place = 0
	_place = Vector3.INF
	_roi._changer_etat(_roi.Etat.REPOS)
	_roi.lecteur.speed_scale = 1.0
	_roi.lecteur.play(ASSISE)
	_passer(Temps.ASSIS)
	_roi.epargner("endormi sur son trône")
	_noter("assis sur son trône, à %.2f m de sa place" % _roi.global_position.distance_to(_trone.origin))


# Endormi, c'est un mort sur son trône : rien ne dit qu'il se battra.
func _montrer_sa_vie(oui: bool) -> void:
	var barre := _roi.get_node_or_null("BarreVie") as Node3D
	if barre != null:
		barre.visible = oui


## [param duree] : le geste y tient tout entier. Sinon, à [param allure].
func _geste(clip: String, duree := 0.0, allure := 1.0) -> void:
	if not _roi.lecteur.has_animation(clip):
		return
	_roi.lecteur.stop()
	_roi.lecteur.play(clip, 0.12)
	_roi.lecteur.speed_scale = _roi.lecteur.get_animation(clip).length / duree if duree > 0.0 else allure


func _annuler() -> void:
	_retomber()
	coup = ""
	voute.annuler()
	_eteindre_l_annonce()
	_double = false
	if is_instance_valid(_effet):
		_effet.annuler()
	_effet = null


func _aviver(duree: float) -> void:
	for fumee in _roi.modele_racine.find_children("FumeeDuCasque", "", true, false):
		fumee.aviver(duree)


func _a_plat(point: Vector3) -> float:
	return Vector2(point.x - _roi.global_position.x, point.z - _roi.global_position.z).length()


func _vie() -> float:
	return float(_roi.personnage.obtenir_pv()) / _roi.pv_max


func _sur_mort() -> void:
	_annuler()
	if coiffe:
		coiffe = false
		_lieu.faire_rouler_la_couronne(_roi.global_position + _roi.modele_racine.global_basis.z * 1.5)


func _garder_la_trace(effet: Node) -> void:
	_traces = _traces.filter(func(t: Variant) -> bool: return is_instance_valid(t))
	if effet != null:
		_traces.append(effet)


# Même tombé, un coup laisse un moment ses dalles levées, ses éclats et son bord au sol.
func _oublier_son_coup() -> void:
	var restes := _traces.filter(func(t: Variant) -> bool: return is_instance_valid(t) and not t.is_queued_for_deletion())
	_noter("retiré%s : %d annonce(s) au sol effacée(s)" % [" en plein coup « %s »" % coup if coup != "" else "", restes.size()])
	_annuler()
	for reste: Variant in restes:
		if is_instance_valid(reste):
			reste.queue_free()


func _noter(quoi: String) -> void:
	# Retiré avec son corps, il n'est déjà plus dans l'arbre : le lieu, lui, y est encore.
	var ici: Node = self if is_inside_tree() else _lieu
	if is_instance_valid(ici) and ici.is_inside_tree():
		ici.get_node("/root/Debug").noter("combat", "roi du tumulus : %s" % quoi)

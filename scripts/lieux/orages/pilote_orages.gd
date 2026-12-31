extends RefCounted
## =============================================================================
## pilote_orages.gd — Un joueur appliqué dans le cercle des orages, pour les tests
## =============================================================================
## Les vraies touches et les vraies capacités ; il ne lit que ce qui se voit : les zones au
## sol, la posture du gardien, les lances debout, la foudre annoncée.
## « style » : "lances" (il se sert de la foudre), "hasard" (il frappe la roche),
## "colle" (il garde la lance en main). Seul le premier doit gagner.
## « charge » : faux, il ne reprend pas exprès la lance allumée et ne se sert pas de l'éclair.
## « arme » : "epee" (au contact), "arc" ou "tisseombre" (de loin, immobile pendant un sort).

const TOUCHES := ["avancer", "reculer", "pas_gauche", "pas_droite", "fouiller"]
const REACTION := 0.35
const MARGE := 0.8
## Ce qu'il lance quand il peut, dans l'ordre ; l'attaque automatique part d'elle-même.
const SORTS := {"epee": ["coup_puissant", "coup_rapide"], "arc": ["coup_puissant", "coup_rapide"], "tisseombre": ["malediction", "trait_du_vide"]}
const DE_LOIN_M := [6.0, 12.0]   # l'arc et le Tisseombre restent à cette distance de lui

var style := "lances"
var rate := 0.0
var hasard := RandomNumberGenerator.new()
var prises := 0              # lances prises pendant ce combat
var charge := true
var arme := "epee"
## Ce qu'il a choisi à la dernière image (les tests l'écrivent).
var fait := ""

var _heros: CharacterBody3D
var _combat: Node
var _lieu: Node3D
var _temps := 0.0
var _etat := -1
var _vu_a := 0.0
var _se_trompe := false
var _appuye := 0.0
var _tenait := false


func _init(heros: CharacterBody3D, lieu: Node3D, comment := "lances") -> void:
	_heros = heros
	_combat = heros.get_node("CombatJoueur")
	_lieu = lieu
	style = comment


static func tout_relacher() -> void:
	for touche: String in TOUCHES:
		Input.action_release(touche)


func jouer(delta: float) -> void:
	_temps += delta
	_appuye -= delta
	var tient: bool = _lieu._en_main() != null
	prises += 1 if tient and not _tenait else 0
	_tenait = tient
	tout_relacher()
	if not _combat.est_vivant() or _lieu.etape == "calme":
		return
	var lui: Node3D = _lieu.gardien
	if _lieu.etape != "combat":
		# La foudre tombe déjà : il contourne ce qu'elle annonce, comme pendant le combat.
		fait = "va vers lui (hors combat)"
		if style != "lances" or not _fuir_la_foudre():
			_vers(lui.global_position)
		else:
			fait = "fuit la foudre (hors combat)"
		return
	if lui.fait_quoi != _etat:
		_etat = lui.fait_quoi
		_vu_a = _temps
		if _etat in [lui.Gardien.LEVE, lui.Gardien.LANCE]:
			_se_trompe = hasard.randf() < rate
	var ciblage := _heros.get_node("Ciblage")
	if ciblage.cible_actuelle() != lui:
		ciblage.attaquer(lui)
	if style == "hasard":
		_attaquer(lui)
		return
	if _temps - _vu_a >= REACTION and not _se_trompe and _sortir_des_coups(lui):
		fait = "sort de ses coups"
		return
	if style == "colle":
		if _lieu._en_main() == null:
			_chercher_une_lance()
		return
	if _fuir_la_foudre():
		fait = "fuit la foudre"
		return
	# Fendu, ou l'éclair en main (son premier coup le fend) : il frappe.
	if lui.fait_quoi == lui.Gardien.FENDU or charge and _lieu.eclair_du_heros != null:
		fait = "attaque (fendu ou éclair)"
		_attaquer(lui)
		return
	var allumee: Node3D = _lance_allumee() if charge else null
	if allumee != null and _lieu._en_main() == null:
		fait = "va prendre la lance allumée"
		_aller_prendre(allumee)
	elif _lieu._en_main() != null:
		fait = "se sert de la lance"
		_se_servir_de_la_lance(lui)
	else:
		fait = "entame l'armure"
		_attaquer(lui)  # rien de mieux : il entame l'armure


# Il ne la plante que quand elle grésille et que le gardien est pris dans son geste : sinon il
# en sortirait. En attendant, il se tient à distance.
func _se_servir_de_la_lance(lui: Node3D) -> void:
	var loin := _a_plat(lui.global_position - _heros.global_position).length()
	# Le Tisseombre ne la jette pas et ne pare pas : il la plante assez près de lui pour que
	# la foudre qui la frappe le fende (« foudre.rayon_m »), puis s'écarte.
	if arme == "tisseombre":
		if loin > float(_lieu.fiche["foudre"]["rayon_m"]) - 4.0:
			_vers(lui.global_position)
		else:
			_appuyer()
		return
	if _lieu.sa_roche_est_fendue():
		if loin > 11.0:
			_vers(lui.global_position)
		elif loin < 5.5:
			_vers(_heros.global_position * 2.0 - lui.global_position)
		else:
			_faire_face(lui.global_position)
			if not lui.fait_quoi in [lui.Gardien.LEVE, lui.Gardien.LANCE] or lui._reste < 0.6:
				_combat.lancer("blocage")
		return
	if not _elle_gresille():
		if loin < 7.0:
			_vers(_au_large(lui.global_position))
		else:
			_faire_face(lui.global_position)
		return
	if lui.fait_quoi in [lui.Gardien.LEVE, lui.Gardien.SOUFFLE] and loin < 5.5:
		_appuyer()
	elif loin > 4.5:
		_vers(lui.global_position)
	else:
		_faire_face(lui.global_position)


func _elle_gresille() -> bool:
	return _lieu._prochaine <= 0.0


# À l'écart de lui, sans sortir du cercle : au bord, il file de côté.
func _au_large(de_lui: Vector3) -> Vector3:
	var ici := _heros.global_position
	var fuite := _a_plat(ici - de_lui).normalized()
	var milieu := _a_plat(ici - _lieu.global_position)
	if milieu.length() > 15.0:
		fuite = (milieu.normalized().cross(Vector3.UP) - milieu.normalized() * 0.4).normalized()
	return ici + fuite * 4.0


# La lance allumée par la foudre, si on peut la prendre.
func _lance_allumee() -> Node3D:
	for lance: Node3D in _lieu.chargees:
		if lance.libre() and lance.prenable:
			return lance
	return null


func _aller_prendre(lance: Node3D) -> void:
	if _loin(lance) > 2.0:
		_vers(lance.global_position)
	else:
		_appuyer()


func _chercher_une_lance() -> void:
	var choisie: Node3D = null
	for lance: Node3D in _lieu.lances:
		if lance.libre() and lance.prenable and (choisie == null or _loin(lance) < _loin(choisie)
				or charge and _lieu.chargees.has(lance) and not _lieu.chargees.has(choisie)):
			if charge and choisie != null and _lieu.chargees.has(choisie) and not _lieu.chargees.has(lance):
				continue
			choisie = lance
	if choisie == null:
		return
	if _loin(choisie) > 2.0:
		_vers(choisie.global_position)
	else:
		_appuyer()


func _appuyer() -> void:
	if _appuye <= 0.0:
		_appuye = 0.3
		var touche: InputEvent = InputMap.action_get_events("fouiller")[0].duplicate()
		touche.pressed = true
		Input.parse_input_event(touche)


func _fuir_la_foudre() -> bool:
	var zone: Dictionary = _lieu.zone
	if zone.is_empty():
		return false
	# Elle le suit encore (l'éclair en main, ou une lance) : s'écarter ne sert à rien, il attend
	# qu'elle se fige, comme un joueur qui a compris.
	if zone["sur"] == _heros and zone["reste"] > zone["fige_s"] \
			and _a_plat(_heros.global_position - _lieu.global_position).length() < float(_lieu.fiche["rayon_m"]):
		return false
	var ecart := _a_plat(_heros.global_position - zone["point"])
	if ecart.length() > float(zone["rayon_heros"]) + MARGE:
		return false
	# Il finit ses coups tant qu'il a le temps de sortir.
	if (float(zone["rayon_heros"]) + MARGE - ecart.length()) / 9.0 < zone["reste"] - 0.35 and _lieu.gardien.fait_quoi == _lieu.gardien.Gardien.FENDU:
		return false
	_vers(_heros.global_position + (ecart.normalized() if ecart.length() > 0.2 else Vector3.RIGHT) * 4.0)
	return true


func _sortir_des_coups(lui: Node3D) -> bool:
	if not lui.fait_quoi in [lui.Gardien.LEVE, lui.Gardien.LANCE] or not lui.est_dans_la_zone(_heros.global_position):
		return false
	if lui.se_pare() and _lieu._en_main() == null and arme != "tisseombre":
		_faire_face(lui.global_position)
		if lui._reste < 0.3 and not _combat.bouclier_leve():
			_combat.lancer("blocage")
		return true
	var ecart := _a_plat(_heros.global_position - lui._pied)
	var sortie := _heros.global_position
	if lui.coup["forme"] == "rond":
		sortie += (ecart.normalized() if ecart.length() > 0.2 else -lui._sens) * (float(lui.coup["portee_m"]) - ecart.length() + MARGE)
	else:
		var cote: Vector3 = lui._sens.cross(Vector3.UP)
		var travers := ecart.dot(cote)
		sortie += cote * (signf(travers) if absf(travers) > 0.05 else 1.0) * (float(lui.coup["largeur_m"]) / 2.0 - absf(travers) + MARGE)
	# La lance se plante avant de partir : il est pris dans son geste.
	if _lieu._en_main() != null and _elle_gresille() and not _lieu.sa_roche_est_fendue() and lui._reste > 0.5 \
			and _a_plat(lui.global_position - _heros.global_position).length() < 5.5:
		_appuyer()
	_vers(sortie)
	if sortie.distance_to(_heros.global_position) / 10.0 > lui._reste - 0.1 and _combat.recharge_restante("dash") == 0.0:
		_combat.lancer("dash")
	return true


func _attaquer(lui: Node3D) -> void:
	if arme == "epee":
		_frapper(lui)
		return
	var loin: float = _a_plat(lui.global_position - _heros.global_position).length() - lui.rayon_corps
	_faire_face(lui.global_position)
	if _combat.incante():
		return  # immobile : le sort part
	if loin > DE_LOIN_M[1]:
		Input.action_press("avancer")
		return
	if loin < DE_LOIN_M[0]:
		_vers(_heros.global_position * 2.0 - lui.global_position)
		return
	for sort: String in SORTS[arme]:
		if _combat.recharge_restante(sort) == 0.0 and _combat.lancer(sort):
			return


func _frapper(lui: Node3D) -> void:
	var loin: float = _a_plat(lui.global_position - _heros.global_position).length() - lui.rayon_corps
	_faire_face(lui.global_position)
	if loin > 1.6:
		Input.action_press("avancer")
	if loin <= 2.2:
		for coup: String in ["coup_puissant", "coup_rapide"]:
			if _combat.recharge_restante(coup) == 0.0 and _combat.lancer(coup):
				return


func _loin(noeud: Node3D) -> float:
	return _a_plat(noeud.global_position - _heros.global_position).length()


func _faire_face(point: Vector3) -> void:
	var vers := _a_plat(point - _heros.global_position)
	if vers.length() > 0.1:
		_heros.cap = atan2(vers.x, vers.z)


func _vers(point: Vector3) -> void:
	_faire_face(point)
	Input.action_press("avancer")


static func _a_plat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)

extends Node3D
## =============================================================================
## herse.gd — La herse du second mur : on la lâche, ils la tordent, une brute la soulève
## =============================================================================
## Elle ne tombe que si le héros coupe sa corde : trop tôt, il donne la cour ; trop tard, ils
## sont déjà passés. Baissée, elle arrête l'armée, pas pour toujours : leurs coups la tordent à
## vue d'œil, et une brute vient la soulever. Tant que la brute la porte, les autres passent
## dessous, et le métal plie. La brute abattue, la herse retombe sur ceux qui sont dessous, le
## héros compris. Pliée jusqu'au bout, elle est enfoncée.
## Qui bute contre elle, le héros de l'autre côté, la frappe au lieu de le chercher au travers.
## Le seigneur des morts va droit à elle et la fait tomber en quelques coups.
## Réglages : « herse » dans nuit.json.

const Forteresse := preload("res://scripts/grand_siege/forteresse.gd")
const CibleDeMission := preload("res://scripts/cible_de_mission.gd")
const Mission := preload("res://scripts/mission.gd")
const ZoneACliquer := preload("res://scripts/zone_a_cliquer.gd")
const Poussiere := preload("res://scripts/poussiere_de_pierre.gd")
const RELEVEE_M := 4.4      # m au-dessus du seuil, quand elle est ouverte
const PAS_DU_PLI := 0.08    # la part de vie perdue entre deux formes
const DEMI_LARGE := 2.0     # m : le passage
const APPROCHE_S := 0.7

enum Etat { HAUTE, BASSE, SOULEVEE, ENFONCEE }
## Le groupe que lit la barre de vie au survol (barre_de_solidite.gd).
const SOLIDITES := &"solidites"

## Le chemin s'est ouvert ou fermé : chacun revoit où il va.
signal bougee

var nuit: Node3D
var etat := Etat.HAUTE
var cible: Node3D
var brute: CharacterBody3D

var _regles: Dictionary
var _grille: Node3D
var _seuil := Vector3.ZERO
var _maille: MeshInstance3D
var _droite := PackedVector3Array()   # ses points, quand elle n'est pas tordue
var _tableaux: Array = []
var _pli := 0.0
var _brute_dans := 0.0
var _porte_depuis := 0.0
var _use := 0.0
var _mouvement: Tween
## Ceux qu'elle arrête et qui la frappent : ennemi -> les réglages de sa mission d'avant, ou
## null s'il n'en avait pas (il chassait le héros).
var _arretes := {}
var _coups_du_chef := 0
var _z_grille := 0.0
var _secousse: Tween
var _frappee_a := -1  # ms, son dernier coup
var _zone_du_treuil: Area3D


func _ready() -> void:
	name = "Herse"
	_regles = nuit.reglages["herse"]
	_seuil = Vector3(_regles["ou"][0], _regles["ou"][1], _regles["ou"][2])
	_grille = Forteresse.poser(self, "herse", _seuil + Vector3.UP * RELEVEE_M)
	_z_grille = _grille.position.z
	_preparer_le_metal()
	var repere := Node3D.new()
	repere.position = _seuil
	add_child(repere)
	cible = CibleDeMission.poser(repere, "la herse du second mur", int(_regles["vie"]), float(_regles["devant_m"]))
	cible.touchee.connect(_sur_un_coup)
	cible.detruite.connect(func(_de: Node3D) -> void: _ceder())
	var t: Array = _regles["treuil"]
	var treuil := Forteresse.poser(self, "etai", Vector3(t[0], t[1], t[2]))
	_zone_du_treuil = ZoneACliquer.poser(treuil, Vector3(1.4, 2.2, 1.4), 3.2, _texte, _treuil)
	add_to_group(SOLIDITES)


## Vrai si elle barre le passage.
func barre() -> bool:
	return etat == Etat.BASSE


## Vrai pendant qu'une brute la tient en l'air.
func soulevee() -> bool:
	return etat == Etat.SOULEVEE


## À chaque pas de la nuit, une fois le mur du bas perdu.
func pas(delta: float) -> void:
	match etat:
		Etat.BASSE:
			_faire_venir_la_brute(delta)
			_arreter_ceux_qui_butent()
		Etat.SOULEVEE:
			_tenir_en_l_air(delta)


# --- Ceux qu'elle arrête ---------------------------------------------------------------

func _chef() -> CharacterBody3D:
	var lui: CharacterBody3D = nuit.suite.seigneur if nuit.suite != null else null
	return lui if is_instance_valid(lui) and lui.est_vivant() else null


# Devant elle, dans le passage. Compté depuis le devant de sa boîte (« devant_m ») : c'est là
# qu'ils s'arrêtent pour la frapper, plus loin que les barreaux.
func _bute(ou: Vector3) -> bool:
	return ou.z < _seuil.z and ou.z > _seuil.z - float(_regles["devant_m"]) - float(_regles["butee_m"]) \
		and absf(ou.x - _seuil.x) < DEMI_LARGE + 0.5 and absf(ou.y - _seuil.y) < 3.0


# Le héros derrière elle, qui bute contre elle la frappe ; le chef y va, où qu'il soit.
func _arreter_ceux_qui_butent() -> void:
	var heros: CharacterBody3D = nuit.heros()
	if heros != null and heros.global_position.z < _seuil.z:
		_laisser_aller("le héros est de leur côté")
		return
	var chef := _chef()
	for ennemi: CharacterBody3D in nuit.vivants():
		if ennemi == brute or _arretes.has(ennemi) or not ennemi.is_physics_processing():
			continue
		var la := _bute(ennemi.global_position)
		if la or ennemi == chef and ennemi.global_position.z < _seuil.z and ennemi.global_position.z > 0.0:
			_arreter(ennemi, ennemi == chef)


func _arreter(ennemi: CharacterBody3D, chef: bool) -> void:
	var avant = null
	if ennemi.marche == null:
		Mission.donner(ennemi, cible, {"repere_m": 0.0, "rancune_s": 0.0})
	elif "reglages" in ennemi.marche and ennemi.marche.has_method("oublier"):
		avant = ennemi.marche.reglages.duplicate()
		ennemi.marche.reglages["repere_m"] = 0.0  # le héros au travers ne le détourne plus
		ennemi.marche.reglages["rancune_s"] = 0.0
		ennemi.marche.oublier()
		ennemi.marche.viser(cible)
	else:
		return  # une autre route que la sienne : on n'y touche pas
	if chef:
		var par_coup := ceilf(float(cible.pv_max) / float(_regles["chef"]["coups"]))
		ennemi.marche.reglages["degats"] = par_coup / maxf(ennemi.force, 0.01)
	_arretes[ennemi] = avant
	var debug := get_node("/root/Debug")
	nuit.noter("%s %s la herse et la frappe (%s)" % [debug.id_de(ennemi),
		"va droit à" if chef else "bute contre", debug.id_et_lieu(ennemi)])


# Elle ne les arrête plus : chacun reprend ce qu'il faisait.
func _laisser_aller(pourquoi: String) -> void:
	if _arretes.is_empty():
		return
	var rendus := 0
	# Des listes, pas le dictionnaire : une clé effacée du jeu y ferait tourner la boucle sans fin.
	var eux := _arretes.keys()
	var avants := _arretes.values()
	for i in eux.size():
		if not is_instance_valid(eux[i]) or not eux[i].est_vivant():
			continue
		rendus += 1
		_rendre.call_deferred(eux[i], avants[i])
	_arretes.clear()
	nuit.noter("la herse ne les arrête plus (%s) : %d ennemi(s) reprennent leur chemin" % [pourquoi, rendus])


# Après son pas : son propre coup a pu la faire tomber, il finit ce pas avec sa mission.
func _rendre(ennemi: CharacterBody3D, avant) -> void:
	if not is_instance_valid(ennemi) or not ennemi.est_vivant():
		return
	if avant == null:
		Mission.retirer(ennemi)
	elif ennemi.marche != null and "reglages" in ennemi.marche:
		ennemi.marche.reglages = avant


# --- La brute --------------------------------------------------------------------------

func _devant() -> int:
	return nuit.vivants().filter(func(e: Node3D) -> bool:
		return e.global_position.z < _seuil.z and e.global_position.distance_to(_seuil) < 6.0).size()


## Vrai si sa brute va venir : la nuit lui garde une place (nuit.gd, place_libre).
func attend_sa_brute() -> bool:
	return etat == Etat.BASSE and not _la_brute_vit()


func _la_brute_vit() -> bool:
	return is_instance_valid(brute) and brute.est_vivant()


func _faire_venir_la_brute(delta: float) -> void:
	if _la_brute_vit():
		if brute.marche != null and brute.marche.arrive():
			_empoigner()
		return
	_brute_dans -= delta
	# Elle vient même si personne n'est devant ; la nuit lui garde sa place tant que la herse est
	# baissée, et elle attend celle-là : jamais plus de « debout_max » ennemis debout (nuit.json).
	if _brute_dans > 0.0 or nuit.vivants().size() >= int(nuit.reglages["debout_max"]):
		return
	_brute_dans = float(_regles["brute"]["encore_s"])
	appeler_la_brute(nuit.suite.entree())


## Elle entre par [param ou] et va droit à la herse : le héros ne la détourne pas.
func appeler_la_brute(ou: Vector3) -> void:
	var garde: Dictionary = _regles["brute"]
	brute = nuit.creer(garde["pnj"], ou, "la brute de la herse")
	brute.renforcer(float(garde["vie"]), float(garde["degats"]))
	brute.inebranlable = true
	Mission.donner(brute, cible, {"repere_m": 0.0, "rancune_s": 0.0})
	brute.mort.connect(_retomber)
	nuit.noter("une brute vient soulever la herse")


func _prise() -> Vector3:
	return _seuil + Vector3(0, 0.05, -0.9)


func _empoigner() -> void:
	etat = Etat.SOULEVEE
	_porte_depuis = 0.0
	brute.set_physics_process(false)  # elle ne fait plus que porter
	brute.modele_racine.global_rotation.y = 0.0
	brute._jouer(brute.anim_poursuite)
	_laisser_aller("la brute la soulève")
	var pas := brute.create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)  # ses derniers mètres
	pas.tween_property(brute, "global_position", _prise(), APPROCHE_S)
	pas.tween_callback(func() -> void:
		brute._jouer(brute.anim_attaque, true)
		_glisser(float(_regles["brute"]["hauteur_m"]), float(_regles["brute"]["lever_s"]), Tween.EASE_IN_OUT)
		bougee.emit())
	nuit.noter("la brute soulève la herse, les autres passent dessous")
	nuit.son("herse_soulevee", _seuil)


func _tenir_en_l_air(delta: float) -> void:
	_porte_depuis += delta
	if _porte_depuis < APPROCHE_S:
		return
	# Les bras en l'air : le geste s'arrête au plus haut.
	var lecteur: AnimationPlayer = brute.lecteur
	if lecteur.is_playing() and lecteur.current_animation_position >= float(_regles["brute"]["bras_en_l_air_s"]):
		lecteur.pause()
	_use += float(_regles["brute"]["plie_par_s"]) * delta
	if _use >= 30.0:
		cible.recevoir(int(_use), brute)
		_use -= int(_use)


# Elle est morte : tout le poids retombe, sur qui se trouve dessous.
func _retomber() -> void:
	if etat != Etat.SOULEVEE:
		return
	etat = Etat.BASSE
	_brute_dans = float(_regles["brute"]["encore_s"])
	_glisser(0.0, 0.22, Tween.EASE_IN)
	var ecrases := 0
	for ennemi: CharacterBody3D in nuit.vivants().duplicate():
		if _dessous(ennemi.global_position):
			ecrases += 1
			Mission.blesser(ennemi, 100000000, "la herse", "elle retombe")
	var heros: CharacterBody3D = nuit.heros()
	if heros != null and _dessous(heros.global_position):
		get_node("/root/Debug").annoncer_attaque("herse", "retombe")
		heros.get_node("CombatJoueur").recevoir_part_de_vie(float(_regles["ecrase_part"]), "la herse, en retombant")
	Poussiere.souffler(self, _seuil + Vector3(0, 0.3, 0), Vector3(1.9, 0.2, 0.6), 18, 1.8, Vector3.UP * 0.6, 2.2)
	nuit.noter("la brute lâche, la herse retombe : %d ennemi(s) dessous" % ecrases)
	nuit.son("herse_retombe", _seuil)
	bougee.emit()


func _dessous(ou: Vector3) -> bool:
	return absf(ou.x - _seuil.x) < DEMI_LARGE and absf(ou.z - _seuil.z) < 0.9 and ou.y < _seuil.y + 3.0


# --- Le treuil -------------------------------------------------------------------------

func peut_tomber() -> bool:
	return not nuit.attente() and nuit.en_cours() and etat == Etat.HAUTE


func peut_remonter() -> bool:
	return nuit.en_cours() and etat == Etat.BASSE


func _texte() -> String:
	if nuit.effort.occupe():
		return ""
	return "lâcher la herse" if peut_tomber() else ("relever la herse" if peut_remonter() else "")


func _treuil() -> bool:
	if etat == Etat.BASSE:
		return nuit.effort.commencer("relever la herse", float(_regles["relever_s"]), peut_remonter, remonter)
	return nuit.effort.commencer("lâcher la herse", float(_regles["lacher_s"]), peut_tomber, lacher)


func lacher() -> void:
	etat = Etat.BASSE
	_brute_dans = float(_regles["brute"]["apres_s"])
	_glisser(0.0, 0.6, Tween.EASE_IN)
	var dedans: int = nuit.vivants().filter(func(e: Node3D) -> bool: return e.global_position.z > _seuil.z).size()
	nuit.noter("la herse tombe ; %d ennemi(s) déjà de l'autre côté" % dedans)
	bougee.emit()


func remonter() -> void:
	etat = Etat.HAUTE
	_laisser_aller("elle remonte")
	_glisser(RELEVEE_M, 1.6, Tween.EASE_IN_OUT)
	nuit.noter("la herse remonte")
	bougee.emit()


func _glisser(hauteur: float, duree: float, comment: Tween.EaseType) -> void:
	if _mouvement != null:
		_mouvement.kill()
	_mouvement = create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	_mouvement.tween_property(_grille, "position:y", _seuil.y + hauteur, duree).set_ease(comment).set_trans(Tween.TRANS_QUAD)


# --- Le métal --------------------------------------------------------------------------

# Une boîte devant ses barreaux, qui monte et descend avec elle : collé au fer, un ennemi
# passerait le bras à travers en frappant.
func _epaissir_vers_le_dehors() -> void:
	var tout := AABB()
	var premiere := true
	for forme: CollisionShape3D in _grille.find_children("*", "CollisionShape3D", true, false):
		var boite := forme.transform * forme.shape.get_debug_mesh().get_aabb()
		tout = boite if premiere else tout.merge(boite)
		premiere = false
	var devant := float(_regles["devant_m"])
	var epais := BoxShape3D.new()
	epais.size = Vector3(tout.size.x, tout.size.y, devant)
	var forme := CollisionShape3D.new()
	forme.name = "Devant"
	forme.shape = epais
	forme.position = Vector3(tout.get_center().x, tout.get_center().y, tout.position.z - devant / 2.0)
	_grille.add_child(forme)


# Des barreaux droits n'ont de points qu'à leurs bouts : on les coupe, pour qu'ils puissent plier.
func _preparer_le_metal() -> void:
	_epaissir_vers_le_dehors()
	_maille = _grille.find_children("*", "MeshInstance3D", true, false)[0]
	var sources := _maille.mesh.surface_get_arrays(0)
	var points: PackedVector3Array = sources[Mesh.ARRAY_VERTEX]
	var ordre: PackedInt32Array = sources[Mesh.ARRAY_INDEX]
	var normales: PackedVector3Array = sources[Mesh.ARRAY_NORMAL]
	var images: PackedVector2Array = sources[Mesh.ARRAY_TEX_UV] if sources[Mesh.ARRAY_TEX_UV] != null else PackedVector2Array()
	var sorties := [PackedVector3Array(), PackedVector3Array(), PackedVector2Array()]
	var reste: Array = []
	for i in range(0, ordre.size(), 3):
		var coins := []
		for k in 3:
			var s := ordre[i + k]
			coins.append([points[s], normales[s], images[s] if s < images.size() else Vector2.ZERO])
		reste.append(coins)
	while not reste.is_empty():
		var t: Array = reste.pop_back()
		var k := 0  # le plus long côté va de k à k + 1
		for j in range(1, 3):
			if t[j][0].distance_to(t[(j + 1) % 3][0]) > t[k][0].distance_to(t[(k + 1) % 3][0]):
				k = j
		var a: Array = t[k]
		var b: Array = t[(k + 1) % 3]
		var c: Array = t[(k + 2) % 3]
		if a[0].distance_to(b[0]) > 0.45:
			var m := [(a[0] + b[0]) / 2.0, (a[1] + b[1]).normalized(), (a[2] + b[2]) / 2.0]
			reste.append([a, m, c])
			reste.append([m, b, c])
			continue
		for coin: Array in [a, b, c]:
			for n in 3:
				sorties[n].append(coin[n])
	_droite = sorties[0]
	_tableaux.resize(Mesh.ARRAY_MAX)
	_tableaux[Mesh.ARRAY_VERTEX] = _droite
	_tableaux[Mesh.ARRAY_NORMAL] = sorties[1]
	_tableaux[Mesh.ARRAY_TEX_UV] = sorties[2]
	var matiere := _maille.get_active_material(0).duplicate() as BaseMaterial3D
	matiere.cull_mode = BaseMaterial3D.CULL_DISABLED  # une barre tordue montre l'autre face
	_maille.material_override = matiere
	_forger(0.0)


func _plier() -> void:
	var part: float = 1.0 - float(cible.pv) / cible.pv_max
	if part - _pli >= PAS_DU_PLI:
		_forger(part)
		nuit.noter("la herse plie : il lui reste %d %%" % roundi(100.0 * (1.0 - part)))


# Un coup : une ligne au journal. Celui du chef se voit : elle tremble, le fer se tord.
func _sur_un_coup(pv: int, de: Node3D) -> void:
	_frappee_a = Time.get_ticks_msec()
	var chef := de != null and de == _chef()
	if chef:
		_coups_du_chef += 1
		_forger(1.0 - float(pv) / cible.pv_max)
		_secouer(float(_regles["chef"]["secousse_m"]))
		Poussiere.souffler(self, _seuil + Vector3(0, 1.6, -0.2), Vector3(1.6, 1.0, 0.3), 10, 1.0, Vector3(0, -0.5, 1.2), 1.4)
		nuit.son("herse_frappee", _seuil)
	else:
		_plier()
	if de == brute and etat == Etat.SOULEVEE:
		return  # le poids qui la plie : « la herse plie » suffit
	var qui: String = get_node("/root/Debug").id_de(de) if de != null else "?"
	if chef:
		nuit.noter("le seigneur frappe la herse, coup %d : le fer se tord, il lui reste %d %%" % [
			_coups_du_chef, roundi(100.0 * pv / cible.pv_max)])
	else:
		nuit.noter("la herse prend un coup de %s : il lui reste %d %%" % [qui, roundi(100.0 * pv / cible.pv_max)])


func _secouer(de_m: float) -> void:
	if _secousse != null:
		_secousse.kill()
	_secousse = create_tween()
	_secousse.tween_property(_grille, "position:z", _z_grille + de_m, 0.06).set_trans(Tween.TRANS_QUAD)
	_secousse.tween_property(_grille, "position:z", _z_grille, 0.45).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)


# Poussée vers la cour haute, un creux là où ils frappent, les barreaux qui s'écartent, le bas qui remonte.
func _forger(part: float) -> void:
	_pli = part
	var tordus := PackedVector3Array()
	tordus.resize(_droite.size())
	for i in _droite.size():
		var p := _droite[i]
		var creux := exp(-(pow((p.x + 0.35) / 1.15, 2.0) + pow((p.y - 1.35) / 1.25, 2.0)))
		var bord := exp(-(pow((p.x - 1.1) / 0.7, 2.0) + pow((p.y - 0.4) / 0.8, 2.0)))
		p.z += part * (0.85 * creux + 0.45 * bord)
		p.x += part * 0.42 * creux * signf(p.x + 0.35) * minf(absf(p.x + 0.35) * 3.0, 1.0)
		p.y += part * (0.35 * bord + 0.25 * creux) * clampf(1.0 - p.y / 2.5, 0.0, 1.0)
		tordus[i] = p
	_tableaux[Mesh.ARRAY_VERTEX] = tordus
	var forme := ArrayMesh.new()
	forme.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, _tableaux)
	_maille.mesh = forme


func _ceder() -> void:
	var tenait := etat == Etat.SOULEVEE
	etat = Etat.ENFONCEE
	_forger(1.0)
	for forme: CollisionShape3D in _grille.find_children("*", "CollisionShape3D", true, false):
		forme.set_deferred("disabled", true)
	if _mouvement != null:
		_mouvement.kill()
	var chute := create_tween().set_parallel()
	chute.tween_property(_grille, "rotation:x", deg_to_rad(84.0), 0.7).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	chute.tween_property(_grille, "position:y", _seuil.y + 0.1, 0.7).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	_laisser_aller("elle est enfoncée")
	if tenait and _la_brute_vit():  # les bras libres, elle entre avec les autres
		brute.set_physics_process(true)
		brute.marche.viser(nuit.suite.but(brute))
	nuit.noter("la herse est enfoncée")
	nuit.son("porte_tombe", _seuil)
	bougee.emit()


# --- Sa vie, au survol (barre_de_solidite.gd) ------------------------------------------

## Ce que montre sa barre, lu dans sa vie : {nom, vie, max, solidite, etat, texte}.
func solidite(_point: Vector3) -> Dictionary:
	var etat_dit := "intacte" if cible.pv >= cible.pv_max else "éventrée" if cible.pv <= 0 else "abîmée"
	var comment: String = {
		Etat.HAUTE: "levée : elle n'arrête personne",
		Etat.BASSE: "baissée : elle tient le passage",
		Etat.SOULEVEE: "une brute la soulève, elle plie",
		Etat.ENFONCEE: "enfoncée",
	}[etat]
	return {"nom": "La herse du second mur", "vie": cible.pv, "max": cible.pv_max, "etat": etat_dit,
		"solidite": comment, "texte": _zone_du_treuil.invite() if _zone_du_treuil.a_portee() else ""}


## Secondes depuis son dernier coup ; INF sinon.
func frappee_il_y_a() -> float:
	return INF if _frappee_a < 0 or etat == Etat.ENFONCEE else (Time.get_ticks_msec() - _frappee_a) / 1000.0


## Où sa barre se tient quand on la frappe : au-dessus du passage.
func milieu_de_la_vie() -> Vector3:
	return to_global(_seuil) + Vector3.UP * RELEVEE_M

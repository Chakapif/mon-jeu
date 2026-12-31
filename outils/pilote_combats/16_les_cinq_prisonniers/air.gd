extends RefCounted
## =============================================================================
## air.gd — La plateforme de l'air (le Griffon), au clavier et à la souris (quête 16)
## =============================================================================
## Inspiré du pilote du test (scripts/boss_final/air/pilote_griffon.gd), qui reste aux tests.
## Il lit ce qu'un joueur voit : la posture du Griffon, les ombres rouges et jaunes, les
## îlots, les courants, l'onde ; il n'écrit rien. Le cap se tourne à la souris, on court en
## huit directions, les sorts partent de leur touche, la cible se prend d'un clic droit bref,
## l'autel se touche en marchant dessus (mains.gd).
##   var air := Air.new(mains, plateforme)
##   air.jouer(delta)    à chaque image physique (mains.tic() est fait par le duel)
## Style : « arc » (l'arbalète tire de loin), ou « epee » si l'arme en main est de mêlée.

const Mains := preload("res://outils/pilote_combats/16_les_cinq_prisonniers/mains.gd")
const Calques := preload("res://scripts/calques.gd")
const REACTION := 0.35
const SORTIR := 0.45      # le temps de quitter une zone rouge au dash
const LECTURE := 0.6      # le temps de lire une posture avant de partir
## À l'arbalète, le plus fort d'abord ; ceux qui ne sont pas dans la barre ne partent pas.
const TIRS := ["pluie_fleches_elfe", "fleche_explosive", "tir_en_eventail", "coup_puissant", "lancer_poignards"]
const TOUCHES := ["avancer", "reculer", "pas_gauche", "pas_droite"]
const VUE := 4.0          # rad/s, la main sur la souris
const RAYON_DES_MURS := 7.8  # aux Ruines, du centre aux murs

## Le temps qu'il met à réagir à une couleur, et la part des attaques où il se trompe.
var reaction := REACTION
var rate := 0.0
var hasard := RandomNumberGenerator.new()

var _mains: Mains
var _heros: CharacterBody3D
var _voulu := Vector3.ZERO  # où les touches de marche le mènent, à cette image
var _clic_a := -10.0
var _autel_note := false
var _combat: Node
var _arene: Node3D
var _griffon: Node3D
var _style := "epee"
var _temps := 0.0
var _vues := {}      # ombre colorée -> instant où il l'a vue
var _sorties := {}   # ombre rouge -> où il en sort, dans son repère
var _pas := 0.0
var _sens := 1.0
var _attaques_vues := 0
var _se_trompe := false


func _init(mains: Mains, arene: Node3D) -> void:
	_mains = mains
	_heros = mains.joueur()
	_combat = _heros.get_node("CombatJoueur")
	_arene = arene
	_griffon = arene.griffon
	var arme: String = _heros.get_node("/root/Joueur").personnage.equipement.obtenir("arme")
	_style = "arc" if Catalogue.capacite_selon_arme("coup_puissant", arme).get("effet", "") in ["projectile", "eclair"] \
		or float(Catalogue.capacite_selon_arme("coup_puissant", arme).get("portee", 0.0)) > 6.0 else "epee"
	_mains.noter("plateforme de l'air : le Griffon, style « %s » (arme « %s »)" % [_style, arme])


func tout_relacher() -> void:
	_voulu = Vector3.ZERO


func jouer(delta: float) -> void:
	_temps += delta
	tout_relacher()
	_decider(delta)
	_mains.courir(_voulu)


func _decider(delta: float) -> void:
	if _arene.esprit.porte(_heros):
		return
	if _griffon.historique.size() != _attaques_vues:
		_attaques_vues = _griffon.historique.size()
		_se_trompe = hasard.randf() < rate
	_parer()
	if _arene.en_courant(_heros):
		return
	if _griffon.etat == _griffon.Etat.VAINCU:
		_finir()
		return
	if _esquiver():
		return
	if _heros.get_node("Ciblage").cible_actuelle() != _griffon.cible and _temps - _clic_a > 0.4:
		_clic_a = _temps
		_mains.designer(_griffon.cible)
	var but := _ilot_voulu()
	if but != "" and not _sur(but):
		# Le dernier sort finit, s'il reste le temps de faire le trajet.
		if _combat.incante() and _griffon._temps < 1.8:
			return
		aller_sur(but)
		return
	if but == "ruines" and _se_mettre_a_l_abri():
		return
	_se_battre(delta)


## Marche vers le courant qui mène à [param usage] (à appeler à chaque image).
func aller_sur(usage: String) -> void:
	tout_relacher()
	if _arene.en_courant(_heros) or _sur(usage):
		return
	var ici: Node3D = _arene.ilot_le_plus_proche(_heros.global_position)
	for courant: Node3D in _arene.courants:
		if courant.de == ici and courant.vers == _arene.ilots[usage]:
			_marcher_vers(_contourner(ici, courant.entree()))
			return


## Marche droit sur [param cible], jusqu'à portée d'épée.
func approcher(cible: Node3D) -> void:
	tout_relacher()
	if cible.distance_bord(_heros.global_position) > 1.4:
		_marcher_vers(_contourner(_arene.ilot_le_plus_proche(_heros.global_position), cible.global_position))
	else:
		_faire_face(cible.global_position)


## Marche jusque derrière un mur des Ruines. Vrai une fois à l'abri.
func aller_a_l_abri() -> bool:
	if not _sur("ruines"):
		aller_sur("ruines")
		return false
	tout_relacher()
	_se_mettre_a_l_abri()
	return _arene.a_l_abri(_heros)


# --- Ce qu'il décide --------------------------------------------------------------

func _sur(usage: String) -> bool:
	return _arene.ilots[usage].contient(_heros.global_position) and not _arene.en_courant(_heros)


# La posture dit l'îlot ; il lui faut un instant pour la lire.
func _ilot_voulu() -> String:
	if _se_trompe:
		return ""
	var etats: Dictionary = _griffon.Etat
	match _griffon.etat:
		etats.FLECHE:
			return "roc" if _griffon._temps > LECTURE else ""
		etats.AILES, etats.RAFALE:
			return "ruines" if _griffon._temps > LECTURE or _griffon.etat == etats.RAFALE else ""
		etats.PLANTE:
			return "roc" if _style == "epee" else ""  # un courant a pu l'emporter
		etats.COUVE:
			return "nid" if _griffon._temps > LECTURE else ""
		etats.SERRES:
			return "nid" if _griffon.defend_le_nid() else ""
		_:
			return ""


# Derrière un mur, jusqu'à ce que l'onde soit passée.
func _se_mettre_a_l_abri() -> bool:
	var onde: Node3D = _arene.onde
	if onde.en_route and onde.rayon > onde.distance(_heros.global_position) + 1.0:
		return false
	var place: Vector3 = onde.place_abritee(_heros.global_position)
	if _a_plat(place - _heros.global_position).length() < 0.5:
		return false
	_marcher_vers(_contourner(_arene.ilots["ruines"], place))
	return true


func _parer() -> void:
	if _se_trompe:
		return
	for ombre: Node3D in _ombres():
		if ombre.jaune and ombre.cible == _heros and _vue_depuis(ombre) > reaction and ombre.restant < 1.0:
			_mains.lancer("blocage")


# Rouge sous les pieds : il choisit une fois la sortie la plus proche, y court, au
# dash s'il peut, et n'y revient pas avant que ce soit tombé.
func _esquiver() -> bool:
	if _se_trompe:
		return false
	for ombre: Node3D in _ombres():
		if ombre.jaune or _vue_depuis(ombre) < reaction \
				or _a_plat(_heros.global_position - ombre.global_position).length() > ombre.rayon + 0.8:
			continue
		# Le sort presque fini part avant l'esquive, s'il reste de quoi sortir.
		if _combat.incante() and _reste_a_incanter() < ombre.restant - SORTIR:
			return true
		if not _sorties.has(ombre.get_instance_id()):
			_sorties[ombre.get_instance_id()] = _choisir_la_sortie(ombre)
		var sortie: Vector3 = ombre.to_global(_sorties[ombre.get_instance_id()])
		if _a_plat(sortie - _heros.global_position).length() < 0.4:
			return true  # dehors : il attend que ça tombe
		_marcher_vers(sortie)
		var ici: Node3D = _arene.ilot_le_plus_proche(_heros.global_position)
		var au_bout: Vector3 = _heros.global_position + _heros.devant() * 6.5
		if _combat.recharge_restante("dash") == 0.0 and ombre.contient(_heros.global_position) \
				and ici.distance_au_centre(au_bout) < ici.rayon - 1.0:
			_mains.lancer("dash")
		return true
	return false


# Un point juste hors de la zone, sur l'îlot, sans traverser le Griffon planté.
func _choisir_la_sortie(ombre: Node3D) -> Vector3:
	var ilot: Node3D = _arene.ilot_le_plus_proche(_heros.global_position)
	var meilleure := Vector3.ZERO
	var courte := INF
	for k in 24:
		var place: Vector3 = Vector3.RIGHT.rotated(Vector3.UP, TAU * k / 24.0) * (ombre.rayon + 1.2)
		var point: Vector3 = ombre.to_global(place)
		var chemin := _a_plat(point - _heros.global_position).length()
		if ilot.distance_au_centre(point) < ilot.rayon - 0.8 and chemin < courte and _voie_libre(point) \
				and _a_plat(point - _griffon.global_position).length() > (3.0 if _griffon.cible.au_sol else 0.0) \
				and _arene.courants.all(func(c: Node3D) -> bool:
					return _a_plat(point - c.entree()).length() > float(c.fiche["rayon_m"]) + 0.5):
			courte = chemin
			meilleure = place
	return meilleure


func _se_battre(delta: float) -> void:
	var par_terre: bool = _griffon.etat == _griffon.Etat.PLANTE or (_griffon.etat == _griffon.Etat.SONNE and _sur("nid"))
	if _style == "epee" and par_terre:
		approcher(_griffon.cible)
		_mains.lancer("coup_puissant")
		return
	if _combat.incante():
		return
	_faire_face(_griffon.global_position)
	if _griffon.etat == _griffon.Etat.COUVE:
		_se_decaler()  # ailes refermées : frapper ne sert à rien
		return
	# Derrière son mur, il attend sans s'écarter.
	if _griffon.etat in [_griffon.Etat.AILES, _griffon.Etat.RAFALE] and _arene.a_l_abri(_heros):
		return
	# Le bec planté ou délogé du Nid, il ne se défend plus : la boule de feu a le temps de partir.
	if _style == "arc" and _griffon.etat in [_griffon.Etat.PLANTE, _griffon.Etat.SONNE] and _mains.a_sort("boule_de_feu") \
			and _combat.recharge_restante("boule_de_feu") == 0.0 and not _combat.en_action() and _assez_de_temps("boule_de_feu"):
		_voulu = Vector3.ZERO
		if not _mains.en_mouvement():
			_mains.lancer("boule_de_feu")
		return
	if _style == "sorts":
		# Un pas de côté entre deux sorts : rester sur place attire les serres.
		if _pas > 0.0:
			_pas -= delta
			_se_decaler()
			return
		for sort: String in ["foudre", "boule_de_feu"]:
			if _combat.recharge_restante(sort) == 0.0 and _assez_de_temps(sort) and _mains.lancer(sort):
				_pas = 0.3
				_sens = -_sens
				return
	for attaque: String in (["lancer_poignards"] if _style == "epee" else TIRS):
		if _style == "sorts" and attaque == "coup_puissant":
			continue
		_mains.lancer(attaque)
	_pas -= delta
	if _pas < -0.35:
		_pas = 0.0
		_sens = -_sens
	_se_decaler()


# Pas de sort de 2 s quand le rouge ou la rafale arrive dans la seconde.
func _assez_de_temps(sort: String) -> bool:
	var duree := float(Catalogue.obtenir_capacite(sort)["incantation_s"])
	for ombre: Node3D in _ombres(false):
		if ombre.cible == _heros and ombre.restant < duree + 0.2:
			return false
	return true


func _reste_a_incanter() -> float:
	return float(_combat._incantation["incantation_s"]) - _combat._incante


func _finir() -> void:
	if not _sur("nid"):
		aller_sur("nid")
	elif _arene.autel.allume:
		if not _autel_note:
			_autel_note = true
			_mains.noter("le Griffon est vaincu : il marche à l'autel de l'air")
		_marcher_vers(_arene.autel.global_position)  # il se touche au contact


# --- Se déplacer -------------------------------------------------------------------

func _ombres(colorees := true) -> Array:
	var liste := []
	for ombre: Node3D in _heros.get_tree().get_nodes_in_group("frappes_air"):
		if ombre.est_coloree and not _vues.has(ombre.get_instance_id()):
			_vues[ombre.get_instance_id()] = _temps
		if ombre.est_coloree or not colorees:
			liste.append(ombre)
	return liste


func _vue_depuis(ombre: Node3D) -> float:
	return _temps - _vues.get(ombre.get_instance_id(), _temps)


static func _a_plat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)


# La souris tourne le cap vers ce point.
func _faire_face(point: Vector3) -> void:
	var vers := _a_plat(point - _heros.global_position)
	if vers.length() > 0.1:
		_mains.tourner_vers(point)


# Les touches de marche vers ce point, quel que soit le cap.
func _marcher_vers(point: Vector3) -> void:
	_faire_face(point)
	_voulu = _a_plat(point - _heros.global_position)


# De côté, face au Griffon, sans jamais s'approcher du vide.
func _se_decaler() -> void:
	var ilot: Node3D = _arene.ilot_le_plus_proche(_heros.global_position)
	var cote: Vector3 = _heros.devant().cross(Vector3.UP) * _sens
	var dedans := _a_plat(ilot.global_position - _heros.global_position)
	if dedans.length() > ilot.rayon * 0.45 and cote.dot(dedans) < 0.0:
		_sens = -_sens
	if dedans.length() > ilot.rayon * 0.6:
		_marcher_vers(ilot.global_position)
		return
	_voulu = _heros.devant().cross(Vector3.UP) * (1.0 if _sens > 0.0 else -1.0)  # Q ou E


# Aux Ruines, des murs : il va droit au premier de ces points qu'aucun ne cache.
# Au Nid, il passe à côté de l'autel.
func _contourner(ilot: Node3D, but: Vector3) -> Vector3:
	if ilot.usage == "roc" or _voie_libre(but):
		return but
	if ilot.usage == "nid":
		var cote := _a_plat(ilot.to_local(_heros.global_position)).normalized()
		var tour := 1.0 if cote.cross(_a_plat(ilot.to_local(but))).y >= 0.0 else -1.0
		return ilot.to_global(cote.rotated(Vector3.UP, tour * 1.0) * 2.2)
	var la: Vector3 = _a_plat(ilot.to_local(but))
	var ici: Vector3 = _a_plat(ilot.to_local(_heros.global_position))
	var etapes: Array[Vector3] = [la.normalized() * 5.5, Vector3.ZERO]
	for k: int in [1, -1, 2, -2, 3, -3]:
		etapes.append(ici.normalized().rotated(Vector3.UP, k * 0.3) * (RAYON_DES_MURS + 1.6))
	for etape in etapes:
		var point: Vector3 = ilot.to_global(etape)
		if _a_plat(point - _heros.global_position).length() > 0.5 and _voie_libre(point):
			return point
	return ilot.global_position


# Trois rayons, de la largeur du héros, à hauteur de taille.
func _voie_libre(point: Vector3) -> bool:
	var vers := _a_plat(point - _heros.global_position)
	var cote := vers.normalized().cross(Vector3.UP) * 0.5
	for ecart: Vector3 in [Vector3.ZERO, cote, -cote]:
		var de := _heros.global_position + Vector3.UP + ecart
		var requete := PhysicsRayQueryParameters3D.create(de, de + vers, Calques.DECOR, [_heros.get_rid()])
		if not _heros.get_world_3d().direct_space_state.intersect_ray(requete).is_empty():
			return false
	return true

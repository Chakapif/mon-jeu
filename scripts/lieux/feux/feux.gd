extends "res://scripts/lieux/lieu_vivant.gd"
## =============================================================================
## feux.gd — Les feux d'alarme : sept bûchers, une torche, et le temps qui court
## =============================================================================
## Sept collines autour du départ, sept bûchers. Un seul brûle. On y prend une torche : elle
## s'éteint vite, chaque feu allumé la ranime, et elle occupe la main du bouclier. Trois
## sommets sont gardés. Rien n'oblige à tuer un garde ; mais celui qu'on laisse derrière
## étouffe son feu un peu plus tard, et on voit sa fumée faiblir.
##
## Sans nous : un garde quitte sa colline, va étouffer le dernier feu, et rentre. La braise
## reprend. Raté : les feux meurent un par un, le dernier allumé d'abord. Gagné : les sept
## fumées restent, pour toute la partie.

const Bucher := preload("res://scripts/lieux/feux/bucher.gd")
const Torche := preload("res://scripts/lieux/feux/torche.gd")
const CoupDeGarde := preload("res://scripts/lieux/coup_de_garde.gd")
const ObjetPorte := preload("res://scripts/lieux/objet_porte.gd")
const Porteur := preload("res://scripts/lieux/porteur.gd")
const ZoneACliquer := preload("res://scripts/zone_a_cliquer.gd")
const Arbres := preload("res://scripts/arbres.gd")
const Apparition := preload("res://scripts/apparition.gd")
const Navigation := preload("res://scripts/navigation_ennemis.gd")

var buchers: Array[Node3D] = []
var torche: Node3D
## Secondes de flamme qui restent à la torche.
var reste := 0.0

var _image: Node3D
var _allumes: Array[Node3D] = []   # dans l'ordre où ils ont pris
var _sans_feu := 0.0
var _vie := 0
var _pas := 0                      # où en est la ronde
var _attend := 0.0


# --- Construire ------------------------------------------------------------------------------

func _preparer() -> void:
	for place: Dictionary in fiche["buchers"]:
		var bucher := Bucher.new()
		add_child(bucher)
		bucher.global_position = _au_sol(to_global(Vector3(place["x"], 0.0, place["z"])))
		buchers.append(bucher)
		_ouvrir_une_clairiere(bucher.global_position)
		ZoneACliquer.poser(bucher, Vector3(3.4, 3.4, 3.4), 4.4, _ce_qu_on_lit.bind(bucher), _prendre_une_torche.bind(bucher)) \
			.add_to_group(Porteur.SOURCES)
	Navigation.refaire(self)
	_image = Torche.new()
	torche = ObjetPorte.creer("torche", _image)
	add_child(torche)
	torche.pose.connect(_sur_pose)
	_ranger_la_torche()


# Rien n'est retiré de la carte : ces arbres ne se dessinent plus et ne gênent plus.
func _ouvrir_une_clairiere(ici: Vector3) -> void:
	var rayon: float = fiche["clairiere_m"]
	var nature := get_tree().current_scene.get_node_or_null("Essais/Nature")
	if nature != null:
		for modele: String in nature.groupes:
			var lieux: PackedVector2Array = nature.groupes[modele].lieux
			for rang in lieux.size():
				if lieux[rang].distance_to(Vector2(ici.x, ici.z)) < rayon:
					nature.montrer(modele, rang, false)
	for decor: String in ["DecorsForest", "ForestFar", "DecorsCollines"]:
		var foret := get_tree().current_scene.find_child(decor, true, false)
		if foret != null:
			for corps: StaticBody3D in foret.find_children("*", "StaticBody3D", true, false):
				if _a_plat(corps.global_position, ici) < rayon and Arbres.est_un_arbre(corps):
					corps.visible = false
					corps.collision_layer = 0


func _au_sol(point: Vector3) -> Vector3:
	var y: Variant = sol(point)
	return Vector3(point.x, y if y != null else point.y, point.z)


func _premier() -> Node3D:
	return buchers[int(fiche["premier"])]


# Un garde debout à chaque sommet qui en a un : les morts sont remplacés.
func _poster_les_gardes() -> void:
	for i in buchers.size():
		var place: Dictionary = fiche["buchers"][i]
		if place.has("garde") and not _vivant(buchers[i].garde):
			buchers[i].garde = _faire_un_garde(place["garde"], _poste(i))


# Un mort finit par disparaître : ne pas garder un nœud effacé.
func _oublier_les_disparus() -> void:
	for bucher in buchers:
		if not is_instance_valid(bucher.garde):
			bucher.garde = null


func _poste(i: int) -> Vector3:
	var ecart: Array = fiche["poste_m"]
	return _au_sol(buchers[i].global_position + Vector3(ecart[0], 0.0, ecart[1])) + Vector3.UP * 0.1


func _faire_un_garde(sorte: String, ou: Vector3) -> CharacterBody3D:
	var r: Dictionary = fiche["gardes"][sorte]
	var garde := Apparition.creer(r["pnj"])
	add_child(garde)
	garde.deplacer_poste(ou)
	var coup := CoupDeGarde.new()
	coup.preparer(garde, r["coup"], self)
	coup.annonce.connect(func(quoi: String) -> void: get_node("/root/Debug").noter("combat", "%s : %s annoncé" % [r["pnj"], quoi]))
	coup.tombe.connect(func(touches: Array) -> void: regle("esquivé" if touches.is_empty() else "touché"))
	if r["coup"].get("souffle", false):
		coup.a_touche.connect(_souffler_la_torche)
	return garde


# --- Les étapes -------------------------------------------------------------------------------

func _entrer_dans(nouvelle: String, _avant: String) -> void:
	_pas = 0
	_attend = 0.0
	_oublier_les_disparus()
	match nouvelle:
		"veille":
			for bucher in buchers:
				bucher.eteindre(0.0 if _avant == "" else 1.0)
			_premier().allumer(0.5)
			_ranger_la_torche()
			_poster_les_gardes()
			_rappeler_les_gardes()
		"ronde":
			if not _vivant(_celui_de_la_ronde()):
				passer_a("veille")
		"course":
			if not engage and not s_engager():
				passer_a("veille")
				return
			_rappeler_les_gardes()
			_allumes = [_premier()]
			_sans_feu = 0.0
			_vie = get_node("/root/Joueur").personnage.obtenir_pv()
		"s_eteignent":
			_ranger_la_torche()
		"allumes":
			for bucher in buchers:
				bucher.faiblir(1.0)
				if not bucher.allume:
					bucher.allumer()
			_ranger_la_torche()


func _vivre(delta: float) -> void:
	if heros != null:
		Porteur.de(heros)  # dès qu'il est là : sans lui, F ne prendrait pas la première torche
	_oublier_les_disparus()
	match etape:
		"ronde":
			_faire_la_ronde(delta)
		"course":
			_courir(delta)
		"s_eteignent":
			_attend += delta
			if _attend >= float(fiche["meurent_toutes_les_s"]):
				_attend = 0.0
				if _allumes.is_empty():
					passer_a("veille")
				else:
					_allumes.pop_back().eteindre(1.0)


func _se_relacher(issue: String) -> void:
	if issue != GAGNE:
		passer_a("s_eteignent")
		return
	# Leur lumière achève ceux qui les éteignaient.
	for bucher in buchers:
		if _vivant(bucher.garde):
			bucher.garde.subir_degats(bucher.garde.pv_max * 10)
	get_node("/root/Joueur").inventaire.gagner_pieces(int(fiche["recompense"]["pieces"]))
	get_node("/root/Sons").jouer("butin")
	memoire["aide"] = true  # pour le siège : voir la fiche de l'essai
	passer_a("allumes")


# --- La torche ----------------------------------------------------------------------------------

func _ranger_la_torche() -> void:
	reste = 0.0
	if torche.porteur != null:
		torche.porteur.poser()
	torche.visible = false
	torche.prenable = false
	_image.montrer(0.0)


func _ce_qu_on_lit(bucher: Node3D) -> String:
	var joueur := get_tree().get_first_node_in_group("joueur") as Node3D
	if joueur == null or not bucher.allume or etape == "allumes" or Porteur.de(joueur).porte() != null:
		return ""
	return "prendre une torche" if etape == "course" or calme() else ""


func _prendre_une_torche(bucher: Node3D) -> bool:
	var joueur := get_tree().get_first_node_in_group("joueur") as Node3D
	if _ce_qu_on_lit(bucher) == "" or torche.en_vol:
		return false
	reste = 0.0
	torche.visible = true
	torche.prenable = true
	torche.se_poser(joueur.global_position)
	if not Porteur.de(joueur).prendre(torche):
		_ranger_la_torche()
		return false
	reste = fiche["torche_s"]
	if etape != "course":
		passer_a("course")
	return true


# Le garde des neiges souffle dessus.
func _souffler_la_torche(quel_heros: Node3D) -> void:
	if torche.porteur != null and torche.porteur.get_parent() == quel_heros and reste > 0.0:
		reste = 0.0
		regle("torche soufflée")
		noter("torche soufflée")


# Lancée sur un garde, elle le brûle et le sonne.
func _sur_pose(point: Vector3) -> void:
	if etape != "course" or reste <= 0.0:
		return
	for bucher in buchers:
		var garde: CharacterBody3D = bucher.garde
		if _vivant(garde) and garde.global_position.distance_to(point) < float(fiche["brule"]["rayon_m"]):
			garde.subir_degats(roundi(garde.pv_max * float(fiche["brule"]["part"])))
			garde.etourdir(fiche["brule"]["sonne_s"])
			regle("garde brûlé")


# --- La course -----------------------------------------------------------------------------------

func _courir(delta: float) -> void:
	var ou := torche.global_position
	if torche.porteur != null:
		ou = torche.porteur.get_parent().global_position
	var frappe := _part_du_coup()
	_bruler(delta, ou, frappe)
	for bucher in buchers:
		if bucher.allume:
			_surveiller_le_feu(bucher, delta)
			continue
		bucher.prise = maxf(bucher.prise - frappe, 0.0)
		var contre: bool = reste > 0.0 and not torche.en_vol and _a_plat(ou, bucher.global_position) <= float(fiche["contre_m"])
		if bucher.chauffer(delta, fiche["prend_s"], contre):
			_allumer(bucher)
	if _allumes.size() == buchers.size():
		se_degager(GAGNE)
	elif _sans_feu > float(fiche["abandon_s"]):
		se_degager(QUITTE)


# La flamme de la torche : un feu la ranime, le temps et les coups la mangent.
func _bruler(delta: float, ou: Vector3, frappe: float) -> void:
	if torche.porteur != null:
		reste -= float(fiche["coup_coute_s"]) * frappe
	reste = maxf(reste - delta, 0.0)
	if not torche.en_vol and torche.visible and _allumes.any(func(b: Node3D) -> bool:
			return _a_plat(ou, b.global_position) <= float(fiche["ranime_m"])):
		reste = fiche["torche_s"]
	_image.montrer(reste / float(fiche["torche_s"]))
	_sans_feu = _sans_feu + delta if reste <= 0.0 else 0.0


# Ce que coûte le coup reçu à cette image : 0 aucun, 1 un vrai coup, entre les deux une égratignure.
func _part_du_coup() -> float:
	var perso: Object = get_node("/root/Joueur").personnage
	var perdu: float = float(_vie - perso.obtenir_pv()) / perso.obtenir_pv_max()
	_vie = perso.obtenir_pv()
	if perdu <= 0.0:
		return 0.0
	return 1.0 if perdu >= float(fiche["petit_coup"]["sous_part"]) else float(fiche["petit_coup"]["reste"])


func _allumer(bucher: Node3D) -> void:
	bucher.allumer()
	bucher.reste = fiche["etouffe_apres_s"]
	_allumes.append(bucher)
	regle("allumé")
	noter("feu %d allumé, %d sur %d" % [buchers.find(bucher), _allumes.size(), buchers.size()])
	get_node("/root/Sons").jouer("bombe_feu_impact", bucher.global_position)


# Le compte ne descend pas tant que son garde se bat.
func _surveiller_le_feu(bucher: Node3D, delta: float) -> void:
	var garde: CharacterBody3D = bucher.garde
	if bucher == _premier() or not _vivant(garde):
		bucher.faiblir(1.0)
		return
	if garde.etat == garde.Etat.REPOS or garde.etat == garde.Etat.RETOUR:
		bucher.reste -= delta
	bucher.faiblir(clampf(bucher.reste / float(fiche["faiblit_s"]), 0.0, 1.0))
	if bucher.reste > 0.0:
		return
	garde._jouer(garde.anim_attaque, true)
	bucher.eteindre(0.5)
	_allumes.erase(bucher)
	regle("étouffé")
	noter("feu %d étouffé par son garde" % buchers.find(bucher))
	get_node("/root/Sons").jouer("bombe_fumigene_impact", bucher.global_position)


# --- Sans nous --------------------------------------------------------------------------------------

func _celui_de_la_ronde() -> CharacterBody3D:
	return buchers[int(fiche["ronde"]["garde"])].garde


# Il descend de sa colline, étouffe le dernier feu, attend, puis rentre. La braise reprend.
func _faire_la_ronde(delta: float) -> void:
	var garde := _celui_de_la_ronde()
	if not _vivant(garde) or depuis > float(fiche["ronde"]["au_plus_s"]):
		passer_a("veille")
		return
	match _pas:
		0:
			_envoyer(garde, _poste(int(fiche["premier"])))
			_pas = 1
		1:
			if garde.etat == garde.Etat.REPOS and _a_plat(garde.global_position, _premier().global_position) < 6.0:
				garde._regarder(_premier().global_position - garde.global_position)
				garde._jouer(garde.anim_attaque, true)
				_premier().eteindre(1.5)
				get_node("/root/Sons").jouer("bombe_fumigene_impact", _premier().global_position)
				noter("le dernier feu est étouffé")
				_pas = 2
		2:
			_attend += delta
			if _attend >= float(fiche["ronde"]["reste_s"]):
				_envoyer(garde, _poste(int(fiche["ronde"]["garde"])))
				_pas = 3
				_attend = 0.0
		3:
			_attend += delta
			if _attend >= float(fiche["ronde"]["reprend_s"]):
				passer_a("veille")


# Il y va à pied, par la carte des chemins, comme il rentre à son poste après un combat.
func _envoyer(garde: CharacterBody3D, ou: Vector3) -> void:
	garde.poste = ou
	if garde.etat == garde.Etat.REPOS:
		garde._changer_etat(garde.Etat.RETOUR)


func _rappeler_les_gardes() -> void:
	for i in buchers.size():
		if _vivant(buchers[i].garde) and _a_plat(buchers[i].garde.poste, _poste(i)) > 1.0:
			_envoyer(buchers[i].garde, _poste(i))


# --- Outils -------------------------------------------------------------------------------------------

static func _vivant(garde: Variant) -> bool:
	return is_instance_valid(garde) and garde.est_vivant()


static func _a_plat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


## Au pied du bûcher qui fume, tourné vers lui.
func amener_le_heros() -> String:
	fiche["arrivee_m"] = [_premier().position.x + 6.0, 0.0, _premier().position.z + 6.0]
	var dit := super()
	var joueur := get_tree().get_first_node_in_group("joueur") as CharacterBody3D
	if joueur != null:
		var vers := _premier().global_position - joueur.global_position
		joueur.cap = atan2(vers.x, vers.z)
		joueur.camera_rig.rotation.y = joueur.cap + PI
	return dit

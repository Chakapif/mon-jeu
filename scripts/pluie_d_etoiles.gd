extends Node3D
## =============================================================================
## pluie_d_etoiles.gd — Une étoile tombe, un gardien en sort, il laisse du métal
## =============================================================================
## Système « pluie_d_etoiles », réservé à la carte d'essai. Réglages :
## data/pluie_d_etoiles.json.
##  1. rare et annoncée, une étoile traverse le ciel et tombe loin du héros. La chute,
##     le choc et le cratère sont ceux des météorites (meteorites.gd) ; la traînée et la
##     colonne de lumière qui la montrent de loin sont dans etoile_vue.gd ;
##  2. quand le héros s'approche, le gardien sort du cratère (gardien_etoile.gd) ;
##  3. mort, son corps porte le fer d'étoile (objets.json), à fouiller comme un autre.
## Si personne ne vient, elle s'éteint. /etoile en fait tomber une tout de suite.
##
## Rien ne calcule entre deux étoiles : une seule minuterie attend l'heure. Avec l'horloge du
## monde (horloge_du_monde.gd, événement « etoiles »), c'est elle qui dit l'heure : l'étoile
## arrive seule, sans signes ni message, et s'éteint si le héros ne vient pas (choix provisoire).
## Tant que l'histoire n'est pas finie, l'horloge n'en fait tomber aucune (« pendant_l_histoire ») :
## la première est celle d'après la fin (histoire/acte4/etoile_apres_la_fin.gd).

signal annoncee(point: Vector3)
signal reveillee(gardien: CharacterBody3D)
## [param comment] : « vaincue », « éteinte » ou « abandonnée ».
signal finie(comment: String)

enum Etape { RIEN, CHUTE, CRATERE, COMBAT, CORPS }

const SYSTEME := "pluie_d_etoiles"
const GROUPE := "pluie_d_etoiles"
const CHEMIN := "res://scripts/bdd/data/pluie_d_etoiles.json"
const NATURE := "res://scripts/bdd/data/nature.json"
const CONSTRUCTION := "res://scripts/bdd/data/construction.json"
const ID := "gardien_etoile"
const Apparition := preload("res://scripts/apparition.gd")
const PlaceDeCombat := preload("res://scripts/place_de_combat.gd")
const Navigation := preload("res://scripts/navigation_ennemis.gd")
const AbriDuHeros := preload("res://scripts/abri_du_heros.gd")
const HorsDesRoutes := preload("res://scripts/hors_des_routes.gd")
const Calques := preload("res://scripts/calques.gd")
const Vue := preload("res://scripts/etoile_vue.gd")
const Commandes := "res://scripts/commandes_terminal.gd"
const ESSAIS := 16           # points essayés à chaque fois
const RONDE_S := 0.25        # pendant qu'une étoile est là, et seulement alors
const BORD_DU_MONDE := 245.0 # m : au-delà, le héros est dans un autre monde
const PLUS_HAUT := 60.0      # m : plus haut que tout relief, pour chercher le sol
const FONDU_S := 8.0         # le cratère s'efface en autant de secondes
const LONGTEMPS := 100000.0
const Horloge := preload("res://scripts/horloge_du_monde.gd")
const A_L_HORLOGE := "etoiles"  # son nom dans horloge_du_monde.json
const FIN_DE_L_HISTOIRE := "fait:fin_eteinte"  # le_nord_s_endort.gd

static var _lus := {}

## Les tests en fixent la graine.
var tirage := RandomNumberGenerator.new()
var etape := Etape.RIEN
var point := Vector3.ZERO        ## où elle tombe, ou est tombée
var chute: Node3D                ## la météorite (meteorite.gd), puis son cratère
var gardien: CharacterBody3D

var _heure := Timer.new()
var _ronde := Timer.new()
var _temps := 0.0                # secondes dans cette étape
var _raison := ""                # pourquoi elle attend : noté une fois
var _interdits: Array = []       # construction.json, « zones_interdites »
var _routes: HorsDesRoutes       # lues à la première recherche
var _horloge: Node               # celle de la carte, si elle connaît les étoiles


static func reglages() -> Dictionary:
	if _lus.is_empty():
		_lus = JSON.parse_string(FileAccess.get_file_as_string(CHEMIN))
	return _lus


func _ready() -> void:
	if not Catalogue.systeme_actif(SYSTEME):
		return
	add_to_group(GROUPE)
	tirage.randomize()
	_interdits = JSON.parse_string(FileAccess.get_file_as_string(CONSTRUCTION))["zones_interdites"]
	_heure.one_shot = true
	_ronde.wait_time = RONDE_S
	for minuterie: Timer in [_heure, _ronde]:
		minuterie.process_callback = Timer.TIMER_PROCESS_PHYSICS
		add_child(minuterie)
	_heure.timeout.connect(_c_est_l_heure)
	_ronde.timeout.connect(_faire_la_ronde)
	if ResourceLoader.exists(Commandes):
		(load(Commandes) as GDScript).ajouter("etoile",
				"fait tomber une étoile près de toi : son gardien laisse du fer d'étoile", commande)
	_ecouter_l_horloge.call_deferred()  # l'horloge est posée par main.gd


func _ecouter_l_horloge() -> void:
	if _horloge != null:
		return
	var horloge := Horloge.de(self)
	# Sous un outil (test, film, photo), l'horloge ne tourne pas : sa propre minuterie.
	var tourne: bool = Horloge.imposee > 0 or Horloge.imposee == 0 and horloge != null and not horloge._sous_un_outil()
	var nous_connait: bool = horloge != null and horloge.reglages["evenements"].has(A_L_HORLOGE) \
			and Catalogue.systeme_actif(Horloge.SYSTEME)
	# Branchée même si l'horloge ne tourne pas encore : mise en route plus tard, elle ferait venir une
	# étoile que personne ne finit, et plus aucune vague ni aucun dragon n'arriverait.
	if nous_connait and not horloge.est_la.is_connected(_sur_l_heure):
		horloge.est_la.connect(_sur_l_heure)
		horloge.fini.connect(_sur_fin_de_l_horloge)
	if nous_connait and (tourne or horloge.etat(A_L_HORLOGE) == Horloge.LA):
		_horloge = horloge
		_heure.stop()
		if _horloge.etat(A_L_HORLOGE) == Horloge.LA:  # partie relue en pleine étoile
			_sur_l_heure(A_L_HORLOGE, 0)
		return
	_prevoir()


func _sur_l_heure(id: String, _rang: int) -> void:
	if id != A_L_HORLOGE:
		return
	if _horloge == null:  # elle s'est mise à tourner après le chargement : c'est elle qui dit l'heure
		_horloge = Horloge.de(self)
		_heure.stop()
	_c_est_l_heure()


# /stop, ou l'horloge qui la finit elle-même.
func _sur_fin_de_l_horloge(id: String, _rang: int) -> void:
	if id != A_L_HORLOGE:
		return
	_heure.stop()
	if en_cours():
		if is_instance_valid(gardien) and etape == Etape.COMBAT:
			gardien.queue_free()
		_finir("éteinte")


## Secondes avant la prochaine ; 0 : aucune n'est prévue.
func prochaine_dans() -> float:
	return _heure.time_left


func en_cours() -> bool:
	return etape != Etape.RIEN


# --- Quand ------------------------------------------------------------------------

func _prevoir() -> void:
	if _horloge != null:
		return  # l'horloge dit quand
	var entre: Array = reglages()["entre_s"]
	if float(entre[1]) > 0.0:
		_heure.start(maxf(tirage.randf_range(entre[0], entre[1]), 1.0))


func _c_est_l_heure() -> void:
	if en_cours():
		return
	if _horloge != null and l_histoire_continue():
		_noter("son heure, mais l'histoire n'est pas finie : aucune ne tombe")
		_horloge.finir(A_L_HORLOGE)
		return
	if _horloge != null and (_horloge.etat(A_L_HORLOGE) != Horloge.LA
			or _horloge.depuis(A_L_HORLOGE) > float(reglages()["reste_s"])):
		_horloge.finir(A_L_HORLOGE)  # pas de place à temps : ce sera la prochaine fois
		return
	var joueur := _joueur()
	var raison := pourquoi_pas(joueur)
	if raison == "":
		var ou: Variant = chercher(joueur.global_position)
		if ou != null:
			tomber(ou)
			return
		raison = "aucun endroit dégagé autour du héros"
	if raison != _raison:
		_raison = raison
		_noter("attend : %s" % raison)
	_heure.start(float(reglages()["attend_s"]))


## Vrai : une histoire est en cours ici, et les étoiles de l'horloge attendent sa fin.
func l_histoire_continue() -> bool:
	return Catalogue.systeme_actif("histoire") and not reglages()["pendant_l_histoire"] \
			and not get_node("/root/Joueur").histoire.sait(FIN_DE_L_HISTOIRE)


## Pourquoi ce n'est pas le moment, "" si ça l'est.
func pourquoi_pas(joueur: Node3D) -> String:
	if joueur == null:
		return "personne debout"
	if get_tree().get_first_node_in_group("meteorites") == null:
		return "les météorites sont éteintes"
	if get_tree().get_nodes_in_group("vagues").any(func(v: Node) -> bool: return v.en_cours()):
		return "une vague"
	if get_tree().get_nodes_in_group("boss").any(
			func(b: Node) -> bool: return b.has_method("en_combat") and b.en_combat()):
		return "un boss"
	var final := get_tree().get_first_node_in_group("boss_final")
	if final != null and final.get("essai") != null and final.essai.en_essai \
			or get_tree().get_first_node_in_group("mort_gratuite") != null:
		return "un essai"
	if joueur.get_node("Regeneration").en_combat():
		return "un combat"
	if AbriDuHeros.sur_les_iles(joueur) or not AbriDuHeros.batiments(joueur).is_empty():
		return "sur les îles ou dans un bâtiment"
	var sol: Variant = PlaceDeCombat.terrain(self, joueur.global_position)
	if sol == null or joueur.global_position.y - float(sol) > 4.0 or maxf(absf(joueur.global_position.x), absf(joueur.global_position.z)) > BORD_DU_MONDE:
		return "loin du sol de la carte"
	return ""


# --- Où ---------------------------------------------------------------------------

## Un endroit où elle peut tomber, autour de [param autour] ; null s'il n'y en a pas.
func chercher(autour: Vector3) -> Variant:
	var de: Array = reglages()["distance_m"]
	var postes := _postes()
	for essai in ESSAIS:
		var ici := autour + Vector3.FORWARD.rotated(Vector3.UP, tirage.randf() * TAU) * tirage.randf_range(de[0], de[1])
		var sol: Variant = PlaceDeCombat.terrain(self, Vector3(ici.x, PLUS_HAUT, ici.z))
		if sol == null:
			continue
		ici.y = sol
		if refus(ici, postes) == "" and _un_chemin_y_mene(autour, ici):
			return ici
	return null


## Pourquoi elle ne peut pas tomber sur ce point du sol, "" si elle peut.
func refus(ici: Vector3, postes: Array = _postes()) -> String:
	if _hors_de_la_carte(ici):
		return "bord de la carte"
	var a_plat := Vector2(ici.x, ici.z)
	for lieu: Dictionary in Catalogue.reglages_meteorites()["a_l_ecart"] + reglages()["a_l_ecart"]:
		if a_plat.distance_to(Vector2(lieu["x"], lieu["z"])) < float(lieu["rayon"]):
			return "trop près : %s" % lieu["nom"]
	var chemin_m := float(reglages()["chemin_m"])
	for zone: Dictionary in _interdits:
		if Rect2(zone["x"][0], zone["z"][0], zone["x"][1] - zone["x"][0], zone["z"][1] - zone["z"][0]).grow(chemin_m).has_point(a_plat):
			return "trop près %s" % zone["nom"]
	if _les_routes() != null and _les_routes().deborde(a_plat, chemin_m):
		return "sur un chemin"
	for joueur: Node3D in get_tree().get_nodes_in_group("joueur"):
		if _a_plat(joueur.global_position, ici) < float(reglages()["distance_m"][0]) * 0.9:
			return "trop près d'un héros"
	for poste: Vector3 in postes:
		if _a_plat(poste, ici) < float(reglages()["calme_m"]):
			return "trop près d'ennemis"
	for habitant: Node3D in get_tree().get_nodes_in_group("pnj_amicaux"):
		if _a_plat(habitant.global_position, ici) < float(reglages()["habitants_m"]):
			return "trop près de quelqu'un"
	if not PlaceDeCombat.libre(self, ici):
		return "pas la place"
	return "trop près d'un mur ou d'un rocher" if _bati_autour(ici) else ""


# Les chemins peints sur le sol : ceux que la carte donne, sinon son image.
func _les_routes() -> HorsDesRoutes:
	var nature := get_parent().get_node_or_null("Nature")
	if nature != null and nature.get("routes") != null:
		return nature.routes
	if _routes == null:
		var r: Dictionary = reglages()["routes"]
		var dossier: String = JSON.parse_string(FileAccess.get_file_as_string(NATURE))["dossier"]
		var image := load(dossier + r["masque"]) as Texture2D
		if image != null and image.get_image() != null:
			var pixels := image.get_image()
			if pixels.is_compressed():
				pixels.decompress()
			var z: Array = r["zone"]
			_routes = HorsDesRoutes.new(pixels, Rect2(z[0], z[1], z[2], z[3]), r["seuil"])
	return _routes


# Là où des ennemis vivent, même s'ils ne sont pas encore apparus.
func _postes() -> Array:
	var tous := []
	for bulle in get_tree().get_nodes_in_group("postes_ennemis"):
		for poste: Dictionary in bulle.obtenir_postes():
			tous.append(poste["position"])
	for ennemi: Node in get_tree().get_nodes_in_group("ennemis"):
		if ennemi is Node3D and ennemi != gardien:
			tous.append(ennemi.global_position)
	return tous


# Tout ce qui est solide et n'est ni le terrain, ni un arbre, ni quelqu'un.
func _bati_autour(ici: Vector3) -> bool:
	var forme := CylinderShape3D.new()
	forme.radius = float(reglages()["bati_m"])
	forme.height = 30.0
	var demande := PhysicsShapeQueryParameters3D.new()
	demande.shape = forme
	demande.transform.origin = ici
	demande.collision_mask = Calques.DECOR
	return get_world_3d().direct_space_state.intersect_shape(demande, 32).any(func(touche: Dictionary) -> bool:
		return not touche["collider"] is CharacterBody3D and not _est_le_terrain(touche["collider"]))


static func _est_le_terrain(noeud: Node) -> bool:
	while noeud != null and noeud.name != "Terrain":
		noeud = noeud.get_parent()
	return noeud != null


func _un_chemin_y_mene(depart: Vector3, ici: Vector3) -> bool:
	var navigation := Navigation.pour(self)
	return not navigation.est_prete() or navigation.mene_a(ici, navigation.point_praticable(depart))


func _hors_de_la_carte(ici: Vector3) -> bool:
	var zone: Dictionary = reglages()["zone"]
	return ici.x < float(zone["x"][0]) or ici.x > float(zone["x"][1]) or ici.z < float(zone["z"][0]) or ici.z > float(zone["z"][1])


# --- Sa vie -----------------------------------------------------------------------

## Elle tombe là. Renvoie la chute (meteorite.gd).
func tomber(ou: Vector3) -> Node3D:
	_heure.stop()
	_raison = ""
	point = ou
	chute = get_tree().get_first_node_in_group("meteorites").faire_tomber(ou,
			(reglages()["chute"] as Dictionary).merged({"cratere_s": LONGTEMPS}))
	chute.name = "Etoile"
	chute.tombee.connect(_sur_choc.unbind(1))
	var vue := Vue.new()
	vue.chute = chute
	chute.add_child(vue)
	_entrer(Etape.CHUTE)
	_ronde.start()
	_noter("tombe en %s, à %.0f m du héros" % [_lieu(ou), _distance_du_heros()])
	annoncee.emit(ou)  # aucun message : elle arrive sans prévenir
	return chute


func _sur_choc() -> void:
	_entrer(Etape.CRATERE)
	_noter("au sol en %s, elle attend" % _lieu(point))


func _faire_la_ronde() -> void:
	_temps += RONDE_S
	match etape:
		Etape.CRATERE:
			if _distance_du_heros() <= float(reglages()["reveil_m"]):
				reveiller()
			elif _temps >= float(reglages()["reste_s"]):
				_finir("éteinte")
		Etape.COMBAT:
			if not is_instance_valid(gardien):
				_finir("abandonnée")
			elif gardien.etat != gardien.Etat.REPOS:
				_temps = 0.0
			elif _temps >= float(reglages()["oubli_s"]):
				gardien.queue_free()
				_finir("abandonnée")
		Etape.CORPS:
			if not is_instance_valid(gardien) or _temps >= gardien.duree_cadavre:
				if is_instance_valid(gardien):
					gardien.queue_free()
				_finir("vaincue")


## Le gardien sort du cratère.
func reveiller() -> CharacterBody3D:
	gardien = Apparition.creer(ID)
	gardien.position = point
	gardien.set_meta("poste_bulle", true)  # pas de réapparition (ennemi.gd)
	gardien.set_meta("origine", "étoile")
	add_sibling(gardien)
	gardien.mort.connect(_sur_mort)
	gardien.butin_pris.connect(func() -> void: _temps = 0.0)  # vidé, il s'en va sans tarder
	gardien.sortir()
	_entrer(Etape.COMBAT)
	_noter("gardien réveillé en %s" % _lieu(point))
	reveillee.emit(gardien)
	return gardien


func _sur_mort() -> void:
	_noter("gardien vaincu en %.0f s" % gardien.combat_s)
	_entrer(Etape.CORPS)


func _entrer(nouvelle: Etape) -> void:
	etape = nouvelle
	_temps = 0.0


func _finir(comment: String) -> void:
	_noter("%s en %s" % [comment, _lieu(point)])
	if is_instance_valid(chute):
		# Le cratère n'a plus que le temps de s'effacer (meteorite_vue.gd, FONDU).
		chute.reglages["cratere_s"] = FONDU_S * 4.0
		chute.temps = FONDU_S * 3.0
	chute = null
	gardien = null
	_ronde.stop()
	_entrer(Etape.RIEN)
	finie.emit(comment)
	if _horloge != null:
		_horloge.finir(A_L_HORLOGE)  # rien si ce n'était pas son heure (/etoile)
	_prevoir()


# --- Commande et messages -----------------------------------------------------------

func commande(_mots: PackedStringArray) -> String:
	if en_cours():
		return "Une étoile est déjà là, %s." % _vers(point)
	var joueur := _joueur()
	var raison := pourquoi_pas(joueur)
	if raison != "":
		_noter("demandée, refusée : %s" % raison)
		return "Pas d'étoile maintenant : %s." % raison
	var ou: Variant = chercher(joueur.global_position)
	if ou == null:
		_noter("demandée, mais aucun endroit dégagé autour du héros")
		return "Aucun endroit dégagé par ici : éloigne-toi du château et réessaie."
	tomber(ou)
	return "Une étoile tombe, %s." % _vers(ou)


func _vers(ou: Vector3) -> String:
	var joueur := _joueur()
	if joueur == null:
		return "au loin"
	var ecart := ou - joueur.global_position
	var noms := ["au nord", "au nord-est", "à l'est", "au sud-est", "au sud", "au sud-ouest", "à l'ouest", "au nord-ouest"]
	var part := roundi(atan2(ecart.x, -ecart.z) / (TAU / 8.0))
	return "%s, à %d m" % [noms[posmod(part, 8)], roundi(Vector2(ecart.x, ecart.z).length())]


func _joueur() -> Node3D:
	for joueur: Node3D in get_tree().get_nodes_in_group("joueur"):
		var combat := joueur.get_node_or_null("CombatJoueur")
		if combat == null or combat.est_vivant():
			return joueur
	return null


func _distance_du_heros() -> float:
	var joueur := _joueur()
	return _a_plat(joueur.global_position, point) if joueur != null else INF


static func _a_plat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _lieu(ou: Vector3) -> String:
	return get_node("/root/Debug").lieu(ou)


func _noter(message: String) -> void:
	get_node("/root/Debug").noter("étoile", message)

extends RefCounted
## =============================================================================
## 14_vorndrak.gd — Quête 14 pour le pilote de l'alpha : Vorndrak seul, en vol, à l'arbalète
## =============================================================================
##   « longue_vue » : à pied jusqu'au bord du lac, puis il attend : l'étape passe seule au bout
##                    de trente secondes (en_chemin.gd, « laisse_apres_s »). Vorndrak déjà là, resté
##                    du combat de la 13 : il court en évitant son feu et ses piqués, et boit ;
##   Cethiel au lac avec lui (le combat rappelé après une mort, ou la carte rouverte) : elle
##                    d'abord, avec le module de la quête 13 ; il ne se bat seul qu'ensuite.
##   « vorndrak »   : à pied jusqu'à un tremplin allumé (au sommet des îles la première fois, par
##                    montee.gd ; au bord du lac s'il est retombé), puis le duel en vol.
## « ciel » est une marche : le pilote de l'alpha la sait.
## Les runes dorées, en vol comme au sol : le bouclier juste avant l'impact, sinon le dash ; avant,
## les mains libres (un tir en cours ferait partir la réponse trop tard).
## En vol (vol_vorndrak.gd) : la charge, il s'écarte de côté ; le coup de queue, il monte ou
## descend ; une boule, il change de côté ; la morsure, il recule. Sinon il se tient à
## DISTANCE_M, à sa hauteur, tourné vers lui, et tire. Ce qu'il lit vient de pilote_dragons.gd
## (voler), recopié ; les gestes passent par les touches (mains_10_13.gd). Rien n'est écrit.
## Interface du pilote de l'alpha : debut, image, fin. Bilan : « bilan ».

const Coulisses := preload("res://scripts/coulisses.gd")
const Mains := preload("res://outils/pilote_combats/mains_10_13.gd")
const MainsDesIles := preload("res://outils/pilote_combats/16_les_cinq_prisonniers/mains.gd")
const Montee := preload("res://outils/pilote_combats/16_les_cinq_prisonniers/montee.gd")
const Vivres := preload("res://outils/pilote_combats/vivres_10_13.gd")
const Treize := preload("res://outils/pilote_combats/13_la_dame_du_lac.gd")
const Bulle := preload("res://scripts/bulle_monde.gd")
const Etourdissement := preload("res://scripts/etourdissement.gd")

const QUETE := "14_vorndrak"
const ETAPES := ["longue_vue", "vorndrak", "livre"]
const Portes := preload("res://outils/pilote_combats/12_le_visiteur/portes.gd")
const RIVE := Vector3(60.0, 0.0, -104.0)   # « lieu » des deux étapes
const PRE := Vector3(48.0, 0.0, -98.0)     # la place dégagée, à l'écart de l'escalier des îles
const A_TERRE := Vector3(20.0, 3.0, -62.0)  # la prairie, au sud des îles : rien au-dessus (047096, 047389)
const REGARDE_MAX_S := 8.0
const REACTION := 0.35
const MARGE := 0.9
const PARADE_S := 0.2          # l'or plein dure 0,35 s (runes_boss.json, « fenetre_s »)
const MAINS_LIBRES_S := 0.7
const DISTANCE_M := 12.0       # au-delà de 9 m, il ne mord ni ne balaie (« pres_m »)
const ETAPE_MAX_S := 1400.0
const MARCHE_MAX_S := 240.0

var noter := Callable()
var bilan := {}

var _arbre: SceneTree
var _heros: CharacterBody3D
var _combat: Node
var _mains
var _vivres
var _montee
var _treize                    # le module de la 13, tant que Cethiel est en vie
var _mains_iles
var _portes = null
var _droit := false          # le clic droit tenu, pour la visée
var _vue_a := -10.0
var _cle := ""
var _temps := 0.0
var _depart := 0.0
var _echec := ""
var _vols := 0
var _volait := false
var _en_l_air_s := 0.0
var _coups := 0
var _bas := 1.0
var _vie_avant := -1
var _dragon_bas := 1.0
var _esquives := {}            # attaque -> fois
var _attaque_vue := -1
var _derniere_ligne := -100.0
var _tremplin_dit := false
var _runes_dans := INF         # secondes avant l'impact de la salve en route
var _runes_avant := INF
var _a_repondu := false
var _coince_ici := Vector3.ZERO
var _coince_t := 0.0
var _pas_voulu := Vector3.ZERO
var _pas_choisi_a := -100.0


func sait(cle: String) -> bool:
	return cle.begins_with(QUETE + "/") and cle.get_slice("/", 1) in ETAPES


func debut(pilote: SceneTree, _etape: Dictionary) -> bool:
	_arbre = pilote
	_cle = _cle_de(pilote)
	if not sait(_cle):
		return false
	if pilote.has_method("_noter"):
		noter = Callable(pilote, "_noter")
	_heros = pilote.get_first_node_in_group("joueur") as CharacterBody3D
	if _heros == null:
		return false
	_combat = _heros.get_node("CombatJoueur")
	_portes = null
	if _cle.ends_with("/livre"):  # une porte de la cour, une salle, le retour (portes.gd, livre.gd)
		_portes = Portes.new(MainsDesIles.new(pilote), _etape)
		_echec = ""
		_depart = _temps
		return true
	_mains = Mains.new(pilote, _heros)
	_mains.noter = noter
	_vivres = Vivres.new(_mains, pilote, _heros)
	_vivres.noter = noter
	_montee = null
	_treize = null
	_echec = ""
	var horloge := [_temps]
	if _cle.ends_with("/longue_vue"):
		_mains_iles = MainsDesIles.new(pilote)  # la visée lit le bouton tenu par Input : ces mains-là passent par lui
		_droit = false
		_vue_a = -10.0
	elif _dragon_la() != null:
		pass  # on ne mange pas sous ses piqués : il court dès la première image
	elif _cle.ends_with("/vorndrak"):
		await _vivres.avant_le_combat(horloge)
	elif Bulle.distance_a_plat(_heros.global_position, RIVE) > 20.0:
		var arreter := func() -> bool: return not _vivant() or _etape_passee() or _dragon_la() != null
		var dit: String = await _mains.marcher(RIVE, 12.0, MARCHE_MAX_S, arreter, horloge)
		if dit != "":
			_noter("vers la rive : " + dit)
	_temps = float(horloge[0])
	_depart = _temps
	if not _vivant():
		return false
	var stats: Node = _heros.get_node("StatsVitales")
	_noter("étape %s : héros %d / %d, arme « %s »" % [_cle, stats.pv_courants, stats.pv_max, _arme()])
	return true


func image(_pilote: SceneTree, _etape: Dictionary) -> bool:
	if _echec != "" or _etape_passee() or not _vivant() or _temps - _depart > ETAPE_MAX_S:
		return false
	_temps += 1.0 / 60.0
	if _portes != null:
		if not _portes.jouer(1.0 / 60.0):
			_echec = _portes.echec
			return false
		_portes._mains.livrer()
		return true
	if _cle.ends_with("/longue_vue") and _temps - _depart < REGARDE_MAX_S:
		_regarder()
		return true
	if _cle.ends_with("/vorndrak"):
		_une_image()
	elif _dragon_la() != null:
		_tenir_sous_lui()
	if _montee == null:
		_mains.appliquer(1.0 / 60.0)
	else:
		_mains_iles.livrer()
	return true


func fin(_pilote: SceneTree, _etape: Dictionary) -> void:
	if _portes != null:
		if _vivant():
			_portes._mains.lacher_tout()
			_portes.lacher()
		bilan = {"etape": _cle, "finie": _etape_passee(), "mort": not _vivant(), "echec": _echec, "duree_s": roundi(_temps - _depart),
			"vie_au_plus_bas": _portes.vie_au_plus_bas()}
		_noter("étape %s %s en %d s, vie au plus bas %d %%" % [_cle, "finie" if bilan["finie"] else "PAS finie", bilan["duree_s"], bilan["vie_au_plus_bas"]])
		_portes = null
		return
	if _cle.ends_with("/longue_vue") and _mains_iles != null and _vivant():
		await _ranger_la_longue_vue()
	if _mains_iles != null:
		_mains_iles.lacher_tout()
	if _cle.ends_with("/vorndrak"):
		await _se_poser_au_sol()
	if _mains != null:
		_mains.lacher_tout()
	bilan = {"etape": _cle, "finie": _etape_passee(), "mort": not _vivant(), "echec": _echec, "duree_s": roundi(_temps - _depart),
		"vols": _vols, "en_l_air_s": roundi(_en_l_air_s), "coups_recus": _coups, "vie_au_plus_bas": roundi(_bas * 100.0),
		"vie_vorndrak": roundi(_dragon_bas * 100.0), "esquives": _esquives.duplicate(), "bues": _vivres.bues, "gestes": _mains.gestes.duplicate()}
	_noter("étape %s %s en %d s : %d vols, %d s en l'air, Vorndrak à %d %% au plus bas, héros à %d %% au plus bas, %d coups reçus%s" % [_cle,
		"finie" if bilan["finie"] else "PAS finie", bilan["duree_s"], _vols, bilan["en_l_air_s"], bilan["vie_vorndrak"],
		bilan["vie_au_plus_bas"], _coups, " ; " + _echec if _echec != "" else ""])


# La longue-vue (V), puis le clic droit tenu : la visée s'ouvre, le jeu est en pause, et l'étape passe.
# D'où qu'il soit : attendre au bord du lac sous Vorndrak et un gardien descendu l'a tué (048670). Avant
# le 31 décembre au soir, l'étape passait seule ; au bout de REGARDE_MAX_S, il fait comme avant.
func _regarder() -> void:
	_mains_iles.tic(1.0 / 60.0)
	var en_main: bool = _arbre.root.get_node("Joueur").longue_vue_en_main
	var milieu: Vector2 = _mains_iles._centre()
	if not en_main:
		if _droit:
			_droit = false
			_mains_iles._bouton(MOUSE_BUTTON_RIGHT, false, milieu)
		if _temps - _vue_a > 0.7:
			_vue_a = _temps
			_mains_iles.appuyer("longue_vue")
	elif not _droit:
		if _temps - _vue_a > 0.15:
			_droit = true
			_vue_a = _temps
			_mains_iles._bouton(MOUSE_BUTTON_RIGHT, true, milieu)
	elif _temps - _vue_a > 1.5:  # pas ouverte : il relâche et recommence
		_droit = false
		_vue_a = _temps
		_mains_iles._bouton(MOUSE_BUTTON_RIGHT, false, milieu)
	_mains_iles.livrer()


func _ranger_la_longue_vue() -> void:
	_mains_iles._bouton(MOUSE_BUTTON_RIGHT, false, _mains_iles._centre())
	_droit = false
	_mains_iles.livrer()
	var joueur: Node = _arbre.root.get_node("Joueur")
	for i in 90:  # la pause se lève, la vue revient
		await _arbre.physics_frame
		if not _vivant():
			return
		_mains_iles.tic(1.0 / 60.0)
		if i > 15 and not _arbre.paused:
			if not joueur.longue_vue_en_main:
				break
			if i % 30 == 20:
				_mains_iles.appuyer("longue_vue")
		_mains_iles.livrer()


# Vorndrak meurt et l'étape passe, le héros encore à soixante mètres de haut. Sans direction, il se
# posait sur le flanc d'une île, d'où un pas le tuait (047673, 048163). Il plane jusqu'à terre.
func _se_poser_au_sol() -> void:
	var vol: Node = _heros.get_node("VolPlane") if _vivant() else null
	if vol == null or not vol.actif():
		return
	var images := 0
	while _vivant() and vol.actif() and images < 60 * 45:
		_mains.tourner_vers(A_TERRE)
		_mains.aller_vers(A_TERRE)
		_mains.appliquer(1.0 / 60.0)
		images += 1
		await _arbre.physics_frame
	_mains.lacher_tout()
	_noter("Vorndrak mort, il plane %.0f s et se pose en %s" % [images / 60.0, _heros.global_position.snappedf(1.0) if _vivant() else "?"])


# --- Une image -----------------------------------------------------------------------------

func _une_image() -> void:
	var stats: Node = _heros.get_node("StatsVitales")
	_bas = minf(_bas, float(stats.pv_courants) / maxf(stats.pv_max, 1.0))
	if stats.pv_courants < _vie_avant:
		_coups += 1
	_vie_avant = stats.pv_courants
	var duel: Node = _arbre.get_first_node_in_group("duel_dragons")
	var cible: Variant = duel.combat.cible if duel != null and duel.get("combat") != null else null
	var la: bool = is_instance_valid(cible) and cible.est_vivant()
	if la:
		_dragon_bas = minf(_dragon_bas, float(cible.personnage.obtenir_pv()) / maxf(cible.personnage.obtenir_pv_max(), 1.0))
	var vol: Node = _heros.get_node("VolPlane")
	var vole: bool = vol.actif()
	if vole != _volait:
		_volait = vole
		if vole:
			_vols += 1
			_quitter_la_montee()
		_noter("%s, Vorndrak à %d %%, héros à %d %%" % ["envol n° %d" % _vols if vole else "posé en %s" % _heros.global_position.snappedf(1.0),
			roundi(_dragon_bas * 100.0), roundi(100.0 * stats.pv_courants / maxf(stats.pv_max, 1.0))])
	if _temps - _derniere_ligne >= 15.0:
		_derniere_ligne = _temps
		_noter("%.0f s : %s en %s, Vorndrak %s" % [_temps - _depart, "en vol" if vole else "à pied", _heros.global_position.snappedf(1.0),
			"%d %%, à %.0f m" % [roundi(100.0 * cible.personnage.obtenir_pv() / maxf(cible.personnage.obtenir_pv_max(), 1.0)),
				cible.global_position.distance_to(_heros.global_position)] if la else "pas là"])
	if vole:
		_en_l_air_s += 1.0 / 60.0
		if la and vol.attaques_permises() and not Etourdissement.est_etourdi(_heros):
			_vivres_en_vol()
			_voler(duel, cible)
		return
	if duel != null and _cethiel_est_la(duel):
		_contre_cethiel(duel)
		return
	_treize = null
	_aller_au_tremplin()


# Vorndrak vivant, au lac : le duel qui le mène, ou null.
func _dragon_la() -> Node:
	var duel: Node = _arbre.get_first_node_in_group("duel_dragons")
	var cible: Variant = duel.combat.cible if duel != null and duel.get("combat") != null else null
	return duel if is_instance_valid(cible) and cible.is_inside_tree() and cible.est_vivant() else null


# À pied, sans tremplin à prendre : il ne reste jamais en place, hors du feu et du piqué annoncé.
func _tenir_sous_lui() -> void:
	var stats: Node = _heros.get_node("StatsVitales")
	_bas = minf(_bas, float(stats.pv_courants) / maxf(stats.pv_max, 1.0))
	var duel := _dragon_la()
	if _cethiel_est_la(duel):
		_contre_cethiel(duel)
		return
	if _vivres.image(true):
		return
	_vivres.boire_si_il_faut()
	_repondre_aux_runes()
	if _temps - _pas_choisi_a > 0.2:
		_pas_choisi_a = _temps
		_pas_voulu = _pas_sur(duel)
	if _pas_voulu != Vector3.ZERO:
		var la := _heros.global_position + _pas_voulu * 5.0
		_mains.tourner_vers(la)
		_mains.aller_vers(la)


func _pas_sur(duel: Node) -> Vector3:
	var attaques: Node = duel.attaques
	var ici := _heros.global_position
	var espace := _heros.get_world_3d().direct_space_state
	var choix := Vector3.ZERO
	var meilleur := INF
	for i in 16:
		var sens := Vector3.FORWARD.rotated(Vector3.UP, i * TAU / 16.0)
		var cout := 1.5 * (1.0 - sens.dot(_pas_voulu)) if _pas_voulu != Vector3.ZERO else 0.0
		for pas: float in [1.5, 3.0, 5.0, 7.5]:
			var point := ici + sens * pas
			if (attaques.arcs + attaques.flaques).any(func(feu) -> bool: return feu.menace(point, attaques._horloge, 0.9)):
				cout += 30.0 / pas
			if attaques.genre == "pique" and attaques.phase in [attaques.Phase.ANNONCE, attaques.Phase.PIQUE] \
					and Bulle.distance_a_plat(point, attaques.zone_centre) < float(attaques.reglages["pique"]["rayon_m"]) + MARGE:
				cout += 4.0 * pas
		cout += 1.2 * maxf(Bulle.distance_a_plat(ici + sens * 6.0, PRE) - 14.0, 0.0)
		var rayon := PhysicsRayQueryParameters3D.create(ici + Vector3.UP, ici + sens * 5.0 + Vector3.UP)
		rayon.exclude = [_heros.get_rid()]
		if not espace.intersect_ray(rayon).is_empty():
			cout += 20.0
		if cout < meilleur:
			meilleur = cout
			choix = sens
	return choix


# La 14 refaite après une mort : l'histoire sait Cethiel morte, son corps neuf attend caché, hors du jeu. Il
# croyait se battre contre elle et ne montait jamais aux îles (054222, quinze minutes à tirer d'en bas).
func _cethiel_est_la(duel: Node) -> bool:
	var elle: Variant = duel.get("cethiel")
	return is_instance_valid(elle) and elle.est_vivant() and not Coulisses.y_est(elle) and elle.is_visible_in_tree()


# Elle le tuerait pendant qu'il marche : elle d'abord, comme à la quête 13.
func _contre_cethiel(duel: Node) -> void:
	_quitter_la_montee()
	# Le combat au bord de l'eau ne se joue pas dans l'escalier des îles : il y restait sans pouvoir
	# s'écarter, un piqué toutes les dix secondes (047253). Il en redescend d'abord.
	if _heros.global_position.y > 3.0:
		if _treize != null:
			_treize = null
			_noter("dans l'escalier des îles en %s : il redescend au bord de l'eau" % _heros.global_position.snappedf(1.0))
		_marcher(RIVE)
		return
	if _treize == null:
		_treize = Treize.new()
		_treize.reprendre(_arbre, _heros, _mains, _vivres, duel, noter)
		_noter("Cethiel est au lac avec lui : elle d'abord")
	_treize.une_image()


func _vivres_en_vol() -> void:
	if not _vivres.image(false):
		_vivres.boire_si_il_faut()


# --- Vers un tremplin allumé ------------------------------------------------------------------

func _tremplin() -> Node3D:
	var proche: Node3D = null
	for t: Node in _arbre.get_nodes_in_group("tremplin"):
		if not t is Node3D or not t.is_inside_tree() or not bool(t.get("vol_de_combat")) or bool(t.get("eteint")):
			continue
		var bas: bool = (t as Node3D).global_position.y < 6.0  # au bord du lac : sans remonter les îles
		if proche == null or bas and proche.global_position.y >= 6.0 \
				or t.global_position.distance_to(_heros.global_position) < proche.global_position.distance_to(_heros.global_position) and bas == (proche.global_position.y < 6.0):
			proche = t
	return proche


func _aller_au_tremplin() -> void:
	var tremplin := _tremplin()
	if tremplin == null:
		_quitter_la_montee()
		if not _tremplin_dit:
			_tremplin_dit = true
			_noter("aucun tremplin de combat allumé : il attend au bord du lac")
		if Bulle.distance_a_plat(_heros.global_position, RIVE) > 15.0:
			_marcher(RIVE)
		return
	if not _tremplin_dit:
		_tremplin_dit = true
		_noter("tremplin allumé en %s" % tremplin.global_position.snappedf(0.1))
	if tremplin.global_position.y < 6.0:
		_quitter_la_montee()
		_marcher(tremplin.global_position)
		return
	if _montee == null:
		_mains.lacher_tout()
		if _mains_iles == null:
			_mains_iles = MainsDesIles.new(_arbre)
		_montee = Montee.new(_mains_iles)
		var dit: String = _montee.preparer(tremplin.global_position)
		if dit != "":
			_echec = "pas de chemin vers le tremplin : " + dit
			_noter(_echec)
			return
	_montee.jouer(1.0 / 60.0)


func _quitter_la_montee() -> void:
	if _montee != null:
		_montee = null
		_mains_iles.lacher_tout()


func _marcher(ou: Vector3) -> void:
	var pas: Vector3 = _mains.prochain_pas(ou)
	_mains.tourner_vers(pas)
	_mains.aller_vers(pas)
	if _temps - _coince_t > 1.5:
		if _heros.global_position.distance_to(_coince_ici) < 0.6:
			_mains.sauter()
			_mains.suivre_de_pres()
		_coince_ici = _heros.global_position
		_coince_t = _temps


# --- En vol ----------------------------------------------------------------------------------

func _voler(duel: Node, cible: Node3D) -> void:
	var ici := _heros.global_position
	var lui: Vector3 = cible.global_position
	var volant: Node = duel.combat
	var attaque: Node = duel.vol
	_mains.tourner_vers(lui)
	_repondre_aux_runes()
	if attaque.dans_le_couloir(ici, MARGE) and (attaque.pas == attaque.Pas.FONCE or attaque._temps >= REACTION):
		_compter("charge", attaque)
		_mains.aller_vers(ici + _de_cote(ici, attaque._depart, attaque._sens) * 5.0)
		_tirer(cible)
		return
	var sol: Vector3 = duel.attaques._sol(ici)
	if attaque.dans_la_queue(ici, 0.6) and (attaque.pas == attaque.Pas.BALAIE or attaque._temps >= REACTION):
		_compter("queue", attaque)
		_mains.tenir("descendre" if ici.y + 1.0 < attaque._haut and ici.y > sol.y + 10.0 else "sauter")
		_mains.aller_vers(ici + (ici - lui) * Vector3(1, 0, 1))
		_tirer(cible)
		return
	for boule: Variant in volant._boules:
		if not is_instance_valid(boule):
			continue
		var vers: Vector3 = ici + Vector3.UP - boule.global_position
		if vers.length() < 16.0 and vers.dot(boule.direction) > 0.0 and vers.cross(boule.direction).length() < 3.5:
			_compter("boule", boule)
			_mains.aller_vers(ici + _de_cote(ici, boule.global_position, boule.direction) * 5.0)
			_tirer(cible)
			return
	if volant._geste == "morsure" and volant._geste_temps >= REACTION and Bulle.distance_a_plat(ici, volant._tete) < 10.0:
		_mains.aller_vers(ici + (ici - volant._tete) * Vector3(1, 0, 1))
		_tirer(cible)
		return
	# Au moins douze mètres au-dessus du sol : toucher le sol finit le vol.
	if ici.y < sol.y + 12.0 or ici.y < lui.y - 1.5:
		_mains.tenir("sauter")
	elif ici.y > lui.y + 3.0:
		_mains.tenir("descendre")
	var loin := Bulle.distance_a_plat(ici, lui)
	if loin < DISTANCE_M - 2.0:
		_mains.aller_vers(ici + (ici - lui) * Vector3(1, 0, 1))
	elif loin > DISTANCE_M + 8.0:
		_mains.aller_vers(lui)
	_tirer(cible)


func _repondre_aux_runes() -> void:
	_runes_dans = INF
	for runes: Node in _arbre.get_nodes_in_group(&"runes_boss"):
		if runes.doree == null or not runes.salve_en_cours():
			continue
		var dans := float(runes._salve_dans)
		_runes_dans = minf(_runes_dans, dans)
		if dans > _runes_avant + 0.2 or _runes_avant == INF:
			_a_repondu = false  # une autre salve
		if dans <= PARADE_S and not _a_repondu and not _combat.bouclier_leve() and not _combat.en_dash():
			if _mains.lancer("blocage"):
				_a_repondu = true
				_noter("runes dorées en vol : blocage, %.2f s avant" % dans)
			elif _mains.lancer("dash"):
				_a_repondu = true
				_noter("runes dorées en vol : dash (blocage pas prêt), %.2f s avant" % dans)
	_runes_avant = _runes_dans


# Une ligne par attaque qui le visait et dont il s'écarte.
func _compter(nom: String, quoi: Object) -> void:
	var signe := hash([nom, quoi.get_instance_id(), int(quoi.get("pas")) if quoi.get("pas") != null and nom != "charge" else 0])
	if signe != _attaque_vue:
		_attaque_vue = signe
		_esquives[nom] = int(_esquives.get(nom, 0)) + 1


func _de_cote(ici: Vector3, depart: Vector3, sens: Vector3) -> Vector3:
	var cote := (sens * Vector3(1, 0, 1)).cross(Vector3.UP).normalized()
	return cote if (ici - depart).dot(cote) >= 0.0 else -cote


func _tirer(cible: Node3D) -> void:
	_mains.cibler(cible, 1.0)
	if _runes_dans < PARADE_S + MAINS_LIBRES_S:
		return
	for sort: String in ["pluie_fleches_elfe", "fleche_explosive", "tir_en_eventail", "coup_puissant", "coup_rapide"]:
		_mains.lancer(sort)


# --- Outils -------------------------------------------------------------------------------------

func _cle_de(pilote: SceneTree) -> String:
	var histoire: Node = pilote.root.get_node_or_null("Histoire")
	return str(histoire.deroulement.cle_de_l_etape()) if histoire != null and histoire.get("deroulement") != null else ""


func _etape_passee() -> bool:
	return _cle_de(_arbre) != _cle


func _vivant() -> bool:
	if not is_instance_valid(_heros) or not _heros.is_inside_tree():
		return false
	return _heros.get_node("CombatJoueur").est_vivant()


func _arme() -> String:
	return str(_arbre.root.get_node("Joueur").personnage.equipement.obtenir("arme"))


func _noter(texte: String) -> void:
	if noter.is_valid():
		noter.call("q14 : " + texte)
	else:
		print("q14 : " + texte)

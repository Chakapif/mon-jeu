class_name AnimationChevalier
extends AnimationTree
## =============================================================================
## animation_chevalier.gd — Fondus et gestes du chevalier
## =============================================================================
## Nœud "ArbreAnimation" de player.tscn. L'AnimationPlayer du joueur reste celui
## qui dit ce que fait le chevalier (player.gd et combat_joueur.gd le pilotent) ;
## cet arbre passe après lui et dessine les poses : mélange selon la vitesse,
## coups sur le haut du corps quand il court, réactions.
##
## Il ne lit que le jeu et ne change rien à son déroulement. Réglages dans
## scripts/bdd/data/animations.json ("chevalier") ; "actif": false rend
## l'affichage d'avant.

const Etourdissement := preload("res://scripts/etourdissement.gd")
const ArmeEnMain := preload("res://scripts/arme_en_main.gd")
const CombatsDynamiques := preload("res://scripts/combats_dynamiques.gd")
const CoupAutomatique := preload("res://scripts/coup_automatique.gd")
const Rafale := preload("res://scripts/geste_de_rafale.gd")
const CHEMIN_REGLAGES := "res://scripts/bdd/data/animations.json"
const BIBLIOTHEQUE := "vie"
const MARGE_DU_GESTE := 0.05   # secondes en plus de son fondu de sortie
const SANS_FIN := 10.0         # secondes ajoutées à un clip pour en choisir nous-mêmes la fin
const ENTRE_DEUX_LIGNES := 10000  # ms, dans le fichier de partie
const HAUT_DU_CORPS := ["spine", "chest", "upperarm.l", "lowerarm.l", "wrist.l", "hand.l",
	"handslot.l", "upperarm.r", "lowerarm.r", "wrist.r", "hand.r", "handslot.r", "head"]
const BRAS_DU_BOUCLIER := ["upperarm.l", "lowerarm.l", "wrist.l", "hand.l", "handslot.l"]
# Places dans les mélanges à deux dimensions : x vers la droite, y vers l'avant.
const COTES := {"avant": Vector2(0, 1), "arriere": Vector2(0, -1),
	"gauche": Vector2(-1, 0), "droite": Vector2(1, 0)}

var reglages: Dictionary
var frappes: Dictionary
## Vitesse vue par le chevalier : x vers sa droite, y vers l'avant (m/s).
var allure := Vector2.ZERO
## Secondes pendant lesquelles la pose reste figée (impact_joueur.gd).
var gel := 0.0

var _allures: Dictionary    # vitesse au sol de chaque clip (m/s)
var _lecteur: AnimationPlayer
var _fin_geste := 0.0
var _fondu_a := 0.0     # le geste s'efface quand il ne reste plus que tant de secondes
var _joueur: CharacterBody3D
var _chevalier: Node3D
var _geste: AnimationNodeAnimation
var _jambes_prises := false
var _esquive := false
var _en_boucle := false  # son geste tourne tant que le sort dure
var _au_sol := true
var _immobile := 0.0
var _rang := 0          # place dans l'enchaînement de coups
var _depuis_coup := 100.0
var _pv := 0
var _combat: Node
var _prepare := false   # son geste est celui d'un sort qu'il prépare en courant
var _geste_seul := []   # [clip, durée] joué sans capacité (coup automatique)
# Système « combats_dynamiques » : ses réglages ({} s'il est éteint). Chaque couche de
# coup a deux places : le coup suivant prend l'autre et s'y fond.
var _suite := {}
var _place := {"action": 0, "jambes": 0}
var _cadences := []  # à venir : [secondes avant, cadence du geste à partir de là]
var _vise := []      # [instant de la frappe dans le clip, secondes de l'ordre au coup]
var _frappeur: Array = []  # [nœud, propriété] : les secondes qui restent avant le coup, négatives s'il a porté
var _demarre := false      # le geste vient d'être demandé, il n'a pas encore avancé
var _tenue := {}        # façon de tenir l'arme en main, {} pour l'ordinaire
var _fin_visee := 0.0   # secondes avant de baisser l'arme
var _visee := 0.0       # 0 : arme basse, 1 : en joue
# Système « deplacements_fins » : ses réglages ({} s'il est éteint), et ce qu'il suit.
var _fins := {}
var _prochaine_ligne := 0  # ms : pas avant, dans le fichier de partie
var _bassin: BassinCourse
var _a_reculons := false
var _sens_des_pieds := 1.0  # 1 : la course d'avant, -1 : celle du recul
var _part_course := 0.0     # 0 : la pose à l'arrêt, 1 : la course
var _realistes := {}        # système « gestes_realistes » : ses réglages, {} s'il est éteint
var _frappe_en_garde := false  # son dernier geste est un coup permis bouclier levé
var _pas_encore_joues := []  # gestes réalistes : chacun s'écrit une fois dans le fichier de partie


func _ready() -> void:
	var donnees = JSON.parse_string(FileAccess.get_file_as_string(CHEMIN_REGLAGES))
	if typeof(donnees) != TYPE_DICTIONARY:
		push_warning("animation_chevalier.gd : réglages illisibles : " + CHEMIN_REGLAGES)
		set_process(false)
		return
	reglages = donnees["chevalier"]
	frappes = donnees["frappes"]
	if Catalogue.systeme_actif("gestes_realistes"):
		_realistes = donnees["gestes_realistes"]
		reglages["enchainements"] = _realistes["enchainements"]
		frappes.merge(_realistes["frappes"])
	_joueur = get_parent() as CharacterBody3D
	active = false
	if not reglages.get("actif", true) or not Catalogue.systeme_actif("animations_vivantes"):
		set_process(false)
		return
	# Différé : player.gd et combat_joueur.gd chargent d'abord leurs animations.
	_allures = donnees["allures"]
	if Catalogue.systeme_actif("deplacements_fins"):
		_fins = reglages["deplacements_fins"]
	if CombatsDynamiques.actifs():
		_suite = CombatsDynamiques.reglages()["coup_simple"]
	_construire.call_deferred()


func _construire() -> void:
	_lecteur = _joueur.get_node("AnimationPlayer")
	_chevalier = _joueur.get_node("Knight")
	_charger_les_clips()

	var arbre := AnimationNodeBlendTree.new()
	arbre.add_node("marche", _directions("marche"))
	arbre.add_node("course", _directions("course"))
	arbre.add_node("allure", AnimationNodeBlend2.new())     # marche ou course
	arbre.add_node("foulee", AnimationNodeTimeScale.new())  # cadence des pieds
	arbre.add_node("repos", _clip(reglages["repos"]))
	arbre.add_node("deplacement", AnimationNodeBlend2.new())
	arbre.connect_node("allure", 0, "marche")
	arbre.connect_node("allure", 1, "course")
	arbre.connect_node("foulee", 0, "allure")
	# En joue, tout le corps suit à l'arrêt ; en courant, le haut seulement.
	arbre.add_node("repos_visee", _clip(reglages["repos"]))
	arbre.add_node("appui", AnimationNodeBlend2.new())
	arbre.connect_node("appui", 0, "repos")
	arbre.connect_node("appui", 1, "repos_visee")
	arbre.connect_node("deplacement", 0, "appui")
	arbre.connect_node("deplacement", 1, "foulee")
	# La façon de tenir l'arme : une pose en boucle sur le haut du corps.
	arbre.add_node("tenue", AnimationNodeBlend2.new())
	arbre.add_node("clip_tenue", _clip(reglages["repos"]))
	arbre.connect_node("tenue", 0, "deplacement")
	arbre.connect_node("tenue", 1, "clip_tenue")
	arbre.add_node("visee", AnimationNodeBlend2.new())
	arbre.add_node("clip_visee", _clip(reglages["repos"]))
	arbre.connect_node("visee", 0, "tenue")
	arbre.connect_node("visee", 1, "clip_visee")

	# Une chaîne de coups ponctuels (OneShot) par-dessus le déplacement.
	var fondu_in: float = reglages["fondu_entree"]
	var fondu_out: float = reglages["fondu_sortie"]
	_geste = _clip(reglages["coup_recu"])
	var geste_jambes := _clip(reglages["coup_recu"])
	var couches := [
		["repos_varie", _un_coup(fondu_out * 2.0, fondu_out * 2.0), _clip(reglages["repos_varie"])],
		["saut", _un_coup(fondu_in, fondu_out), _clip(reglages["saut"])],
		["recu", _un_coup(0.05, fondu_out), _clip(reglages["coup_recu"])],
		["jambes", _un_coup(fondu_in, fondu_out), geste_jambes],
		["action", _un_coup(fondu_in, fondu_out), _geste],
	]
	var dessous := "visee"
	for couche in couches:
		var nom: String = couche[0]
		arbre.add_node(nom, couche[1])
		arbre.add_node("clip_" + nom, couche[2])
		arbre.add_node("vitesse_" + nom, AnimationNodeTimeScale.new())
		if nom in _place and not _suite.is_empty():
			var passage := AnimationNodeTransition.new()
			passage.input_count = 2
			passage.xfade_time = _suite["fondu_s"]
			arbre.add_node("suite_" + nom, passage)
			arbre.add_node("clip_%s_1" % nom, _clip(reglages["coup_recu"]))
			arbre.connect_node("suite_" + nom, 0, "clip_" + nom)
			arbre.connect_node("suite_" + nom, 1, "clip_%s_1" % nom)
			arbre.connect_node("vitesse_" + nom, 0, "suite_" + nom)
		else:
			arbre.connect_node("vitesse_" + nom, 0, "clip_" + nom)
		arbre.connect_node(nom, 0, dessous)
		arbre.connect_node(nom, 1, "vitesse_" + nom)
		dessous = nom
	# Le bouclier levé se tient par-dessus tout, les jambes restant libres.
	arbre.add_node("garde", AnimationNodeBlend2.new())
	arbre.add_node("clip_garde", _clip(reglages["garde"]))
	arbre.connect_node("garde", 0, dessous)
	arbre.connect_node("garde", 1, "clip_garde")
	dessous = "garde"
	# Il peut frapper derrière son bouclier : ce bras-là reste devant lui, l'autre donne le coup.
	var bras_a_part := Catalogue.systeme_actif("coups_en_garde")
	if bras_a_part:
		arbre.add_node("bouclier", AnimationNodeBlend2.new())
		arbre.add_node("clip_bouclier", _clip(reglages["garde"]))
		arbre.connect_node("bouclier", 0, "garde")
		arbre.connect_node("bouclier", 1, "clip_bouclier")
		arbre.get_node("bouclier").filter_enabled = true
		dessous = "bouclier"
	arbre.connect_node("output", 0, dessous)

	# Coups : "action" ne prend que le haut du corps, "jambes" que le bas.
	# En courant, "jambes" est retiré : la course continue dessous.
	var squelette: Skeleton3D = _chevalier.find_children("*", "Skeleton3D", true, false)[0]
	var chemin := str(_chevalier.get_path_to(squelette))
	if not _fins.is_empty():
		_bassin = BassinCourse.new()
		_bassin.name = "BassinCourse"
		squelette.add_child(_bassin)
	for i in squelette.get_bone_count():
		var os := squelette.get_bone_name(i)
		var piste := NodePath(chemin + ":" + os)
		if os in HAUT_DU_CORPS:
			arbre.get_node("action").set_filter_path(piste, true)
			arbre.get_node("recu").set_filter_path(piste, true)
			arbre.get_node("tenue").set_filter_path(piste, true)
			arbre.get_node("visee").set_filter_path(piste, true)
			arbre.get_node("garde").set_filter_path(piste, true)
			if bras_a_part:
				arbre.get_node("bouclier").set_filter_path(piste, os in BRAS_DU_BOUCLIER)
		else:
			arbre.get_node("jambes").set_filter_path(piste, true)
	for nom in ["tenue", "visee", "action", "recu", "jambes", "garde"]:
		arbre.get_node(nom).filter_enabled = true

	root_node = get_path_to(_chevalier)
	anim_player = get_path_to(_lecteur)
	tree_root = arbre
	process_priority = 1  # après l'AnimationPlayer : c'est sa pose qu'on recouvre
	# C'est _process qui fait avancer l'arbre : il peut ainsi le figer.
	callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	active = true
	_combat = _joueur.get_node("CombatJoueur")
	_combat.capacite_lancee.connect(_sur_capacite)
	_combat.geste_joue.connect(_sur_geste)
	var personnage: Personnage = get_node("/root/Joueur").personnage
	_pv = personnage.obtenir_pv()
	personnage.pv_change.connect(_sur_pv)
	if not _realistes.is_empty():
		var gestes: AnimationLibrary = AnimationsKayKit.realistes()
		_pas_encore_joues = Array(gestes.get_animation_list())
		get_node("/root/Debug").noter("gestes", "%d gestes réalistes à la place de ceux de KayKit" % _pas_encore_joues.size())


func _charger_les_clips() -> void:
	var boucles := [reglages["repos"], reglages["garde"]]
	boucles.append_array(_realistes.get("gardes", {}).values())
	boucles.append_array(reglages["marche"].values())
	for suite in reglages["course"].values():
		boucles.append_array(suite)
	if not _fins.is_empty():
		boucles.append(_fins["course_a_l_envers"])
	var noms := boucles.duplicate()
	noms.append_array([reglages["repos_varie"], reglages["saut"], reglages["coup_recu"]])
	for geste: Dictionary in reglages["gestes_courants"].values():
		noms.append(geste["clip"])
	for suite in reglages["enchainements"].values():
		noms.append_array(suite)
	for capacite in Catalogue.lister_capacites():
		noms.append(capacite.get("animation", ""))
		noms.append(capacite.get("allumee", {}).get("animation", ""))
		if capacite.get("effet", "") == "blocage" or capacite.get("geste_en_boucle", false):
			boucles.append(capacite["animation"])
	boucles.append_array(Catalogue.clips_des_armes(["garde"]))
	noms.append_array(Catalogue.clips_des_armes())
	noms.append(Rafale.SOURCE)
	var uniques := []
	for nom in noms:
		if nom != "" and not nom in uniques:
			uniques.append(nom)
	AnimationsKayKit.charger(_lecteur, _chevalier, BIBLIOTHEQUE, uniques, boucles)
	var clips := _lecteur.get_animation_library(BIBLIOTHEQUE)
	if clips != null and clips.has_animation(Rafale.SOURCE):
		clips.add_animation(Rafale.CLIP, Rafale.fabriquer(clips.get_animation(Rafale.SOURCE),
			_chevalier.find_children("*", "Skeleton3D", true, false)[0]))


# Avant, arrière et pas de côté, pour la marche ou pour la course.
func _directions(genre: String) -> AnimationRootNode:
	if not _fins.is_empty():
		return _avant_et_recul(genre)
	var espace := AnimationNodeBlendSpace2D.new()
	espace.sync = true
	for cote: String in COTES:
		var choix = reglages[genre][cote]
		var noeud := _clip(choix if choix is String else choix[0])
		espace.add_blend_point(noeud, COTES[cote], -1, cote)
	return espace


# Déplacements fins : une seule foulée, que bassin_course.gd tourne vers la
# marche. Elle se joue à l'envers pour reculer.
func _avant_et_recul(genre: String) -> AnimationNodeBlendSpace1D:
	var espace := AnimationNodeBlendSpace1D.new()
	espace.sync = true
	var avant = reglages[genre]["avant"]
	var clip: String = avant if avant is String else avant[0]
	espace.add_blend_point(_clip(clip), 1.0, -1, "avant")
	espace.add_blend_point(_clip(clip if genre == "marche" else _fins["course_a_l_envers"]),
		-1.0, -1, "arriere")
	return espace


## Des clips proposés, celui qu'il faut le moins accélérer ou ralentir pour que
## les pieds suivent [param vitesse].
static func le_mieux_accorde(clips: Array, allures: Dictionary, vitesse: float) -> String:
	var meilleur: String = clips[0]
	for clip: String in clips:
		if absf(log(vitesse / float(allures[clip]))) < absf(log(vitesse / float(allures[meilleur]))):
			meilleur = clip
	return meilleur


func _clip(nom: String) -> AnimationNodeAnimation:
	var noeud := AnimationNodeAnimation.new()
	noeud.animation = BIBLIOTHEQUE + "/" + nom
	return noeud


func _un_coup(entree: float, sortie: float) -> AnimationNodeOneShot:
	var noeud := AnimationNodeOneShot.new()
	noeud.fadein_time = entree
	noeud.fadeout_time = sortie
	return noeud


func _process(delta: float) -> void:
	if tree_root == null:
		return
	# En vol plané, étourdi, mort, couché, en incantation, au choc du plongeon, la hache, la pioche ou un outil de métier en main, un
	# autre script a sa propre pose sur l'AnimationPlayer : l'arbre s'efface,
	# sinon il la masque.
	var vol := _joueur.get_node_or_null("VolPlane")
	var retour := _joueur.get_node_or_null("RetourAuSpawn")
	var efface: bool = (vol != null and vol.actif()) or (retour != null and retour.en_cours()) \
		or Etourdissement.est_etourdi(_joueur) or _combat.incante() and not _combat.prepare_en_bougeant() \
		or (_combat.has_method("plane") and _combat.plane()) \
		or _lecteur.current_animation.get_slice("/", 0) in ["bois", "pierre", "lit", "metiers", "plongeon", "repas"]
	if active == efface:
		active = not efface
		if _bassin != null:
			_bassin.active = active
			_bassin.angle = 0.0
		if efface:
			# Le coup interrompu ne reprend pas après.
			for couche in ["action", "jambes", "recu", "saut"]:
				_demander(couche, AnimationNodeOneShot.ONE_SHOT_REQUEST_ABORT)
			allure = Vector2.ZERO
			_part_course = 0.0
	if efface:
		return
	var garde: bool = _combat.has_method("bouclier_leve") and _combat.bouclier_leve()
	var sous_le_coup := _part_du_coup("action") if garde and (_frappe_en_garde or _prepare) else 0.0
	set("parameters/garde/blend_amount", 1.0 - sous_le_coup if garde else 0.0)
	if tree_root.has_node("bouclier"):  # une parade n'a pas de bouclier : ses deux bras frappent
		set("parameters/bouclier/blend_amount", 1.0 if garde and _combat._blocage.has("modele") else 0.0)
	# Arrêt sur image au coup : la pose seule se fige, le jeu continue.
	if gel > 0.0:
		gel -= delta
		advance(0.0)
		return
	_regler_la_visee(delta)
	var v := _joueur.velocity
	var avant := _chevalier.global_basis.z.normalized()
	var droite := -_chevalier.global_basis.x.normalized()
	var voulue := Vector2(v.dot(droite), v.dot(avant))
	# Élan et freinage : les jambes suivent en une fraction de seconde.
	if _fins.is_empty():
		allure = allure.move_toward(voulue, float(reglages["elan"]) * delta)
		_regler_la_foulee(allure)
	else:
		allure = voulue
		_suivre_la_marche(delta, garde)

	var au_sol := _joueur.is_on_floor()
	if _au_sol and not au_sol and v.y > 1.0:
		_demander("saut", AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)
	elif au_sol and not _au_sol:
		_demander("saut", AnimationNodeOneShot.ONE_SHOT_REQUEST_FADE_OUT)
	_au_sol = au_sol

	var bouge := voulue.length() > 0.5
	if bouge and _jambes_prises and not _esquive:
		_jambes_prises = false
		_demander("jambes", AnimationNodeOneShot.ONE_SHOT_REQUEST_FADE_OUT)
	_depuis_coup += delta
	if not _cadences.is_empty():
		_cadences[0][0] -= delta
		if not _realistes.is_empty() and not _frappeur.is_empty():
			_viser_la_frappe(delta)
		elif _cadences[0][0] <= 0.0:
			_regler_la_cadence(_cadences.pop_front()[1])
	if _prepare and not _combat.incante():  # parti ou coupé : les bras retombent
		_prepare = false
		_fondu_a = 0.0
		_fin_geste = minf(_fin_geste, delta)
	if _en_boucle and not _combat.en_action():
		_en_boucle = false
		_fondu_a = 0.0
		_fin_geste = minf(_fin_geste, delta)
	if _fin_geste > 0.0:
		var avant_lui := _fin_geste
		_fin_geste -= delta
		if avant_lui > _fondu_a and _fin_geste <= _fondu_a:
			_jambes_prises = false
			_demander("action", AnimationNodeOneShot.ONE_SHOT_REQUEST_FADE_OUT)
			_demander("jambes", AnimationNodeOneShot.ONE_SHOT_REQUEST_FADE_OUT)
	if bouge or not au_sol or _fin_geste > 0.0:
		_immobile = 0.0
		_demander("repos_varie", AnimationNodeOneShot.ONE_SHOT_REQUEST_FADE_OUT)
	else:
		_immobile += delta
		# Une arme tenue à deux mains le reste : ce clip la lâcherait dans le sol.
		if _immobile >= float(reglages["attente_repos_varie"]) and _tenue.get("haut", "") == "":
			_immobile = 0.0
			_demander("repos_varie", AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)
	advance(delta)
	if _bassin != null:  # après l'arbre, qui vient d'avancer ses fondus
		var part := _part_de_la_tenue(garde)
		_bassin.tenue = part * float(get("parameters/tenue/blend_amount"))
		_bassin.visee = part * _visee
		_bassin.gestes = [] if _realistes.is_empty() else _bassins_des_gestes(garde)


# Ce qui reste de la tenue et de la visée sous une garde, un saut, un coup reçu ou un
# geste : ils ont leur propre pose, le dos n'a alors rien à rattraper.
func _part_de_la_tenue(garde: bool) -> float:
	var tir: bool = _geste.animation == StringName(BIBLIOTHEQUE + "/" + str(_tenue.get("tir", "")))
	var part := 0.0 if garde else 1.0
	for couche: String in ["saut", "recu", "action"]:
		if couche != "action" or not tir:
			part *= 1.0 - _part_du_coup(couche)
	return part


## Ce que font ses mains, de 0 à 1 : "repos" (arme portée), "visee" (en joue), "sort"
## (il en lance un), "garde" (il pare). heros_visible.gd y règle ses mains.
func etat_de_l_arme() -> Dictionary:
	if _lecteur == null:  # la carte s'ouvre : il n'est pas encore prêt
		return {"repos": 0.0, "visee": 0.0, "garde": 0.0, "sort": 0.0}
	if not active:  # une incantation, un vol, un étourdissement : l'AnimationPlayer seul
		return {"repos": 0.0, "visee": 0.0, "garde": 0.0, "sort": 1.0 if _lecteur.current_animation.contains("Spellcast") else 0.0}
	var coup := _part_du_coup("action")
	return {
		"repos": (1.0 - coup) * (1.0 - _visee),
		"visee": _visee * _part_de_la_tenue(float(get("parameters/garde/blend_amount")) > 0.0),
		"sort": coup if String(_geste.animation).contains("Spellcast") else 0.0,
		"garde": float(get("parameters/garde/blend_amount")) * (1.0 - _part_du_coup("saut")),
	}


# De 0 à 1, comme AnimationNodeOneShot le calcule lui-même.
func _part_du_coup(couche: String) -> float:
	var ici := "parameters/%s/" % couche
	if not get(ici + "active"):
		return 0.0
	var noeud := (tree_root as AnimationNodeBlendTree).get_node(couche) as AnimationNodeOneShot
	if not get(ici + "internal_active"):
		return clampf(float(get(ici + "fade_out_remaining")) / maxf(noeud.fadeout_time, 0.001), 0.0, 1.0)
	return clampf(1.0 - float(get(ici + "fade_in_remaining")) / maxf(noeud.fadein_time, 0.001), 0.0, 1.0)


# Un vrai coup part des hanches : son bassin tourne beaucoup. Quand les jambes courent,
# le dos doit rattraper cet écart, sinon l'arme frapperait de côté.
func _bassins_des_gestes(garde: bool) -> Array:
	var gestes := []
	for couche: String in ["recu", "action", "garde"]:
		var part := (1.0 if garde else 0.0) if couche == "garde" else _part_du_coup(couche)
		if part > 0.0:
			var clip := _clip_en_place(couche)
			var noeud := (tree_root as AnimationNodeBlendTree).get_node(clip) as AnimationNodeAnimation
			gestes.append([_bassin_du_clip(noeud.animation, float(get("parameters/%s/current_position" % clip))), part])
	return gestes


# L'arme ne monte en joue qu'avec un tir, et redescend "duree_visee" secondes
# après le dernier.
func _regler_la_visee(delta: float) -> void:
	_fin_visee = maxf(_fin_visee - delta, 0.0)
	_visee = move_toward(_visee, 1.0 if _fin_visee > 0.0 else 0.0, delta / float(reglages["fondu_visee"]))
	for noeud in ["appui", "visee"]:
		set("parameters/%s/blend_amount" % noeud, _visee)


# Ce geste est-il un tir de l'arme en main ? Alors elle reste en joue un moment.
func _signaler_un_tir(clip: String) -> void:
	if clip != "" and clip == _tenue.get("tir", "") and _tenue.get("visee", "") != "":
		_fin_visee = float(reglages["duree_visee"])


# Choisit les clips et leur vitesse d'après la vitesse réelle : les pieds ne
# glissent pas, que le héros aille à 10 m/s, à 5 ou au pas.
func _regler_la_foulee(v: Vector2) -> void:
	var vitesse := v.length()
	var sens := v / vitesse if vitesse > 0.01 else Vector2(0, 1)
	var seuils: Array = reglages["seuils_course"]
	var part := smoothstep(float(seuils[0]), float(seuils[1]), vitesse)
	var arbre := tree_root as AnimationNodeBlendTree
	var allure_au_sol := 0.0
	var poids_total := 0.0
	for cote: String in COTES:
		var poids := maxf(sens.dot(COTES[cote]), 0.0)
		var pas: String = reglages["marche"][cote]
		var suite: Array = reglages["course"][cote]
		var clip := le_mieux_accorde(suite, _allures, maxf(vitesse, float(seuils[1])))
		var espace := arbre.get_node("course") as AnimationNodeBlendSpace2D
		var noeud := espace.get_blend_point_node(espace.find_blend_point_by_name(cote)) as AnimationNodeAnimation
		if noeud.animation != BIBLIOTHEQUE + "/" + clip:
			noeud.animation = BIBLIOTHEQUE + "/" + clip
		allure_au_sol += poids * lerpf(float(_allures[pas]), float(_allures[clip]), part)
		poids_total += poids
	allure_au_sol /= maxf(poids_total, 0.001)
	set("parameters/marche/blend_position", sens)
	set("parameters/course/blend_position", sens)
	set("parameters/allure/blend_amount", part)
	set("parameters/foulee/scale",
		clampf(vitesse / maxf(allure_au_sol, 0.1), 0.2, float(reglages["cadence_max"])))
	set("parameters/deplacement/blend_amount",
		clampf(vitesse / float(reglages["vitesse_pleine_foulee"]), 0.0, 1.0))


# Déplacements fins : les pieds prennent la vitesse et la direction du héros dès
# la première image ; seule la pose passe en fondu.
func _suivre_la_marche(delta: float, garde: bool) -> void:
	var vitesse := allure.length()
	var bouge := vitesse > 0.5
	_part_course = move_toward(_part_course, 1.0 if bouge else 0.0,
		delta / float(_fins["fondu_depart_s" if bouge else "fondu_arret_s"]))
	set("parameters/deplacement/blend_amount", _part_course)
	# Un geste qui prend les jambes (dash, coup donné à l'arrêt) garde son bassin.
	var angle := 0.0
	if bouge and not _jambes_prises:
		angle = atan2(-allure.x, allure.y)
		# De côté, il court vers l'avant ; au-delà, à reculons. L'écart entre les deux
		# limites évite d'hésiter.
		var limites: Array = _fins["recul_deg"]
		_a_reculons = absf(angle) > deg_to_rad(float(limites[0 if _a_reculons else 1]))
		if _a_reculons:
			angle = wrapf(angle + PI, -PI, PI)
		_noter_la_direction(angle)
	var suivi := 1.0 - exp(-delta / float(_fins["bassin_s"]))
	_bassin.angle = lerpf(_bassin.angle, angle, suivi)
	# Il frappe, vise ou se protège : le buste reste tourné vers l'ennemi.
	var occupe := _fin_geste > 0.0 or _visee > 0.0 or garde
	_bassin.part_buste = lerpf(_bassin.part_buste, 0.0 if occupe else float(_fins["part_buste"]), suivi)
	_sens_des_pieds = lerpf(_sens_des_pieds, -1.0 if _a_reculons else 1.0, suivi)
	if not bouge:
		set("parameters/foulee/scale", 0.0)
		return

	var seuils: Array = reglages["seuils_course"]
	var part := smoothstep(float(seuils[0]), float(seuils[1]), vitesse)
	var course := le_mieux_accorde(reglages["course"]["avant"], _allures, maxf(vitesse, float(seuils[1])))
	var espace := (tree_root as AnimationNodeBlendTree).get_node("course") as AnimationNodeBlendSpace1D
	var noeud := espace.get_blend_point_node(espace.find_blend_point_by_name("avant")) as AnimationNodeAnimation
	if noeud.animation != BIBLIOTHEQUE + "/" + course:
		noeud.animation = BIBLIOTHEQUE + "/" + course
	if _a_reculons:
		course = _fins["course_a_l_envers"]
	var allure_au_sol := lerpf(float(_allures[reglages["marche"]["avant"]]), float(_allures[course]), part)
	set("parameters/marche/blend_position", _sens_des_pieds)
	set("parameters/course/blend_position", _sens_des_pieds)
	set("parameters/allure/blend_amount", part)
	set("parameters/foulee/scale", (-1.0 if _a_reculons else 1.0)
		* minf(vitesse / allure_au_sol, float(reglages["cadence_max"])))


# Dans le fichier de partie, une ligne toutes les 10 s au plus :
#   [INFO] [déplacements] bassin tourné de 45° vers sa gauche, à reculons
func _noter_la_direction(angle: float) -> void:
	var degres := roundi(rad_to_deg(angle))
	if (absi(degres) < 20 and not _a_reculons) or Time.get_ticks_msec() < _prochaine_ligne:
		return
	_prochaine_ligne = Time.get_ticks_msec() + ENTRE_DEUX_LIGNES
	get_node("/root/Debug").noter("déplacements", "bassin tourné de %d° vers sa %s, %s" % [
		absi(degres), "gauche" if degres > 0 else "droite", "à reculons" if _a_reculons else "en avant"])


## Façon de tenir l'arme en main, par exemple
## {"repos": "2H_Melee_Idle", "haut": "2H_Melee_Idle", "visee": "2H_Ranged_Aiming",
## "tir": "2H_Ranged_Shoot"}. "repos" remplace la pose à l'arrêt ; "haut" reste
## sur le haut du corps même en courant ; "visee" les remplace pendant et juste
## après un "tir". Les jambes gardent leur marche et leur course. {} revient à la
## tenue ordinaire.
func changer_de_tenue(tenue: Dictionary) -> void:
	if tree_root == null:
		return
	var repos: String = tenue.get("repos", reglages["repos"])
	var haut: String = tenue.get("haut", "")
	var visee: String = tenue.get("visee", "")
	_tenue = tenue
	_fin_visee = 0.0
	_visee = 0.0
	var clips := [repos, haut, visee].filter(func(c): return c != "")
	var nouveaux := clips.filter(func(c): return not _lecteur.has_animation(BIBLIOTHEQUE + "/" + c))
	if not nouveaux.is_empty():
		# La visée se joue une fois puis se garde : en boucle, elle repartirait bras
		# baissés et l'arme remonterait sans cesse.
		AnimationsKayKit.charger(_lecteur, _chevalier, "tenue", nouveaux,
			nouveaux.filter(func(c): return c != visee))
		var recus := _lecteur.get_animation_library("tenue")
		for clip in recus.get_animation_list():
			_lecteur.get_animation_library(BIBLIOTHEQUE).add_animation(clip, recus.get_animation(clip))
		_lecteur.remove_animation_library("tenue")
	var arbre := tree_root as AnimationNodeBlendTree
	arbre.get_node("repos").animation = BIBLIOTHEQUE + "/" + repos
	if haut != "":
		arbre.get_node("clip_tenue").animation = BIBLIOTHEQUE + "/" + haut
		if _bassin != null:
			_bassin.bassin_tenue = _bassin_du_clip(BIBLIOTHEQUE + "/" + haut)
	if visee != "":
		arbre.get_node("clip_visee").animation = BIBLIOTHEQUE + "/" + visee
		arbre.get_node("repos_visee").animation = BIBLIOTHEQUE + "/" + visee
		if _bassin != null:
			_bassin.bassin_visee = _bassin_du_clip(BIBLIOTHEQUE + "/" + visee)
	set("parameters/tenue/blend_amount", 0.0 if haut == "" else 1.0)


# À l'instant [param t] du clip, ou dans sa dernière pose.
func _bassin_du_clip(clip: String, t := INF) -> Quaternion:
	var pose := _lecteur.get_animation(clip)
	return ArmeEnMain.bassin(pose, str(_chevalier.get_path_to(_bassin.get_skeleton())), minf(t, pose.length))


# Met [param clip] sur une couche de coup et le lance. Une couche déjà en plein coup ne
# repart pas de zéro : l'autre place prend le relais, en fondu.
func _lancer_le_geste(couche: String, clip: String) -> void:
	var arbre := tree_root as AnimationNodeBlendTree
	var en_cours: bool = not _suite.is_empty() and get("parameters/%s/internal_active" % couche)
	if en_cours:
		_place[couche] = 1 - _place[couche]
	var noeud := arbre.get_node("clip_" + couche if _place[couche] == 0 else "clip_%s_1" % couche) as AnimationNodeAnimation
	noeud.animation = clip
	# Un geste à deux cadences : dans sa partie vive, Godot croit la fin toute proche et
	# l'effacerait avant même la frappe. Sa fin est donc décidée dans _process.
	noeud.use_custom_timeline = not _cadences.is_empty()
	if noeud.use_custom_timeline:
		noeud.stretch_time_scale = false
		noeud.loop_mode = Animation.LOOP_NONE
		noeud.timeline_length = _lecteur.get_animation(clip).length + SANS_FIN
	if couche == "action":
		_geste = noeud
	if not _suite.is_empty():  # le premier geste aussi : au départ, aucune place n'est choisie
		set("parameters/suite_%s/transition_request" % couche, "state_%d" % _place[couche])
	if not en_cours:
		_demander(couche, AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)


func _demander(noeud: String, requete: int) -> void:
	set("parameters/%s/request" % noeud, requete)


## Le clip à montrer pour [param clip], en tournant dans l'enchaînement.
func choisir_le_geste(clip: String) -> String:
	var suite: Array = reglages["enchainements"].get(clip, [clip])
	_rang = (_rang + 1) % suite.size() if _depuis_coup < float(reglages["delai_enchainement"]) else 0
	return suite[_rang]


# Un geste sans capacité : attendre la fin de l'appel pour le savoir.
func _sur_geste(clip: String, duree: float) -> void:
	_signaler_un_tir(clip)
	_prepare = _combat.prepare_en_bougeant()
	if duree > 0.0 and (_prepare or not _combat.incante()):
		_geste_seul = [clip, duree]
		_montrer_le_geste_seul.call_deferred()


## Un geste de tous les jours : un nom de « gestes_courants » (animations.json). Rien s'il
## frappe, incante ou fait déjà un autre geste.
func montrer(geste: String) -> void:
	if not active or _fin_geste > 0.0 or _combat.en_action() or _combat.incante():
		return
	_prepare = false
	_geste_seul = [reglages["gestes_courants"][geste]["clip"], float(reglages["gestes_courants"][geste]["duree_s"])]
	_montrer_le_geste_seul()


func _montrer_le_geste_seul() -> void:
	if _geste_seul.is_empty():
		return
	var clip: String = _geste_seul[0]
	var duree: float = _geste_seul[1]
	_geste_seul = []
	var nom := BIBLIOTHEQUE + "/" + clip
	if not _lecteur.has_animation(nom):
		return
	_cadences = []
	if _lecteur.get_animation(nom).loop_mode != Animation.LOOP_NONE:  # il tourne à son rythme, et s'arrête à l'heure
		_fin_geste = duree
		_esquive = false
		_jambes_prises = Vector2(_joueur.velocity.x, _joueur.velocity.z).length() <= 0.5
		_montrer_le_geste(nom, 1.0)
		return
	if not _suite.is_empty():
		# Il dure de quoi s'effacer en plus : tant que les coups se suivent, le prochain
		# arrive avant.
		duree += float(reglages["fondu_sortie"]) + MARGE_DU_GESTE
	var cadence := _lecteur.get_animation(nom).length / duree
	if not _suite.is_empty() and frappes.has(clip):
		# Vif jusqu'à la frappe, puis l'élan retombe.
		clip = choisir_le_geste(clip)
		_depuis_coup = 0.0
		nom = BIBLIOTHEQUE + "/" + clip
		cadence = _cadencer(clip, CoupAutomatique.DELAI_IMPACT, duree)
		var automatique := _combat.get_node_or_null("CoupAutomatique")
		_frappeur = [automatique, "_impact"] if automatique != null and automatique._impact >= 0.0 else []
	_fin_geste = duree
	_esquive = false
	_jambes_prises = Vector2(_joueur.velocity.x, _joueur.velocity.z).length() <= 0.5
	_montrer_le_geste(nom, cadence)


# La cadence jusqu'à la frappe, [param delai] secondes après le départ. Celle d'après attend
# dans _cadences : le clip finit à [param duree].
func _cadencer(clip: String, delai: float, duree: float) -> float:
	var frappe := float(frappes[clip])
	var reste := _lecteur.get_animation(BIBLIOTHEQUE + "/" + clip).length - frappe
	_cadences = [[delai, maxf(reste, 0.01) / maxf(duree - delai, 0.05)]]
	_vise = [frappe, delai]
	_frappeur = [_combat, "_effet_dans"]
	_demarre = true
	return frappe / delai


# Le geste part une ou deux images après l'ordre. Il se règle sur le compte à rebours du coup
# lui-même : la lame arrive sur l'ennemi juste avant, l'attend, et l'arrêt sur image la fige là.
func _viser_la_frappe(delta: float) -> void:
	if _demarre:
		_demarre = false
		return  # sa place dans le clip est encore celle du coup d'avant
	var reste := float(_frappeur[0].get(_frappeur[1]))
	if reste < 0.0:  # il a porté : la lame reste là le temps de cette image, puis l'élan retombe
		_frappeur = []
		return
	var ici := float(get("parameters/%s/current_position" % _clip_en_place("action")))
	_regler_la_cadence(clampf((_vise[0] - ici) / maxf(reste, delta), 0.0, 2.0 * _vise[0] / _vise[1]))


func _clip_en_place(couche: String) -> String:
	return "clip_%s_1" % couche if _place.get(couche, 0) == 1 else "clip_" + couche


func _regler_la_cadence(cadence: float) -> void:
	for couche in ["action", "jambes"]:
		set("parameters/vitesse_%s/scale" % couche, cadence)


func _montrer_le_geste(nom: String, cadence: float) -> void:
	_fondu_a = 0.0 if _cadences.is_empty() else float(reglages["fondu_sortie"])
	if StringName(nom.get_file()) in _pas_encore_joues:
		_pas_encore_joues.erase(StringName(nom.get_file()))
		get_node("/root/Debug").noter("gestes", "%s joué, en réaliste" % nom.get_file())
	_regler_la_cadence(cadence)
	_lancer_le_geste("action", nom)
	if _jambes_prises:
		_lancer_le_geste("jambes", nom)
	else:
		_demander("jambes", AnimationNodeOneShot.ONE_SHOT_REQUEST_ABORT)


func _sur_capacite(capacite: Dictionary) -> void:
	_geste_seul = []
	_prepare = _prepare and float(capacite.get("incantation_s", 0.0)) > 0.0
	var clip: String = capacite.get("animation", "")
	_signaler_un_tir(clip)
	if capacite.get("effet", "") == "charge":
		# Il court : le coup qu'elle interrompt ne reste pas levé.
		_fin_geste = 0.0
		_jambes_prises = false
		for couche in ["action", "jambes"]:
			_demander(couche, AnimationNodeOneShot.ONE_SHOT_REQUEST_ABORT)
		return
	if capacite.get("effet", "") == "blocage":  # le bouclier levé ou l'arme en travers
		for couche in ["clip_garde", "clip_bouclier"]:
			if tree_root.has_node(couche):
				tree_root.get_node(couche).animation = BIBLIOTHEQUE + "/" + str(_realistes.get("gardes", {}).get(capacite["id"], clip))
	else:
		_frappe_en_garde = _combat.has_method("permis_en_garde") and _combat.permis_en_garde(capacite["id"])
	# Après une incantation le geste est déjà fait ; la garde a sa couche.
	if clip == "" or float(capacite.get("incantation_s", 0.0)) > 0.0 \
			or capacite.get("effet", "") == "blocage":
		return
	clip = choisir_le_geste(clip)
	_depuis_coup = 0.0
	# Le coup se voit à l'instant où il touche : la vitesse du clip s'y plie.
	var cadence := float(capacite.get("cadence_geste", 1.0))
	var delai := float(capacite.get("delai_impact", 0.0))
	_cadences = []
	if not _suite.is_empty():
		gel = 0.0  # un nouveau geste n'attend pas la fin de l'arrêt sur image
	_fin_geste = maxf(float(capacite.get("duree_action", 0.0)), delai) \
		+ float(reglages["duree_apres_geste"])
	if frappes.has(clip) and delai > 0.0:
		cadence = float(frappes[clip]) / delai if _suite.is_empty() else _cadencer(clip, delai, _fin_geste)
	# Debout, le geste prend tout le corps ; une esquive ou un tourbillon aussi, même lancé.
	_en_boucle = capacite.get("geste_en_boucle", false)
	_esquive = capacite.get("effet", "") in CombatsDynamiques.ESQUIVES or _en_boucle
	_jambes_prises = _esquive \
		or Vector2(_joueur.velocity.x, _joueur.velocity.z).length() <= 0.5 \
		or capacite.get("acheve", false)  # une mise à mort aussi
	if _en_boucle and capacite.has("nombre"):  # un tour par passe : le clip en fait un
		cadence = _lecteur.get_animation(BIBLIOTHEQUE + "/" + clip).length * int(capacite["nombre"]) / float(capacite["duree"])
	_montrer_le_geste(BIBLIOTHEQUE + "/" + clip, cadence)


func _sur_pv(pv: int, _pv_max: int) -> void:
	if pv < _pv and pv > 0 and not get_node("/root/Joueur").personnage.change_d_equipement:
		_demander("recu", AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)
	_pv = pv

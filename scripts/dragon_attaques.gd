extends Node
## =============================================================================
## dragon_attaques.gd — Piqué et mur de feu du dragon volant
## =============================================================================
## Enfant "Attaques" de scenes/dragon_volant.tscn. Toutes les valeurs sont dans
## bdd/data/dragon_attaques.json ("actives": false coupe tout).
##
## LA RÈGLE (choix de l'utilisateur, provisoire jusqu'à la décision du game
## designer) :
##  1. Un piqué toutes les 10 s et deux murs par piqué, annoncés 2,5 s avant
##     ("mur_chasse" ; contre le boss, "mur_boss").
##     Le dragon remonte du piqué en crachant son arc.
##  2. Le mur est un arc autour du joueur, ouvert vers le but de l'étape.
##  3. Il se resserre à chaque mur (18 à 10 m) et, hors combat contre le boss,
##     on ne le traverse pas. Il repart du plus
##     large à chaque étape. Un arc entièrement allumé éteint le précédent 2 s après.
##     S'il est bas ("mur_de_feu_hauteur_m" de reglages.json), on saute par-dessus.
##  4. Annonce rouge de 5 s : un disque pour le piqué, un arc pour le mur.
##  5. Rien pendant le vol du joueur, ni dans la cour du château. Ailleurs, un toit donne un répit : il
##     plonge dessus et crache dehors, autour ; rien ne traverse un toit ni un mur plein.
## ÉTAPES, en boucle : lac, boss, montée à l'escalier et au tremplin, vol, chute
## vers le boss. Sans boss ni tremplin sur la carte, on en reste au lac.
##
## Seul le joueur est touché. Qui est dans le disque à l'impact ou touche le feu
## meurt.

const Coulisses := preload("res://scripts/coulisses.gd")
const EffetsDragons := preload("res://scripts/effets_dragons/effets_dragons.gd")
const Effets := preload("res://scripts/effets_danger.gd")
const Arc := preload("res://scripts/arc_de_feu.gd")
const Calques := preload("res://scripts/calques.gd")
const Navigation := preload("res://scripts/navigation_ennemis.gd")
const VolMJ := preload("res://scripts/vol_mj.gd")
const CoupsPlafonnes := preload("res://scripts/coups_plafonnes.gd")
const CoupEvite := preload("res://scripts/coup_evite.gd")
const DUEL := "res://scripts/duel_dragons/duel_dragons.gd"
const CHEMIN_REGLAGES := "res://scripts/bdd/data/dragon_attaques.json"
const CHEMIN_TERRAIN := "res://outils/terrain_modifications.json"
const ROUGE := Color(1.0, 0.04, 0.02, 0.5)
## Au-delà, en une image, le joueur a été déplacé (réapparition, chargement).
const SAUT_DE_POSITION := 15.0
## Le relief varie plus sous une zone de cette taille que sous celles du boss.
const RECHERCHE_SOL := 7.0
signal attaque_annoncee(genre: String)
signal attaque_finie(genre: String)
## Les étapes du combat ("buts" dans les données : "lac", "boss", "tremplin").
signal etape_commencee(nom: String)
signal etape_finie(nom: String)
## Relayés par le nœud qui tient la vie du dragon volant (dragon_combat.gd).
signal dragon_touche(degats: int, pv: int, pv_max: int)
signal dragon_mort

const LE_TEMPS_DE_REJOINDRE := 0.8  # s, au moins, du sol au début d'un arc
enum Phase { REPOS, ANNONCE, PIQUE, AU_SOL, REMONTEE }

var reglages: Dictionary
var phase := Phase.REPOS
var genre := ""          ## "pique" pendant un piqué
var attente := 0.0       ## avant la prochaine attaque (piqué ou mur)
## Vrai pendant que les arcs de feu poussent le joueur vers le but.
var chasse := false
## Rang de l'étape en cours dans reglages["mur"]["buts"].
var etape := 0
## Vrai entre suspendre() et reprendre().
var suspendu := false
## Centre de la zone du piqué.
var zone_centre := Vector3.ZERO
## Les arcs de feu, réutilisés. Jamais plus de deux allumés.
var arcs: Array[Arc] = []
var flaques: Array[Arc] = []   # le feu que laissent les piqués : on le traverse
## Les arcs posés pendant la chasse en cours (0 : le prochain est le plus large).
var rang := 0

var _dragon: Path3D
var _joueur: CharacterBody3D
var _ancre := Node3D.new()   # origine des zones et de la poussière
var _zones: Array[MeshInstance3D] = []
var _zone_vivante: Node3D    # la zone du piqué, avec effets_dragons
var _souffle: CPUParticles3D
var _jet: Node3D   # le même feu, avec le système « effets_dragons »
var _temps := 0.0
var _clignote := 0.0
var _suivante := "pique"
var _depart := Transform3D.IDENTITY   # d'où part le corps avant le piqué
var _pose := Transform3D.IDENTITY
var _ancienne_position := Vector3.ZERO
var _mort := false
var _a_degager := false      # après une réapparition
var _horloge := 0.0          # l'heure des arcs
var _vol := {}               # le trajet du dragon au-dessus du dernier arc posé
var _prevus: Array[float] = []   # heures d'annonce des prochains murs de la chasse
var _suivi := {}             # le dernier arc annoncé, tant qu'il suit le joueur
var _vitesse := Vector3.ZERO
var en_evenement := false    ## la chasse repart vite (voir "depart_chasse")
var _etait_en_vol := false
## Le combat à deux avec Cethiel (duel_dragons.gd), ou null : il décide alors quand et
## où le dragon attaque, et qui est touché.
var duel: Node
var _fermetures := {}        # arc -> le côté qu'il ferme, pendant le combat à deux
var _rejoint := {}           # le dragon vient vers le joueur avant le premier mur
var _passages := {}  # feux traversés : voir coups_plafonnes.gd
var _lac := {}


func _ready() -> void:
	add_to_group("dragon_attaques")
	reglages = JSON.parse_string(FileAccess.get_file_as_string(CHEMIN_REGLAGES))
	_dragon = get_parent() as Path3D
	set_physics_process(false)
	# Comme le dragon : le joueur n'est peut-être pas encore dans son groupe.
	await get_tree().process_frame
	if not is_inside_tree():
		return  # la carte s'est refermée aussitôt
	_joueur = get_tree().get_first_node_in_group(_dragon.GROUPE_JOUEUR) as CharacterBody3D
	if _joueur == null:
		return   # dragon.gd l'a signalé
	set_physics_process(true)
	_lire_le_lac()
	_ancre.top_level = true
	add_child(_ancre)
	for i in 4:
		var arc := Arc.new()
		arc.hauteur = Catalogue.reglage("mur_de_feu_hauteur_m")
		_habiller(arc)
		add_child(arc)
		arcs.append(arc)
	for i in 2:
		var flaque := Arc.new()
		_habiller(flaque, "flaque")
		add_child(flaque)
		flaques.append(flaque)
	EffetsDragons.prechauffer(_dragon)
	attente = reglages["delai_depart_s"]
	_joueur.collision_mask |= Calques.FEU
	_ancienne_position = _joueur.global_position
	_joueur.get_node("StatsVitales").pv_change.connect(_sur_pv_joueur)
	Navigation.pour(self)
	if Catalogue.systeme_actif("duel_dragons"):
		add_child((load(DUEL) as GDScript).new())


func _sur_pv_joueur(pv: int, _pv_max: int) -> void:
	if pv > 0:
		return
	_mort = true
	_a_degager = true
	annuler()
	_attendre_le_depart()


# Le répit avant que les attaques (re)commencent.
func _attendre_le_depart() -> void:
	_prevus.clear()
	_rejoint = {}
	if not en_evenement:
		attente = reglages["delai_depart_s"]
		return
	var fiche: Dictionary = reglages["depart_chasse"]
	attente = fiche["pique_s"]
	for a in fiche["murs_s"]:
		_prevus.append(_horloge + float(a))
	_rejoint = {"depuis": _dragon.corps().global_transform, "debut": _horloge,
			"duree": float(fiche["murs_s"][0])}


func _physics_process(delta: float) -> void:
	var avant := _ancienne_position
	var ici := _joueur.global_position
	_ancienne_position = ici
	if _mort or avant.distance_to(ici) > SAUT_DE_POSITION:
		_mort = false
		avant = ici
		_vitesse = Vector3.ZERO
	if delta > 0.0:
		_vitesse = _vitesse.lerp(_a_plat(ici - avant) / delta, minf(delta * 6.0, 1.0))
	if phase != Phase.REPOS and not _attaques_permises():
		annuler()
	var vol := get_tree().get_first_node_in_group("vol_plane")
	var en_vol: bool = vol != null and vol.has_method("en_vol_de_combat") and vol.en_vol_de_combat()
	if _etait_en_vol and not en_vol and en_evenement and not suspendu:
		_attendre_le_depart()
	_etait_en_vol = en_vol
	_faire_vivre_le_feu(delta, avant, ici)
	_faire_clignoter(delta)
	_temps += delta
	attente -= delta
	match phase:
		Phase.ANNONCE:
			_annoncer()
		Phase.PIQUE:
			_piquer()
		Phase.AU_SOL:
			if _temps >= reglages["pique"]["au_sol_s"]:
				_dragon.battre()
				_pose = _dragon.corps().global_transform
				_entrer(Phase.REMONTEE)
				_allumer_la_flaque()
		Phase.REMONTEE:
			var part := _temps / float(reglages["pique"]["remontee_s"])
			_dragon.imposer(_pose, 1.0 - smoothstep(0.0, 1.0, part))
			if part >= 1.0:
				_finir()
	if attente <= 0.0:
		_tenter()
	_murs_prevus()
	_suivre_le_joueur()
	_suivre_les_etapes(ici)
	_voler_sur_l_arc(delta)


func etape_courante() -> String:
	return reglages["mur"]["buts"][etape]


# Passe à l'étape suivante quand celle en cours n'a plus d'objet.
func _suivre_les_etapes(ici: Vector3) -> void:
	var vol := get_tree().get_first_node_in_group("vol_plane")
	var finie: bool
	match etape_courante():
		"boss":
			finie = _boss() == null
		"tremplin":
			finie = _boss() != null or (vol != null and vol.has_method("actif") and vol.actif())
		_:
			finie = arrive(ici)
	if not finie:
		return
	var suivante := etape
	var buts: Array = reglages["mur"]["buts"]
	if _boss() != null and buts.has("boss"):
		suivante = buts.find("boss")
	elif buts.has("tremplin") and get_tree().get_first_node_in_group("tremplin") != null:
		suivante = buts.find("tremplin")
	if suivante == etape:
		# Rien après : la chasse s'arrête ici, et reprendra si le joueur s'éloigne.
		if chasse:
			_fin_de_chasse()
			etape_finie.emit(etape_courante())
		return
	etape_finie.emit(etape_courante())
	etape = suivante
	rang = 0   # le resserrement repart du plus large
	etape_commencee.emit(etape_courante())


# Le boss vivant, ou null.
func _boss() -> Node3D:
	var boss := get_tree().get_first_node_in_group("boss") as Node3D
	if boss != null and (Coulisses.y_est(boss) \
			or boss.has_method("est_vivant") and not boss.est_vivant()):
		return null
	return boss


## Lance le combat tout de suite, à la première étape.
func demarrer() -> void:
	suspendu = false
	etape = 0
	_suivante = "pique"
	attente = 0.0


## Vrai tant qu'une bande de feu est tracée au sol sans être encore allumée
## (les zones rondes sont dans le groupe "annonce_sol").
func annonce_au_sol() -> bool:
	return arcs.any(func(arc): return not arc.libre() and arc.entier > _horloge)


## Arrête le combat : tout s'éteint et rien ne repart avant demarrer().
func arreter() -> void:
	suspendre()
	etape = 0


## Pour le temps d'une scène : retire zones et murs, plus aucune attaque.
func suspendre() -> void:
	suspendu = true
	_prevus.clear()
	_rejoint = {}
	eteindre_tout()


## Les attaques reviennent après "delai" secondes (négatif : le répit du départ).
## lancer_pique() et lancer_mur() en déclenchent aussi une tout de suite.
func reprendre(delai := -1.0) -> void:
	suspendu = false
	if delai >= 0.0:
		attente = delai
	else:
		_attendre_le_depart()


## Change en cours de partie la cible de l'étape du boss (voir les exports de dragon.gd).
func choisir_cible(groupe: StringName, arret_m := 0.0) -> void:
	_dragon.mur_vers = groupe
	_dragon.mur_arret_m = arret_m


## Faux : on n'attaque pas, et ce qui est en cours s'arrête.
func _attaques_permises() -> bool:
	if not reglages["actives"] or suspendu or VolMJ.en_vol(_joueur) or duel != null and duel.territoire.au_chateau:
		return false
	var vol := get_tree().get_first_node_in_group("vol_plane")
	return vol == null or not vol.has_method("attaques_permises") or not vol.attaques_permises()


# L'attaque suivante du cycle. Ni au village, ni dans la cour, ni pendant le vol.
func _tenter() -> void:
	if duel != null and (duel.mene() or duel.retire()):
		attente = 0.5
		_prevus.clear()
		return
	var vol := get_tree().get_first_node_in_group("vol_plane")
	if not _attaques_permises() or en_zone_sure(_joueur.global_position) \
			or _joueur.get_node("StatsVitales").pv_courants <= 0 \
			or (vol != null and vol.has_method("attaques_permises") and vol.attaques_permises()):
		attente = 1.0
		_prevus.clear()
		return
	if _en_chasse():
		# Un piqué par cycle ; les murs ont leurs heures à eux.
		attente = reglages["intervalle_s"]
		var fiche := _fiche_mur()
		for a in fiche["allumages_dans_le_cycle_s"]:
			_prevus.append(_horloge + float(a) - float(fiche["annonce_s"]))
		if phase == Phase.REPOS or phase == Phase.REMONTEE:
			if phase == Phase.REMONTEE:
				_finir()
			lancer_pique()
		return
	var tour := _suivante
	_suivante = "pique" if tour == "mur" else "mur"
	attente = float(reglages["intervalle_s"]) / 2.0
	if tour == "mur":
		lancer_mur()
	elif phase == Phase.REPOS or phase == Phase.REMONTEE:
		if phase == Phase.REMONTEE:
			_finir()
		lancer_pique()


func _en_chasse() -> bool:
	return reglages["mur_chasse"]["etapes"].has(etape_courante())


## Les valeurs des murs pour l'étape en cours.
func _fiche_mur() -> Dictionary:
	if not _en_chasse():
		return reglages["mur"]
	var fiche: Dictionary = reglages["mur"].duplicate()
	fiche.merge(reglages["mur_chasse"], true)
	if etape_courante() == "boss":
		fiche.merge(reglages["mur_boss"], true)
	return fiche


func _murs_prevus() -> void:
	if _prevus.is_empty() or _horloge < _prevus[0]:
		return
	_prevus.pop_front()
	if _attaques_permises() and not en_zone_sure(_joueur.global_position) \
			and _joueur.get_node("StatsVitales").pv_courants > 0:
		lancer_mur()


# Pendant l'annonce, le mur suit le joueur ; il se fige au dernier moment, là où
# sa course l'aura mené à l'allumage, et jamais une flamme sur lui.
func _suivre_le_joueur() -> void:
	if _suivi.is_empty():
		return
	var fiche := _fiche_mur()
	var reste: float = _suivi["allumage"] - _horloge
	var fige: bool = reste <= float(fiche.get("fige_s", 0.0))
	if not fige and _horloge < _suivi["prochain"]:
		return
	_suivi["prochain"] = _horloge + 0.25
	if _tracer_l_arc(_suivi["arc"], _suivi["rang"], _suivi["allumage"], fige) and fige and duel != null:
		duel.faire_de_la_place(_suivi["arc"], _vol["centre"], _suivi["allumage"])
	if fige:
		_suivi = {}


func en_zone_sure(point: Vector3) -> bool:
	var sures: Dictionary = reglages["zones_sures"]
	for nom in sures["autour_de"]:
		var noeud := _joueur.get_parent().find_child(nom, true, false) as Node3D
		if noeud != null and _a_plat(noeud.global_position - point).length() <= sures["autour_de"][nom]:
			return true
	for r in sures["rectangles"]:
		if point.x >= r["x"][0] and point.x <= r["x"][1] \
				and point.z >= r["z"][0] and point.z <= r["z"][1]:
			return true
	return false


func _commencer(nom: String) -> void:
	genre = nom
	_clignote = 0.0
	_entrer(Phase.ANNONCE)
	attaque_annoncee.emit(nom)


func _entrer(nouvelle: Phase) -> void:
	phase = nouvelle
	_temps = 0.0


func _finir() -> void:
	var finie := genre
	genre = ""
	_dragon.imposer(_pose, 0.0)
	_entrer(Phase.REPOS)
	attaque_finie.emit(finie)


## Arrête l'attaque en cours : zone et arcs pas encore allumés. Ce qui brûle
## reste allumé.
func annuler() -> void:
	_retirer_les_zones()
	_prevus.clear()
	_fin_de_chasse()
	_suivante = "pique"
	if is_instance_valid(_souffle):
		_souffle.emitting = false
	if is_instance_valid(_jet):
		_jet.couper()
	if phase == Phase.REPOS:
		return
	# Le corps revient en douceur d'où qu'il soit, en battant des ailes.
	_dragon.battre()
	if phase != Phase.REMONTEE:
		_pose = _dragon.corps().global_transform
		_entrer(Phase.REMONTEE)


# L'arc pas encore allumé disparaît, ceux qui brûlent restent. Le resserrement
# repartira du plus large.
func _fin_de_chasse() -> void:
	for arc in arcs:
		if not arc.libre() and arc.debut > _horloge:
			arc.retirer()
	rang = 0
	_vol = {}
	_suivi = {}
	if chasse:
		chasse = false
		attaque_finie.emit("mur")


## Tout le feu s'éteint en même temps (mort du dragon, scène).
func eteindre_tout() -> void:
	annuler()
	for arc in arcs + flaques:
		arc.eteindre(_horloge, 1.5)


func _annoncer() -> void:
	# La plongée tient dans l'annonce : l'impact tombe à la fin des 5 secondes.
	if _temps < reglages["pique"]["annonce_s"] - reglages["pique"]["descente_s"]:
		return
	var vers := _a_plat(zone_centre - _dragon.corps().global_position)
	var sens := vers.normalized() if vers.length() > 0.1 else Vector3.BACK
	_pose = Transform3D(Basis.looking_at((sens + Vector3.DOWN * 0.45).normalized(),
			Vector3.UP, true), zone_centre + Vector3.UP * _dragon.hauteur_posee())
	_dragon.planer()
	_vol = {}
	_depart = _dragon.corps().global_transform
	_entrer(Phase.PIQUE)


# --- Piqué --------------------------------------------------------------------

func lancer_pique() -> void:
	var fiche: Dictionary = reglages["pique"]
	zone_centre = _sol(_joueur.global_position if duel == null else duel.ou_piquer())
	var toit: Variant = toit_sur(zone_centre)
	if toit != null:
		zone_centre.y = toit
		_journal("le héros est sous un toit : il plonge dessus, à %.0f m du sol" % (zone_centre.y - _joueur.global_position.y))
	if not _issue_hors_de_la_zone(zone_centre, fiche["rayon_m"] + 1.0):
		return
	_ancre.global_position = zone_centre
	var rayon: float = fiche["rayon_m"]
	_zone_vivante = EffetsDragons.annoncer(_ancre, "pique", "vorndrak", EffetsDragons.tour_rond(zone_centre, rayon),
			zone_centre, fiche["annonce_s"], {"eau": float(reglages["mur"]["niveau_eau_m"])})
	if _zone_vivante != null:
		_commencer("pique")
		return
	_zones.append(Effets.disque(_ancre, rayon, ROUGE, RECHERCHE_SOL))
	var bord := PackedVector3Array()
	for i in 36:
		bord.append(zone_centre + Vector3.FORWARD.rotated(Vector3.UP, i * TAU / 36.0) * rayon)
	_zones.append(Effets.lisere(_ancre, bord, 0.6, ROUGE, RECHERCHE_SOL))
	_commencer("pique")


# Au milieu du feu, il doit rester une direction pour sortir de la zone.
func _issue_hors_de_la_zone(centre: Vector3, distance: float) -> bool:
	for i in 8:
		var sens := Vector3.FORWARD.rotated(Vector3.UP, i * TAU / 8.0)
		var libre := true
		for k in range(1, int(ceil(distance / 2.0)) + 1):
			for arc in arcs:
				if arc.menace(centre + sens * minf(k * 2.0, distance), _horloge, 0.5):
					libre = false
		if libre:
			return true
	return false


func _piquer() -> void:
	var fiche: Dictionary = reglages["pique"]
	var part := minf(_temps / float(fiche["descente_s"]), 1.0)
	_dragon.imposer(_depart.interpolate_with(_pose, part * part), 1.0)
	if part < 1.0:
		return
	_impact()
	# Posé à plat, tête dans le même sens.
	var avant := _a_plat(_pose.basis.z).normalized()
	_pose.basis = Basis.looking_at(avant, Vector3.UP, true)
	_dragon.imposer(_pose, 1.0)
	_dragon.se_poser()
	_entrer(Phase.AU_SOL)


func _impact() -> void:
	var fiche: Dictionary = reglages["pique"]
	var frappe := is_instance_valid(_zone_vivante)
	if frappe:
		_zone_vivante.frapper()
	_retirer_les_zones()
	_ancre.global_position = zone_centre
	var rayon: float = fiche["rayon_m"]
	if not frappe:
		Effets.poussiere_ronde(_ancre, 1.0, rayon * 1.3, 4.0)
		Effets.poussiere_ronde(_ancre, 0.5, rayon * 0.7, 3.0)
	var sons := get_node_or_null("/root/Sons")
	if sons != null:  # il se pose : ailes, puis le poids (le son provisoire, sinon l'ancien)
		sons.jouer_ou("dragon_se_pose", "dragon_impact", zone_centre)
	var ecart := _joueur.global_position - zone_centre
	_secouer(_a_plat(ecart).length())
	var touche: bool = _a_plat(ecart).length() <= rayon and ecart.y < fiche["hauteur_mortelle_m"] \
			and not Styles.saute_par_dessus(_joueur) and not _a_couvert(_joueur.global_position)
	_journal("piqué du dragon volant en %s : joueur %s" % [_lieu(zone_centre),
			"touché" if touche else "non touché"])
	if duel != null:
		duel.coups.frapper("vorndrak", "piqué", _sous_le_pique)
	elif touche:
		_tuer(false, "piqué")
	else:
		CoupEvite.juger(get_tree(), _sous_le_pique, _dragon, "piqué")


func _sous_le_pique(point: Vector3) -> bool:
	return _a_plat(point - zone_centre).length() <= float(reglages["pique"]["rayon_m"]) \
			and point.y - zone_centre.y < float(reglages["pique"]["hauteur_mortelle_m"]) and not _a_couvert(point)


## La hauteur du dessus du toit au-dessus de [param point] ; null à ciel ouvert. Les îles n'en sont pas un.
func toit_sur(point: Vector3) -> Variant:
	var espace := _dragon.get_world_3d().direct_space_state
	var haut := float(reglages["toit_m"])
	var plafond := espace.intersect_ray(PhysicsRayQueryParameters3D.create(point + Vector3.UP, point + Vector3.UP * haut, Calques.DECOR, [_joueur.get_rid()]))
	if plafond.is_empty():
		return null
	var noeud := plafond.collider as Node
	while noeud != null:
		if noeud.is_in_group("iles_volantes") or noeud.is_in_group("ennemis") or noeud.is_in_group("boss"):
			return null
		noeud = noeud.get_parent()
	var dessus := espace.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(point.x, plafond.position.y + haut, point.z),
			Vector3(point.x, plafond.position.y - 0.1, point.z), Calques.DECOR, [_joueur.get_rid()]))
	return dessus.position.y if not dessus.is_empty() else plafond.position.y


# Sous un toit, avec un toit ou un mur plein entre lui et l'endroit où Vorndrak s'écrase.
func _a_couvert(point: Vector3) -> bool:
	if toit_sur(point) == null:
		return false
	var mur := _dragon.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(
			zone_centre + Vector3.UP * 1.5, point + Vector3.UP * 1.2, Calques.DECOR, [_joueur.get_rid()]))
	return not mur.is_empty()


# Le feu se pose sur ce qu'il y a de plus haut : au-dessus de sa tête, il brûle le toit, pas lui.
func _feu_sur_le_toit(ici: Vector3) -> bool:
	return _hauteur_du_sol(ici.x, ici.z) > ici.y + 1.5 and toit_sur(ici) != null


## Touché par Cethiel pendant qu'il est posé : il y reste encore [param duree] secondes.
func clouer(duree: float) -> void:
	if phase == Phase.AU_SOL:
		_temps = minf(_temps, float(reglages["pique"]["au_sol_s"]) - duree)


## Vrai quand le dragon est descendu : pendant le plongeon et posé au sol.
func est_au_sol() -> bool:
	return genre == "pique" and (phase == Phase.PIQUE or phase == Phase.AU_SOL)


func _secouer(distance: float) -> void:
	var camera := _joueur.get_viewport().get_camera_3d()
	var fiche: Dictionary = reglages["pique"]
	var force: float = fiche["secousse_m"] \
			* clampf(1.0 - distance / float(fiche["secousse_portee_m"]), 0.0, 1.0)
	if camera == null or force <= 0.0:
		return
	var secousse := camera.create_tween()
	for i in 8:
		var reste := force * (1.0 - i / 8.0)
		var signe := 1.0 if i % 2 == 0 else -1.0
		secousse.tween_property(camera, "h_offset", signe * reste * 0.5, 0.04)
		secousse.parallel().tween_property(camera, "v_offset", -signe * reste, 0.04)
	secousse.tween_property(camera, "h_offset", 0.0, 0.04)
	secousse.parallel().tween_property(camera, "v_offset", 0.0, 0.04)


# --- Arcs de feu --------------------------------------------------------------

## Pose l'arc suivant ; faux si le joueur est arrivé, sur une île, ou sans chemin.
func lancer_mur() -> bool:
	var ici := _sol(_joueur.global_position)
	var iles := _iles_sous(ici)
	if arrive(ici) or (iles == null and _sur_une_ile(ici)) or not _poser_un_arc():
		return false
	if not chasse:
		chasse = true
		if etape_courante() == "lac":
			etape_commencee.emit("lac")
	attaque_annoncee.emit("mur")
	return true


## Le joueur est au lac. Aux autres étapes, on n'« arrive » pas : elles finissent
## quand le boss meurt ou quand le joueur s'envole.
func arrive(point: Vector3) -> bool:
	return etape_courante() == "lac" and point.y < float(reglages["mur"]["hauteur_ile_m"]) \
			and _autour_du_lac(point, reglages["mur"]["zone_libre_lac_m"])


func _autour_du_lac(point: Vector3, marge: float) -> bool:
	if _lac.is_empty():
		return false
	return pow((point.x - _lac["x"]) / (_lac["ax"] + marge), 2.0) \
			+ pow((point.z - _lac["z"]) / (_lac["az"] + marge), 2.0) <= 1.0


func _rayon_du_rang(n: int, en_hauteur := false) -> float:
	var rayons: Array = _fiche_mur()["rayons_iles_m" if en_hauteur else "rayons_m"]
	return rayons[mini(n, rayons.size() - 1)]


# Pose un arc autour du joueur, ouvert vers le but ; faux s'il n'y a rien à poser.
func _poser_un_arc() -> bool:
	var arc: Arc = null
	for a in arcs:
		if a.libre():
			arc = a
			break
	if arc == null:
		return false
	_fermetures.erase(arc)
	if duel != null and duel.fermeture != Vector3.ZERO:
		_fermetures[arc] = duel.fermeture
	var fiche := _fiche_mur()
	var allumage: float = _horloge + float(fiche["annonce_s"])
	var suit := fiche.has("fige_s")
	if not _tracer_l_arc(arc, rang, allumage, not suit):
		return false
	_suivi = {"arc": arc, "rang": rang, "allumage": allumage, "prochain": _horloge + 0.25} \
			if suit else {}
	rang += 1
	return true


# Dessine (ou redessine) l'arc de rang "n" autour du joueur.
func _tracer_l_arc(arc: Arc, n: int, allumage: float, fige: bool) -> bool:
	var fiche := _fiche_mur()
	var ici := _sol(_joueur.global_position)
	var centre := ici
	# Là où sa course l'aura mené à l'allumage.
	var avance := minf(allumage - _horloge, float(fiche.get("fige_s", 0.0)))
	if avance > 0.0:
		var prevu := ici + _vitesse.limit_length(10.0) * avance
		prevu.y = ici.y
		if _iles_sous(ici) == null:
			centre = _sol(prevu + Vector3.UP * 3.0)
		elif _iles_sous(prevu) != null:
			centre = _sol(prevu)
	var navigation := Navigation.pour(self)
	if not navigation.est_prete():
		return false
	# Sur les îles : pas de carte des chemins, on suit les ponts jusqu'au tremplin.
	var iles := _iles_sous(centre)
	var chemin: PackedVector3Array = navigation.chemin(centre, but_du_mur(centre)) \
			if iles == null else _chemin_des_iles(iles, centre)
	if chemin.is_empty():
		return false
	var rayon := _rayon_du_rang(n, iles != null)
	# L'ouverture regarde le chemin, à la distance où l'arc le croise.
	var trace := PackedVector3Array()   # le chemin, un point tous les 2 m
	var precedent := centre
	var longueur := 0.0
	for p in chemin:
		var pas := int(ceil(precedent.distance_to(p) / 2.0))
		for k in range(1, pas + 1):
			trace.append(precedent.lerp(p, float(k) / pas))
		longueur += precedent.distance_to(p)
		precedent = p
		if longueur > rayon + 30.0:
			break
	var vise := precedent
	for p in trace:
		if _a_plat(p - centre).length() >= maxf(rayon, 15.0 if iles == null else 6.0):
			vise = p
			break
	var sortie: Vector3 = -_fermetures[arc] if _fermetures.has(arc) else _a_plat(vise - centre).normalized()
	var demi: float = fiche["largeur_m" if iles == null else "largeur_iles_m"] / 2.0
	var ouverture: float = 360.0 - float(fiche["arc_deg"])
	var balayage: float = fiche["balayage_s"]
	var sens := 1.0 if n % 2 == 0 else -1.0
	var nombre := maxi(int(ceil(rayon * deg_to_rad(fiche["arc_deg"]) / 2.0)), 6)
	var points := PackedVector3Array()
	var bords := PackedVector3Array()
	var heures := PackedFloat32Array()
	var fumee := PackedByteArray()
	var coupures := {}
	var graine := n * 2.4
	var coupe := false
	for i in nombre + 1:
		var part := float(i) / nombre
		var angle := deg_to_rad(ouverture / 2.0 + float(fiche["arc_deg"]) * part)
		var dehors := sortie.rotated(Vector3.UP, angle * sens)
		# Des bords irréguliers, pas un tracé au compas.
		var ecart: float = float(fiche["irregularite_m"]) * sin(part * 17.0 + graine) \
				* sin(part * 7.0 + graine * 2.0)
		var large: float = demi + 0.6 * sin(part * 29.0 + graine * 3.0)
		var point := centre + dehors * maxf(rayon + ecart, 0.5)
		point = Vector3(point.x, _sol_du_feu(point.x, point.z, centre.y, iles != null), point.z)
		if is_nan(point.y) or not _peut_bruler(point) \
				or _sur_la_montee(point, demi, iles != null) \
				or (fige and _a_plat(point - ici).length() < large + 1.5) \
				or _coupe_le_chemin(point, centre, trace, demi, 10.0 if iles == null else 2.0):
			coupe = true
			continue
		if coupe and not points.is_empty():
			coupures[points.size()] = true
		coupe = false
		for cote: float in [-large, large]:
			var bord := point + dehors * cote
			var y := _sol_du_feu(bord.x, bord.z, centre.y, iles != null)
			bords.append(Vector3(bord.x, point.y if is_nan(y) else y, bord.z))
		points.append(point)
		heures.append(allumage + balayage * part)
		# Pas de fumée près de l'ouverture : on doit la voir de loin.
		fumee.append(1 if rad_to_deg(angle) > 130.0 and rad_to_deg(angle) < 230.0 else 0)
	if points.is_empty():
		return false
	arc.bloquant = fiche.get("bloquant", false)
	arc.poser(points, bords, heures, coupures, fumee)
	if _fermetures.has(arc):
		arc.eteindre(arc.entier + duel.duree_des_murs())
	arc.avancer(_horloge)
	_vol = {"centre": centre, "sortie": sortie, "rayon": rayon, "sens": sens,
			"debut": allumage, "parti": false, "en_hauteur": iles != null,
			"depuis": _vol.get("depuis"), "approche": _vol.get("approche")} \
			if _vol.get("debut") == allumage and _vol.has("depuis") else \
			{"centre": centre, "sortie": sortie, "rayon": rayon, "sens": sens,
			"debut": allumage, "parti": false, "en_hauteur": iles != null}
	if fige:
		_journal("arc de feu du dragon volant autour de %s, rayon %d m, étape %s" % [
				_lieu(centre), rayon, etape_courante()])
	return true


# Ni l'eau, ni la cour du château, ni la zone du lac.
func _peut_bruler(point: Vector3) -> bool:
	return point.y > float(reglages["mur"]["niveau_eau_m"]) and not en_zone_sure(point) \
			and not arrive(point)


# Le chemin vers le but reste ouvert, même s'il tourne.
func _coupe_le_chemin(point: Vector3, centre: Vector3, trace: PackedVector3Array,
		demi: float, depuis: float) -> bool:
	for p in trace:
		if _a_plat(p - centre).length() > depuis and _a_plat(p - point).length() < demi + 1.5:
			return true
	return false


# Les arcs brûlent même quand le dragon fait autre chose.
func _faire_vivre_le_feu(delta: float, avant: Vector3, ici: Vector3) -> void:
	_horloge += delta
	var fiche: Dictionary = reglages["mur"]
	# Un arc entièrement allumé éteint les précédents.
	for arc in arcs:
		if arc.libre() or arc.entier > _horloge or duel != null and duel.mene():
			continue  # à deux, les feux s'additionnent
		for ancien in arcs:
			if ancien != arc and not ancien.libre() and ancien.entier < arc.entier:
				ancien.eteindre(arc.entier + float(fiche["extinction_apres_s"]))
	for arc in arcs + flaques:
		arc.avancer(_horloge)
	if _joueur.get_node("StatsVitales").pv_courants <= 0 or _feu_sur_le_toit(ici):
		return
	# Revenu après une mort : un arc resté en travers de son chemin s'éteint.
	if _a_degager and not _mort:
		_a_degager = false
		var navigation := Navigation.pour(self)
		for p: Vector3 in navigation.chemin(_sol(ici), but_du_mur(ici)):
			for arc in arcs:
				if arc.menace(p, _horloge, 3.0):
					arc.eteindre(_horloge, 1.0)
	for arc in arcs:
		if arc.touche(avant, ici, _horloge, fiche["marge_mortelle_m"],
				fiche["delai_mortel_s"], arc.hauteur if arc.hauteur > 0.0 else fiche["hauteur_feu_m"]):
			if get_node("/root/Debug").une_par_seconde("arc de feu"):
				_journal("arc de feu : joueur touché en %s" % _lieu(ici))
			_tuer(true, "mur de feu")  # le bouclier n'ouvre pas le mur
			return
	if Styles.saute_par_dessus(_joueur):
		return
	var pique: Dictionary = reglages["pique"]
	for flaque in flaques:
		if flaque.touche(avant, ici, _horloge, fiche["marge_mortelle_m"],
				pique["flaque"]["delai_mortel_s"], fiche["hauteur_feu_m"]):
			if get_node("/root/Debug").une_par_seconde("flammes du piqué"):
				_journal("flammes du piqué : joueur touché en %s" % _lieu(ici))
			_tuer(false, "flammes du piqué")
			return


# Un disque de feu aux bords irréguliers là où il s'était posé : un ruban en
# rond, du centre au bord. Jamais sur la montée, la seule issue.
func _allumer_la_flaque() -> void:
	var flaque: Arc = null
	for f in flaques:
		if f.libre():
			flaque = f
			break
	if flaque == null:
		flaque = flaques[0]
	var fiche: Dictionary = reglages["pique"]["flaque"]
	var en_hauteur := _iles_sous(zone_centre) != null
	var points := PackedVector3Array()
	var bords := PackedVector3Array()
	var heures := PackedFloat32Array()
	var fumee := PackedByteArray()
	var coupures := {}
	var coupe := false
	const NOMBRE := 18
	for i in NOMBRE + 1:
		var angle := TAU * i / NOMBRE
		var rayon: float = float(fiche["rayon_m"]) * (0.92 + 0.08 * sin(angle * 5.0 + zone_centre.x))
		var dehors := Vector3.FORWARD.rotated(Vector3.UP, angle)
		var point := zone_centre + dehors * rayon / 2.0
		var bord := zone_centre + dehors * rayon
		point.y = _sol_du_feu(point.x, point.z, zone_centre.y, en_hauteur)
		bord.y = _sol_du_feu(bord.x, bord.z, zone_centre.y, en_hauteur)
		if is_nan(point.y) or not _peut_bruler(point) or _sur_la_montee(point, 0.0, en_hauteur):
			coupe = true
			continue
		if coupe and not points.is_empty():
			coupures[points.size()] = true
		coupe = false
		points.append(point)
		bords.append(Vector3(zone_centre.x, point.y, zone_centre.z))
		bords.append(Vector3(bord.x, point.y if is_nan(bord.y) else bord.y, bord.z))
		heures.append(_horloge)
		fumee.append(0)
	if points.is_empty():
		return
	flaque.poser(points, bords, heures, coupures, fumee)
	flaque.eteindre(_horloge + float(fiche["duree_s"]))
	flaque.avancer(_horloge)
	if duel != null:
		duel.faire_de_la_place(flaque, _joueur.global_position, _horloge)


func murs_allumes() -> int:
	var n := 0
	for arc in arcs:
		if arc.actif(_horloge) and arc.debut <= _horloge:
			n += 1
	return n


# Le dragon quitte le sol, rejoint le début de l'arc, le survole tête vers le bas
# pendant qu'il s'allume, puis s'éloigne vers le but : on le suit des yeux.
func _voler_sur_l_arc(delta: float) -> void:
	if _vol.is_empty() and not _rejoint.is_empty() and phase == Phase.REPOS \
			and _attaques_permises():
		_venir_vers_le_joueur()
	if _vol.is_empty() or phase == Phase.PIQUE or phase == Phase.AU_SOL:
		return
	var balayage: float = _fiche_mur()["balayage_s"]
	var avance: float = _horloge - float(_vol["debut"])
	if avance < -4.0:
		return
	# Le mur s'est allumé pendant qu'il était posé, ou s'allume dans l'instant : il laisse
	# ce survol et remonte sans hâte. Le rejoindre le ferait sauter d'un coup, 45 m plus loin.
	if avance > -LE_TEMPS_DE_REJOINDRE and not _vol.has("depuis"):
		_vol = {}
		return
	# Noté avant de finir la remontée, qui le renverrait d'un bond sur son tour.
	if avance < 0.0 and not _vol.has("depuis"):
		_vol["depuis"] = _dragon.corps().global_transform
		_vol["approche"] = -avance
	if phase == Phase.REMONTEE:
		_finir()
	if avance < 0.0:
		_pose = (_vol["depuis"] as Transform3D).interpolate_with(_pose_sur_l_arc(0.0),
				smoothstep(0.0, 1.0, 1.0 + avance / float(_vol["approche"])))
		_dragon.imposer(_pose, 1.0)
	elif avance <= balayage:
		if not _vol["parti"]:
			_vol["parti"] = true
			_dragon.souffler()
			_cracher()
		_pose = _pose_sur_l_arc(avance / balayage)
		_dragon.imposer(_pose, 1.0)
		if is_instance_valid(_souffle):
			_souffle.global_position = _gueule()
			_souffle.direction = (_pose.basis.z * 0.4 + Vector3.DOWN).normalized()
	else:
		_dragon.battre()
		var part := (avance - balayage) / 1.5
		if part >= 1.0:
			_dragon.imposer(_pose, 0.0)
			_vol = {}
			return
		var sortie: Vector3 = _vol["sortie"]
		var vers := Transform3D(Basis.looking_at(sortie, Vector3.UP, true), _pose.origin)
		_pose = _pose.interpolate_with(vers, minf(delta * 4.0, 1.0))
		_pose.origin += sortie * 20.0 * delta
		_dragon.imposer(_pose, 1.0 - smoothstep(0.0, 1.0, part))


func _venir_vers_le_joueur() -> void:
	var part := (_horloge - float(_rejoint["debut"])) / float(_rejoint["duree"])
	if part > 1.0:
		_rejoint = {}
		return
	var depuis: Transform3D = _rejoint["depuis"]
	var but := _joueur.global_position + Vector3.UP * float(_fiche_mur()["hauteur_vol_m"])
	var vers := _a_plat(but - depuis.origin)
	if vers.length() < 0.1:
		return
	var face := Transform3D(Basis.looking_at(vers.normalized(), Vector3.UP, true), but)
	_dragon.imposer(depuis.interpolate_with(face, smoothstep(0.0, 1.0, part)), 1.0)


func _pose_sur_l_arc(part: float) -> Transform3D:
	var fiche: Dictionary = _fiche_mur()
	var angle := deg_to_rad((360.0 - float(fiche["arc_deg"])) / 2.0
			+ float(fiche["arc_deg"]) * part) * float(_vol["sens"])
	var dehors: Vector3 = (_vol["sortie"] as Vector3).rotated(Vector3.UP, angle)
	var point: Vector3 = _vol["centre"] + dehors * float(_vol["rayon"])
	point.y = (_vol["centre"].y if _vol["en_hauteur"] else _hauteur_du_sol(point.x, point.z)) \
			+ float(fiche["hauteur_vol_m"])
	var vers := dehors.cross(Vector3.UP) * -float(_vol["sens"])
	return Transform3D(Basis.looking_at((vers + Vector3.DOWN * 0.4).normalized(),
			Vector3.UP, true), point)


func _cracher() -> void:
	_ancre.global_position = _vol["centre"]
	_jouer_son("dragon_feu", _joueur.global_position)
	if EffetsDragons.actif():
		var gueules := PackedVector3Array()
		var sols := PackedVector3Array()
		for i in 13:
			var pose := _pose_sur_l_arc(i / 12.0)
			gueules.append(pose.orthonormalized() * _dragon.gueule_locale())
			sols.append(pose.origin + Vector3.DOWN * float(_fiche_mur()["hauteur_vol_m"]))
		_jet = EffetsDragons.jet(_ancre, gueules, sols, _fiche_mur()["balayage_s"])
		return
	_souffle = Effets.flammes(_ancre, _gueule(), Vector3.DOWN, 14.0, 12.0,
			_fiche_mur()["balayage_s"])
	_souffle.scale_amount_min = 1.5
	_souffle.scale_amount_max = 3.5


func _gueule() -> Vector3:
	var corps: Node3D = _dragon.corps()
	return corps.global_transform.orthonormalized() * _dragon.gueule_locale()


## Le nœud visé à l'étape du boss : "mur_vers" du placement, sinon "mur_secours".
func _noeud_but() -> Node3D:
	for groupe in [_dragon.mur_vers, _dragon.mur_secours]:
		if String(groupe).is_empty():
			continue
		var noeud := get_tree().get_first_node_in_group(groupe) as Node3D
		if noeud != null and (not noeud.has_method("est_vivant") or noeud.est_vivant()):
			return noeud
	return null


## Le côté où les arcs s'ouvrent, selon l'étape.
func but_du_mur(point: Vector3) -> Vector3:
	match etape_courante():
		"boss":
			var noeud := _noeud_but()
			if noeud == null:
				return _bord_du_lac(point)
			if not noeud.is_in_group("boss") or not _passe_par_le_lac(point, noeud.global_position):
				return noeud.global_position
			# Le lac est entre les deux : le point du circuit joignable au plus près.
			var choisi := Vector3.INF
			for p: Vector3 in noeud.circuit:
				if point.distance_squared_to(p) < point.distance_squared_to(choisi) \
						and not _passe_par_le_lac(point, p):
					choisi = p
			return choisi if choisi.is_finite() else _bord_du_lac(point)
		"tremplin":
			# D'abord le pied de l'escalier, puis le tremplin.
			var pied := get_tree().get_first_node_in_group("pied_escalier_iles") as Node3D
			if pied != null and point.y < 3.0 and _a_plat(pied.global_position - point).length() > 8.0:
				return pied.global_position
			var tremplin := get_tree().get_first_node_in_group("tremplin") as Node3D
			return tremplin.global_position if tremplin != null else _bord_du_lac(point)
		_:
			return _bord_du_lac(point)


# --- Outils -------------------------------------------------------------------

# Avec « coups_plafonnes », une part de la vie seulement ; un feu, à chaque passage.
func _tuer(imparable := false, attaque := "attaque") -> void:
	if duel != null:
		duel.coups.bruler(attaque)  # seuls les feux passent ici : le piqué, par _impact
		return
	var stats := _joueur.get_node("StatsVitales")
	var plafonne := CoupsPlafonnes.actif()
	if plafonne and attaque != "piqué" and not CoupsPlafonnes.nouveau_passage(_passages, attaque, _horloge):
		return
	if stats.pv_courants > 0:
		get_tree().call_group("dragon_combat", "annoncer_attaque", "mur" if imparable else "pique")
		if plafonne:
			if CoupsPlafonnes.frapper(_joueur, attaque, "%s %s" % [attaque, _dragon.get_node("Combat").de_lui], imparable):
				_journal("%s : %d %% de la vie du joueur" % [attaque, roundi(CoupsPlafonnes.part(attaque) * 100.0)])
			return
		_joueur.get_node("CombatJoueur").tuer(imparable, "%s %s" % [attaque, _dragon.get_node("Combat").de_lui])
		if stats.pv_courants > 0:
			return  # arrêté par le bouclier, ou encaissé par le chevalier
		_journal("mort du joueur en %s (dragon volant)" % _lieu(_joueur.global_position))


# Journal de partie (--debug) : rien à l'écran.
func _journal(message: String) -> void:
	var debug := get_node_or_null("/root/Debug")
	if debug != null:
		debug.noter("combat", message)  # même sans --debug : l'histoire écoute (deroulement.gd)


func _lieu(point: Vector3) -> String:
	return "(%.0f, %.0f)" % [point.x, point.z]


func _faire_clignoter(delta: float) -> void:
	if phase != Phase.ANNONCE and phase != Phase.PIQUE:
		return
	var annonce: float = reglages["pique"]["annonce_s"]
	var part := 1.0 if phase == Phase.PIQUE else clampf(_temps / annonce, 0.0, 1.0)
	_clignote = fposmod(_clignote + delta * lerpf(1.5, 8.0, part), 1.0)
	var alpha := 0.75 if _clignote < 0.5 else 0.35
	for zone in _zones:
		if is_instance_valid(zone):
			(zone.material_override as StandardMaterial3D).albedo_color.a = alpha


# Le dessin des effets de dragons, à la place des flammes simples.
func _habiller(arc: Arc, attaque := "mur") -> void:
	if EffetsDragons.actif():
		arc.allure = (load("res://scripts/effets_dragons/mur.gd") as GDScript).new()
		arc.allure.attaque = attaque
		arc.allure.niveau_eau = reglages["mur"]["niveau_eau_m"]
		arc.add_child(arc.allure)


func _retirer_les_zones() -> void:
	if is_instance_valid(_zone_vivante):
		_zone_vivante.lacher()
	_zone_vivante = null
	for zone in _zones:
		if is_instance_valid(zone):
			zone.queue_free()
	_zones.clear()


func _jouer_son(evenement: String, position: Vector3) -> void:
	var sons := get_node_or_null("/root/Sons")
	if sons != null:
		sons.jouer(evenement, position)


# Hauteur du sol pour le feu : on part bas pour passer sous les îles.
func _hauteur_du_sol(x: float, z: float) -> float:
	return _sol(Vector3(x, 14.0, z)).y


## Le sol sous "point" (ou "point" lui-même s'il n'y a rien).
func _sol(point: Vector3) -> Vector3:
	var sol: Variant = sol_sous(point)
	return sol if sol != null else point


## Le sol sous [param point], à 80 m au plus ; null s'il n'y a rien : bien plus bas, ou le vide.
## Qui vole doit le savoir : « point » lui-même n'est pas un sol à garder sous soi.
func sol_sous(point: Vector3) -> Variant:
	var exclus: Array[RID] = [_joueur.get_rid()]
	var touche := _dragon.get_world_3d().direct_space_state.intersect_ray(
			PhysicsRayQueryParameters3D.create(point + Vector3.UP,
					point + Vector3.DOWN * 80.0, 1, exclus))
	return touche.position if not touche.is_empty() else null


# Les îles (ou leurs ponts, ou leur escalier) si "point" est posé dessus.
func _iles_sous(point: Vector3) -> Node3D:
	var exclus: Array[RID] = [_joueur.get_rid()]
	var touche := _dragon.get_world_3d().direct_space_state.intersect_ray(
			PhysicsRayQueryParameters3D.create(point + Vector3.UP,
					point + Vector3.DOWN * 3.0, 1, exclus))
	if touche.is_empty():
		return null
	var parent: Node = (touche.collider as Node).get_parent()
	return parent as Node3D if parent.is_in_group("iles_volantes") else null


# Hauteur où poser le feu, ou NAN : sur les îles, jamais dans le vide ni en haut
# d'un arbre.
func _sol_du_feu(x: float, z: float, niveau: float, en_hauteur: bool) -> float:
	if not en_hauteur:
		var y := _hauteur_du_sol(x, z)
		# Au-dessus de l'eau profonde, à deux : elle bout en surface (duel_dragons.gd).
		return y if duel == null or not duel.l_eau_bout(y) else float(reglages["mur"]["niveau_eau_m"]) + 0.05
	var haut := Vector3(x, niveau + 1.2, z)
	return _sol(haut).y if _iles_sous(_sol(haut)) != null else NAN


# Jamais de feu sur la montée : ni sur l'escalier et les ponts, ni au pied des
# marches, ni sur le passage à travers les îles. C'est la seule issue.
func _sur_la_montee(point: Vector3, demi: float, en_hauteur: bool) -> bool:
	# Depuis le sol, le plus haut sous le point peut être une marche ou un rocher.
	if not en_hauteur and _iles_sous(point) != null:
		return true
	for iles: Node3D in get_tree().get_nodes_in_group("iles_volantes"):
		var route := PackedVector3Array()
		var pied := get_tree().get_first_node_in_group("pied_escalier_iles") as Node3D
		if pied != null:
			route.append(pied.global_position)
		for trajet in iles.trajets:
			for p: Vector3 in trajet:
				route.append(iles.to_global(p))
		var tremplin := get_tree().get_first_node_in_group("tremplin") as Node3D
		if tremplin != null:
			route.append(tremplin.global_position)
		for i in route.size() - 1:
			var a := Vector2(route[i].x, route[i].z)
			var b := Vector2(route[i + 1].x, route[i + 1].z)
			var c := Vector2(point.x, point.z)
			# Au sol, les ponts hauts ne gênent pas : seuls le pied et l'escalier.
			if not en_hauteur and minf(route[i].y, route[i + 1].y) > 12.0:
				continue
			if Geometry2D.get_closest_point_to_segment(c, a, b).distance_to(c) < demi + 3.0:
				return true
	return false


# L'escalier puis les ponts, de là où est le joueur jusqu'au tremplin.
func _chemin_des_iles(iles: Node3D, depuis: Vector3) -> PackedVector3Array:
	var route := PackedVector3Array()
	for trajet in iles.trajets:
		route.append(iles.to_global(trajet[0]))
		route.append(iles.to_global(trajet[3]))
	var tremplin := get_tree().get_first_node_in_group("tremplin") as Node3D
	if tremplin != null:
		route.append(tremplin.global_position)
	var suivant := 1
	var pres := INF
	for i in route.size() - 1:
		var d := Geometry3D.get_closest_point_to_segment(depuis, route[i], route[i + 1]) \
				.distance_to(depuis)
		if d < pres:
			pres = d
			suivant = i + 1
	var chemin := PackedVector3Array([depuis])
	chemin.append_array(route.slice(suivant))
	return chemin


# Sur une île ou un pont, il y a encore du sol loin dessous.
func _sur_une_ile(sol: Vector3) -> bool:
	return _sol(sol + Vector3.DOWN * 4.0).y < sol.y - 6.0


static func _a_plat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)


func _lire_le_lac() -> void:
	var terrain: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(CHEMIN_TERRAIN))
	for m in terrain["modifications"]:
		if m["type"] == "lac_irregulier":
			_lac = {"x": m["centre"][0], "z": m["centre"][1],
					"ax": m["demi_axe_x"], "az": m["demi_axe_z"]}


func _passe_par_le_lac(a: Vector3, b: Vector3) -> bool:
	if _lac.is_empty():
		return false
	for i in 41:
		var p := a.lerp(b, i / 40.0)
		if pow((p.x - _lac["x"]) / (_lac["ax"] + 1.0), 2.0) \
				+ pow((p.z - _lac["z"]) / (_lac["az"] + 1.0), 2.0) < 1.0:
			return true
	return false


func _bord_du_lac(point: Vector3) -> Vector3:
	if _lac.is_empty():
		return point
	var angle := atan2((point.z - _lac["z"]) / _lac["az"], (point.x - _lac["x"]) / _lac["ax"])
	return Vector3(_lac["x"] + cos(angle) * (_lac["ax"] + 4.0), 0.0,
			_lac["z"] + sin(angle) * (_lac["az"] + 4.0))

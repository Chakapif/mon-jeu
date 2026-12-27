extends Node
## =============================================================================
## dragon_attaques.gd — Piqué et mur de feu du dragon volant
## =============================================================================
## Enfant "Attaques" de scenes/dragon_volant.tscn. Toutes les valeurs sont dans
## bdd/data/dragon_attaques.json ("actives": false coupe tout).
##
## LA RÈGLE (choix de l'utilisateur, provisoire jusqu'à la décision du game
## designer) :
##  1. Un seul cycle : piqué à 0 s, mur à 5 s, piqué à 10 s, mur à 15 s… Le dragon
##     remonte du piqué en crachant son arc.
##  2. Le mur est un arc autour du joueur, ouvert vers le but de l'étape.
##  3. Il se resserre à chaque mur (35, 28, 21, 15 puis 10 m) et repart du plus
##     large à chaque étape. Un arc entièrement allumé éteint le précédent 2 s après.
##  4. Annonce rouge de 5 s : un disque pour le piqué, un arc pour le mur.
##  5. Rien pendant le vol du joueur, au village, ni dans la cour du château.
## ÉTAPES, en boucle : lac, boss, montée à l'escalier et au tremplin, vol, chute
## vers le boss. Sans boss ni tremplin sur la carte, on en reste au lac.
##
## Seul le joueur est touché. Qui est dans le disque à l'impact ou touche le feu
## meurt.

const Coulisses := preload("res://scripts/coulisses.gd")
const Effets := preload("res://scripts/effets_danger.gd")
const Arc := preload("res://scripts/arc_de_feu.gd")
const Navigation := preload("res://scripts/navigation_ennemis.gd")
const CHEMIN_REGLAGES := "res://scripts/bdd/data/dragon_attaques.json"
const CHEMIN_TERRAIN := "res://outils/terrain_modifications.json"
const ROUGE := Color(1.0, 0.04, 0.02, 0.5)
const RAYON_JOUEUR := 0.4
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
## Les arcs posés pendant la chasse en cours (0 : le prochain est le plus large).
var rang := 0

var _dragon: Path3D
var _joueur: CharacterBody3D
var _ancre := Node3D.new()   # origine des zones et de la poussière
var _zones: Array[MeshInstance3D] = []
var _souffle: CPUParticles3D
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
var _lac := {}


func _ready() -> void:
	add_to_group("dragon_attaques")
	reglages = JSON.parse_string(FileAccess.get_file_as_string(CHEMIN_REGLAGES))
	_dragon = get_parent() as Path3D
	set_physics_process(false)
	# Comme le dragon : le joueur n'est peut-être pas encore dans son groupe.
	await get_tree().process_frame
	_joueur = get_tree().get_first_node_in_group(_dragon.GROUPE_JOUEUR) as CharacterBody3D
	if _joueur == null:
		return   # dragon.gd l'a signalé
	set_physics_process(true)
	_lire_le_lac()
	_ancre.top_level = true
	add_child(_ancre)
	for i in 4:
		var arc := Arc.new()
		add_child(arc)
		arcs.append(arc)
	attente = reglages["delai_depart_s"]
	_ancienne_position = _joueur.global_position
	_joueur.get_node("StatsVitales").pv_change.connect(_sur_pv_joueur)
	Navigation.pour(self)


func _sur_pv_joueur(pv: int, _pv_max: int) -> void:
	if pv > 0:
		return
	_mort = true
	_a_degager = true
	annuler()
	attente = reglages["delai_depart_s"]


func _physics_process(delta: float) -> void:
	var avant := _ancienne_position
	var ici := _joueur.global_position
	_ancienne_position = ici
	if _mort or avant.distance_to(ici) > SAUT_DE_POSITION:
		_mort = false
		avant = ici
	if phase != Phase.REPOS and not _attaques_permises():
		annuler()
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
		Phase.REMONTEE:
			var part := _temps / float(reglages["pique"]["remontee_s"])
			_dragon.imposer(_pose, 1.0 - smoothstep(0.0, 1.0, part))
			if part >= 1.0:
				_finir()
	if attente <= 0.0:
		_tenter()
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


## Arrête le combat : tout s'éteint et rien ne repart avant demarrer().
func arreter() -> void:
	suspendre()
	etape = 0


## Pour le temps d'une scène : retire zones et murs, plus aucune attaque.
func suspendre() -> void:
	suspendu = true
	eteindre_tout()


## Les attaques reviennent après "delai" secondes (négatif : le répit du départ).
## lancer_pique() et lancer_mur() en déclenchent aussi une tout de suite.
func reprendre(delai := -1.0) -> void:
	suspendu = false
	attente = delai if delai >= 0.0 else float(reglages["delai_depart_s"])


## Change en cours de partie la cible de l'étape du boss (voir les exports de dragon.gd).
func choisir_cible(groupe: StringName, arret_m := 0.0) -> void:
	_dragon.mur_vers = groupe
	_dragon.mur_arret_m = arret_m


## Faux : on n'attaque pas, et ce qui est en cours s'arrête.
func _attaques_permises() -> bool:
	if not reglages["actives"] or suspendu:
		return false
	var vol := get_tree().get_first_node_in_group("vol_plane")
	return vol == null or not vol.has_method("en_vol_de_combat") or not vol.en_vol_de_combat()


# L'attaque suivante du cycle. Ni au village, ni dans la cour, ni pendant le vol.
func _tenter() -> void:
	var vol := get_tree().get_first_node_in_group("vol_plane")
	if not _attaques_permises() or en_zone_sure(_joueur.global_position) \
			or _joueur.get_node("StatsVitales").pv_courants <= 0 \
			or (vol != null and vol.has_method("en_vol_de_combat") and vol.en_vol_de_combat()):
		attente = 1.0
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
	_fin_de_chasse()
	_suivante = "pique"
	if is_instance_valid(_souffle):
		_souffle.emitting = false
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
	if chasse:
		chasse = false
		attaque_finie.emit("mur")


## Tout le feu s'éteint en même temps (mort du dragon, scène).
func eteindre_tout() -> void:
	annuler()
	for arc in arcs:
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
	zone_centre = _sol(_joueur.global_position)
	if not _issue_hors_de_la_zone(zone_centre, fiche["rayon_m"] + 1.0):
		return
	_ancre.global_position = zone_centre
	var rayon: float = fiche["rayon_m"]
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
	_entrer(Phase.AU_SOL)


func _impact() -> void:
	var fiche: Dictionary = reglages["pique"]
	_retirer_les_zones()
	_ancre.global_position = zone_centre
	var rayon: float = fiche["rayon_m"]
	Effets.poussiere_ronde(_ancre, 1.0, rayon * 1.3, 4.0)
	Effets.poussiere_ronde(_ancre, 0.5, rayon * 0.7, 3.0)
	_jouer_son("dragon_impact", zone_centre)
	var ecart := _joueur.global_position - zone_centre
	_secouer(_a_plat(ecart).length())
	var touche: bool = _a_plat(ecart).length() <= rayon and ecart.y < fiche["hauteur_mortelle_m"]
	_journal("piqué du dragon volant en %s : joueur %s" % [_lieu(zone_centre),
			"touché" if touche else "non touché"])
	if touche:
		_tuer()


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
	var rayons: Array = reglages["mur"]["rayons_iles_m" if en_hauteur else "rayons_m"]
	return rayons[mini(n, rayons.size() - 1)]


# Pose un arc autour du joueur, ouvert vers le but ; faux s'il n'y a rien à poser.
func _poser_un_arc() -> bool:
	var fiche: Dictionary = reglages["mur"]
	var centre := _sol(_joueur.global_position)
	var navigation := Navigation.pour(self)
	if not navigation.est_prete():
		return false
	# Sur les îles : pas de carte des chemins, on suit les ponts jusqu'au tremplin.
	var iles := _iles_sous(centre)
	var chemin: PackedVector3Array = navigation.chemin(centre, but_du_mur(centre)) \
			if iles == null else _chemin_des_iles(iles, centre)
	if chemin.is_empty():
		return false
	var rayon := _rayon_du_rang(rang, iles != null)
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
	var sortie := _a_plat(vise - centre).normalized()
	var demi: float = fiche["largeur_m" if iles == null else "largeur_iles_m"] / 2.0
	var ouverture: float = 360.0 - float(fiche["arc_deg"])
	var balayage: float = fiche["balayage_s"]
	var allumage: float = _horloge + float(fiche["annonce_s"])
	var sens := 1.0 if rang % 2 == 0 else -1.0
	var nombre := maxi(int(ceil(rayon * deg_to_rad(fiche["arc_deg"]) / 2.0)), 6)
	var points := PackedVector3Array()
	var bords := PackedVector3Array()
	var heures := PackedFloat32Array()
	var fumee := PackedByteArray()
	var coupures := {}
	var graine := randf() * TAU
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
	var arc: Arc = null
	for a in arcs:
		if a.libre():
			arc = a
			break
	if arc == null:
		return false
	arc.poser(points, bords, heures, coupures, fumee)
	arc.avancer(_horloge)
	_journal("arc de feu du dragon volant autour de %s, rayon %d m, étape %s" % [
			_lieu(centre), rayon, etape_courante()])
	_vol = {"centre": centre, "sortie": sortie, "rayon": rayon, "sens": sens,
			"debut": allumage, "parti": false, "en_hauteur": iles != null}
	rang += 1
	return true


# Ni l'eau, ni le village, ni la cour du château, ni la zone du lac.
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
		if arc.libre() or arc.entier > _horloge:
			continue
		for ancien in arcs:
			if ancien != arc and not ancien.libre() and ancien.entier < arc.entier:
				ancien.eteindre(arc.entier + float(fiche["extinction_apres_s"]))
	for arc in arcs:
		arc.avancer(_horloge)
	if _joueur.get_node("StatsVitales").pv_courants <= 0:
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
		if arc.touche(avant, ici, _horloge, RAYON_JOUEUR, fiche["hauteur_feu_m"]):
			_journal("arc de feu : joueur touché en %s" % _lieu(ici))
			_tuer(true)  # le bouclier n'ouvre pas le mur
			return


func murs_allumes() -> int:
	var n := 0
	for arc in arcs:
		if arc.actif(_horloge) and arc.debut <= _horloge:
			n += 1
	return n


# Le dragon quitte le sol, rejoint le début de l'arc, le survole tête vers le bas
# pendant qu'il s'allume, puis s'éloigne vers le but : on le suit des yeux.
func _voler_sur_l_arc(delta: float) -> void:
	if _vol.is_empty() or phase == Phase.PIQUE or phase == Phase.AU_SOL:
		return
	var balayage: float = reglages["mur"]["balayage_s"]
	var avance: float = _horloge - float(_vol["debut"])
	if avance < -4.0:
		return
	if phase == Phase.REMONTEE:
		_finir()
	if avance < 0.0:
		if not _vol.has("depuis"):
			_vol["depuis"] = _dragon.corps().global_transform
			_vol["approche"] = -avance
		_pose = (_vol["depuis"] as Transform3D).interpolate_with(_pose_sur_l_arc(0.0),
				smoothstep(0.0, 1.0, 1.0 + avance / float(_vol["approche"])))
		_dragon.imposer(_pose, 1.0)
	elif avance <= balayage:
		if not _vol["parti"]:
			_vol["parti"] = true
			_cracher()
		_pose = _pose_sur_l_arc(avance / balayage)
		_dragon.imposer(_pose, 1.0)
		if is_instance_valid(_souffle):
			_souffle.global_position = _gueule()
			_souffle.direction = (_pose.basis.z * 0.4 + Vector3.DOWN).normalized()
	else:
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


func _pose_sur_l_arc(part: float) -> Transform3D:
	var fiche: Dictionary = reglages["mur"]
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
	_souffle = Effets.flammes(_ancre, _gueule(), Vector3.DOWN, 14.0, 12.0,
			reglages["mur"]["balayage_s"])
	_souffle.scale_amount_min = 1.5
	_souffle.scale_amount_max = 3.5
	_jouer_son("dragon_feu", _joueur.global_position)


func _gueule() -> Vector3:
	var corps: Node3D = _dragon.corps()
	return corps.global_position + corps.global_basis.z.normalized() * _dragon.envergure * 0.25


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

func _tuer(imparable := false) -> void:
	var stats := _joueur.get_node("StatsVitales")
	if stats.pv_courants > 0:
		_joueur.get_node("CombatJoueur").tuer(imparable)
		if stats.pv_courants > 0:
			return  # arrêté par le bouclier
		_journal("mort du joueur en %s (dragon volant)" % _lieu(_joueur.global_position))


# Journal de partie (--debug) : rien à l'écran.
func _journal(message: String) -> void:
	var debug := get_node_or_null("/root/Debug")
	var journal: Node = debug.module("log") if debug != null else null
	if journal != null:
		journal.info("combat", message)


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


func _retirer_les_zones() -> void:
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
	var exclus: Array[RID] = [_joueur.get_rid()]
	var touche := _dragon.get_world_3d().direct_space_state.intersect_ray(
			PhysicsRayQueryParameters3D.create(point + Vector3.UP,
					point + Vector3.DOWN * 80.0, 1, exclus))
	return touche.position if not touche.is_empty() else point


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
		return _hauteur_du_sol(x, z)
	var haut := Vector3(x, niveau + 1.2, z)
	return _sol(haut).y if _iles_sous(_sol(haut)) != null else NAN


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

extends Node3D
## =============================================================================
## points_tenus.gd — Des camps tenus par des ennemis, avec un coffre au milieu
## =============================================================================
## Système « camps », créé par main.gd ; un camp est une entrée de data/points_tenus.json.
## Fumée, bannière rouge et marque sur la carte : un camp se voit de loin.
##
## Un guetteur qui voit le héros s'arrête et sonne l'alerte. Frappé avant la fin, il
## s'interrompt ; sinon tout le camp arrive, avec des renforts. Le chef mort, les autres
## s'enfuient, la bannière tombe et le coffre s'ouvre. Plus tard, le camp est repris.
##
## Les ennemis d'un camp sont des postes comme les autres (bulle_ennemis.gd) : ils
## n'existent que près du héros. Les camps pris sont dans la partie (Sauvegarde.camps_pris).

signal alerte_sonnee(camp: Dictionary)
signal alerte_arretee(camp: Dictionary)
signal pris(camp: Dictionary)

const Bulle := preload("res://scripts/bulle_monde.gd")
const Calques := preload("res://scripts/calques.gd")
const Navigation := preload("res://scripts/navigation_ennemis.gd")
const CoffreDeCamp := preload("res://scripts/coffre_de_camp.gd")
const Controles := preload("res://scripts/controles_ennemi.gd")
const PlaceDeCombat := preload("res://scripts/place_de_combat.gd")
const ToucheFouiller := preload("res://scripts/touche_fouiller.gd")
const DONNEES := "res://scripts/bdd/data/points_tenus.json"
const GROUPE := &"points_tenus"
const SCENE_ENNEMI := "res://scenes/ennemi.tscn"
const MODELES := "res://assets/objets/camp_%s.glb"  # outils/camp/camp_de_l_ouest.py
const FLAMME := preload("res://scenes/effets/flamme_nord.tscn")
const Bouffees := preload("res://scripts/boss_final/ossature/bouffees.gd")  # la fumée de Unity Labs (CC0)
const GESTE_DU_COR := "Cheer"
# Ce qu'on voit d'un camp selon la distance, en mètres : la version simple, puis la fumée seule.
const SIMPLE_A := 35.0
const DISPARAIT_A := 150.0
const DETAILS_A := 60.0  # le foyer et le coffre
const FUMEE_A := 260.0
const ROUGE := Color(1.0, 0.45, 0.35)
const OR := Color("#e8c987")
const CORPS_S := 20.0  # avant de retirer le corps d'un renfort

var reglages: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(DONNEES))
## Un dictionnaire par camp : sa ligne de données, et "centre_3d", "membres" (nom du
## poste -> son rôle), "renforts_venus", "tenu", "alerte", "sonneur" et "cor" (depuis combien
## de temps il sonne, -1 : personne), "coffre_3d", "banniere_3d", "feu_3d".
var camps: Array[Dictionary] = []

var _bulle: Node
var _sauvegarde: Node
var _seconde := 0.0


func _init() -> void:
	name = "PointsTenus"


func _ready() -> void:
	_bulle = get_tree().get_first_node_in_group("postes_ennemis")
	if _bulle == null:  # une carte sans postes d'ennemis, comme le grand siège : aucun camp
		get_node("/root/Debug").noter("camp", "aucun camp : cette carte n'a pas de postes d'ennemis")
		set_physics_process(false)
		return
	add_to_group(GROUPE)
	add_to_group(Navigation.CONSTRUCTIONS)
	_sauvegarde = get_node("/root/Sauvegarde")
	_bulle.apparu.connect(_sur_apparition)
	await get_tree().physics_frame  # le décor doit exister pour trouver le sol
	for ligne: Dictionary in reglages["camps"]:
		_installer(ligne)
	Navigation.refaire(self)


# --- Installer un camp --------------------------------------------------------------------

func _installer(ligne: Dictionary) -> void:
	var camp := ligne.duplicate(true)
	camp.merge({"centre_3d": Vector3(ligne["centre"][0], 0.0, ligne["centre"][1]), "membres": {},
		"renforts_venus": [], "cor": -1.0, "tenu": true, "alerte": false, "sonneur": null}, true)
	camp["centre_3d"].y = _sol(camp["centre_3d"])
	camps.append(camp)
	_bulle.oublier_postes(camp["remplace"])
	for i in camp["ennemis"].size():
		var fiche: Dictionary = camp["ennemis"][i]
		var nom := "%s_%d" % [camp["id"], i]
		camp["membres"][nom] = fiche["role"]
		var ici := _place(camp, fiche["x"], fiche["z"])
		# Chacun regarde dehors, le coffre dans le dos.
		var cap := Basis(Vector3.UP, atan2(fiche["x"], fiche["z"]))
		_bulle.ajouter_poste(fiche["pnj"], nom, Transform3D(cap, ici + Vector3.UP * 0.05))
	_decorer(camp)
	var garde: Dictionary = _sauvegarde.camps_pris.get(camp["id"], {})
	if not garde.is_empty():
		camp["tenu"] = false
		_vider(camp)
		_abaisser_la_banniere(camp, 0.0)
		camp["feu_3d"].get_node("Fumee").emitting = false
		if garde["coffre"]:
			camp["coffre_3d"].etat = CoffreDeCamp.Etat.VIDE
		else:
			camp["coffre_3d"].rendre_ouvrable()


# Au sol, à x et z mètres du centre.
func _place(camp: Dictionary, x: float, z: float) -> Vector3:
	var ici: Vector3 = camp["centre_3d"] + Vector3(x, 0.0, z)
	ici.y = _sol(ici)
	return ici


func _decorer(camp: Dictionary) -> void:
	for fiche: Dictionary in camp["decor"]:
		var corps := _corps(fiche["modele"], fiche["bloc"])
		corps.position = _place(camp, fiche["x"], fiche["z"])
		corps.rotation_degrees.y = fiche["angle"]
	var feu := _corps("foyer", [1.7, 0.6, 1.7])
	feu.position = _place(camp, camp["feu"][0], camp["feu"][1])
	feu.add_child(_fumee())
	for i in 2:
		var flamme: Node3D = FLAMME.instantiate()
		flamme.position = Vector3(0.12 - 0.24 * i, 0.30, 0.1 * i)
		flamme.scale = Vector3.ONE * (1.5 - 0.3 * i)
		_limiter(flamme, DETAILS_A)
		feu.add_child(flamme)
	var lueur := OmniLight3D.new()
	lueur.light_color = Color(1.0, 0.55, 0.2)
	lueur.omni_range = 9.0
	lueur.distance_fade_enabled = true  # de loin, elle ne coûte plus rien
	lueur.distance_fade_begin = 25.0
	lueur.distance_fade_length = 15.0
	lueur.position.y = 1.2
	feu.add_child(lueur)
	camp["feu_3d"] = feu
	camp["banniere_3d"] = _corps("banniere", [0.4, 3.0, 0.4])
	camp["banniere_3d"].position = _place(camp, camp["banniere"][0], camp["banniere"][1])
	var coffre: StaticBody3D = CoffreDeCamp.new()
	coffre.source = "coffre:" + camp["id"]
	coffre.position = _place(camp, camp["coffre"][0], camp["coffre"][1])
	coffre.rotation_degrees.y = camp["coffre"][2]
	coffre.vide.connect(_sur_coffre_vide.bind(camp))
	add_child(coffre)
	_limiter(coffre, DETAILS_A)
	camp["coffre_3d"] = coffre


func _corps(modele: String, bloc: Array) -> StaticBody3D:
	var corps := StaticBody3D.new()
	corps.collision_layer = Calques.DECOR
	corps.collision_mask = 0
	var vue: Node3D = load(MODELES % modele).instantiate()
	corps.add_child(vue)
	_alleger(vue)
	var forme := CollisionShape3D.new()
	forme.shape = BoxShape3D.new()
	forme.shape.size = Vector3(bloc[0], bloc[1], bloc[2])
	forme.position.y = bloc[1] / 2.0
	corps.add_child(forme)
	add_child(corps)
	return corps


# De loin, une maille « X » laisse la place à « X_loin » si elle en a une ; plus loin encore, plus rien.
static func _alleger(vue: Node3D) -> void:
	for maille: MeshInstance3D in vue.find_children("*", "MeshInstance3D", true, false):
		var simple := maille.get_parent().get_node_or_null(String(maille.name) + "_loin") as MeshInstance3D
		if String(maille.name).ends_with("_loin"):
			maille.visibility_range_begin = SIMPLE_A
			maille.visibility_range_end = DISPARAIT_A
			maille.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		else:
			maille.visibility_range_end = SIMPLE_A if simple != null else DETAILS_A


static func _limiter(noeud: Node, distance: float) -> void:
	for vue: GeometryInstance3D in noeud.find_children("*", "GeometryInstance3D", true, false):
		vue.visibility_range_end = distance


# Celle du corps lui-même, pas celles que son modèle apporterait.
static func _forme(corps: Node) -> CollisionShape3D:
	return corps.find_children("*", "CollisionShape3D", false, false)[0]


# Une colonne qui se voit de toute la plaine.
func _fumee() -> CPUParticles3D:
	var bouffee := QuadMesh.new()
	bouffee.size = Vector2.ONE * 2.0
	var fumee := CPUParticles3D.new()
	fumee.material_override = _matiere_de_fumee(reglages["fumee"])
	fumee.name = "Fumee"
	fumee.mesh = bouffee
	fumee.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	fumee.visibility_range_end = FUMEE_A
	fumee.angle_max = 360.0
	fumee.anim_speed_min = 1.0  # chaque bouffée lit sa planche une fois
	fumee.anim_speed_max = 1.0
	fumee.amount = 22
	fumee.lifetime = 9.0
	fumee.preprocess = 9.0
	fumee.position.y = 1.5
	fumee.direction = Vector3(0.15, 1.0, 0.05)
	fumee.spread = 5.0
	fumee.gravity = Vector3.ZERO
	fumee.initial_velocity_min = 2.2
	fumee.initial_velocity_max = 2.8
	fumee.scale_amount_min = 0.8
	fumee.scale_amount_max = 1.3
	var taille := Curve.new()
	taille.max_value = 3.0
	taille.add_point(Vector2(0.0, 0.5))
	taille.add_point(Vector2(1.0, 3.0))
	fumee.scale_amount_curve = taille
	var teinte := Gradient.new()
	teinte.colors = PackedColorArray([Color(1, 1, 1, 0), Color.WHITE, Color(1, 1, 1, 0)])
	teinte.offsets = PackedFloat32Array([0.0, 0.12, 1.0])
	fumee.color_ramp = teinte
	return fumee


# Des bouffées animées aux bords doux (bouffees.gd), teintes et opacité dans les données.
static func _matiere_de_fumee(fiche: Dictionary) -> ShaderMaterial:
	return Bouffees.poudre(fiche["teintes"], float(fiche["opacite"]), float(fiche["clarte"]))


func _sol(point: Vector3) -> float:
	var y: Variant = PlaceDeCombat.terrain(self, Vector3(point.x, 40.0, point.z))
	return y if y != null else point.y


# --- Ce que demandent les chemins des ennemis (navigation_ennemis.gd) ---------------------

func cacher_aux_chemins(caches: bool) -> void:
	for corps: Node in get_children():
		if corps is StaticBody3D:
			corps.collision_layer = 0 if caches else Calques.DECOR


func ajouter_aux_chemins(geometrie: NavigationMeshSourceGeometryData3D) -> void:
	for corps: Node in get_children():
		if not corps is StaticBody3D:
			continue
		var forme := _forme(corps)
		if not forme.disabled:
			var bloc := BoxMesh.new()
			bloc.size = forme.shape.size
			geometrie.add_faces(bloc.get_faces(), forme.global_transform)


## Pour la carte (vue_carte.gd) : [{"position", "nom", "tenu"}].
func obtenir_points() -> Array:
	return camps.map(func(c: Dictionary) -> Dictionary:
		return {"position": c["centre_3d"], "nom": c["nom"], "tenu": c["tenu"]})


# --- Les ennemis du camp --------------------------------------------------------------------

func _sur_apparition(nom: String, ennemi: CharacterBody3D) -> void:
	for camp in camps:
		if camp["membres"].has(nom):
			ennemi.reapparition = 0.0  # il ne revient qu'avec tout le camp
			if camp["membres"][nom] == "chef":
				_en_chef(ennemi)
				ennemi.mort.connect(_prendre.bind(camp))
			elif camp["membres"][nom] == "guetteur":
				ennemi.personnage.pv_change.connect(func(_pv: int, _max: int) -> void: _interrompre(camp, ennemi))


func _en_chef(ennemi: CharacterBody3D) -> void:
	var fiche: Dictionary = reglages["chef"]
	ennemi.renforcer(fiche["vie"], fiche["degats"])
	ennemi.personnage.definir_nom(fiche["nom"])
	ennemi.modele_racine.scale *= float(fiche["echelle"])


func _physics_process(delta: float) -> void:
	for camp in camps:
		if camp["cor"] >= 0.0:
			_sonner(camp, delta)
		elif camp["tenu"] and not camp["alerte"]:
			_guetter(camp)
	_seconde += delta
	if _seconde >= 1.0:
		_seconde -= 1.0
		camps.filter(func(c: Dictionary) -> bool: return not c["tenu"]).map(_attendre_la_reprise)
		camps.filter(func(c: Dictionary) -> bool: return c["alerte"]).map(_se_calmer)


func _guetter(camp: Dictionary) -> void:
	for nom: String in camp["membres"]:
		if camp["membres"][nom] != "guetteur":
			continue
		var ennemi: CharacterBody3D = _bulle.noeud_de(nom)
		if ennemi != null and ennemi.etat == ennemi.Etat.REPOS and ennemi.has_meta("a_sonne"):
			ennemi.remove_meta("a_sonne")  # revenu à sa place, il guette de nouveau
		elif ennemi != null and ennemi.etat == ennemi.Etat.POURSUITE and not ennemi.has_meta("a_sonne"):
			camp["sonneur"] = ennemi
			camp["cor"] = 0.0
			ennemi.signaler(GESTE_DU_COR)
			ennemi.add_child(_souffle())
			_message("Un guetteur sonne l'alerte ! Frappe-le avant la fin", ROUGE)
			_noter(camp, "le guetteur sonne l'alerte")
			return


func _sonner(camp: Dictionary, delta: float) -> void:
	var sonneur = camp["sonneur"]
	if not is_instance_valid(sonneur) or sonneur.etat != sonneur.Etat.POURSUITE or _est_etourdi(sonneur):
		_arreter_le_cor(camp)
		return
	camp["cor"] += delta
	if camp["cor"] < float(reglages["cor_s"]):
		return
	_finir_le_geste(camp)
	camp["alerte"] = true
	_message("L'alerte est donnée : tout le camp arrive", ROUGE)
	_noter(camp, "alerte donnée, des renforts arrivent")
	for nom: String in camp["membres"]:
		var ennemi: CharacterBody3D = _bulle.noeud_de(nom)
		if ennemi != null and ennemi.est_vivant():
			ennemi.rejoindre(float(reglages["alerte_s"]))
	_faire_venir_les_renforts(camp)
	alerte_sonnee.emit(camp)


static func _est_etourdi(ennemi: CharacterBody3D) -> bool:
	var controles := Controles.de(ennemi)
	return controles != null and controles.etourdi()


func _interrompre(camp: Dictionary, ennemi: CharacterBody3D) -> void:
	if camp["cor"] >= 0.0 and camp["sonneur"] == ennemi:
		_arreter_le_cor(camp)


func _arreter_le_cor(camp: Dictionary) -> void:
	_noter(camp, "alerte arrêtée après %.1f s" % camp["cor"])
	_finir_le_geste(camp)
	_message("Alerte arrêtée", OR)
	alerte_arretee.emit(camp)


func _finir_le_geste(camp: Dictionary) -> void:
	if is_instance_valid(camp["sonneur"]):
		camp["sonneur"].set_meta("a_sonne", true)  # une seule fois par combat
		camp["sonneur"].signaler("")
		if camp["sonneur"].has_node("Souffle"):
			camp["sonneur"].get_node("Souffle").queue_free()
	camp["sonneur"] = null
	camp["cor"] = -1.0


# Son souffle monte au-dessus de lui : le signal se voit sans le son.
func _souffle() -> CPUParticles3D:
	var bouffee := QuadMesh.new()
	bouffee.size = Vector2.ONE * 0.5
	var souffle := CPUParticles3D.new()
	souffle.material_override = _matiere_de_fumee(reglages["souffle"])
	souffle.name = "Souffle"
	souffle.mesh = bouffee
	souffle.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	souffle.amount = 14
	souffle.lifetime = 0.9
	souffle.position = Vector3(0.0, 2.1, 0.2)
	souffle.direction = Vector3(0.0, 1.0, 0.35)
	souffle.spread = 16.0
	souffle.gravity = Vector3.ZERO
	souffle.initial_velocity_min = 2.4
	souffle.initial_velocity_max = 3.4
	souffle.damping_min = 1.0
	souffle.damping_max = 2.0
	souffle.angle_max = 360.0
	souffle.anim_speed_min = 1.0
	souffle.anim_speed_max = 1.0
	var taille := Curve.new()
	taille.max_value = 2.5
	taille.add_point(Vector2(0.0, 0.4))
	taille.add_point(Vector2(1.0, 2.5))
	souffle.scale_amount_curve = taille
	var teinte := Gradient.new()
	teinte.colors = PackedColorArray([Color(1, 1, 1, 0), Color.WHITE, Color(1, 1, 1, 0)])
	teinte.offsets = PackedFloat32Array([0.0, 0.15, 1.0])
	souffle.color_ramp = teinte
	return souffle


# Du côté opposé au héros : ils n'arrivent pas dans son dos.
func _faire_venir_les_renforts(camp: Dictionary) -> void:
	var heros := get_tree().get_first_node_in_group("joueur") as Node3D
	var loin: Vector3 = camp["centre_3d"] - heros.global_position
	loin.y = 0.0
	loin = loin.normalized() if loin.length() > 1.0 else Vector3.LEFT
	for i in camp["renforts"].size():
		var ennemi: CharacterBody3D = load(SCENE_ENNEMI).instantiate()
		ennemi.id_pnj = camp["renforts"][i]
		var ou: Vector3 = camp["centre_3d"] + loin * float(reglages["renforts_a_m"]) \
			+ loin.cross(Vector3.UP) * (i - (camp["renforts"].size() - 1) / 2.0) * 1.8
		ou.y = _sol(ou) + 0.05
		ennemi.position = ou
		add_child(ennemi)
		ennemi.reapparition = 0.0
		ennemi.rejoindre(float(reglages["alerte_s"]))
		ennemi.mort.connect(func() -> void:
			get_tree().create_timer(CORPS_S, false).timeout.connect(_retirer.bind(ennemi)))
		camp["renforts_venus"].append(ennemi)


# Sans type : un ennemi déjà retiré ne passerait pas.
static func _retirer(ennemi) -> void:
	if is_instance_valid(ennemi):
		ennemi.queue_free()


# Le héros parti ou mort, et chacun à sa place : le camp guette de nouveau.
func _se_calmer(camp: Dictionary) -> void:
	var debout: Array = camp["renforts_venus"].filter(func(e) -> bool: return is_instance_valid(e) and e.est_vivant())
	var tous: Array = camp["membres"].keys().map(_bulle.noeud_de).filter(func(e) -> bool: return e != null and e.est_vivant()) + debout
	if tous.any(func(e: CharacterBody3D) -> bool: return e.etat != e.Etat.REPOS):
		return
	debout.map(_retirer)
	camp["renforts_venus"].clear()
	camp["alerte"] = false
	_noter(camp, "le camp se calme")


# --- Pris, puis repris ------------------------------------------------------------------------

func _prendre(camp: Dictionary) -> void:
	if not camp["tenu"]:
		return
	if camp["cor"] >= 0.0:
		_finir_le_geste(camp)
	camp["tenu"] = false
	camp["alerte"] = false
	var coffre: StaticBody3D = camp["coffre_3d"]
	coffre.rendre_ouvrable()
	var deja_vide: bool = coffre.etat == CoffreDeCamp.Etat.VIDE  # sa pièce, ce héros l'a déjà
	_sauvegarde.camps_pris[camp["id"]] = {"retour_s": float(reglages["retour_s"]), "coffre": deja_vide}
	_sauvegarde.demander_sauvegarde()
	_abaisser_la_banniere(camp, 1.2)
	camp["feu_3d"].get_node("Fumee").emitting = false
	_message("%s est pris : %s" % [camp["nom"], "son coffre est vide, tu l'as déjà pris" if deja_vide else "le coffre est à toi"], OR)
	_noter(camp, "pris, coffre %s (%s)" % ["déjà vidé par ce héros" if deja_vide else "à ouvrir", coffre.source])
	var fuyards: Array = camp["renforts_venus"].filter(func(e) -> bool: return is_instance_valid(e) and e.est_vivant())
	for nom: String in camp["membres"]:
		var ennemi: CharacterBody3D = _bulle.noeud_de(nom)
		if ennemi != null and ennemi.est_vivant():
			fuyards.append(ennemi)
	for ennemi: CharacterBody3D in fuyards:
		var vers: Vector3 = ennemi.global_position - _heros_ou(camp)
		vers.y = 0.0
		ennemi.fuir(ennemi.global_position + vers.normalized() * 60.0)
	get_tree().create_timer(float(reglages["fuite_s"]), false).timeout.connect(func() -> void:
		camp["renforts_venus"].filter(func(e) -> bool: return is_instance_valid(e) and e.est_vivant()).map(_retirer)
		camp["renforts_venus"].clear()
		if not camp["tenu"]:
			_vider(camp))
	pris.emit(camp)


func _heros_ou(camp: Dictionary) -> Vector3:
	var heros := get_tree().get_first_node_in_group("joueur") as Node3D
	return heros.global_position if heros != null else camp["centre_3d"]


# Les morts gardent leur corps et leur butin.
func _vider(camp: Dictionary) -> void:
	for nom: String in camp["membres"]:
		_bulle.congedier(nom)


func _abaisser_la_banniere(camp: Dictionary, duree: float) -> void:
	var banniere: StaticBody3D = camp["banniere_3d"]
	_forme(banniere).set_deferred("disabled", true)
	if duree == 0.0:
		banniere.rotation_degrees.x = float(reglages["banniere_tombee_deg"])
		return
	banniere.create_tween().set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT) \
		.tween_property(banniere, "rotation_degrees:x", float(reglages["banniere_tombee_deg"]), duree)


func _sur_coffre_vide(camp: Dictionary) -> void:
	if _sauvegarde.camps_pris.has(camp["id"]):
		_sauvegarde.camps_pris[camp["id"]]["coffre"] = true
	_noter(camp, "coffre ouvert et vidé, %s gagné pour cette partie" % camp["coffre_3d"].source)
	_sauvegarde.demander_sauvegarde()


# Tant que son coffre attend, un camp pris le reste : partir ne fait rien perdre.
func _attendre_la_reprise(camp: Dictionary) -> void:
	var garde: Dictionary = _sauvegarde.camps_pris.get(camp["id"], {})
	garde["retour_s"] = maxf(float(garde.get("retour_s", 0.0)) - 1.0, 0.0)
	if garde["retour_s"] > 0.0 or not garde.get("coffre", false) or Bulle.distance_a_plat(_heros_ou(camp), camp["centre_3d"]) < float(reglages["retour_a_m"]):
		return
	_sauvegarde.camps_pris.erase(camp["id"])
	camp["tenu"] = true
	for nom: String in camp["membres"]:
		_bulle.ranimer(nom)
	camp["banniere_3d"].rotation_degrees.x = 0.0
	_forme(camp["banniere_3d"]).disabled = false
	camp["feu_3d"].get_node("Fumee").emitting = true
	camp["coffre_3d"].etat = CoffreDeCamp.Etat.GARDE
	_noter(camp, "repris par les ennemis")


func _message(texte: String, couleur: Color) -> void:
	var butin := ToucheFouiller.butin_joueur(self)
	if butin != null:
		butin.message(texte, couleur)


func _noter(camp: Dictionary, texte: String) -> void:
	get_node("/root/Debug").noter("camp", "%s : %s" % [camp["nom"], texte])

extends Node
## =============================================================================
## pouvoirs.gd — Les pouvoirs du chevalier, de l'elfe et du magicien (#239)
## =============================================================================
## Posé sous CombatJoueur par combat_joueur.gd, seulement si le système « styles »
## est allumé. CombatJoueur garde les recharges, la mana et les gestes ; ici :
##   - adapter() plie chaque capacité à l'arme, à la tenue et aux cartes ;
##   - appliquer() fait les effets propres aux styles : "eventail" (coup simple et
##     coup brutal), "hache_lancee", "charge", "teleportation", "bulle", et les
##     coups ultimes (ultimes.gd) ;
##   - la jauge de coup ultime se remplit.
## Le chevalier encaisse une attaque mortelle de dragon : voir encaisse.gd.
##
## On vise en se tournant, jamais avec un curseur : tout part là où regarde la
## caméra (direction_de_coup), sauf ce qui déplace le héros, qui suit sa course.
## Changer de tenue arrête le coup ultime et vide la jauge.

## La jauge de coup ultime a bougé (0 à 1).
signal jauge_change(part: float)
## La boule de feu instantanée est prête, ou ne l'est plus.
signal instantanee_change(prete: bool)

const Calques := preload("res://scripts/calques.gd")
const Coulisses := preload("res://scripts/coulisses.gd")
const Effets := preload("res://scripts/effets_sorts.gd")
const EffetsDanger := preload("res://scripts/effets_danger.gd")
const ElanCharge := preload("res://scripts/elan_charge.gd")
const Encaisse := preload("res://scripts/encaisse.gd")
const HacheVolante := preload("res://scripts/hache_volante.gd")
const Ultimes := preload("res://scripts/ultimes.gd")
const BOULE := "boule_de_feu"
## La hache part et revient à hauteur de poitrine.
const HAUTEUR := Vector3(0.0, 1.1, 0.0)
const NIVEAU_EAU := -0.55
const BLEU := Color(0.45, 0.75, 1.0)
const VIOLET := Color(0.75, 0.5, 1.0)
const BULLE := "bouclier_magique"
## Opacité de la bulle ; elle clignote pendant sa dernière seconde.
const OPACITE_BULLE := 0.28
const DERNIERS_INSTANTS_S := 1.0
const CLIGNOTEMENT_S := 0.2

var jauge := 0.0
var ultimes: Node
var encaisse: Node

var _combat: Node
var _joueur: CharacterBody3D
var _donnees: Node            # l'autoload Joueur
var _style := ""
var _charge := {}             # la capacité « charge » en cours
var _charge_direction := Vector3.ZERO
var _charge_ici := Vector3.ZERO  # où il était à l'image d'avant
var _charge_fait := 0.0          # mètres parcourus, à plat
var _charge_touches := {}
var _charge_traverses: Array = []  # corps que la charge ne heurte pas
var _bulle := 0.0
var _bulle_vue: MeshInstance3D
var _feux_traverses: Array = []  # murs de feu que la bulle laisse passer
var _instantanee_dans := 0.0
var _vies := {}               # ennemi -> [pv, pv_max] vus la dernière fois


func _ready() -> void:
	_combat = get_parent()
	_joueur = _combat.get_parent()
	_donnees = get_node("/root/Joueur")
	_style = Styles.style_de(_donnees.personnage.equipement)
	_donnees.style_change.connect(_sur_style_change)
	ultimes = Ultimes.new()
	ultimes.name = "Ultimes"
	add_child(ultimes)
	add_child(ElanCharge.new())
	encaisse = Encaisse.new()
	add_child(encaisse)
	get_tree().node_added.connect(_sur_noeud_ajoute)
	_observer_les_ennemis.call_deferred()


# --- Ce que CombatJoueur demande ----------------------------------------------

## La capacité telle que ce héros la lance.
func adapter(capacite: Dictionary) -> Dictionary:
	var c := capacite.duplicate()
	var arme: String = _donnees.personnage.equipement.obtenir("arme")
	c["delai_recharge"] = Styles.recharge(_donnees, capacite)
	match c.get("effet", ""):
		"eventail", "hache_lancee":
			var rythme := Styles.rythme(arme) * _valeur("recharge_melee", 1.0)
			if rythme < 1.0:  # une arme lourde recharge plus lentement, son geste reste vif
				c["delai_impact"] = float(c["delai_impact"]) * rythme
				c["duree_action"] = float(c["duree_action"]) * rythme
			if c.has("portee"):
				c["portee"] = _valeur("portee_melee", c["portee"]) * ultimes.portee()
		"projectile", "eclair":
			if Styles.famille_de_capacite(c) == "arc":
				# Chaque arme a son geste de tir.
				var geste: String = Catalogue.obtenir_objet(arme).get("tenue", {}).get("tir", "")
				if geste != "":
					c["animation"] = geste
			else:
				if c.has("incantation_s"):
					c["incantation_s"] = _valeur("incantation", c["incantation_s"])
				if c.has("rayon_explosion"):
					c["rayon_explosion"] = _valeur("rayon_magie", c["rayon_explosion"])
	if c.get("id", "") == BOULE and instantanee_prete():
		c["incantation_s"] = 0.0
		c["annulee_en_bougeant"] = false
		c["delai_impact"] = 0.1
		c["instantanee"] = true
	return c


## Pourquoi cette capacité ne peut pas partir ("" : elle peut).
func refus(capacite: Dictionary) -> String:
	if not capacite.get("ultime", false):
		return ""
	if ultimes.en_cours() != "":
		return "Déjà en cours"
	var famille := Styles.famille(_donnees.personnage.equipement.obtenir("arme"))
	if capacite["effet"] == "pluie_fleches" and famille != "arc":
		return "Il te faut un arc"
	if capacite["effet"] == "pluie_meteores" and famille != "magie":
		return "Il te faut un bâton"
	if jauge < 1.0:
		return "Coup ultime : %d %%" % floori(jauge * 100.0)
	return ""


## Fait l'effet de [param capacite]. Renvoie false s'il n'est pas d'ici.
func appliquer(capacite: Dictionary) -> bool:
	match capacite.get("effet", ""):
		"eventail":
			_frapper_en_eventail(capacite)
		"hache_lancee":
			_lancer_la_hache(capacite)
		"charge":
			_charger(capacite)
		"teleportation":
			_se_teleporter(capacite)
		"bulle":
			_lever_la_bulle(float(capacite["duree"]))
		"geant", "pluie_fleches", "pluie_meteores":
			_vider_la_jauge()
			ultimes.commencer(capacite)
		_:
			return false
	return true


func degats(base: int, capacite: Dictionary) -> int:
	return maxi(roundi(Styles.degats(_donnees, base, capacite) * ultimes.facteur_degats()), 1)


## Part des dégâts qui passe encore, armure déjà comptée.
func part_recue() -> float:
	var part: float = _valeur("armure", 1.0) * ultimes.facteur_recus()
	return part * float(_charge["facteur_recus"]) if en_charge() else part


## La bulle du magicien arrête tout.
func protege() -> bool:
	return _bulle > 0.0


func en_charge() -> bool:
	return not _charge.is_empty()


## La capacité « charge » en cours, {} sinon.
func capacite_de_charge() -> Dictionary:
	return _charge


func ultime_en_cours() -> String:
	return ultimes.en_cours() if ultimes != null else ""


## Mort, changement de tenue, carte quittée : plus rien ne reste en l'air.
func tout_arreter() -> void:
	finir_la_charge()
	_baisser_la_bulle()
	encaisse.finir()
	ultimes.arreter()
	_vider_la_jauge()


# --- Viser -------------------------------------------------------------------

## Là où regarde la caméra, à plat ; vers l'ennemi désigné s'il est tout près.
func direction_de_coup(portee := 0.0) -> Vector3:
	var designe: Node3D = _combat._cible_du_clic()
	if designe != null and portee > 0.0 and _combat._a_portee(designe, portee + 1.0, 4.0):
		var vers := designe.global_position - _joueur.global_position
		vers.y = 0.0
		if vers.length() > 0.1:
			return vers.normalized()
	var camera := get_viewport().get_camera_3d()
	if camera != null:
		var avant := -camera.global_basis.z
		avant.y = 0.0
		if avant.length() > 0.05:
			return avant.normalized()
	return _joueur.devant()


# Là où le héros court ; sinon devant lui.
func _direction_de_course() -> Vector3:
	var demandee: Vector3 = _joueur.direction_demandee()
	return demandee if demandee != Vector3.ZERO else _joueur.devant()


## Tous ceux qu'un coup de zone peut toucher. Une créature neutre ne se frappe
## que si on l'a désignée : un moulinet ne réveille pas le dragon.
func ennemis_atteignables() -> Array:
	var designe: Node3D = _combat._cible_du_clic()
	return get_tree().get_nodes_in_group("ennemis").filter(func(e: Node) -> bool:
		return e.est_vivant() and not Coulisses.y_est(e) \
			and not (e.has_method("hors_d_atteinte") and e.hors_d_atteinte()) \
			and (e == designe or not (e.has_method("est_neutre") and e.est_neutre())))


## Ceux qui sont dans l'éventail. Un gros corps compte dès que son bord y est.
func ennemis_devant(direction: Vector3, portee: float, demi_angle: float, hauteur: float) -> Array:
	return ennemis_atteignables().filter(func(e: Node3D) -> bool:
		if not _combat._a_portee(e, portee, hauteur):
			return false
		var vers := e.global_position - _joueur.global_position
		vers.y = 0.0
		if vers.length() < 0.6:
			return true
		var marge := atan2(maxf(_combat._epaisseur(e), 0.4), vers.length())
		return vers.normalized().angle_to(direction) <= deg_to_rad(demi_angle) + marge)


# --- Coup simple et coup brutal -----------------------------------------------

func _frapper_en_eventail(capacite: Dictionary) -> void:
	var direction := direction_de_coup(capacite["portee"])
	_combat.regarder(direction)
	var brutal := capacite.has("etourdit_s")
	var touches := ennemis_devant(direction, capacite["portee"], capacite["demi_angle"], capacite["hauteur_max"])
	var force := degats(int(capacite["degats"]), capacite)
	for ennemi: Node3D in touches:
		_toucher(ennemi, capacite, force, _depuis_le_heros(ennemi, direction))
	if brutal:
		EffetsDanger.poussiere_ronde(_joueur, 0.8, float(capacite["portee"]), 1.2)
	elif not touches.is_empty():
		_combat._charges += 1
		if _style == "guerrier":
			_remplir(float(Styles.reglages()["jauge"]["par_coup"]) * touches.size())


func _depuis_le_heros(ennemi: Node3D, sinon: Vector3) -> Vector3:
	var vers := ennemi.global_position - _joueur.global_position
	vers.y = 0.0
	return vers.normalized() if vers.length() > 0.2 else sinon


func _toucher(ennemi: Node3D, capacite: Dictionary, force: int, direction: Vector3) -> void:
	get_node("/root/Debug").annoncer_coup(capacite["id"])
	ennemi.subir_degats(roundi(force * Styles.facteur_contre(_donnees, ennemi)))
	if ennemi.has_method("repousser") and ennemi.est_vivant():
		ennemi.repousser(direction, capacite["recul"])
		ennemi.etourdir(capacite.get("etourdit_s", 0.0))


func _lancer_la_hache(capacite: Dictionary) -> void:
	var direction := direction_de_coup()
	_combat.regarder(direction)
	var hache := HacheVolante.new()
	hache.direction = direction
	hache.distance = capacite["distance"]
	hache.vitesse = capacite["vitesse_projectile"]
	hache.rayon = capacite["rayon"]
	hache.degats = degats(int(capacite["degats"]), capacite)
	hache.sort = capacite["id"]
	hache.chemin_modele = capacite["modele"]
	hache.heros = _joueur
	hache.ennemis = ennemis_atteignables
	hache.position = _joueur.global_position + HAUTEUR
	_joueur.get_parent().add_child(hache)


# --- La charge ----------------------------------------------------------------

func _charger(capacite: Dictionary) -> void:
	_charge = capacite
	_charge_direction = _direction_de_course()
	_charge_ici = _joueur.global_position
	_charge_fait = 0.0
	_charge_touches = {}
	_combat._dash_restant = float(capacite["duree"])
	_combat._dash_vitesse = _charge_direction * float(capacite["distance"]) / float(capacite["duree"])
	_combat.regarder(_charge_direction)
	# Elle passe à travers la foule, mais s'écrase sur ce que rien n'ébranle.
	for ennemi in get_tree().get_nodes_in_group("ennemis"):
		if ennemi is PhysicsBody3D and ennemi.has_method("repoussable") and ennemi.repoussable():
			_joueur.add_collision_exception_with(ennemi)
			_charge_traverses.append(ennemi)


func _avancer_la_charge(delta: float) -> void:
	var ici := _joueur.global_position
	var pas := Vector2(ici.x - _charge_ici.x, ici.z - _charge_ici.z).length()
	_charge_ici = ici
	_charge_fait += pas
	var arretee := false
	var force := degats(int(_charge["degats"]), _charge)
	for ennemi: Node3D in ennemis_atteignables():
		if _charge_touches.has(ennemi.get_instance_id()) or not _combat._a_portee(ennemi, _charge["rayon"], 2.5):
			continue
		_charge_touches[ennemi.get_instance_id()] = true
		var ecarte := (_depuis_le_heros(ennemi, _charge_direction) + _charge_direction).normalized()
		_toucher(ennemi, _charge, force, ecarte)
		if not (ennemi.has_method("repoussable") and ennemi.repoussable()):
			_combat._dash_restant = 0.0
			arretee = true
	# Une montée ralentit le héros : la charge dure alors un peu plus, pour faire sa
	# distance. Un mur, lui, l'arrête : il n'avance presque plus.
	var vitesse := float(_charge["distance"]) / float(_charge["duree"])
	var manque := float(_charge["distance"]) - _charge_fait
	if _combat._dash_restant <= 0.0 and not arretee and manque > 0.05 and pas > 0.5 * vitesse * delta:
		_combat._dash_restant = minf(manque / vitesse, delta)
	if _combat._dash_restant <= 0.0:
		finir_la_charge()


func finir_la_charge() -> void:
	if _charge.is_empty():
		return
	_charge = {}
	_combat._dash_restant = 0.0
	for ennemi in _charge_traverses:
		if is_instance_valid(ennemi):
			_joueur.remove_collision_exception_with(ennemi)
	_charge_traverses = []


# --- Téléportation ------------------------------------------------------------

func _se_teleporter(capacite: Dictionary) -> void:
	var direction := _direction_de_course()
	var depart := _joueur.global_position
	var arrivee := point_d_arrivee(direction, capacite["distance"])
	Effets.etincelle(_joueur.get_parent(), depart + HAUTEUR)
	_colonne(depart)
	_joueur.global_position = arrivee
	_joueur.velocity = Vector3.ZERO
	_joueur.reset_physics_interpolation()
	_colonne(arrivee)
	_combat.regarder(direction)


## Où mène une téléportation : pas à pas, en suivant le sol. Un mur, un arbre, un
## vide, une pente trop raide ou l'eau l'arrêtent juste avant.
func point_d_arrivee(direction: Vector3, distance: float) -> Vector3:
	var espace := _joueur.get_world_3d().direct_space_state
	var exclus: Array[RID] = [_joueur.get_rid()]
	var obstacles := (_joueur.collision_mask | Calques.OBSTACLES | Calques.FEU) & ~Calques.PERSONNAGES
	var ici := _joueur.global_position
	var dans_l_eau := ici.y < NIVEAU_EAU
	var fait := 0.0
	while fait < distance:
		var pas := minf(0.5, distance - fait)
		for hauteur in [0.5, 1.5]:
			var depuis: Vector3 = ici + Vector3.UP * hauteur
			var vue := PhysicsRayQueryParameters3D.create(depuis, depuis + direction * (pas + 0.45), obstacles, exclus)
			if not espace.intersect_ray(vue).is_empty():
				return ici
		var suivant := ici + direction * pas
		var sol := espace.intersect_ray(PhysicsRayQueryParameters3D.create(
			suivant + Vector3.UP * 1.2, suivant + Vector3.DOWN * 2.5, Calques.DECOR, exclus))
		if sol.is_empty() or sol.normal.y < 0.6 or (sol.position.y < NIVEAU_EAU and not dans_l_eau):
			return ici
		ici = Vector3(suivant.x, sol.position.y + 0.02, suivant.z)
		fait += pas
	return ici


func _colonne(point: Vector3) -> void:
	var cylindre := CylinderMesh.new()
	cylindre.top_radius = 0.6
	cylindre.bottom_radius = 0.6
	cylindre.height = 2.6
	var matiere := _lueur(Color(VIOLET, 0.6))
	cylindre.material = matiere
	var vue := MeshInstance3D.new()
	vue.name = "ColonneTeleportation"
	vue.mesh = cylindre
	vue.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	vue.position = point + Vector3.UP * 1.3
	_joueur.get_parent().add_child(vue)
	var fondu := vue.create_tween().set_parallel()
	fondu.tween_property(vue, "scale", Vector3(0.05, 1.6, 0.05), 0.35)
	fondu.tween_property(matiere, "albedo_color:a", 0.0, 0.35)
	fondu.chain().tween_callback(vue.queue_free)


static func _lueur(couleur: Color) -> StandardMaterial3D:
	var matiere := StandardMaterial3D.new()
	matiere.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	matiere.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	matiere.cull_mode = BaseMaterial3D.CULL_DISABLED
	matiere.albedo_color = couleur
	return matiere


# --- Bouclier magique ----------------------------------------------------------

func _lever_la_bulle(duree: float) -> void:
	_baisser_la_bulle()
	_bulle = duree
	_donnees.personnage.protege = true
	_traverser_le_feu()
	var sphere := SphereMesh.new()
	sphere.radius = 1.35
	sphere.height = 2.7
	sphere.material = _lueur(Color(BLEU, OPACITE_BULLE))
	_bulle_vue = MeshInstance3D.new()
	_bulle_vue.name = "BouclierMagique"
	_bulle_vue.mesh = sphere
	_bulle_vue.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_bulle_vue.position = Vector3(0.0, 1.15, 0.0)
	_joueur.add_child(_bulle_vue)


func _baisser_la_bulle() -> void:
	_bulle = 0.0
	_donnees.personnage.protege = false
	for mur in _feux_traverses:
		if is_instance_valid(mur):
			_joueur.remove_collision_exception_with(mur)
	_feux_traverses = []
	if is_instance_valid(_bulle_vue):
		_bulle_vue.queue_free()
	_bulle_vue = null


# Un mur de feu est solide (arc_de_feu.gd) : sous la bulle, on passe. La barrière de
# foudre, elle, reste un mur.
func _traverser_le_feu() -> void:
	for mur in get_tree().get_nodes_in_group("murs_de_feu"):
		if not mur in _feux_traverses:
			_joueur.add_collision_exception_with(mur)
			_feux_traverses.append(mur)


func _faire_vivre_la_bulle(delta: float) -> void:
	_bulle -= delta
	if _bulle <= 0.0:
		_baisser_la_bulle()
		return
	_traverser_le_feu()
	# Après la recharge, que CombatJoueur vient d'écrire : la case dit ce qui reste.
	_combat._signaler_case(BULLE, _bulle)
	var pale := _bulle < DERNIERS_INSTANTS_S and fmod(_bulle, CLIGNOTEMENT_S) < CLIGNOTEMENT_S / 2.0
	_bulle_vue.mesh.material.albedo_color.a = OPACITE_BULLE * (0.25 if pale else 1.0)


# La carte quittée sous la bulle : la protection ne suit pas le héros.
func _exit_tree() -> void:
	_baisser_la_bulle()


# --- Boule de feu instantanée ---------------------------------------------------

## Avec la robe, une boule de feu part sans préparation de temps en temps.
func instantanee_prete() -> bool:
	return _style == "mage" and _instantanee_dans <= 0.0


## Appelé par CombatJoueur quand une capacité est partie.
func noter_le_depart(capacite: Dictionary) -> void:
	if capacite.get("instantanee", false):
		_instantanee_dans = float(Styles.reglages()["boule_instantanee_s"])
		instantanee_change.emit(false)


# --- La jauge -----------------------------------------------------------------

func _remplir(part: float) -> void:
	if _style == "" or ultimes.en_cours() != "" or part <= 0.0 or jauge >= 1.0:
		return
	jauge = minf(jauge + part / _valeur("temps_ultime", 1.0), 1.0)
	jauge_change.emit(jauge)


## Pour essayer : /ulti.
func remplir_la_jauge() -> void:
	_remplir(1.0)


func _vider_la_jauge() -> void:
	jauge = 0.0
	jauge_change.emit(jauge)


# Le chevalier : la foule autour de lui la fait monter, plus vite si elle est dense.
func _monter_dans_la_foule(delta: float) -> void:
	if _style != "guerrier" or jauge >= 1.0 or not _combat.est_vivant():
		return
	var reglages: Dictionary = Styles.reglages()["jauge"]
	var proches := ennemis_atteignables().filter(func(e: Node3D) -> bool:
		return _combat._distance(e) <= float(reglages["rayon_m"]) \
			and absf(e.global_position.y - _joueur.global_position.y) < 4.0).size()
	if proches >= int(reglages["nombre"]):
		_remplir(float(reglages["par_ennemi_s"]) * proches * delta)


# L'elfe et le magicien : chaque point de vie retiré compte, en part de la vie de
# l'ennemi. Un squelette en vaut un peu, le dragon plusieurs jauges.
func _observer_les_ennemis() -> void:
	for ennemi in get_tree().get_nodes_in_group("ennemis"):
		_observer(ennemi)


func _sur_noeud_ajoute(noeud: Node) -> void:
	if not noeud.is_node_ready():
		noeud.ready.connect(_sur_noeud_pret.bind(noeud), CONNECT_ONE_SHOT)


# Différé : bulle_ennemis.gd rend sa blessure à un ennemi juste après l'avoir créé,
# ce n'est pas un coup.
func _sur_noeud_pret(noeud: Node) -> void:
	if noeud.is_in_group("ennemis"):
		_observer_les_ennemis.call_deferred()


func _observer(noeud: Node) -> void:
	if not noeud.is_in_group("ennemis") or _vies.has(noeud.get_instance_id()):
		return
	var id := noeud.get_instance_id()
	var personnage: Personnage = noeud.personnage
	_vies[id] = Vector2i(personnage.obtenir_pv(), personnage.obtenir_pv_max())
	personnage.pv_change.connect(_sur_pv_ennemi.bind(id, str(noeud.donnees.get("famille", ""))))
	noeud.tree_exited.connect(func() -> void: _vies.erase(id))


func _sur_pv_ennemi(pv: int, pv_max: int, id: int, famille: String) -> void:
	var avant: Vector2i = _vies.get(id, Vector2i(pv, pv_max))
	_vies[id] = Vector2i(pv, pv_max)
	# Un maximum qui change est un réglage de la vie, pas un coup.
	if pv >= avant.x or pv_max != avant.y:
		return
	# Les coups gratuits ne se voient pas à la mana : ils comptent comme un combat.
	var regeneration := _joueur.get_node_or_null("Regeneration")
	if regeneration != null:
		regeneration.signaler_combat()
	if not _style in ["elfe", "mage"]:
		return
	var reglages: Dictionary = Styles.reglages()["jauge"]
	var poids := float(reglages["par_vie"].get(famille, reglages["par_vie_defaut"]))
	_remplir(poids * (avant.x - pv) / maxf(pv_max, 1.0))


# --- Le temps qui passe ---------------------------------------------------------

func _physics_process(delta: float) -> void:
	if en_charge():
		_avancer_la_charge(delta)
	if _bulle > 0.0:
		_faire_vivre_la_bulle(delta)
	if _instantanee_dans > 0.0:
		_instantanee_dans -= delta
		if _instantanee_dans <= 0.0 and _style == "mage":
			instantanee_change.emit(true)
	_monter_dans_la_foule(delta)


func _sur_style_change() -> void:
	var nouveau := Styles.style_de(_donnees.personnage.equipement)
	if nouveau != _style:
		_style = nouveau
		tout_arreter()
	elif not Styles.set_complet(_donnees):
		encaisse.finir()
	# Sans sa cuirasse, son bouclier ou son niveau, il ne tient plus la garde. La
	# recharge part, comme à la fin d'une garde.
	if _combat.bouclier_leve() and not _combat._blocage["id"] in _donnees.personnage.sorts.obtenir_barre():
		_combat._baisser_le_bouclier()
	instantanee_change.emit(instantanee_prete() and BOULE in _donnees.personnage.sorts.obtenir_barre())


func _valeur(nom: String, base: float) -> float:
	return Styles.valeur(_donnees, nom, base)

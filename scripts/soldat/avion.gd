extends Node
## =============================================================================
## avion.gd — Le coup ultime du soldat : trente secondes à bord, au canon et à la bombe
## =============================================================================
## Enfant de soldat_du_futur.gd, réglages « avion » de soldat_du_futur.json. La route est
## dans pilotage_avion.gd, ce qu'on voit du bord dans avion_vue.gd.
##
## Le corps du héros ne quitte pas sa place : caché, intouchable, immobile. Une partie
## enregistrée ou une carte quittée le retrouvent donc au sol, là où il a appelé l'avion. Il
## n'est déplacé qu'à la toute fin, pour sauter en vol plané (vol_plane.gd), avec les règles
## de tout vol.
##
## Il vise à la souris ; la vue garde le point visé pendant que l'avion tourne. Clic gauche :
## canon. G : la bombe. Molette : zoom. 3 : sauter plus tôt.
##
## La bombe couche des arbres, fissure les murs cassables et pousse les rochers. Rien
## d'autre : une maison, un marchand, un coffre ou ce qu'on a posé n'en savent rien.

signal embarque
signal debarque

const Calques := preload("res://scripts/calques.gd")
const Controles := preload("res://scripts/controles_ennemi.gd")
const Coulisses := preload("res://scripts/coulisses.gd")
const Explosion := preload("res://scripts/explosion.gd")
const MurCassable := preload("res://scripts/mur_cassable.gd")
const Arbres := preload("res://scripts/arbres.gd")
const Projectile := preload("res://scripts/projectile.gd")
const Pilotage := preload("res://scripts/soldat/pilotage_avion.gd")
const AvionVue := preload("res://scripts/soldat/avion_vue.gd")
## La terre soulevée et la fumée d'une météorite, faites pour un rayon de 4 m.
const Poussiere := preload("res://scripts/poussiere_de_pierre.gd")
const CHOC := preload("res://scenes/effets/meteorite_choc.tscn")
const FUMEE := preload("res://scenes/effets/meteorite_fumee.tscn")
const RAYON_DES_SCENES := 4.0
const CANON := "canon_avion"
const BOMBE := "bombe_avion"
const CIEL_M := 300.0
const LOIN := 700.0

var fiche: Dictionary
var en_vol := false
var reste := 0.0        ## secondes à bord
var attente := 0.0      ## avant de pouvoir le rappeler
var vie := 0.0
var bombes := 0
var avant_obus := 0.0
var champ := 55.0

var _soldat: Node
var _joueur: CharacterBody3D
var _combat: Node
var _carte: Node
var _rig: Node3D
var _pilote: Pilotage
var _vue: Node3D
var _appuie := false
var _avant := {}
var _chutes: Array = []      # obus et bombe en route : {"dans", "point", "bombe"}
var _avant_riposte := 0.0
var _bilan := {}


func _init(soldat: Node) -> void:
	name = "Avion"
	_soldat = soldat


func _ready() -> void:
	fiche = _soldat.reglages["avion"]
	_joueur = _soldat._joueur
	_combat = _soldat._combat
	_carte = _soldat._carte
	_rig = _soldat._rig
	_vue = AvionVue.new(self)
	_soldat.vue.add_child(_vue)


## Pourquoi il ne peut pas venir, "" s'il le peut. Rien n'est dépensé.
func refus() -> String:
	if attente > 0.0:
		return "L'avion revient dans %d s" % ceili(attente)
	var passage := _carte.get_node_or_null("PassageMonde")
	if passage != null and passage.ailleurs():
		return "Aucun avion ne vient dans ce monde"
	var tete := _joueur.global_position + Vector3.UP * 1.9
	var toit := PhysicsRayQueryParameters3D.create(tete, tete + Vector3.UP * CIEL_M, Calques.DECOR, [_joueur.get_rid()])
	return "" if _espace().intersect_ray(toit).is_empty() else "Il faut le ciel au-dessus de toi"


func appeler() -> bool:
	var pourquoi := refus()
	if pourquoi != "":
		_soldat._dire(pourquoi)
		return false
	en_vol = true
	reste = fiche["duree_s"]
	attente = fiche["attente_s"]
	vie = fiche["riposte"]["vie"]
	bombes = int(fiche["bombe"]["nombre"])
	champ = fiche["vue"]["champ"]
	avant_obus = 0.3
	_avant_riposte = 2.0
	_appuie = false
	_chutes.clear()
	_bilan = {}
	_pilote = Pilotage.new(fiche, _joueur.global_position, _espace())
	_combat.interrompre()
	_avant = {"intouchable": _combat.intouchable, "visible": _joueur.knight.visible,
		"bas": _rig.pitch_min_deg, "haut": _rig.pitch_max_deg}
	_combat.intouchable = true
	_joueur.velocity = Vector3.ZERO
	_joueur.set_physics_process(false)
	_joueur.knight.visible = false
	_rig.pitch_min_deg = fiche["vue"]["regard_bas"]
	_rig.pitch_max_deg = fiche["vue"]["regard_haut"]
	_rig.a_d_prises = true  # à bord, elles changent la route
	_regarder(_pilote.centre)
	add_to_group("essai_en_cours")  # /stop et F1 savent l'arrêter
	_soldat._noter("avion : à bord depuis %s, pilotage %s" % [get_node("/root/Debug").lieu(_joueur.global_position), fiche["pilotage"]])
	_soldat._son("soldat_avion_arrive")
	embarque.emit()
	return true


# Tourné vers [param point], dans les bornes du regard.
func _regarder(point: Vector3) -> void:
	var vers := point - _pilote.place
	_rig.rotation.y = atan2(-vers.x, -vers.z)
	_rig.pitch_pivot.rotation.x = clampf(atan2(vers.y, Vector2(vers.x, vers.z).length()),
		deg_to_rad(_rig.pitch_min_deg), deg_to_rad(_rig.pitch_max_deg))


func _regard() -> Basis:
	return Basis.from_euler(Vector3(_rig.pitch_pivot.rotation.x, _rig.rotation.y, 0.0))


## Appelée à chaque image par soldat_du_futur.gd, à la place de la vue à pied.
func mener(delta: float) -> void:
	# Le point visé, à la hauteur du combat, reste au milieu de l'écran pendant qu'il tourne.
	var vers := -_regard().z
	var loin := minf((_pilote.centre.y - _pilote.place.y) / minf(vers.y, -0.02), LOIN)
	var au_sol := _pilote.place + vers * loin
	_pilote.avancer(delta)
	_regarder(au_sol)
	var vue: Camera3D = _soldat.vue
	vue.fov = move_toward(vue.fov, champ, 160.0 * delta)
	vue.global_transform = Transform3D(_regard(), _pilote.place)


func _physics_process(delta: float) -> void:
	attente = maxf(attente - delta, 0.0)
	if not en_vol:
		return
	reste -= delta
	avant_obus = maxf(avant_obus - delta, 0.0)
	if _appuie and avant_obus <= 0.0:
		_tirer(false)
	for chute: Dictionary in _chutes.duplicate():
		chute["dans"] -= delta
		if chute["dans"] <= 0.0:
			_chutes.erase(chute)
			_eclater(chute["point"], chute["bombe"])
	_riposter(delta)
	if vie <= 0.0:
		_soldat._dire("Avion touché : tu sautes")
		debarquer("abattu")
	elif reste <= 0.0:
		debarquer("temps écoulé")


## La souris et les touches, tant qu'il est à bord. Vrai : l'évènement est pour lui.
## [param a_la_vue] : aucune fenêtre n'est ouverte.
func evenement(quoi: InputEvent, a_la_vue: bool) -> bool:
	var clic := quoi as InputEventMouseButton
	if clic != null:
		if clic.pressed and not a_la_vue:
			return false
		if clic.button_index == MOUSE_BUTTON_LEFT:
			_appuie = clic.pressed
		elif clic.pressed and clic.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			var pas: float = fiche["vue"]["pas"]
			champ = clampf(champ * (pas if clic.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / pas),
				fiche["vue"]["champ_min"], fiche["vue"]["champ"])
		return clic.pressed
	var touche := quoi as InputEventKey
	if touche == null or not touche.pressed or touche.echo or not a_la_vue or touche.alt_pressed or touche.ctrl_pressed:
		return false
	match touche.physical_keycode:
		KEY_G, KEY_2:
			larguer()
		KEY_3:
			debarquer("il saute")
		KEY_1, KEY_4, KEY_5, KEY_6, KEY_R, KEY_C, KEY_T, KEY_F:
			pass  # rien à bord, et aucun sort
		_:
			return false
	return true


func relacher() -> void:
	_appuie = false


# --- Ce qui tombe ------------------------------------------------------------------------

## Où il est, pour ce qui part de lui à l'écran.
func place() -> Vector3:
	return _pilote.place


## Ce que touche le milieu de l'écran.
func point_vise() -> Vector3:
	var fin := _pilote.place - _regard().z * LOIN
	var coup := _espace().intersect_ray(PhysicsRayQueryParameters3D.create(_pilote.place, fin,
		Calques.OBSTACLES | Calques.PERSONNAGES, [_joueur.get_rid()]))
	return coup["position"] if not coup.is_empty() else fin


func larguer() -> void:
	if bombes <= 0:
		_soldat._dire("Plus de bombe")
		return
	bombes -= 1
	_tirer(true)


func _tirer(bombe: bool) -> void:
	var point := point_vise()
	var duree: float = fiche["bombe"]["chute_s"] if bombe else _pilote.place.distance_to(point) / float(fiche["canon"]["vitesse"])
	if not bombe:
		avant_obus = fiche["canon"]["entre_s"]
	_chutes.append({"dans": duree, "point": point, "bombe": bombe})
	_vue.envoyer(_pilote.place, point, duree, bombe)
	_soldat._son("soldat_avion_bombe" if bombe else "soldat_avion_canon")
	_compter("bombe" if bombe else "obus")


func _eclater(point: Vector3, bombe: bool) -> void:
	var arme: Dictionary = fiche["bombe" if bombe else "canon"]
	var sort := BOMBE if bombe else CANON
	get_node("/root/Debug").annoncer_coup(sort)
	var blesses := Explosion.declencher(_carte, point + Vector3.UP * 0.4, arme["rayon_m"],
		roundi(_soldat.attaque() * float(arme["part_de_l_attaque"])), "ennemis", null, _soldat.FEU)
	for blesse: Array in blesses:
		_combat.coup_porte.emit(blesse[0], blesse[2])
		_compter("degats", blesse[2])
		if is_instance_valid(blesse[0]) and blesse[0].est_vivant():
			Controles.appliquer(blesse[0], arme["effet"], blesse[0].global_position - point)
	if not blesses.is_empty():
		Projectile.journaliser(get_tree(), sort, null, blesses.map(func(b: Array) -> Array: return [b[0], b[2], b[1]]))
	_soldat._son("soldat_avion_bombe_impact" if bombe else "soldat_avion_obus_impact", point)
	if bombe:
		_soulever_la_terre(point, arme["rayon_m"])
		_casser_autour(point)


# La terre projetée, puis une fumée qui reste au-dessus du trou.
func _soulever_la_terre(point: Vector3, rayon: float) -> void:
	var trou := Node3D.new()
	trou.name = "TrouDeBombe"
	_carte.add_child(trou)
	trou.global_position = point
	trou.reset_physics_interpolation()
	var choc: Node3D = CHOC.instantiate()
	choc.get_node("Pierres").free()  # la météorite taille les siennes elle-même
	var fumee: CPUParticles3D = FUMEE.instantiate()
	Poussiere.au_lieu_des_taches([choc.get_node("Anneau"), choc.get_node("Colonne"), choc.get_node("Terre")])
	Poussiere.au_lieu_des_taches([fumee], Color(0.45, 0.42, 0.4))
	for effet: Node3D in [choc, fumee]:
		effet.scale = Vector3.ONE * rayon / RAYON_DES_SCENES
		trou.add_child(effet)
	for gerbe: CPUParticles3D in choc.find_children("*", "CPUParticles3D"):
		gerbe.emitting = true
	var eclair: OmniLight3D = choc.get_node("Eclair")
	eclair.create_tween().tween_property(eclair, "light_energy", 0.0, 1.0)
	var fin := trou.create_tween()
	fin.tween_callback(fumee.set_emitting.bind(false)).set_delay(fiche["bombe"]["fumee_s"])
	fin.tween_callback(trou.queue_free).set_delay(fumee.lifetime + 0.2)


# Seulement ce qui se casse ou se pousse déjà dans le jeu, et rien d'autre.
func _casser_autour(point: Vector3) -> void:
	var casse: Dictionary = fiche["bombe"]["casse"]
	var boule := SphereShape3D.new()
	boule.radius = casse["rayon_m"]
	var requete := PhysicsShapeQueryParameters3D.new()
	requete.shape = boule
	requete.transform.origin = point
	requete.collision_mask = Calques.OBSTACLES
	requete.exclude = [_joueur.get_rid()]
	var arbres := 0
	var murs := {}
	for touche: Dictionary in _espace().intersect_shape(requete, 64):
		var corps: Node3D = touche["collider"]
		var sens := (corps.global_position - point) * Vector3(1.0, 0.0, 1.0)
		if corps is StaticBody3D and Arbres.est_un_arbre(corps):
			if arbres < int(casse["arbres_max"]) and _coucher(corps, sens):
				arbres += 1
			continue
		var mur := MurCassable.de(corps)
		if mur != null and not murs.has(mur):  # un pan a plusieurs formes : un seul choc
			murs[mur] = true
			mur.encaisser(int(casse["coups_au_mur"]), point, sens.normalized())
	for rocher: Node3D in get_tree().get_nodes_in_group("rochers_roulants"):
		if rocher.global_position.distance_to(point) <= float(casse["rayon_m"]) + 2.0:
			rocher.lancer((rocher.global_position - point) * Vector3(1.0, 0.0, 1.0), casse["vitesse_du_rocher"])
	_soldat._noter("bombe : %d arbres couchés, %d murs touchés" % [arbres, murs.size()])


func _coucher(arbre: StaticBody3D, sens: Vector3) -> bool:
	for metier in get_tree().get_nodes_in_group("metiers"):
		if metier.systeme == "bois":
			return metier.renverser(arbre, sens if sens.length() > 0.1 else Vector3.FORWARD)
	return false


# --- Ceux qui tirent en l'air --------------------------------------------------------------

func _riposter(delta: float) -> void:
	_avant_riposte -= delta
	if _avant_riposte > 0.0:
		return
	var regle: Dictionary = fiche["riposte"]
	_avant_riposte = regle["entre_tirs_s"]
	var portee: float = regle["portee_m"]
	var tireurs := get_tree().get_nodes_in_group("ennemis").filter(func(e: Node) -> bool:
		return e.est_vivant() and not Coulisses.y_est(e) and e.get("attaque") is Dictionary and not e.attaque.is_empty() \
			and e.global_position.distance_to(_pilote.place) <= portee)
	if tireurs.is_empty():
		return
	var tireur: Node3D = tireurs.pick_random()
	_vue.riposte(tireur.global_position + Vector3.UP * 1.4, _pilote.place)
	if randf() < float(regle["chance"]):
		vie -= float(regle["par_tir"])
		_soldat._son("soldat_avion_touche")
		_compter("touche")


# --- Redescendre ---------------------------------------------------------------------------

## Il saute de l'avion et finit en vol plané : il choisit où se poser.
func debarquer(raison: String) -> void:
	if not en_vol:
		return
	var saut := _point_de_saut()
	_finir(raison)
	_joueur.global_position = saut
	_joueur.reset_physics_interpolation()
	_joueur.get_node("VolPlane").decoller({"hauteur_saut": 1.0}, false, "avion")


## /stop, F1, une commande qui emmène ailleurs : au sol, là où il l'avait appelé.
func arreter(_pourquoi := "") -> void:
	couper("arrêté")


## Sans saut : le corps n'a jamais bougé.
func couper(raison: String) -> void:
	if en_vol:
		_finir(raison)


# Jamais loin du combat : l'avion peut passer au-dessus de la limite du monde, pas le héros.
func _point_de_saut() -> Vector3:
	var ecart := _pilote.place - _pilote.centre
	var a_plat := Vector3(ecart.x, 0.0, ecart.z).limit_length(fiche["retour_max_m"])
	var haut := _pilote.centre + Vector3.UP * (ecart.y - 6.0)
	var rayon := PhysicsRayQueryParameters3D.create(haut, haut + a_plat, Calques.DECOR | Calques.DOME, [_joueur.get_rid()])
	return haut + a_plat if _espace().intersect_ray(rayon).is_empty() else haut


func _finir(raison: String) -> void:
	en_vol = false
	remove_from_group("essai_en_cours")
	_appuie = false
	_chutes.clear()
	_combat.intouchable = _avant["intouchable"]
	_joueur.knight.visible = _avant["visible"]
	_joueur.set_physics_process(true)
	_rig.pitch_min_deg = _avant["bas"]
	_rig.pitch_max_deg = _avant["haut"]
	_rig.a_d_prises = false
	_rig.tourner(0.0, 0.0, false)
	_rig.aligner_le_heros()
	_soldat._noter("avion : fini (%s) après %.0f s, %d obus, %d bombe, %d dégâts, touché %d fois" % [raison, float(fiche["duree_s"]) - reste,
		_bilan.get("obus", 0), _bilan.get("bombe", 0), _bilan.get("degats", 0), _bilan.get("touche", 0)])
	debarque.emit()


func _espace() -> PhysicsDirectSpaceState3D:
	return _joueur.get_world_3d().direct_space_state


func _compter(quoi: String, combien := 1) -> void:
	_bilan[quoi] = int(_bilan.get(quoi, 0)) + combien

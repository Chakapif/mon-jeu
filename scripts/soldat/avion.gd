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
## On le voit de derrière. La souris déplace le rond de visée, et l'avion s'incline et vire de
## lui-même pour y amener son nez. A et D le font rouler, et il vire autant qu'il est couché ;
## Q et E poussent le nez à plat pour ajuster un tir ; W et S règlent les gaz, qui restent où
## on les laisse. Le canon tire dans l'axe du nez, la bombe part avec la vitesse de l'avion.
## Clic gauche : canon. G : la bombe. Molette : zoom. 3 : sauter plus tôt. /avion : à bord tout
## de suite (commande cachée) ; /avion <nom> change d'avion (« modele.avions »).
##
## Un avion qui décolle à la verticale (« vertical ») se pose à côté du soldat, train sorti, et
## monte de « decollage.hauteur_m » en « decollage.duree_s » ; le train rentre en route, la
## tuyère revient à l'horizontale et il part. Sans place pour lui, ou sans modèle encore lu, il
## arrive en vol, de derrière le soldat.
##
## Toucher le sol, une montagne, un mur, un arbre ou l'eau, c'est s'écraser : l'avion est
## détruit et le pilote meurt (« ecrasement.tue », sinon une part de sa vie). L'épave ne blesse
## personne.
##
## La bombe couche des arbres, fissure les murs cassables et pousse les rochers. Rien
## d'autre : une maison, un marchand, un coffre ou ce qu'on a posé n'en savent rien.

signal embarque
signal debarque

const Calques := preload("res://scripts/calques.gd")
const Commandes := preload("res://scripts/commandes_terminal.gd")
const Controles := preload("res://scripts/controles_ennemi.gd")
const Coulisses := preload("res://scripts/coulisses.gd")
const Explosion := preload("res://scripts/explosion.gd")
const MurCassable := preload("res://scripts/mur_cassable.gd")
const Arbres := preload("res://scripts/arbres.gd")
const Projectile := preload("res://scripts/projectile.gd")
const Pilotage := preload("res://scripts/soldat/pilotage_avion.gd")
const AvionVue := preload("res://scripts/soldat/avion_vue.gd")
const VolCombatVif := preload("res://scripts/vol_combat_vif.gd")
const Effets := preload("res://scripts/effets_sorts.gd")
const TrouDeBombe := preload("res://scripts/soldat/trou_de_bombe.gd")
const CANON := "canon_avion"
const BOMBE := "bombe_avion"
const CIEL_M := 300.0
const LOIN := 700.0
const COMMANDE := "avion"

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
var _vif: Node               # les règles de vitesse du planeur, aux chiffres de l'avion
var _vue: Node3D
var _appuie := false
var _avant := {}
var _chutes: Array = []      # obus et bombe en route : {"dans", "point", "bombe"}
var _impact: Array = []      # où tomberait la bombe : [point, durée]
var _avant_riposte := 0.0
var _bilan := {}
var _avant_note := 0.0       # avant la prochaine ligne « gaz et hauteur » au journal
var _rafale := 0             # obus de la rafale en cours, écrits quand elle finit
var _decollage := 0.0        # secondes de montée verticale qui restent ; 0 : il vole
var _sol := Vector3.ZERO     # d'où il décolle
var _train_rentre := false


func _init(soldat: Node) -> void:
	name = "Avion"
	_soldat = soldat


func _ready() -> void:
	fiche = _soldat.reglages["avion"]
	_joueur = _soldat._joueur
	_combat = _soldat._combat
	_carte = _soldat._carte
	_rig = _soldat._rig
	var calque := CanvasLayer.new()
	add_child(calque)
	_vif = VolCombatVif.new()
	add_child(_vif)
	_vif.installer(_joueur, calque, fiche["vol"]["vif"])
	_vue = AvionVue.new(self)
	_soldat.vue.add_child(_vue)
	Commandes.ajouter(COMMANDE, "aux commandes de l'avion, tout de suite", _commande)


func _exit_tree() -> void:
	if Commandes.existe(COMMANDE) and Commandes._table[COMMANDE]["fonction"] == _commande:
		Commandes.oublier(COMMANDE)  # pas celle de la carte qui la remplace


# /avion : le soldat s'il ne l'est pas, l'attente oubliée, et à bord dès que le fusil est levé.
func _commande(mots: PackedStringArray) -> String:
	_soldat._noter("avion : commande /avion %s" % " ".join(mots))
	if not mots.is_empty():
		var id := mots[0].to_lower()
		if not fiche["modele"]["avions"].has(id):
			return "Avions : %s" % ", ".join(PackedStringArray(fiche["modele"]["avions"].keys()))
		fiche["modele"]["actuel"] = id
		_vue.choisir(id)
		_soldat._noter("avion : au prochain vol, %s" % id)
		if en_vol:
			couper("changement d'avion")
			attente = 0.0
			_monter_des_que_pret()
			return "Au prochain vol : %s." % id
	if en_vol:
		return "Tu es déjà à bord."
	var facons := _carte.get_node_or_null("FaconsDeJouer")
	if facons != null and facons.en_cours != "soldat":
		var pas_soldat: String = facons.prendre("soldat")
		if pas_soldat != "":
			return pas_soldat
	attente = 0.0
	var pourquoi := refus()
	if pourquoi != "":
		_soldat._noter("avion : /avion refusée (%s)" % pourquoi)
		return pourquoi
	_monter_des_que_pret()
	return "Aux commandes."


func _monter_des_que_pret() -> void:
	for i in 600:  # le fusil levé, et le modèle lu s'il est en route
		if _soldat.en_main and _vue.modele_pret() or not is_inside_tree():
			break
		await get_tree().process_frame
	if not en_vol and is_inside_tree() and _soldat.en_main:
		appeler()
	elif not en_vol:
		_soldat._noter("avion : /avion sans effet, le fusil n'est pas levé")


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
	_avant_note = 0.0
	_rafale = 0
	_appuie = false
	_chutes.clear()
	_bilan = {}
	_vif.commencer(fiche["vol"])
	_pilote = Pilotage.new(fiche["vol"], _vif, _joueur.global_position, _joueur.devant(),
		_joueur.get_node("VolPlane")._niveau_de_l_eau(), _exclus(), _espace())
	_vue.monter_le_modele()
	_decollage = 0.0
	_train_rentre = true
	var a_cote := _place_pour_decoller()
	_combat.interrompre()
	_avant = {"intouchable": _combat.intouchable, "visible": _joueur.knight.visible,
		"bas": _rig.pitch_min_deg, "haut": _rig.pitch_max_deg}
	_combat.intouchable = true
	_rig.a_d_prises = true
	_joueur.velocity = Vector3.ZERO
	_joueur.set_physics_process(false)
	_joueur.knight.visible = false
	_rig.pitch_min_deg = fiche["vue"]["regard_bas"]
	_rig.pitch_max_deg = fiche["vue"]["regard_haut"]
	if a_cote != Vector3.INF:
		_poser_pour_decoller(a_cote)
	else:
		_vue.en_vol()
		_regarder(_pilote.centre)
	add_to_group("essai_en_cours")  # /stop et F1 savent l'arrêter
	_soldat._noter("avion : à bord depuis %s, %s %s en %s à %.0f m" % [_debug().lieu(_joueur.global_position), _vue.nom(),
		"décolle à la verticale" if _decollage > 0.0 else "arrive", _debug().lieu(_pilote.place), _pilote.place.y - _pilote.centre.y])
	_soldat._son("soldat_avion_arrive")
	embarque.emit()
	return true


# Un sol libre à côté du soldat, et le ciel au-dessus : Vector3.INF s'il n'y en a pas.
func _place_pour_decoller() -> Vector3:
	if not _vue.vertical():
		return Vector3.INF
	var regle: Dictionary = fiche["decollage"]
	var cote := _joueur.devant().cross(Vector3.UP).normalized()
	var ici := _joueur.global_position + cote * float(regle["ecart_m"])
	var sol := _espace().intersect_ray(PhysicsRayQueryParameters3D.create(ici + Vector3.UP * 12.0, ici + Vector3.DOWN * 20.0,
		Calques.DECOR, _exclus()))
	if sol.is_empty() or sol["normal"].y < 0.85:
		return Vector3.INF
	var bas: Vector3 = sol["position"]
	for ecart: Vector3 in [Vector3.ZERO, cote * 6.0, -cote * 6.0]:  # le corps et les ailes
		var ciel := _espace().intersect_ray(PhysicsRayQueryParameters3D.create(bas + ecart + Vector3.UP * 1.5,
			bas + ecart + Vector3.UP * (float(regle["hauteur_m"]) + 10.0), Calques.OBSTACLES, _exclus()))
		if not ciel.is_empty():
			return Vector3.INF
	return bas


func _poser_pour_decoller(bas: Vector3) -> void:
	var devant := _joueur.devant()
	_pilote.place = bas + Vector3.UP * _vue.hauteur_des_roues()
	_pilote.cap = atan2(-devant.x, -devant.z)
	_pilote.tangage = 0.0
	_pilote.roulis = 0.0
	_pilote.allure = 0.0
	_sol = _pilote.place
	_decollage = fiche["decollage"]["duree_s"]
	_train_rentre = false
	_vue.decoller()
	_regarder(_pilote.place + Vector3(devant.x, 0.0, devant.z).normalized() * 200.0)


# La montée verticale : il prend de la hauteur, puis de la vitesse, le nez vers le regard.
func _monter(delta: float) -> Dictionary:
	var regle: Dictionary = fiche["decollage"]
	_decollage = maxf(_decollage - delta, 0.0)
	var part := 1.0 - _decollage / float(regle["duree_s"])
	_pilote.cap = rotate_toward(_pilote.cap, _rig.rotation.y, deg_to_rad(regle["virage_deg_s"]) * delta)
	var avance := float(fiche["vol"]["vitesse_combat"]) * smoothstep(float(regle["part_avant_d_avancer"]), 1.0, part)
	var monte := _sol.y + float(regle["hauteur_m"]) * smoothstep(0.0, float(regle["part_avant_d_avancer"]) + 0.2, part)
	var a_plat := Vector3(-sin(_pilote.cap), 0.0, -cos(_pilote.cap))
	var heurt := _pilote.deplacer(a_plat * avance * delta + Vector3.UP * (monte - _pilote.place.y), _espace())
	_pilote.allure = maxf(avance, 0.0)
	if not _train_rentre and part >= float(regle["part_train"]):
		_train_rentre = true
		_vue.rentrer_le_train()
		_vue.passer_en_vol()
		_soldat._noter("avion : train rentré à %.0f m, la tuyère revient à l'horizontale" % (_pilote.place.y - _sol.y))
	if _decollage <= 0.0:
		_vif.allure = float(fiche["vol"]["vitesse_combat"])
		_pilote.allure = _vif.allure
		_soldat._noter("avion : décollage fini, %.0f m au-dessus du sol, en %s" % [hauteur(), _debug().lieu(_pilote.place)])
	return heurt


## Vrai tant qu'il monte à la verticale.
func decolle() -> bool:
	return en_vol and _decollage > 0.0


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
	var aide := _touches_de_vol()
	var vol: Dictionary = fiche["vol"]
	_rig.sensibilite = float(_soldat._avant["sensibilite"]) * _soldat.vue.fov / float(_soldat.reglages["vue"]["champ"])
	# Q et E poussent le rond de visée : lâchées, l'avion garde le cap qu'il a pris.
	_rig.rotation.y += deg_to_rad(aide.y * float(vol["pied_deg_s"])) * delta
	# Le regard mène le nez, sans jamais partir derrière lui.
	var large := deg_to_rad(fiche["vue"]["regard_large"])
	_rig.rotation.y = _pilote.cap + clampf(angle_difference(_pilote.cap, _rig.rotation.y), -large, large)
	_vif.passer(delta)
	var cap_avant := _pilote.cap
	var heurt := _monter(delta) if _decollage > 0.0 else _pilote.avancer(delta, Vector2(_rig.pitch_pivot.rotation.x, _rig.rotation.y), aide, _espace())
	if not heurt.is_empty():
		_s_ecraser(heurt)
		return
	if aide.x != 0.0:  # au roulis, le rond suit le virage : lâché, il garde ce cap
		_rig.rotation.y += angle_difference(cap_avant, _pilote.cap)
	_impact = _pilote.chute_de_la_bombe(_joueur.gravite, _espace()) if bombes > 0 else []
	_placer_la_vue(delta)
	_avant_note -= delta
	if _avant_note <= 0.0:
		_avant_note = fiche["journal_s"]
		_soldat._noter("avion : gaz %d %%, %d km/h, %.0f m au-dessus du sol, cap %d°, en %s" % [roundi(_pilote.gaz * 100.0),
			roundi(_pilote.allure * 3.6), hauteur(), roundi(fposmod(rad_to_deg(-_pilote.cap), 360.0)), _debug().lieu(_pilote.place)])


# Ce que les gouvernes montrent : x le nez à monter, y le roulis en cours, z le pied.
var _roulis_vu := 0.0
func _commande_des_gouvernes(delta: float) -> Vector3:
	var vol: Dictionary = fiche["vol"]
	var roule := angle_difference(_roulis_vu, _pilote.roulis) / maxf(delta * deg_to_rad(vol["roulis_deg_s"]), 0.0001)
	_roulis_vu = _pilote.roulis
	var pique := angle_difference(_pilote.tangage, _rig.pitch_pivot.rotation.x) / 0.35
	return Vector3(clampf(pique, -1.0, 1.0), clampf(roule, -1.0, 1.0), _touches_de_vol().y)


# Derrière lui et un peu au-dessus, tournée vers le rond de visée ; jamais dans la terre.
func _placer_la_vue(delta: float) -> void:
	var vue: Camera3D = _soldat.vue
	vue.fov = move_toward(vue.fov, champ, 160.0 * delta)
	var regard := _regard()
	var place := _pilote.place
	var voulue := place + regard.z * float(fiche["vue"]["derriere_m"]) + Vector3.UP * float(fiche["vue"]["dessus_m"])
	var mur := _espace().intersect_ray(PhysicsRayQueryParameters3D.create(place, voulue, Calques.DECOR, _exclus()))
	if not mur.is_empty():
		voulue = mur["position"] + (place - voulue).normalized() * 0.6
	var vise := place - regard.z * 400.0
	vue.global_transform = Transform3D(Basis.looking_at(vise - voulue), voulue)
	_vue.placer_l_appareil(Transform3D(_pilote.base(), place), _commande_des_gouvernes(delta), clampf((1.0 - _pilote.gaz) / 0.3, 0.0, 1.0))


# x : A et D, le virage serré ; y : Q et E, le nez à plat. Positif à gauche.
func _touches_de_vol() -> Vector2:
	if not _soldat._souris_a_la_vue():
		return Vector2.ZERO
	return Vector2(Input.get_axis("pivoter_droite", "pivoter_gauche"), Input.get_axis("pas_droite", "pas_gauche"))


## Les touches du bord, telles que le joueur les a réglées : une ligne, au départ.
func aide_des_touches() -> String:
	var t := func(action: String) -> String: return _vif._touche(action)
	return "Souris : diriger   ·   %s %s : gaz   ·   %s %s : rouler   ·   %s %s : ajuster   ·   Clic : canon   ·   G : bombe   ·   3 : sauter" % [
		t.call("avancer"), t.call("reculer"), t.call("pivoter_gauche"), t.call("pivoter_droite"), t.call("pas_gauche"), t.call("pas_droite")]


# L'avion est détruit, et le pilote avec lui. L'explosion ne touche personne.
func _s_ecraser(heurt: Dictionary) -> void:
	var point: Vector3 = heurt["position"]
	var cause := _cause(heurt)
	Effets.explosion(_carte, point, fiche["ecrasement"]["rayon_m"], _soldat.FEU)
	TrouDeBombe.poser(_carte, point, fiche["ecrasement"]["rayon_m"], fiche["bombe"]["trou"])
	_soldat._son("soldat_avion_ecrase", point)
	var vitesse := roundi(_pilote.allure * 3.6)
	couper("écrasé contre %s en %s, à %d km/h, gaz %d %%" % [cause, _debug().lieu(point), vitesse, roundi(_pilote.gaz * 100.0)])
	_soldat._dire("L'avion s'est écrasé contre %s" % cause)
	_debug().annoncer_attaque("avion", "avion écrasé")
	if bool(fiche["ecrasement"].get("tue", false)):
		_soldat._noter("avion : le pilote meurt dans le choc (%s)" % cause)
		_combat.tuer(true, "avion écrasé")
	else:
		_combat.stats.blesser(roundi(_combat.stats.pv_max * float(fiche["ecrasement"]["part_de_vie"])))


# Ce qu'il a heurté, en mots, pour le joueur et le journal.
func _cause(heurt: Dictionary) -> String:
	var corps: Object = heurt.get("collider")
	if corps == null:
		return "l'eau"
	if corps is StaticBody3D and Arbres.est_un_arbre(corps):
		return "un arbre"
	if MurCassable.de(corps) != null:
		return "un mur"
	if corps is Node and String((corps as Node).get_path()).contains("Terrain"):
		return "le sol" if heurt.get("normal", Vector3.UP).y > 0.8 else "une montagne"
	return "« %s »" % (corps as Node).name if corps is Node else "un obstacle"


# Lui, et les murs invisibles du bord du monde.
func _exclus() -> Array[RID]:
	var exclus: Array[RID] = [_joueur.get_rid()]
	var murs := _carte.get_node_or_null("Terrain/MursInvisibles") as CollisionObject3D
	if murs != null:
		exclus.append(murs.get_rid())
	return exclus


func _physics_process(delta: float) -> void:
	attente = maxf(attente - delta, 0.0)
	if not en_vol:
		return
	reste -= delta
	avant_obus = maxf(avant_obus - delta, 0.0)
	if _appuie and avant_obus <= 0.0:
		_tirer()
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
			if not _appuie:
				_finir_la_rafale()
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
	_finir_la_rafale()


func _finir_la_rafale() -> void:
	if _rafale > 0:
		_soldat._noter("avion : rafale de %d obus, vers %s" % [_rafale, _debug().lieu(point_vise())])
		_rafale = 0


# --- Ce qui tombe ------------------------------------------------------------------------

## Où il est, pour ce qui part de lui à l'écran.
func place() -> Vector3:
	return _pilote.place


## Vers où va le nez, et à quelle vitesse (m/s) : pour l'écran.
func nez() -> Vector3:
	return _pilote.sens()


func allure() -> float:
	return _pilote.allure


## Les mètres d'air sous lui.
func hauteur() -> float:
	return _pilote.hauteur_sur_le_sol(_espace())


## Vers où va le rond de visée : l'avion y amène son nez.
func regard() -> Vector3:
	return -_regard().z


## Où tomberait la bombe, ou null.
func point_de_la_bombe():
	return null if _impact.is_empty() else _impact[0]


## Ce que touche l'axe du canon.
func point_vise() -> Vector3:
	var fin := _pilote.place + _pilote.sens() * LOIN
	var coup := _espace().intersect_ray(PhysicsRayQueryParameters3D.create(_pilote.place, fin,
		Calques.OBSTACLES | Calques.PERSONNAGES, _exclus()))
	return coup["position"] if not coup.is_empty() else fin


func larguer() -> void:
	if bombes <= 0:
		_soldat._dire("Plus de bombe")
		return
	_impact = _pilote.chute_de_la_bombe(_joueur.gravite, _espace())
	if _impact.is_empty():
		_soldat._dire("Rien dessous")
		return
	bombes -= 1
	_soldat._noter("avion : bombe larguée de %.0f m, elle tombe en %s dans %.1f s" % [hauteur(), _debug().lieu(_impact[0]), _impact[1]])
	_envoyer(_impact[0], _impact[1], true)


func _tirer() -> void:
	avant_obus = fiche["canon"]["entre_s"]
	_rafale += 1
	var point := point_vise()
	_envoyer(point, _pilote.place.distance_to(point) / float(fiche["canon"]["vitesse"]), false)


func _envoyer(point: Vector3, duree: float, bombe: bool) -> void:
	_chutes.append({"dans": duree, "point": point, "bombe": bombe})
	_vue.envoyer(_pilote.place, point, duree, bombe, _pilote.vitesse().y)
	_soldat._son("soldat_avion_bombe" if bombe else "soldat_avion_canon")
	_compter("bombe" if bombe else "obus")


func _eclater(point: Vector3, bombe: bool) -> void:
	var arme: Dictionary = fiche["bombe" if bombe else "canon"]
	var sort := BOMBE if bombe else CANON
	_debug().annoncer_coup(sort)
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
		TrouDeBombe.poser(_carte, point, arme["rayon_m"], arme["trou"])
		_casser_autour(point)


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
		_soldat._noter("avion : touché par %s à %.0f m, l'avion a encore %.0f / %.0f" % [tireur.get("id_pnj"),
			tireur.global_position.distance_to(_pilote.place), maxf(vie, 0.0), float(regle["vie"])])
	else:
		_compter("manque")


# --- Redescendre ---------------------------------------------------------------------------

## Il saute de l'avion et finit en vol plané : il choisit où se poser.
func debarquer(raison: String) -> void:
	if not en_vol:
		return
	if _decollage > 0.0 and hauteur() < 12.0:  # encore au ras du sol : il descend, sans sauter
		couper("%s avant d'avoir décollé" % raison)
		return
	var saut := _point_de_saut()
	_finir(raison)
	_soldat._noter("avion : il saute en %s, %.0f m au-dessus d'où il l'avait appelé" % [_debug().lieu(saut), saut.y - _pilote.centre.y])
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
	_finir_la_rafale()
	en_vol = false
	if _vif.is_inside_tree():
		_vif.finir()
	else:  # la carte s'en va : ses enfants sont déjà partis, le journal reste
		_soldat._noter("avion : vol de combat coupé avec la carte")
	_rig.a_d_prises = false
	_rig.sensibilite = _soldat._avant["sensibilite"]
	_impact = []
	remove_from_group("essai_en_cours")
	_appuie = false
	_chutes.clear()
	_combat.intouchable = _avant["intouchable"]
	_joueur.knight.visible = _avant["visible"]
	_joueur.set_physics_process(true)
	_rig.pitch_min_deg = _avant["bas"]
	_rig.pitch_max_deg = _avant["haut"]
	_rig.tourner(0.0, 0.0, false)
	_rig.aligner_le_heros()
	_soldat._noter("avion : fini (%s) après %.0f s, %d obus, %d bombe, %d dégâts, touché %d fois, manqué %d fois ; descend en %s" % [raison,
		float(fiche["duree_s"]) - reste, _bilan.get("obus", 0), _bilan.get("bombe", 0), _bilan.get("degats", 0), _bilan.get("touche", 0),
		_bilan.get("manque", 0), _debug().lieu(_joueur.global_position)])
	debarque.emit()


func _espace() -> PhysicsDirectSpaceState3D:
	return _joueur.get_world_3d().direct_space_state


func _compter(quoi: String, combien := 1) -> void:
	_bilan[quoi] = int(_bilan.get(quoi, 0)) + combien


# Le journal, même quand la carte s'en va et que lui est déjà sorti de l'arbre.
func _debug() -> Node:
	return (Engine.get_main_loop() as SceneTree).root.get_node("Debug")

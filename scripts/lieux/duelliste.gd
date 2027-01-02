extends "res://scripts/ennemi.gd"
## =============================================================================
## duelliste.gd — Le chevalier du pont : un contre un, à l'épée
## =============================================================================
## Un ennemi de la table (pnjs.json, « duelliste_pont ») pour sa vie, son expérience et
## tout ce qui vise un ennemi. Sa façon de se battre est à lui ; ses nombres sont dans
## data/lieux_vivants/duelliste.json, sous « duel ».
##
##   GARDE -> LEVE (l'annonce) -> le coup -> SOUFFLE -> LEVE... -> OUVERT -> GARDE
##
## En garde, il dévie tout : épée, tirs, foudre. On le blesse quand il est ouvert : à la fin
## de son enchaînement, plus longtemps si on a paré, plus longtemps encore si son grand coup
## est resté planté dans la pierre. Insister contre sa garde, ou reculer sans cesse, il punit.
##
## La lame dit quoi faire : or, parer ; braise, esquiver. Il ne demande jamais une parade
## quand le bouclier du héros se recharge. Une feinte s'éteint avant le coup, et celui qui
## suit a toujours sa propre annonce entière.
##
## Ses grands coups manqués arrachent une dalle là où l'épée est entrée (pont_pierre.gd) : c'est
## le héros qui choisit où, en se plaçant. Lui contourne les trous, ou bondit par-dessus. En fin
## de duel, ouvert et le vide dans le dos, un coup puissant l'y fait tomber.
##
## Il ne meurt pas : à bout de vie, il met un genou à terre (vaincu). Le lieu décide de la suite.

## « pare », « evite », « touche », « devie », « punition », « feinte » : ce qui vient de se passer.
signal fait(quoi: String, coup: String)
signal vaincu
## Sa lame vient d'entrer dans la pierre, à ce point du monde. [param manque] : elle n'a touché qu'elle.
signal pierre_frappee(ou: Vector3, sens: Vector3, manque: bool)

enum Duel { ATTEND, GARDE, LEVE, SOUFFLE, OUVERT, GENOU, S_EN_VA, TOMBE }

const Corps := preload("res://scripts/lieux/corps_duelliste.gd")
const Signes := preload("res://scripts/lieux/signes_duel.gd")
const LieuVivant := preload("res://scripts/lieux/lieu_vivant.gd")
const Bousculade := preload("res://scripts/bousculade.gd")
const Effets := preload("res://scripts/effets_sorts.gd")
const EPAULE := Vector3(0.0, 1.35, 0.0)
const HAUTEUR_TOUCHEE := 2.2
const COUP_MAX := 0.5         # part de la vie du héros, même sans armure

var regles: Dictionary = LieuVivant.lire("duelliste")["duel"]
## Le pont : il n'en sort pas. Son repère, et la moitié de sa longueur et de sa largeur.
var pont := Transform3D.IDENTITY
var bornes := Vector2(13.0, 2.6)
## Ses pierres (pont_pierre.gd) : où sont les trous. null : appelé seul, sans son lieu.
var tablier: Node3D
## Les coups gagnés aux rencontres d'avant : des clés de « revanche ».
var appris: Array = []
## Ce que le héros fait le plus depuis le début du duel (tenu par le lieu) : {habitude: fois}.
var habitudes := {}
var duel := Duel.ATTEND
var corps: Node3D
## Pour l'écran et les tests : le coup levé, sa part faite, et s'il se pare.
var coup := {}
var nom_du_coup := ""
var part := 0.0
var historique: Array[String] = []

var _reste := 0.0            # secondes dans l'état en cours
var _suite: Array = []       # les coups encore à donner dans l'enchaînement
var _annonce := 0.0
var _depuis := 0.0
var _feinte := false
var _leve_depuis := INF       # secondes depuis que le héros a levé son bouclier
var _adapte: Array[String] = []  # ce qu'il a compris pendant ce duel, oublié ensuite
var _signe: Node3D
var _pied: Vector3           # d'où part la zone, et vers où
var _sens := Vector3.BACK
var _coups_vains: Array[float] = []  # instants des coups sur sa garde
var _loin := 0.0
var _temps := 0.0
var _bonus := 1.0
var _dernier := ""           # l'enchaînement d'avant : jamais deux fois le même
var _but := Vector3.INF      # où marcher hors du duel
var _elan := Vector3.ZERO
var _elan_reste := 0.0
var _s_elance := false       # il fond sur sa cible : le vide ne l'arrête pas
var _phase := 0


func _ready() -> void:
	super()
	ecart_heros = 0.0
	pont = global_transform
	_sens = global_basis.z


func _installer_modele() -> void:
	corps = Corps.new()
	corps.name = "Corps"
	modele_racine.add_child(corps)


# --- Ce que le lieu lui demande ------------------------------------------------------

func commencer(contre: Node3D) -> void:
	_joueur = contre
	_phase = 0
	_adapte.clear()
	_leve_depuis = INF
	_coups_vains.clear()
	_loin = 0.0
	_soigner()
	_changer_etat(Etat.ATTAQUE)
	corps.jouer("attente")
	_se_mettre_en_garde(float(regles["premiere_garde_s"]))


## Il s'arrête, se soigne et regagne sa place.
func cesser() -> void:
	_lacher_le_signe(false)
	_suite.clear()
	duel = Duel.ATTEND
	corps.se_tenir("repos")
	_changer_etat(Etat.REPOS)
	_soigner()
	_but = pont.origin


func marcher_vers(point: Vector3) -> void:
	_but = point


func est_arrive() -> bool:
	return _but == Vector3.INF


## Il quitte le pont, debout. Plus rien ne le touche.
func s_en_aller(point: Vector3) -> void:
	duel = Duel.S_EN_VA
	corps.se_tenir("repos")
	corps.jouer("repos")
	_but = point


## Tant que le duel n'a pas commencé, il laisse passer les regards : on ne le vise qu'au clic droit.
func est_neutre() -> bool:
	return duel in [Duel.ATTEND, Duel.S_EN_VA]


func en_duel() -> bool:
	return duel in [Duel.GARDE, Duel.LEVE, Duel.SOUFFLE, Duel.OUVERT]


## Un seul coup, sans héros : le passant qui a voulu passer.
func abattre(cible: Node3D) -> float:
	_regarder(cible.global_position - global_position)
	corps.jouer("taille", float(regles["passant_s"]))
	corps.briller(Signes.OR, 1.0)
	create_tween().tween_callback(func() -> void: corps.briller(Signes.OR, 0.0)).set_delay(float(regles["passant_s"]) + 0.1)
	return float(regles["passant_s"])


# --- À chaque image ------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	_temps += delta
	_suivre_son_bouclier(delta)
	vitesse_voulue = Vector3.ZERO
	velocity = Vector3(0.0, 0.0 if is_on_floor() else velocity.y - gravite * delta, 0.0)
	match duel:
		Duel.ATTEND, Duel.S_EN_VA:
			_couper_les_tirs()
			if est_arrive() and duel == Duel.ATTEND:
				_guetter(delta)
			_aller_a_son_but(delta)
		Duel.GARDE:
			_couper_les_tirs()
			_tenir_la_garde(delta)
		Duel.LEVE:
			if part < float(regles["coupe_les_tirs_jusqu_a"]):
				_couper_les_tirs()
			_lever(delta)
		Duel.SOUFFLE:
			_tourner(delta, regles["tourne_deg_s"])
			_reste -= delta
			if _reste <= 0.0:
				_coup_suivant()
		Duel.OUVERT:
			_reste -= delta
			if _reste <= 0.0:
				_bonus = 1.0
				_se_mettre_en_garde()
		Duel.TOMBE:
			velocity += _elan
	if _elan_reste > 0.0:
		_elan_reste -= delta
		velocity += _elan
	if duel != Duel.TOMBE:
		_eviter_les_trous(delta)
	vitesse_voulue = velocity
	move_and_slide()
	if en_duel():
		_rester_sur_le_pont()


func _suivre_son_bouclier(delta: float) -> void:
	var combat := _joueur.get_node_or_null("CombatJoueur") if is_instance_valid(_joueur) else null
	if combat == null or not combat.bouclier_leve():
		_leve_depuis = INF
	else:
		_leve_depuis = 0.0 if _leve_depuis == INF else _leve_depuis + delta


func _rester_sur_le_pont() -> void:
	var ici := pont.affine_inverse() * global_position
	var tenu := Vector3(clampf(ici.x, -bornes.x, bornes.x), ici.y, clampf(ici.z, -bornes.y, bornes.y))
	if ici != tenu:
		global_position = pont * tenu


# Il ne marche pas dans le vide, et un recul s'arrête au bord. Seul son élan passe par-dessus.
func _eviter_les_trous(delta: float) -> void:
	if _vide(global_position):
		velocity.y = 0.0
		return
	var pas := Vector3(velocity.x, 0.0, velocity.z)
	if not _s_elance and pas != Vector3.ZERO \
			and _vide(global_position + pas * delta + pas.normalized() * 0.35):
		velocity.x = 0.0
		velocity.z = 0.0


func _aller_a_son_but(delta: float) -> void:
	if _but == Vector3.INF:
		return
	var vers := (_but - global_position) * Vector3(1, 0, 1)
	if vers.length() < 0.25:
		_but = Vector3.INF
		return
	vers = _par_ou(_but)
	_tourner_vers(vers, delta, regles["tourne_deg_s"])
	_marcher(vers.normalized(), float(regles["marche_m_s"]))


# Vers ce point, en contournant les trous.
func _par_ou(point: Vector3) -> Vector3:
	var ici: Vector3 = point if tablier == null else tablier.chemin(global_position, point)
	return (ici - global_position) * Vector3(1, 0, 1)


func _vide(point: Vector3) -> bool:
	return tablier != null and tablier.est_un_trou(point)


# À sa place, il suit des yeux celui qui approche.
func _guetter(delta: float) -> void:
	_trouver_le_joueur()
	if _vers_le_heros().length() < float(regles["guette_m"]):
		_tourner(delta, regles["guette_deg_s"])


func _marcher(sens: Vector3, allure: float) -> void:
	velocity.x = sens.x * allure
	velocity.z = sens.z * allure


# Il tourne avec le héros, garde sa distance, et choisit son moment.
func _tenir_la_garde(delta: float) -> void:
	_tourner(delta, regles["tourne_deg_s"])
	var vers := _vers_le_heros()
	var ecart := vers.length() - float(regles["distance_m"])
	if absf(ecart) > 0.4 and vers != Vector3.ZERO:
		if ecart > 0.0:
			_marcher(_par_ou(_joueur.global_position).normalized(), float(regles["approche_m_s"]))
		else:
			_marcher(-vers.normalized(), float(regles["marche_m_s"]))
	_loin = _loin + delta if vers.length() > float(regles["recul"]["au_dela_m"]) else maxf(_loin - delta, 0.0)
	_reste -= delta
	if _loin >= float(regles["recul"]["patience_s"]):
		_loin = 0.0
		_punir("recul", [regles["revanche"]["loin"]["coup"]] if _sait("loin") and tirage.randf() < 0.5 else [regles["recul"]["coup"]])
	elif _reste <= 0.0:
		_choisir()


func _punir(pourquoi: String, coups: Array) -> void:
	fait.emit("punition", pourquoi)
	_suite = coups.duplicate()
	_coup_suivant()


func _se_mettre_en_garde(secondes := -1.0) -> void:
	duel = Duel.GARDE
	coup = {}
	nom_du_coup = ""
	corps.se_tenir("attente")
	var temps: Array = regles["garde_s"]
	_reste = secondes if secondes >= 0.0 else tirage.randf_range(temps[0], temps[1]) * _hate()


# --- Choisir ses coups ---------------------------------------------------------------

# Moins de vie, plus de hâte ; jamais au point de rendre un coup illisible.
func _hate() -> float:
	return float(regles["phases"][_phase]["hate"])


# En plein duel, il prend un coup contre ce que le héros fait le plus depuis le début.
func _s_adapter() -> void:
	var plus := ""
	for habitude: String in habitudes:
		if not _sait(habitude) and habitudes[habitude] > habitudes.get(plus, 0):
			plus = habitude
	if plus != "":
		_adapte.append(plus)
		fait.emit("apprend", plus)


func _sait(habitude: String) -> bool:
	return habitude in appris or habitude in _adapte


func _choisir() -> void:
	var part_de_vie := float(personnage.obtenir_pv()) / maxi(pv_max, 1)
	while _phase + 1 < regles["phases"].size() and part_de_vie <= float(regles["phases"][_phase + 1]["sous"]):
		_phase += 1
		fait.emit("phase", str(_phase + 1))
		_s_adapter()
	var possibles := []
	for nom: String in regles["enchainements"]:
		var fiche: Dictionary = regles["enchainements"][nom]
		if nom != _dernier and int(fiche.get("des_la_phase", 0)) <= _phase \
				and (not fiche.has("revanche") or _sait(fiche["revanche"])):
			possibles.append(nom)
	_dernier = possibles[tirage.randi() % possibles.size()]
	_suite = regles["enchainements"][_dernier]["coups"].duplicate()
	_coup_suivant()


func _coup_suivant() -> void:
	if _suite.is_empty():
		_s_ouvrir(float(regles["ouvert_s"]["fin"]))
		return
	var nom: String = _suite.pop_front()
	_feinte = nom.begins_with("feinte:")
	var retenu := nom.begins_with("retenu:")
	nom = nom.trim_prefix("feinte:").trim_prefix("retenu:")
	var fiche: Dictionary = regles["coups"][nom]
	# Le bouclier du héros se recharge : il change pour un coup qui s'esquive.
	if fiche["geste_du_heros"] == "parer" and not _peut_parer(float(fiche["annonce_s"]) * _hate()):
		nom = fiche["sinon"]
		fiche = regles["coups"][nom]
	nom_du_coup = nom
	coup = fiche
	historique.append(("feinte " if _feinte else "retenu " if retenu else "") + nom)
	duel = Duel.LEVE
	part = 0.0
	_depuis = 0.0
	_annonce = float(fiche["annonce_s"]) * _hate() * (float(regles["retenu"]) if retenu else 1.0)
	corps.jouer(fiche["geste"], _annonce)
	if not _feinte:
		get_node("/root/Debug").noter_attaque(self, nom, _annonce + 0.3)
	_poser_le_signe()


func _peut_parer(dans_s: float) -> bool:
	var combat := _joueur.get_node_or_null("CombatJoueur")
	return combat == null or combat.bouclier_leve() \
		or combat.recharge_restante("blocage") <= dans_s - float(regles["reaction_s"])


func _se_pare() -> bool:
	return coup.get("geste_du_heros", "") == "parer"


# --- Le coup levé --------------------------------------------------------------------

func _poser_le_signe() -> void:
	var carte := get_parent() as Node3D
	_viser()
	if _se_pare():
		_signe = Signes.parer(carte, _joueur, global_position)
	else:
		_signe = Signes.esquiver(carte, coup, _pied, _sens)


# La zone à esquiver part de lui, ou tombe sur le héros. Annoncée, elle ne bouge plus :
# ce qui est dessiné est ce qui touche.
func _viser() -> void:
	var vers := _vers_le_heros()
	_sens = vers.normalized() if vers != Vector3.ZERO else _sens
	_pied = global_position
	if coup.get("sur_le_heros", false):
		_pied = _joueur.global_position
		var ici := pont.affine_inverse() * _pied
		_pied = pont * Vector3(clampf(ici.x, -bornes.x, bornes.x), ici.y, clampf(ici.z, -bornes.y, bornes.y))


func _lever(delta: float) -> void:
	_depuis += delta
	part = clampf(_depuis / _annonce, 0.0, 1.0)
	# La lame s'embrase quand il est temps : lever le bouclier là l'ouvrira en grand.
	var vif := smoothstep(0.0, 0.1, float(regles["parade_juste_s"]) - (_annonce - _depuis)) if _se_pare() else smoothstep(0.75, 1.0, part)
	corps.briller(Signes.OR if _se_pare() else Signes.BRAISE, smoothstep(0.0, 0.25, part) * (0.8 + 1.2 * vif))
	if _se_pare():
		_signe.accompagner(_joueur, part)
		_tourner(delta, regles["tourne_deg_s"])
	else:
		_signe.suivre(part)
		_tourner_vers(_sens, delta, regles["tourne_deg_s"])
	if _feinte and part >= float(regles["feinte"]["jusqu_a"]):
		_lacher_le_signe(false)
		corps.jouer("attente")
		fait.emit("feinte", nom_du_coup)
		_souffler(float(regles["feinte"]["souffle_s"]))
		return
	_s_elancer(delta)
	if _depuis >= _annonce:
		_frapper_le_heros()


# Il arrive sur sa cible au moment où il frappe, pas avant.
func _s_elancer(delta: float) -> void:
	_s_elance = false
	var reste := _annonce - _depuis
	if reste > float(coup.get("elan_s", 0.0)) or reste <= delta:
		return
	var but := _joueur.global_position if _se_pare() else _pied + _sens * float(coup.get("avance_m", 0.0))
	if coup.get("sur_le_heros", false):
		but = _pied
	_s_elance = true
	if tablier != null:
		but = tablier.jusqu_au_bord(global_position, but)
	var vers := (but - global_position) * Vector3(1, 0, 1)
	var chemin := vers.length() - (float(regles["contact_m"]) if _se_pare() else 0.0)
	if chemin > 0.05:
		_marcher(vers.normalized(), minf(chemin / reste, float(regles["elan_max_m_s"])))


func _frapper_le_heros() -> void:
	_s_elance = false
	var touche := _est_dans_la_zone(_joueur)
	coup_donne.emit()
	_lacher_le_signe(true)
	get_node("/root/Sons").jouer(coup.get("son", "coup_brutal"), global_position + EPAULE)
	var combat := _joueur.get_node_or_null("CombatJoueur")
	if combat == null or not combat.est_vivant():
		_souffler(0.5)
		return
	if touche and _se_pare() and combat.bloque_le_coup():
		if _leve_depuis <= float(regles["parade_juste_s"]):
			_etre_pare()
		else:
			_etre_bloque()
		return
	if touche:
		_blesser(combat)
	else:
		fait.emit("evite", nom_du_coup)
	if coup.has("plante_s"):
		_planter(touche)
	else:
		_souffler(float(coup["apres_s"]) * _hate())


func _est_dans_la_zone(cible: Node3D) -> bool:
	var vers := cible.global_position - _pied
	if absf(cible.global_position.y - global_position.y) > HAUTEUR_TOUCHEE:
		return false
	if _se_pare():
		return _vers_le_heros().length() <= float(coup["portee_m"])
	vers.y = 0.0
	match coup["forme"]:
		"bande":
			var long := vers.dot(_sens)
			return long >= 0.0 and long <= float(coup["portee_m"]) \
				and absf(vers.dot(_sens.cross(Vector3.UP))) <= float(coup["largeur_m"]) / 2.0
		"rond":
			return vers.length() <= float(coup["portee_m"])
	return vers.length() <= float(coup["portee_m"]) \
		and (vers.length() < 0.3 or vers.angle_to(_sens) <= deg_to_rad(float(coup["demi_angle_deg"])))


func _blesser(combat: Node) -> void:
	fait.emit("touche", nom_du_coup)
	get_node("/root/Debug").annoncer_attaque(self, nom_du_coup)
	var faute := float(regles["fautes"][coup["faute"]]) * force
	var maximum: int = get_node("/root/Joueur").personnage.pv_max_sans_equipement()
	var perdu := roundi(maximum * minf(RegleDegats.avant_armure(faute, rarete_de_reference()), COUP_MAX))
	Bousculade.bousculer(_joueur, _vers_le_heros(), float(coup.get("recul_m", 0.0)))
	combat.recevoir_degats(perdu, not _se_pare(), nom_du_coup)


# Le bouclier était levé depuis longtemps : il arrête le coup, sans l'ouvrir pour autant.
func _etre_bloque() -> void:
	fait.emit("bloque", nom_du_coup)
	corps.jouer("pare")
	_souffler(float(coup["apres_s"]) * _hate())


func _etre_pare() -> void:
	fait.emit("pare", nom_du_coup)
	corps.jouer("rejete")
	_pousser(-_vers_le_heros().normalized() * float(regles["pare_recul_m"]))
	_suite.clear()
	# Il a appris : celui qui pare se croit tranquille.
	if _sait("parades") and tirage.randf() < float(regles["revanche"]["parades"]["part"]):
		_suite = [regles["revanche"]["parades"]["coup"]]
		_souffler(float(regles["revanche"]["parades"]["souffle_s"]))
		return
	_s_ouvrir(float(regles["ouvert_s"]["pare"]), float(regles["bonus_pare"]))


# Son épée est entrée dans le pont : le temps de l'en sortir, il est à découvert.
func _planter(touche: bool) -> void:
	var bout := _pied + _sens * (float(coup["portee_m"]) * 0.75 if coup["forme"] == "bande" else 1.6)
	pierre_frappee.emit(bout + Vector3.UP * 0.1, _sens, not touche)
	get_node("/root/Sons").jouer("rocher_casse", bout)
	corps.rester(float(coup["plante_s"]) if not touche else 0.3)
	_s_ouvrir(float(coup["plante_s"]) if not touche else float(regles["ouvert_s"]["fin"]) * 0.5)


func _souffler(secondes: float) -> void:
	duel = Duel.SOUFFLE
	_reste = secondes


func _s_ouvrir(secondes: float, bonus := 1.0) -> void:
	duel = Duel.OUVERT
	_reste = secondes
	_bonus = bonus
	_coups_vains.clear()


func _lacher_le_signe(il_frappe: bool) -> void:
	corps.briller(Signes.OR, 0.0)
	if is_instance_valid(_signe):
		_signe.lacher(get_parent(), il_frappe)
	_signe = null


func _pousser(vers: Vector3) -> void:
	_elan = vers / 0.25
	_elan_reste = 0.25


# --- Se tourner, dévier --------------------------------------------------------------

func _vers_le_heros() -> Vector3:
	return Vector3.ZERO if _joueur == null else (_joueur.global_position - global_position) * Vector3(1, 0, 1)


func _tourner(delta: float, vitesse_deg: float) -> void:
	_tourner_vers(_vers_le_heros(), delta, vitesse_deg)


func _tourner_vers(vers: Vector3, delta: float, vitesse_deg: float) -> void:
	if vers.length() > 0.1:
		modele_racine.global_rotation.y = rotate_toward(modele_racine.global_rotation.y,
			atan2(vers.x, vers.z), deg_to_rad(vitesse_deg) * delta)


## Ce qui passe de ses coups selon ce qu'il fait : rien sur sa garde.
func part_qui_passe() -> float:
	match duel:
		Duel.OUVERT:
			return _bonus
		Duel.LEVE:
			return float(regles["passe_pendant_un_coup"])
		Duel.SOUFFLE:
			return float(regles["passe_entre_deux_coups"])
	return 0.0


func subir_degats(montant: int) -> void:
	if etat == Etat.MORT or montant <= 0 or duel in [Duel.GENOU, Duel.S_EN_VA, Duel.TOMBE]:
		return
	var passe := roundi(montant * part_qui_passe())
	if passe <= 0:
		_devier()
		return
	if _peut_basculer():
		_basculer()
		return
	personnage.modifier_pv(-passe)
	get_tree().call_group_flags(SceneTree.GROUP_CALL_DEFERRED, "impact", "sur_coup", self)
	if not personnage.est_vivant():
		_mourir()
	elif duel == Duel.OUVERT and corps.geste() in ["attente", "touche"]:
		corps.jouer("touche")


# Le coup automatique cogne sa garde sans que ce soit une faute : seul un vrai coup compte.
func _devier() -> void:
	var sort: String = get_node("/root/Debug").coup_en_cours()
	if sort.begins_with("auto_attaque"):
		return
	_etincelle(global_position + EPAULE + modele_racine.global_basis.z.normalized() * 0.6)
	corps.jouer("pare")
	fait.emit("devie", sort)
	if duel != Duel.GARDE:
		return
	var riposte: Dictionary = regles["riposte"]
	_coups_vains.append(_temps)
	while _temps - _coups_vains[0] > float(riposte["en_s"]):
		_coups_vains.pop_front()
	if _coups_vains.size() >= int(riposte["apres_coups"]):
		_coups_vains.clear()
		_punir("insiste", [riposte["coup"]])


# Un tir qui arrive sur sa garde est coupé en deux.
func _couper_les_tirs() -> void:
	for tir: Node3D in get_tree().get_nodes_in_group("projectiles_joueur"):
		if tir.is_queued_for_deletion() or tir.global_position.distance_to(global_position + EPAULE) > float(regles["coupe_a_m"]):
			continue
		_etincelle(tir.global_position)
		corps.jouer("coupe", 0.08)
		fait.emit("devie", str(tir.get("sort")))
		tir.queue_free()


func _etincelle(ou: Vector3) -> void:
	Effets.etincelle(get_parent(), ou)
	get_node("/root/Sons").jouer("blocage", ou)


func repoussable() -> bool:
	return false


## Le lieu voit la mort du héros : lui n'a pas de poste où rentrer.
func oublier_joueur() -> void:
	pass


func rejoindre(_duree: float) -> bool:
	return false


func perdre_de_vue(_secondes: float) -> void:
	pass


# --- Le vide derrière lui ------------------------------------------------------------

func _peut_basculer() -> bool:
	var chute: Dictionary = regles["chute"]
	var fuite := -_vers_le_heros().normalized() * float(chute["derriere_m"])
	return duel == Duel.OUVERT and personnage.obtenir_pv() <= pv_max * float(chute["sous"]) \
		and get_node("/root/Debug").coup_en_cours() == chute["coup"] and _vide(global_position + fuite)


# Le coup l'envoie dans le trou qu'il a fait. Il a perdu, quoi qu'il lui reste de vie.
func _basculer() -> void:
	_lacher_le_signe(false)
	_suite.clear()
	duel = Duel.TOMBE
	_elan = -_vers_le_heros().normalized() * float(regles["chute"]["elan_m_s"])
	_elan_reste = 0.0
	collision_mask = 0
	corps.jouer("rejete")
	fait.emit("bascule", nom_du_coup)
	_changer_etat(Etat.MORT)
	mort.emit()
	vaincu.emit()


# Un genou à terre, et l'épée pour s'appuyer. Pas de corps à fouiller, pas de retour.
func _mourir() -> void:
	_lacher_le_signe(false)
	_suite.clear()
	duel = Duel.GENOU
	corps.jouer("genou")
	_changer_etat(Etat.MORT)
	mort.emit()
	vaincu.emit()

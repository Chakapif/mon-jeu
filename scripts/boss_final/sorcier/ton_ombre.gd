extends "res://scripts/fantome_combat.gd"
## =============================================================================
## ton_ombre.gd — Ton ombre se bat comme toi, jusqu'à ce que tu la tues
## =============================================================================
## Le grand sort d'ombre du Sorcier (ombre.gd). Elle a l'arme et les sorts que le joueur
## porte quand elle naît, leurs recharges et leur portée, sa course, son dash et son
## bouclier. Elle ne boit pas de potion. Le cerveau est celui de « ton fantôme »
## (fantome_combat.gd) ; ici, seulement ce qui change au-dessus du vide :
## - elle marche sur les deux dalles, évite les trous et sort des zones annoncées ;
## - tombée quand même, elle paie de sa vie et revient au bord, comme nous ;
## - son coup doré se pare, et ne tombe jamais trop près d'une attaque jaune de l'autre ;
## - tout ce qu'elle lance touche aussi le Sorcier s'il est sur le chemin.
##
## Les nombres : sorcier.json, « ton_ombre ». Ceux qui n'y sont pas : fantomes.json.

const SCENE := "res://scenes/ton_ombre.tscn"
const CorpsOmbre := preload("res://scripts/boss_final/sorcier/corps_ombre.gd")
const Annonce := preload("res://scenes/effets_zone/annonce.tscn")
const OutilsJoueur := preload("res://scripts/boss_final/ossature/outils_joueur.gd")
const EffetZone := preload("res://scripts/effets_zone/effet_zone.gd")
const LARGE_M := 0.45      # ce qu'il lui faut de sol autour d'elle
const TOMBEE_M := 1.5      # plus bas que le sol : elle est dans le vide
const CHEMIN_S := 0.25     # entre deux recherches de chemin
const FUITE_M := [2.0, 3.5, 5.0, 7.0, 9.0, 12.0]
const COTES := 12
const PORTEE_EN_PLUS_M := 10.0  # ce que fantome_combat.gd ajoute à la portée d'un tir
const DEVANT := 0.3        # cosinus : un coup porte devant elle

var coups_sur_lui := 0
var coups_dores := 0       ## combien elle en a annoncé, pour que le pilote les distingue

var _magie: Node3D
var _regles: Dictionary     # « ton_ombre » de sorcier.json
var _pas := Vector3.INF    # le prochain point de son chemin
var _avant_chemin := 0.0
var _plan: RefCounted      # la zone qu'elle a vue s'annoncer
var _voit_dans := 0.0      # et le temps qu'elle met à y réagir
var _abri := Vector3.INF
var _etait_figee := false  # pour n'écrire au journal que le début et la fin


## Celle de [param joueur], à poser dans l'arbre. [param rang] : son numéro, au journal.
static func de(magie: Node3D, joueur: CharacterBody3D, fiche: Dictionary, rang: int) -> CharacterBody3D:
	var ombre: CharacterBody3D = load(SCENE).instantiate()
	var heros: Personnage = joueur.get_node("/root/Joueur").personnage
	ombre._magie = magie
	ombre._regles = fiche
	ombre._joueur = joueur
	ombre.fantome = {
		"id": rang,
		"niveau": heros.obtenir_niveau(),
		"equipement": heros.equipement.vers_dictionnaire().duplicate(),
		"sorts": Array(heros.sorts.obtenir_barre()).filter(func(id) -> bool: return str(id) != ""),
	}
	ombre.reglages = Registre.reglages().duplicate(true)
	for partie: String in ["combat", "parade", "dash"]:
		ombre.reglages[partie].merge(fiche.get(partie, {}), true)
	return ombre


func _ready() -> void:
	super()
	add_to_group("hors_carte")  # loin au-dessus de la carte : rien à y montrer
	# Ni chemins, ni poste, ni îles : ceux de la carte sont loin en dessous.
	route = null
	hauteur_abandon = 0.0
	degagement_escalier = 0.0
	_navigation = SansChemins.new()
	add_child(_navigation)
	_souffle = float(_regles["naissance_s"])
	_noter("née : niveau %d, %d PV, arme %s, sorts %s" % [fantome["niveau"], pv_max,
		str(arme.get("id", "aucune")), ", ".join(sorts.map(func(sort: Dictionary) -> String: return str(sort["id"])))])


# Ce que les autres demandent à la carte des chemins (controles_ennemi.gd, quand on la
# repousse) : au-dessus du vide, tout point est le sien et la ligne droite y mène.
# Ses chutes, elle les paie elle-même (_tombee).
class SansChemins:
	extends Node

	func est_prete() -> bool:
		return false

	func point_praticable(point: Vector3) -> Vector3:
		return point

	func au_plus_pres(point: Vector3) -> Vector3:
		return point

	func chemin(depart: Vector3, arrivee: Vector3) -> PackedVector3Array:
		return PackedVector3Array([depart, arrivee])

	func mene_a(_depart: Vector3, _arrivee: Vector3) -> bool:
		return true


# Assez pour « tue_en_s » secondes de coups d'un joueur moyen de son niveau.
func _sa_vie(_niveau: int) -> float:
	return ExamenDegats.vie_pour(self, float(_regles["tue_en_s"]), ReglagesBossFinal.SORCIER)


# Rien n'est figé ici : elle part du modèle que le joueur a en ce moment, et prend comme lui le
# corps de heros.json (heros_visible.gd). Un nouveau héros lui va donc sans rien changer.
func _installer_modele() -> void:
	var sien: String = _joueur.knight.scene_file_path
	if sien != "":
		chemin_modele = sien
	super()


func _equiper(modele: Node) -> void:
	corps = CorpsOmbre.new(_regles["allure"])
	corps.habiller(modele, fantome)


# Les mêmes sorts que nous : leur portée, leurs recharges, et ceux que « ton fantôme » ne
# connaît pas encore, d'après leur effet.
func _apprendre_ses_sorts() -> void:
	super()
	var tenue := str(fantome["equipement"].get("arme", ""))
	for id: String in fantome["sorts"]:
		var fiche: Dictionary = Catalogue.capacite_selon_arme(id, tenue)
		var regle: Dictionary = _regles["par_effet"].get(fiche.get("effet", ""), {})
		if not regle.is_empty() and not reglages["sorts"].has(fiche.get("id", id)):
			sorts.append(fiche.merged(regle))
		match str(fiche.get("effet", "")):
			"dash":
				reglages["dash"].merge({"distance_m": fiche["distance"], "duree_s": fiche["duree"],
					"recharge_s": fiche["delai_recharge"]}, true)
			"blocage":
				reglages["parade"].merge({"duree_s": fiche["duree_blocage"], "recharge_s": fiche["delai_recharge"]}, true)
	for sort in sorts:
		sort["recharge_s"] = float(sort.get("delai_recharge", sort.get("recharge_s", 2.0)))
		sort["portee_m"] = float(sort.get("portee", sort.get("portee_m", 2.4)))
		if sort["genre"] == "coup_annonce":
			sort["rayon_m"] = float(sort["portee_m"]) + float(_regles["allonge_m"])


# --- Chaque image -------------------------------------------------------------

func _physics_process(delta: float) -> void:
	if etat == Etat.MORT or _terrain().en_retournement:
		return  # le demi-tour l'emporte, comme nous
	if _tombee():
		return
	if _figee() != _etait_figee:
		_etait_figee = not _etait_figee
		_noter("figée" if _etait_figee else "reprend le combat")
	if _etait_figee:
		_tout_lacher("figée")
		velocity = Vector3(0.0, velocity.y - gravite * delta, 0.0)
		_jouer(anim_repos)
		move_and_slide()
		return
	_guetter_les_zones(delta)
	super(delta)


func _terrain() -> Node3D:
	return _magie.sorcier.terrain


## Vrai tant que le Sorcier est à terre ou que l'ombre lui a été retirée (un sceau paré) :
## elle ne fait plus rien, mais on peut la frapper.
func _figee() -> bool:
	return _magie.sorcier.moment == _magie.sorcier.Moment.A_TERRE or _magie.sorcier.a_perdu("ombre")


# Le plus proche de nous, s'ils sont plusieurs.
func _trouver_le_joueur() -> void:
	_joueur = OutilsJoueur.plus_proche(_magie.vivants(), global_position)


# Elle ne quitte jamais le combat d'elle-même.
func _abandonne(_delta: float, _distance: float) -> bool:
	return false


func _lacher(pourquoi: String) -> void:
	_tout_lacher(pourquoi)


# Plus de sol sous elle : elle paie sa chute, puis revient au bord.
func _tombee() -> bool:
	var ici := global_position
	if ici.y > _terrain().hauteur_du_sol(ici) - TOMBEE_M:
		return false
	_tout_lacher("tombée")
	var perdus := ceili(pv_max * float(_regles["part_d_une_chute"]))
	personnage.modifier_pv(-perdus)
	_noter("tombe dans le vide : -%d PV, il lui en reste %d" % [perdus, personnage.obtenir_pv()])
	if not personnage.est_vivant():
		_mourir()
		return true
	se_poser(ici)
	return true


## Debout sur le sol le plus proche de [param point].
func se_poser(point: Vector3) -> void:
	var place: Vector3 = _terrain().sol_le_plus_proche(point)
	if place == Vector3.INF:
		_mourir()  # plus de sol du tout
		return
	global_position = place + Vector3.UP * 0.1
	velocity = Vector3.ZERO
	reset_physics_interpolation()


## Après une bascule : elle tombe avec nous, au-dessus de sol plein.
func apres_la_bascule() -> void:
	if etat == Etat.MORT:
		return
	_plan = null
	_abri = Vector3.INF
	_pas = Vector3.INF
	var place: Vector3 = _terrain().sol_le_plus_proche(global_position)
	if place != Vector3.INF and not _terrain().tient(global_position, LARGE_M):
		global_position = Vector3(place.x, global_position.y, place.z)
	velocity = Vector3.ZERO
	reset_physics_interpolation()


# --- Marcher au-dessus du vide --------------------------------------------------

func _avancer(delta: float, cible: Vector3) -> void:
	_avant_chemin -= delta
	if _avant_chemin <= 0.0 or _pas == Vector3.INF:
		_avant_chemin = CHEMIN_S
		_pas = _prochain_pas(cible)
	var vers := (_pas - global_position) * Vector3(1, 0, 1)
	_patiente = vers.length() < 0.3
	if _patiente:
		_regarder(cible - global_position)
		_jouer(anim_repos)
		return
	velocity.x = vers.normalized().x * vitesse
	velocity.z = vers.normalized().z * vitesse
	_regarder(vers)


# Un trou sans détour : elle s'arrête au bord, d'où elle lance ses sorts.
func _prochain_pas(cible: Vector3) -> Vector3:
	var chemin: Array = _terrain().chemin_du_corps(global_position, cible, LARGE_M)
	if chemin.is_empty():
		var bord: Vector3 = _terrain().place_a_portee(cible, global_position, true)
		chemin = [] if bord == Vector3.INF else _terrain().chemin_du_corps(global_position, bord, LARGE_M)
	return global_position if chemin.is_empty() else chemin[0]


# Tout ce qui la déplace à pied passe ici en dernier : jamais un pas dans le vide.
func _s_ecarter(vers: Vector3) -> void:
	super(vers)
	var elan := Vector3(velocity.x, 0.0, velocity.z)
	if elan.length() > 0.1 and not _terrain().tient(global_position + elan.normalized() * 0.8, LARGE_M):
		velocity.x = 0.0
		velocity.z = 0.0
		_cote = -_cote
		_pas = Vector3.INF


func _dasher(direction: Vector3, vers_ou: String) -> bool:
	if not _terrain().tient(global_position + direction * float(reglages["dash"]["distance_m"]), LARGE_M):
		_recharge_dash = 0.5  # refusé, elle ne redemande pas à chaque image
		return false
	return super(direction, vers_ou)


# --- Sortir des zones du Sorcier -------------------------------------------------

# Elle les voit « reaction_s » après l'annonce, comme nous.
func _guetter_les_zones(delta: float) -> void:
	var plan: RefCounted = _magie.sorcier.zone_annoncee()
	if plan != _plan:
		_plan = plan
		_abri = Vector3.INF
		_voit_dans = float(reglages["parade"]["reaction_s"])
		return
	if _plan == null or _voit_dans <= 0.0:
		return
	_voit_dans -= delta
	if _voit_dans <= 0.0 and _plan.emporte(global_position, LARGE_M):
		_abri = _hors_de(_plan)


func _hors_de(plan: RefCounted) -> Vector3:
	var debut := randf() * TAU
	for loin: float in FUITE_M:
		for i in COTES:
			var la := global_position + Vector3(loin, 0.0, 0.0).rotated(Vector3.UP, debut + TAU * i / COTES)
			if _terrain().tient(la, LARGE_M) and not plan.emporte(la, LARGE_M):
				return la
	return Vector3.INF


# En danger, elle ne pense plus qu'à sortir : un coup déjà lancé va au bout, rien d'autre.
func _decider(delta: float, vers: Vector3, distance: float) -> void:
	if _abri == Vector3.INF:
		super(delta, vers, distance)
		return
	var chemin := (_abri - global_position) * Vector3(1, 0, 1)
	if chemin.length() < 0.5 or not _terrain().tient(_abri, LARGE_M):
		_abri = Vector3.INF
		_pas = Vector3.INF
		return
	if _sait_dasher and _recharge_dash <= 0.0 and chemin.length() > float(reglages["dash"]["distance_m"]) \
			and _dasher(chemin.normalized(), "avant"):
		return
	_avancer(delta, _abri)
	_jouer(anim_poursuite)


# --- Attaquer -----------------------------------------------------------------

func _peut_partir(sort: Dictionary, distance: float) -> bool:
	return not _trop_pres_d_une_jaune(sort) and finit_avant_la_bascule(sort, distance) and super(sort, distance)


## Pendant le demi-tour, le joueur ne peut rien esquiver : comme les fantômes, elle ne lance
## rien qui finirait après son début, vol d'un tir compris.
func finit_avant_la_bascule(sort: Dictionary, distance: float) -> bool:
	var avant: float = _magie.sorcier.avant_la_bascule()
	if avant == INF:
		return true
	var vitesse := float(sort.get("vitesse_projectile", 0.0))
	var vol := distance / vitesse if vitesse > 0.0 else 0.0
	return avant >= float(sort["annonce_s"]) + vol + float(_regles["avant_bascule_s"])


# Le bouclier du joueur met des secondes à revenir : son coup doré garde la même distance
# que les attaques jaunes entre elles, et rien d'elle ne tombe avec l'une d'elles.
func _trop_pres_d_une_jaune(sort: Dictionary) -> bool:
	var sorcier: Node3D = _magie.sorcier
	if sorcier.pare_dans() < INF and absf(sorcier.pare_dans() - float(sort["annonce_s"])) < float(_regles["retient_s"]):
		return true
	return sort["genre"] == "coup_annonce" and not sorcier.jaune_permise()


func _commencer(sort: Dictionary, vers: Vector3) -> void:
	super(sort, vers)
	if _annonce == null:
		return
	coups_dores += 1
	# Le même or que les griffes du Sorcier, à la place du givre.
	_annonce.queue_free()  # celle de fantome_combat.gd est peut-être en train de parler : pas free()
	_annonce = Annonce.instantiate()
	_annonce.boss = "sorcier"
	_annonce.geste = "parer"
	_monde().add_child(_annonce)
	var sol: Array = EffetZone.cone(global_position, _sens, float(sort["angle_degres"]), float(sort["rayon_m"]))
	_annonce.annoncer(Transform3D.IDENTITY, sol[0], sol[1], global_position)
	_magie.sorcier.retenir_les_jaunes(float(sort["annonce_s"]))
	# Au journal de partie, comme les attaques du Sorcier : lancé, puis touché ou évité.
	var debug := get_node("/root/Debug")
	if debug.has_method("noter_attaque"):
		debug.noter_attaque(self, Punitions.nom_de(_regles["erreur"][0], _regles["erreur"][1]), float(sort["annonce_s"]))


# Le coup doré coûte ce que coûte une erreur ; les autres, leur part de vie. Porté par la
# bascule, le joueur ne peut rien esquiver : le coup est perdu (le doré, punitions.gd le retient).
# Non paré, le doré étourdit : magie.gd, pare() (CoupDore).
func _blesser(sort: Dictionary) -> void:
	if sort["genre"] != "coup_annonce":
		if not _terrain().transporte(_joueur):
			super(sort)
	elif not _magie.pare(_joueur):
		_magie.punir(_joueur, _regles["erreur"])


func _frapper(sort: Dictionary, vers: Vector3) -> void:
	super(sort, vers)
	if _le_sorcier_est_devant(float(sort["portee_m"])):
		_toucher_le_sorcier(sort)


func _abattre(sort: Dictionary) -> void:
	super(sort)
	if _le_sorcier_est_devant(float(sort["rayon_m"])):
		_toucher_le_sorcier(sort)


func _le_sorcier_est_devant(portee: float) -> bool:
	var sorcier: Node3D = _magie.sorcier
	var vers := (sorcier.global_position - global_position) * Vector3(1, 0, 1)
	return sorcier.distance_bord(global_position) <= portee \
		and (vers.length() < 0.6 or vers.normalized().dot(modele_racine.global_basis.z) > DEVANT)


# Un tir s'arrête au premier corps : derrière le Sorcier, on est à l'abri.
func _lancer(sort: Dictionary) -> void:
	var loin := _jusqu_au_sorcier()
	if loin == INF:
		super(sort)
		return
	super(sort.merged({"portee_m": loin - PORTEE_EN_PLUS_M}, true))  # il finit sur lui
	get_tree().create_timer(loin / float(sort["vitesse_projectile"]), false, true).timeout.connect(_toucher_le_sorcier.bind(sort))


func _foudroyer(sort: Dictionary) -> void:
	var loin := _jusqu_au_sorcier()
	if loin == INF:
		super(sort)
		return
	Effets.eclair(_monde(), global_position + HAUTEUR_TIR, _bout(loin), str(sort.get("effet_visuel", "")), _magie.sorcier, "ennemi")
	_toucher_le_sorcier(sort)


func _bout(loin: float) -> Vector3:
	var vers := (_joueur.global_position - global_position).normalized()
	return global_position + HAUTEUR_TIR + vers * loin


# Mètres jusqu'au Sorcier, s'il est entre elle et sa cible. INF : la voie est libre.
func _jusqu_au_sorcier() -> float:
	var sorcier: Node3D = _magie.sorcier
	var a_plat := Vector3(1, 0, 1)
	var proche := Geometry3D.get_closest_point_to_segment(sorcier.global_position * a_plat,
		global_position * a_plat, _joueur.global_position * a_plat)
	if proche.distance_to(sorcier.global_position * a_plat) > sorcier.rayon_corps + float(_regles["largeur_du_tir"]) / 2.0:
		return INF
	return proche.distance_to(global_position * a_plat)


func _toucher_le_sorcier(sort: Dictionary) -> void:
	var sorcier: Node3D = _magie.sorcier
	if not sorcier.touchable or _figee():
		return
	coups_sur_lui += 1
	var degats := _degats_sur_lui(sort)
	sorcier.noter("ton ombre n° %d le frappe (%d) : %s, %d dégâts" % [fantome["id"], coups_sur_lui, str(sort.get("id", "?")), degats])
	sorcier.subir_degats(degats)
	if coups_sur_lui >= int(_regles["coups_pour_tomber"]):
		coups_sur_lui = 0
		sorcier.se_coucher()


func _degats_sur_lui(sort: Dictionary) -> int:
	var coup: Dictionary = sort if sort.has("degats") else Catalogue.obtenir_capacite("coup_rapide")
	var du_joueur: int = get_node("/root/Joueur").personnage.degats_au_niveau(int(coup["degats"])) \
		+ _joueur.get_node("CombatJoueur").bonus_degats
	return maxi(roundi(du_joueur * float(_regles["part_sur_lui"])), 1)


# --- Mourir -------------------------------------------------------------------

func _mourir() -> void:
	super()
	_noter("tuée")
	var restent: int = _magie.ombres.filter(func(autre: Node3D) -> bool: return autre != self).size()
	_magie.sorcier.noter("ton ombre n° %d tuée, %d encore là" % [fantome["id"], restent])
	get_tree().create_timer(float(_regles["allure"]["disparition_s"])).timeout.connect(queue_free)


# Au journal de partie, « [boss final] », avec l'endroit : on la distingue du fantôme du héros.
func _noter(message: String) -> void:
	var ici := global_position - _terrain().global_position if is_inside_tree() else Vector3.ZERO
	get_node("/root/Debug").noter("boss final", "ton ombre n° %d : %s (à %.1f, %.1f, %.1f)" % [fantome["id"], message, ici.x, ici.y, ici.z])

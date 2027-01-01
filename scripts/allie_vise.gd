extends Node
## =============================================================================
## allie_vise.gd — Un allié que les ennemis peuvent viser, et qui peut les attirer
## =============================================================================
##     const AllieVise := preload("res://scripts/allie_vise.gd")
##     var moi := AllieVise.declarer(loup, "ton loup", 200, {"solidite": 1.5, "hauteur_m": 1.0})
##     moi.attirer("provocation")                       # nombres de cibles_des_ennemis.json
##     moi.attirer("provocation", {"duree_s": 3.0})     # ou les siens
##     moi.lacher_tous("il a fini")
##
## Sa vie, debout ou à terre, et sa place : une CibleDeMission (cible_de_mission.gd). S'il en a
## déjà une (un défenseur du siège), c'est elle qui sert : une seule vie, mêmes signaux
## (« touchee », « detruite »). Le soigner ou le relever passe par elle.
##
## Ce nœud s'appelle « CombatJoueur », comme celui du héros, et répond aux mêmes questions
## (est_vivant, recevoir_degats, pare...) : un coup d'ennemi lui arrive par le même chemin. Il n'est
## pas dans le groupe « joueur ». Il n'a ni bouclier, ni étourdissement, ni recul.
##
## Un ennemi ne change pas de cible au milieu d'un coup : il le finit. Si l'allié tombe ou
## disparaît, le coup est annulé et l'ennemi revient aussitôt au héros. Le héros mort : tous le lâchent.
## Il se retire par queue_free(), jamais par free() dans un de ses signaux : un ennemi est en train
## de le frapper.
## Aucune recherche par image : la scène n'est parcourue qu'à l'appel d'attirer() ; ensuite, seuls
## ceux qu'il tient sont regardés, tous les dixièmes de seconde.

## Un ennemi le prend pour cible, puis le laisse. Qui montre un signe écoute ces deux-là.
signal a_attire(ennemi: Node3D)
signal a_lache(ennemi: Node3D, pourquoi: String)
## Comme le combat du héros : un coup de près vient de porter.
@warning_ignore("unused_signal")
signal frappe_par(ennemi: Node3D)

const Cibles := preload("res://scripts/cibles_des_ennemis.gd")
const CibleDeMission := preload("res://scripts/cible_de_mission.gd")
const Bulle := preload("res://scripts/bulle_monde.gd")
const NOM := "CombatJoueur"
const ENTRE_DEUX_REGARDS := 0.1  # s

var nom := ""
var corps: Node3D
var vie: Node3D                ## sa CibleDeMission
var solidite := 1.0            ## ce qu'il encaisse, en vies du héros sans armure
var hauteur := 1.8             ## m
# Ce que les attaques demandent au héros et qu'un allié n'a pas.
var pouvoirs: Node = null
var sorts_talents: Node = null
var facon: Node = null

var _tenus := {}               # numéro d'instance -> {ennemi, reste, lache_m, pourquoi, tient}
var _depuis := 0.0


## Déclare [param objet] visable. [param points] : sa vie, ignorée s'il en a déjà une.
## [param a_lui] : « solidite », « rayon_m », « hauteur_m ». Déjà déclaré : rend le même.
static func declarer(objet: Node3D, nom_: String, points := 1, a_lui := {}) -> Node:
	var deja := de(objet)
	if deja != null:
		return deja
	var fiche: Dictionary = Cibles.reglages()["allie"].merged(a_lui, true)
	var allie: Node = (load("res://scripts/allie_vise.gd") as GDScript).new()
	allie.name = NOM
	allie.nom = nom_
	allie.corps = objet
	allie.solidite = maxf(float(fiche["solidite"]), 0.01)
	allie.hauteur = float(fiche["hauteur_m"])
	allie.vie = CibleDeMission.de(objet)
	if allie.vie == null:
		allie.vie = CibleDeMission.poser(objet, nom_, points, float(fiche["rayon_m"]))
	objet.add_child(allie)
	objet.add_to_group(Cibles.GROUPE)
	return allie


## Celui que porte [param objet], ou null.
static func de(objet: Node) -> Node:
	return objet.get_node_or_null(NOM) if Cibles.est_un_allie(objet) else null


func _ready() -> void:
	set_physics_process(false)
	vie.detruite.connect(func(_de: Node3D) -> void: lacher_tous("il est tombé", true))
	get_node("/root/Joueur").personnage.pv_change.connect(_sur_pv_du_heros)


func _exit_tree() -> void:
	lacher_tous("il n'est plus là", true)


# --- Attirer ----------------------------------------------------------------------------

## Les ennemis autour de lui le prennent pour cible. [param pourquoi] va au journal ;
## [param a_lui] : « rayon_m », « duree_s », « lache_m ». Rend combien l'ont suivi ou le
## feront dès leur coup fini. Rappelé, il repart pour toute la durée.
func attirer(pourquoi: String, a_lui := {}) -> int:
	if not est_vivant():
		return 0
	var regles: Dictionary = Cibles.reglages()["attire"].merged(a_lui, true)
	var refuses := {}
	var combien := 0
	for ennemi: Node in get_tree().get_nodes_in_group("ennemis"):
		if not ennemi is Node3D or corps.global_position.distance_to((ennemi as Node3D).global_position) > float(regles["rayon_m"]):
			continue
		var refus := Cibles.refus(ennemi)
		if refus != "":
			if refus != "il est mort":
				refuses[_debug().id_de(ennemi)] = refus
			continue
		combien += 1
		_tenus[ennemi.get_instance_id()] = {"ennemi": ennemi, "reste": float(regles["duree_s"]), "lache_m": float(regles["lache_m"]),
			"pourquoi": pourquoi, "tient": ennemi.attire_par == self}
		_essayer_de_prendre(_tenus[ennemi.get_instance_id()])
	_noter("%s attire à %.0f m pendant %.1f s (%s) : %d ennemi(s)%s" % [nom, regles["rayon_m"], regles["duree_s"], pourquoi, combien,
		"" if refuses.is_empty() else " ; refusent : %s" % ", ".join(refuses.keys().map(func(qui: String) -> String: return "%s (%s)" % [qui, refuses[qui]]))])
	set_physics_process(not _tenus.is_empty())
	return combien


## Tous ceux qu'il tient reviennent au héros. [param aussitot] : leur coup en cours est annulé.
func lacher_tous(pourquoi: String, aussitot := false) -> void:
	for numero: int in _tenus.keys():
		var fiche: Dictionary = _tenus[numero]
		if not is_instance_valid(fiche["ennemi"]):
			_tenus.erase(numero)
		elif aussitot or not fiche["ennemi"].coup_en_cours():
			_lacher(fiche["ennemi"], pourquoi, aussitot)
		else:
			fiche["reste"] = 0.0
			fiche["fin"] = pourquoi
	set_physics_process(not _tenus.is_empty())


## Combien le visent en ce moment.
func combien_le_visent() -> int:
	return _tenus.values().filter(func(fiche: Dictionary) -> bool:
		return is_instance_valid(fiche["ennemi"]) and fiche["ennemi"].attire_par == self).size()


func _physics_process(delta: float) -> void:
	_depuis += delta
	if _depuis < ENTRE_DEUX_REGARDS:
		return
	for numero: int in _tenus.keys():
		if _tenus.has(numero):  # qui écoute a_lache a pu en libérer d'autres
			_suivre(numero, _depuis)
	_depuis = 0.0
	set_physics_process(not _tenus.is_empty())


func _suivre(numero: int, ecoule: float) -> void:
	var fiche: Dictionary = _tenus[numero]
	if not is_instance_valid(fiche["ennemi"]):
		_tenus.erase(numero)
		return
	var ennemi: Node3D = fiche["ennemi"]
	if not ennemi.est_vivant() or not ennemi.is_inside_tree():
		_lacher(ennemi, "il est mort" if not ennemi.est_vivant() else "il a quitté la carte", false)
		return
	fiche["reste"] -= ecoule
	if fiche["tient"] and ennemi.attire_par != self:
		_tenus.erase(numero)
		a_lache.emit(ennemi, "un autre allié l'a pris")
		return
	var fin := ""
	if fiche["reste"] <= 0.0:
		fin = fiche.get("fin", "la durée est finie")
	elif Bulle.distance_a_plat(corps.global_position, ennemi.global_position) > fiche["lache_m"]:
		fin = "%s est trop loin" % nom
	elif fiche["tient"] and not ennemi.tient_sa_cible():
		fin = "il a renoncé"
	if fin == "":
		if not fiche["tient"]:
			_essayer_de_prendre(fiche)
	elif not fiche["tient"]:
		_tenus.erase(numero)
	elif not ennemi.coup_en_cours():
		_lacher(ennemi, fin, false)


# Pas au milieu d'un coup : il le finit d'abord.
func _essayer_de_prendre(fiche: Dictionary) -> void:
	var ennemi: Node3D = fiche["ennemi"]
	if fiche["tient"] or ennemi.coup_en_cours() or Cibles.refus(ennemi) != "":
		return
	fiche["tient"] = true
	ennemi.prendre_pour_cible(self)
	_noter("%s s'en prend à %s : %s" % [_debug().id_et_lieu(ennemi), nom, fiche["pourquoi"]])
	a_attire.emit(ennemi)


func _lacher(ennemi: Node3D, pourquoi: String, aussitot: bool) -> void:
	_tenus.erase(ennemi.get_instance_id())
	if ennemi.attire_par != self:
		return
	ennemi.revenir_au_heros(aussitot)
	if ennemi.is_inside_tree() and ennemi.est_vivant():
		_noter("%s revient au héros : %s" % [_debug().id_et_lieu(ennemi), pourquoi])
	a_lache.emit(ennemi, pourquoi)


func _sur_pv_du_heros(pv: int, _maximum: int) -> void:
	if pv <= 0:
		lacher_tous("le héros est mort", true)


# --- Ce qu'un ennemi demande au combat de sa cible ------------------------------------------

func est_vivant() -> bool:
	return is_inside_tree() and is_instance_valid(corps) and is_instance_valid(vie) and vie.est_debout()


## Les ennemis comptent leurs coups en part de la vie du héros, avant son armure : il perd la
## même part de la sienne, divisée par sa solidité.
func recevoir_degats(montant: int, _imparable := false, attaque := "") -> void:
	var heros: int = get_node("/root/Joueur").personnage.pv_max_sans_equipement()
	recevoir_part_de_vie(float(montant) / maxi(heros, 1), attaque)


func recevoir_part_de_vie(part: float, attaque := "") -> void:
	if part <= 0.0 or not est_vivant():
		return
	var perdu := maxi(roundi(vie.pv_max * part / solidite), 1)
	_noter("%s reçoit %s : %d de vie en moins, il en reste %d sur %d" % [nom, attaque if attaque != "" else "un coup",
		perdu, maxi(vie.pv - perdu, 0), vie.pv_max])
	vie.recevoir(perdu, null)


func pare() -> bool:
	return false


func protege() -> bool:
	return false


func bouclier_leve() -> bool:
	return false


func bloque_le_coup() -> bool:
	return false


func inebranlable() -> bool:
	return true


func reduction_armure() -> float:
	return 0.0


func en_bond() -> bool:
	return false


func incante() -> bool:
	return false


## Là où une flèche qui vole de [param de] à [param a] le touche ; Vector3.INF : elle le manque.
func sur_la_ligne(de_: Vector3, a: Vector3) -> Vector3:
	if not est_vivant():
		return Vector3.INF
	var pieds := corps.global_position
	var points := Geometry3D.get_closest_points_between_segments(de_, a, pieds, pieds + Vector3.UP * hauteur)
	return points[0] if points[0].distance_to(points[1]) <= vie.rayon else Vector3.INF


func _debug() -> Node:
	return get_node("/root/Debug")


func _noter(quoi: String) -> void:
	if is_inside_tree():
		_debug().noter("cible", quoi)

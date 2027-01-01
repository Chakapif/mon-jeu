extends Node
## =============================================================================
## pouvoirs.gd — Les pouvoirs du chevalier, de l'elfe et du magicien (#239)
## =============================================================================
## Posé sous CombatJoueur par combat_joueur.gd, seulement si le système « styles »
## est allumé. CombatJoueur garde les recharges, la mana et les gestes ; ici :
##   - adapter() plie chaque capacité à l'arme, à la tenue et aux cartes ;
##   - appliquer() fait les effets propres aux styles : "eventail" (coup simple et
##     coup brutal), "hache_lancee", "charge", "teleportation", "bulle", "souffle",
##     "bond", "pique" (pique_de_l_elfe.gd), "esquive", "rocher" (rocher_de_feu.gd), et les
##     coups ultimes (ultimes.gd) ;
##   - la jauge de coup ultime se remplit ;
##   - quatre_coups.gd, avec son système, compte les coups de la touche 1.
## Le chevalier encaisse une attaque mortelle de dragon : voir encaisse.gd.
##
## On vise en se tournant, jamais avec un curseur : tout part là où regarde la
## caméra (direction_de_coup), sauf ce qui déplace le héros, qui suit sa course.
## Changer de tenue arrête le coup ultime et vide la jauge. Changer d'arme aussi, si la
## nouvelle a un autre coup ultime.

## La jauge de coup ultime a bougé (0 à 1).
signal jauge_change(part: float)
## La boule de feu instantanée est prête, ou ne l'est plus.
signal instantanee_change(prete: bool)

const ArriveeTeleportation := preload("res://scripts/arrivee_teleportation.gd")
const Brulure := preload("res://scripts/brulure.gd")
const Calques := preload("res://scripts/calques.gd")
const CoupDonne := preload("res://scripts/coup_donne.gd")
const CourseDeCharge := preload("res://scripts/course_de_charge.gd")
const Effets := preload("res://scripts/effets_sorts.gd")
const EffetsDanger := preload("res://scripts/effets_danger.gd")
const ElanCharge := preload("res://scripts/elan_charge.gd")
const Encaisse := preload("res://scripts/encaisse.gd")
const EffetsPersonnage := preload("res://scripts/effets_personnage.gd")
const Explosion := preload("res://scripts/explosion.gd")
const FrappesTalents := preload("res://scripts/frappes_talents.gd")
const HacheVolante := preload("res://scripts/hache_volante.gd")
const PiqueDeLElfe := preload("res://scripts/pique_de_l_elfe.gd")
const Projectile := preload("res://scripts/projectile.gd")
const ProtectionTotale := preload("res://scripts/protection_totale.gd")
const QuatreCoups := preload("res://scripts/quatre_coups.gd")
const RocherDeFeu := preload("res://scripts/rocher_de_feu.gd")
const RocherSuspendu := preload("res://scripts/rocher_suspendu.gd")
const Tourbillon := preload("res://scripts/tourbillon.gd")
const Ultimes := preload("res://scripts/ultimes.gd")
const ViseeDeZone := preload("res://scripts/visee_de_zone.gd")
const Viseur := preload("res://scripts/viseur.gd")
const BOULE := "boule_de_feu"
## La hache part et revient à hauteur de poitrine.
const HAUTEUR := Vector3(0.0, 1.1, 0.0)
const BLEU := Color(0.45, 0.75, 1.0)
const VIOLET := Color(0.75, 0.5, 1.0)
const VERT := Color(0.45, 1.0, 0.55)
const OR := Color(1.0, 0.82, 0.25)
const BULLE := "bouclier_magique"
const OPACITE_BULLE := 0.28
## La bulle, l'esquive et le bouclier levé clignotent pendant leur dernière seconde.
const DERNIERS_INSTANTS_S := 1.0
const CLIGNOTEMENT_S := 0.2
const OPACITE_REFLET := 0.5

var jauge := 0.0
var _en_retard := 0.0  # part de jauge gagnée sur un boss énorme, pas encore versée
var ultimes: Node
## Le second appui de la flèche explosive, son bruit et son image.
var frappes: Node
var pique: Node
var viseur: Node
var encaisse: Node
## Ce qui allume les touches 2 et 4, ou null si le système est éteint.
var quatre_coups: Node
## Le Rocher de feu pendant sa préparation, ou null de même.
var suspendu: Node

var _combat: Node
var _joueur: CharacterBody3D
var _donnees: Node            # l'autoload Joueur
var _style := ""
var _ultime := ""             # le coup ultime de ce qu'il porte
var _style_de_jauge := ""     # comment elle se remplit
var _part_de_recharge := 1.0  # celle que suivent les recharges en cours
var _portes: Array = []       # les objets qu'elles suivent, sort par sort
var _course: CourseDeCharge
var _protection: ProtectionTotale
var _traverses: Array = []         # corps que la charge, le piqué ou l'esquive ne heurte pas
var _bulle := 0.0
var _bulle_vue: MeshInstance3D
var _reflet_de_garde := _lueur(Color(BLEU, OPACITE_REFLET))
var _garde_eclairee := false
var _esquive := 0.0           # secondes d'esquive restantes
var _fiche_esquive := {}
var _fantome: StandardMaterial3D  # le héros pendant l'esquive
var _trainee: CPUParticles3D
var _fiche_bond := {}
var _bond := -1.0             # secondes depuis le départ du bond, -1 : aucun
var _fleches := {}            # par sort, tirées depuis sa dernière dorée
var _instantanee_dans := 0.0
var _vies := {}               # ennemi -> [pv, pv_max] vus la dernière fois


func _ready() -> void:
	_combat = get_parent()
	_joueur = _combat.get_parent()
	_donnees = get_node("/root/Joueur")
	_course = CourseDeCharge.new(_combat)
	_protection = ProtectionTotale.new(_joueur, _donnees.personnage)
	_style = Styles.style_de(_donnees.personnage.equipement)
	_ultime = Styles.ultime_de(_donnees.personnage.equipement)
	_style_de_jauge = Styles.style_de_la_jauge(_donnees.personnage.equipement)
	_part_de_recharge = Styles.part_de_recharge(_donnees)
	_portes = _donnees.personnage.equipement.objets_actifs()
	_donnees.style_change.connect(_sur_style_change)
	ultimes = Ultimes.new()
	ultimes.name = "Ultimes"
	add_child(ultimes)
	frappes = FrappesTalents.new()
	frappes.name = "Frappes"
	add_child(frappes)
	pique = PiqueDeLElfe.new()
	pique.name = "Pique"
	add_child(pique)
	viseur = Viseur.new()
	add_child(viseur)
	add_child(ElanCharge.new())
	encaisse = Encaisse.new()
	add_child(encaisse)
	add_child(EffetsPersonnage.new())
	if QuatreCoups.actif():
		quatre_coups = QuatreCoups.new()
		add_child(quatre_coups)
		suspendu = RocherSuspendu.new()
		add_child(suspendu)
	_reprendre_la_partie()
	get_tree().node_added.connect(_sur_noeud_ajoute)
	_observer_les_ennemis.call_deferred()


# --- Quitter et reprendre -----------------------------------------------------

## Ce qu'il attend encore, pour la partie enregistrée. {} : rien.
func _ce_qu_il_attend() -> Dictionary:
	var attentes := {"recharges": _combat.recharges_en_cours(), "jauge": jauge,
		"boule": maxf(_instantanee_dans, 0.0), "coups": _combat._charges}
	if quatre_coups != null:
		attentes["coups"] = quatre_coups.faits
		attentes["allume"] = quatre_coups.temps().x
		attentes["allumees"] = quatre_coups.allumees()
	return attentes if attentes.values().any(func(valeur: Variant) -> bool: return true if valeur else false) else {}


func _reprendre_la_partie() -> void:
	var quittee: Dictionary = _donnees.combat_a_reprendre
	_donnees.combat_a_reprendre = {}
	_donnees.lire_le_combat = _ce_qu_il_attend
	_combat.reprendre_les_recharges(quittee.get("recharges", {}))
	if quatre_coups != null:
		quatre_coups.reprendre(int(quittee.get("coups", 0)), quittee.get("allume", 0.0), quittee.get("allumees", []))
	else:
		_combat._charges = maxi(int(quittee.get("coups", 0)), 0)
	jauge = clampf(quittee.get("jauge", 0.0), 0.0, 1.0)
	_instantanee_dans = clampf(quittee.get("boule", 0.0), 0.0, _combat.ATTENTE_MAX_S)


# --- Ce que CombatJoueur demande ----------------------------------------------

## La capacité telle que ce héros la lance.
func adapter(capacite: Dictionary) -> Dictionary:
	if quatre_coups != null:
		capacite = quatre_coups.transformer(capacite)
	var c := capacite.duplicate()
	var arme: String = _donnees.personnage.equipement.obtenir("arme")
	c["delai_recharge"] = recharge(capacite)
	match c.get("effet", ""):
		"eventail", "hache_lancee":
			var rythme := Styles.rythme(arme) * _valeur("recharge_melee", 1.0)
			if rythme < 1.0:  # une arme lourde recharge plus lentement, son geste reste vif
				c["delai_impact"] = float(c["delai_impact"]) * rythme
				c["duree_action"] = float(c["duree_action"]) * rythme
			if c.has("portee"):
				c["portee"] = _valeur("portee_melee", c["portee"]) * ultimes.portee()
			if c.has("recul_par_couleur"):  # à mains nues, comme en blanc
				c["recul"] = float(c["recul_par_couleur"][Catalogue.obtenir_objet(arme).get("rarete", "commun")])
		"projectile", "eclair":
			if Styles.famille_de_capacite(c) == "arc":
				# Chaque arme a son geste de tir.
				var geste: String = Catalogue.obtenir_objet(arme).get("tenue", {}).get("tir", "")
				if geste != "":
					c["animation"] = geste
				c["son"] = Styles.reglages()["sons_des_tirs"].get(Styles.sans_rarete(arme), c.get("son", ""))
			else:
				if c.has("incantation_s"):
					c["incantation_s"] = _valeur("incantation", c["incantation_s"])
				if c.has("rayon_explosion"):
					c["rayon_explosion"] = _valeur("rayon_magie", c["rayon_explosion"])
		"pique":
			if c.has("plongeons"):
				c["plongeons"] = roundi(_valeur("plongeons", c["plongeons"]))
		"rocher":  # la robe et l'anneau ne pressent que la boule de feu, la carte tous les sorts
			c["incantation_s"] = _donnees.ameliorations.valeur("incantation", c["incantation_s"])
			c["rayon_explosion"] = _valeur("rayon_magie", c["rayon_explosion"])
			if _valeur("aspiration_du_rocher", 0.0) < 1.0:  # sans la carte, il n'attire personne
				c.erase("aspiration")
	if c.get("id", "") == BOULE and instantanee_prete():
		c["incantation_s"] = 0.0
		c["annulee_en_bougeant"] = false
		c["delai_impact"] = 0.1
		c["instantanee"] = true
	return c


## La recharge de [param capacite] si elle partait maintenant.
func recharge(capacite: Dictionary) -> float:
	_suivre_l_equipement()
	return Styles.recharge(_donnees, capacite)


# Un anneau, une robe de couleur ou un bouclier rond mis ou ôté en pleine recharge ne
# compte que pour le temps où il est porté.
func _suivre_l_equipement() -> void:
	var part := Styles.part_de_recharge(_donnees)
	if part != _part_de_recharge:
		_combat.etirer_les_recharges(part / _part_de_recharge)
		_part_de_recharge = part
	var portes: Array = _donnees.personnage.equipement.objets_actifs()
	if portes != _portes:
		var avant := _portes
		_portes = portes
		_combat.etirer_chaque_recharge(func(id: String) -> float:
			return Styles.part_du_sort(id, portes) / Styles.part_du_sort(id, avant))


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
			_charger(capacite, _direction_de_course())
		"teleportation":
			_se_teleporter(capacite)
		"bulle":
			_lever_la_bulle(float(capacite["duree"]))
		"bond":
			_bondir(capacite)
		"pique":
			pique.partir(capacite)
		"esquive":
			_esquiver(capacite)
		"souffle":
			_souffler(capacite)
		"tourbillon":
			var tourbillon := Tourbillon.new()
			tourbillon.capacite = capacite
			tourbillon.position = _joueur.global_position
			_joueur.get_parent().add_child(tourbillon)
		"rocher":
			_faire_tomber_le_rocher(capacite)
		"geant", "pluie_fleches", "pluie_meteores":
			_vider_la_jauge()
			ultimes.commencer(capacite)
		_:
			return false
	return true


## « fois » : une touche allumée (quatre_coups.gd).
func degats(base: int, capacite: Dictionary) -> int:
	return maxi(roundi(Styles.degats(_donnees, base, capacite) * ultimes.facteur_degats() * float(capacite.get("fois", 1.0))), 1)


## Part des dégâts qui passe encore, armure déjà comptée.
func part_recue() -> float:
	return Styles.part_des_cartes_d_armure(_donnees) * part_du_moment()


## Ce que la charge et le Géant laissent passer.
func part_du_moment() -> float:
	var part: float = ultimes.facteur_recus()
	return part * float(_course.fiche["facteur_recus"]) if en_charge() else part


## La bulle du magicien et l'esquive de l'elfe arrêtent tout.
func protege() -> bool:
	return _bulle > 0.0 or en_esquive()


func en_esquive() -> bool:
	return _esquive > 0.0


## Par combien il court plus vite, cartes déjà comptées, ou moins vite s'il prépare un sort lourd.
func facteur_vitesse() -> float:
	return float(_fiche_esquive["facteur_vitesse"]) if en_esquive() else float(_combat._incantation.get("facteur_vitesse", 1.0))


func en_bond() -> bool:
	return _bond >= 0.0


## Par combien ce sort revient plus vite en ce moment : en plein bond, le premier de l'arme.
func allure_de_recharge(id: String) -> float:
	return float(_fiche_bond["facteur_cadence"]) if en_bond() and Styles.est_un_coup_de_base(id) else 1.0


## Vrai quand le bond a assez duré pour que le saut ordinaire soit fini.
func plane() -> bool:
	return _bond > 1.0 and _joueur.chute_max > 0.0


func en_charge() -> bool:
	return _course.en_cours()


## La charge, ou la traversée de l'elfe : le même élan, sans aucune protection.
func en_elan() -> bool:
	return _course.en_cours()


## La capacité « charge » en cours, {} sinon.
func capacite_de_charge() -> Dictionary:
	return _course.fiche


func ultime_en_cours() -> String:
	return ultimes.en_cours() if ultimes != null else ""


## Mort, changement de tenue, carte quittée : plus rien ne reste en l'air.
func tout_arreter() -> void:
	finir_la_charge()
	finir_le_bond()
	pique.arreter()
	_finir_l_esquive()
	_baisser_la_bulle()
	_fleches.clear()
	encaisse.finir()
	ultimes.arreter()
	_vider_la_jauge()
	if quatre_coups != null:
		quatre_coups.remettre_a_zero()


# --- Viser -------------------------------------------------------------------

## Là où regarde la caméra, à plat ; vers l'ennemi désigné s'il est tout près.
func direction_de_coup(portee := 0.0) -> Vector3:
	var designe: Node3D = _combat._cible_du_clic()
	if designe != null and portee > 0.0 and _combat._a_portee(designe, portee + 1.0, 4.0):
		var vers := designe.global_position - _joueur.global_position
		vers.y = 0.0
		if vers.length() > 0.1:
			return vers.normalized()
	return ViseeDeZone.direction_de_la_camera(_joueur)


# Là où le héros court ; sinon devant lui.
func _direction_de_course() -> Vector3:
	var demandee: Vector3 = _joueur.direction_demandee()
	return demandee if demandee != Vector3.ZERO else _joueur.devant()


## Tous ceux qu'un coup de zone peut toucher. Une créature neutre ne se frappe
## que si on l'a désignée : un moulinet ne réveille pas le dragon.
func ennemis_atteignables() -> Array:
	return ViseeDeZone.atteignables(_combat)


## Ceux qui sont dans l'éventail. Un gros corps compte dès que son bord y est.
func ennemis_devant(direction: Vector3, portee: float, demi_angle: float, hauteur: float) -> Array:
	return ViseeDeZone.devant(_combat, direction, portee, demi_angle, hauteur)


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
		if quatre_coups != null:
			quatre_coups.compter(capacite, quatre_coups.serie())
		if _style_de_jauge == "guerrier":
			_remplir(float(Styles.reglages()["jauge"]["par_coup"]) * touches.size())


func _depuis_le_heros(ennemi: Node3D, sinon: Vector3) -> Vector3:
	var vers := ennemi.global_position - _joueur.global_position
	vers.y = 0.0
	return vers.normalized() if vers.length() > 0.2 else sinon


func _toucher(ennemi: Node3D, capacite: Dictionary, force: int, direction: Vector3) -> void:
	get_node("/root/Debug").annoncer_coup(capacite["id"], capacite.get("lancer", {}))
	CoupDonne.porter(ennemi, roundi(force * Styles.facteur_contre(_donnees, ennemi)))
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
	hache.lancer = capacite.get("lancer", {})
	hache.chemin_modele = capacite["modele"]
	hache.rebonds = capacite.get("rebonds", 0)
	hache.portee_rebond = capacite.get("portee_rebond_m", 0.0)
	hache.passages = capacite.get("passages", 0)
	hache.heros = _joueur
	hache.ennemis = ennemis_atteignables
	hache.position = _joueur.global_position + HAUTEUR
	_joueur.get_parent().add_child(hache)


# --- La charge ----------------------------------------------------------------

func _charger(capacite: Dictionary, direction: Vector3) -> void:
	_course.partir(capacite, direction)
	_traverser_la_foule()


# À travers la foule, mais pas ce que rien n'ébranle : dragons et gardiens.
func _traverser_la_foule() -> void:
	for ennemi in get_tree().get_nodes_in_group("ennemis"):
		if ennemi is PhysicsBody3D and not ennemi in _traverses and ennemi.has_method("repoussable") and ennemi.repoussable():
			_joueur.add_collision_exception_with(ennemi)
			_traverses.append(ennemi)


# Bondir en esquivant : la foule redevient solide quand les deux sont finis.
func _ne_plus_traverser() -> void:
	if en_charge() or en_bond() or en_esquive() or pique.en_cours():
		return
	for ennemi in _traverses:
		if is_instance_valid(ennemi):
			_joueur.remove_collision_exception_with(ennemi)
	_traverses = []


func _avancer_la_charge(delta: float) -> void:
	var force := degats(int(_course.fiche["degats"]), _course.fiche)
	if not _course.avancer(delta, ennemis_atteignables(), func(ennemi: Node3D, sens: Vector3) -> void:
			_toucher(ennemi, _course.fiche, force, sens)):
		finir_la_charge()


func finir_la_charge() -> void:
	if not en_charge():
		return
	_course.finir()
	_ne_plus_traverser()


# --- Baiser de dragon ---------------------------------------------------------

# D'un coup, sans cible : tous ceux de l'éventail, une fois chacun.
func _souffler(capacite: Dictionary) -> void:
	var direction := direction_de_coup()
	_combat.regarder(direction)
	var force := degats(int(capacite["degats"]), capacite)
	var touches := ennemis_dans_le_souffle(capacite, direction)
	for ennemi: Node3D in touches:
		_toucher(ennemi, capacite, force, direction)
		if capacite.has("brule_s"):
			Brulure.poser(ennemi, roundi(force * Styles.facteur_contre(_donnees, ennemi) * float(capacite["brule_part"])), capacite["brule_s"],
				capacite["brule_pas_s"], Color(capacite["couleur"]), capacite["id"], capacite.get("lancer", {}))
	EffetsDanger.baiser_de_dragon(_joueur, direction, capacite["portee"], capacite["demi_angle"], capacite["largeur_pres"], Color(capacite["couleur"]))
	Projectile.journaliser(get_tree(), capacite["id"], null, touches.map(func(e: Node3D) -> Array:
		return [e, roundi(force * Styles.facteur_contre(_donnees, e)), _combat._distance(e)]))


## Ceux que le souffle atteint : dans l'éventail ou juste devant, et en vue.
func ennemis_dans_le_souffle(capacite: Dictionary, direction: Vector3) -> Array:
	var portee := float(capacite["portee"])
	var hauteur := float(capacite["hauteur_max"])
	var devant := ennemis_devant(direction, portee, capacite["demi_angle"], hauteur)
	var cote := direction.cross(Vector3.UP)
	return ennemis_atteignables().filter(func(e: Node3D) -> bool:
		var vers := e.global_position - _joueur.global_position
		var tout_pres: bool = vers.dot(direction) > 0.0 and absf(vers.dot(cote)) <= float(capacite["largeur_pres"])
		return (e in devant or tout_pres and _combat._a_portee(e, portee, hauteur)) and _expose(e))


# En vue, au moins par la tête.
func _expose(ennemi: Node3D) -> bool:
	return _combat._en_vue(ennemi) or Explosion.voit(_joueur.get_parent(), _joueur.global_position + Explosion.HAUTEUR_TETE,
		ennemi.global_position + Explosion.HAUTEUR_TETE, ennemi)


# --- Rocher de feu ------------------------------------------------------------

func _faire_tomber_le_rocher(capacite: Dictionary) -> void:
	var vise: Dictionary = viseur.viser(capacite)
	_combat.regarder(vise["direction"])
	var rocher := RocherDeFeu.new()
	rocher.fiche = capacite
	rocher.force = degats(int(capacite["degats"]), capacite)
	rocher.part_de = func(ennemi: Node3D) -> float: return Styles.facteur_contre(_donnees, ennemi)
	rocher.cibles = ennemis_atteignables
	if suspendu != null:
		rocher.depart = suspendu.lacher()
	rocher.en_l_air = vise["en_l_air"]
	# Il éclate un mètre au-dessus de son point : au milieu du corps de celui qui vole.
	rocher.position = vise["point"] - (Vector3.UP if vise["en_l_air"] else Vector3.ZERO)
	_joueur.get_parent().add_child(rocher)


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


## Où mène une téléportation (arrivee_teleportation.gd).
func point_d_arrivee(direction: Vector3, distance: float) -> Vector3:
	return ArriveeTeleportation.chercher(_joueur, direction, distance)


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

## Rien ne touche le héros pendant [param duree] secondes, comme sous la bulle.
func proteger(duree: float) -> void:
	_lever_la_bulle(maxf(duree, _bulle))


func _lever_la_bulle(duree: float) -> void:
	_baisser_la_bulle()
	_bulle = duree
	_protection.commencer()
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
	_protection.finir()
	if is_instance_valid(_bulle_vue):
		_bulle_vue.queue_free()
	_bulle_vue = null


func _faire_vivre_la_bulle(delta: float) -> void:
	_bulle -= delta
	if _bulle <= 0.0:
		_baisser_la_bulle()
		return
	_protection.tenir()
	# Après la recharge, que CombatJoueur vient d'écrire : la case dit ce qui reste.
	_combat._signaler_case(BULLE, _bulle)
	_bulle_vue.mesh.material.albedo_color.a = OPACITE_BULLE * (0.25 if _clignote(_bulle) else 1.0)


# Vrai une moitié du temps pendant la dernière des [param reste] secondes d'une protection.
static func _clignote(reste: float) -> bool:
	return reste > 0.0 and reste < DERNIERS_INSTANTS_S and fmod(reste, CLIGNOTEMENT_S) < CLIGNOTEMENT_S / 2.0


# La carte quittée sous la bulle ou en esquivant : la protection ne suit pas le héros.
func _exit_tree() -> void:
	_donnees.personnage.protege = false


# --- Une flèche de la pluie de flèches ---------------------------------------------

## Droit devant dans [param direction], ou sur [param cible], qu'elle suit jusqu'à deux
## fois sa portée.
func tirer_une_fleche(capacite: Dictionary, direction: Vector3, cible: Node3D) -> void:
	var fleche := Projectile.new()
	var depart := _joueur.global_position + Vector3(randf_range(-0.3, 0.3), 1.25 + randf_range(-0.2, 0.3), randf_range(-0.3, 0.3))
	if cible != null:
		fleche.cible = cible
		fleche.distance_guidee = float(capacite["portee"]) * 2.0
		direction = (cible.global_position + Vector3.UP - depart).normalized()
	fleche.direction = direction
	fleche.vitesse = capacite["vitesse_projectile"]
	fleche.portee = capacite["portee"]
	fleche.degats = degats(int(capacite["degats"]), capacite)
	fleche.contre = Styles.contre(_donnees)
	fleche.chemin_modele = capacite["modele"]
	fleche.son = "arbalete"
	fleche.sort = capacite["id"]
	fleche.tireur = _joueur.get_rid()
	fleche.add_to_group("projectiles_joueur")
	fleche.position = depart
	_joueur.get_parent().add_child(fleche)


# --- La flèche dorée ----------------------------------------------------------------

## À appeler pour chaque flèche ou boule de feu tirée une à une, touchée ou non : vrai
## si c'est une dorée. Il faut la cape. Chaque sort a son compte : sinon les tirs
## automatiques de l'arc décideraient si la touche 1 est dorée toujours, ou jamais.
func compter_un_tir(capacite: Dictionary) -> bool:
	var une_sur := Styles.un_tir_dore_sur(_donnees, capacite)
	if une_sur == 0:
		return false
	var id: String = capacite["id"]
	_fleches[id] = _fleches.get(id, 0) + 1
	if _fleches[id] < une_sur:
		return false
	_fleches[id] = 0
	return true


## Plus grosse, en or, avec une traînée et un éclat à l'impact : on la reconnaît d'un
## coup d'œil. Elle fait déjà le double, donc jamais de critique en plus. L'explosion
## d'une boule de feu ne change pas. À appeler avant de la poser dans la scène.
func dorer(fleche: Node3D) -> void:
	fleche.degats = roundi(fleche.degats * float(Styles.reglages()["fleche_doree"]["facteur"]))
	fleche.critiquable = false
	fleche.add_to_group("fleches_dorees")
	fleche.ready.connect(func() -> void:
		for maillage: MeshInstance3D in fleche.find_children("*", "MeshInstance3D", true, false):
			maillage.material_override = _lueur(OR)
		for enfant: Node3D in fleche.get_children():
			enfant.scale *= 1.5
		fleche.add_child(_trainee_de(OR, 40, 0.16)))
	fleche.arrive.connect(func(point: Vector3) -> void: Effets.etincelle(_joueur.get_parent(), point))
	get_node("/root/Sons").jouer("fleche_doree", _joueur.global_position)


# Des éclats lumineux qui restent derrière ce qui bouge.
static func _trainee_de(couleur: Color, nombre: int, cote: float) -> CPUParticles3D:
	var eclat := BoxMesh.new()
	eclat.size = Vector3.ONE * cote
	eclat.material = _lueur(couleur)
	var trainee := CPUParticles3D.new()
	trainee.mesh = eclat
	trainee.amount = nombre
	trainee.lifetime = 0.45
	trainee.local_coords = false
	trainee.spread = 180.0
	trainee.gravity = Vector3.ZERO
	trainee.initial_velocity_min = 0.2
	trainee.initial_velocity_max = 0.8
	trainee.scale_amount_min = 0.3
	trainee.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return trainee


# --- Bond de géant ------------------------------------------------------------------

# Le sommet est toujours à la même hauteur au-dessus du sol sous ses pieds, même
# lancé en l'air : plus haut que ça, il n'y a que la chute lente.
func _bondir(capacite: Dictionary) -> void:
	pique.arreter()
	var manque := float(capacite["hauteur"]) - _hauteur_sous_les_pieds()
	_joueur.chute_max = float(capacite["chute_m_s"])
	_s_envoler(manque, capacite)
	EffetsDanger.poussiere_ronde(_joueur, 0.4, 2.0, 0.8)


## Après le piqué : un bond de [param hauteur] mètres, sans la chute lente ni la cadence du
## bond de géant, et sans toucher à sa recharge. Il a touché le sol : ses sauts reviennent.
func rebondir(hauteur: float) -> void:
	_joueur.rendre_les_sauts()
	_s_envoler(hauteur, {"facteur_cadence": 1.0})


func _s_envoler(hauteur: float, fiche: Dictionary) -> void:
	if hauteur > 0.0:
		_joueur.s_elancer(sqrt(2.0 * _joueur.gravite * hauteur))
	_bond = 0.0
	_fiche_bond = fiche
	_traverser_la_foule()  # sinon il resterait debout sur les têtes


func _hauteur_sous_les_pieds() -> float:
	var pieds := _joueur.global_position
	var sol := _joueur.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(
		pieds + Vector3.UP * 0.3, pieds + Vector3.DOWN * 200.0, Calques.DECOR, [_joueur.get_rid()]))
	return INF if sol.is_empty() else pieds.y - (sol.position as Vector3).y


func _suivre_le_bond(delta: float) -> void:
	_bond += delta
	_traverser_la_foule()
	if _joueur.get_node("VolPlane").actif() or _bond > 0.1 and _joueur.is_on_floor():
		finir_le_bond()


func finir_le_bond() -> void:
	if not en_bond():
		return
	_bond = -1.0
	_joueur.chute_max = 0.0
	_ne_plus_traverser()
	_joueur.reprendre_animation()


# --- Esquive ------------------------------------------------------------------------

func _esquiver(capacite: Dictionary) -> void:
	_finir_l_esquive()
	_fiche_esquive = capacite
	_esquive = float(capacite["duree"])
	_protection.commencer()
	_traverser_la_foule()
	_fantome = _lueur(Color(VERT, 0.45))
	_habiller_de(_fantome)
	_trainee = _trainee_de(Color(VERT, 0.7), 60, 0.2)
	_trainee.position = HAUTEUR
	_joueur.add_child(_trainee)


func _finir_l_esquive() -> void:
	if not en_esquive():
		return
	_esquive = 0.0
	_protection.finir()
	_ne_plus_traverser()
	_habiller_de(null)
	if is_instance_valid(_trainee):
		_trainee.queue_free()


func _habiller_de(matiere: Material) -> void:
	for maillage: MeshInstance3D in _joueur.get_node("Knight").find_children("*", "MeshInstance3D", true, false):
		maillage.material_override = matiere


func _faire_vivre_l_esquive(delta: float) -> void:
	if _esquive <= delta:
		_finir_l_esquive()
		return
	_esquive -= delta
	# Ceux qui apparaissent en route aussi.
	_protection.tenir()
	_traverser_la_foule()
	_combat._signaler_case(_fiche_esquive["id"], _esquive)
	_fantome.albedo_color.a = 0.15 if _clignote(_esquive) else 0.45


# --- Bouclier levé ------------------------------------------------------------------

# De dos, son corps cache le bouclier : c'est tout le héros qui clignote. La parade aussi.
# Un autre éclat (le coup encaissé, la dague) garde sa place.
func _prevenir_la_fin_de_garde() -> void:
	var eclairee := _clignote(_combat._bouclier)
	if eclairee == _garde_eclairee:
		return
	_garde_eclairee = eclairee
	for maille: MeshInstance3D in _joueur.get_node("Knight").find_children("*", "MeshInstance3D", true, false):
		if eclairee and maille.material_overlay == null:
			maille.material_overlay = _reflet_de_garde
		elif not eclairee and maille.material_overlay == _reflet_de_garde:
			maille.material_overlay = null


# --- Boule de feu instantanée ---------------------------------------------------

## Avec la robe, une boule de feu part sans préparation de temps en temps.
func instantanee_prete() -> bool:
	return _style == "mage" and _instantanee_dans <= 0.0


## Appelé par CombatJoueur quand une capacité est partie.
func noter_le_depart(capacite: Dictionary) -> void:
	if capacite.get("instantanee", false):
		_instantanee_dans = Styles.boule_instantanee_s(_donnees.personnage.equipement.obtenir("torse"))
		instantanee_change.emit(false)


# --- La jauge -----------------------------------------------------------------

func _remplir(part: float) -> void:
	if ultimes.en_cours() != "" or part <= 0.0 or jauge >= 1.0:
		return
	jauge = minf(jauge + part / _valeur("temps_ultime", 1.0), 1.0)
	jauge_change.emit(jauge)


## Pour essayer : /ulti.
func remplir_la_jauge() -> void:
	_remplir(1.0)


func _vider_la_jauge() -> void:
	jauge = 0.0
	_en_retard = 0.0
	jauge_change.emit(jauge)


# Épée, hache ou dague : la foule autour de lui la fait monter, plus vite si elle est dense.
func _monter_dans_la_foule(delta: float) -> void:
	if _style_de_jauge != "guerrier" or jauge >= 1.0 or not _combat.est_vivant():
		return
	var reglages: Dictionary = Styles.reglages()["jauge"]
	var proches := ennemis_atteignables().filter(func(e: Node3D) -> bool:
		return _combat._distance(e) <= float(reglages["rayon_m"]) \
			and absf(e.global_position.y - _joueur.global_position.y) < 4.0).size()
	if proches >= int(reglages["nombre"]):
		_remplir(float(reglages["par_ennemi_s"]) * proches * delta)


# Arc, arbalète ou bâton : chaque point de vie retiré compte, en part de la vie de
# l'ennemi (« vie_comptee_max » au plus). Un squelette en vaut un peu, le dragon
# plusieurs jauges.
func _observer_les_ennemis() -> void:
	if not is_inside_tree():
		return  # appel différé : la carte a été quittée dans la même image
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
	var suivi := _sur_pv_ennemi.bind(id, str(noeud.donnees.get("famille", "")))
	if personnage.pv_change.is_connected(suivi):
		return  # sorti de la carte puis revenu : il est déjà suivi
	personnage.pv_change.connect(suivi)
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
	if not _style_de_jauge in ["elfe", "mage"]:
		return
	var reglages: Dictionary = Styles.reglages()["jauge"]
	var poids := float(reglages["par_vie"].get(famille, reglages["par_vie_defaut"]))
	# Un boss énorme demanderait des minutes de tir pour un seul coup ultime.
	var plafonds: Dictionary = reglages["vie_comptee_max"].get(famille, {})
	var comptee := pv_max
	if plafonds.has(_style_de_jauge):
		comptee = mini(pv_max, _donnees.personnage.degats_au_niveau(int(plafonds[_style_de_jauge])))
	var ennemi := instance_from_id(id) as Node
	if ennemi != null and ennemi.has_meta(&"sans_jauge"):
		return  # ce n'est pas le héros qui l'a blessé (foule_de_coin.gd, gardien_d_epreuve.gd)
	# Un coup qui vaut plus en plein vol (dragon_cible.gd) ne remplit pas la jauge plus vite.
	var fois := float(ennemi.get("fois")) if ennemi != null and "fois" in ennemi else 1.0
	var part := poids * (avant.x - pv) / fois / maxf(comptee, 1.0)
	if comptee < pv_max:
		_en_retard = minf(_en_retard + part, float(reglages["retard_max"]))
	else:
		_remplir(part)


# Contre un boss énorme, ni une arme orange, ni les cartes, ni un critique ne font
# passer la jauge devant celle du chevalier : elle reçoit ses gains peu à peu.
func _verser_le_retard(delta: float) -> void:
	if _en_retard <= 0.0:
		return
	if jauge >= 1.0 or ultimes.en_cours() != "":
		_en_retard = 0.0
		return
	var couleur: String = Catalogue.obtenir_objet(_donnees.personnage.equipement.obtenir("arme"))["rarete"]
	var delais: Dictionary = Styles.reglages()["jauge"]["secondes_min"]
	var part := minf(_en_retard, delta / float(delais.get(couleur, delais["commun"])))
	_en_retard -= part
	_remplir(part)


# --- Le temps qui passe ---------------------------------------------------------

func _physics_process(delta: float) -> void:
	if en_charge():
		_avancer_la_charge(delta)
	if _bulle > 0.0:
		_faire_vivre_la_bulle(delta)
	if en_esquive():
		_faire_vivre_l_esquive(delta)
	_prevenir_la_fin_de_garde()
	if en_bond():
		_suivre_le_bond(delta)
	if _instantanee_dans > 0.0:
		_instantanee_dans -= delta
		if _instantanee_dans <= 0.0 and _style == "mage":
			instantanee_change.emit(true)
	_monter_dans_la_foule(delta)
	_verser_le_retard(delta)


func _sur_style_change() -> void:
	_suivre_l_equipement()
	if quatre_coups != null:
		quatre_coups.suivre_l_equipement()
	var nouveau := Styles.style_de(_donnees.personnage.equipement)
	if nouveau != _style:
		_style = nouveau
		tout_arreter()
	elif not Styles.set_complet(_donnees):
		encaisse.finir()
	var ultime := Styles.ultime_de(_donnees.personnage.equipement)
	if ultime != _ultime:
		_ultime = ultime
		ultimes.arreter()
		_vider_la_jauge()
	_style_de_jauge = Styles.style_de_la_jauge(_donnees.personnage.equipement)
	# Sans sa cuirasse, son bouclier ou son niveau, il ne tient plus la garde. La
	# recharge part, comme à la fin d'une garde.
	if _combat.bouclier_leve() and not _combat._blocage["id"] in _donnees.personnage.sorts.obtenir_barre():
		_combat._baisser_le_bouclier()
	instantanee_change.emit(instantanee_prete() and BOULE in _donnees.personnage.sorts.obtenir_barre())


func _valeur(nom: String, base: float) -> float:
	return Styles.valeur(_donnees, nom, base)

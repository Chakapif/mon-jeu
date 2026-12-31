extends "res://scripts/ultimes.gd"
## =============================================================================
## ultimes_talents.gd — Les coups ultimes de l'arbre de talents (#239)
## =============================================================================
## Enfant de sorts_talents.gd (carte d'essai). Reprend ultimes.gd, de Jeanzantest, sans
## sa jauge : une longue recharge et de la mana, comme les autres sorts de l'arbre.
## Tous les nombres sont dans capacites.json. Ce qui change :
##   geant_chevalier      colosse, onde de choc : talents_epee.gd
##   pluie_fleches_elfe   il tire à toute vitesse, droit devant : une flèche par salve et par
##                        ennemi du cône, jamais plus : seul face à un boss, elle ne fait
##                        pas trois fois plus mal ;
##                        ni autre attaque ni autre sort, mais il court, pare et esquive
##                        Barrage (talents.json) : sur place, toutes sur un seul ennemi
##                        Dégâts des deux pluies : un coup, son % de l'attaque (force_des_sorts.json)
##   pluie_meteores_mage  le cercle se place pendant l'incantation, puis ne bouge plus ;
##                        chaque point de chute se voit avant (meteore_du_heros.gd)
## Ce qu'on voit d'autre est dans signes_ultimes.gd, qui suit les signaux.

signal commence(effet: String)
signal fini(effet: String)
## Une flèche de la pluie part ; [param cible] : null, elle est perdue.
signal decochee(fleche: Node3D, cible: Node3D)

const Meteore := preload("res://scripts/meteore_du_heros.gd")
const Projectile := preload("res://scripts/projectile.gd")
const Rafale := preload("res://scripts/geste_de_rafale.gd")
const Signes := preload("res://scripts/signes_ultimes.gd")
const RegleUltimes := preload("res://scripts/regle_ultimes.gd")
const EffetsSorts := preload("res://scripts/effets_sorts.gd")
## En réaliste, là où beaux_sorts.gd est en place. Chargé seulement là.
const SIGNES_REELS := "res://scripts/sorts_heros/signes_ultimes.gd"

const GEANT := "geant"
const FLECHES := "pluie_fleches"
const METEORES := "pluie_meteores"
const NOMS := {GEANT: "géant", FLECHES: "pluie de flèches", METEORES: "pluie de météores"}
## Ce qui reste permis sous la pluie de flèches : se protéger.
const PERMIS_SOUS_LES_FLECHES := ["blocage", "dash"]
## Moins d'ennemis que cela dans le cône : des flèches perdues complètent la salve.
const FLECHES_MIN := 3
## Secondes avant que l'arme reparte seule, après la pluie de flèches.
const REPRISE_S := 0.3
## Les météores se répartissent jusqu'à cette part du rayon, en tournant de cet angle.
const ETALEMENT := 0.8
const TOUR := 2.4
## Sable et craie, pas le rouge des dangers : rien ici ne menace le héros.
const SABLE := Color(0.86, 0.79, 0.62, 0.2)
const CRAIE := Color(0.95, 0.89, 0.74, 0.7)

var _centre := Vector3.ZERO  # du cercle des météores
var _rayon_du_cercle := 0.0  # gardé : les derniers tombent après la fin du sort
var _force := 0.0            # dégâts d'un coup sur la cible principale, fixés au lancement
var _principale: Node3D      # elle prend tout ; les autres, une part
var _pris := {}              # combien de météores chacun a déjà pris
var _barrage := false         # pluie de flèches : tout sur un seul ennemi, planté sur place
var _file: Array = []        # ceux qui attendent leur flèche de cette salve ; null : perdue
var _servis: Array = []      # les ennemis de cette salve
var _entre_deux := 0.0       # secondes entre deux flèches de cette salve
var _en_rafale := false      # son geste de tir tourne


func _ready() -> void:
	super()
	_couleur_zone = SABLE
	_couleur_bord = CRAIE
	_poser_les_signes.call_deferred()
	_donnees.personnage.sorts.change.connect(_sur_sorts_changes)
	# Une esquive ou une parade prend le geste : il reprend à la flèche suivante.
	_combat.capacite_lancee.connect(func(_c: Dictionary) -> void: _en_rafale = false)


# Une fois la scène en place, comme dans sorts_talents.gd.
func _poser_les_signes() -> void:
	if is_inside_tree():
		add_child((load(SIGNES_REELS) if EffetsSorts.beaux_sorts(self) != null else Signes).new())


# --- Ce que CombatJoueur demande ----------------------------------------------

## Pourquoi [param capacite] ne part pas pendant un coup ultime ("" : elle part).
func retient(capacite: Dictionary) -> String:
	var effet: String = capacite.get("effet", "")
	if en_cours() == FLECHES and not effet in PERMIS_SOUS_LES_FLECHES:
		return "Pluie de flèches en cours"
	return ""


func commencer(capacite: Dictionary) -> void:
	super(capacite)
	_file = []
	_en_rafale = false
	match en_cours():
		GEANT:
			_donnees.personnage.force_du_moment = facteur_degats()
		FLECHES:
			_retenir_l_arme(_restant)
			_force = _donnees.degats_du_sort(int(_capacite["degats"]), _capacite, _combat.bonus_degats)
			_principale = null
			_barrage = _donnees.talents.permet("barrage")
			if _barrage:
				_capacite["salve_s"] = float(_capacite["salve_s"]) * _donnees.talents.reglage("barrage", "salve_part")
				_force *= _donnees.talents.reglage("barrage", "degats_part")
				_noter("barrage : un seul ennemi, sur place")
		METEORES:
			_centre = _devant_lui(_capacite)
			_rayon_du_cercle = float(_capacite["rayon"])
			_pris = {}
			_force = _donnees.degats_du_sort(int(_capacite["degats"]), _capacite, _combat.bonus_degats)
			_principale = null
			if _donnees.talents.permet("astre"):
				_force *= _donnees.talents.reglage("astre", "fois")
	_noter("%s : %.0f s" % [NOMS[en_cours()], _restant])
	commence.emit(en_cours())


func arreter() -> void:
	var effet := en_cours()
	if effet == "":
		return
	var id: String = _capacite["id"]
	var coupee := _restant > 0.0  # à son heure, le geste finit seul
	_barrage = false
	super()
	match effet:
		GEANT:
			_donnees.personnage.force_du_moment = 1.0
		FLECHES:
			_retenir_l_arme(0.0)
			if coupee:
				_couper_la_rafale()
			_en_rafale = false
	_combat._signaler_case(id, _combat.recharge_restante(id))
	_noter("%s : fini" % NOMS[effet])
	fini.emit(effet)


func _physics_process(delta: float) -> void:
	if _en_rafale and Etourdissement.est_etourdi(_joueur):
		_couper_la_rafale()
	super(delta)
	if en_cours() != "":
		# Après la recharge, que CombatJoueur vient d'écrire : la case dit ce qui reste.
		_combat._signaler_case(_capacite["id"], _restant)


# Sa tenue changée, il ne connaît plus ce sort.
func _sur_sorts_changes() -> void:
	if en_cours() != "" and not _donnees.personnage.sorts.connait(_capacite["id"]):
		arreter()


# L'arme ne frappe pas seule pendant [param secondes] : elle est déjà prise.
func _retenir_l_arme(secondes: float) -> void:
	var automatique := _combat.get_node_or_null("CoupAutomatique")
	if automatique != null:
		automatique._attente = secondes if secondes > 0.0 else minf(automatique._attente, REPRISE_S)


# --- Pluie de flèches ----------------------------------------------------------

# Chaque ennemi du cône a la sienne ; la salve suivante attend que tous soient servis.
func _une_fleche(direction: Vector3) -> void:
	if _pouvoirs.frappes.refus(_capacite) != "":  # il a changé d'arme
		arreter()
		return
	if _file.is_empty():
		_file = _dans_le_cone(direction)
		_servis = _file.duplicate()
		while _file.size() < (1 if _barrage else FLECHES_MIN):
			_file.append(null)
		_entre_deux = float(_capacite["salve_s"]) / _file.size()
	_salve += _entre_deux
	var vise = _file.pop_front()  # peut être libéré depuis : sans type
	_rang += 1
	_decocher(direction, vise if is_instance_valid(vise) and vise.est_vivant() else null)
	_geste_de_tir()


## Vrai tant qu'il tire en barrage : il ne marche pas.
func en_barrage() -> bool:
	return _barrage and en_cours() == FLECHES


# En barrage : la cible choisie, sinon le plus proche devant lui, et personne d'autre.
func _dans_le_cone(direction: Vector3) -> Array:
	if not _barrage:
		return super(direction)
	var choisie: Node3D = _combat._cible_du_clic()
	if choisie != null and choisie.est_vivant() and _combat._en_vue(choisie) \
			and _combat._distance(choisie) <= float(_capacite["portee"]):
		return [choisie]
	return super(direction).slice(0, 1)


# Une flèche perdue ne touche que le décor : sinon un ennemi seul les prendrait toutes.
func _decocher(direction: Vector3, cible: Node3D) -> void:
	var fleche := Projectile.new()
	var depart := _joueur.global_position + Vector3(randf_range(-0.3, 0.3), randf_range(1.1, 1.5), randf_range(-0.3, 0.3))
	if cible != null:
		fleche.cible = cible
		fleche.distance_guidee = float(_capacite["portee"]) * 2.0
		fleche.degats = roundi(_force * _part_de(cible, _servis))
		fleche.sort = _capacite["id"]
		fleche.coup_porte.connect(_combat.coup_porte.emit)
		direction = (cible.global_position + Vector3.UP - depart).normalized()
	else:
		var ecart := deg_to_rad(float(_capacite["ecart_degres"]))
		direction = (direction.rotated(Vector3.UP, randf_range(-ecart, ecart)) + Vector3.DOWN * randf_range(0.0, 0.10)).normalized()
		fleche.masque = Calques.OBSTACLES
	fleche.direction = direction
	fleche.vitesse = _capacite["vitesse_projectile"]
	fleche.portee = _capacite["portee"]
	if _effets_reels() == null:
		fleche.chemin_modele = _capacite["modele"]
	else:
		fleche.dessinee_ailleurs = true  # par le flot qui part de l'arc (signes_ultimes.gd)
	fleche.son = "arbalete"
	fleche.tireur = _joueur.get_rid()
	fleche.add_to_group("projectiles_joueur")
	fleche.position = depart
	_joueur.get_parent().add_child(fleche)
	decochee.emit(fleche, cible)


# À l'arc, un seul geste tourne pendant toute la pluie. Les autres armes gardent le leur.
func _geste_de_tir() -> void:
	var arme: Dictionary = Catalogue.obtenir_objet(_donnees.personnage.equipement.obtenir("arme"))
	if arme.get("tenue", {}).get("tir", "") != "Ranged_Bow_Release":
		super()
	elif _combat.bouclier_leve():
		_en_rafale = false
	elif not _en_rafale:
		_en_rafale = true
		_combat.geste_joue.emit(Rafale.CLIP, _restant)


func _couper_la_rafale() -> void:
	if _en_rafale:
		_en_rafale = false
		_combat.geste_joue.emit(Rafale.CLIP, 0.05)


# --- Pluie de météores -----------------------------------------------------------

# Pendant l'incantation, le cercle suit la caméra : on voit où ils tomberont.
func _process(delta: float) -> void:
	super(delta)
	if en_cours() != "":
		return
	var prepare: Dictionary = _combat._incantation
	if prepare.get("effet", "") == METEORES:
		_centre = _devant_lui(prepare)
		_capacite = prepare  # le temps du dessin, qui y lit le rayon
		_dessiner_le_cercle()
		_capacite = {}
	elif not _zone.is_empty():
		_effacer_la_zone()


func _devant_lui(capacite: Dictionary) -> Vector3:
	return _joueur.global_position + _pouvoirs.direction_de_coup() * float(capacite["distance"])


func centre_du_cercle(_depuis: Vector3) -> Vector3:
	return _centre


func _faire_pleuvoir(delta: float) -> void:
	if _donnees.talents.permet("meteores_suivent"):
		_centre = _devant_lui(_capacite)
	_salve -= delta
	if _salve > 0.0 or _rang >= int(_capacite["nombre"]):
		return
	_salve += float(_capacite["duree"]) / int(_capacite["nombre"])
	_lacher(_point_de_chute())
	_rang += 1


# Un sur trois vise quelqu'un du cercle, là où il est : s'il bouge, il l'évite. Les
# autres se partagent le cercle, sans tomber deux fois au même endroit.
func _point_de_chute() -> Vector3:
	var rayon := float(_capacite["rayon"])
	var point := _centre + Vector3.FORWARD.rotated(Vector3.UP, _rang * TOUR) \
		* rayon * ETALEMENT * sqrt((_rang + 0.5) / int(_capacite["nombre"]))
	if _rang % 3 == 0:
		var dedans: Array = _pouvoirs.ennemis_atteignables().filter(func(e: Node3D) -> bool:
			return Explosion.distance_au_corps(_centre + Vector3.UP, e) <= rayon)
		if not dedans.is_empty():
			point = dedans.pick_random().global_position
	return EffetsDanger._au_sol(_joueur, point, 8.0)


func _lacher(but: Vector3) -> void:
	var meteore := Meteore.new()
	meteore.fiche = _capacite
	meteore.pris = _pris
	meteore.force = _force
	meteore.part_de = _part_sous_le_cercle
	meteore.coup_porte.connect(_combat.coup_porte.emit)
	meteore.position = but
	_joueur.get_parent().add_child(meteore, true)


# --- Ce que chacun prend ----------------------------------------------------------------

# 1 pour la cible principale : celle du joueur si elle est de [param tous], sinon la première.
func _part_de(ennemi: Node3D, tous: Array) -> float:
	if not is_instance_valid(_principale) or not _principale.est_vivant() or not _principale in tous:
		var choisie: Node3D = _combat._cible_du_clic()
		_principale = choisie if choisie in tous else (tous[0] if not tous.is_empty() else ennemi)
	return 1.0 if ennemi == _principale else RegleUltimes.part_d_un_autre(tous.size() - 1)


# Dans le cercle des météores, du plus près du milieu au plus loin.
func _part_sous_le_cercle(ennemi: Node3D) -> float:
	var dedans: Array = get_tree().get_nodes_in_group("ennemis").filter(func(e: Node3D) -> bool:
		return e == ennemi or e.est_vivant() and Explosion.distance_au_corps(_centre + Vector3.UP, e) <= float(_rayon_du_cercle))
	dedans.sort_custom(func(a: Node3D, b: Node3D) -> bool:
		return a.global_position.distance_squared_to(_centre) < b.global_position.distance_squared_to(_centre))
	return _part_de(ennemi, dedans)


# --- Ce qu'on voit au sol ------------------------------------------------------------

# En réaliste, rien n'est peint : l'éventail se lit aux flèches qui s'y plantent, et le
# cercle est fait de vraies flammes (sorts_heros/effets_sorts_heros.gd).
func _dessiner_le_cone() -> void:
	if _effets_reels() == null:
		super()


func _dessiner_le_cercle() -> void:
	var effets := _effets_reels()
	if effets == null:
		super()
		return
	var centre := EffetsDanger._au_sol(_joueur, _centre, 8.0)
	if _zone.is_empty():
		_zone = [effets.cercler_de_feu(_joueur.get_parent(), centre, float(_capacite["rayon"]))]
	elif _zone[0].global_position.distance_to(centre) > 0.05:
		effets.deplacer_le_cercle(_zone[0], centre)


func _effacer_la_zone() -> void:
	var effets := _effets_reels()
	if effets != null and not _zone.is_empty():
		effets.eteindre_le_cercle(_zone.pop_back())
	super()


func _effets_reels() -> Node:
	var signes := get_node_or_null("Signes")
	return signes._effets if signes != null and "_effets" in signes else null


# --- Ce que Jeanzantest montre et pas nous -----------------------------------------

func _rougir_le_ciel() -> void:
	pass


func _allumer_l_aura(_couleur: Color, _rayon: float) -> void:
	pass


# --- Outils ---------------------------------------------------------------------------

func _noter(message: String) -> void:
	get_node("/root/Debug").noter("combat", message)


# Aucune carte : les talents ont déjà changé la fiche.
func _valeur(_nom: String, base: float) -> float:
	return base


# La carte quittée en plein Géant : sa force ne suit pas le héros.
func _exit_tree() -> void:
	super()
	_donnees.personnage.force_du_moment = 1.0

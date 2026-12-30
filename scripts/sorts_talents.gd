extends Node
## =============================================================================
## sorts_talents.gd — Les sorts de l'arbre de talents : bouger et survivre (#239)
## =============================================================================
## Posé sous CombatJoueur par combat_joueur.gd quand l'arbre de talents est allumé
## (carte d'essai). CombatJoueur garde les recharges, la mana et les gestes ; ici, ce
## que font la charge, la téléportation, le bouclier magique, le soin et la roulade, et
## les trois talents qui changent la façon de s'en servir (« permet » dans talents.json) :
##   retour             Pas de côté : rappuyer ramène là d'où il est parti
##   charge_enchainee   Fonceur : prête tout de suite si elle a étourdi quelqu'un
##   roulade_enchainee  Souplesse : prête tout de suite si elle évite un coup de justesse
##
## La course, l'arrivée et la protection sont partagées avec pouvoirs.gd (Jeanzantest).
## Tous les nombres sont dans capacites.json. Ici, ce qui décide ; ce qu'on voit est
## dans signes_talents.gd, qui suit les signaux.
##
## Aucun de ces sorts ne franchit un vide : la téléportation et la charge s'arrêtent au
## bord. Pendant le combat final, le bouclier magique n'arrête qu'un coup.

signal charge_commencee
signal charge_finie
## Il en a heurté un : [param point], et vers où il l'envoie.
signal heurte(point: Vector3, sens: Vector3)
signal teleporte(depart: Vector3, arrivee: Vector3, retour: bool)
## Rappuyer ramène au départ, ou plus.
signal retour_change(possible: bool)
signal bulle_levee
signal bulle_touchee
## [param eclatee] : par un coup, pendant le combat final.
signal bulle_finie(eclatee: bool)
signal roule(depart: Vector3)
signal soigne

const ArriveeTeleportation := preload("res://scripts/arrivee_teleportation.gd")
const Calques := preload("res://scripts/calques.gd")
const Controles := preload("res://scripts/controles_ennemi.gd")
const TalentsArc := preload("res://scripts/talents_arc.gd")
const TalentsCommuns := preload("res://scripts/talents_communs.gd")
const TalentsEpee := preload("res://scripts/talents_epee.gd")
const TalentsMagie := preload("res://scripts/talents_magie.gd")
const Sicaire := preload("res://scripts/sicaire.gd")
const CoupDonne := preload("res://scripts/coup_donne.gd")
const CoupEvite := preload("res://scripts/coup_evite.gd")
const CourseDeCharge := preload("res://scripts/course_de_charge.gd")
const EffetsSorts := preload("res://scripts/effets_sorts.gd")
const ManaDesSorts := preload("res://scripts/mana_des_sorts.gd")
const Projectile := preload("res://scripts/projectile.gd")
const ProtectionTotale := preload("res://scripts/protection_totale.gd")
const Frappes := preload("res://scripts/frappes_talents.gd")
const Signes := preload("res://scripts/signes_talents.gd")
const Ultimes := preload("res://scripts/ultimes_talents.gd")
const ViseeDeZone := preload("res://scripts/visee_de_zone.gd")
## En réaliste, là où beaux_sorts.gd est en place. Chargé seulement là.
const SIGNES_REELS := "res://scripts/sorts_heros/signes_bouger.gd"

const CHARGE := "charge_chevalier"
const TELEPORTATION := "teleportation_mage"
const BULLE := "bouclier_mage"
const ROULADE := "roulade"
## Le système qui les allume, et le groupe présent tant que dure le combat final.
const SYSTEME := "arbre_talents"
const COMBAT_FINAL := &"punitions_boss_final"
## Plus près, une téléportation ne part pas : elle coûterait pour rien.
const SAUT_MIN := 1.5
## Au-dessus du sol de moins que cela, il a encore les pieds par terre.
const PAS_AU_SOL := 0.6
## La charge s'arrête au moins à cette distance d'un vide.
const MARGE_DU_BORD := 0.6
## Un ennemi poussé par la charge se cogne au plus tard ce temps après elle.
const CHOC_MAX_S := 1.0
## Il a bougé de plus que cela en une image : quelque chose d'autre l'a déplacé.
const EMPORTE := 3.0
## Dans le feu, la bulle arrête un coup à chaque image : un signe suffit.
const ENTRE_DEUX_SIGNES := 10

## Les sorts « frapper au bon moment » (frappes_talents.gd).
var frappes: Node
## Géant, pluie de flèches et pluie de météores (ultimes_talents.gd).
var ultimes: Node
## Ce que la branche de l'arc change aux flèches (talents_arc.gd).
var arc: Node
## La même chose pour les coups d'épée, les sorts de magie, puis pour tous les héros.
var epee: Node
var magie: Node
var communs: Node
## La branche du Sicaire (sicaire.gd).
var sicaire: Node
var _combat: Node
var _joueur: CharacterBody3D
var _donnees: Node            # l'autoload Joueur
var _course: CourseDeCharge
var _protection: ProtectionTotale
var _force := 0               # dégâts de la charge en cours
var _touches: Array = []      # [ennemi, dégâts, distance], pour le journal
var _chocs := 0               # ennemis étourdis par cette charge
var _choc_dans := 0.0         # secondes pendant lesquelles un choc vient encore d'elle
var _bulle := 0.0
var _eclate := false          # un coup l'a touchée pendant le combat final
var _dernier_signe := -100
var _depart := Vector3.ZERO   # d'où la dernière téléportation est partie
var _retour := 0.0            # secondes pour y revenir
var _ici := Vector3.ZERO      # où il était à l'image d'avant, pendant ce temps


static func actifs() -> bool:
	return Catalogue.systeme_actif(SYSTEME)


func _ready() -> void:
	_combat = get_parent()
	_joueur = _combat.get_parent()
	_donnees = get_node("/root/Joueur")
	_course = CourseDeCharge.new(_combat)
	_protection = ProtectionTotale.new(_joueur, _donnees.personnage)
	_donnees.personnage.coup_arrete.connect(_sur_coup_arrete)
	_combat.capacite_appliquee.connect(_sur_capacite)
	var evite := CoupEvite.de(_joueur)
	if evite != null:
		evite.evite.connect(_sur_coup_evite)
	_poser_les_signes.call_deferred()
	frappes = Frappes.new()
	frappes.name = "Frappes"
	add_child(frappes)
	ultimes = Ultimes.new()
	ultimes.name = "Ultimes"
	add_child(ultimes)
	arc = TalentsArc.new()
	arc.name = "Arc"
	add_child(arc)
	epee = TalentsEpee.new()
	epee.name = "Epee"
	add_child(epee)
	communs = TalentsCommuns.new()
	communs.name = "Communs"
	add_child(communs)
	sicaire = Sicaire.new()
	sicaire.name = "Sicaire"
	add_child(sicaire)
	magie = TalentsMagie.new()
	magie.name = "Magie"
	add_child(magie)
	var talents: RefCounted = _donnees.talents
	talents.en_combat = _en_plein_combat
	get_node("/root/Debug").noter("talents", "%d points sur %d : %s" % [talents.points_mis(), talents.points_gagnes(), ", ".join(
		talents.branches().map(func(b: Dictionary) -> String: return "%s %d" % [b["nom"], talents.points_mis(b["id"])]))])


func _en_plein_combat() -> bool:
	var regeneration := _joueur.get_node_or_null("Regeneration")
	return regeneration != null and regeneration.vient_de_combattre()


# Une fois la scène en place : beaux_sorts.gd y naît juste après le héros. S'il manque
# (système éteint, texture introuvable, plateforme ouverte seule), les anciens signes.
func _poser_les_signes() -> void:
	if is_inside_tree():
		add_child((load(SIGNES_REELS) if EffetsSorts.beaux_sorts(self) != null else Signes).new())


# --- Ce que CombatJoueur demande ----------------------------------------------

## Pourquoi cette capacité ne peut pas partir ("" : elle peut).
func refus(capacite: Dictionary) -> String:
	var sans_l_arme: String = frappes.refus(capacite)
	if sans_l_arme != "":
		return sans_l_arme
	var du_sicaire: String = sicaire.refus(capacite)
	if du_sicaire != "":
		return du_sicaire
	match capacite["effet"]:
		"charge":
			if _porte():
				return "Pas ici"
			if ArriveeTeleportation.sol_sous(_joueur, _joueur.global_position, PAS_AU_SOL).is_empty():
				return "Les pieds au sol"
			var pas := float(capacite["distance"]) / float(capacite["duree"]) * get_physics_process_delta_time()
			if _au_bord(_direction_de_course(), pas):
				return "Pas de chemin libre"
		"teleportation":
			if _porte():
				return "Pas ici"
			if _arrivee(capacite).distance_to(_joueur.global_position) < SAUT_MIN:
				return "Pas de chemin libre"
		"soin":
			if _donnees.personnage.obtenir_pv() >= _donnees.personnage.obtenir_pv_max():
				return "Vie déjà pleine"
		"pluie_meteores":
			if _combat._en_vol_de_combat():  # ils tombent sur un sol
				return "Les pieds au sol"
	return ""


## Fait l'effet de [param capacite]. Renvoie false s'il n'est pas d'ici.
func appliquer(capacite: Dictionary) -> bool:
	match capacite["effet"]:
		"charge":
			_charger(capacite)
		"teleportation":
			_se_teleporter(capacite)
		"bulle":
			_lever_la_bulle(capacite)
		"soin":
			_soigner(capacite)
		"geant", "pluie_fleches", "pluie_meteores":
			ultimes.commencer(capacite)
		_:
			return frappes.appliquer(capacite) or sicaire.appliquer(capacite)
	return true


## Un talent rend de la mana, par la règle commune (mana_des_sorts.gd). Renvoie les points gagnés.
func rendre_mana(talent: String, raison: String, fois := 1.0) -> int:
	var mana := _combat.get_node_or_null(ManaDesSorts.NOM)
	return mana.rendre_d_un_talent(talent, raison, fois) if mana != null else 0


## Vrai si ce sort coupe un geste ou une préparation, comme le bouclier levé.
func urgent(capacite: Dictionary) -> bool:
	return capacite["effet"] in ["bulle", "volte"]


## Part des dégâts qui passe encore : un géant résiste mieux.
func part_du_moment() -> float:
	return ultimes.facteur_recus()


func protege() -> bool:
	return _bulle > 0.0


func reste_de_bulle() -> float:
	return _bulle


## Un coup arrive : vrai s'il est arrêté. Pendant le combat final, le premier la fait
## éclater, à la fin de l'image : ce qui va avec ce coup (étourdir) est arrêté aussi.
func arrete_le_coup() -> bool:
	if not protege():
		return false
	_sur_coup_arrete()
	return true


## Vrai quand elle n'arrête qu'un coup.
func un_seul_coup() -> bool:
	return get_tree().get_first_node_in_group(COMBAT_FINAL) != null


## La fin du temps ou la chute dans le vide, pendant le combat final : ce ne sont pas
## des coups, elle n'y peut rien.
func ceder() -> void:
	if protege() and un_seul_coup():
		_baisser_la_bulle(true)


## Pour ElanCharge et l'annulation d'un geste.
func en_charge() -> bool:
	return _course.en_cours()


func capacite_de_charge() -> Dictionary:
	return _course.fiche


func finir_la_charge() -> void:
	if not en_charge():
		return
	epee.lacher_l_emporte(_course.direction)
	_course.finir()
	_choc_dans = CHOC_MAX_S
	_noter("charge : %d touché%s" % [_touches.size(), "s" if _touches.size() > 1 else ""])
	Projectile.journaliser(get_tree(), CHARGE, null, _touches)
	charge_finie.emit()


## Étourdi ou coupé : ni course, ni tourbillon.
func interrompre() -> void:
	finir_la_charge()
	frappes.finir_le_tourbillon()
	sicaire.arreter()


## Mort ou carte quittée : plus rien ne reste en cours.
func tout_arreter() -> void:
	interrompre()
	ultimes.arreter()
	_choc_dans = 0.0
	if protege():
		_baisser_la_bulle(false)
	_oublier_le_retour()


# --- La charge ----------------------------------------------------------------

func _charger(capacite: Dictionary) -> void:
	_force = _combat._degats("degats")
	_touches = []
	_chocs = 0
	_choc_dans = 0.0
	_course.partir(capacite, _direction_de_course())
	charge_commencee.emit()


func _avancer_la_charge(delta: float) -> void:
	if _au_bord(_course.direction, _combat._dash_vitesse.length() * delta) \
			or not _course.avancer(delta, ennemis_atteignables(), _heurter):
		finir_la_charge()
	else:
		epee.tenir_l_emporte(_course.direction)


# Un vide juste après le [param pas] de cette image : il s'arrête avant, pas dessus.
func _au_bord(direction: Vector3, pas: float) -> bool:
	return ArriveeTeleportation.sol_sous(_joueur, _joueur.global_position + direction * (pas + MARGE_DU_BORD)).is_empty()


# « met_a_terre » : il tombe, et un mur lui fait plus mal (mise_a_terre.gd). Sinon,
# repoussé contre un mur, un arbre ou un autre ennemi, il est étourdi : c'est la règle
# commune (controles_ennemi.gd). Un boss résiste, et arrête la charge.
func _heurter(ennemi: Node3D, sens: Vector3) -> void:
	var capacite := _course.fiche
	get_node("/root/Debug").annoncer_coup(CHARGE)
	var donnes := CoupDonne.porter(ennemi, _force)
	_touches.append([ennemi, donnes, _combat._distance(ennemi)])
	_combat.coup_porte.emit(ennemi, donnes)
	heurte.emit(ennemi.global_position, sens)
	var controles := Controles.de(ennemi)
	if controles == null or not ennemi.est_vivant() or epee.emporter(ennemi):
		return
	if not controles.choc.is_connected(_sur_choc):
		controles.choc.connect(_sur_choc.bind(controles).unbind(1))
	if capacite.get("met_a_terre", false) and Controles.MiseATerre.actif():
		controles.projeter(sens, float(capacite["recul"]), 0.0)  # au ras du sol : le mur vient vite
	else:
		controles.repousser(sens, float(capacite["recul"]))


# Différé : le signal part juste avant l'étourdissement, que la répétition peut refuser.
func _sur_choc(controles: Node) -> void:
	_compter_le_choc.call_deferred(controles)


func _compter_le_choc(controles: Node) -> void:
	if not en_charge() and _choc_dans <= 0.0 or not is_instance_valid(controles) \
			or not (controles.etourdi() or controles.a_terre()):
		return
	_chocs += 1
	if _chocs == 1 and _donnees.talents.permet("charge_enchainee"):
		_rendre(CHARGE, "Fonceur")


# --- Téléportation et Pas de côté ---------------------------------------------

func _se_teleporter(capacite: Dictionary) -> void:
	var depart := _joueur.global_position
	var arrivee := _arrivee(capacite)
	var direction := _direction_de_course()
	_poser(arrivee)
	_combat.regarder(direction)
	_noter("téléportation de %.1f m" % depart.distance_to(arrivee))
	teleporte.emit(depart, arrivee, false)
	if _donnees.talents.permet("retour"):
		_depart = depart
		_ici = arrivee
		_retour = float(capacite["retour_s"])
		retour_change.emit(true)


func _arrivee(capacite: Dictionary) -> Vector3:
	return ArriveeTeleportation.chercher(_joueur, _direction_de_course(), float(capacite["distance"]))


## Vrai si relancer [param id] ramène au départ au lieu d'attendre la recharge.
func peut_revenir(id: String) -> bool:
	return id == TELEPORTATION and _retour > 0.0


## Il revient d'où il est parti, sans rien payer. Faux si la place n'est plus sûre.
func revenir() -> bool:
	if _porte() or not _place_libre(_depart):
		_joueur.get_node("Ciblage").message("Ton départ n'est plus libre")
		_noter("pas de côté refusé : départ plus libre")
		return false
	var ici := _joueur.global_position
	_poser(_depart)
	_noter("pas de côté : retour au départ, %.1f m" % ici.distance_to(_depart))
	teleporte.emit(ici, _depart, true)
	_oublier_le_retour()
	return true


# Emmené ailleurs (un portail, une chute rattrapée), il ne revient plus.
func _attendre_le_retour(delta: float) -> void:
	_retour = maxf(_retour - delta, 0.0)
	if _retour == 0.0 or _joueur.global_position.distance_to(_ici) > EMPORTE:
		_retour = 0.0
		retour_change.emit(false)
	_ici = _joueur.global_position


func _oublier_le_retour() -> void:
	if _retour > 0.0:
		_retour = 0.0
		retour_change.emit(false)


# Encore un sol dessous (la dalle du Néant se défait), et rien de solide à sa place.
func _place_libre(point: Vector3) -> bool:
	if ArriveeTeleportation.sol_sous(_joueur, point).is_empty():
		return false
	var collision: CollisionShape3D = _joueur.get_node("Collision")
	var requete := PhysicsShapeQueryParameters3D.new()
	requete.shape = collision.shape
	# Un peu au-dessus : le sol lui-même n'est pas un obstacle.
	requete.transform = Transform3D(Basis.IDENTITY, point + collision.position + Vector3.UP * 0.1)
	requete.collision_mask = (_joueur.collision_mask | Calques.OBSTACLES) & ~Calques.PERSONNAGES
	requete.exclude = [_joueur.get_rid()]
	return _joueur.get_world_3d().direct_space_state.intersect_shape(requete, 1).is_empty()


func _poser(point: Vector3) -> void:
	_joueur.global_position = point
	_joueur.velocity = Vector3.ZERO
	_joueur.reset_physics_interpolation()


# --- Bouclier magique ---------------------------------------------------------

func _lever_la_bulle(capacite: Dictionary) -> void:
	_bulle = float(capacite["duree"])
	_eclate = false
	_protection.commencer()
	_noter("bouclier magique levé%s" % (" : un seul coup" if un_seul_coup() else ""))
	bulle_levee.emit()


func _baisser_la_bulle(eclatee: bool) -> void:
	_bulle = 0.0
	_eclate = false
	_protection.finir()
	_combat._signaler_recharge(BULLE)
	_noter("bouclier magique %s" % ("éclaté" if eclatee else "fini"))
	bulle_finie.emit(eclatee)


func _faire_vivre_la_bulle(delta: float) -> void:
	_bulle -= delta
	if _eclate or _bulle <= 0.0:
		_baisser_la_bulle(_eclate)
		return
	_protection.tenir()
	# Après la recharge, que CombatJoueur vient d'écrire : la case dit ce qui reste.
	_combat._signaler_case(BULLE, _bulle)


# Tous les coups passent ici : ceux que CombatJoueur annonce, et ceux qui retirent la vie
# sans prévenir (Personnage.coup_arrete).
func _sur_coup_arrete() -> void:
	if not protege():
		return
	_eclate = _eclate or un_seul_coup()
	var image := Engine.get_physics_frames()
	if image - _dernier_signe >= ENTRE_DEUX_SIGNES:
		_dernier_signe = image
		get_node("/root/Debug").noter_parade()
		_noter("bouclier magique : coup arrêté")
		bulle_touchee.emit()


# --- Soin -----------------------------------------------------------------------

func _soigner(capacite: Dictionary) -> void:
	var personnage: Personnage = _donnees.personnage
	var avant := personnage.obtenir_pv()
	get_node("/root/Debug").annoncer_soin(personnage, capacite["id"])
	personnage.modifier_pv(roundi(personnage.obtenir_pv_max() * float(capacite["rend_part"])))
	_noter("soin : %d de vie" % (personnage.obtenir_pv() - avant))
	soigne.emit()


# --- Roulade ----------------------------------------------------------------------

# Le recul lui-même est un dash à distance négative (combat_joueur.gd). Ici, ceux qui
# étaient sur lui sont ralentis, à l'instant où il part.
func _sur_capacite(capacite: Dictionary) -> void:
	if capacite["id"] != ROULADE:
		return
	var ralentis := 0
	for ennemi: Node3D in ennemis_atteignables():
		if _combat._a_portee(ennemi, float(capacite["rayon"]), CourseDeCharge.HAUTEUR):
			var controles := Controles.de(ennemi)
			if controles != null and controles.ralentir(float(capacite["ralentit_part"]), float(capacite["ralentit_s"])):
				ralentis += 1
	_noter("roulade : %d ralenti%s" % [ralentis, "s" if ralentis > 1 else ""])
	roule.emit(_joueur.global_position)


func _sur_coup_evite(_par: Node, _attaque: String, sort: String) -> void:
	if sort == ROULADE and _donnees.talents.permet("roulade_enchainee"):
		_rendre(ROULADE, "Souplesse")


# --- Outils -------------------------------------------------------------------------

# Le sort est prêt tout de suite.
func _rendre(id: String, talent: String) -> void:
	_combat._recharges[id] = 0.0
	_combat._signaler_recharge(id)
	_noter("%s : %s prête" % [talent, Catalogue.obtenir_capacite(id)["nom"].to_lower()])


# Là où le héros court ; sinon devant lui.
func _direction_de_course() -> Vector3:
	var demandee: Vector3 = _joueur.direction_demandee()
	return demandee if demandee != Vector3.ZERO else _joueur.devant()


# Un rail, un courant ou un aimant le porte : ce n'est plus lui qui décide où il va.
func _porte() -> bool:
	return not _joueur.is_physics_processing()


# --- Ce que demande ultimes.gd, à lui comme à pouvoirs.gd ----------------------------

func ennemis_atteignables() -> Array:
	return ViseeDeZone.atteignables(_combat)


func ennemis_devant(direction: Vector3, portee: float, demi_angle: float, hauteur: float) -> Array:
	return ViseeDeZone.devant(_combat, direction, portee, demi_angle, hauteur)


func direction_de_coup() -> Vector3:
	return ViseeDeZone.direction_de_la_camera(_joueur)


func degats(base: int, capacite: Dictionary) -> int:
	return _donnees.degats_du_sort(base, capacite, _combat.bonus_degats)


func _noter(message: String) -> void:
	get_node("/root/Debug").noter("combat", message)


func _physics_process(delta: float) -> void:
	if en_charge():
		_avancer_la_charge(delta)
	_choc_dans = maxf(_choc_dans - delta, 0.0)
	if _bulle > 0.0:
		_faire_vivre_la_bulle(delta)
	if _retour > 0.0:
		_attendre_le_retour(delta)


# La carte quittée sous la bulle : la protection ne suit pas le héros.
func _exit_tree() -> void:
	_donnees.talents.en_combat = Callable()
	_donnees.personnage.protege = false

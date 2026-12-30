extends Node
## =============================================================================
## talents_magie.gd — La branche « Magie » : ce que chaque choix change aux sorts
## =============================================================================
## Posé par sorts_talents.gd, comme talents_arc.gd. Les choix et leurs nombres sont dans
## data/talents.json (« permet », « reglages ») :
##   terre_brulee                           la boule de feu (les deux autres : des nombres)
##   foudre_en_chaine, foudre_vengeresse    la foudre
##   depart_explosif                        la téléportation (Pas de côté : sorts_talents.gd)
##   eclat, absorbant                       le bouclier magique
##   meteores_suivent                       la pluie de météores (Astre : des nombres)
##   dernier_souffle, cinquieme, solitude   la règle du mage

const Controles := preload("res://scripts/controles_ennemi.gd")
const CoupDonne := preload("res://scripts/coup_donne.gd")
const EffetsSorts := preload("res://scripts/effets_sorts.gd")
const Explosion := preload("res://scripts/explosion.gd")
const Projectile := preload("res://scripts/projectile.gd")
const SolEnFeu := preload("res://scripts/sol_en_feu.gd")

const FEU := "boule_de_feu"
const FOUDRE := "foudre"
const TELEPORTATION := "teleportation_mage"
const BULLE := "bouclier_mage"
const BUSTE := Vector3.UP * 1.2

var _sorts: Node
var _combat: Node
var _joueur: CharacterBody3D
var _donnees: Node
var _talents: RefCounted
var _lances := 0  # sorts magiques lancés, pour le cinquième


func _ready() -> void:
	_sorts = get_parent()
	_combat = _sorts.get_parent()
	_joueur = _combat.get_parent()
	_donnees = get_node("/root/Joueur")
	_talents = _donnees.talents
	_combat.capacite_lancee.connect(_sur_lancement)
	_sorts.teleporte.connect(_sur_teleportation)
	_sorts.bulle_finie.connect(_sur_bulle_finie)
	_sorts.bulle_touchee.connect(func() -> void:
		if _talents.permet("absorbant"):
			_sorts.communs.rendre_mana(_talents.reglage("absorbant", "part"), "bouclier absorbant"))


# --- La force d'un sort ----------------------------------------------------------------

## Ce que devient [param degats] de [param capacite] en ce moment.
func force(capacite: Dictionary, degats: int) -> int:
	if capacite.get("type", "") != "magique" or not _talents.permet("dernier_souffle"):
		return degats
	if _combat.stats.mana_courante >= _combat.stats.mana_max * _talents.reglage("dernier_souffle", "sous"):
		return degats
	return roundi(degats * _talents.reglage("dernier_souffle", "fois"))


# --- Boule de feu -------------------------------------------------------------------------

## La boule [param boule] part : là où elle éclate, le sol brûlera.
func armer(boule: Projectile, capacite: Dictionary) -> void:
	if capacite.get("id", "") == FEU and _talents.permet("terre_brulee"):
		boule.arrive.connect(_bruler.bind(boule.degats_explosion, boule.rayon_explosion), CONNECT_ONE_SHOT)


func _bruler(point: Vector3, degats: int, rayon: float) -> void:
	var feu := SolEnFeu.new()
	feu.rayon = rayon * _talents.reglage("terre_brulee", "part_du_rayon")
	feu.duree = _talents.reglage("terre_brulee", "duree_s")
	feu.entre_deux = _talents.reglage("terre_brulee", "toutes_les_s")
	feu.degats = maxi(roundi(degats * _talents.reglage("terre_brulee", "part")), 1)
	feu.sort = FEU
	feu.coup_porte.connect(_combat.coup_porte.emit)
	feu.position = point
	_joueur.get_parent().add_child.call_deferred(feu)
	_noter("terre brûlée : sol en feu")


# --- Foudre -------------------------------------------------------------------------------

## La foudre va tomber sur [param ennemi].
func force_de_la_foudre(ennemi: Node3D, degats: int) -> int:
	if not _talents.permet("foudre_vengeresse"):
		return degats
	var controles := Controles.de(ennemi)
	if controles != null and (controles.etourdi() or controles.a_terre()) or _sorts.epee.prepare_un_coup(ennemi):
		_noter("foudre vengeresse : bien plus fort")
		return roundi(degats * _talents.reglage("foudre_vengeresse", "fois"))
	return degats


## Elle vient de frapper [param ennemi] : elle saute de l'un à l'autre.
func apres_la_foudre(ennemi: Node3D, degats: int) -> void:
	if not _talents.permet("foudre_en_chaine"):
		return
	var pris := [ennemi]
	var ici := ennemi
	var force_gardee := float(degats)
	for saut in int(_talents.reglage("foudre_en_chaine", "sauts")):
		var suivant := _le_plus_proche(ici.global_position + BUSTE, _talents.reglage("foudre_en_chaine", "rayon_m"), pris)
		if suivant == null:
			break
		force_gardee *= _talents.reglage("foudre_en_chaine", "part")
		EffetsSorts.eclair(_joueur.get_parent(), ici.global_position + BUSTE, suivant.global_position + BUSTE, "", suivant)
		_blesser(suivant, roundi(force_gardee), FOUDRE)
		pris.append(suivant)
		ici = suivant
	_noter("foudre en chaîne : %d de plus" % (pris.size() - 1))


func _le_plus_proche(point: Vector3, rayon: float, sauf: Array) -> Node3D:
	var mieux: Node3D = null
	for autre: Node3D in _sorts.ennemis_atteignables():
		var loin := Explosion.distance_au_corps(point, autre)
		if autre in sauf or loin > rayon or not Explosion.voit(_joueur.get_parent(), point, autre.global_position + BUSTE, autre):
			continue
		rayon = loin
		mieux = autre
	return mieux


# --- Téléportation et bouclier ---------------------------------------------------------------

func _sur_teleportation(depart: Vector3, _arrivee: Vector3, _retour: bool) -> void:
	if _talents.permet("depart_explosif"):
		_souffler(depart + Vector3.UP * 0.8, "depart_explosif", TELEPORTATION)


func _sur_bulle_finie(_eclatee: bool) -> void:
	if _talents.permet("eclat") and _combat.est_vivant():
		_souffler(_joueur.global_position + Vector3.UP * 0.8, "eclat", BULLE)


# Une explosion qui repousse, de la force de « part » coups automatiques.
func _souffler(point: Vector3, talent: String, sort: String) -> void:
	var degats := roundi(_donnees.attaque_automatique() * _talents.reglage(talent, "part"))
	get_node("/root/Debug").annoncer_coup(sort)
	var touches: Array = []
	for blesse: Array in Explosion.declencher(_joueur.get_parent(), point, _talents.reglage(talent, "rayon_m"), degats, "ennemis"):
		touches.append([blesse[0], blesse[2], blesse[1]])
		_combat.coup_porte.emit(blesse[0], blesse[2])
		var controles := Controles.de(blesse[0]) if blesse[0].est_vivant() else null
		if controles != null:
			controles.repousser(blesse[0].global_position - point, _talents.reglage(talent, "recul_m"))
	Projectile.journaliser(get_tree(), sort, null, touches)
	_noter("%s : %d touchés" % [talent, touches.size()])


# --- La règle du mage --------------------------------------------------------------------------

func _sur_lancement(capacite: Dictionary) -> void:
	if capacite.get("type", "") != "magique" or not _talents.permet("cinquieme"):
		return
	_lances += 1
	if _lances >= int(_talents.reglage("cinquieme", "tous_les")):
		_lances = 0
		_sorts.communs.rendre_mana(float(capacite["cout_mana"]) / _combat.stats.mana_max, "cinquième sort")


func _physics_process(delta: float) -> void:
	if not _talents.permet("solitude") or not _combat.est_vivant() or _combat.stats.mana_courante >= _combat.stats.mana_max:
		return
	var rayon: float = _talents.reglage("solitude", "rayon_m")
	for ennemi: Node3D in _sorts.ennemis_atteignables():
		if _combat._distance(ennemi) < rayon:
			return
	_sorts.communs.rendre_mana(_talents.reglage("solitude", "part_par_s") * delta, "")


func _blesser(ennemi: Node3D, degats: int, sort: String) -> void:
	get_node("/root/Debug").annoncer_coup(sort)
	var donnes := CoupDonne.porter(ennemi, maxi(degats, 1))
	_combat.coup_porte.emit(ennemi, donnes)
	Projectile.journaliser(get_tree(), sort, ennemi, [[ennemi, donnes, 0.0]])


func _noter(message: String) -> void:
	get_node("/root/Debug").noter("talents", message)

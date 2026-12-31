extends Node
## =============================================================================
## talents_epee.gd — La branche « Épée » : ce que chaque choix change aux coups
## =============================================================================
## Posé par sorts_talents.gd, comme talents_arc.gd. combat_joueur.gd (_frapper) et
## coup_automatique.gd demandent la force d'un coup avant, et disent qu'il a porté après.
## Les choix et leurs nombres sont dans data/talents.json (« permet », « reglages ») :
##   fauchage, estoc, brise_garde          le coup puissant
##   belier                                 la charge (Fonceur : sorts_talents.gd)
##   aspirant, tornade                      le tourbillon
##   seisme, bourreau                       le coup brutal
##   colosse, onde_de_choc                  le Géant
##   renvoi, soif_de_sang, inebranlable     la règle du chevalier

const ArriveeTeleportation := preload("res://scripts/arrivee_teleportation.gd")
const Controles := preload("res://scripts/controles_ennemi.gd")
const CoupDonne := preload("res://scripts/coup_donne.gd")
const EffetsDanger := preload("res://scripts/effets_danger.gd")
const Explosion := preload("res://scripts/explosion.gd")
const Projectile := preload("res://scripts/projectile.gd")

const PUISSANT := "coup_puissant"
const BRUTAL := "coup_brutal_chevalier"
const HAUTEUR := 2.5   # m : au-dessus, un coup au sol ne touche pas
const DEVANT := 1.4    # m : où il tient l'ennemi qu'il emporte

var _sorts: Node
var _combat: Node
var _joueur: CharacterBody3D
var _donnees: Node
var _talents: RefCounted
var _decouverts := {}        # ennemi -> secondes qui restent : le prochain coup lui fait plus mal
var _emporte: Node3D = null  # sur la charge en cours
var _sous_les_pas := {}      # numéro d'ennemi -> secondes avant de le renverser encore
var _avant_le_sang := 0.0


func _ready() -> void:
	_sorts = get_parent()
	_combat = _sorts.get_parent()
	_joueur = _combat.get_parent()
	_donnees = get_node("/root/Joueur")
	_talents = _donnees.talents
	_combat.capacite_lancee.connect(_sur_lancement)
	_donnees.coup_donne.connect(_sur_coup)


# --- La force d'un coup, et ce qui le suit --------------------------------------------

## Ce que devient [param degats], porté par [param sort] à [param cible].
func force(sort: String, cible: Node3D, degats: int) -> int:
	if _decouverts.has(cible):
		_decouverts.erase(cible)
		degats = roundi(degats * _talents.reglage("brise_garde", "fois"))
		_noter("brise-garde : il était découvert")
	if sort == PUISSANT and _talents.permet("brise_garde") and prepare_un_coup(cible):
		_decouvrir.call_deferred(cible)  # celui-ci ouvre la garde, le suivant en profite
	if sort == BRUTAL and _talents.permet("bourreau") and (_au_sol(cible) or prepare_un_coup(cible)):
		degats = roundi(degats * _talents.reglage("bourreau", "fois"))
		_noter("bourreau : bien plus fort")
	return degats


## [param sort] vient de toucher [param cible] de [param degats].
func apres(sort: String, cible: Node3D, degats: int) -> void:
	if sort == PUISSANT and _talents.permet("fauchage"):
		_faucher(cible, degats)
	if sort == BRUTAL and _talents.permet("seisme"):
		_faire_trembler(degats)
	if _sorts.ultimes.en_cours() == _sorts.ultimes.GEANT and _talents.permet("onde_de_choc"):
		_blesser(_autour_de(cible, _talents.reglage("onde_de_choc", "rayon_m")), roundi(degats * _talents.reglage("onde_de_choc", "part")), sort)
		EffetsDanger.poussiere_ronde(cible, 0.4, _talents.reglage("onde_de_choc", "rayon_m"))


## Vrai si [param ennemi] est en train de préparer un coup.
func prepare_un_coup(ennemi: Node3D) -> bool:
	return "gestes" in ennemi and ennemi.gestes.any(func(geste) -> bool: return is_instance_valid(geste) and "annonce" in geste and geste.annonce > 0.0) \
		or "_impact_dans" in ennemi and ennemi._impact_dans >= 0.0


func _au_sol(ennemi: Node3D) -> bool:
	var controles := Controles.de(ennemi)
	return controles != null and (controles.a_terre() or controles.etourdi())


func _decouvrir(ennemi) -> void:
	if is_instance_valid(ennemi) and ennemi.est_vivant():
		_decouverts[ennemi] = _talents.reglage("brise_garde", "duree_s")
		_noter("brise-garde : découvert")


func _faucher(cible: Node3D, degats: int) -> void:
	var portee: float = float(Catalogue.obtenir_capacite(PUISSANT)["portee"]) + _talents.reglage("fauchage", "portee_m")
	var autres: Array = _sorts.ennemis_devant(_combat._devant(), portee, _talents.reglage("fauchage", "demi_angle"), HAUTEUR).filter(
		func(e: Node3D) -> bool: return e != cible and _combat._en_vue(e))
	for ennemi: Node3D in _blesser(autres, roundi(degats * _talents.reglage("fauchage", "part")), PUISSANT):
		var controles := Controles.de(ennemi)
		if controles != null:
			controles.repousser(ennemi.global_position - _joueur.global_position, 1.5)


# Une onde part droit devant, au ras du sol, et renverse sur son passage.
func _faire_trembler(degats: int) -> void:
	var devant: Vector3 = _combat._devant()
	var long: float = _talents.reglage("seisme", "longueur_m")
	var demi: float = _talents.reglage("seisme", "demi_largeur_m")
	var ici := _joueur.global_position
	var pris: Array = _sorts.ennemis_atteignables().filter(func(e: Node3D) -> bool:
		var vers := e.global_position - ici
		var loin := vers.dot(devant)
		return absf(vers.y) < HAUTEUR and loin > 0.0 and loin < long and absf(vers.dot(devant.cross(Vector3.UP))) < demi \
			and loin > float(Catalogue.obtenir_capacite(BRUTAL)["portee"]) and _combat._en_vue(e))
	for ennemi: Node3D in _blesser(pris, roundi(degats * _talents.reglage("seisme", "part")), BRUTAL):
		var controles := Controles.de(ennemi)
		if controles != null:
			controles.projeter(devant, 2.0, 0.3)
	var debut := PackedVector3Array()
	var fin := PackedVector3Array()
	for i in 7:
		var cote := devant.cross(Vector3.UP) * demi * (i / 3.0 - 1.0)
		debut.append(devant + cote * 0.4)
		fin.append(devant * long + cote)
	EffetsDanger.poussiere(_joueur, debut, fin, 1.3)
	_noter("séisme : %d pris" % pris.size())


# --- Se fendre, emporter ----------------------------------------------------------------

# Estoc : trop loin pour l'épée, il se fend jusqu'à sa cible.
func _sur_lancement(capacite: Dictionary) -> void:
	if capacite.get("id", "") != PUISSANT or not _talents.permet("estoc") or not is_instance_valid(_combat._cible):
		return
	var vers: Vector3 = (_combat._cible.global_position - _joueur.global_position) * Vector3(1.0, 0.0, 1.0)
	var manque: float = _combat._distance(_combat._cible) - 1.6
	if manque < 0.4:
		return
	var sens := vers.normalized()
	if ArriveeTeleportation.sol_sous(_joueur, _joueur.global_position + sens * manque).is_empty():
		return
	var duree: float = _talents.reglage("estoc", "duree_s")
	_combat._dash_restant = duree
	_combat._dash_vitesse = sens * manque / duree
	_noter("estoc : %.1f m" % manque)


## La charge vient de heurter [param ennemi] : vrai si elle l'emporte.
func emporter(ennemi: Node3D) -> bool:
	if not _talents.permet("belier") or _emporte != null or not ennemi.est_vivant() \
			or not ennemi.has_method("repoussable") or not ennemi.repoussable():
		return false
	_emporte = ennemi
	return true


## À chaque image de la charge : il reste devant le héros.
func tenir_l_emporte(direction: Vector3) -> void:
	if not is_instance_valid(_emporte) or not _emporte.est_vivant():
		return
	var place := _joueur.global_position + direction * DEVANT
	var mur := Explosion.obstacle(_joueur.get_parent(), _joueur.global_position + Vector3.UP, place + Vector3.UP, _emporte)
	if mur.is_empty():
		_emporte.global_position = place
		_emporte.velocity = Vector3.ZERO


## La charge est finie : il est jeté devant, ou écrasé contre un mur.
func lacher_l_emporte(direction: Vector3) -> void:
	var lui := _emporte
	_emporte = null
	if not is_instance_valid(lui) or not lui.est_vivant():
		return
	var place := lui.global_position + Vector3.UP
	var ecrase := not Explosion.obstacle(_joueur.get_parent(), place, place + direction * 1.8, lui).is_empty()
	if ecrase:
		_blesser([lui], roundi(_sorts.degats(int(_sorts.capacite_de_charge().get("degats", 0)), _sorts.capacite_de_charge())
			* _talents.reglage("belier", "part_au_mur")), "charge_chevalier")
	var controles := Controles.de(lui)
	if controles != null and lui.est_vivant():
		if ecrase:
			controles.etourdir(_talents.reglage("belier", "etourdit_s"))
		else:
			controles.projeter(direction, 4.0, 0.2)
	_noter("bélier : %s" % ("écrasé" if ecrase else "jeté devant"))


## Aspirant : une passe du tourbillon tire vers lui ceux qui sont à portée.
func aspirer() -> void:
	if not _talents.permet("aspirant"):
		return
	for ennemi: Node3D in _sorts.ennemis_atteignables():
		if not _combat._a_portee(ennemi, _talents.reglage("aspirant", "rayon_m")) or not _combat._en_vue(ennemi):
			continue
		var controles := Controles.de(ennemi)
		var manque: float = _combat._distance(ennemi) - 1.2
		if controles != null and manque > 0.3:
			controles.repousser(_joueur.global_position - ennemi.global_position, minf(manque, _talents.reglage("aspirant", "par_passe_m")), false)


# --- La règle du chevalier ------------------------------------------------------------------

## Le bouclier levé vient d'arrêter [param fleche], tirée par [param tireur] : elle repart.
func renvoyer(fleche: Projectile, tireur: Node3D) -> void:
	if not _talents.permet("renvoi") or not _combat.bouclier_leve() or fleche.vitesse <= 0.0:
		return
	var retour := Projectile.new()
	retour.direction = -fleche.direction
	retour.vitesse = fleche.vitesse * 1.5
	retour.portee = 60.0
	retour.degats = roundi(_donnees.attaque_automatique() * _talents.reglage("renvoi", "part"))
	retour.chemin_modele = fleche.chemin_modele
	retour.son = fleche.son
	retour.sort = "blocage"
	retour.tireur = _joueur.get_rid()
	if is_instance_valid(tireur) and tireur.est_vivant():
		retour.cible = tireur
		retour.distance_guidee = 80.0
	retour.coup_porte.connect(_combat.coup_porte.emit)
	retour.add_to_group("projectiles_joueur")
	retour.position = fleche.global_position + retour.direction * 0.6
	_joueur.get_parent().add_child.call_deferred(retour)
	_noter("renvoi : la flèche repart")


## Vrai si rien ne le repousse ni ne l'étourdit : son geste va au bout.
func inebranlable() -> bool:
	return _talents.permet("inebranlable") and _combat.en_action() and not _combat.incante()


func _sur_coup(cible: Node3D, _sort: String, _voulu: int, _pris: int, evite: String, _critique: bool) -> void:
	if evite != "" or not _talents.permet("soif_de_sang") or _avant_le_sang > 0.0 or not is_instance_valid(cible) \
			or not cible.has_method("est_vivant") or cible.est_vivant():
		return
	_avant_le_sang = _talents.reglage("soif_de_sang", "entre_deux_s")
	var part: float = _talents.reglage("soif_de_sang", "part")
	# Avec un boss, ses petits ne sont pas une fontaine.
	if get_tree().get_nodes_in_group("boss").any(_boss_au_combat):
		part = _talents.reglage("soif_de_sang", "part_avec_un_boss")
	var heros: Personnage = _donnees.personnage
	get_node("/root/Debug").annoncer_soin(heros, "soif_de_sang")
	heros.modifier_pv(roundi(heros.obtenir_pv_max() * part))
	_noter("soif de sang : %.1f %% de la vie" % (part * 100.0))


func _boss_au_combat(boss: Node) -> bool:
	return boss is Node3D and boss.has_method("est_vivant") and boss.est_vivant() \
		and boss.global_position.distance_to(_joueur.global_position) < 80.0


# --- À chaque image -------------------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	_avant_le_sang = maxf(_avant_le_sang - delta, 0.0)
	for ennemi in _decouverts.keys():
		_decouverts[ennemi] -= delta
		if _decouverts[ennemi] <= 0.0 or not is_instance_valid(ennemi):
			_decouverts.erase(ennemi)
	if not _sous_les_pas.is_empty() or _sorts.ultimes.en_cours() == _sorts.ultimes.GEANT:
		_ecraser_sous_ses_pas(delta)


# Colosse : là où il marche, les petits tombent. Rien de plus que les renverser.
func _ecraser_sous_ses_pas(delta: float) -> void:
	for numero in _sous_les_pas.keys():
		_sous_les_pas[numero] -= delta
		if _sous_les_pas[numero] <= 0.0:
			_sous_les_pas.erase(numero)
	if _sorts.ultimes.en_cours() != _sorts.ultimes.GEANT or not _talents.permet("colosse") \
			or Vector2(_joueur.velocity.x, _joueur.velocity.z).length() < 1.0:
		return
	for ennemi: Node3D in _sorts.ennemis_atteignables():
		if _sous_les_pas.has(ennemi.get_instance_id()) or not _combat._a_portee(ennemi, _talents.reglage("colosse", "rayon_m")) \
				or not ennemi.has_method("repoussable") or not ennemi.repoussable():
			continue
		_sous_les_pas[ennemi.get_instance_id()] = _talents.reglage("colosse", "repit_s")
		var controles := Controles.de(ennemi)
		if controles != null:
			controles.projeter(ennemi.global_position - _joueur.global_position, 2.5, 0.35)


# --- Outils ------------------------------------------------------------------------------------

func _autour_de(cible: Node3D, rayon: float) -> Array:
	return _sorts.ennemis_atteignables().filter(func(e: Node3D) -> bool:
		return e != cible and Explosion.distance_au_corps(cible.global_position + Vector3.UP, e) <= rayon and _combat._en_vue(e))


# Sans repasser par force() ni apres() : un effet n'en déclenche pas un autre. Renvoie ceux
# qui sont encore debout.
func _blesser(ennemis: Array, degats: int, sort: String) -> Array:
	var touches: Array = []
	for ennemi: Node3D in ennemis:
		get_node("/root/Debug").annoncer_coup(sort)
		var donnes := CoupDonne.porter(ennemi, maxi(degats, 1))
		touches.append([ennemi, donnes, _combat._distance(ennemi)])
		_combat.coup_porte.emit(ennemi, donnes)
	if not touches.is_empty():
		Projectile.journaliser(get_tree(), sort, null, touches)
	return ennemis.filter(func(e: Variant) -> bool: return is_instance_valid(e) and e.est_vivant())


func _noter(message: String) -> void:
	get_node("/root/Debug").noter("talents", message)

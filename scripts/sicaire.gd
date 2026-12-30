extends Node
## =============================================================================
## sicaire.gd — La branche « Sicaire » des talents : des plaies, et le dos de l'ennemi
## =============================================================================
## Posé par sorts_talents.gd, comme frappes_talents.gd. Ses quatre sorts sont dans
## capacites.json, ses règles dans sicaire.json. Ils se mélangent avec ceux des autres
## branches et coûtent de la mana, comme eux. Ce qui est à cette branche :
##   - les PLAIES : la Piqûre en ouvre sur un ennemi, « Rouvrir les plaies » les
##     dépense toutes. Elles se referment s'il n'en ouvre plus ;
##   - le DOS : ces deux coups y valent plus. Après une volte ou un coup détourné, ils
##     comptent un instant comme dans le dos, même contre un boss qui n'en a pas ;
##   - la VOLTE : elle contourne la cible et l'amène derrière, le héros et la caméra
##     tournés vers elle. Un mur ou un trou sur le chemin : elle passe de l'autre côté, ou
##     devient une simple esquive.

const DosTourne := preload("res://scripts/dos_tourne.gd")
const EffetsSicaire := preload("res://scripts/effets_sicaire.gd")
const Explosion := preload("res://scripts/explosion.gd")
const Calques := preload("res://scripts/calques.gd")
const Coulisses := preload("res://scripts/coulisses.gd")
const CombatsDynamiques := preload("res://scripts/combats_dynamiques.gd")
const CoupDonne := preload("res://scripts/coup_donne.gd")
const Controles := preload("res://scripts/controles_ennemi.gd")
const Projectile := preload("res://scripts/projectile.gd")
const BUSTE := Vector3(0.0, 1.0, 0.0)
const PAS_DU_CHEMIN := 20
## Le héros vise encore la cible si la direction tenue s'en écarte de moins que ça.
const VERS_LA_CIBLE := 0.5  # cosinus de 60 degrés
const CHEMIN_REGLAGES := "res://scripts/bdd/data/sicaire.json"
const PIQURE := "piqure"
const DETOURNER := "detourner"
const ROUVRIR := "rouvrir_plaies"
const VOLTE := "volte"
const MILLE := "mille_coupures"

var _reglages: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(CHEMIN_REGLAGES))
var _combat: Node
var _joueur: CharacterBody3D
var _personnage: Personnage
var _plaies := {}        # identifiant de l'ennemi -> [l'ennemi, combien, secondes avant de se refermer, entailles]
var _talents: RefCounted
var _mille := 0.0        # secondes de « Mille coupures »
var _mille_en_tout := 0.0
var _avant_le_venin := 0.0
var _traverse := 0.0     # secondes pendant lesquelles sa volte blesse ce qu'elle croise
var _croises: Array = []
var _feinte := 0.0       # secondes : le prochain coup compte dans le dos
var _en_plein_effet := false  # un effet n'en déclenche pas un autre
var _ouverture := 0.0    # secondes pendant lesquelles tout coup compte comme dans le dos
var _a_pare := false     # la garde en cours a déjà payé
var _chemin: Curve3D     # celui de la volte en cours
var _cible: Node3D
var _centre := Vector3.ZERO  # où était la cible au départ
var _barrent: Array[String] = []  # ce qui a fermé chaque côté à la dernière volte
var _parcouru := 0.0
var _vitesse := 0.0


func _ready() -> void:
	_combat = get_parent().get_parent()  # sorts_talents.gd, puis combat_joueur.gd
	_joueur = _combat.get_parent()
	_personnage = get_node("/root/Joueur").personnage
	_talents = get_node("/root/Joueur").talents
	_combat.capacite_lancee.connect(_sur_capacite_lancee)
	get_node("/root/Joueur").coup_donne.connect(_sur_coup)


func _exit_tree() -> void:
	for id in _plaies.keys():
		_refermer(id)


func _physics_process(delta: float) -> void:
	_ouverture = maxf(_ouverture - delta, 0.0)
	_feinte = maxf(_feinte - delta, 0.0)
	_vivre_les_mille_coupures(delta)
	_blesser_au_passage(delta)
	_empoisonner(delta)
	for id in _plaies.keys():
		_plaies[id][2] -= delta
		var ennemi = _plaies[id][0]
		if _plaies[id][2] <= 0.0 or not is_instance_valid(ennemi) or not ennemi.est_vivant():
			_refermer(id)


# --- Les plaies ----------------------------------------------------------------

## Plaies ouvertes sur [param ennemi].
func plaies_de(ennemi: Node) -> int:
	return _plaies[ennemi.get_instance_id()][1] if ennemi != null and _plaies.has(ennemi.get_instance_id()) else 0


## Pourquoi [param capacite] ne part pas ; "" si elle peut.
func refus(capacite: Dictionary) -> String:
	if not capacite.has("rouvre_les_plaies") or plaies_de(_visee(capacite)) > 0:
		return ""
	return "Trop loin" if plaies_de(_combat._cible_du_clic()) > 0 else "Aucune plaie"


## Les dégâts de [param capacite] sur [param cible], à partir de [param degats].
func force(capacite: Dictionary, cible: Node3D, degats: int) -> int:
	if _talents.permet("duel") and _seul(cible):
		degats = roundi(degats * _talents.reglage("duel", "fois"))
	if not capacite.has("rouvre_les_plaies"):
		return degats
	var part := plaies_de(cible) / _regle("plaies_max")
	return maxi(roundi(degats * part * (float(capacite["facteur_de_dos"]) if dans_le_dos(cible) else 1.0)), 1)


## [param capacite] vient de toucher [param cible].
func apres_le_coup(capacite: Dictionary, cible: Node3D) -> void:
	if not capacite.has("plaies") and not capacite.has("rouvre_les_plaies"):
		return
	var de_dos := dans_le_dos(cible)
	if capacite.has("rouvre_les_plaies"):
		var combien := plaies_de(cible)
		_refermer(cible.get_instance_id())
		EffetsSicaire.rouvrir(_joueur.get_parent(), cible, _point_touche(cible), _vers(cible), combien, _saigne(cible))
		_noter("%d plaie%s sur %s%s" % [combien, "s rouvertes" if combien > 1 else " rouverte",
			get_node("/root/Debug").id_de(cible), ", dans le dos" if de_dos else ""])
		_apres_le_sang(cible, combien)
	elif capacite.has("plaies"):
		if cible.est_vivant():
			ouvrir(cible, int(capacite["plaies_de_dos" if de_dos else "plaies"]))
			if _talents.permet("venin"):
				var controles := Controles.de(cible)
				if controles != null:
					controles.ralentir(_talents.reglage("venin", "allure"), _talents.reglage("venin", "ralenti_s"))
		if de_dos:
			_rendre(float(capacite["rend_de_dos"]))
		EffetsSicaire.piquer(_joueur.get_parent(), cible, _point_touche(cible), _vers(cible), _saigne(cible))
		_noter("piqûre sur %s : %d sur %d%s" % [get_node("/root/Debug").id_de(cible), plaies_de(cible),
			int(_regle("plaies_max")), ", dans le dos" if de_dos else ""])


## Ouvre [param combien] plaies de plus sur [param cible], chacune visible sur son corps.
func ouvrir(cible: Node3D, combien: int) -> void:
	var id := cible.get_instance_id()
	if not _plaies.has(id):
		_plaies[id] = [cible, 0, 0.0, []]
	var plus: int = mini(_plaies[id][1] + combien, _plaies_max()) - _plaies[id][1]
	for i in plus:
		_plaies[id][3].append(EffetsSicaire.marquer(cible, _vers(cible), _plaies[id][1] + i, _saigne(cible)))
	_plaies[id][1] += maxi(plus, 0)
	_plaies[id][2] = _regle("plaies_s")


func _refermer(id: int) -> void:
	for entaille in _plaies[id][3]:
		if is_instance_valid(entaille):
			entaille.queue_free()
	_plaies.erase(id)


func _plaies_max() -> int:
	return int(_regle("plaies_max_mille" if _mille > 0.0 else "plaies_max"))


# « Rouvrir les plaies » : le sang éclabousse les voisins, ou lui rend un peu de vie.
func _apres_le_sang(cible: Node3D, combien: int) -> void:
	if _talents.permet("sang_vif"):
		var avant := _personnage.obtenir_pv()
		get_node("/root/Debug").annoncer_soin(_personnage, "sang_vif")
		_personnage.modifier_pv(roundi(_personnage.obtenir_pv_max() * _talents.reglage("sang_vif", "part_par_plaie") * combien))
		_noter("sang vif : %d de vie" % (_personnage.obtenir_pv() - avant))
	if _talents.permet("eclaboussure"):
		var degats := _part_d_attaque(_talents.reglage("eclaboussure", "part_par_plaie") * combien)
		for voisin: Node3D in get_parent().ennemis_atteignables().filter(func(e: Node3D) -> bool:
				return e != cible and Explosion.distance_au_corps(cible.global_position + BUSTE, e) <= _talents.reglage("eclaboussure", "rayon_m")):
			_blesser(voisin, degats, ROUVRIR)
			if voisin.est_vivant():
				ouvrir(voisin, 1)


# Venin : chaque plaie ouverte ronge un peu, une fois par seconde.
func _empoisonner(delta: float) -> void:
	_avant_le_venin -= delta
	if _avant_le_venin > 0.0 or not _talents.permet("venin"):
		return
	_avant_le_venin = 1.0
	for id in _plaies.keys():
		var ennemi = _plaies[id][0]
		if is_instance_valid(ennemi) and ennemi.est_vivant():
			_blesser(ennemi, _part_d_attaque(_talents.reglage("venin", "part") * _plaies[id][1]), PIQURE)


# --- Mille coupures ------------------------------------------------------------------

func _vivre_les_mille_coupures(delta: float) -> void:
	if _mille <= 0.0:
		return
	_mille -= delta
	_combat._signaler_case(MILLE, maxf(_mille, 0.0))
	if _talents.permet("frenesie"):  # tout revient deux fois plus vite
		for id: String in _combat._recharges:
			if id != MILLE:
				_combat._recharges[id] = maxf(_combat._recharges[id] - delta, 0.0)
		var automatique := _combat.get_node_or_null("CoupAutomatique")
		if automatique != null:
			automatique._attente -= delta
	if _mille <= 0.0:
		_noter("mille coupures : fini")
		_combat._signaler_recharge(MILLE)


## Vrai pendant « Mille coupures ».
func dechaine() -> bool:
	return _mille > 0.0


func _sur_coup(cible: Node3D, _sort: String, _voulu: int, _pris: int, evite: String, _critique: bool) -> void:
	if _mille <= 0.0 or evite != "" or _en_plein_effet or not is_instance_valid(cible) or not cible.has_method("est_vivant"):
		return
	if cible.est_vivant():
		ouvrir(cible, 1)
	elif _talents.permet("chasse_ouverte") and _mille_en_tout < _talents.reglage("chasse_ouverte", "au_plus_s"):
		_mille += _talents.reglage("chasse_ouverte", "par_mort_s")
		_mille_en_tout += _talents.reglage("chasse_ouverte", "par_mort_s")
		_noter("mille coupures : prolongées")


# --- La règle du sicaire --------------------------------------------------------------

# Personne d'autre près de [param cible].
func _seul(cible: Node3D) -> bool:
	return not get_parent().ennemis_atteignables().any(func(e: Node3D) -> bool:
		return e != cible and e.global_position.distance_to(cible.global_position) < _talents.reglage("duel", "rayon_m"))


## Ce que devient son allure : plus vif sur la piste d'un ennemi blessé.
func allure() -> float:
	if not _talents.permet("piste"):
		return 1.0
	for id in _plaies:
		var ennemi = _plaies[id][0]
		if is_instance_valid(ennemi) and ennemi.global_position.distance_to(_joueur.global_position) < _talents.reglage("piste", "rayon_m"):
			return _talents.reglage("piste", "vitesse")
	return 1.0


# --- Le dos --------------------------------------------------------------------

## Vrai si un coup porté maintenant à [param cible] compte comme dans le dos.
func dans_le_dos(cible: Node3D) -> bool:
	return _ouverture > 0.0 or _feinte > 0.0 or regard(cible).dot(_vers(cible)) > cos(deg_to_rad(_regle("demi_angle_dos")))


## Vers où regarde [param cible], à plat ; nul si elle n'a ni face ni dos.
static func regard(cible: Node3D) -> Vector3:
	if cible.has_method("avant"):
		return cible.avant()
	var modele: Node3D = cible.get("modele_racine")
	if modele == null:
		return Vector3.ZERO
	var angle: float = modele.global_rotation.y - cible.decalage_orientation
	return Vector3(sin(angle), 0.0, cos(angle))


## La garde [param garde] vient d'arrêter un coup. Le bouclier, lui, ne rend rien.
func coup_pare(garde: Dictionary) -> void:
	if garde.get("id", "") != DETOURNER or _a_pare:
		return  # le feu touche à chaque image : une garde ne paie qu'une fois
	_a_pare = true
	_ouverture = maxf(_ouverture, _regle("ouverture_parade_s"))
	var avant: int = _personnage.obtenir_mana()
	_rendre(_regle("parade_rend"))
	_combat._recharges["volte"] = 0.0
	_combat._signaler_recharge("volte")
	_noter("coup détourné : +%d de mana, volte prête" % (_personnage.obtenir_mana() - avant))
	var proches: Array = get_parent().ennemis_atteignables().filter(func(e: Node3D) -> bool: return _combat._distance(e) < 10.0)
	if _talents.permet("disparu"):
		for ennemi: Node3D in proches:
			DosTourne.surprendre(ennemi, _talents.reglage("disparu", "duree_s"))
		_noter("disparu : ils le cherchent")
	proches.sort_custom(func(a: Node3D, b: Node3D) -> bool: return _combat._distance(a) < _combat._distance(b))
	if _talents.permet("riposte") and not proches.is_empty() and _combat._distance(proches[0]) < _talents.reglage("riposte", "portee_m"):
		_blesser(proches[0], _part_d_attaque(_talents.reglage("riposte", "part")), DETOURNER)
		if proches[0].est_vivant():
			ouvrir(proches[0], 1)


func _sur_capacite_lancee(capacite: Dictionary) -> void:
	if capacite.get("id", "") == DETOURNER:
		_a_pare = false
		_noter("garde levée")
	if capacite.get("effet", "") in CombatsDynamiques.ESQUIVES and _talents.permet("feinte"):
		_feinte = _talents.reglage("feinte", "duree_s")
	elif _feinte > 0.0 and capacite.has("degats"):
		_feinte = minf(_feinte, float(capacite.get("delai_impact", 0.0)) + 0.1)  # celui-ci, et lui seul


# --- La volte ------------------------------------------------------------------

## Fait l'effet de [param capacite]. Renvoie false s'il n'est pas d'ici.
func appliquer(capacite: Dictionary) -> bool:
	if capacite.get("effet", "") == MILLE:
		_mille = float(capacite["duree"])
		_mille_en_tout = 0.0
		_noter("mille coupures : %.0f s" % _mille)
		return true
	if capacite.get("effet", "") != VOLTE:
		return false
	_partir_de_volte()
	_barrent.clear()
	var demande: Vector3 = _joueur.direction_demandee()
	var cible := _visee(capacite)
	if cible != null and (demande == Vector3.ZERO or demande.dot(_vers(cible)) > VERS_LA_CIBLE) \
			and _tracer(cible, capacite):
		_ouverture = maxf(_ouverture, _regle("ouverture_volte_s"))
		var surpris := DosTourne.surprendre(cible, _regle("surprise_s"))
		_noter("volte dans le dos de %s en %.2f s%s" % [get_node("/root/Debug").id_de(cible),
			_chemin.get_baked_length() / _vitesse, ", surpris" if surpris else ""])
		return true
	var direction: Vector3 = demande if demande != Vector3.ZERO else _joueur.devant()
	_combat._dash_restant = capacite["duree"]
	_combat._dash_vitesse = direction * (float(capacite["distance"]) / float(capacite["duree"]))
	_combat.regarder(direction)
	_noter("volte : esquive de %.0f m%s" % [capacite["distance"],
		"" if _barrent.is_empty() else ", chemins barrés par " + " et ".join(_barrent)])
	return true


# Le chemin jusque dans son dos, par le côté le plus court, sinon par l'autre. Faux
# si un mur ou un trou barre les deux.
func _tracer(cible: Node3D, capacite: Dictionary) -> bool:
	_centre = cible.global_position
	var depuis := _joueur.global_position - _centre
	depuis.y = 0.0
	var angle := atan2(depuis.x, depuis.z)
	var dos := -regard(cible) if regard(cible) != Vector3.ZERO else -depuis
	var tour := wrapf(atan2(dos.x, dos.z) - angle, -PI, PI)
	for essai: float in [tour, tour - signf(tour) * TAU]:
		var chemin := _contour(cible, angle, essai, depuis.length(), float(capacite["ecart_dos"]))
		var barre := _ce_qui_barre(chemin)
		if barre != "":
			_barrent.append(barre)
			continue
		_chemin = chemin
		_cible = cible
		_parcouru = 0.0
		var duree := clampf(chemin.get_baked_length() / float(capacite["vitesse"]),
			float(capacite["duree"]), float(capacite["duree_max"]))
		_vitesse = maxf(chemin.get_baked_length() / duree, 0.1)
		_combat._occupe = maxf(_combat._occupe, duree)
		return true
	return false


# D'abord droit sur la cible, puis autour d'elle, à [param ecart] m de son bord.
func _contour(cible: Node3D, angle: float, tour: float, distance: float, ecart: float) -> Curve3D:
	var chemin := Curve3D.new()
	chemin.add_point(_joueur.global_position)
	for i in range(1, PAS_DU_CHEMIN + 1):
		var t := float(i) / PAS_DU_CHEMIN
		var ici := angle + tour * smoothstep(0.25, 1.0, t)
		var direction := Vector3(sin(ici), 0.0, cos(ici))
		var rayon := lerpf(distance, 0.0, minf(t / 0.4, 1.0))
		chemin.add_point(Vector3(_centre.x, _joueur.global_position.y, _centre.z)
			+ direction * maxf(rayon, _bord(cible, direction, distance) + ecart))
	return chemin


# À quelle distance du centre finit son corps dans cette direction. On vient de loin et
# on avance d'autant qu'il reste d'espace : un corps long n'a pas le même bord partout.
func _bord(cible: Node3D, direction: Vector3, distance: float) -> float:
	if not cible.has_method("distance_bord"):
		return 0.0
	var rayon := distance + 15.0
	for i in 12:
		rayon -= cible.distance_bord(_centre + direction * rayon)
	return maxf(rayon, 0.0)


# Le nom de ce qui barre ce chemin, pour le journal ; "" : il est libre.
func _ce_qui_barre(chemin: Curve3D) -> String:
	var monde: Node3D = _joueur.get_parent()
	var espace := _joueur.get_world_3d().direct_space_state
	for i in range(1, chemin.point_count):
		var ici := chemin.get_point_position(i)
		var obstacle := Explosion.obstacle(monde, chemin.get_point_position(i - 1) + BUSTE, ici + BUSTE)
		if not obstacle.is_empty():
			return str(obstacle["collider"].name)
		var sol := PhysicsRayQueryParameters3D.create(ici + BUSTE * 1.5, ici + Vector3.DOWN * 2.5,
			Calques.DECOR, [_joueur.get_rid()])
		if espace.intersect_ray(sol).is_empty():
			return "le vide"
	return ""


## Vrai quand la volte déplace le héros ; vitesse() dit alors comment.
func deplace() -> bool:
	return _chemin != null


func vitesse(delta: float) -> Vector3:
	_parcouru += _vitesse * delta
	var longueur := _chemin.get_baked_length()
	var but := _chemin.sample_baked(minf(_parcouru, longueur))
	if is_instance_valid(_cible):
		but += _cible.global_position - _centre  # elle a bougé entre-temps
	var ecart := but - _joueur.global_position
	ecart.y = 0.0
	_se_retourner(delta, maxf(longueur - _parcouru, 0.0) / _vitesse)
	if _parcouru >= longueur:
		_chemin = null
		if is_instance_valid(_cible):
			_combat.regarder(_vers(_cible))
	elif ecart.length() > 0.05:
		_combat.regarder(ecart.normalized())
	return (ecart / delta).limit_length(_vitesse * 1.5)


# Le héros et la caméra tournent ensemble, peu à peu : à l'arrivée, l'ennemi est devant eux.
func _se_retourner(delta: float, reste: float) -> void:
	if not _reglages["se_retourne"] or not is_instance_valid(_cible):
		return
	var vers := _vers(_cible)
	if vers != Vector3.ZERO:
		_joueur.camera_rig.tourner(angle_difference(_joueur.cap, atan2(vers.x, vers.z)) * minf(delta / maxf(reste, delta), 1.0), 0.0, true)


## Étourdi, mort ou coupé : la volte s'arrête là.
func arreter() -> void:
	_chemin = null


# --- Interne -------------------------------------------------------------------

# L'ennemi désigné s'il est à portée, sinon le plus proche : comme _viser() de
# combat_joueur.gd.
func _visee(capacite: Dictionary) -> Node3D:
	var designee: Node3D = _combat._cible_du_clic()
	if designee != null and designee.est_vivant() and not Coulisses.y_est(designee) \
			and _combat._a_portee(designee, capacite["portee"], capacite["hauteur_max"]):
		return designee
	return _combat._ennemi_le_plus_proche(capacite)


func _vers(cible: Node3D) -> Vector3:
	var vers := cible.global_position - _joueur.global_position
	return Vector3(vers.x, 0.0, vers.z).normalized()


func _point_touche(cible: Node3D) -> Vector3:
	return _joueur.global_position + BUSTE + _vers(cible) * maxf(_combat._distance(cible), 0.3)


# Les autres n'ont pas de sang : os, pierre, bois. Il en vole des éclats.
func _saigne(cible: Node3D) -> bool:
	var qui: Dictionary = cible.donnees if "donnees" in cible else {}
	return qui.get("famille", "") in _reglages["saignent"] or qui.get("id", "") in _reglages["saignent"]


# Une volte part : elle blesse sur son passage, ou laisse son ombre derrière elle.
func _partir_de_volte() -> void:
	if _talents.permet("traversee"):
		_traverse = _talents.reglage("traversee", "duree_s")
		_croises = []
	if _talents.permet("ombre"):
		EffetsSicaire.laisser_une_ombre(_joueur)
		var trompes := 0
		for ennemi: Node3D in get_parent().ennemis_atteignables():
			if _combat._distance(ennemi) < _talents.reglage("ombre", "rayon_m") and DosTourne.surprendre(ennemi, _talents.reglage("ombre", "duree_s")):
				trompes += 1
		_noter("ombre : %d trompés" % trompes)


func _blesser_au_passage(delta: float) -> void:
	if _traverse <= 0.0:
		return
	_traverse -= delta
	for ennemi: Node3D in get_parent().ennemis_atteignables():
		if ennemi in _croises or not _combat._a_portee(ennemi, _talents.reglage("traversee", "rayon_m")):
			continue
		_croises.append(ennemi)
		_blesser(ennemi, _part_d_attaque(_talents.reglage("traversee", "part")), VOLTE)
		if ennemi.est_vivant():
			ouvrir(ennemi, 1)


func _part_d_attaque(part: float) -> int:
	return maxi(roundi(get_node("/root/Joueur").attaque_automatique() * part), 1)


func _blesser(ennemi: Node3D, degats: int, sort: String) -> void:
	_en_plein_effet = true
	get_node("/root/Debug").annoncer_coup(sort)
	var donnes := CoupDonne.porter(ennemi, degats)
	_en_plein_effet = false
	_combat.coup_porte.emit(ennemi, donnes)
	Projectile.journaliser(get_tree(), sort, ennemi, [[ennemi, donnes, _combat._distance(ennemi)]])


# En part de la mana au maximum : la même valeur à tout niveau (comme mise_a_mort.gd).
func _rendre(part: float) -> void:
	get_parent().communs.rendre_mana(part, "")


func _regle(nom: String) -> float:
	return float(_reglages[nom])


func _noter(message: String) -> void:
	get_node("/root/Debug").noter("sicaire", message)

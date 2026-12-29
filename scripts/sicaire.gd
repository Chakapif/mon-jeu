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
const ICONE_PLAIE := preload("res://assets/icones/classes/plaie.svg")
const BUSTE := Vector3(0.0, 1.0, 0.0)
const PAS_DU_CHEMIN := 20
## Le héros vise encore la cible si la direction tenue s'en écarte de moins que ça.
const VERS_LA_CIBLE := 0.5  # cosinus de 60 degrés
## Dernières secondes d'une plaie : son signe pâlit.
const PLAIE_PALE_S := 2.5
const CHEMIN_REGLAGES := "res://scripts/bdd/data/sicaire.json"
const PIQURE := "piqure"
const DETOURNER := "detourner"

var _reglages: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(CHEMIN_REGLAGES))
var _combat: Node
var _joueur: CharacterBody3D
var _personnage: Personnage
var _plaies := {}        # identifiant de l'ennemi -> [l'ennemi, combien, secondes avant de se refermer]
var _ouverture := 0.0    # secondes pendant lesquelles tout coup compte comme dans le dos
var _a_pare := false     # la garde en cours a déjà payé
var _chemin: Curve3D     # celui de la volte en cours
var _cible: Node3D
var _centre := Vector3.ZERO  # où était la cible au départ
var _barrent: Array[String] = []  # ce qui a fermé chaque côté à la dernière volte
var _parcouru := 0.0
var _vitesse := 0.0
var _signes: HBoxContainer


func _ready() -> void:
	_combat = get_parent().get_parent()  # sorts_talents.gd, puis combat_joueur.gd
	_joueur = _combat.get_parent()
	_personnage = get_node("/root/Joueur").personnage
	_combat.capacite_lancee.connect(_sur_capacite_lancee)
	_montrer_les_signes.call_deferred()  # à l'ouverture de la carte, Ciblage vient après


func _exit_tree() -> void:
	if is_instance_valid(_signes):
		_signes.queue_free()


func _physics_process(delta: float) -> void:
	_ouverture = maxf(_ouverture - delta, 0.0)
	for id in _plaies.keys():
		_plaies[id][2] -= delta
		var ennemi = _plaies[id][0]
		if _plaies[id][2] <= 0.0 or not is_instance_valid(ennemi) or not ennemi.est_vivant():
			_plaies.erase(id)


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
		_plaies.erase(cible.get_instance_id())
		EffetsSicaire.rouvrir(_joueur.get_parent(), cible, _point_touche(cible), _vers(cible), combien, _saigne(cible))
		_noter("%d plaie%s sur %s%s" % [combien, "s rouvertes" if combien > 1 else " rouverte",
			get_node("/root/Debug").id_de(cible), ", dans le dos" if de_dos else ""])
	elif capacite.has("plaies"):
		if cible.est_vivant():
			_plaies[cible.get_instance_id()] = [cible,
				mini(plaies_de(cible) + int(capacite["plaies_de_dos" if de_dos else "plaies"]), int(_regle("plaies_max"))),
				_regle("plaies_s")]
		if de_dos:
			_rendre(float(capacite["rend_de_dos"]))
		EffetsSicaire.piquer(_joueur.get_parent(), cible, _point_touche(cible), _vers(cible), _saigne(cible))
		_noter("piqûre sur %s : %d sur %d%s" % [get_node("/root/Debug").id_de(cible), plaies_de(cible),
			int(_regle("plaies_max")), ", dans le dos" if de_dos else ""])


# --- Le dos --------------------------------------------------------------------

## Vrai si un coup porté maintenant à [param cible] compte comme dans le dos.
func dans_le_dos(cible: Node3D) -> bool:
	return _ouverture > 0.0 or regard(cible).dot(_vers(cible)) > cos(deg_to_rad(_regle("demi_angle_dos")))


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


func _sur_capacite_lancee(capacite: Dictionary) -> void:
	if capacite.get("id", "") == DETOURNER:
		_a_pare = false
		_noter("garde levée")


# --- La volte ------------------------------------------------------------------

## Fait l'effet de [param capacite]. Renvoie false s'il n'est pas d'ici.
func appliquer(capacite: Dictionary) -> bool:
	if capacite.get("effet", "") != "volte":
		return false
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


# Cinq gouttes sous la vie de la cible : pleines pour les plaies ouvertes.
func _montrer_les_signes() -> void:
	var ciblage := _joueur.get_node_or_null("Ciblage")
	if ciblage == null:
		return
	_signes = HBoxContainer.new()
	_signes.name = "Plaies"
	_signes.alignment = BoxContainer.ALIGNMENT_CENTER
	_signes.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for i in int(_regle("plaies_max")):
		var goutte := TextureRect.new()
		goutte.texture = ICONE_PLAIE
		goutte.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		goutte.custom_minimum_size = Vector2(28, 28)
		goutte.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_signes.add_child(goutte)
	ciblage._cadre.get_node("Haut/Cadre/Contenu").add_child(_signes)


func _process(_delta: float) -> void:
	if _signes == null:
		return
	_signes.visible = _personnage.sorts.connait(PIQURE)
	if not _signes.visible:
		return
	var cible: Node3D = _combat._cible_du_clic()
	var ouvertes := plaies_de(cible)
	var visible_a := 1.0
	if ouvertes > 0:
		visible_a = clampf(_plaies[cible.get_instance_id()][2] / PLAIE_PALE_S, 0.35, 1.0)
	for i in _signes.get_child_count():
		(_signes.get_child(i) as TextureRect).modulate = Color(0.78, 0.09, 0.07, visible_a) if i < ouvertes \
			else Color(0.0, 0.0, 0.0, 0.45)


# En part de la mana au maximum : la même valeur à tout niveau (comme mise_a_mort.gd).
func _rendre(part: float) -> void:
	_combat.stats.restaurer_mana(ceili(_personnage.obtenir_mana_max() * part))


func _regle(nom: String) -> float:
	return float(_reglages[nom])


func _noter(message: String) -> void:
	get_node("/root/Debug").noter("sicaire", message)

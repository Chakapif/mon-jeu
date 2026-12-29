extends "res://scripts/gardien.gd"
## =============================================================================
## gardien_realiste.gd — Un gardien des îles qui bouge comme une bête
## =============================================================================
## Mêmes attaques, mêmes durées, même vie que gardien.gd : seul ce que l'on voit
## change. Il se tourne au lieu de pivoter d'un coup, ses pas suivent sa vitesse
## (les pieds ne glissent pas), ses gestes se fondent, et un coup reçu le secoue
## sans rien interrompre. Données : data/gardiens_realistes.json.

const Realistes := preload("res://scripts/gardiens_realistes.gd")
const Sursaut := preload("res://scripts/sursaut.gd")
const Poursuite := preload("res://scripts/poursuite_gardien.gd")
const A_L_ARRET := 0.2     # m/s : en dessous, il ne marche pas
const TOURNE_A_PEINE := 0.4  # rad/s : en dessous, il ne lève pas les pattes

var anim_tourne := ""
var _cap := 0.0
var _sursaut: Sursaut
var _poursuite: Poursuite  # null : il ne quitte pas son île


func _lire_la_fiche() -> Dictionary:
	return Realistes.fiche(id_pnj)


func _varier_les_animations() -> void:
	super()
	anim_tourne = donnees["animations"].get("tourne", "")


func _clips_en_plus() -> Array:
	return super() + [anim_tourne]


func _boucles_en_plus() -> Array:
	return super() + [anim_tourne]


func _ready() -> void:
	super()
	if not Realistes.poursuite().is_empty():
		_poursuite = Poursuite.new(self, Realistes.poursuite())
	_regarder(centre_ile - global_position)  # il sort du portail face à l'île
	modele_racine.global_rotation.y = _cap
	var barre := get_node_or_null("BarreVie") as Node3D
	if barre != null:
		barre.position.y = float(reglage["barre_m"])
	var squelettes := modele_racine.find_children("*", "Skeleton3D", true, false)
	var clip := bibliotheque_animations + "/" + anim_touche
	if not squelettes.is_empty() and lecteur.has_animation(clip):
		_sursaut = Sursaut.new()
		_sursaut.preparer(squelettes[0], lecteur.get_animation(clip))
		squelettes[0].add_child(_sursaut)


func _physics_process(delta: float) -> void:
	var avant := global_position
	if _poursuite == null or etat == Etat.MORT or not actif or not _poursuite.avancer(delta):
		super(delta)
	if etat == Etat.MORT or not actif:
		return
	if _poursuite != null and _poursuite.etape == Poursuite.EN_L_AIR:
		_pivoter(delta)
		return
	if en_bas() and zones.is_empty() and not _poursuite.au_sec(global_position):
		global_position = avant  # il s'arrête au bord de l'eau
	_accorder_les_pas((global_position - avant) / delta, _pivoter(delta))


## Vrai quand il a sauté de son île après le joueur.
func en_bas() -> bool:
	return _poursuite != null and _poursuite.au_sol()


func sur_l_ile(point: Vector3) -> bool:
	return _poursuite.a_portee(point) if en_bas() else super(point)


# En bas, à la hauteur du sol sous chaque point.
func _ramener(point: Vector3) -> Vector3:
	var ici := super(point)
	if en_bas():
		ici.y = _poursuite.sol(Vector3(ici.x, point.y, ici.z))
	return ici


func _zone(centre: Vector3, rayon: float, devant := Vector3.BACK, demi_angle := 180.0) -> Dictionary:
	var zone := super(centre, rayon, devant, demi_angle)
	if en_bas():
		zone["centre"].y = _poursuite.sol(centre)
	return zone


## Il vise tout de suite, son corps suit : l'attaque part vers le même point qu'avant.
func _regarder(direction: Vector3) -> void:
	_cap = atan2(direction.x, direction.z) + decalage_orientation


# Renvoie sa vitesse de rotation, en radians par seconde.
func _pivoter(delta: float) -> float:
	var ici := modele_racine.global_rotation.y
	var reste := angle_difference(ici, _cap)
	var allure := minf(absf(reste) * 8.0, float(reglage["pivote_rad_s"]))
	modele_racine.global_rotation.y = rotate_toward(ici, _cap, allure * delta)
	return allure * signf(reste)


# Marche, demi-tour ou repos ; l'attaque et la chute gardent leur durée.
func _accorder_les_pas(deplacement: Vector3, rotation_s: float) -> void:
	var geste := lecteur.current_animation.get_file() if lecteur.is_playing() else ""
	if geste == anim_attaque:
		return
	var devant := Vector3.BACK.rotated(Vector3.UP, modele_racine.global_rotation.y - decalage_orientation)
	var allure := Vector2(deplacement.x, deplacement.z).length()
	if allure > A_L_ARRET and zones.is_empty():
		_jouer(anim_poursuite)
		lecteur.speed_scale = allure / float(reglage["marche_m_s"]) * (1.0 if deplacement.dot(devant) >= 0.0 else -1.0)
	elif absf(rotation_s) > TOURNE_A_PEINE and anim_tourne != "":
		_jouer(anim_tourne)
		lecteur.speed_scale = rotation_s / float(reglage["tourne_rad_s"])
	else:
		_jouer(anim_repos)


## Un geste se fond dans le suivant. Celui qui joue déjà continue.
func _jouer(nom: String, depuis_le_debut := false) -> void:
	var complet := bibliotheque_animations + "/" + nom
	if not lecteur.has_animation(complet):
		return
	if lecteur.current_animation == complet and lecteur.is_playing():
		if depuis_le_debut:
			lecteur.seek(0.0)
		return
	lecteur.speed_scale = 1.0
	lecteur.play(complet, float(reglage["fondu_s"]))


func subir_degats(montant: int) -> void:
	var pv := personnage.obtenir_pv()
	super(montant)
	if _sursaut != null and etat != Etat.MORT and personnage.obtenir_pv() < pv:
		_sursaut.partir()

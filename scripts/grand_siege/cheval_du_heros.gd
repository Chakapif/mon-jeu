extends Node3D
## =============================================================================
## cheval_du_heros.gd — Le cheval qu'on dirige à la dernière charge, et d'où l'on frappe
## =============================================================================
## Une monture pour vol_plane.gd (enfourcher(), conduire(), quitter_la_selle()). On monte en allant à
## lui. Il va où vont les touches de course ; sans touche, il suit « suivre_qui » (le roi), ou s'arrête.
## Ses murs, ses pentes et ses chutes sont ceux du héros à pied : le corps reste au sol, seul ce qu'on
## voit de lui est en selle. Les armes et les sorts du héros marchent (laisse_frapper), sauf ce qui le
## déplace ; les jambes restent en selle (jambes_en_selle.gd) et le buste se tourne vers le coup.
## Un étourdissement désarçonne : le cheval attend, on remonte.
## Réglages : « cheval » dans derniere_charge.json. Journal : [siege], « le héros monte à cheval », etc.

const Troupe := preload("res://scripts/grand_siege/troupe_a_cheval.gd")
const Jambes := preload("res://scripts/grand_siege/jambes_en_selle.gd")
const Etourdissement := preload("res://scripts/etourdissement.gd")

signal monte
signal descendu(pourquoi: String)

var nuit: Node3D
var reglages: Dictionary
## Où il va quand aucune touche n'est tenue : () -> Vector3, ou rien.
var suivre_qui := Callable()
## Faux : il ne se laisse pas monter (il n'est pas encore là, ou il est tombé).
var libre := false
var en_selle := false
var vitesse := 0.0

var _dessin: MultiMeshInstance3D
var _joueur: CharacterBody3D
var _jambes: SkeletonModifier3D
var _pilote: Skeleton3D
var _cap := 0.0
var _cap_mis := 0.0        # celui donné au corps au dernier pas : s'il a changé, un coup l'a tourné
var _vise := 0.0
var _vise_dure := 0.0
var _chute := 0.0
var _repos_dans := 0.0     # s avant de pouvoir remonter
var _tombe := -1.0         # depuis qu'il s'abat
var _hauteur := 0.0
var _avant := Vector3.ZERO # la place du corps visible avant la selle


func _init() -> void:
	name = "ChevalDuHeros"


func _ready() -> void:
	_dessin = Troupe.new()
	add_child(_dessin)
	_dessin.top_level = true
	_dessin.preparer(nuit, 1, true, _couleur("robe"), _couleur("housse"))


func _couleur(nom: String) -> Color:
	var c: Array = reglages[nom]
	return Color(c[0], c[1], c[2])


## Il attend là, tourné vers [param vers] (radians).
func attendre(ou: Vector3, vers: float) -> void:
	global_position = ou
	_cap = vers
	libre = true


## C'est le héros qui frappe, avec ses armes (combat_joueur.gd, en_selle).
func laisse_frapper() -> bool:
	return true


## Devant lui.
func avant() -> Vector3:
	return Vector3(sin(_cap), 0.0, cos(_cap))


func _physics_process(delta: float) -> void:
	_repos_dans = maxf(_repos_dans - delta, 0.0)
	if not en_selle:
		vitesse = move_toward(vitesse, 0.0, 12.0 * delta)
		if libre and _tombe < 0.0 and _repos_dans <= 0.0 and _a_portee():
			_monter()
	_dessiner(delta)


func _a_portee() -> bool:
	var lui: CharacterBody3D = nuit.heros()
	return lui != null and lui.get_node("CombatJoueur").est_vivant() and not lui.get_node("VolPlane").actif() and not Etourdissement.est_etourdi(lui) \
		and lui.global_position.distance_to(global_position) < float(reglages["monter_m"])


func _monter() -> void:
	_joueur = nuit.heros()
	if not _joueur.get_node("VolPlane").enfourcher(self):  # refusé : il reste où il est
		_repos_dans = 1.0
		return
	en_selle = true
	_joueur.global_position = global_position + Vector3.UP * 0.05
	_joueur.reset_physics_interpolation()
	_joueur.get_node("VolPlane").point_de_depart = _joueur.global_position
	_chute = 0.0
	_vise = 0.0
	_cap_mis = _joueur.knight.rotation.y
	_avant = _joueur.knight.position
	_hauteur = float(reglages["buste_m"]) - 0.8
	_pilote = _joueur.knight.find_children("*", "Skeleton3D", true, false)[0]
	_jambes = Jambes.new()
	_jambes.name = "JambesEnSelle"
	_pilote.add_child(_jambes)
	_pilote.move_child(_jambes, 0)
	nuit.noter("le héros monte à cheval, en %s" % _joueur.global_position.snappedf(0.1))
	monte.emit()


# --- Le conduire (vol_plane.gd) ---------------------------------------------------------------

func conduire(delta: float) -> void:
	if not _joueur.get_node("CombatJoueur").est_vivant():
		_joueur.get_node("VolPlane").arreter("le héros est mort")
		return
	if Etourdissement.est_etourdi(_joueur):
		_joueur.get_node("VolPlane").arreter("un coup l'a étourdi : il tombe de cheval")
		return
	var pleine := float(reglages["vitesse_m_s"])
	var voulue: Vector3 = _joueur.direction_demandee()
	var allure := pleine if voulue != Vector3.ZERO else 0.0
	if voulue == Vector3.ZERO and suivre_qui.is_valid():
		var vers: Vector3 = (suivre_qui.call() - _joueur.global_position).slide(Vector3.UP)
		if vers.length() > 1.0:
			voulue = vers.normalized()
			allure = minf(vers.length() * 2.0, pleine)
	if voulue != Vector3.ZERO:
		var ecart := angle_difference(_cap, atan2(voulue.x, voulue.z))
		var tour := deg_to_rad(float(reglages["tourne_deg_s"])) * delta
		_cap += clampf(ecart, -tour, tour)
		allure *= 1.0 - 0.6 * smoothstep(0.6, 2.4, absf(ecart))  # il ralentit dans un demi-tour
	vitesse = move_toward(vitesse, allure, float(reglages["acceleration"]) * delta)
	_chute = 0.0 if _joueur.is_on_floor() else _chute - _joueur.gravite * delta
	var devant := Vector3(sin(_cap), 0.0, cos(_cap))
	_joueur.velocity = devant * vitesse + Vector3.UP * (_chute - 1.0)
	_joueur.move_and_slide()
	# Contre un mur, il s'arrête au lieu de galoper sur place.
	var vraie: float = _joueur.get_real_velocity().slide(Vector3.UP).length()
	vitesse = minf(vitesse, vraie + float(reglages["acceleration"]) * delta * 2.0)
	global_position = _joueur.global_position
	_asseoir(delta, devant)


# Ce qu'on voit du héros : à hauteur de selle, dans le sens du cheval, le buste vers ce qu'il frappe.
func _asseoir(delta: float, devant: Vector3) -> void:
	var corps: Node3D = _joueur.knight
	var tourne := angle_difference(_cap_mis, corps.rotation.y)
	_vise_dure -= delta
	if absf(tourne) > 0.02 and _joueur.get_node("CombatJoueur").reste_de_l_attaque() > 0.0:
		_vise = corps.rotation.y
		_vise_dure = 0.7
	_jambes.tourne = clampf(angle_difference(_cap, _vise), -1.4, 1.4) if _vise_dure > 0.0 else 0.0
	_cap_mis = _cap
	var buste := (corps.global_transform.affine_inverse() * _pilote.global_transform * HerosVisible.pose(_pilote, "chest").origin).y
	_hauteur = lerpf(_hauteur, float(reglages["buste_m"]) - buste, minf(delta * 10.0, 1.0))
	corps.rotation = Vector3(0.0, _cap, 0.0)
	corps.position = Vector3(0.0, _hauteur, 0.0) + devant * float(reglages["assis_devant_m"])


## Appelé par vol_plane.gd quand il descend, quelle qu'en soit la cause.
func quitter_la_selle(pourquoi: String) -> void:
	if not en_selle:
		return
	en_selle = false
	_repos_dans = float(reglages["remonter_s"])
	if is_instance_valid(_jambes):
		_jambes.queue_free()
	if is_instance_valid(_joueur):
		_joueur.knight.position = _avant
		_joueur.velocity = Vector3.ZERO
		# À côté du cheval, pas dedans.
		global_position = _joueur.global_position - Vector3(cos(_cap), 0.0, -sin(_cap)) * 1.2
	nuit.noter("le héros descend de cheval : %s" % pourquoi)
	descendu.emit(pourquoi)


func descendre(pourquoi: String) -> void:
	if en_selle:
		_joueur.get_node("VolPlane").arreter(pourquoi)


## Il s'abat pour de bon : on continue à pied.
func s_abattre() -> void:
	libre = false
	if _tombe >= 0.0:
		return
	_tombe = 0.0
	descendre("son cheval s'abat au milieu de l'armée")


# --- Le dessin ---------------------------------------------------------------------------------

func _dessiner(delta: float) -> void:
	_dessin.souffler(vitesse / float(reglages["vitesse_m_s"]))
	if not libre and not en_selle and _tombe < 0.0:
		_dessin.cacher(0)
		return
	var base := Basis(Vector3.UP, _cap)
	var ou := global_position
	var quoi := "galop" if vitesse > 0.8 else "attente"
	if _tombe >= 0.0:  # il se cabre, bascule sur le flanc et reste là
		_tombe += delta
		quoi = "cabre" if _tombe < 1.2 else "attente"
		var couche := smoothstep(0.7, 1.5, _tombe)
		base = Basis(Vector3(sin(_cap), 0.0, cos(_cap)), couche * 1.45) * base
		ou.y += couche * 0.35
	_dessin.poser(0, Transform3D(base.scaled(Vector3.ONE * float(reglages["taille"])), ou), quoi, vitesse, delta)

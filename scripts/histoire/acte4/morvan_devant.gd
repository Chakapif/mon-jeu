extends Node
## =============================================================================
## morvan_devant.gd — Il n'a plus de pouvoir, plus de voix, et il se met encore devant toi
## =============================================================================
## Histoire, quête 17 (« Morvan »), étape « script ». Le combat final n'est pas
## touché : quand il a fini (signal « termine » de combat_final.gd), Morvan revient à
## taille d'homme, sans arme qui serve, et se place entre le héros et la suite, face à
## lui, où qu'il aille. Il n'attaque pas.
##   - Frappé, il tombe à genoux, se relève, et revient devant. Au dernier coup
##     (« coups »), il reste à terre : choix:morvan = frappe.
##   - Laissé là « patience_s », il tombe de lui-même : choix:morvan = laisse.
## Puis le Néant ne s'arrête pas : le ciel reste violet, la fente reste ouverte
## (« rien_s »), et le journal note « passage : rien ne s'arrête ».
## Réglages : « reglages » de l'étape (17_morvan.json). Relancé à l'ouverture d'une carte :
## déjà tombé (choix:morvan su), il ne revient pas, seul le Néant reste ; sinon il revient.

const Outils := preload("res://scripts/histoire/acte4/outils_acte4.gd")
const Cible := preload("res://scripts/boss_final/ossature/cible.gd")
const CORPS := "res://scripts/boss_final/sorcier/corps_sorcier.gd"
const VIOLET := Color(0.45, 0.15, 0.85)

var coups_recus := 0
var tombe := false
var _deroulement
var _etape: Dictionary
var _morvan: Node3D        # où il est
var _corps                 # ce qu'on voit (corps_sorcier.gd, ou une silhouette)
var _cible: Cible          # ce qu'on frappe
var _a_genoux := 0.0       # secondes à rester à genoux
var _attendu := 0.0        # secondes sans être frappé
var _neant: Node3D


func commencer(deroulement, etape: Dictionary) -> void:
	_deroulement = deroulement
	_etape = etape
	set_process(false)
	if not is_inside_tree():
		return
	if _deroulement != null and _deroulement.memoire().sait("choix:morvan"):
		tombe = true
		Outils.noter(self, "Morvan : déjà tombé, le Néant reste")
		_ouvrir_le_neant(get_tree().current_scene, _place_du_neant())
		_rien_ne_s_arrete.call_deferred()
		return
	var combat := get_tree().get_first_node_in_group("boss_final")
	if combat != null and combat.has_method("en_cours") and combat.en_cours():
		Outils.noter(self, "Morvan : attend la fin de la scène du combat")
		combat.termine.connect(func(_gagne: bool) -> void: _apres.call_deferred(), CONNECT_ONE_SHOT)
	else:
		_apres.call_deferred()


func _r(cle: String, defaut: Variant) -> Variant:
	return Outils.reglage(_etape, cle, defaut)


func _apres() -> void:
	await get_tree().create_timer(float(_r("apres_s", 2.0))).timeout
	apparaitre()


## Morvan, à taille d'homme, devant le héros. Aussi appelé par les tests.
func apparaitre() -> void:
	var heros := Outils.heros(self)
	var scene := get_tree().current_scene
	if scene == null:
		return
	_morvan = Node3D.new()
	_morvan.name = "MorvanDevant"
	_morvan.add_to_group(&"de_l_histoire")
	scene.add_child(_morvan)
	var depart := Vector3.ZERO if heros == null else heros.global_position + _devant(heros) * float(_r("ecart_m", 2.4))
	_morvan.global_position = depart
	_corps = _habiller()
	_cible = Cible.new({"nom": "Morvan", "niveau": 1, "points_de_vie": 1000000, "rayon_corps": 0.5})
	_cible.touchable = true
	_cible.hauteur_visee = 1.6
	_morvan.add_child(_cible)
	_cible.position = Vector3.ZERO
	_cible.blesse.connect(_sur_coup)
	_neant = _ouvrir_le_neant(scene, depart)
	_deroulement_noter_place(depart)
	Outils.noter(self, "Morvan : devant le héros, sans pouvoir, sans voix, en (%.0f, %.0f, %.0f)" % [depart.x, depart.y, depart.z])
	set_process(true)


# Le corps du roi déchu, à taille d'homme ; une silhouette si le modèle manque.
func _habiller() -> Node:
	var porte := Node3D.new()
	_morvan.add_child(porte)
	var modele := "res://assets/boss_final/roi_dechu/roi_dechu.glb"
	if ResourceLoader.exists(modele) and ResourceLoader.exists(CORPS):
		var corps: Node3D = (load(CORPS) as GDScript).new()
		corps.set("entier", true)
		porte.scale = Vector3.ONE * float(_r("taille_m", 1.9)) / 2.0
		porte.add_child(corps)
		return corps
	Outils.silhouette(porte, Vector3.ZERO, "debout", Color(0.06, 0.05, 0.08), float(_r("taille_m", 1.9)))
	return porte


func _jouer(geste: String) -> void:
	if _corps != null and _corps.has_method("jouer"):
		_corps.jouer(geste)
		if geste in ["genou", "a_terre"] and _corps.has_method("tenir_le_geste"):
			_corps.tenir_le_geste()


func _devant(heros: Node3D) -> Vector3:
	var camera := get_viewport().get_camera_3d()
	var vers := -camera.global_basis.z if camera != null else -heros.global_basis.z
	vers.y = 0.0
	return vers.normalized() if vers.length() > 0.01 else Vector3.FORWARD


func _process(delta: float) -> void:
	if tombe or not is_instance_valid(_morvan):
		return
	var heros := Outils.heros(self)
	if heros == null:
		return
	_attendu += delta
	if _a_genoux > 0.0:
		_a_genoux -= delta
		if _a_genoux <= 0.0:
			_jouer("attente")
			_cible.touchable = true
			Outils.noter(self, "Morvan : se relève, %d coups reçus" % coups_recus)
		return
	if _attendu >= float(_r("patience_s", 90.0)):
		_tomber("laisse")
		return
	# Il se remet devant, à pas lents : il n'a plus rien.
	var voulu := heros.global_position + _devant(heros) * float(_r("ecart_m", 2.4))
	voulu.y = Outils.sol(_morvan, voulu.x, voulu.z, heros.global_position.y)
	var pas := float(_r("vitesse_m_s", 1.3)) * delta
	_morvan.global_position = _morvan.global_position.move_toward(voulu, pas)
	var regard := heros.global_position - _morvan.global_position
	regard.y = 0.0
	if regard.length() > 0.1:
		_morvan.global_basis = Basis.looking_at(-regard.normalized())  # le corps regarde vers +Z


func _sur_coup(degats: int) -> void:
	if tombe or _a_genoux > 0.0:
		return
	coups_recus += 1
	_attendu = 0.0
	_cible.personnage.definir_pv(_cible.personnage.obtenir_pv_max())
	Outils.noter(self, "Morvan : frappé (%d), coup %d sur %d, il ne se défend pas" % [degats, coups_recus, int(_r("coups", 3))])
	if coups_recus >= int(_r("coups", 3)):
		_tomber("frappe")
		return
	_cible.touchable = false
	_a_genoux = float(_r("a_genoux_s", 2.5))
	_jouer("genou")


func _tomber(comment: String) -> void:
	if tombe:
		return
	tombe = true
	set_process(false)
	_cible.touchable = false
	_jouer("a_terre")
	if _deroulement != null:
		_deroulement.memoire().noter("choix:morvan", comment)
	Outils.noter(self, "choix morvan : %s" % comment)
	Outils.noter(self, "passage : Morvan est tombé, %s, %d coups" % ["frappé" if comment == "frappe" else "de lui-même", coups_recus])
	_effacer_le_corps()
	_rien_ne_s_arrete()


func _rien_ne_s_arrete() -> void:
	await get_tree().create_timer(float(_r("rien_s", 10.0))).timeout
	Outils.noter(self, "passage : rien ne s'arrête, le Néant est toujours là")
	if _deroulement != null:
		_deroulement.finir_etape(str(_etape.get("id", "")))
	queue_free()


func _effacer_le_corps() -> void:
	if not is_instance_valid(_morvan):
		return
	var tween := _morvan.create_tween()
	tween.tween_interval(3.0)
	tween.tween_property(_morvan, "position:y", _morvan.position.y - 0.6, 4.0)
	tween.tween_callback(_morvan.queue_free)


# Où il est apparu, pour retrouver le Néant à la carte suivante.
func _deroulement_noter_place(ou: Vector3) -> void:
	if _deroulement != null:
		_deroulement.memoire().noter("vu:morvan_x", roundi(ou.x))
		_deroulement.memoire().noter("vu:morvan_z", roundi(ou.z))


func _place_du_neant() -> Vector3:
	if _deroulement == null or not _deroulement.memoire().sait("vu:morvan_x"):
		var heros := Outils.heros(self)
		return heros.global_position if heros != null else Vector3.ZERO
	return Vector3(float(_deroulement.memoire().valeur("vu:morvan_x")), 0.0, float(_deroulement.memoire().valeur("vu:morvan_z")))


# Ce qui reste ouvert au-dessus de lui : une fente violette, haut dans le ciel.
# Elle reste dans la carte jusqu'à la fin (le_nord_s_endort.gd la referme).
func _ouvrir_le_neant(scene: Node, pres_de: Vector3) -> Node3D:
	return ouvrir_le_neant(scene, pres_de + Vector3(0, float(_r("neant_haut_m", 120.0)), -float(_r("neant_loin_m", 160.0))))


## La fente du Néant, à [param ou] ; celle qui est déjà là, s'il y en a une. Aussi pour la quête 18.
static func ouvrir_le_neant(scene: Node, ou: Vector3) -> Node3D:
	var deja := scene.get_node_or_null("NeantOuvert") as Node3D
	if deja != null:
		return deja
	var neant := Node3D.new()
	neant.name = "NeantOuvert"
	neant.add_to_group(&"de_l_histoire")
	scene.add_child(neant)
	neant.global_position = ou
	var fente := Outils.boule(neant, 1.0, Vector3.ZERO, Color(0.02, 0.0, 0.04))
	fente.scale = Vector3(18, 40, 2)
	var bord := Outils.boule(neant, 1.0, Vector3(0, 0, -0.5), VIOLET, 3.0)
	bord.scale = Vector3(21, 44, 1.5)
	var lampe := OmniLight3D.new()
	lampe.light_color = VIOLET
	lampe.light_energy = 6.0
	lampe.omni_range = 300.0
	neant.add_child(lampe)
	return neant

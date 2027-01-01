extends "res://scripts/histoire/acte2a/etape_jouee.gd"
## =============================================================================
## l_armee_se_reveille.gd — Quête 9 : la couronne a quitté le tumulus, l'armée se lève
## =============================================================================
## Dans la fiche :
##   "lieu_vivant": "tumulus", "sortie_m" : le héros sorti à cette distance du milieu, ça commence.
##   "retour_m" : mort ou carte rouverte, le héros revenu à moins de cette distance compte de
##       nouveau. Plus loin que le repère du but : arrivé au repère, l'armée se lève aussitôt.
##   "leves": [{"pnj", "place": [x, z]}] : ceux qui sortent de terre, dans le repère du
##       tumulus, un toutes les « entre_s » secondes. Ils se battent comme les autres.
##   "fuite_m" : le héros à cette distance du tumulus, l'étape est faite aussi (il a fui).
##   "suite" : ce qui est dit, une phrase après l'autre, dès que ça commence.
## Fait quand tous ceux qui se sont levés sont morts, ou quand le héros a fui.
## Un mort dont le corps est déjà parti compte comme tombé : rien de typé ne le touche ici (un
## paramètre « Node » refuse un objet effacé, l'erreur revenait à chaque image et l'étape
## ne finissait plus, même par la fuite).
## Mourir fait tout recommencer, et ne vaut jamais une fuite : le héros tombé (ou la carte
## rouverte), ceux qui restaient debout repartent sous terre, et l'armée attend qu'il revienne
## à la butte (« retour_m »), dehors ou dedans. Revenu au départ, loin d'ici, il n'a pas « fui ».

const Apparition := preload("res://scripts/apparition.gd")

var _commence := false
var _a_lever: Array = []
var _avant_le_suivant := 0.0
var _leves: Array = []  # sans type : un corps effacé y reste, is_instance_valid() le voit parti
var _morts := 0
var _attend_son_retour := false  # mort ou carte rouverte : rien ne compte avant qu'il revienne
var _deja_posee := false


func _au_debut() -> void:
	var heros_du_jeu: Personnage = get_node("/root/Joueur").personnage
	if not heros_du_jeu.pv_change.is_connected(_sur_pv_du_heros):
		heros_du_jeu.pv_change.connect(_sur_pv_du_heros)


func _a_la_fin() -> void:
	var heros_du_jeu: Personnage = get_node("/root/Joueur").personnage
	if heros_du_jeu.pv_change.is_connected(_sur_pv_du_heros):
		heros_du_jeu.pv_change.disconnect(_sur_pv_du_heros)


# Rouverte, ceux d'avant sont partis avec la carte : elle se relèvera quand il sera revenu, puis
# ressorti. La première fois aussi, s'il est déjà au loin (une partie relue) : ce n'est pas fuir.
func _poser(_la_carte: Node) -> void:
	if _deja_posee:
		_tout_recommence("la carte a été rouverte")
	else:
		var lieu := lieu_vivant(str(etape.get("lieu_vivant", "tumulus")))
		if lieu != null and distance_a(lieu.global_position) >= float(etape.get("fuite_m", 95.0)):
			_tout_recommence("le héros est déjà loin, à %.0f m" % distance_a(lieu.global_position))
	_deja_posee = true


func _sur_pv_du_heros(pv: int, _pv_max: int) -> void:
	if pv <= 0 and a_son_tour():
		_tout_recommence("le héros est tombé")


func _tout_recommence(pourquoi: String) -> void:
	_attend_son_retour = true
	if not _commence:
		noter("l'armée du tumulus : %s ; elle attend qu'il revienne à la butte" % pourquoi)
		return
	var restes := 0
	for e: Variant in _leves:
		if is_instance_valid(e) and not e.is_queued_for_deletion() and _vivant(e):
			_soulever_la_terre(e.global_position)
			e.queue_free()
			restes += 1
	noter("l'armée du tumulus : %s, tout recommence (%d tombés oubliés, %d debout repartent sous terre) ; elle attend qu'il revienne à la butte" % [pourquoi, _morts, restes])
	_commence = false
	_leves.clear()
	_a_lever.clear()
	_morts = 0
	lancer_la_suite([])


func _vivre(delta: float) -> void:
	var lieu := lieu_vivant(str(etape.get("lieu_vivant", "tumulus")))
	if lieu == null or not a_son_tour():
		return
	var loin := distance_a(lieu.global_position)
	if _attend_son_retour:
		if loin < float(etape.get("retour_m", etape.get("sortie_m", 24.0))) and get_node("/root/Joueur").personnage.est_vivant():
			_attend_son_retour = false
			noter("l'armée du tumulus : le héros est à la butte, à %.0f m ; elle se lèvera quand il en sortira" % loin)
		return
	if not _commence:
		if loin >= float(etape.get("sortie_m", 24.0)):
			_commencer(lieu)
		return
	_avant_le_suivant -= delta
	if not _a_lever.is_empty() and _avant_le_suivant <= 0.0:
		_lever(lieu, _a_lever.pop_front())
		_avant_le_suivant = float(etape.get("entre_s", 1.4))
	if _a_lever.is_empty() and _leves.all(func(e: Variant) -> bool: return not is_instance_valid(e) or not _vivant(e)):
		finir("armée réveillée, %d abattus" % _morts)
	elif loin >= float(etape.get("fuite_m", 95.0)):
		finir("armée réveillée, le héros a fui (%d abattus sur %d)" % [_morts, _leves.size()])


func _commencer(lieu: Node3D) -> void:
	_commence = true
	_a_lever = etape.get("leves", []).duplicate()
	_avant_le_suivant = float(etape.get("premier_apres_s", 3.0))
	_morts = 0
	noter("l'armée du tumulus se réveille : %d se lèvent autour de la butte" % _a_lever.size())
	lancer_la_suite(etape.get("suite", []))
	var sons := get_node_or_null("/root/Sons")
	if sons != null:
		sons.jouer(str(etape.get("son", "foudre_echo")), lieu.global_position)


func _lever(lieu: Node3D, quoi: Dictionary) -> void:
	var place := vecteur(quoi.get("place", [0, 0]))
	var ici := lieu.to_global(place)
	var ennemi := Apparition.creer(str(quoi.get("pnj", "garde_du_tumulus")))
	ennemi.name = "LeveDuTumulus%d" % _leves.size()
	ennemi.add_to_group(&"de_l_histoire")
	get_tree().current_scene.add_child(ennemi)
	ennemi.deplacer_poste(Vector3(ici.x, sol(ici.x, ici.z) + 0.1, ici.z))
	ennemi.look_at(Vector3(heros().global_position.x, ennemi.global_position.y, heros().global_position.z), Vector3.UP, true)
	_leves.append(ennemi)
	if ennemi.has_signal("mort"):
		ennemi.connect("mort", _sur_une_mort)
	_soulever_la_terre(ennemi.global_position)
	noter("un mort du tumulus sort de terre : %s en (%.0f, %.0f)" % [quoi.get("pnj", ""), ici.x, ici.z])


func _sur_une_mort(_a = null, _b = null) -> void:
	_morts += 1
	noter("un mort du tumulus retombe : %d abattus, %d encore debout, %d encore sous terre" % [_morts,
		_leves.filter(func(e: Variant) -> bool: return is_instance_valid(e) and _vivant(e)).size(), _a_lever.size()])


func _vivant(ennemi: Variant) -> bool:
	if ennemi.has_method("est_vivant"):
		return ennemi.est_vivant()
	var p: Variant = ennemi.get("personnage")
	return p == null or p.obtenir_pv() > 0


# De la terre et des cailloux qui sautent, là où il sort.
func _soulever_la_terre(ou: Vector3) -> void:
	var terre := CPUParticles3D.new()
	terre.one_shot = true
	terre.emitting = true
	terre.amount = 40
	terre.lifetime = 1.2
	terre.explosiveness = 0.9
	terre.direction = Vector3.UP
	terre.spread = 35.0
	terre.initial_velocity_min = 2.5
	terre.initial_velocity_max = 5.0
	terre.gravity = Vector3(0, -9.8, 0)
	terre.scale_amount_min = 0.05
	terre.scale_amount_max = 0.14
	var motte := BoxMesh.new()
	motte.size = Vector3.ONE
	var matiere := StandardMaterial3D.new()
	matiere.albedo_color = Color(0.22, 0.17, 0.12)
	matiere.roughness = 1.0
	motte.material = matiere
	terre.mesh = motte
	terre.add_to_group(&"de_l_histoire")
	get_tree().current_scene.add_child(terre)
	terre.global_position = ou
	get_tree().create_timer(2.0, false).timeout.connect(terre.queue_free)

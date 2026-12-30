extends Node
## =============================================================================
## pouvoirs_arme.gd — Ce que fait une arme enchantée quand elle touche
## =============================================================================
## Un enfant de scenes/enchanteresse.tscn (système « enchantements »). Il écoute les
## coups du héros (combat_joueur.gd, « coup_porte ») et joue le pouvoir de l'arme en
## main. Réglages : data/enchantements.json, « pouvoirs ».
##   brulure : une petite part des dégâts en plus, rendue peu à peu ;
##   givre   : ralentit ; un boss n'est jamais ralenti, et rien ne s'affiche ;
##   soif    : rend un peu de vie ;
##   eclair  : saute sur les ennemis voisins, jamais sur celui qu'on frappe.
## Pour un pouvoir de plus : une ligne dans la table, une fonction ici.

const Enchantements := preload("res://scripts/enchantements.gd")
const CoupDonne := preload("res://scripts/coup_donne.gd")
const EffetsSorts := preload("res://scripts/effets_sorts.gd")
const Controles := preload("res://scripts/controles_ennemi.gd")
const FLAMMES := preload("res://assets/effets/particules/flame_05.png")
const POITRINE := Vector3.UP * 1.2

## Un pouvoir vient d'agir.
signal agi(pouvoir: String, cible: Node3D, valeur: float)

var _joueur: Node3D
var _repos := {}    # pouvoir -> secondes avant qu'il puisse resservir
var _brulures := {} # numéro de l'ennemi -> {"cible", "reste" et "par_pas" (dégâts), "pas" et "cadence" (secondes), "flamme"}


func _ready() -> void:
	_brancher.call_deferred()  # le héros entre dans la carte après nous


func _brancher() -> void:
	_joueur = get_tree().get_first_node_in_group("joueur") as Node3D
	if _joueur != null:
		_joueur.get_node("CombatJoueur").coup_porte.connect(_sur_coup)


func pouvoir() -> Dictionary:
	return Enchantements.pouvoir_de(get_node("/root/Joueur").personnage.arme_de_combat())


func _sur_coup(cible: Node3D, degats: int) -> void:
	var fiche := pouvoir()
	if fiche.is_empty() or degats <= 0 or not is_instance_valid(cible) or _hors_d_atteinte(cible):
		return
	if _repos.get(fiche["id"], 0.0) > 0.0:
		return
	match fiche["id"]:
		"brulure": _bruler(cible, degats, fiche)
		"givre": _ralentir(cible, fiche)
		"soif": _soigner(cible, fiche)
		"eclair": _enchainer(cible, degats, fiche)


func _hors_d_atteinte(ennemi: Node) -> bool:
	return ennemi.has_method("hors_d_atteinte") and ennemi.hors_d_atteinte()


func _physics_process(delta: float) -> void:
	for nom: String in _repos:
		_repos[nom] = maxf(_repos[nom] - delta, 0.0)
	for numero: int in _brulures.keys():
		_consumer(numero, delta)


# --- Brûlure ---------------------------------------------------------------------------

# Chaque coup ajoute sa part à ce qui brûle déjà : au total, jamais plus que cette part.
func _bruler(cible: Node3D, degats: int, fiche: Dictionary) -> void:
	if not cible.est_vivant():
		return
	var numero := cible.get_instance_id()
	if not _brulures.has(numero):
		var flamme := _flamme(Color(str(fiche["couleur"])))
		cible.add_child(flamme)
		flamme.position = POITRINE * 0.7
		_brulures[numero] = {"cible": cible, "reste": 0.0, "pas": float(fiche["pas_s"]), "flamme": flamme}
	var feu: Dictionary = _brulures[numero]
	var ajoute := degats * float(fiche["part_degats"])
	feu["reste"] += ajoute
	feu["cadence"] = float(fiche["pas_s"])
	feu["par_pas"] = feu["reste"] * feu["cadence"] / float(fiche["duree_s"])
	agi.emit("brulure", cible, ajoute)


func _consumer(numero: int, delta: float) -> void:
	var feu: Dictionary = _brulures[numero]
	if not is_instance_valid(feu["cible"]) or not feu["cible"].est_vivant():
		_eteindre(numero)
		return
	feu["pas"] -= delta
	if feu["pas"] > 0.0:
		return
	feu["pas"] += feu["cadence"]
	var coup := mini(ceili(feu["par_pas"]), roundi(feu["reste"]))
	feu["reste"] -= coup
	if coup > 0:
		get_node("/root/Debug").annoncer_coup("enchantement_brulure")
		CoupDonne.porter(feu["cible"], coup, false)
	if feu["reste"] < 0.5:
		_eteindre(numero)


func _eteindre(numero: int) -> void:
	if is_instance_valid(_brulures[numero]["flamme"]):
		_brulures[numero]["flamme"].queue_free()
	_brulures.erase(numero)


func _flamme(couleur: Color) -> CPUParticles3D:
	var matiere := StandardMaterial3D.new()
	matiere.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	matiere.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	matiere.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	matiere.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	matiere.vertex_color_use_as_albedo = true
	matiere.albedo_texture = FLAMMES
	var carre := QuadMesh.new()
	carre.size = Vector2.ONE * 0.8
	carre.material = matiere
	var fondu := Gradient.new()
	fondu.set_color(0, Color(couleur, 0.9))
	fondu.set_color(1, Color(couleur.darkened(0.5), 0.0))
	var flamme := CPUParticles3D.new()
	flamme.mesh = carre
	flamme.amount = 14
	flamme.lifetime = 0.7
	flamme.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	flamme.emission_sphere_radius = 0.4
	flamme.direction = Vector3.UP
	flamme.spread = 12.0
	flamme.gravity = Vector3.ZERO
	flamme.initial_velocity_min = 0.8
	flamme.initial_velocity_max = 1.6
	flamme.angle_min = -25.0
	flamme.angle_max = 25.0
	flamme.scale_amount_min = 0.6
	flamme.color_ramp = fondu
	flamme.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return flamme


# --- Les trois autres ------------------------------------------------------------------

func _ralentir(cible: Node3D, fiche: Dictionary) -> void:
	# Un boss ou un gardien écrirait « Résiste » à chaque coup : on ne lui demande rien.
	if not cible.est_vivant() or not cible.has_method("repoussable") or not cible.repoussable():
		return
	var controles := Controles.de(cible)
	if controles != null and controles.ralentir(float(fiche["part_vitesse"]), float(fiche["duree_s"])):
		_repos["givre"] = float(fiche["repos_s"])
		agi.emit("givre", cible, float(fiche["duree_s"]))


func _soigner(cible: Node3D, fiche: Dictionary) -> void:
	var personnage: Personnage = get_node("/root/Joueur").personnage
	if not personnage.est_vivant() or personnage.obtenir_pv() >= personnage.obtenir_pv_max():
		return
	_repos["soif"] = float(fiche["repos_s"])
	get_node("/root/Debug").annoncer_soin(personnage, "enchantement_soif")
	var rendu := maxi(roundi(personnage.obtenir_pv_max() * float(fiche["part_vie"])), 1)
	personnage.modifier_pv(rendu)
	_gouttes(cible.global_position + POITRINE, Color(str(fiche["couleur"])))
	agi.emit("soif", cible, rendu)


func _enchainer(cible: Node3D, degats: int, fiche: Dictionary) -> void:
	var voisins := get_tree().get_nodes_in_group("ennemis").filter(func(e: Node) -> bool:
		return e != cible and e is Node3D and e.has_method("est_vivant") and e.est_vivant() and not _hors_d_atteinte(e) \
			and e.global_position.distance_to(cible.global_position) <= float(fiche["portee_m"]))
	if voisins.is_empty():
		return
	voisins.sort_custom(func(a: Node3D, b: Node3D) -> bool:
		return a.global_position.distance_squared_to(cible.global_position) < b.global_position.distance_squared_to(cible.global_position))
	_repos["eclair"] = float(fiche["repos_s"])
	var depuis := cible.global_position + POITRINE
	for voisin: Node3D in voisins.slice(0, int(fiche["ennemis"])):
		var vers := voisin.global_position + POITRINE
		EffetsSorts.eclair(_joueur.get_parent(), depuis, vers)
		get_node("/root/Debug").annoncer_coup("enchantement_eclair")
		CoupDonne.porter(voisin, roundi(degats * float(fiche["part_degats"])), false)
		agi.emit("eclair", voisin, degats * float(fiche["part_degats"]))
		depuis = vers


# Quelques gouttes de lumière qui vont de l'ennemi au héros.
func _gouttes(depart: Vector3, couleur: Color) -> void:
	var matiere := StandardMaterial3D.new()
	matiere.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	matiere.albedo_color = couleur
	var bille := SphereMesh.new()
	bille.radius = 0.09
	bille.height = 0.18
	bille.radial_segments = 8
	bille.rings = 4
	bille.material = matiere
	for i in 5:
		var goutte := MeshInstance3D.new()
		goutte.mesh = bille
		goutte.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_joueur.get_parent().add_child(goutte)
		goutte.global_position = depart + Vector3(randf_range(-0.4, 0.4), randf_range(-0.3, 0.5), randf_range(-0.4, 0.4))
		var vol := goutte.create_tween()
		vol.tween_interval(i * 0.05)
		vol.tween_method(_vers_le_heros.bind(goutte, goutte.global_position), 0.0, 1.0, 0.45).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
		vol.tween_callback(goutte.queue_free)


func _vers_le_heros(part: float, goutte: Node3D, depart: Vector3) -> void:
	if is_instance_valid(_joueur):
		goutte.global_position = depart.lerp(_joueur.global_position + POITRINE, part)

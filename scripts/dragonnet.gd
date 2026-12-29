extends "res://scripts/ennemi.gd"
## =============================================================================
## dragonnet.gd — Le petit dragon qui sort d'une météorite
## =============================================================================
## Un ennemi ordinaire (« dragonnet » dans pnjs.json) qui vole au ras du sol et
## poursuit le joueur. Il ne survit pas au combat : le boss mort ou calmé, il
## tombe. Ni butin ni niveau. Système « dragonnets », éteint ; réglages : « dragonnets »
## dans duel_dragons.json.

const SCENE := "res://scenes/ennemi.tscn"
const VieSelonNiveau := preload("res://scripts/vie_selon_niveau.gd")

var maitre: Node       ## le boss
var reglage: Dictionary


## Un dragonnet surgit en [param ou], au service de [param boss].
static func faire_surgir(boss: Node3D, ou: Vector3, reglages: Dictionary) -> Node3D:
	var petit: Node3D = (load(SCENE) as PackedScene).instantiate()
	petit.set_script(load("res://scripts/dragonnet.gd"))
	petit.id_pnj = "dragonnet"
	petit.maitre = boss
	petit.reglage = reglages
	petit.position = (boss.get_parent() as Node3D).global_transform.affine_inverse() * (ou + Vector3.UP * 0.1)
	boss.get_parent().add_child(petit, true)
	return petit


func _ready() -> void:
	super()
	add_to_group("dragonnets")
	_joueur = get_tree().get_first_node_in_group("joueur") as Node3D
	modele_racine.scale = Vector3.ONE * 0.05
	create_tween().tween_property(modele_racine, "scale", Vector3.ONE * float(reglage["echelle"]), 0.4) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	modele_racine.position.y = float(reglage["hauteur_m"])
	if _joueur == null:
		return
	# Il vole : on passe dessous. Sinon, il retiendrait le joueur dans une zone rouge.
	add_collision_exception_with(_joueur)
	(_joueur as PhysicsBody3D).add_collision_exception_with(self)
	if Catalogue.systeme_actif("vie_selon_niveau"):
		pv_max = VieSelonNiveau.vie_pour(_joueur, float(reglage["vie_s"]), rarete_de_reference())
		personnage.definir_pv_max(pv_max)
		personnage.definir_pv(pv_max)
	# Une part de la vie du joueur, comme l'auto-attaque des boss (auto_attaque.gd).
	degats = maxi(roundi(get_node("/root/Joueur").personnage.pv_max_sans_equipement() * float(reglage["degats_part"])), 1)


func _physics_process(delta: float) -> void:
	if not is_instance_valid(maitre) or not maitre.en_combat():
		_mourir()
		return
	super(delta)


# Les clips des squelettes n'ont aucun sens sur lui.
func _variete() -> Dictionary:
	return {}


func _laisser_butin() -> void:
	get_tree().create_timer(duree_cadavre, false).timeout.connect(queue_free)

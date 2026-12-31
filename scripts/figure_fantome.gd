extends Node3D
## =============================================================================
## figure_fantome.gd — Un héros tombé attend là où il est mort
## =============================================================================
## Debout et armé, il suit des yeux le héros qui passe, sans l'attaquer ni le gêner :
## il n'a pas de corps. Un clic droit le défie (F aussi). Une fois vaincu, il ne reste
## que son arme plantée dans la brume, tant qu'on n'a pas repris un de ses objets.
## Posé par fantomes_de_la_carte.gd, qui fait la suite.

## Le héros le défie, ou, s'il est vaincu, veut reprendre un de ses objets.
signal appele

const Registre := preload("res://scripts/registre_fantomes.gd")
const CorpsFantome := preload("res://scripts/corps_fantome.gd")
const ArmeEnMain := preload("res://scripts/arme_en_main.gd")
const ToucheFouiller := preload("res://scripts/touche_fouiller.gd")
const Calques := preload("res://scripts/calques.gd")
const MODELE := preload("res://assets/kaykit/adventurers/Characters/gltf/Knight.glb")
const GROUPE := "fantomes"   # montrés sur la carte (vue_carte.gd)
const REPOS := "Idle_A"
const PLANTEE := 0.75        # m : hauteur de la poignée d'une arme fichée en terre

var fantome: Dictionary   ## une entrée de registre_fantomes.gd
var corps: Node3D

var _reglages: Dictionary = Registre.reglages()["attente"]
var _invite: Label3D
var _occupe := false      # le combat ou la fenêtre est ouvert
var _f_a_servi := false


func _init(entree: Dictionary) -> void:
	fantome = entree
	name = "Fantome%d" % entree["id"]


func _ready() -> void:
	add_to_group(GROUPE)
	add_to_group(ToucheFouiller.GROUPE)
	if fantome["vaincu"]:
		_planter_son_arme()
	else:
		_dresser()
	_poser_le_clic()
	_invite = Label3D.new()
	_invite.text = ToucheFouiller.invite("reprendre un objet de ton fantôme" if fantome["vaincu"]
		else "défier ton fantôme, niveau %d" % fantome["niveau"])
	_invite.position.y = 1.5 if fantome["vaincu"] else 2.35
	_invite.pixel_size = 0.001
	_invite.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_invite.no_depth_test = true
	_invite.fixed_size = true
	_invite.font_size = 32
	_invite.outline_size = 8
	_invite.visible = false
	add_child(_invite)


## Pendant le combat, ou la fenêtre ouverte : plus d'invite, plus de clic.
func occuper(oui: bool) -> void:
	_occupe = oui


func _dresser() -> void:
	var modele := MODELE.instantiate() as Node3D
	add_child(modele)
	corps = CorpsFantome.new()
	corps.habiller(modele, fantome)
	var lecteur := AnimationPlayer.new()
	add_child(lecteur)
	lecteur.root_node = lecteur.get_path_to(modele)
	var tenue := ArmeEnMain.tenue(Catalogue.obtenir_objet(str(fantome["equipement"].get("arme", ""))))
	var haut := str(tenue.get("repos", ""))
	AnimationsKayKit.charger(lecteur, modele, "fantome", [REPOS, haut] if haut != "" else [REPOS], [REPOS, haut])
	if haut != "":
		ArmeEnMain.tenir_pendant(lecteur.get_animation_library("fantome"), REPOS, haut)
	lecteur.play("fantome/" + REPOS)
	corps.apparaitre()


# L'arme, lame en terre, dans un peu de brume.
func _planter_son_arme() -> void:
	corps = CorpsFantome.new()
	add_child(corps)
	var arme := Registre.en_main(fantome, "arme")
	if str(arme.get("modele", "")) != "":
		var piece := ArmeEnMain.modele(arme)
		piece.rotation_degrees += Vector3(168.0, 0.0, 9.0)
		piece.position.y = PLANTEE
		corps.add_child(piece)
		corps.palir(piece)
	corps.fumer()


# Une zone de clic, comme celle des PNJ : elle n'arrête personne.
func _poser_le_clic() -> void:
	var zone := Area3D.new()
	zone.name = "Clic"
	zone.collision_layer = Calques.CLIC_PNJ
	zone.collision_mask = 0
	zone.monitoring = false
	var forme := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.55
	capsule.height = 1.9
	forme.shape = capsule
	forme.position.y = 0.95
	zone.add_child(forme)
	add_child(zone)


func _physics_process(delta: float) -> void:
	var joueur := get_tree().get_first_node_in_group("joueur") as Node3D
	_invite.visible = a_portee()
	if joueur == null or fantome["vaincu"]:
		return
	var vers := joueur.global_position - global_position
	if vers.length() < float(_reglages["regarde_m"]):
		global_rotation.y = rotate_toward(global_rotation.y, atan2(vers.x, vers.z),
			deg_to_rad(_reglages["tourne_degres_s"]) * delta)


func a_portee() -> bool:
	var joueur := get_tree().get_first_node_in_group("joueur") as Node3D
	return not _occupe and joueur != null and get_node("/root/Joueur").personnage.est_vivant() \
		and joueur.global_position.distance_to(global_position) <= float(_reglages["portee_m"])


## Pourquoi elle ne répond pas maintenant (refus.gd), "" si elle répond.
func raison_du_refus() -> String:
	return "la figure est déjà appelée" if _occupe else ""


func clic_droit() -> bool:
	if _occupe:
		return false
	appele.emit()
	return true


func _shortcut_input(evenement: InputEvent) -> void:
	if evenement.is_action_pressed("fouiller"):
		_f_a_servi = a_portee()
		if _f_a_servi:
			appele.emit()


func _unhandled_key_input(evenement: InputEvent) -> void:
	if _f_a_servi and evenement.is_action_pressed("fouiller"):
		_f_a_servi = false
		ToucheFouiller.absorber(self)

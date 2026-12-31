extends Node
## =============================================================================
## provisions.gd — Des portions posées à des endroits fixes, ramassées une fois
## =============================================================================
## Créé par repas.gd. Chaque portion de « posees » (data/nourriture.json) attend à sa
## place, sans aucun hasard, jusqu'à ce que le héros la ramasse (F ou clic droit bref,
## comme un coffre : touche_fouiller.gd). Ce qui a été pris est gardé avec la partie
## (Sauvegarde.lieux, case LIEU) : pris une fois, jamais revenu ; une partie neuve les
## remet toutes.

const ToucheFouiller := preload("res://scripts/touche_fouiller.gd")
const Calques := preload("res://scripts/calques.gd")
const LIEU := "provisions"  # sa case dans Sauvegarde.lieux
const PORTEE := 2.5  # m
const ENTRE_DEUX_ESSAIS := 0.5  # s, tant que le sol n'est pas là

var _noter: Callable
var _a_poser: Array = []
var _essai_dans := 0.0
var _f_a_servi := false


func configurer(posees: Array, noter: Callable) -> void:
	name = "Provisions"
	_noter = noter
	var prises := deja_prises(get_node("/root/Sauvegarde"))
	for posee: Dictionary in posees:
		if str(posee["id"]) in prises:
			continue
		if Catalogue.obtenir_objet(str(posee["objet"])).is_empty():
			_noter.call("portion %s : objet inconnu « %s », pas posée" % [posee["id"], posee["objet"]])
			continue
		_a_poser.append(posee)


## Les portions déjà ramassées dans cette partie (leurs id).
static func deja_prises(sauvegarde: Node) -> Array:
	return sauvegarde.lieux.get(LIEU, {}).get("memoire", {}).get("prises", [])


func _physics_process(delta: float) -> void:
	_essai_dans -= delta
	if _a_poser.is_empty() or _essai_dans > 0.0:
		return
	_essai_dans = ENTRE_DEUX_ESSAIS
	_a_poser = _a_poser.filter(func(posee: Dictionary) -> bool: return not _poser(posee))


# Sur le sol sous sa place ; faux tant que le sol n'y est pas encore.
func _poser(posee: Dictionary) -> bool:
	var heros := get_tree().get_first_node_in_group("joueur") as Node3D
	if heros == null:
		return false
	var xz: Array = posee["xz"]
	var touche := heros.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(
		Vector3(float(xz[0]), 300.0, float(xz[1])), Vector3(float(xz[0]), -50.0, float(xz[1])), Calques.DECOR,
		[heros.get_rid()]))
	if touche.is_empty():
		return false
	var portion := Portion.new(posee, self)
	add_child(portion)
	portion.global_position = touche["position"]
	_noter.call("portion posée : %s ×%d (%s) en %s, %s" % [posee["objet"], int(posee["quantite"]), posee["id"],
		get_node("/root/Debug").lieu(portion.global_position), posee.get("ou", "")])
	return true


## Appelé par une portion qu'on ramasse. Faux si elle reste là.
func ramasser(portion: Portion) -> bool:
	var posee := portion.posee
	var cle := str(posee["objet"])
	var quantite := int(posee["quantite"])
	var nom: String = Catalogue.obtenir_objet(cle)["nom"]
	var butin := ToucheFouiller.butin_joueur(self)
	var sac: Inventaire = get_node("/root/Joueur").inventaire
	if not get_node("/root/Joueur").personnage.est_vivant():
		return false
	if not sac.peut_recevoir(cle, quantite):
		if butin != null:
			butin.message("Sac plein : %s reste là" % nom, Color(1.0, 0.5, 0.4))
		_noter.call("portion %s pas ramassée : sac plein" % posee["id"])
		return false
	sac.ramasser(cle, quantite)
	var sauvegarde := get_node("/root/Sauvegarde")
	var garde: Dictionary = sauvegarde.lieux.get(LIEU, {"etape": "posees", "memoire": {"prises": []}})
	var prises: Array = garde["memoire"].get("prises", [])
	prises.append(str(posee["id"]))
	garde["memoire"]["prises"] = prises
	sauvegarde.lieux[LIEU] = garde
	get_node("/root/Debug").noter_objet("ramassé", cle, quantite, "posé en %s (%s)" % [
		get_node("/root/Debug").lieu(portion.global_position), posee["id"]], "repas")
	_noter.call("portion ramassée : %s ×%d (%s) ; %d dans le sac" % [cle, quantite, posee["id"], sac.compter(cle)])
	if butin != null:
		butin.message("Ramassé : %s%s" % [nom, " ×%d" % quantite if quantite > 1 else ""])
	get_node("/root/Sons").jouer("butin")
	sauvegarde.demander_sauvegarde()
	portion.queue_free()
	return true


## Une portion posée : son modèle (ou son icône), un texte à portée, et le clic.
class Portion extends StaticBody3D:
	var posee: Dictionary
	var _provisions: Node
	var _invite: Label3D
	var _f_a_servi := false

	func _init(sa_posee: Dictionary, provisions: Node) -> void:
		posee = sa_posee
		_provisions = provisions
		name = "Portion_" + str(posee["id"])
		collision_layer = Calques.CLIC_PNJ
		collision_mask = 0
		add_to_group(ToucheFouiller.GROUPE)
		var objet := Catalogue.obtenir_objet(str(posee["objet"]))
		var chemin := str(objet.get("modele", ""))
		if chemin != "" and ResourceLoader.exists(chemin):
			add_child((load(chemin) as PackedScene).instantiate())
		elif str(objet.get("icone", "")) != "" and ResourceLoader.exists(str(objet["icone"])):
			var icone := Sprite3D.new()
			icone.texture = load(str(objet["icone"]))
			icone.pixel_size = 0.4 / icone.texture.get_height()
			icone.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			icone.position.y = 0.2
			add_child(icone)
		var forme := CollisionShape3D.new()
		forme.shape = BoxShape3D.new()
		forme.shape.size = Vector3(0.6, 0.5, 0.6)
		forme.position.y = 0.25
		add_child(forme)
		_invite = Label3D.new()
		var quantite := int(posee["quantite"])
		_invite.text = "%s\n%s%s" % [ToucheFouiller.invite("ramasser"), objet.get("nom", "?"),
			"  ×%d" % quantite if quantite > 1 else ""]
		_invite.position.y = 0.8
		_invite.pixel_size = 0.001
		_invite.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		_invite.no_depth_test = true
		_invite.fixed_size = true
		_invite.outline_size = 8
		_invite.visible = false
		add_child(_invite)

	func a_portee() -> bool:
		var heros := get_tree().get_first_node_in_group("joueur") as Node3D
		return heros != null and heros.global_position.distance_to(global_position) <= PORTEE

	func clic_droit() -> bool:
		if not a_portee():
			var butin := ToucheFouiller.butin_joueur(self)
			if butin != null:
				butin.message("Trop loin pour ramasser")
			return true
		_provisions.ramasser(self)
		return true

	func _physics_process(_delta: float) -> void:
		_invite.visible = a_portee()

	func _shortcut_input(evenement: InputEvent) -> void:
		if evenement.is_action_pressed("fouiller") and a_portee():
			_f_a_servi = true
			clic_droit()

	func _unhandled_key_input(evenement: InputEvent) -> void:
		if _f_a_servi and evenement.is_action_pressed("fouiller"):
			_f_a_servi = false
			ToucheFouiller.absorber(self)

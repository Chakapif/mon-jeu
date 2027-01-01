extends RefCounted
## Le signe au-dessus de ce qui porte un butin (corps d'ennemi, coffre) : de
## taille constante à l'écran, il grossit et dit quoi faire à portée.

const Signes := preload("res://scripts/signes/signes.gd")

const TAILLE := 64
const TAILLE_PROCHE := 104
## Au-delà, en mètres, un nom d'objet ne s'écrit plus : le signe et la minimap suffisent.
const NOM_VISIBLE_M := 20.0
const GROUPE := &"signes_de_butin"

## Vrai : aucun signe ne se montre, le butin reste (une scène où l'on ne fouille pas). Voir cacher_tous().
static var _caches := false


static func caches() -> bool:
	return _caches


## Cache tous les signes, ceux d'aujourd'hui et ceux qui viendront, ou les remontre tous.
static func cacher_tous(arbre: SceneTree, oui: bool) -> void:
	if _caches == oui:
		return
	_caches = oui
	for signe: Node in arbre.get_nodes_in_group(GROUPE):
		signe.visible = not oui


static func poser(sur: Node3D, rarete: String, invitation: String, hauteur := 0.9) -> void:
	var signe := Label3D.new()
	signe.name = "SigneButin"
	signe.text = "✦"
	signe.font_size = TAILLE
	signe.outline_size = 16
	var qualite := Catalogue.obtenir_rarete(rarete)
	signe.modulate = Color(qualite["couleur"])
	if not qualite.has("vitesse"):  # la couleur d'un outil reste pure, on ne le confond pas
		signe.modulate = signe.modulate.lerp(Color(1.0, 0.85, 0.3), 0.4)
	signe.position = Vector3(0.0, hauteur, 0.0)
	_regler(signe)
	Signes.habiller(signe, "butin", Color(qualite["couleur"]))
	signe.add_to_group(GROUPE)
	signe.visible = not _caches
	sur.add_child(signe)
	var invite := Label3D.new()
	invite.name = "Invite"
	invite.text = invitation
	invite.font_size = 32
	invite.outline_size = 8
	invite.offset = Vector2(0.0, -64.0)
	invite.visible = false
	_regler(invite)
	Signes.ecrire(invite)
	signe.add_child(invite)


## Écrit [param nom] au-dessus du signe, dans la vraie couleur de sa rareté. Discret :
## la taille de l'invite, et rien au-delà de NOM_VISIBLE_M.
static func nommer(sur: Node3D, nom: String, rarete: String) -> void:
	var signe := sur.get_node("SigneButin") as Label3D
	var etiquette := Label3D.new()
	etiquette.name = "Nom"
	etiquette.text = nom
	etiquette.font_size = 32
	etiquette.outline_size = 8
	etiquette.visibility_range_end = NOM_VISIBLE_M
	etiquette.modulate = Color(Catalogue.obtenir_rarete(rarete)["couleur"])
	etiquette.offset = Vector2(0.0, 72.0)
	_regler(etiquette)
	Signes.ecrire(etiquette, true)
	signe.add_child(etiquette)


# Même taille de près comme de loin, et visible à travers le décor.
static func _regler(etiquette: Label3D) -> void:
	etiquette.pixel_size = 0.001
	etiquette.fixed_size = true
	etiquette.no_depth_test = true
	etiquette.billboard = BaseMaterial3D.BILLBOARD_ENABLED


static func montrer_portee(sur: Node3D, a_portee: bool) -> void:
	var signe := sur.get_node_or_null("SigneButin") as Label3D
	if signe == null:
		return
	signe.font_size = TAILLE_PROCHE if a_portee else TAILLE
	Signes.grandir(signe, a_portee)
	signe.get_node("Invite").visible = a_portee


## Le signe reste gros, sans son texte : le clic prendrait un autre corps.
static func taire(sur: Node3D) -> void:
	var invite := sur.get_node_or_null("SigneButin/Invite") as Label3D
	if invite != null:
		invite.visible = false


static func retirer(sur: Node3D) -> void:
	var signe := sur.get_node_or_null("SigneButin")
	if signe != null:
		sur.remove_child(signe)
		signe.queue_free()

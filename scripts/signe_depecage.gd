extends RefCounted
## Le signe au-dessus d'une bête à dépecer : petit, pâle, caché par le décor. Ce n'est pas le
## losange (signe_butin.gd), qui veut dire « il reste du butin à prendre » et rien d'autre.
## Tout près, il dit quoi faire. Créé par equarrisseur.gd ; allure : « depecage » de
## bdd/data/signes_realistes.json.

const Signes := preload("res://scripts/signes/signes.gd")

const NOM := "SigneDepecage"
const GENRE := "depecage"
const TAILLE := 40
const COULEUR_D_OS := Color("#cfc2a3")


static func poser(sur: Node3D, invitation: String, hauteur := 0.9) -> void:
	var signe := Label3D.new()
	signe.name = NOM
	signe.text = "†"
	signe.font_size = TAILLE
	signe.outline_size = 8
	signe.modulate = COULEUR_D_OS
	signe.position = Vector3(0.0, hauteur, 0.0)
	_regler(signe)
	Signes.habiller(signe, GENRE, COULEUR_D_OS)
	sur.add_child(signe)
	var invite := Label3D.new()
	invite.name = "Invite"
	invite.text = invitation
	invite.font_size = 32
	invite.outline_size = 8
	invite.offset = Vector2(0.0, -48.0)
	invite.visible = false
	invite.no_depth_test = true  # à portée, le texte se lit même derrière le corps
	_regler(invite)
	Signes.ecrire(invite)
	signe.add_child(invite)


# Même taille de près comme de loin. Le décor le cache : il ne traverse pas les murs.
static func _regler(etiquette: Label3D) -> void:
	etiquette.pixel_size = 0.001
	etiquette.fixed_size = true
	etiquette.billboard = BaseMaterial3D.BILLBOARD_ENABLED


## À portée, l'invite paraît ; le signe grossit à peine.
static func montrer_portee(sur: Node3D, a_portee: bool) -> void:
	var signe := sur.get_node_or_null(NOM) as Label3D
	if signe == null:
		return
	Signes.grandir(signe, a_portee)
	signe.get_node("Invite").visible = a_portee


static func retirer(sur: Node3D) -> void:
	var signe := sur.get_node_or_null(NOM)
	if signe != null:
		sur.remove_child(signe)
		signe.queue_free()

extends Node
## =============================================================================
## butin_joueur.gd — Fouiller les corps, utiliser le sac, montrer les armes
## =============================================================================
## Créé par main.gd. Un clic droit bref (reconnu par dialogue.gd) sur le corps
## d'un ennemi donne son objet ; dans le sac, il équipe ou boit.

const Butin := preload("res://scripts/butin.gd")
## Os du chevalier où s'accroche chaque emplacement visible.
const OS_PAR_EMPLACEMENT := {"arme": "handslot.r", "bouclier": "handslot.l"}
const DUREE_MESSAGE := 3.0

var _joueur: Node3D
var _donnees: Node  # l'autoload Joueur
var _hud: CanvasLayer
var _ciblage: Node
var _message: Label
var _temps_message := 0.0
var _attaches := {}  # emplacement -> BoneAttachment3D


func configurer(joueur: Node3D, hud: CanvasLayer, dialogue: Node) -> void:
	name = "ButinJoueur"
	_joueur = joueur
	_hud = hud
	_donnees = get_node("/root/Joueur")
	_ciblage = joueur.get_node_or_null("Ciblage")

	var calque := CanvasLayer.new()
	add_child(calque)
	_message = Label.new()
	_message.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP, Control.PRESET_MODE_MINSIZE, 150)
	_message.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_message.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_message.add_theme_font_size_override("font_size", 22)
	_message.add_theme_constant_override("outline_size", 6)
	_message.add_theme_color_override("font_outline_color", Color.BLACK)
	_message.visible = false
	calque.add_child(_message)

	if dialogue != null:
		dialogue.clic_dans_le_vide.connect(_sur_clic)
	hud.objet_utilise.connect(utiliser)
	_donnees.inventaire.change.connect(hud.rafraichir_sac)
	_donnees.personnage.equipement.change.connect(_sur_equipement_change)
	_montrer_equipement()


func _process(delta: float) -> void:
	_temps_message -= delta
	if _temps_message <= 0.0:
		_message.visible = false


func message(texte: String, couleur := Color.WHITE) -> void:
	_message.text = texte
	_message.modulate = couleur
	_message.visible = true
	_temps_message = DUREE_MESSAGE


# Un corps ne bloque plus les rayons : on le cherche à l'écran, sous le clic.
func _sur_clic(point: Vector2) -> void:
	# Un vivant sous le clic passe d'abord : il devient la cible.
	if _ciblage != null and _ciblage.ennemi_sous(point) != null:
		return
	var corps := corps_sous(point)
	if corps != null:
		fouiller(corps)


## Le corps à fouiller le plus proche du clic, ou null.
func corps_sous(point: Vector2) -> Node3D:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return null
	var meilleur: Node3D = null
	var ecart_meilleur := 60.0  # pixels
	for ennemi in get_tree().get_nodes_in_group("ennemis"):
		if ennemi.est_vivant() or ennemi.butin.is_empty():
			continue
		var position: Vector3 = ennemi.global_position + Vector3(0.0, 0.4, 0.0)
		if camera.is_position_behind(position):
			continue
		var ecart := point.distance_to(camera.unproject_position(position))
		if ennemi.rayon_corps > 0.0:
			ecart = maxf(ecart - camera.unproject_position(position).distance_to(camera.unproject_position(
				position + camera.global_basis.x * ennemi.rayon_corps)), 0.0)
		if ecart < ecart_meilleur:
			meilleur = ennemi
			ecart_meilleur = ecart
	return meilleur


## Prend l'objet du corps. Renvoie false s'il y reste (trop loin, sac plein).
func fouiller(corps: Node3D) -> bool:
	if corps.est_vivant() or corps.butin.is_empty():
		return false
	if corps.distance_bord(_joueur.global_position) > float(Catalogue.reglages_butin()["portee_fouille"]):
		message("Trop loin pour fouiller")
		return false
	var trouve: Dictionary = corps.butin
	var cle := Butin.cle(trouve["id"], trouve["rarete"])
	var objet := Catalogue.obtenir_objet(cle)
	var quantite: int = trouve["quantite"]
	if trouve["id"] == Butin.MONNAIE:
		_donnees.inventaire.gagner_pieces(quantite)
		message("+ " + Butin.texte_monnaie(quantite), Color(1.0, 0.85, 0.3))
	else:
		if not _donnees.inventaire.ramasser(cle, quantite):
			message("Sac plein : %s reste sur le corps" % objet["nom"], Color(1.0, 0.5, 0.4))
			return false
		var rarete := Catalogue.obtenir_rarete(objet["rarete"])
		message("Trouvé : %s (%s)" % [objet["nom"], rarete["nom"].to_lower()], Color(rarete["couleur"]))
	corps.prendre_butin()
	get_node("/root/Sauvegarde").demander_sauvegarde()
	return true


## Clic droit sur un objet du sac : l'équiper, ou le boire.
func utiliser(cle: String) -> void:
	var objet := Catalogue.obtenir_objet(cle)
	var personnage: Personnage = _donnees.personnage
	if objet.is_empty() or not _donnees.inventaire.possede(cle) or not personnage.est_vivant():
		return
	if objet["emplacement"] != "":
		_donnees.equiper(objet["emplacement"], cle)
	elif objet["rend_pv"] > 0 or objet["rend_mana"] > 0:
		var utile: bool = (objet["rend_pv"] > 0 and personnage.obtenir_pv() < personnage.obtenir_pv_max()) \
			or (objet["rend_mana"] > 0 and personnage.obtenir_mana() < personnage.obtenir_mana_max())
		if not utile:
			message("Déjà au maximum")
			return
		_donnees.inventaire.retirer(cle)
		personnage.modifier_pv(objet["rend_pv"])
		personnage.modifier_mana(objet["rend_mana"])
	else:
		return
	get_node("/root/Sauvegarde").demander_sauvegarde()


func _sur_equipement_change() -> void:
	_montrer_equipement()
	_hud.rafraichir_sac()


func _montrer_equipement() -> void:
	var squelettes := _joueur.get_node("Knight").find_children("*", "Skeleton3D", true, false)
	for emplacement in OS_PAR_EMPLACEMENT:
		if _attaches.has(emplacement):
			_attaches[emplacement].free()
			_attaches.erase(emplacement)
		var cle: String = _donnees.personnage.equipement.obtenir(emplacement)
		var chemin := str(Catalogue.obtenir_objet(cle).get("modele", ""))
		if cle == "" or chemin == "" or squelettes.is_empty():
			continue
		var attache := BoneAttachment3D.new()
		attache.name = "Equipement_" + emplacement
		attache.bone_name = OS_PAR_EMPLACEMENT[emplacement]
		squelettes[0].add_child(attache)
		attache.add_child((load(chemin) as PackedScene).instantiate())
		_attaches[emplacement] = attache

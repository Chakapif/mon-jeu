extends Node
## =============================================================================
## attaque_fixee.gd — /degats 1000 : ton attaque automatique fait 1000
## =============================================================================
## Pour essayer un combat avec la force qu'on veut (carte d'essai). La valeur est dans
## Joueur.attaque_fixee : Joueur.attaque_automatique() la rend telle quelle, et les sorts,
## qui en sont un pourcentage, suivent. Elle n'est jamais enregistrée ; elle tient quand la
## carte se recharge, et le jeu rouvert repart à la normale.
## Ce nœud, enfant du héros tant qu'elle est fixée, l'écrit à l'écran, sous « Immortel ».

const NOM := "AttaqueFixee"
const PLACE := Vector2(228.0, 22.0)  # dans ZoneVitales (hud.tscn)
const COULEUR := Color("#ffb36b")
const AU_PLUS := 10000
const NORMALE := ["normal", "normale", "0", "non", "stop"]

var _signe: Label


## Réponse à /degats [nombre | normal].
static func executer(arbre: SceneTree, mots: PackedStringArray) -> String:
	var heros := arbre.get_first_node_in_group("joueur")
	var joueur := arbre.root.get_node("Joueur")
	if heros == null:
		return "Personne sur la carte."
	if not Catalogue.systeme_actif("regle_degats"):  # la commande survit à la carte qui l'a ajoutée
		return "/degats est éteint sur cette carte"
	if mots.is_empty():
		if joueur.attaque_fixee > 0:
			return "Ton attaque automatique est fixée à %d.\n/degats normal : revenir à ta vraie force" % joueur.attaque_fixee
		return "Ton attaque automatique fait %d, avant les coups critiques.\n/degats 1000 : la fixer à 1000 (%d au plus)" \
			% [joueur.attaque_automatique(), AU_PLUS]
	var voulu := mots[0].to_lower()
	if voulu in NORMALE:
		if joueur.attaque_fixee == 0:
			return "Ton attaque automatique est déjà normale : %d." % joueur.attaque_automatique()
		_fixer(arbre, heros, 0)
		return "Attaque automatique normale : %d." % joueur.attaque_automatique()
	if not voulu.is_valid_int() or int(voulu) < 0:
		return "Écris un nombre : /degats 1000. Ou /degats normal."
	var trop := int(voulu) > AU_PLUS or voulu.length() > 9
	_fixer(arbre, heros, AU_PLUS if trop else int(voulu))
	return "Ton attaque automatique fait maintenant %d%s. Les sorts suivent quand ils sont réglés sur elle.\n/degats normal : revenir à ta vraie force" \
		% [joueur.attaque_fixee, ", le plus possible" if trop else ""]


## La carte s'est rechargée : la valeur tient, son signe revient.
static func reprendre(arbre: SceneTree) -> void:
	var heros := arbre.get_first_node_in_group("joueur")
	if heros != null and arbre.root.get_node("Joueur").attaque_fixee > 0 and not heros.has_node(NOM):
		_poser(heros)


static func _fixer(arbre: SceneTree, heros: Node, valeur: int) -> void:
	arbre.root.get_node("Joueur").attaque_fixee = valeur
	arbre.root.get_node("Debug").noter("combat", "attaque automatique %s" % (
		"fixée à %d (/degats)" % valeur if valeur > 0 else "remise à la normale (/degats)"))
	if valeur == 0:
		if heros.has_node(NOM):
			heros.get_node(NOM).free()
	elif heros.has_node(NOM):
		heros.get_node(NOM).ecrire()
	else:
		_poser(heros)


static func _poser(heros: Node) -> void:
	var signe: Node = (load("res://scripts/attaque_fixee.gd") as GDScript).new()
	signe.name = NOM
	heros.add_child(signe)


func _ready() -> void:
	_signe = Label.new()
	_signe.name = "SigneAttaqueFixee"
	_signe.position = PLACE
	_signe.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_signe.add_theme_font_size_override("font_size", 14)
	_signe.add_theme_constant_override("outline_size", 4)
	_signe.add_theme_color_override("font_outline_color", Color.BLACK)
	_signe.add_theme_color_override("font_color", COULEUR)
	ecrire()
	get_node("../../Hud/Racine/ZoneVitales").add_child(_signe)


func ecrire() -> void:
	_signe.text = "Attaque fixée : %d" % get_node("/root/Joueur").attaque_fixee


# Carte quittée pour de bon : la suivante commence avec la vraie force.
func _exit_tree() -> void:
	if is_instance_valid(_signe):
		_signe.queue_free()
	if not get_node("/root/Sauvegarde").rechargement:
		get_node("/root/Joueur").attaque_fixee = 0

extends Node
## =============================================================================
## immortel.gd — /immortel : essayer un boss sans mourir
## =============================================================================
## Les coups comptent comme d'habitude (vie, bruit, geste, étourdissement), mais
## la vie s'arrête à 1. La protection elle-même est dans Personnage.modifier_pv(),
## par où passe toute perte de vie. Ce nœud, enfant du joueur, l'allume en
## arrivant et l'éteint en partant ; elle n'est jamais enregistrée.
## Avec le système « retour_sur », elle dure jusqu'à ce qu'on l'éteigne : un essai fini,
## un réglage changé ou la carte rouverte la remettent (reprendre()). Sans lui, elle ne
## survit ni à la carte, ni à un personnage remplacé (joueur.gd), et on le dit.
##
## Il montre aussi que c'est actif, à droite de la barre de vie, et dit quand un
## coup aurait tué. Une chute hors de la carte : voir hors_carte.gd.
##
## Réglages (data/reglages.json) : « immortel_permis » (0, comme sur la carte de
## jeu : commande éteinte) ; « immortel_reste » (1 : comme avec « retour_sur », pour une
## carte où ce système est éteint).

const NOM := "Immortel"
const PLACE := Vector2(228.0, 0.0)  # dans ZoneVitales (hud.tscn), après la barre de vie
const COULEUR := Color("#ffe9a8")
const COULEUR_COUP := Color("#ff7a66")
const DUREE_MESSAGE := 1.5  # s
const ENTRE_DEUX_COUPS := 0.5  # s : dans le feu, un coup part à chaque image

## Vrai depuis « activé » jusqu'à « désactivé », d'une carte à l'autre.
static var voulu := false

var _joueur: CharacterBody3D
var _personnage: Personnage
var _signe: Label
var _message := 0.0  # temps restant de la phrase
var _repos := 0.0    # avant de rejouer le bruit et le geste


## Réponse à /immortel : allume, ou éteint si c'était allumé.
static func executer(arbre: SceneTree) -> String:
	if Catalogue.reglage("immortel_permis") <= 0.0:
		return "/immortel est éteint sur cette carte"
	var joueur := arbre.get_first_node_in_group("joueur")
	var personnage: Personnage = arbre.root.get_node("Joueur").personnage
	if not personnage.est_vivant():
		return "Trop tard, tu es mort : réessaie une fois revenu"
	var ancien := joueur.get_node_or_null(NOM)
	if ancien != null:
		ancien.free()
		voulu = false
		return "Immortel désactivé : tu peux mourir (vie : %d sur %d)" \
			% [personnage.obtenir_pv(), personnage.obtenir_pv_max()]
	_poser(joueur)
	voulu = true
	return "Immortel activé : les coups comptent, mais ta vie s'arrête à 1"


## Vrai s'il tient d'une carte rouverte à l'autre.
static func reste() -> bool:
	return Catalogue.systeme_actif("retour_sur") or Catalogue.reglage("immortel_reste") > 0.0


## Le remet s'il était allumé et que quelque chose l'a éteint.
static func reprendre(arbre: SceneTree) -> void:
	var joueur := arbre.get_first_node_in_group("joueur")
	var personnage: Personnage = arbre.root.get_node("Joueur").personnage
	if not voulu or joueur == null or personnage.immortel and joueur.has_node(NOM) \
			or not reste() or Catalogue.reglage("immortel_permis") <= 0.0:
		return
	if joueur.has_node(NOM):
		personnage.immortel = true
	else:
		_poser(joueur)
	arbre.root.get_node("Debug").noter("sécurité", "/immortel est remis")


static func _poser(joueur: Node) -> void:
	var etat: Node = (load("res://scripts/immortel.gd") as GDScript).new()
	etat.name = NOM
	joueur.add_child(etat)


func _enter_tree() -> void:
	_joueur = get_parent()
	_personnage = get_node("/root/Joueur").personnage
	_personnage.immortel = true
	_personnage.mort_evitee.connect(_sur_mort_evitee)
	_signe = Label.new()
	_signe.name = "SigneImmortel"
	_signe.position = PLACE
	_signe.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_signe.add_theme_font_size_override("font_size", 14)
	_signe.add_theme_constant_override("outline_size", 4)
	_signe.add_theme_color_override("font_outline_color", Color.BLACK)
	_dire("")
	_joueur.get_node("../Hud/Racine/ZoneVitales").add_child(_signe)


func _exit_tree() -> void:
	_personnage.immortel = false
	_personnage.mort_evitee.disconnect(_sur_mort_evitee)
	if is_instance_valid(_signe):
		_signe.queue_free()


func _physics_process(delta: float) -> void:
	if not _personnage.immortel:  # personnage remplacé, ou relu
		reprendre(get_tree())
		if not _personnage.immortel:
			queue_free()
			return
	_repos = maxf(_repos - delta, 0.0)
	if _message > 0.0:
		_message -= delta
		if _message <= 0.0:
			_dire("")


func _dire(quoi: String) -> void:
	_signe.text = "Immortel" if quoi == "" else "Immortel : " + quoi
	_signe.add_theme_color_override("font_color", COULEUR if quoi == "" else COULEUR_COUP)
	_message = 0.0 if quoi == "" else DUREE_MESSAGE


# Déjà à 1, la vie n'a pas baissé : personne d'autre n'a vu le coup.
func _sur_mort_evitee(pv_avant: int) -> void:
	_dire("coup mortel évité")
	if pv_avant > 1:
		return
	_joueur.get_node("Regeneration").signaler_combat()
	if _repos > 0.0:
		return
	_repos = ENTRE_DEUX_COUPS
	get_node("/root/Sons").jouer("joueur_blesse")
	# La couche « recu » de animation_chevalier.gd.
	_joueur.get_node("ArbreAnimation").set("parameters/recu/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)

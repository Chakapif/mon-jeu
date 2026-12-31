extends RefCounted
## =============================================================================
## sacs.gd — Des sacs plus grands, chez les marchands (carte d'essai)
## =============================================================================
## Système « sacs_a_vendre » (réservé à la carte d'essai). Un sac est un objet de
## objets.json, de type « sac » : « cases », son nombre de cases (celui du sac, pas en
## plus), « vendeur », le seul marchand qui le vend, « valeur », son prix en cuivre.
## Acheté, il remplace l'ancien et garde tout à sa place ; il n'entre pas dans le sac,
## ne se revend pas, et on n'achète pas plus petit que le sien.
## La taille vit dans le compte de la sauvegarde (morceau « sac ») : elle reste à la
## mort, comme le coffre. Une partie d'avant n'en a pas : le sac de départ
## (« cases_sac » de butin.json).
##
##     const Sacs := preload("res://scripts/sacs.gd")

const Butin := preload("res://scripts/butin.gd")
const SYSTEME := "sacs_a_vendre"
const TYPE := "sac"
const MORCEAU := "sac"
const CASES_MAX := 64
## Lignes montrées dans le panneau du sac avant qu'il défile.
const LIGNES_VISIBLES := 4


static func actif() -> bool:
	return Catalogue.systeme_actif(SYSTEME)


static func est_un_sac(cle: String) -> bool:
	return str(Catalogue.obtenir_objet(cle).get("type", "")) == TYPE


static func cases_du(cle: String) -> int:
	return int(Catalogue.obtenir_objet(cle).get("cases", 0))


## Le marchand qui vend ce sac, "" : celui des objets sans emplacement.
static func vendeur(cle: String) -> String:
	return str(Catalogue.obtenir_objet(cle).get("vendeur", ""))


## Achète le sac [param cle] chez [param marchand] (marchand.gd) : "" ou la raison du refus,
## sans rien changer.
static func acheter(marchand: RefCounted, cle: String, inventaire: Inventaire) -> String:
	var avant := inventaire.nombre_de_cases()
	var cases := cases_du(cle)
	var prix: int = marchand.prix_achat(cle)
	var refus := ""
	if not actif() or cases <= 0:
		refus = "Ce sac ne se vend pas ici."
	elif cases <= avant:
		refus = "Ton sac a déjà %d cases." % avant
	elif inventaire.pieces < prix:
		refus = "Pas assez de pièces."
	if refus != "":
		_noter("sac refusé : %s (%d cases), %s" % [cle, cases, refus])
		return refus
	inventaire.payer(prix)
	inventaire.cases_achetees = cases
	if cle not in Catalogue.reglages_marchand().get("sans_fin", []):
		marchand.stock[cle] = maxi(int(marchand.stock.get(cle, 1)) - 1, 0)
	_noter("sac acheté : %s, %d cases → %d cases, pour %s" % [cle, avant, cases, Butin.texte_monnaie(prix)])
	inventaire.change.emit()
	return ""


## Range la taille du sac dans le compte, pour le Joueur de l'arbre seulement (un Joueur
## de test ne la remplace pas). À appeler depuis Joueur._init().
static func ranger_plus_tard(joueur: Node) -> void:
	# Son numéro, pas lui : un Joueur de passage (l'accueil, les tests) est parti avant la fin de l'image.
	_ranger.bind(joueur.get_instance_id()).call_deferred()


static func _ranger(id_joueur: int) -> void:
	var joueur := instance_from_id(id_joueur) as Node
	if joueur == null or not joueur.is_inside_tree() or joueur.get_path() != ^"/root/Joueur":
		return
	var sauvegarde := joueur.get_node_or_null("/root/Sauvegarde")
	if sauvegarde == null or not sauvegarde.has_method("ranger"):
		return
	sauvegarde.ranger(MORCEAU, func() -> Variant: return ecrire(joueur.inventaire),
		func(valeur: Variant) -> void: joueur.inventaire.cases_achetees = lire(valeur), sauvegarde.COMPTE)


## Ce qui s'écrit : la taille achetée, null s'il n'en a jamais acheté.
static func ecrire(inventaire: Inventaire) -> Variant:
	return inventaire.cases_achetees if inventaire.cases_achetees > 0 else null


## Relit ce qu'écrit ecrire() : un nombre de cases entre 1 et CASES_MAX, sinon 0 (le sac
## de départ).
static func lire(valeur: Variant) -> int:
	if not (valeur is float or valeur is int):
		return 0
	var cases := int(valeur)
	return cases if cases > 0 and cases <= CASES_MAX else 0


## Le panneau du sac (hud.gd) garde sa taille : au-delà de LIGNES_VISIBLES lignes, la
## grille défile.
static func faire_defiler(grille: GridContainer, cases: int) -> void:
	var colonnes := maxi(grille.columns, 1)
	var lignes := ceili(float(cases) / colonnes)
	var defilement := grille.get_parent() as ScrollContainer
	if lignes <= LIGNES_VISIBLES and defilement == null:
		return
	if defilement == null:
		var parent := grille.get_parent()
		var rang := grille.get_index()
		defilement = ScrollContainer.new()
		defilement.name = "DefilementSac"
		defilement.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		defilement.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		parent.remove_child(grille)
		defilement.add_child(grille)
		parent.add_child(defilement)
		parent.move_child(defilement, rang)
	var taille: Vector2 = grille.get("taille") if grille.get("taille") is Vector2 else Vector2(48, 48)
	var hauteur_ligne: float = taille.y + grille.get_theme_constant("v_separation")
	defilement.custom_minimum_size.y = mini(lignes, LIGNES_VISIBLES) * hauteur_ligne


static func _noter(texte: String) -> void:
	var arbre := Engine.get_main_loop() as SceneTree
	var debug: Node = arbre.root.get_node_or_null("Debug") if arbre != null else null
	if debug != null:
		debug.noter("butin", texte)

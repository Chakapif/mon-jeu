extends Inventaire
## =============================================================================
## coffre_d_essai.gd — Tout ce que Jeanzantest peut donner, pour essayer les builds
## =============================================================================
## Seulement quand le jeu est lancé avec « -- --coffre-d-essai » : le coffre personnel
## montre alors celui-ci (fenetre_coffre.gd), rempli à chaque ouverture. Rien n'en est
## enregistré, et le vrai coffre (sauvegarde.gd) ne bouge pas : la même partie, rouverte
## sans l'argument, le retrouve comme il était.
## Une colonne par objet, une ligne par couleur, et chaque place d'un seul tenant.

const Butin := preload("res://scripts/butin.gd")
const ARGUMENT := "--coffre-d-essai"

## Un test le change avant d'ouvrir la carte.
static var demande := OS.get_cmdline_user_args().has(ARGUMENT)

var _colonnes: int
var _cases_remplies := 0


## [param colonnes] : la largeur de la grille qui le montre.
func _init(colonnes: int) -> void:
	super("coffre_personnel_cases")
	_colonnes = colonnes


## Jeanzantest seulement : les autres cartes gardent leur coffre, même avec l'argument.
static func actif() -> bool:
	return demande and Styles.actif()


## Jamais trop petit, même si des objets s'ajoutent au jeu.
func nombre_de_cases() -> int:
	return maxi(super(), _cases_remplies)


## Remet tout en place. Ce que le joueur y a rangé disparaît.
func remplir() -> void:
	var hauteur := Catalogue.lister_raretes().size()
	var prises: Array[int] = []  # colonnes déjà prises, étage par étage
	var piles: Array = []
	for rayon: Array in _rayons():
		var etage := 0
		while etage < prises.size() and prises[etage] + rayon.size() > _colonnes:
			etage += 1
		if etage == prises.size():
			prises.append(0)
			for i in hauteur * _colonnes:
				piles.append({})
		for colonne in rayon.size():
			for ligne in rayon[colonne].size():
				piles[(etage * hauteur + ligne) * _colonnes + prises[etage] + colonne] = rayon[colonne][ligne]
		prises[etage] += rayon.size()
	_cases_remplies = piles.size()
	charger_cases(piles)


# Une place par rayon, dans l'ordre du profil, puis les potions. Chaque objet y est une
# colonne : ses piles, du blanc à l'orange. Un rayon trop large continue plus bas.
func _rayons() -> Array:
	var par_place := {}
	for objet: Dictionary in Catalogue.lister_equipements():
		var couleurs: Array = Catalogue.lister_raretes().map(func(r: Dictionary) -> String: return r["id"])
		if objet["id"] == Styles.reglages()["arme_de_depart"]:  # on commence avec, rien ne la donne
			couleurs = [Butin.RARETE_COMMUNE]
		par_place.get_or_add(objet["emplacement"], []).append(couleurs.map(
			func(couleur: String) -> Dictionary: return {"cle": Butin.cle(objet["id"], couleur), "quantite": 1}))
	for ligne: Dictionary in Butin.lignes("potions"):
		par_place.get_or_add("potions", []).append([{"cle": ligne["objet"], "quantite": Catalogue.obtenir_objet(ligne["objet"])["pile_max"]}])
	var rayons := []
	for rayon: Array in par_place.values():
		for debut in range(0, rayon.size(), _colonnes):
			rayons.append(rayon.slice(debut, debut + _colonnes))
	return rayons

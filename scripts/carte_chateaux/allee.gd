extends Node3D
## =============================================================================
## allee.gd — Les rangées de la carte des châteaux : qui est où, et ce qui est chargé
## =============================================================================
## Une rangée par sorte, la plus proche d'abord (presentation.json). Dans chacune, le mieux classé est devant le
## héros et les autres suivent vers la droite. L'ordre est celui lu à l'ouverture : rien ne bouge ensuite.
## Seuls le modèle qu'on regarde et ses voisins sont chargés en entier ; les autres n'ont que leur version de loin.

signal regarde_change(place: Node3D)

const Classement := preload("res://scripts/carte_chateaux/classement.gd")
const Place := preload("res://scripts/carte_chateaux/place.gd")
const Presentateur := preload("res://scripts/carte_chateaux/presentateur.gd")
const PNJ := preload("res://scenes/pnj_amical.tscn")
const RAYON := 0.9         # m, le clic sur un personnage de la galerie
## Il faut être plus près de l'autre de tant (m) pour changer de modèle : pas d'aller-retour à mi-chemin.
const MARGE := 1.5
const DEVANT_LUI := 2.2    # m, où le héros se tient pour parler

var classement: Classement
var places: Array[Place] = []   # toutes, rangée après rangée
var regarde: Place

var _gens := {}   # place -> celui à qui l'on parle


func _init(le_classement: Classement) -> void:
	classement = le_classement
	name = "Allee"


func _ready() -> void:
	var front := 0.0
	var accueil: Array = classement.presentation["accueil"]
	for rangee: Dictionary in classement.rangees:
		front -= float(rangee["devant_m"])
		var x := 0.0
		var profondeur := 0.0
		for fiche: Dictionary in rangee["modeles"]:
			var place := Place.new(fiche, float(classement.presentation["socle_m"]))
			if x > 0.0 or profondeur > 0.0:
				x += place.largeur / 2.0
			place.position = Vector3(x, 0.0, front)
			x += place.largeur / 2.0 + float(rangee["ecart_m"])
			profondeur = maxf(profondeur, place.profondeur)
			add_child(place)
			places.append(place)
			_poser_quelqu_un(place, accueil[(places.size() - 1) % accueil.size()])
		front -= profondeur
	if not places.is_empty():
		regarder(places[0])


func _poser_quelqu_un(place: Place, corps: String) -> void:
	var lui := PNJ.instantiate()
	lui.set_script(Presentateur)
	lui.id_pnj = Presentateur.MONTREUR
	lui.place = place
	lui.position = place.position + _accueil(place)
	if place.fiche["sorte"] == "personnage":
		lui.nom_affiche = str(place.fiche["nom"])
	else:
		lui.nom_affiche = "Gardien"
		lui.corps = corps
	lui.name = "Gens_" + str(place.fiche["id"])
	add_child(lui)
	_gens[place] = lui
	if place.fiche["sorte"] == "personnage":
		var capsule := CapsuleShape3D.new()
		capsule.height = maxf(place.fiche["taille"].y, RAYON * 2.0)
		capsule.radius = RAYON
		lui.get_node("ZoneClic/Forme").shape = capsule
		lui.get_node("ZoneClic/Forme").position.y = capsule.height / 2.0


# Où se tient celui à qui l'on parle, depuis le milieu de la façade : à droite de l'entrée, sans la cacher.
static func _accueil(place: Place) -> Vector3:
	if place.fiche["sorte"] == "personnage":
		return Vector3(0.0, 0.0, -place.profondeur / 2.0)
	var dit: Array = place.fiche.get("accueil", [])
	if dit.size() == 2:
		return Vector3(dit[0], 0.0, dit[1])
	return Vector3(place.largeur / 2.0 + 0.7, 0.0, 0.6) if place.fiche["sorte"] == "objet" else Vector3(2.5, 0.0, 3.0)


func quelqu_un(place: Place) -> Node3D:
	return _gens.get(place)


## Le voisin montré dans la même rangée : -1, le mieux classé d'à côté ; 1, le suivant. null au bout.
func voisin(place: Place, sens: int) -> Place:
	var rang := places.find(place) + sens
	return places[rang] if rang >= 0 and rang < places.size() and places[rang].fiche["rangee"] == place.fiche["rangee"] else null


## D'un modèle au suivant, toutes rangées comprises ; au bout, on revient au début.
func suivant(sens: int) -> Place:
	return places[wrapi(places.find(regarde) + sens, 0, places.size())] if not places.is_empty() else null


## Où poser le héros pour qu'il soit devant celui à qui il parle, le modèle en face.
func devant(place: Place) -> Transform3D:
	var lui: Vector3 = _gens[place].global_position
	var ici := Vector3(lui.x, 0.1, maxf(lui.z, place.global_position.z) + DEVANT_LUI)
	if place.fiche["sorte"] == "objet":  # un peu de côté : on voit l'objet et le gardien
		ici.x = place.global_position.x + place.largeur * 0.3
	return Transform3D(Basis.IDENTITY, ici)


## Charge [param place] et ses voisins en entier, allège les autres.
func regarder(place: Place) -> void:
	if place == regarde:
		return
	regarde = place
	var rang := places.find(place)
	var voisins := int(classement.presentation["voisins"])
	for i in places.size():
		if absi(i - rang) > voisins:
			places[i].demander(false)
	for i in range(maxi(rang - voisins, 0), mini(rang + voisins + 1, places.size())):
		places[i].demander(true)
	regarde_change.emit(place)


## Le héros est ici : le modèle le plus proche devient celui qu'on regarde.
func suivre(heros: Vector3) -> void:
	var proche: Place = null
	var au_plus := INF
	for place in places:
		var d := _distance(place, heros)
		if d < au_plus:
			au_plus = d
			proche = place
	if proche != null and proche != regarde and (regarde == null or au_plus + MARGE < _distance(regarde, heros)):
		regarder(proche)


# Jusqu'au bord de la place, pas jusqu'à son milieu : un château est large.
static func _distance(place: Place, point: Vector3) -> float:
	var ici := point - place.global_position
	return Vector2(maxf(absf(ici.x) - place.largeur / 2.0, 0.0), maxf(maxf(ici.z, -ici.z - place.profondeur), 0.0)).length()

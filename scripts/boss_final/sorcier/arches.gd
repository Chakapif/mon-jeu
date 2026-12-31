extends Node3D
## =============================================================================
## arches.gd — Les cinq arches des esprits, debout sur les deux dalles
## =============================================================================
##   var arches := Arches.new(terrain, reglages["arches"])
##   sorcier.get_parent().add_child(arches)
##   passage = arches.allumer("feu")   # celle de la dalle où l'on est ; on peut entrer
##   arches.fermer_les_passages("franchie")   # allumées, elles le restent ; on n'y entre plus
##   arches.eteindre()                 # elle s'éteint et reste là
##
## Là dès le début, éteintes, aux mêmes endroits en bas et en haut. Rien ne les casse, ni le
## peu de sol qui les porte (Dalle.protegees) ; mais les attaques y blessent comme ailleurs.
## On passe au travers des pierres : elles ne gênent ni lui, ni nous, ni la caméra.
## Si des trous coupent le chemin vers l'arche allumée, rien ne l'arrange : au joueur de
## garder un chemin, ou de sauter (acces() le dit, pour le journal et les mesures).

const Terrain := preload("res://scripts/boss_final/sorcier/terrain.gd")
const Dalle := preload("res://scripts/gestes/dalle.gd")
const Passage := preload("res://scripts/boss_final/ossature/passage.gd")
const Arche := preload("res://scripts/boss_final/decor/arche.gd")
const Punitions := preload("res://scripts/boss_final/commun/punitions.gd")

var _terrain: Terrain
var _reglages: Dictionary
var _arches := {}            # dalle -> {élément -> son arche}


func _init(terrain: Terrain, reglages: Dictionary) -> void:
	name = "Arches"
	_terrain = terrain
	_reglages = reglages
	for dalle: Dalle in [terrain.bas, terrain.haut]:
		_arches[dalle] = {}
		terrain.lieux[dalle] = {}
		for element: String in ReglagesBossFinal.ELEMENTS:
			_dresser(dalle, element)


## Le milieu du pied de cette arche, dans le repère de sa dalle.
func _pied(dalle: Dalle, element: String) -> Vector3:
	var angle := deg_to_rad(float(_reglages["angles_deg"][element]))
	var ici := _terrain.global_position + Vector3.BACK.rotated(Vector3.UP, angle) \
		* (float(_terrain.reglages["rayon_dalle_m"]) - float(_reglages["du_bord_m"]))
	return dalle.to_local(ici) * Vector3(1, 0, 1)


func _dresser(dalle: Dalle, element: String) -> void:
	var pied := _pied(dalle, element)
	var arche := Arche.new()
	arche.name = "Arche_" + element
	arche.lieu = element
	dalle.add_child(arche)
	arche.transform = Transform3D(Basis.looking_at(-pied, Vector3.UP, true), pied)
	_arches[dalle][element] = arche
	_terrain.lieux[dalle][element] = pied
	var vers := -pied.normalized()
	dalle.protegees.append(Dalle.rectangle(pied + vers * float(_reglages["pas_devant_m"]) / 2.0, vers,
		float(_reglages["largeur_m"]), float(_reglages["profondeur_m"]) + float(_reglages["pas_devant_m"])))


## L'arche de cet esprit sur cette dalle.
func de(dalle: Dalle, element: String) -> Passage:
	return _arches[dalle][element]


## L'arche de cet esprit s'allume, sur les deux dalles. Rend celle qu'on pourra franchir,
## le temps qu'elle s'embrase.
func allumer(element: String) -> Passage:
	for dalle: Dalle in _arches:
		_arches[dalle][element].ouvrir()
	return de(_terrain.bas, element)


## Une arche allumée garde sa lueur jusqu'à la fin du combat, même celle d'un esprit battu :
## seule l'arche qu'on vient d'allumer mène quelque part.
func fermer_les_passages(pourquoi := "") -> void:
	var gardees := []
	for dalle: Dalle in _arches:
		for element: String in _arches[dalle]:
			var arche: Arche = _arches[dalle][element]
			if arche.allumee() or arche.ouvert:
				arche.fermer_le_passage()
				if not element in gardees:
					gardees.append(element)
	for element: String in gardees:
		Punitions.noter("arche %s : elle reste allumée, on n'y entre plus%s" % [element, " (%s)" % pourquoi if pourquoi != "" else ""])


func eteindre() -> void:
	for dalle: Dalle in _arches:
		for element: String in _arches[dalle]:
			_arches[dalle][element].fermer()


## Là où l'on se tient avant d'entrer dans cette arche.
func seuil(arche: Passage) -> Vector3:
	return arche.to_global(Vector3(0.0, 0.0, (float(_reglages["profondeur_m"]) + float(_reglages["pas_devant_m"])) / 2.0))


## Comment aller de là à cette arche, sur notre dalle : « à pied », « en sautant », « avec un
## dash » ou « hors d'atteinte ». [param elan] : les mètres que le dash du joueur ajoute à un saut.
func acces(element: String, depuis: Vector3, elan := 0.0) -> String:
	var la := seuil(de(_terrain.bas, element))
	for facon: Array in [["à pied", true, 0.0], ["en sautant", false, 0.0], ["avec un dash", false, elan]]:
		var place := _terrain.place_a_portee(la, depuis, facon[1], facon[2])
		if place != Vector3.INF and place.distance_to(la) < Terrain.PAS_M * 1.5:
			return facon[0]
	return "hors d'atteinte"


## Reste-t-il un moyen, même difficile, d'aller de là à cette arche ? [param trou_max] : le plus
## large trou que ce joueur passe. Dans le doute, oui : le moindre éclat de sol compte comme un
## appui. Non : personne ne pourrait plus la rejoindre.
func chemin_possible(element: String, depuis: Vector3, trou_max: float) -> bool:
	var sol := _appuis()
	var la := _case(seuil(de(_terrain.bas, element)))
	var suite := [_case(depuis)]
	var vus := {suite[0]: true}
	var sauts: Array[Vector2i] = []
	var loin := ceili(trou_max) + 1  # d'un bord de case à l'autre
	for x in range(-loin, loin + 1):
		for z in range(-loin, loin + 1):
			if Vector2(x, z).length() <= trou_max + 1.0:
				sauts.append(Vector2i(x, z))
	var bords: Array[Vector2i] = []
	while not suite.is_empty() or not bords.is_empty():
		if suite.is_empty():  # tout ce qui se rejoint à pied est vu : on saute, d'un bord à la fois
			var bord: Vector2i = bords.pop_back()
			for saut in sauts:
				if sol.has(bord + saut) and not vus.has(bord + saut):
					vus[bord + saut] = true
					suite.append(bord + saut)
			continue
		var ici: Vector2i = suite.pop_back()
		if Vector2(ici - la).length() <= 1.5:
			return true
		var au_bord := false
		for x in range(-1, 2):
			for z in range(-1, 2):
				var voisine := ici + Vector2i(x, z)
				au_bord = au_bord or not sol.has(voisine)
				if sol.has(voisine) and not vus.has(voisine):
					vus[voisine] = true
					suite.append(voisine)
		if au_bord:
			bords.append(ici)
	return false


# Les cases d'un mètre de notre dalle où il reste du sol, même un peu.
func _appuis() -> Dictionary:
	var sol := {}
	var demi := ceili(float(_terrain.reglages["rayon_dalle_m"]))
	for x in range(-demi, demi + 1):
		for z in range(-demi, demi + 1):
			var ici := _terrain.global_position + Vector3(x, 0.0, z)
			if _terrain.porte(ici) or range(4).any(func(i: int) -> bool:
					return _terrain.porte(ici + Vector3(0.35, 0.0, 0.35).rotated(Vector3.UP, i * PI / 2.0))):
				sol[Vector2i(x, z)] = true
	return sol


func _case(point: Vector3) -> Vector2i:
	var ici := point - _terrain.global_position
	return Vector2i(roundi(ici.x), roundi(ici.z))

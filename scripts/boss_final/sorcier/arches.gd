extends Node3D
## =============================================================================
## arches.gd — Les cinq arches des esprits, debout sur les deux dalles
## =============================================================================
##   var arches := Arches.new(terrain, reglages["arches"])
##   sorcier.get_parent().add_child(arches)
##   passage = arches.allumer("feu")   # celle de la dalle où l'on est ; on peut entrer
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
	var arche := Passage.new()
	arche.name = "Arche_" + element
	arche.couleur = Color(ReglagesBossFinal.lire("ossature")["couleurs"][element])
	arche.lieu = element
	arche.verrouille = true
	dalle.add_child(arche)
	arche.transform = Transform3D(Basis.looking_at(-pied, Vector3.UP, true), pied)
	arche.ouvrir()
	_arches[dalle][element] = arche
	_terrain.lieux[dalle][element] = pied
	var vers := -pied.normalized()
	dalle.protegees.append(Dalle.rectangle(pied + vers * float(_reglages["pas_devant_m"]) / 2.0, vers,
		float(_reglages["largeur_m"]), float(_reglages["profondeur_m"]) + float(_reglages["pas_devant_m"])))


## L'arche de cet esprit sur cette dalle.
func de(dalle: Dalle, element: String) -> Passage:
	return _arches[dalle][element]


## L'arche de cet esprit s'allume, sur les deux dalles. Rend celle qu'on peut franchir.
func allumer(element: String) -> Passage:
	for dalle: Dalle in _arches:
		_arches[dalle][element].verrouille = false
	return de(_terrain.bas, element)


func eteindre() -> void:
	for dalle: Dalle in _arches:
		for element: String in _arches[dalle]:
			_arches[dalle][element].verrouille = true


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

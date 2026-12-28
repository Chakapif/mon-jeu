extends "res://scripts/boss_final/foudre/circuit.gd"
## =============================================================================
## porte.gd — La porte d'une plateforme : reproduire un dessin allumé
## =============================================================================
## Une arche, fermée par un rideau de foudre ; au-dessus, ses dessins (panneau.gd). Les
## entrées sont au sol devant elle : celle de gauche est le signe de gauche du dessin.
## De chaque côté, un pylône positif et un négatif.
##   dessin allumé : elle s'ouvre (signal reussie), le passage apparaît ;
##   dessin gris : les entrées se vident, et une décharge s'annonce (signal ratee).
## Repère : -Z vers le passage, X à droite, l'origine au milieu de la plateforme.

signal reussie
## Le milieu de la zone que l'éclair va frapper.
signal ratee(point: Vector3)

const Panneau := preload("res://scripts/boss_final/foudre/panneau.gd")
const Logique := preload("res://scripts/boss_final/foudre/logique.gd")
const PILIER_M := 0.8

var nom := ""
var ouverte := false
## Le passage peut commencer : le rideau est levé.
var franchissable := false
var panneau: Node3D

var _r: Dictionary = Formes.reglages()["porte"]
var _rideau: StaticBody3D
var _fils: Array[StandardMaterial3D] = []


func _init(le_nom: String) -> void:
	nom = le_nom


func _ready() -> void:
	var pylone: Array = _r["pylone_m"]
	_poser_un_pylone(Formes.UN, Vector3(-float(pylone[0]), 0.0, -float(pylone[1])))
	_poser_un_pylone(Formes.ZERO, Vector3(float(pylone[0]), 0.0, -float(pylone[1])))
	var prise: Array = _r["prise_m"]
	for x: float in ([0.0] if nom == Logique.NON else [-float(prise[0]), float(prise[0])]):
		_poser_une_prise(Vector3(x, 0.0, -float(prise[1])))
	_construire_l_arche()
	_montrer()


## Le milieu des entrées, dans le monde.
func devant_les_entrees() -> Vector3:
	return to_global(Vector3(0.0, 0.0, -float((_r["prise_m"] as Array)[1])))


func lever_le_rideau() -> void:
	if franchissable:
		return
	franchissable = true
	(_rideau.get_node("Forme") as CollisionShape3D).set_deferred("disabled", true)
	var voile := _rideau.get_node("Voile") as MeshInstance3D
	var lever := create_tween()
	lever.tween_property(voile, "scale:y", 0.01, 0.35)
	lever.tween_callback(voile.hide)
	Formes.son(self, "ouverture", _rideau.global_position)


func _sur_changement() -> void:
	_montrer()
	var entrees := charges()
	if ouverte or entrees.has(Formes.RIEN):
		return
	if Logique.sort_un(nom, entrees):
		ouverte = true
		fige = true
		Formes.eclair(self, devant_les_entrees() + Vector3.UP, panneau.global_position)
		Formes.son(self, "juste", panneau.global_position)
		reussie.emit()
		return
	# On recommence aussitôt : seules les entrées sont vides, la place est à quitter.
	for prise in prises:
		prise.vider()
	_montrer()
	Formes.son(self, "faux", panneau.global_position)
	ratee.emit(devant_les_entrees())


func _montrer() -> void:
	if panneau == null:
		return
	panneau.montrer(charges())
	for i in _fils.size():
		_fils[i].albedo_color = Formes.couleur("fil_allume" if prises[i].valeur == Formes.UN else "fil_eteint")


func _construire_l_arche() -> void:
	var loin := -float(_r["arche_m"])
	var demi := float(_r["demi_ouverture_m"])
	var haut := float(_r["hauteur_m"])
	for cote: float in [-1.0, 1.0]:
		var pilier := Formes.corps_en_boite(Vector3(PILIER_M, haut, PILIER_M), Formes.Calques.ARBRES)
		pilier.position = Vector3((demi + PILIER_M / 2.0) * cote, haut / 2.0, loin)
		pilier.add_child(Formes.boite(Vector3(PILIER_M, haut, PILIER_M), Formes.metal()))
		var trait_de_lumiere := Formes.boite(Vector3(0.1, haut * 0.8, 0.06), Formes.lumineuse(Formes.couleur("case")))
		trait_de_lumiere.position = Vector3(0.0, 0.0, PILIER_M / 2.0 + 0.02)
		pilier.add_child(trait_de_lumiere)
		add_child(pilier)
	var linteau := Formes.boite(Vector3((demi + PILIER_M) * 2.0, 0.5, PILIER_M), Formes.metal())
	linteau.position = Vector3(0.0, haut - 0.25, loin)
	add_child(linteau)
	panneau = Panneau.new(nom)
	var echelle := float(_r["echelle"])
	panneau.scale = Vector3.ONE * echelle
	panneau.position = Vector3(0.0, haut + (panneau.taille().y / 2.0 + 0.15) * echelle, loin + PILIER_M / 2.0)
	add_child(panneau)
	for prise in prises:
		_fils.append(_poser_un_fil(prise.position, loin))

	var taille := Vector3(demi * 2.0, haut - 0.5, 0.3)
	_rideau = Formes.corps_en_boite(taille, Formes.Calques.ARBRES)
	_rideau.position = Vector3(0.0, taille.y / 2.0, loin)
	var voile := Formes.rideau(Vector2(taille.x, taille.y), Formes.couleur("case"), 0.35)
	voile.name = "Voile"
	_rideau.add_child(voile)
	add_child(_rideau)


# De l'entrée au pied de l'arche : allumé quand un 1 y passe.
func _poser_un_fil(depuis: Vector3, loin: float) -> StandardMaterial3D:
	var matiere := Formes.lumineuse(Color.WHITE)
	var depart := depuis.z - float((Formes.reglages()["prises"] as Dictionary)["rayon_m"])
	var long := absf(loin - depart)
	var bande := Formes.boite(Vector3(0.22, 0.06, long), matiere)
	bande.position = Vector3(depuis.x, 0.04, (loin + depart) / 2.0)
	add_child(bande)
	return matiere

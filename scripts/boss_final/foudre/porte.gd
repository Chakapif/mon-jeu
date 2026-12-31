extends "res://scripts/boss_final/foudre/circuit.gd"
## =============================================================================
## porte.gd — La porte d'une plateforme : trouver les charges qui l'ouvrent
## =============================================================================
## Une arche, fermée par un rideau de foudre ; au-dessus, son signe électronique
## (symbole_porte.gd). Les entrées sont au sol devant elle : celle de gauche est le trait
## de gauche du signe. De chaque côté, un pylône positif et un négatif.
## Repère : -Z vers le passage, X à droite, l'origine au milieu de la plateforme.
## Ouverte, elle se voit : la stèle s'éteint, le passage s'éclaire (« ouverte » dans
## foudre.json), et le journal le dit.

const Symbole := preload("res://scripts/boss_final/foudre/symbole_porte.gd")
const Logique := preload("res://scripts/boss_final/foudre/logique.gd")
const PILIER := Vector2(1.4, 1.1)  # sa largeur et sa profondeur
const FACE_M := 0.4  # du milieu de l'arche à la face de la stèle, où le signe est gravé
const STELE_M := 6.15  # la hauteur du milieu de la stèle

var nom := ""
## Le passage peut commencer : le rideau est levé.
var franchissable := false
var symbole: Node3D

var _r: Dictionary = Formes.reglages()["porte"]
var _rideau: StaticBody3D
var _fils: Array[MeshInstance3D] = []
var _lumiere: OmniLight3D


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


func ouvre(entrees: Array) -> bool:
	return Logique.sort_un(nom, entrees)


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


# La stèle s'éteint : son signe n'est plus qu'un sillon. Derrière l'arche, le passage
# s'éclaire : on voit tout de suite que c'est par là.
func _montrer_ouverte() -> void:
	var r: Dictionary = _r["ouverte"]
	var duree := float(r["duree_s"])
	var eteindre := create_tween().set_parallel()
	for gravure: MeshInstance3D in symbole.find_children("*", "MeshInstance3D", true, false):
		var matiere := gravure.material_override as ShaderMaterial
		if matiere != null:
			# Posé d'abord, à sa valeur du moment : Godot n'anime pas un réglage jamais posé.
			if matiere.get_shader_parameter("force") == null:
				matiere.set_shader_parameter("force", RenderingServer.shader_get_parameter_default(matiere.shader.get_rid(), "force"))
			eteindre.tween_property(matiere, "shader_parameter/force", float(r["stele_force"]), duree)
	_lumiere = OmniLight3D.new()
	_lumiere.name = "PassageEclaire"
	_lumiere.light_color = Formes.couleur("case")
	_lumiere.light_energy = 0.0
	_lumiere.omni_range = float(r["portee_m"])
	_lumiere.shadow_enabled = false
	_lumiere.position = Vector3(0.0, float(r["hauteur_m"]), -float(_r["arche_m"]) - float(r["derriere_m"]))
	add_child(_lumiere)
	eteindre.tween_property(_lumiere, "light_energy", float(r["eclat"]), duree)
	get_node("/root/Debug").noter("boss final", "porte « %s » ouverte : stèle éteinte, passage éclairé, à %s" % [
		nom, global_position.snappedf(0.1)])


func nom_au_journal() -> String:
	return "porte « %s »" % nom


## Vrai une fois ouverte : sa stèle s'éteint, le passage s'éclaire (pour les tests).
func eclairee() -> bool:
	return _lumiere != null


func _s_ouvrir() -> void:
	Formes.eclair(self, devant_les_entrees() + Vector3.UP, symbole.global_position)
	_montrer_ouverte()  # dès le bon choix, même si le passage se prépare encore


# Le fil de chaque entrée prend la couleur de la charge posée.
func _montrer() -> void:
	for i in _fils.size():
		var charge: int = prises[i].valeur
		Formes.charger(_fils[i], charge)


func _construire_l_arche() -> void:
	var loin := -float(_r["arche_m"])
	var demi := float(_r["demi_ouverture_m"])
	var haut := float(_r["hauteur_m"])
	for cote: float in [-1.0, 1.0]:
		var pilier := Formes.corps_en_boite(Vector3(PILIER.x, haut, PILIER.y), Formes.Calques.ARBRES)
		pilier.position = Vector3((demi + PILIER.x / 2.0) * cote, haut / 2.0, loin)
		add_child(pilier)
	var arche := Formes.modele("Porte", Formes.pierre(Formes.couleur("case")))
	arche.position.z = loin
	add_child(arche)
	symbole = Symbole.new(nom, float(_r["echelle"]))
	symbole.position = Vector3(0.0, STELE_M, loin + FACE_M)
	add_child(symbole)
	for prise in prises:
		_fils.append(_poser_un_fil(prise.position, loin))

	var taille := Vector3(demi * 2.0, haut - 0.5, 0.3)
	_rideau = Formes.corps_en_boite(taille, Formes.Calques.ARBRES)
	_rideau.position = Vector3(0.0, taille.y / 2.0, loin)
	var voile := Formes.rideau(Vector2(taille.x, taille.y), Formes.couleur("case"), 0.22)
	(voile.material_override as ShaderMaterial).set_shader_parameter("bord_net", 0.0)
	voile.name = "Voile"
	_rideau.add_child(voile)
	add_child(_rideau)


# De l'entrée au pied de l'arche.
func _poser_un_fil(depuis: Vector3, loin: float) -> MeshInstance3D:
	var depart := depuis.z - float((Formes.reglages()["prises"] as Dictionary)["rayon_m"])
	var fil := Formes.sillon([PackedVector2Array([Vector2(depuis.x, -depart), Vector2(depuis.x, -loin)])], 0.16, Color.WHITE)
	fil.position.y = 0.03
	add_child(fil)
	return fil

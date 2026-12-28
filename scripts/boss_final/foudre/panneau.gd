extends Node3D
## =============================================================================
## panneau.gd — Les dessins d'une porte : ce qu'il faut mettre pour qu'elle ouvre
## =============================================================================
## Tous les dessins possibles de ses entrées, en carré : ○○ et ○● en haut, ●○ et ●● en
## bas, toujours à la même place. Ceux qui ouvrent sont allumés ; les autres sont noirs.
## Celui que forment les entrées en ce moment est encadré. On n'a rien d'autre à savoir.

const Formes := preload("res://scripts/boss_final/foudre/formes.gd")
const Logique := preload("res://scripts/boss_final/foudre/logique.gd")

## Largeur et hauteur d'un dessin à deux signes, pour une échelle de 1.
const CASE := Vector2(2.2, 1.35)
const ECART := 0.26
const COLONNES := 2
## Sur un dessin allumé, les signes sont plus foncés : ils se détachent du blanc.
const FONCE := 0.32

var nom := ""
var entrees := 2

var _cadres: Array[Node3D] = []


func _init(le_nom: String) -> void:
	nom = le_nom
	entrees = 1 if nom == Logique.NON else 2


func _ready() -> void:
	var dessins: Array = Logique.DESSINS[nom]
	for i in dessins.size():
		_poser_un_dessin(i, dessins[i])
	var fond := Formes.boite(Vector3(taille().x + 0.3, taille().y + 0.3, 0.3), Formes.metal(0.11))
	fond.position.z = -0.2
	add_child(fond)
	montrer([])


func taille() -> Vector2:
	var rangees := (Logique.DESSINS[nom] as Array).size() / COLONNES
	return Vector2(COLONNES * (_largeur() + ECART), rangees * (CASE.y + ECART))


## Les dessins allumés, tels qu'un joueur les lit : une liste de 0 et de 1 chacun.
func allumes() -> Array:
	var lus := []
	for i in (Logique.DESSINS[nom] as Array).size():
		if Logique.DESSINS[nom][i]:
			lus.append(Logique.dessin(i, entrees).map(func(un: bool) -> int: return 1 if un else 0))
	return lus


## Encadre le dessin que forment ces charges. S'il en manque une, aucun.
func montrer(charges: Array) -> void:
	var rang := -1
	if charges.size() == entrees and not charges.has(Formes.RIEN):
		rang = Logique.numero(charges)
	for i in _cadres.size():
		_cadres[i].visible = i == rang


func _largeur() -> float:
	return CASE.x if entrees == 2 else CASE.y


func _poser_un_dessin(i: int, allume: bool) -> void:
	var pas := Vector2(_largeur() + ECART, CASE.y + ECART)
	var centre := Vector3((i % COLONNES + 0.5) * pas.x - taille().x / 2.0,
		taille().y / 2.0 - (i / COLONNES + 0.5) * pas.y, 0.0)
	var dalle := Formes.boite(Vector3(_largeur(), CASE.y, 0.08),
		Formes.lumineuse(Formes.couleur("dessin_allume" if allume else "dessin_eteint")))
	dalle.position = centre
	add_child(dalle)
	var charges := Logique.dessin(i, entrees)
	for k in entrees:
		var charge := Formes.UN if charges[k] else Formes.ZERO
		var signe := Formes.symbole(charge, 0.44)
		Formes.regler_symbole(signe, charge, 1.0 if allume else 0.0)
		var matiere: ShaderMaterial = signe.material_override
		matiere.set_shader_parameter("eclat", 0.0)
		matiere.set_shader_parameter("teinte", Formes.teinte(charge).darkened(FONCE))
		signe.position = centre + Vector3((k - (entrees - 1) / 2.0) * 1.02, 0.0, 0.08)
		add_child(signe)
	_cadres.append(_poser_un_cadre(centre))


# Quatre barres autour du dessin, d'une couleur que rien d'autre n'a ici.
func _poser_un_cadre(centre: Vector3) -> Node3D:
	var cadre := Node3D.new()
	cadre.position = centre + Vector3(0, 0, 0.1)
	add_child(cadre)
	var matiere := Formes.lumineuse(Formes.couleur("cadre"))
	var demi := Vector2(_largeur(), CASE.y) / 2.0 + Vector2.ONE * 0.06
	for cote: float in [-1.0, 1.0]:
		var debout := Formes.boite(Vector3(0.16, demi.y * 2.0 + 0.16, 0.1), matiere)
		debout.position.x = demi.x * cote
		cadre.add_child(debout)
		var couche := Formes.boite(Vector3(demi.x * 2.0 + 0.16, 0.16, 0.1), matiere)
		couche.position.y = demi.y * cote
		cadre.add_child(couche)
	return cadre

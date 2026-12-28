extends "res://scripts/boss_final/foudre/circuit.gd"
## =============================================================================
## assemblage.gd — Le grand circuit du sanctuaire : en faire sortir un 1
## =============================================================================
## Un tableau de sept portes, tiré au hasard mais toujours possible (logique.gd). Quatre
## entrées au sol, trois portes au-dessus, puis deux, puis une ; la porte à une seule
## entrée est posée sur un des fils et retourne ce qui y passe. Tout se voit aussitôt :
## un fil s'allume quand un 1 y passe, et chaque porte encadre son dessin du moment.
## Le sommet allumé, le sanctuaire s'active (signal resolu).
## Repère : le tableau est à l'origine et regarde vers +Z, d'où vient le joueur.

signal resolu

const Panneau := preload("res://scripts/boss_final/foudre/panneau.gd")
const Logique := preload("res://scripts/boss_final/foudre/logique.gd")
const Fil := preload("res://scripts/boss_final/foudre/fil.gd")

var logique: RefCounted
var graine := 0
var est_resolu := false
## Une par porte, dans l'ordre de logique.gd, puis celle qui retourne un fil.
var panneaux: Array[Node3D] = []

var _r: Dictionary = Formes.reglages()["assemblage"]
var _pas := float(_r["pas_m"])
var _rangee := float(_r["rangee_m"])
var _echelle := float(_r["echelle"])
## Par fil : ce qu'il montre avant la porte qui retourne, et après.
var _avant: Array[StandardMaterial3D] = []
var _apres: Array[StandardMaterial3D] = []
var _entrees: Array[StandardMaterial3D] = []
var _tableau: Node3D
var _sommet: MeshInstance3D


func _init(la_graine := 0) -> void:
	graine = la_graine
	logique = Logique.tirer(graine, Formes.reglages()["assemblage"])


func _ready() -> void:
	_tableau = Node3D.new()
	add_child(_tableau)
	_poser_le_fond()
	for i in Logique.ENTREES:
		var x := _x_entree(i)
		_poser_une_prise(Vector3(x, 0.0, float(_r["prises_m"])), Formes.UN if logique.depart[i] else Formes.ZERO)
		_entrees.append(_poser_une_bande(self, [Vector3(x, 0.05, float(_r["prises_m"]) - 1.1), Vector3(x, 0.05, 0.3)]))
	for i in 6:
		var panneau := Panneau.new(logique.portes[i])
		panneau.scale = Vector3.ONE * _echelle
		panneau.position = _place(i)
		_tableau.add_child(panneau)
		panneaux.append(panneau)
	for fil in Logique.FILS:
		_poser_un_fil(fil)
	var pylone: Array = _r["pylone_m"]
	_poser_un_pylone(Formes.UN, Vector3(-float(pylone[0]), 0.0, float(pylone[1])))
	_poser_un_pylone(Formes.ZERO, Vector3(float(pylone[0]), 0.0, float(pylone[1])))
	_sommet = Formes.symbole(Formes.ZERO, 0.95)
	_sommet.position = _haut_du_sommet() + Vector3.UP * 1.1
	_tableau.add_child(_sommet)
	_montrer()


## Où le tableau culmine, dans le monde.
func sommet() -> Vector3:
	return _sommet.global_position


## Le chemin du courant, d'une entrée jusqu'au sommet : de préférence par des 1.
func courant() -> MeshInstance3D:
	var etat: Dictionary = logique.calculer(_valeurs())
	var points: Array[Vector3] = [_sommet.position]
	var porte := 5
	while true:
		var premier := _premier_fil(porte)
		var cote := 0 if etat["fils"][premier] or not etat["fils"][premier + 1] else 1
		var trace := _trace(premier + cote)
		trace.reverse()
		points.append_array(trace)
		var source := _source(premier + cote)
		if source < 0:
			points.append(Vector3(_x_entree(-source - 1), 0.1, float(_r["prises_m"])))
			break
		porte = source
	points.reverse()
	var fil := Fil.new()
	add_child(fil)
	for point in points:
		fil.suivre(to_global(point + Vector3(0, 0, 0.25)))
	return fil


func _sur_changement() -> void:
	_montrer()
	if est_resolu or fige or not logique.calculer(_valeurs())["sortie"]:
		return
	est_resolu = true
	fige = true
	Formes.eclair(self, _tableau.to_global(_sommet.position), _tableau.to_global(_sommet.position + Vector3.UP * 20.0))
	Formes.son(self, "juste", global_position)
	resolu.emit()


func _valeurs() -> Array:
	return charges().map(func(charge: int) -> bool: return charge == Formes.UN)


func _montrer() -> void:
	if _sommet == null:
		return
	var etat: Dictionary = logique.calculer(_valeurs())
	for i in Logique.ENTREES:
		_allumer(_entrees[i], _valeurs()[i])
	for fil in Logique.FILS:
		_allumer(_avant[fil], etat["avant"][fil])
		_allumer(_apres[fil], etat["fils"][fil])
	for i in 6:
		panneaux[i].montrer(_en_charges([etat["fils"][2 * i], etat["fils"][2 * i + 1]]))
	panneaux[6].montrer(_en_charges([etat["avant"][logique.fil_retourne]]))
	Formes.regler_symbole(_sommet, Formes.UN if etat["sortie"] else Formes.ZERO, 1.0 if etat["sortie"] else 0.35)


func _en_charges(valeurs: Array) -> Array:
	return valeurs.map(func(un: bool) -> int: return Formes.UN if un else Formes.ZERO)


func _allumer(matiere: StandardMaterial3D, un: bool) -> void:
	matiere.albedo_color = Formes.couleur("fil_allume" if un else "fil_eteint")


# --- Où est chaque chose sur le tableau -----------------------------------------

func _x_entree(i: int) -> float:
	return (i - 1.5) * _pas


# Le milieu de la porte [param i] : trois en bas, deux au-dessus, une au sommet.
func _place(i: int) -> Vector3:
	var rangee := 0 if i < 3 else 1 if i < 5 else 2
	var dans_la_rangee: int = i - [0, 3, 5][rangee]
	return Vector3((dans_la_rangee - (2 - rangee) / 2.0) * _pas, float(_r["bas_m"]) + rangee * _rangee, 0.3)


func _demi_haut() -> float:
	return (Panneau.CASE.y + Panneau.ECART) * _echelle


func _haut_du_sommet() -> Vector3:
	return _place(5) + Vector3.UP * _demi_haut()


func _premier_fil(porte: int) -> int:
	return porte * 2


# D'où vient le fil : une porte, ou -(entrée + 1).
func _source(fil: int) -> int:
	var porte := fil / 2
	var cote := fil % 2
	if porte < 3:
		return -(porte + cote) - 1
	return porte - 3 + cote if porte < 5 else 3 + cote


# Le tracé d'un fil : il monte, tourne à mi-hauteur, puis entre sous sa porte.
func _trace(fil: int) -> Array[Vector3]:
	var source := _source(fil)
	var depart := Vector3(_x_entree(-source - 1), 0.05, 0.3) if source < 0 else _place(source) + Vector3.UP * _demi_haut()
	var arrivee := _place(fil / 2) + Vector3((fil % 2 - 0.5) * float(_r["entre_deux_fils_m"]), -_demi_haut(), 0.0)
	var milieu := depart.y + (arrivee.y - depart.y) * float(_r["coude"])
	return [depart, Vector3(depart.x, milieu, 0.3), Vector3(arrivee.x, milieu, 0.3), arrivee]


func _poser_un_fil(fil: int) -> void:
	var trace := _trace(fil)
	if fil != logique.fil_retourne:
		_avant.append(_poser_une_bande(_tableau, trace))
		_apres.append(_avant[fil])
		return
	# La porte à une entrée coupe le fil, juste sous la porte où il arrive.
	var bout: Vector3 = trace[3]
	var panneau := Panneau.new(Logique.NON)
	panneau.scale = Vector3.ONE * float(_r["echelle_non"])
	var demi: float = panneau.taille().y / 2.0 * float(_r["echelle_non"])
	var ou := Vector3(bout.x, bout.y - 0.22 - demi, 0.42)
	panneau.position = ou
	_avant.append(_poser_une_bande(_tableau, [trace[0], trace[1], trace[2], ou + Vector3(0, 0, -0.12)]))
	_apres.append(_poser_une_bande(_tableau, [ou + Vector3(0, demi, -0.12), bout]))
	_tableau.add_child(panneau)
	panneaux.append(panneau)


# Des barres bout à bout, toutes de la même matière.
func _poser_une_bande(parent: Node3D, points: Array) -> StandardMaterial3D:
	var matiere := Formes.lumineuse(Color.WHITE)
	for i in points.size() - 1:
		var a: Vector3 = points[i]
		var b: Vector3 = points[i + 1]
		var ecart := (b - a).abs()
		var barre := Formes.boite(ecart + Vector3.ONE * float(_r["fil_m"]), matiere)
		barre.position = (a + b) / 2.0
		parent.add_child(barre)
	return matiere


func _poser_le_fond() -> void:
	var haut := _haut_du_sommet().y + 2.4
	for rangee in 3:
		var large := (3 - rangee) * _pas + 0.8
		var y := float(_r["bas_m"]) + rangee * _rangee
		var bas := 0.0 if rangee == 0 else y - _rangee / 2.0
		var dessus := y + _rangee / 2.0 if rangee < 2 else haut
		var dalle := Formes.boite(Vector3(large, dessus - bas, 0.4), Formes.metal(0.08))
		dalle.position = Vector3(0.0, (bas + dessus) / 2.0, -0.15)
		_tableau.add_child(dalle)
	var mur := Formes.corps_en_boite(Vector3(3 * _pas + 0.8, 4.0, 0.6), Formes.Calques.ARBRES)
	mur.position.y = 2.0
	_tableau.add_child(mur)

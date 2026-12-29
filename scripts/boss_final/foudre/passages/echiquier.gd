extends "res://scripts/boss_final/foudre/passages/passage.gd"
## =============================================================================
## echiquier.gd — Espace (thème de Sauron) : le chemin apparaît, puis s'écroule
## =============================================================================
## Rien que le vide. Les dalles d'un échiquier apparaissent l'une après l'autre et
## dessinent un chemin ; chacune tombe « tient_s » secondes plus tard. Parfois il manque
## une case : on saute. S'arrêter, c'est tomber.
## Tombé, on reprend sur la dernière dalle atteinte : elle revient, et la suite repart de
## là quand on peut bouger. Réglages : « echiquier » dans foudre.json.

const Dalle := preload("res://scripts/boss_final/foudre/dalle.gd")
const Memoire := preload("res://scripts/boss_final/foudre/passages/memoire.gd")

## Pour vérifier un tracé : la course sans bonus, un saut entier, le temps de voir.
const COURSE_MS := 10.0
const SAUT_S := 0.85
const VOIR_S := 0.3

## Les cases du chemin, dans l'ordre.
var chemin: Array[Vector2i] = []
## Une dalle par case du chemin ; tombée, elle n'est plus là.
var dalles: Array[StaticBody3D] = []
## Rang de la dernière dalle atteinte ; -1 : aucune.
var atteinte := -1

var _r: Dictionary = Formes.reglages()["echiquier"]
var _colonnes := int(_r["colonnes"])
var _rangees := int(_r["rangees"])
var _pas := float(_r["dalle_m"])
var _seuil := float(_r["seuil_m"])
var _suivante := 0           # rang de la prochaine à apparaître
var _passe := 0.0
var _reste: Array[float] = []  # par dalle, secondes avant qu'elle tombe ; -1 : pas là
var _attend := false         # un joueur est puni : sa dalle l'attend


func commencer() -> void:
	while chemin.is_empty() or not tenable(chemin):
		chemin = tracer(_colonnes, _rangees, int(_r["longueur"][0]), int(_r["longueur"][1]), float(_r["part_de_sauts"]))
	for case in chemin:
		var dalle := Dalle.new(_pas - 0.12, _pas)
		dalle.case = case
		dalle.position = Vector3(_milieu(case).x, 0.0, -_milieu(case).y)
		add_child(dalle)
		dalle.tomber()
		dalle.hide()
		dalles.append(dalle)
		_reste.append(-1.0)
	_poser_les_seuils(_colonnes * _pas / 2.0, _seuil)
	_passe = float(_r["chaque_s"])
	prete.emit()


## Un chemin au hasard, de la première rangée à la dernière, sans repasser à côté de
## lui-même. [param part_de_sauts] : à quelle fréquence il manque une case. Au moins une.
static func tracer(colonnes: int, rangees: int, court: int, long: int, part_de_sauts: float) -> Array[Vector2i]:
	while true:
		var trace: Array[Vector2i] = [Vector2i(randi_range(1, colonnes - 2), 0)]
		var sauts := 0
		while trace[-1].y < rangees - 1 and trace.size() < long:
			var pas := 2 if trace.size() > 1 and randf() < part_de_sauts else 1
			var suites: Array[Vector2i] = []
			for sens: Vector2i in [Vector2i(0, 1), Vector2i(1, 0), Vector2i(-1, 0)]:
				if Memoire.libre(trace, trace[-1] + sens * pas, colonnes, rangees):
					suites.append(trace[-1] + sens * pas)
			if suites.is_empty():
				break
			sauts += pas - 1
			trace.append(suites.pick_random())
		if trace[-1].y == rangees - 1 and trace.size() >= court and sauts > 0:
			return trace
	return []


## Vrai si un joueur qui court sans bonus garde partout au moins « marge_s » avant que
## la dalle tombe sous lui : un tirage plein de sauts ne doit pas suffire à le perdre.
func tenable(trace: Array[Vector2i]) -> bool:
	var heure := VOIR_S
	for rang in range(1, trace.size()):
		var loin := (trace[rang] - trace[rang - 1]).length() * _pas
		# Un saut dure le même temps, qu'on arrive tôt ou tard au-dessus de la dalle.
		var trajet := maxf(loin / COURSE_MS, SAUT_S) if loin > _pas * 1.5 else loin / COURSE_MS
		var parue := rang * float(_r["chaque_s"])
		heure = maxf(heure + trajet, parue + VOIR_S)
		if heure > parue + float(_r["tient_s"]) - float(_r["marge_s"]):
			return false
	return true


func _milieu(case: Vector2i) -> Vector2:
	return Vector2((case.x - (_colonnes - 1) / 2.0) * _pas, debut + _seuil + (case.y + 0.5) * _pas)


func place(rang: int) -> Vector3:
	var la := _milieu(chemin[rang])
	return en(la.x, la.y)


## Vrai si la dalle de ce rang est là, et le restera au moins [param secondes].
func porte(rang: int, secondes := 0.0) -> bool:
	return rang >= 0 and rang < dalles.size() and _reste[rang] > secondes


## Seulement les deux bords : les dalles tombent.
func _tient(_joueur: Node3D, ici: Vector2) -> bool:
	return ici.y < debut + _seuil or ici.y > fin - _seuil


func point_sur(joueur: Node3D) -> Vector3:
	return place(atteinte) if atteinte >= 0 else super(joueur)


func apres_retour(_joueur: Node3D) -> void:
	_attend = true
	if atteinte < 0:
		return
	for rang in range(atteinte, dalles.size()):
		_retirer(rang)
	_poser(atteinte)
	_suivante = atteinte + 1


func fin_de_punition(_joueur: Node3D) -> void:
	_attend = false
	_passe = float(_r["chaque_s"])


func _jouer(delta: float) -> void:
	if _attend:
		# Le seul joueur attendu est mort, ou n'est plus puni : on repart.
		_attend = p.joueurs_debout().any(func(j: Node3D) -> bool: return p.punitions.en_cours(j))
		return
	for rang in dalles.size():
		if _reste[rang] < 0.0:
			continue
		_reste[rang] -= delta
		# Elle s'assombrit en s'usant : on voit lesquelles vont tomber.
		dalles[rang].eclairer(clampf(_reste[rang] / float(_r["tient_s"]), 0.0, 1.0))
		if _reste[rang] < 0.0:
			_retirer(rang)
	for joueur: CharacterBody3D in p.joueurs_debout():
		var rang := _dalle_sous(joueur)
		if rang > atteinte:
			atteinte = rang
	_passe += delta
	if _passe >= float(_r["chaque_s"]) and _suivante < dalles.size():
		_passe -= float(_r["chaque_s"])
		_poser(_suivante)
		_suivante += 1
	# Personne n'est parti, et la première dalle est tombée : le chemin recommence.
	if _suivante > 0 and _reste[0] < 0.0 and _au_sec():
		for rang in _suivante:
			_retirer(rang)
		_suivante = 0
		atteinte = -1


# Personne sur les dalles.
func _au_sec() -> bool:
	return p.joueurs_debout().all(func(j: Node3D) -> bool: return ou(j.global_position).y < debut + _seuil)


func _dalle_sous(joueur: CharacterBody3D) -> int:
	if not joueur.is_on_floor():
		return -1
	var ici := ou(joueur.global_position)
	for rang in dalles.size():
		var ecart := (ici - _milieu(chemin[rang])).abs()
		if _reste[rang] >= 0.0 and maxf(ecart.x, ecart.y) <= _pas / 2.0 + 0.2:
			return rang
	return -1


func _poser(rang: int) -> void:
	_reste[rang] = float(_r["tient_s"])
	dalles[rang].revenir()
	dalles[rang].eclairer(1.0)


func _retirer(rang: int) -> void:
	_reste[rang] = -1.0
	dalles[rang].tomber()

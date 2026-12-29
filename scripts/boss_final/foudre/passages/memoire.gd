extends "res://scripts/boss_final/foudre/passages/passage.gd"
## =============================================================================
## memoire.gd — Observation (thème du Kraken) : retenir le chemin, puis le noir
## =============================================================================
## Un champ de dalles toutes pareilles. Celles du bon chemin s'allument l'une après
## l'autre, puis tout s'éteint, et le rideau de la porte se lève. Une bonne dalle, dans
## l'ordre, se rallume sous le pied et le reste. Une mauvaise ne porte rien : elle se
## brise et on tombe, même en courant.
## Tombé, on reprend sur la dernière bonne dalle, et la suite se montre une fois.
## Réglages : « memoire » dans foudre.json.

enum Temps { MONTRER, NOIR, REFAIRE }

const Dalle := preload("res://scripts/boss_final/foudre/dalle.gd")

var temps := Temps.MONTRER
## Le chemin : des cases (colonne, rangée), de la première à la dernière.
var chemin: Array[Vector2i] = []
## La dernière bonne dalle atteinte : son rang dans le chemin ; -1 : aucune.
var atteinte := -1
var dalles := {}  # case -> dalle

var _r: Dictionary = Formes.reglages()["memoire"]
var _colonnes := int(_r["colonnes"])
var _rangees := int(_r["rangees"])
var _pas := float(_r["dalle_m"])
var _seuil := float(_r["seuil_m"])
var _montre := 0       # rang de la dalle qui s'allume
var _depuis := 0       # rang d'où il se montre
var _passe := 0.0
var _voile: MeshInstance3D
var _noir := 0.0
var _pret := false     # le rideau s'est levé : une mauvaise dalle se brise


func commencer() -> void:
	chemin = tracer(_colonnes, _rangees, int(_r["longueur"][0]), int(_r["longueur"][1]))
	for x in _colonnes:
		for y in _rangees:
			var dalle := Dalle.new(_pas - 0.2, _pas)
			dalle.case = Vector2i(x, y)
			var la := _milieu(dalle.case)
			dalle.position = Vector3(la.x, 0.0, -la.y)
			add_child(dalle)
			dalles[dalle.case] = dalle
	_poser_les_seuils(_colonnes * _pas / 2.0, _seuil)
	_tendre_le_noir()
	_montrer(0)


## Un chemin au hasard, qui part d'en face de la porte : d'une case à sa voisine, sans
## jamais longer un endroit déjà pris. Une dalle du chemin n'en touche donc que deux
## autres : aucune ambiguïté.
static func tracer(colonnes: int, rangees: int, court: int, long: int) -> Array[Vector2i]:
	while true:
		var trace: Array[Vector2i] = [Vector2i(randi_range(1, colonnes - 2), 0)]
		while trace[-1].y < rangees - 1 and trace.size() < long:
			var suites: Array[Vector2i] = []
			for sens: Vector2i in [Vector2i(0, 1), Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, -1)]:
				if libre(trace, trace[-1] + sens, colonnes, rangees):
					suites.append(trace[-1] + sens)
			if suites.is_empty():
				break
			trace.append(suites.pick_random())
		if trace[-1].y == rangees - 1 and trace.size() >= court:
			return trace
	return []


## Vrai si [param la] est dans la grille et ne touche aucune case de la trace, sauf la
## dernière.
static func libre(trace: Array[Vector2i], la: Vector2i, colonnes: int, rangees: int) -> bool:
	if la.x < 0 or la.x >= colonnes or la.y < 0 or la.y >= rangees or la in trace:
		return false
	for i in trace.size() - 1:
		if (trace[i] - la).length_squared() <= 1:
			return false
	return true


func _milieu(case: Vector2i) -> Vector2:
	return Vector2((case.x - (_colonnes - 1) / 2.0) * _pas, debut + _seuil + (case.y + 0.5) * _pas)


## La case sous [param ici], ou (-1, -1).
func case_sous(ici: Vector2) -> Vector2i:
	var case := Vector2i(floori(ici.x / _pas + _colonnes / 2.0), floori((ici.y - debut - _seuil) / _pas))
	return case if dalles.has(case) else Vector2i(-1, -1)


## Le milieu de la dalle de rang [param rang], dans le monde.
func place(rang: int) -> Vector3:
	var la := _milieu(chemin[rang])
	return en(la.x, la.y)


## Seulement les deux bords : une dalle du chemin, trop lointaine, se brise sous lui.
func _tient(_joueur: Node3D, ici: Vector2) -> bool:
	return case_sous(ici).x < 0


func point_sur(joueur: Node3D) -> Vector3:
	return place(atteinte) if atteinte >= 0 else super(joueur)


## Tombé : pendant qu'il est étourdi, la suite se montre encore une fois.
func apres_retour(_joueur: Node3D) -> void:
	_montrer(atteinte + 1)


func _montrer(depuis: int) -> void:
	temps = Temps.MONTRER
	_depuis = depuis
	_montre = depuis - 1
	_passe = 0.0 if depuis > 0 else float(_r["chaque_s"]) - float(_r["avant_s"])


func _jouer(delta: float) -> void:
	_passe += delta
	_noir = move_toward(_noir, float(_r["noir"]) if temps != Temps.MONTRER else 0.0, delta / float(_r["noir_s"]))
	(_voile.material_override as StandardMaterial3D).albedo_color.a = _noir
	match temps:
		Temps.MONTRER:
			_montrer_la_suivante()
		Temps.NOIR:
			if _passe >= float(_r["noir_s"]):
				temps = Temps.REFAIRE
				_pret = true
				for case: Vector2i in dalles:
					if not case in chemin:
						dalles[case].creuser()
				prete.emit()
	if _pret:
		for joueur: CharacterBody3D in p.joueurs_debout():
			_marcher(joueur)


func _montrer_la_suivante() -> void:
	if _passe < float(_r["chaque_s"]):
		return
	_passe -= float(_r["chaque_s"])
	_montre += 1
	# « trainee » dalles à la fois, pas plus : il faut suivre des yeux.
	var eteinte := _montre - int(_r["trainee"])
	if eteinte >= _depuis and eteinte < chemin.size():
		dalles[chemin[eteinte]].eclairer(0.0)
	if _montre < chemin.size():
		dalles[chemin[_montre]].eclairer(1.0)
	elif eteinte >= chemin.size() - 1:
		temps = Temps.NOIR
		_passe = 0.0


func _marcher(joueur: CharacterBody3D) -> void:
	var case := case_sous(ou(joueur.global_position))
	if case.x < 0 or dalles[case].tombee:
		return
	var rang := chemin.find(case)
	if rang < 0:
		# Les pieds dans la dalle creuse. Sauter par-dessus ne la brise pas.
		if to_local(joueur.global_position).y < -0.03:
			_briser(case, joueur)
		return
	if not joueur.is_on_floor() or rang <= atteinte:
		return
	# Coupé un angle : celle d'avant compte aussi.
	if rang <= atteinte + 2:
		for i in range(atteinte + 1, rang + 1):
			dalles[chemin[i]].eclairer(0.8)
		atteinte = rang
		Formes.son(self, "bonne_dalle", joueur.global_position)
		return
	# Sur le chemin, mais trop loin : elle reviendra, sinon il n'y aurait plus de chemin.
	_briser(case, joueur)
	get_tree().create_timer(2.0, false, true).timeout.connect(dalles[case].revenir)


func _briser(case: Vector2i, joueur: Node3D) -> void:
	dalles[case].tomber()
	Formes.EffetsSorts.etincelle(self, joueur.global_position)
	Formes.son(self, "faux", joueur.global_position)


# Une grande nuit autour du passage : le reste du monde s'efface, les dalles restent.
func _tendre_le_noir() -> void:
	var sphere := SphereMesh.new()
	sphere.radius = (fin - debut) / 2.0 + 24.0
	sphere.height = sphere.radius * 2.0
	var nuit := Formes.lumineuse(Color(0.01, 0.01, 0.03, 0.0))
	nuit.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	nuit.cull_mode = BaseMaterial3D.CULL_DISABLED
	nuit.disable_fog = true
	_voile = Formes.maille(sphere, nuit)
	_voile.position.z = -(debut + fin) / 2.0
	add_child(_voile)

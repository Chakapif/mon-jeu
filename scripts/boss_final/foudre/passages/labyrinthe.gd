extends "res://scripts/boss_final/foudre/passages/passage.gd"
## =============================================================================
## labyrinthe.gd — Logique (thème de la Foudre) : la charge ouvre les portes
## =============================================================================
## Des murs, et des portes marquées d'une charge : elles ne laissent passer que celui
## qui porte la même. De petits pylônes la donnent en chemin. Tout droit ne marche
## jamais : il faut changer de charge pour sortir.
## Tiré au hasard, puis vérifié : une sortie existe, et de partout où l'on peut aller on
## peut encore l'atteindre. Réglages : « labyrinthe » dans foudre.json.

const Pylone := preload("res://scripts/boss_final/foudre/pylone.gd")
const DEVANT := Vector2i(0, 1)
const COTES := [Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(0, -1)]
const MUR := -2       # entre deux cases : fermé
const OUVERT := -1    # libre ; 0 ou 1 : une porte de cette charge

## Entre deux cases voisines : clé(a, b) -> OUVERT, 0 ou 1. Absent : un mur.
var liens := {}
## case -> charge que donne son pylône.
var plots := {}
var entree := Vector2i.ZERO
var sortie := Vector2i.ZERO
## Combien de tirages il a fallu.
var essais := 0

var _r: Dictionary = Formes.reglages()["labyrinthe"]
var _colonnes := int(_r["colonnes"])
var _rangees := int(_r["rangees"])
var _pas := float(_r["case_m"])
var _portes := {0: [], 1: []}  # charge -> corps
var _pylones: Array[Node3D] = []
var _ouvertes := {}            # joueur -> charge dont les portes sont ouvertes


func commencer() -> void:
	_poser_un_sol(_colonnes * _pas / 2.0 + 0.3)
	tirer()
	_construire()
	prete.emit()


static func cle(a: Vector2i, b: Vector2i) -> Array:
	return [a, b] if a < b else [b, a]


func lien(a: Vector2i, b: Vector2i) -> int:
	return liens.get(cle(a, b), MUR)


## Tire des labyrinthes jusqu'à en trouver un qui demande assez de détours.
func tirer() -> void:
	for essai in 3000:
		_creuser()
		_poser_portes_et_plots()
		var solution := chemin(entree, Formes.RIEN)
		if solution.size() < int(_r["pas"][0]) or solution.size() > int(_r["pas"][1]):
			continue
		var changements := 0
		var portes := 0
		for i in range(1, solution.size()):
			changements += 1 if solution[i][1] != solution[i - 1][1] else 0
			portes += 1 if lien(solution[i - 1][0], solution[i][0]) >= 0 else 0
		# Le plus long à vérifier en dernier.
		if changements >= int(_r["changements_min"]) and portes >= int(_r["portes_min"]) and _toujours_possible():
			essais = essai + 1
			return
	push_error("labyrinthe.gd : aucun tirage ne convient à ces réglages")


## Le plus court chemin d'une case à la sortie : une liste de [case, charge], départ
## compris ; vide s'il n'y en a pas.
func chemin(depuis: Vector2i, charge: int) -> Array:
	var debut_etat := [depuis, plots.get(depuis, charge)]
	var d_ou := {debut_etat: null}
	var file := [debut_etat]
	while not file.is_empty():
		var etat: Array = file.pop_front()
		if etat[0] == sortie:
			var retour := [etat]
			while d_ou[retour[0]] != null:
				retour.push_front(d_ou[retour[0]])
			return retour
		for suivant: Array in _voisins(etat):
			if not d_ou.has(suivant):
				d_ou[suivant] = etat
				file.append(suivant)
	return []


## La case sous [param ici], ou (-1, -1).
func case_sous(ici: Vector2) -> Vector2i:
	var case := Vector2i(floori(ici.x / _pas + _colonnes / 2.0), floori((ici.y - debut) / _pas))
	return case if case.x >= 0 and case.x < _colonnes and case.y >= 0 and case.y < _rangees else Vector2i(-1, -1)


func milieu(case: Vector2i) -> Vector3:
	return en((case.x - (_colonnes - 1) / 2.0) * _pas, debut + (case.y + 0.5) * _pas)


func _voisins(etat: Array) -> Array:
	var suites := []
	for sens: Vector2i in COTES:
		var la: Vector2i = etat[0] + sens
		var passe := lien(etat[0], la)
		if passe == OUVERT or passe >= 0 and passe == etat[1]:
			suites.append([la, plots.get(la, etat[1])])
	return suites


# De partout où l'on peut se retrouver, la sortie reste atteignable.
func _toujours_possible() -> bool:
	var depart := [entree, plots.get(entree, Formes.RIEN)]
	var vus := {depart: true}
	var file := [depart]
	while not file.is_empty():
		for suivant: Array in _voisins(file.pop_front()):
			if not vus.has(suivant):
				vus[suivant] = true
				file.append(suivant)
	# À l'envers : qui mène à la sortie ?
	var bons := {}
	var change := true
	while change:
		change = false
		for etat: Array in vus:
			if not bons.has(etat) and (etat[0] == sortie or _voisins(etat).any(func(suivant: Array) -> bool: return bons.has(suivant))):
				bons[etat] = true
				change = true
	return bons.size() == vus.size()


# Un labyrinthe complet (parcours en profondeur), puis quelques murs en moins.
func _creuser() -> void:
	liens.clear()
	entree = Vector2i(randi() % _colonnes, 0)
	sortie = Vector2i(randi() % _colonnes, _rangees - 1)
	var vues := {entree: true}
	var pile: Array[Vector2i] = [entree]
	while not pile.is_empty():
		var libres: Array = COTES.map(func(sens: Vector2i) -> Vector2i: return pile[-1] + sens).filter(
			func(la: Vector2i) -> bool: return _dedans(la) and not vues.has(la))
		if libres.is_empty():
			pile.pop_back()
			continue
		var la: Vector2i = libres.pick_random()
		vues[la] = true
		liens[cle(pile[-1], la)] = OUVERT
		pile.append(la)
	for i in int(_r["murs_en_moins"]):
		var a := Vector2i(randi() % _colonnes, randi() % _rangees)
		var b: Vector2i = a + COTES.pick_random()
		if _dedans(b):
			liens[cle(a, b)] = OUVERT


func _dedans(case: Vector2i) -> bool:
	return case.x >= 0 and case.x < _colonnes and case.y >= 0 and case.y < _rangees


func _poser_portes_et_plots() -> void:
	plots.clear()
	var passages := liens.keys()
	passages.shuffle()
	for i in mini(int(_r["portes"]), passages.size()):
		liens[passages[i]] = i % 2
	var cases := []
	for x in _colonnes:
		for y in _rangees:
			if Vector2i(x, y) != sortie:
				cases.append(Vector2i(x, y))
	cases.shuffle()
	for i in int(_r["plots"]):
		plots[cases[i]] = i % 2


func _jouer(_delta: float) -> void:
	for joueur: CharacterBody3D in p.joueurs_debout():
		for pylone in _pylones:
			if Formes.a_plat(joueur.global_position, pylone.global_position) < _pas * 0.42:
				p.aimants[joueur].prendre(pylone.charge)
		var charge: int = p.aimants[joueur].charge
		if _ouvertes.get(joueur, Formes.RIEN) == charge:
			continue
		for corps: StaticBody3D in _portes.get(_ouvertes.get(joueur, Formes.RIEN), []):
			joueur.remove_collision_exception_with(corps)
		for corps: StaticBody3D in _portes.get(charge, []):
			joueur.add_collision_exception_with(corps)
		_ouvertes[joueur] = charge


# --- Le décor -------------------------------------------------------------------------

func _construire() -> void:
	var demi := _colonnes * _pas / 2.0
	for x in _colonnes:
		for y in _rangees:
			var ici := Vector2i(x, y)
			for sens: Vector2i in [Vector2i(1, 0), DEVANT]:
				if _dedans(ici + sens):
					_poser_une_cloison(ici, sens, lien(ici, ici + sens))
	# Le tour : ouvert seulement à l'entrée et à la sortie.
	for cote: float in [-1.0, 1.0]:
		_poser_un_mur(Vector2(demi * cote, (debut + fin) / 2.0), Vector2(0.3, fin - debut + 0.3))
	for x in _colonnes:
		if x != entree.x:
			_poser_un_mur(Vector2((x - (_colonnes - 1) / 2.0) * _pas, debut), Vector2(_pas, 0.3))
		if x != sortie.x:
			_poser_un_mur(Vector2((x - (_colonnes - 1) / 2.0) * _pas, fin), Vector2(_pas, 0.3))
	for case: Vector2i in plots:
		var pylone := Pylone.new(plots[case], true)
		add_child(pylone)
		pylone.global_position = milieu(case)
		_pylones.append(pylone)


func _poser_une_cloison(ici: Vector2i, sens: Vector2i, passe: int) -> void:
	if passe == OUVERT:
		return
	var entre := ou((milieu(ici) + milieu(ici + sens)) / 2.0)
	var taille := Vector2(_pas, 0.3) if sens == DEVANT else Vector2(0.3, _pas)
	if passe == MUR:
		_poser_un_mur(entre, taille)
		return
	# Une porte : le voile de la couleur de sa charge, et son signe des deux côtés.
	var haut := float(_r["mur_m"])
	var corps := Formes.corps_en_boite(Vector3(taille.x, haut, taille.y), Formes.Calques.ARBRES)
	corps.position = Vector3(entre.x, haut / 2.0, -entre.y)
	var cadre := Node3D.new()
	cadre.rotation.y = 0.0 if sens == DEVANT else PI / 2.0
	corps.add_child(cadre)
	cadre.add_child(Formes.rideau(Vector2(_pas - 0.3, haut), Formes.teinte(passe), 0.18))
	var signe := Formes.symbole(passe, 0.7, true)
	signe.position.y = haut / 2.0 + 0.9
	corps.add_child(signe)
	for cote: float in [-1.0, 1.0]:
		var montant := Formes.boite(Vector3(0.3, haut + 0.2, 0.36), Formes.metal(0.24))
		montant.position.x = (_pas / 2.0 - 0.1) * cote
		cadre.add_child(montant)
	add_child(corps)
	_portes[passe].append(corps)


func _poser_un_mur(la: Vector2, taille: Vector2) -> void:
	var haut := float(_r["mur_m"])
	var mur := Formes.corps_en_boite(Vector3(taille.x, haut, taille.y), Formes.Calques.ARBRES)
	mur.position = Vector3(la.x, haut / 2.0, -la.y)
	mur.add_child(Formes.boite(Vector3(taille.x, haut, taille.y), Formes.metal(0.15)))
	var arete := Formes.boite(Vector3(taille.x, 0.06, taille.y) * 1.01, Formes.lumineuse(Formes.couleur("case")))
	arete.position.y = haut / 2.0 + 0.03
	mur.add_child(arete)
	add_child(mur)

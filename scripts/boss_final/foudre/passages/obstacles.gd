extends "res://scripts/boss_final/foudre/passages/passage.gd"
## =============================================================================
## obstacles.gd — Réactivité (thème du Griffon) : ils foncent sur nous
## =============================================================================
##   rouge       dasher au travers
##   jaune       lever le bouclier
##   ras du sol  sauter par-dessus
## Raté : on paie et on recule. L'ordre est au hasard, mais un rouge ou un jaune ne vient
## jamais avant que le dash ou le bouclier soit revenu : les temps de recharge sont lus
## dans les données du jeu, pour un joueur qui court sans s'arrêter.
## Réglages : « obstacles » dans foudre.json.

const CoupDore := preload("res://scripts/coup_dore.gd")
const GESTES := {"rouge": "dash", "jaune": "blocage"}
const CONTACT_M := 0.45

## {"sorte": "rouge" | "jaune" | "saut", "devant": mètres, "noeud", "passes": joueurs}
var obstacles: Array[Dictionary] = []

var _r: Dictionary = Formes.reglages()["obstacles"]
var _demi := float(_r["demi_largeur_m"])
var _vitesse := float(_r["vitesse_ms"])
var _avant_le_prochain := 0.0  # mètres à parcourir avant le prochain
var _libre := {"rouge": 0.0, "jaune": 0.0}  # secondes avant de pouvoir refaire ce geste


func commencer() -> void:
	_poser_un_sol(_demi)
	# Les premiers sont déjà en route : on les voit de loin.
	var devant := debut + float(_r["premier_s"]) * _rapprochement()
	while devant < fin:
		_ajouter(devant)
		devant += _avant_le_prochain
	_avant_le_prochain = devant - fin
	prete.emit()


## Le joueur le plus avancé et l'obstacle courent l'un vers l'autre.
func _rapprochement() -> float:
	var allure := 0.0
	for joueur: Node3D in p.joueurs_debout():
		allure = maxf(allure, p.allure(joueur))
	return _vitesse + allure


func _jouer(delta: float) -> void:
	for geste: String in _libre:
		_libre[geste] = maxf(_libre[geste] - delta, 0.0)
	for obstacle in obstacles.duplicate():
		obstacle["devant"] -= _vitesse * delta
		obstacle["noeud"].position.z = -obstacle["devant"]
		if obstacle["devant"] < debut + 0.5:
			_retirer(obstacle)
			continue
		for joueur: CharacterBody3D in p.joueurs_debout():
			_croiser(obstacle, joueur)
	_avant_le_prochain -= _vitesse * delta
	if _avant_le_prochain <= 0.0 and _loin_de_tous(fin, float(_r["premier_s"]) * _rapprochement()):
		_ajouter(fin)


func _croiser(obstacle: Dictionary, joueur: CharacterBody3D) -> void:
	var ici := ou(joueur.global_position)
	if joueur in obstacle["passes"] or ici.y < debut or absf(obstacle["devant"] - ici.y) > CONTACT_M:
		return
	obstacle["passes"].append(joueur)
	var reussi := false
	match obstacle["sorte"]:
		"rouge":
			reussi = Conduite.dashe(joueur)
		"jaune":
			reussi = joueur.get_node("CombatJoueur").bloque_le_coup()
			if reussi:
				p.punitions.payer_la_parade(joueur, "air", "obstacle_jaune")
			else:
				CoupDore.toucher(joueur, "obstacle jaune", "Élémentaire de foudre", false)
		"saut":
			reussi = to_local(joueur.global_position).y > float(_r["saut_m"])
	if reussi:
		franchi(joueur)
		if obstacle["sorte"] != "saut":
			_retirer(obstacle)
		return
	_retirer(obstacle)
	heurter(joueur, "air", "obstacle_" + obstacle["sorte"], float(_r["recul_m"]))


# Un nouvel obstacle à [param devant] mètres, que le joueur saura passer.
func _ajouter(devant: float) -> void:
	var plus_loin := debut
	for joueur: Node3D in p.joueurs_debout():
		plus_loin = maxf(plus_loin, ou(joueur.global_position).y)
	var rencontre := maxf(devant - plus_loin, 0.0) / _rapprochement()
	var possibles := []
	for sorte: String in _r["parts"]:
		if sorte != "saut":
			var pret: float = _libre[sorte]
			for joueur: Node3D in p.joueurs_debout():
				pret = maxf(pret, Conduite.prete_dans(joueur, GESTES[sorte]))
			if rencontre < pret:
				continue
		for i in int(_r["parts"][sorte]):
			possibles.append(sorte)
	var sorte: String = possibles.pick_random()
	if sorte != "saut":
		var fiche := Catalogue.obtenir_capacite(GESTES[sorte])
		_libre[sorte] = rencontre + float(fiche["delai_recharge"]) + float(fiche.get("duree_blocage", 0.0)) + float(_r["marge_s"])
	var noeud := _dessiner(sorte)
	noeud.position.z = -devant
	_barrer_la_teleportation(noeud, Vector3(_demi * 2.0, float(_r["barre_m"] if sorte == "saut" else _r["hauteur_m"]), 0.2))
	add_child(noeud)
	obstacles.append({"sorte": sorte, "devant": devant, "noeud": noeud, "passes": []})
	var ecart: Array = _r["ecart_s"]
	_avant_le_prochain = randf_range(ecart[0], ecart[1]) * _rapprochement()


func _dessiner(sorte: String) -> Node3D:
	var noeud := Node3D.new()
	var haut := float(_r["barre_m"] if sorte == "saut" else _r["hauteur_m"])
	var teinte := Formes.couleur("case" if sorte == "saut" else sorte)
	var voile := Formes.rideau(Vector2(_demi * 2.0, haut), teinte, 0.5 if sorte == "saut" else 0.3)
	voile.position.y = haut / 2.0
	noeud.add_child(voile)
	if sorte == "saut":  # une barre épaisse, posée au sol
		var barre := Formes.bloc(Vector3(_demi * 2.0, haut * 0.55, haut * 0.5), Formes.pierre(teinte, 3.0), haut * 0.5)
		barre.position.y = haut * 0.3
		noeud.add_child(barre)
	for cote: float in [-1.0, 1.0]:
		var poteau := Formes.borne(haut + 0.2, teinte)
		poteau.position.x = _demi * cote
		noeud.add_child(poteau)
	return noeud


func _retirer(obstacle: Dictionary) -> void:
	obstacles.erase(obstacle)
	Formes.EffetsSorts.etincelle(self, obstacle["noeud"].global_position + Vector3.UP)
	obstacle["noeud"].queue_free()

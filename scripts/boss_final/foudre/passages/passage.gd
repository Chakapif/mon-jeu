extends Node3D
## =============================================================================
## passage.gd — Un passage entre deux plateformes : ce qu'ils ont tous en commun
## =============================================================================
## Sa porte ouverte, phase_portes.gd le crée et appelle commencer(). Quand il est prêt
## (signal prete), le rideau se lève. Un joueur arrivé de l'autre côté : signal traverse.
##
## Repère : -Z devant, X à droite, l'origine au milieu de la plateforme de départ. Une
## place s'écrit (côté, devant) : ou() et en() traduisent depuis et vers le monde.
##
## Tombé, on ne recommence pas tout : point_sur() rend le dernier endroit solide atteint.

signal prete
signal traverse(joueur: Node3D)

const Formes := preload("res://scripts/boss_final/foudre/formes.gd")
const Conduite := preload("res://scripts/boss_final/foudre/conduite.gd")
const ARRIVE_M := 0.8
const DEBORDE_M := 3.0   # le sol passe sous le bord rond des plateformes
const RAYON_DU_HEROS := 0.35
const POUSSEE_MS := 26.0

## La plateforme du combat.
var p: Node3D
## Où il commence et où il finit, en mètres devant.
var debut := 0.0
var fin := 0.0

var _surs := {}      # joueur -> dernière place solide (côté, devant)
var _poussees := {}  # joueur -> mètres qu'il lui reste à reculer
var _acquis := {}    # joueur -> le choc ne le ramène pas plus loin, en mètres devant


## À compléter : construire, puis émettre « prete » (tout de suite ou plus tard).
func commencer() -> void:
	prete.emit()


## Une image du passage, à compléter.
func _jouer(_delta: float) -> void:
	pass


## Vrai si cette place compte comme solide, pour y revenir après une chute.
func _tient(_joueur: Node3D, _ici: Vector2) -> bool:
	return true


## L'Esprit vient de reposer [param _joueur] sur point_sur().
func apres_retour(_joueur: Node3D) -> void:
	pass


## Il peut de nouveau bouger.
func fin_de_punition(_joueur: Node3D) -> void:
	pass


func ou(point: Vector3) -> Vector2:
	var ici := to_local(point)
	return Vector2(ici.x, -ici.z)


func en(cote: float, devant: float, haut := 0.0) -> Vector3:
	return to_global(Vector3(cote, haut, -devant))


func point_sur(joueur: Node3D) -> Vector3:
	var place: Vector2 = _surs.get(joueur, Vector2(0.0, debut - 0.6))
	return en(place.x, place.y)


## Combien le joueur le plus avancé a parcouru, de 0 à 1.
func avance() -> float:
	var plus_loin := 0.0
	for joueur: Node3D in p.joueurs_debout():
		plus_loin = maxf(plus_loin, (ou(joueur.global_position).y - debut) / (fin - debut))
	return clampf(plus_loin, 0.0, 1.0)


func _physics_process(delta: float) -> void:
	_jouer(delta)
	for joueur: CharacterBody3D in p.joueurs_debout():
		_pousser(joueur, delta)
		var ici := ou(joueur.global_position)
		if not joueur.is_on_floor():
			continue
		if ici.y > fin + ARRIVE_M:
			traverse.emit(joueur)
			return
		if ici.y >= debut - 0.6 and ici.y <= fin and _tient(joueur, ici):
			_surs[joueur] = ici


## Il a passé un obstacle : c'est acquis, le prochain choc ne le ramène pas plus loin.
func franchi(joueur: Node3D) -> void:
	_acquis[joueur] = ou(joueur.global_position).y


## Touché : il paie, et le choc le repousse de [param recul_m] mètres, même protégé, mais
## jamais plus loin que là où il a croisé l'obstacle d'avant. Il recule sur le pont, droit
## derrière lui : le choc ne le jette pas dans le vide.
func heurter(joueur: CharacterBody3D, esprit: String, erreur: String, recul_m: float) -> void:
	joueur.get_node("CombatJoueur")._dash_restant = 0.0
	p.punir(joueur, esprit, erreur)
	Formes.eclair(self, joueur.global_position + Vector3.UP * 3.0, joueur.global_position + Vector3.UP)
	Formes.son(self, "decharge", joueur.global_position)
	var ici := ou(joueur.global_position).y
	var acquis := maxf(_acquis.get(joueur, 0.0), debut - 1.0)
	_poussees[joueur] = clampf(ici - acquis, 0.0, recul_m)
	_acquis[joueur] = ici - _poussees[joueur]


func _pousser(joueur: CharacterBody3D, delta: float) -> void:
	if not _poussees.has(joueur):
		return
	var pas := minf(POUSSEE_MS * delta, _poussees[joueur])
	_poussees[joueur] -= pas
	joueur.move_and_collide(global_basis.z * pas)
	if _poussees[joueur] <= 0.0:
		_poussees.erase(joueur)


## Un pont droit, avec un trait de lumière de chaque côté pour voir le vide.
func _poser_un_sol(demi_largeur: float) -> void:
	var long := fin - debut + DEBORDE_M * 2.0
	var corps := Formes.corps_en_boite(Vector3(demi_largeur * 2.0, 0.8, long))
	corps.position = Vector3(0.0, -0.4, -(debut + fin) / 2.0)
	add_child(corps)
	var planche := Formes.boite(Vector3(demi_largeur * 2.0, 0.8, long), Formes.metal(0.13))
	planche.position.y = -0.02  # sous le sol des plateformes, qu'il recouvre un peu
	corps.add_child(planche)
	var lumiere := Formes.lumineuse(Formes.couleur("case"))
	for cote: float in [-1.0, 1.0]:
		var bord := Formes.boite(Vector3(0.12, 0.12, fin - debut), lumiere)
		bord.position = Vector3((demi_largeur - 0.06) * cote, 0.42, 0.0)
		corps.add_child(bord)
	# Des lignes en travers : on sent sa vitesse et la distance qui reste.
	var trait_sombre := Formes.lumineuse(Color(Formes.couleur("case"), 0.16))
	for i in range(1, int((fin - debut) / 4.0)):
		var ligne := Formes.boite(Vector3(demi_largeur * 2.0 - 0.4, 0.02, 0.1), trait_sombre)
		ligne.position = Vector3(0.0, 0.4, (fin - debut) / 2.0 - i * 4.0)
		corps.add_child(ligne)

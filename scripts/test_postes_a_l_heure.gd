extends SceneTree
## Test automatique : les postes vides ne sont plus regardés à chaque pas (bulle_ennemis.gd),
## et pourtant chaque ennemi apparaît, repart et revient au même pas qu'en les regardant tous.
## Une longue promenade au hasard, jouée des deux façons. Se lance avec :
##   godot --headless --fixed-fps 60 -s res://scripts/test_postes_a_l_heure.gd

const Postes := preload("res://scripts/bulle_ennemis.gd")
const Rayons := preload("res://scripts/bulle_monde.gd")
const PAS := 40000
const NOMBRE := 120
const DT := 1.0 / 60.0

var echecs := 0


# La vraie façon, avec des ennemis vides : ce qui apparaît et repart est noté.
class Nouvelle extends "res://scripts/bulle_ennemis.gd":
	var pas := 0
	var journal: Array[String] = []
	var regardes := 0

	func _ready() -> void:
		set_physics_process(false)

	func _creer(poste: Poste, _anime := true) -> void:
		poste.noeud = Node3D.new()
		poste.noeud.top_level = true  # le héros est ici la bulle elle-même, qui bouge
		add_child(poste.noeud)
		poste.noeud.global_position = poste.transforme.origin
		journal.append("%d + %s" % [pas, poste.nom])

	func _retirer(poste: Poste) -> void:
		poste.noeud.free()
		poste.noeud = null
		journal.append("%d - %s" % [pas, poste.nom])

	func _engage(noeud: Node3D) -> bool:
		return hash([pas / 200, roundi(noeud.global_position.x)]) % 4 == 0

	func _position(poste: Poste) -> Vector3:
		regardes += 1
		return super(poste)


# Comme avant : tous les postes, à chaque pas.
class Ancienne extends Nouvelle:
	func _mettre_a_jour(points: Array[Vector3], delta: float) -> void:
		var a_creer: Poste = null
		var plus_proche := INF
		for poste in _postes:
			var charge := is_instance_valid(poste.noeud)
			if not poste.vivant:
				if delta > 0.0:
					_attendre_le_retour(poste, delta, points[0])
				continue
			var distance := INF
			for point in points:
				distance = minf(distance, Rayons.distance_a_plat(_position(poste), point))
			if charge:
				if not Rayons.doit_charger(distance, true) and not _engage(poste.noeud):
					_retirer(poste)
			elif Rayons.doit_charger(distance, false) and distance < plus_proche:
				plus_proche = distance
				a_creer = poste
		if a_creer != null:
			_creer(a_creer, delta > 0.0)


func _initialize() -> void:
	_go()


func _verifier(condition: bool, texte: String) -> void:
	print("  [%s] %s" % ["OK" if condition else "ECHEC", texte])
	if not condition:
		echecs += 1


func _go() -> void:
	await process_frame
	var nouvelle := _promener(Nouvelle.new())
	var ancienne := _promener(Ancienne.new())
	var ecart := -1
	for i in maxi(nouvelle.journal.size(), ancienne.journal.size()):
		if i >= nouvelle.journal.size() or i >= ancienne.journal.size() or nouvelle.journal[i] != ancienne.journal[i]:
			ecart = i
			break
	_verifier(ancienne.journal.size() > 500, "la promenade fait apparaître et repartir du monde (%d fois)" % ancienne.journal.size())
	_verifier(ecart < 0, "chacun au même pas qu'avant" if ecart < 0 else "premier écart, n° %d : %s au lieu de %s" % [ecart,
		nouvelle.journal.slice(ecart, ecart + 2), ancienne.journal.slice(ecart, ecart + 2)])
	_verifier(nouvelle.regardes * 2 < ancienne.regardes, "et moins de la moitié des regards (%d au lieu de %d par pas)" % [
		nouvelle.regardes / PAS, ancienne.regardes / PAS])
	nouvelle.free()
	ancienne.free()
	print("TOUT EST OK" if echecs == 0 else "%d ECHEC(S)" % echecs)
	quit(mini(echecs, 1))


# Marche, arrêts et téléportations ; des ennemis bougent, meurent, sont effacés par un autre
# script ; la longue-vue regarde ailleurs ; tous sont remis à la force du héros.
func _promener(bulle: Nouvelle) -> Nouvelle:
	root.add_child(bulle)
	var hasard := RandomNumberGenerator.new()
	hasard.seed = 11
	for i in NOMBRE:
		var poste := Postes.Poste.new()
		poste.nom = "P%03d" % i
		poste.transforme = Transform3D(Basis.IDENTITY, Vector3(hasard.randf_range(-250.0, 250.0), 0.0, hasard.randf_range(-250.0, 250.0)))
		poste.parent = bulle
		bulle._postes.append(poste)
	var ici := Vector3.ZERO
	var allure := Vector3.ZERO
	for n in PAS:
		bulle.pas = n
		if n % 90 == 0:
			allure = Vector3.FORWARD.rotated(Vector3.UP, hasard.randf() * TAU) * [0.0, 5.0, 10.0, 20.0][hasard.randi() % 4]
		ici = (ici + allure * DT).clamp(Vector3(-260.0, 0.0, -260.0), Vector3(260.0, 0.0, 260.0))
		if n % 3000 == 2999:
			ici = Vector3(hasard.randf_range(-250.0, 250.0), 0.0, hasard.randf_range(-250.0, 250.0))
		var poste: Postes.Poste = bulle._postes[hasard.randi() % NOMBRE]
		var quoi := hasard.randi() % 100
		var bouge := Vector3(hasard.randf_range(-1.0, 1.0), 0.0, hasard.randf_range(-1.0, 1.0))
		if is_instance_valid(poste.noeud):
			if quoi < 60:
				poste.noeud.global_position += bouge
			elif quoi < 63 and poste.vivant:
				poste.vivant = false
				poste.retour_dans = 3.0 if quoi < 62 else -1.0
				poste.cadavre_dans = 1.0
			elif quoi == 63:
				poste.noeud.free()
		if n % 5000 == 4000:
			bulle.remettre_a_la_force()
		if n % 1700 == 1000:
			bulle._joueur = bulle
			bulle.global_position = ici
			bulle.montrer_autour(ici + Vector3(120.0, 0.0, 0.0))
		bulle._mettre_a_jour([ici], DT)
	return bulle

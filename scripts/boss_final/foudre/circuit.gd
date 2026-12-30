extends Node3D
## =============================================================================
## circuit.gd — Prendre une charge à un pylône, la poser sur une entrée
## =============================================================================
## Commun aux portes (porte.gd) et au grand assemblage (assemblage.gd). Tout se fait au
## contact, sans touche : le joueur passe près d'un pylône, puis marche sur une entrée.
##
## On voit ce qu'on a posé, et rien d'autre : le circuit ne répond que lorsque toutes les
## entrées sont pleines.
##   juste : il s'ouvre (signal reussie) ;
##   faux  : les entrées se vident, et une décharge s'annonce (signal ratee).
## Le choix est définitif une fois juste (voulu : le passage commence) : l'écran le dit à
## l'instant du choix, et une entrée qu'on veut encore changer le redit (aide.gd).
## Au journal : chaque charge posée, chaque choix jugé, chaque changement refusé.

signal reussie
## Le milieu des entrées : l'éclair va frapper là.
signal ratee(point: Vector3)

const Formes := preload("res://scripts/boss_final/foudre/formes.gd")
const Conduite := preload("res://scripts/boss_final/foudre/conduite.gd")
const Pylone := preload("res://scripts/boss_final/foudre/pylone.gd")
const Prise := preload("res://scripts/boss_final/foudre/prise.gd")
const Aide := preload("res://scripts/boss_final/commun/aide.gd")

var joueurs: Array = []
## joueur -> aimant, tenu par la plateforme.
var aimants := {}
## Vrai : les entrées ne prennent plus rien (porte ouverte, pas encore l'heure).
var fige := false
var ouverte := false
## Le nœud du combat, pour les aides (une fois par combat) ; sinon, ce circuit.
var combat: Node

var _refus := {}       # joueur -> entrée où un changement a été refusé
var _dernier: Node3D   # celui qui a posé la dernière charge

var pylones: Array[Node3D] = []
var prises: Array[Node3D] = []


## Ce que contiennent les entrées, de gauche à droite.
func charges() -> Array:
	return prises.map(func(prise: Node3D) -> int: return prise.valeur)


## Le pylône qui donne [param charge].
func pylone_de(charge: int) -> Node3D:
	for pylone in pylones:
		if pylone.charge == charge:
			return pylone
	return null


func _poser_un_pylone(charge: int, place: Vector3) -> void:
	var pylone := Pylone.new(charge)
	pylone.position = place
	add_child(pylone)
	pylones.append(pylone)


func _poser_une_prise(place: Vector3) -> void:
	var prise := Prise.new()
	prise.position = place
	add_child(prise)
	prise.changee.connect(_sur_changement)
	prises.append(prise)


func _physics_process(_delta: float) -> void:
	if fige:
		_refuser_les_changements()
		return
	for joueur: Node3D in joueurs:
		if not Conduite.vivant(joueur) or not aimants.has(joueur) or aimants[joueur].intouchable():
			continue
		for pylone in pylones:
			if pylone.touche(joueur) and aimants[joueur].prendre(pylone.charge):
				Formes.eclair(self, pylone.global_position + Vector3.UP * pylone.hauteur(), joueur.global_position + Vector3.UP)
		var charge: int = aimants[joueur].charge
		if charge == Formes.RIEN:
			continue
		for prise in prises:
			var avant: int = prise.valeur
			if prise.sous(joueur) and charge != avant:
				_noter("entrée %d : %s posé par %s (avant : %s)" % [prises.find(prise) + 1,
					_mot(charge), joueur.name, _mot(avant)])
				_dernier = joueur
			if prise.sous(joueur) and prise.poser(charge):
				# Elle a changé de place : il n'a plus rien.
				if aimants.has(joueur):
					aimants[joueur].prendre(Formes.RIEN)
				Formes.son(self, "pose", prise.global_position)
				break


# Ouvert, on ne revient plus sur son choix : celui qui marche sur une entrée avec une
# autre charge l'apprend, une fois par entrée.
func _refuser_les_changements() -> void:
	for joueur: Node3D in joueurs:
		if not Conduite.vivant(joueur) or not aimants.has(joueur):
			continue
		# Un pylône ne donne plus rien, une entrée ne prend plus rien.
		var charge: int = aimants[joueur].charge
		var la: Node3D = null
		var quoi := ""
		for pylone in pylones:
			if pylone.touche(joueur):
				la = pylone
				quoi = "pylône %s : il ne donne plus rien" % _mot(pylone.charge)
		for prise in prises:
			if prise.sous(joueur) and charge != Formes.RIEN and charge != prise.valeur:
				la = prise
				quoi = "entrée %d : %s au lieu de %s" % [prises.find(prise) + 1, _mot(charge), _mot(prise.valeur)]
		if la == null:
			_refus.erase(joueur)
			continue
		if _refus.get(joueur) == la:
			continue
		_refus[joueur] = la
		_noter("changement refusé, %s ; %s" % [quoi, "déjà ouvert, le choix est fait" if ouverte else "pas encore l'heure"])
		if ouverte:
			Aide.dire(_combat(), joueur, "foudre/choix_fait")


func _combat() -> Node:
	return combat if is_instance_valid(combat) else self


func _mot(charge: int) -> String:
	return "positif" if charge == Formes.UN else "négatif" if charge == Formes.ZERO else "rien"


## Le nom de ce circuit, au journal.
func nom_au_journal() -> String:
	return str(name)


func _noter(texte: String) -> void:
	var debug := get_node_or_null("/root/Debug")
	if debug != null:
		debug.noter("boss final", "%s : %s" % [nom_au_journal(), texte])


## À compléter : vrai si ces charges (0 ou 1), de gauche à droite, l'ouvrent.
func ouvre(_entrees: Array) -> bool:
	return false


## Le milieu des entrées, dans le monde.
func devant_les_entrees() -> Vector3:
	var total := Vector3.ZERO
	for prise in prises:
		total += prise.global_position
	return total / prises.size()


## À compléter : il montre les charges posées.
func _montrer() -> void:
	pass


## À compléter : ce qui se voit quand il s'ouvre.
func _s_ouvrir() -> void:
	pass


func _sur_changement() -> void:
	_montrer()
	if ouverte or charges().has(Formes.RIEN):
		return
	if ouvre(charges()):
		ouverte = true
		fige = true
		_noter("choix %s : juste, ouvert, il ne change plus" % [charges().map(_mot)])
		# À l'instant du choix, l'écran dit qu'il est fait.
		var vu := false
		for joueur: Node3D in joueurs:
			if Conduite.vivant(joueur):
				vu = Aide.montrer(joueur, Aide.phrase("foudre/ouverte")) != null or vu
		_noter("%s : « %s »" % ["montré à l'écran" if vu else "rien à l'écran (pas d'écran de messages)", Aide.phrase("foudre/ouverte")])
		Formes.son(self, "juste", global_position)
		_s_ouvrir()
		reussie.emit()
		return
	_noter("choix %s : faux, les entrées se vident" % [charges().map(_mot)])
	if is_instance_valid(_dernier):
		Aide.dire(_combat(), _dernier, "foudre/choix_faux")
	# On recommence aussitôt : seules les entrées sont vides, la place est à quitter.
	for prise in prises:
		prise.vider()
	_montrer()
	Formes.son(self, "faux", global_position)
	ratee.emit(devant_les_entrees())

extends Node
## =============================================================================
## siege_du_donjon.gd — Dans la cour, la foule frappe les murs du donjon
## =============================================================================
## Posé par vagues_chateau.gd. Un ennemi de la cour qui n'a personne à combattre reçoit une
## place au pied du mur le plus proche : le bout de sa route y va (marche_foule.gd, « viser »).
## Le héros l'attire comme avant, et sa place est rendue. À chaque coup, un bruit sourd et des
## éclats. Cela ne fait que se voir : ce que perd le château est compté par vagues_chateau.gd.
##
## Tant que Luthien n'est pas cachée, ils courent vers elle.
## Réglages : assauts.json, clé « siege ».

const Assaut := preload("res://scripts/assaut.gd")
const Eclats := preload("res://scripts/eclats_de_mur.gd")
const Navigation := preload("res://scripts/navigation_ennemis.gd")
const Calques := preload("res://scripts/calques.gd")
const RYTHME_S := 0.25
const RAYONS := 360       # autour du donjon, pour trouver ses murs
const PIED_M := 0.5       # le bas du mur, avec ses rebords
const ARME_M := 1.2       # là où une arme frappe
const ALLONGE_M := 1.8    # au-delà, elle ne touche pas le mur
const DERRIERE_M := 20.0  # il fait ce détour plutôt que de frapper derrière un autre
const VOISINS_M := 0.8    # un gros prend aussi les places à cette distance de son corps
const HORS_CARTE_M := 0.6 # plus loin de la carte des chemins, on ne tient pas debout

## Coups donnés dans un mur depuis le début.
var coups := 0
var eclats: Eclats

var _vagues: Node
var _assaut: Assaut
var _luthien: Node3D
var _fiche: Dictionary
var _navigation: Node
var _cherche := false
var _ou := PackedVector3Array()    # les places
var _mur := PackedVector3Array()   # ce qu'on frappe de là
var _rang := PackedInt32Array()
var _prise: Array[int] = []        # par qui, 0 : libre
var _places := {}                  # ennemi (numéro) -> ses places
var _frappeurs := {}               # ennemi (numéro) -> lui, arrivé devant un mur
var _instants := {}                # ennemi (numéro) -> où en était son geste
var _rythme := 0.0
var _silence := 0.0


static func poser(vagues: Node, assaut: Assaut, luthien: Node3D) -> void:
	if Assaut.reglages().get("siege", {}).get("actif", false):
		vagues.add_child((load("res://scripts/siege_du_donjon.gd") as GDScript).new(vagues, assaut, luthien))


func _init(vagues: Node, assaut: Assaut, luthien: Node3D) -> void:
	name = "SiegeDuDonjon"
	_vagues = vagues
	_assaut = assaut
	_luthien = luthien
	_fiche = Assaut.reglages()["siege"]


func _ready() -> void:
	eclats = Eclats.new()
	add_child(eclats)
	_navigation = Navigation.pour(self)


func a_une_place(ennemi: Node) -> bool:
	return _places.has(ennemi.get_instance_id())


func _physics_process(delta: float) -> void:
	if not _cherche and _navigation.est_prete():
		_cherche = true
		_chercher_les_places()
	_silence -= delta
	_rythme -= delta
	if _rythme <= 0.0:
		_rythme = RYTHME_S
		_ranger()
	_suivre_les_coups()


# --- Les places au pied des murs ----------------------------------------------------

# Des rayons vers le centre, du dehors. Devant la porte, le perron tient la foule trop loin du
# mur : personne n'y a de place, le héros entre et sort.
func _chercher_les_places() -> void:
	var centre := Vector3(_fiche["centre"][0], 0.0, _fiche["centre"][1])
	for i in RAYONS if int(_fiche["rangs"]) > 0 else 0:
		var cote := Vector3.LEFT.rotated(Vector3.UP, TAU * i / RAYONS)
		var pied := _rayon(centre + cote * float(_fiche["loin_m"]) + Vector3.UP * PIED_M, centre + Vector3.UP * PIED_M)
		if pied.is_empty():
			continue
		var dehors: Vector3 = pied["normal"]
		dehors.y = 0.0
		if dehors.length() < 0.5:
			continue
		dehors = dehors.normalized()
		var ou: Vector3 = pied["position"] + dehors * float(_fiche["devant_m"])
		var arme := ou + Vector3.UP * (ARME_M - PIED_M)
		var mur := _rayon(arme, arme - dehors * ALLONGE_M)
		if mur.is_empty():
			continue
		for rang in int(_fiche["rangs"]):
			_ajouter(ou + dehors * rang * float(_fiche["entre_rangs_m"]), mur["position"], rang)


func _ajouter(ou: Vector3, mur: Vector3, rang: int) -> void:
	var sol: Vector3 = _navigation.au_plus_pres(ou)
	if Vector2(sol.x - ou.x, sol.z - ou.z).length() > HORS_CARTE_M or absf(sol.y - ou.y) > 1.0:
		return
	ou.y = sol.y
	for i in _ou.size():
		if _rang[i] == rang and _ou[i].distance_to(ou) < float(_fiche["entre_voisins_m"]):
			return
	_ou.append(ou)
	_mur.append(mur)
	_rang.append(rang)
	_prise.append(0)


func _rayon(de: Vector3, vers: Vector3) -> Dictionary:
	var rayon := PhysicsRayQueryParameters3D.create(de, vers, Calques.DECOR)
	var heros := get_tree().get_first_node_in_group("joueur") as CollisionObject3D
	if heros != null:
		rayon.exclude = [heros.get_rid()]
	return get_viewport().find_world_3d().direct_space_state.intersect_ray(rayon)


# Qui est là, qui n'y est plus, qui arrive.
func _ranger() -> void:
	var disponibles := {}
	for ennemi: Node3D in _vagues.ennemis_vivants():
		if ennemi.est_vivant() and not ennemi.marche.chasseur and ennemi.marche.dedans() and not ennemi.marche.en_poursuite():
			disponibles[ennemi.get_instance_id()] = ennemi
	for numero: int in _places.keys():
		if not disponibles.has(numero):
			for i: int in _places[numero]:
				_prise[i] = 0
			_places.erase(numero)
	_frappeurs.clear()
	var cachee := _luthien == null or _assaut.atteinte
	for numero: int in disponibles:
		var ennemi: Node3D = disponibles[numero]
		if cachee and not _places.has(numero):
			_placer(numero, ennemi)
		if ennemi.marche.arrive():
			_frappeurs[numero] = ennemi
	for numero: int in _instants.keys():
		if not _frappeurs.has(numero):
			_instants.erase(numero)


func _placer(numero: int, ennemi: Node3D) -> void:
	var ici := ennemi.global_position
	var choisie := -1
	var meilleur := INF
	for i in _ou.size():
		if _prise[i] != 0:
			continue
		var prix := ici.distance_to(_ou[i]) + _rang[i] * DERRIERE_M
		if prix < meilleur:
			meilleur = prix
			choisie = i
	if choisie < 0:
		return
	var siennes := [choisie]
	if ennemi.rayon_corps > 0.0:
		for i in _ou.size():
			if _prise[i] == 0 and i != choisie and _ou[i].distance_to(_ou[choisie]) < ennemi.rayon_corps + VOISINS_M:
				siennes.append(i)
	for i: int in siennes:
		_prise[i] = numero
	_places[numero] = siennes
	ennemi.marche.viser(_ou[choisie], _mur[choisie])


# --- Les coups ----------------------------------------------------------------------

# L'arme touche quand le geste passe l'instant de l'impact.
func _suivre_les_coups() -> void:
	for numero: int in _frappeurs:
		var ennemi: Node3D = _frappeurs[numero] if is_instance_valid(_frappeurs[numero]) else null
		if ennemi == null:
			continue
		var instant := _instant(ennemi)
		var avant: float = _instants.get(numero, -1.0)
		_instants[numero] = instant
		if avant >= 0.0 and avant < ennemi.delai_impact and instant >= ennemi.delai_impact:
			_frapper(ennemi)


func _instant(ennemi: Node3D) -> float:
	var lecteur: AnimationPlayer = ennemi.lecteur
	if not ennemi.est_vivant() or not lecteur.is_playing() or not lecteur.current_animation.ends_with(ennemi.anim_attaque):
		return -1.0
	return lecteur.current_animation_position


func _frapper(ennemi: Node3D) -> void:
	var vers: Vector3 = ennemi.marche.regard()
	vers.y = 0.0
	var gros: bool = ennemi.rayon_corps > 0.0
	var arme := ennemi.global_position + Vector3.UP * randf_range(0.9, 1.5) * (1.6 if gros else 1.0)
	var mur := _rayon(arme, arme + vers.normalized() * (ALLONGE_M + ennemi.rayon_corps))
	if mur.is_empty():
		return
	coups += 1
	eclats.jaillir(mur["position"], -vers.normalized(), gros)
	if _silence <= 0.0:
		_silence = float(_fiche["entre_sons_s"])
		get_node("/root/Sons").jouer("mur_frappe", mur["position"])

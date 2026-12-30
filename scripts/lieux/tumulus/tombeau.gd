extends Node3D
## =============================================================================
## tombeau.gd — Un tombeau de pierre : la couronne s'y pose, un garde y dort
## =============================================================================
## La couronne posée dessus attire le coup du roi : il l'écrase, et son garde tombe avec lui.
## Tant qu'il tient, son garde se relève (tumulus.gd dit quand) ; garde debout, le roi
## l'épargne. Ouvert, une lueur froide en sort.

const ZoneACliquer := preload("res://scripts/zone_a_cliquer.gd")
const Porteur := preload("res://scripts/lieux/porteur.gd")
const Apparition := preload("res://scripts/apparition.gd")
const CoupDeGarde := preload("res://scripts/lieux/coup_de_garde.gd")
const LueurDAnnonce := preload("res://scripts/lieux/lueur_d_annonce.gd")
const CUVE := Vector3(1.05, 0.78, 2.3)
const DALLE := Vector3(1.2, 0.2, 2.45)
const SORTIE_S := 1.6

enum Etat { FERME, CASSE, OUVERT }

var etat := Etat.FERME

var _butte: Node3D
var _corps := StaticBody3D.new()
var _dalle: Node3D            # deux moitiés
var _cuve: MeshInstance3D
var _lueur := OmniLight3D.new()
var _mouvement: Tween
var _garde: CharacterBody3D
var _repos := 0.0             # secondes avant que son garde puisse se relever


func monter(butte: Node3D) -> void:
	_butte = butte
	add_to_group(Porteur.SUPPORTS)
	_cuve = butte.pierre(CUVE)
	add_child(_cuve)
	_lueur.light_color = Color("6fb4ff")
	_lueur.omni_range = 3.2
	_lueur.position.y = CUVE.y + 0.4
	add_child(_lueur)
	var forme := CollisionShape3D.new()
	var boite := BoxShape3D.new()
	boite.size = CUVE + Vector3.UP * DALLE.y
	forme.shape = boite
	forme.position.y = boite.size.y / 2.0
	_corps.add_child(forme)
	add_child(_corps)
	ZoneACliquer.poser(self, Vector3(1.5, 1.3, 2.7), 3.4, _ce_qu_on_lit, _au_clic)
	refermer()


func refermer() -> void:
	etat = Etat.FERME
	if _mouvement != null:
		_mouvement.kill()
	if _dalle != null:
		_dalle.queue_free()
	_garde = null
	_repos = 0.0
	_lueur.visible = false
	_cuve.transform = Transform3D(Basis.IDENTITY, Vector3.UP * CUVE.y / 2.0)
	_dalle = Node3D.new()
	add_child(_dalle)
	for cote: float in [-1.0, 1.0]:
		var moitie: MeshInstance3D = _butte.pierre(Vector3(DALLE.x, DALLE.y, DALLE.z / 2.0))
		moitie.position = Vector3(0.0, CUVE.y + DALLE.y / 2.0, cote * DALLE.z / 4.0)
		_dalle.add_child(moitie)


# --- La couronne dessus (porteur.gd) -------------------------------------------------------

func accepte(objet: Node3D) -> bool:
	return tient() and objet.sorte == "couronne"


## Vrai tant que le roi ne l'a pas écrasé.
func tient() -> bool:
	return etat != Etat.CASSE


func place() -> Vector3:
	return to_global(Vector3.UP * (CUVE.y + (DALLE.y if etat == Etat.FERME else 0.0)))


func recevoir(objet: Node3D) -> void:
	objet.porteur.poser(place())


func _ce_qu_on_lit() -> String:
	var heros := get_tree().get_first_node_in_group("joueur") as Node3D
	var objet: Node3D = Porteur.de(heros).porte() if heros != null else null
	return "poser %s" % objet.fiche["nom"] if objet != null and accepte(objet) else ""


func _au_clic() -> bool:
	recevoir(Porteur.de(get_tree().get_first_node_in_group("joueur")).porte())
	return true


# --- Ce qui lui arrive ---------------------------------------------------------------------

## Le coup du roi : la dalle se brise, la cuve s'affaisse, son garde ne se relèvera plus.
func casser() -> void:
	if _mouvement != null:
		_mouvement.kill()
	etat = Etat.CASSE
	_lueur.visible = false
	_mouvement = create_tween().set_parallel()
	_mouvement.tween_property(_cuve, "rotation:z", 0.16, 0.18)
	_mouvement.tween_property(_cuve, "position:y", CUVE.y / 2.0 - 0.2, 0.18).set_ease(Tween.EASE_IN)
	for i in _dalle.get_child_count():
		var moitie: Node3D = _dalle.get_child(i)
		var cote := -1.0 if i == 0 else 1.0
		_mouvement.tween_property(moitie, "position:y", CUVE.y * 0.55, 0.18).set_ease(Tween.EASE_IN)
		_mouvement.tween_property(moitie, "rotation:x", cote * 0.55, 0.18)


func garde_debout() -> bool:
	return is_instance_valid(_garde) and _garde.est_vivant()


## Vrai si son garde est couché, reposé, et que rien ne l'empêche de se lever.
func peut_lever() -> bool:
	return tient() and not garde_debout() and _repos <= 0.0


func attendre(delta: float) -> void:
	_repos = maxf(_repos - delta, 0.0)


## La dalle glisse de côté ; elle ne se referme plus.
func ouvrir() -> void:
	if etat != Etat.FERME:
		return
	etat = Etat.OUVERT
	get_node("/root/Sons").jouer("rocher_casse", global_position)
	_lueur.visible = true
	_lueur.light_energy = 0.0
	_mouvement = create_tween().set_parallel()
	_mouvement.tween_property(_lueur, "light_energy", 0.7, SORTIE_S)
	_mouvement.tween_property(_dalle, "position", Vector3(-1.0, -0.12, 0.25), SORTIE_S * 0.6)
	_mouvement.tween_property(_dalle, "rotation:z", 0.45, SORTIE_S * 0.6)


## Son garde se dresse à côté. [param ou] : où le mettre dans la scène. [param repos_s] :
## ce qu'il lui faudra, une fois tombé, avant de se relever. Rend son coup annoncé.
func lever(id_pnj: String, ou: Node, repos_s: float, coup: Dictionary, lieu: Node3D) -> Node:
	ouvrir()
	var garde := Apparition.creer(id_pnj)
	_garde = garde
	ou.add_child(garde)
	garde.deplacer_poste(to_global(Vector3(1.35, 0.0, 0.0)))
	garde.add_to_group("gardes_du_tumulus")
	garde.distance_abandon = 0.0
	garde.reapparition = 0.0
	garde.set_physics_process(false)
	garde.modele_racine.position.y = -2.0
	LueurDAnnonce.epargner(garde.modele_racine)
	garde.mort.connect(func() -> void: _repos = repos_s)
	var sort_de_terre := garde.create_tween()
	sort_de_terre.tween_property(garde.modele_racine, "position:y", 0.0, SORTIE_S).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	sort_de_terre.tween_callback(func() -> void:
		if garde.est_vivant():
			garde.set_physics_process(true)
			garde.rejoindre(30.0))
	var le_sien := CoupDeGarde.new()
	le_sien.preparer(garde, coup, lieu)
	return le_sien

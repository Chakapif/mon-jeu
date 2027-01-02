extends "res://scripts/histoire/en_chemin.gd"
## =============================================================================
## arche_de_gnipa.gd — Quête 8 : Garm mort, une arche froide devant la porte des ruines, vers Gnipa
## =============================================================================
## Une chose prise en chemin (en_chemin.gd) : elle ne retient jamais l'histoire. Passée, l'étape
## est faite à l'arrivée dans Gnipa (sa « trace », « [monde] arrivé dans « gnipa » ») ; laissée
## (« laisse_apres_s » près des ruines), l'arche s'éteint et la nuit des ombres vient.
## Le retour est le portail de tous les mondes (passage_monde.gd) : il ramène devant l'arche.
## Sous « arche » dans la fiche : « place » [x, y, z] dans le repère des ruines, « tour_deg »,
## « couleur », « voit » (ce qu'on devine au travers : une image du Néant, lieu_<voit>.jpg), « monde » (mondes.json).
## Tout ce qu'elle fait est au journal de partie, catégorie « histoire ».

const Ruines := preload("res://scripts/histoire/acte2a/ruines_sous_la_neige.gd")
const Recit := preload("res://scripts/histoire/recit.gd")
const Passage := preload("res://scripts/boss_final/ossature/passage.gd")
const NOM := "ArcheDeGnipa"
const PRETE_M := 2.0  # m : revenu dedans, il faut en sortir avant qu'elle reprenne ; elle prend à 1,6 m au plus

var _arche: Node3D
var _arche_prete := false


func _poser(carte: Node) -> void:
	var reglages: Dictionary = Recit.quete(id_quete).get("ruines", {})
	if not carte is Node3D or reglages.is_empty():
		return
	var ruines := Ruines.poser(carte as Node3D, reglages) as Ruines
	var a: Dictionary = etape.get("arche", {})
	var place := vecteur(a.get("place", [0, 0, 12]))
	var ancienne := ruines.get_node_or_null(NOM)
	if ancienne != null:
		ancienne.name = NOM + "Retiree"
		ancienne.queue_free()
	_arche = Passage.new()
	_arche.name = NOM
	_arche.couleur = Color(str(a.get("couleur", "9fd4ff")))
	_arche.lieu = str(a.get("voit", "eau"))
	ruines.add_child(_arche)
	_arche.position = Vector3(place.x, ruines.au_sol(Vector2(place.x, place.z)), place.z)
	_arche.rotation.y = deg_to_rad(float(a.get("tour_deg", 0.0)))
	_arche.ouvrir()
	_arche.traverse.connect(_sur_l_arche)
	# Garm vient de tomber : le héros est encore dans sa cour, et le retour le pose dans cette arche.
	_arche_prete = sur_la_carte() and distance_a(_arche.global_position) > PRETE_M
	noter("l'arche froide des ruines est ouverte, vers « %s »" % _monde())


func _vivre(delta: float) -> void:
	if not _arche_prete and _arche != null and is_instance_valid(_arche) and distance_a(_arche.global_position) > PRETE_M:
		_arche_prete = true
	super(delta)


func _monde() -> String:
	return str(etape.get("arche", {}).get("monde", "gnipa"))


func _sur_l_arche(qui: Node3D) -> void:
	if not _arche_prete or not a_son_tour() or not qui is CharacterBody3D:
		return
	_arche_prete = false
	var parti: bool = PassageMonde.de(qui).partir(qui as CharacterBody3D, _monde())
	noter("le héros passe l'arche froide vers « %s » : %s" % [_monde(), "parti" if parti else "refusé (raison au journal)"])


func _a_la_fin() -> void:
	_eteindre()


# L'histoire peut retirer ce nœud sans attendre (carte rouverte) : l'arche part avec lui.
func _exit_tree() -> void:
	_eteindre()


func _eteindre() -> void:
	if _arche != null and is_instance_valid(_arche) and _arche.is_inside_tree():
		_arche.fermer()
		_arche.queue_free()
		noter("l'arche froide des ruines s'éteint")
	_arche = null

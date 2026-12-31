extends "res://scripts/histoire/en_chemin.gd"
## =============================================================================
## breche.gd — Quête 12 : le mur que Morvan a fendu en partant
## =============================================================================
## Étape « breche » de 12_le_visiteur.json. Les murs et leur réparation sont ceux du château
## (chateau_cassable.gd, a_reparer.gd). Un pan déjà cassé par le siège : c'est celui-là. Aucun :
## celui de la fiche (« mur », « moitie », « coups ») se fend.
## Pas assez de pierre : le repère est sur le rocher à casser le plus proche. Assez : sur le mur, et
## l'objectif le dit (« consignes », « mur »).

const Arbres := preload("res://scripts/arbres.gd")
const CHERCHE_S := 4.0

var _cherche_dans := 0.0
var _rochers: Array = []  # ceux de la carte, cherchés une fois : elle est grande


func _suivre() -> void:
	var chateau := get_tree().get_first_node_in_group("chateau_cassable")
	if chateau == null:
		return
	var places := _a_refermer(chateau)
	if places.is_empty():
		_fendre(chateau)
		return
	places.sort_custom(func(a: Node, b: Node) -> bool: return int(a.quoi["combien"].call()) < int(b.quoi["combien"].call()))
	if combien(str(places[0].quoi["objet"])) >= int(places[0].quoi["combien"].call()):
		consigne("mur")
		montrer(places[0].global_position)
		return
	consigne("pierre")
	_cherche_dans -= VEILLE_S
	if _cherche_dans <= 0.0:
		_cherche_dans = CHERCHE_S
		var rocher := _rocher()
		if rocher != null:
			montrer(rocher.global_position)


# Les pans de mur à réparer (a_reparer.gd).
func _a_refermer(chateau: Node) -> Array:
	var places: Array = []
	for mur: Node in chateau.murs.values():
		places.append_array(mur.find_children("*", "Area3D", true, false).filter(func(n: Node) -> bool:
			return n.has_method("raison_du_refus") and int(n.quoi["combien"].call()) > 0))
	return places


func _rocher() -> Node3D:
	var choisi: Node3D = null
	if _rochers.is_empty():
		_rochers = get_tree().current_scene.find_children(Arbres.ROCHER + "*", "StaticBody3D", true, false)
	for rocher: Variant in _rochers:
		if is_instance_valid(rocher) and Arbres.est_debout(rocher) and Arbres.est_dessine(rocher) \
				and (choisi == null or distance_a(rocher.global_position) < distance_a(choisi.global_position)):
			choisi = rocher
	return choisi


func _fendre(chateau: Node) -> void:
	var mur: Node = chateau.murs.get(str(etape["mur"]))
	if mur == null:
		return
	mur.encaisser(int(etape.get("coups", 2)), mur.milieu(int(etape.get("moitie", 1))), Vector3.BACK)
	noter("le mur : %s se fend tout seul" % etape["mur"])

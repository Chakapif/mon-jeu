extends "res://scripts/meteorite.gd"
## =============================================================================
## meteore_du_heros.gd — Un météore de la pluie du magicien (ultimes_talents.gd)
## =============================================================================
## La même annonce au sol, la même chute et le même cratère que les météorites de la
## carte (meteorite.gd, meteorite_vue.gd), avec deux différences : il ne blesse que les
## ennemis, et il leur fait les dégâts du sort, pas une part de leur vie : contre un
## boss, une part de vie serait énorme. Un corps énorme serait sous tous les météores à la
## fois : au-delà de « max_par_ennemi », les suivants ne lui font plus rien.

signal coup_porte(cible: Node3D, degats: int)

const Controles := preload("res://scripts/controles_ennemi.gd")
const Projectile := preload("res://scripts/projectile.gd")
const EffetsSorts := preload("res://scripts/effets_sorts.gd")
const VUE_REELLE := "res://scripts/sorts_heros/meteore_vue.gd"  # là où beaux_sorts.gd est en place

## La capacité, telle que le héros l'a lancée, et ses dégâts.
var fiche := {}
var force := 0.0
## Quelle part de « force » prend cet ennemi (ultimes_talents.gd).
var part_de := Callable()
## Combien chaque ennemi en a déjà pris (identifiant -> nombre) : partagé par la pluie.
var pris := {}
## Le bruit de son choc.
var son := "boule_de_feu_impact"
## Qui il peut toucher ; sans elle, tous les ennemis.
var cibles := Callable()
## Ambre, pas le rouge des dangers (lu par meteorite_vue.gd).
var teinte := Color(0.96, 0.70, 0.36, 0.4)


func _init() -> void:
	name = "MeteoreDuHeros"
	top_level = true
	add_to_group("projectiles_joueur")  # sa mort les efface


func _ready() -> void:
	reglages = Catalogue.reglages_meteorites().merged({"annonce_s": fiche["annonce_s"],
		"rayon_m": fiche["rayon_explosion"], "cratere_s": fiche["cratere_s"]}, true)
	add_child(_vue().new())
	# Pas une menace : rien ne doit croire que cette zone vise le héros.
	for marque in find_children("*", "MeshInstance3D", true, false):
		if marque.is_in_group("annonce_sol"):
			marque.remove_from_group("annonce_sol")


func _vue() -> GDScript:
	return load(VUE_REELLE) if EffetsSorts.beaux_sorts(self) != null else Vue


func _frapper() -> void:
	# Avant les blessures : leurs bruits prendraient toute la place (« sons_par_image »).
	var sons := get_node_or_null("/root/Sons")
	if sons != null:
		sons.jouer(son, global_position)
	get_node("/root/Debug").annoncer_coup(fiche["id"], fiche.get("lancer", {}))
	var touches: Array = []
	for cible: Node3D in cibles.call() if cibles.is_valid() else get_tree().get_nodes_in_group("ennemis"):
		var ecart := Explosion.distance_au_corps(global_position + Vector3.UP, cible)
		var deja: int = pris.get(cible.get_instance_id(), 0)
		if ecart > float(reglages["rayon_m"]) or deja >= int(fiche["max_par_ennemi"]) or not _a_decouvert(cible):
			continue
		pris[cible.get_instance_id()] = deja + 1
		var part: float = part_de.call(cible) if part_de.is_valid() else 1.0
		var donnes := Explosion.blesser(cible, roundi(force * part))
		touches.append([cible, donnes, ecart])
		Controles.appliquer(cible, fiche, _fuite(cible))
		coup_porte.emit(cible, donnes)
	Projectile.journaliser(get_tree(), fiche["id"], null, touches)
	tombee.emit(touches)

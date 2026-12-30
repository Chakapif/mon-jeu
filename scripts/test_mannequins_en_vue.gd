extends SceneTree
## =============================================================================
## test_mannequins_en_vue.gd — Les mannequins de Roland se visent et se touchent de partout
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_mannequins_en_vue.gd
## Carte d'essai, cour du château. Le bloc invisible à leur pied ne sert qu'aux chemins des
## ennemis (Calques.CHEMINS) : ni la vue, ni les flèches, ni les sorts ne le lisent. De cinq
## côtés, à l'arc puis au bâton : pas de « Pas de vue », et le coup touche. Le bloc de
## Mélusine est sur la même couche.

const Cartes := preload("res://scripts/cartes.gd")
const Calques := preload("res://scripts/calques.gd")
const Navigation := preload("res://scripts/navigation_ennemis.gd")
const COTES := 5
const LOIN_M := 7.0

var _echecs := 0
var _recus := {}


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	root.get_node("Sauvegarde").actif = false
	var chemin: String = Cartes.CARTES["essai"]["scene"]
	change_scene_to_file(chemin)
	for i in 900:
		await process_frame
		if current_scene != null and current_scene.scene_file_path == chemin and current_scene.is_node_ready():
			break
	await _images(30)
	var donnees := root.get_node("Joueur")
	donnees.personnage.immortel = true
	donnees.coup_donne.connect(func(cible: Node3D, _sort: String, voulu: int, _pris: int, _evite: String, _critique: bool) -> void:
		_recus[cible] = _recus.get(cible, 0) + (1 if voulu > 0 else 0))
	var heros: CharacterBody3D = current_scene.get_node("Player")
	var combat: Node = heros.get_node("CombatJoueur")
	var automatique := combat.get_node_or_null("CoupAutomatique")
	if automatique != null:
		automatique.free()

	for bloc: String in ["Essais/MaitreDArmes/PassageGauche", "Essais/MaitreDArmes/PassageDroit"]:
		var corps: CollisionObject3D = current_scene.get_node(bloc)
		_verifier(corps.collision_layer == Calques.CHEMINS, "%s : sur la couche des chemins seulement (%d)" % [bloc.get_file(), corps.collision_layer])
	for corps: Node in current_scene.find_children("PassageFerme", "StaticBody3D", true, false):
		_verifier(corps.collision_layer == Calques.CHEMINS, "%s (Mélusine) : sur la couche des chemins seulement" % corps.name)

	var navigation: Node = Navigation.pour(current_scene)
	for i in 600:
		if navigation.est_prete():
			break
		await _images(10)
	for cote: String in ["MannequinGauche", "MannequinDroit"]:
		var m: Node3D = current_scene.get_node("Essais/MaitreDArmes/" + cote)
		var trajet: PackedVector3Array = navigation.chemin(m.global_position + Vector3(-3, 0, 0.2), m.global_position + Vector3(3, 0, -0.2))
		var au_plus_pres := INF
		for k in trajet.size() - 1:
			var p := Geometry3D.get_closest_point_to_segment(m.global_position, trajet[k], trajet[k + 1])
			au_plus_pres = minf(au_plus_pres, Vector2(p.x - m.global_position.x, p.z - m.global_position.z).length())
		_verifier(trajet.size() >= 2 and au_plus_pres >= 0.4, "%s : les chemins des ennemis le contournent (au plus près %.2f m)" % [cote, au_plus_pres])

	for arme: Array in [["arc", "coup_rapide"], ["baton", "boule_de_feu"]]:
		print("\n-- %s : %s --" % arme)
		donnees.inventaire.ajouter(arme[0])
		donnees.equiper("arme", arme[0])
		await _images(5)
		for cote: String in ["MannequinGauche", "MannequinDroit"]:
			var mannequin: Node3D = current_scene.get_node("Essais/MaitreDArmes/" + cote)
			var vus := 0
			var touches := 0
			var essais := 0
			for i in COTES * 3:
				if vus >= COTES:
					break
				var angle := TAU * i / float(COTES * 3)
				var ou := mannequin.global_position + Vector3(sin(angle), 0.0, cos(angle)) * LOIN_M
				if not _libre(heros, ou, mannequin):
					continue  # un mur, un étal, Roland : ce côté ne compte pas
				essais += 1
				heros.global_position = ou + Vector3.UP * 0.1
				heros.velocity = Vector3.ZERO
				heros.cap = atan2(mannequin.global_position.x - ou.x, mannequin.global_position.z - ou.z)
				await _images(4)
				heros.get_node("Ciblage").choisir(mannequin)
				var capacite: Dictionary = donnees.capacite(arme[1]) if arme[1] == "coup_rapide" else Catalogue.obtenir_capacite(arme[1])
				var refus: String = combat._refus_de_visee(mannequin, capacite)
				if refus == "":
					vus += 1
				else:
					print("  côté %d : %s" % [i, refus])
				combat._recharges.clear()
				combat._occupe = 0.0
				donnees.personnage.restaurer_tout()
				var avant: int = _recus.get(mannequin, 0)
				combat.lancer(arme[1])
				for j in 150:
					if _recus.get(mannequin, 0) > avant:
						break
					await physics_frame
				if _recus.get(mannequin, 0) > avant:
					touches += 1
				await _images(20)
			_verifier(vus >= COTES, "%s, %s : en vue de %d côtés sur %d essayés" % [cote, arme[0], vus, essais])
			_verifier(touches >= COTES, "%s, %s : touché de %d côtés" % [cote, arme[0], touches])
	print("\n=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


# Rien entre ce point et le mannequin, sauf son propre bloc : un mur ou un étal ne compte pas.
func _libre(heros: CharacterBody3D, ou: Vector3, mannequin: Node3D) -> bool:
	var espace := heros.get_world_3d().direct_space_state
	var sol := espace.intersect_ray(PhysicsRayQueryParameters3D.create(ou + Vector3.UP * 3.0, ou + Vector3.DOWN * 3.0, Calques.DECOR, [heros.get_rid()]))
	if sol.is_empty() or absf(sol["position"].y - mannequin.global_position.y) > 0.5:
		return false
	var rayon := PhysicsRayQueryParameters3D.create(ou + Vector3.UP * 1.2, mannequin.global_position + Vector3.UP * 1.2,
		Calques.OBSTACLES | Calques.PERSONNAGES, [heros.get_rid()])
	var touche := espace.intersect_ray(rayon)
	return touche.is_empty() or touche["collider"] == mannequin


func _images(n: int) -> void:
	for i in n:
		await physics_frame


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	if not condition:
		_echecs += 1

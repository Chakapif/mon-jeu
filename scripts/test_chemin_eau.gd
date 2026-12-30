extends SceneTree
## =============================================================================
## test_chemin_eau.gd — Les ennemis à pied contournent le lac quand c'est plus rapide
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_chemin_eau.gd
## L'eau profonde coûte plus cher au calcul des chemins, d'après la vitesse qu'un ennemi y
## garde (nage.json). Sur la carte d'essai : l'eau est à sa place, le tour est pris quand il
## est plus rapide, personne ne reste au bord, et le héros dans le lac reste atteint.

const Cartes := preload("res://scripts/cartes.gd")
const Nage := preload("res://scripts/nage.gd")
const EauDesChemins := preload("res://scripts/eau_des_chemins.gd")
const Navigation := preload("res://scripts/navigation_ennemis.gd")
const LAC := Vector3(98.0, -3.0, -108.0)
const DIRECTIONS := 12
const COURSE_S := 30.0
const PAS := 0.5

var _echecs := 0
var _scene: Node3D
var _joueur: CharacterBody3D
var _navigation: Node


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	print(("[OK]    " if condition else "[ECHEC] ") + texte)
	if not condition:
		_echecs += 1


func _lancer() -> void:
	print("=== L'eau dans les chemins ===")
	_la_coupe()
	for carte: String in ["jeu", "jeanzantest"]:
		Catalogue.choisir_reglages(Cartes.CARTES[carte]["reglages"])
		_verifier(Nage.cout_pour_un_ennemi() == 1.0, "carte « %s » : l'eau ne coûte rien de plus" % carte)
	await _ouvrir()
	var part: float = JSON.parse_string(FileAccess.get_file_as_string("res://scripts/bdd/data/nage.json"))["ennemis_part_vitesse"]
	_verifier(is_equal_approx(Nage.cout_pour_un_ennemi() * part, 1.0), "carte d'essai : un mètre d'eau en vaut %.1f" % Nage.cout_pour_un_ennemi())
	_verifier(_navigation._region_eau.is_valid()
		and is_equal_approx(NavigationServer3D.region_get_travel_cost(_navigation._region_eau), Nage.cout_pour_un_ennemi()),
		"la région de l'eau a ce coût")
	_a_sa_place()
	var rives := _rives()
	_verifier(rives.size() >= 6, "%d rives trouvées autour du lac" % rives.size())
	await _le_plus_rapide(rives)
	await _rejoindre_le_heros(rives)
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


# Une pente de 4 m sur 4, coupée au milieu : rien ne manque, et la rive est commune.
func _la_coupe() -> void:
	var carte := NavigationMesh.new()
	carte.set_vertices(PackedVector3Array([Vector3(0, 0, 0), Vector3(4, 0, 0), Vector3(4, -2, 4), Vector3(0, -2, 4)]))
	carte.add_polygon(PackedInt32Array([0, 1, 2]))
	carte.add_polygon(PackedInt32Array([0, 2, 3]))
	var parts := EauDesChemins.separer(carte, -1.0, func(_point: Vector3) -> bool: return true)
	_verifier(is_equal_approx(_surface(parts["terre"]), 8.0) and is_equal_approx(_surface(parts["eau"]), 8.0),
		"la coupe : %.1f m² au sec et %.1f m² dans l'eau, 8 et 8 attendus" % [_surface(parts["terre"]), _surface(parts["eau"])])
	_verifier(parts["rive"].size() == 3, "trois sommets sur la rive : %d" % parts["rive"].size())
	parts = EauDesChemins.separer(carte, -1.0, func(_point: Vector3) -> bool: return false)
	_verifier(is_equal_approx(_surface(parts["terre"]), 16.0) and parts["eau"].get_polygon_count() == 0,
		"plus bas que le lac mais sans eau au-dessus : tout reste à la terre")


func _surface(carte: NavigationMesh) -> float:
	var total := 0.0
	var sommets := carte.get_vertices()
	for i in carte.get_polygon_count():
		var polygone := carte.get_polygon(i)
		for k in range(1, polygone.size() - 1):
			var a := sommets[polygone[k]] - sommets[polygone[0]]
			var b := sommets[polygone[k + 1]] - sommets[polygone[0]]
			total += absf(a.x * b.z - a.z * b.x) / 2.0
	return total


func _ouvrir() -> void:
	_scene = load(Cartes.CARTES["essai"]["scene"]).instantiate()
	for nom: String in ["EvenementManche", "DragonVolant", "BossDragon", "BulleEnnemis", "Ennemis"]:
		var noeud := _scene.find_child(nom, true, false)
		if noeud != null:
			noeud.free()
	root.add_child(_scene)
	current_scene = _scene
	await _images(10)
	_joueur = _scene.get_node("Player")
	_joueur.set_physics_process(false)  # c'est le test qui le place
	root.get_node("Joueur").personnage.invulnerable = true
	_navigation = Navigation.pour(_scene)
	var images := 0
	while not (_navigation.est_prete() and _navigation.est_a_jour()) and images < 60 * 120:
		await physics_frame
		images += 1
	await _images(10)
	_verifier(_navigation.est_prete(), "la carte des chemins est prête")


## Mètres d'eau au-dessus du sol, 0 au sec.
func _profondeur(x: float, z: float) -> float:
	var eau := _scene.get_node("Terrain/Eau") as MeshInstance3D
	var sol: Variant = _sol(x, z)
	if sol == null:
		return 0.0
	var touche := eau.mesh.generate_triangle_mesh().intersect_ray(eau.to_local(Vector3(x, sol, z)), Vector3.UP)
	return 0.0 if touche.is_empty() else eau.to_global(touche["position"]).y - float(sol)


func _sol(x: float, z: float) -> Variant:
	return preload("res://scripts/place_de_combat.gd").terrain(_scene, Vector3(x, 12.0, z))


func _region_sous(point: Vector3) -> RID:
	return NavigationServer3D.map_get_closest_point_owner(_navigation._carte, point)


# Le vrai fond d'un côté, la région de l'autre, tous les deux mètres.
func _a_sa_place() -> void:
	var limite := Catalogue.reglage("nage_profondeur_m")
	var justes := 0
	var points := 0
	var ecarts := 0.0
	var pires := 0
	for i in range(-45, 46):
		for j in range(-45, 46):
			var x := LAC.x + i * 2.0
			var z := LAC.z + j * 2.0
			var profondeur := _profondeur(x, z)
			var sol: Variant = _sol(x, z)
			if sol == null or profondeur <= 0.0:
				continue
			var ici := Vector3(x, sol, z)
			var sur := NavigationServer3D.map_get_closest_point(_navigation._carte, ici)
			if Vector2(sur.x - x, sur.z - z).length() > 0.3:
				continue  # hors de la carte des chemins
			points += 1
			ecarts += sur.y - float(sol)
			var profond: bool = _region_sous(ici) == _navigation._region_eau
			justes += int(profond == (profondeur >= limite))
			pires += int(profond != (profondeur >= limite) and absf(profondeur - limite) > 0.6)
	print("        carte des chemins : %.2f m au-dessus du fond en moyenne, %d points loin de la limite mal rangés" % [
		ecarts / maxi(points, 1), pires])
	_verifier(points > 100 and justes >= points * 0.85, "eau profonde bien placée : %d points sur %d" % [justes, points])


# Depuis le milieu du lac, le premier endroit au sec dans chaque direction.
func _rives() -> Array[Vector3]:
	var rives: Array[Vector3] = []
	for k in DIRECTIONS:
		var vers := Vector3.RIGHT.rotated(Vector3.UP, TAU * k / DIRECTIONS)
		for pas in range(4, 120):
			var ici := LAC + vers * pas
			if _profondeur(ici.x, ici.z) > 0.0:
				continue
			ici += vers * 2.0
			var sol: Variant = _sol(ici.x, ici.z)
			if sol == null:
				break
			ici.y = sol
			var sur: Vector3 = _navigation.point_praticable(ici)
			if sur.distance_to(ici) < 1.5 and _navigation.mene_a(ici, LAC):
				rives.append(ici)
			break
	return rives


# Le temps de ce chemin en mètres de terre ferme : l'eau profonde y compte pour son coût.
func _duree(route: PackedVector3Array) -> Dictionary:
	var limite := Catalogue.reglage("nage_profondeur_m")
	var sec := 0.0
	var eau := 0.0
	for i in range(1, route.size()):
		var longueur := route[i - 1].distance_to(route[i])
		var morceaux := maxi(ceili(longueur / PAS), 1)
		for k in morceaux:
			var ici := route[i - 1].lerp(route[i], (k + 0.5) / morceaux)
			if _profondeur(ici.x, ici.z) >= limite:
				eau += longueur / morceaux
			else:
				sec += longueur / morceaux
	return {"sec": sec, "eau": eau, "total": sec + eau * Nage.cout_pour_un_ennemi()}


func _le_plus_rapide(rives: Array[Vector3]) -> void:
	var trajets: Array = []
	for i in rives.size():
		for j in range(i + 1, rives.size()):
			trajets.append([rives[i], rives[j]])
	var avec := trajets.map(func(t: Array) -> Dictionary: return _duree(_navigation.chemin(t[0], t[1])))
	NavigationServer3D.region_set_travel_cost(_navigation._region_eau, 1.0)
	await _images(20)
	var sans := trajets.map(func(t: Array) -> Dictionary: return _duree(_navigation.chemin(t[0], t[1])))
	NavigationServer3D.region_set_travel_cost(_navigation._region_eau, Nage.cout_pour_un_ennemi())
	await _images(20)
	var contournent := 0
	var plus_lents: Array[String] = []
	var gagne := 0.0
	for i in trajets.size():
		contournent += int(avec[i]["eau"] < sans[i]["eau"] - 5.0)
		gagne += sans[i]["total"] - avec[i]["total"]
		if avec[i]["total"] > sans[i]["total"] * 1.1 + 1.0:
			plus_lents.append("%s -> %s : %.0f contre %.0f" % [trajets[i][0].snappedf(1.0), trajets[i][1].snappedf(1.0),
				avec[i]["total"], sans[i]["total"]])
	_verifier(contournent > 0, "%d trajets sur %d nagent moins qu'avant, %.0f m de terre ferme gagnés en tout" % [
		contournent, trajets.size(), gagne])
	_verifier(plus_lents.size() <= trajets.size() / 10, "aucun trajet nettement plus lent, ou presque : %s" % [plus_lents])


# Le héros au milieu du lac, puis sur la rive d'en face : le squelette arrive à portée, sans
# rester sur place.
func _rejoindre_le_heros(rives: Array[Vector3]) -> void:
	for i in rives.size():
		await _courir(rives[i], LAC, "du bord %d au héros dans le lac" % i)
	for i in mini(rives.size() / 2, 4):
		await _courir(rives[i], rives[i + rives.size() / 2], "d'une rive à l'autre (%d)" % i)


func _courir(de: Vector3, a: Vector3, quoi: String) -> void:
	_joueur.global_position = a + Vector3.UP * 0.05
	_joueur.velocity = Vector3.ZERO
	var ennemi: CharacterBody3D = load("res://scenes/ennemi.tscn").instantiate()
	ennemi.id_pnj = "squelette_guerrier"
	ennemi.position = de + Vector3.UP * 0.3
	_scene.add_child(ennemi)
	await _images(20)
	ennemi.distance_abandon = 0.0
	ennemi.distance_detection = 1000.0
	ennemi._changer_etat(ennemi.Etat.POURSUITE)
	var ancre := ennemi.global_position
	var sur_place := 0
	var au_pire := 0
	var arrive := -1.0
	var renonce := false
	for image in roundi(COURSE_S * 60.0):
		await physics_frame
		if ennemi.etat == ennemi.Etat.ATTAQUE:
			arrive = image / 60.0
			break
		renonce = renonce or ennemi.etat == ennemi.Etat.RETOUR
		sur_place += 1
		if ennemi.global_position.distance_to(ancre) > 1.0:
			ancre = ennemi.global_position
			sur_place = 0
		au_pire = maxi(au_pire, sur_place)
	_verifier(arrive >= 0.0 and au_pire < 90 and not renonce, "%s : %s, %.1f s sur place au plus%s" % [quoi,
		"à portée en %.1f s" % arrive if arrive >= 0.0 else "jamais à portée, arrêté en %s" % ennemi.global_position.snappedf(0.1),
		au_pire / 60.0, ", a renoncé" if renonce else ""])
	ennemi.queue_free()
	await _images(2)


func _images(nombre: int) -> void:
	for i in nombre:
		await physics_frame

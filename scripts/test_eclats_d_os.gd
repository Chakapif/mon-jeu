extends SceneTree
## Test automatique : les éclats d'os (effets_os.gd). Se lance avec :
##   godot --headless --fixed-fps 60 -s res://scripts/test_eclats_d_os.gd
## Rien à calculer ni à dessiner tant qu'aucun ne vole ; tous s'effacent à la fin.

var echecs := 0
var effets: Node3D


func _initialize() -> void:
	_go()


func verifier(condition: bool, texte: String) -> void:
	print("  [%s] %s" % ["OK" if condition else "ECHEC", texte])
	if not condition:
		echecs += 1


func _images(n: int) -> void:
	for i in n:
		await process_frame


# Sans carte graphique, le moteur ne garde pas la place des éclats dessinés : on lit leur vie.
func _en_vol() -> int:
	return effets._os.filter(func(o: Dictionary) -> bool: return o["vie"] > 0.0).size()


func _go() -> void:
	await process_frame
	var forme: ArrayMesh = load("res://scripts/effets_heros/fragments_os.gd").maille()
	var numeros := {}
	var faces: PackedVector3Array = forme.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	for couleur: Color in forme.surface_get_arrays(0)[Mesh.ARRAY_COLOR]:
		numeros[roundi(couleur.r * 3.0)] = true
	verifier(numeros.size() == 4 and faces.size() / 3 < 220, "quatre formes dans un maillage de %d triangles" % (faces.size() / 3))
	# En volume, et peintes du bon côté : le volume fermé de chaque forme est positif.
	var volumes := [0.0, 0.0, 0.0, 0.0]
	var couleurs: PackedColorArray = forme.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
	for i in range(0, faces.size(), 3):
		volumes[roundi(couleurs[i].r * 3.0)] -= faces[i].dot(faces[i + 1].cross(faces[i + 2])) / 6.0
	verifier(volumes.all(func(v: float) -> bool: return v > 0.002), "chacune est un vrai volume fermé %s" % [volumes.map(func(v: float) -> float: return snappedf(v, 0.001))])
	effets = (load("res://scripts/effets_os.gd") as GDScript).new()
	root.add_child(effets)
	await _images(3)
	verifier(not effets._dessin.visible and _en_vol() == 0, "au repos : rien n'est dessiné")
	effets.eclats(Vector3.UP, Vector3.FORWARD, 12, 0.0)
	await _images(2)
	verifier(effets._dessin.visible and _en_vol() == 12, "douze éclats volent (%d)" % _en_vol())
	var avant: Vector3 = effets._os[0]["p"]
	await _images(2)
	verifier(effets._os[0]["p"].distance_to(avant) > 0.01, "ils avancent")
	await _images(96)
	var poses: Array = effets._os.filter(func(o: Dictionary) -> bool: return o["vie"] > 0.0 and o["chocs"] == 2)
	verifier(poses.size() == 12, "un rebond, puis tous sont posés (%d)" % poses.size())
	verifier(poses.all(func(o: Dictionary) -> bool: return absf(sin(o["angle"])) < 0.01 and o["p"].y < 0.05), "couchés, au ras du sol")
	avant = effets._os[0]["p"]
	await _images(5)
	verifier(effets._os[0]["p"] == avant, "posés, ils ne glissent plus")
	await _images(int(effets.VIE_S[1] * 60.0) - 95)
	verifier(not effets._dessin.visible and _en_vol() == 0, "tous effacés, plus rien n'est dessiné (%d)" % _en_vol())
	# Un tour complet de la réserve : aucun ne reste figé en l'air.
	for i in ceili(effets.MAX_ECLATS / 12.0):
		effets.eclats(Vector3.UP, Vector3.FORWARD, 12, 0.0, 1.3)
	await _images(3)
	verifier(_en_vol() == effets.MAX_ECLATS, "la réserve entière vole (%d)" % _en_vol())
	await _images(int(effets.VIE_S[1] * 60.0) + 5)
	verifier(not effets._dessin.visible and _en_vol() == 0, "et s'efface (%d)" % _en_vol())
	# Ceux d'un coup du héros passent par la même réserve.
	var fiche: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://scripts/bdd/data/effets_heros.json"))["effets"]["impact_os_fort"]["debris"]
	effets.arracher(fiche, Vector3.UP, Vector3.FORWARD, 0.0)
	await _images(2)
	verifier(_en_vol() == int(fiche["nombre"]), "un gros coup en arrache %d" % _en_vol())
	print("\n%s" % ("TOUT EST OK" if echecs == 0 else "%d ECHEC(S)" % echecs))
	quit(1 if echecs > 0 else 0)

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
	await _images(28)
	effets.eclats(Vector3.UP, Vector3.FORWARD, 5, 0.0)
	await _images(33)  # 1,1 s après les premiers, 0,55 s après les seconds
	verifier(effets._dessin.visible and _en_vol() == 5, "les premiers effacés, les cinq autres volent encore (%d)" % _en_vol())
	await _images(30)
	verifier(not effets._dessin.visible and _en_vol() == 0, "tous effacés, plus rien n'est dessiné (%d)" % _en_vol())
	# Un tour complet de la réserve : aucun ne reste figé en l'air.
	for i in 12:
		effets.eclats(Vector3.UP, Vector3.FORWARD, 12, 0.0, 1.3)
		await _images(3)
	verifier(_en_vol() == effets.MAX_ECLATS, "la réserve entière vole (%d)" % _en_vol())
	await _images(62)
	verifier(not effets._dessin.visible and _en_vol() == 0, "et s'efface en une seconde (%d)" % _en_vol())
	print("\n%s" % ("TOUT EST OK" if echecs == 0 else "%d ECHEC(S)" % echecs))
	quit(1 if echecs > 0 else 0)

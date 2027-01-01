extends "res://scripts/test_dragons_de_l_histoire.gd"
## =============================================================================
## test_elephant_de_l_histoire.gd — La bête d'Aldric, abattue à la quête 7, ne revient pas
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_elephant_de_l_histoire.gd
## Ni son temps de retour passé, ni la partie rouverte. La quête 7 recommencée (son fait effacé, la
## carte rechargée), elle est de nouveau là. L'histoire finie, comme avant. Code 1 si échec.

const BETE := "elephant_guerre"


func _lancer() -> void:
	_dragons_a_leur_heure = false
	await _neuve(7, "elephant")
	_verifier(_histoire().etape_en_cours().get("id", "") == "elephant", "l'étape « elephant »")
	_placer(Vector3(150.0, 1.5, 60.0))
	_verifier(await _jusqu_a(func() -> bool: return _betes() == 1, 30.0), "la bête est là (%d)" % _betes())
	for bete: Node in get_nodes_in_group("ennemis").filter(_est_la_bete):
		Kill.achever(bete)
	await _secondes(1.0)
	_verifier(_histoire().etape_en_cours().get("id", "") != "elephant" and _joueur.histoire.sait("mort:" + BETE), "abattue, l'histoire la sait morte")
	_placer(LOIN)
	await _secondes(1.0)
	_verifier(_retours_passes() == 1, "son retour était prévu")
	await _secondes(3.0)
	_verifier(_betes() == 0, "son temps passé, elle ne revient pas")
	await _quitter()
	await _rouvrir()
	await _secondes(5.0)
	_verifier(_betes() == 0, "la partie rouverte non plus")

	print("   une partie d'avant, la quête 7 finie sans ce fait")
	_joueur.histoire.faits.erase("mort:" + BETE)
	_joueur.histoire.noter("fait:07_le_cercle_des_orages")
	await _quitter()
	await _rouvrir()
	await _secondes(5.0)
	_verifier(_betes() == 0, "elle n'y revient pas non plus")

	print("   la quête 7 recommencée, la carte rechargée")
	await _quete_recommencee(7, "aldric", ["mort:" + BETE, "avance:07_le_cercle_des_orages/elephant", "fait:07_le_cercle_des_orages"], [])
	await _quitter()
	await _rouvrir()
	_verifier(await _jusqu_a(func() -> bool: return _betes() == 1, 30.0), "elle est de nouveau là (%d)" % _betes())

	print("   l'histoire finie")
	_joueur.histoire.noter("mort:" + BETE)
	_joueur.histoire.noter(FIN)
	await _quitter()
	await _rouvrir()
	_verifier(await _jusqu_a(func() -> bool: return _betes() == 1, 30.0), "elle est sur la carte, comme avant (%d)" % _betes())
	_verifier(_nb >= 10, "tout a été vérifié : %d" % _nb)
	print("\n%s" % ("TOUT EST BON" if _echecs == 0 else "%d ÉCHEC(S)" % _echecs))
	DirAccess.remove_absolute(CHEMIN)
	quit(1 if _echecs > 0 else 0)


func _est_la_bete(e: Node) -> bool:
	return str(e.get("id_pnj")) == BETE and e.est_vivant()


func _betes() -> int:
	return get_nodes_in_group("ennemis").filter(_est_la_bete).size()


func _retours_passes() -> int:
	var n := 0
	for noeud: Node in root.find_children("*", "Node", true, false):
		var script := noeud.get_script() as Script
		if script != null and script.resource_path == "res://scripts/reapparition.gd" and str(noeud._reglages.get("id_pnj", "")) == BETE:
			noeud._attente_cadavre = 0.0
			noeud._attente_retour = 0.0
			n += 1
	return n

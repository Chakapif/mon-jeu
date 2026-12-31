extends SceneTree
## =============================================================================
## test_arches_allumees.gd — Une arche allumée le reste jusqu'à la fin du combat
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_arches_allumees.gd
## Franchie, ou allumée et refermée dans la même image (/plateforme) : elle garde sa lueur, et
## l'on n'y entre plus. Rallumée, on peut y entrer de nouveau.

const Arche := preload("res://scripts/boss_final/decor/arche.gd")

var _echecs := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	print(("[OK]    " if condition else "[ECHEC] ") + texte)
	if not condition:
		_echecs += 1


func _secondes(duree: float) -> void:
	await create_timer(duree).timeout


func _arche(socle: Node3D, lieu: String) -> Arche:
	var arche := Arche.new()
	arche.name = "Arche_" + lieu
	arche.lieu = lieu
	socle.add_child(arche)
	return arche


func _lancer() -> void:
	print("=== Les arches restent allumées ===")
	var allumage := float(ReglagesBossFinal.lire("decor")["arches"]["allumage_s"])
	var socle := Node3D.new()
	root.add_child(socle)

	var franchie := _arche(socle, "feu")
	await process_frame
	franchie.ouvrir()
	await _secondes(allumage + 0.3)
	_verifier(franchie.ouvert and franchie.allumee(), "allumée jusqu'au bout : on peut entrer")
	franchie.fermer_le_passage()
	await _secondes(3.0)
	_verifier(franchie.allumee() and not franchie.ouvert, "franchie : elle reste allumée, on n'y entre plus")
	franchie.ouvrir()
	await _secondes(0.5)
	_verifier(franchie.allumee() and franchie.ouvert, "rallumée : on peut y entrer de nouveau")

	var vite := _arche(socle, "eau")
	await process_frame
	vite.ouvrir()
	vite.fermer_le_passage()
	await _secondes(allumage + 0.5)
	_verifier(vite.allumee() and not vite.ouvert, "allumée et fermée au passage dans la même image : allumée, on n'y entre pas")

	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)

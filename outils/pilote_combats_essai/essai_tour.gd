extends "res://outils/pilote_alpha.gd"
## essai_tour.gd — Quête 15, partie rouverte en haut de la tour du dôme : il redescend par l'escalier et
## rejoint Maëlle. Touches seulement. ESSAI CIBLÉ, NE PROUVE PAS UNE QUÊTE.


func _jouer_l_histoire() -> void:
	print("ESSAI CIBLÉ | redescendre de la tour | NE PROUVE PAS UNE QUÊTE")
	_cle_en_cours = _histoire.deroulement.cle_de_l_etape()
	var verts := 0
	var haut := _joueur.global_position
	for de: String in ["la partie", "le coffre du haut"]:
		if de != "la partie":
			if not _heros_la():
				break
			_joueur.global_position = haut + Vector3(-8.0, 0.4, 2.0)  # posé près du coffre, de l'autre côté du trou (déclaré)
			_joueur.velocity = Vector3.ZERO
			await _attendre(1.0)
		var pv: int = _personnage().obtenir_pv()
		var depuis := _temps
		var parti := _joueur.global_position
		var pnj := _pnj("pnj_villageoise")
		if pnj == null:
			print("TOUR | ROUGE | pas de Maëlle sur la carte")
			break
		var bon := await _aller_vers(pnj, 2.5, 60.0)
		var vert := bon and _heros_la() and _joueur.global_position.y < 3.0 and parti.y > 20.0 and _personnage().obtenir_pv() > pv * 0.8
		verts += int(vert)
		print("TOUR | %s | depuis %s, %s : héros en %s, %d s, vie %d → %d" % ["VERT" if vert else "ROUGE", de, _arrondi(parti),
			_arrondi(_joueur.global_position), roundi(_temps - depuis), pv, _personnage().obtenir_pv()])
	print("TOUR | %d sur 2" % verts)
	quit(0 if verts == 2 else 1)

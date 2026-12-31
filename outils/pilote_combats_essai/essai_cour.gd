extends "res://outils/pilote_alpha.gd"
## essai_cour.gd — Treize trajets dans la cour ou au travers, les portes de Morvan ouvertes (après la quête 12) : le
## pilote passe-t-il sans en toucher une ? ESSAI CIBLÉ, NE PROUVE PAS UNE QUÊTE.
##   godot --headless --path . -s res://outils/pilote_combats_essai/essai_cour.gd -- traversee=arbalete partie=res://<partie à la quête 13> reprise=essai
## Rien n'est posé ni ouvert par le code : la partie est à la quête 13, le jeu remet les portes quand
## le héros est dans la cour. Ensuite, _aller_vers, comme en traversée : touches et souris.


func _jouer_l_histoire() -> void:
	print("ESSAI CIBLÉ | treize trajets, la cour et au travers, portes de Morvan ouvertes | NE PROUVE PAS UNE QUÊTE")
	_cle_en_cours = _histoire.deroulement.cle_de_l_etape()
	var lieux := {"donjon": Vector3(109.0, 1.0, -5.0), "Mélusine": Vector3(70.0, 0.0, -12.0), "statue": Vector3(88.0, 0.0, 21.0),
		"Gaspard": Vector3(68.0, 0.0, -5.0), "mannequins": Vector3(87.0, 0.0, 9.0), "Isaure": Vector3(78.0, 0.0, -10.0),
		"Aldric": Vector3(126.0, 0.0, 106.0), "lac": Vector3(67.0, 0.0, -98.0)}
	var trajets := ["Mélusine", "donjon", "Gaspard", "statue", "Isaure", "mannequins", "Gaspard", "donjon", "Isaure", "statue", "Aldric", "lac", "Aldric"]
	var passes := 0
	for i in trajets.size():
		var nom: String = trajets[i]
		var marque := Node3D.new()
		_scene.add_child(marque)
		marque.global_position = _au_sol(lieux[nom])
		var de := _arrondi(_joueur.global_position)
		var depuis := _temps
		var arrive := await _aller_vers(marque, 2.0 if nom != "lac" else 6.0, 40.0 if not nom in ["lac", "Aldric"] else 90.0)
		await _attendre(0.5)
		var ailleurs: Node = current_scene.get_node_or_null("PassageMonde")
		var monde := str(ailleurs.get("nom")) if ailleurs != null else ""
		passes += 1 if arrive and monde == "" else 0
		print("COUR %d | %s | %s vers %s, %d s, à %.1f m du but ; %d porte(s) à éviter ; portes : %s%s" % [i + 1,
			"VERT" if arrive and monde == "" else "ROUGE", de, nom, roundi(_temps - depuis), _distance(marque), _portails_a_eviter().size(),
			", ".join(PackedStringArray(_portails_a_eviter().map(func(p: Array) -> String: return _arrondi(p[0].global_position)))),
			" ; EMPORTÉ dans « %s »" % monde if monde != "" else ""])
		if monde != "":
			await _rentrer_du_monde()
		marque.queue_free()
	print("COUR | %d trajets sur %d" % [passes, trajets.size()])
	quit(0 if passes == trajets.size() else 1)

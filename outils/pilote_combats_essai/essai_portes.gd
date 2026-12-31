extends "res://outils/pilote_alpha.gd"
## essai_portes.gd — Quête 12, partie rouverte à « sabres » : depuis la forge puis depuis chaque porte, il va
## devant chacune des trois portes de Morvan, sans entrer dans aucune. Touches seulement ; seul l'ordre
## d'y aller vient de l'essai, et il ne passe aucune porte. ESSAI CIBLÉ, NE PROUVE PAS UNE QUÊTE.


func _jouer_l_histoire() -> void:
	print("ESSAI CIBLÉ | devant les portes de Morvan | NE PROUVE PAS UNE QUÊTE")
	_cle_en_cours = _histoire.deroulement.cle_de_l_etape()
	var cour := Vector3(66.5, 0.0, -8.0)
	var verts := 0
	var forge := Node3D.new()
	_scene.add_child(forge)
	forge.global_position = _au_sol(Vector3(99.0, 0.0, 22.0))
	var tours := ["pont_des_sabres", "labyrinthe", "clairiere", "forge", "clairiere", "labyrinthe", "pont_des_sabres", "forge", "pont_des_sabres"]
	var voulus := 0
	for monde: String in tours:
		if monde == "forge":
			await _aller_vers(forge, 2.5, 60.0)
			continue
		voulus += 1
		var de := _arrondi(_joueur.global_position)
		var depuis := _temps
		await _devant_la_porte_de(monde, cour)
		var pres := INF
		for n: Variant in _portes_de_morvan:
			if is_instance_valid(n):
				for porte: Dictionary in n.get("portails"):
					if str(porte["fiche"].get("monde", "")) == monde and _heros_la():
						pres = _a_plat_de(porte["noeud"]).length()
		var vert := _heros_la() and not _dans_un_monde() and pres > 2.0 and pres < 6.5
		verts += int(vert)
		print("PORTES | %s | %s, depuis %s : à %.1f m d'elle, en %d s, héros en %s%s" % ["VERT" if vert else "ROUGE", monde, de, pres, roundi(_temps - depuis), _arrondi(_joueur.global_position), ", DANS UN AUTRE MONDE" if _dans_un_monde() else ""])
		if _dans_un_monde():
			break
	print("PORTES | %d sur %d" % [verts, voulus])
	quit(0 if verts == voulus else 1)

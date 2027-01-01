extends "res://outils/pilote_alpha.gd"
## essai_portail.gd — Le pilote évite-t-il le portail du Sorcier ? ESSAI CIBLÉ, NE PROUVE PAS UNE QUÊTE.
##   godot --headless --path . -s res://outils/pilote_combats_essai/essai_portail.gd -- traversee=arbalete
## Déclaré : l'étape « ouvert » du lieu « sorcier » est forcée, le héros posé à 20 m du portail avant
## chaque passage. Ensuite, les touches seulement :
##   1. il marche au point d'en face, le portail en plein milieu (le détour) ;
##   2. W tenu droit dessus, sans recherche de chemin (la garde) ;  3. à reculons, S tenu.
## Vert : il n'entre jamais dans le portail, et le premier passage arrive de l'autre côté.


func _jouer_l_histoire() -> void:
	var lieu: Node = null
	for n: Node in get_nodes_in_group(&"lieux_vivants"):
		if n.has_method("dans_le_portail"):
			lieu = n
	if lieu == null:
		print("PORTAIL | ROUGE | pas de lieu « sorcier » sur la carte")
		quit(1)
		return
	print("ESSAI CIBLÉ | portail du Sorcier forcé ouvert, héros posé à 20 m (déclaré) | NE PROUVE PAS UNE QUÊTE")
	if lieu.has_method("essayer_ici"):
		lieu.essayer_ici()  # depuis #1886, son portail se referme tant que l'histoire dure (déclaré)
	lieu.passer_a("ouvert")
	await _attendre(3.0)
	if str(lieu.etape) != "ouvert":
		print("PORTAIL | ROUGE | il ne reste pas ouvert (étape « %s ») : l'essai ne vaut rien" % lieu.etape)
		quit(1)
		return
	var portail: Node3D = lieu.portail
	var rouges := 0
	for passage in 3:
		_garde_du_portail = null
		var de := portail.to_global(Vector3(0.0, 0.0, 20.0))
		var vers := portail.to_global(Vector3(0.0, 0.0, -20.0))
		_joueur.global_position = _au_sol(de) + Vector3.UP * 0.3
		_joueur.velocity = Vector3.ZERO
		await _attendre(0.5)
		var au_plus_pres := [INF]
		var suivi := func() -> void:
			if _heros_la():
				au_plus_pres[0] = minf(au_plus_pres[0], _a_plat_de(portail).length())
		physics_frame.connect(suivi)
		if passage == 0:
			var marque := Node3D.new()
			_scene.add_child(marque)
			marque.global_position = _au_sol(vers)
			await _aller_vers(marque, 2.0, 25.0, true)
		else:
			var sens := vers - de if passage == 1 else de - vers
			for i in 180:
				if _orienter(sens):
					break
				await physics_frame
			_lacher_les_pivots()
			var touche := KEY_W if passage == 1 else KEY_S
			_touche(touche, true)
			await _attendre(8.0)
			_touche(touche, false)
		physics_frame.disconnect(suivi)
		var arrive := _joueur.global_position.distance_to(vers) < 4.0
		var pris: bool = lieu.engage or _a_plat_de(portail).length() > 200.0
		var bon := not pris and (passage > 0 or arrive) and float(au_plus_pres[0]) > float(portail.largeur) / 2.0
		rouges += 0 if bon else 1
		print("PORTAIL | %s | %s | au plus près %.1f m, héros en %s, %s" % ["VERT" if bon else "ROUGE",
			["détour", "W tenu dessus", "S tenu à reculons"][passage], au_plus_pres[0], _arrondi(_joueur.global_position), "pris" if pris else "dehors"])
		if pris:
			break
	print("PORTAIL | %s" % ("TOUT VERT" if rouges == 0 else "%d ROUGE(S)" % rouges))
	quit(1 if rouges > 0 else 0)

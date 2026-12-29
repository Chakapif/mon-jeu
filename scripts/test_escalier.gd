extends SceneTree
## Tests headless : les squelettes restent loin de l'escalier des îles.
##   godot --headless --fixed-fps 60 --path . --script res://scripts/test_escalier.gd

const Cartes := preload("res://scripts/cartes.gd")
const PlaceDeCombat := preload("res://scripts/place_de_combat.gd")

var _nb := 0
var _echecs := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, intitule: String) -> void:
	_nb += 1
	if not condition:
		_echecs += 1
	print(("[OK]    " if condition else "[ECHEC] ") + intitule)


func _ouvrir(carte: String) -> void:
	change_scene_to_file(Cartes.CARTES[carte]["scene"])
	for i in 900:
		await process_frame
		if current_scene != null and current_scene.scene_file_path == Cartes.CARTES[carte]["scene"] and i > 10:
			break
	Catalogue.forcer_systeme("geants_vague", false)  # au hasard : voir test_geants_vague.gd
	for i in 10:
		await physics_frame


func _secondes(s: float) -> void:
	for i in int(s * Engine.physics_ticks_per_second):
		await physics_frame


func _a_plat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


## Plus petite distance au pied parmi les squelettes d'une vague, à leur arrivée.
func _arrivees(vagues: Node, numero: int, pied: Vector3, iles: Node3D) -> Dictionary:
	var lus := {"pied": INF, "trace": INF, "nombre": 0}
	var noter := func(n: Node) -> void:
		if n is CharacterBody3D:
			lus["pied"] = minf(lus["pied"], _a_plat(n.position, pied))
			lus["trace"] = minf(lus["trace"], iles.distance_escalier(n.position))
			lus["nombre"] += 1
	vagues.child_entered_tree.connect(noter)
	vagues.lancer(numero)
	await _secondes(8.0)
	vagues.child_entered_tree.disconnect(noter)
	vagues.arreter()
	await _secondes(0.3)
	return lus


func _lancer() -> void:
	var joueur: Node = root.get_node("Joueur")

	print("\n-- Carte de jeu : inchangée --")
	joueur.reinitialiser()
	await _ouvrir("jeu")
	_verifier(Catalogue.reglage("degagement_escalier") == 0.0, "règle éteinte")
	var postes_jeu: int = get_first_node_in_group("postes_ennemis").obtenir_postes().size()

	print("\n-- Carte d'essai --")
	joueur.reinitialiser()
	await _ouvrir("essai")
	_verifier(Catalogue.lister_erreurs().is_empty(), "données valides %s" % [Catalogue.lister_erreurs()])
	# L'évènement cache les îles et a sa mise en scène : on les montre sans lui.
	var evenement := current_scene.find_child("EvenementManche", true, false)
	for enfant in evenement.find_children("*", "Node", true, false):
		if enfant.has_method("poser"):
			enfant.poser()  # les îles attendaient sous terre
	evenement.free()
	var iles: Node3D = get_first_node_in_group("iles_volantes")
	iles.visible = true
	iles.process_mode = Node.PROCESS_MODE_INHERIT
	await _secondes(1.0)
	var pied: Vector3 = get_first_node_in_group("pied_escalier_iles").global_position
	var moi: CharacterBody3D = current_scene.get_node("Player")
	var personnage = joueur.personnage
	# Beaucoup de vie ne suffit pas : un coup en retire une part. Mort, il ferait
	# recharger la carte au milieu du test.
	personnage.invulnerable = true

	var postes: Array = get_first_node_in_group("postes_ennemis").obtenir_postes()
	_verifier(postes.size() == postes_jeu, "autant de postes qu'avant (%d)" % postes.size())
	var proches := postes.filter(func(p): return iles.distance_escalier(p["position"]) < 25.0)
	_verifier(proches.is_empty(), "aucun poste à moins de 25 m de l'escalier %s" % [proches])
	print("        poste le plus proche du pied : %.1f m (avant : 11,0 m)" %
		postes.map(func(p): return _a_plat(p["position"], pied)).min())
	var deplaces := Catalogue.deplacements_ennemis()
	for nom in ["Poste004", "Poste005", "Poste006"]:
		var p: Array = deplaces[nom]
		var ou := Vector3(p[0], p[1], p[2])
		var espace := moi.get_world_3d().direct_space_state
		var sol := espace.intersect_ray(PhysicsRayQueryParameters3D.create(
			ou + Vector3.UP * 10.0, ou + Vector3.DOWN * 5.0, 1))
		print("        %s : sol à %.2f m" % [nom, sol.get("position", ou).y])
		_verifier(not sol.is_empty() and get_root().get_node("Sauvegarde").position_valide(moi, sol.position + Vector3.UP * 0.05),
			"%s posé sur un sol libre" % nom)

	var vagues: Node = current_scene.get_node("Vagues")
	moi.global_position = pied + Vector3.UP * 0.2
	moi.velocity = Vector3.ZERO
	await _secondes(1.0)
	for regle in [0.0, 25.0]:
		vagues.degagement = regle
		for numero in [1, 5, 10]:
			moi.global_position = pied + Vector3.UP * 0.2
			var lus: Dictionary = await _arrivees(vagues, numero, pied, iles)
			if regle == 0.0:
				print("        avant, vague %d : plus proche à %.1f m du pied" % [numero, lus["pied"]])
			else:
				_verifier(lus["nombre"] > 0 and lus["trace"] >= 25.0 and lus["pied"] >= 25.0,
					"vague %d : %d arrivés, le plus proche à %.1f m du pied" % [numero, lus["nombre"], lus["pied"]])

	print("\n-- Joueur sur l'escalier --")
	moi.global_position = pied + Vector3.UP * 0.2
	vagues.lancer(5)
	await _secondes(14.0)
	var debut: float = vagues.ennemis_vivants().map(func(e): return _a_plat(e.global_position, pied)).min()
	_verifier(debut < 12.0, "au sol, ils viennent jusqu'à lui (%.1f m)" % debut)
	var escalier: Array = iles.trajets[0]
	var marche: Vector3 = iles.to_global(escalier[0].lerp(escalier[2], 0.6))
	_verifier(iles.porte(marche) and not iles.porte(pied), "les marches comptent, pas le sol au pied")
	var lieux: Array = range(iles.positions.size()).map(func(i): return iles.to_global(iles.centre(i)))
	lieux.append_array(iles.trajets.slice(1).map(func(t): return iles.to_global(t[1].lerp(t[2], 0.5))))
	var oublies := lieux.filter(func(l): return not iles.porte(l + Vector3.UP * 0.1))
	_verifier(oublies.is_empty(), "%d îles et ponts : dessus, on est perché %s" % [lieux.size(), oublies])
	var berges := []
	for lieu: Vector3 in lieux:
		for i in 8:
			var ou := lieu + Vector3(4.0 * (i % 3 - 1), 0.0, 4.0 * (i / 3 - 1))
			var sol: Variant = PlaceDeCombat.terrain(iles, ou)
			if sol != null and iles.porte(Vector3(ou.x, sol, ou.z)):
				berges.append(Vector3(ou.x, sol, ou.z).snappedf(0.1))
	_verifier(berges.is_empty(), "au sol dessous, on ne l'est pas %s" % [berges])
	var plus_haut := 0.0
	moi.global_position = marche + Vector3.UP * 0.3
	moi.velocity = Vector3.ZERO
	for i in 40:
		await _secondes(0.2)
		for e in vagues.ennemis_vivants():
			if iles.porte(e.global_position) and e.global_position.y > plus_haut:
				plus_haut = e.global_position.y
	_verifier(moi.global_position.y > 4.0, "le joueur est resté sur l'escalier (%.1f m)" % moi.global_position.y)
	_verifier(plus_haut == 0.0, "aucun squelette sur l'escalier (hauteur %.1f m)" % plus_haut)
	for e in vagues.ennemis_vivants():
		print("        DIAG à %.1f m du pied, en %s, état %d, poste à %.1f m" %
			[_a_plat(e.global_position, pied), e.global_position.snappedf(0.1), e.etat, _a_plat(e.global_position, e.poste)])
	var restes: Array = vagues.ennemis_vivants().map(func(e): return _a_plat(e.global_position, pied))
	_verifier(restes.min() > 12.0, "aucun ne reste planté en bas (le plus proche à %.1f m)" % restes.min())

	# Posés contre le côté de la première marche ou dessus, ils rentrent, où que soit leur
	# poste : derrière l'escalier, leur chemin repasse contre lui.
	var bas: Vector3 = iles.to_global(escalier[0])
	var sens: Vector3 = ((iles.to_global(escalier[2]) - bas) * Vector3(1, 0, 1)).normalized()
	var cote := sens.cross(Vector3.UP)
	var lui: Node3D = vagues.ennemis_vivants()[0]
	for essai in [["contre le côté", 4.0, 2.2, 0.1], ["sur les marches", 7.0, 1.0, 2.5]]:
		var restes_la := []
		for i in 24:
			var poste := pied + sens.rotated(Vector3.UP, TAU * i / 24.0) * 28.0
			var sol: Variant = PlaceDeCombat.terrain(iles, poste)
			lui.poste = Vector3(poste.x, sol if sol != null else 0.0, poste.z)
			lui.global_position = pied + sens * essai[1] + cote * essai[2] + Vector3.UP * essai[3]
			lui.oublier_joueur()
			lui._changer_etat(lui.Etat.POURSUITE)
			lui.oublier_joueur()
			var attente := 10.0
			while attente > 0.0 and _a_plat(lui.global_position, pied) < 12.0:
				await _secondes(0.2)
				attente -= 0.2
			if _a_plat(lui.global_position, pied) < 12.0:
				restes_la.append("%d° : à %.1f m du pied" % [i * 15, _a_plat(lui.global_position, pied)])
		_verifier(restes_la.is_empty(), "posé %s, 24 postes tout autour : il rentre %s" % [essai[0], restes_la])
	_verifier(iles.redescente(pied + cote * 12.0) == Vector3.ZERO
		and iles.redescente(Vector3.ZERO) == Vector3.ZERO, "loin de l'escalier : rien ne change")
	var tires := []
	for d in range(12, 100, 2):  # avant, le pied : il s'en écarte
		var ici: Vector3 = pied + sens * d
		var sol: Variant = PlaceDeCombat.terrain(iles, ici + Vector3.UP * 10.0)
		if sol != null and iles.redescente(Vector3(ici.x, sol, ici.z)) != Vector3.ZERO:
			tires.append(Vector3(ici.x, sol, ici.z).snappedf(0.1))
	_verifier(tires.is_empty(), "au sol dessous et plus loin dans son axe non plus %s" % [tires])

	print("\nBilan : %d / %d tests réussis" % [_nb - _echecs, _nb])
	quit(1 if _echecs > 0 else 0)

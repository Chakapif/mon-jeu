extends SceneTree
## =============================================================================
## test_statue_du_vainqueur.gd — La statue de « Celui que la mort a oublié »
## =============================================================================
## Sur la carte d'essai : pas de socle vide sans vainqueur ; avec lui, son corps et son arme
## en pierre, sans brume ni texte flottant, la gravure de son nom ; la cour reste traversée
## (chemins des ennemis, des marchands) ; un habitant vient la voir puis rentre ; elle reste
## debout quand les murs tombent ; /gloire effacer la retire.
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_statue_du_vainqueur.gd

const Cartes := preload("res://scripts/cartes.gd")
const Titres := preload("res://scripts/titres/titres.gd")
const Statue := preload("res://scripts/titres/statue_du_vainqueur.gd")
const Visites := preload("res://scripts/titres/visites_a_la_statue.gd")
const Commandes := preload("res://scripts/commandes_terminal.gd")
const Navigation := preload("res://scripts/navigation_ennemis.gd")
const NOM := "Aldric"
const PORTE := Vector3(63.0, 0.0, -10.0)    # juste dans la cour, devant la grande porte
const DONJON := Vector3(97.5, 0.0, 0.0)     # devant la porte du donjon

var _echecs := 0
var _journal: Array[String] = []


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	_echecs += int(not condition)


func _images(n: int) -> void:
	for i in n:
		await physics_frame
	await process_frame


func _lancer() -> void:
	root.get_node("Sauvegarde").actif = false
	root.get_node("Debug").ligne_notee.connect(func(ligne: String) -> void:
		if "titres" in ligne:
			_journal.append(ligne))
	change_scene_to_file(Cartes.CARTES["essai"]["scene"])
	for i in 900:
		await process_frame
		if current_scene != null and current_scene.is_node_ready() and i > 10:
			break
	for ennemi in get_nodes_in_group("ennemis"):
		ennemi.queue_free()
	await _images(5)
	var exploits: Node = get_first_node_in_group("exploits")
	var compte: Dictionary = root.get_node("Sauvegarde").compte
	compte.erase(Titres.CLE)
	compte.erase(Titres.CLE_STATUE)
	exploits._poser_la_statue()

	print("\n-- Sans vainqueur --")
	_verifier(get_nodes_in_group(Statue.GROUPE).is_empty(), "ni statue ni socle vide dans la cour")

	print("\n-- Le vainqueur --")
	var portes := {"arme": "epee:rare", "bouclier": "bouclier_rond", "casque": "casque"}
	Titres.gagner(compte, "oublie_de_la_mort")
	Titres.dresser(compte, NOM, portes, "oublie_de_la_mort")
	_verifier(not Titres.dresser(compte, "Un autre", {}, "oublie_de_la_mort") and Titres.statue(compte)["nom"] == NOM,
		"la première statue reste")
	exploits._poser_la_statue()
	await _images(3)
	var statue: Statue = exploits.statue
	_verifier(statue != null and statue.is_inside_tree(), "elle est dressée")
	_verifier(_journal.any(func(l: String) -> bool: return "statue de %s" % NOM in l and "debout en" in l), "et le journal le dit, avec le lieu")
	if statue == null:
		quit(1)
		return
	var lieu := Statue._vecteur(Titres.donnees()["statue"]["lieu"])
	_verifier(statue.global_position.distance_to(lieu) < 0.01, "au milieu de la cour, %s" % statue.global_position)
	_verifier(statue.devant().dot(Vector3.LEFT) > 0.99, "elle regarde la porte du château")
	_verifier(statue.find_parent("Chateau*") == null, "elle ne tient pas au château")
	_verifier(statue.figure != null and statue.figure.scale.x > 1.2, "plus grande que nature (×%.2f)" % statue.figure.scale.x)
	var mailles := statue.figure.find_children("*", "MeshInstance3D", true, false).filter(
		func(m: MeshInstance3D) -> bool: return m.is_visible_in_tree() and m.layers != 0)
	_verifier(not mailles.is_empty() and mailles.all(func(m: MeshInstance3D) -> bool:
		return m.material_override is StandardMaterial3D and m.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_ON),
		"%d morceaux, tous de pierre, avec leur ombre" % mailles.size())
	_verifier(statue.find_child("Equipement_arme", true, false) != null and statue.find_child("Equipement_bouclier", true, false) != null,
		"il tient son arme et son bouclier")
	_verifier(statue.find_children("*", "CPUParticles3D", true, false).is_empty()
		and statue.find_children("*", "GPUParticles3D", true, false).is_empty(), "aucune brume de fantôme")
	_verifier(statue.find_children("*", "Label3D", true, false).is_empty(), "aucun texte flottant")
	var lecteur: AnimationPlayer = statue.figure.get_node_or_null("Pose")
	_verifier(lecteur != null and not lecteur.is_playing(), "figé dans sa pose")
	var gravees := statue.gravure.find_children("*", "Label", true, false).map(func(l: Label) -> String: return l.text)
	_verifier(gravees == [NOM.to_upper(), "Celui que la mort a oublié"], "gravé sur la plaque : %s" % [gravees])
	var face: MeshInstance3D = statue.plaque.get_node("Face")
	_verifier(face.material_override is ShaderMaterial and face.material_override.shader.resource_path.ends_with("gravure.gdshader"),
		"en creux dans la pierre de la plaque")
	var devant_plaque := statue.plaque.global_position + statue.devant()
	_verifier(statue.plaque.global_position.y < 1.5 and devant_plaque.distance_to(statue.global_position) > 1.5,
		"sur la face du socle, à hauteur des yeux de qui se penche")

	print("\n-- La cour reste traversée --")
	var espace := statue.get_world_3d().direct_space_state
	var rayon := PhysicsRayQueryParameters3D.create(lieu + Vector3(0, 6, 0), lieu + Vector3(0, -1, 0))
	var touche := espace.intersect_ray(rayon)
	_verifier(not touche.is_empty() and statue.is_ancestor_of(touche["collider"]), "on ne passe pas au travers")
	var navigation := Navigation.pour(statue)
	for i in 1800:
		if navigation.est_prete() and navigation.est_a_jour():
			break
		await physics_frame
	await _images(30)
	for trajet: Array in [[PORTE, DONJON, "de la porte au donjon"], [Vector3(77, 0, -13), DONJON, "de l'étal d'Isaure au donjon"],
			[Vector3(88, 0, 4.5), PORTE, "de Roland à la porte"], [DONJON, Vector3(83, 0, 20), "du donjon au sud de la cour"]]:
		var chemin: PackedVector3Array = navigation.chemin(trajet[0], trajet[1])
		var arrive := not chemin.is_empty() and Visites._a_plat(chemin[-1] - trajet[1]).length() < 1.5
		_verifier(arrive and not _traverse(chemin, statue), "%s : un chemin, qui la contourne (%d points)" % [trajet[2], chemin.size()])

	print("\n-- Un habitant vient la voir --")
	var roland: CharacterBody3D = null
	for pnj in get_nodes_in_group("pnj_amicaux"):
		if pnj.id_pnj == "pnj_maitre_d_armes":
			roland = pnj
	var heros := get_first_node_in_group("joueur") as Node3D
	heros.global_position = PORTE + Vector3(-25, 1, 0)  # loin de sa place
	await _images(5)
	if roland == null:
		_verifier(false, "Roland est dans la cour")
	else:
		var place := roland.global_position
		var vient := statue.visites.faire_venir(roland)
		_verifier(vient, "Roland quitte sa place")
		var regarde := false
		for i in 60 * 40:
			await physics_frame
			if statue.visites.etat == Visites.Etat.REGARDE:
				regarde = true
				break
		var ecart := Visites._a_plat(roland.global_position - statue.global_position).length()
		_verifier(regarde and ecart < 6.0, "il s'arrête devant elle, à %.1f m" % ecart)
		var vers := Visites._a_plat(statue.global_position - roland.global_position).normalized()
		await _images(60)
		var regard := Vector3(sin(roland.modele_racine.global_rotation.y - roland.decalage_orientation), 0.0,
			cos(roland.modele_racine.global_rotation.y - roland.decalage_orientation))
		_verifier(regard.dot(vers) > 0.8, "et la regarde")
		statue.visites._reste = 0.0
		var rentre := false
		for i in 60 * 40:
			await physics_frame
			if statue.visites.etat == Visites.Etat.ATTEND:
				rentre = true
				break
		_verifier(rentre and roland.global_position.distance_to(place) < 0.3, "puis il rentre à sa place")
		_verifier(["part voir la statue", "s'arrête devant la statue", "est revenu à sa place"].all(func(mot: String) -> bool:
			return _journal.any(func(l: String) -> bool: return mot in l)), "chaque pas de sa visite est au journal")
		heros.global_position = place + Vector3(3, 1, 0)
		await _images(5)
		_verifier(statue.visites._doit_rentrer(roland) and not statue.visites._choisir() == roland, "le héros près de lui : il ne part pas")

	print("\n-- Les murs tombent --")
	var murs := get_nodes_in_group("murs_cassables")
	for mur: Node in murs:
		for cote in [-1.0, 1.0]:
			var point: Vector3 = mur.global_position + mur.global_basis.x * cote * 4.0
			for coup in 40:
				mur.encaisser(5, point, Vector3.DOWN)
	await _images(10)
	_verifier(not murs.is_empty() and murs.any(func(m: Node) -> bool: return m.est_perce()), "des murs sont percés")
	_verifier(is_instance_valid(statue) and statue.is_inside_tree() and statue.is_visible_in_tree(), "elle reste debout")

	print("\n-- Effacée par la commande d'essai --")
	Commandes.executer("/gloire effacer")
	await _images(3)
	_verifier(not is_instance_valid(statue) and get_nodes_in_group(Statue.GROUPE).is_empty() and Titres.porte(compte).is_empty(),
		"plus de statue, plus de titre")
	Commandes.executer("/gloire")
	await _images(3)
	var nouvelle: Node = exploits.statue
	_verifier(is_instance_valid(nouvelle) and Titres.porte(compte).get("id") == "oublie_de_la_mort", "/gloire la refait, avec le héros du moment")

	print("\n%s" % ("TOUT EST BON" if _echecs == 0 else "%d ECHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)


# Vrai si un segment du chemin passe sur la marche de la statue.
func _traverse(chemin: PackedVector3Array, statue: Statue) -> bool:
	var demi: float = float(Titres.donnees()["statue"]["marche_m"][0]) / 2.0
	for i in range(1, chemin.size()):
		for pas in 10:
			var point := statue.to_local(chemin[i - 1].lerp(chemin[i], pas / 10.0))
			if absf(point.x) < demi and absf(point.z) < demi:
				return true
	return false

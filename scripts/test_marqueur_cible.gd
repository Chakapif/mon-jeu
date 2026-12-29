extends SceneTree
## =============================================================================
## test_marqueur_cible.gd — La couronne sous l'ennemi choisi
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_marqueur_cible.gd
## Vérifie sa matière, sa place et sa taille. L'allure se juge à l'œil.

const BancCombat := preload("res://scripts/banc_combat.gd")
const CarteHeritiere := preload("res://scripts/carte_heritiere.gd")
const EffetZone := preload("res://scripts/effets_zone/effet_zone.gd")
const Marqueur := preload("res://scripts/effets_heros/marqueur_cible.gd")
const CLES := ["zone", "forme", "nombre", "haut_m", "large", "penche", "leve_m", "tourne", "couleur", "part_autre",
	"autre", "fentes", "pied", "terre", "ouvre", "grains", "lueur", "fil"]


## Un gros ennemi d'une autre sorte : une famille et une épaisseur suffisent.
class Gros extends Node3D:
	var donnees := {"famille": "elephant"}
	var rayon_corps := 2.5


var _echecs := 0
var _banc := BancCombat.new()


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	print("=== Marqueur de l'ennemi choisi ===")
	root.add_child(_banc)
	await _ailleurs()
	await _banc.ouvrir("essai")
	_donnees()
	await _suivi()
	await _relief()
	await _sans_sol()
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	if not condition:
		_echecs += 1


func _ailleurs() -> void:
	print("-- Carte de jeu, puis une carte qui hérite de la carte d'essai : l'anneau reste --")
	for carte: String in ["jeu", "essai"]:
		if carte == "essai":
			CarteHeritiere.preparer()
		await _banc.ouvrir(carte)
		await _banc.vider()
		_banc.choisir(_banc.poser(Vector3(0.0, 0.0, 2.0)))
		await _banc.images(3)
		var anneau: Node3D = _banc.ciblage._anneau
		_verifier(anneau is MeshInstance3D and anneau.mesh is TorusMesh and anneau.visible, "l'anneau d'avant")
	CarteHeritiere.ranger()


func _donnees() -> void:
	print("-- Les réglages --")
	var r := Marqueur.reglages()
	_verifier(r["matieres"].has("neutre"), "une matière neutre, pour tous les autres")
	for famille: String in r["familles"]:
		_verifier(r["matieres"].has(r["familles"][famille]), "%s : sa matière existe" % famille)
	for nom: String in r["matieres"]:
		var fiche: Dictionary = r["matieres"][nom]
		var inconnues := fiche.keys().filter(func(cle: String) -> bool: return not cle in CLES)
		_verifier(inconnues.is_empty(), "%s : rien d'inconnu %s" % [nom, inconnues])
		_verifier(EffetZone._lire("matieres").has(fiche["zone"]) and fiche["forme"] in ["roche", "plume"], "%s : zone et forme connues" % nom)
		var lueur := Color(str(EffetZone.matiere_de(fiche["zone"]).merged(fiche, true)["lueur"]))
		for geste: String in ["parer", "esquiver"]:
			var sienne := EffetZone.couleur_du_geste(geste)
			var ecart := absf(wrapf(lueur.h - sienne.h, -0.5, 0.5))
			_verifier(lueur.v < 0.1 or ecart > 0.03 or lueur.v < sienne.v - 0.05,
				"%s : sa lumière n'est pas celle de « %s »" % [nom, geste])


func _suivi() -> void:
	print("-- Il le suit, sans grandir --")
	await _banc.vider()
	var ennemi := _banc.poser(Vector3(0.0, 0.0, 4.0))
	var lignes: Array[String] = []
	var garder := func(ligne: String) -> void: lignes.append(ligne)
	root.get_node("Debug").ligne_notee.connect(garder)
	_banc.choisir(ennemi)
	await _banc.images(10)
	root.get_node("Debug").ligne_notee.disconnect(garder)
	_verifier(lignes.filter(func(l: String) -> bool: return "couronne : os" in l).size() == 1, "une seule ligne au journal pour cet ennemi")
	var marqueur: Node3D = _banc.ciblage._anneau
	_verifier(marqueur.get_script() == Marqueur and marqueur.visible and marqueur.matiere == "os", "sous un squelette : terre et os")
	_verifier(marqueur.get_child_count() <= 3, "trois dessins au plus")
	_verifier(marqueur.find_children("*", "Light3D", true, false).is_empty(), "aucune lampe")
	await _banc.secondes(0.6)
	var large: float = marqueur._rayon
	var loin := 0.0
	for i in 60:
		ennemi.global_position += Vector3(7.0 / 60.0, 0.0, 0.0)
		await process_frame
		loin = maxf(loin, marqueur.global_position.distance_to(ennemi.global_position))
	_verifier(loin < 0.6 and loin > 0.05, "à 7 m/s, il le suit en douceur (%.2f m de retard)" % loin)
	await _banc.secondes(0.6)
	_verifier(marqueur.global_position.distance_to(ennemi.global_position) < 0.03, "arrêté, il est à ses pieds")
	_verifier(is_equal_approx(marqueur._rayon, large) and large < 1.0, "il n'a pas grandi (%.2f m)" % large)
	var autre := _banc.poser(Vector3(-6.0, 0.0, 4.0))
	_banc.choisir(autre)
	await _banc.images(2)
	_verifier(marqueur.global_position.distance_to(autre.global_position) < 0.05 and marqueur._ne < 0.3, "un autre ennemi : il sort de terre sous lui, sans traverser")
	_banc.ciblage.choisir(null)
	await _banc.images(2)
	_verifier(not marqueur.visible, "plus d'ennemi choisi : rien")
	var temoin: Node3D = Marqueur.new()
	_banc.scene.add_child(temoin)
	temoin.preparer(BancCombat.SOL + Vector3.DOWN * 5.0)
	_verifier(temoin.visible and temoin.get_child_count() == 3, "au chargement : ses trois dessins sont faits d'avance")
	temoin.free()
	var gros := Gros.new()
	_banc.scene.add_child(gros)
	gros.global_position = BancCombat.SOL + Vector3(0.0, 0.0, 9.0)
	marqueur.visible = true
	marqueur.suivre(gros, gros.rayon_corps / 0.6)
	_verifier(marqueur.matiere == "sol_tasse" and marqueur._rayon > gros.rayon_corps, "sous l'éléphant : sol tassé, plus large que lui (%.2f m)" % marqueur._rayon)
	await process_frame
	_verifier(marqueur.get_child_count() <= 3, "l'ancienne matière est partie")
	var etroit: float = marqueur.reglages()["rayon_m"] * gros.rayon_corps / 0.6
	_verifier(marqueur._rayon > etroit * 1.2, "il est plus long que large : elle sort de sous son ventre")
	gros.donnees = {}
	_verifier(Marqueur.matiere_de(gros) == "neutre" and Marqueur.matiere_de(Node3D.new()) == "neutre", "un inconnu : pierre neutre")
	marqueur.visible = false
	gros.free()


func _relief() -> void:
	print("-- Il épouse le sol --")
	var ennemi := _banc.poser(Vector3(0.0, 0.0, 4.0))
	var marche := StaticBody3D.new()
	var forme := CollisionShape3D.new()
	forme.shape = BoxShape3D.new()
	forme.shape.size = Vector3(1.0, 0.8, 4.0)
	marche.add_child(forme)
	_banc.scene.add_child(marche)
	marche.global_position = ennemi.global_position + Vector3(1.0, 0.0, 0.0)
	await _banc.images(3)
	_banc.choisir(ennemi)
	await _banc.images(3)
	var hauteurs: PackedFloat32Array = _banc.ciblage._anneau._matieres[0].get_shader_parameter("hauteurs")
	_verifier(hauteurs.size() == Marqueur.POINTS and hauteurs[0] > hauteurs[8] + 0.3 and absf(hauteurs[8]) < 0.1,
		"une bosse à droite : il monte dessus, la gauche reste au sol (%.2f, %.2f)" % [hauteurs[0], hauteurs[8]])
	marche.free()


func _hauteurs(marqueur: Node3D) -> PackedFloat32Array:
	return marqueur._matieres[0].get_shader_parameter("hauteurs")


func _dalle(ou: Vector3, taille: Vector3, penche := 0.0) -> StaticBody3D:
	var dalle := StaticBody3D.new()
	var forme := CollisionShape3D.new()
	forme.shape = BoxShape3D.new()
	forme.shape.size = taille
	dalle.add_child(forme)
	_banc.scene.add_child(dalle)
	dalle.global_position = ou
	dalle.rotation.z = penche
	return dalle


# L'ennemi change de place d'un coup. La couronne lit la place affichée, qui ne suit qu'à
# l'image d'après : sans attendre, on vérifierait l'endroit d'avant.
func _deplacer(gros: Node3D, ou: Vector3, ampleur := 1.0) -> bool:
	var marqueur: Node3D = _banc.ciblage._anneau
	gros.global_position = ou
	gros.reset_physics_interpolation()
	for i in 3:
		await physics_frame
		await process_frame
		marqueur.suivre(gros, ampleur)
	var ecart: Vector3 = marqueur._but - ou
	return Vector2(ecart.x, ecart.z).length() < 0.01


# Il vole, il est au bord du vide, dans l'eau, ou c'est un géant sur une pente.
func _sans_sol() -> void:
	print("-- Quand le sol manque --")
	await _banc.vider()
	var marqueur: Node3D = _banc.ciblage._anneau
	marqueur.visible = true
	var gros := Gros.new()
	_banc.scene.add_child(gros)
	gros.donnees = {"famille": "griffon"}
	var pose := BancCombat.SOL + Vector3(0.0, 0.2, 12.0)
	var suivi := await _deplacer(gros, pose)
	_verifier(suivi and not marqueur._vole and absf(marqueur.global_position.y - BancCombat.SOL.y) < 0.05, "posé : au sol, pas à la hauteur du corps")
	var lignes: Array[String] = []
	var garder := func(ligne: String) -> void: lignes.append(ligne)
	root.get_node("Debug").ligne_notee.connect(garder)
	for haut: float in [7.0, 26.0]:
		gros.global_position = pose + Vector3.UP * haut
		for i in 60:
			marqueur.suivre(gros, 1.0)
			await process_frame
		_verifier(marqueur._vole and marqueur.global_position.y > gros.global_position.y + 1.9 + 0.4,
			"à %d m du sol : au-dessus de sa tête (%.1f m plus haut que lui), rien ne lui coupe le corps" % [haut, marqueur.global_position.y - gros.global_position.y])
	root.get_node("Debug").ligne_notee.disconnect(garder)
	_verifier(lignes.filter(func(l: String) -> bool: return "au-dessus de sa tête" in l).size() == 1, "une ligne au journal quand il s'envole, pas une par image")
	suivi = await _deplacer(gros, BancCombat.SOL + Vector3(150.0, 1.0, 0.0))
	_verifier(suivi and marqueur._vole and marqueur.visible, "au-dessus du vide : encore visible, au-dessus de sa tête")

	suivi = await _deplacer(gros, BancCombat.SOL + Vector3(99.9, 0.0, 0.0))  # la plateforme finit à 100 m
	var bord := _hauteurs(marqueur)
	_verifier(suivi and not marqueur._vole and bord[0] < -500.0 and absf(bord[8]) < 0.05,
		"au bord : la couronne s'arrête où le sol s'arrête (%.2f vers le vide, %.2f vers la terre)" % [bord[0], bord[8]])

	var pente := deg_to_rad(20.0)
	var colline := _dalle(BancCombat.SOL + Vector3(-300.0, 0.0, 0.0), Vector3(60.0, 1.0, 60.0), pente)
	gros.rayon_corps = 4.0
	await _banc.images(3)
	suivi = await _deplacer(gros, colline.global_position + Vector3.UP * 0.5 / cos(pente), gros.rayon_corps / 0.6)
	var sur_la_pente := _hauteurs(marqueur)
	var voulu: float = marqueur._rayon * tan(pente)
	_verifier(suivi and not marqueur._vole and absf(sur_la_pente[0] - voulu) < 0.1 and absf(sur_la_pente[8] + voulu) < 0.1,
		"un géant sur une pente de 20 degrés : elle suit la pente (%.2f m d'un côté, %.2f de l'autre)" % [sur_la_pente[0], sur_la_pente[8]])
	colline.free()

	gros.rayon_corps = 0.6
	for cas: Array in [[0.7, false, "eau basse : les blocs percent la surface"], [5.0, true, "eau profonde : au-dessus de sa tête"]]:
		var fond := _dalle(Vector3(900.0, Marqueur.EAU - cas[0] - 0.5, 900.0), Vector3(20.0, 1.0, 20.0))
		await _banc.images(3)
		suivi = await _deplacer(gros, Vector3(900.0, Marqueur.EAU - minf(cas[0], 1.0), 900.0))
		_verifier(suivi and marqueur._vole == cas[1] and marqueur.global_position.y >= Marqueur.EAU - 0.01, cas[2])
		fond.free()
	marqueur.visible = false
	gros.free()

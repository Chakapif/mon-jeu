extends SceneTree
## =============================================================================
## test_repere_de_sa_carte.gd — Un repère de l'histoire est toujours un point de l'endroit où l'on est
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_repere_de_sa_carte.gd
## Le « lieu » et le « repere » d'une étape sont des points de la carte d'essai. Au grand siège, dans
## un autre monde ou derrière le portail noir, ils ne veulent rien dire : ni repère, ni distance.
## Toutes les étapes de toutes les fiches, dans chaque endroit où le héros peut les vivre ; puis le
## vrai grand siège, ouvert comme par la quête 11. Fabriqué : le déroulement et les mondes de la
## première partie (seuls comptent la fiche et l'endroit), les étapes passées à la main au siège.
## Code 1 si échec.

const EcranHistoire := preload("res://scripts/histoire/ecran_histoire.gd")
const Histoire := preload("res://scripts/histoire/histoire.gd")
const Recit := preload("res://scripts/histoire/recit.gd")
const PassageMonde := preload("res://scripts/mondes/passage_monde.gd")
const Cartes := preload("res://scripts/cartes.gd")
const FICHIER := "user://test_repere_de_sa_carte.json"
const ICI := Vector3(500.0, 0.0, 500.0)

var _nb := 0
var _echecs := 0


class FauxDeroulement extends RefCounted:
	signal quete_commencee(fiche: Dictionary)
	signal etape_commencee(etape: Dictionary)
	signal quete_finie(fiche: Dictionary)
	signal quete_recommencee(fiche: Dictionary)
	signal quete_a_venir(fiche: Dictionary)
	signal change
	var dossier := Recit.DOSSIER
	var fiche := {}
	var numero := 0
	func quete_en_cours() -> Dictionary: return fiche
	func numero_etape() -> int: return numero
	func etape_en_cours() -> Dictionary: return {} if fiche.is_empty() else fiche["etapes"][numero]
	func cle_de_l_etape() -> String: return "" if fiche.is_empty() else "%s/%s" % [fiche["id"], fiche["etapes"][numero]["id"]]
	func attend(_id: String) -> bool: return false
	func lignes_du_journal() -> Array[Dictionary]:
		return [{"etat": "en cours", "consigne": str(etape_en_cours().get("journal", ""))}] if not fiche.is_empty() else []


class FausseHistoire extends Node:
	var deroulement := FauxDeroulement.new()


class FauxCombatFinal extends Node:
	func en_cours() -> bool: return true


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	_nb += 1
	if not condition:
		_echecs += 1
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)


func _lancer() -> void:
	Catalogue.choisir_reglages("essai")
	await _toutes_les_etapes()
	await _par_la_porte_de_guerre()
	await _le_vrai_siege()
	_verifier(_nb >= 12, "tout a été vérifié : %d" % _nb)
	print("\n%s" % ("TOUT EST BON" if _echecs == 0 else "%d ÉCHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)


# Ce que l'écran montre en ce moment, "" si rien ne vient d'une autre carte.
func _de_travers(ecran: Node) -> String:
	ecran._poser_le_but()
	var but: Node3D = ecran._but if is_instance_valid(ecran._but) and not ecran._but.is_queued_for_deletion() else null
	var ou: String = ecran.endroit()
	var regle := RegEx.create_from_string("à \\d+ m, ")
	if but == null and regle.search(ou) == null:
		return ""
	return "%s : %s, « %s »" % [ecran._histoire.deroulement.cle_de_l_etape(), but.global_position if but != null else "sans repère", ou]


# La montagne entre le héros et le but : la porte de guerre d'abord, et l'objectif le dit.
func _par_la_porte_de_guerre() -> void:
	print("\n-- De l'autre côté de la montagne --")
	var carte := Node3D.new()
	root.add_child(carte)
	current_scene = carte
	var heros := Node3D.new()
	heros.add_to_group("joueur")
	carte.add_child(heros)
	var modele := GDScript.new()
	modele.source_code = "extends Node3D\nvar _porte := Vector2(-75.0, -203.0)\nfunc chez_lui(point: Vector3) -> bool:\n\treturn point.z < _porte.y\n"
	modele.reload()
	var pays: Node3D = modele.new()
	pays.add_to_group(&"pays_voisins")
	carte.add_child(pays)
	var histoire := FausseHistoire.new()
	root.add_child(histoire)
	var ecran := EcranHistoire.new()
	histoire.add_child(ecran)
	await process_frame
	ecran.set_process(false)
	var sauvegarde: Node = root.get_node("Sauvegarde")
	sauvegarde.carte = "essai"
	for cas: Array in [["12", 1, Vector3(105.0, 0.0, -365.0), true], ["12", 1, Vector3(-75.0, 0.0, -190.0), false], ["11", 0, Vector3(66.0, 0.0, -8.0), true],
			["11", 1, Vector3(-75.0, 0.0, -320.0), false]]:
		histoire.deroulement.fiche = Recit.trouver(cas[0])
		histoire.deroulement.numero = cas[1]
		heros.global_position = cas[2]
		ecran._poser_le_but()
		var but: Vector3 = ecran._but.global_position
		var a_la_porte := Vector2(but.x + 75.0, but.z + 203.0).length() < 1.0
		_verifier(a_la_porte == cas[3] and ("porte de guerre" in ecran.endroit().to_lower()) == cas[3],
			"quête %s, étape %d, de %s : %s (« %s »)" % [cas[0], cas[1], cas[2], "la porte d'abord" if cas[3] else "le but lui-même", ecran.endroit()])
	histoire.free()
	carte.free()


func _toutes_les_etapes() -> void:
	print("\n-- Toutes les étapes, dans chaque endroit --")
	var carte := Node3D.new()
	root.add_child(carte)
	current_scene = carte
	var heros := Node3D.new()
	heros.add_to_group("joueur")
	carte.add_child(heros)
	heros.global_position = ICI
	var histoire := FausseHistoire.new()
	root.add_child(histoire)
	var ecran := EcranHistoire.new()
	histoire.add_child(ecran)
	await process_frame
	ecran.set_process(false)
	var sauvegarde: Node = root.get_node("Sauvegarde")
	var avant := [sauvegarde.carte, sauvegarde.visite.duplicate(true)]
	var passage: Node = PassageMonde.de(heros)
	var mondes := PassageMonde.mondes().keys().filter(func(n: String) -> bool: return not n.begins_with("_"))
	var lieux := 0
	var sans_repere: Array[String] = []
	var ailleurs := {"une autre carte": [], "un autre monde": [], "le combat final": []}
	var essais := {"une autre carte": 0, "un autre monde": 0, "le combat final": 0}
	for fiche: Dictionary in Recit.quetes(Recit.DOSSIER):
		histoire.deroulement.fiche = fiche
		for i in fiche["etapes"].size():
			histoire.deroulement.numero = i
			var etape: Dictionary = fiche["etapes"][i]
			var sa_carte := str(etape.get("sur_la_carte", fiche.get("sur_la_carte", "essai")))
			sauvegarde.carte = sa_carte
			sauvegarde.visite = {"de": "essai", "vers": sa_carte} if sa_carte != "essai" else {}
			if sa_carte != "essai":
				essais["une autre carte"] += 1
				ailleurs["une autre carte"].append(_de_travers(ecran))
				continue
			var lieu: Variant = etape.get("repere") if etape.get("repere") is Array else etape.get("lieu")
			if lieu is Array:
				lieux += 1
				var ou: Variant = ecran.ou_aller()
				if not (ou is Vector3 and ou.is_equal_approx(Vector3(lieu[0], lieu[1], lieu[2]))):
					sans_repere.append(histoire.deroulement.cle_de_l_etape())
			for monde: String in mondes:
				passage.nom = monde
				passage.monde = heros  # un monde qui ne désigne rien
				essais["un autre monde"] += 1
				ailleurs["un autre monde"].append(_de_travers(ecran))
			passage.nom = ""
			passage.monde = null
			var combat := FauxCombatFinal.new()
			combat.add_to_group("boss_final")
			carte.add_child(combat)
			essais["le combat final"] += 1
			ailleurs["le combat final"].append(_de_travers(ecran))
			combat.free()
	_verifier(lieux >= 90 and sans_repere.is_empty(), "sur sa carte, chaque étape garde son repère : %d étapes %s" % [lieux, sans_repere.slice(0, 4)])
	for quoi: String in ailleurs:
		var fautes: Array = ailleurs[quoi].filter(func(f: String) -> bool: return f != "")
		_verifier(essais[quoi] >= 3 and fautes.is_empty(), "%s : aucun repère venu d'ailleurs (%d cas, %d de travers) %s" % [quoi, essais[quoi], fautes.size(), fautes.slice(0, 3)])
	sauvegarde.carte = avant[0]
	sauvegarde.visite = avant[1]
	histoire.free()
	carte.free()
	await process_frame


func _secondes(s: float) -> void:
	for i in roundi(s * 60.0):
		await physics_frame


func _attendre(carte: String) -> void:
	for i in 2400:
		await process_frame
		if current_scene != null and current_scene.scene_file_path == Cartes.CARTES[carte]["scene"] and get_first_node_in_group("prechauffage") == null:
			break
	await _secondes(1.5)


func _jusqu_a_l_etape(voulue: String) -> bool:
	var deroulement = Histoire.ici(current_scene).deroulement
	for i in 12:
		if deroulement.etape_en_cours().get("id", "") == voulue:
			return true
		deroulement.finir_etape(str(deroulement.etape_en_cours().get("id", "")))
	return false


func _le_vrai_siege() -> void:
	print("\n-- Le grand siège de la quête 11 --")
	var sauvegarde: Node = root.get_node("Sauvegarde")
	sauvegarde.chemin = FICHIER
	for fichier: String in [FICHIER, FICHIER + ".precedent"]:
		if FileAccess.file_exists(fichier):
			DirAccess.remove_absolute(fichier)
	Catalogue.choisir_reglages(Cartes.CARTES["essai"]["reglages"])
	change_scene_to_file(Cartes.CARTES["essai"]["scene"])
	await _attendre("essai")
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)
	Catalogue.forcer_systeme("quete_refaite_a_la_mort", false)
	Histoire.ici(current_scene).deroulement.preparer(11)
	await _secondes(1.0)
	var ecran: Node = EcranHistoire.ici(current_scene)
	_verifier(ecran.ou_aller() is Vector3, "sur la carte d'essai, la quête 11 montre où aller")
	_verifier(_jusqu_a_l_etape("nuit"), "l'étape de la nuit")
	if not sauvegarde.en_visite():
		sauvegarde.partir_en_visite("grand_siege")
	await _attendre("grand_siege")
	root.get_node("Joueur").personnage.immortel = true
	ecran = EcranHistoire.ici(current_scene)
	_verifier(sauvegarde.carte == "grand_siege" and ecran.etape_ici(), "au grand siège, l'étape se joue ici")
	var faute := _de_travers(ecran)
	_verifier(faute == "" and get_nodes_in_group(EcranHistoire.GROUPE_BUT).filter(func(n: Node) -> bool: return not n.is_queued_for_deletion()).is_empty(),
		"la nuit : ni repère, ni distance (%s)" % faute)
	_verifier("Tiens jusqu'à l'aube" in ecran.objectif_ecrit(), "l'objectif dit quoi faire : « %s », « %s »" % [ecran.objectif_ecrit(), ecran.endroit()])
	# L'aube : ce que l'étape attend est sur cette carte-ci, et c'est lui que le repère montre.
	var nuit: Node = current_scene.nuit
	nuit._poser_le_coffre()
	_verifier(_jusqu_a_l_etape("coffre"), "l'étape du coffre")
	await _secondes(0.5)
	_verifier(_montre(ecran, nuit.coffre.global_position), "l'aube : le repère est sur le coffre (%s, coffre en %s)" % [ecran.ou_aller(), nuit.coffre.global_position])
	_verifier(_jusqu_a_l_etape("roland"), "l'étape de la pierre")
	await _secondes(0.5)
	var pierre := current_scene.get_node_or_null("PierreDeRoland") as Node3D
	_verifier(pierre != null and _montre(ecran, pierre.global_position), "puis sur la pierre à graver (%s)" % [ecran.ou_aller()])


func _montre(ecran: Node, ou: Vector3) -> bool:
	var but: Variant = ecran.ou_aller()
	return but is Vector3 and but.distance_to(ou) < 1.0

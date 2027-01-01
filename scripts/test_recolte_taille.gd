extends SceneTree
## Ce que rapportent un arbre et un rocher selon leur taille, sur la carte d'essai :
##   godot --headless --fixed-fps 60 --path . --script res://scripts/test_recolte_taille.gd
## Trois tailles, un grand rapporte bien plus qu'un petit ; l'argent et l'effort ne bougent pas :
## la récolte a grossi, les prix ont baissé et les coûts ont monté d'autant. Les lignes
## « RECENSEMENT » et « CALCUL » donnent les chiffres de la carte.

const Arbres := preload("res://scripts/arbres.gd")
const Marchand := preload("res://scripts/marchand.gd")
const Metiers := preload("res://scripts/metiers.gd")
const Navigation := preload("res://scripts/navigation_ennemis.gd")
const DONNEES := "res://scripts/bdd/data/"

## Le repère : ce que valait la récolte avant les trois tailles. Quantité = hauteur × par_metre,
## bornée ; « cuivre » : ce que le marchand donnait d'une pièce. « couts » : ce qu'on payait alors.
const AVANT := {
	"buche": {"par_metre": 0.4, "min": 2, "max": 6, "cuivre": 16, "couts": {"etal": 6, "sol": 2, "lit": 4, "grande porte": 5}},
	"pierre": {"par_metre": 1.0, "min": 2, "max": 8, "cuivre": 16, "couts": {"mur du château": 5, "mur de maison": 2, "lustre": 4}},
}
## L'argent d'un arbre pris comme il vient ne monte pas de plus que ça ; ni celui des seuls grands.
const HAUSSE_PERMISE := 1.10
const HAUSSE_PERMISE_DES_GRANDS := 1.25
const TAILLES := ["petit", "moyen", "grand"]

var _nb := 0
var _echecs := 0
var _scene: Node
var _joueur: CharacterBody3D
var _sac: Inventaire
var _lignes: Array = []
var _moyennes := {}  # ressource -> [par arbre avant, par arbre après]


func _initialize() -> void:
	_lancer()


func _lancer() -> void:
	await process_frame
	var auto: Node = root.get_node("Sauvegarde")
	var chemin := "user://test_recolte_taille.json"
	for fichier in [chemin, chemin + ".precedent"]:
		if FileAccess.file_exists(fichier):
			DirAccess.remove_absolute(fichier)
	auto.chemin = chemin
	auto.demarrer()
	_scene = load("res://scenes/essai.tscn").instantiate()
	root.add_child(_scene)
	current_scene = _scene
	await _images(5)
	_joueur = _scene.get_node("Player")
	_sac = root.get_node("Joueur").inventaire
	for ennemi in get_nodes_in_group("ennemis"):
		ennemi.process_mode = Node.PROCESS_MODE_DISABLED
	while not Navigation.pour(_scene).est_prete():
		await _images(10)
	root.get_node("Debug").ligne_notee.connect(func(ligne: String) -> void: _lignes.append(ligne))
	_recenser("arbres", _scene.get_node("Bucheron"), Arbres.ARBRE)
	_recenser("rochers", _scene.get_node("Mineur"), Arbres.ROCHER)
	_tester_les_couts()
	_tester_les_quetes()
	await _tester_la_coupe("petit")
	await _tester_la_coupe("grand")
	auto.actif = false
	print("\nBilan : %d / %d tests réussis" % [_nb - _echecs, _nb])
	quit(1 if _echecs > 0 else 0)


func _verifier(condition: bool, intitule: String) -> void:
	_nb += 1
	if not condition:
		_echecs += 1
	print(("[OK]    " if condition else "[ECHEC] ") + intitule)


func _images(n: int) -> void:
	for i in n:
		await physics_frame
	await process_frame


func _secondes(s: float) -> void:
	await _images(int(s * Engine.physics_ticks_per_second))


func _lire(fichier: String) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(DONNEES + fichier))


func _corps(debut_du_nom: String) -> Array:
	return _scene.find_children(debut_du_nom + "*", "StaticBody3D", true, false).filter(
		func(corps: StaticBody3D) -> bool: return corps.has_node("Collision"))


func _moyenne(nombres: Array) -> float:
	return 0.0 if nombres.is_empty() else nombres.reduce(func(somme: float, n: float) -> float: return somme + n, 0.0) / nombres.size()


# Combien de chaque taille, ce qu'ils donnent, et l'argent d'une récolte avant et après.
func _recenser(quoi: String, metier: Node, debut_du_nom: String) -> void:
	print("\n-- Les %s de la carte, par taille --" % quoi)
	var corps := _corps(debut_du_nom)
	var avant: Dictionary = AVANT[metier.ressource]
	var par_quantite := {}  # quantité -> [hauteurs]
	var quantites: Array = []
	var anciennes: Array = []
	for c: StaticBody3D in corps:
		var hauteur := Arbres.hauteur(c)
		var quantite: int = metier.buches_de(c)
		par_quantite.get_or_add(quantite, []).append(hauteur)
		quantites.append(float(quantite))
		anciennes.append(float(clampi(roundi(hauteur * float(avant["par_metre"])), int(avant["min"]), int(avant["max"]))))
	var donnees := par_quantite.keys()
	donnees.sort()
	_verifier(donnees.size() == 3, "trois tailles de %s sur la carte, qui donnent %s %s" % [quoi, donnees, metier.recolte])
	for rang in donnees.size():
		var hauteurs: Array = par_quantite[donnees[rang]]
		print("RECENSEMENT %s : %d %s donnent %d %s, de %.1f à %.1f m de haut" % [quoi, hauteurs.size(),
			TAILLES[rang] + "s" if donnees.size() == 3 else "", donnees[rang], metier.recolte, hauteurs.min(), hauteurs.max()])
	if donnees.size() != 3:
		return
	_verifier(donnees[2] >= 3 * donnees[0] and donnees[1] > donnees[0] and donnees[2] > donnees[1],
		"un grand rapporte bien plus qu'un petit : %d, %d, %d" % donnees)
	_verifier(donnees == TAILLES.map(func(taille: String) -> int: return int(metier.reglages["%ss_%s" % [metier.ressource, taille]])),
		"ce sont les quantités des réglages")
	_verifier(donnees[2] <= _sac.pile_max(metier.ressource), "la récolte d'un grand tient dans une case du sac (%d par case)" % _sac.pile_max(metier.ressource))

	# L'argent : toute la carte prise comme elle vient, puis les seuls grands.
	var cuivre := Marchand.prix_rachat(metier.ressource)
	var grands := range(corps.size()).filter(func(i: int) -> bool: return int(quantites[i]) == donnees[2])
	var ancien_des_grands := _moyenne(grands.map(func(i: int) -> float: return anciennes[i])) * int(avant["cuivre"])
	var ancien := _moyenne(anciennes) * int(avant["cuivre"])
	var neuf := _moyenne(quantites) * cuivre
	_moyennes[metier.ressource] = [_moyenne(anciennes), _moyenne(quantites)]
	print("CALCUL %s, pris comme ils viennent : avant %.2f %s à %d cuivre = %.1f cuivre ; après %.2f à %d cuivre = %.1f cuivre (%+.0f %%)" % [
		quoi, _moyenne(anciennes), metier.recolte, avant["cuivre"], ancien, _moyenne(quantites), cuivre, neuf, (neuf / ancien - 1.0) * 100.0])
	print("CALCUL %s, les %d grands seulement : avant %.1f cuivre chacun ; après %.1f cuivre (%+.0f %%)" % [
		quoi, grands.size(), ancien_des_grands, float(donnees[2] * cuivre), (donnees[2] * cuivre / ancien_des_grands - 1.0) * 100.0])
	var temps: float = 4.0 * float(metier.reglages["duree_coup"]) + float(metier.reglages["delai_impact"])
	print("CALCUL %s, par minute de coups (%.1f s l'un, sans la marche) : avant %.0f cuivre, après %.0f ; les grands seulement : avant %.0f, après %.0f" % [
		quoi, temps, ancien * 60.0 / temps, neuf * 60.0 / temps, ancien_des_grands * 60.0 / temps, donnees[2] * cuivre * 60.0 / temps])
	_verifier(neuf <= ancien * HAUSSE_PERMISE, "l'argent d'une récolte ne monte pas : %.1f cuivre, %.1f avant" % [neuf, ancien])
	_verifier(donnees[2] * cuivre <= ancien_des_grands * HAUSSE_PERMISE_DES_GRANDS,
		"ni celui des seuls grands : %d cuivre, %.1f avant" % [donnees[2] * cuivre, ancien_des_grands])


# Ce qui se paie en bûches et en pierres demande autant d'arbres et de rochers qu'avant.
func _tester_les_couts() -> void:
	print("\n-- Les coûts ont suivi --")
	if _moyennes.size() < 2:
		_verifier(false, "pas de moyenne : les trois tailles manquent")
		return
	var construction: Dictionary = _lire("construction.json")["couts"]
	var chateau := _lire("chateau_cassable.json")
	var couts := {
		"buche": {"etal": int(_lire("horloge_du_monde.json")["pillage"]["rebatir"]), "sol": int(construction["sol"]["buche"]),
			"lit": int(construction["lit"]["buche"]), "grande porte": int(chateau["portes"]["GrandePorte"]["reparer"])},
		"pierre": {"mur du château": int(chateau["mur"]["par_coup"]), "mur de maison": int(construction["mur"]["pierre"]),
			"lustre": int(construction["lustre"]["pierre"])},
	}
	for ressource: String in couts:
		for nom: String in couts[ressource]:
			var ancien: float = float(AVANT[ressource]["couts"][nom]) / _moyennes[ressource][0]
			var neuf: float = float(couts[ressource][nom]) / _moyennes[ressource][1]
			_verifier(neuf >= ancien and neuf <= ancien * 1.25, "%s : %d %s, soit %.2f récoltes ; %.2f avant" % [
				nom, couts[ressource][nom], ressource, neuf, ancien])
	for recette: Dictionary in Metiers.reglages("forgeron")["recettes"]:
		for ressource: String in couts:
			var voulu := int(recette["matieres"].get(ressource, 0))
			_verifier(voulu <= _sac.pile_max(ressource), "forge, de %s à %s : %d %s, une case du sac au plus" % [
				recette["de"], recette["vers"], voulu, ressource])


# Les étapes de l'histoire qui demandent du bois ou de la pierre se finissent toujours.
func _tester_les_quetes() -> void:
	print("\n-- Les quêtes se finissent --")
	var etapes := {}
	for etape: Dictionary in _lire("essai/histoire/12_le_visiteur.json")["etapes"]:
		etapes[etape["id"]] = etape
	var construction: Dictionary = _lire("construction.json")["couts"]
	# La forge : ce qu'Isaure donne paie la première recette.
	var recette: Dictionary = Metiers.reglages("forgeron")["recettes"].filter(func(r: Dictionary) -> bool:
		return r["de"] == "commun" and r["vers"] == "peu_commun")[0]
	var don: Dictionary = etapes["forge"]["en_chemin"]["donne"]
	_verifier(recette["matieres"].keys().all(func(id: String) -> bool: return int(don.get(id, 0)) >= int(recette["matieres"][id])),
		"forge : le don couvre la recette (%s pour %s)" % [don, recette["matieres"]])
	# La maison : le don paie un sol et un lit, et entre dans un sac neuf.
	don = etapes["maison"]["en_chemin"]["donne"]
	var voulu := int(construction["sol"]["buche"]) + int(construction["lit"]["buche"])
	_verifier(int(don["buche"]) >= voulu, "maison : %d bûches données, un sol et un lit en coûtent %d" % [don["buche"], voulu])
	_verifier(don.keys().all(func(id: String) -> bool: return int(don[id]) <= _sac.pile_max(id)), "maison : chaque don tient dans une case")
	# La brèche : les quatre rochers les plus proches du mur la referment.
	var mineur: Node = _scene.get_node("Mineur")
	var lieu := Vector3(etapes["breche"]["lieu"][0], 0.0, etapes["breche"]["lieu"][2])
	var rochers := _corps(Arbres.ROCHER)
	rochers.sort_custom(func(a: Node3D, b: Node3D) -> bool:
		return a.global_position.distance_to(lieu) < b.global_position.distance_to(lieu))
	var proches := 0
	for rocher: StaticBody3D in rochers.slice(0, 4):
		proches += mineur.buches_de(rocher)
	var breche := int(etapes["breche"]["coups"]) * int(_lire("chateau_cassable.json")["mur"]["par_coup"])
	_verifier(breche <= proches and breche <= _sac.pile_max("pierre"),
		"brèche : %d pierres à poser, les quatre rochers les plus proches en donnent %d" % [breche, proches])
	# L'étal : un grand arbre, ou deux moyens.
	var bucheron: Node = _scene.get_node("Bucheron")
	var etal := int(_lire("horloge_du_monde.json")["pillage"]["rebatir"])
	_verifier(etal <= int(bucheron.reglages.get("buches_grand", 0)) and etal <= 2 * int(bucheron.reglages.get("buches_moyen", 0)),
		"étal : %d bûches, un grand arbre ou deux moyens" % etal)


# Un arbre de cette taille, coupé pour de bon : le sac, le message et le journal disent la quantité.
func _tester_la_coupe(taille: String) -> void:
	print("\n-- Couper un %s arbre --" % taille)
	var bucheron: Node = _scene.get_node("Bucheron")
	if not bucheron.has_method("taille_de"):
		_verifier(false, "le bûcheron ne connaît pas les tailles")
		return
	var voulu := int(bucheron.reglages["buches_" + taille])
	var arbres := _corps(Arbres.ARBRE).filter(func(arbre: StaticBody3D) -> bool: return bucheron.taille_de(arbre) == taille)
	arbres.sort_custom(func(a: Node3D, b: Node3D) -> bool: return a.global_position.length() < b.global_position.length())
	for arbre: StaticBody3D in arbres.slice(0, 6):
		_joueur.global_position = arbre.global_position + Vector3(Arbres.rayon_tronc(arbre) + 0.8, 0.3, 0.0)
		_joueur.velocity = Vector3.ZERO
		await _secondes(0.6)
		var avant := _sac.compter("buche")
		_lignes.clear()
		if not bucheron.couper(arbre):
			continue
		await _secondes(float(bucheron.reglages["duree_coup"]) * 4.0 + float(bucheron.reglages["delai_impact"])
			+ float(bucheron.reglages["duree_chute"]) + 0.5)
		if Arbres.est_debout(arbre):  # dérangé pendant la coupe : un autre
			bucheron.interrompre()
			continue
		_verifier(_sac.compter("buche") - avant == voulu, "%s, %.1f m : %d bûches dans le sac" % [
			arbre.name, Arbres.hauteur(arbre), _sac.compter("buche") - avant])
		var au_journal := _lignes.filter(func(ligne: String) -> bool: return ligne.begins_with("[metier] coupé "))
		_verifier(au_journal.size() == 1 and au_journal[0].ends_with(", %s : %d bûche(s)" % [taille, voulu]),
			"le journal dit la taille et la quantité : %s" % [au_journal])
		_verifier(_lignes.any(func(ligne: String) -> bool:
			return ligne.begins_with("[butin] coupé : buche") and ligne.ends_with("×%d" % voulu)), "et le bois reçu")
		return
	_verifier(false, "aucun %s arbre ne s'est laissé couper" % taille)

extends SceneTree
## =============================================================================
## test_exemplaires.gd — Un numéro par objet, sans jamais toucher aux objets
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_exemplaires.gd
## Voir exemplaires.gd. La partie s'écrit et se relit pour de vrai, comme dans le
## jeu, dans un fichier à part. Sans --debug : les numéros n'en dépendent pas.

const Butin := preload("res://scripts/butin.gd")
const Cartes := preload("res://scripts/cartes.gd")
const PARTIE := "user://test_exemplaires.json"
const REGISTRE := "user://test_exemplaires_objets.json"
const ARCHIVE := "user://test_exemplaires_objets_finis.jsonl"
const EPEE := "epee:rare:7:force"
const HACHE := "hache:rare:7:force"

var _nb := 0
var _tout_perdre := false  # la règle de Jeanzantest, allumée avant chaque ouverture
var _echecs := 0
var _auto: Node
var _joueur: Node
var _registre: Node
var _sac: Inventaire
var _coffre: Inventaire


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	_auto = root.get_node("Sauvegarde")
	_joueur = root.get_node("Joueur")
	_registre = root.get_node("Exemplaires")
	_sac = _joueur.inventaire
	_coffre = _auto.coffre
	_auto.chemin_carnet = "user://test_exemplaires_manches.cfg"
	_nettoyer()
	# Comme avec --sauvegarde= : ouvrir une carte relit sa partie, la fermer l'écrit.
	_auto._autre_chemin = PARTIE
	_auto._automatique = true

	await _ouvrir("essai")
	await _tester_le_depart()
	await _tester_les_mouvements()
	await _tester_deux_pareils()
	await _tester_les_emplacements()
	await _tester_ce_qui_n_est_pas_note()
	await _tester_la_mort()
	await _tester_le_registre_abime()
	await _tester_une_ancienne_sauvegarde()
	await _tester_une_cle_refaite()
	await _tester_tout_perdre()
	await _mesurer()
	await _tester_la_carte_de_jeu()

	await _fermer()
	_nettoyer()
	print("\nBilan : %d / %d tests réussis" % [_nb - _echecs, _nb])
	quit(1 if _echecs > 0 else 0)


# --- Outils --------------------------------------------------------------------------

func _verifier(condition: bool, intitule: String) -> void:
	_nb += 1
	if not condition:
		_echecs += 1
	print(("[OK]    " if condition else "[ECHEC] ") + intitule)


func _images(n: int) -> void:
	for i in n:
		await process_frame


func _attendre_la_carte() -> void:
	for i in 900:
		await process_frame
		if current_scene != null and current_scene.is_node_ready() and i > 10:
			break
	for groupe in ["postes_ennemis", "vagues"]:
		for noeud in get_nodes_in_group(groupe):
			noeud.process_mode = Node.PROCESS_MODE_DISABLED
	for ennemi in get_nodes_in_group("ennemis"):
		ennemi.process_mode = Node.PROCESS_MODE_DISABLED
	await _images(5)


func _ouvrir(carte: String) -> void:
	if _tout_perdre:  # lu dès l'ouverture, quand la partie porte la marque d'un combat quitté
		Catalogue.choisir_reglages(Cartes.CARTES[carte]["reglages"])
		Catalogue.forcer_systeme("tout_perdu_a_la_mort", true)
	change_scene_to_file(Cartes.CARTES[carte]["scene"])
	await _attendre_la_carte()


func _fermer() -> void:
	change_scene_to_file(Cartes.ACCUEIL)
	for i in 300:
		await process_frame
		if current_scene != null and current_scene.scene_file_path == Cartes.ACCUEIL:
			break
	await _images(3)


func _rouvrir() -> void:
	await _fermer()
	await _ouvrir("essai")


func _enregistrer() -> void:
	_auto.demander_sauvegarde()
	await _images(3)


func _nettoyer() -> void:
	for nom in DirAccess.get_files_at("user://"):
		if nom.begins_with("test_exemplaires"):
			DirAccess.remove_absolute("user://" + nom)


func _ecrire(fichier: String, texte: String) -> void:
	var sortie := FileAccess.open(fichier, FileAccess.WRITE)
	sortie.store_string(texte)
	sortie.close()


func _lire(fichier: String) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(fichier))


# Tout ce que le jeu compte, sans passer par exemplaires.gd : lieu -> clé -> nombre.
func _objets() -> Dictionary:
	var tout := {"porté": _joueur.personnage.equipement.vers_dictionnaire(), "sac": _sac.vers_dictionnaire(),
		"coffre": _coffre.vers_dictionnaire(), "sol": {}, "marchand": {}}
	for pile in _auto.au_sol:
		tout["sol"][pile["cle"]] = tout["sol"].get(pile["cle"], 0) + pile["quantite"]
	for vente in _joueur.marchand.rachats:
		tout["marchand"][vente["cle"]] = tout["marchand"].get(vente["cle"], 0) + vente["quantite"]
	return tout


# Ce qui change d'un relevé de _objets() à l'autre, une ligne par lieu et par objet.
func _ecarts(avant: Dictionary, apres: Dictionary) -> Array:
	var lignes := []
	for lieu: String in avant:
		for cle: String in avant[lieu].merged(apres[lieu]):
			if avant[lieu].get(cle) != apres[lieu].get(cle):
				lignes.append("%s, %s : %s devient %s" % [lieu, cle, avant[lieu].get(cle, "rien"), apres[lieu].get(cle, "rien")])
	return lignes


func _tries(numeros: Array) -> Array:
	var copie := numeros.duplicate()
	copie.sort()
	return copie


# Ferme et rouvre la partie. _vider_tout() a aussi fait disparaître la longue-vue : objet divin,
# elle revient au sac à l'ouverture (#1060), avec un numéro neuf. Elle et rien d'autre ; la fois
# d'après, plus rien ne change. Renvoie son numéro.
func _rouvrir_et_comparer(quand: String) -> int:
	var objets := _objets()
	var numeros: Array = _registre.numeros()
	_verifier(not objets["sac"].has("longue_vue") and not objets["porté"].has("longue_vue"), "témoin : la longue-vue a disparu avec le reste")
	await _rouvrir()
	var ecarts := _ecarts(objets, _objets())
	_verifier(ecarts == ["sac, longue_vue : rien devient 1"], "%s : mêmes objets, la longue-vue en plus %s" % [quand, ecarts])
	var neufs: Array = _registre.numeros().filter(func(n: int) -> bool: return not n in numeros)
	_verifier(numeros.all(func(n: int) -> bool: return n in _registre.numeros()) and neufs.size() == 1
		and neufs == _registre.numeros("longue_vue", "sac") and neufs[0] > numeros.max(),
		"%s : mêmes numéros, un seul neuf, le sien %s" % [quand, neufs])
	objets = _objets()
	numeros = _registre.numeros()
	await _rouvrir()
	_verifier(_ecarts(objets, _objets()).is_empty() and _tries(_registre.numeros()) == _tries(numeros),
		"%s encore une fois : plus rien ne change %s" % [quand, _ecarts(objets, _objets())])
	return neufs[0] if neufs.size() == 1 else 0


# "" ou la première différence entre les numéros et ce que le jeu compte.
func _faute() -> String:
	var objets := _objets()
	var attendus := 0
	for emplacement: String in objets["porté"]:
		attendus += 1
		var numero: int = _registre.numero_porte(emplacement)
		if numero == 0 or _registre.fiche(numero)["cle"] != objets["porté"][emplacement]:
			return "%s : #%d" % [emplacement, numero]
	for lieu: String in ["sac", "coffre", "sol", "marchand"]:
		for cle: String in objets[lieu]:
			var nombre: int = objets[lieu][cle] if int(Catalogue.obtenir_objet(cle)["pile_max"]) == 1 else 0
			attendus += nombre
			if _registre.numeros(cle, lieu).size() != nombre:
				return "%s, %s : %s pour %d" % [lieu, cle, _registre.numeros(cle, lieu), nombre]
	var tous: Array = _registre.numeros()
	var uniques := {}
	for numero in tous:
		uniques[numero] = true
	if tous.size() != attendus or uniques.size() != attendus:
		return "%d objets, %d fiches, %d numéros" % [attendus, tous.size(), uniques.size()]
	return ""


func _d_accord(quand: String) -> void:
	var faute := _faute()
	_verifier(faute == "", "%s : chaque objet a son numéro%s" % [quand, "" if faute == "" else " — " + faute])


func _etapes(numero: int) -> Array:
	return _registre.fiche(numero).get("histoire", []).map(func(etape: Dictionary) -> String: return etape["quoi"])


func _ou(numero: int) -> String:
	return _registre.fiche(numero).get("lieu", "?")


func _case(sac: Inventaire, cle: String) -> int:
	return sac.cases().find_custom(func(pile: Dictionary) -> bool: return pile.get("cle") == cle)


func _vider_tout() -> void:
	_sac.vider()
	_coffre.vider()
	_auto.au_sol.clear()
	_joueur.marchand.rachats.clear()
	await _enregistrer()


# --- Les essais ----------------------------------------------------------------------

func _tester_le_depart() -> void:
	print("\n-- Partie neuve --")
	_verifier(root.get_node("Debug").module("log") == null, "sans --debug")
	_d_accord("au départ")
	_sac.ajouter("epee")
	_joueur.equiper("arme", "epee")
	_verifier(_registre.numero_porte("arme") > 0, "l'arme portée est #%d" % _registre.numero_porte("arme"))
	_joueur.desequiper("arme")
	_sac.ajouter("potion_vie", 3)
	await _enregistrer()
	_verifier(_registre.numeros("potion_vie").is_empty(), "une potion n'a pas de numéro")
	_verifier(FileAccess.file_exists(REGISTRE), "le registre est écrit avec la partie")
	_verifier(FileAccess.get_file_as_string(ARCHIVE).contains("registre commencé"), "l'archive dit depuis quand")
	_verifier(not FileAccess.get_file_as_string(PARTIE).contains("numero"), "rien de neuf dans la sauvegarde")
	_verifier(_registre.fiche(999).is_empty() and _registre.numero_porte("nulle part") == 0, "numéro inconnu : rien")


func _tester_les_mouvements() -> void:
	print("\n-- Le même numéro, où qu'il aille --")
	await _vider_tout()
	var fouille: Node = current_scene.get_node("ButinJoueur")
	var corps: Node3D = load("res://scenes/ennemi.tscn").instantiate()
	corps.id_pnj = "squelette_guerrier"
	corps.process_mode = Node.PROCESS_MODE_DISABLED
	current_scene.add_child(corps)
	corps.global_position = current_scene.get_node("Player").global_position + Vector3(1.0, 0.0, 0.0)
	corps.subir_degats(1000000)
	corps.butin = {"id": "hache", "rarete": "legendaire", "quantite": 1}
	_verifier(fouille.fouiller(corps), "le corps est fouillé")
	corps.free()
	# Le jeu peut donner un objet plus utile que la hache : on suit celui qu'il a donné.
	var cle: String = _sac.vers_dictionnaire().keys()[0]
	var id := cle.get_slice(":", 0)
	var place: String = Equipement.emplacements_pour(Catalogue.obtenir_objet(cle)["emplacement"])[0]
	var numeros: Array = _registre.numeros(cle)
	_verifier(numeros.size() == 1 and _ou(numeros[0]) == "sac", "ramassée : %s %s" % [cle, numeros])
	var n: int = numeros[0]
	var naissance: Dictionary = _registre.fiche(n)["histoire"][0]
	_verifier(naissance["quoi"] == "ramassé" and "squelette_guerrier" in naissance["detail"],
		"d'où elle vient : %s" % naissance["detail"])

	_sac.ajouter(id)
	_joueur.equiper(place, id)
	var ancienne: int = _registre.numero_porte(place)
	_joueur.equiper(place, cle)
	_verifier(_registre.numero_porte(place) == n and _ou(ancienne) == "sac", "équipée, l'ancienne #%d va au sac" % ancienne)
	_d_accord("équipée")
	_joueur.desequiper(place)
	_verifier(_ou(n) == "sac" and _registre.numero_porte(place) == 0, "retirée")

	var sol: Node = current_scene.get_node("Essais/ObjetsAuSol")
	_verifier(sol.jeter(_case(_sac, cle), cle) and _ou(n) == "sol", "jetée")
	_d_accord("jetée")
	var objet: Node3D = sol._objets()[-1]
	objet.global_position = current_scene.get_node("Player").global_position
	_verifier(sol.fouiller(objet) and _ou(n) == "sac", "reprise au sol")

	var fenetre: Node = current_scene.find_children("*", "StaticBody3D", true, false).filter(
		func(s: Node) -> bool: return s.get("fenetre") != null)[0].fenetre
	fenetre.ouvrir()
	fenetre._envoyer(_case(_sac, cle), _sac, _coffre)
	_verifier(_ou(n) == "coffre", "rangée au coffre")
	_d_accord("au coffre")
	fenetre._envoyer(_case(_coffre, cle), _coffre, _sac)
	fenetre.fermer()
	_verifier(_ou(n) == "sac", "reprise au coffre")

	var boutique: Node = current_scene.get_node("Boutique")
	boutique.ouvrir(get_nodes_in_group("pnj_amicaux").filter(
		func(p: Node) -> bool: return p.id_pnj == "pnj_marchand")[0])
	boutique._vendre(cle)
	_verifier(_ou(n) == "marchand" and not _sac.possede(cle), "vendue")
	_d_accord("vendue")
	boutique._reprendre(cle, 0)
	_verifier(_ou(n) == "sac" and _sac.compter(cle) == 1, "rachetée")
	var cle_ancienne: String = _registre.fiche(ancienne)["cle"]
	boutique._proteger(cle_ancienne, true)
	boutique._vendre_tout()
	_verifier(_ou(n) == "marchand" and _ou(ancienne) == "sac", "tout vendu, sauf l'ancienne, protégée")
	_verifier(not _etapes(ancienne).has("protégé de la vente"), "protéger ne la déplace pas : %s" % [_etapes(ancienne)])
	_d_accord("tout vendu")
	boutique._reprendre(cle, 0)
	boutique._proteger(cle_ancienne, false)
	boutique.fermer()
	var attendues := ["ramassé", "équipé", "retiré", "jeté", "ramassé", "rangé", "repris", "vendu", "racheté",
		"vendu", "racheté"]
	_verifier(_etapes(n) == attendues, "son histoire : %s" % [_etapes(n)])

	_joueur.equiper(place, cle)
	await _rouvrir_et_comparer("partie fermée puis rouverte")
	_verifier(_registre.numero_porte(place) == n and _etapes(n) == attendues + ["équipé"],
		"toujours #%d, même histoire" % n)
	_verifier(_ou(ancienne) == "sac", "et l'autre toujours #%d" % ancienne)
	_d_accord("rouverte")


func _tester_deux_pareils() -> void:
	print("\n-- Deux objets pareils --")
	await _vider_tout()
	for i in 2:
		_sac.ajouter(EPEE)
		root.get_node("Debug").noter_objet("reçu", EPEE)
	var deux: Array = _registre.numeros(EPEE)
	_verifier(deux.size() == 2 and deux[0] != deux[1], "deux numéros : %s" % [deux])
	_sac.gagner_pieces(100000)
	_verifier(_joueur.marchand.vendre(EPEE, _sac) == "", "une vendue")
	root.get_node("Debug").noter_objet("vendu", EPEE)
	_verifier(_ou(deux[0]) == "marchand" and _ou(deux[1]) == "sac", "la plus ancienne est partie")
	_verifier(_joueur.marchand.reprendre(0, _sac) == "", "rachetée")
	root.get_node("Debug").noter_objet("racheté", EPEE)
	_verifier(_registre.numeros(EPEE, "sac") == deux, "les deux mêmes : %s" % [_registre.numeros(EPEE)])
	_joueur.equiper("arme", EPEE)
	_verifier(_registre.numeros(EPEE).size() == 2 and _registre.numero_porte("arme") in deux, "une portée, une au sac")
	_d_accord("deux pareils")


func _tester_les_emplacements() -> void:
	print("\n-- Seize emplacements --")
	for emplacement: String in _joueur.personnage.equipement.vers_dictionnaire():
		_joueur.desequiper(emplacement)
	await _vider_tout()
	var emplacements := Equipement.emplacements()
	var portes := {}
	for emplacement: String in emplacements:
		var sorte: String = Catalogue.lister_emplacements().filter(
			func(e: Dictionary) -> bool: return e["id"] == emplacement)[0]["accepte"]
		var id: String = Catalogue.filtrer_objets(
			func(o: Dictionary) -> bool: return o["emplacement"] == sorte)[0]["id"]
		_sac.ajouter(id)
		root.get_node("Debug").noter_objet("reçu", id)
		_joueur.equiper(emplacement, id)
		portes[emplacement] = _registre.numero_porte(emplacement)
	var differents := {}
	for numero in portes.values():
		differents[numero] = true
	_verifier(emplacements.size() == 16 and differents.size() == 16 and not differents.has(0),
		"16 emplacements remplis, 16 numéros : %s" % [portes.values()])
	_d_accord("tout porté")
	var longue_vue: int = await _rouvrir_et_comparer("rouverte")
	_verifier(emplacements.all(
		func(e: String) -> bool: return _registre.numero_porte(e) == portes[e]), "rouverte : les mêmes, à la même place")
	for emplacement: String in emplacements:
		_joueur.desequiper(emplacement)
	var au_sac: Array = _registre.numeros("", "sac")
	au_sac.sort()
	var tous: Array = portes.values() + [longue_vue]
	tous.sort()
	_verifier(au_sac == tous, "tout retiré : les mêmes, dans le sac, avec la longue-vue")
	_d_accord("tout retiré")


func _tester_ce_qui_n_est_pas_note() -> void:
	print("\n-- Mouvements que personne ne note --")
	await _vider_tout()
	_sac.ajouter("casque")
	_verifier(_registre.numeros("casque").is_empty(), "pas encore de numéro")
	await _enregistrer()
	var n: int = _registre.numeros("casque")[0]
	_verifier(_etapes(n) == ["déjà là"], "rattrapé à la sauvegarde : #%d" % n)
	root.get_node("Debug").noter_objet("protégé de la vente", "casque")  # n'est pas la raison du déplacement
	_sac.envoyer(_case(_sac, "casque"), _coffre)
	await _enregistrer()
	_verifier(_ou(n) == "coffre" and _etapes(n) == ["déjà là", "déplacé"], "déplacé sans un mot : suivi quand même")
	_coffre.vider()
	await _enregistrer()
	_verifier(_ou(n) == "" and _etapes(n).back() == "disparu", "disparu : sa fiche reste")
	_verifier(FileAccess.get_file_as_string(ARCHIVE).count("\"numero\":%d," % n) == 1, "une ligne et une seule dans l'archive")
	_sac.ajouter("dague", 1000)
	await _enregistrer()
	_verifier(_registre.numeros("dague").size() == 200 and _sac.compter("dague") == 1000,
		"mille dagues : 200 numéros au plus, quantité intacte")
	_sac.vider()
	await _enregistrer()
	_d_accord("après tout ça")


func _tester_la_mort() -> void:
	print("\n-- Mort (équipement perdu, coffre gardé) --")
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)
	Catalogue.forcer_systeme("quete_refaite_a_la_mort", false)
	Catalogue.forcer_systeme("equipement_perdu_a_la_mort", true)
	await _vider_tout()
	_coffre.ajouter(EPEE)
	_sac.ajouter(HACHE)
	await _enregistrer()
	_joueur.equiper("arme", HACHE)
	_sac.ajouter("casque")
	_joueur.marchand.rachats.push_front({"cle": "dague", "quantite": 1, "prix": 3})
	await _enregistrer()
	var au_coffre: Array = _registre.numeros(EPEE, "coffre")
	var perdus := [_registre.numero_porte("arme"), _registre.numeros("casque")[0],
		_registre.numeros("dague", "marchand")[0]]
	var coffre_avant := _coffre.vers_dictionnaire()
	_joueur.personnage.definir_pv(0)
	var retour := current_scene.get_node("Player/RetourAuSpawn")
	for i in 100000:
		await process_frame
		if not retour.en_cours() and _joueur.personnage.est_vivant():
			break
	await _enregistrer()
	_verifier(_coffre.vers_dictionnaire() == coffre_avant and _registre.numeros(EPEE, "coffre") == au_coffre,
		"le coffre garde %s, toujours %s" % [EPEE, au_coffre])
	_verifier(perdus.all(func(n: int) -> bool: return _ou(n) == "" and _etapes(n).back() == "perdu"),
		"ce qui est perdu garde sa fiche : %s" % [perdus])
	_verifier(perdus.all(func(n: int) -> bool: return not _registre.numeros().has(n)), "et n'est plus au joueur")
	var arme: int = _registre.numero_porte("arme")
	_verifier(arme == 0 or arme > perdus.max(), "l'arme de départ est une autre : #%d" % arme)
	_d_accord("après la mort")
	await _rouvrir()
	_verifier(_registre.numeros(EPEE, "coffre") == au_coffre, "rouverte : le coffre aussi")
	_d_accord("rouverte")


func _tester_le_registre_abime() -> void:
	print("\n-- Registre effacé ou abîmé --")
	_sac.ajouter(EPEE)
	_sac.ajouter("potion_vie", 5)
	_auto.au_sol.append({"cle": "casque", "quantite": 1, "position": [100.0, 5.0, 0.0]})
	_joueur.marchand.rachats.push_front({"cle": "dague", "quantite": 1, "prix": 3})
	await _enregistrer()
	_d_accord("avant")
	var bon := FileAccess.get_file_as_string(REGISTRE)
	var double := _lire(REGISTRE)
	double["objets"].append(double["objets"][0].duplicate(true))
	double["objets"].append_array(["?", null, {}, {"numero": -3, "cle": EPEE, "lieu": "sac", "histoire": []},
		{"numero": "9", "cle": EPEE, "lieu": "sac", "histoire": []}, {"numero": 1e300, "cle": EPEE, "lieu": "sac", "histoire": []},
		{"numero": 5000, "cle": EPEE, "lieu": "lune", "histoire": []}, {"numero": 5001, "cle": "?", "lieu": "sac", "histoire": [3]}])
	var cas := {"effacé": null, "vide": "", "coupé en deux": bon.left(bon.length() / 2), "pas un registre": "[1, 2]",
		"sans objets": "{\"version\":1,\"dernier\":4}", "fiches abîmées, en double ou en trop": JSON.stringify(double)}
	for nom: String in cas:
		await _fermer()
		var dernier := 0
		for numero in JSON.parse_string(FileAccess.get_file_as_string(REGISTRE))["objets"]:
			dernier = maxi(dernier, int(numero["numero"]))
		if cas[nom] == null:
			DirAccess.remove_absolute(REGISTRE)
		else:
			_ecrire(REGISTRE, cas[nom])
		var partie: Dictionary = _lire(PARTIE)
		await _ouvrir("essai")
		await _enregistrer()
		var ecrite: Dictionary = _lire(PARTIE)
		_verifier(ecrite["partie"]["joueur"]["inventaire"] == partie["partie"]["joueur"]["inventaire"]
			and ecrite["partie"]["joueur"]["personnage"]["equipement"] == partie["partie"]["joueur"]["personnage"]["equipement"]
			and ecrite["partie"]["joueur"]["marchand"]["rachats"] == partie["partie"]["joueur"]["marchand"]["rachats"]
			and _au_sol(ecrite) == _au_sol(partie)
			and ecrite["compte"] == partie["compte"], "%s : pas un objet de plus ni de moins" % nom)
		_d_accord(nom)
		if nom.begins_with("fiches"):
			_verifier(_registre.numeros().has(int(double["objets"][0]["numero"])), "les fiches saines sont gardées")
		else:
			_verifier(_registre.numeros().min() > dernier, "de nouveaux numéros, à partir de #%d (avant : #%d)"
				% [_registre.numeros().min(), dernier])


# Sans la place : un objet affiché se pose par terre.
func _au_sol(lue: Dictionary) -> Array:
	return lue["partie"].get("au_sol", []).map(func(f: Dictionary) -> Array: return [f["cle"], f["quantite"]])


func _tester_une_ancienne_sauvegarde() -> void:
	print("\n-- Ancienne sauvegarde, sans registre --")
	var avant := _objets()
	await _fermer()
	for nom in DirAccess.get_files_at("user://"):
		if nom.begins_with("test_exemplaires_objets"):
			DirAccess.remove_absolute("user://" + nom)
	var partie := _lire(PARTIE)
	partie["partie"].erase("places_sac")
	_ecrire(PARTIE, JSON.stringify(partie))
	await _ouvrir("essai")
	_verifier(_objets() == avant, "mêmes objets")
	_d_accord("ancienne sauvegarde")
	var n: int = _registre.numeros(EPEE, "coffre")[0]
	_verifier(_etapes(n) == ["déjà là"], "« déjà là » : #%d" % n)


# Une partie d'avant les caractéristiques : « epee:rare:7 » devient « epee:rare:7:force »
# à la relecture. C'est le même objet : son numéro et son histoire restent.
func _tester_une_cle_refaite() -> void:
	print("\n-- Partie d'avant les caractéristiques --")
	await _vider_tout()
	_sac.ajouter(HACHE)
	_joueur.equiper("arme", HACHE)
	_sac.ajouter(EPEE)
	_coffre.ajouter(EPEE)
	_auto.au_sol.append({"cle": EPEE, "quantite": 1, "position": [100.0, 5.0, 0.0]})
	_joueur.marchand.rachats.push_front({"cle": HACHE, "quantite": 1, "prix": 3})
	await _enregistrer()
	_d_accord("avant")
	var avant := {}
	for n: int in _registre.numeros(EPEE) + _registre.numeros(HACHE):
		avant[n] = [_registre.fiche(n)["cle"], _ou(n), _etapes(n) + ["mis à jour"]]
	await _fermer()
	for fichier in [PARTIE, REGISTRE]:
		_ecrire(fichier, FileAccess.get_file_as_string(fichier).replace(":7:force", ":7"))
	await _ouvrir("essai")
	_d_accord("relue")
	var suivis := func() -> bool: return avant.keys().all(func(n: int) -> bool:
		return [_registre.fiche(n)["cle"], _ou(n), _etapes(n)] == avant[n])
	_verifier(avant.size() == 5 and suivis.call(), "les cinq gardent leur numéro, leur place et leur histoire : %s" % [avant.keys()])
	var numero: int = _registre.numero_porte("arme")
	_verifier(_registre.fiche(numero)["histoire"].back()["detail"] == "avant : hache:rare:7", "la fiche dit l'ancienne clé")
	await _enregistrer()
	await _rouvrir()
	_verifier(suivis.call(), "rouverte : dit une seule fois")


# La mort qui fait tout perdre (Jeanzantest) : partie neuve, il ne reste que le coffre.
func _tester_tout_perdre() -> void:
	print("\n-- Mort qui fait tout perdre --")
	_tout_perdre = true
	Catalogue.forcer_systeme("equipement_perdu_a_la_mort", false)
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", true)
	for quand: String in ["partie recommencée", "jeu fermé pendant la mort", "combat final quitté"]:
		await _vider_tout()
		_coffre.ajouter(EPEE)
		_sac.ajouter("ecu")
		_joueur.marchand.rachats.push_front({"cle": "dague", "quantite": 1, "prix": 3})
		_auto.au_sol.append({"cle": "casque", "quantite": 1, "position": [100.0, 5.0, 0.0]})
		await _enregistrer()
		_d_accord("avant")
		var au_coffre: Array = _registre.numeros("", "coffre")
		var perdus: Array = _registre.numeros().filter(func(n: int) -> bool: return not n in au_coffre)
		var plus_grand: int = _registre.numeros().max()
		_verifier(au_coffre.size() == 1 and ["sac", "marchand", "sol"].all(
			func(lieu: String) -> bool: return not _registre.numeros("", lieu).is_empty()), "%d objets à perdre" % perdus.size())
		if quand == "combat final quitté":
			await _fermer()
			var ecrite := _lire(PARTIE)
			ecrite["partie"]["quitter_tue"] = true
			ecrite["partie"]["quitte_expres"] = true  # c'est le joueur qui ferme, pas une panne
			_ecrire(PARTIE, JSON.stringify(ecrite))
			await _ouvrir("essai")
		else:
			_joueur.personnage.definir_pv(0)
			await _images(5)
		if quand == "jeu fermé pendant la mort":
			_auto.notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
			await _rouvrir()
		elif quand == "partie recommencée":
			for i in 100000:
				if get_first_node_in_group("ecran_mort") == null and current_scene != null and current_scene.is_node_ready() \
						and not current_scene.get_node("Player/RetourAuSpawn").en_cours():
					break
				await process_frame
			await _attendre_la_carte()
		await _enregistrer()
		_verifier(_registre.numeros("", "coffre") == au_coffre, "%s : le coffre garde les siens %s" % [quand, au_coffre])
		_verifier(perdus.all(func(n: int) -> bool: return _ou(n) == "" and _etapes(n).back() == "perdu"),
			"les autres sont « perdu » : %s" % [perdus.map(func(n: int) -> String: return "#%d %s" % [n, _etapes(n).back()])])
		_verifier(_registre.numeros().all(func(n: int) -> bool: return n in au_coffre or n > plus_grand),
			"ce que donne la partie neuve a de nouveaux numéros : %s" % [_registre.numeros()])
		_d_accord(quand)
	_tout_perdre = false


func _mesurer() -> void:
	print("\n-- Ce que ça coûte --")
	await _vider_tout()
	var ids := Catalogue.filtrer_objets(func(o: Dictionary) -> bool: return o["emplacement"] != "").map(
		func(o: Dictionary) -> String: return o["id"])
	for i in 100:  # un coffre plein
		_coffre.ajouter("%s:rare:%d:force" % [ids[i % ids.size()], i % 10 + 2])
	for i in 23:
		_sac.ajouter("%s:commun:%d" % [ids[i % ids.size()], i + 2])
	await _enregistrer()
	for fiches: Array in _registre._fiches.values():
		for fiche: Dictionary in fiches:
			while fiche["histoire"].size() < 10:
				fiche["histoire"].append(fiche["histoire"][0].duplicate())
	_registre._textes.clear()
	_registre._a_ecrire = true
	var debut := Time.get_ticks_usec()
	_registre._sur_partie_ecrite()
	var tout := (Time.get_ticks_usec() - debut) / 1000.0
	_sac.ajouter(EPEE)
	var debug := root.get_node("Debug")
	debut = Time.get_ticks_usec()
	for i in 200:
		debug.noter_objet("reçu", EPEE)
	var une := (Time.get_ticks_usec() - debut) / 200.0
	var ecriture := 0.0
	for i in 20:  # un objet passe du sac au coffre, puis revient
		for inventaire: Inventaire in ([_sac, _coffre] if i % 2 == 0 else [_coffre, _sac]):
			if inventaire.possede(EPEE):
				inventaire.retirer(EPEE)
			else:
				inventaire.ajouter(EPEE)
		debut = Time.get_ticks_usec()
		_registre._sur_partie_ecrite()
		ecriture += (Time.get_ticks_usec() - debut) / 20000.0
	debut = Time.get_ticks_usec()
	for i in 20:
		_registre._sur_partie_ecrite()
	var rien := (Time.get_ticks_usec() - debut) / 20000.0
	debut = Time.get_ticks_usec()
	for i in 10:
		_auto._sauvegarder_partie()
	var partie := (Time.get_ticks_usec() - debut) / 10000.0
	print("        %d objets : un mouvement %.0f µs ; avec la sauvegarde %.2f ms, %.2f ms si rien n'a changé, %.1f ms la première fois ; la sauvegarde elle-même %.1f ms ; registre %d Ko"
		% [_registre.numeros().size(), une, ecriture, rien, tout, partie, FileAccess.get_file_as_bytes(REGISTRE).size() / 1024])
	_verifier(une < 5000.0 and ecriture < 50.0, "invisible")
	_d_accord("coffre plein")
	var objets := _objets()
	var histoires := {}
	for n: int in _registre.numeros():
		histoires[n] = [_ou(n), _etapes(n)]
	await _rouvrir()
	_verifier(_objets() == objets and _registre.numeros().size() == histoires.size()
		and histoires.keys().all(func(n: int) -> bool: return [_ou(n), _etapes(n)] == histoires[n]),
		"rouverte : les mêmes histoires, écrites fiche par fiche")


func _tester_la_carte_de_jeu() -> void:
	print("\n-- Carte de jeu : éteint --")
	await _fermer()
	await _ouvrir("jeu")
	_sac.ajouter("casque")
	root.get_node("Debug").noter_objet("reçu", "casque")
	await _enregistrer()
	_verifier(_registre.numeros().is_empty(), "aucun numéro")
	_verifier(FileAccess.file_exists("user://test_exemplaires_jeu.json")
		and not FileAccess.file_exists("user://test_exemplaires_jeu_objets.json"), "aucun fichier")

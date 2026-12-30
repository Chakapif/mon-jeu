extends SceneTree
## =============================================================================
## test_titres.gd — Les titres du joueur : gagnés contre Sauron, gardés pour toujours
## =============================================================================
## Une partie d'aujourd'hui s'ouvre sans rien perdre ; le témoin du combat donne le bon
## titre (ou aucun) ; le plus haut se porte tout seul, dans le profil et dans le chat ; la
## mort ne le prend pas. Le combat est un faux, qui a ce que le témoin regarde.
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_titres.gd

const Cartes := preload("res://scripts/cartes.gd")
const Titres := preload("res://scripts/titres/titres.gd")
const Commandes := preload("res://scripts/commandes_terminal.gd")
const FICHIER := "user://test_titres.json"
const FLEAU := "fleau_du_neant"
const OUBLIE := "oublie_de_la_mort"

var _echecs := 0
var _auto: Node
var _joueur: Node
var _journal: Array[String] = []  # les lignes « titres » du journal de partie


class FauxEssai extends RefCounted:
	var en_essai := false


## Ce que le témoin regarde d'un combat : en_cours(), essai.en_essai, termine.
class FauxCombat extends Node:
	signal termine(gagne: bool)
	var essai := FauxEssai.new()
	var _en_cours := false
	func en_cours() -> bool:
		return _en_cours


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	_echecs += int(not condition)


func _images(n: int) -> void:
	for i in n:
		await physics_frame
	await process_frame


# [param ancienne] : la scène d'avant, qu'on ne prend pas pour la nouvelle.
func _attendre_scene(ancienne: Node = null) -> void:
	for i in 900:
		await process_frame
		if current_scene != null and current_scene != ancienne and is_instance_valid(current_scene) \
				and current_scene.is_node_ready() and i > 10:
			break
	for ennemi in get_nodes_in_group("ennemis"):
		ennemi.process_mode = Node.PROCESS_MODE_DISABLED
	await _images(5)


func _nettoyer() -> void:
	for suffixe in ["", ".precedent", ".tmp"]:
		if FileAccess.file_exists(FICHIER + suffixe):
			DirAccess.remove_absolute(FICHIER + suffixe)


var _trahit := RegEx.create_from_string("(?i)fl[ée]au du n[ée]ant|la mort a oubli|statue du vainqueur|oublie_de_la_mort|fleau_du_neant")


func _fichiers(dossier: String) -> Array:
	var trouves := Array(DirAccess.get_files_at(dossier)).filter(func(f: String) -> bool: return f.get_extension() == "json") \
		.map(func(f: String) -> String: return dossier.path_join(f))
	for sous in DirAccess.get_directories_at(dossier):
		trouves += _fichiers(dossier.path_join(sous))
	return trouves


func _lire() -> Dictionary:
	var lu = JSON.parse_string(FileAccess.get_file_as_string(FICHIER))
	return lu if lu is Dictionary else {}


func _pareil(a, b) -> bool:
	return JSON.parse_string(JSON.stringify(a)) == JSON.parse_string(JSON.stringify(b))


func _lancer() -> void:
	_auto = root.get_node("Sauvegarde")
	_joueur = root.get_node("Joueur")
	root.get_node("Debug").ligne_notee.connect(func(ligne: String) -> void:
		if "titres" in ligne:
			_journal.append(ligne))
	_auto.chemin_carnet = "user://test_titres_manches.cfg"
	_nettoyer()

	print("\n-- Les données --")
	_verifier(Titres.porte({}).is_empty(), "sans rien gagné : aucun titre")
	var compte := {}
	_verifier(Titres.gagner(compte, OUBLIE) and Titres.gagner(compte, FLEAU) and not Titres.gagner(compte, FLEAU),
		"chacun se gagne une fois")
	_verifier(Titres.porte(compte)["nom"] == "Celui que la mort a oublié", "le plus haut se porte, gagné avant ou après l'autre")
	_verifier(not Titres.gagner(compte, "titre_inconnu") and Titres.gagnes(compte).size() == 2, "un titre inconnu ne se gagne pas")
	_verifier(Titres.porte({"titres": "abime"}).is_empty() and Titres.porte({"titres": [3, "inconnu"]}).is_empty(),
		"un compte abîmé ne porte rien, sans erreur")
	_verifier(Titres.fiche(FLEAU)["rang"] < Titres.fiche(OUBLIE)["rang"], "« Celui que la mort a oublié » est plus haut")
	_verifier(Titres.interdit("epee:epique") and Titres.interdit("epee:legendaire") and not Titres.interdit("epee:rare")
		and not Titres.interdit("epee"), "violet et légendaire sont interdits, le reste non")

	print("\n-- Rien ne les annonce --")
	var fuites := []
	for chemin in _fichiers("res://scripts/bdd/data"):
		if chemin.get_file() != "titres.json":
			var texte := FileAccess.get_file_as_string(chemin)
			if _trahit.search(texte) != null or chemin.get_file() == "a_tester.json" and "gloire" in texte:
				fuites.append(chemin.trim_prefix("res://"))
	_verifier(fuites.is_empty(), "aucune autre donnée ne les nomme, ni la liste « À tester » : %s" % [fuites])

	print("\n-- Une partie d'aujourd'hui --")
	_auto._automatique = true
	_auto._autre_chemin = FICHIER
	change_scene_to_file(Cartes.CARTES["essai"]["scene"])
	await _attendre_scene()
	_joueur.personnage.ajouter_experience(50000)
	_joueur.inventaire.ajouter("epee:rare")
	_joueur.inventaire.ajouter("epee:epique")
	_joueur.inventaire.ajouter("epee")
	_joueur.equiper("arme", "epee:rare")
	_auto.compte["coffre_d_hier"] = {"un": 1.0}  # tout ce qu'un compte d'aujourd'hui garde
	_auto.demander_sauvegarde()
	await _images(3)
	var avant := _lire()
	_verifier(not avant.is_empty() and not avant.get("compte", {}).has(Titres.CLE), "écrite sans aucun titre")
	_verifier(get_first_node_in_group("exploits") != null, "la carte d'essai a ses exploits")
	var avant_la_relecture := current_scene
	_auto.recharger_carte()
	await _attendre_scene(avant_la_relecture)
	_auto.demander_sauvegarde()
	await _images(3)
	var apres := _lire()
	var garde := func(lu: Dictionary) -> Array:
		var joueur: Dictionary = lu.get("partie", {}).get("joueur", {})
		var p: Dictionary = joueur.get("personnage", {})
		return [lu.get("compte"), p.get("niveau"), p.get("experience"), p.get("equipement"), joueur.get("inventaire"), joueur.get("pieces")]
	_verifier(_pareil(garde.call(apres), garde.call(avant)),
		"rouverte puis réécrite : compte, niveau, équipement et sac, rien n'y manque, rien n'y est ajouté")
	var hud: Node = current_scene.get_node("Hud")
	_verifier(hud.fournisseur_donnees.obtenir_identite()["titre"].is_empty(), "le profil n'a aucun titre")

	print("\n-- Le témoin du combat --")
	var exploits: Node = get_first_node_in_group("exploits")
	var temoin: Node = exploits.temoin
	var faux := FauxCombat.new()
	root.add_child(faux)
	temoin._combat = faux
	faux.termine.connect(temoin._sur_la_fin)
	var personnage: Personnage = _joueur.personnage
	# Rouverte, la partie a pu refaire les clés des objets (niveau, tendance) : celles d'ici.
	for cle in ["epee:rare", "epee:epique", "epee"]:
		_joueur.inventaire.ajouter(cle)
	_verifier(_joueur.equiper("arme", "epee:rare") and not Titres.interdit(personnage.equipement.obtenir("arme")),
		"il se bat avec une épée bleue")
	_verifier(Titres.interdits({"longue_vue": "longue_vue:divin"}).is_empty(), "la longue-vue, un outil, ne compte pas")

	await _combattre(faux, func() -> void: pass, true, true)
	_verifier(Titres.gagnes(_auto.compte).is_empty() and not temoin.suit(), "rien n'est donné sans la fin du combat")
	await _combattre(faux, func() -> void: pass, false)
	_verifier(Titres.gagnes(_auto.compte).is_empty(), "perdu : aucun titre")

	var violette := []
	await _combattre(faux, func() -> void:
		violette.append(_joueur.equiper("arme", "epee:epique") and Titres.interdit(personnage.equipement.obtenir("arme")))
		await _images(1)
		_joueur.equiper("arme", "epee:rare"))
	_verifier(violette == [true], "l'épée violette en main un instant")
	_verifier(Titres.gagnes(_auto.compte).size() == 1 and Titres.gagnes(_auto.compte)[0] == FLEAU, "une arme violette un instant : « Fléau du Néant » seulement")
	_verifier(Titres.statue(_auto.compte).is_empty(), "et pas de statue")

	_auto.compte.erase(Titres.CLE)
	await _combattre(faux, func() -> void:
		personnage.immortel = true
		await _images(1)
		personnage.immortel = false)
	_verifier(Titres.gagnes(_auto.compte).is_empty(), "/immortel un instant : aucun titre")
	_verifier(_journal.any(func(l: String) -> bool: return "aucun titre pour ce combat : /immortel" in l), "le journal dit pourquoi")

	Commandes.ajouter("zz_titres", "pour le test", func(_mots: PackedStringArray) -> String: return "fait")
	await _combattre(faux, func() -> void: Commandes.executer("/aide"))
	_verifier(Titres.gagnes(_auto.compte).size() == 2, "/aide ne gâche rien")
	_auto.compte.erase(Titres.CLE)
	_auto.compte.erase(Titres.CLE_STATUE)
	await _combattre(faux, func() -> void: Commandes.executer("/zz_titres"))
	_verifier(Titres.gagnes(_auto.compte).is_empty(), "une commande d'essai pendant le combat : aucun titre")
	Commandes.oublier("zz_titres")

	faux.essai.en_essai = true
	await _combattre(faux, func() -> void: pass)
	faux.essai.en_essai = false
	_verifier(Titres.gagnes(_auto.compte).is_empty(), "un essai (/phase) : aucun titre")

	_joueur.equiper("arme", "epee:rare")
	await _combattre(faux, func() -> void:
		_joueur.equiper("arme", "epee")
		await _images(2))
	_verifier(Titres.gagnes(_auto.compte).size() == 2, "sans violet du début à la fin, arme changée : les deux titres")
	_verifier(_journal.any(func(l: String) -> bool: return "titre gagné : oublie_de_la_mort" in l)
		and _journal.any(func(l: String) -> bool: return "combat contre Sauron gagné" in l and "héros" in l)
		and _journal.any(func(l: String) -> bool: return "pièce interdite portée : epee:epique" in l),
		"le journal de partie a chaque étape, avec le lieu et les valeurs")
	var statue := Titres.statue(_auto.compte)
	_verifier(statue.get("nom") == personnage.obtenir_nom() and statue["equipement"].get("arme") == "epee",
		"la statue garde son nom et l'arme qu'il portait à la fin : %s" % [statue])
	_verifier(hud.fournisseur_donnees.obtenir_identite()["titre"].get("nom") == "Celui que la mort a oublié", "le profil le porte")
	hud._peupler_profil()
	var etiquette: Label = hud._etiquette_titre
	_verifier(etiquette != null and etiquette.visible and etiquette.text == "Celui que la mort a oublié"
		and etiquette.get_index() == hud.etiquette_identite_profil.get_index() + 1, "sous le nom, dans le profil")
	var chat: Node = get_first_node_in_group("terminal")
	if chat != null:
		chat._ajouter_au_journal({"t": 0, "auteur": "moi", "texte": "bonjour", "capture": false}, false)
		_verifier(chat._journal.get_parsed_text().ends_with("Toi, Celui que la mort a oublié : bonjour"), "et dans le chat")
	await _images(3)
	_verifier(Titres.porte(_lire().get("compte", {})).get("id") == OUBLIE, "écrit dans le compte de la sauvegarde")
	faux.queue_free()

	print("\n-- Après la mort --")
	var avant_la_mort := current_scene
	personnage.definir_pv(0)
	for i in 100000:
		await process_frame
		var ecran := current_scene.get_node_or_null("Player/RetourAuSpawn/EcranFin") if current_scene != null else null
		if ecran != null and ecran.find_child("Recommencer", true, false) != null:
			(ecran.find_child("Recommencer", true, false) as Button).pressed.emit()
			break
	await _attendre_scene(avant_la_mort)
	_verifier(_joueur.personnage.obtenir_niveau() == 1, "un héros neuf")
	_verifier(Titres.du_joueur(_joueur).get("id") == OUBLIE and Titres.porte(_lire().get("compte", {})).get("id") == OUBLIE,
		"il porte le titre, gardé avec le coffre")
	_verifier(current_scene.get_node("Hud").fournisseur_donnees.obtenir_identite()["titre"].get("nom") == "Celui que la mort a oublié",
		"son profil aussi")
	_verifier(_auto.compte.get("coffre_d_hier") == {"un": 1.0}, "le reste du compte est là")

	_nettoyer()
	print("\n%s" % ("TOUT EST BON" if _echecs == 0 else "%d ECHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)


# Un faux combat : il commence, [param pendant] se passe, puis il finit gagné ou non.
func _combattre(faux: FauxCombat, pendant: Callable, gagne := true, sans_fin := false) -> void:
	faux._en_cours = true
	await _images(3)
	await pendant.call()
	await _images(3)
	faux._en_cours = false
	if not sans_fin:
		faux.termine.emit(gagne)
	await _images(2)

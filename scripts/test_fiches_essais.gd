extends SceneTree
## =============================================================================
## test_fiches_essais.gd — Aucun essai oublié, document à jour, passage au jeu
## =============================================================================
##   godot --headless --path . -s res://scripts/test_fiches_essais.gd

const Fiches := preload("res://scripts/fiches_essais.gd")
const Cartes := preload("res://scripts/cartes.gd")
const Aide := preload("res://scripts/aide_commandes.gd")
## L'outil qui montre les fiches n'est pas lui-même un essai. « Exploits » (titres/exploits.gd) : rien ne doit l'annoncer.
const SANS_FICHE := ["HistoireActe1a", "PanneauEssais", "IlesVolantes", "BossDragon", "EvenementManche", "PanneauF1", "Exploits"]
## Différences décrites par une seule fiche : une liste écrite par un outil.
const FICHIERS_D_UN_BLOC := ["osric.json", "deplacements_ennemis.json"]
## Réglages d'outils : rien à montrer au joueur, rien à passer sur la carte de jeu.
const REGLAGES_D_OUTIL := ["reglages.json:releve_deplacements_s"]
const COPIE := "user://passage_au_jeu/"
const FICHES_COPIEES := "user://fiches_essais/"
## Rien à lancer : cela se voit partout, ou s'ouvre avec une touche. Liste fermée : une fiche nouvelle
## a un « lieu », une « commande », ou dit elle-même pourquoi dans « sans_bouton ».
const SANS_BOUTON := ["actions_essai", "animations_vivantes", "arbre_talents", "ciel_spatial", "deplacements_fins",
	"deplacer_sorts", "effets_prepares", "ennemis_debout", "equipement_16", "etoiles_rondes", "frappes_talents",
	"gestes_lointains", "heros_realiste", "heros_rodeur", "longue_vue", "lumiere_spatiale", "mana", "matieres_sobres",
	"mille_pv", "mort_animee", "numeros_d_objets", "obstacles_visibles", "ombres_legeres", "particules_hors_de_vue",
	"ranger_sac", "reflets_du_ciel", "reglages_image", "retour_sur", "signes_realistes", "sorts_talents", "suivi_quetes",
	"terminal", "textes_clic_droit", "themes_interface", "tout_perdu", "traverser_personnages", "une_seule_fenetre",
	"vent", "vitesses"]
## Défaut connu, à retirer de cette liste dès qu'il est corrigé.
const A_CORRIGER := []

var _echecs := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	if not condition:
		_echecs += 1


func _ouvrir(chemin: String) -> Node:
	change_scene_to_file(chemin)
	for i in 600:
		await process_frame
		if current_scene != null and current_scene.scene_file_path == chemin:
			break
	for i in 10:
		await physics_frame
	return current_scene


func _lancer() -> void:
	var fiches := Fiches.lire()
	var fichiers := Array(DirAccess.get_files_at(Fiches.DOSSIER)).filter(
		func(f: String) -> bool: return f.get_extension() == "json")

	print("\n-- Fiches --")
	_verifier(fiches.size() == fichiers.size(), "toutes les fiches sont lisibles et complètes")
	for fiche in fiches:
		_verifier(fiche["etat"] in Fiches.ETATS and int(fiche["issue"]) > 0, "%s : état et issue" % fiche["id"])
		if fiche.has("trace"):  # cherchée par outils/lire_partie.py essais
			_verifier(fiche["trace"] != "" and RegEx.create_from_string(fiche["trace"]).is_valid(),
				"%s : la trace se lit" % fiche["id"])
		if fiche["etat"] == "jouable" and fiche["id"] not in SANS_BOUTON:
			var lancable: bool = fiche["lieu"] is Array or fiche.has("commande") or str(fiche.get("sans_bouton", "")) != ""
			_verifier(lancable, "%s : son bouton « Y aller »" % fiche["id"] if lancable else
				"%s n'a pas de bouton « Y aller » : écris dans sa fiche « lieu » ([x, y, z]) ou « commande » (« /vague 5 ») ; sinon « sans_bouton » : pourquoi" % fiche["id"])
		if fiche.has("commande"):
			_verifier(str(fiche["commande"]).begins_with("/") and Aide.donnees()["commandes"].has(fiche["commande"].get_slice(" ", 0).substr(1)),
				"%s : « commande » est une commande de chat_lisible.json (%s)" % [fiche["id"], fiche["commande"]])
		for r in fiche["reglages"]:
			var cle: String = r.get("cle", "")
			var fichier: String = Fiches.chemin(r["fichier"])
			_verifier(FileAccess.file_exists("res://" + fichier)
				and (cle == "" or (Fiches.valeur(fichier, cle, "essai") != null if fichier.ends_with(".json")
					else FileAccess.get_file_as_string("res://" + fichier).contains("var " + cle))),
				"%s : le réglage « %s » existe" % [fiche["id"], r["nom"]])

	var essai: Node = (load(Cartes.CARTES["essai"]["scene"]) as PackedScene).instantiate()
	var poses := essai.get_node("Essais").get_children().map(func(n: Node) -> String: return n.name)
	essai.free()

	print("\n-- Selon la carte --")
	_controler_les_cartes(fiches)

	print("\n-- Chemins et tests --")
	_controler_essais_poses(fiches)

	print("\n-- Rien d'oublié --")
	var noeuds := fiches.map(func(f: Dictionary) -> String: return f["noeud"])
	for nom in poses:
		_verifier(nom in SANS_FICHE or nom in noeuds, "essai posé « %s » : a une fiche" % nom)
	var systemes := fiches.map(func(f: Dictionary) -> String: return f["systeme"])
	var cles: Array = []
	for fiche in fiches:
		for r in fiche["reglages"]:
			cles.append("%s:%s" % [r["fichier"].get_file(), r.get("cle", "")])
	var essai_dossier: String = Fiches.DONNEES + Cartes.CARTES["essai"]["reglages"] + "/"
	for fichier in DirAccess.get_files_at(essai_dossier):
		var differences = JSON.parse_string(FileAccess.get_file_as_string(essai_dossier + fichier))
		if fichier == "systemes.json":
			for nom in differences:
				_verifier(nom in systemes, "système « %s » : a une fiche" % nom)
		elif fichier in FICHIERS_D_UN_BLOC:
			_verifier(cles.any(func(c): return c.begins_with(fichier + ":")), "%s : a une fiche" % fichier)
		elif differences is Dictionary:
			for cle in differences:
				var nom := "%s:%s" % [fichier, cle]
				_verifier(nom in REGLAGES_D_OUTIL or nom in cles, "réglage « %s » : a une fiche" % cle)
		else:
			for difference in differences:
				for champ in difference:
					var cle := "%s.%s" % [difference["id"], champ]
					# Une fiche peut détailler un bloc par ses sous-clés (bloc « boss »).
					var prefixe := "%s:%s" % [fichier, cle]
					_verifier(champ == "id" or cles.any(func(c): return c == prefixe or c.begins_with(prefixe + ".")),
						"réglage « %s » : a une fiche" % cle)

	print("\n-- Rien en trop --")
	var connus: Dictionary = Fiches._json(Fiches.DONNEES + "systemes.json")
	for fiche in fiches:
		if fiche["noeud"] != "" and fiche["etat"] == "jouable":
			_verifier(fiche["noeud"] in poses, "%s : le nœud « %s » est posé" % [fiche["id"], fiche["noeud"]])
		if fiche["systeme"] != "":
			_verifier(connus.has(fiche["systeme"]), "%s : le système « %s » existe" % [fiche["id"], fiche["systeme"]])

	print("\n-- Document --")
	_verifier(FileAccess.get_file_as_string("res://CARTE_D_ESSAI.md") == Fiches.document(fiches),
		"CARTE_D_ESSAI.md est à jour (sinon : outils/generer_carte_essai.gd)")

	await _essayer_panneau(fiches)
	await _essayer_tremplin()
	await _passer_au_jeu()
	print("\n%s" % ("TOUT EST OK" if _echecs == 0 else "%d ECHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)


# Sur chaque carte : les systèmes allumés sont ceux du jeu, et chaque valeur citée dans
# un texte se lit là où F2 montre les fiches.
func _controler_les_cartes(fiches: Array) -> void:
	for carte: String in Cartes.CARTES:
		Catalogue.choisir_reglages(Cartes.CARTES[carte]["reglages"])
		var allumes := Fiches.systemes_allumes(carte)
		var connus: Dictionary = Fiches._json(Fiches.DONNEES + "systemes.json")
		var faux := connus.keys().filter(func(nom: String) -> bool:
			return nom != "_" and (nom in allumes) != Catalogue.systeme_actif(nom))
		_verifier(faux.is_empty() and not allumes.is_empty(), "%s : %d systèmes allumés, comme en jeu %s" % [carte, allumes.size(), faux])
		if Cartes.CARTES[carte]["reglages"] == "":
			continue  # la carte de jeu n'a pas de liste F2
		var illisibles := Fiches.lire(carte).filter(func(f: Dictionary) -> bool:
			return Fiches.TEXTES.any(func(c: String) -> bool: return "{" in f[c] or "voir le fichier" in f[c]))
		_verifier(illisibles.is_empty(), "%s : chaque valeur citée se lit %s" % [
			carte, illisibles.map(func(f: Dictionary) -> String: return f["id"])])
	Catalogue.choisir_reglages("")

	for carte: String in Cartes.CARTES:
		var quantite := int(Fiches.valeur("quetes.json", "quete_squelettes.objectif.quantite", carte))
		var maelle: Dictionary = Fiches.lire(carte).filter(func(f: Dictionary) -> bool: return f["id"] == "recompense_maelle")[0]
		if not FileAccess.file_exists(Fiches.DOSSIER + carte + "/recompense_maelle.json"):
			_verifier("abattre %d squelettes" % quantite in maelle["comment"], "%s : Maëlle demande %d squelettes, sa fiche aussi" % [carte, quantite])

	# Une carte change deux champs d'une fiche : le reste ne bouge pas, les autres cartes non plus.
	DirAccess.make_dir_recursive_absolute(FICHES_COPIEES + "essai")
	DirAccess.copy_absolute(Fiches.DOSSIER + "potions.json", FICHES_COPIEES + "potions.json")
	var difference := FileAccess.open(FICHES_COPIEES + "essai/potions.json", FileAccess.WRITE)
	difference.store_string('{"etat": "écarté", "comment": "Attendre {butin.json:attente_potion_s} secondes."}')
	difference.close()
	var chez_lui: Dictionary = Fiches.lire("essai", FICHES_COPIEES)[0]
	var ailleurs: Dictionary = Fiches.lire("jeu", FICHES_COPIEES)[0]
	_verifier(chez_lui["etat"] == "écarté" and chez_lui["nom"] == ailleurs["nom"] and ailleurs["etat"] == "jouable"
		and chez_lui["comment"] == "Attendre %d secondes." % Fiches.valeur("butin.json", "attente_potion_s", "essai"),
		"une carte peut changer une fiche chez elle : « %s »" % chez_lui["comment"])
	for fichier in ["essai/potions.json", "potions.json", "essai", ""]:
		DirAccess.remove_absolute(FICHES_COPIEES + fichier)

	# Un dossier par carte, et rien d'inconnu dedans.
	var connues := fiches.map(func(f: Dictionary) -> String: return f["id"])
	for carte in DirAccess.get_directories_at(Fiches.DOSSIER):
		_verifier(carte in Cartes.CARTES, "fiches_essais/%s : la carte existe" % carte)
		for fichier in DirAccess.get_files_at(Fiches.DOSSIER + carte):
			var ici = Fiches._json(Fiches.DOSSIER + carte + "/" + fichier)
			_verifier(fichier.get_basename() in connues and ici is Dictionary
				and ici.keys().all(func(c: String) -> bool: return c in Fiches.CHAMPS and c != "id")
				and ici.get("etat", Fiches.ETATS[0]) in Fiches.ETATS, "fiches_essais/%s/%s : change une fiche connue" % [carte, fichier])


func _essayer_panneau(fiches: Array) -> void:
	print("\n-- Panneau --")
	var essai := await _ouvrir(Cartes.CARTES["essai"]["scene"])
	var panneau: Node = essai.get_node("Essais/PanneauEssais")
	var menu: Node = essai.get_node("MenuPause")
	var joueur: Node3D = essai.get_node("Player")
	# Chaque « lieu » a du sol sous lui.
	for fiche in fiches:
		if fiche["lieu"] is Array:
			var p := Vector3(fiche["lieu"][0], fiche["lieu"][1], fiche["lieu"][2])
			var rayon := PhysicsRayQueryParameters3D.create(p + Vector3.UP, p + Vector3.DOWN * 3.0, 1)
			_verifier(not joueur.get_world_3d().direct_space_state.intersect_ray(rayon).is_empty(),
				"%s : du sol sous le point d'arrivée" % fiche["id"])
	for code in [KEY_F2, KEY_ESCAPE]:
		var touche := InputEventKey.new()
		touche.physical_keycode = code
		touche.keycode = code
		touche.pressed = true
		root.push_input(touche)
		for i in 3:
			await process_frame
		if code == KEY_F2:
			_verifier(panneau.est_ouvert(), "F2 ouvre la liste")
	_verifier(not panneau.est_ouvert() and not menu.est_ouvert(), "Échap la ferme sans ouvrir le menu")
	# Aucun nom de lieu ni annonce de boss ne flotte dans le décor.
	var noms := fiches.map(func(f: Dictionary) -> String: return f["nom"])
	var flottants := essai.find_children("*", "Label3D", true, false).filter(
		func(l: Label3D) -> bool: return l.text in noms or "Cethiel" in l.text)
	_verifier(flottants.is_empty(), "aucun nom de lieu dans le décor %s" % [flottants])
	await _essayer_coin_de_minimap(essai, panneau)
	var point := Vector3(10, 5, -10)
	panneau.y_aller(point)
	_verifier(joueur.global_position.distance_to(point) < 0.1, "« Y aller » déplace le joueur")


# Le nom de la carte et le bouton des essais sont sous la minimap : ils ne
# recouvrent ni la cible, ni le boss, ni les barres, ni les panneaux.
func _essayer_coin_de_minimap(essai: Node, panneau: Node) -> void:
	var zone: Control = essai.get_node("Minimap/ZoneMinimap")
	var nom: Label = zone.get_node_or_null("NomCarte")
	var bouton: Button = zone.get_node_or_null("BoutonEssais")
	_verifier(nom != null and bouton != null, "le nom de la carte et « Essais (F2) » sont sous la minimap")
	if nom == null or bouton == null:
		return
	var cible: CanvasLayer = essai.get_node("Player/Ciblage")._cadre
	cible.montrer("Squelette à la hache et au bouclier", 50, 100)
	var barre: CanvasLayer = essai.find_children("BarreBoss", "CanvasLayer", true, false)[0]
	barre.visible = true
	var hud: Node = essai.get_node("Hud")
	for taille in [Vector2i(1280, 720), Vector2i(1024, 768), Vector2i(1920, 1080), Vector2i(2560, 1080)]:
		root.size = taille
		for vue: Panel in [null, hud.panneau_sac, hud.panneau_profil, hud.panneau_journal]:
			if vue != null:
				hud._basculer_panneau(vue)
			for i in 3:
				await process_frame
			var ecran := root.get_visible_rect()
			var genes: Array = []
			for c: Control in essai.find_children("*", "Control", true, false):
				# Les conteneurs invisibles de tout l'écran ne montrent rien.
				if not c.is_visible_in_tree() or zone.is_ancestor_of(c) or c == zone \
						or not (c is PanelContainer or c is Panel or c is BaseButton
							or c is ProgressBar or (c is Label and c.text != "")):
					continue
				if c.get_global_rect().intersects(nom.get_global_rect()) \
						or c.get_global_rect().intersects(bouton.get_global_rect()):
					genes.append(essai.get_path_to(c))
			_verifier(genes.is_empty() and cible.cadre.is_visible_in_tree() and barre.visible
				and ecran.encloses(nom.get_global_rect()) and ecran.encloses(bouton.get_global_rect()), "%d × %d%s : rien ne se recouvre %s" % [
				taille.x, taille.y, "" if vue == null else ", " + vue.name, genes])
		hud._fermer_tous_les_panneaux()
	root.size = Vector2i(1280, 720)
	barre.visible = false
	cible.cacher()
	for i in 3:
		await process_frame
	for enfonce in [true, false]:
		var clic := InputEventMouseButton.new()
		clic.button_index = MOUSE_BUTTON_LEFT
		clic.position = bouton.get_global_rect().get_center()
		clic.pressed = enfonce
		root.push_input(clic, true)
		await process_frame
	_verifier(panneau.est_ouvert(), "un clic sur « Essais (F2) » ouvre la liste")
	if panneau.est_ouvert():
		panneau.basculer()


# Un essai est posé sous Essais : il ne trouve ni le joueur ni le décor par un
# chemin vers son parent (il les demande à un groupe). Et un test le charge dans
# la vraie carte d'essai.
func _controler_essais_poses(fiches: Array) -> void:
	var essai: Node = (load(Cartes.CARTES["essai"]["scene"]) as PackedScene).instantiate()
	var fautifs: Array = []
	for noeud in essai.get_node("Essais").find_children("*", "", true, false):
		var script: Script = noeud.get_script()
		if script != null and not script.resource_path in A_CORRIGER + fautifs \
				and FileAccess.get_file_as_string(script.resource_path).contains("\"../"):
			fautifs.append(script.resource_path)
	essai.free()
	_verifier(fautifs.is_empty(), "aucun essai ne cherche par un chemin vers son parent %s" % [fautifs])
	var tests := ""
	for nom in DirAccess.get_files_at("res://scripts"):
		if nom.begins_with("test_") and nom.ends_with(".gd"):
			var source := FileAccess.get_file_as_string("res://scripts/" + nom)
			if source.contains("CARTES[\"essai\"]") or source.contains("essai.tscn"):
				tests += source
	for fiche in fiches:
		if fiche["noeud"] != "" and fiche["etat"] == "jouable":
			_verifier(tests.contains(fiche["noeud"]), "%s : un test le charge dans la carte d'essai" % fiche["id"])


func _essayer_tremplin() -> void:
	print("\n-- Tremplin de la carte d'essai --")
	var tremplin: Node3D = current_scene.get_node("Essais/Tremplin")
	var joueur: Node3D = current_scene.get_node("Player")
	joueur.global_position = tremplin.global_position + Vector3.UP * 0.2
	var depart := joueur.global_position.y
	for i in 40:
		await physics_frame
	_verifier(joueur.global_position.y > depart + 2.0, "Tremplin : il projette le joueur")


# La marche à suivre des fiches, faite sur des copies : la vraie carte de jeu
# n'est pas touchée.
func _passer_au_jeu() -> void:
	print("\n-- Passer un essai dans le jeu --")
	var jeu := await _ouvrir(Cartes.CARTES["jeu"]["scene"])
	var tremplin: Node3D = (load("res://scenes/essais/tremplin.tscn") as PackedScene).instantiate()
	jeu.add_child(tremplin)
	for i in 10:
		await physics_frame
	var joueur: Node3D = jeu.get_node("Player")
	joueur.global_position = tremplin.global_position + Vector3.UP * 0.2
	var depart := joueur.global_position.y
	for i in 40:
		await physics_frame
	_verifier(joueur.global_position.y > depart + 2.0, "le tremplin posé dans la carte de jeu projette le joueur")
	tremplin.free()

	DirAccess.make_dir_recursive_absolute(COPIE)
	for fichier in DirAccess.get_files_at(Fiches.DONNEES):
		DirAccess.copy_absolute(Fiches.DONNEES + fichier, COPIE + fichier)
	var capacites: Array = JSON.parse_string(FileAccess.get_file_as_string(COPIE + "capacites.json"))
	for capacite in capacites:
		if capacite["id"] == "foudre":
			capacite["portee"] = Fiches.valeur("scripts/bdd/data/capacites.json", "foudre.portee", "essai")
	var sortie := FileAccess.open(COPIE + "capacites.json", FileAccess.WRITE)
	sortie.store_string(JSON.stringify(capacites))
	sortie.close()
	Catalogue.dossier = COPIE
	Catalogue.recharger()
	_verifier(Catalogue.obtenir_capacite("foudre")["portee"] == Fiches.valeur("scripts/bdd/data/capacites.json", "foudre.portee", "essai"),
		"une valeur d'essai recopiée dans le commun vaut pour le jeu")
	Catalogue.dossier = ""
	Catalogue.recharger()
	for fichier in DirAccess.get_files_at(COPIE):
		DirAccess.remove_absolute(COPIE + fichier)
	DirAccess.remove_absolute(COPIE)

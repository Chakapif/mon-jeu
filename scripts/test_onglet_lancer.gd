extends SceneTree
## =============================================================================
## test_onglet_lancer.gd — F1 : un bouton par commande, et aucune oubliée
## =============================================================================
##   godot --headless --path . -s res://scripts/test_onglet_lancer.gd

const Cartes := preload("res://scripts/cartes.gd")
const Commandes := preload("res://scripts/commandes_terminal.gd")
const Aide := preload("res://scripts/aide_commandes.gd")
const Lancer := preload("res://scripts/onglet_lancer.gd")
const ThemeInterface := preload("res://scripts/theme_interface.gd")
const FICHIER := "user://essai_onglet_lancer.cfg"
const MESSAGES := "user://essai_onglet_lancer/"
const OUBLI := "/%s n'a pas de bouton dans F1. Dans scripts/bdd/data/chat_lisible.json, donne-lui un « exemple » dans " \
	+ "« commandes », ou ses valeurs dans « boutons » ; sinon, écris-y pourquoi elle n'en a pas."

var _echecs := 0
var _panneau: Node
var _onglet: Lancer


func _initialize() -> void:
	# Une erreur de script arrête _lancer() sans fermer Godot : sans ceci, il tournerait sans fin.
	create_timer(400.0, true, false, true).timeout.connect(func() -> void:
		print("  [ECHEC] pas fini en 400 s : une erreur de script plus haut ?")
		quit(1))
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	_echecs += int(not condition)


func _images(n := 5) -> void:
	for i in n:
		await process_frame


func _ouvrir(carte: String) -> void:
	var avant := current_scene
	change_scene_to_file(Cartes.CARTES[carte]["scene"])
	for i in 900:
		await process_frame
		if current_scene != null and current_scene != avant and current_scene.is_node_ready():
			break
	await _images(20)
	_panneau = current_scene.get_node_or_null("Essais/PanneauF1")
	_onglet = _panneau.find_child("Lancer", true, false) as Lancer if _panneau != null else null


# Le bouton visible qui lance cette ligne, hors des favoris.
func _bouton(ligne: String) -> Button:
	for section: Dictionary in _onglet._sections:
		for rangee: Dictionary in section["lignes"]:
			for bouton: Button in rangee["rangee"].get_children():
				if bouton.get_meta("ligne") == ligne and section["nom"] != "Mes favoris" and rangee["noeud"].visible and bouton.visible:
					return bouton
	return null


func _lancer() -> void:
	DirAccess.remove_absolute(FICHIER)
	ThemeInterface.chemin_reglages = FICHIER
	root.get_node("Sauvegarde").actif = false
	await _ouvrir("essai")
	var terminal: Node = get_first_node_in_group("terminal")
	terminal.dossier = MESSAGES

	print("\n-- Aucune commande oubliée --")
	var sans: Array = Aide.noms().filter(func(nom: String) -> bool:
		return nom != "aide" and Aide.marche_ici(nom) and Lancer.boutons_de(self, nom).is_empty())
	for nom: String in sans:
		_verifier(Lancer.raison(nom) != "", "/%s : %s" % [nom, Lancer.raison(nom)] if Lancer.raison(nom) != "" else OUBLI % nom)
	var connues := Aide.noms()
	for nom: String in Aide.donnees()["boutons"]:
		_verifier(nom in connues, "« boutons » : /%s existe" % nom)
	var rien := func(_recus: Variant) -> Variant: return Commandes.reponse(true, "fait")
	Commandes.ajouter("zz_taille", "une nouveauté", rien, {"parametres": {
		"taille": {"type": "texte", "description": "", "parmi": ["petite", "grande"]}}})
	Commandes.ajouter("zz_oubliee", "une nouveauté", rien, {"parametres": {"quoi": {"type": "texte", "description": ""}}})
	Commandes.ajouter("zz_simple", "une nouveauté", rien)
	_verifier(Lancer.boutons_de(self, "zz_taille").map(func(b: Dictionary) -> String: return b["ligne"])
		== ["/zz_taille taille=petite", "/zz_taille taille=grande"], "une commande nouvelle montre d'elle-même ses valeurs")
	_verifier(Lancer.boutons_de(self, "zz_simple").size() == 1, "une commande sans choix a son bouton")
	_verifier(Lancer.boutons_de(self, "zz_oubliee").is_empty() and Lancer.raison("zz_oubliee") == "", "une commande incomplète est refusée par ce test")
	_verifier(_onglet._montres.is_empty(), "rien n'est construit avant d'ouvrir F1")

	print("\n-- Ouvrir --")
	_panneau.basculer()
	await _images()
	var onglets: TabContainer = _onglet.get_parent()
	_verifier(onglets.current_tab == 0 and onglets.get_tab_title(0) == "Lancer" and _onglet.is_visible_in_tree(), "« Lancer » est le premier onglet")
	var defile: Control = _onglet._groupes.get_parent()
	_verifier(defile.size.y > 400.0 and defile.size.x > 600.0, "les boutons ont de la place à l'écran : %s" % defile.size)
	_verifier(_bouton("/zz_simple") != null, "la commande nouvelle est là")
	for ligne: String in ["/vague 5", "/lieu lac", "/phase 1", "/kill", "/immortel", "/ennemis_appeler squelette_guerrier", "/monde arene_vide", "/cethiel"]:
		_verifier(_bouton(ligne) != null, "un bouton pour %s" % ligne)
	_verifier(not _onglet._arret.visible, "rien ne tourne : pas de bouton Arrêter")
	for nom: String in ["zz_taille", "zz_simple", "zz_oubliee"]:
		Commandes.oublier(nom)

	print("\n-- Chercher --")
	_onglet._recherche.grab_focus()
	await _images()
	_verifier(paused, "on écrit : le jeu attend")
	for mot: String in ["vague", "vauge"]:
		_onglet._recherche.text = mot
		_onglet._filtrer()
		_verifier(_bouton("/vague 5") != null and _bouton("/loup") == null, "« %s » trouve les vagues, et cache le loup" % mot)
	_onglet._recherche.text = "éléphant"
	_onglet._filtrer()
	_verifier(_bouton("/geant elephant") != null and _bouton("/geant infernal") == null, "une valeur se trouve aussi")
	_onglet._recherche.text = ""
	_onglet._filtrer()
	_onglet._recherche.release_focus()
	await _images()
	_verifier(not paused and _bouton("/loup") != null, "recherche vidée : tout revient, le jeu repart")

	print("\n-- Favoris --")
	_onglet._choisir.button_pressed = true
	_bouton("/vague 5").pressed.emit()
	await _images()
	_onglet._choisir.button_pressed = false
	_verifier(_panneau.est_ouvert() and not _vagues().en_cours(), "choisir un favori ne lance rien")
	Lancer._lu = false
	Lancer._lire_les_choix()
	_verifier(Lancer._favoris == ["/vague 5"] and _onglet._sections[0]["nom"] == "Mes favoris", "il est en haut, et gardé d'une partie à l'autre")

	print("\n-- Confirmer --")
	_bouton("/meteorite ici").pressed.emit()
	await _images()
	_verifier(_panneau.est_ouvert() and _bouton("/meteorite ici").text.contains("Cliquer encore"), "ce qui peut coûter cher demande un deuxième clic")

	print("\n-- Lancer, arrêter --")
	_bouton("/vague 3").pressed.emit()
	await _images()
	_verifier(not _panneau.est_ouvert() and _vagues().en_cours() and not paused, "un clic ferme F1 et lance la vague")
	_panneau.basculer()
	await _images()
	_verifier(_onglet._arret.visible and _onglet._arret.text.contains("les vagues"), "« %s »" % _onglet._arret.text)
	_onglet._arret.pressed.emit()
	await _images()
	_verifier(not _vagues().en_cours() and not _panneau.est_ouvert(), "il arrête la vague")

	print("\n-- L'état d'Immortel --")
	var personnage: Personnage = root.get_node("Joueur").personnage
	_panneau.basculer()
	await _images()
	_verifier(_bouton("/immortel").text == "Immortel : éteint", "éteint")
	personnage.immortel = true
	await _images()
	_verifier(_bouton("/immortel").text == "Immortel : allumé" and _bouton("/immortel").button_pressed, "il suit l'état réel")
	personnage.immortel = false
	_bouton("/immortel").pressed.emit()
	await _images()
	_panneau.basculer()
	await _images()
	_verifier(personnage.immortel and _bouton("/immortel").text == "Immortel : allumé", "allumé par la commande")
	_bouton("/immortel").pressed.emit()
	await _images()

	print("\n-- Les réglages d'avant, et l'onglet gardé --")
	_verifier(onglets.get_tab_title(1) == "Réglages" and _panneau.find_child("Systeme_bois", true, false) != null
		and _panneau.find_child("Niveau1", true, false) != null, "tout ce que F1 montrait est dans « Réglages »")
	onglets.current_tab = 1
	_verifier(Lancer.onglet_garde() == "Reglages", "F1 se rouvrira sur « Réglages »")

	print("\n-- Les autres cartes --")
	await _ouvrir("jeanzantest")
	_verifier(_panneau != null and _onglet == null and _panneau.find_child("Onglets", true, false) == null, "Jeanzantest : son panneau ne change pas")
	DirAccess.remove_absolute(FICHIER)
	print("\n%s" % ("TOUT EST OK" if _echecs == 0 else "%d ECHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)


func _vagues() -> Node:
	return get_first_node_in_group("vagues")

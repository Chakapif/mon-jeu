extends SceneTree
## =============================================================================
## test_choix_allumes.gd — F1 montre le choix en cours, même changé ailleurs
## =============================================================================
##   godot --headless --path . -s res://scripts/test_choix_allumes.gd

const Cartes := preload("res://scripts/cartes.gd")
const Reglages := preload("res://scripts/reglages_image.gd")
const ChiffresDegats := preload("res://scripts/chiffres_degats.gd")
const SecousseCamera := preload("res://scripts/secousse_camera.gd")
const Immortel := preload("res://scripts/immortel.gd")
const ChoixAllume := preload("res://scripts/choix_allume.gd")
const FICHIER := "user://essai_choix_allumes.cfg"

var _echecs := 0
var _panneau: Node


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	_echecs += int(not condition)


func _images(n := 4) -> void:
	for i in n:
		await process_frame


func _ouvrir(carte: String) -> void:
	var avant := current_scene
	change_scene_to_file(Cartes.CARTES[carte]["scene"])
	for i in 900:
		await process_frame
		if current_scene != null and current_scene != avant and current_scene.is_node_ready():
			break
	await _images(10)
	_panneau = current_scene.get_node_or_null("Essais/PanneauF1")


func _noeud(nom: String) -> BaseButton:
	return _panneau.find_child(nom, true, false)


# Les boutons allumés de la ligne où se trouve [param nom].
func _allumes(nom: String) -> Array:
	return _noeud(nom).get_parent().get_children().filter(
		func(b: Button) -> bool: return b.button_pressed).map(func(b: Button) -> String: return String(b.name))


func _lancer() -> void:
	DirAccess.remove_absolute(FICHIER)
	Reglages.chemin_reglages = FICHIER
	await _ouvrir("essai")
	var image := get_first_node_in_group(Reglages.GROUPE)
	_verifier(not _panneau.is_processing(), "panneau fermé : rien n'est relu")

	print("\n-- Dès l'ouverture --")
	SecousseCamera.force_choisie = 0.5
	image.choisir("finesses", "entiere")
	_panneau.basculer()
	_verifier(_allumes("Chiffres_100") == ["Chiffres_100"], "chiffres : la taille des données %s" % [_allumes("Chiffres_100")])
	_verifier(_allumes("Secousse_0") == ["Secousse_50"], "secousse : %s" % [_allumes("Secousse_0")])
	_verifier(_allumes("Image_entiere") == ["Image_entiere"], "finesse : %s" % [_allumes("Image_entiere")])
	_verifier(_allumes("Image_ecran") == ["Image_ecran"], "rythme : %s" % [_allumes("Image_ecran")])

	print("\n-- Un clic --")
	_noeud("Chiffres_140").pressed.emit()
	_noeud("Secousse_160").pressed.emit()
	_noeud("Image_legere").pressed.emit()
	await _images()
	_verifier(is_equal_approx(ChiffresDegats.taille_choisie, 1.4) and _allumes("Chiffres_100") == ["Chiffres_140"], "chiffres : un seul allumé, le nouveau")
	_verifier(is_equal_approx(SecousseCamera.force_choisie, 1.6) and _allumes("Secousse_0") == ["Secousse_160"], "secousse : pareil")
	_verifier(image.choisi("finesses") == "legere" and _allumes("Image_entiere") == ["Image_legere"], "finesse : pareil")

	print("\n-- Changé ailleurs, panneau ouvert --")
	image.choisir("finesses", "entiere")
	await _images()
	_verifier(_allumes("Image_entiere") == ["Image_entiere"], "finesse choisie dans un autre menu : F1 suit")
	_verifier(not _noeud("Immortel").button_pressed, "« Immortel » éteint au départ")
	Immortel.executer(self)
	await _images()
	_verifier(_noeud("Immortel").button_pressed and not _noeud("Invincible").button_pressed, "/immortel : la case s'allume, pas « Invincible »")
	_noeud("Immortel").button_pressed = false
	await _images()
	_verifier(not Immortel.voulu and not root.get_node("Joueur").personnage.immortel, "la case l'éteint aussi")
	_noeud("Immortel").button_pressed = true
	await _images()
	_verifier(root.get_node("Joueur").personnage.immortel, "et le rallume")
	var corps := get_first_node_in_group("joueur")
	corps.get_node("StatsVitales").invincible = true
	corps.get_node("CombatJoueur").sans_recharge = true
	await _images()
	_verifier(_noeud("Invincible").button_pressed and _noeud("SansAttente").button_pressed, "les deux autres aides suivent la vraie valeur")
	_panneau.invincible(false)
	_panneau.sans_attente(false)

	print("\n-- Deux formes --")
	var coche: CheckBox = _noeud("Invincible")
	_verifier(coche.get_theme_icon("checked") == ChoixAllume.icone("carre_coche")
		and coche.get_theme_icon("unchecked") == ChoixAllume.icone("carre_vide")
		and _difference("carre_coche", "carre_vide") > 60, "cases : %d points différents" % _difference("carre_coche", "carre_vide"))
	_verifier((_noeud("Image_entiere") as Button).icon != (_noeud("Image_legere") as Button).icon
		and _difference("rond_plein", "rond_vide") > 30, "boutons : %d points différents" % _difference("rond_plein", "rond_vide"))
	_panneau.basculer()
	_verifier(not _panneau.is_processing(), "refermé : plus rien n'est relu")

	print("\n-- Les autres cartes --")
	await _ouvrir("jeanzantest")
	_verifier(not Catalogue.systeme_actif(ChoixAllume.SYSTEME), "Jeanzantest : système éteint")
	if _panneau != null:
		_panneau.basculer()
		await _images()
		_verifier(_noeud("Immortel") == null and (_noeud("Invincible") as CheckBox).text == "Invincible"
			and _panneau._colonne.theme == null and not (_noeud("Niveau1") as Button).toggle_mode
			and not _panneau.is_processing(), "Jeanzantest : son panneau ne change pas")
	await _ouvrir("jeu")
	_verifier(_panneau == null, "carte de jeu : pas de panneau")
	DirAccess.remove_absolute(FICHIER)
	print("\n%s" % ("TOUT EST OK" if _echecs == 0 else "%d ECHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)


# Points dont la clarté change nettement : la différence se voit aussi sans les couleurs.
func _difference(une: String, autre: String) -> int:
	var a := ChoixAllume.icone(une).get_image()
	var b := ChoixAllume.icone(autre).get_image()
	var points := 0
	for x in a.get_width():
		for y in a.get_height():
			points += int(absf(a.get_pixel(x, y).get_luminance() - b.get_pixel(x, y).get_luminance()) > 0.3)
	return points

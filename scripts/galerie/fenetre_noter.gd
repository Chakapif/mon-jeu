extends CanvasLayer
## =============================================================================
## fenetre_noter.gd — Noter les modèles, de 0 à 9 : une note, et le suivant arrive
## =============================================================================
## S'ouvre par le bouton du montreur (fenetre_montreur.gd). Tout l'écran : le jeu est en pause derrière et ne
## se dessine plus, aucune touche ne lui parvient. Une touche de 0 à 9 (rangée du haut ou pavé, par sa place
## sur le clavier) ou un clic donne la note ; flèches : revenir, passer ; Échap ferme.
## On reprend toujours au premier modèle sans note. Ceux qu'on passe reviennent à la fin.
## Un seul modèle est montré ; le suivant se prépare dans un fil à part (exposition.gd), celui d'avant est
## libéré. Un modèle absent ou abîmé est noté au journal et sauté.
## La liste : modeles_a_noter.gd. Les notes : notes_des_modeles.gd, à part de toute partie.
## Réglages : « noter » de data/galerie.json. Journal : [notes], une ligne par note.

signal modele_montre(id: String)

const Liste := preload("res://scripts/galerie/modeles_a_noter.gd")
const Notes := preload("res://scripts/galerie/notes_des_modeles.gd")
const Plateau := preload("res://scripts/galerie/plateau.gd")
const ThemeInterface := preload("res://scripts/theme_interface.gd")
const GROUPE := &"fenetres_ouvertes"   # Échap n'ouvre pas le menu (menu_pause.gd)
const TOUT := "Toutes les catégories"

var liste: Liste
var notes: Notes
var plateau: Plateau
var courants: Array[Dictionary] = []   # ceux de la catégorie choisie, dans l'ordre du joueur
var rang := -1

var _exposition: Node3D
var _reglages: Dictionary
var _fond: Panel
var _compte: Label
var _nom: Label
var _credit: Label
var _message: Label
var _paquet: Label
var _choix: OptionButton
var _chiffres: Array[Button] = []
var _avant: Button
var _apres: Button
var _tour := 0              # change à chaque modèle demandé : un retardataire se jette
var _montre_a := 0          # ms : depuis quand il est là ; 0, pas encore
var _pret := {}             # celui qui se prépare : {id, modele, fini, jete}
var _en_route := false      # un chargement à la fois
var _casses := {}
var _pause_posee := false


func _init(exposition: Node3D, reglages: Dictionary) -> void:
	_exposition = exposition
	_reglages = reglages.get("noter", {})
	name = "FenetreNoter"
	layer = 45
	process_mode = Node.PROCESS_MODE_ALWAYS


func _ready() -> void:
	_construire(float(_exposition.reglages.get("tour_s", 14.0)))
	_fond.visible = false


func _exit_tree() -> void:
	fermer()


func est_ouverte() -> bool:
	return _fond != null and _fond.visible


func ouvrir() -> void:
	if est_ouverte():
		return
	if notes == null:
		notes = Notes.new()
		liste = Liste.new(notes.graine)
		_choix.clear()
		for categorie: String in [TOUT] + liste.categories:
			_choix.add_item(categorie)
	add_to_group(GROUPE)
	_fond.visible = true
	if not get_tree().paused:
		_pause_posee = true
		get_tree().paused = true
	get_tree().root.disable_3d = true
	_journal("ouverte : %d modèles, %d notés, %d notes gardées en tout ; paquet %s" % [liste.modeles.size(), _notes_ici(liste.modeles),
		notes.notes.size(), liste.paquet.get_file() if liste.paquet != "" else "absent"])
	_paquet.text = "" if liste.paquet != "" or liste.dans_le_paquet == 0 else \
		"%d autres modèles sont dans « %s », un fichier facultatif à poser à côté du jeu. Tes notes sur eux restent gardées." % [
		liste.dans_le_paquet, liste.nom_du_paquet]
	choisir_la_categorie(_choix.selected)


func fermer() -> void:
	if not est_ouverte():
		return
	_tour += 1
	_montre_a = 0
	_jeter_le_pret()
	plateau.vider()
	_fond.visible = false
	remove_from_group(GROUPE)
	get_tree().root.disable_3d = false
	if _pause_posee:
		_pause_posee = false
		get_tree().paused = false
	_journal("fermée : %d notés sur %d" % [_notes_ici(liste.modeles), liste.modeles.size()])


## 0 : toutes.
func choisir_la_categorie(lequel: int) -> void:
	var voulue := _choix.get_item_text(maxi(lequel, 0))
	courants.assign(liste.modeles.filter(func(m: Dictionary) -> bool: return lequel <= 0 or m["categorie"] == voulue))
	if lequel > 0:
		_journal("catégorie « %s » : %d modèles" % [voulue, courants.size()])
	montrer(a_noter())


# --- Où l'on en est -------------------------------------------------------------------------------

## Le premier sans note ; puis ceux qu'on a passés ; -1 : il n'en reste pas. [param sauf] : un rang à ignorer.
func a_noter(sauf := -1) -> int:
	var passe := -1
	for i in courants.size():
		var id: String = courants[i]["id"]
		if i == sauf or notes.note(id) >= 0 or _casses.has(id):
			continue
		if not notes.passes.has(id):
			return i
		# Passé il y a le plus longtemps d'abord : sinon on tournerait entre les deux premiers.
		if passe < 0 or notes.passes[id] < notes.passes[courants[passe]["id"]]:
			passe = i
	return passe


func _notes_ici(lesquels: Array[Dictionary]) -> int:
	return lesquels.reduce(func(n: int, m: Dictionary) -> int: return n + int(notes.note(m["id"]) >= 0), 0)


## Donne la note et montre le suivant. Sans effet tant que le modèle n'est pas à l'écran.
func noter(valeur: int) -> void:
	if not _repond():
		_ecrire_les_textes()  # le bouton cliqué ne reste pas enfoncé
		return
	var modele := courants[rang]
	var avant := notes.note(modele["id"])
	var ecrite := notes.noter(modele["id"], valeur)
	_journal("note %d/9 : %s, « %s »%s, vu %.1f s ; %d notés sur %d%s" % [valeur, modele["id"], modele["nom"],
		", avant %d" % avant if avant >= 0 else "", (Time.get_ticks_msec() - _montre_a) / 1000.0, _notes_ici(liste.modeles), liste.modeles.size(),
		"" if ecrite else " ; ERREUR, pas encore écrite : " + notes.erreur])
	_message.text = "" if ecrite else "Ta note n'a pas pu être écrite sur le disque : %s. Je réessaierai à la prochaine." % notes.erreur
	montrer(a_noter())


## Le suivant : sans note, il est passé et reviendra à la fin ; déjà noté, on avance d'un.
func suivant() -> void:
	if rang < 0:
		return
	var id: String = courants[rang]["id"]
	if notes.note(id) >= 0:
		montrer(_voisin(1) if _voisin(1) >= 0 else a_noter())
		return
	if not _casses.has(id):
		notes.passer(id)
		_journal("passé : %s" % id)
	var autre := a_noter(rang)
	if autre >= 0:
		montrer(autre)
	else:
		_message.text = "C'est le dernier sans note."


func precedent() -> void:
	var voulu := _voisin(-1)
	if voulu >= 0:
		montrer(voulu)


func _voisin(pas: int) -> int:
	var i := (rang if rang >= 0 else courants.size()) + pas
	while i >= 0 and i < courants.size():
		if not _casses.has(courants[i]["id"]):
			return i
		i += pas
	return -1


# Une touche tenue ou frappée deux fois ne note pas un modèle qu'on n'a pas vu.
func _repond() -> bool:
	return est_ouverte() and rang >= 0 and _montre_a > 0 \
		and Time.get_ticks_msec() - _montre_a >= float(_reglages.get("avant_de_noter_s", 0.3)) * 1000.0


# --- Montrer ----------------------------------------------------------------------------------------

func montrer(voulu: int) -> void:
	_tour += 1
	var tour := _tour
	_montre_a = 0
	plateau.vider()
	rang = voulu
	_ecrire_les_textes()
	if rang < 0:
		_jeter_le_pret()
		_journal("plus rien à noter ici")
		return
	var fiche := courants[rang]
	_preparer(fiche)
	var sien := _pret
	while not sien["fini"] and tour == _tour:
		await get_tree().process_frame
	if tour != _tour:
		return  # un autre est demandé, ou la fenêtre est fermée ; celui-ci est déjà jeté
	_pret = {}
	if sien["modele"] == null or not plateau.poser(sien["modele"]):
		_casses[fiche["id"]] = true
		_journal("ERREUR, modèle absent ou abîmé, sauté : %s (%s)" % [fiche["id"], fiche["chemin"]])
		montrer.call_deferred(a_noter())
		return
	_montre_a = Time.get_ticks_msec()
	modele_montre.emit(fiche["id"])
	var apres := a_noter(rang)
	if apres >= 0:
		_preparer(courants[apres])


# Charge ce modèle à l'avance ; celui qui attendait et ne sert plus est jeté.
func _preparer(fiche: Dictionary) -> void:
	if _pret.get("id", "") == fiche["id"]:
		return
	_jeter_le_pret()
	var sien := {"id": fiche["id"], "modele": null, "fini": false, "jete": false}
	_pret = sien
	while _en_route:
		await get_tree().process_frame
		if sien["jete"]:
			return
	_en_route = true
	var venu: Node3D = await _exposition.charger_un_fichier(fiche["chemin"], -1)  # ses images sont déjà réduites
	_en_route = false
	if sien["jete"]:
		if venu != null:
			venu.free()
		return
	sien["modele"] = venu
	sien["fini"] = true


func _jeter_le_pret() -> void:
	if _pret.is_empty():
		return
	_pret["jete"] = true
	if _pret["modele"] != null:
		_pret["modele"].free()
	_pret = {}


func _ecrire_les_textes() -> void:
	_compte.text = "%d notés sur %d" % [_notes_ici(courants), courants.size()]
	var note := -1
	if rang < 0:
		_nom.text = "Tu as tout noté ici. Merci !"
		_credit.text = ""
	else:
		var fiche := courants[rang]
		note = notes.note(fiche["id"])
		_nom.text = fiche["nom"]
		_credit.text = "%s, %s" % [fiche["auteur"], fiche["licence"]]
	for i in _chiffres.size():
		_chiffres[i].disabled = rang < 0
		_chiffres[i].set_pressed_no_signal(i == note)
	_avant.disabled = _voisin(-1) < 0
	_apres.disabled = rang < 0
	_apres.text = "Suivant  →" if note >= 0 else "Passer  →"


# --- Clavier ------------------------------------------------------------------------------------------

# Avant tout le reste du jeu : rien de ce qu'on tape ici ne va plus loin.
func _input(evenement: InputEvent) -> void:
	var touche := evenement as InputEventKey
	if not est_ouverte() or touche == null or _choix.get_popup().visible:
		return
	get_viewport().set_input_as_handled()
	if not touche.pressed or touche.echo or touche.ctrl_pressed or touche.alt_pressed or touche.meta_pressed:
		return
	var code := touche.physical_keycode if touche.physical_keycode != KEY_NONE else touche.keycode
	if evenement.is_action_pressed("pause"):
		fermer()
	elif code >= KEY_0 and code <= KEY_9:
		noter(code - KEY_0)
	elif code >= KEY_KP_0 and code <= KEY_KP_9:
		noter(code - KEY_KP_0)
	elif code == KEY_LEFT:
		precedent()
	elif code == KEY_RIGHT:
		suivant()


func _journal(texte: String) -> void:
	get_node("/root/Debug").noter("notes", texte)


# --- Construction ---------------------------------------------------------------------------------------

func _construire(tour_s: float) -> void:
	_fond = Panel.new()
	ThemeInterface.habiller(_fond, "montreur")
	var uni := StyleBoxFlat.new()
	uni.bg_color = Color("#1a1714")
	_fond.add_theme_stylebox_override("panel", uni)
	_fond.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_fond)
	var marge := MarginContainer.new()
	marge.set_anchors_preset(Control.PRESET_FULL_RECT)
	for cote in ["left", "right", "top", "bottom"]:
		marge.add_theme_constant_override("margin_" + cote, 18)
	_fond.add_child(marge)
	var colonne := VBoxContainer.new()
	colonne.add_theme_constant_override("separation", 8)
	marge.add_child(colonne)

	var haut := HBoxContainer.new()
	haut.add_theme_constant_override("separation", 14)
	colonne.add_child(haut)
	var titre := _texte(haut, 22)
	titre.theme_type_variation = &"Titre"
	titre.text = "Note chaque modèle de 0 à 9"
	_compte = _texte(haut, 18)
	_compte.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_compte.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_choix = OptionButton.new()
	_choix.focus_mode = Control.FOCUS_NONE
	_choix.item_selected.connect(choisir_la_categorie)
	haut.add_child(_choix)
	_bouton(haut, "Fermer", fermer)

	plateau = Plateau.new()
	plateau.tour_s = tour_s
	plateau.size_flags_vertical = Control.SIZE_EXPAND_FILL
	colonne.add_child(plateau)

	_nom = _texte(colonne, 20)
	_nom.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_credit = _texte(colonne, 12)
	_credit.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_credit.modulate.a = 0.7

	var bas := HBoxContainer.new()
	bas.alignment = BoxContainer.ALIGNMENT_CENTER
	bas.add_theme_constant_override("separation", 6)
	colonne.add_child(bas)
	_avant = _bouton(bas, "←  Précédent", precedent)
	_texte(bas, 14).text = "   " + str(_reglages.get("mot_0", ""))
	for i in 10:
		var chiffre := _bouton(bas, str(i), noter.bind(i))
		chiffre.toggle_mode = true
		chiffre.custom_minimum_size = Vector2(46.0, 46.0)
		chiffre.add_theme_font_size_override("font_size", 20)
		_chiffres.append(chiffre)
	_texte(bas, 14).text = str(_reglages.get("mot_9", "")) + "   "
	_apres = _bouton(bas, "Passer  →", suivant)

	_message = _texte(colonne, 14)
	_message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_paquet = _texte(colonne, 12)
	_paquet.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_paquet.modulate.a = 0.7


func _texte(dans: Control, taille: int) -> Label:
	var mot := Label.new()
	mot.add_theme_font_size_override("font_size", taille)
	dans.add_child(mot)
	return mot


func _bouton(dans: Control, texte: String, action: Callable) -> Button:
	var bouton := Button.new()
	bouton.text = texte
	bouton.theme_type_variation = &"BoutonCadre"
	bouton.focus_mode = Control.FOCUS_NONE
	bouton.pressed.connect(action)
	dans.add_child(bouton)
	return bouton

extends CanvasLayer
## =============================================================================
## fenetre_noter.gd — Noter les modèles, de 0 à 9 : une note, et le suivant arrive
## =============================================================================
## S'ouvre par le bouton du montreur (fenetre_montreur.gd). Tout l'écran : le jeu est en pause derrière et ne
## se dessine plus, aucune touche ne lui parvient. Trois colonnes, pour ne pas s'y perdre : les familles et leur
## nombre ; la liste de celle qu'on regarde, avec recherche, filtre et petites images ; un seul modèle en grand.
## Une touche de 0 à 9 (rangée du haut ou pavé, par sa place sur le clavier) ou un clic donne la note ;
## flèches : revenir, passer ; Échap ferme. Pendant qu'on cherche un nom, les chiffres s'écrivent.
## On reprend dans la même famille, au premier modèle sans note. Ceux qu'on passe reviennent à la fin.
## Le modèle suivant se prépare dans un fil à part (exposition.gd), celui d'avant est libéré. Un modèle absent
## ou abîmé est noté au journal et sauté.
## Chez les joueurs, un boss reste caché tant que sa quête n'a jamais été finie ; la fenêtre dit combien.
## Chaque question qu'on peut se poser ici a sa réponse ici : « aide » des réglages.
## La liste : modeles_a_noter.gd. Les notes : notes_des_modeles.gd, à part de toute partie.
## Réglages : « noter » de data/galerie.json. Journal : [notes], une ligne par note.

signal modele_montre(id: String)

const Liste := preload("res://scripts/galerie/modeles_a_noter.gd")
const Notes := preload("res://scripts/galerie/notes_des_modeles.gd")
const Plateau := preload("res://scripts/galerie/plateau.gd")
const ThemeInterface := preload("res://scripts/theme_interface.gd")
const Mots := preload("res://scripts/mots_proches.gd")
const VersionJoueurs := preload("res://scripts/livraison/joueurs.gd")
const Dossier := preload("res://scripts/dossier_de_test.gd")
const GROUPE := &"fenetres_ouvertes"   # Échap n'ouvre pas le menu (menu_pause.gd)
const TOUT := "Tout"
enum Filtre { TOUS, A_NOTER, PREFERES }

var liste: Liste
var notes: Notes
var plateau: Plateau
var courants: Array[Dictionary] = []   # ceux de la liste à l'écran, dans l'ordre du joueur
var rang := -1
var famille := ""                      # "" : toutes
var filtre := Filtre.TOUS
var recherche: LineEdit

var _exposition: Node3D
var _reglages: Dictionary
var _fond: Panel
var _compte: Label
var _nom: Label
var _credit: Label
var _message: Label
var _pied: Label
var _familles: VBoxContainer
var _filtres: Array[Button] = []
var _liste_vue: ItemList
var _vide: Label
var _aide: PanelContainer
var _images_a_poser := true
var _chiffres: Array[Button] = []
var _avant: Button
var _apres: Button
var _tour := 0              # change à chaque modèle demandé : un retardataire se jette
var _montre_a := 0          # ms : depuis quand il est là ; 0, pas encore
var _pret := {}             # celui qui se prépare : {id, modele, fini, jete}
var _en_route := false      # un chargement à la fois
var _casses := {}
var _pause_posee := false
var _image_vide: Texture2D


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
	_lire_la_liste()
	add_to_group(GROUPE)
	_fond.visible = true
	if not get_tree().paused:
		_pause_posee = true
		get_tree().paused = true
	get_tree().root.disable_3d = true
	_journal("ouverte : %d modèles, %d notés, %d notes gardées en tout ; %d boss pas encore rencontrés, cachés ; paquet %s" % [
		liste.modeles.size(), _notes_ici(liste.modeles), notes.notes.size(), liste.caches, liste.paquet.get_file() if liste.paquet != "" else "absent"])
	_ecrire_le_pied()
	famille = notes.ou.get("famille", "") if notes.ou.get("famille", "") in liste.familles else ""
	filtre = clampi(notes.ou.get("filtre", Filtre.TOUS), 0, Filtre.size() - 1) as Filtre
	recherche.text = ""
	_aide.visible = notes.notes.is_empty()
	_refaire_la_liste()


# La liste se relit quand une quête vient de se finir : un boss de plus peut se montrer.
func _lire_la_liste() -> void:
	if notes == null:
		notes = Notes.new()
	var avant := notes.vues.size()
	notes.voir(_quetes_finies())
	if liste == null or notes.vues.size() != avant:
		liste = Liste.new(notes.graine, notes.vues if VersionJoueurs.actif() else null)


func _quetes_finies() -> Array:
	var quetes: GestionnaireQuetes = get_node("/root/Joueur").quetes
	var finies := []
	for modele: Dictionary in Liste._lire(Liste.LISTE).get("modeles", []):
		var nom: String = modele.get("quete", "")
		if nom != "" and not nom in finies:
			var quete := quetes.obtenir_quete("histoire_" + nom)
			if quete != null and quete.statut == EtatQuete.Statut.TERMINEE:
				finies.append(nom)
	return finies


func _ecrire_le_pied() -> void:
	var mots := PackedStringArray()
	if liste.caches > 0:
		mots.append("Encore caché, pour ne rien te gâcher : %d, de ceux que tu n'as pas encore rencontrés dans l'histoire. Ils viendront ici après." % liste.caches)
	if liste.paquet == "" and liste.dans_le_paquet > 0:
		mots.append("%d autres modèles sont dans « %s », un fichier facultatif à poser à côté du jeu. Tes notes sur eux restent gardées." % [
			liste.dans_le_paquet, liste.nom_du_paquet])
	_pied.text = "\n".join(mots)
	_pied.visible = not mots.is_empty()


func fermer() -> void:
	if not est_ouverte():
		return
	_tour += 1
	_montre_a = 0
	if recherche.is_inside_tree():
		recherche.release_focus()
	_jeter_le_pret()
	plateau.vider()
	_fond.visible = false
	remove_from_group(GROUPE)
	get_tree().root.disable_3d = false
	if _pause_posee:
		_pause_posee = false
		get_tree().paused = false
	_journal("fermée : %d notés sur %d" % [_notes_ici(liste.modeles), liste.modeles.size()])


# --- La liste -----------------------------------------------------------------------------------------

## "" : toutes les familles.
func choisir_la_famille(voulue: String) -> void:
	famille = voulue
	notes.retenir_ou(famille, filtre)
	_refaire_la_liste()
	_journal("famille « %s » : %d modèles" % [voulue if voulue != "" else TOUT, courants.size()])


func filtrer(voulu: Filtre) -> void:
	filtre = voulu
	notes.retenir_ou(famille, filtre)
	_refaire_la_liste()
	_journal("filtre « %s » : %d modèles" % [_filtres[filtre].text, courants.size()])


func _garde(modele: Dictionary, cherche: String) -> bool:
	var note := notes.note(modele["id"])
	return not _casses.has(modele["id"]) and (famille == "" or modele["categorie"] == famille) and (filtre != Filtre.A_NOTER or note < 0) \
		and (filtre != Filtre.PREFERES or note >= _prefere()) and (cherche == "" or cherche in Mots.simple(modele["nom"]))


func _prefere() -> int:
	return int(_reglages.get("prefere_des", 8))


func _refaire_la_liste() -> void:
	var cherche := Mots.simple(recherche.text.strip_edges())
	courants.assign(liste.modeles.filter(_garde.bind(cherche)))
	_liste_vue.clear()
	for modele in courants:
		_liste_vue.add_item(_ligne(modele), _image_vide)
	_vide.visible = courants.is_empty()
	_vide.text = "Aucun modèle de ce nom ici." if cherche != "" else "Tu as tout noté ici." if filtre == Filtre.A_NOTER \
		else "Rien encore : ce sont ceux que tu notes %d ou 9." % _prefere() if filtre == Filtre.PREFERES else ""
	_images_a_poser = true
	_ecrire_les_familles()
	for i in _filtres.size():
		_filtres[i].set_pressed_no_signal(i == filtre)
	# Tout est déjà noté (les préférés, une famille finie) : on revoit le premier.
	var premier := a_noter()
	montrer(premier if premier >= 0 or courants.is_empty() else 0)


# La note d'abord : un nom trop long se coupe à la fin.
func _ligne(modele: Dictionary) -> String:
	var note := notes.note(modele["id"])
	return ("%d  ·  " % note if note >= 0 else "passé  ·  " if notes.passes.has(modele["id"]) else "") + modele["nom"]


static func _compter(faits: int, tous: int) -> String:
	return "%d noté%s sur %d" % [faits, "s" if faits > 1 else "", tous]


# Chaque famille, et ce qu'on y a déjà noté.
func _ecrire_les_familles() -> void:
	var comptes := {}   # famille -> [notés, tous]
	for modele in liste.modeles:
		var fait := int(notes.note(modele["id"]) >= 0)
		for ou: String in ["", modele["categorie"]]:
			var compte: Array = comptes.get_or_add(ou, [0, 0])
			compte[0] += fait
			compte[1] += 1
	var noms: Array = [""] + liste.familles
	if _familles.get_child_count() != noms.size():
		for ancien in _familles.get_children():
			ancien.free()
		for nom: String in noms:
			var bouton := _bouton(_familles, "", choisir_la_famille.bind(nom))
			bouton.toggle_mode = true
			bouton.alignment = HORIZONTAL_ALIGNMENT_LEFT
	for i in noms.size():
		var compte: Array = comptes.get(noms[i], [0, 0])
		var bouton := _familles.get_child(i) as Button
		bouton.text = "%s\n%s" % [noms[i] if noms[i] != "" else TOUT, _compter(compte[0], compte[1])]
		bouton.set_pressed_no_signal(noms[i] == famille)


# Les petites images, seulement celles qu'on voit : ouvrir la fenêtre n'en lit aucune d'avance.
func _process(_delta: float) -> void:
	if not est_ouverte() or courants.is_empty() or not _images_a_poser:
		return
	_images_a_poser = false
	var premier := maxi(_liste_vue.get_item_at_position(Vector2(4.0, 4.0)), 0)
	var bas := _liste_vue.get_item_at_position(Vector2(4.0, _liste_vue.size.y - 4.0))
	for i in range(premier, mini(maxi(bas, premier + 12) + 2, courants.size())):
		if _liste_vue.get_item_icon(i) == _image_vide:
			var image := liste.vignette(courants[i])
			if image != null:
				_liste_vue.set_item_icon(i, image)


func _choisi_dans_la_liste(lequel: int) -> void:
	_aide.visible = false
	montrer(lequel)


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
	_aide.visible = false
	_liste_vue.set_item_text(rang, _ligne(modele))
	_ecrire_les_familles()
	var apres := a_noter()
	if apres < 0 and avant >= 0:  # il revoit ce qu'il a déjà noté : le suivant de la liste
		apres = _voisin(1)
	montrer(apres)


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
		_liste_vue.set_item_text(rang, _ligne(courants[rang]))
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
	_compte.text = _compter(_notes_ici(liste.modeles), liste.modeles.size())
	var note := -1
	if rang < 0:
		_nom.text = "" if courants.is_empty() else "Tu as tout noté ici. Merci !"
		_credit.text = "" if courants.is_empty() else "Choisis une autre famille, ou clique un modèle pour changer sa note."
		_liste_vue.deselect_all()
	else:
		var fiche := courants[rang]
		note = notes.note(fiche["id"])
		_nom.text = fiche["nom"] + ("" if note < 0 else "   (ta note : %d)" % note)
		_credit.text = "%s · %s · par %s, %s" % [fiche["categorie"],
			"déjà dans le jeu" if str(fiche["chemin"]).begins_with("res://assets/") else "en réserve, pas encore dans le jeu", fiche["auteur"], fiche["licence"]]
		_liste_vue.select(rang)
		_liste_vue.ensure_current_is_visible()
		_images_a_poser = true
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
	if not est_ouverte():
		return
	if recherche.has_focus():
		var clic := evenement as InputEventMouseButton
		if clic != null and clic.pressed and not recherche.get_global_rect().has_point(clic.position):
			recherche.release_focus()
		elif touche != null and touche.pressed and touche.keycode in [KEY_ESCAPE, KEY_ENTER, KEY_KP_ENTER]:
			recherche.release_focus()
			get_viewport().set_input_as_handled()
		return  # il écrit un nom : les chiffres aussi sont des lettres
	if touche == null:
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
	_bouton(haut, "Comment ça marche ?", func() -> void: _aide.visible = not _aide.visible)
	_bouton(haut, "Fermer", fermer)

	var trois := HBoxContainer.new()
	trois.add_theme_constant_override("separation", 12)
	trois.size_flags_vertical = Control.SIZE_EXPAND_FILL
	colonne.add_child(trois)
	_construire_les_familles(trois)
	_construire_la_liste(trois)
	_construire_le_modele(trois, tour_s)

	_pied = _texte(colonne, 12)
	_pied.modulate.a = 0.7
	_pied.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART


func _construire_les_familles(dans: Control) -> void:
	var defile := ScrollContainer.new()
	defile.custom_minimum_size.x = 190.0
	defile.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	dans.add_child(defile)
	_familles = VBoxContainer.new()
	_familles.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	defile.add_child(_familles)


func _construire_la_liste(dans: Control) -> void:
	var gris := Image.create(Liste.VIGNETTE.x, Liste.VIGNETTE.y, false, Image.FORMAT_RGB8)
	gris.fill(Color("#2b2723"))
	_image_vide = ImageTexture.create_from_image(gris)
	var colonne := VBoxContainer.new()
	colonne.custom_minimum_size.x = 290.0
	dans.add_child(colonne)
	recherche = LineEdit.new()
	recherche.placeholder_text = "Chercher un nom"
	recherche.clear_button_enabled = true
	recherche.focus_mode = Control.FOCUS_CLICK
	recherche.text_changed.connect(_refaire_la_liste.unbind(1))
	colonne.add_child(recherche)
	var filtres := HBoxContainer.new()
	colonne.add_child(filtres)
	for i in Filtre.size():
		var bouton := _bouton(filtres, ["Tous", "Pas notés", "Mes préférés"][i], filtrer.bind(i))
		bouton.toggle_mode = true
		bouton.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_filtres.append(bouton)
	_filtres[Filtre.PREFERES].tooltip_text = "Ceux que tu as notés %d ou 9." % _prefere()
	_vide = _texte(colonne, 14)
	_vide.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_liste_vue = ItemList.new()
	_liste_vue.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_liste_vue.focus_mode = Control.FOCUS_NONE
	_liste_vue.fixed_icon_size = Liste.VIGNETTE
	_liste_vue.item_selected.connect(_choisi_dans_la_liste)
	_liste_vue.get_v_scroll_bar().value_changed.connect(func(_v: float) -> void: _images_a_poser = true)
	_liste_vue.resized.connect(func() -> void: _images_a_poser = true)
	colonne.add_child(_liste_vue)


func _construire_le_modele(dans: Control, tour_s: float) -> void:
	var colonne := VBoxContainer.new()
	colonne.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	dans.add_child(colonne)
	plateau = Plateau.new()
	plateau.tour_s = tour_s
	plateau.size_flags_vertical = Control.SIZE_EXPAND_FILL
	colonne.add_child(plateau)
	_construire_l_aide()

	_nom = _texte(colonne, 20)
	_credit = _texte(colonne, 12)
	_credit.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_credit.modulate.a = 0.7
	var bas := HBoxContainer.new()
	bas.alignment = BoxContainer.ALIGNMENT_CENTER
	bas.add_theme_constant_override("separation", 4)
	colonne.add_child(bas)
	_avant = _bouton(bas, "←  Précédent", precedent)
	for i in 10:
		var chiffre := _bouton(bas, str(i), noter.bind(i))
		chiffre.toggle_mode = true
		chiffre.custom_minimum_size = Vector2(42.0, 42.0)
		chiffre.add_theme_font_size_override("font_size", 20)
		_chiffres.append(chiffre)
	_apres = _bouton(bas, "Passer  →", suivant)
	var echelle := _texte(colonne, 13)
	echelle.text = str(_reglages.get("echelle", ""))
	_message = _texte(colonne, 14)
	for mot: Label in [_nom, _credit, echelle, _message]:
		mot.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER


# Par-dessus le modèle, la première fois, puis à la demande. Une note la referme.
func _construire_l_aide() -> void:
	var centre := CenterContainer.new()
	centre.set_anchors_preset(Control.PRESET_FULL_RECT)
	centre.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fond.add_child(centre)
	_aide = PanelContainer.new()
	_aide.theme_type_variation = &"FenetrePleine"
	_aide.visible = false
	centre.add_child(_aide)
	var colonne := VBoxContainer.new()
	colonne.custom_minimum_size.x = 560.0
	_aide.add_child(colonne)
	for paire: Array in _reglages.get("aide", []):
		if paire.size() > 2 and not Dossier.version_des_testeurs():
			continue  # une réponse qui ne vaut que pour les testeurs
		var question := _texte(colonne, 15)
		question.theme_type_variation = &"Rubrique"
		question.text = paire[0]
		var reponse := _texte(colonne, 14)
		reponse.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		reponse.text = paire[1]
	_bouton(colonne, "J'ai compris", func() -> void: _aide.visible = false)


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

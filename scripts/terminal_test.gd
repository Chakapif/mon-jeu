extends CanvasLayer
## Le chat, ou terminal de test (système "terminal" d'une carte, ou option
## --terminal : voir debug.gd). Entrée ouvre la saisie,
## Entrée envoie, Échap annule, flèche haut reprend la dernière ligne.
## L'onglet 1 est celui de l'assistant. Une ligne qui commence par "/" y est une
## commande (commandes_terminal.gd, complétée par Tab), le reste est un message.
## Tout est ajouté à du_joueur.jsonl ; les réponses lues dans reponses.jsonl sont
## seulement affichées. Les autres onglets (barre_onglets.gd) sont privés : ce
## qu'on y écrit ne va que dans l'historique du chat (conversations.gd).
## L'action "capture" (F3) prend l'image du jeu, puis ouvre la saisie pour un
## commentaire : Entrée l'envoie, Échap envoie la capture sans lui.
## Fermé, les dernières lignes s'affichent 8 s. Ouvert, la molette fait défiler
## l'onglet ; fermé, sur une ligne affichée, elle le rouvre.
## Le jeu est en pause tant que la saisie est ouverte ; ce nœud-ci continue. La visée
## de la longue-vue le met aussi en pause : on peut y écrire, et c'est elle qui la lève.
## Un autre système demande une capture commentée avec capturer_et_commenter() :
##   get_tree().get_first_node_in_group("terminal").capturer_et_commenter({"vise": [x, y, z]})
## Système « chat_lisible » (tailles : data/chat_lisible.json) : ouvert ou fermé, le chat
## a une taille fixe et ne sort pas de l'écran. Fermé, un long message se replie ; Entrée,
## la molette dessus ou Page haut le montrent depuis son début. Page haut et Page bas
## font défiler. /aide, une faute de frappe ou une commande éteinte laissent le chat ouvert,
## et les commandes de la réponse se cliquent. Une commande dont le système est éteint
## l'allume : la carte se recharge, la partie gardée, puis la commande part. Curseur caché
## (longue-vue en main), la molette reste au zoom : c'est là que Page haut sert.
## Chez les testeurs et dans la découverte guidée (« sans_commandes », debug.gd), il ne sert
## qu'à écrire et à prendre des captures ; trois commandes y restent libres, les autres sont refusées
## (commandes_des_joueurs.gd).
## Godot n'a pas de chat intégré, et l'extension trouvée (EasyChat) n'a pas
## d'onglets : TabBar, RichTextLabel, Label et LineEdit suffisent.

const Commandes := preload("res://scripts/commandes_terminal.gd")
const CommandeKill := preload("res://scripts/commande_kill.gd")
const ActionsEssai := preload("res://scripts/actions_essai.gd")
const LignesAjoutees := preload("res://scripts/lignes_ajoutees.gd")
const RetourSur := preload("res://scripts/retour_sur.gd")
const EmmeneMoi := preload("res://scripts/emmene_moi.gd")
const AideCommandes := preload("res://scripts/aide_commandes.gd")
const NomsDeTouches := preload("res://scripts/noms_de_touches.gd")
const CommandesDesJoueurs := preload("res://scripts/commandes_des_joueurs.gd")
const Groupees := preload("res://scripts/commandes_groupees.gd")
const Immortel := preload("res://scripts/immortel.gd")
const ArretGeneral := preload("res://scripts/arret_general.gd")
const Conversations := preload("res://scripts/conversations.gd")
const BarreOnglets := preload("res://scripts/barre_onglets.gd")
const Titres := preload("res://scripts/titres/titres.gd")
const ONGLET_ASSISTANT := 0
const DUREE_AFFICHAGE := 8.0
const LIGNES_AFFICHEES := 8
const TAILLE_JOURNAL := Vector2(490, 220)  # à gauche du héros, au-dessus des sorts
const INVITE := "Message, ou /aide"
const INVITE_SANS_COMMANDES := "Un message pour l'équipe : ce que tu vois, ce qui cloche"
const INVITE_PRIVEE := "Message gardé dans cet onglet, sur ta machine"
const PAS_ICI := "Les commandes marchent dans l'onglet 1"
const INVITE_CAPTURE := "Capture prise. Commentaire facultatif : Entrée l'envoie, Échap envoie la capture seule"
const LARGEUR_CAPTURE := 1280
const CAPTURES_GARDEES := 30
const ATTENTE_IMAGE_MAX := 2000  # ms : fenêtre réduite, plus rien ne se dessine
const DEPLACE_M := 3.0  # une commande qui bouge le héros de plus que ça le protège un moment
const AVANT_DE_LANCER := 500  # ms, carte rechargée : le temps que chacun se pose
const ATTENTE_CARTE_MAX := 60000  # ms : au-delà, la commande est oubliée
const PAGES := {KEY_PAGEUP: -0.9, KEY_PAGEDOWN: 0.9}  # en hauteurs de chat
const SUITE := "… la suite : Entrée, ou Page haut"
const COUPURES := TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND | TextServer.BREAK_ADAPTIVE  # AUTOWRAP_WORD_SMART
const FOND_PROPOSITIONS := Color(0.05, 0.06, 0.08, 0.96)  # le journal ne se lit pas au travers
const GRIS := Color(0.65, 0.68, 0.72)
const NOMS := {"moi": "Toi", "claude": "Claude", "jeu": "Jeu"}
const COULEURS := {"moi": Color(0.55, 0.8, 1.0), "claude": Color(1.0, 0.72, 0.4), "jeu": Color(0.6, 0.9, 0.6)}

## L'historique du chat, hors de la partie. Rien sans fenêtre, sauf si un test le dit.
static var fichier_chat := "" if DisplayServer.get_name() == "headless" else "user://chat.json"

## La commande qui attend que la carte soit rechargée, système allumé. Ce nœud-ci peut
## partir avec l'ancienne carte.
static var _a_lancer := {}

## Les captures prises depuis cet instant (secondes) ne s'effacent pas : dossier_de_test.gd ne les a
## pas encore rangées.
static var captures_gardees_depuis := 1 << 62

## Vrai : ce qu'on tape ici ne lance aucune commande de maître du jeu. Les boutons du jeu (lancer()) marchent toujours.
var sans_commandes := false

var dossier := "user://messages"
var prendre_image: Callable = _image_ecran  # remplacée par le test

var _conversations: Conversations
var _onglets: BarreOnglets
var _ligne: LineEdit
var _historique: VBoxContainer  # chat fermé : les dernières lignes, 8 s chacune
var _cadre: PanelContainer      # chat ouvert, ou relecture
var _journal: RichTextLabel     # l'onglet affiché
var _plus_bas: Button           # « nouveaux messages », quand on lit plus haut
var _propositions: Label        # les commandes qui commencent comme la ligne
var _fin_relecture := 0         # instant où le journal rouvert à la molette se cache, en ms
var _defilement_note := false   # une ligne au journal de partie par ouverture
var _minuterie: Timer
var _touches := {}  # actions du jeu retirées pendant la saisie
var _pause_posee := false  # vrai : la pause en cours est la nôtre
var _numero := -1
var _reponses: LignesAjoutees  # reponses.jsonl
var _tache := -1  # écriture de la capture, hors de l'image en cours
var _en_cours := {}   # la capture que _tache écrit
var _resultat := {}   # rempli par _tache, lu une fois qu'elle est finie
var _commentee := {}  # la capture dont le commentaire est attendu


func _ready() -> void:
	layer = 100
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_to_group("terminal")
	var bas := VBoxContainer.new()
	bas.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	bas.grow_vertical = Control.GROW_DIRECTION_BEGIN
	bas.offset_left = 20
	bas.offset_right = -20
	bas.offset_bottom = -130
	bas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bas)
	_conversations = Conversations.new(fichier_chat)
	_creer_cadre(bas)
	_historique = VBoxContainer.new()
	_historique.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bas.add_child(_historique)
	_minuterie = Timer.new()
	_minuterie.wait_time = 1.0
	_minuterie.autostart = true
	_minuterie.timeout.connect(func() -> void:
		lire_reponses()
		_conversations.ecrire())
	add_child(_minuterie)
	# Traitée par envoyer() : sa ligne s'écrit après l'image.
	Commandes.ajouter("print", "enregistrer une capture d'écran (un texte à la suite la commente) ; touche %s : tout de suite" \
		% _touche_de("capture"), Callable())
	Commandes.ajouter("p", "comme /print", Callable())
	Commandes.ajouter("kill", "tue la cible, sinon tous les ennemis autour (carte d'essai)",
		func(_arguments): return CommandeKill.executer(get_tree()))
	Commandes.ajouter("stop", "arrête tout ce qui est en cours : boss, vague, essai, ennemis appelés, météorites",
		func(_arguments): return ArretGeneral.tout(get_tree()))
	ActionsEssai.declarer(get_tree())
	Commandes.ajouter("message", "écrit au joueur, dans l'onglet 1 du chat",
		func(recus: Dictionary) -> Dictionary: return Commandes.reponse(true, recus["texte"]),
		{"parametres": {"texte": {"type": "texte", "description": "ce que le joueur lira"}}, "hors_partie": true, "chat": false})
	Commandes.ajouter("capture", "l'image du jeu en ce moment", _capture_de_l_assistant,
		{"parametres": {}, "lecture": true, "chat": false})
	Commandes.ajouter("immortel", "ta vie s'arrête à 1, pour essayer un boss (carte d'essai)",
		func(_arguments): return Immortel.executer(get_tree()))
	Commandes.ajouter("longue_vue", "prend ta longue-vue en main, ou la range (carte d'essai)", _prendre_la_longue_vue)
	Commandes.ajouter("longue_vue_commune", "te donne la longue-vue simple, celle des joueurs, qui ne fait pas voler (carte d'essai)", _donner_la_longue_vue_commune)
	Commandes.ajouter("aide", "liste les commandes", func(arguments): return AideCommandes.repondre(arguments) \
		if AideCommandes.actif() else "\n".join(Commandes.lister()))


func _creer_cadre(bas: Control) -> void:
	_cadre = PanelContainer.new()
	_cadre.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_cadre.mouse_filter = Control.MOUSE_FILTER_IGNORE  # rouvert à la molette, il laisse passer les clics
	_cadre.visible = false
	_cadre.theme_type_variation = &"FondChat"
	bas.add_child(_cadre)
	var colonne := VBoxContainer.new()
	colonne.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cadre.add_child(colonne)
	_onglets = BarreOnglets.new(_conversations)
	_onglets.onglet_change.connect(_montrer_onglet)
	colonne.add_child(_onglets)
	_journal = RichTextLabel.new()
	_journal.custom_minimum_size = TAILLE_JOURNAL
	_journal.scroll_following = true  # sauf si le joueur est remonté
	_journal.mouse_filter = Control.MOUSE_FILTER_IGNORE  # la molette passe par _input
	_journal.meta_clicked.connect(_sur_commande_cliquee)
	_journal.get_v_scroll_bar().value_changed.connect(func(_valeur: float) -> void:
		if _en_bas():
			_plus_bas.visible = false)
	colonne.add_child(_journal)
	_plus_bas = Button.new()
	_plus_bas.text = "Nouveaux messages"
	_plus_bas.flat = true
	_plus_bas.focus_mode = Control.FOCUS_NONE
	_plus_bas.visible = false
	_plus_bas.pressed.connect(_aller_en_bas)
	colonne.add_child(_plus_bas)
	_propositions = Label.new()
	_propositions.clip_text = true
	_propositions.add_theme_color_override("font_color", GRIS)
	_propositions.visible = false
	colonne.add_child(_propositions)
	_ligne = LineEdit.new()
	_ligne.max_length = 500
	_ligne.context_menu_enabled = false
	_ligne.visible = false
	_ligne.text_changed.connect(_proposer)
	colonne.add_child(_ligne)
	_montrer_onglet()


# À chaque fois qu'on montre du texte : avec --terminal, ce nœud passe d'une carte à
# l'autre, et le système n'est pas allumé partout.
func _mettre_en_page() -> void:
	var lisible := _lisible()
	var tailles := AideCommandes.donnees()
	_historique.custom_minimum_size.x = tailles["largeur"] if lisible else 0.0
	_historique.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN if lisible else Control.SIZE_FILL
	_superposer(lisible)
	_cadre.custom_minimum_size = Vector2(tailles["largeur"], _hauteur_ouvert(tailles)) if lisible else Vector2.ZERO
	_journal.custom_minimum_size = Vector2.ZERO if lisible else TAILLE_JOURNAL
	_journal.size_flags_vertical = Control.SIZE_EXPAND_FILL if lisible else Control.SIZE_FILL
	# Cliquable pendant la saisie seulement : sinon il laisse passer les clics.
	_journal.mouse_filter = Control.MOUSE_FILTER_STOP if lisible and est_ouvert() else Control.MOUSE_FILTER_IGNORE


# La mise en page du système « chat_lisible » ; sans commandes, toujours : l'aide n'y est pour rien.
func _lisible() -> bool:
	return sans_commandes or AideCommandes.actif()


# Assez haut pour /aide en entier, sans jamais couvrir les quêtes suivies, au-dessus.
func _hauteur_ouvert(tailles: Dictionary) -> float:
	var normale: float = tailles["hauteur_ouvert"]
	if not Groupees.actif():
		return normale
	var suivi := get_tree().current_scene.get_node_or_null("SuiviQuetes") if get_tree().current_scene != null else null
	var libre := INF
	if suivi != null and suivi.panneau.visible:
		libre = _historique.get_parent().get_global_rect().end.y - suivi.panneau.get_global_rect().end.y - 6.0
	return clampf(libre, normale, tailles["hauteur_des_douze"])


# Le bouton et les propositions : par-dessus le bas du journal, et non dessous. S'il
# changeait de hauteur, Godot décalerait la ligne qu'on lit.
func _superposer(dessus: bool) -> void:
	if (_plus_bas.get_parent() == _journal) == dessus:
		return
	var colonne := _ligne.get_parent()
	_plus_bas.flat = not dessus
	for noeud: Control in [_plus_bas, _propositions]:
		noeud.reparent(_journal if dessus else colonne, false)
		noeud.grow_vertical = Control.GROW_DIRECTION_BEGIN if dessus else Control.GROW_DIRECTION_END
	if dessus:
		var fond := StyleBoxFlat.new()
		fond.bg_color = FOND_PROPOSITIONS
		_propositions.add_theme_stylebox_override("normal", fond)
		_plus_bas.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
		_plus_bas.grow_horizontal = Control.GROW_DIRECTION_BOTH
		_propositions.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	else:
		_propositions.remove_theme_stylebox_override("normal")
		colonne.move_child(_plus_bas, _journal.get_index() + 1)
		colonne.move_child(_propositions, _journal.get_index() + 2)


# --- Les onglets --------------------------------------------------------------

func _chez_l_assistant() -> bool:
	return _conversations.courant == ONGLET_ASSISTANT


func _montrer_onglet() -> void:
	_journal.clear()
	var messages: Array = _conversations.onglets[_conversations.courant]["messages"]
	for i in messages.size():
		_ajouter_au_journal(messages[i], i == 0)
	_plus_bas.visible = false
	if est_ouvert():
		_ligne.placeholder_text = _invite()
		_ligne.grab_focus()
		_ligne.edit()
		_proposer(_ligne.text)
	_montrer_le_dernier()
	_montrer_le_dernier.call_deferred()  # une fois le journal mis en page


func _invite() -> String:
	if not _commentee.is_empty():
		return INVITE_CAPTURE
	if not _chez_l_assistant():
		return INVITE_PRIVEE
	return INVITE_SANS_COMMANDES if sans_commandes else INVITE


# add_text : texte brut, le BBCode n'est pas interprété.
func _ajouter_au_journal(message: Dictionary, premier: bool) -> void:
	if not premier:
		_journal.newline()
	_journal.push_color(GRIS)
	_journal.add_text(_heure(message["t"]) + "  ")
	_journal.pop()
	var couleur: Color = COULEURS.get(message["auteur"], Color.WHITE)
	var titre := Titres.du_joueur(self) if message["auteur"] == Conversations.MOI else {}
	_journal.push_color(couleur)
	_journal.add_text(NOMS.get(message["auteur"], message["auteur"]) + (", " if not titre.is_empty() else " : "))
	_journal.pop()
	if not titre.is_empty():  # celui que porte le joueur (titres.gd), dans sa couleur
		_journal.push_color(Titres.couleur(titre))
		_journal.add_text(titre["nom"])
		_journal.pop()
		_journal.push_color(couleur)
		_journal.add_text(" : ")
		_journal.pop()
	if message["auteur"] == Conversations.JEU and AideCommandes.actif():
		_ajouter_des_commandes(message["texte"])
	else:
		_journal.add_text(_texte_de(message))


# « /vague 5 : phrase » : le début se clique.
func _ajouter_des_commandes(texte: String) -> void:
	var lignes := texte.split("\n")
	for i in lignes.size():
		if i > 0:
			_journal.newline()
		var fin := lignes[i].find(" : ") if lignes[i].begins_with("/") else -1
		if fin > 0:
			_journal.push_meta(lignes[i].left(fin), RichTextLabel.META_UNDERLINE_ON_HOVER)
			_journal.push_color(COULEURS["moi"])
			_journal.add_text(lignes[i].left(fin))
			_journal.pop()
			_journal.pop()
		_journal.add_text(lignes[i].substr(maxi(fin, 0)))


## Une commande cliquée va dans la ligne : on la change si on veut, puis Entrée.
func _sur_commande_cliquee(commande: Variant) -> void:
	if not est_ouvert() or not _commentee.is_empty():
		return
	_ligne.text = str(commande)
	_ligne.caret_column = _ligne.text.length()
	_ligne.grab_focus()
	_ligne.edit()
	_proposer(_ligne.text)
	get_node("/root/Debug").noter("terminal", "commande cliquée : %s" % commande)


func _texte_de(message: Dictionary) -> String:
	return ("[capture] " if message["capture"] else "") + message["texte"]


# L'heure d'ici ; la date aussi si le message n'est pas d'aujourd'hui.
func _heure(instant: int) -> String:
	var fuseau: int = Time.get_time_zone_from_system()["bias"] * 60
	var d := Time.get_datetime_dict_from_unix_time(instant + fuseau)
	var heure := "%02d:%02d" % [d["hour"], d["minute"]]
	if Time.get_date_string_from_unix_time(instant + fuseau) != Time.get_date_string_from_system():
		heure = "%02d/%02d %s" % [d["day"], d["month"], heure]
	return heure


## Ajoute un message à un onglet et le montre s'il y a lieu.
func _ajouter(onglet: int, auteur: String, texte: String, capture := false) -> void:
	var messages: Array = _conversations.onglets[onglet]["messages"]
	var plein := messages.size() >= Conversations.MESSAGES_GARDES
	var paragraphes := _texte_de(messages[0]).count("\n") + 1 if plein else 0
	var message := _conversations.ajouter(onglet, auteur, texte, capture)
	if onglet == _conversations.courant:
		var plus_haut := _cadre.visible and not _en_bas()
		_ajouter_au_journal(message, messages.size() == 1)
		for i in paragraphes:
			_journal.remove_paragraph(0)
		_plus_bas.visible = plus_haut
	else:
		_onglets.remplir()  # la pastille
	var titre := Titres.du_joueur(self) if auteur == Conversations.MOI else {}
	noter("%s : %s" % [NOMS[auteur] + (", " + titre["nom"] if not titre.is_empty() else ""), _texte_de(message)], COULEURS[auteur])


# --- Les commandes qu'on peut taper --------------------------------------------

func _proposer(texte: String) -> void:
	var lignes := _completions(texte).map(func(nom: String) -> String:
		if Groupees.actif() and Groupees.phrase(nom) != "":
			return "/%s : %s" % [nom, Groupees.phrase(nom)]
		return "/%s : %s" % [nom, AideCommandes.description(nom)] if AideCommandes.actif() else Commandes.decrire(nom))
	_propositions.text = "\n".join(lignes.slice(0, 6))
	_propositions.visible = not lignes.is_empty()


func _completions(texte: String) -> Array:
	if texte.length() > 1 and texte.begins_with("-"):
		texte = "/" + texte.substr(1)
	if sans_commandes or not _chez_l_assistant() or not _commentee.is_empty() or not texte.begins_with("/") or " " in texte:
		return []
	if Groupees.actif():
		var visibles := Groupees.visibles(texte.substr(1))
		if not visibles.is_empty():
			return visibles
	if AideCommandes.actif():
		return AideCommandes.noms(texte.substr(1)).filter(AideCommandes.marche_ici)
	return Commandes.commencant_par(texte.substr(1))


## Tab : complète la commande ; sinon, onglet suivant (Maj : précédent).
func _sur_tab(en_arriere: bool) -> void:
	var noms := _completions(_ligne.text)
	if not noms.is_empty():
		_ligne.text = "/%s " % noms[0]
		_ligne.caret_column = _ligne.text.length()
		_proposer(_ligne.text)
	elif not _ligne.text.begins_with("/"):
		_onglets.avancer(-1 if en_arriere else 1)


func _prendre_la_longue_vue(arguments) -> String:
	var joueur := get_node("/root/Joueur")
	if "prendre" in arguments:  # le bouton d'un essai : déjà en main, elle y reste
		joueur.prendre_la_longue_vue()
	else:
		joueur.basculer_la_longue_vue()
	if joueur.longue_vue_portee() == "":
		return "Pas de longue-vue dans ton sac"
	return "Longue-vue en main : une attaque la range" if joueur.longue_vue_en_main else "Longue-vue rangée"


# Celle du marchand, sans la payer. La divine retourne au sac.
func _donner_la_longue_vue_commune(_arguments) -> String:
	const COMMUNE := "longue_vue_commune"
	if not Catalogue.systeme_actif(COMMUNE):
		return "La longue-vue du marchand n'existe pas sur cette carte"
	var joueur := get_node("/root/Joueur")
	if joueur.longue_vue_portee() != COMMUNE:
		if not joueur.inventaire.possede(COMMUNE) and not joueur.inventaire.ramasser(COMMUNE):
			return "Sac plein : fais une place"
		joueur.equiper(joueur.PLACE_LONGUE_VUE, COMMUNE)
	return "Longue-vue simple à sa place. %s : regarder" % load("res://scripts/longue_vue.gd").touche()


func _touche_de(action: String) -> String:
	for e in InputMap.action_get_events(action):
		if e is InputEventKey or e is InputEventMouseButton:
			return NomsDeTouches.de_l_evenement(e)
	return "?"


func est_ouvert() -> bool:
	return _ligne.visible


func _process(_delta: float) -> void:
	if _cadre.visible and not est_ouvert() and Time.get_ticks_msec() >= _fin_relecture:
		_montrer_journal(false)
	_alleger_l_historique()
	_lancer_ce_qui_attend()
	# Dernier enfant de la racine : son _input passe avant celui du jeu.
	var racine := get_tree().root
	if get_parent() == racine and get_index() != racine.get_child_count() - 1:
		racine.move_child(self, -1)


func _input(evenement: InputEvent) -> void:
	if evenement is InputEventMouseButton:
		if _molette(evenement):
			get_viewport().set_input_as_handled()  # ni zoom, ni autre panneau
		return
	var touche := evenement as InputEventKey
	if touche == null or not touche.pressed:
		return
	var entree := touche.keycode in [KEY_ENTER, KEY_KP_ENTER] and not touche.alt_pressed
	if not est_ouvert():
		if touche.echo or not _en_jeu():
			return
		if touche.keycode in PAGES and _lisible() \
				and (_cadre.visible or _historique.get_child_count() > 0):
			if not _relire():
				_defiler(PAGES[touche.keycode], "Page haut ou bas")
		elif touche.is_action_pressed("capture"):
			capturer_et_commenter()
		elif entree and not (get_viewport().gui_get_focus_owner() is LineEdit):  # Entrée dans un champ du jeu : pour lui
			ouvrir()
		else:
			return
		get_viewport().set_input_as_handled()
		return
	if _onglets.est_renomme():
		if not entree and touche.keycode != KEY_ESCAPE:
			return  # la frappe va au nom de l'onglet
		_onglets.finir_nom(entree)
		_ligne.grab_focus()
		_ligne.edit()
	elif entree:
		if not touche.echo:
			var texte := _ligne.text
			var tapee := AideCommandes.avec_barre(texte)
			if _chez_l_assistant() and _commentee.is_empty() \
					and (CommandesDesJoueurs.nom_de(texte) == "aide" if sans_commandes \
					else Groupees.se_lit(get_tree(), tapee) if Groupees.actif() else AideCommandes.se_lit(tapee)):
				_aider(texte)
				get_viewport().set_input_as_handled()
				return
			fermer()  # d'abord : "/print" montre le jeu sans la ligne
			if _commentee.is_empty():
				envoyer(texte)
			else:
				_commenter(texte)
	elif touche.keycode == KEY_ESCAPE:
		fermer()
		if _commentee.get("annulable", false):
			_annuler()
		else:
			_commenter("")
	elif touche.keycode == KEY_UP:
		_ligne.text = _conversations.derniere_saisie()
		_ligne.caret_column = _ligne.text.length()
		_proposer(_ligne.text)
	elif touche.keycode == KEY_TAB:
		_sur_tab(touche.shift_pressed)
	elif touche.keycode in PAGES and _lisible():
		_defiler(PAGES[touche.keycode], "Page haut ou bas")
	elif not (touche.keycode >= KEY_F1 and touche.keycode <= KEY_F12):
		return  # la frappe va au LineEdit, qui la consomme
	get_viewport().set_input_as_handled()


# Le chat reste ouvert, avec le curseur : la réponse se lit et se clique.
func _aider(texte: String) -> void:
	_ligne.text = ""
	_proposer("")
	envoyer(texte)
	_montrer_le_dernier.call_deferred()


## Rouvre le journal sans la saisie, pour 8 s de plus. Vrai si ce geste n'a servi qu'à ça.
func _relire() -> bool:
	_fin_relecture = Time.get_ticks_msec() + int(DUREE_AFFICHAGE * 1000)
	if _cadre.visible:
		return false
	_montrer_journal(true)
	return _lisible()  # il s'ouvre au début du message : ne pas le passer


## [param hauteurs] : en hauteurs de journal, vers le bas si positif.
func _defiler(hauteurs: float, moyen: String) -> void:
	var barre := _journal.get_v_scroll_bar()
	barre.value += hauteurs * barre.page
	if not _defilement_note:
		_defilement_note = true
		get_node("/root/Debug").noter("terminal", "défilement (%s), chat %s" % [moyen, "ouvert" if est_ouvert() else "fermé"])


## La molette fait défiler le journal. Vrai si elle est prise : partout pendant la
## saisie, sinon seulement au-dessus d'une ligne affichée ou du journal rouvert.
func _molette(clic: InputEventMouseButton) -> bool:
	if clic.button_index not in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		return false
	if est_ouvert() and _onglets.get_global_rect().has_point(clic.position):
		return false  # la barre fait défiler les onglets
	if not est_ouvert() and not _sur_le_texte(clic.position):
		return false
	if clic.pressed:
		if not est_ouvert() and _relire():
			return true
		var sens := -1.0 if clic.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0
		_defiler(sens / 4.0 * (clic.factor if clic.factor > 0.0 else 1.0), "molette")
	return true


# Le texte lui-même : à côté, la molette reste au zoom.
func _sur_le_texte(point: Vector2) -> bool:
	if Input.mouse_mode != Input.MOUSE_MODE_VISIBLE:
		return false
	if _cadre.visible:
		return _cadre.get_global_rect().has_point(point)
	return _historique.get_children().any(func(message: Label) -> bool:
		var zone := message.get_global_rect()
		zone.size.x = minf(zone.size.x, message.get_theme_font("font").get_multiline_string_size(
			message.text, HORIZONTAL_ALIGNMENT_LEFT, -1, message.get_theme_font_size("font_size")).x)
		return zone.has_point(point))


func _montrer_journal(montrer: bool) -> void:
	_mettre_en_page()
	_defilement_note = false
	_cadre.visible = montrer
	_onglets.visible = est_ouvert()
	_propositions.visible = false
	_plus_bas.visible = false
	_historique.visible = not montrer
	if montrer:
		_montrer_le_dernier()
		_montrer_le_dernier.call_deferred()  # une fois le journal mis en page


# Le bas du journal ; si le dernier message est plus haut que le journal, son début.
func _montrer_le_dernier() -> void:
	var messages: Array = _conversations.onglets[_conversations.courant]["messages"]
	if messages.is_empty() or not _lisible():
		_aller_en_bas()
		return
	var debut := _journal.get_paragraph_count() - _texte_de(messages.back()).count("\n") - 1
	_journal.get_v_scroll_bar().value = _journal.get_paragraph_offset(maxi(debut, 0))


func _aller_en_bas() -> void:
	var barre := _journal.get_v_scroll_bar()
	barre.value = barre.max_value


func _en_bas() -> bool:
	var barre := _journal.get_v_scroll_bar()
	return barre.value >= barre.max_value - barre.page - 2.0


# Ce que le LineEdit n'a pas pris (touche morte, sans caractère) ne descend pas
# jusqu'au jeu : certains raccourcis lisent la touche, pas une action.
func _unhandled_key_input(_evenement: InputEvent) -> void:
	if est_ouvert():
		get_viewport().set_input_as_handled()


# La pause de la visée (longue_vue.gd) n'empêche pas d'écrire ; celle du menu, si.
# Pendant l'écran d'un changement de carte (passage_de_carte.gd), Entrée ne l'ouvre pas : il mettrait la partie en pause.
func _en_jeu() -> bool:
	if get_tree().get_first_node_in_group("passage_de_carte") != null:
		return false
	var scene := get_tree().current_scene
	return scene != null and scene.has_node("Player") and (not get_tree().paused
		or get_tree().get_first_node_in_group("contexte_terminal") != null)


func ouvrir() -> void:
	if est_ouvert():
		_montrer_onglet()
		return
	# Sans leurs touches, les actions du jeu (et la marche) ne répondent plus.
	for action in InputMap.get_actions():
		if not String(action).begins_with("ui_"):
			_touches[action] = InputMap.action_get_events(action)
			Input.action_release(action)
			InputMap.action_erase_events(action)
	NomsDeTouches.gardees_par_le_chat = _touches
	# La caméra lâche la souris quand la pause arrive (camera_rig.gd).
	_pause_posee = not get_tree().paused
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_ligne.text = ""
	_ligne.visible = true
	_montrer_journal(true)
	_montrer_onglet()


func fermer() -> void:
	if not est_ouvert():
		return
	_onglets.finir_nom(true)
	if _ligne.is_inside_tree():  # pas quand le terminal quitte l'arbre
		_ligne.release_focus()
	_ligne.visible = false
	if _pause_posee:  # jamais celle du menu ou de l'écran de fin
		_pause_posee = false
		get_tree().paused = false
	for action in _touches:
		for e in _touches[action]:
			InputMap.action_add_event(action, e)
			# Une touche restée enfoncée agit de nouveau sans être relâchée.
			if e is InputEventKey and (Input.is_physical_key_pressed(e.physical_keycode) \
					or Input.is_key_pressed(e.keycode)):
				Input.action_press(action)
	_touches.clear()
	NomsDeTouches.gardees_par_le_chat = {}
	_montrer_journal(false)


## Vrai de la demande de capture, ou de l'ouverture, à la fin de la saisie.
func saisie_en_cours() -> bool:
	return est_ouvert() or not _commentee.is_empty()


## La pause d'un autre devient la nôtre : elle se lève à la fin de la saisie. Pour la
## visée qui se ferme pendant qu'on écrit (longue_vue.gd).
func reprendre_la_pause() -> void:
	_pause_posee = est_ouvert()


## Prend l'image tout de suite, puis ouvre la saisie pour un commentaire
## facultatif. [param en_plus] s'ajoute à la ligne envoyée (un point visé, par
## exemple). [param annulable] : Échap n'envoie rien, au lieu de l'image seule.
## Renvoie false si une autre saisie est en cours ou le jeu en pause.
func capturer_et_commenter(en_plus := {}, annulable := false) -> bool:
	if est_ouvert() or not _commentee.is_empty() or not _en_jeu():
		return false
	var ligne := _contexte()
	ligne.merge(en_plus)
	_capturer(ligne, true)
	_commentee["annulable"] = annulable
	return true


## L'image du jeu une fois la ligne refermée. La ligne du fichier n'est ajoutée
## qu'après l'image, écrite en entier, et après le commentaire s'il est attendu
## ([param a_commenter] : la saisie s'ouvre dès que l'image est prise).
func _capturer(ligne: Dictionary, a_commenter := false) -> void:
	var capture := {"ligne": ligne, "chemin": "", "erreur": OK, "image_finie": false}
	if a_commenter:
		_commentee = capture
	visible = false  # l'image montre le jeu, sans les lignes du terminal
	if DisplayServer.get_name() == "headless":
		await get_tree().process_frame
	else:
		await RenderingServer.frame_post_draw
	var image: Image = prendre_image.call()
	visible = true
	if a_commenter:  # l'image est pour l'assistant
		_conversations.choisir(ONGLET_ASSISTANT)
		_onglets.remplir()
		_onglets.bloquee = true
		ouvrir()
	if image == null or image.is_empty():
		capture["erreur"] = ERR_UNAVAILABLE
		_image_finie(capture)
		return
	_finir_capture()
	var maintenant := Time.get_unix_time_from_system()
	capture["chemin"] = dossier.path_join(
		"capture_%d_%03d.png" % [int(maintenant), int(fmod(maintenant, 1.0) * 1000.0)])
	_en_cours = capture
	_resultat = {"erreur": OK}
	_tache = WorkerThreadPool.add_task(_ecrire_capture.bind(image, capture["chemin"], _resultat))


func _image_ecran() -> Image:
	if DisplayServer.get_name() == "headless":
		return null
	return get_viewport().get_texture().get_image()


# Demandée par la porte. Sans le chat : ses autres onglets sont privés.
func _capture_de_l_assistant(_recus: Dictionary) -> Dictionary:
	visible = false
	if DisplayServer.get_name() != "headless":
		var dessinee := [false]
		var noter_l_image := func() -> void: dessinee[0] = true
		RenderingServer.frame_post_draw.connect(noter_l_image, CONNECT_ONE_SHOT)
		var fin := Time.get_ticks_msec() + ATTENTE_IMAGE_MAX
		while not dessinee[0] and Time.get_ticks_msec() < fin:
			await get_tree().process_frame
		if not dessinee[0]:
			visible = true
			RenderingServer.frame_post_draw.disconnect(noter_l_image)
			return Commandes.reponse(false, "Pas d'image : la fenêtre du jeu est réduite")
	var image: Image = prendre_image.call()
	visible = true
	if image == null or image.is_empty():
		return Commandes.reponse(false, "Pas d'image : le jeu tourne sans fenêtre")
	var fichier := "capture_%d_%03d.png" % [int(Time.get_unix_time_from_system()), Time.get_ticks_msec() % 1000]
	var resultat := {"erreur": OK}
	var tache := WorkerThreadPool.add_task(_ecrire_capture.bind(image, dossier.path_join(fichier), resultat))
	while not WorkerThreadPool.is_task_completed(tache):
		await get_tree().process_frame
	WorkerThreadPool.wait_for_task_completion(tache)
	if resultat["erreur"] != OK:
		return Commandes.reponse(false, "Image non écrite : %s" % error_string(resultat["erreur"]))
	return Commandes.reponse(true, "Regarde l'écran", {"image": fichier})


# Hors de l'image en cours, pour ne pas figer le jeu.
func _ecrire_capture(image: Image, chemin: String, resultat: Dictionary) -> void:
	if image.get_width() > LARGEUR_CAPTURE:
		image.resize(LARGEUR_CAPTURE, image.get_height() * LARGEUR_CAPTURE / image.get_width())
	DirAccess.make_dir_recursive_absolute(dossier)
	var erreur := image.save_png(chemin + ".tmp")
	if erreur == OK:
		erreur = DirAccess.rename_absolute(chemin + ".tmp", chemin)
	var captures := Array(DirAccess.get_files_at(dossier)).filter(
		func(f): return f.begins_with("capture_") and f.ends_with(".png"))
	captures.sort()
	for ancienne: String in captures.slice(0, maxi(captures.size() - CAPTURES_GARDEES, 0)):
		if ancienne.get_slice("_", 1).to_int() >= captures_gardees_depuis:
			break
		DirAccess.remove_absolute(dossier.path_join(ancienne))
	resultat["erreur"] = erreur
	_sur_image_ecrite.call_deferred(resultat)


func _sur_image_ecrite(resultat: Dictionary) -> void:
	if is_same(resultat, _resultat):  # sinon, déjà terminée par la capture suivante
		_finir_capture()


func _finir_capture() -> void:
	if _tache < 0:
		return
	WorkerThreadPool.wait_for_task_completion(_tache)
	_tache = -1
	var capture := _en_cours
	_en_cours = {}
	capture["erreur"] = _resultat["erreur"]
	_image_finie(capture)


func _image_finie(capture: Dictionary) -> void:
	capture["image_finie"] = true
	if capture["erreur"] == OK:
		capture["ligne"]["image"] = ProjectSettings.globalize_path(capture["chemin"])
	_envoyer_capture(capture)


## Fin de la saisie ouverte par la touche de capture.
func _commenter(texte: String) -> void:
	if _commentee.is_empty():
		return
	var capture := _commentee
	_commentee = {}
	_onglets.bloquee = false
	texte = texte.strip_edges()
	var apres_commande = Commandes.commentaire_de_capture(texte)  # "/p" tapé par habitude
	capture["ligne"]["texte"] = texte if apres_commande == null else apres_commande
	_envoyer_capture(capture)


# Rien ne part, l'image non plus.
func _annuler() -> void:
	var capture := _commentee
	_commentee = {}
	_onglets.bloquee = false
	capture["annulee"] = true
	_numero -= 1
	noter("Remarque annulée")
	_envoyer_capture(capture)


# Appelée après l'image et après le commentaire : la dernière des deux écrit.
func _envoyer_capture(capture: Dictionary) -> void:
	if not capture["image_finie"] or is_same(capture, _commentee):
		return
	if capture.get("annulee", false):
		if capture["chemin"] != "":
			DirAccess.remove_absolute(capture["chemin"])
		return
	var ligne: Dictionary = capture["ligne"]
	if not _ecrire(ligne):
		return
	# « titre » : ce dont parle la remarque (une ligne « À tester »), écrit devant la phrase.
	var titre := str(ligne.get("titre", ""))
	var dit: String = ligne["texte"] if titre == "" else titre + (" : " + ligne["texte"] if ligne["texte"] != "" else "")
	_ajouter(ONGLET_ASSISTANT, Conversations.MOI, dit, true)
	get_node("/root/Debug").noter("terminal", "remarque %s : « %s », en %s%s" % [ligne["numero"], dit, ligne["position"],
		", image %s" % ligne["image"].get_file() if ligne["image"] is String else ", sans image"])
	noter("Capture enregistrée" if capture["erreur"] == OK \
		else "Capture impossible : %s" % error_string(capture["erreur"]))


## Ce que le joueur a tapé : seul chemin qui peut lancer une commande.
func envoyer(texte: String) -> void:
	# Dans les autres onglets, privés, ce qui commence par un tiret reste un message.
	texte = AideCommandes.avec_barre(texte) if _chez_l_assistant() and not sans_commandes else texte.strip_edges()
	if texte.is_empty():
		return
	if not _chez_l_assistant():
		if texte.begins_with("/"):
			noter(PAS_ICI)
		else:  # privé : ni du_joueur.jsonl, ni journal de partie
			_ajouter(_conversations.courant, Conversations.MOI, texte)
		return
	var ligne := _contexte()  # avant la commande : d'où elle a été tapée
	if sans_commandes:
		_garder_le_message(ligne, texte)
		return
	var compris := Groupees.traduire(get_tree(), texte) if Groupees.actif() else {}
	if not compris.is_empty() and not str(compris.get("lignes", [""])[0]).begins_with("/print"):
		_repondre_au_groupe(ligne, texte, compris)
		return
	var voulue: String = compris["lignes"][0] if not compris.is_empty() \
		else AideCommandes.corriger(texte) if AideCommandes.actif() else texte
	var commentaire = Commandes.commentaire_de_capture(voulue)
	if commentaire != null:
		ligne["texte"] = commentaire
		_capturer(ligne)
		return
	_ajouter(ONGLET_ASSISTANT, Conversations.MOI, texte)
	ligne["texte"] = texte
	if texte.begins_with("/"):
		var resultat := _executer(voulue)
		if voulue != texte:
			resultat = "Compris : %s\n%s" % [voulue, resultat]
		ligne["resultat"] = resultat
		get_node("/root/Debug").noter("terminal", "%s -> %s" % [texte, resultat.get_slice("\n", 0)])
		_ajouter(ONGLET_ASSISTANT, Conversations.JEU, resultat)
		_ecrire(ligne)
	elif _ecrire(ligne):
		# Personne ne lit forcément en face : ne rien promettre.
		noter("Message enregistré")


# Le chat d'un joueur : un message, une capture (/print, /p), ou une commande, libre ou refusée. Tout est gardé.
func _garder_le_message(ligne: Dictionary, texte: String) -> void:
	var commentaire = Commandes.commentaire_de_capture(texte)
	if commentaire != null:
		ligne["texte"] = commentaire
		_capturer(ligne)
		return
	ligne["texte"] = texte
	var reponse := CommandesDesJoueurs.repondre(texte, _touche_de("capture"))
	if reponse != "":
		ligne["resultat"] = reponse
		_ecrire(ligne)
		_ajouter(ONGLET_ASSISTANT, Conversations.MOI, texte)
		_ajouter(ONGLET_ASSISTANT, Conversations.JEU, reponse)
		get_node("/root/Debug").noter("terminal", "%s -> %s" % [texte, reponse.get_slice("\n", 0)])
		return
	if _ecrire(ligne):
		_ajouter(ONGLET_ASSISTANT, Conversations.MOI, texte)
		get_node("/root/Debug").noter("terminal", "message %d gardé (%d signes)" % [ligne["numero"], texte.length()])


# Une des douze commandes (commandes_groupees.gd) : ses lignes d'avant, l'une après l'autre.
func _repondre_au_groupe(ligne: Dictionary, texte: String, compris: Dictionary) -> void:
	_ajouter(ONGLET_ASSISTANT, Conversations.MOI, texte)
	var lignes: Array = compris.get("lignes", [])
	var resultat: String = compris.get("dit", "")
	if not lignes.is_empty():
		resultat = "\n".join(lignes.map(func(l: String) -> String: return _executer(AideCommandes.corriger(l))))
	ligne["texte"] = texte
	ligne["resultat"] = resultat
	if not lignes.is_empty():
		ligne["lignes"] = lignes
	get_node("/root/Debug").noter("terminal", "%s%s -> %s" % [texte,
		" (%s)" % " ; ".join(lignes) if not lignes.is_empty() and lignes != [texte] else "", resultat.get_slice("\n", 0)])
	_ajouter(ONGLET_ASSISTANT, Conversations.JEU, resultat)
	_ecrire(ligne)


## F1 est ouvert : les derniers messages passeraient par-dessus.
func effacer_l_historique(oui: bool) -> void:
	_historique.modulate.a = 0.0 if oui else 1.0


## Un bouton a été cliqué : la même chose que cette ligne tapée dans l'onglet 1.
func lancer(ligne: String, origine: String) -> String:
	var envoyee := _contexte()
	var resultat := _executer(AideCommandes.corriger(ligne) if AideCommandes.actif() else ligne)
	envoyee.merge({"texte": ligne, "resultat": resultat, "origine": origine}, true)
	get_node("/root/Debug").noter("terminal", "%s, %s -> %s" % [ligne, origine, resultat.get_slice("\n", 0)])
	_ajouter(ONGLET_ASSISTANT, Conversations.JEU, resultat)
	_ecrire(envoyee)
	return resultat


func _executer(ligne: String) -> String:
	if not AideCommandes.actif():
		return Commandes.executer(ligne)
	_annuler_ce_qui_attend(ligne)
	var systeme := AideCommandes.systeme_a_allumer(ligne)
	if systeme != "":
		return _allumer_puis_lancer(systeme, ligne)
	var refus := AideCommandes.expliquer(ligne)
	return refus if refus != "" else _lancer_la_commande(ligne)


func _lancer_la_commande(ligne: String) -> String:
	var heros := get_tree().get_first_node_in_group("joueur") as Node3D
	var avant := heros.global_position if heros != null else Vector3.ZERO
	var dit := EmmeneMoi.avant(get_tree(), AideCommandes.fiche_de(ligne)) if AideCommandes.actif() else ""
	if dit == "":
		dit = Commandes.executer(ligne)
	var abri := RetourSur.de(self)
	if abri != null and is_instance_valid(heros) and heros.is_inside_tree() \
			and heros.global_position.distance_to(avant) > DEPLACE_M:
		abri.proteger("déplacé par %s" % ligne)
	return dit


# Une commande attend que la carte soit rechargée, et le joueur en tape une autre qui le
# déplace : la première ne doit pas partir ensuite et l'emmener ailleurs.
func _annuler_ce_qui_attend(ligne: String) -> void:
	var fiche := AideCommandes.fiche_de(ligne)
	if _a_lancer.is_empty() or not (fiche.get("hors_essai", false) or fiche.get("au_sol", false)):
		return
	get_node("/root/Debug").noter("terminal", "%s, qui attendait, est annulée par %s" % [_a_lancer["ligne"], ligne])
	_a_lancer = {}


func _allumer_puis_lancer(systeme: String, ligne: String) -> String:
	var panneau := get_tree().get_first_node_in_group("panneau_f1")
	if panneau == null:
		return "Le système « %s » est éteint, et le panneau F1 qui l'allume n'est pas sur cette carte." % systeme
	var scene := get_tree().current_scene
	var dit: String = panneau.regler_systeme(systeme, true)
	if not get_node("/root/Sauvegarde").rechargement:
		return dit  # partie non écrite : rien n'a bougé
	_a_lancer = {"ligne": ligne, "carte": scene.scene_file_path, "avant": scene.get_instance_id(),
		"fin": Time.get_ticks_msec() + ATTENTE_CARTE_MAX, "prete": 0}
	get_node("/root/Debug").noter("terminal", "système « %s » allumé pour %s" % [systeme, ligne])
	return "J'allume « %s » et je recharge la carte, ta partie est gardée. Ensuite, je lance %s." % [systeme, ligne]


## Une ligne à lancer une fois [param scene] ouverte : /lieu d'une autre carte (emmene_moi.gd).
func lancer_a_l_arrivee(ligne: String, scene: String) -> void:
	_a_lancer = {"ligne": ligne, "carte": scene, "avant": get_tree().current_scene.get_instance_id(),
		"fin": Time.get_ticks_msec() + ATTENTE_CARTE_MAX, "prete": 0}


func _lancer_ce_qui_attend() -> void:
	if _a_lancer.is_empty():
		return
	var maintenant := Time.get_ticks_msec()
	var scene := get_tree().current_scene
	if scene != null and scene.get_instance_id() == _a_lancer["avant"] and maintenant <= _a_lancer["fin"]:
		return  # la carte d'avant est encore là
	if maintenant > _a_lancer["fin"] or scene != null and scene.scene_file_path != _a_lancer["carte"]:
		get_node("/root/Debug").noter("terminal", "%s oubliée : la carte n'est pas revenue" % _a_lancer["ligne"])
		_a_lancer = {}
		return
	if not _en_jeu() or scene.get_instance_id() == _a_lancer["avant"]:
		return
	if _a_lancer["prete"] == 0:
		_a_lancer["prete"] = maintenant + AVANT_DE_LANCER
	if maintenant < _a_lancer["prete"]:
		return
	var ligne: String = _a_lancer["ligne"]
	_a_lancer = {}
	var resultat := _lancer_la_commande(ligne)
	get_node("/root/Debug").noter("terminal", "carte rechargée, %s -> %s" % [ligne, resultat.get_slice("\n", 0)])
	_ajouter(ONGLET_ASSISTANT, Conversations.JEU, resultat)


## Une ligne à l'écran pour 8 s, chat fermé ; elle n'entre pas dans l'historique.
func noter(texte: String, couleur := Color.WHITE) -> void:
	_mettre_en_page()
	var message := _poser_une_ligne(texte, couleur)
	if not _lisible():
		return
	var lignes: int = AideCommandes.donnees()["lignes_repliees"]
	var police := message.get_theme_font("font")
	var corps := message.get_theme_font_size("font_size")
	var largeur: float = AideCommandes.donnees()["largeur"]
	var entier := police.get_multiline_string_size(texte, HORIZONTAL_ALIGNMENT_LEFT, largeur, corps, -1, COUPURES).y
	if entier > police.get_multiline_string_size(texte, HORIZONTAL_ALIGNMENT_LEFT, largeur, corps, lignes + 1, COUPURES).y:
		message.max_lines_visible = lignes
		_poser_une_ligne(SUITE, GRIS)


# Fermé, le texte ne monte pas plus haut que « hauteur_ferme » : les plus anciens partent.
func _alleger_l_historique() -> void:
	if not _historique.visible or _historique.get_child_count() < 2 or not _lisible():
		return
	while _historique.get_child_count() > 1 \
			and _historique.get_combined_minimum_size().y > AideCommandes.donnees()["hauteur_ferme"]:
		_oter_la_plus_ancienne()


func _oter_la_plus_ancienne() -> void:
	var ancien := _historique.get_child(0)
	_historique.remove_child(ancien)
	ancien.queue_free()
	if _historique.get_child_count() > 0 and _historique.get_child(0).text == SUITE:
		_oter_la_plus_ancienne()  # « la suite » part avec son message


func _poser_une_ligne(texte: String, couleur: Color) -> Label:
	var message := Label.new()
	message.text = texte
	message.add_theme_color_override("font_color", couleur)
	message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	message.mouse_filter = Control.MOUSE_FILTER_IGNORE
	message.add_theme_color_override("font_outline_color", Color.BLACK)
	message.add_theme_constant_override("outline_size", 6)
	message.size.x = _historique.custom_minimum_size.x  # sinon, une image à un mot par ligne
	_historique.add_child(message)
	if _historique.get_child_count() > LIGNES_AFFICHEES:
		_oter_la_plus_ancienne()
	get_tree().create_timer(DUREE_AFFICHAGE).timeout.connect(message.queue_free)
	return message


func _contexte() -> Dictionary:
	var chemin := dossier.path_join("du_joueur.jsonl")
	if _numero < 0:
		_numero = FileAccess.get_file_as_string(chemin).count("\n") if FileAccess.file_exists(chemin) else 0
	_numero += 1
	var contexte := {
		"numero": _numero,
		"heure": Time.get_datetime_string_from_system(false, true),
		"texte": "",
		"carte": null,
		"position": null,
		"images_par_seconde": Engine.get_frames_per_second(),
		"cible": null,
		"version": _version(),
		"image": null,
	}
	var scene := get_tree().current_scene
	if scene != null and scene.has_node("Player"):
		contexte["carte"] = scene.get("carte")  # "jeu" ou "essai" (main.gd)
		var p: Vector3 = scene.get_node("Player").global_position
		contexte["position"] = [snappedf(p.x, 0.1), snappedf(p.y, 0.1), snappedf(p.z, 0.1)]
		var ciblage := scene.find_child("Ciblage", true, false)
		if ciblage != null and ciblage.cible_actuelle() != null:
			contexte["cible"] = ciblage.cible_actuelle().personnage.obtenir_nom()
	for noeud in get_tree().get_nodes_in_group("contexte_terminal"):
		contexte.merge(noeud.contexte_terminal())  # longue_vue.gd : le point visé
	return contexte


func _ecrire(ligne: Dictionary) -> bool:
	var chemin := dossier.path_join("du_joueur.jsonl")
	DirAccess.make_dir_recursive_absolute(dossier)
	var mode := FileAccess.READ_WRITE if FileAccess.file_exists(chemin) else FileAccess.WRITE
	var fichier := FileAccess.open(chemin, mode)
	if fichier == null:
		noter("Message non écrit : %s" % error_string(FileAccess.get_open_error()))
		return false
	fichier.seek_end()
	fichier.store_line(JSON.stringify(ligne))
	fichier.flush()
	return true


## Affiche les lignes complètes {"texte": "..."} ajoutées depuis la dernière
## lecture. Une ligne abîmée est ignorée.
func lire_reponses() -> void:
	if _reponses == null or _reponses.chemin.get_base_dir() != dossier:
		_reponses = LignesAjoutees.new(dossier.path_join("reponses.jsonl"))
	for ligne in _reponses.lire():
		var json := JSON.new()
		if json.parse(ligne) == OK and json.data is Dictionary and json.data.get("texte") is String:
			dire_de_l_assistant(json.data["texte"])


func dire_de_l_assistant(texte: String) -> void:
	_ajouter(ONGLET_ASSISTANT, Conversations.CLAUDE, texte)


func _version() -> String:
	var tete := FileAccess.get_file_as_string("res://.git/HEAD").strip_edges() \
		if FileAccess.file_exists("res://.git/HEAD") else ""
	if tete.begins_with("ref: "):
		var ref := "res://.git/" + tete.substr(5)
		tete = FileAccess.get_file_as_string(ref).strip_edges() if FileAccess.file_exists(ref) else tete.substr(5)
	var livree := str(ProjectSettings.get_setting("application/config/version", ""))
	return tete.left(12) if tete != "" else livree if livree != "" else "inconnue"


func _exit_tree() -> void:
	conclure()


## Écrit tout ce qui attend. Le recommencer ne change rien.
func conclure() -> void:
	# Le jeu se ferme pendant qu'on écrit : ce message-là part aussi. Une commande à moitié tapée, non.
	if sans_commandes and est_ouvert() and _commentee.is_empty():
		var texte := _ligne.text
		fermer()
		envoyer(texte)
	fermer()
	_commenter(_ligne.text)  # la capture part avec ce qui était déjà tapé
	_finir_capture()
	_conversations.ecrire()

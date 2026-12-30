extends Node
## =============================================================================
## petites_fenetres.gd — Des petites fenêtres ajoutées à l'écran pendant la partie
## =============================================================================
## Système « petites_fenetres », carte d'essai, posé par main.gd. /fenetre au chat, et la même
## action par la porte de l'assistant (actions_essai.gd) : ajouter, enlever, deplacer, liste.
## Contenus et places : data/petites_fenetres.json, deux listes fermées. Ce que chacune dit :
## contenus_fenetres.gd. Une note est du texte simple : aucune balise n'y est lue.
##
## « images » au-dessus de la minimap, c'est le compteur d'affiche_fps.gd : on l'allume ou on
## l'éteint, sans le refaire. Ailleurs, ou sans lui, c'est une fenêtre comme les autres.
##
## Une place prise (sorts, objets, boutons, chat, minimap, vie, quêtes, cible, autre fenêtre) :
## au plus près. En jeu, elles laissent passer tous les clics. Chat ouvert, le jeu est en pause
## et on les tire à la souris : la distance au coin le plus proche est retenue, pour tenir
## quand la fenêtre du jeu change de taille.
##
## Coût : une minuterie pour toutes, arrêtée quand il n'y en a aucune ; un texte n'est posé
## que s'il change. Sur une couche à part : le HUD n'est jamais redessiné pour elles.
##
## Un autre système peut y placer les siennes, avec des boutons (accueillir()) : la découverte
## guidée. Elles se rangent d'abord, se tirent par leur poignée à tout moment, et /fenetre ne
## les connaît pas.
##
## Gardées dans user://petites_fenetres.json, hors de la partie. Absent ou abîmé, le jeu
## s'ouvre quand même (l'abîmé est mis de côté). On n'y lit que des noms des deux listes, des
## nombres et le texte des notes.

const Contenus := preload("res://scripts/contenus_fenetres.gd")
const Mots := preload("res://scripts/mots_proches.gd")
const SuiviQuetes := preload("res://scripts/suivi_quetes.gd")
const AideCommandes := preload("res://scripts/aide_commandes.gd")
const SYSTEME := "petites_fenetres"
const GROUPE := &"petites_fenetres"
const CHEMIN := "res://scripts/bdd/data/petites_fenetres.json"
const VERSION := 1
const FICHIER_MAX := 20000   # caractères
const RECONNU := 0.7         # comme /lieu : se tromper de fenêtre n'abîme rien
const SOURIS := "souris"     # la place de celles qu'on a tirées
const IMAGES := "images"
const DESSUS := "dessus_minimap"
const TRES_LONGTEMPS := 1.0e7  # s
const VERBES := {
	"ajouter": ["ajoute", "ajout", "mettre", "mets", "montrer", "montre", "afficher", "affiche", "ouvrir"],
	"enlever": ["enleve", "retirer", "retire", "supprimer", "supprime", "fermer", "ferme", "cacher", "cache"],
	"deplacer": ["deplace", "bouger", "bouge", "placer", "place"],
	"liste": ["lister", "aide", "voir"],
}
const TOUT := ["tout", "tous", "toutes"]
const PETITS_MOTS := ["a", "au", "en", "de", "du", "des", "la", "le", "les", "l", "d", "dans", "sur"]

## Rien sans écran, sauf si un test le dit.
static var fichier := "" if DisplayServer.get_name() == "headless" else "user://petites_fenetres.json"

var reglages: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(CHEMIN))
## Dans l'ordre d'arrivée : {"id", "contenu", "place", "texte"}, et "coin", "x", "y" à la place
## « souris ».
var fenetres: Array[Dictionary] = []

var _invitees: Array[Dictionary] = []  # comme « fenetres » ; elles ne s'écrivent pas ici
var _couche := CanvasLayer.new()
var _minuterie := Timer.new()
var _horloge := Timer.new()  # ne sonne jamais : elle compte le temps de jeu, pause exclue
var _contenus: Contenus
var _panneaux := {}          # id -> PanelContainer, dont le seul enfant est le Label
var _voisins := {}           # nom -> Control à ne pas couvrir
var _placement_prevu := false
var _tiree := 0              # id de celle que la souris tient


static func actif() -> bool:
	return Catalogue.systeme_actif(SYSTEME)


func _init() -> void:
	name = "PetitesFenetres"
	add_to_group(GROUPE)
	_couche.layer = 0  # sous le sac, le profil et les autres grandes fenêtres
	_couche.process_mode = Node.PROCESS_MODE_ALWAYS  # chat ouvert, la souris les tire
	add_child(_couche)
	_minuterie.process_mode = Node.PROCESS_MODE_ALWAYS
	_minuterie.wait_time = maxf(float(reglages["periode_s"]), 0.5)
	_minuterie.timeout.connect(_ecrire_les_textes)
	add_child(_minuterie)
	_horloge.wait_time = TRES_LONGTEMPS
	_horloge.autostart = true
	add_child(_horloge)


func _ready() -> void:
	_contenus = Contenus.new(reglages, get_tree(), _horloge)
	get_viewport().size_changed.connect(_prevoir)
	_lire()
	await get_tree().process_frame  # l'interface a pris ses places
	_trouver_les_voisins()
	for fenetre in fenetres:
		_monter(fenetre)
	_suivre_le_nombre()
	if not fenetres.is_empty():
		_noter("%d à l'ouverture : %s" % [fenetres.size(), ", ".join(fenetres.map(func(f: Dictionary) -> String: return f["contenu"]))])


func _exit_tree() -> void:
	_contenus.ecouter(false)


# Le chat met le jeu en pause juste avant de s'ouvrir.
func _notification(quoi: int) -> void:
	if quoi == NOTIFICATION_PAUSED or quoi == NOTIFICATION_UNPAUSED:
		_permettre_la_souris.call_deferred()


# --- Les fenêtres d'un autre système ------------------------------------------------

## Place [param panneau] parmi les petites fenêtres. [param ou] : une place de
## petites_fenetres.json, ou ce que [param deplacee] a donné la dernière fois. [param poignee],
## un morceau du panneau, le tire à la souris même en jeu ; [param deplacee] reçoit alors sa
## nouvelle place, à garder.
func accueillir(panneau: Control, ou: Variant, poignee: Control, deplacee: Callable) -> void:
	var fenetre := {"id": -1 - _invitees.size(), "contenu": String(panneau.name), "place": "minimap", "texte": ""}
	if ou is String and reglages["places"].has(ou):
		fenetre["place"] = ou
	elif ou is Dictionary and _est_une_place_tiree(ou):
		fenetre.merge({"place": SOURIS, "coin": ou["coin"], "x": float(ou["x"]), "y": float(ou["y"])}, true)
	fenetre["deplacee"] = deplacee
	_invitees.append(fenetre)
	_panneaux[fenetre["id"]] = panneau
	_couche.add_child(panneau)
	poignee.mouse_filter = Control.MOUSE_FILTER_STOP
	poignee.mouse_default_cursor_shape = Control.CURSOR_MOVE
	poignee.gui_input.connect(_sur_souris.bind(fenetre))
	panneau.minimum_size_changed.connect(_prevoir)
	_prevoir()


## [param oui] : montre ou cache toutes celles des autres systèmes.
func montrer_les_invitees(oui: bool) -> void:
	for fenetre in _invitees:
		fenetre["cachee"] = not oui
		_panneaux[fenetre["id"]].visible = oui
	_prevoir()


static func _est_une_place_tiree(ou: Dictionary) -> bool:
	return ou.get("coin") is Array and ou["coin"].size() == 2 and [ou["coin"][0], ou["coin"][1], ou.get("x"), ou.get("y")].all(_est_un_nombre)


# --- La commande ----------------------------------------------------------------

## /fenetre [param faire] [param suite]. Renvoie {"ok", "texte"}.
func commander(faire: String, suite: String) -> Dictionary:
	var verbe := _reconnaitre(faire, VERBES.keys(), func(v: String) -> Array: return VERBES[v])
	if verbe == "":
		if _couper(faire + " " + suite)[0] == "":
			return _non("Je ne comprends pas « %s ». Par exemple :\n%s" % [faire, "\n".join(_exemples())])
		suite = faire + " " + suite  # « /fenetre degats »
		verbe = "ajouter"
	match verbe:
		"ajouter": return _ajouter(suite)
		"enlever": return _enlever(suite)
		"deplacer": return _deplacer(suite)
	return _oui(_liste())


func _ajouter(suite: String) -> Dictionary:
	var coupe := _couper(suite)
	var contenu: String = coupe[0]
	if contenu == "":
		return _non("Je ne sais pas montrer « %s ». Je connais :\n%s" % [suite.strip_edges(), "\n".join(_possibles())])
	var note := {"texte": "", "place": coupe[1]}
	if contenu == "note":
		note = _lire_la_note(coupe[1])
		if note["texte"] == "":
			return _non("Il manque le texte. Par exemple :\n/fenetre ajouter note acheter des potions : ce que tu veux te rappeler")
		if _celles(contenu).size() >= int(reglages["notes_au_plus"]):
			return _non("Déjà %d notes, c'est le maximum. /fenetre enlever note : la dernière." % _celles(contenu).size())
	var place := _place(note["place"])
	if note["place"].strip_edges() != "" and place == "":
		return _non(_place_inconnue(note["place"]))
	var fiche: Dictionary = reglages["contenus"][contenu]
	if contenu != "note" and (not _celles(contenu).is_empty() or contenu == IMAGES and _compteur_visible()):
		return _oui("Elle est déjà là : %s." % fiche["nom"]) if place == "" else _deplacer(suite)
	return _creer(contenu, place if place != "" else str(fiche["place"]), note["texte"])


func _creer(contenu: String, place: String, texte: String) -> Dictionary:
	var nom: String = reglages["contenus"][contenu]["nom"]
	if _au_compteur(contenu, place):
		_compteur().montrer(true)
		_noter("ajoutée : %s, %s" % [contenu, place])
		return _oui("Voilà : %s, %s." % [nom, _nom_de_place(place)])
	if fenetres.size() >= int(reglages["au_plus"]):
		return _non("Déjà %d fenêtres, c'est le maximum : /fenetre enlever d'abord." % fenetres.size())
	var fenetre := {"id": _suivant(), "contenu": contenu, "place": _place_possible(place), "texte": texte}
	fenetres.append(fenetre)
	_monter(fenetre)
	if not _placer().has(fenetre["id"]):
		_demonter(fenetre)
		return _non("Il n'y a plus de place à l'écran : /fenetre enlever d'abord.")
	_suivre_le_nombre()
	# Le texte d'une note est au joueur : le journal n'en garde que la longueur.
	_noter("ajoutée : n° %d, %s, %s%s" % [fenetre["id"], contenu, fenetre["place"], ", %d lettres" % texte.length() if texte != "" else ""])
	return _garder("Voilà : %s, %s (n° %d)." % [nom, _nom_de_place(fenetre["place"]), fenetre["id"]]
		+ (" Au-dessus de la minimap, il n'y a la place que pour les images par seconde." if place == DESSUS and contenu != IMAGES else ""))


# « droite : acheter des potions » ; sans place reconnue devant « : », tout est la note.
func _lire_la_note(dite: String) -> Dictionary:
	var deux_points := dite.find(":")
	var devant := dite.left(maxi(deux_points, 0))
	if _place(devant) != "":
		return {"texte": _note_propre(dite.substr(deux_points + 1)), "place": devant}
	return {"texte": _note_propre(dite.strip_edges().trim_prefix(":")), "place": ""}


func _enlever(suite: String) -> Dictionary:
	var quoi := Mots.simple(suite)
	var a_oter: Array = []
	var compteur := false
	if quoi in TOUT:
		a_oter = fenetres.duplicate()
		compteur = _compteur_visible()
	elif quoi == "":
		a_oter = fenetres.slice(-1)
		compteur = a_oter.is_empty() and _compteur_visible()
	else:
		var designee: Dictionary = _designee(suite)[0]
		if not designee.is_empty():
			a_oter = [designee]
		else:
			compteur = _couper(suite)[0] == IMAGES and _compteur_visible()
	if a_oter.is_empty() and not compteur:
		return _non("Rien à enlever." if quoi == "" or quoi in TOUT else "Pas de fenêtre « %s » à l'écran.\n%s" % [suite.strip_edges(), _liste()])
	var noms: PackedStringArray = []
	if compteur:
		_compteur().montrer(false)
		_noter("enlevée : %s, %s" % [IMAGES, DESSUS])
		noms.append(reglages["contenus"][IMAGES]["nom"])
	for fenetre: Dictionary in a_oter:
		_demonter(fenetre)
		_noter("enlevée : n° %d, %s, %s" % [fenetre["id"], fenetre["contenu"], fenetre["place"]])
		noms.append(reglages["contenus"][fenetre["contenu"]]["nom"])
	_suivre_le_nombre()
	_prevoir()
	return _garder("C'est enlevé : %s." % ", ".join(noms))


func _deplacer(suite: String) -> Dictionary:
	var trouve := _designee(suite)
	var fenetre: Dictionary = trouve[0]
	var place := _place(trouve[1])
	var du_compteur: bool = fenetre.is_empty() and _couper(suite)[0] == IMAGES and _compteur_visible()
	if fenetre.is_empty() and not du_compteur:
		return _non("Quelle fenêtre ? Par exemple : /fenetre deplacer degats bas gauche\n%s" % _liste())
	if place == "":
		return _non(_place_inconnue(trouve[1]))
	if du_compteur:
		if place == DESSUS:
			return _oui("Elle y est déjà.")
		var fait := _creer(IMAGES, place, "")
		if fait["ok"]:
			_compteur().montrer(false)
		return fait
	if _au_compteur(fenetre["contenu"], place):
		_demonter(fenetre)
		_suivre_le_nombre()
		_compteur().montrer(true)
	else:
		place = _place_possible(place)
		fenetre["place"] = place
		_placer()
	_noter("déplacée : n° %d, %s, %s" % [fenetre["id"], fenetre["contenu"], place])
	return _garder("Déplacée : %s, %s." % [reglages["contenus"][fenetre["contenu"]]["nom"], _nom_de_place(place)])


func _liste() -> String:
	var lignes: PackedStringArray = []
	if _compteur_visible():
		lignes.append("À l'écran : %s, %s" % [reglages["contenus"][IMAGES]["nom"], _nom_de_place(DESSUS)])
	for f in fenetres:
		lignes.append("À l'écran : n° %d, %s, %s" % [f["id"], reglages["contenus"][f["contenu"]]["nom"], _nom_de_place(f["place"])])
	if lignes.is_empty():
		lignes.append("Aucune petite fenêtre à l'écran.")
	lignes.append_array(_possibles())
	lignes.append("Places : %s. Chat ouvert, elles se tirent aussi à la souris." % _les_places())
	return "\n".join(lignes)


# Chaque ligne se clique dans le chat.
func _possibles() -> Array:
	return reglages["contenus"].keys().map(func(c: String) -> String:
		return "/fenetre ajouter %s : %s" % [c, reglages["contenus"][c]["nom"]])


func _exemples() -> Array:
	return ["/fenetre ajouter degats sous la minimap : en ajoute une", "/fenetre deplacer degats bas gauche : la change de place",
		"/fenetre enlever degats : l'enlève", "/fenetre liste : ce qu'on peut montrer, et où"]


func _les_places() -> String:
	return ", ".join(reglages["places"].values().map(func(p: Dictionary) -> String: return p["nom"]))


func _nom_de_place(place: String) -> String:
	return "là où tu l'as mise" if place == SOURIS else str(reglages["places"][place]["nom"])


func _place_inconnue(dite: String) -> String:
	return "Je ne connais pas la place « %s ». Il y a : %s." % [dite.strip_edges(), _les_places()]


# --- Comprendre ce qui est tapé --------------------------------------------------

# Celui de [param choix] qui ressemble le plus à [param dit], "" si aucun.
func _reconnaitre(dit: String, choix: Array, autres_noms: Callable) -> String:
	var voulu := _sans_petits_mots(dit)
	var trouve := ""
	var mieux := 0.0
	for un: String in choix:
		var ressemble := _ressemblance(voulu, [un] + autres_noms.call(un))
		if ressemble >= RECONNU and ressemble > mieux:
			trouve = un
			mieux = ressemble
	return trouve


static func _ressemblance(voulu: String, noms: Array) -> float:
	if voulu == "":
		return 0.0
	return noms.map(func(nom: String) -> float: return Mots.ressemblance(_sans_petits_mots(nom), voulu)).max()


static func _sans_petits_mots(dit: String) -> String:
	return " ".join(Array(Mots.simple(dit).split(" ", false)).filter(func(mot: String) -> bool: return mot not in PETITS_MOTS))


func _place(dite: String) -> String:
	return _reconnaitre(dite, reglages["places"].keys(), func(p: String) -> Array: return reglages["places"][p]["noms"])


# « temps des sorts bas gauche » -> ["sorts", "bas gauche"]. Le nom prend un à quatre mots ;
# à ressemblance égale, le plus long.
func _couper(suite: String) -> Array:
	var mots := suite.strip_edges().split(" ", false)
	var trouve := ["", suite]
	var mieux := 0.0
	var avant := ""
	for combien in range(1, mini(mots.size(), 4) + 1):
		var debut := _sans_petits_mots(" ".join(mots.slice(0, combien)))
		if debut == avant:
			continue  # un petit mot de plus : il est à la suite
		avant = debut
		for contenu: String in reglages["contenus"]:
			var ressemble := _ressemblance(debut, [contenu] + reglages["contenus"][contenu]["noms"])
			if ressemble >= RECONNU and ressemble >= mieux:
				trouve = [contenu, " ".join(mots.slice(combien))]
				mieux = ressemble
	return trouve


# La fenêtre dont on parle, par son numéro ou son contenu (la dernière s'il y en a
# plusieurs), et la suite de la phrase.
func _designee(suite: String) -> Array:
	var mots := suite.strip_edges().split(" ", false)
	if not mots.is_empty() and mots[0].is_valid_int():
		for f in fenetres:
			if f["id"] == int(mots[0]):
				return [f, " ".join(mots.slice(1))]
		return [{}, " ".join(mots.slice(1))]
	var coupe := _couper(suite)
	var celles := _celles(coupe[0])
	return [celles.back() if not celles.is_empty() else {}, coupe[1]]


func _celles(contenu: String) -> Array:
	return fenetres.filter(func(f: Dictionary) -> bool: return f["contenu"] == contenu)


# Une seule ligne, sans signe invisible, courte.
func _note_propre(dite: String) -> String:
	var propre := ""
	for lettre in dite.left(int(reglages["note_lettres"]) * 2):
		var code := lettre.unicode_at(0)
		propre += lettre if code >= 32 and code != 127 else " "
	return propre.strip_edges().left(int(reglages["note_lettres"])).strip_edges()


# --- Le compteur d'images (affiche_fps.gd) ----------------------------------------

func _compteur() -> Node:
	if not is_inside_tree():  # la carte se referme
		return null
	return get_tree().get_first_node_in_group("affiche_fps")


func _compteur_visible() -> bool:
	return _compteur() != null and _compteur().visible


func _au_compteur(contenu: String, place: String) -> bool:
	return contenu == IMAGES and place == DESSUS and _compteur() != null


# Une fenêtre ne tient pas au-dessus de la minimap.
func _place_possible(place: String) -> String:
	return reglages["places"].get(place, {}).get("sinon", place)


# --- À l'écran ----------------------------------------------------------------------

func _monter(fenetre: Dictionary) -> void:
	var panneau := PanelContainer.new()
	panneau.name = "Fenetre%d" % fenetre["id"]
	panneau.theme_type_variation = &"FondSuivi"  # celui des quêtes, dans tous les styles
	panneau.custom_minimum_size.x = reglages["contenus"][fenetre["contenu"]]["largeur"]
	panneau.mouse_default_cursor_shape = Control.CURSOR_MOVE
	panneau.gui_input.connect(_sur_souris.bind(fenetre))
	var etiquette := SuiviQuetes.etiquette("", int(reglages["taille_texte"]), Color.WHITE)
	if fenetre["contenu"] != "note":  # un nombre ne va pas à la ligne
		etiquette.autowrap_mode = TextServer.AUTOWRAP_OFF
		etiquette.clip_text = true
		etiquette.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	panneau.add_child(etiquette)
	_couche.add_child(panneau)
	if fenetre["contenu"] == "note":  # tout de suite : sans largeur, une note aurait une lettre par ligne
		etiquette.size.x = panneau.custom_minimum_size.x - panneau.get_theme_stylebox("panel").get_minimum_size().x
	_panneaux[fenetre["id"]] = panneau
	panneau.minimum_size_changed.connect(_prevoir)
	_permettre_la_souris()
	_ecrire_le_texte(fenetre)
	_prevoir()


func _demonter(fenetre: Dictionary) -> void:
	fenetres.erase(fenetre)
	if _tiree == fenetre["id"]:
		_tiree = 0
	if _panneaux.has(fenetre["id"]):
		_panneaux[fenetre["id"]].queue_free()
		_panneaux.erase(fenetre["id"])


func _suivre_le_nombre() -> void:
	if fenetres.is_empty():
		_minuterie.stop()
	elif _minuterie.is_stopped():
		_minuterie.start()
	_contenus.ecouter(not _celles("degats").is_empty())


func _ecrire_les_textes() -> void:
	for fenetre in fenetres:
		_ecrire_le_texte(fenetre)


func _ecrire_le_texte(fenetre: Dictionary) -> void:
	var panneau: Control = _panneaux.get(fenetre["id"])
	if panneau == null or not panneau.visible or get_tree().get_first_node_in_group("joueur") == null:
		return
	var texte := _contenus.texte(fenetre["contenu"], fenetre["texte"])
	var etiquette: Label = panneau.get_child(0)
	if etiquette.text != texte:
		etiquette.text = texte


# --- Où ------------------------------------------------------------------------------

func _trouver_les_voisins() -> void:
	var hud := get_node("../Hud")
	var candidats := {
		"vie": hud.get_node("Racine/ZoneVitales"),
		"sorts": hud.barre_sorts,
		"objets": hud._barre_objets,
		"experience": hud.barre_experience,
		"boutons": hud.barre_actions,
		"boutons_gauche": hud.get("barre_actions_gauche"),
		"minimap": get_node("../Minimap/ZoneMinimap"),
		"compteur": _compteur(),
		"quetes": get_node("../SuiviQuetes").panneau if has_node("../SuiviQuetes") else null,
	}
	for nom: String in candidats:
		var voisin: Control = candidats[nom]
		if voisin != null:
			_voisins[nom] = voisin
			voisin.item_rect_changed.connect(_prevoir)
			voisin.visibility_changed.connect(_prevoir)


# Ce qu'elles ne doivent pas couvrir : nom -> Rect2.
func _occupes(ecran: Vector2) -> Dictionary:
	var occupes := {}
	for nom: String in _voisins:
		var voisin: Control = _voisins[nom]
		if voisin.is_visible_in_tree() and voisin.size.x > 0.0 and voisin.size.y > 0.0:
			occupes[nom] = voisin.get_global_rect()
	for nom: String in reglages["reserves"]:
		var r: Array = reglages["reserves"][nom]
		occupes[nom] = Rect2(ecran.x * r[0] + r[2], ecran.y * r[1] + r[3], r[4], r[5])
	# Le chat, même fermé : la place qu'il prend quand il s'ouvre, dite par lui (terminal_test.gd).
	var tailles := AideCommandes.donnees()
	var chat := get_tree().get_first_node_in_group("terminal")
	var haut: float = chat._hauteur_ouvert(tailles) if chat != null else tailles["hauteur_des_douze"]
	occupes["chat"] = Rect2(20.0, ecran.y - 130.0 - haut, tailles["largeur"], haut)
	return occupes


# Plusieurs changements dans la même image ne font qu'un placement.
func _prevoir() -> void:
	if not _placement_prevu and not (fenetres.is_empty() and _invitees.is_empty()):
		_placement_prevu = true
		_placer_enfin.call_deferred()


func _placer_enfin() -> void:
	_placement_prevu = false
	if is_inside_tree():
		_placer()


# Donne sa place à chaque fenêtre, dans l'ordre d'arrivée. Renvoie id -> Rect2 ; celle qui n'a
# de place nulle part est cachée en attendant.
func _placer() -> Dictionary:
	var ecran := get_viewport().get_visible_rect().size
	var occupes := _occupes(ecran)
	var pris: Array = occupes.values()
	var places := {}
	for fenetre: Dictionary in _invitees + fenetres:
		var panneau: Control = _panneaux.get(fenetre["id"])
		if panneau == null or _tiree == fenetre["id"] or fenetre.get("cachee", false):
			continue
		var taille := panneau.get_combined_minimum_size()
		var voulu := _voulu(fenetre, taille, ecran, occupes)
		var point: Variant = _au_plus_pres(voulu, taille, ecran, pris if fenetre["id"] > 0 else _sans_gener(pris, occupes, ecran, fenetre["place"] == SOURIS))
		if point == null and fenetre["id"] < 0:  # elle dit quoi faire : elle reste, quitte à couvrir
			point = voulu.clamp(Vector2.ZERO, (ecran - taille).max(Vector2.ZERO))
		if (point != null) != panneau.visible:
			panneau.visible = point != null
			_noter("n° %d, %s : %s" % [fenetre["id"], fenetre["contenu"], "de retour" if point != null else "cachée, plus de place à l'écran"])
			if fenetre["id"] > 0:
				_ecrire_le_texte(fenetre)
		if point == null:
			continue
		panneau.position = point
		panneau.size = taille
		places[fenetre["id"]] = Rect2(point, taille)
		pris.append(places[fenetre["id"]])
	return places


# Pour celle d'un autre système : seulement ce que le chat fermé écrit, et jamais au milieu,
# là où l'on se bat, sauf si le joueur l'y a tirée.
func _sans_gener(pris: Array, occupes: Dictionary, ecran: Vector2, tiree: bool) -> Array:
	var gene := pris.filter(func(r: Rect2) -> bool: return r != occupes["chat"])
	gene.append(_chat_ferme(ecran))
	if not tiree:
		gene.append(_milieu(ecran))
	return gene


func _chat_ferme(ecran: Vector2) -> Rect2:
	var tailles := AideCommandes.donnees()
	return Rect2(20.0, ecran.y - 130.0 - tailles["hauteur_ferme"], tailles["largeur"], tailles["hauteur_ferme"])


func _milieu(ecran: Vector2) -> Rect2:
	var part: Array = reglages["milieu"]
	return Rect2(ecran * Vector2(part[0], part[1]), ecran * Vector2(part[2], part[3]))


func _voulu(fenetre: Dictionary, taille: Vector2, ecran: Vector2, occupes: Dictionary) -> Vector2:
	if fenetre["place"] == SOURIS:
		return Vector2(fenetre["coin"][0], fenetre["coin"][1]) * ecran + Vector2(fenetre["x"], fenetre["y"])
	var place: Dictionary = reglages["places"][fenetre["place"]]
	var ecart := float(reglages["ecart_px"])
	if occupes.has(place.get("contre", "")):
		var voisin: Rect2 = occupes[place["contre"]]
		var x := voisin.position.x if voisin.get_center().x < ecran.x / 2.0 else voisin.end.x - taille.x
		match place["cote"]:
			"dessous": return Vector2(x, voisin.end.y + ecart)
			"dessus": return Vector2(x, voisin.position.y - ecart - taille.y)
			"gauche": return Vector2(voisin.position.x - ecart - taille.x, voisin.position.y)
	var marge := Vector2.ONE * float(reglages["marge_px"])
	return marge + (ecran - taille - 2.0 * marge) * Vector2(place["part"][0], place["part"][1])


# Le point libre le plus proche de [param voulu], null s'il n'y en a pas. Une place libre au
# plus près touche toujours le bord d'un voisin : seuls ces bords-là sont essayés, du plus
# près au plus loin, et on s'arrête dès que rien ne peut être plus près.
func _au_plus_pres(voulu: Vector2, taille: Vector2, ecran: Vector2, pris: Array) -> Variant:
	var ecart := float(reglages["ecart_px"])
	var fin := (ecran - taille).max(Vector2.ZERO)
	voulu = voulu.clamp(Vector2.ZERO, fin)
	var xs: Array[float] = [voulu.x]
	var ys: Array[float] = [voulu.y]
	for r: Rect2 in pris:
		xs.append_array([r.position.x - ecart - taille.x, r.end.x + ecart])
		ys.append_array([r.position.y - ecart - taille.y, r.end.y + ecart])
	xs = xs.filter(func(x: float) -> bool: return x >= 0.0 and x <= fin.x)
	ys = ys.filter(func(y: float) -> bool: return y >= 0.0 and y <= fin.y)
	xs.sort_custom(func(a: float, b: float) -> bool: return absf(a - voulu.x) < absf(b - voulu.x))
	ys.sort_custom(func(a: float, b: float) -> bool: return absf(a - voulu.y) < absf(b - voulu.y))
	var trouve: Variant = null
	var loin := INF
	for x in xs:
		if absf(x - voulu.x) >= loin:
			break
		for y in ys:
			var distance := voulu.distance_to(Vector2(x, y))
			if distance >= loin:
				break
			if _est_libre(Rect2(Vector2(x, y), taille), pris):
				trouve = Vector2(x, y)
				loin = distance
				break
	return trouve


static func _est_libre(place: Rect2, pris: Array) -> bool:
	for r: Rect2 in pris:
		if r.intersects(place):
			return false
	return true


# --- À la souris --------------------------------------------------------------------

# Seulement chat ouvert : jeu en pause, aucun clic de combat à prendre.
func _permettre_la_souris() -> void:
	if not is_inside_tree():
		return
	var chat := get_tree().get_first_node_in_group("terminal")
	var permise: bool = get_tree().paused and chat != null and chat.est_ouvert()
	if not permise:
		_lacher()
	for id: int in _panneaux:
		if id > 0:
			_panneaux[id].mouse_filter = Control.MOUSE_FILTER_STOP if permise else Control.MOUSE_FILTER_IGNORE


func _sur_souris(evenement: InputEvent, fenetre: Dictionary) -> void:
	if evenement is InputEventMouseButton and evenement.button_index == MOUSE_BUTTON_LEFT:
		if evenement.pressed:
			_tiree = fenetre["id"]
		else:
			_lacher()
	elif evenement is InputEventMouseMotion and _tiree == fenetre["id"]:
		var panneau: Control = _panneaux[_tiree]
		panneau.position = (panneau.position + evenement.relative).clamp(Vector2.ZERO, get_viewport().get_visible_rect().size - panneau.size)


func _lacher() -> void:
	var tirees := (_invitees + fenetres).filter(func(f: Dictionary) -> bool: return f["id"] == _tiree)
	_tiree = 0
	if tirees.is_empty():
		return
	var fenetre: Dictionary = tirees[0]
	var panneau: Control = _panneaux[fenetre["id"]]
	var ecran := get_viewport().get_visible_rect().size
	var milieu := panneau.get_rect().get_center()
	var coin := Vector2(float(milieu.x > ecran.x / 2.0), float(milieu.y > ecran.y / 2.0))
	var ecart := (panneau.position - coin * ecran).round()
	fenetre["coin"] = [coin.x, coin.y]
	fenetre["x"] = ecart.x
	fenetre["y"] = ecart.y
	fenetre["place"] = SOURIS
	_placer()
	_noter("déplacée à la souris : n° %d, %s, %s du coin %s" % [fenetre["id"], fenetre["contenu"], ecart, coin])
	if fenetre.has("deplacee"):
		fenetre["deplacee"].call({"coin": fenetre["coin"], "x": fenetre["x"], "y": fenetre["y"]})
	else:
		_garder("")


# --- Le fichier -----------------------------------------------------------------------

func _suivant() -> int:
	var plus_grand := 0
	for fenetre in fenetres:
		plus_grand = maxi(plus_grand, fenetre["id"])
	return plus_grand + 1


func _lire() -> void:
	if fichier == "" or not FileAccess.file_exists(fichier):
		return
	var texte := FileAccess.get_file_as_string(fichier)
	var lecteur := JSON.new()  # parse_string ferait une erreur au journal
	if texte.length() > FICHIER_MAX or lecteur.parse(texte) != OK or not lecteur.data is Dictionary \
			or not lecteur.data.get("fenetres") is Array:
		var cote := "%s.abime-%d" % [fichier, int(Time.get_unix_time_from_system())]
		DirAccess.rename_absolute(fichier, cote)
		_noter("fichier abîmé, mis de côté (%s) : aucune fenêtre" % cote.get_file())
		return
	for lue: Variant in lecteur.data["fenetres"]:
		var fenetre := _saine(lue)
		if fenetre.is_empty():
			_noter("une ligne illisible est laissée de côté")
		else:
			fenetres.append(fenetre)


# La fiche lue, réduite à ce qu'on connaît ; {} si elle ne va pas.
func _saine(lue: Variant) -> Dictionary:
	if not lue is Dictionary or fenetres.size() >= int(reglages["au_plus"]) or not lue.get("contenu") is String \
			or not reglages["contenus"].has(lue["contenu"]) or not lue.get("place") is String:
		return {}
	var contenu: String = lue["contenu"]
	var texte := _note_propre(lue["texte"]) if contenu == "note" and lue.get("texte") is String else ""
	if contenu == "note" and (texte == "" or _celles(contenu).size() >= int(reglages["notes_au_plus"])) \
			or contenu != "note" and not _celles(contenu).is_empty():
		return {}
	var fenetre := {"id": _suivant(), "contenu": contenu, "place": _place_possible(lue["place"]), "texte": texte}
	if fenetre["place"] == SOURIS:
		var coin: Variant = lue.get("coin")
		if not coin is Array or coin.size() != 2 or not [coin[0], coin[1], lue.get("x"), lue.get("y")].all(_est_un_nombre):
			return {}
		fenetre.merge({"coin": [float(coin[0] > 0.5), float(coin[1] > 0.5)], "x": float(lue["x"]), "y": float(lue["y"])})
	elif not reglages["places"].has(fenetre["place"]):
		return {}
	return fenetre


static func _est_un_nombre(valeur: Variant) -> bool:
	return (valeur is float or valeur is int) and is_finite(valeur) and absf(valeur) < 10000.0


# D'abord à côté, puis à la place : une écriture coupée ne perd rien.
func _ecrire() -> bool:
	if fichier == "":
		return true
	var texte := JSON.stringify({"version": VERSION, "fenetres": fenetres}, "\t")
	var ouvert := FileAccess.open(fichier + ".tmp", FileAccess.WRITE)
	if ouvert == null:
		push_warning("petites_fenetres.gd : fenêtres pas écrites, %s (%s)" % [fichier, error_string(FileAccess.get_open_error())])
		return false
	ouvert.store_string(texte)
	ouvert.close()
	return FileAccess.get_file_as_string(fichier + ".tmp") == texte and DirAccess.rename_absolute(fichier + ".tmp", fichier) == OK


func _garder(texte: String) -> Dictionary:
	if _ecrire():
		return _oui(texte)
	_noter("fichier pas écrit")
	return _oui(texte + " Le fichier n'a pas pu être écrit : ce ne sera pas gardé.")


static func _oui(texte: String) -> Dictionary:
	return {"ok": true, "texte": texte}


static func _non(texte: String) -> Dictionary:
	return {"ok": false, "texte": texte}


func _noter(texte: String) -> void:
	get_node("/root/Debug").noter("fenetres", texte)

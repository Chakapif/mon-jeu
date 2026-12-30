extends VBoxContainer
## =============================================================================
## onglet_lancer.gd — « Lancer », le premier onglet de F1 : un bouton par commande
## =============================================================================
## Système « f1_lancer » (carte d'essai). Rien n'est listé ici : les commandes, leurs
## familles et leurs phrases sont celles de /aide (aide_commandes.gd), les valeurs à
## choisir viennent de « boutons » dans data/chat_lisible.json, ou des paramètres que la
## commande déclare (commandes_terminal.gd). Une commande nouvelle a donc son bouton toute
## seule. Un clic ferme F1 et passe par le terminal, comme si on l'avait tapée.
## Rien n'est construit avant la première ouverture.

const Commandes := preload("res://scripts/commandes_terminal.gd")
const Aide := preload("res://scripts/aide_commandes.gd")
const EmmeneMoi := preload("res://scripts/emmene_moi.gd")
const PassageMonde := preload("res://scripts/mondes/passage_monde.gd")
const Mots := preload("res://scripts/mots_proches.gd")
const ChoixAllume := preload("res://scripts/choix_allume.gd")
const Groupees := preload("res://scripts/commandes_groupees.gd")
const ThemeInterface := preload("res://scripts/theme_interface.gd")
const SYSTEME := "f1_lancer"
const SECTION := "f1"
const ESSAIS := "essais"  # les commandes que l'aide ne montre pas
const RECONNU := 0.7  # « vauge » trouve « vague »
const COMBIEN := [1, 3, 5, 10]

static var _favoris: Array = []  # des lignes de commande, dans l'ordre où on les a choisies
static var _replies: Array = []  # les groupes refermés
static var _lu := false

var _panneau: Node
var tete: HBoxContainer  # la recherche et les favoris : onglets_f1.gd la pose au-dessus de tous les onglets
var recherche: LineEdit
var entree_lance := true  # Entrée lance le premier bouton trouvé
var _choisir: Button
var arret: Button
var _groupes: VBoxContainer
var _montres: Array = []    # les commandes déjà posées
var _sections: Array = []   # {"groupe": FoldableContainer, "lignes": [{"noeud", "texte"}]}
var _etats: Array[Callable] = []
var _nombres := {}          # commande -> combien
var _en_pause := false      # la pause est la nôtre
var _a_confirmer: Button
var _je_plie := false       # la recherche plie ou déplie, pas le joueur


## Les boutons d'une commande : [{"ligne", "nom", "confirmer"}]. Vide : raison() dit pourquoi.
static func boutons_de(arbre: SceneTree, nom: String) -> Array:
	var voulus: Variant = Aide.donnees()["boutons"].get(nom)
	if voulus is String:
		return []
	if voulus is Dictionary:
		voulus = valeurs(arbre, voulus["liste"])
	if voulus is Array:
		return voulus.map(func(v: Dictionary) -> Dictionary: return {"nom": v["nom"],
			"ligne": ("/%s %s" % [nom, v["suite"]]).strip_edges(), "confirmer": v.get("confirmer", "")})
	var parametres := Commandes.parametres(nom)
	for cle: String in parametres:
		if parametres[cle].has("parmi"):
			return parametres[cle]["parmi"].map(func(valeur: Variant) -> Dictionary:
				return {"nom": _titre(str(valeur)), "ligne": "/%s %s=%s" % [nom, cle, valeur], "confirmer": ""})
	var ligne: String = Aide.fiche_de("/" + nom).get("exemple", "/" + nom)
	if ligne == "/" + nom and parametres.values().any(func(p: Dictionary) -> bool: return not p.has("defaut")):
		return []  # il lui faut une valeur, et personne ne dit laquelle
	return [{"nom": _titre(ligne.get_slice(" ", 1)) if " " in ligne else _titre(nom), "ligne": ligne, "confirmer": ""}]


## Pourquoi une commande n'a pas de bouton, dit dans chat_lisible.json. "" : rien n'est dit.
static func raison(nom: String) -> String:
	var voulus: Variant = Aide.donnees()["boutons"].get(nom)
	return voulus if voulus is String else ""


static func _titre(mot: String) -> String:
	mot = mot.replace("_", " ")
	return mot.left(1).to_upper() + mot.substr(1)


## Les valeurs que la carte connaît elle-même : lieux, mondes, ennemis, gestes, objets.
static func valeurs(arbre: SceneTree, sorte: String) -> Array:
	match sorte:
		"lieux":  # ceux qui lancent autre chose ont déjà leur commande
			return EmmeneMoi.lieux(arbre).filter(func(l: Dictionary) -> bool: return not l.has("commande") and not l.has("puis")).map(
				func(l: Dictionary) -> Dictionary: return {"suite": l["id"], "nom": _titre(l["nom"]), "autres": l.get("noms", [])})
		"mondes":
			var mondes := PassageMonde.mondes()
			return mondes.keys().filter(func(id: String) -> bool: return not id.begins_with("_")).map(
				func(id: String) -> Dictionary: return {"suite": id, "nom": mondes[id]["nom"]}) + [{"suite": "", "nom": "Revenir sur la carte"}]
		"ennemis":
			var panneau := arbre.get_first_node_in_group("panneau_f1")
			return panneau.squelettes().map(func(id: String) -> Dictionary:
				return {"suite": id, "nom": Catalogue.obtenir_pnj(id)["nom"]}) if panneau != null else []
		"gestes":
			var gestes := arbre.get_first_node_in_group("gestes_boss")
			return Array(gestes.disponibles()).map(func(id: String) -> Dictionary:
				return {"suite": id, "nom": _titre(id)}) if gestes != null else []
		"objets":  # ce qui s'équipe se tire au hasard dans l'onglet Réglages
			return Catalogue.lister_objets().filter(func(o: Dictionary) -> bool: return str(o.get("emplacement", "")) == "").map(
				func(o: Dictionary) -> Dictionary: return {"suite": o["id"], "nom": o["nom"]})
	push_warning("onglet_lancer.gd : liste inconnue « %s »" % sorte)
	return []


## Ce qui tourne en ce moment : [{"nom", "arreter": Callable}].
static func en_cours(arbre: SceneTree) -> Array:
	var trouves := []
	var vagues := arbre.get_first_node_in_group("vagues")
	if vagues != null and vagues.en_cours():
		trouves.append({"nom": "les vagues", "ligne": "/vague stop"})
	var final := arbre.get_first_node_in_group("boss_final")
	if final != null and final.en_cours() and final.essai.en_essai:
		trouves.append({"nom": "l'essai contre Sauron", "ligne": "/phase 0"})
	var gestes := arbre.get_first_node_in_group("gestes_boss")
	if gestes != null and gestes.en_cours():
		trouves.append({"nom": "le geste", "ligne": "/geste stop"})
	for essai: Node in arbre.get_nodes_in_group("essai_en_cours"):
		trouves.append({"nom": "l'essai", "noeud": essai})
	return trouves


func _init(panneau: Node) -> void:
	_panneau = panneau
	name = "Lancer"
	tete = HBoxContainer.new()
	add_child(tete)
	recherche = LineEdit.new()
	recherche.name = "Recherche"
	recherche.placeholder_text = "Chercher : vague, lac, potion…"
	recherche.clear_button_enabled = true
	recherche.context_menu_enabled = false
	recherche.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	recherche.text_changed.connect(filtrer.unbind(1))
	recherche.text_submitted.connect(_lancer_le_premier.unbind(1))
	# On écrit : le héros ne doit ni marcher ni lancer de sort.
	recherche.focus_entered.connect(_pauser.bind(true))
	recherche.focus_exited.connect(_pauser.bind(false))
	tete.add_child(recherche)
	_choisir = Button.new()
	_choisir.name = "ChoisirFavoris"
	_choisir.text = "Choisir mes favoris"
	_choisir.tooltip_text = "Allumé : un clic sur un bouton l'ajoute à tes favoris, ou l'en retire, sans rien lancer."
	_choisir.toggle_mode = true
	_choisir.focus_mode = Control.FOCUS_NONE
	ChoixAllume.dorer(_choisir)
	_choisir.toggled.connect(func(_oui: bool) -> void: _marquer_les_favoris())
	tete.add_child(_choisir)
	arret = Button.new()
	arret.name = "Arreter"
	arret.focus_mode = Control.FOCUS_NONE
	arret.visible = false
	arret.pressed.connect(arreter)
	add_child(arret)
	var defilement := ScrollContainer.new()
	defilement.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	defilement.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(defilement)
	_groupes = VBoxContainer.new()
	_groupes.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	defilement.add_child(_groupes)


## Le panneau s'ouvre ou se ferme.
func montrer(ouvert: bool) -> void:
	if not ouvert:
		recherche.release_focus()
		_pauser(false)
		return
	_lire_les_choix()
	var voulus := _commandes()
	if voulus != _montres:
		_montres = voulus
		_construire()
	_oublier_la_confirmation()
	relire()


func relire() -> void:
	var essais := en_cours(get_tree())
	arret.visible = not essais.is_empty()
	arret.text = "Arrêter : %s" % ", ".join(essais.map(func(e: Dictionary) -> String: return e["nom"]))
	for etat in _etats:
		etat.call()


## Arrête tout ce qui tourne, comme les commandes de chacun.
func arreter() -> void:
	var essais := en_cours(get_tree())
	_panneau.basculer()
	for essai: Dictionary in essais:
		if essai.has("noeud"):
			get_node("/root/Debug").noter("terminal", "bouton Arrêter de F1 : %s" % essai["noeud"].name)
			essai["noeud"].arreter("bouton de F1")
		else:
			_envoyer(essai["ligne"])


# [{"commande", "famille", "phrase", "boutons"}], dans l'ordre de /aide.
func _commandes() -> Array:
	if Groupees.actif():
		return _par_les_douze()
	var toutes := []
	for famille: Dictionary in Aide.donnees()["familles"] + [{"id": Aide.AUTRES, "nom": "le reste"}]:
		for nom: String in Aide.commandes_de(famille["id"]):
			var boutons := boutons_de(get_tree(), nom)
			if not boutons.is_empty():
				toutes.append({"commande": nom, "famille": _titre(famille["nom"]),
					"phrase": _titre(Aide.description(nom)), "boutons": boutons})
	return toutes


# Les mêmes groupes que /aide, puis les outils.
func _par_les_douze() -> Array:
	var toutes := []
	var noms := Aide.noms().filter(func(nom: String) -> bool: return nom != "aide" and Aide.marche_ici(nom))
	var groupes := Groupees.groupes().map(func(g: Dictionary) -> Array: return [g["id"], "%s : %s" % [_titre(g["id"]), g["nom"]]])
	for groupe: Array in groupes + [[Groupees.TECHNIQUE, "Outils"], [ESSAIS, "Essais"]]:
		for nom: String in noms.filter(func(n: String) -> bool:
				if Aide.cachee(n):
					return groupe[0] == ESSAIS
				var id := Groupees.groupe_de(n)
				return (id if not Groupees.groupe(id).is_empty() else Groupees.TECHNIQUE) == groupe[0]):
			var boutons := boutons_de(get_tree(), nom)
			if not boutons.is_empty():
				toutes.append({"commande": nom, "famille": groupe[1],
					"phrase": _titre(Aide.donnees()["phrases_des_boutons"].get(nom, Aide.description(nom))), "boutons": boutons})
	return toutes


func _construire() -> void:
	for enfant in _groupes.get_children():
		_groupes.remove_child(enfant)
		enfant.queue_free()
	_sections.clear()
	_etats.clear()
	_poser_les_favoris()
	var section := {}
	for commande: Dictionary in _montres:
		if section.get("nom") != commande["famille"]:
			section = _section(commande["famille"])
		_poser(section, commande)
	_marquer_les_favoris()
	filtrer()


## Un titre qui se plie et se déplie, sans le fond gris de Godot.
static func groupe_pliable(nom: String, couleur: Color) -> FoldableContainer:
	var groupe := FoldableContainer.new()
	groupe.title = nom
	groupe.focus_mode = Control.FOCUS_NONE
	for style: String in ["title_panel", "title_hover_panel", "title_collapsed_panel", "title_collapsed_hover_panel", "panel", "focus"]:
		groupe.add_theme_stylebox_override(style, StyleBoxEmpty.new())
	for voulue: String in ["font_color", "collapsed_font_color", "hover_font_color"]:
		groupe.add_theme_color_override(voulue, couleur)
	return groupe


func _section(nom: String) -> Dictionary:
	var groupe := groupe_pliable(nom, get_theme_color("font_color", "Rubrique"))
	groupe.folded = nom in _replies
	groupe.folding_changed.connect(_sur_repli.bind(nom))
	_groupes.add_child(groupe)
	var colonne := VBoxContainer.new()
	groupe.add_child(colonne)
	var section := {"nom": nom, "groupe": groupe, "colonne": colonne, "lignes": []}
	_sections.append(section)
	return section


func _poser(section: Dictionary, commande: Dictionary) -> void:
	var bloc := VBoxContainer.new()
	bloc.name = "Bloc_" + commande["commande"]
	section["colonne"].add_child(bloc)
	var phrase := Label.new()
	phrase.text = commande["phrase"]
	phrase.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	phrase.add_theme_font_size_override("font_size", 14)
	bloc.add_child(phrase)
	var combien := _choix_du_nombre(commande["commande"])
	if combien != null:
		bloc.add_child(combien)
	var rangee := HFlowContainer.new()
	bloc.add_child(rangee)
	for bouton: Dictionary in commande["boutons"]:
		rangee.add_child(_bouton(commande["commande"], bouton))
	section["lignes"].append({"noeud": bloc, "rangee": rangee,
		"texte": Mots.simple("%s %s" % [commande["commande"], commande["phrase"]])})


func _bouton(commande: String, voulu: Dictionary) -> Button:
	var bouton := Button.new()
	bouton.name = String(voulu["ligne"].substr(1)).validate_node_name().replace(" ", "_")
	bouton.text = voulu["nom"]
	bouton.tooltip_text = voulu["ligne"]
	bouton.focus_mode = Control.FOCUS_NONE
	bouton.set_meta("ligne", voulu["ligne"])
	bouton.set_meta("nom", voulu["nom"])
	bouton.pressed.connect(_sur_clic.bind(bouton, commande, voulu["confirmer"]))
	if commande == "immortel":
		_montrer_l_immortel(bouton)
	return bouton


# L'état réel, et non le dernier clic.
func _montrer_l_immortel(bouton: Button) -> void:
	bouton.toggle_mode = true
	ChoixAllume.dorer(bouton)
	_etats.append(func() -> void:
		var immortel: bool = get_node("/root/Joueur").personnage.immortel
		bouton.set_pressed_no_signal(immortel)
		bouton.icon = ChoixAllume.icone("carre_coche" if immortel else "carre_vide")
		bouton.text = "Immortel : allumé" if immortel else "Immortel : éteint")


# « nombre » ou « quantite » déclaré par la commande : 1, 3, 5 ou 10 au plus.
func _choix_du_nombre(commande: String) -> Control:
	var parametres := Commandes.parametres(commande)
	for cle: String in ["nombre", "quantite"]:
		if parametres.has(cle) and parametres[cle]["type"] == "entier":
			var rangee := HBoxContainer.new()
			rangee.name = "Combien"
			var groupe := ButtonGroup.new()
			for n: int in COMBIEN.filter(func(v: int) -> bool: return v <= parametres[cle].get("max", v)):
				var bouton := Button.new()
				bouton.name = "x%d" % n
				bouton.text = "× %d" % n
				bouton.toggle_mode = true
				bouton.button_group = groupe
				bouton.focus_mode = Control.FOCUS_NONE
				bouton.button_pressed = n == _nombres.get(commande, {}).get("n", 1)
				ChoixAllume.dorer(bouton)
				bouton.pressed.connect(func() -> void: _nombres[commande] = {"cle": cle, "n": n})
				rangee.add_child(bouton)
			return rangee
	return null


func _sur_clic(bouton: Button, commande: String, confirmer: String) -> void:
	var ligne: String = bouton.get_meta("ligne")
	if _choisir.button_pressed:
		_changer_le_favori(ligne)
		return
	if confirmer != "" and _a_confirmer != bouton:
		_oublier_la_confirmation()
		_a_confirmer = bouton
		bouton.text = "%s Cliquer encore pour continuer." % confirmer
		return
	_oublier_la_confirmation()
	var combien: Dictionary = _nombres.get(commande, {})
	if not combien.is_empty():
		ligne += " %s=%d" % [combien["cle"], combien["n"]]
	if _panneau.est_ouvert():
		_panneau.basculer()
	_envoyer(ligne)


func _oublier_la_confirmation() -> void:
	if is_instance_valid(_a_confirmer):
		_a_confirmer.text = _a_confirmer.get_meta("nom")
	_a_confirmer = null


func _envoyer(ligne: String) -> void:
	var terminal := get_tree().get_first_node_in_group("terminal")
	if terminal != null:
		terminal.lancer(ligne, "bouton de F1")
		return
	var dit := Commandes.executer(ligne, "clavier")
	get_node("/root/Debug").noter("terminal", "%s, bouton de F1 -> %s" % [ligne, dit.get_slice("\n", 0)])


# --- Chercher -------------------------------------------------------------------

func filtrer() -> void:
	var cherches := Mots.simple(recherche.text).split(" ", false)
	for section: Dictionary in _sections:
		var reste := false
		for ligne: Dictionary in section["lignes"]:
			var boutons: Array = ligne["rangee"].get_children()
			# « éléphant » : ce bouton-là seulement. Aucun ne porte le mot : la phrase compte.
			var trouves := boutons.filter(func(b: Button) -> bool: return correspond(_texte_de(b), cherches))
			if trouves.is_empty():
				trouves = boutons.filter(func(b: Button) -> bool:
					return correspond("%s %s" % [ligne["texte"], _texte_de(b)], cherches))
			for bouton: Button in boutons:
				bouton.visible = bouton in trouves
			var un := not trouves.is_empty()
			ligne["noeud"].visible = un
			reste = reste or un
		section["groupe"].visible = reste
		# Pendant une recherche, tout est déplié ; ensuite, chaque groupe reprend son pli.
		_je_plie = true
		section["groupe"].folded = cherches.is_empty() and section["nom"] in _replies
		_je_plie = false


static func _texte_de(bouton: Button) -> String:
	return Mots.simple("%s %s" % [bouton.get_meta("nom"), bouton.get_meta("ligne").substr(1)])


# Chaque mot cherché est dans le texte, à une petite faute près.
static func correspond(texte: String, cherches: PackedStringArray) -> bool:
	var mots := texte.split(" ", false)
	for cherche in cherches:
		if not cherche in texte and not Array(mots).any(func(mot: String) -> bool:
				return cherche.length() > 3 and Mots.ressemblance(mot, cherche) >= RECONNU):
			return false
	return true


## Vrai si la recherche laisse au moins un bouton.
func trouve_quelque_chose() -> bool:
	return _sections.any(func(s: Dictionary) -> bool: return s["groupe"].visible)


func _lancer_le_premier() -> void:
	if recherche.text.strip_edges() == "" or not entree_lance:
		return
	for section: Dictionary in _sections:
		for ligne: Dictionary in section["lignes"]:
			for bouton: Button in ligne["rangee"].get_children():
				if ligne["noeud"].visible and bouton.visible:
					bouton.pressed.emit()
					return


func _pauser(oui: bool) -> void:
	if oui and not get_tree().paused:
		_en_pause = true
		get_tree().paused = true
	elif not oui and _en_pause:
		_en_pause = false
		get_tree().paused = false


func _exit_tree() -> void:
	_pauser(false)


# --- Favoris et groupes refermés, gardés d'une partie à l'autre --------------------

func _poser_les_favoris() -> void:
	var boutons := {}
	for commande: Dictionary in _montres:
		for bouton: Dictionary in commande["boutons"]:
			boutons[bouton["ligne"]] = [commande["commande"], bouton, commande["phrase"]]
	var ici := _favoris.filter(func(ligne: String) -> bool: return boutons.has(ligne))
	if ici.is_empty():
		return
	var section := _section("Mes favoris")
	var rangee := HFlowContainer.new()
	rangee.name = "Favoris"
	section["colonne"].add_child(rangee)
	for ligne: String in ici:
		rangee.add_child(_bouton(boutons[ligne][0], boutons[ligne][1]))
	section["lignes"].append({"noeud": rangee, "rangee": rangee, "texte": "favoris"})


func _changer_le_favori(ligne: String) -> void:
	if ligne in _favoris:
		_favoris.erase(ligne)
	else:
		_favoris.append(ligne)
	garder("favoris", _favoris)
	get_node("/root/Debug").noter("interface", "F1, favoris : %s" % ", ".join(_favoris))
	_construire.call_deferred()  # pas pendant le clic d'un bouton qu'on retire


# En mode « choisir », une étoile devant ceux qui le sont déjà.
func _marquer_les_favoris() -> void:
	_oublier_la_confirmation()
	for section: Dictionary in _sections:
		for ligne: Dictionary in section["lignes"]:
			for bouton: Button in ligne["rangee"].get_children():
				var favori: bool = _choisir.button_pressed and bouton.get_meta("ligne") in _favoris
				if not bouton.toggle_mode:
					bouton.icon = ChoixAllume.icone("rond_plein" if favori else "rond_vide") if _choisir.button_pressed else null


func _sur_repli(replie: bool, nom: String) -> void:
	if _je_plie:
		return
	retenir_le_pli(replie, nom)


static func retenir_le_pli(replie: bool, nom: String) -> void:
	_replies.erase(nom)
	if replie:
		_replies.append(nom)
	garder("replies", _replies)


static func est_replie(nom: String) -> bool:
	return nom in _replies


static func _lire_les_choix() -> void:
	if _lu:
		return
	_lu = true
	var fichier := ConfigFile.new()
	if fichier.load(ThemeInterface.chemin_reglages) == OK:
		_favoris = Array(fichier.get_value(SECTION, "favoris", [])).duplicate()
		_replies = Array(fichier.get_value(SECTION, "replies", [])).duplicate()


## L'onglet où F1 se rouvre, "" au début.
static func onglet_garde() -> String:
	return str(lire_garde("onglet", ""))


static func lire_garde(cle: String, sinon: Variant) -> Variant:
	var fichier := ConfigFile.new()
	return fichier.get_value(SECTION, cle, sinon) if fichier.load(ThemeInterface.chemin_reglages) == OK else sinon


# Relu avant d'écrire : les volumes, l'image et le style sont dans le même fichier.
static func garder(cle: String, valeur: Variant) -> void:
	var fichier := ConfigFile.new()
	var erreur := fichier.load(ThemeInterface.chemin_reglages)
	if erreur != OK and erreur != ERR_FILE_NOT_FOUND:
		push_warning("reglages.cfg illisible : choix de F1 non gardé")
		return
	fichier.set_value(SECTION, cle, valeur)
	fichier.save(ThemeInterface.chemin_reglages)

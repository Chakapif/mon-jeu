extends Node
## =============================================================================
## debug_evenements.gd — Ce qui change sans que personne ne le dise
## =============================================================================
## Module de debug.gd (--debug). Dans le fichier de partie :
##   [etat] au départ : pause non, son coupé non, écran 1280x720 fenêtre…
##   [etat] invincible : oui (avant : non)
##   [quete] à rendre : Chasse aux squelettes
##   [amelioration] carte prise : force, 2 en tout
## Quatre regards par seconde, une ligne seulement quand quelque chose change. Un
## nouveau réglage s'ajoute dans etats(), une ligne chacun.
## Chaque son qui n'est pas un bruitage de la table (sons.gd les compte chaque
## minute) : quand il commence et quand il finit, ce qu'il joue, sur quoi et où.
##   [sons] commence : vent.ogg sur griffon#12 en (3.0, 8.0, -40.0), bus Bruitages
##   [sons] fini : vent.ogg sur griffon#12, après 2.3 s
## Chaque bouton pressé, où qu'il soit :
##   [bouton] « Reprendre » dans MenuPause/Cadre/Colonne

const PAS_S := 0.25

var _avant := {}       # état -> sa dernière valeur
var _quetes := {}      # quête -> sa dernière situation
var _cartes := {}      # carte d'amélioration -> combien
var _depuis := 0.0
var _suivies: Object   # les quêtes écoutées
var _prises: Object    # les améliorations écoutées
var _lecteurs: Array[WeakRef] = []  # tous les lecteurs de son apparus
var _jouent := {}      # lecteur (id d'objet) -> [texte, heure du début en ms]

@onready var _debug: Node = get_node("/root/Debug")


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS  # la pause se note aussi
	get_tree().node_added.connect(_sur_ajout)


func _process(delta: float) -> void:
	_depuis += delta
	if _depuis < PAS_S:
		return
	_depuis = 0.0
	regarder()


func regarder() -> void:
	_ecouter_le_joueur()
	var etats := etats()
	if _avant.is_empty():
		_noter("etat", "au départ : " + ", ".join(etats.keys().map(
			func(nom: String) -> String: return "%s %s" % [nom, etats[nom]])))
	for nom: String in etats:
		if _avant.has(nom) and _avant[nom] != etats[nom]:
			_noter("etat", "%s : %s (avant : %s)" % [nom, etats[nom], _avant[nom]])
	_avant.merge(etats, true)
	_ecouter_les_sons()


## Ce qui change la partie ou les images par seconde, en texte.
func etats() -> Dictionary:
	var fenetre := get_window()
	var donnees := {
		"pause": _oui(get_tree().paused),
		"son coupé": _oui(get_node("/root/Sons").muet),
		"volumes": ", ".join(get_node("/root/Sons").BUS.keys().map(func(nom: String) -> String:
			return "%s %d %%" % [nom, roundi(get_node("/root/Sons").obtenir_volume(nom) * 100.0)])),
		"écran": "%dx%d %s" % [fenetre.size.x, fenetre.size.y,
			"plein écran" if fenetre.mode >= Window.MODE_FULLSCREEN else "réduit"
			if fenetre.mode == Window.MODE_MINIMIZED else "fenêtre"],
		"devant": _oui(fenetre.has_focus()),
		"synchro écran": str(DisplayServer.window_get_vsync_mode()),
		"images par seconde au plus": str(Engine.max_fps),
		"échelle 3D": "%.2f" % fenetre.scaling_3d_scale,
		"anticrénelage": str(fenetre.msaa_3d),
		"immortel": _oui(get_node("/root/Joueur").personnage.immortel),
	}
	var corps := get_tree().get_first_node_in_group("joueur")
	if corps != null and corps.is_node_ready():
		donnees["invincible"] = _oui(corps.get_node("StatsVitales").invincible)
		donnees["sorts sans attente"] = _oui(corps.get_node("CombatJoueur").sans_recharge)
	return donnees


func _oui(vrai: bool) -> String:
	return "oui" if vrai else "non"


func _ecouter_le_joueur() -> void:
	var joueur := get_node("/root/Joueur")
	if joueur.quetes != _suivies:
		_suivies = joueur.quetes
		_quetes = _situations()
		joueur.quetes.change.connect(_sur_quetes)
	if joueur.ameliorations != _prises:
		_prises = joueur.ameliorations
		_cartes = _nombres()
		joueur.ameliorations.change.connect(_sur_cartes)


func _situations() -> Dictionary:
	var situations := {}
	for quete: Dictionary in Catalogue.lister_quetes():
		situations[quete["id"]] = _suivies.situation(quete["id"])
	return situations


# « prise » et « rendue » ont déjà leur ligne (dialogue.gd, progression_joueur.gd).
func _sur_quetes() -> void:
	var apres := _situations()
	for id: String in apres:
		var avant: String = _quetes.get(id, "a_donner")
		if apres[id] == "a_rendre" and avant != "a_rendre":
			_noter("quete", "à rendre : %s" % Catalogue.obtenir_quete(id)["titre"])
		elif apres[id] == "a_donner" and avant == "en_cours":
			_noter("quete", "abandonnée ou oubliée : %s" % Catalogue.obtenir_quete(id)["titre"])
	_quetes = apres


func _nombres() -> Dictionary:
	var nombres := {}
	for id: String in _prises.acquises():
		nombres[id] = _prises.nombre(id)
	return nombres


func _sur_cartes() -> void:
	var apres := _nombres()
	if apres.is_empty() and not _cartes.is_empty():
		_noter("amelioration", "toutes les cartes sont perdues (%d)" % _cartes.size())
	# Une partie qui s'ouvre est relue avant que le héros soit là : rien n'est choisi.
	var quoi := "prise" if get_tree().get_first_node_in_group("joueur") != null else "retrouvée"
	for id: String in apres:
		if apres[id] > _cartes.get(id, 0):
			_noter("amelioration", "carte %s : %s, %d en tout" % [quoi, id, apres[id]])
	_cartes = apres


# --- Les sons hors du relevé de sons.gd -------------------------------------------

func _sur_ajout(noeud: Node) -> void:
	if noeud is AudioStreamPlayer or noeud is AudioStreamPlayer2D or noeud is AudioStreamPlayer3D:
		_lecteurs.append(weakref(noeud))
	elif noeud is BaseButton and not noeud.pressed.is_connected(_sur_bouton):
		noeud.pressed.connect(_sur_bouton.bind(noeud))


func _sur_bouton(bouton: BaseButton) -> void:
	var texte: String = bouton.text if bouton is Button else ""
	# Cliqué, il a pu partir avec sa fenêtre refaite : plus de chemin, son nom suffit.
	var chemin := (str(bouton.get_path()) if bouton.is_inside_tree() else "//?/%s" % bouton.name).split("/")
	_noter("bouton", "« %s » dans %s%s" % [texte if texte != "" else bouton.name,
		"/".join(chemin.slice(maxi(chemin.size() - 4, 2), chemin.size() - 1)),
		", activé" if bouton.toggle_mode and bouton.button_pressed else ""])


## Les lecteurs de sons.gd ne comptent que pour la musique et l'ambiance : ses
## bruitages ont déjà leur relevé d'une minute.
func _ecouter_les_sons() -> void:
	var sons: Node = get_node("/root/Sons")
	var gardes: Array[WeakRef] = []
	var vus := {}
	for ref in _lecteurs:
		var lecteur: Node = ref.get_ref()
		if lecteur == null:
			continue
		gardes.append(ref)
		var boucle: Variant = sons._boucles.find_key(lecteur) if lecteur.get_parent() == sons else null
		if lecteur.get_parent() == sons and boucle == null:
			continue
		var cle := lecteur.get_instance_id()
		if lecteur.playing and lecteur.is_inside_tree() and not _jouent.has(cle):
			var texte := _decrire(lecteur, boucle)
			_jouent[cle] = [texte, Time.get_ticks_msec()]
			_noter("sons", "commence : %s, bus %s%s" % [texte, lecteur.bus, _ou(lecteur)])
		elif _jouent.has(cle) and not (lecteur.playing and lecteur.is_inside_tree()):
			_finir(cle, "")
		vus[cle] = true
	for cle: int in _jouent.keys():
		if not vus.has(cle):
			_finir(cle, ", retiré en jouant")
	_lecteurs = gardes


func _finir(cle: int, comment: String) -> void:
	var fiche: Array = _jouent[cle]
	_jouent.erase(cle)
	_noter("sons", "fini : %s, après %.1f s%s" % [fiche[0], (Time.get_ticks_msec() - fiche[1]) / 1000.0, comment])


func _decrire(lecteur: Node, boucle: Variant) -> String:
	if boucle != null:
		return "boucle %s" % boucle
	var flux: AudioStream = lecteur.stream
	var nom: String = lecteur.get_meta("evenement", "")
	if nom == "" and flux != null:
		nom = flux.resource_path.get_file() if flux.resource_path != "" else flux.resource_name \
			if flux.resource_name != "" else flux.get_class()
	return "%s sur %s" % [nom if nom != "" else "?", _debug.id_de(lecteur.get_parent())]


func _ou(lecteur: Node) -> String:
	return " en " + _debug.lieu(lecteur.global_position) if lecteur is Node3D else ""


func _noter(categorie: String, message: String) -> void:
	_debug.noter(categorie, message)

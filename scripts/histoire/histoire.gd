extends Node
## =============================================================================
## histoire.gd — L'histoire en jeu : « Là où rien ne meurt »
## =============================================================================
## Système « histoire » (carte d'essai et grand siège ; éteint sur la carte de jeu
## et sur Jeanzantest). main.gd appelle demarrer() : un seul nœud, /root/Histoire,
## qui reste d'une carte à l'autre (le grand siège est une visite).
## Il passe à deroulement.gd ce qui se passe : les lignes du journal de partie, les
## quêtes rendues, la place du héros. Il cache les morts, montre les phrases dites
## en bas de l'écran, et ajoute la commande d'essai « /histoire N ».
## Mode d'emploi : scripts/bdd/data/essai/histoire/LISEZMOI.md.

const Deroulement := preload("res://scripts/histoire/deroulement.gd")
const Recit := preload("res://scripts/histoire/recit.gd")
const Commandes := preload("res://scripts/commandes_terminal.gd")

const SYSTEME := "histoire"
const NOM := "Histoire"
const INTERVALLE_S := 0.5
const DUREE_PHRASE_S := 5.0

## À chaque ouverture de carte, après la relance des étapes (pour le code ; les données ont
## a_l_ouverture.json).
signal carte_rouverte(carte: Node)

var deroulement: Deroulement
var _attente := 0.0
var _sous_titre: Label
var _calque: CanvasLayer
var _reste_phrase := 0.0
var _copie := ""  # la partie d'avant le premier essai de ce lancement
var _scripts := {}  # id d'étape -> nœud de son script


static func actif() -> bool:
	return Catalogue.a_un_systeme(SYSTEME) and Catalogue.systeme_actif(SYSTEME)


## À l'ouverture d'une carte. Sur une carte sans l'histoire, le nœud s'en va.
static func demarrer(scene: Node) -> void:
	var racine := scene.get_tree().root
	var ancien := racine.get_node_or_null(NOM)
	if not actif():
		if ancien != null:
			ancien.queue_free()
		return
	if ancien == null:
		ancien = (load("res://scripts/histoire/histoire.gd") as GDScript).new()
		ancien.name = NOM
		racine.add_child.call_deferred(ancien)
	ancien.call_deferred("carte_ouverte")


## Le nœud de l'histoire, null hors de la carte d'essai.
static func ici(noeud: Node) -> Node:
	return noeud.get_tree().root.get_node_or_null(NOM) if noeud.is_inside_tree() else null


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE
	var joueur := get_node("/root/Joueur")
	deroulement = Deroulement.new(joueur)
	deroulement.lire_compte = func() -> Dictionary: return get_node("/root/Sauvegarde").compte
	deroulement.note.connect(func(message: String) -> void: get_node("/root/Debug").noter("histoire", message))
	deroulement.dit.connect(_montrer_phrase)
	deroulement.script_demande.connect(_lancer_script)
	deroulement.change.connect(_rafraichir)
	get_node("/root/Debug").ligne_notee.connect(deroulement.sur_trace)
	joueur.quetes.quete_rendue.connect(func(id: String, _n: int) -> void: deroulement.sur_quete_rendue(id))
	joueur.histoire.change.connect(func(_cle: String, _v: Variant) -> void: _cacher_les_morts())
	_calque = CanvasLayer.new()
	_calque.layer = 5
	add_child(_calque)
	_sous_titre = Label.new()
	_sous_titre.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_sous_titre.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_sous_titre.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_sous_titre.offset_left = -420.0
	_sous_titre.offset_right = 420.0
	_sous_titre.offset_top = -170.0
	_sous_titre.offset_bottom = -120.0
	_sous_titre.add_theme_font_size_override("font_size", 20)
	_sous_titre.add_theme_color_override("font_shadow_color", Color.BLACK)
	_sous_titre.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sous_titre.visible = false
	_calque.add_child(_sous_titre)


func _exit_tree() -> void:
	Commandes.oublier("histoire")
	Commandes.oublier("histoire_choix")
	Commandes.oublier("histoire_passer")


## La carte vient de s'ouvrir (ou de se recharger après une mort) : la partie lue
## est peut-être un autre héros.
func carte_ouverte() -> void:
	_ajouter_les_commandes()
	deroulement.avancer()
	deroulement.relancer()
	_lancer_l_ouverture()
	_cacher_les_morts()
	_rafraichir()
	carte_rouverte.emit(get_tree().current_scene)


# Chaque carte a ses commandes : elles sont remises à chaque ouverture.
func _ajouter_les_commandes() -> void:
	Commandes.ajouter("histoire", "va au début d'une quête de l'histoire (1 à 18), avec le héros et la mémoire qui vont avec",
		_commande, {"parametres": {"numero": {"type": "entier", "min": 1, "max": 99,
			"description": "le numéro de la quête"}}})
	Commandes.ajouter("histoire_choix", "choisit une option de l'étape en cours de l'histoire",
		_commande_choix, {"parametres": {"option": {"type": "texte", "description": "l'option voulue"}}})
	Commandes.ajouter("histoire_passer", "l'étape en cours de l'histoire est faite (pour un essai)",
		_commande_passer, {"parametres": {}})


func _process(delta: float) -> void:
	if _reste_phrase > 0.0:
		_reste_phrase -= delta
		_sous_titre.visible = _reste_phrase > 0.0
	_attente -= delta
	if _attente > 0.0:
		return
	_attente = INTERVALLE_S
	var heros := get_tree().get_first_node_in_group("joueur") as Node3D
	if heros != null:
		deroulement.sur_position(heros.global_position, str(get_node("/root/Sauvegarde").carte))


## Vrai si l'étape en cours attend [param id_pnj] : il parle avant son métier.
func attend(id_pnj: String) -> bool:
	return deroulement.attend(id_pnj)


## Ce que dit un PNJ quand on lui parle (dialogue.gd) ; "" : son texte habituel.
## [param libre] : il n'a pas de quête du catalogue à proposer ou à reprendre.
func replique(id_pnj: String, libre := true) -> String:
	return deroulement.replique(id_pnj, not libre)


func _commande(recus: Dictionary) -> Dictionary:
	var numero := int(recus["numero"])
	if Recit.par_numero(numero).is_empty():
		return Commandes.reponse(false, "aucune quête %d dans l'histoire" % numero)
	# Ses quêtes et la mémoire du monde vont changer pour de bon : sa partie d'avant reste à côté.
	if not _garder_la_partie():
		return Commandes.reponse(false, "ta partie n'a pas pu être copiée : rien n'a changé")
	var avant := _en_bref()
	var fiche := deroulement.preparer(numero)
	get_node("/root/Debug").noter("histoire", "essai de la quête %d : avant, %s ; après, %s ; partie d'avant : %s" % [
		numero, avant, _en_bref(), _copie.get_file() if _copie != "" else "rien à copier"])
	var essai: Dictionary = fiche.get("a_tester", {})
	var lieu: Variant = essai.get("lieu")
	var heros := get_tree().get_first_node_in_group("joueur") as Node3D
	if lieu is Array and lieu.size() == 3 and heros != null:
		heros.global_position = Vector3(lieu[0], lieu[1], lieu[2])
		if heros is CharacterBody3D:
			heros.velocity = Vector3.ZERO
	var suite := str(essai.get("commande", ""))
	if suite != "":
		Commandes.executer(suite)
	get_node("/root/Sauvegarde").demander_sauvegarde()
	return Commandes.reponse(true, "histoire : quête %d, %s%s" % [numero, fiche["titre"],
		". Ta partie d'avant est copiée." if _copie != "" else ""])


# La partie telle qu'elle est à cet instant, copiée une seule fois par lancement du jeu : les essais
# suivants ne recouvrent pas la vraie. Hors du roulement des copies (sauvegarde.gd, COPIES_AUTO), elle
# ne s'efface jamais seule. Faux : il y avait une partie, et elle n'est pas copiée.
func _garder_la_partie() -> bool:
	var sauvegarde := get_node("/root/Sauvegarde")
	if not sauvegarde.actif or _copie != "":
		return true
	sauvegarde._sauvegarder_partie()
	var copie: String = sauvegarde.garder_une_copie("histoire")
	var a_part := copie.replace(".copie-", ".avant-histoire-")
	if copie == "" or DirAccess.rename_absolute(copie, a_part) != OK:
		return false
	_copie = a_part
	return true


# Le héros en quelques mots, pour le journal.
func _en_bref() -> String:
	var joueur := get_node("/root/Joueur")
	return "niveau %d, %d objets au sac, quête d'histoire %d, %d souvenirs" % [joueur.personnage.obtenir_niveau(),
		joueur.inventaire.vers_dictionnaire().size(), int(deroulement.quete_en_cours().get("numero", 0)), joueur.histoire.faits.size()]


func _commande_choix(recus: Dictionary) -> Dictionary:
	var option := str(recus["option"])
	if deroulement.choisir(option):
		return Commandes.reponse(true, "choisi : %s" % option)
	return Commandes.reponse(false, "aucun choix de ce nom en ce moment")


func _commande_passer(_recus: Dictionary) -> Dictionary:
	var etape := deroulement.etape_en_cours()
	if etape.is_empty():
		return Commandes.reponse(false, "aucune étape en cours")
	deroulement.finir_etape(str(etape.get("id", "")))
	return Commandes.reponse(true, "étape passée : %s" % etape["journal"])


func _montrer_phrase(qui: String, texte: String, _voix: String) -> void:
	var nom := Recit.nom_de(qui) if qui != "" else ""
	_sous_titre.text = texte if nom == "" else "%s — %s" % [nom, texte]
	_sous_titre.visible = true
	_reste_phrase = DUREE_PHRASE_S


func _rafraichir() -> void:
	_lacher_les_scripts_finis()
	var hud := get_tree().current_scene.get_node_or_null("Hud") if get_tree().current_scene != null else null
	if hud != null and hud.has_method("rafraichir_journal"):
		hud.rafraichir_journal()
	get_node("/root/Sauvegarde").demander_sauvegarde()


## Un mort ne revient pas : sa place reste vide.
func _cacher_les_morts() -> void:
	var memoire = get_node("/root/Joueur").histoire
	for pnj: Node in get_tree().get_nodes_in_group("pnj_amicaux"):
		var qui := Recit.qui_est(str(pnj.get("id_pnj")))
		if qui != "" and memoire.est_mort(qui) and pnj is Node3D:
			(pnj as Node3D).visible = false
			pnj.process_mode = Node.PROCESS_MODE_DISABLED
			pnj.remove_from_group("pnj_amicaux")
			get_node("/root/Debug").noter("histoire", "place vide : %s" % qui)


## Le script d'une étape « script » : un nœud posé sur la carte (il part avec elle), ou un
## objet gardé ici. commencer(deroulement, etape) est appelé à chaque lancement, et de nouveau
## à chaque ouverture de carte : un script doit accepter d'être relancé.
func _lancer_script(etape: Dictionary) -> void:
	var cle := deroulement.cle_de_l_etape()
	_lacher_script(cle)
	var modele: Variant = load(str(etape["script"]))
	if not modele is GDScript:
		push_warning("histoire.gd : script d'étape introuvable : %s" % etape.get("script", ""))
		get_node("/root/Debug").noter("histoire", "script d'étape introuvable : %s" % etape.get("script", ""))
		return
	var fait = modele.new()
	_scripts[cle] = fait
	if fait is Node:
		var carte := get_tree().current_scene
		(carte if carte != null else self).add_child(fait)
	if fait.has_method("commencer"):
		fait.commencer(deroulement, etape)
	get_node("/root/Debug").noter("histoire", "script d'étape lancé : %s (%s)" % [etape["script"], cle])


# a_l_ouverture.json : chaque script dont « si » est vrai est posé sur la carte qui s'ouvre
# (un nœud) ; ouvrir(deroulement) est appelé. Rien n'est gardé : la carte suivante refait tout.
func _lancer_l_ouverture() -> void:
	for entree: Dictionary in Recit.a_l_ouverture():
		if not deroulement.verifie(entree.get("si", {})):
			continue
		var modele: Variant = load(str(entree["script"])) if ResourceLoader.exists(str(entree["script"])) else null
		if not modele is GDScript:
			get_node("/root/Debug").noter("histoire", "ouverture : script introuvable : %s" % entree["script"])
			continue
		var fait = modele.new()
		if fait is Node and get_tree().current_scene != null:
			get_tree().current_scene.add_child(fait)
		if fait.has_method("ouvrir"):
			fait.ouvrir(deroulement)
		get_node("/root/Debug").noter("histoire", "ouverture : %s" % entree["script"])


# Les scripts des étapes finies s'en vont.
func _lacher_les_scripts_finis() -> void:
	for cle: String in _scripts.keys():
		if cle != deroulement.cle_de_l_etape():
			_lacher_script(cle)


func _lacher_script(cle: String) -> void:
	var ancien: Variant = _scripts.get(cle)
	_scripts.erase(cle)
	if ancien is Node and is_instance_valid(ancien):
		(ancien as Node).queue_free()

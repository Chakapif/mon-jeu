extends Node
## =============================================================================
## porte_mcp.gd — L'assistant agit dans la partie en cours, sans la fermer
## =============================================================================
## Il choisit une action dans la liste commune (commandes_terminal.gd), jamais du
## code à exécuter. De son côté, outils/porte_mcp/serveur.py en fait des outils MCP.
## Godot n'a pas de serveur MCP ; ceux qui existent demandent l'éditeur ouvert ou
## exécutent du code libre : d'où cette porte, réduite à une liste fermée.
##
## Ouverte par debug.gd, seulement si tout est réuni : option --terminal, système
## « actions_essai » (carte d'essai), jeu non exporté. Sur Jeanzantest, il faut en plus
## l'option --porte-d-essai (actions_essai.gd). Rien n'écoute sur le réseau.
## Chaque demande porte le secret de ce lancement-ci. La première qui peut changer une
## partie la fait d'abord copier (sauvegarde.gd), et de même pour celle qui suit une mort.
## Tout s'affiche dans l'onglet 1 et s'écrit au journal.

const Commandes := preload("res://scripts/commandes_terminal.gd")
const PassageFichiers := preload("res://scripts/passage_fichiers.gd")
const ActionsEssai := preload("res://scripts/actions_essai.gd")
const VERSION := 1  # de la forme des messages ; la même dans serveur.py
const INTERVALLE := 0.1        # s entre deux lectures
const DEMANDE_MAX := 10000     # caractères
const EN_ATTENTE_MAX := 50
const REPONSES_GARDEES := 100

var passage: RefCounted = PassageFichiers.new("user://messages")

var _secret := Crypto.new().generate_random_bytes(16).hex_encode()
var _annonce := {}
var _attente: Array[String] = []
var _occupee := false
var _copie_faite := false
var _faites := {}  # id -> réponse : une demande reçue deux fois n'agit qu'une fois


func _ready() -> void:
	name = "PorteMCP"
	process_mode = Node.PROCESS_MODE_ALWAYS  # le chat ouvert met le jeu en pause
	var minuterie := Timer.new()
	minuterie.wait_time = INTERVALLE
	minuterie.autostart = true
	minuterie.timeout.connect(_relever)
	add_child(minuterie)
	get_node("/root/Sauvegarde").manche_commencee.connect(_sur_partie_neuve)
	_annoncer()


func _exit_tree() -> void:
	passage.fermer()
	_noter("fermée")


# La copie d'avant est celle de la partie perdue.
func _sur_partie_neuve(_numero: int) -> void:
	_copie_faite = false


# Chaque système ajoute ses commandes quand il démarre : la liste peut s'allonger.
func _annoncer() -> void:
	var annonce := {"version": VERSION, "ouverte": true, "secret": _secret, "actions": Commandes.annoncer()}
	if annonce == _annonce:
		return
	if passage.annoncer(annonce):
		_annonce = annonce
		_noter("ouverte, %d actions" % annonce["actions"].size())


func _relever() -> void:
	_annoncer()
	if _annonce.is_empty():
		return
	for ligne: String in passage.recevoir():
		if _attente.size() < EN_ATTENTE_MAX:
			_attente.append(ligne)
		else:
			_noter("trop de demandes en attente, une ignorée")
	if _occupee:
		return
	_occupee = true
	# Pendant qu'une carte se recharge, les demandes attendent la suivante.
	while not _attente.is_empty() and not get_node("/root/Sauvegarde").rechargement:
		await _traiter(_attente.pop_front())
	_occupee = false


func _traiter(ligne: String) -> void:
	var json := JSON.new()
	if ligne.length() > DEMANDE_MAX or json.parse(ligne) != OK or not json.data is Dictionary \
			or not json.data.get("id") is String:
		_noter("demande illisible, ignorée")
		return
	var demande: Dictionary = json.data
	var id: String = demande["id"]
	if not demande.get("secret") is String or demande["secret"] != _secret:
		_noter("demande refusée : mauvais secret")
		_repondre(id, Commandes.reponse(false, "Secret refusé : le jeu a été relancé, relis porte.json"))
		return
	if not _faites.has(id):
		_faites[id] = await _executer(str(demande.get("action", "")), demande.get("parametres", {}))
		if _faites.size() > REPONSES_GARDEES:
			_faites.erase(_faites.keys()[0])
	_repondre(id, _faites[id])


func _executer(nom: String, parametres: Variant) -> Dictionary:
	var recus: Dictionary = parametres.duplicate() if parametres is Dictionary else {}
	var refus := Commandes.refus_de(nom, recus) if parametres is Dictionary else "« parametres » attend un objet"
	var change := refus == "" and Commandes.change_la_partie(nom)
	if change:
		refus = ActionsEssai.empechement(get_tree())
		if refus == "":
			refus = _copier_la_partie()
	var assaut = get_node("/root/Joueur").assaut
	var essai: bool = assaut.essai
	if change and refus == "" and ActionsEssai.a_la_demande():
		assaut.essai = true  # avant d'agir : la partie peut finir pendant l'action
	var reponse: Dictionary = Commandes.reponse(false, refus) if refus != "" else await Commandes.appeler(nom, recus)
	if change and reponse["ok"]:
		get_node("/root/Sauvegarde").demander_sauvegarde()
	elif change:
		assaut.essai = essai
	var issue := "fait" if reponse["ok"] else "refusé"
	# La liste « à tester » coche une ligne quand le journal contient sa trace : écrire
	# ici la ligne demandée la cocherait toute seule.
	_noter("%s -> %s" % [nom, issue] if nom.begins_with("essai")
		else "%s %s -> %s : %s" % [nom, JSON.stringify(recus), issue, reponse["texte"]])
	var terminal := get_tree().get_first_node_in_group("terminal")
	if terminal != null:
		terminal.dire_de_l_assistant(reponse["texte"] if reponse["ok"] else "%s refusé. %s" % [nom, reponse["texte"]])
	return reponse


# Avant le premier changement. Renvoie pourquoi c'est impossible, "" si tout va bien.
func _copier_la_partie() -> String:
	var sauvegarde := get_node("/root/Sauvegarde")
	if _copie_faite or not sauvegarde.actif:  # partie jamais écrite : rien à protéger
		return ""
	var copie: String = sauvegarde.copier_la_partie()
	if copie == "":
		return "La copie de la partie a échoué : rien n'est changé"
	_copie_faite = true
	_noter("partie copiée dans %s" % copie.get_file())
	return ""


func _repondre(id: String, reponse: Dictionary) -> void:
	if not passage.repondre({"id": id, "ok": reponse["ok"], "texte": reponse["texte"], "donnees": reponse["donnees"]}):
		_noter("réponse non écrite : %s" % id)


func _noter(texte: String) -> void:
	get_node("/root/Debug").noter("porte", texte)

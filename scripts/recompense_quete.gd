extends Node
## =============================================================================
## recompense_quete.gd — Ce que donne Maëlle au retour d'une quête (#62, #239)
## =============================================================================
## Créé par main.gd avec le système « styles ». Pour une quête dont la récompense a
## "surprise" : toujours une arme au hasard, puis une question (ecran_choix.gd) : de
## l'or, une amélioration, ou un bisou. Chiffres dans styles.json (« maelle »).
## La question reste due (joueur.gd, sauvegardé) jusqu'à la réponse : le jeu fermé
## entre-temps, elle revient à l'ouverture de la carte. L'arme, elle, est déjà donnée.
##
## Une vague partie sans Luthien laisse un cadeau en attente (assaut.gd, « cadeaux_dus ») :
## elle le donne avec celui de la prochaine quête rendue.

const Butin := preload("res://scripts/butin.gd")
const ObjetsRealistes := preload("res://scripts/objets_realistes.gd")
const Tenues := preload("res://scripts/tenues.gd")
const EcranChoix := preload("res://scripts/ecran_choix.gd")
const JournalObjets := preload("res://scripts/journal_objets.gd")
const Assaut := preload("res://scripts/assaut.gd")

## Ce qu'écrivent Maëlle et Luthien. Un autre donneur a ses mots à lui (nain.json, « cadeau »).
const MOTS := {
	"tend": "te tend",
	"en_plus": "Et ce vieux truc de famille",
	"a_donne": "Elle t'a donné : %s (%s)",
	"or": "De quoi rendre Gaspard aimable. Il ne demande pas d'où vient l'argent.",
	"amelioration": "Sans attendre le prochain palier. C'est de la triche, mais elle ne dira rien.",
	"bisou": "Un bisou",
	"bisou_phrase": "Sur la joue. Ne te fais pas d'idées.",
	"bisou_recu": "Smack ! Ta vie maximale augmente.",
}

## Les tests en fixent la graine.
var hasard := RandomNumberGenerator.new()

@onready var _joueur: Node = get_node("/root/Joueur")


func _ready() -> void:
	name = "RecompenseQuete"
	hasard.randomize()
	_joueur.quetes.quete_rendue.connect(_sur_quete_rendue)
	_reposer_les_questions.call_deferred()


func _reposer_les_questions() -> void:
	for i in _joueur.recompenses_dues:
		proposer()


func _sur_quete_rendue(id_quete: String, _nombre: int) -> void:
	var recompense: Dictionary = Catalogue.obtenir_quete(id_quete).get("recompense", {})
	if not recompense.get("surprise", false):
		return
	if id_quete == Assaut.QUETE and _joueur.assaut.atteinte:
		# Les squelettes l'ont atteinte : rien pour cette vague. Les anciens cadeaux attendent.
		_joueur.assaut.atteinte = false
		return
	var cadeaux := 1
	if id_quete == Assaut.QUETE:
		_joueur.personnage.ajouter_experience(_joueur.assaut.cadeaux_dus * int(recompense["experience"]))
		cadeaux += _joueur.assaut.cadeaux_dus
		_joueur.assaut.cadeaux_dus = 0
	_joueur.recompenses_dues += cadeaux
	for i in cadeaux:
		proposer(donner_une_arme())


# Maëlle sur la carte d'essai, Luthien sur Jeanzantest.
func _son_nom() -> String:
	return Catalogue.obtenir_pnj("pnj_villageoise")["nom"]


func _mot(cle: String) -> String:
	return Assaut.textes().get("cadeau", {}).get(cle, MOTS[cle])


## Une arme au hasard, bonne ou mauvaise ; avec un peu de chance, une tenue en plus.
## Renvoie sa clé.
func donner_une_arme() -> String:
	var maelle: Dictionary = Styles.reglages()["maelle"]
	var armes: Array = maelle["armes"]
	var rarete := Butin.tirer_rarete(hasard, Butin.avec_de_la_chance(maelle["raretes"]).duplicate())
	var arme := Butin.cle(armes[hasard.randi_range(0, armes.size() - 1)], rarete)
	_donner(arme, _son_nom() + " " + _mot("tend"))
	var tenue := Tenues.ailleurs(_joueur, hasard, "maelle")
	if not tenue.is_empty():
		_joueur.tenue_trouvee = true
		_donner(Butin.cle(tenue["id"], tenue["rarete"]), _mot("en_plus"))
		for simple in tenue["avec"]:
			_donner(simple, "Avec")
	return arme


## [param arme] : celle qu'elle vient de donner, "" pour une question reposée.
func proposer(arme := "") -> void:
	var ecran := get_tree().get_first_node_in_group(EcranChoix.GROUPE)
	if ecran == null:
		return
	var or_donne := int(Styles.reglages()["maelle"]["or"])
	var part := roundi(float(Styles.reglages()["bisou_part_de_vie"]) * 100.0)
	var question := {
		"titre": "%s : « Et choisis ta récompense »" % _son_nom(),
		"cartes": [
			{"nom": "Une bourse d'or", "effet": Butin.texte_monnaie(or_donne), "icone": ObjetsRealistes.image("piece_or", "res://assets/icones/objets/piece.svg"),
				"phrase": "De quoi rendre Gaspard aimable. Il ne demande pas d'où vient l'argent."},
			{"nom": "Une amélioration", "effet": "Trois cartes, tout de suite", "icone": "res://assets/icones/ameliorations/charge_ulti.svg",
				"phrase": "Sans attendre le prochain niveau. C'est de la triche, mais elle ne dira rien."},
			{"nom": "Un bisou", "effet": "+%d %% de vie, jusqu'à ta mort" % part, "icone": "res://assets/icones/ameliorations/coeur.svg",
				"phrase": "Sur la joue. Ne te fais pas d'idées."},
		],
		"choisir": _choisir,
	}
	if arme != "":
		var objet := Catalogue.obtenir_objet(arme)
		var rarete := Catalogue.obtenir_rarete(objet["rarete"])
		question["sous_titre"] = _mot("a_donne") % [objet["nom"], str(rarete["nom"]).to_lower()]
		question["couleur"] = Color(rarete["couleur"])
	ecran.demander(question)


func _choisir(numero: int) -> void:
	_joueur.recompenses_dues = maxi(_joueur.recompenses_dues - 1, 0)
	match numero:
		0:
			_joueur.inventaire.gagner_pieces(int(Styles.reglages()["maelle"]["or"]))
			JournalObjets.noter({Butin.MONNAIE: int(Styles.reglages()["maelle"]["or"])}, "cadeau de " + _son_nom())
			_dire("+ " + Butin.texte_monnaie(int(Styles.reglages()["maelle"]["or"])), Color(1.0, 0.85, 0.3))
		1:
			_joueur.ameliorations.offrir_choix()
		2:
			_joueur.recevoir_un_bisou()
			_dire(_mot("bisou_recu"), Color(1.0, 0.6, 0.75))


# ajouter() ne refuse jamais : un cadeau n'est pas perdu parce que le sac est plein.
func _donner(cle: String, phrase: String) -> void:
	_joueur.inventaire.ajouter(cle)
	JournalObjets.noter({cle: 1}, "cadeau de " + _son_nom())
	var objet := Catalogue.obtenir_objet(cle)
	var rarete := Catalogue.obtenir_rarete(objet["rarete"])
	_dire("%s : %s (%s)" % [phrase, objet["nom"], str(rarete["nom"]).to_lower()], Color(rarete["couleur"]))


func _dire(texte: String, couleur := Color.WHITE) -> void:
	var messages := get_parent().get_node_or_null("ButinJoueur")
	if messages != null:
		messages.message(texte, couleur)

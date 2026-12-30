extends SceneTree
## =============================================================================
## test_or_de_luthien.gd — La bourse de Luthien : une pièce d'or, et ce qu'elle achète
## =============================================================================
##   godot --headless --path . -s res://scripts/test_or_de_luthien.gd
## Rien n'est posé dans une carte ici. Le texte au journal : test_journal_objets.gd.

const Butin := preload("res://scripts/butin.gd")
const EcranChoix := preload("res://scripts/ecran_choix.gd")
const RecompenseQuete := preload("res://scripts/recompense_quete.gd")
const UNE_PIECE_D_OR := 10000
const STOCKS := 400
const NIVEAU_MAX := 20


class FauxEcran:
	extends Node
	var question := {}
	func demander(posee: Dictionary) -> void:
		question = posee


var _echecs := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	if not condition:
		_echecs += 1


func _lancer() -> void:
	Catalogue.choisir_reglages("essai+jeanzantest")
	Catalogue.recharger()
	_la_bourse()
	_chez_gaspard()
	print("\n%s" % ("TOUT EST BON" if _echecs == 0 else "%d ÉCHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)


func _la_bourse() -> void:
	print("\n-- Le choix après une vague --")
	var joueur := root.get_node("Joueur")
	var ecran := FauxEcran.new()
	ecran.add_to_group(EcranChoix.GROUPE)
	root.add_child(ecran)
	var luthien: Node = RecompenseQuete.new()
	root.add_child(luthien)
	joueur.inventaire.pieces = 0
	luthien.proposer()
	var carte: Dictionary = ecran.question["cartes"][0]
	ecran.question["choisir"].call(0)
	_verifier(joueur.inventaire.pieces == UNE_PIECE_D_OR, "il donne une pièce d'or : %s" % Butin.texte_monnaie(joueur.inventaire.pieces))
	_verifier(carte["effet"] == Butin.texte_monnaie(joueur.inventaire.pieces), "la carte dit ce qu'il donne : %s" % carte["effet"])


# Quel que soit l'or du héros : Gaspard n'a rien de bleu, de violet ni d'orange à vendre.
func _chez_gaspard() -> void:
	print("\n-- Ce qu'elle achète chez Gaspard --")
	var joueur := root.get_node("Joueur")
	var tirage := RandomNumberGenerator.new()
	tirage.seed = 1
	var couleurs := {}
	var verts := {}
	for i in STOCKS:
		joueur.personnage.definir_niveau(1 + i % NIVEAU_MAX)
		var gaspard := Marchand.new()
		gaspard.renouveler_si_besoin(joueur.quetes, tirage, joueur.personnage.obtenir_niveau())
		gaspard.proposer_une_tenue(joueur, tirage)
		for cle: String in gaspard.stock:
			if not Butin.a_un_niveau(cle):
				continue
			var couleur: String = Catalogue.obtenir_objet(cle)["rarete"]
			couleurs[couleur] = couleurs.get(couleur, 0) + 1
			if couleur == "peu_commun":
				verts[Marchand.prix_achat(cle)] = true
	var belles := couleurs.keys().filter(func(couleur: String) -> bool: return couleur not in ["commun", "peu_commun"])
	_verifier(belles.is_empty() and couleurs.has("peu_commun"), "%d étals, niveaux 1 à %d : %s" % [STOCKS, NIVEAU_MAX, couleurs])
	_verifier(verts.keys() == [UNE_PIECE_D_OR], "la bourse paie un objet vert, pas deux : %s" % [verts.keys()])

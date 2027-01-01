extends "res://scripts/histoire/acte2a/etape_jouee.gd"
## =============================================================================
## derriere_la_porte.gd — Quête 12 : passer une des portes de Morvan, et en revenir
## =============================================================================
## Étapes « arene », « sabres », « labyrinthe » et « clairiere » de 12_le_visiteur.json. La porte et le voyage sont ceux du jeu
## (portails_de_morvan.gd, mondes/passage_monde.gd) ; ici, seulement ce qui finit l'étape :
##   « monde »   où il faut aller (data/mondes.json) ;
##   « dedans »  phrases dites en y arrivant ;
##   « journal_dedans », « journal_gagne »  l'objectif derrière la porte, puis une fois gagné ;
##   « dit_gagne »  phrases dites quand le combat est gagné, là-bas ;
##   « vaincu »  l'expression du journal qui dit le combat gagné ; sans elle, voir suffit.
## L'étape est faite au retour. Revenu sans avoir gagné : la porte reste ouverte,
## rien n'est compté. Les duels (Benkei, Talos, Garlon) sont des essais : en partant, ils rendent la partie
## d'avant, mémoire du monde comprise. La victoire vue ici s'y note donc de nouveau au retour ; et
## deroulement.gd, sur_duel_gagne(), la garde dans cette partie d'avant : elle y est aussi si le jeu
## se ferme avant le retour, ou si la porte a été prise avant son étape.
## Mené là par une commande (passage_monde.gd, « essai ») : ni le voyage ni la victoire ne comptent.

var _passage: Node
var _gagne := false
var _journal := ""   # l'objectif de la fiche, pendant qu'un autre est montré


func _au_debut() -> void:
	_passage = PassageMonde.de(self)
	_passage.parti.connect(_sur_depart)
	_passage.revenu.connect(_sur_retour)
	if _passage.nom == str(etape["monde"]):  # il a passé la porte pendant l'étape d'avant
		_sur_depart(null, _passage.nom)


## Le repère de la quête (ecran_histoire.gd) : la porte elle-même, une fois ouverte dans la cour.
func but_de_l_histoire() -> Variant:
	var portes := get_parent().get_node_or_null("PortailsDeMorvan")
	for portail: Dictionary in portes.portails if portes != null else []:
		if str(portail["fiche"].get("monde", "")) == str(etape["monde"]) and is_instance_valid(portail["noeud"]):
			return (portail["noeud"] as Node3D).global_position
	return null


## Le combat gagné, il ne reste ici que le portail à repasser (ecran_histoire.gd).
func il_faut_rentrer() -> bool:
	return _gagne or not etape.has("vaincu")


func _cle() -> String:
	return ("fait:vaincu_" if etape.has("vaincu") else "vu:monde_") + str(etape["monde"])


func _sur_depart(_heros: Node3D, nom: String) -> void:
	if nom != str(etape["monde"]) or not a_son_tour():
		return
	_gagne = false
	if _passage.essai:
		noter("%s par une commande : un essai, il ne compte pas pour l'histoire" % nom)
		return
	noter("derrière la porte : %s" % nom)
	dire(etape.get("dedans", []))
	_objectif(str(etape.get("journal_dedans", "")))
	if not etape.has("vaincu"):
		deroulement.memoire().noter(_cle())


func _sur_ligne(texte: String) -> void:
	if _passage.essai or not etape.has("vaincu") or not a_son_tour() or _gagne:
		return
	# La victoire est parfois déjà notée (deroulement.gd, sur_duel_gagne()) : l'objectif change quand même.
	if RegEx.create_from_string(str(etape["vaincu"])).search(texte) != null:
		_gagne = true
		deroulement.memoire().noter(_cle())
		noter("derrière la porte : le combat est gagné, il reste à revenir")
		_objectif(str(etape.get("journal_gagne", "")))
		dire(etape.get("dit_gagne", []))


# Un seul but à la fois. "" : celui de la fiche, qui reste en mémoire d'une carte à l'autre.
func _objectif(texte: String) -> void:
	if _journal == "" and texte == "":
		return
	if _journal == "":
		_journal = str(etape["journal"])
	etape["journal"] = texte if texte != "" else _journal
	if texte == "":
		_journal = ""
	noter("étape %s : l'objectif dit « %s »" % [id_etape, etape["journal"]])
	deroulement.change.emit()


func _exit_tree() -> void:
	if _journal != "":
		etape["journal"] = _journal


func _sur_retour(_heros: Node3D, nom: String) -> void:
	_objectif("")
	if _passage.essai:
		return
	if _gagne and nom == str(etape["monde"]):
		deroulement.memoire().noter(_cle())  # l'étape finit à l'image suivante (_vivre)
	if nom != str(etape["monde"]) or not a_son_tour() or deroulement.memoire().sait(_cle()):
		return
	noter("revenu de %s sans avoir gagné : la porte reste ouverte" % nom)


func _vivre(_delta: float) -> void:
	if deroulement.memoire().sait(_cle()):
		finir("retour de %s" % etape["monde"])

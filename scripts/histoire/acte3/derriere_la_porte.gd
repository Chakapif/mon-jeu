extends "res://scripts/histoire/acte2a/etape_jouee.gd"
## =============================================================================
## derriere_la_porte.gd — Quête 12 : passer une des portes de Morvan, et en revenir
## =============================================================================
## Étapes « arene » et « sabres » de 12_le_visiteur.json. La porte et le voyage sont ceux du jeu
## (portails_de_morvan.gd, mondes/passage_monde.gd) ; ici, seulement ce qui finit l'étape :
##   « monde »   où il faut aller (data/mondes.json) ;
##   « dedans »  phrases dites en y arrivant ;
##   « vaincu »  l'expression du journal qui dit le combat gagné ; sans elle, voir suffit.
## L'étape est faite au retour. Revenu sans avoir gagné : la porte reste ouverte, rien n'est
## compté. Le jeu fermé entre la victoire et le retour : la mémoire du monde le sait.

var _passage: Node


func _au_debut() -> void:
	_passage = PassageMonde.de(self)
	_passage.parti.connect(_sur_depart)
	_passage.revenu.connect(_sur_retour)


func _cle() -> String:
	return ("fait:vaincu_" if etape.has("vaincu") else "vu:monde_") + str(etape["monde"])


func _sur_depart(_heros: Node3D, nom: String) -> void:
	if nom != str(etape["monde"]) or not a_son_tour():
		return
	noter("derrière la porte : %s" % nom)
	dire(etape.get("dedans", []))
	if not etape.has("vaincu"):
		deroulement.memoire().noter(_cle())


func _sur_ligne(texte: String) -> void:
	if not etape.has("vaincu") or not a_son_tour() or deroulement.memoire().sait(_cle()):
		return
	if RegEx.create_from_string(str(etape["vaincu"])).search(texte) != null:
		deroulement.memoire().noter(_cle())
		noter("derrière la porte : le combat est gagné, il reste à revenir")


func _sur_retour(_heros: Node3D, nom: String) -> void:
	if nom == str(etape["monde"]) and a_son_tour() and not deroulement.memoire().sait(_cle()):
		noter("revenu de %s sans avoir gagné : la porte reste ouverte" % nom)


func _vivre(_delta: float) -> void:
	if deroulement.memoire().sait(_cle()):
		finir("retour de %s" % etape["monde"])

extends "res://outils/pilote_alpha.gd"
## =============================================================================
## film_quete.gd — Filmer une quête jouée par le pilote, sans rien y changer
## =============================================================================
## Le pilote est celui des essais (outils/pilote_alpha.gd), avec ses arguments :
##   -- acc=1 traversee=arbalete etapes=toutes joueurs=1 partie=res://alpha_reprise/calme_02_la_porte_03.json
##      reprise=film jusqu_a=2 titre=Quête_2_·_La_porte
## cadreur.gd regarde : il dit quand il se passe quelque chose, ne dessine que ces moments et adoucit la vue.

const Garde := preload("res://outils/film_demo/garde.gd")
const Cadreur := preload("res://outils/film_demo/cadreur.gd")

var cadreur: Node


func _initialize() -> void:
	Garde.preparer()
	cadreur = Cadreur.new()
	cadreur.pilote = self
	root.add_child.call_deferred(cadreur)
	super()


## Un combat écrit pour le film (joue/<quête>.gd) passe avant celui du pilote : mêmes touches, même jeu, aucune aide.
func _module_pour(id_quete: String) -> Object:
	var chemin := "res://outils/film_demo/joue/%s.gd" % id_quete
	if not ResourceLoader.exists(chemin):
		return super(id_quete)
	if _module_de != id_quete:
		_module_de = id_quete
		_module = load(chemin).new()
		_module.cadreur = cadreur
		_noter("combat de film chargé : %s" % chemin)
	return _module

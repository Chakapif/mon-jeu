extends RefCounted
## =============================================================================
## larcin.gd — Ce qu'un voleur a pris au joueur et n'a pas encore rendu
## =============================================================================
## Système « gobelin_voleur ». Le voleur (voleur.gd) ne porte rien lui-même : l'objet
## volé est noté ici, dans la partie, et nulle part ailleurs. Il a donc toujours une
## seule place : le sac, ici, ou chez le marchand. Le voleur tué deux fois, la partie
## relue deux fois : le deuxième ne trouve plus rien à rendre.
##
## Tué, le voleur ne rend rien tout seul : l'objet attend sur son corps, mais reste noté
## ici jusqu'à la fouille (butin_joueur.gd). Rien ne se perd donc entre les deux.
##
## La partie quittée avant : l'objet est écrit ici, sans être dans le sac. À la relecture
## (joueur.gd) il retourne au sac, et cette note est vidée.

const Butin := preload("res://scripts/butin.gd")
const Outils := preload("res://scripts/outils.gd")
const SAC := "sac"
const MARCHAND := "marchand"
const VOLE := "vole"  # marque, sur le corps du voleur, ce qui est au joueur

## L'objet volé, "" : aucun.
var cle := ""
var quantite := 0
## L'or volé, en cuivre (rien aujourd'hui : voir « prend » dans gobelin_voleur.json), et
## la bourse du voleur quand il est mort.
var pieces := 0
## Le corps sur lequel il attend (get_instance_id()), 0 : le voleur court encore. Jamais
## écrit dans la sauvegarde : un corps n'y est pas non plus.
var corps := 0


func est_vide() -> bool:
	return cle == "" and pieces == 0


## L'objet le plus cher du sac de [param joueur] parmi ceux qui se volent, "" s'il n'y en
## a pas. Jamais un objet verrouillé par le cadenas, de quête, un outil, ni l'arme qui
## attend au sac pendant qu'il tient la longue-vue. Ce qu'il porte n'est pas dans le sac.
static func le_plus_cher(joueur: Node, rarete_min: String) -> String:
	var rangs: Array = Catalogue.lister_raretes().map(func(r: Dictionary) -> String: return r["id"])
	var choisi := ""
	for objet_cle: String in joueur.inventaire.vers_dictionnaire():
		var objet := Catalogue.obtenir_objet(objet_cle)
		if objet.is_empty() or objet.get("type", "") == Inventaire.TYPE_QUETE or Outils.est_un_outil(objet_cle) \
				or joueur.inventaire.est_protege(objet_cle) or objet_cle == joueur.arme_en_attente() \
				or rangs.find(objet.get("rarete", "")) < rangs.find(rarete_min):
			continue
		if choisi == "" or Marchand.prix_achat(objet_cle) > Marchand.prix_achat(choisi):
			choisi = objet_cle
	return choisi


## Prend un exemplaire dans le sac. Faux, sans rien changer, s'il n'y est pas ou si le
## larcin d'avant n'est pas réglé.
func prendre(joueur: Node, objet_cle: String) -> bool:
	if not est_vide() or not joueur.inventaire.possede(objet_cle):
		return false
	# Noté d'abord : quand le sac prévient, l'objet existe déjà une fois, et une seule.
	cle = objet_cle
	quantite = 1
	joueur.inventaire.retirer(objet_cle, 1)
	return true


## Prend cette part de la bourse. Renvoie ce qui a été pris.
func prendre_l_or(joueur: Node, part: float) -> int:
	if not est_vide():
		return 0
	pieces = clampi(roundi(joueur.inventaire.pieces * part), 0, joueur.inventaire.pieces)
	if pieces > 0:
		joueur.inventaire.payer(pieces)
	return pieces


## Rend tout. Renvoie {"cle", "quantite", "pieces", "ou"} : l'objet va au sac, ou chez le
## marchand, gratuit, si le sac est plein.
func rendre(joueur: Node) -> Dictionary:
	var rendu := _vider()
	joueur.inventaire.gagner_pieces(rendu["pieces"])
	rendu["ou"] = SAC
	if rendu["cle"] != "" and not joueur.inventaire.ramasser(rendu["cle"], rendu["quantite"]):
		rendu["ou"] = MARCHAND
		joueur.marchand.deposer(rendu["cle"], rendu["quantite"], 0)
	return rendu


## Le voleur est mort : tout attend sur [param lui], avec sa [param bourse].
func laisser_sur(lui: Object, bourse: int) -> void:
	corps = lui.get_instance_id()
	pieces += bourse


func est_sur(lui: Object) -> bool:
	return corps == lui.get_instance_id() and not est_vide()


## Le corps est fouillé. Renvoie {"cle", "quantite", "pieces"} : ce qui est repris. L'or
## vient toujours ; sac plein, l'objet reste noté ici, et donc sur le corps.
func reprendre(joueur: Node) -> Dictionary:
	var sur := corps
	var pris := _vider()
	if pris["cle"] != "" and not joueur.inventaire.ramasser(pris["cle"], pris["quantite"]):
		cle = pris["cle"]
		quantite = pris["quantite"]
		corps = sur
		pris["cle"] = ""
		pris["quantite"] = 0
	joueur.inventaire.gagner_pieces(pris["pieces"])
	return pris


## Le voleur s'est échappé : l'objet se rachète chez le marchand à [param part] de son
## prix. L'or est perdu. Renvoie {"cle", "quantite", "pieces", "prix"}.
func vendre(joueur: Node, part: float) -> Dictionary:
	var vendu := _vider()
	vendu["prix"] = 0
	if vendu["cle"] != "":
		vendu["prix"] = maxi(roundi(Marchand.prix_achat(vendu["cle"]) * vendu["quantite"] * part), 1)
		joueur.marchand.deposer(vendu["cle"], vendu["quantite"], vendu["prix"])
	return vendu


## Le héros est mort pendant la fuite. Renvoie ce qui est perdu.
func perdre() -> Dictionary:
	return _vider()


func _vider() -> Dictionary:
	var pris := {"cle": cle, "quantite": quantite, "pieces": pieces}
	cle = ""
	quantite = 0
	pieces = 0
	corps = 0
	return pris


func vers_dictionnaire() -> Dictionary:
	return {"cle": cle, "quantite": quantite, "pieces": pieces}


## Une note abîmée ne rend rien. Le voleur ne prend jamais plus d'un objet à la fois.
func charger_dictionnaire(donnees: Dictionary) -> void:
	_vider()
	var lue = donnees.get("cle")
	if lue is String and lue != "" and _nombre(donnees.get("quantite")) > 0:
		cle = lue
		quantite = 1
	pieces = _nombre(donnees.get("pieces"))


static func _nombre(valeur) -> int:
	return maxi(int(valeur), 0) if valeur is int or valeur is float else 0

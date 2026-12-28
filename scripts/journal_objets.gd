extends RefCounted
## =============================================================================
## journal_objets.gd — D'où vient chaque objet : une ligne au journal de la partie
## =============================================================================
## Appelé par tout ce qui donne, échange ou retire un objet. N'écrit que dans le
## journal, comme evenement_manche.gd, sans rien à l'écran :
##   [partie] 16:26:12 objet : Arc (légendaire), 1, coffre CoffreChateau,
##   niveau 7, position (85, 0, -24)          (sur une seule ligne)
##
##     const JournalObjets := preload("res://scripts/journal_objets.gd")
##     JournalObjets.noter({cle: quantite}, "coffre CoffreChateau")

const Butin := preload("res://scripts/butin.gd")
const OBTENU := "objet"
const PERDU := "équipement perdu"
const JETE := "objet jeté"
const RANGE := "objet rangé"
const EN_OR := "objet changé en or"


## [param contenu] : clé d'objet -> quantité (en cuivre pour les pièces et les
## lingots) ; vide, rien n'est écrit. [param source] : d'où il vient. [param ou] :
## l'endroit, si ce n'est pas celui où se tient le héros.
static func noter(contenu: Dictionary, source: String, quoi := OBTENU, ou := Vector3.INF) -> void:
	if contenu.is_empty():
		return
	var objets := PackedStringArray()
	for cle: String in contenu:
		objets.append(_nommer(cle, contenu[cle]))
	var arbre := Engine.get_main_loop() as SceneTree
	var ligne := "%s %s : %s, %s" % [Time.get_time_string_from_system(), quoi, " ; ".join(objets), source]
	var joueur := arbre.root.get_node_or_null("Joueur")
	if joueur != null:
		ligne += ", niveau %d" % joueur.personnage.obtenir_niveau()
	var corps := arbre.get_first_node_in_group("joueur") as Node3D
	if ou == Vector3.INF and corps != null and corps.is_inside_tree():
		ou = corps.global_position
	if ou != Vector3.INF:
		ligne += ", position (%d, %d, %d)" % [roundi(ou.x), roundi(ou.y), roundi(ou.z)]
	print("[partie] ", ligne)


# « Arc (légendaire), 1 » ; la rareté ne se dit que de ce qui s'équipe.
static func _nommer(cle: String, quantite: int) -> String:
	if cle == Butin.LINGOT:
		return "Lingot d'or, " + Butin.texte_monnaie(quantite)
	var objet := Catalogue.obtenir_objet(cle)
	var nom := str(objet.get("nom", cle))
	if cle == Butin.MONNAIE:
		return "%s, %s" % [nom, Butin.texte_monnaie(quantite)]
	if str(objet.get("emplacement", "")) != "":
		nom += " (%s)" % str(Catalogue.obtenir_rarete(objet["rarete"]).get("nom", objet["rarete"])).to_lower()
	return "%s, %d" % [nom, quantite]

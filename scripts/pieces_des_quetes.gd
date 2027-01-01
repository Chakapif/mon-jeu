extends RefCounted
## =============================================================================
## pieces_des_quetes.gd — La pièce fixe d'une quête de l'histoire, fabriquée et donnée
## =============================================================================
## Une fiche de quête dit « donne » : {"emplacement": "torse", "rarete": "rare"} (ou
## "objet": id). À la fin de la quête, la pièce de cet emplacement est fabriquée au
## niveau du héros, avec la tendance qui lui sert, et entre dans le sac. "arme" :
## l'arme de la façon de se battre qu'il tient (choix provisoire).
## Une seule fois par héros : ce qui est donné est noté (morceau « pieces_des_quetes »
## de la partie). Sac plein : rien n'est perdu, la pièce reste due et vient à la
## prochaine ouverture de la carte, quand il y a une place. Une partie d'avant, qui a
## fini des quêtes sans en recevoir la pièce, la reçoit de même, une fois, en le disant.
##
##     const PiecesDesQuetes := preload("res://scripts/pieces_des_quetes.gd")

const Butin := preload("res://scripts/butin.gd")
const Recit := preload("res://scripts/histoire/recit.gd")

const MORCEAU := "pieces_des_quetes"
const META := "pieces_des_quetes"
const ARME := "arme"
const COULEUR_PLEIN := Color(1.0, 0.5, 0.4)


## Donne la pièce [param donne] de la quête [param fiche] (la [param rang]-ième de sa
## liste), si ce héros ne l'a pas déjà eue. Vrai si elle est dans le sac. [param pourquoi] :
## dit à l'écran pourquoi elle arrive (une pièce rattrapée). [param noter] : la ligne au
## journal de partie (celle du déroulement, catégorie « histoire »).
static func donner(joueur: Object, fiche: Dictionary, rang: int, donne: Dictionary, pourquoi := "",
		noter := Callable()) -> bool:
	if donne.is_empty() or joueur == null or joueur.get("inventaire") == null:
		return false
	var cle_don := _cle_du_don(fiche, rang)
	if _donnees(joueur).has(cle_don):
		return false
	var cle := fabriquer(joueur, donne)
	var numero := Recit.dite_de(fiche)
	if cle == "":
		_noter(joueur, noter, "pièce introuvable : %s %s (quête %s)" % [donne.get("emplacement", donne.get("objet", "")), donne.get("rarete", ""), numero])
		return false
	if not joueur.inventaire.ramasser(cle):
		_montrer(joueur, "Sac plein : %s, la pièce de « %s », t'attend. Fais une place, puis rouvre la carte."
			% [Butin.nom(cle), fiche.get("titre", "")], COULEUR_PLEIN)
		_noter(joueur, noter, "sac plein, pièce due : %s (quête %s)" % [cle, numero])
		return false
	_donnees(joueur).append(cle_don)
	var texte := "%s : %s, dans ton sac" % [fiche.get("titre", "Quête finie"), Butin.nom(cle)]
	if pourquoi != "":
		texte += " (%s)" % pourquoi
	_montrer(joueur, texte, _couleur(cle))
	_noter(joueur, noter, "pièce donnée : %s (quête %s%s)" % [cle, numero, ", " + pourquoi if pourquoi != "" else ""])
	return true


## Dit à l'écran ce qu'une étape vient de mettre dans le sac (en_chemin.gd).
static func montrer_un_don(joueur: Object, cle: String, nombre: int) -> void:
	_montrer(joueur, "Reçu : %s%s" % [Butin.nom(cle), " × %d" % nombre if nombre > 1 else ""], _couleur(cle))


## Les pièces des quêtes finies que ce héros n'a pas encore : une partie d'avant, ou
## un sac qui était plein. [param deroulement] dit lesquelles sont finies et leurs « si ».
static func rattraper(joueur: Object, deroulement: Object, noter := Callable()) -> void:
	if joueur == null or joueur.get("quetes") == null:
		return
	for fiche: Dictionary in Recit.quetes(deroulement.dossier):
		if deroulement.situation(fiche) != "finie":
			continue
		var dons: Variant = fiche.get("donne", {})
		var liste: Array = dons if dons is Array else [dons]
		for rang in liste.size():
			var don: Variant = liste[rang]
			if don is Dictionary and not don.is_empty() and deroulement.verifie(don.get("si", {})):
				donner(joueur, fiche, rang, don, "quête %s finie avant, sa pièce te manquait" % Recit.dite_de(fiche), noter)


## La clé de la pièce [param donne] : son "emplacement", au niveau de [param joueur] ("" si
## rien n'y va sur cette carte) ; son "objet", tel qu'il est écrit.
static func fabriquer(joueur: Object, donne: Dictionary) -> String:
	var rarete := str(donne.get("rarete", Butin.RARETE_COMMUNE))
	var id := str(donne.get("objet", ""))
	if id != "" and not Catalogue.obtenir_objet(id).is_empty():
		return Butin.cle(id, rarete)  # un objet écrit : tel quel, comme avant
	id = objet_de(joueur, str(donne.get("emplacement", "")))
	if id == "":
		return ""
	return Butin.au_niveau(joueur, id, rarete)


## L'objet qui va à [param emplacement] : "arme", celle de la façon de se battre du
## héros (sinon l'épée) ; sinon le premier du catalogue pour cet emplacement, d'abord
## parmi ceux de tous les jours, puis parmi ceux d'un système allumé ici.
static func objet_de(joueur: Object, emplacement: String) -> String:
	if emplacement == ARME:
		var tenue := ""
		if joueur.get("personnage") != null:
			tenue = str(joueur.personnage.arme_de_combat())
		return str(Butin.objet_possede(tenue)["id"]) if tenue != "" else "epee"
	var avec_systeme := ""
	for objet: Dictionary in Catalogue.lister_objets():
		if str(objet.get("emplacement", "")) != emplacement:
			continue
		var systeme := str(objet.get("systeme", ""))
		if systeme == "":
			return str(objet["id"])
		if avec_systeme == "" and Catalogue.systeme_actif(systeme):
			avec_systeme = str(objet["id"])
	return avec_systeme


## Ce que ce héros a déjà reçu : ["<id de la quête>#<rang>", ...].
static func recues(joueur: Object) -> Array:
	return _donnees(joueur).duplicate()


## Le morceau de la partie, rangé une fois (l'autoload Joueur seulement).
static func ranger(joueur: Node) -> void:
	if joueur == null or not joueur.is_inside_tree() or joueur.get_path() != NodePath("/root/Joueur"):
		return
	var sauvegarde := joueur.get_node_or_null("/root/Sauvegarde")
	if sauvegarde == null or sauvegarde.a_un_morceau(MORCEAU):
		return
	sauvegarde.ranger(MORCEAU, func() -> Variant: return ecrire(joueur),
		func(valeur: Variant) -> void: lire(joueur, valeur))


## null tant que rien n'est donné : la partie reste celle d'avant.
static func ecrire(joueur: Object) -> Variant:
	var donnees := _donnees(joueur)
	return null if donnees.is_empty() else donnees.duplicate()


## Ce qui a été écrit ; abîmé ou absent : rien de reçu.
static func lire(joueur: Object, valeur: Variant) -> void:
	var lues: Array = []
	if valeur is Array:
		for cle: Variant in valeur:
			if cle is String and cle.contains("#") and not lues.has(cle):
				lues.append(cle)
	joueur.set_meta(META, lues)


static func _donnees(joueur: Object) -> Array:
	if not joueur.has_meta(META):
		joueur.set_meta(META, [])
	return joueur.get_meta(META)


static func _cle_du_don(fiche: Dictionary, rang: int) -> String:
	return "%s#%d" % [fiche.get("id", ""), rang]


static func _couleur(cle: String) -> Color:
	var rarete := str(Butin.objet_possede(cle)["rarete"])
	return Color(str(Catalogue.obtenir_rarete(rarete).get("couleur", "#ffffff")))


# La phrase au milieu de l'écran (messages de butin_joueur.gd), s'il y en a un.
static func _montrer(_joueur: Object, texte: String, couleur: Color) -> void:
	var arbre := Engine.get_main_loop() as SceneTree
	if arbre == null:
		return
	var ecran: Node = arbre.root.find_child("ButinJoueur", true, false)
	if ecran != null and ecran.has_method("message"):
		ecran.message(texte, couleur)


# Une ligne au journal du jeu (catégorie « histoire ») : par [param noter] s'il est donné.
static func _noter(joueur: Object, noter: Callable, texte: String) -> void:
	if noter.is_valid():
		noter.call(texte)
	elif joueur is Node and joueur.is_inside_tree():
		var debug: Node = joueur.get_node_or_null("/root/Debug")
		if debug != null:
			debug.noter("histoire", texte)

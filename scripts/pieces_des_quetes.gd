extends RefCounted
## =============================================================================
## pieces_des_quetes.gd — La pièce fixe d'une quête de l'histoire, fabriquée et donnée
## =============================================================================
## Une fiche de quête dit « donne » : {"emplacement": "torse", "rarete": "rare"} (ou
## "objet": id). À la fin de la quête, la pièce de cet emplacement est fabriquée au
## niveau du héros, avec la tendance qui lui sert, et entre dans le sac. "arme" :
## l'arme de la façon de se battre qu'il tient (choix provisoire).
## Elle sert à celui qui la reçoit (choix provisoires) :
## - la sorte de pièce qu'il porte déjà à cet emplacement (un écu reste un écu) ; sinon, bâton en
##   main, celle qui donne de la mana ; sinon la première du catalogue ;
## - "a_deux_mains": "cape" dans « donne » : pour qui tient une arme à deux mains, la pièce de cet
##   emplacement à la place d'un bouclier qu'il ne pourrait pas porter ;
## - elle vaut au moins ce qu'il porte là : sa couleur monte juste assez, jusqu'à PLUS_BELLE,
##   jamais légendaire. Une pièce montée se revend au prix de la couleur écrite (pour_la_revente()) ;
## - il ne reçoit jamais une pièce qu'il a déjà (même objet, même couleur, même niveau, dans le sac
##   ou sur lui) : alors celle d'un autre emplacement, là où elle lui sert le plus.
## Une seule fois par héros : ce qui est donné est noté (morceau « pieces_des_quetes »
## de la partie). Sac plein : rien n'est perdu, la pièce reste due et vient à la
## prochaine ouverture de la carte, quand il y a une place. Une partie d'avant, qui a
## fini des quêtes sans en recevoir la pièce, la reçoit de même, une fois, en le disant.
##
##     const PiecesDesQuetes := preload("res://scripts/pieces_des_quetes.gd")

const Butin := preload("res://scripts/butin.gd")
const Recit := preload("res://scripts/histoire/recit.gd")
const Caracteristiques := preload("res://scripts/caracteristiques.gd")

const MORCEAU := "pieces_des_quetes"
const META := "pieces_des_quetes"
const META_MONTEES := "pieces_des_quetes_montees"
const MORCEAU_MONTEES := "pieces_des_quetes_montees"
const ARME := "arme"
const COULEUR_PLEIN := Color(1.0, 0.5, 0.4)
const COULEUR_OR := Color(1.0, 0.85, 0.3)
## La couleur qu'une pièce de quête ne dépasse pas, même pour égaler ce qu'il porte. Provisoire.
const PLUS_BELLE := "epique"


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
	if donne.has("pieces"):  # de l'or : droit dans la bourse, jamais refusé
		var pieces := int(donne["pieces"])
		joueur.inventaire.gagner_pieces(pieces)
		_donnees(joueur).append(cle_don)
		_montrer(joueur, "%s : + %s" % [fiche.get("titre", "Quête finie"), Butin.texte_monnaie(pieces)], COULEUR_OR)
		_noter(joueur, noter, "or donné : %d pièces (quête %s)" % [pieces, Recit.dite_de(fiche)])
		return true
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
	if donne.has("emplacement") and str(Butin.objet_possede(cle)["rarete"]) != str(donne.get("rarete", Butin.RARETE_COMMUNE)):
		_montees(joueur)[_sans_rune(cle)] = str(donne.get("rarete", Butin.RARETE_COMMUNE))
	var texte := "%s : %s, dans ton sac" % [fiche.get("titre", "Quête finie"), Butin.nom(cle)]
	if pourquoi != "":
		texte += " (%s)" % pourquoi
	_montrer(joueur, texte, _couleur(cle))
	_noter(joueur, noter, "pièce donnée : %s (quête %s%s%s)" % [cle, numero, ", " + pourquoi if pourquoi != "" else "", _ce_qui_a_change(joueur, donne, cle)])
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
			if don is Dictionary and don.has("pieces"):
				continue  # donné à la fin de la quête, il n'attend jamais : qui l'a finie avant n'a rien perdu
			if don is Dictionary and not don.is_empty() and deroulement.verifie(don.get("si", {})):
				donner(joueur, fiche, rang, don, "quête %s finie avant, sa pièce te manquait" % Recit.dite_de(fiche), noter)


## La clé de la pièce [param donne] : son "emplacement", au niveau de [param joueur] ("" si
## rien n'y va sur cette carte) ; son "objet", tel qu'il est écrit.
static func fabriquer(joueur: Object, donne: Dictionary) -> String:
	var rarete := str(donne.get("rarete", Butin.RARETE_COMMUNE))
	var id := str(donne.get("objet", ""))
	if id != "" and not Catalogue.obtenir_objet(id).is_empty():
		return Butin.cle(id, rarete)  # un objet écrit : tel quel, comme avant
	var voulu := emplacement_de(joueur, donne)
	var cle := _piece_a(joueur, voulu, rarete)
	if cle == "" or not _l_a_deja(joueur, cle):
		return cle
	# Il l'a déjà (dans le sac, portée, achetée, ou reçue avec les autres pièces d'une partie
	# d'avant) : la pièce d'un autre emplacement, là où elle lui sert le plus.
	var autre := _ailleurs(joueur, voulu, rarete)
	return autre if autre != "" else cle


# La pièce de cet emplacement pour ce héros, dans cette couleur au moins ("" : rien n'y va).
static func _piece_a(joueur: Object, emplacement: String, rarete: String) -> String:
	var id := objet_de(joueur, emplacement)
	return au_moins_ce_qu_il_porte(joueur, Butin.au_niveau(joueur, id, rarete)) if id != "" else ""


# « bottes:rare:12 » : le même objet, de la même couleur, au même niveau, c'est la même pièce,
# quelles que soient sa tendance et sa rune.
static func _piece_nue(cle: String) -> String:
	var objet := Butin.objet_possede(cle)
	return "%s:%s:%d" % [objet["id"], objet["rarete"], int(objet.get("niveau", 1))]


# Vrai si le héros a déjà cette pièce, sur lui ou dans son sac.
static func _l_a_deja(joueur: Object, cle: String) -> bool:
	if joueur == null or not Butin.a_un_niveau(cle):
		return false
	var siennes: Array = []
	if joueur.get("personnage") != null:
		var equipement: Equipement = joueur.personnage.equipement
		siennes.append_array(equipement.vers_dictionnaire().keys().map(func(place: String) -> String: return equipement.a_lui(place)))
	if joueur.get("inventaire") != null:
		siennes.append_array(joueur.inventaire.vers_dictionnaire().keys())
	var voulue := _piece_nue(cle)
	return siennes.any(func(sienne: String) -> bool: return sienne != "" and Butin.a_un_niveau(sienne) and _piece_nue(sienne) == voulue)


# La pièce d'un autre emplacement que [param voulu], qu'il n'a pas encore : celle qui ajoute le
# plus à ce qu'il porte là (une place vide d'abord). Jamais une autre arme, ni un bouclier pour
# qui tient une arme à deux mains. "" : il a déjà tout.
static func _ailleurs(joueur: Object, voulu: String, rarete: String) -> String:
	var mieux := ""
	var mieux_vaut := -INF
	var vus := {}
	for place: Dictionary in Catalogue.lister_emplacements():
		var sorte := str(place["accepte"])
		if vus.has(sorte) or sorte == voulu or sorte == ARME or (sorte == "bouclier" and Catalogue.a_deux_mains(_arme_tenue(joueur))):
			continue
		vus[sorte] = true
		var cle := _piece_a(joueur, sorte, rarete)
		if cle == "" or _l_a_deja(joueur, cle):
			continue
		var portee := _la_moins_bonne(joueur, cle)
		var vaut := Butin.cote(joueur, cle) - (Butin.cote(joueur, portee) if portee != "" else 0.0)
		if vaut > mieux_vaut:
			mieux = cle
			mieux_vaut = vaut
	return mieux


## L'emplacement de la pièce [param donne] pour ce héros : celui qui est écrit, ou celui de
## "a_deux_mains" quand il tient une arme qui lui interdit le bouclier écrit.
static func emplacement_de(joueur: Object, donne: Dictionary) -> String:
	var ecrit := str(donne.get("emplacement", ""))
	if ecrit == "bouclier" and donne.has("a_deux_mains") and Catalogue.a_deux_mains(_arme_tenue(joueur)):
		return str(donne["a_deux_mains"])
	return ecrit


## L'objet qui va à [param emplacement] : "arme", celle de la façon de se battre du
## héros (sinon l'épée) ; sinon la sorte de pièce qu'il y porte déjà ; sinon, bâton en main,
## la première qui donne de la mana ; sinon le premier du catalogue pour cet emplacement,
## d'abord parmi ceux de tous les jours, puis parmi ceux d'un système allumé ici.
static func objet_de(joueur: Object, emplacement: String) -> String:
	var tenue := _arme_tenue(joueur)
	if emplacement == ARME:
		return str(Butin.objet_possede(tenue)["id"]) if tenue != "" else "epee"
	var de_tous_les_jours := ""
	var avec_systeme := ""
	var de_mana := ""
	var portes := _portes(joueur, emplacement).map(func(cle: String) -> String: return str(Butin.objet_possede(cle)["id"]))
	for objet: Dictionary in Catalogue.lister_objets():
		if str(objet.get("emplacement", "")) != emplacement:
			continue
		var systeme := str(objet.get("systeme", ""))
		if systeme != "" and not Catalogue.systeme_actif(systeme):
			continue
		if str(objet["id"]) in portes:
			return str(objet["id"])
		if de_mana == "" and int(objet.get("mana_max", 0)) > 0:
			de_mana = str(objet["id"])
		if systeme == "" and de_tous_les_jours == "":
			de_tous_les_jours = str(objet["id"])
		elif systeme != "" and avec_systeme == "":
			avec_systeme = str(objet["id"])
	if de_mana != "" and tenue != "" and Caracteristiques.actif() and Caracteristiques.de_l_arme(tenue) == Caracteristiques.INTELLIGENCE:
		return de_mana
	return de_tous_les_jours if de_tous_les_jours != "" else avec_systeme


## [param cle], dans la couleur qu'il lui faut pour valoir au moins ce que le héros porte à cet
## emplacement (le moins bon des deux, pour les anneaux) : la sienne si elle suffit, sinon la
## première qui suffit, PLUS_BELLE au plus.
static func au_moins_ce_qu_il_porte(joueur: Object, cle: String) -> String:
	var portee := _la_moins_bonne(joueur, cle)
	if portee == "":
		return cle
	var rangs: Array = Catalogue.lister_raretes().map(func(r: Dictionary) -> String: return str(r["id"]))
	var objet := Butin.objet_possede(cle)
	var ecrite := rangs.find(str(objet["rarete"]))
	if ecrite < 0:
		return cle
	var choisie := cle
	for rang in range(ecrite, maxi(rangs.find(PLUS_BELLE), ecrite) + 1):
		choisie = Butin.au_niveau(joueur, str(objet["id"]), rangs[rang])
		if Butin.cote(joueur, choisie) >= Butin.cote(joueur, portee):
			break
	return choisie


# Ce que le héros porte de moins bon à l'emplacement de [param cle] ; "" : une place y est vide,
# ou rien ne se compare (pas de héros, pas une pièce d'équipement).
static func _la_moins_bonne(joueur: Object, cle: String) -> String:
	if not joueur is Node or joueur.get("personnage") == null or not Butin.a_un_niveau(cle):
		return ""
	var portes := _portes(joueur, str(Catalogue.obtenir_objet(cle)["emplacement"]))
	if portes.is_empty() or "" in portes:
		return ""
	return portes.reduce(func(a: String, b: String) -> String: return b if Butin.cote(joueur, b) < Butin.cote(joueur, a) else a)


# Ce qu'il porte aux places de cette sorte d'emplacement, "" pour une place vide.
static func _portes(joueur: Object, sorte: String) -> Array:
	if joueur == null or joueur.get("personnage") == null:
		return []
	return Equipement.emplacements_pour(sorte).map(func(place: String) -> String: return joueur.personnage.equipement.a_lui(place))


static func _arme_tenue(joueur: Object) -> String:
	return str(joueur.personnage.arme_de_combat()) if joueur != null and joueur.get("personnage") != null else ""


# Pour le journal : ce qui distingue la pièce donnée de la pièce écrite, et pourquoi.
static func _ce_qui_a_change(joueur: Object, donne: Dictionary, cle: String) -> String:
	var dit := ""
	if donne.has("emplacement") and emplacement_de(joueur, donne) != str(donne["emplacement"]):
		dit += ", à la place d'un %s : il tient une arme à deux mains" % donne["emplacement"]
	if donne.has("emplacement") and str(Catalogue.obtenir_objet(cle).get("emplacement", "")) != emplacement_de(joueur, donne):
		dit += ", à la place de %s : il avait déjà cette pièce" % emplacement_de(joueur, donne)
	var ecrite := str(donne.get("rarete", Butin.RARETE_COMMUNE))
	if donne.has("emplacement") and str(Butin.objet_possede(cle)["rarete"]) != ecrite:
		dit += ", au lieu de %s : il portait %s" % [ecrite, _la_moins_bonne(joueur, cle)]
	return dit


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
	sauvegarde.ranger(MORCEAU_MONTEES, func() -> Variant: return ecrire_les_montees(joueur),
		func(valeur: Variant) -> void: lire_les_montees(joueur, valeur))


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


## Les pièces dont la couleur a monté : {clé sans enchantement: la couleur prévue par la quête}.
## null tant qu'aucune n'a monté : la partie reste celle d'avant.
static func ecrire_les_montees(joueur: Object) -> Variant:
	var montees := _montees(joueur)
	return null if montees.is_empty() else montees.duplicate()


## Ce qui a été écrit ; abîmé ou absent : aucune.
static func lire_les_montees(joueur: Object, valeur: Variant) -> void:
	var lues := {}
	if valeur is Dictionary:
		for cle: Variant in valeur:
			if cle is String and valeur[cle] is String and not Catalogue.obtenir_rarete(valeur[cle]).is_empty():
				lues[cle] = valeur[cle]
	joueur.set_meta(META_MONTEES, lues)


## [param cle] telle que le marchand la rachète au Joueur du jeu : une pièce de quête dont la
## couleur a monté parce qu'il portait mieux se revend au prix de la couleur prévue par la quête,
## pour qu'acheter une belle pièce avant de finir une quête ne rapporte rien.
static func pour_la_revente(cle: String) -> String:
	var arbre := Engine.get_main_loop() as SceneTree
	var joueur: Node = arbre.root.get_node_or_null("Joueur") if arbre != null else null
	if joueur == null or not joueur.has_meta(META_MONTEES):
		return cle
	var prevue := str(_montees(joueur).get(_sans_rune(cle), ""))
	if prevue == "":
		return cle
	var objet := Butin.objet_possede(cle)
	return Butin.cle(objet["id"], prevue, int(objet.get("niveau", 1)), objet.get("tendance", ""), objet.get("enchantement", ""))


# La clé sans sa rune : une pièce enchantée après coup reste la même pièce.
static func _sans_rune(cle: String) -> String:
	var objet := Butin.objet_possede(cle)
	return Butin.cle(objet["id"], objet["rarete"], int(objet.get("niveau", 1)), objet.get("tendance", ""))


static func _montees(joueur: Object) -> Dictionary:
	if not joueur.has_meta(META_MONTEES):
		joueur.set_meta(META_MONTEES, {})
	return joueur.get_meta(META_MONTEES)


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

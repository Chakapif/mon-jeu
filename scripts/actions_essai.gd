extends RefCounted
## =============================================================================
## actions_essai.gd — Lire et changer la partie en cours, sans fermer le jeu
## =============================================================================
## Des commandes de plus dans la liste commune (commandes_terminal.gd) : on les tape
## dans le terminal, ou l'assistant les demande par la porte (porte_mcp.gd).
## Chacune passe par les fonctions du jeu (inventaire, niveaux, panneau F1), pour
## que l'écran, la sauvegarde et les quêtes suivent. Système « actions_essai »
## (data/systemes.json), éteint sur la carte de jeu : elles y refusent tout.
##
## Sur Jeanzantest, elles ne répondent que si le jeu est lancé, depuis ses sources, avec
## « -- --terminal --porte-d-essai ». La partie qu'elles changent ne donne plus de record.

const Commandes := preload("res://scripts/commandes_terminal.gd")
const Montrer := preload("res://scripts/montrer.gd")
const Butin := preload("res://scripts/butin.gd")
const Coulisses := preload("res://scripts/coulisses.gd")
const PassageMonde := preload("res://scripts/mondes/passage_monde.gd")
const RangementSorts := preload("res://scripts/rangement_sorts.gd")
const Mots := preload("res://scripts/mots_proches.gd")
const Benkei := preload("res://scripts/mondes/benkei/benkei.gd")
const Assaut := preload("res://scripts/assaut.gd")
const SYSTEME := "actions_essai"
const MarcheVersLeNord := preload("res://scripts/marche_vers_le_nord.gd")
const REPUTATION := "essai_reputation"  # la quête sans donneur du panneau F1
const ORIGINE := "appelé par une action d'essai"
const PRES := 60.0        # m : les ennemis que donne « etat »
const MONTRES := 12       # au plus
const ECART := 2.0        # m entre deux ennemis appelés ensemble
const BORD := 245.0       # m du centre de la carte
const NULLE_PART := 99999.0  # x, z ou angle pas donnés
const LE_PLUS_GRAND := ["max", "maximum", "grande", "geante", "immense", "enorme"]
const LECTURE := {"lecture": true}  # voir commandes_terminal.gd
const HORS_PARTIE := {"hors_partie": true}
const ARGUMENT := "--porte-d-essai"
const SANS_NIVEAU := "Sur cette carte, les équipements n'ont pas de niveau : choisis une rareté"

## Un test le change avant d'ouvrir la carte.
static var demande := demandee(OS.get_cmdline_user_args(), OS.has_feature("template"))


static func demandee(options: PackedStringArray, publiee: bool) -> bool:
	return options.has(ARGUMENT) and not publiee


## Les actions répondent ici : la carte d'essai, ou une carte qui les a à la demande.
static func actif() -> bool:
	return Catalogue.systeme_actif(SYSTEME) or a_la_demande()


## Là où une partie peut perdre son record (assaut.gd) : Jeanzantest, pas la carte d'essai.
static func a_la_demande() -> bool:
	return demande and Assaut.actif()


## Pourquoi ne pas toucher maintenant à une partie ouverte à la demande, "" si tout va bien.
## Sur la carte d'essai, chaque commande en juge.
static func empechement(arbre: SceneTree) -> String:
	return _refus(arbre, true) if a_la_demande() else ""


## À appeler une fois l'arbre prêt ; recommencer ne change rien.
static func declarer(arbre: SceneTree) -> void:
	var entier := func(description: String, de: int, a: int, defaut = null) -> Dictionary:
		return _regle("entier", description, {"min": de, "max": a}, defaut)
	var texte := func(description: String, defaut = null) -> Dictionary:
		return _regle("texte", description, {}, defaut)

	_ajouter(arbre, "etat", "où en est la partie : héros, sac, équipement, quêtes, ennemis proches, cible",
		_etat, {}, LECTURE)
	_ajouter(arbre, "reglages", "les systèmes et les réglages du panneau F1, allumés ou non", _reglages, {}, LECTURE)
	_ajouter(arbre, "fenetre", "petites fenêtres de l'écran : ajouter, enlever, deplacer, liste", _fenetre, {
		"faire": texte.call("ajouter, enlever, deplacer ou liste", "liste"),
		"suite": _regle("texte", "un contenu de la liste puis une place : « degats sous la minimap » ; une note : « note droite : le texte » ; pour enlever : un contenu, un numéro ou « tout »",
			{"reste": true}, "")}, HORS_PARTIE)
	_ajouter(arbre, "objet_donner", "met un objet dans le sac", _objet_donner, {
		"objet": texte.call("identifiant dans objets.json, par exemple epee ou potion_vie"),
		"quantite": entier.call("combien", 1, 200, 1),
		"rarete": texte.call("commun, peu_commun, rare, epique ou legendaire", Butin.RARETE_COMMUNE),
		"niveau": entier.call("niveau d'un équipement ; 0 : celui du héros", 0, Catalogue.niveau_max(), 0)})
	_ajouter(arbre, "objet_retirer", "enlève un objet du sac, pour de bon", _objet_retirer, {
		"cle": texte.call("la clé de l'objet, telle que « etat » la donne (epee:rare:12)"),
		"quantite": entier.call("combien", 1, 200, 1)})
	_ajouter(arbre, "objet_changer", "change le niveau ou la rareté d'un objet, là où il est rangé", _objet_changer, {
		"cle": texte.call("la clé de l'objet, telle que « etat » la donne"),
		"niveau": entier.call("le nouveau niveau ; 0 : inchangé", 0, Catalogue.niveau_max(), 0),
		"rarete": texte.call("la nouvelle rareté ; vide : inchangée", "")})
	_ajouter(arbre, "objets_plafonner", "ramène à ce niveau tous les objets qui le dépassent, où qu'ils soient",
		_objets_plafonner, {"niveau": entier.call("le niveau à ne pas dépasser", 1, Catalogue.niveau_max())})
	_ajouter(arbre, "heros", "règle le niveau, la vie, la mana, les pièces ou la réputation du héros", _heros, {
		"niveau": entier.call("le nouveau niveau ; -1 : inchangé", -1, Catalogue.niveau_max(), -1),
		"vie": entier.call("points de vie, au moins 1 ; -1 : inchangée", -1, 1000000, -1),
		"mana": entier.call("-1 : inchangée", -1, 1000000, -1),
		"pieces": entier.call("toute la bourse, en cuivre (10000 = 1 pièce d'or) ; -1 : inchangée", -1, 1000000000, -1),
		"reputation": entier.call("palier ; -1 : inchangé", -1, 1000, -1)})
	_ajouter(arbre, "sort_ranger", "met un sort déjà appris dans une case de la barre, comme « /barre 6 boule de feu »",
		func(a: SceneTree, recus: Dictionary) -> Dictionary: return RangementSorts.ranger(_joueur(a), recus["case"], recus["sort"]), {
		"case": entier.call("le numéro de la case, à partir de 1", 1, 9),
		"sort": texte.call("le nom du sort, ou son identifiant dans capacites.json")})
	_ajouter(arbre, "talents_lire", "les points de talent libres, et chaque talent : rang, effet, sort appris, et pourquoi il ne peut pas recevoir de point",
		func(a: SceneTree, _recus: Dictionary) -> Dictionary: return RangementSorts.lire_les_talents(_joueur(a)), {}, LECTURE)
	_ajouter(arbre, "talent_mettre", "dépense UN point de talent du joueur dans ce talent. Seulement si le joueur a nommé lui-même "
		+ "ce talent, ou dit clairement qu'il veut qu'on dépense ses points : sinon, ne pas l'appeler, le lui demander. "
		+ "« /barre annuler » rend le point",
		func(a: SceneTree, recus: Dictionary) -> Dictionary: return RangementSorts.mettre_un_point(_joueur(a), recus["talent"]), {
		"talent": texte.call("le nom du talent, ou son identifiant dans talents.json")})
	_ajouter(arbre, "teleporter", "pose le héros sur le sol, à un lieu connu ou à un point", _teleporter, {
		"lieu": texte.call("identifiant dans lieux.json ; vide : x et z", ""),
		"x": _regle("nombre", "en mètres", {"min": -BORD, "max": BORD}, 0.0),
		"z": _regle("nombre", "en mètres", {"min": -BORD, "max": BORD}, 0.0)})
	_ajouter(arbre, "garlon", "duel d'essai contre Garlon, le chevalier invisible ; rien n'est perdu ni gagné",
		_garlon)
	_ajouter(arbre, "monde", "emmène le héros dans un autre monde ; sans nom, l'en ramène", _monde, {
		"nom": texte.call("identifiant dans mondes.json, par exemple gnipa ; vide : retour", "")})
	_ajouter(arbre, "benkei", "combat d'essai contre Benkei, sur le pont des mille sabres ; rien n'est perdu ni gagné", _benkei, {
		"moment": texte.call("un moment seul : " + ", ".join(Benkei.MOMENTS) + " ; vide : tout le combat", "")})
	_ajouter(arbre, "ennemis_appeler", "fait apparaître des ennemis devant le héros ; ils ne reviennent pas",
		_ennemis_appeler, {"pnj": texte.call("identifiant dans pnjs.json, par exemple squelette_guerrier"),
		"nombre": entier.call("combien", 1, 10, 1)})
	_ajouter(arbre, "ennemis_retirer", "enlève sans butin les ennemis appelés par ces outils (pour les autres : kill)",
		_ennemis_retirer)
	_ajouter(arbre, "ennemi", "change un ennemi en jouant, ou une sorte : /ennemi vie 2, /ennemi vitesse 0.5 squelettes ; /ennemi normal remet tout", _ennemi, {
		"quoi": texte.call("vie, vitesse ou degats ; normal : tout comme avant ; vide : ce qui est changé", ""),
		"facteur": _regle("nombre", "combien de fois la valeur d'origine ; 1 : comme avant ; bornes dans valeurs_en_direct.json", {"min": -1000, "max": 1000}, 0.0),
		"qui": texte.call("une sorte (squelettes, golem, tous) ; vide : l'ennemi choisi", "")}, {"lire": _lire_ennemi})
	_ajouter(arbre, "lumiere", "éclaircit ou assombrit la carte : /lumiere 0.5 ; 1 : comme avant", _lumiere, {
		"facteur": _regle("nombre", "combien de fois la lumière d'origine ; bornes dans valeurs_en_direct.json", {"min": -1000, "max": 1000}, 1.0)},
		{"lire": _lire_ennemi, "hors_partie": true})  # le record compte toujours
	_ajouter(arbre, "poser", "pose un décor sur la carte, gardé d'une partie à l'autre", _poser, {
		"modele": texte.call("nom dans maquette.json : maison"),
		"largeur": _regle("nombre", "d'une maison, de façade, en mètres ; 0 : la petite", {"min": 0, "max": 24}, 0.0),
		"profondeur": _regle("nombre", "d'une maison, en mètres ; 0 : comme la largeur", {"min": 0, "max": 24}, 0.0),
		"etages": entier.call("d'une maison", 1, 2, 1),
		"x": _regle("nombre", "en mètres ; sans x ni z : là où le joueur regarde", {"min": -BORD, "max": BORD}, NULLE_PART),
		"z": _regle("nombre", "en mètres", {"min": -BORD, "max": BORD}, NULLE_PART),
		"angle": _regle("nombre", "en degrés, une maison au quart de tour ; sans : l'avant vers le joueur", {"min": -360, "max": 360}, NULLE_PART),
		"taille": _regle("nombre", "1 : sa vraie taille ; bornée par maquette.json", {"min": 0.1, "max": 5}, 1.0)}, {"lire": _lire_poser.bind(arbre)})
	var numero: Dictionary = entier.call("son numéro ; 0 : celui qu'on regarde, sinon le dernier", 0, 999, 0)
	for noms: Array in [["poser_deplacer", {"chat": false}], ["deplacer", {}]]:  # une pour la porte, une pour le chat
		_ajouter(arbre, noms[0], "déplace une chose posée par /poser, là où l'on regarde ou en x z", _poser_deplacer, {
			"numero": numero,
			"x": _regle("nombre", "en mètres ; sans x ni z : là où le joueur regarde", {"min": -BORD, "max": BORD}, NULLE_PART),
			"z": _regle("nombre", "en mètres", {"min": -BORD, "max": BORD}, NULLE_PART)}, noms[1])
	for noms: Array in [["poser_tourner", {"chat": false}], ["tourner", {}]]:
		_ajouter(arbre, noms[0], "tourne une chose posée par /poser : /tourner 90, ou /tourner 90 2 pour le n° 2", _poser_tourner, {
			"angle": _regle("nombre", "de combien, en degrés, en plus de son angle", {"min": -360, "max": 360}), "numero": numero}, noms[1])
	for noms: Array in [["poser_agrandir", {"chat": false}], ["agrandir", {}]]:
		_ajouter(arbre, noms[0], "change la taille d'une chose posée par /poser : /agrandir 1.5", _poser_agrandir, {
			"taille": _regle("nombre", "1 : sa vraie taille ; bornée par maquette.json", {"min": 0.1, "max": 5}), "numero": numero}, noms[1])
	for nom in ["poser_retirer", "retirer"]:  # la même : l'une pour la porte, l'autre pour le chat
		_ajouter(arbre, nom, "retire ce qui a été posé par /poser : celui qu'on regarde, sinon le dernier", _poser_retirer, {
			"quoi": texte.call("vide, un numéro, ou « tout »", "")}, {"chat": false} if nom == "poser_retirer" else {})
	_ajouter(arbre, "souris", "prendre à la souris ce que /poser a posé, le déplacer, le tourner à la molette ; une seconde fois : finir", _souris)
	_ajouter(arbre, "reglage", "coche ou décoche un réglage du panneau F1 ; la carte se recharge", _reglage, {
		"cle": texte.call("la clé, telle que « reglages » la donne"),
		"essai": _regle("booleen", "oui : valeur de la carte d'essai ; non : valeur de la carte de jeu")})
	_ajouter(arbre, "essais_lire", "la liste « à tester » du joueur : ce qui est coché, quand et comment",
		_liste.bind(func(liste: Node, _recus: Dictionary) -> Dictionary: return liste.lire()), {}, LECTURE)
	_ajouter(arbre, "essai_ajouter", "ajoute une ligne à la liste « à tester », ou remplace celle du même id",
		_liste.bind(func(liste: Node, recus: Dictionary) -> Dictionary:
			for cle in ["commande", "lieu"]:
				if recus[cle] == "":
					recus.erase(cle)
			return liste.ajouter(recus)), {
		"texte": texte.call("ce que le joueur doit essayer ; facultatif avec une fiche", ""),
		"fiche": texte.call("l'identifiant d'une fiche d'essai (scripts/bdd/data/fiches_essais/)", ""),
		"id": texte.call("pour retrouver la ligne ensuite", ""),
		"trace": texte.call("expression régulière cherchée dans « [categorie] message » du journal de partie", ""),
		"commande": texte.call("ce que lance le bouton « Y aller », par exemple /dragons 1 ; une commande déclarée du jeu", ""),
		"lieu": texte.call("où le bouton pose le héros d'abord : « x y z » en mètres", "")},
		HORS_PARTIE)
	_ajouter(arbre, "essai_cocher", "coche ou décoche une ligne de la liste « à tester »",
		_liste.bind(func(liste: Node, recus: Dictionary) -> Dictionary: return liste.cocher(recus["id"], recus["coche"])), {
		"id": texte.call("telle que « essais_lire » le donne"),
		"coche": _regle("booleen", "oui ou non", {}, true)}, HORS_PARTIE)
	_ajouter(arbre, "montrer", "pose devant toi un modèle du jeu, pour le regarder (rien : l'enlève ; seule : la liste)", _montrer_un_modele, {
		"modele": texte.call("un nom de la liste, par exemple cethiel ; rien : enlève tout ; vide : la liste", ""),
		"avec": texte.call("un deuxième, à côté", ""), "avec2": texte.call("un troisième", ""), "avec3": texte.call("un quatrième", ""),
		"geste": texte.call("repos, marche, vol, souffle, attaque, mort : ce qu'il sait faire", "")}, HORS_PARTIE)
	_ajouter(arbre, "essai_retirer", "enlève une ligne de la liste « à tester »",
		_liste.bind(func(liste: Node, recus: Dictionary) -> Dictionary: return liste.retirer(recus["id"])), {
		"id": texte.call("telle que « essais_lire » le donne")}, HORS_PARTIE)


static func _montrer_un_modele(arbre: SceneTree, recus: Dictionary) -> Dictionary:
	var noms := ["modele", "avec", "avec2", "avec3"].map(func(cle: String) -> String: return recus[cle]).filter(
		func(nom: String) -> bool: return nom.strip_edges() != "")
	var fait := Montrer.commande(_corps(arbre), noms, recus["geste"].to_lower())
	return Commandes.reponse(fait["ok"], fait["texte"])


static func _regle(type: String, description: String, bornes := {}, defaut = null) -> Dictionary:
	var regle := {"type": type, "description": description}
	regle.merge(bornes)
	if defaut != null:
		regle["defaut"] = defaut
	return regle


static func _ajouter(arbre: SceneTree, nom: String, description: String, fonction: Callable,
		parametres := {}, nature := {}) -> void:
	var fiche := {"parametres": parametres}
	fiche.merge(nature)
	var change: bool = not nature.get("lecture", false) and not nature.get("hors_partie", false)
	Commandes.ajouter(nom, description, func(recus: Dictionary) -> Dictionary:
		var refus := _refus(arbre, change)
		if refus != "":
			return _non(refus)
		var assaut: Assaut = _joueur(arbre).assaut
		var essai := assaut.essai
		assaut.essai = essai or change and a_la_demande()  # avant : « reglage » écrit la partie
		var reponse: Dictionary = fonction.call(arbre, recus)
		if not reponse["ok"]:
			assaut.essai = essai
		return reponse, fiche)


# Pourquoi rien n'est possible en ce moment, "" si tout va bien.
static func _refus(arbre: SceneTree, change_la_partie: bool) -> String:
	if not actif():
		return "Les actions d'essai sont éteintes sur cette carte"
	if _corps(arbre) == null or arbre.root.get_node("Sauvegarde").rechargement:
		return "Aucune partie ouverte, ou la carte se recharge"
	if change_la_partie and not _joueur(arbre).personnage.est_vivant():
		return "Le héros est mort : attends qu'il revienne"
	return ""


static func _oui(texte: String, donnees := {}) -> Dictionary:
	return Commandes.reponse(true, texte, donnees)


static func _non(texte: String) -> Dictionary:
	return Commandes.reponse(false, texte)


static func _joueur(arbre: SceneTree) -> Node:
	return arbre.root.get_node("Joueur")


static func _corps(arbre: SceneTree) -> Node3D:
	return arbre.get_first_node_in_group("joueur")


static func _panneau(arbre: SceneTree) -> Node:
	return arbre.get_first_node_in_group("panneau_f1")


# "Inconnu : epe. Proches : epee, casque"
static func _inconnu(quoi: String, demande: String, connus: Array) -> Dictionary:
	connus.sort_custom(func(a: String, b: String) -> bool: return demande.similarity(a) > demande.similarity(b))
	return _non("%s inconnu : %s. Proches : %s" % [quoi, demande, ", ".join(connus.slice(0, 5))])


# --- Lire --------------------------------------------------------------------

static func _etat(arbre: SceneTree, _recus: Dictionary) -> Dictionary:
	var joueur := _joueur(arbre)
	var p: Personnage = joueur.personnage
	var corps := _corps(arbre)
	var ciblage := arbre.get_first_node_in_group("ciblage")
	var cible: Node3D = ciblage.cible_actuelle() if ciblage != null else null
	var ennemis := arbre.get_nodes_in_group("ennemis").filter(func(e: Node3D) -> bool:
		return e.est_vivant() and not Coulisses.y_est(e) \
			and e.global_position.distance_to(corps.global_position) <= PRES)
	ennemis.sort_custom(func(a: Node3D, b: Node3D) -> bool:
		return a.global_position.distance_squared_to(corps.global_position) \
			< b.global_position.distance_squared_to(corps.global_position))
	var porte := {}
	for emplacement: String in p.equipement.portes():
		porte[emplacement] = _montrer(p.equipement.obtenir(emplacement))
	var images := roundi(Engine.get_frames_per_second())
	var reponse := _oui("Niveau %d, vie %d / %d, %d ennemis à moins de %d m, %d images par seconde" % [
		p.obtenir_niveau(), p.obtenir_pv(), p.obtenir_pv_max(), ennemis.size(), int(PRES), images], {
		"carte": arbre.current_scene.get("carte"),
		"en_pause": arbre.paused,
		"images_par_seconde": images,
		"heros": {
			"niveau": p.obtenir_niveau(), "niveau_max": Catalogue.niveau_max(),
			"vie": p.obtenir_pv(), "vie_max": p.obtenir_pv_max(),
			"mana": p.obtenir_mana(), "mana_max": p.obtenir_mana_max(),
			"pieces": joueur.inventaire.pieces, "reputation": joueur.quetes.reputation(),
			"position": _lieu(corps), "vague": joueur.vague},
		"sac": _ranges(joueur.inventaire),
		"coffre": _ranges(arbre.root.get_node("Sauvegarde").coffre),
		"equipement": porte,
		"barre_objets": joueur.barre_objets,
		"quetes": joueur.quetes.suivis(),
		"cible": null if cible == null else _decrire(cible, corps),
		"ennemis_proches": ennemis.slice(0, MONTRES).map(_decrire.bind(corps)),
	})
	if Assaut.actif():
		var vagues := arbre.get_first_node_in_group("vagues")
		var assaut: Assaut = joueur.assaut
		reponse["donnees"]["assaut"] = {"vague": assaut.prochaine, "en_cours": vagues != null and vagues.en_cours(),
			"chateau": roundi(assaut.vie * 100.0), "coin": int(assaut.epreuve.get("rang", 0)), "essai": assaut.essai}
	return reponse


static func _ranges(inventaire: Inventaire) -> Array:
	var montres := []
	var piles := inventaire.cases()
	for case in piles.size():
		if not piles[case].is_empty():
			var objet := _montrer(piles[case]["cle"])
			objet.merge({"case": case, "quantite": piles[case]["quantite"]})
			montres.append(objet)
	return montres


static func _montrer(cle: String) -> Dictionary:
	return {"cle": cle, "nom": Butin.nom(cle), "force": Butin.force(cle)}


static func _lieu(noeud: Node3D) -> Array:
	var p := noeud.global_position.snappedf(0.1)
	return [p.x, p.y, p.z]


static func _decrire(ennemi: Node3D, corps: Node3D) -> Dictionary:
	return {"id": ennemi.get_node("/root/Debug").id_de(ennemi), "nom": ennemi.personnage.obtenir_nom(),
		"vie": ennemi.personnage.obtenir_pv(), "vie_max": ennemi.personnage.obtenir_pv_max(),
		"distance": snappedf(ennemi.global_position.distance_to(corps.global_position), 0.1),
		"position": _lieu(ennemi)}


static func _reglages(_arbre: SceneTree, _recus: Dictionary) -> Dictionary:
	var systemes := {}
	for nom: String in Catalogue.lister_systemes():
		systemes[nom] = Catalogue.systeme_actif(nom)
	var reglages := {}
	for difference in Catalogue.lister_differences():
		reglages[difference["cle"]] = not Catalogue.est_ecarte(difference["fichier"], difference["cle"])
	return _oui("%d systèmes, %d réglages" % [systemes.size(), reglages.size()],
		{"systemes": systemes, "reglages_d_essai": reglages})


# --- Les objets ----------------------------------------------------------------

static func _objet_donner(arbre: SceneTree, recus: Dictionary) -> Dictionary:
	var joueur := _joueur(arbre)
	var objet := Catalogue.obtenir_objet(recus["objet"])
	if objet.is_empty() or ":" in recus["objet"]:
		return _inconnu("Objet", recus["objet"], Catalogue.lister_objets().map(func(o): return o["id"]))
	if not _se_donne(recus["rarete"]):
		return _inconnu("Rareté", recus["rarete"], Catalogue.lister_raretes().map(func(r): return r["id"]))
	if _niveau_de_trop(recus["niveau"]):
		return _non(SANS_NIVEAU)
	var cle: String = recus["objet"]
	if Butin.a_un_niveau(cle):
		cle = Butin.cle(cle, recus["rarete"], recus["niveau"], Butin.tendance_utile(joueur, cle)) if recus["niveau"] > 0 \
			else Butin.au_niveau(joueur, cle, recus["rarete"])
	elif recus["niveau"] > 0 or recus["rarete"] != Butin.RARETE_COMMUNE:
		return _non("%s ne s'équipe pas : ni niveau, ni rareté" % objet["nom"])
	if not joueur.inventaire.ramasser(cle, recus["quantite"]):
		return _non("Le sac n'a pas la place")
	_noter(arbre, "reçu", cle, recus["quantite"])
	return _oui("%s ×%d dans le sac" % [Butin.nom(cle), recus["quantite"]], {"cle": cle})


# « Divin » ne se donne pas : aucun équipement ne l'a.
static func _se_donne(rarete: String) -> bool:
	return Catalogue.lister_raretes().any(func(r: Dictionary) -> bool: return r["id"] == rarete)


# Un niveau rendrait l'objet plus fort que tout ce que la carte peut donner.
static func _niveau_de_trop(niveau: int) -> bool:
	return niveau > 0 and a_la_demande() and not Catalogue.systeme_actif(Butin.SYSTEME_NIVEAU)


static func _objet_retirer(arbre: SceneTree, recus: Dictionary) -> Dictionary:
	var sac: Inventaire = _joueur(arbre).inventaire
	if not sac.retirer(recus["cle"], recus["quantite"]):
		return _non("Le sac contient %d fois %s" % [sac.compter(recus["cle"]), recus["cle"]])
	_noter(arbre, "retiré du sac", recus["cle"], recus["quantite"])
	return _oui("%s ×%d enlevé du sac" % [Butin.nom(recus["cle"]), recus["quantite"]])


static func _objet_changer(arbre: SceneTree, recus: Dictionary) -> Dictionary:
	var avant := Catalogue.obtenir_objet(recus["cle"])
	if not Butin.a_un_niveau(recus["cle"]):
		return _non("Seul un équipement a un niveau et une rareté : %s" % recus["cle"])
	if _niveau_de_trop(recus["niveau"]):
		return _non(SANS_NIVEAU)
	if recus["rarete"] != "" and not _se_donne(recus["rarete"]):
		return _inconnu("Rareté", recus["rarete"], Catalogue.lister_raretes().map(func(r): return r["id"]))
	var apres := Butin.cle(recus["cle"].get_slice(":", 0), recus["rarete"] if recus["rarete"] != "" else avant["rarete"],
		recus["niveau"] if recus["niveau"] > 0 else int(avant.get("niveau", 1)), avant.get("tendance", ""))
	var changes := _remplacer(arbre, func(cle: String) -> String: return apres if cle == recus["cle"] else cle)
	if changes == 0:
		return _non("Personne n'a cet objet : %s" % recus["cle"])
	return _oui("%s devient %s (×%d)" % [Butin.nom(recus["cle"]), Butin.nom(apres), changes], {"cle": apres})


static func _objets_plafonner(arbre: SceneTree, recus: Dictionary) -> Dictionary:
	var niveau: int = recus["niveau"]
	var changes := _remplacer(arbre, func(cle: String) -> String:
		var objet := Catalogue.obtenir_objet(cle)
		if str(objet.get("emplacement", "")) == "" or int(objet.get("niveau", 1)) <= niveau:
			return cle
		return Butin.cle(cle.get_slice(":", 0), objet["rarete"], niveau, objet.get("tendance", "")))
	if changes == 0:
		return _oui("Aucun objet au-dessus du niveau %d" % niveau, {"changes": 0})
	return _oui("%d objet%s ramené%s au niveau %d" % [changes, "s" if changes > 1 else "", "s" if changes > 1 else "",
		niveau], {"changes": changes})


# Change des objets sans les déplacer : porté, sac, coffre personnel, barre, au sol,
# à racheter. [param devient] : clé -> clé. Renvoie combien d'exemplaires ont changé.
static func _remplacer(arbre: SceneTree, devient: Callable) -> int:
	var joueur := _joueur(arbre)
	var sauvegarde := arbre.root.get_node("Sauvegarde")
	var changes := 0
	var barre: Array = joueur.barre_objets.map(devient)
	var equipement = joueur.personnage.equipement
	for emplacement: String in equipement.vers_dictionnaire():
		var cle: String = equipement.a_lui(emplacement)
		if devient.call(cle) != cle:
			_noter(arbre, "changé en %s" % devient.call(cle), cle, 1)
			equipement.equiper_objet(emplacement, devient.call(cle))
			changes += 1
	for inventaire: Inventaire in [joueur.inventaire, sauvegarde.coffre]:
		var piles := inventaire.cases()
		var ici := _changer_les_piles(arbre, piles, devient)
		if ici > 0:
			inventaire.charger_cases(piles)
			changes += ici
	# Un objet au sol partage sa fiche avec la sauvegarde.
	for liste: Array in [sauvegarde.au_sol, joueur.marchand.rachats]:
		for pile: Dictionary in liste:
			var cle: String = pile["cle"]
			if devient.call(cle) != cle:
				_noter(arbre, "changé en %s" % devient.call(cle), cle, pile["quantite"])
				pile["cle"] = devient.call(cle)
				changes += pile["quantite"]
	if barre != joueur.barre_objets:
		joueur.barre_objets.assign(barre)
		joueur.barre_change.emit()
	return changes


static func _changer_les_piles(arbre: SceneTree, piles: Array[Dictionary], devient: Callable) -> int:
	var changes := 0
	for case in piles.size():
		var cle: String = piles[case].get("cle", "")
		if cle != "" and devient.call(cle) != cle:
			_noter(arbre, "changé en %s" % devient.call(cle), cle, piles[case]["quantite"])
			piles[case] = {"cle": devient.call(cle), "quantite": piles[case]["quantite"]}
			changes += piles[case]["quantite"]
	return changes


static func _noter(arbre: SceneTree, quoi: String, cle: String, quantite: int) -> void:
	arbre.root.get_node("Debug").noter_objet(quoi, cle, quantite, "action d'essai")


# --- Le héros --------------------------------------------------------------------

static func _heros(arbre: SceneTree, recus: Dictionary) -> Dictionary:
	var joueur := _joueur(arbre)
	var p: Personnage = joueur.personnage
	var quetes: GestionnaireQuetes = joueur.quetes
	# Tout est vérifié avant le premier changement.
	if recus.values().all(func(valeur: int) -> bool: return valeur < 0):
		return _non("Rien à changer : donne au moins une valeur")
	if recus["niveau"] == 0 or recus["niveau"] > Catalogue.niveau_max():
		return _non("Le niveau va de 1 à %d" % Catalogue.niveau_max())
	if recus["vie"] == 0:
		return _non("La vie est d'au moins 1")
	var rendues := quetes.total_rendues() - quetes.nombre_rendues(REPUTATION) + quetes.reputation_de_l_histoire()
	var palier_max := Catalogue.paliers_reputation().size() - 1
	if recus["reputation"] >= 0 and (recus["reputation"] < rendues or recus["reputation"] > palier_max):
		return _non("La réputation va de %d (quêtes déjà faites) à %d" % [rendues, palier_max])
	var dits: PackedStringArray = []
	if recus["niveau"] > 0:
		# Comme une mort puis des niveaux gagnés : les gains de chaque palier suivent.
		if recus["niveau"] < p.obtenir_niveau():
			p.perdre_les_niveaux()
			joueur.ameliorations.oublier_les_choix()  # ceux des niveaux perdus
		p.gagner_niveaux(recus["niveau"] - p.obtenir_niveau())
		dits.append("niveau %d" % p.obtenir_niveau())
	if recus["vie"] > 0:
		p.definir_pv(recus["vie"])
		dits.append("vie %d" % p.obtenir_pv())
	if recus["mana"] >= 0:
		p.definir_mana(recus["mana"])
		dits.append("mana %d" % p.obtenir_mana())
	if recus["pieces"] >= 0:
		var ecart: int = recus["pieces"] - joueur.inventaire.pieces
		if ecart > 0:
			joueur.inventaire.gagner_pieces(ecart)
		elif ecart < 0:
			joueur.inventaire.payer(-ecart)
		dits.append("bourse %s" % Butin.texte_monnaie(joueur.inventaire.pieces))
	if recus["reputation"] >= 0:
		quetes.enregistrer_quete(REPUTATION).fois_rendue = recus["reputation"] - rendues
		quetes.change.emit()
		dits.append("réputation %d" % quetes.reputation())
	return _oui("Héros : " + ", ".join(dits))


static func _teleporter(arbre: SceneTree, recus: Dictionary) -> Dictionary:
	var panneau := _panneau(arbre)
	if panneau == null:
		return _non("Pas de panneau F1 sur cette carte")
	var point := Vector2(recus["x"], recus["z"])
	var nom := "(%.0f, %.0f)" % [point.x, point.y]
	if recus["lieu"] != "":
		var lieux: Array = MarcheVersLeNord.lieux()
		var trouves := lieux.filter(func(l: Dictionary) -> bool: return l["id"] == recus["lieu"])
		if trouves.is_empty():
			return _inconnu("Lieu", recus["lieu"], lieux.map(func(l): return l["id"]))
		point = Vector2(trouves[0]["x"], trouves[0]["z"])
		nom = trouves[0]["nom"]
	panneau.aller(point)
	return _oui("Héros déplacé : %s" % nom, {"position": _lieu(_corps(arbre))})


static func _monde(arbre: SceneTree, recus: Dictionary) -> Dictionary:
	var corps := _corps(arbre)
	var passage := PassageMonde.de(corps)
	if recus["nom"] == "":
		return _oui("Retour sur la carte") if passage.revenir(corps) else _non("Le héros est déjà sur la carte")
	var mondes := PassageMonde.mondes().keys().filter(func(nom: String) -> bool: return not nom.begins_with("_"))
	if not recus["nom"] in mondes:
		return _inconnu("Monde", recus["nom"], mondes)
	var refus: String = passage._refus(corps, PassageMonde.mondes()[recus["nom"]])
	return _oui("En route vers " + recus["nom"]) if passage.partir(corps, recus["nom"], true) \
		else _non("Impossible maintenant : %s" % refus)


# --- Le décor --------------------------------------------------------------------

# « /poser maison 24 16 2 », « /poser maison max », « /poser puits 26 159 90 », « /poser tour
# x=26 z=159 ». Des nombres seuls : les mesures d'une maison, la place d'autre chose.
static func _lire_poser(mots: PackedStringArray, arbre: SceneTree) -> Dictionary:
	var recus := {}
	var noms := []
	var nombres := []
	for mot in mots:
		var egal := mot.find("=")
		if egal > 0:
			recus[mot.left(egal)] = mot.substr(egal + 1)
		elif mot.is_valid_float():
			nombres.append(mot)
		elif Mots.simple(mot) in LE_PLUS_GRAND:
			nombres = ["24", "24", "2"]
		else:
			noms.append(mot)
	if not noms.is_empty():
		recus["modele"] = " ".join(noms)
	var maquette := arbre.get_first_node_in_group("maquette")
	var maison: bool = maquette != null and maquette._modele(recus.get("modele", "")) == "maison"
	var cles := ["largeur", "profondeur", "etages"] if maison else ["x", "z", "angle"]
	for i in nombres.size():
		recus[cles[i] if i < cles.size() else nombres[i]] = nombres[i]
	return recus


static func _poser(arbre: SceneTree, recus: Dictionary) -> Dictionary:
	var maquette := arbre.get_first_node_in_group("maquette")
	if maquette == null:
		return _non("On ne pose rien sur cette carte")
	if (recus["x"] == NULLE_PART) != (recus["z"] == NULLE_PART):
		return _non("Il faut x et z, ou aucun des deux")
	var mesures: Variant = maquette.PETITE
	if recus["largeur"] > 0.0 or recus["profondeur"] > 0.0 or recus["etages"] > 1:
		if maquette._modele(recus["modele"]) != "maison":
			return _non("Les mesures sont pour une maison ; pour le reste : taille=1.5")
		var largeur: float = recus["largeur"] if recus["largeur"] > 0.0 else (12.0 if recus["etages"] > 1 else 8.0)
		mesures = maquette.mesures_de(largeur, recus["profondeur"] if recus["profondeur"] > 0.0 else largeur, recus["etages"])
		if mesures is String:
			return _non(mesures)
	# Une grande maison se pose plus loin, pour ne pas tomber sur le joueur.
	var recul: float = maxi(mesures[0], mesures[1]) * 2.7 / 2.0 * 1.42 + 3.0 if mesures != maquette.PETITE else 0.0
	var point: Vector3 = maquette.vise(recul)["point"] if recus["x"] == NULLE_PART else Vector3(recus["x"], 0.0, recus["z"])
	var angle: float = maquette.angle_vers_le_joueur(point) if recus["angle"] == NULLE_PART else recus["angle"]
	var fait: Dictionary = maquette.poser(recus["modele"], point, angle, "une commande", recus["taille"], mesures)
	return Commandes.reponse(fait["ok"], fait["texte"], {"numero": fait["id"], "posees": maquette.posees})


static func _poser_deplacer(arbre: SceneTree, recus: Dictionary) -> Dictionary:
	if (recus["x"] == NULLE_PART) != (recus["z"] == NULLE_PART):
		return _non("Il faut x et z, ou aucun des deux")
	if recus["x"] != NULLE_PART:
		return _changer(arbre, recus["numero"], {"x": recus["x"], "z": recus["z"]})
	var maquette := arbre.get_first_node_in_group("maquette")
	if maquette == null or maquette.posees.is_empty():
		return _non("Rien de posé par /poser")
	# On regarde où elle va, pas elle : sans numéro, c'est la dernière posée.
	var point: Vector3 = maquette.vise()["point"]
	return _changer(arbre, recus["numero"] if recus["numero"] > 0 else maquette.posees.back()["id"], {"x": point.x, "z": point.z})


static func _poser_tourner(arbre: SceneTree, recus: Dictionary) -> Dictionary:
	return _changer(arbre, recus["numero"], {}, recus["angle"])


static func _poser_agrandir(arbre: SceneTree, recus: Dictionary) -> Dictionary:
	return _changer(arbre, recus["numero"], {"taille": recus["taille"]})


static func _changer(arbre: SceneTree, numero: int, change: Dictionary, tourne := 0.0) -> Dictionary:
	var maquette := arbre.get_first_node_in_group("maquette")
	if maquette == null:
		return _non("On ne pose rien sur cette carte")
	var fait: Dictionary = maquette.changer(numero, maquette.vise()["corps"], change, "une commande", tourne)
	return Commandes.reponse(fait["ok"], fait["texte"], {"numero": fait["id"], "posees": maquette.posees})


static func _poser_retirer(arbre: SceneTree, recus: Dictionary) -> Dictionary:
	var maquette := arbre.get_first_node_in_group("maquette")
	if maquette == null:
		return _non("On ne pose rien sur cette carte")
	var fait: Dictionary = maquette.retirer(recus["quoi"], maquette.vise()["corps"], "une commande")
	return Commandes.reponse(fait["ok"], fait["texte"], {"posees": maquette.posees})


# Déjà sur le pont : le combat, ou ce moment, recommence.
static func _benkei(arbre: SceneTree, recus: Dictionary) -> Dictionary:
	var voulu: String = recus["moment"]
	if voulu != "" and not voulu in Benkei.MOMENTS:
		return _inconnu("Moment", voulu, Benkei.MOMENTS.duplicate())
	var passage := PassageMonde.de(_corps(arbre))
	if passage.nom == Benkei.MONDE and not passage._en_route:
		passage.marquer_essai()
		passage.monde.combat.commencer(voulu)
		return _oui("Le combat commence" if voulu == "" else "Benkei : " + voulu)
	var reponse := _monde(arbre, {"nom": Benkei.MONDE})
	if reponse["ok"]:
		Benkei.a_l_arrivee = "tout" if voulu == "" else voulu
	return reponse


# --- Les ennemis -------------------------------------------------------------------

static func _souris(arbre: SceneTree, _recus: Dictionary) -> Dictionary:
	var maquette := arbre.get_first_node_in_group("maquette")
	if maquette == null:
		return _non("On ne pose rien sur cette carte")
	var fait: Dictionary = maquette.souris.basculer()
	return Commandes.reponse(fait["ok"], fait["texte"])


static func _ennemis_appeler(arbre: SceneTree, recus: Dictionary) -> Dictionary:
	var panneau := _panneau(arbre)
	if panneau == null:
		return _non("Pas de panneau F1 sur cette carte")
	# Les mêmes que les boutons de F1 : la scène commune ne convient pas aux autres.
	var possibles: Array = panneau.squelettes()
	if recus["pnj"] not in possibles:
		return _inconnu("Ennemi", recus["pnj"], possibles)
	for rang: int in recus["nombre"]:
		var cote: float = (rang - (recus["nombre"] - 1) / 2.0) * ECART
		panneau.appeler(recus["pnj"], cote).set_meta("origine", ORIGINE)
	return _oui("%d × %s devant le héros" % [recus["nombre"], Catalogue.obtenir_pnj(recus["pnj"])["nom"]])


static func _ennemis_retirer(arbre: SceneTree, _recus: Dictionary) -> Dictionary:
	var appeles := arbre.get_nodes_in_group("ennemis").filter(func(e: Node) -> bool:
		return e.get_meta("origine", "") == ORIGINE)
	for ennemi in appeles:
		ennemi.queue_free()
	return _oui("%d ennemi%s retiré%s" % [appeles.size(), "s" if appeles.size() > 1 else "",
		"s" if appeles.size() > 1 else ""], {"retires": appeles.size()})


# --- Les valeurs changées en jouant ----------------------------------------------------

# « vie 2 golem d'os », « x0,5 vitesse squelettes », « normal » : un nombre, puis le mot
# qui dit quoi, et le reste nomme la sorte.
static func _lire_ennemi(mots: PackedStringArray) -> Dictionary:
	var recus := {}
	var reste := []
	for mot in mots:
		var egal := mot.find("=")
		var nombre := mot.to_lower().trim_prefix("x").trim_prefix("×").replace(",", ".")
		if egal > 0:
			recus[mot.left(egal)] = mot.substr(egal + 1)
		elif nombre.is_valid_float() and not recus.has("facteur"):
			recus["facteur"] = nombre
		else:
			reste.append(mot)
	if not reste.is_empty() and not recus.has("quoi"):
		recus["quoi"] = reste.pop_front()
	if not reste.is_empty():
		recus["qui"] = " ".join(reste)
	return recus


static func _ennemi(arbre: SceneTree, recus: Dictionary) -> Dictionary:
	var valeurs := arbre.get_first_node_in_group("valeurs_en_direct")
	if valeurs == null:
		return _non("On ne change pas les ennemis sur cette carte")
	var ciblage := arbre.get_first_node_in_group("ciblage")
	var vise: Node3D = ciblage.cible_actuelle() if ciblage != null else null
	var fait: Dictionary
	if recus["quoi"] == "":
		fait = valeurs.montrer(vise)
	elif Mots.simple(recus["quoi"]) in ["normal", "normaux", "retour", "avant"]:
		fait = valeurs.remettre("une commande")
	else:
		fait = valeurs.changer(recus["quoi"], recus["facteur"], recus["qui"], vise, "une commande")
	return Commandes.reponse(fait["ok"], fait["texte"])


static func _lumiere(arbre: SceneTree, recus: Dictionary) -> Dictionary:
	var valeurs := arbre.get_first_node_in_group("valeurs_en_direct")
	if valeurs == null:
		return _non("On ne change pas la lumière sur cette carte")
	var fait: Dictionary = valeurs.eclairer(recus["facteur"], "une commande")
	return Commandes.reponse(fait["ok"], fait["texte"])


# --- Les réglages --------------------------------------------------------------------

static func _reglage(arbre: SceneTree, recus: Dictionary) -> Dictionary:
	var panneau := _panneau(arbre)
	if panneau == null:
		return _non("Pas de panneau F1 sur cette carte")
	var differences := Catalogue.lister_differences()
	var trouves := differences.filter(func(d: Dictionary) -> bool: return d["cle"] == recus["cle"])
	if trouves.is_empty():
		return _inconnu("Réglage", recus["cle"], differences.map(func(d): return d["cle"]))
	for difference in trouves:
		if Catalogue.est_ecarte(difference["fichier"], difference["cle"]) != recus["essai"]:
			return _oui("Réglage « %s » : rien à changer" % recus["cle"])
	return _oui(panneau.appliquer_difference(recus["essai"], trouves[0]["fichier"], recus["cle"]))


# --- La liste « à tester » --------------------------------------------------------------

# Elle répond déjà sous la forme de Commandes.reponse().
static func _liste(arbre: SceneTree, recus: Dictionary, faire: Callable) -> Dictionary:
	var liste := arbre.get_first_node_in_group("liste_a_tester")
	if liste == null or not liste.has_method("lire"):
		return _non("Pas de liste « à tester » sur cette carte")
	return faire.call(liste, recus)


# --- Les petites fenêtres ----------------------------------------------------------------

static func _fenetre(arbre: SceneTree, recus: Dictionary) -> Dictionary:
	var petites := arbre.get_first_node_in_group("petites_fenetres")
	if petites == null:
		return _non("Pas de petites fenêtres sur cette carte")
	var fait: Dictionary = petites.commander(recus["faire"], recus["suite"])
	return Commandes.reponse(fait["ok"], fait["texte"], {"fenetres": petites.fenetres})


# Déjà dans la clairière : le duel recommence.
static func _garlon(arbre: SceneTree, _recus: Dictionary) -> Dictionary:
	var passage := PassageMonde.de(_corps(arbre))
	if passage.nom != "clairiere":
		return _monde(arbre, {"nom": "clairiere"})
	passage.marquer_essai()
	passage.monde.retenir()
	passage.monde.combat.recommencer()
	return _oui("Le duel recommence")

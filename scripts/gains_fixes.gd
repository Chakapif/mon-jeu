extends RefCounted
## =============================================================================
## gains_fixes.gd — Le butin sans hasard (carte d'essai et grand siège)
## =============================================================================
## Chaque source (un boss, un lieu, une quête, un coffre) donne toujours la même
## chose, tant que CE héros ne l'a pas ramassée : chaque objet est gagné quand il est
## pris, pas quand le boss meurt (un objet laissé sur le corps revient au combat
## suivant). Un nouveau héros, après une mort, peut tout regagner ; le même, jamais
## deux fois. Ce qui est déjà gagné est noté dans Joueur.gains_fixes (sauvegardé avec
## la partie) : « ennemi:garm#0 », un objet ; « ennemi:garm », la source entière.
## Un ennemi ordinaire laisse toujours autant de pièces, une potion toutes les N
## victoires, et son arme blanche tant que le héros n'en a pas.
##
## Réglages : "sans_hasard" de butin.json ({} : éteint, le tirage d'avant).
##   "sources": {"ennemi:garm": {"objets": [{"objet": "collier", "rarete": "epique"}],
##              "pieces": 500}, ...}  — la clé : "ennemi:<id de pnjs.json>",
##              "quete:<id>", "coffre:<nom>", "lieu:<id>".
##              "objet": "arme" : l'arme du style que tient le héros (choix provisoire,
##              en attendant de choisir arme, arc ou magie).
##   "ennemi_ordinaire": {"pieces": n, "potion": id, "potion_toutes_les": n,
##              "arme_blanche": vrai}
##
##     const GainsFixes := preload("res://scripts/gains_fixes.gd")

const Butin := preload("res://scripts/butin.gd")
const ARME := "arme"
## La clé, dans un butin, de ce qu'il note en gagné une fois ramassé (pris()).
const GAIN := "gain"


## Ce que ce héros a gagné, dans [param donnees] (Joueur.vers_dictionnaire()). Rien
## d'écrit tant qu'il n'a rien gagné : la partie reste celle d'avant.
static func ecrire(joueur: Node, donnees: Dictionary) -> void:
	if not joueur.gains_fixes.is_empty() or joueur.victoires_ordinaires > 0:
		donnees["gains_fixes"] = {"sources": joueur.gains_fixes.duplicate(), "victoires": joueur.victoires_ordinaires}


## Relit ce qu'écrit ecrire(). Une partie d'avant, ou un champ abîmé : rien de gagné,
## et rien d'autre ne change.
static func lire(joueur: Node, donnees: Dictionary) -> void:
	var lus = donnees.get("gains_fixes")
	joueur.gains_fixes = []
	joueur.victoires_ordinaires = 0
	if not lus is Dictionary:
		return
	if lus.get("sources") is Array:
		joueur.gains_fixes = lus["sources"].filter(func(source) -> bool: return source is String)
	var victoires = lus.get("victoires")
	joueur.victoires_ordinaires = maxi(int(victoires), 0) if victoires is float or victoires is int else 0


## Vrai sur une carte sans hasard dans le butin.
static func actif() -> bool:
	return not reglages().is_empty()


static func reglages() -> Dictionary:
	return Catalogue.reglages_butin().get("sans_hasard", {})


## Par combien le prix d'achat d'un équipement de cette couleur est multiplié chez les marchands
## (« prix » de « marchand », butin.json) : 1 sans ligne, et partout où le butin n'est pas sans hasard.
static func part_du_prix(rarete: String) -> float:
	return float(reglages().get("marchand", {}).get("prix", {}).get(rarete, 1.0))


## Vrai si [param source] a une ligne dans les réglages.
static func connue(source: String) -> bool:
	return reglages().get("sources", {}).has(source)


## Vrai si ce héros a déjà gagné [param source] : tout ce qu'elle donne est ramassé (ou
## elle est notée d'un bloc, noter()).
static func deja(joueur: Node, source: String, modele := "") -> bool:
	if joueur.gains_fixes.has(source):
		return true
	var ecrite := modele if modele != "" else source
	if modele == "" and not connue(source) and source.get_slice_count(":") == 3:
		ecrite = source.get_slice(":", 0) + ":" + source.get_slice(":", 1)  # « coffre:tour:Nord » : la ligne « coffre:tour »
	if not connue(ecrite):
		return false
	var nombre := _nombre_de_butins(reglages()["sources"][ecrite])
	for i in nombre:
		if not joueur.gains_fixes.has(_cle_du_butin(source, i)):
			return false
	return nombre > 0


## [param butin] (un de ceux de contenu()) vient d'être ramassé : noté comme gagné, lui
## seul. Ce qui reste sur le corps ou dans le coffre se regagne.
static func pris(joueur: Node, butin: Dictionary) -> void:
	var cle := str(butin.get(GAIN, ""))
	if cle == "" or joueur.gains_fixes.has(cle):
		return
	joueur.gains_fixes.append(cle)
	_noter(joueur, "gagné une fois par ce héros, ramassé : %s (%s)" % [cle, decrire([butin])])
	# Tout est pris : la source entière est notée, lisible même sans les réglages (l'accueil).
	var source := cle.get_slice("#", 0)
	if deja(joueur, source) and not joueur.gains_fixes.has(source):
		joueur.gains_fixes.append(source)
		_noter(joueur, "gagné une fois par ce héros : %s, tout est pris" % source)


## Note [param source] comme gagnée par ce héros.
static func noter(joueur: Node, source: String) -> void:
	if not deja(joueur, source):
		joueur.gains_fixes.append(source)
		_noter(joueur, "gagné une fois par ce héros : %s" % source)


## Ce que donne [param source] à [param joueur] (un boss vaincu) : des butins
## {"id", "rarete", "quantite", "cle", "gain"} (la clé est l'objet exact, à ramasser tel
## quel ; les pièces de monnaie n'en ont pas). Rien n'est noté ici : chacun l'est quand il
## est ramassé (pris()). Déjà tout ramassé, ou inconnue : [].
static func gagner(joueur: Node, source: String, modele := "") -> Array:
	var butins := contenu(joueur, source, modele)
	if not butins.is_empty():
		_noter(joueur, "laissé pour ce héros : %s → %s" % [source, decrire(butins)])
	elif connue(modele if modele != "" else source):
		_noter(joueur, "déjà gagné par ce héros : %s, rien de plus" % source)
	return butins


## Ce que donnerait [param source], sans la noter comme gagnée (un coffre fermé). Les
## réglages sont ceux de [param modele] s'il est donné : quatre coffres de tour, une ligne.
static func contenu(joueur: Node, source: String, modele := "") -> Array:
	var ecrite := modele if modele != "" else source
	if not connue(ecrite) or joueur.gains_fixes.has(source):
		return []
	var ligne: Dictionary = reglages()["sources"][ecrite]
	var butins: Array = []
	for ecrit: Dictionary in ligne.get("objets", []):
		butins.append(objet(joueur, str(ecrit["objet"]), str(ecrit.get("rarete", Butin.RARETE_COMMUNE)),
			int(ecrit.get("quantite", 1))))
	if int(ligne.get("pieces", 0)) > 0:
		butins.append(_pieces(int(ligne["pieces"])))
	var restent: Array = []
	for i in butins.size():
		var cle := _cle_du_butin(source, i)
		if not joueur.gains_fixes.has(cle):
			butins[i][GAIN] = cle
			restent.append(butins[i])
	return restent


static func _nombre_de_butins(ligne: Dictionary) -> int:
	return ligne.get("objets", []).size() + (1 if int(ligne.get("pieces", 0)) > 0 else 0)


# « ennemi:garm#0 » : le premier butin de la source, noté quand il est ramassé.
static func _cle_du_butin(source: String, rang: int) -> String:
	return "%s#%d" % [source, rang]


## Ce que laisse l'ennemi [param pnj] (entrée de pnjs.json) : sa source s'il en a une
## (une seule fois par héros, ensuite rien), sinon les gains d'un ennemi ordinaire. Toujours le même résultat pour le même héros au même moment.
static func d_un_ennemi(joueur: Node, pnj: Dictionary) -> Array:
	var source := "ennemi:" + str(pnj.get("id", ""))
	if connue(source):  # déjà gagnée : plus rien, ses pièces de monnaie mises à part (corps_boss.gd)
		return gagner(joueur, source)
	var ordinaire: Dictionary = reglages().get("ennemi_ordinaire", {})
	var butins: Array = []
	if ordinaire.get("arme_blanche", false):
		var sienne := _arme_portee(pnj)
		if sienne != "" and not _a_deja(joueur, sienne):
			butins.append(objet(joueur, sienne, Butin.RARETE_COMMUNE, 1))
	if int(ordinaire.get("pieces", 0)) > 0:
		butins.append(_pieces(int(ordinaire["pieces"])))
	var toutes_les := int(ordinaire.get("potion_toutes_les", 0))
	joueur.victoires_ordinaires += 1
	if toutes_les > 0 and joueur.victoires_ordinaires % toutes_les == 0:
		butins.append({"id": str(ordinaire["potion"]), "rarete": Butin.RARETE_COMMUNE, "quantite": 1,
			"cle": str(ordinaire["potion"])})
	_noter(joueur, "ennemi ordinaire %s, victoire %d : %s" % [pnj.get("id", "?"), joueur.victoires_ordinaires, decrire(butins)])
	return butins


## Le butin d'un objet donné tel quel : au niveau du héros, avec la tendance qui lui sert.
## [param id] "arme" : l'arme du style qu'il tient.
static func objet(joueur: Node, id: String, rarete: String, quantite: int) -> Dictionary:
	if id == ARME:
		id = _arme_du_style(joueur)
	var cle := Butin.au_niveau(joueur, id, rarete)
	return {"id": id, "rarete": rarete, "quantite": quantite, "cle": cle}


## Le montant d'un intervalle [min, max] de pièces, sans hasard : le milieu.
static func milieu(intervalle: Array) -> int:
	return roundi((float(intervalle[0]) + float(intervalle[-1])) / 2.0)


static func _pieces(montant: int) -> Dictionary:
	return {"id": Butin.MONNAIE, "rarete": Butin.RARETE_COMMUNE, "quantite": montant}


# La première arme que l'ennemi tient, d'après ses modèles ("objets_des_modeles").
static func _arme_portee(pnj: Dictionary) -> String:
	var modeles: Dictionary = Catalogue.reglages_butin().get("objets_des_modeles", {})
	for porte in pnj.get("equipement", []):
		var lus = modeles.get(str(porte["modele"]).get_file().get_basename(), [])
		for id in lus if typeof(lus) == TYPE_ARRAY else [lus]:
			if str(Catalogue.obtenir_objet(str(id)).get("emplacement", "")) == ARME:
				return str(id)
	return ""


# Vrai si le héros porte ou range déjà cet objet, de n'importe quelle couleur.
static func _a_deja(joueur: Node, id: String) -> bool:
	if Butin.objet_possede(joueur.personnage.arme_de_combat())["id"] == id:
		return true
	for cle: String in joueur.inventaire.vers_dictionnaire():
		if Butin.objet_possede(cle)["id"] == id:
			return true
	return false


# L'arme de la même façon de se battre que celle qu'il tient (mêlée, tir, magie) : la
# même, sinon l'épée.
static func _arme_du_style(joueur: Node) -> String:
	var tenue: String = joueur.personnage.arme_de_combat()
	return Butin.objet_possede(tenue)["id"] if tenue != "" else "epee"


## « collier:epique:42 ×1, 300 pièces » : ce que contient [param butins], pour le journal.
static func decrire(butins: Array) -> String:
	if butins.is_empty():
		return "rien"
	return ", ".join(butins.map(func(b: Dictionary) -> String:
		return "%d pièces" % b["quantite"] if b["id"] == Butin.MONNAIE else "%s ×%d" % [b.get("cle", b["id"]), b["quantite"]]))


# Une ligne au journal du jeu (catégorie « butin »).
static func _noter(joueur: Node, texte: String) -> void:
	var debug := joueur.get_node_or_null("/root/Debug")
	if debug != null:
		debug.noter("butin", "sans hasard, " + texte)


# --- Le marchand, sans hasard ---

## Le stock du [param marchand] (marchand.gd), refait sans tirage :
## chaque ligne « toujours » de marchand.json, en la quantité du milieu ;
## l'équipement, dans chaque couleur ouverte par sa réputation (couleurs_en_vente() : le vert
## reste en vente quand le bleu s'ouvre, le bleu quand le violet s'ouvre), avec la qualité
## juste en dessous pour ce qui se vend en deux qualités ; sa tendance : celle utile à
## l'arme tenue ; les outils, de la qualité la plus probable de leur palier ; jamais de
## légendaire.
static func stock_du_marchand(marchand: RefCounted, quetes: GestionnaireQuetes, arme: String) -> Dictionary:
	const Caracteristiques := preload("res://scripts/caracteristiques.gd")
	var reputation := quetes.reputation()
	var stock := outils_du_marchand(reputation)
	var couleurs := couleurs_du_marchand(reputation)
	var en_vente := couleurs_en_vente(reputation)
	for article: Dictionary in _articles_du_marchand():
		var id := str(article["objet"])
		var deja := {}  # une couleur donnée par deux chemins (deux qualités) ne compte qu'une fois
		for rarete: String in en_vente.get(id, [Butin.RARETE_COMMUNE]):
			var tire := {"id": id, "rarete": rarete, "quantite": milieu(article.get("quantite", [1, 1]))}
			for vendu: Dictionary in marchand._qualites(tire, {tire["rarete"]: 1}):
				var cle := Butin.cle(vendu["id"], vendu["rarete"])
				if Caracteristiques.actif() and Butin.a_un_niveau(cle):
					var utile := Caracteristiques.de_l_arme(cle if Catalogue.obtenir_objet(cle)["emplacement"] == "arme" else arme)
					cle = Butin.cle(vendu["id"], vendu["rarete"], 1, utile)
				if not deja.has(cle):
					deja[cle] = true
					stock[cle] = int(stock.get(cle, 0)) + int(vendu["quantite"])
	var arbre := Engine.get_main_loop() as SceneTree
	var debug: Node = arbre.root.get_node_or_null("Debug") if arbre != null else null
	if debug != null:
		var du_palier := couleur_du_marchand(reputation)
		var atteintes: Array = []
		for palier: Dictionary in paliers_du_marchand():
			if reputation >= int(palier["reputation"]) and str(palier["rarete"]) not in atteintes:
				atteintes.append(str(palier["rarete"]))
		var moins_belles := {}
		for id: String in couleurs:
			if couleurs[id] != du_palier:
				moins_belles[str(Catalogue.obtenir_objet(id)["emplacement"])] = couleurs[id]
		var prix: Dictionary = reglages().get("marchand", {}).get("prix", {})
		debug.noter("butin", "sans hasard, marchand : stock refait, réputation %d, équipement %s%s%s, %d article(s) : %s"
			% [reputation, " + ".join(atteintes) if not atteintes.is_empty() else du_palier, "" if moins_belles.is_empty() else " (ce qui se gagne reste en dessous : %s)" % ", ".join(
				moins_belles.keys().map(func(ou: String) -> String: return "%s %s" % [ou, moins_belles[ou]])),
			"" if prix.is_empty() else ", prix : %s" % ", ".join(prix.keys().map(func(rarete: String) -> String: return "%s ×%s" % [rarete, prix[rarete]])),
			stock.size(), ", ".join(stock.keys().map(func(cle: String) -> String: return "%s ×%d" % [cle, stock[cle]]))])
	return stock


# Les lignes « toujours » de marchand.json, une par objet de cette carte.
static func _articles_du_marchand() -> Array:
	var articles: Array = []
	for ligne: Dictionary in Catalogue.reglages_marchand().get("stock", []):
		if ligne.get("toujours", false):
			articles.append_array((Butin.lignes(ligne["liste"]) if ligne.has("liste") else [ligne]).filter(Butin._existe))
	return articles


## La couleur de l'équipement en vente à cette [param reputation] : celle du dernier palier
## atteint (« marchand »/« paliers » : [{"reputation": n, "rarete": r}]).
static func couleur_du_marchand(reputation: int) -> String:
	var rarete := Butin.RARETE_COMMUNE
	for palier: Dictionary in paliers_du_marchand():
		if reputation >= int(palier["reputation"]):
			rarete = str(palier["rarete"])
	return rarete


## Les paliers des données, sans ce qui ne se vend jamais : le légendaire, même écrit là,
## et une rareté inconnue ou à part.
static func paliers_du_marchand() -> Array:
	var rangs := _rangs_des_raretes()
	return reglages().get("marchand", {}).get("paliers", []).filter(func(palier: Dictionary) -> bool:
		var rang := rangs.find(str(palier.get("rarete", "")))
		return palier.has("reputation") and rang >= 0 and rang < rangs.find(Butin.LEGENDAIRE))


## Toutes les couleurs en vente de chaque pièce d'équipement à cette [param reputation] :
## {id: [raretés]}, de la moins belle à la plus belle. Chaque palier atteint ajoute la sienne,
## aucun ne retire celles d'avant : monter en réputation ne rend jamais l'étal moins utile. Aux
## emplacements qui se gagnent, rien au-dessus de couleurs_du_marchand().
static func couleurs_en_vente(reputation: int) -> Dictionary:
	var rangs := _rangs_des_raretes()
	var plus_belles := couleurs_du_marchand(reputation)
	var en_vente := {}
	for id: String in plus_belles:
		var plafond := rangs.find(plus_belles[id])
		var siennes: Array = []
		for palier: Dictionary in paliers_du_marchand():
			var rang := mini(rangs.find(str(palier["rarete"])), plafond)
			if reputation >= int(palier["reputation"]) and rang not in siennes:
				siennes.append(rang)
		siennes.sort()
		en_vente[id] = siennes.map(func(rang: int) -> String: return rangs[rang]) if not siennes.is_empty() else [plus_belles[id]]
	return en_vente


## La plus belle couleur de chaque pièce d'équipement en vente à cette [param reputation] : {id: rareté}.
## Celle du palier, sauf aux emplacements qui se gagnent (emplacements_gagnes()) : là, la
## couleur juste en dessous de la pièce du boss, pour que la sienne reste la meilleure.
static func couleurs_du_marchand(reputation: int) -> Dictionary:
	var rangs := _rangs_des_raretes()
	var du_palier := rangs.find(couleur_du_marchand(reputation))
	var gagnes := emplacements_gagnes()
	var couleurs := {}
	for article: Dictionary in _articles_du_marchand():
		var id := str(article["objet"])
		if not Butin.a_un_niveau(id):
			continue
		var ou := str(Catalogue.obtenir_objet(id)["emplacement"])
		couleurs[id] = rangs[maxi(mini(du_palier, int(gagnes.get(ou, rangs.size())) - 1), 0)]
	return couleurs


## Les emplacements où une source fixe (un boss, un coffre, une quête de l'histoire) donne une
## des couleurs de « marchand »/« se_gagne » : {emplacement: le rang de la moins belle}. Aucun
## marchand n'y vend cette couleur.
static func emplacements_gagnes() -> Dictionary:
	const Recit := preload("res://scripts/histoire/recit.gd")
	var belles: Array = reglages().get("marchand", {}).get("se_gagne", [])
	var gagnes := {}
	if belles.is_empty():
		return gagnes
	var rangs := _rangs_des_raretes()
	var noter := func(ou: String, rarete: String) -> void:
		if ou != "" and rarete in belles:
			gagnes[ou] = mini(int(gagnes.get(ou, rangs.size())), rangs.find(rarete))
	for ligne: Dictionary in reglages().get("sources", {}).values():
		for ecrit: Dictionary in ligne.get("objets", []):
			var id := str(ecrit["objet"])
			noter.call(ARME if id == ARME else str(Catalogue.obtenir_objet(id).get("emplacement", "")), str(ecrit.get("rarete", "")))
	if Catalogue.systeme_actif("histoire"):
		for fiche: Dictionary in Recit.quetes():
			var dons: Variant = fiche.get("donne", {})
			for don: Variant in (dons if dons is Array else [dons]):
				if don is Dictionary:
					var ou := str(don.get("emplacement", Catalogue.obtenir_objet(str(don.get("objet", ""))).get("emplacement", "")))
					noter.call(ou, str(don.get("rarete", "")))
	return gagnes


static func _rangs_des_raretes() -> Array:
	return Catalogue.lister_raretes().map(func(r: Dictionary) -> String: return r["id"])


# Chaque outil de la carte, une fois, de la qualité la plus probable du palier de
# réputation (la première en cas d'égalité) ; la première qualité ne se vend pas.
static func outils_du_marchand(reputation: int) -> Dictionary:
	const Outils := preload("res://scripts/outils.gd")
	var articles := {}
	var paliers: Array = Catalogue.reglages_outils().get("marchand_par_reputation", [])
	if paliers.is_empty():
		return articles
	var parts: Dictionary = paliers[clampi(reputation, 0, paliers.size() - 1)]
	var qualite := ""
	for q: String in parts:
		if qualite == "" or float(parts[q]) > float(parts[qualite]):
			qualite = q
	for id: String in Outils._sur_cette_carte():
		var cle := Outils.cle(id, qualite)
		if Outils.rang(cle) > 0:
			articles[cle] = 1
	return articles


# --- Le coffre de l'aube (grand siège) ---

const SOURCE_AUBE := "coffre:aube"


## Ce que propose le coffre de l'aube, sans hasard : la pièce de « coffre:aube », au niveau
## du héros, en une version par style d'arme (arme, arc, magie : force, agilité,
## intelligence) ; il en garde une. Une fois par héros : déjà gagnée, rien.
static func choix_de_l_aube(joueur: Node) -> Array[String]:
	const Caracteristiques := preload("res://scripts/caracteristiques.gd")
	var choix: Array[String] = []
	for trouve: Dictionary in contenu(joueur, SOURCE_AUBE):
		if not trouve.has("cle"):
			continue
		var piece := Butin.objet_possede(trouve["cle"])
		if not Caracteristiques.actif() or not Butin.a_un_niveau(trouve["cle"]):
			choix.append(trouve["cle"])
			continue
		for tendance: String in versions():
			var cle := Butin.cle(piece["id"], piece["rarete"], int(piece.get("niveau", 1)), tendance)
			if cle not in choix:
				choix.append(cle)
	if choix.is_empty():
		_noter(joueur, "coffre de l'aube : déjà gagné par ce héros, il ne propose rien" if deja(joueur, SOURCE_AUBE)
			else "coffre de l'aube : rien dans les réglages")
	else:
		_noter(joueur, "coffre de l'aube : il propose %s, un seul à prendre" % ", ".join(choix))
	return choix


## Les versions d'une pièce, une par style d'arme : les caractéristiques des armes
## (caracteristiques.json, « armes »), dans leur ordre, sans doublon.
static func versions() -> Array[String]:
	const Caracteristiques := preload("res://scripts/caracteristiques.gd")
	var vues: Array[String] = []
	for arme: String in Caracteristiques.reglage("armes"):
		var tendance := str(Caracteristiques.reglage("armes")[arme])
		if tendance not in vues:
			vues.append(tendance)
	return vues

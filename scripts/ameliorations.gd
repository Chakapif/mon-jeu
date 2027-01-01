class_name Ameliorations
extends Node
## =============================================================================
## ameliorations.gd — Les cartes gagnées pendant la partie (#47, #68, #239)
## =============================================================================
## Enfant de l'autoload "Joueur" : sauvegardé et remis à zéro avec la partie. Ce
## qu'une carte change est dans bdd/data/ameliorations.json ("agit_sur" : les noms
## sont dans styles.gd). L'écran est dans ecran_choix.gd.
##
## Une carte a une couleur, comme l'équipement : la même, en plus fort. Une prise se
## note "vie:rare". Les prises d'une carte s'additionnent jusqu'à sa « limite » ;
## pleine, elle ne sort plus.
##
## Une carte de classe améliore un ou plusieurs sorts (« sorts ») et DORT tant que
## l'arme et la tenue portées n'en donnent aucun. Elle n'est pas perdue : elle se
## réveille quand on y revient. « style » dit seulement sa classe.
##
## Tant qu'il n'a que l'arme de départ, puis au premier choix, plus de cartes sont pour
## le personnage (« cartes_personnage_... » dans reglages.json).
##
## Un choix se gagne tous les "niveaux_par_choix" niveaux (reglages.json), ou s'offre
## (offrir_choix). Il garde la vague où il est gagné : c'est elle qui fait ses chances
## de couleur (styles.json, « cartes »). Système « ameliorations ».

## Émis quand une carte est prise, qu'un choix devient dû, ou au chargement.
signal change
## Émis quand un choix est offert hors des niveaux : celui-là s'ouvre tout de suite.
signal cadeau

const Butin := preload("res://scripts/butin.gd")
const EffetsPersonnage := preload("res://scripts/effets_personnage.gd")
const COULEURS := ["commun", "peu_commun", "rare", "epique", "legendaire"]
## Les couleurs d'une carte endormie : assez belles pour donner envie de changer.
const BELLES := ["rare", "epique", "legendaire"]
const PROPRE_CHANCE := "orange"  # « chance » d'une carte : celle d'une orange
const ANCIENS_NIVEAUX_PAR_CHOIX := 5  # règle des parties d'avant les couleurs
## Ce qu'écrit une partie sur une carte sans ce système : comme avant les couleurs.
const SANS_CARTES := {"acquises": {}, "paliers_choisis": 0, "offerts": 0, "tirage": []}

## Les tests en fixent la graine.
var hasard := RandomNumberGenerator.new()

var _joueur: Node
var _des := RandomNumberGenerator.new()  # ceux du tirage : même graine, mêmes cartes
var _prises: Array[String] = []   # "vie:rare", dans l'ordre
var _usees := {}                  # identifiant -> combien de fois elle a déjà servi
## Les choix gagnés, le prochain d'abord : {"vague", "relances", "graine", "tirage": ["vie:rare"]}.
var _en_attente: Array[Dictionary] = []

## Comptés une fois à chaque changement, car le combat les demande sans arrêt :
var _totaux := {}      # identifiant -> total() de chaque carte possédée
var _par_effet := {}   # « agit_sur » -> ses cartes possédées


func _init(joueur: Node) -> void:
	name = "Ameliorations"
	_joueur = joueur
	hasard.randomize()
	joueur.personnage.niveau_monte.connect(_sur_niveau_monte)


func _annoncer() -> void:
	_totaux.clear()
	_par_effet.clear()
	for id in acquises():
		_totaux[id] = _compter(id)
		var definition := Catalogue.obtenir_amelioration(id)
		_par_effet.get_or_add(definition["agit_sur"], []).append(definition)
	change.emit()


# --- Ce que valent les cartes ----------------------------------------------------

## [param base] modifiée par toutes les cartes éveillées.
func valeur(nom: String, base: float) -> float:
	var resultat := base
	for definition: Dictionary in _par_effet.get(nom, []):
		if eveillee(definition):
			var quantite := total(definition["id"])
			resultat = resultat + quantite if ajoute(definition) else resultat * (1.0 + quantite)
	return resultat


## Vrai pour une carte qui ajoute, faux pour une carte qui multiplie.
static func ajoute(definition: Dictionary) -> bool:
	return definition["ajoute"] != 0.0


## Toutes les prises de [param id] réunies : 0.48 pour +48 %, -0.2 pour -20 %, ou ce
## qu'elles ajoutent. Jamais plus que sa limite.
func total(id: String) -> float:
	return _totaux.get(id, 0.0)


func _compter(id: String) -> float:
	var definition := Catalogue.obtenir_amelioration(id)
	var somme := 0.0
	for couleur in couleurs_de(id):
		somme += _apport(a_la_rarete(definition, couleur))
	var limite := limite_de(definition)
	return somme if limite == 0.0 else signf(limite) * minf(absf(somme), absf(limite))


## Le plus que peut donner cette carte, comme total() ; 0 : pas de limite.
static func limite_de(definition: Dictionary) -> float:
	if definition["limite"] == 0.0:
		return 0.0
	return definition["limite"] if ajoute(definition) else definition["limite"] - 1.0


static func _apport(definition: Dictionary) -> float:
	return definition["ajoute"] if ajoute(definition) else definition["multiplie"] - 1.0


## La carte telle qu'elle est à cette couleur, qui y est notée ("rarete").
static func a_la_rarete(definition: Dictionary, rarete: String) -> Dictionary:
	var carte := definition.duplicate()
	carte["rarete"] = rarete
	if not definition["valeurs"].is_empty():
		carte["ajoute"] = float(definition["valeurs"][COULEURS.find(rarete)])
	elif definition["rarete_fixe"] == "" and not ajoute(definition):
		var facteur := float(Catalogue.obtenir_rarete(rarete)["multiplicateur"])
		carte["multiplie"] = 1.0 + roundf((definition["multiplie"] - 1.0) * facteur * 100.0) / 100.0
	return carte


## Vrai si la carte va avec la tenue et l'arme portées en ce moment.
func eveillee(definition: Dictionary) -> bool:
	var equipement: Equipement = _joueur.personnage.equipement
	return definition["sorts"].is_empty() \
		or definition["sorts"].any(func(id: String) -> bool: return Styles.donne(equipement, id))


# --- Ce que le joueur possède ----------------------------------------------------

## Combien de fois [param id] a été prise.
func nombre(id: String) -> int:
	return couleurs_de(id).size()


## Les couleurs de ses prises de [param id], dans l'ordre.
func couleurs_de(id: String) -> Array:
	return _prises.filter(func(prise: String) -> bool: return prise.get_slice(":", 0) == id).map(
		func(prise: String) -> String: return prise.get_slice(":", 1))


## Toutes ses prises, dans l'ordre : ["vie:rare", "vitesse:commun"].
func prises() -> Array:
	return _prises.duplicate()


## Les cartes qu'il possède, une fois chacune, dans l'ordre où il les a prises.
func acquises() -> Array:
	var ids := []
	for prise in _prises:
		var id := prise.get_slice(":", 0)
		if not id in ids and not Catalogue.obtenir_amelioration(id).is_empty():
			ids.append(id)
	return ids


## Vrai quand la prendre encore ne changerait plus rien.
func est_pleine(definition: Dictionary) -> bool:
	var id: String = definition["id"]
	if definition["maximum"] > 0 and nombre(id) >= definition["maximum"]:
		return true
	if definition["par_partie"] > 0 and nombre(id) + int(_usees.get(id, 0)) >= definition["par_partie"]:
		return true
	var limite := absf(limite_de(definition))
	return limite > 0.0 and absf(total(id)) >= limite - 0.0001


## Ajoute une carte sans consommer de choix. Faux si elle est pleine ou inconnue.
func donner(id: String, rarete := Butin.RARETE_COMMUNE) -> bool:
	var definition := Catalogue.obtenir_amelioration(id)
	if definition.is_empty() or est_pleine(definition):
		return false
	_prises.append("%s:%s" % [id, rarete])
	_annoncer()
	return true


## Retire une prise de [param id] : elle a servi. Faux s'il n'en a pas.
func user(id: String) -> bool:
	for i in _prises.size():
		if _prises[i].get_slice(":", 0) == id:
			_prises.remove_at(i)
			_usees[id] = int(_usees.get(id, 0)) + 1
			_annoncer()
			return true
	return false


# --- Les choix en attente --------------------------------------------------------

func _sur_niveau_monte(niveau: int) -> void:
	if not Catalogue.systeme_actif("ameliorations"):
		return
	# Un coup encore en vol peut faire monter de niveau après la mort.
	if niveau % _niveaux_par_choix() == 0 and _joueur.personnage.est_vivant():
		_en_attente.append(_nouveau_choix())
		_annoncer()


## Un choix en plus, hors niveaux (Luthien). Il passe devant les autres.
func offrir_choix() -> void:
	_en_attente.push_front(_nouveau_choix())
	_annoncer()
	cadeau.emit()


func _nouveau_choix(vague := 0) -> Dictionary:
	return {"vague": vague if vague > 0 else _vague_du_moment(), "relances": 0,
		"graine": _nouvelle_graine(), "tirage": []}


func _nouvelle_graine() -> int:
	return maxi(hasard.randi(), 1)


func _vague_du_moment() -> int:
	return maxi(_joueur.assaut.vague_pour_la_chance(), 1)


## Combien de choix le joueur doit encore faire. Aucun s'il a tout au plus haut.
func choix_dus() -> int:
	if not Catalogue.systeme_actif("ameliorations") or possibles().is_empty():
		return 0
	return _en_attente.size()


## La vague où chaque choix en attente a été gagné, le prochain d'abord.
func vagues_en_attente() -> Array:
	return _en_attente.map(func(choix: Dictionary) -> int: return choix["vague"])


## Les cartes du prochain choix : les mêmes tant qu'on n'a rien pris. Elles suivent ce
## qu'on porte s'il n'y en a plus une de classe qui marche, s'il en faut plus ou moins
## pour le personnage, ou si l'une d'elles n'existe plus ou vient de se remplir.
## Reprendre l'arme d'avant redonne les cartes d'avant.
func tirage_en_cours(combien: int) -> Array:
	if choix_dus() == 0:
		return []
	var choix := _en_attente[0]
	var cartes := _lire_le_tirage(choix["tirage"])
	var neuf := tirer(combien, choix["vague"], [], choix["graine"])
	if cartes.is_empty() or cartes.size() < choix["tirage"].size() or _forme(cartes) != _forme(neuf):
		cartes = neuf
		choix["tirage"] = _ecrire_le_tirage(cartes)
	return cartes


# Combien de cartes sont pour le personnage, et si l'une de celles de classe marche.
func _forme(cartes: Array) -> Array:
	return [cartes.filter(_est_du_personnage).size(),
		cartes.any(func(a: Dictionary) -> bool: return not _est_du_personnage(a) and not a["endormie"])]


func _est_du_personnage(carte: Dictionary) -> bool:
	return carte["style"] == ""


func _ecrire_le_tirage(cartes: Array) -> Array:
	return cartes.map(func(a: Dictionary) -> String: return "%s:%s" % [a["id"], a["rarete"]])


func _lire_le_tirage(notes: Array) -> Array:
	var cartes := []
	for note: String in notes:
		var definition := Catalogue.obtenir_amelioration(note.get_slice(":", 0))
		if not definition.is_empty() and not est_pleine(definition):
			cartes.append(_carte(definition, _couleur_lue(note.get_slice(":", 1))))
	return cartes


## Prend [param id] et décompte le prochain choix. Faux si c'est impossible.
func choisir(id: String, rarete := Butin.RARETE_COMMUNE) -> bool:
	if choix_dus() == 0 or not donner(id, rarete):
		return false
	_en_attente.pop_front()
	_annoncer()
	return true


## Ce que coûtent trois autres cartes, en cuivre : doublé à chaque fois, et au plus bas
## pour le choix suivant.
func prix_relance() -> int:
	var relances: int = 0 if _en_attente.is_empty() else _en_attente[0]["relances"]
	return int(Styles.reglages()["cartes"]["prix_relance_cuivre"]) << mini(relances, 20)


## Paie, et tire trois autres cartes. Faux, sans rien changer, si la bourse ne suffit pas.
func relancer(combien := 3) -> bool:
	if choix_dus() == 0:
		return false
	var prix := prix_relance()
	var avant := tirage_en_cours(combien).map(func(a: Dictionary) -> String: return a["id"])
	if not _joueur.inventaire.payer(prix):
		return false
	var choix := _en_attente[0]
	choix["relances"] += 1
	choix["graine"] = _nouvelle_graine()
	choix["tirage"] = _ecrire_le_tirage(tirer(combien, choix["vague"], avant, choix["graine"]))
	get_node("/root/Debug").noter("cartes", "relance pour %s : %s" % [Butin.texte_monnaie(prix), choix["tirage"]])
	_annoncer()
	return true


## Oublie tout (la mort).
func reinitialiser() -> void:
	charger_dictionnaire({})


## Oublie les choix en attente, pas les cartes (la commande /niveau).
func oublier_les_choix() -> void:
	_en_attente.clear()
	_annoncer()


func _niveaux_par_choix() -> int:
	return maxi(int(Catalogue.reglage("niveaux_par_choix")), 1)


# --- Le tirage -------------------------------------------------------------------

## Celles qu'on peut encore proposer, éveillées ou non. Celles qui ne se proposent
## qu'éveillées restent pourtant dans un choix déjà tiré : le perdre ferait perdre les autres.
func possibles() -> Array:
	return Catalogue.lister_ameliorations().filter(func(a: Dictionary) -> bool:
		return (a["systeme"] == "" or Catalogue.systeme_actif(a["systeme"])) and not est_pleine(a) \
			and (not a["seulement_eveillee"] or eveillee(a)) and not (a["agit_sur"] == "armure" and Styles.armure_au_plus_haut(_joueur)))


## Les chances de chaque couleur à cette vague, en pour cent : {"commun": 25, ...}.
## La carte « Chanceux » y est comptée.
func chances(vague: int) -> Dictionary:
	return Butin.avec_de_la_chance(chances_brutes(vague))


static func chances_brutes(vague: int) -> Dictionary:
	var lignes: Array = Styles.reglages()["cartes"]["par_vague"]
	var ligne: Array = lignes[clampi(vague, 1, lignes.size()) - 1]
	var lues := {}
	for i in COULEURS.size():
		lues[COULEURS[i]] = float(ligne[i])
	return lues


## [param combien] cartes différentes, à leur couleur ("rarete", "endormie"). La première
## de classe marche toujours avec ce qu'on porte ; la seconde vient d'ailleurs, et elle
## est belle. [param sauf] : des identifiants à éviter tant qu'il y a autre chose. La même
## [param graine] redonne les mêmes cartes tant qu'on porte la même chose.
func tirer(combien: int, vague := 1, sauf: Array = [], graine := hasard.randi()) -> Array:
	_des.seed = graine
	var voulues := _cartes_du_personnage(combien)
	var restent := possibles()
	var a_part := restent.filter(func(a: Dictionary) -> bool:
		return a["chance"] != null and _des.randf() < _sa_chance(a, vague))
	restent = restent.filter(func(a: Dictionary) -> bool: return a["chance"] == null)
	var perso := restent.filter(_est_du_personnage)
	var de_classe := restent.filter(func(a: Dictionary) -> bool: return not _est_du_personnage(a))
	var eveillees := de_classe.filter(eveillee)
	var endormies := de_classe.filter(func(a: Dictionary) -> bool: return not eveillee(a))
	var tirage: Array = []
	for i in voulues:
		_piocher(tirage, perso, vague, sauf)
	if voulues < combien:
		_piocher_une_classe(tirage, eveillees, vague, sauf)
	for i in combien - voulues - 1:
		_piocher(tirage, endormies, vague, sauf, true)
	# Une pile vide : les autres complètent, les endormies en dernier.
	for pile: Array in [perso + eveillees, endormies]:
		while tirage.size() < combien and _piocher(tirage, pile, vague, sauf, pile == endormies):
			pass
	for carte: Dictionary in a_part:
		_glisser(tirage, carte, vague)
	return tirage


# Combien de cartes du choix sont pour le personnage : au moins une.
func _cartes_du_personnage(combien: int) -> int:
	var voulues := 2 if _des.randf() < float(Styles.reglages()["cartes"]["part_deux_personnage"]) else 1
	if not _a_une_vraie_arme():
		voulues = int(Catalogue.reglage("cartes_personnage_arme_de_depart"))
	elif _prises.is_empty():
		voulues = int(Catalogue.reglage("cartes_personnage_premier_choix"))
	return clampi(voulues, 1, combien)


# Ni l'arme de départ, ni un outil, ni les mains nues.
func _a_une_vraie_arme() -> bool:
	var arme: String = _joueur.personnage.equipement.obtenir("arme")
	return Styles.sans_rarete(arme) != Styles.reglages()["arme_de_depart"] \
		and int(Catalogue.obtenir_objet(arme).get("degats", 0)) > 0


# Une carte de la pile, selon son poids. Faux s'il n'en reste pas.
func _piocher(tirage: Array, pile: Array, vague: int, sauf: Array, belle := false) -> bool:
	var libres := pile.filter(func(a: Dictionary) -> bool:
		return not tirage.any(func(deja: Dictionary) -> bool: return deja["id"] == a["id"]))
	var neuves := libres.filter(func(a: Dictionary) -> bool: return not a["id"] in sauf)
	if not neuves.is_empty():
		libres = neuves
	if libres.is_empty():
		return false
	var reste: float = _des.randf() * libres.reduce(func(somme: float, a: Dictionary) -> float: return somme + a["poids"], 0.0)
	var choisie: Dictionary = libres.back()
	for a: Dictionary in libres:
		reste -= a["poids"]
		if reste < 0.0:
			choisie = a
			break
	tirage.append(_carte(choisie, _tirer_la_couleur(choisie, vague, belle)))
	return true


# La classe d'abord, à égalité entre celles qui ont une carte ; jamais deux fois la même.
func _piocher_une_classe(tirage: Array, pile: Array, vague: int, sauf: Array) -> void:
	var classes := []
	for a: Dictionary in pile:
		if not a["style"] in classes and not tirage.any(func(deja: Dictionary) -> bool: return deja["style"] == a["style"]):
			classes.append(a["style"])
	if classes.is_empty():
		return
	var classe: String = classes[_des.randi_range(0, classes.size() - 1)]
	_piocher(tirage, pile.filter(func(a: Dictionary) -> bool: return a["style"] == classe), vague, sauf)


# Une carte qui a sa propre chance prend la place d'une carte de personnage. Avec un set
# complet, elle ne sert à rien : elle ne prend que celle d'une carte endormie.
func _glisser(tirage: Array, carte: Dictionary, vague: int) -> void:
	var au_set := Styles.set_complet(_joueur)
	for i in range(tirage.size() - 1, -1, -1):
		if tirage[i]["endormie"] if au_set else tirage[i]["style"] == "":
			tirage[i] = _carte(carte, _tirer_la_couleur(carte, vague))
			return


func _sa_chance(carte: Dictionary, vague: int) -> float:
	return chances(vague)["legendaire"] / 100.0 if str(carte["chance"]) == PROPRE_CHANCE else float(carte["chance"])


func _tirer_la_couleur(definition: Dictionary, vague: int, belle := false) -> String:
	if definition["rarete_fixe"] != "":
		return definition["rarete_fixe"]
	var parts := chances(vague)
	if belle:
		for couleur: String in COULEURS:
			if not couleur in BELLES:
				parts.erase(couleur)
	return Butin.tirer_rarete(_des, parts)


func _carte(definition: Dictionary, rarete: String) -> Dictionary:
	var carte := a_la_rarete(definition, rarete)
	carte["endormie"] = not eveillee(definition)
	return carte


# --- Textes --------------------------------------------------------------------

## L'effet d'une prise, chiffré d'après les données : « +25 % de vitesse ».
static func texte_effet(definition: Dictionary) -> String:
	return _chiffrer(definition, _apport(definition))


## La même phrase, pour toutes les prises réunies.
func texte_total(id: String) -> String:
	var definition := Catalogue.obtenir_amelioration(id)
	return _chiffrer(definition, _pour_lui(definition, total(id)))


static func _chiffrer(definition: Dictionary, quantite: float) -> String:
	var chiffre := absf(quantite)
	if not ajoute(definition) or chiffre < 1.0:  # 0,15 s'écrit 15 %
		chiffre *= 100.0
	return definition["effet"].replace("{n}", Styles.nombre(chiffre)) \
		.replace("{max}", Styles.nombre(Styles.reglages()["quatre_coups"]["soin_max_par_lancer"] * 100.0))


## À qui sert la carte : « Personnage », ou le nom de sa classe.
static func texte_sorte(definition: Dictionary) -> String:
	return "Personnage" if definition["style"] == "" else str(Styles.reglages()["noms"][definition["style"]])


static func couleur_de_la_sorte(definition: Dictionary) -> Color:
	return Color(Styles.reglages()["cartes"]["couleurs_des_sortes"][definition["style"]])


## L'effet d'une prise pour ce héros, avec les vrais chiffres du moment quand un pour
## cent seul ne dirait rien : les épines, la chance.
func texte_effet_pour_lui(carte: Dictionary) -> String:
	match carte["agit_sur"]:
		"epines":
			return _chiffrer(carte, _pour_lui(carte, _apport(carte)))
		"chance":
			var objets := {}
			for rarete in Catalogue.lister_raretes():
				objets[rarete["id"]] = float(rarete["chance"])
			var maintenant := 1.0 + total(carte["id"])
			var ensuite := minf(maintenant + _apport(carte), 1.0 + limite_de(carte))
			var des_cartes := chances_brutes(_vague_du_moment())
			return "Bleu ou mieux : %d %% des objets au lieu de %d, %d %% des cartes au lieu de %d" % [
				_part_belle(objets, ensuite), _part_belle(objets, maintenant), _part_belle(des_cartes, ensuite), _part_belle(des_cartes, maintenant)]
	return texte_effet(carte)


static func _part_belle(parts: Dictionary, chance: float) -> int:
	var belles := 0.0
	var autres := 0.0
	for couleur: String in parts:
		if couleur in BELLES:
			belles += parts[couleur] * chance
		else:
			autres += parts[couleur]
	return roundi(belles * 100.0 / (belles + autres))


## Où en est cette carte pour ce héros : endormie, pas encore apprise, déjà prise...
## "" s'il n'y a rien à dire.
func texte_etat(carte: Dictionary) -> String:
	if not eveillee(carte):
		return "Endormie. Se réveille avec : " + texte_style(carte)
	var niveau := _niveau_pour_servir(carte)
	if niveau > _joueur.personnage.obtenir_niveau():
		return "Arrive au niveau %d" % niveau
	if carte["agit_sur"] == "armure":
		return "Tu arrêtes %d %% des coups. Avec elle : %d %%" % [
			roundi(Styles.coups_arretes(_joueur) * 100.0), roundi(Styles.coups_arretes(_joueur, _apport(carte)) * 100.0)]
	if nombre(carte["id"]) == 0 or carte["limite"] == 0.0:
		return ""
	return "Tu as déjà %s sur %s" % [_ecrire(carte, _pour_lui(carte, total(carte["id"]))), _ecrire(carte, _pour_lui(carte, limite_de(carte)))]


# Les épines piquent selon son niveau et son arme : on écrit ce qu'elles retirent vraiment.
func _pour_lui(carte: Dictionary, quantite: float) -> float:
	return EffetsPersonnage.epines(_joueur, quantite) if carte["agit_sur"] == "epines" else quantite


# Le niveau du premier de ses sorts que l'arme ou la tenue portées donnent.
func _niveau_pour_servir(carte: Dictionary) -> int:
	var equipement: Equipement = _joueur.personnage.equipement
	var niveaux: Array = carte["sorts"].filter(func(id: String) -> bool: return Styles.donne(equipement, id)).map(Styles.niveau_du_sort)
	return 0 if niveaux.is_empty() else niveaux.min()


# « 24 % », ou « 240 » pour ce qui s'ajoute.
static func _ecrire(definition: Dictionary, quantite: float) -> String:
	if ajoute(definition) and absf(limite_de(definition)) >= 1.0:
		return Styles.nombre(absf(quantite))
	return Styles.nombre(absf(quantite) * 100.0) + " %"


## Le résumé d'une carte possédée, pour son info-bulle.
func resume(id: String) -> String:
	var definition := Catalogue.obtenir_amelioration(id)
	var lignes := PackedStringArray([definition["nom"], texte_total(id)])
	if definition["limite"] != 0.0:
		lignes.append("Au plus haut" if est_pleine(definition) else "%s au plus" % _ecrire(definition, _pour_lui(definition, limite_de(definition))))
	var parts := PackedStringArray()
	for couleur: String in COULEURS:
		var combien := couleurs_de(id).count(couleur)
		if combien > 0:
			parts.append("%d %s" % [combien, str(Catalogue.obtenir_rarete(couleur)["nom"]).to_lower()])
	lignes.append(", ".join(parts))
	if not eveillee(definition):
		lignes.append("Endormie. Se réveille avec : " + texte_style(definition))
	return "\n".join(lignes)


## Avec quoi la carte sert : « Cuirasse », « Arc, arbalète »... ou "" si c'est toujours.
static func texte_style(definition: Dictionary) -> String:
	return Styles.sources_de(definition["sorts"])


# --- Sérialisation -------------------------------------------------------------

# La sauvegarde n'accepte que des listes de textes : un choix en attente s'écrit
# "vague|relances|graine|vie:rare,armure:commun".
func vers_dictionnaire() -> Dictionary:
	if not Catalogue.systeme_actif("ameliorations") and _prises.is_empty() and _usees.is_empty() and _en_attente.is_empty():
		return SANS_CARTES.duplicate(true)
	return {"prises": _prises.duplicate(), "usees": _usees.duplicate(), "en_attente": _en_attente.map(func(choix: Dictionary) -> String:
		return "%d|%d|%d|%s" % [choix["vague"], choix["relances"], choix["graine"], ",".join(PackedStringArray(choix["tirage"]))])}


func charger_dictionnaire(donnees: Dictionary) -> void:
	_prises.clear()
	_usees.clear()
	_en_attente.clear()
	var usees = donnees.get("usees", {})
	if usees is Dictionary:
		for id in usees:
			_usees[id] = int(usees[id])
	for ecrit in _liste(donnees, "en_attente"):
		var parts := str(ecrit).split("|")
		var choix := _nouveau_choix(maxi(parts[0].to_int(), 1))
		choix["relances"] = maxi(parts[1].to_int(), 0) if parts.size() > 1 else 0
		if parts.size() > 3:
			choix["graine"] = maxi(parts[2].to_int(), 1)
			choix["tirage"] = Array(parts[3].split(",", false))
		_en_attente.append(choix)
	for prise in _liste(donnees, "prises"):
		if prise is String and prise != "":
			_reprendre(prise.get_slice(":", 0), prise.get_slice(":", 1))
	_charger_une_ancienne_partie(donnees)
	_annoncer()


# Une carte retirée du jeu est rendue : on en choisit une autre.
func _reprendre(id: String, rarete: String) -> void:
	if Catalogue.obtenir_amelioration(id).is_empty() and not Catalogue.table_abimee("ameliorations"):
		_en_attente.append(_nouveau_choix())
	else:
		_prises.append("%s:%s" % [id, _couleur_lue(rarete)])


# Avant les couleurs : un nombre par carte, et un choix tous les cinq niveaux.
func _charger_une_ancienne_partie(donnees: Dictionary) -> void:
	var lues = donnees.get("acquises", {})
	if typeof(lues) == TYPE_DICTIONARY:
		for id in lues:
			for i in int(lues[id]):
				_reprendre(id, Butin.RARETE_COMMUNE)
	var dus := maxi(int(donnees.get("offerts", 0)), 0)
	if donnees.has("paliers_choisis") and Catalogue.systeme_actif("ameliorations"):
		dus += maxi(_joueur.personnage.obtenir_niveau() / ANCIENS_NIVEAUX_PAR_CHOIX - int(donnees["paliers_choisis"]), 0)
	for i in dus:
		_en_attente.append(_nouveau_choix())


static func _liste(donnees: Dictionary, cle: String) -> Array:
	var lue = donnees.get(cle, [])
	return lue if lue is Array else []


static func _couleur_lue(texte: String) -> String:
	return texte if texte in COULEURS else Butin.RARETE_COMMUNE

extends SceneTree
## =============================================================================
## test_recompenses_utiles.gd — Une récompense de quête sert à celui qui la reçoit
## =============================================================================
##   godot --headless --path . -s res://scripts/test_recompenses_utiles.gd
## Sans scène : les fiches de l'histoire, butin.json, pieces_des_quetes.gd.
## - jamais deux fois la même pièce : aucune source fixe (quête, boss, coffre) ne donne le même
##   objet dans la même couleur qu'une autre. Seule exception : deux quêtes éloignées d'au moins
##   ECART niveaux (l'arme de la quête 17, au niveau 60, renouvelle celle de la 12, au niveau 36).
##   Jugé pour l'épée, l'épée à deux mains, le bâton et l'écu au bras ;
## - une partie d'avant, qui reçoit toutes ses pièces d'un coup, n'a aucune pièce en double, même
##   quand ses couleurs montent ; le héros qui a déjà la pièce (achetée, portée) en reçoit une autre,
##   utile, à un autre emplacement ;
## - une pièce montée par ce qu'il porte se revend au prix de la couleur prévue par la quête ;
## - elle sert à l'arme tenue : pas de bouclier pour qui tient une arme à deux mains, la pièce de
##   mana pour qui tient un bâton, la même sorte de pièce que celle qu'il porte déjà ;
## - elle vaut au moins ce qu'il porte à cet emplacement, sans jamais devenir légendaire ;
## - rien ne se donne deux fois, même après une mort qui a tout pris ;
## - la ligne au journal dit ce qui a été donné, et pourquoi si la pièce a changé ;
## - le calcul avant et après : ce que vaut le héros habillé par les quêtes, avec les pièces
##   d'avant et avec celles d'aujourd'hui.
## Code de sortie 1 si un test échoue.

const Joueur := preload("res://scripts/joueur.gd")
const Recit := preload("res://scripts/histoire/recit.gd")
const Deroulement := preload("res://scripts/histoire/deroulement.gd")
const PiecesDesQuetes := preload("res://scripts/pieces_des_quetes.gd")
const GainsFixes := preload("res://scripts/gains_fixes.gd")
const Butin := preload("res://scripts/butin.gd")
const Marchand := preload("res://scripts/marchand.gd")
const Caracteristiques := preload("res://scripts/caracteristiques.gd")
const NIVEAU := 12
## Deux quêtes qui donnent le même objet dans la même couleur : un doublon, sauf si la seconde
## arrive au moins ECART niveaux plus tard (à 0,1 par niveau, la pièce a alors gagné sa valeur
## de départ en entier : c'est un renouvellement).
const ECART := 10
## Ce que ces quêtes donnaient avant (pour le calcul avant et après).
const AVANT := {"07_": "torse", "11_": "jambes"}

var _nb := 0
var _echecs := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, intitule: String) -> void:
	_nb += 1
	if not condition:
		_echecs += 1
	print(("[OK]    " if condition else "[ECHEC] ") + intitule)


func _lancer() -> void:
	print("=== Les récompenses utiles ===")
	Catalogue.choisir_reglages("essai")
	_verifier(Catalogue.lister_erreurs().is_empty(), "données sans faute : %s" % [Catalogue.lister_erreurs()])
	for profil: String in ["épée", "épée à deux mains", "bâton", "écu au bras"]:
		_jamais_deux_fois(profil)
	_une_partie_d_avant()
	_il_l_a_deja()
	_la_revente()
	_selon_l_arme()
	_au_moins_ce_qu_il_porte()
	_apres_une_mort()
	_le_calcul()
	Catalogue.choisir_reglages("")
	print("\nBilan : %d / %d tests réussis" % [_nb - _echecs, _nb])
	quit(1 if _echecs > 0 else 0)


# --- Outils -------------------------------------------------------------------

func _heros(arme: String) -> Joueur:
	var joueur := Joueur.new()
	joueur.personnage.gagner_niveaux(NIVEAU - joueur.personnage.obtenir_niveau())
	for place: String in joueur.personnage.equipement.vers_dictionnaire():
		joueur.personnage.equipement.retirer_objet(place)
	joueur.personnage.equipement.equiper_objet("arme", arme)
	joueur.inventaire.charger_dictionnaire({})
	return joueur


func _fiche(debut: String) -> Dictionary:
	for fiche: Dictionary in Recit.quetes():
		if str(fiche["id"]).begins_with(debut):
			return fiche
	return {}


func _dons(fiche: Dictionary) -> Array:
	var dons: Variant = fiche.get("donne", {})
	return (dons if dons is Array else [dons]).filter(func(d: Variant) -> bool:
		return d is Dictionary and d.has("emplacement"))


# La pièce d'équipement que la quête [param debut] (« 13_ ») fabrique pour ce héros.
func _piece(joueur: Joueur, debut: String) -> String:
	var dons := _dons(_fiche(debut))
	return PiecesDesQuetes.fabriquer(joueur, dons[0]) if not dons.is_empty() else ""


func _finir(d: Deroulement, joueur: Joueur, fiche: Dictionary) -> void:
	var etat: EtatQuete = joueur.quetes.enregistrer_quete(d.id_etat(fiche), fiche["etapes"].size())
	etat.commencer()
	while not etat.est_terminee():
		etat.avancer_etape()
	d._finir_quete(fiche, etat)


func _equipement_du_sac(joueur: Joueur) -> Array:
	return joueur.inventaire.vers_dictionnaire().keys().filter(func(cle: String) -> bool: return Butin.a_un_niveau(cle))


# --- Les essais ---------------------------------------------------------------

# Un gardien « comme » un autre (gardiens_realistes.json) prend sa place sur son île : ils ne se
# rencontrent pas dans la même partie, leur pièce est la même exprès.
func _source_d_origine(source: String) -> String:
	var lu: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://scripts/bdd/data/gardiens_realistes.json"))
	var fiches: Dictionary = lu.get("fiches", lu.get("gardiens", {})) if lu is Dictionary else {}
	var fiche: Variant = fiches.get(source.trim_prefix("ennemi:"), {})
	return "ennemi:" + str(fiche["comme"]) if fiche is Dictionary and fiche.has("comme") else source


func _jamais_deux_fois(profil: String) -> void:
	print("\n-- Jamais deux fois la même pièce : %s --" % profil)
	var joueur := _profil(profil, NIVEAU)
	var donnees := {}  # « cuirasse rare » -> [[source, niveau de la quête ou -1], ...]
	var sources: Dictionary = GainsFixes.reglages()["sources"]
	for source: String in sources:
		for ecrit: Dictionary in sources[source].get("objets", []):
			if Butin.a_un_niveau(str(ecrit["objet"])):
				var piece := "%s %s" % [ecrit["objet"], ecrit.get("rarete", "commun")]
				var origine := _source_d_origine(source)
				if not donnees.get_or_add(piece, []).any(func(vue: Array) -> bool: return vue[0] == origine):
					donnees[piece].append([origine, -1])
	var pieces_des_quetes := 0
	for fiche: Dictionary in Recit.quetes():
		for don: Dictionary in _dons(fiche):
			var cle := PiecesDesQuetes.fabriquer(joueur, don)
			var objet := Butin.objet_possede(cle)
			donnees.get_or_add("%s %s" % [objet["id"], objet["rarete"]], []).append(["quete:" + str(fiche["id"]), int(fiche.get("niveau", -1))])
			pieces_des_quetes += 1
	var doubles: Array = []
	var renouvelees: Array = []
	for piece: String in donnees:
		var vues: Array = donnees[piece]
		for i in vues.size():
			for j in range(i + 1, vues.size()):
				var dit := "%s (%s, %s)" % [piece, vues[i][0], vues[j][0]]
				if vues[i][1] >= 0 and vues[j][1] >= 0 and absi(vues[i][1] - vues[j][1]) >= ECART:
					renouvelees.append("%s : niveaux %d et %d" % [dit, vues[i][1], vues[j][1]])
				else:
					doubles.append(dit)
	_verifier(pieces_des_quetes >= 18 and donnees.size() >= 30, "%d pièces de quête et %d pièces en tout sont lues" % [pieces_des_quetes, donnees.size()])
	_verifier(doubles.is_empty(), "aucune pièce donnée deux fois : %s" % [doubles])
	_verifier(renouvelees.size() <= 1, "une pièce renouvelée au plus, au moins %d niveaux plus tard : %s" % [ECART, renouvelees])
	joueur.free()


# Un héros de ce [param niveau], selon sa façon de jouer. « écu au bras » : un écu blanc, acheté tôt. « du violet acheté » : il porte quatre
# pièces violettes de son niveau, de celles que les marchands vendent.
func _profil(nom: String, niveau: int) -> Joueur:
	var joueur := _heros({"épée à deux mains": "epee_deux_mains", "bâton": "baton"}.get(nom, "epee"))
	joueur.personnage.definir_niveau(niveau)
	var portes := {"écu au bras": {"ecu": "commun"},
		"du violet acheté": {"bottes": "epique", "epaulieres": "epique", "brassards": "epique", "ceinturon": "epique"}}
	for id: String in portes.get(nom, {}):
		var place: String = Equipement.emplacements_pour(str(Catalogue.obtenir_objet(id)["emplacement"]))[0]
		joueur.personnage.equipement.equiper_objet(place, Butin.au_niveau(joueur, id, portes[nom][id]))
	return joueur


# « bottes:rare:12 » : le même objet, de la même couleur, au même niveau, c'est la même pièce.
func _piece_nue(cle: String) -> String:
	var objet := Butin.objet_possede(cle)
	return "%s:%s:%d" % [objet["id"], objet["rarete"], int(objet.get("niveau", 1))]


# Les pièces que ce héros a en double : deux fois dans le sac, ou dans le sac et portée.
func _doubles(joueur: Joueur) -> Array:
	var vues := {}
	var doubles: Array = []
	for place: String in joueur.personnage.equipement.vers_dictionnaire():
		var portee: String = joueur.personnage.equipement.a_lui(place)
		if portee != "":
			vues[_piece_nue(portee)] = true
	var sac: Dictionary = joueur.inventaire.vers_dictionnaire()
	for cle: String in sac:
		if Butin.a_un_niveau(cle):
			if vues.has(_piece_nue(cle)) or int(sac[cle]) > 1:
				doubles.append("%s × %d" % [cle, int(sac[cle])])
			vues[_piece_nue(cle)] = true
	return doubles


func _finir_sans_rien_donner(d: Deroulement, joueur: Joueur, fiche: Dictionary) -> void:
	var etat: EtatQuete = joueur.quetes.enregistrer_quete(d.id_etat(fiche), fiche["etapes"].size())
	etat.commencer()
	while not etat.est_terminee():
		etat.avancer_etape()


func _une_partie_d_avant() -> void:
	print("\n-- Une partie d'avant reçoit tout d'un coup : aucune pièce en double --")
	for profil: String in ["épée", "épée à deux mains", "bâton", "écu au bras", "du violet acheté"]:
		var joueur := _profil(profil, 60)
		var d := Deroulement.new(joueur)
		for fiche: Dictionary in Recit.quetes():
			_finir_sans_rien_donner(d, joueur, fiche)
		PiecesDesQuetes.rattraper(joueur, d)
		var recues := _equipement_du_sac(joueur)
		_verifier(recues.size() >= 18 and _doubles(joueur).is_empty(), "%s, niveau 60, toutes les quêtes finies avant : %d pièces d'un coup, aucune en double %s"
			% [profil, recues.size(), _doubles(joueur)])
		joueur.free()
	# Joué dans l'ordre, chaque pièce au niveau de sa quête : pas de double non plus.
	for profil: String in ["épée", "du violet acheté"]:
		var joueur := _profil(profil, 30)
		var d := Deroulement.new(joueur)
		for fiche: Dictionary in Recit.quetes():
			joueur.personnage.definir_niveau(int(fiche.get("niveau", 1)))
			_finir(d, joueur, fiche)
		_verifier(_equipement_du_sac(joueur).size() >= 18 and _doubles(joueur).is_empty(), "%s, les quêtes jouées dans l'ordre : %d pièces, aucune en double %s"
			% [profil, _equipement_du_sac(joueur).size(), _doubles(joueur)])
		joueur.free()


func _il_l_a_deja() -> void:
	print("\n-- Il a déjà la pièce : une autre, utile, à un autre emplacement --")
	for ou: String in ["dans le sac (achetée)", "aux pieds"]:
		var joueur := _heros("epee")
		joueur.personnage.definir_niveau(40)
		var prevue := _piece(joueur, "13_")
		if ou == "aux pieds":
			joueur.personnage.equipement.equiper_objet(Equipement.emplacements_pour("pieds")[0], prevue)
		else:
			joueur.inventaire.ramasser(prevue)
		var d := Deroulement.new(joueur)
		var notes: Array[String] = []
		d.note.connect(notes.append)
		_finir(d, joueur, _fiche("13_"))
		var autres := _equipement_du_sac(joueur).filter(func(cle: String) -> bool: return cle != prevue)
		var autre: String = autres[0] if autres.size() == 1 else ""
		_verifier(autre != "" and _doubles(joueur).is_empty() and Butin.objet_possede(autre)["rarete"] == "rare"
			and Catalogue.obtenir_objet(autre)["emplacement"] != "pieds" and joueur.refus_d_equiper(autre) == "",
			"%s, %s : la quête 13 donne une autre pièce bleue qu'il peut porter, pas les mêmes bottes %s" % [prevue, ou, autres])
		var donnees := notes.filter(func(n: String) -> bool: return n.begins_with("pièce donnée : "))
		_verifier(donnees.size() == 1 and donnees[0].contains(autre) and donnees[0].contains("à la place de pieds : il avait déjà"),
			"le journal dit pourquoi : %s" % [donnees])
		joueur.free()


# La pièce montée par ce qu'il porte se revend au prix de la couleur prévue : acheter du violet
# pour recevoir du violet ne rapporte rien. Avec le Joueur du jeu : c'est lui que le marchand lit.
func _la_revente() -> void:
	print("\n-- Une pièce montée se revend au prix de la couleur prévue --")
	var joueur: Node = root.get_node("Joueur")
	var place: String = Equipement.emplacements_pour("pieds")[0]
	var sac_d_avant: Dictionary = joueur.inventaire.vers_dictionnaire().duplicate(true)
	var portee_avant: String = joueur.personnage.equipement.a_lui(place)
	joueur.personnage.definir_niveau(40)
	joueur.personnage.equipement.equiper_objet(place, "bottes:epique:30:force")
	var fiche := _fiche("13_")
	PiecesDesQuetes.donner(joueur, fiche, 0, _dons(fiche)[0])
	var recues: Array = joueur.inventaire.vers_dictionnaire().keys().filter(func(cle: String) -> bool: return not sac_d_avant.has(cle) and Butin.a_un_niveau(cle))
	var montee: String = recues[0] if recues.size() == 1 else ""
	var objet := Butin.objet_possede(montee)
	var prevue := Butin.cle("bottes", "rare", 40, objet.get("tendance", ""))
	_verifier(objet["id"] == "bottes" and objet["rarete"] == "epique", "des bottes violettes aux pieds : la quête 13 en donne des violettes (%s)" % montee)
	_verifier(montee != "" and Marchand.prix_rachat(montee) == Marchand.prix_rachat(prevue) and Marchand.prix_rachat(montee) < Marchand.prix_rachat("bottes:epique:39:force"),
		"elle se revend au prix des bottes bleues prévues : %d, et non %d" % [Marchand.prix_rachat(montee), floori(Butin.prix(montee) * float(Catalogue.reglages_marchand()["multiplicateur_rachat"]))])
	_verifier(Marchand.prix_rachat("bottes:epique:39:force") == floori(Butin.prix("bottes:epique:39:force") * float(Catalogue.reglages_marchand()["multiplicateur_rachat"])),
		"une autre paire violette garde son prix de revente")
	# La partie quittée et relancée : la pièce garde son prix.
	var ecrit: Variant = JSON.parse_string(JSON.stringify(PiecesDesQuetes.ecrire_les_montees(joueur)))
	PiecesDesQuetes.lire_les_montees(joueur, null)
	var oubliee := Marchand.prix_rachat(montee)
	PiecesDesQuetes.lire_les_montees(joueur, ecrit)
	_verifier(oubliee > Marchand.prix_rachat(montee) and Marchand.prix_rachat(montee) == Marchand.prix_rachat(prevue), "la partie relue : elle garde son prix de revente")
	# Le Joueur du jeu redevient comme avant.
	PiecesDesQuetes.lire_les_montees(joueur, null)
	PiecesDesQuetes.lire(joueur, null)
	joueur.inventaire.charger_dictionnaire(sac_d_avant)
	joueur.personnage.equipement.retirer_objet(place)
	if portee_avant != "":
		joueur.personnage.equipement.equiper_objet(place, portee_avant)
	joueur.personnage.definir_niveau(1)


func _selon_l_arme() -> void:
	print("\n-- Elle sert à l'arme qu'il tient --")
	var a_une_main := _heros("epee")
	var a_deux_mains := _heros("epee_deux_mains")
	_verifier(Catalogue.a_deux_mains("epee_deux_mains") and a_deux_mains.bouclier_verrouille(), "l'épée à deux mains interdit le bouclier")
	for debut: String in ["02_", "14_"]:
		var sienne := _piece(a_une_main, debut)
		var autre := _piece(a_deux_mains, debut)
		_verifier(Catalogue.obtenir_objet(sienne).get("emplacement", "") == "bouclier", "quête %s, épée : un bouclier (%s)" % [debut, sienne])
		a_deux_mains.inventaire.ramasser(autre)
		_verifier(autre != "" and Catalogue.obtenir_objet(autre).get("emplacement", "") != "bouclier" and a_deux_mains.refus_d_equiper(autre) == ""
			and Butin.objet_possede(autre)["rarete"] == Butin.objet_possede(sienne)["rarete"],
			"quête %s, épée à deux mains : une pièce de la même couleur qu'il peut porter, pas un bouclier (%s)" % [debut, autre])
	var mage := _heros("baton")
	var collier := _piece(a_une_main, "11_")
	var pendentif := _piece(mage, "11_")
	_verifier(Catalogue.obtenir_objet(collier).get("pv_max", 0) > 0 and Butin.objet_possede(collier).get("tendance", "") == "force",
		"quête 11, épée : une pièce de vie, qui penche vers la force (%s)" % collier)
	_verifier(Catalogue.obtenir_objet(pendentif).get("mana_max", 0) > 0 and Butin.objet_possede(pendentif).get("tendance", "") == "intelligence",
		"quête 11, bâton : une pièce de mana, qui penche vers l'intelligence (%s)" % pendentif)
	var arme := _piece(mage, "09_")
	_verifier(Butin.objet_possede(arme)["id"] == "baton", "quête 9, bâton : un bâton (%s)" % arme)
	a_une_main.personnage.equipement.equiper_objet("bouclier", "ecu:peu_commun:%d:force" % NIVEAU)
	var bouclier := _piece(a_une_main, "14_")
	_verifier(Butin.objet_possede(bouclier)["id"] == "ecu", "quête 14, un écu au bras : un écu, pas une autre sorte de bouclier (%s)" % bouclier)
	for joueur: Joueur in [a_une_main, a_deux_mains, mage]:
		joueur.free()


func _au_moins_ce_qu_il_porte() -> void:
	print("\n-- Elle vaut au moins ce qu'il porte --")
	var joueur := _heros("epee")
	var ecrite := _piece(joueur, "13_")
	_verifier(Butin.objet_possede(ecrite)["rarete"] == "rare" and Catalogue.obtenir_objet(ecrite)["emplacement"] == "pieds",
		"quête 13, pieds nus : la pièce écrite, bleue (%s)" % ecrite)
	joueur.personnage.equipement.equiper_objet("pieds", "bottes:peu_commun:%d:force" % NIVEAU)
	_verifier(_piece(joueur, "13_") == ecrite, "des bottes vertes aux pieds : toujours la bleue")
	var portee := "bottes:epique:%d:force" % (NIVEAU - 4)  # achetées quatre niveaux plus tôt
	joueur.personnage.equipement.equiper_objet("pieds", portee)
	var montee := _piece(joueur, "13_")
	_verifier(Butin.cote(joueur, montee) >= Butin.cote(joueur, portee) and Butin.objet_possede(montee)["rarete"] == "epique",
		"des bottes violettes aux pieds : elle devient violette, elle vaut %d pour %d portés (%s)" % [Butin.force(montee), Butin.force(portee), montee])
	joueur.personnage.equipement.equiper_objet("pieds", montee)
	var ailleurs := _piece(joueur, "13_")
	_verifier(Catalogue.obtenir_objet(ailleurs)["emplacement"] != "pieds" and Butin.objet_possede(ailleurs)["rarete"] == "rare",
		"ces mêmes bottes violettes déjà aux pieds : une autre pièce, bleue comme prévu (%s)" % ailleurs)
	joueur.personnage.equipement.equiper_objet("pieds", "bottes:legendaire:%d:force" % NIVEAU)
	var plafonnee := _piece(joueur, "13_")
	_verifier(Butin.objet_possede(plafonnee)["rarete"] == "epique", "des bottes légendaires aux pieds : violette au plus, jamais légendaire (%s)" % plafonnee)
	# En jeu : la quête finie, la pièce montée est dans le sac et le journal dit pourquoi.
	joueur.personnage.equipement.equiper_objet("pieds", portee)
	var d := Deroulement.new(joueur)
	var notes: Array[String] = []
	d.note.connect(notes.append)
	_finir(d, joueur, _fiche("13_"))
	var donnees := notes.filter(func(n: String) -> bool: return n.begins_with("pièce donnée : "))
	_verifier(_equipement_du_sac(joueur) == [montee], "la quête finie : elle est dans le sac %s" % [_equipement_du_sac(joueur)])
	_verifier(donnees.size() == 1 and donnees[0].contains(montee) and donnees[0].contains("au lieu de rare") and donnees[0].contains(portee),
		"le journal dit la pièce, et pourquoi elle est plus belle qu'écrit : %s" % [donnees])
	joueur.free()


# Ce que vaut un héros de ce niveau, cette arme en main, qui porte le mieux de [param pieces].
func _bilan(arme: String, niveau: int, pieces: Array) -> Dictionary:
	var joueur := _heros(arme)
	joueur.personnage.definir_niveau(niveau)
	var portes: Array = []
	for place: Dictionary in Catalogue.lister_emplacements():
		var mieux := ""
		for cle: String in pieces:
			if Catalogue.obtenir_objet(cle)["emplacement"] != place["accepte"] or portes.has(cle):
				continue
			if place["accepte"] == "bouclier" and Catalogue.a_deux_mains(arme):
				continue
			if mieux == "" or Butin.force(cle) > Butin.force(mieux):
				mieux = cle
		if mieux != "":
			portes.append(mieux)
	var bilan: Dictionary = joueur.personnage.caracteristiques.bilan(joueur.personnage, portes)
	bilan["pieces"] = portes.size()
	bilan["arrete"] = minf(bilan["armure"] / Catalogue.facteur_de_niveau(niveau) * float(Catalogue.reglages_butin()["reduction_par_point_armure"]),
		float(Catalogue.reglages_butin()["reduction_armure_max"]))
	joueur.free()
	return bilan


# Les pièces que les quêtes jusqu'au niveau [param jusqu_a] donnent à qui tient [param arme], chacune
# au niveau de sa quête ; [param comme_avant] : celles d'avant ce changement. Avec la cuirasse
# du gardien des orages et les jambières du coffre de l'aube, que le héros a de toute façon.
func _pieces_des_quetes(arme: String, jusqu_a: int, comme_avant: bool) -> Array:
	var joueur := _heros(arme)
	var pieces: Array = []
	for fiche: Dictionary in Recit.quetes():
		var niveau := int(fiche.get("niveau", 1))
		if niveau > jusqu_a:
			continue
		joueur.personnage.definir_niveau(niveau)
		for don: Dictionary in _dons(fiche):
			var cle := PiecesDesQuetes.fabriquer(joueur, don)
			if comme_avant:
				var place := str(don["emplacement"])
				for debut: String in AVANT:
					if str(fiche["id"]).begins_with(debut):
						place = AVANT[debut]
				cle = Butin.au_niveau(joueur, _premier_de(place) if place != "arme" else arme, str(don["rarete"]))
			pieces.append(cle)
	for source: Array in [["cuirasse", 15], ["jambieres", 30]]:
		if source[1] <= jusqu_a:
			joueur.personnage.definir_niveau(source[1])
			pieces.append(Butin.au_niveau(joueur, source[0], "rare"))
	joueur.free()
	return pieces


# Le premier objet du catalogue pour cet emplacement : ce que donnait la règle d'avant.
func _premier_de(emplacement: String) -> String:
	var avec_systeme := ""
	for objet: Dictionary in Catalogue.lister_objets():
		if str(objet.get("emplacement", "")) != emplacement:
			continue
		if str(objet.get("systeme", "")) == "":
			return str(objet["id"])
		if avec_systeme == "" and Catalogue.systeme_actif(str(objet["systeme"])):
			avec_systeme = str(objet["id"])
	return avec_systeme


func _le_calcul() -> void:
	print("\n-- Le calcul avant et après (le héros habillé par les quêtes, chaque pièce au niveau de sa quête)")
	if not Caracteristiques.actif():
		_verifier(true, "pas de caractéristiques sur cette carte : rien à calculer")
		return
	for cas: Array in [["épée", "epee", 15], ["épée", "epee", 30], ["épée", "epee", 60], ["bâton", "baton", 30],
			["épée à deux mains", "epee_deux_mains", 15], ["épée à deux mains", "epee_deux_mains", 45], ["épée à deux mains", "epee_deux_mains", 60]]:
		var bilans: Array = []
		for comme_avant: bool in [true, false]:
			var bilan := _bilan(cas[1], cas[2], _pieces_des_quetes(cas[1], cas[2], comme_avant))
			bilans.append(bilan)
			print("        %s, niveau %d, %s : %d pièces portées, coups ×%.4f, sorts ×%.4f, vie %d, mana %d, armure %d (arrête %.1f %% des coups)"
				% [cas[0], cas[2], "avant" if comme_avant else "après", bilan["pieces"], bilan["arme"], bilan["sorts"], bilan["vie"], bilan["mana"], bilan["armure"], bilan["arrete"] * 100.0])
		# Les coups ne bougent pas avec le nombre de pièces (Caracteristiques.compensation) : égaux à un arrondi près.
		_verifier(bilans[1]["arme"] >= bilans[0]["arme"] - 0.001 and bilans[1]["sorts"] >= bilans[0]["sorts"] - 0.001 and bilans[1]["vie"] >= bilans[0]["vie"]
			and bilans[1]["arrete"] >= bilans[0]["arrete"] and bilans[1]["pieces"] >= bilans[0]["pieces"],
			"%s, niveau %d : il ne perd rien au change, et porte %d pièce(s) de plus" % [cas[0], cas[2], bilans[1]["pieces"] - bilans[0]["pieces"]])
	var heros := _heros("epee")
	heros.personnage.definir_niveau(40)
	print("        bottes au niveau 40 : bleues %d, violettes %d (ce que la quête 13 donne à qui porte déjà du violet)"
		% [Butin.force(Butin.au_niveau(heros, "bottes", "rare")), Butin.force(Butin.au_niveau(heros, "bottes", "epique"))])
	heros.free()


func _apres_une_mort() -> void:
	print("\n-- Rien ne se donne deux fois après une mort --")
	var joueur := _heros("epee")
	var d := Deroulement.new(joueur)
	for debut: String in ["08_", "13_"]:
		_finir(d, joueur, _fiche(debut))
	var recues := _equipement_du_sac(joueur)
	_verifier(recues.size() == 2, "deux quêtes finies, deux pièces : %s" % [recues])
	joueur.perdre_l_equipement()
	_verifier(recues.all(func(cle: String) -> bool: return not joueur.inventaire.possede(cle)), "la mort les a prises")
	var apres_la_mort := _equipement_du_sac(joueur)
	for debut: String in ["08_", "13_"]:
		_finir(d, joueur, _fiche(debut))
	PiecesDesQuetes.rattraper(joueur, d)
	_verifier(_equipement_du_sac(joueur) == apres_la_mort, "les mêmes quêtes finies de nouveau, la carte rouverte : rien de plus %s" % [_equipement_du_sac(joueur)])
	var relu := Joueur.new()
	relu.quetes.charger_dictionnaire(JSON.parse_string(JSON.stringify(joueur.quetes.vers_dictionnaire())))
	PiecesDesQuetes.lire(relu, JSON.parse_string(JSON.stringify(PiecesDesQuetes.ecrire(joueur))))
	PiecesDesQuetes.rattraper(relu, Deroulement.new(relu))
	_verifier(_equipement_du_sac(relu).is_empty(), "la partie quittée et relancée : rien de plus %s" % [_equipement_du_sac(relu)])
	relu.free()
	joueur.free()

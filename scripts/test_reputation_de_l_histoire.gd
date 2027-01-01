extends SceneTree
## =============================================================================
## test_reputation_de_l_histoire.gd — Les quêtes de l'histoire ouvrent les outils de Gaspard
## =============================================================================
##   godot --headless --path . -s res://scripts/test_reputation_de_l_histoire.gd
## Sans scène. L'histoire passée du début à la fin, étape par étape (deroulement.gd, sans jouer) :
## après chaque quête, la réputation et ce que Gaspard vend. Le cuivre, le fer, l'or et le cristal
## s'ouvrent l'un après l'autre ; l'équipement suit la réputation lui aussi (vert, bleu à 5, violet
## à 9, jamais de légendaire) ; les potions et la nourriture ne changent pas. Puis : une partie
## écrite et relue, une partie d'avant, un étal brûlé, un outil déjà acheté, la carte de jeu.
## Code 1 si échec.

const Joueur := preload("res://scripts/joueur.gd")
const Recit := preload("res://scripts/histoire/recit.gd")
const Deroulement := preload("res://scripts/histoire/deroulement.gd")
const Outils := preload("res://scripts/outils.gd")
const Butin := preload("res://scripts/butin.gd")
const GainsFixes := preload("res://scripts/gains_fixes.gd")
const QUALITES := ["cuivre", "fer", "or", "cristal"]

var _nb := 0
var _echecs := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(ok: bool, texte: String) -> void:
	_nb += 1
	if not ok:
		_echecs += 1
	print("[OK]    " if ok else "[ECHEC] ", texte)


func _lancer() -> void:
	print("=== La réputation de l'histoire ===")
	Catalogue.choisir_reglages("essai")
	_la_table()
	_du_debut_a_la_fin()
	_une_partie_relue()
	_un_etal_brule()
	_ailleurs()
	Catalogue.choisir_reglages("")
	_verifier(_nb >= 50, "tout a été vérifié : %d" % _nb)
	print("Bilan : %d / %d tests réussis" % [_nb - _echecs, _nb])
	quit(1 if _echecs > 0 else 0)


func _ouvrir(joueur) -> Marchand:
	joueur.marchand.renouveler_si_besoin(joueur.quetes, RandomNumberGenerator.new(), 10, "epee")
	return joueur.marchand


# {"pioche": "fer", "hache_bucheron": "fer"} : la qualité en vente, sans celle du départ.
func _outils(etal: Marchand) -> Dictionary:
	var vus := {}
	for cle: String in etal.stock:
		if Outils.est_un_outil(cle) and Outils.rang(cle) > 0 and int(etal.stock[cle]) > 0:
			vus[cle.get_slice(":", 0)] = cle.get_slice(":", 1)
	return vus


# Tout le reste de l'étal, quantités comprises, sans l'équipement.
func _le_reste(etal: Marchand) -> Dictionary:
	var reste := {}
	for cle: String in etal.stock:
		if not (Outils.est_un_outil(cle) and Outils.rang(cle) > 0) and not Butin.a_un_niveau(cle):
			reste[cle] = etal.stock[cle]
	return reste


# Les couleurs de l'équipement en vente : {"rare": 12, "epique": 9}.
func _couleurs(etal: Marchand) -> Dictionary:
	var couleurs := {}
	for cle: String in etal.stock:
		if Butin.a_un_niveau(cle):
			var rarete: String = Butin.objet_possede(cle)["rarete"]
			couleurs[rarete] = int(couleurs.get(rarete, 0)) + 1
	return couleurs


func _finir_la_quete(d: Deroulement) -> String:
	var fiche := d.quete_en_cours()
	for i in fiche["etapes"].size():
		var etape := d.etape_en_cours()
		if d.quete_en_cours().get("id", "") != fiche["id"]:
			break
		if etape["type"] == "choisir":
			d.choisir(str(etape["options"][0]["id"]))
		else:
			d.finir_etape(str(etape["id"]))
	return str(fiche["id"])


func _la_table() -> void:
	print("\n-- La table --")
	var ids: Array = Recit.quetes().map(func(f: Dictionary) -> String: return str(f["id"]))
	var table: Dictionary = GestionnaireQuetes._table_de_l_histoire()
	_verifier(table.keys().all(func(id: String) -> bool: return id in ids), "chaque quête de la table existe")
	var total := 0
	for id: String in table:
		total += int(table[id])
	_verifier(total >= Catalogue.paliers_reputation().size() - 1, "elles mènent au dernier palier : %d" % total)


func _du_debut_a_la_fin() -> void:
	print("\n-- Du début à la fin --")
	var joueur = Joueur.new()
	var d := Deroulement.new(joueur)
	d.tout_jouer = true
	d.avancer()
	var etal := _ouvrir(joueur)
	var depart := _le_reste(etal)
	_verifier(joueur.quetes.reputation() == 0 and _outils(etal).is_empty(), "au départ : %s, aucun meilleur outil" % joueur.quetes.texte_reputation())
	var ouverts := {}
	var avant := 0
	for i in Recit.quetes().size():
		var id := _finir_la_quete(d)
		_ouvrir(joueur)
		var la: int = joueur.quetes.reputation()
		_verifier(la == mini(avant + GestionnaireQuetes.reputation_donnee_par(id), 10), "%s : %s" % [id, joueur.quetes.texte_reputation()])
		avant = la
		var vus := _outils(etal)
		for outil: String in vus:
			var nom: String = "%s de %s" % [outil, vus[outil]]
			if not ouverts.has(nom):
				ouverts[nom] = id
				print("        s'ouvre après %s : %s" % [id, nom])
		_verifier(_le_reste(etal) == depart, "le reste de l'étal n'a pas bougé : ni potion, ni nourriture")
		var couleurs := _couleurs(etal)
		var voulue := "peu_commun" if la < 5 else ("rare" if la < 9 else "epique")
		_verifier(couleurs.has(voulue) and couleurs.keys().all(func(r: String) -> bool:
			var ouvertes := ["peu_commun", "rare", "epique"]  # ce qui était en vente le reste
			return r in ouvertes and ouvertes.find(r) <= ouvertes.find(voulue))
			and voulue == GainsFixes.couleur_du_marchand(la), "réputation %d : l'équipement est %s %s" % [la, voulue, couleurs])
	_verifier(d.quete_en_cours().is_empty(), "l'histoire est finie")
	_verifier(joueur.quetes.total_rendues() == 0, "aucune quête du catalogue n'est comptée")
	var rangs: Array = Recit.quetes().map(func(f: Dictionary) -> String: return str(f["id"]))
	for outil: String in ["pioche", "hache_bucheron"]:
		var ordre: Array = QUALITES.map(func(q: String) -> int: return rangs.find(ouverts.get("%s de %s" % [outil, q], "")))
		var monte: bool = ordre[0] >= 0
		for i in range(1, ordre.size()):
			monte = monte and ordre[i] > ordre[i - 1]
		_verifier(monte, "%s : les quatre qualités s'ouvrent, l'une après l'autre %s" % [outil, ordre])


func _une_partie_relue() -> void:
	print("\n-- Une partie écrite, puis relue --")
	var joueur = Joueur.new()
	var d := Deroulement.new(joueur)
	d.tout_jouer = true
	d.avancer()
	for i in 2:
		_finir_la_quete(d)
	var etal := _ouvrir(joueur)
	_verifier(_outils(etal).get("pioche") == "cuivre", "deux quêtes : la pioche de cuivre %s" % _outils(etal))
	etal.stock["pioche:cuivre"] = 0  # achetée
	etal.stock["potion_vie"] = 1     # il en reste une
	var ecrit: Dictionary = JSON.parse_string(JSON.stringify(joueur.vers_dictionnaire()))
	var relu = Joueur.new()
	relu.charger_dictionnaire(ecrit)
	var apres := _ouvrir(relu)
	_verifier(relu.quetes.reputation() == 2, "relue : %s" % relu.quetes.texte_reputation())
	_verifier(int(apres.stock["pioche:cuivre"]) == 0 and int(apres.stock["potion_vie"]) == 1, "la pioche achetée ne revient pas, les potions non plus")
	# Une partie de la version d'avant : elle ne sait rien de tout cela.
	ecrit["marchand"].erase("reputation_des_outils")
	for cle: String in ["pioche:cuivre", "hache_bucheron:cuivre"]:
		ecrit["marchand"]["stock"].erase(cle)
	var ancien = Joueur.new()
	ancien.charger_dictionnaire(ecrit)
	_verifier(_outils(_ouvrir(ancien)) == {"pioche": "cuivre", "hache_bucheron": "cuivre"}, "une partie d'avant, déjà plus loin : les outils de sa réputation, tout de suite")
	_verifier(int(ancien.marchand.stock["potion_vie"]) == 1, "sans potion de plus")


func _un_etal_brule() -> void:
	print("\n-- L'étal de Gaspard, brûlé --")
	var joueur = Joueur.new()
	var d := Deroulement.new(joueur)
	d.tout_jouer = true
	d.avancer()
	var etal := _ouvrir(joueur)
	etal.piller("pnj_marchand")
	for i in 2:
		_finir_la_quete(d)
	_ouvrir(joueur)
	_verifier(_outils(etal).is_empty(), "brûlé : rien de neuf")
	etal.rebatir("pnj_marchand")
	_ouvrir(joueur)
	_verifier(_outils(etal).get("pioche") == "cuivre", "rebâti : ses outils arrivent %s" % _outils(etal))


func _ailleurs() -> void:
	print("\n-- Sans l'histoire --")
	var joueur = Joueur.new()
	var d := Deroulement.new(joueur)
	d.tout_jouer = true
	d.avancer()
	_finir_la_quete(d)
	Catalogue.choisir_reglages("")
	_verifier(joueur.quetes.reputation() == 0, "carte de jeu : l'histoire n'y donne rien")
	_verifier(not joueur.marchand.vers_dictionnaire().has("reputation_des_outils"), "et le marchand s'y écrit comme avant")
	Catalogue.choisir_reglages("essai")
	_verifier(joueur.quetes.reputation() == 1, "carte d'essai : elle y est")

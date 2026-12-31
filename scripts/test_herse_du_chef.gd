extends SceneTree
## =============================================================================
## test_herse_du_chef.gd — Qui bute contre la herse la frappe ; le chef la fait tomber
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_herse_du_chef.gd
## Sur le banc du grand siège, la herse baissée, l'heure arrêtée. Un soldat collé à la herse,
## le héros juste derrière : il la frappe au lieu de le chercher au travers. Puis le seigneur
## des morts, le héros dans la cour haute : il va à la herse, la fait tomber en quelques coups,
## une ligne au journal par coup, et il entre. La herse et la grande porte disent leur vie à la
## barre du survol (solidite(), lue par barre_de_solidite.gd). Code 1 si échec.

const Banc := preload("res://scripts/grand_siege/banc.gd")
const Navigation := preload("res://scripts/navigation_ennemis.gd")
const Nuit := preload("res://scripts/grand_siege/nuit.gd")

var _echecs := 0
var _nuit: Node3D
var _heros: CharacterBody3D
var _lignes: Array[String] = []


func _initialize() -> void:
	_tout.call_deferred()


func _verifier(vrai: bool, quoi: String) -> void:
	print("[%s] %s" % ["OK" if vrai else "ECHEC", quoi])
	if not vrai:
		_echecs += 1


func _dits(morceau: String) -> int:
	return _lignes.filter(func(l: String) -> bool: return "[siege]" in l and morceau in l).size()


# L'heure de la nuit est arrêtée : la herse avance seule.
func _secondes(s: float) -> void:
	for i in roundi(s * 60.0):
		await physics_frame
		_nuit.suite.herse.pas(1.0 / 60.0)
		root.get_node("Joueur").personnage.restaurer_tout()


func _tout() -> void:
	root.get_node("Sauvegarde").actif = false
	root.get_node("Debug").ligne_notee.connect(func(l: String) -> void: _lignes.append(l))
	Catalogue.choisir_reglages("essai+mondes/grand_siege")
	Nuit.sans_perte = true
	var banc := Banc.new()
	banc.avec_image = false
	root.add_child(banc)
	_nuit = banc.nuit
	_heros = banc.heros
	for i in 60 * 120:
		await physics_frame
		if Navigation.pour(_nuit).est_prete():
			break
	_nuit.aller_au_moment(PackedStringArray(["herse"]))
	for i in 10:
		await physics_frame
	_nuit.set_physics_process(false)
	_heros.set_physics_process(false)
	var herse: Node3D = _nuit.suite.herse
	herse._brute_dans = 1.0e9  # pas de brute : on regarde ceux qui frappent
	for ennemi in _nuit.vivants():
		ennemi.queue_free()
	await _secondes(0.5)
	_verifier(herse.barre(), "la herse est baissée")
	_la_vie_au_survol(herse, "avant les coups")
	await _le_soldat_colle(herse)
	await _le_chef(herse)
	print("HERSE DU CHEF : %s" % ("tout est vert" if _echecs == 0 else "%d échec(s)" % _echecs))
	quit(1 if _echecs > 0 else 0)


func _le_soldat_colle(herse: Node3D) -> void:
	print("-- Un soldat collé à la herse, le héros juste derrière --")
	_heros.global_position = Vector3(-12.0, 0.1, 46.8)
	var soldat: CharacterBody3D = _nuit.creer_un_soldat(Vector3(-12.6, 0.1, 43.6), "essai")
	_nuit.envoyer(soldat, null)
	var avant: int = herse.cible.pv
	await _secondes(14.0)
	_verifier(_dits("bute contre la herse") >= 1, "il bute contre elle, le journal le dit")
	_verifier(herse.cible.pv < avant, "il la frappe au lieu de chercher le héros au travers : %d → %d" % [avant, herse.cible.pv])
	_verifier(_dits("la herse prend un coup de") >= 1, "une ligne par coup : %d" % _dits("la herse prend un coup de"))
	_verifier(soldat.global_position.z < herse._seuil.z, "il reste dehors (z = %.1f)" % soldat.global_position.z)
	var fiche: Dictionary = herse.solidite(herse.milieu_de_la_vie())
	_verifier(fiche["vie"] == herse.cible.pv and fiche["vie"] < fiche["max"] and fiche["etat"] == "abîmée",
		"sa barre le montre : %d / %d, %s, %s" % [fiche["vie"], fiche["max"], fiche["etat"], fiche["solidite"]])
	_verifier(herse.frappee_il_y_a() < 3.0, "frappée il y a %.1f s : la barre reste au-dessus d'elle" % herse.frappee_il_y_a())
	soldat.queue_free()
	herse.cible.pv = herse.cible.pv_max
	herse._forger(0.0)
	await _secondes(0.5)


func _le_chef(herse: Node3D) -> void:
	print("-- Le seigneur des morts, le héros dans la cour haute --")
	_heros.global_position = Vector3(-9.0, 7.1, 52.5)
	var coups: int = int(_nuit.reglages["herse"]["chef"]["coups"])
	_nuit.suite._envoyer_le_seigneur()
	var chef: CharacterBody3D = _nuit.suite.seigneur
	chef.pv_max = 100000000  # il ne meurt pas de l'essai
	chef.personnage.definir_pv_max(100000000)
	chef.personnage.definir_pv(100000000)
	var tombee := -1.0
	for i in 120 * 2:
		await _secondes(0.5)
		if _dits("la herse est enfoncée") > 0:
			tombee = i * 0.5
			break
	var frappes := _dits("le seigneur frappe la herse, coup")
	_verifier(_dits("va droit à la herse") == 1, "il va droit à la herse")
	_verifier(tombee >= 0.0 and herse.etat == herse.Etat.ENFONCEE, "il la fait tomber, %.0f s après son entrée" % tombee)
	_verifier(frappes >= 1 and frappes <= coups, "en %d coup(s) bien visibles (au plus %d)" % [frappes, coups])
	_verifier(frappes == herse._coups_du_chef, "une ligne au journal par coup : %d lignes, %d coups" % [frappes, herse._coups_du_chef])
	_verifier(_dits("le fer se tord") == frappes and herse._pli >= 0.99, "le fer se tord à chaque coup (pli %.2f)" % herse._pli)
	_verifier(_dits("la herse ne les arrête plus (elle est enfoncée)") == 1, "elle tombée, il reprend son chemin")
	var entre := false
	for i in 60:
		await _secondes(0.5)
		if is_instance_valid(chef) and chef.global_position.z > herse._seuil.z + 1.0:
			entre = true
			break
	_verifier(entre, "et il entre (z = %.1f)" % (chef.global_position.z if is_instance_valid(chef) else 0.0))
	_verifier(is_instance_valid(chef) and chef.marche == null, "il chasse de nouveau le héros, sans mission")
	for l in _lignes:
		if "[siege]" in l and "herse" in l:
			print("   " + l)


# La barre du survol lit solidite() dans la pièce (barre_de_solidite.gd, #1420).
func _la_vie_au_survol(herse: Node3D, quand: String) -> void:
	print("-- Leur vie au survol, %s --" % quand)
	var porte: Node3D = _nuit.porte
	for piece: Node3D in [herse, porte]:
		var fiche: Dictionary = piece.solidite(piece.milieu_de_la_vie())
		var complete := ["nom", "vie", "max", "solidite", "etat", "texte"].all(func(cle: String) -> bool: return fiche.has(cle))
		_verifier(piece.is_in_group(&"solidites") and complete and fiche["vie"] == fiche["max"] and fiche["etat"] == "intacte",
			"%s : %d / %d, %s, %s" % [fiche.get("nom", "?"), fiche.get("vie", -1), fiche.get("max", -1), fiche.get("etat", "?"), fiche.get("solidite", "?")])
		_verifier(piece.frappee_il_y_a() == INF, "%s : jamais frappée" % fiche.get("nom", "?"))
	porte.encaisser()
	var apres: Dictionary = porte.solidite(porte.milieu_de_la_vie())
	_verifier(apres["vie"] == apres["max"] - 1 and apres["etat"] == "abîmée" and porte.frappee_il_y_a() < 1.0,
		"un coup de bélier : la porte à %d / %d, %s" % [apres["vie"], apres["max"], apres["etat"]])

extends SceneTree
## =============================================================================
## test_coups_dores.gd — Tout coup doré non paré étourdit le héros (coup_dore.gd)
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_coups_dores.gd
##
## 1. La liste : chaque fichier du jeu qui marque un coup doré (le geste « parer », un
##    coup « jaune ») et blesse le héros doit passer par coup_dore.gd, ou par une zone
##    dorée (effet_zone.gd le fait seule). Imprimée en entier ; un coup doré qui
##    n'étourdit pas la rend rouge. Ceux qui ne font que dessiner l'or sont à part.
## 2. Le héros : étourdi 1,5 s, ni rallongé ni relancé, rien s'il pare ni en Dispersion,
##    l'immortel aussi.
##    Le coup suivant, 0,27 s après la fin (le plus serré mesuré, seigneur draugr) : la parade ou
##    l'esquive pressée juste avant la fin de l'étourdissement, ou juste après, part à temps.
## 3. Une zone dorée qui frappe étourdit qui est dedans, pas qui est dehors.
## 4. Les autres cartes, celle de jeu d'abord : rien ne change, ni coup, ni zone, ni journal.

const CoupDore := preload("res://scripts/coup_dore.gd")
const Etourdissement := preload("res://scripts/etourdissement.gd")
const JOUEUR := "res://scenes/player.tscn"
## Ce qui dit qu'un coup est doré.
const DORE := ["\"parer\"", "Coups.jaune(", "_jaune", "jaune: bool", "sorte == \"jaune\"", "\"jaune\"", "d'or", "doré", "dorée",
	"fiche[\"parable\"]", "parable: bool"]
## Ce qui dit qu'il blesse le héros.
const BLESSE := ["bloque_le_coup(", "recevoir_degats(", "recevoir_part_de_vie(", "punitions.appliquer(",
	"punir(", "_blesser(", "stats.blesser("]

var _echecs := 0
var _journal: Array = []
var _joueur: CharacterBody3D


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	if not condition:
		_echecs += 1


func _lancer() -> void:
	Catalogue.choisir_reglages("essai")
	root.get_node("Debug").ligne_notee.connect(func(l: String) -> void:
		if "coup doré" in l:
			_journal.append(l))
	_la_liste()
	var monde := Node3D.new()
	root.add_child(monde)
	var sol := StaticBody3D.new()
	var forme := CollisionShape3D.new()
	forme.shape = WorldBoundaryShape3D.new()
	sol.add_child(forme)
	monde.add_child(sol)
	_joueur = load(JOUEUR).instantiate()
	_joueur.position = Vector3(0.0, 0.1, 0.0)
	monde.add_child(_joueur)
	for i in 30:
		await physics_frame
	await _le_heros()
	await _la_touche_pendant()
	await _la_zone(monde)
	await _le_signe_qui_suit(monde)
	await _les_autres_cartes(monde)
	print("\n%s" % ("TOUT EST OK" if _echecs == 0 else "%d ECHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)


func _fichiers(dossier: String, fin: String) -> Array:
	var trouves: Array = []
	var d := DirAccess.open(dossier)
	if d == null:
		return trouves
	for sous in d.get_directories():
		trouves.append_array(_fichiers(dossier.path_join(sous), fin))
	for f in d.get_files():
		if f.ends_with(fin):
			trouves.append(dossier.path_join(f))
	return trouves


# Le premier mot qui le dit doré, en mot entier (« d'ordinaire » ne compte pas).
func _dore_ici(texte: String) -> String:
	var regle := RegEx.create_from_string("fiche\\[\"parable\"\\]|parable: bool|\"parer\"|Coups\\.jaune\\(|_jaune(?![a-z_])|jaune: bool|sorte == \"jaune\"|\"jaune\"|d'or(?![a-zàâçéèêëîïôûùüÿ])|dor[ée]e?s?(?![a-zàâçéèêëîïôûùüÿ])")
	var trouve := regle.search(texte)
	return trouve.get_string() if trouve != null else ""


func _la_liste() -> void:
	print("\n-- Les coups dorés du jeu --")
	var rouges: Array = []
	var etourdissent := 0
	var dessins := 0
	for chemin: String in _fichiers("res://scripts", ".gd"):
		if chemin.get_file().begins_with("test_") or chemin.ends_with("coup_dore.gd"):
			continue
		var texte := FileAccess.get_file_as_string(chemin)
		if not DORE.any(func(m: String) -> bool: return m in texte) or _dore_ici(texte) == "":
			continue
		var blesse := BLESSE.any(func(m: String) -> bool: return m in texte)
		var resultat := ""
		if chemin.ends_with("effet_zone.gd"):
			resultat = "toute zone dorée étourdit qui est dedans"
		elif "n'est pas un coup doré" in texte:
			resultat = "le doré n'y est pas un coup, il le dit (CoupDore)"
		elif "CoupDore." in texte:
			resultat = "étourdit (coup_dore.gd)"
		elif "CoupDore" in texte:
			resultat = "étourdit ailleurs, comme il le dit (CoupDore)"
		elif not blesse:
			resultat = "dessine l'or seulement, ne blesse pas ici"
		else:
			resultat = "N'ÉTOURDIT PAS"
		if resultat == "N'ÉTOURDIT PAS":
			rouges.append(chemin)
		elif resultat.begins_with("dessine") or resultat.begins_with("le doré n'y"):
			dessins += 1
		else:
			etourdissent += 1
		print("    %s : %s (« %s »)" % [chemin.trim_prefix("res://scripts/"), resultat, _dore_ici(texte)])
	for chemin: String in _fichiers("res://scripts/bdd/data", ".json"):
		var texte := FileAccess.get_file_as_string(chemin)
		if "\"geste\": \"parer\"" in texte or "\"geste_du_heros\": \"parer\"" in texte or "D'or" in texte or "d'or" in texte:
			print("    %s : coups dorés en données, joués par leur code (zones ou appels ci-dessus)" % chemin.trim_prefix("res://scripts/"))
	print("    ÉTOURDI LISTE : %d étourdissent, %d n'étourdissent pas, %d ne font que dessiner l'or" % [etourdissent, rouges.size(), dessins])
	_verifier(rouges.is_empty(), "toutes les attaques dorées qui blessent étourdissent (%d à faire : %s)" % [rouges.size(), rouges])


func _le_heros() -> void:
	print("\n-- Le héros --")
	var combat := _joueur.get_node("CombatJoueur")
	_verifier(absf(CoupDore.duree() - 1.5) < 0.001, "1,5 s, lu dans effets_zone.json (%.2f)" % CoupDore.duree())
	_verifier(CoupDore.couleur() == Color(JSON.parse_string(FileAccess.get_file_as_string("res://scripts/bdd/data/effets_zone.json"))["gestes"]["parer"]["lisere"]),
		"la couleur vient du même réglage")
	_verifier(CoupDore.toucher(_joueur, "essai", "un ennemi", false) and Etourdissement.est_etourdi(_joueur),
		"non paré : étourdi")
	for i in 30:
		await physics_frame
	var reste: float = _joueur.get_node("Etourdissement").restant
	_verifier(not CoupDore.toucher(_joueur, "essai bis", "un ennemi", false) and _joueur.get_node("Etourdissement").restant <= reste,
		"touché encore, ni rallongé ni relancé (%.2f s restent)" % _joueur.get_node("Etourdissement").restant)
	for i in 70:
		await physics_frame
	_verifier(not Etourdissement.est_etourdi(_joueur), "fini après 1,5 s, pas de blocage sans fin")
	_verifier(_journal.any(func(l: String) -> bool: return "« essai » de un ennemi" in l and "étourdi 1.5 s" in l)
		and _journal.any(func(l: String) -> bool: return "déjà étourdi" in l)
		and _journal.any(func(l: String) -> bool: return "fin de l'étourdissement par « essai »" in l and "de vie perdue pendant" in l),
		"au journal : le coup, l'ennemi, la durée, le refus, puis la vie perdue pendant")
	combat._recharges.clear()
	combat.lancer("blocage")
	await physics_frame
	_verifier(combat.bouclier_leve() and not CoupDore.toucher(_joueur, "essai paré", "un ennemi", combat.bouclier_leve())
		and not Etourdissement.est_etourdi(_joueur), "paré : rien")
	combat.interrompre()
	for i in 90:
		await physics_frame
	var personnage: Personnage = root.get_node("Joueur").personnage
	personnage.immortel = true
	_verifier(CoupDore.toucher(_joueur, "essai immortel", "un ennemi", false) and Etourdissement.est_etourdi(_joueur),
		"/immortel protège de la mort, pas de l'étourdissement")
	personnage.immortel = false
	for i in 100:
		await physics_frame
	# Dispersion du Tisseombre (tisseombre.gd, disperse()) : rien.
	var facon_avant: Node = combat.facon
	var disperse := GDScript.new()
	disperse.source_code = "extends Node\nfunc disperse() -> bool:\n\treturn true\n"
	disperse.reload()
	var fausse := Node.new()
	fausse.set_script(disperse)
	combat.facon = fausse
	_verifier(not CoupDore.toucher(_joueur, "essai dispersé", "un ennemi", false) and not Etourdissement.est_etourdi(_joueur)
		and _journal.any(func(l: String) -> bool: return "« essai dispersé »" in l and "Dispersion" in l), "en Dispersion : rien, et le journal le dit")
	combat.facon = facon_avant
	fausse.free()


# La touche pressée [param avant] secondes avant la fin (négatif : après), par le chemin des
# vraies touches ; puis un coup doré SUIVANT_S après la fin.
const SUIVANT_S := 0.27

func _la_touche_pendant() -> void:
	print("\n-- La touche pressée pendant l'étourdissement --")
	var combat := _joueur.get_node("CombatJoueur")
	_verifier(combat._touches != null, "les touches retenues sont là (touches_retenues.gd)")
	if combat._touches == null:
		return
	for id: String in ["blocage", "dash"]:
		for avant: float in [1.0, 0.3, 0.1, 0.02, 0.0, -0.1, -0.2]:
			combat.interrompre()
			combat._recharges.clear()
			combat.stats.restaurer_mana(100000)
			for i in 150:
				await physics_frame
			_joueur.global_position = Vector3(0.0, 0.1, 0.0)
			_joueur.velocity = Vector3.ZERO
			for i in 5:
				await physics_frame
			CoupDore.toucher(_joueur, "premier", "un ennemi", false)
			var etat: Node = _joueur.get_node("Etourdissement")
			var presse := false
			var apres := 0.0
			while apres < SUIVANT_S:
				if not presse and (etat.restant <= avant if avant > 0.0 else etat.restant <= 0.0 and apres >= -avant):
					presse = true
					combat._touches.presser(id)
				await physics_frame
				if etat.restant <= 0.0:
					apres += 1.0 / 60.0
			var quand := "%.2f s %s la fin" % [absf(avant), "après" if avant < 0.0 else "avant"]
			var parti := Vector2(_joueur.global_position.x, _joueur.global_position.z).length()
			var sauve: bool = combat.bouclier_leve() and not CoupDore.toucher(_joueur, "second", "un ennemi", false) if id == "blocage" else parti > 0.3
			var texte := "%s pressé %s : %s" % [id, quand, ("second coup paré" if sauve else "second coup pris") if id == "blocage" else "déjà parti de %.1f m au second coup" % parti]
			if avant > 0.5:
				print("       (pressée trop tôt, elle ne compte pas forcément) " + texte)
			else:
				_verifier(sauve, texte)
	combat.interrompre()
	combat._recharges.clear()
	for i in 150:
		await physics_frame


func _la_zone(monde: Node3D) -> void:
	print("\n-- Une zone dorée --")
	for ou: Array in [["dedans", Vector3(0.0, 0.1, 0.0), true], ["dehors", Vector3(9.0, 0.1, 0.0), false]]:
		_joueur.global_position = ou[1]
		for i in 5:
			await physics_frame
		var effet: Node3D = load("res://scenes/effets_zone/annonce.tscn").instantiate()
		effet.geste = "parer"
		monde.add_child(effet)
		var rond: Array = effet.rond(3.0)
		effet.annoncer(Transform3D.IDENTITY, rond[0], rond[1], Vector3.ZERO)
		effet.frapper()
		_verifier(Etourdissement.est_etourdi(_joueur) == ou[2], "%s, la zone qui frappe %s" % [ou[0], "l'étourdit" if ou[2] else "ne fait rien"])
		effet.queue_free()
		for i in 100:
			await physics_frame


# Un signe qui suit sa cible (annonce.gd, sous()) n'est pas l'endroit frappé : il n'étourdit
# pas seul, c'est le coup (le tranchant du roi du tumulus, par exemple) qui le décide.
func _le_signe_qui_suit(monde: Node3D) -> void:
	print("\n-- Un signe doré qui suit le héros --")
	_joueur.global_position = Vector3(0.0, 0.1, 0.0)
	for i in 5:
		await physics_frame
	var signe: Node3D = load("res://scripts/effets_zone/annonce.gd").sous(monde, "pierre", _joueur, Vector3(6.0, 0.0, 0.0))
	signe.frapper()
	_verifier(not Etourdissement.est_etourdi(_joueur), "le signe tombe sur lui : rien, le coup décide")
	signe.queue_free()
	for i in 10:
		await physics_frame


func _les_autres_cartes(monde: Node3D) -> void:
	print("\n-- Les autres cartes --")
	_verifier(Catalogue.systeme_actif(CoupDore.SYSTEME), "carte d'essai (grand siège et combat final compris) : allumé")
	for carte: String in ["", "jeanzantest"]:
		var nom := "la carte de jeu" if carte == "" else carte
		Catalogue.choisir_reglages(carte)
		_verifier(not Catalogue.systeme_actif(CoupDore.SYSTEME), "%s : éteint" % nom)
		var lignes := _journal.size()
		_joueur.global_position = Vector3(0.0, 0.1, 0.0)
		for i in 5:
			await physics_frame
		_verifier(not CoupDore.toucher(_joueur, "essai ailleurs", "un ennemi", false) and not Etourdissement.est_etourdi(_joueur),
			"%s : un coup doré non paré n'étourdit pas" % nom)
		var effet: Node3D = load("res://scenes/effets_zone/annonce.tscn").instantiate()
		effet.geste = "parer"
		monde.add_child(effet)
		var rond: Array = effet.rond(3.0)
		effet.annoncer(Transform3D.IDENTITY, rond[0], rond[1], Vector3.ZERO)
		effet.frapper()
		_verifier(not Etourdissement.est_etourdi(_joueur), "%s : une zone dorée qui frappe n'étourdit pas" % nom)
		_verifier(_journal.size() == lignes, "%s : rien de plus au journal" % nom)
		effet.queue_free()
		for i in 10:
			await physics_frame
	Catalogue.choisir_reglages("essai")

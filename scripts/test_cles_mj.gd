extends SceneTree
## =============================================================================
## test_cles_mj.gd — Les clés des maîtres du jeu (cles_mj.gd)
## =============================================================================
##   godot --headless --path . -s res://scripts/test_cles_mj.gd
## Aucune clé n'est dans le dépôt : ce test crée les siennes en mémoire, et ne les
## écrit que dans son dossier jetable. La vraie liste (data/cles_mj.json) n'est que lue.

const ClesMJ := preload("res://scripts/cles_mj.gd")
const Commandes := preload("res://scripts/commandes_terminal.gd")
const Cartes := preload("res://scripts/cartes.gd")
const DOSSIER := "user://test_cles_mj"
const TAILLE_ESSAI := 2048  # plus court que la vraie : le test va plus vite
const FAUSSE := "essai_cles_mj_fausse"

var _echecs := 0
var _journal: Array = []


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	if not condition:
		_echecs += 1


func _lancer() -> void:
	print("=== test_cles_mj ===")
	root.get_node("Debug").ligne_notee.connect(func(ligne: String) -> void: _journal.append(ligne))
	DirAccess.make_dir_recursive_absolute(DOSSIER)
	for f: String in DirAccess.get_files_at(DOSSIER):
		DirAccess.remove_absolute(DOSSIER.path_join(f))
	var crypto := Crypto.new()
	var a := crypto.generate_rsa(TAILLE_ESSAI)
	var b := crypto.generate_rsa(TAILLE_ESSAI)
	var c := crypto.generate_rsa(TAILLE_ESSAI)  # dans aucune liste
	var ligne_a := _ligne("essai-a", a)
	var ligne_b := _ligne("essai-b", b)

	_la_liste(a, ligne_a, ligne_b)
	_le_defi(a, b, c, ligne_a)
	_la_garde_des_essais()
	_a_blanc(ligne_a, ligne_b)
	_verrou_allume(a, ligne_a, ligne_b)
	_les_objets(a, c, ligne_a, ligne_b)
	_creer_une_cle()
	_jamais_la_cle([a, b, c])
	await _chaque_commande_classee()
	_chaque_appel_dit_son_origine()

	print("--- %s ---" % ("TOUT EST VERT" if _echecs == 0 else "%d ECHEC(S)" % _echecs))
	quit(0 if _echecs == 0 else 1)


func _ligne(pseudo: String, cle: CryptoKey, etat := "active") -> Dictionary:
	return {"pseudo": pseudo, "date": "2026-12-31", "etat": etat, "cle": cle.save_to_string(true)}


func _la_liste(a: CryptoKey, ligne_a: Dictionary, ligne_b: Dictionary) -> void:
	var lue: Variant = JSON.parse_string(FileAccess.get_file_as_string(ClesMJ.LISTE))
	_verifier(lue is Dictionary and lue.get("mj") is Array, "la liste publique se lit")
	var vraie := ClesMJ.Verificateur.new(lue.get("mj", []) if lue is Dictionary else [])
	_verifier(vraie.erreurs.is_empty() and vraie.lignes.size() <= ClesMJ.MJ_ATTENDUS,
		"chaque ligne de la vraie liste est bonne, %d au plus %s" % [ClesMJ.MJ_ATTENDUS, vraie.erreurs])
	_verifier(not "PRIVATE" in FileAccess.get_file_as_string(ClesMJ.LISTE), "aucune clé privée dans la liste")
	var privee := ligne_a.duplicate()
	privee["cle"] = a.save_to_string(false)
	var mauvaises := [privee, {"pseudo": "a b", "date": "2026-12-31", "cle": ligne_b["cle"]},
		{"pseudo": "sans-date", "cle": ligne_b["cle"]}, ligne_b, ligne_b]
	var v := ClesMJ.Verificateur.new(mauvaises)
	_verifier(v.lignes.size() == 1 and v.erreurs.size() == 4,
		"clé privée, pseudo illisible, date absente et doublon sont écartés (%s)" % [v.erreurs])


func _le_defi(a: CryptoKey, b: CryptoKey, c: CryptoKey, ligne_a: Dictionary) -> void:
	var v := ClesMJ.Verificateur.new([ligne_a])
	_verifier(ClesMJ.defi(a, v) == "essai-a", "la clé de la liste ouvre le mode MJ")
	_verifier(ClesMJ.defi(c, v) == "", "une clé hors de la liste ne l'ouvre pas")
	_verifier(ClesMJ.defi(b, ClesMJ.Verificateur.new([])) == "", "une liste vide n'ouvre rien")
	var publique := CryptoKey.new()
	publique.load_from_string(ligne_a["cle"], true)
	_verifier(ClesMJ.defi(publique, v) == "", "une clé publique seule ne signe pas")
	var hier := ClesMJ.DEFI.to_utf8_buffer() + Crypto.new().generate_random_bytes(32)
	var signature := ClesMJ.signer(a, hier)
	var aujourd_hui := ClesMJ.DEFI.to_utf8_buffer() + Crypto.new().generate_random_bytes(32)
	_verifier(v.reconnait(hier, signature, true) == "essai-a" and v.reconnait(aujourd_hui, signature, true) == "",
		"une vieille signature rejouée sur un nouveau défi est refusée")
	var perdue := ClesMJ.Verificateur.new([_ligne("essai-a", a, "perdue")])
	_verifier(ClesMJ.defi(a, perdue) == "" and perdue.reconnait(hier, signature, false) == "essai-a",
		"une clé « perdue » n'ouvre plus le mode MJ, mais ses signatures restent lisibles")


func _la_garde_des_essais() -> void:
	_verifier(not ClesMJ.permis_d_essai(SceneTree.new()), "une partie ouverte normalement (boucle sans script) refuse la clé d'essai")
	_verifier(not ClesMJ.permis_d_essai(null), "sans boucle, refusée aussi")
	_verifier(ClesMJ.permis_d_essai(self), "ce script de test peut la poser")


func _a_blanc(ligne_a: Dictionary, ligne_b: Dictionary) -> void:
	_journal.clear()
	_verifier(ClesMJ.poser_pour_essai([ligne_a, ligne_b], DOSSIER, false), "liste d'essai posée, verrou à blanc")
	_verifier(not ClesMJ.est_mj() and not ClesMJ.verrou_allume(), "sans clé sur le PC : mode joueur, verrou à blanc")
	_verifier(ClesMJ.refus("kill", "clavier") == "", "à blanc, /kill passe")
	_verifier(_dans_le_journal("à blanc : aurait refusé /kill (clavier)"), "et le journal dit qu'il aurait été refusé")
	ClesMJ.poser_pour_essai([ligne_a], DOSSIER, true)
	_verifier(not ClesMJ.verrou_allume() and ClesMJ.refus("kill", "clavier") == "",
		"verrou voulu mais un seul MJ dans la liste : il reste à blanc")


func _verrou_allume(a: CryptoKey, ligne_a: Dictionary, ligne_b: Dictionary) -> void:
	ClesMJ.poser_pour_essai([ligne_a, ligne_b], DOSSIER, true)
	_verifier(ClesMJ.verrou_allume() and not ClesMJ.est_mj(), "deux MJ et le verrou voulu : allumé, mode joueur")
	_verifier(ClesMJ.refus("kill", "clavier") == ClesMJ.REFUS, "/kill au clavier : « Réservé aux maîtres du jeu »")
	_verifier(ClesMJ.refus("kill", "porte") == ClesMJ.REFUS, "/kill par la porte MCP : refusé aussi")
	_verifier(ClesMJ.refus("kill", "") == ClesMJ.REFUS, "une origine non dite compte comme le clavier")
	_verifier(ClesMJ.refus(FAUSSE, "clavier") == ClesMJ.REFUS, "une commande non classée est réservée")
	for libre: String in ["aide", "histoire_passer", "stop"]:
		_verifier(ClesMJ.refus(libre, "clavier") == "", "/%s reste libre" % libre)
	_verifier(ClesMJ.refus("kill", "jeu") == "", "le code du jeu lance les siennes")
	var bouton := _un_bouton_livre()
	var nom := bouton.substr(1).get_slice(" ", 0)
	_verifier(bouton != "" and ClesMJ.refus(nom, "bouton", bouton) == "", "un bouton livré marche pour tous : %s" % bouton)
	_verifier(ClesMJ.refus(nom, "clavier", bouton) == ClesMJ.REFUS, "la même ligne tapée au clavier est réservée")
	_verifier(ClesMJ.refus(nom, "bouton", bouton + " 999") == ClesMJ.REFUS, "un bouton qui n'est pas livré, non")
	Commandes.ajouter(FAUSSE, "essai", func(_m: PackedStringArray) -> String: return "partie changée")
	_verifier(Commandes.executer("/" + FAUSSE, "clavier") == ClesMJ.REFUS, "Commandes.executer passe par le verrou")
	_verifier(Commandes.executer("/" + FAUSSE, "jeu") == "partie changée", "et laisse passer le jeu")
	Commandes.oublier(FAUSSE)
	# Le mode MJ : la clé A est sur « ce PC » (le dossier du test).
	a.save(DOSSIER.path_join(ClesMJ.NOM_CLE))
	_journal.clear()
	ClesMJ.poser_pour_essai([ligne_a, ligne_b], DOSSIER, true)
	_verifier(ClesMJ.est_mj() and ClesMJ.pseudo() == "essai-a", "la clé du PC est dans la liste : mode MJ ouvert")
	_verifier(_dans_le_journal("mode MJ ouvert : essai-a"), "le journal le dit")
	_verifier(ClesMJ.refus("kill", "clavier") == "" and _dans_le_journal("commande de MJ : /kill (clavier), par essai-a"),
		"en mode MJ /kill passe, et s'écrit au journal")
	_verifier(ClesMJ.peut_equiper({"id": "x", "mj_seulement": true}), "un objet de MJ s'équipe en mode MJ")


func _les_objets(a: CryptoKey, c: CryptoKey, ligne_a: Dictionary, ligne_b: Dictionary) -> void:
	ClesMJ.poser_pour_essai([ligne_a, ligne_b], DOSSIER, true)
	var partie := "0123456789abcdef0123456789abcdef"
	var bon := ClesMJ.signer_objet("epee:rare:25", {"quantite": 1}, partie)
	_verifier(not bon.is_empty() and bon["mj"] == "essai-a", "en mode MJ, un objet donné est signé")
	_verifier(ClesMJ.examiner_objets([bon], partie)["bons"].size() == 1, "sa signature se vérifie")
	var change: Dictionary = bon.duplicate(true)
	change["valeurs"]["quantite"] = 99
	var rarete: Dictionary = bon.duplicate(true)
	rarete["cle"] = "epee:legendaire:25"
	var sans: Dictionary = bon.duplicate(true)
	sans.erase("signature")
	var etranger: Dictionary = bon.duplicate(true)
	etranger["signature"] = Marshalls.raw_to_base64(ClesMJ.signer(c, ClesMJ.donnees_objet(etranger)))
	var cas := {"une valeur changée": [change, "signature fausse"], "la rareté changée": [rarete, "signature fausse"],
		"sans signature": [sans, "sans signature"], "signé par une clé hors liste": [etranger, "signature fausse"]}
	for nom: String in cas:
		var vu := ClesMJ.examiner_objets([cas[nom][0]], partie)
		_verifier(vu["bons"].is_empty() and vu["de_cote"].size() == 1 and vu["de_cote"][0]["raison"] == cas[nom][1],
			"%s : mis de côté (%s)" % [nom, cas[nom][1]])
	var ailleurs := ClesMJ.examiner_objets([bon], "fedcba9876543210fedcba9876543210")
	_verifier(ailleurs["de_cote"].size() == 1 and ailleurs["de_cote"][0]["raison"] == "venu d'une autre partie",
		"recopié dans une autre partie : mis de côté")
	var double := ClesMJ.examiner_objets([bon, bon.duplicate(true)], partie)
	_verifier(double["bons"].size() == 1 and double["de_cote"][0]["raison"] == "doublon d'un exemplaire",
		"un exemplaire dupliqué : le premier reste, l'autre est mis de côté")
	# Le registre, relu avec la partie.
	# Comme relu d'une partie : JSON, où 1 devient 1.0.
	var fichier: Dictionary = JSON.parse_string(JSON.stringify({"partie": partie, "objets": [bon, change], "de_cote": []}))
	ClesMJ.poser_pour_essai([ligne_a, ligne_b], DOSSIER, false)
	DirAccess.remove_absolute(DOSSIER.path_join(ClesMJ.NOM_CLE))
	ClesMJ.poser_pour_essai([ligne_a, ligne_b], DOSSIER, false)
	_journal.clear()
	ClesMJ.relire(fichier.duplicate(true))
	_verifier(ClesMJ.registre()["objets"].size() == 2 and ClesMJ.registre()["de_cote"].is_empty()
		and _dans_le_journal("à blanc : aurait mis de côté epee:rare:25 (signature fausse)"),
		"à blanc, rien ne bouge : le journal dit ce qui serait mis de côté")
	ClesMJ.poser_pour_essai([ligne_a, ligne_b], DOSSIER, true)
	ClesMJ.relire(fichier.duplicate(true))
	_verifier(ClesMJ.registre()["objets"].size() == 1 and ClesMJ.registre()["de_cote"].size() == 1,
		"verrou allumé : l'objet faux est mis de côté, pas détruit")
	_verifier(ClesMJ.signer_anciens() == ClesMJ.REFUS and ClesMJ.registre()["de_cote"].size() == 1,
		"hors du mode MJ, /mj_signer_anciens ne touche à rien")
	a.save(DOSSIER.path_join(ClesMJ.NOM_CLE))
	ClesMJ.poser_pour_essai([ligne_a, ligne_b], DOSSIER, true)
	ClesMJ.relire(fichier.duplicate(true))
	ClesMJ.signer_anciens()
	var apres := ClesMJ.registre()
	_verifier(apres["de_cote"].is_empty() and ClesMJ.examiner_objets(apres["objets"], partie)["bons"].size() == 2,
		"en mode MJ, /mj_signer_anciens signe une fois ce qui était de côté : rien ne se perd")
	ClesMJ.relire({})
	_verifier(RegEx.create_from_string("^[0-9a-f]{32}$").search(ClesMJ.registre()["partie"]) != null,
		"une vieille partie reçoit un identifiant à sa première ouverture")
	DirAccess.remove_absolute(DOSSIER.path_join(ClesMJ.NOM_CLE))


func _creer_une_cle() -> void:
	ClesMJ.poser_pour_essai([], DOSSIER, false)
	var fait: Dictionary = ClesMJ.creer_cle()
	_verifier(fait["ok"] and str(fait["publique"]).begins_with("-----BEGIN PUBLIC KEY-----"),
		"« Créer ma clé de MJ » rend la clé publique")
	_verifier(FileAccess.file_exists(DOSSIER.path_join(ClesMJ.NOM_CLE)), "la clé privée est rangée dans son dossier, et seulement là")
	var avant := FileAccess.get_file_as_string(DOSSIER.path_join(ClesMJ.NOM_CLE))
	var encore: Dictionary = ClesMJ.creer_cle()
	_verifier(not encore["ok"] and FileAccess.get_file_as_string(DOSSIER.path_join(ClesMJ.NOM_CLE)) == avant,
		"une deuxième fois, la clé existante n'est pas remplacée")
	var cle := CryptoKey.new()
	cle.load(DOSSIER.path_join(ClesMJ.NOM_CLE))
	_journal.append(ClesMJ.etat())
	_journal.append(JSON.stringify(ClesMJ.registre()))
	_journal.append(str(fait["texte"]))
	_jamais_la_cle([cle])


## Ni le journal, ni la partie (le registre), ni ce que répond le chat ne contient la clé
## privée, ni un morceau de 24 signes.
func _jamais_la_cle(cles: Array) -> void:
	_journal.append(ClesMJ.etat())
	_journal.append(JSON.stringify(ClesMJ.registre()))
	var tout := "\n".join(_journal)
	var trouve := "PRIVATE" in tout
	for cle: CryptoKey in cles:
		var corps := "".join(cle.save_to_string(false).split("\n").slice(1, -2))
		var publique := "".join(cle.save_to_string(true).split("\n").slice(1, -2))
		for i in range(0, corps.length() - 24, 24):
			var morceau := corps.substr(i, 24)
			if morceau in tout and not morceau in publique:
				trouve = true
	_verifier(not trouve and not _journal.is_empty(), "aucune clé privée, ni morceau, au journal, dans la partie ou dans le chat (%d lignes lues)" % _journal.size())


func _chaque_commande_classee() -> void:
	var ancienne := current_scene
	change_scene_to_file(Cartes.CARTES["essai"]["scene"])
	for i in 900:
		await process_frame
		if current_scene != null and current_scene != ancienne and current_scene.is_node_ready():
			break
	for i in 60:
		await physics_frame
	var noms: Array = Commandes._table.keys()
	var lisible: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://scripts/bdd/data/chat_lisible.json"))
	if lisible is Dictionary and lisible.get("commandes") is Dictionary:
		noms.append_array(lisible["commandes"].keys())
	var sans := []
	for nom: String in noms:
		if ClesMJ.classe(nom) == "" and nom not in sans:
			sans.append(nom)
	_verifier(noms.size() > 30 and sans.is_empty(),
		"chaque commande (%d) est classée dans data/commandes_mj.json %s" % [noms.size(), sans])
	var lu: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(ClesMJ.CLASSEMENT))
	var deux := (lu.get("libre", []) as Array).filter(func(n: Variant) -> bool: return n in lu.get("mj", []))
	_verifier(deux.is_empty(), "aucune n'est à la fois libre et de MJ %s" % [deux])


## Chaque appel du registre, dans le code du jeu, dit d'où il vient.
func _chaque_appel_dit_son_origine() -> void:
	var muets := []
	var appel := RegEx.create_from_string("Commandes\\.(executer|appeler)\\(([^()]|\\([^()]*\\))*\\)|_commandes\\(\\)\\.executer\\(([^()]|\\([^()]*\\))*\\)")
	var origine := RegEx.create_from_string(",\\s*(\"(clavier|porte|bouton|jeu)\"|guichet)\\s*\\)$")
	for chemin: String in _scripts("res://scripts"):
		if chemin.get_file().begins_with("test_"):
			continue
		var texte := FileAccess.get_file_as_string(chemin)
		for m: RegExMatch in appel.search_all(texte):
			if origine.search(m.get_string()) == null:
				muets.append("%s : %s" % [chemin.get_file(), m.get_string().left(60)])
	_verifier(muets.is_empty(), "chaque appel de Commandes.executer / appeler donne son origine %s" % [muets])


func _scripts(dossier: String) -> Array:
	var liste := []
	for f: String in DirAccess.get_files_at(dossier):
		if f.ends_with(".gd"):
			liste.append(dossier.path_join(f))
	for d: String in DirAccess.get_directories_at(dossier):
		liste.append_array(_scripts(dossier.path_join(d)))
	return liste


func _un_bouton_livre() -> String:
	var lue: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(ClesMJ.BOUTONS))
	for carte: String in lue["listes"]:
		for l: Dictionary in lue["listes"][carte]["lignes"]:
			if str(l.get("commande", "")).begins_with("/"):
				return str(l["commande"])
	return ""


func _dans_le_journal(texte: String) -> bool:
	return _journal.any(func(l: String) -> bool: return texte in l)

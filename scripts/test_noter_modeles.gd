extends SceneTree
## =============================================================================
## test_noter_modeles.gd — Noter les modèles : le suivant arrive, rien ne se perd, aucun sort ne part
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_noter_modeles.gd
## Les notes et leur fichier, l'ordre propre à chaque joueur, puis la vraie fenêtre, avec de vraies touches,
## sur quatre modèles du jeu, un absent et un abîmé. Code 1 si échec.

const Notes := preload("res://scripts/galerie/notes_des_modeles.gd")
const Liste := preload("res://scripts/galerie/modeles_a_noter.gd")
const Fenetre := preload("res://scripts/galerie/fenetre_noter.gd")
const Exposition := preload("res://scripts/galerie/exposition.gd")
const Contenu := preload("res://scripts/dossier_de_test_contenu.gd")
const ICI := "user://essai_notes"
const BONS := ["armes_heros/epee", "armes_heros/hache", "creatures/garlon/garlon_monte", "objets/coffre_chene"]


## Le jeu derrière : ce qui lui parvient malgré la fenêtre.
class Derriere extends Node:
	var recu := 0
	var tours := 0
	func _unhandled_input(evenement: InputEvent) -> void:
		recu += int(evenement is InputEventKey)
	func _unhandled_key_input(_evenement: InputEvent) -> void:
		recu += 1
	func _physics_process(_delta: float) -> void:
		tours += 1


var _nb := 0
var _echecs := 0
var _journal: Array[String] = []
var _fenetre: Fenetre


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(ok: bool, texte: String) -> void:
	_nb += 1
	_echecs += int(not ok)
	print("[OK] " if ok else "[ECHEC] ", texte)


func _lancer() -> void:
	print("=== Noter les modèles ===")
	root.get_node("Debug").ligne_notee.connect(func(l: String) -> void: _journal.append(l))
	_nettoyer()
	DirAccess.make_dir_recursive_absolute(ICI)
	Notes.chemin = ICI + "/notes.json"
	_le_fichier()
	_l_ordre()
	_la_vraie_liste()
	_les_boss()
	_nettoyer_les_notes()
	await _la_fenetre()
	_l_archive()
	_nettoyer()
	print("=== %d vérifications, %d échec(s) ===" % [_nb, _echecs])
	quit(1 if _echecs > 0 else 0)


func _nettoyer() -> void:
	_nettoyer_les_notes()
	DirAccess.remove_absolute(ICI)


func _nettoyer_les_notes() -> void:
	for nom in DirAccess.get_files_at(ICI) if DirAccess.dir_exists_absolute(ICI) else PackedStringArray():
		DirAccess.remove_absolute(ICI.path_join(nom))


func _ecrire(chemin: String, texte: String) -> void:
	FileAccess.open(chemin, FileAccess.WRITE).store_string(texte)


# --- Le fichier des notes ----------------------------------------------------------------------------

func _le_fichier() -> void:
	var notes := Notes.new()
	_verifier(notes.note("a") == -1, "sans fichier, aucune note")
	_verifier(notes.noter("a", 0) and notes.noter("b", 9) and notes.passer("c"), "trois réponses s'écrivent")
	var graine := notes.graine
	notes = Notes.new()
	_verifier(notes.note("a") == 0 and notes.note("b") == 9 and notes.passes.has("c"), "relues : 0 et 9, et le modèle passé")
	_verifier(notes.graine == graine, "l'ordre du joueur est gardé (graine)")
	notes.noter("a", 4)
	notes.noter("c", 5)
	notes = Notes.new()
	_verifier(notes.note("a") == 4 and notes.note("c") == 5 and not notes.passes.has("c"), "une note se corrige ; un modèle passé puis noté n'est plus passé")
	_verifier(not FileAccess.file_exists(Notes.chemin + ".tmp"), "aucun brouillon ne reste")
	# Coupé en pleine écriture, ou abîmé : le secours prend la suite, le mauvais fichier est gardé à côté.
	_ecrire(Notes.chemin + ".tmp", '{"notes": {"a"')
	_verifier(Notes.new().note("a") == 4, "un brouillon coupé ne change rien")
	_ecrire(Notes.chemin, '{"notes": {"a"')
	notes = Notes.new()
	_verifier(notes.note("a") == 4 and notes.note("b") == 9, "fichier abîmé : le secours est lu")
	_verifier(Array(DirAccess.get_files_at(ICI)).any(func(n: String) -> bool: return ".illisible-" in n), "le fichier abîmé est gardé à côté")
	notes.noter("d", 1)
	# Deux jeux ouverts ensemble.
	var un := Notes.new()
	var deux := Notes.new()
	un.noter("un", 1)
	deux.noter("deux", 2)
	notes = Notes.new()
	_verifier(notes.note("un") == 1 and notes.note("deux") == 2 and notes.note("d") == 1, "deux jeux ouverts : les deux notes restent")
	_ecrire(Notes.chemin, '{"version": 1, "graine": 7, "notes": {"x": {"note": 12}, "y": 3, "z": {"note": 6}}, "passes": []}')
	notes = Notes.new()
	_verifier(notes.note("x") == -1 and notes.note("y") == -1 and notes.note("z") == 6, "une ligne mal formée est ignorée, les autres restent")


func _l_ordre() -> void:
	var tous: Array[Dictionary] = []
	for i in 200:
		tous.append({"id": "m%d" % i, "tour": 1 + i % 3})
	var ids := func(graine: int, liste: Array[Dictionary]) -> Array:
		var copie := liste.duplicate()
		Liste.ranger(copie, graine)
		return copie.map(func(m: Dictionary) -> String: return m["id"])
	_verifier(ids.call(5, tous) == ids.call(5, tous), "même joueur, même ordre")
	_verifier(ids.call(5, tous) != ids.call(6, tous), "un autre joueur, un autre ordre")
	var rangee := tous.duplicate()
	Liste.ranger(rangee, 5)
	_verifier(range(1, 200).all(func(i: int) -> bool: return rangee[i - 1]["tour"] <= rangee[i]["tour"]), "le premier tour passe avant le deuxième")
	var plus: Array[Dictionary] = tous.duplicate()
	plus.append({"id": "nouveau", "tour": 2})
	var avec: Array = ids.call(5, plus)
	avec.erase("nouveau")
	_verifier(avec == ids.call(5, tous), "un modèle ajouté ne déplace pas les autres")


func _la_vraie_liste() -> void:
	var lue: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Liste.LISTE))
	var vus := {}
	var mauvais := []
	for m: Dictionary in lue["modeles"]:
		if vus.has(m["id"]) or m["auteur"] == "" or m["licence"] == "" or not ResourceLoader.exists(m["chemin"]) or not m["categorie"] in lue["categories"]:
			mauvais.append(m["id"])
		vus[m["id"]] = true
	_verifier(vus.size() > 100 and mauvais.is_empty(), "la liste du jeu : %d modèles, chacun un nom unique, un auteur, une licence, un fichier (%s)" % [vus.size(), mauvais.slice(0, 5)])
	var liste := Liste.new(3)
	_verifier(liste.modeles.size() == vus.size() and liste.familles.size() > 3 and liste.dans_le_paquet > 0,
		"sans le paquet : ceux du jeu seulement, et le nombre des autres (%d)" % liste.dans_le_paquet)


# --- La fenêtre ------------------------------------------------------------------------------------------

func _la_fenetre() -> void:
	var derriere := Derriere.new()
	root.add_child(derriere)
	var exposition := Exposition.new(JSON.parse_string(FileAccess.get_file_as_string("res://scripts/bdd/data/galerie.json")))
	root.add_child(exposition)
	_ecrire(ICI + "/abime.glb", "glTF, mais non")
	await _ouvrir(exposition)
	_verifier(paused and root.disable_3d and _fenetre.is_in_group("fenetres_ouvertes"), "ouverte : le jeu attend et ne se dessine plus")
	var premier := _nom()
	_verifier(premier == "m0" and _fenetre.plateau.modele != null, "le premier modèle est là")
	_verifier(_fenetre._aide.visible and _fenetre._aide.find_children("*", "Label", true, false).size() >= 14, "la première fois, elle explique")
	await _taper(KEY_7, true)
	_verifier(Notes.new().note("m0") == 7, "la touche 7 note, et c'est écrit tout de suite")
	_verifier(_nom() == "m3", "le suivant arrive seul ; l'absent (m1) et l'abîmé (m2) sont sautés : %s" % _nom())
	_verifier(_dit("sauté : m1") and _dit("sauté : m2"), "les deux sautés sont au journal")
	_verifier(_dit("note 7/9 : m0"), "la note est au journal")
	_verifier(not _fenetre._aide.visible and _fenetre._liste_vue.get_item_text(0).begins_with("7  ·  "), "l'aide se referme, et la liste montre la note")
	_verifier(_mailles() == 1, "un seul modèle sur le plateau")
	await _taper(KEY_KP_0, true)
	_verifier(Notes.new().note("m3") == 0 and _nom() == "m4", "le 0 du pavé numérique note aussi")
	# Un cavalier : sa maille au repos n'a pas la taille de sa pose. Il tient sur le socle une fois en selle.
	var haut := Fenetre.Plateau.mesurer(_fenetre.plateau.modele).size.y
	_verifier(haut > 1.5 and haut < 2.06 and _fenetre.plateau._pivot.visible, "un corps est cadré dans sa pose : %.2f m sur 2" % haut)
	# Clavier suisse : la touche est à sa place, le caractère peut changer (Maj donne « + »).
	await _taper(KEY_LEFT)
	_verifier(_nom() == "m3" and "Suivant" in _fenetre._apres.text and _fenetre._chiffres[0].button_pressed, "retour en arrière : la note donnée est montrée")
	await _taper(KEY_LEFT)
	_verifier(_nom() == "m0", "encore : les modèles sautés le restent")
	await _taper(KEY_2, true, KEY_QUOTEDBL)
	_verifier(Notes.new().note("m0") == 2 and _nom() == "m4", "la note se corrige, et on revient au premier sans note")
	await _taper(KEY_RIGHT)
	_verifier(_nom() == "m5" and Notes.new().passes.has("m4") and Notes.new().note("m4") == -1, "passer : aucune note, et le suivant")
	# Deux fois la même touche, plus vite que le modèle suivant n'arrive.
	_envoyer(KEY_5)
	_envoyer(KEY_5)
	await _calme()
	_verifier(Notes.new().note("m5") == 5 and Notes.new().note("m4") == -1 and _nom() == "m4", "une double frappe ne note pas le suivant ; le modèle passé revient à la fin")
	_verifier(derriere.recu == 0 and derriere.tours == 0, "le jeu derrière n'a reçu aucune touche et n'a pas bougé")
	await _taper(KEY_ESCAPE)
	_verifier(not _fenetre.est_ouverte() and not paused and not root.disable_3d and _mailles() == 0, "Échap ferme : le jeu reprend, le modèle est libéré")
	_envoyer(KEY_3)
	await process_frame
	_verifier(derriere.recu > 0 and Notes.new().note("m4") == -1, "fermée, elle ne prend plus aucune touche")
	# Le jeu se rouvre : une fenêtre neuve, le même fichier.
	_fenetre.free()
	await _ouvrir(exposition)
	_verifier(_nom() == "m4" and _fenetre._compte.text == "3 notés sur 6", "rouverte : on reprend au premier sans note, %s" % _fenetre._compte.text)
	await _taper(KEY_9, true)
	_verifier(_fenetre.rang == -1 and "Merci" in _fenetre._nom.text, "tout est noté : elle le dit")
	await _trier()
	_fenetre.filtrer(Fenetre.Filtre.A_NOTER)
	await _taper(KEY_1)
	_verifier(Notes.new().notes.size() == 4 and _fenetre._vide.visible, "plus rien à noter : une touche de plus ne note rien, et elle le dit")
	_fenetre.free()
	_verifier(not paused and not root.disable_3d, "retirée ouverte, elle rend le jeu")
	exposition.free()
	derriere.free()


# m0 : 2, m3 : 0, m5 : 5 et m4 : 9 sont notés ; m1 et m2 sont sautés.
func _trier() -> void:
	_fenetre.filtrer(Fenetre.Filtre.PREFERES)
	await _calme()
	_verifier(_fenetre.courants.size() == 1 and _nom() == "m4", "mes préférés : ceux notés 8 ou 9")
	_fenetre.filtrer(Fenetre.Filtre.TOUS)
	_fenetre.choisir_la_famille("Bêtes")
	await _calme()
	_verifier(_fenetre.courants.size() == 2 and "2 notés sur 2" in (_fenetre._familles.get_child(1) as Button).text, "une famille, et son compte")
	_verifier(Notes.new().ou == {"famille": "Bêtes", "filtre": 0}, "la famille regardée est retenue pour la prochaine fois")
	_fenetre.choisir_la_famille("")
	_fenetre.recherche.grab_focus()
	_fenetre.recherche.text = "modele 3"
	_fenetre._refaire_la_liste()
	await _calme()
	_verifier(_fenetre.courants.size() == 1 and _nom() == "m3", "la recherche ignore les accents")
	_envoyer(KEY_8)
	await process_frame
	_verifier(Notes.new().note("m3") == 0, "pendant qu'on cherche, un chiffre ne note pas")
	_fenetre.recherche.text = ""
	_fenetre.recherche.release_focus()
	_fenetre._refaire_la_liste()


# Chez les joueurs, un boss attend sa quête ; fini une fois, il reste, même la partie effacée.
func _les_boss() -> void:
	var boss := Liste.new(1).modeles.filter(func(m: Dictionary) -> bool: return m.get("quete", "") == "13_la_dame_du_lac")
	var liste := Liste.new(1, {})
	_verifier(not boss.is_empty() and liste.caches >= boss.size() and not liste.modeles.any(func(m: Dictionary) -> bool: return m.has("quete")),
		"%d boss pas encore rencontrés sont cachés" % liste.caches)
	var notes := Notes.new()
	notes.voir(["13_la_dame_du_lac"])
	liste = Liste.new(1, Notes.new().vues)
	_verifier(boss.all(func(b: Dictionary) -> bool: return liste.modeles.any(func(m: Dictionary) -> bool: return m["id"] == b["id"])),
		"sa quête finie une fois, Cethiel se montre, et c'est gardé avec les notes")


func _ouvrir(exposition: Node3D) -> void:
	_fenetre = Fenetre.new(exposition, exposition.reglages)
	root.add_child(_fenetre)
	_fenetre.notes = Notes.new()
	_fenetre.liste = Liste.new(1)
	var modeles: Array[Dictionary] = []
	var chemins := ["res://assets/%s.glb" % BONS[0], "res://assets/absent.glb", ICI + "/abime.glb", "res://assets/%s.glb" % BONS[1],
		"res://assets/%s.glb" % BONS[2], "res://assets/%s.glb" % BONS[3]]
	for i in chemins.size():
		modeles.append({"id": "m%d" % i, "nom": "Modèle %d" % i, "auteur": "Quelqu'un", "licence": "CC0", "categorie": "Objets" if i < 4 else "Bêtes", "tour": 1, "chemin": chemins[i]})
	_fenetre.liste.modeles = modeles
	_fenetre.liste.familles.assign(["Bêtes", "Objets"])
	_fenetre.ouvrir()
	await _calme()


func _nom() -> String:
	return _fenetre.courants[_fenetre.rang]["id"] if _fenetre.rang >= 0 else ""


func _mailles() -> int:
	return _fenetre.plateau._pivot.get_child_count()


func _dit(morceau: String) -> bool:
	return _journal.any(func(l: String) -> bool: return morceau in l)


# Jusqu'à ce qu'un modèle soit là, et assez longtemps pour qu'une note compte.
func _calme() -> void:
	var debut := Time.get_ticks_msec()  # le vrai temps : sans fenêtre, les images filent
	while Time.get_ticks_msec() - debut < 20000:
		await process_frame
		if not _fenetre.est_ouverte() or _fenetre.rang < 0 or _fenetre._repond():
			return
	_verifier(false, "aucun modèle au bout de vingt secondes")


func _envoyer(physique: Key, caractere := KEY_NONE) -> void:
	for enfonce in [true, false]:
		var touche := InputEventKey.new()
		touche.physical_keycode = physique
		touche.keycode = caractere if caractere != KEY_NONE else physique
		touche.pressed = enfonce
		root.push_input(touche)


func _taper(physique: Key, _note := false, caractere := KEY_NONE) -> void:
	_envoyer(physique, caractere)
	await _calme()


# --- L'archive des testeurs --------------------------------------------------------------------------------

func _l_archive() -> void:
	var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://scripts/bdd/data/dossier_de_test.json"))
	var q := {"seance": {"id": "1_1", "debut": 1, "vu": 2, "journal": "", "messages_depuis": 0, "cartes": [], "morts": 0, "sauvegarde": "", "version": "essai"},
		"suites": [], "coupee": false, "d": d, "infos": "", "discord": "", "secrets": {}, "journaux": ICI, "messages": ICI + "/rien", "notes": Notes.chemin,
		"sorties": [ProjectSettings.globalize_path(ICI)], "jeu": "Essai", "testeur": "00000000", "stop": [false], "quand": 1, "limite_ms": 4000}
	var fait := Contenu.composer(q)
	var zip := ZIPReader.new()
	_verifier(fait["erreur"] == "" and zip.open(fait["chemins"][0]) == OK, "l'archive se fait")
	_verifier("notes.json" in zip.get_files() and zip.read_file("notes.json").get_string_from_utf8() == FileAccess.get_file_as_string(Notes.chemin),
		"l'archive contient le fichier des notes, tel quel")
	zip.close()

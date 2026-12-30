extends SceneTree
## =============================================================================
## test_journal_garde.gd — Tout ce qui agit laisse une trace au journal
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_journal_garde.gd
## 1. Le garde : chaque script du jeu (hors tests) qui joue un son, change de carte,
##    écrit sur le disque ou lit les touches écrit aussi au journal (Debug.noter et
##    les siens, Punitions.noter, push_error...), ou il est dans EXCEPTIONS avec sa
##    raison. Une exception qui n'a plus lieu d'être fait échouer aussi : la liste
##    reste courte et vraie.
## 2. Ce que debug_evenements.gd note pour tous, essayé en jouant : un son hors de
##    la table, du début à la fin, et un bouton pressé.
## 3. Le prix : un regard de debug_evenements.gd avec 200 sons et 200 boutons.

## Ce qu'un script fait qui doit se lire au journal.
const ACTIONS := {
	"son": "AudioStreamPlayer",
	"carte": "change_scene_to",
	"disque": "FileAccess\\.open\\([^)]*WRITE|ResourceSaver\\.save|DirAccess\\.remove",
	"touches": "func _(unhandled_|unhandled_key_|shortcut_)?input\\(|func _gui_input\\(",
}
## Ce qui écrit au journal.
const ECRIT := "\\b\\w*noter\\w*\\s*\\(|\\b(raconter|annoncer_attaque|annoncer_coup|annoncer_soin|info|attention|erreur|push_error|push_warning|printerr)\\s*\\(|ligne_notee|Punitions\\.|/root/Debug|\\bDebug\\."
## Script -> pourquoi il n'écrit rien lui-même. Courte, et chaque ligne justifiée.
const EXCEPTIONS := {
	"res://scripts/sons_jeu.gd": "ses sons passent par sons.gd, qui les compte chaque minute",
	"res://scripts/carte_heritiere.gd": "pour les tests seulement",
	"res://scripts/partie_ancienne.gd": "pour les tests seulement",
	"res://scripts/gestes_longue_vue.gd": "pour les tests seulement : ses gestes sont ceux du joueur, notés ailleurs",
	"res://scripts/case_objet.gd": "clic droit : émet utilise, noté par qui s'en sert (butin_joueur.gd, fenetre_marchand.gd...)",
	"res://scripts/case_sort_libre.gd": "clic droit : émet pose_demandee, noté par pose_de_sort.gd",
	"res://scripts/case_talent.gd": "clic droit : émet pose_demandee ou reprise_demandee, notés par pose_de_sort.gd et panneau_talents.gd",
	"res://scripts/emplacement_sort.gd": "clic droit : émet vidage_demande ; hud.gd note le refus, pose_de_sort.gd la case vidée",
	"res://scripts/compteur_cartes.gd": "clic ou R : ouvre ecran_choix.gd, qui dit s'il s'ouvre ou pourquoi non",
	"res://scripts/galerie/panneau.gd": "galerie d'images, hors partie : Échap et la saisie d'un commentaire",
	"res://scripts/coffre_personnel.gd": "F ou clic droit : ouvre fenetre_coffre.gd, qui note l'ouverture et chaque objet rangé ou repris",
	"res://scripts/figure_fantome.gd": "F ou clic droit : émet appele, noté par fantomes_de_la_carte.gd (défi pris ou refusé)",
}
const NOMBRE_MESURE := 200

var _nb := 0
var _echecs := 0
var _lignes: PackedStringArray = []


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	print("=== Garde du journal ===")
	_garder()
	var debug := root.get_node("Debug")
	debug.ligne_notee.connect(func(texte: String) -> void: _lignes.append(texte))
	var module: Node = load("res://scripts/debug_evenements.gd").new()
	root.add_child(module)
	debug._modules["evenements"] = module
	await process_frame
	module.regarder()
	await _essayer_un_son(module)
	await _essayer_un_bouton()
	_mesurer(module)
	debug._modules.erase("evenements")
	module.free()
	print("\nBilan : %d / %d tests réussis" % [_nb - _echecs, _nb])
	quit(1 if _echecs > 0 else 0)


# --- 1. Le garde ---------------------------------------------------------------------

func _garder() -> void:
	var ecrit := RegEx.create_from_string(ECRIT)
	var actions := {}
	for nom: String in ACTIONS:
		actions[nom] = RegEx.create_from_string(ACTIONS[nom])
	var muets: PackedStringArray = []
	var vus := 0
	for chemin in _scripts("res://scripts"):
		var code := _sans_commentaires(FileAccess.get_file_as_string(chemin))
		var fait: PackedStringArray = []
		for nom: String in actions:
			if actions[nom].search(code) != null:
				fait.append(nom)
		vus += 1
		var dit := ecrit.search(code) != null
		if EXCEPTIONS.has(chemin):
			_verifier(not fait.is_empty() and not dit, "exception toujours utile : %s (%s)" % [chemin, EXCEPTIONS[chemin]])
		elif not fait.is_empty() and not dit:
			muets.append("%s (%s)" % [chemin, ", ".join(fait)])
	for chemin: String in EXCEPTIONS:
		_verifier(FileAccess.file_exists(chemin), "l'exception existe encore : " + chemin)
	_verifier(vus > 300, "%d scripts relus" % vus)
	_verifier(muets.is_empty(), "chaque script qui agit écrit au journal%s" % (
		"" if muets.is_empty() else ", sauf :\n          " + "\n          ".join(muets)))


func _scripts(dossier: String) -> PackedStringArray:
	var trouves: PackedStringArray = []
	for sous in DirAccess.get_directories_at(dossier):
		trouves.append_array(_scripts(dossier.path_join(sous)))
	for fichier in DirAccess.get_files_at(dossier):
		if fichier.ends_with(".gd") and not fichier.begins_with("test_") and not fichier.begins_with("bench"):
			trouves.append(dossier.path_join(fichier))
	return trouves


func _sans_commentaires(code: String) -> String:
	var gardees: PackedStringArray = []
	for ligne in code.split("\n"):
		if not ligne.strip_edges().begins_with("#"):
			gardees.append(ligne)
	return "\n".join(gardees)


# --- 2. En jouant --------------------------------------------------------------------

func _essayer_un_son(module: Node) -> void:
	var porteur := Node3D.new()
	porteur.name = "Porteur"
	root.add_child(porteur)
	porteur.global_position = Vector3(3.0, 0.0, -4.0)
	var lecteur := AudioStreamPlayer3D.new()
	lecteur.stream = _bruit()
	lecteur.bus = &"Bruitages"
	porteur.add_child(lecteur)
	lecteur.play()
	await process_frame
	var avant := _lignes.size()
	module.regarder()
	var debut := _cherche("[sons] commence : ", avant)
	_verifier(debut.contains("Porteur") and debut.contains("(3.0, 0.0, -4.0)") and debut.contains("Bruitages"),
		"un son hors de la table commence au journal, sur quoi, où et sur quel bus : « %s »" % debut)
	module.regarder()
	_verifier(_compte("[sons] commence : ", avant) == 1, "une seule ligne tant qu'il joue")
	lecteur.stop()
	module.regarder()
	_verifier(_cherche("[sons] fini : ", avant).contains("Porteur"), "et il finit au journal : « %s »" % _cherche("[sons] fini : ", avant))
	lecteur.play()
	module.regarder()
	porteur.free()
	module.regarder()
	_verifier(_cherche("retiré en jouant", avant) != "", "un son retiré en jouant finit aussi au journal")


func _bruit() -> AudioStreamWAV:
	var flux := AudioStreamWAV.new()
	flux.format = AudioStreamWAV.FORMAT_8_BITS
	flux.mix_rate = 8000
	var donnees := PackedByteArray()
	donnees.resize(8000)
	flux.data = donnees
	flux.loop_mode = AudioStreamWAV.LOOP_FORWARD
	flux.loop_end = 8000
	return flux


func _essayer_un_bouton() -> void:
	var cadre := Control.new()
	cadre.name = "Cadre"
	root.add_child(cadre)
	var bouton := Button.new()
	bouton.text = "Reprendre"
	cadre.add_child(bouton)
	await process_frame
	var avant := _lignes.size()
	bouton.pressed.emit()
	_verifier(_cherche("[bouton] « Reprendre » dans Cadre", avant) != "", "un bouton pressé a sa ligne : « %s »" % _cherche("[bouton]", avant))
	cadre.free()


# --- 3. Le prix ----------------------------------------------------------------------

func _mesurer(module: Node) -> void:
	var debut := Time.get_ticks_usec()
	for i in 100:
		module.regarder()
	var seul := (Time.get_ticks_usec() - debut) / 100.0
	var tas := Node3D.new()
	root.add_child(tas)
	for i in NOMBRE_MESURE:
		tas.add_child(AudioStreamPlayer3D.new())
		tas.add_child(Button.new())
	debut = Time.get_ticks_usec()
	for i in 100:
		module.regarder()
	var charge := (Time.get_ticks_usec() - debut) / 100.0
	tas.free()
	print("        un regard : %.0f µs seul, %.0f µs avec %d sons et %d boutons ; quatre par seconde" % [
		seul, charge, NOMBRE_MESURE, NOMBRE_MESURE])
	_verifier(charge - seul < 1000.0, "le suivi des sons coûte moins d'une milliseconde par regard")


func _cherche(debut: String, depuis: int) -> String:
	for i in range(depuis, _lignes.size()):
		if _lignes[i].contains(debut):
			return _lignes[i]
	return ""


func _compte(debut: String, depuis: int) -> int:
	var n := 0
	for i in range(depuis, _lignes.size()):
		if _lignes[i].contains(debut):
			n += 1
	return n


func _verifier(condition: bool, intitule: String) -> void:
	_nb += 1
	if not condition:
		_echecs += 1
	print(("[OK]    " if condition else "[ECHEC] ") + intitule)

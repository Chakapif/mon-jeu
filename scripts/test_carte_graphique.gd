extends SceneTree
## =============================================================================
## test_carte_graphique.gd — La première ouverture règle l'image d'après la carte graphique
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_carte_graphique.gd

const CarteGraphique := preload("res://scripts/carte_graphique.gd")
const Reglages := preload("res://scripts/reglages_image.gd")
const RelanceRendu := preload("res://scripts/relance_rendu.gd")
const FICHIER := "user://essai_carte_graphique.cfg"

var _echecs := 0
var _journal: Array[String] = []


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	_echecs += int(not condition)


func _a_note(morceau: String) -> bool:
	for ligne in _journal:
		if ligne.contains(morceau):
			return true
	return false


func _lancer() -> void:
	root.get_node("Debug").ligne_notee.connect(func(ligne: String) -> void: _journal.append(ligne))
	_les_cartes()
	_le_rendu()
	await _la_premiere_ouverture()
	await _le_message()
	DirAccess.remove_absolute(FICHIER)
	print("\n%s" % ("TOUT EST OK" if _echecs == 0 else "%d ECHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)


func _les_cartes() -> void:
	var d := CarteGraphique.donnees()
	var ids: Array = Reglages.listes["finesses"].map(func(e: Dictionary) -> String: return e["id"])
	for sorte: Dictionary in d["sortes"]:
		_verifier(sorte["qualite"] in ids, "sorte %s : qualité %s connue des réglages" % [sorte["id"], sorte["qualite"]])
	var cas := [
		["NVIDIA GeForce RTX 3060/PCIe/SSE2", "NVIDIA Corporation", "forte", "entiere", 0],
		["AMD Radeon RX 6700 XT (radeonsi, navi22)", "AMD", "forte", "entiere", 0],
		["Intel(R) Arc(TM) A770 Graphics", "Intel", "forte", "entiere", 0],
		["Mesa Intel(R) UHD Graphics 620 (KBL GT2)", "Intel", "integree", "moyenne", 0],
		["AMD Radeon(TM) Graphics", "ATI Technologies Inc.", "integree", "moyenne", 0],
		["llvmpipe (LLVM 15.0.7, 256 bits)", "Mesa", "logicielle", "legere", 1],
		["ANGLE (Intel, Intel(R) HD Graphics 4000 Direct3D11 vs_5_0 ps_5_0, D3D11)", "Google Inc.", "ancienne", "legere", 1],
	]
	for c: Array in cas:
		var choix := CarteGraphique.decider(c[0], c[1], 16.0, d)
		_verifier(choix["sorte"] == c[2] and choix["qualite"] == c[3] and choix["messages"].size() == c[4],
			"%s : %s, qualité %s, %d message(s)" % [c[0], choix["sorte"], choix["qualite"], choix["messages"].size()])
	var peu := CarteGraphique.decider("NVIDIA GeForce GTX 1060", "NVIDIA", 4.0, d)
	_verifier(peu["qualite"] == "moyenne" and peu["messages"].size() == 1 and peu["messages"][0].contains("4 Go"),
		"4 Go de mémoire : un niveau plus bas, et le jeu le dit (%s)" % " ".join(peu["messages"]))
	var tout_bas := CarteGraphique.decider("llvmpipe", "Mesa", 4.0, d)
	_verifier(tout_bas["qualite"] == "legere" and tout_bas["messages"].size() == 2, "déjà au plus bas : ne descend pas plus, deux messages")
	for texte: String in d["messages"].values():
		_verifier(not texte.to_lower().contains("opengl") and not texte.to_lower().contains("vulkan") and not texte.contains("GPU"),
			"message en mots simples : %s…" % texte.left(40))


func _le_rendu() -> void:
	var projet := ConfigFile.new()
	projet.load("res://project.godot")
	var rendu: String = RelanceRendu.reglages()["rendu"]
	_verifier(projet.get_value("rendering", "renderer/rendering_method.template", "") == rendu,
		"un jeu exporté s'ouvre directement en %s, sans question ni relance" % rendu)
	_verifier(not projet.has_section_key("rendering", "renderer/rendering_method"),
		"depuis les sources, le rendu du lancement ne change pas")
	var choix := RelanceRendu.decider("essai", rendu, PackedStringArray(), PackedStringArray(), "x11", "", RelanceRendu.reglages())
	_verifier(not choix["relancer"], "carte d'essai ouverte dans ce rendu : pas de relance (%s)" % choix["pourquoi"])


func _la_premiere_ouverture() -> void:
	DirAccess.remove_absolute(FICHIER)
	var choix := CarteGraphique.decider("Mesa Intel(R) UHD Graphics 620", "Intel", 16.0, CarteGraphique.donnees())
	var fait := CarteGraphique.ecrire_si_absente(FICHIER, choix, "Mesa Intel(R) UHD Graphics 620")
	var lu := ConfigFile.new()
	lu.load(FICHIER)
	_verifier(lu.get_value("image", "finesses", "") == "moyenne" and fait.contains("première ouverture"),
		"première ouverture : qualité moyenne écrite (%s)" % fait)
	Reglages.chemin_reglages = FICHIER
	var image: Node = Reglages.new()
	root.add_child(image)
	await process_frame
	_verifier(image.choisi("finesses") == "moyenne", "les réglages de l'image la prennent comme un choix")
	_verifier(lu.get_value("image", "ombres", "") == Reglages.listes["depart"]["ombres"] and image.choisi("ombres") == Reglages.listes["depart"]["ombres"],
		"et les ombres d'office (%s), dans le même menu" % lu.get_value("image", "ombres", ""))
	image.choisir("finesses", "entiere")
	image.queue_free()
	await process_frame
	fait = CarteGraphique.ecrire_si_absente(FICHIER, CarteGraphique.decider("llvmpipe", "Mesa", 16.0, CarteGraphique.donnees()), "llvmpipe")
	lu.load(FICHIER)
	_verifier(lu.get_value("image", "finesses", "") == "entiere" and fait.contains("déjà gardée"),
		"le choix du joueur est gardé à l'ouverture suivante (%s)" % fait)
	_verifier(CarteGraphique.ecrire_si_absente("", choix, "x").begins_with("rien"), "sans fichier de réglages : rien d'écrit")


func _le_message() -> void:
	DirAccess.remove_absolute(FICHIER)
	Reglages.chemin_reglages = FICHIER
	CarteGraphique.actif = true
	var accueil := Control.new()
	root.add_child(accueil)
	CarteGraphique.au_lancement(accueil)
	_verifier(_a_note("carte graphique : ") and _a_note("rendu "), "la carte, le pilote et le rendu sont au journal")
	_verifier(_a_note("première ouverture : qualité") or _a_note("déjà gardée"), "la première qualité est au journal")
	_journal.clear()
	CarteGraphique.au_lancement(accueil)
	_verifier(not _a_note("carte graphique : "), "revenir à l'accueil ne refait rien")
	var panneau := CarteGraphique._panneau(PackedStringArray(["Un message."]), root.get_node("Debug"))
	accueil.add_child(panneau)
	await process_frame
	(panneau.find_child("Compris", true, false) as Button).pressed.emit()
	await process_frame
	_verifier(not is_instance_valid(panneau) and _a_note("bouton « Compris »"), "« Compris » ferme le message et l'écrit au journal")
	accueil.queue_free()

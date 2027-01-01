extends SceneTree
## =============================================================================
## test_annonce_talents.gd — L'arbre a changé : une vieille partie le lit à l'écran, une fois
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_annonce_talents.gd

const Joueur := preload("res://scripts/joueur.gd")
const Annonce := preload("res://scripts/annonce_talents.gd")

var _echecs := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(ok: bool, texte: String) -> void:
	print("[OK]    " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1


func _lancer() -> void:
	print("=== L'annonce des talents ===")
	Catalogue.choisir_reglages("essai")
	var joueur: Node = Joueur.new()
	joueur.personnage.gagner_niveaux(59)
	var talents: RefCounted = joueur.talents
	_verifier(not talents.changement_a_dire(), "partie neuve : rien à dire")
	var fenetre := Control.new()
	fenetre.visible = false
	root.add_child(fenetre)
	var neuve := Annonce.new(talents, fenetre)
	root.add_child(neuve)
	_verifier(neuve.visible and "12 points de talents" in neuve.texte.text and not "a changé" in neuve.texte.text, "partie neuve, aucun point mis : « %s »" % neuve.texte.text)
	neuve.free()
	# Un arbre d'une autre version, comme en gardait une partie d'avant.
	talents.relire_les_arbres({"version": 1, "utilise": 0, "arbres": [["cadence", "endurci"]]})
	_verifier(talents.changement_a_dire() and talents.points_restants() == 12, "partie d'avant : %d points à replacer" % talents.points_restants())
	var annonce := Annonce.new(talents, fenetre)
	root.add_child(annonce)
	_verifier(annonce.visible and annonce.texte.text.contains("L'arbre de talents a changé") and annonce.texte.text.contains("12 points"),
		"à l'écran : « %s »" % annonce.texte.text)
	fenetre.visible = true
	_verifier(not annonce.visible and not talents.changement_a_dire(), "l'arbre ouvert : lu")
	annonce.free()
	# Gardé avec le compte : la partie rouverte ne le redit pas.
	var ecrit: Dictionary = JSON.parse_string(JSON.stringify(talents.arbres_a_ecrire()))
	var relu: Node = Joueur.new()
	relu.personnage.gagner_niveaux(59)
	relu.talents.relire_les_arbres(ecrit)
	_verifier(not relu.talents.changement_a_dire(), "la partie rouverte ne le redit pas")
	_verifier(ecrit["anciens"]["arbres"] == [["cadence", "endurci"]], "les arbres d'avant restent gardés")
	relu.free()
	joueur.free()
	fenetre.free()
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)

extends "res://scripts/test_lieux_relies.gd"
## =============================================================================
## test_dons_a_l_ecran.gd — Ce qu'une étape de l'histoire donne se voit à l'écran
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_dons_a_l_ecran.gd
## La vraie carte d'essai. Chaque étape prise en chemin (en_chemin.gd) qui donne des objets : une ligne
## par objet, « Reçu : … », et il est dans le sac. Fabriqué : les étapes passées à la main.

const Recit := preload("res://scripts/histoire/recit.gd")
const Butin := preload("res://scripts/butin.gd")

var _vues := {}


func _lancer() -> void:
	print("=== Les dons à l'écran ===")
	Catalogue.choisir_reglages("essai")
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)
	_oublier()
	await _ouvrir()
	var nombre := 0
	for fiche: Dictionary in Recit.quetes(_d().dossier):
		for etape: Dictionary in Recit.etapes_jouees(fiche):
			var regle: Variant = etape.get("en_chemin")
			var dons: Dictionary = regle.get("donne", {}) if regle is Dictionary else {}
			if dons.is_empty():
				continue
			nombre += 1
			await _une(Recit.dite_de(fiche), str(etape["id"]), dons)
	_verifier(nombre >= 3, "des étapes donnent quelque chose (%d)" % nombre)
	root.get_node("Sauvegarde").actif = false
	_oublier()
	print("Bilan : %d / %d tests réussis" % [_nb - _echecs, _nb])
	quit(1 if _echecs > 0 or _nb == 0 else 0)


func _une(numero: String, etape: String, dons: Dictionary) -> void:
	var sac: Inventaire = root.get_node("Joueur").inventaire
	var avant := {}
	await _aller(numero, etape)
	for cle: String in dons:
		avant[cle] = sac.compter(cle)
	_vues.clear()
	var messages: Node = root.find_child("ButinJoueur", true, false)._messages
	for i in 300:
		for ligne: Label in messages.get_children():
			_vues[ligne.text] = true
		await physics_frame
	for cle: String in dons:
		var nom := Butin.nom(cle)
		_verifier(_vues.keys().any(func(t: String) -> bool: return t.begins_with("Reçu : " + nom)), "quête %s, « %s » : « Reçu : %s » à l'écran" % [numero, etape, nom])
		_verifier(sac.compter(cle) >= int(dons[cle]), "et dans le sac (%d)" % sac.compter(cle))

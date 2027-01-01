extends "res://scripts/test_victoire_des_dragons_gardee.gd"
## =============================================================================
## test_escalier_pendant_le_livre.gd — Vorndrak tombé, la tombe du Livre avant le départ de Mélusine
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_escalier_pendant_le_livre.gd
## Quête 14, étape « livre », entre la mort de Vorndrak et « ciel » : la partie fermée et rouverte, puis
## l'aller et retour dans la tombe. À chaque fois la victoire reste, les dragons ne reviennent pas, rien
## ne ferme l'escalier des îles et le héros le monte à pied. Mêmes outils, même fabrication que
## test_victoire_des_dragons_gardee.gd. Code 1 si échec.

const PassageMonde := preload("res://scripts/mondes/passage_monde.gd")


func _d():
	return root.get_node("Histoire").deroulement


func _lancer() -> void:
	DirAccess.remove_absolute(CHEMIN)
	print("\n-- Quête 14, Vorndrak vaincu --")
	await _rouvrir()
	_d().preparer(14)
	_joueur.histoire.noter("fait:15_celle_qui_attendait")  # avant, l'histoire garde le portail noir fermé : test_relecture_en_jeu.gd
	await _les_faire_venir()
	await _les_vaincre()
	await _secondes(2.0)
	_verifier(_evenement().victoire() and _d().cle_de_l_etape() == "14_vorndrak/livre", "la victoire est écrite, l'histoire envoie à la tombe (%s)" % _d().cle_de_l_etape())
	await _tout_va("tout de suite")
	print("\n-- La partie fermée, puis rouverte --")
	await _quitter()
	await _rouvrir()
	await _secondes(2.0)
	await _tout_va("rouverte")
	print("\n-- Dans la tombe, puis revenu --")
	var passage := PassageMonde.de(_corps)
	_verifier(passage.partir(_corps, "tombe_du_livre"), "il passe la porte")
	for i in 60 * 20:
		if passage.nom == "tombe_du_livre" and not passage._en_route:
			break
		await physics_frame
	await _secondes(1.5)
	passage.revenir(_corps)
	for i in 60 * 20:
		if not passage.ailleurs():
			break
		await physics_frame
	await _secondes(2.0)
	await _tout_va("revenu de la tombe")
	_verifier(_nb >= 15, "tout a été vérifié : %d" % _nb)
	print("\n%s" % ("TOUT EST BON" if _echecs == 0 else "%d ÉCHEC(S)" % _echecs))
	DirAccess.remove_absolute(CHEMIN)
	quit(1 if _echecs > 0 else 0)


func _tout_va(quand: String) -> void:
	_verifier(_d().cle_de_l_etape() == "14_vorndrak/livre", "%s : l'étape attend (%s)" % [quand, _d().cle_de_l_etape()])
	_verifier(_evenement().victoire() and await _portail_ouvert(), "%s : la victoire reste, le portail noir est ouvert" % quand)
	_verifier(_horloge.etat("dragons") == Horloge.ATTENTE and _evenement().dragons_du_combat().is_empty(), "%s : les dragons ne reviennent pas" % quand)
	_verifier(get_nodes_in_group("barriere_des_iles").all(func(b: Node) -> bool: return b.is_queued_for_deletion() or not b.fermee), "%s : rien ne ferme l'escalier des îles" % quand)
	var haut := await _monter_l_escalier()
	_verifier(haut > 10.0, "%s : le héros le monte à pied, %.1f m" % [quand, haut])
	_placer(LOIN)

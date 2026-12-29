extends "res://outils/films/film.gd"
## L'éléphant de guerre de la carte d'essai : deux charges esquivées, puis une reçue.
## Seul le départ du héros est choisi ; l'éléphant joue comme dans le jeu.

const Heros := preload("res://outils/films/heros_film.gd")

var _elephant: CharacterBody3D


func preparer() -> void:
	Heros.preparer(donnees, 60, "rare", ["epee", "ecu"] + Heros.TENUE)
	for ennemi in get_nodes_in_group("ennemis"):
		if ennemi.get("id_pnj") == "elephant_guerre":
			_elephant = ennemi
	verifier("un éléphant à son poste", _elephant != null)
	placer(_elephant.global_position + Vector3(-24, 0, 0), _elephant.global_position)


func raconter() -> void:
	titrer("L'éléphant de guerre", "Carte d'essai, héros de niveau 60, équipement bleu")
	camera.suivre(_elephant, 9.0)
	await secondes(3.0)
	camera.rendre()
	for esquive: bool in [true, true, false]:
		await _une_charge(esquive)


func _une_charge(esquive: bool) -> void:
	var fins := []
	_elephant.charge_finie.connect(func(resultat: String, _contre: Node) -> void: fins.append(resultat), CONNECT_ONE_SHOT)
	var part := await attendre(func() -> bool: return _elephant.charge == _elephant.Charge.ANNONCE, 20.0,
		func() -> void: pilote.regarder(_elephant.global_position))
	verifier("il annonce sa charge", part)
	textes.annoncer("Sa charge", "Le sol montre son chemin, puis il fonce tout droit.", "Pas de côté, dès que tu le vois.")
	await secondes(0.5)
	if esquive:
		Input.action_press("pas_droite")
		await secondes(0.6)
		Input.action_release("pas_droite")
	await attendre(func() -> bool: return _elephant.charge == _elephant.Charge.SONNE, 10.0)
	verifier("charge %s : %s" % ["esquivée" if esquive else "reçue", fins], not fins.is_empty() and (fins[0] == "heros") != esquive)
	if not esquive:
		textes.annoncer("Touché", "Il te bouscule et t'étourdit un court instant.", "Éloigne-toi avant la suivante.")
		await secondes(3.0)
		return
	textes.annoncer("Il est sonné", "Il ne bouge plus quelques secondes.", "C'est le moment de le frapper.")
	joueur.get_node("Ciblage").attaquer(_elephant)
	await attendre(func() -> bool: return _elephant.charge != _elephant.Charge.SONNE, 8.0, _courir_a_lui)
	pilote.arreter()


func _courir_a_lui() -> void:
	if _elephant.distance_bord(joueur.global_position) > 1.6:
		pilote.vers(_elephant.global_position)
		return
	pilote.regarder(_elephant.global_position)  # son arme frappe seule

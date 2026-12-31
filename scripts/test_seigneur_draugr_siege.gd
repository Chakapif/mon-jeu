extends SceneTree
## =============================================================================
## test_seigneur_draugr_siege.gd — La charge du seigneur draugr au grand siège
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_seigneur_draugr_siege.gd
## La nuit repart au moment où il entre (« porte », nuit.json). Le seigneur charge au milieu de
## la foule de ses morts, puis sur le chemin de ronde : il ne tombe pas du mur en chargeant.
## Code 1 si échec.

const Banc := preload("res://scripts/grand_siege/banc.gd")
const Navigation := preload("res://scripts/navigation_ennemis.gd")
## Sur le chemin de ronde du premier mur (moments « echelles » et « belier » de nuit.json).
const MUR_HEROS := Vector3(4.0, 9.1, 0.5)
const MUR_SEIGNEUR := Vector3(14.0, 9.1, 0.3)
## Dans la cour, devant la grande salle (moment « porte ») : lui, ses morts autour, le héros en face.
const COUR_SEIGNEUR := Vector3(0.0, 7.1, 55.0)
const COUR_HEROS := Vector3(0.0, 7.1, 66.0)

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


func _a_dit(categorie: String, morceau: String, depuis: int) -> bool:
	return _lignes.slice(depuis).any(func(l: String) -> bool: return categorie in l and morceau in l)


func _tout() -> void:
	root.get_node("Sauvegarde").actif = false
	root.get_node("Debug").ligne_notee.connect(func(l: String) -> void: _lignes.append(l))
	Catalogue.choisir_reglages("essai+mondes/grand_siege")
	var banc := Banc.new()
	banc.avec_image = false
	root.add_child(banc)
	_nuit = banc.nuit
	_heros = banc.heros
	for i in 60 * 120:
		await physics_frame
		if Navigation.pour(_nuit).est_prete():
			break
	_nuit.aller_au_moment(PackedStringArray(["porte"]))
	var seigneur: CharacterBody3D = null
	for i in 60 * 40:
		await physics_frame
		_soigner()
		seigneur = _nuit.suite.seigneur
		if is_instance_valid(seigneur) and seigneur.is_inside_tree():
			break
	_verifier(is_instance_valid(seigneur), "le seigneur des morts entre")
	if not is_instance_valid(seigneur):
		_finir()
		return
	var charge: Node = seigneur.get_node_or_null("ChargeParable")
	_verifier(charge != null, "au siège aussi, il a sa charge")
	if charge == null:
		_finir()
		return
	await _dans_la_foule(seigneur, charge)
	await _sur_le_mur(seigneur, charge)
	_finir()


func _finir() -> void:
	print("SEIGNEUR DRAUGR AU SIÈGE : %s" % ("tout est vert" if _echecs == 0 else "%d échec(s)" % _echecs))
	quit(1 if _echecs > 0 else 0)


func _soigner() -> void:
	root.get_node("Joueur").personnage.restaurer_tout()


func _placer(corps: Node3D, ou: Vector3) -> void:
	corps.global_position = ou
	if corps is CharacterBody3D:
		(corps as CharacterBody3D).velocity = Vector3.ZERO
	corps.reset_physics_interpolation()


# La foule autour de lui : il charge quand même, et l'issue s'écrit.
func _dans_la_foule(seigneur: CharacterBody3D, charge: Node) -> void:
	print("-- Au milieu de la foule --")
	_placer(seigneur, COUR_SEIGNEUR)
	for i in 6:  # ses morts autour de lui
		_nuit.creer_un_soldat(COUR_SEIGNEUR + Vector3(-5.0 + 2.0 * i, 0.0, -2.0 + 1.5 * (i % 2)), "essai")
	_placer(_heros, COUR_HEROS)
	var depuis := _lignes.size()
	charge.attendre(0.5)
	var foule := 0
	var fini := false
	for i in 60 * 30:
		await physics_frame
		_soigner()
		if i % 300 == 0:
			print("   %.0f s : il est %s, à %.1f m du héros" % [i / 60.0, seigneur.Etat.keys()[seigneur.etat],
				seigneur.global_position.distance_to(_heros.global_position)])
		if charge.gronde():
			foule = maxi(foule, _nuit.vivants().filter(func(e: Node3D) -> bool:
				return e != seigneur and e.global_position.distance_to(seigneur.global_position) < 15.0).size())
		if _a_dit("[charge]", "gronde", depuis) and not charge.menace():
			fini = true
			break
	_verifier(_a_dit("[charge]", "gronde", depuis), "il gronde au milieu de %d de ses morts (à moins de 15 m)" % foule)
	_verifier(fini, "et la charge part et finit (%s)" % _issue(depuis))


# Sur le chemin de ronde : il charge le long du mur sans en tomber.
func _sur_le_mur(seigneur: CharacterBody3D, charge: Node) -> void:
	print("-- Sur les remparts --")
	await physics_frame
	_placer(_heros, MUR_HEROS)
	_placer(seigneur, MUR_SEIGNEUR)
	var depuis := _lignes.size()
	charge.attendre(0.3)
	var plus_bas := seigneur.global_position.y
	var partie := false
	for i in 60 * 12:
		await physics_frame
		_soigner()
		plus_bas = minf(plus_bas, seigneur.global_position.y)
		partie = partie or charge.fonce()
		if partie and not charge.menace():
			break
	await _attendre_images(30)
	plus_bas = minf(plus_bas, seigneur.global_position.y)
	_verifier(partie, "il charge sur le chemin de ronde (%s)" % _issue(depuis))
	_verifier(plus_bas > MUR_SEIGNEUR.y - 2.0, "sans tomber du mur (il est descendu au plus à %.1f m)" % plus_bas)


func _attendre_images(n: int) -> void:
	for i in n:
		await physics_frame
		_soigner()


func _issue(depuis: int) -> String:
	var dites := PackedStringArray()
	for l: String in _lignes.slice(depuis):
		if "[charge]" in l:
			dites.append(l.get_slice("] ", 1))
	return " / ".join(dites) if not dites.is_empty() else "rien au journal"

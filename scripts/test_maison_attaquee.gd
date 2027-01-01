extends "res://scripts/test_construction.gd"
## =============================================================================
## test_maison_attaquee.gd — Les ennemis cassent la maison pour atteindre le héros
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_maison_attaquee.gd
## Carte d'essai. La même maison que test_construction.gd :
## 4 sols, 7 murs, une porte au sud, 4 toits. Code 1 si échec.

const Cartes := preload("res://scripts/cartes.gd")
const MurCassable := preload("res://scripts/mur_cassable.gd")
const Monde := preload("res://scripts/monde/monde.gd")

var _lignes: Array[String] = []
var _attaque: Node3D
var _porte: Vector3i


func _lancer() -> void:
	await process_frame
	_tester_ce_qui_tombe()
	var auto: Node = root.get_node("Sauvegarde")
	for fichier in [CHEMIN, CHEMIN + ".precedent"]:
		if FileAccess.file_exists(fichier):
			DirAccess.remove_absolute(fichier)
	auto.chemin = CHEMIN
	auto.demarrer()
	root.get_node("Debug").ligne_notee.connect(func(ligne: String) -> void: _lignes.append(ligne))
	Catalogue.choisir_reglages(Cartes.CARTES["essai"]["reglages"])
	_verifier(Catalogue.systeme_actif("maison_attaquee"), "allumé sur la carte d'essai")
	await _ouvrir_scene("res://scenes/essai.tscn")
	_reperer()
	if not await _verifier_le_terrain():
		quit(1)
		return
	_attaque = _maison.attaque
	_porte = Plan.bord(_coin + Vector2i(0, 1), Vector2i.DOWN)
	root.get_node("Joueur").personnage.invulnerable = true
	_batir()
	await _tester_les_routes()
	await _tester_se_remettre()
	await _tester_la_porte_cede()
	await _tester_un_mur_cede()
	await _tester_en_son_absence()
	await _tester_une_charge()
	_tester_la_sauvegarde()
	auto.actif = false
	_scene.free()
	await _tester_ailleurs()
	print("\nBilan : %d / %d tests réussis" % [_nb - _echecs, _nb])
	quit(1 if _echecs > 0 else 0)


# --- Les règles, sans la carte ----------------------------------------------------------

func _tester_ce_qui_tombe() -> void:
	print("\n-- Ce qui tombe avec un mur --")
	var a := Vector2i.ZERO
	var b := Vector2i(1, 0)
	var plan := _plan_de([a, b], [[a, Vector2i.LEFT]], [a, b])
	var perdues: Array[Vector3i] = plan.casser(Plan.bord(a, Vector2i.LEFT))
	_verifier(perdues.size() == 3 and perdues[0] == Plan.bord(a, Vector2i.LEFT) and plan.pieces.size() == 2,
		"le seul mur : les deux toits tombent avec lui, les sols restent")
	plan = _plan_de([a, b], [[a, Vector2i.LEFT], [b, Vector2i.RIGHT]], [a, b])
	_verifier(plan.casser(Plan.bord(a, Vector2i.LEFT)).size() == 1 and plan.pieces.has(Plan.toit(a)),
		"un autre mur tient encore les toits : ils restent")


# --- Sur la carte ---------------------------------------------------------------------------

func _batir() -> void:
	print("\n-- Bâtir --")
	_sac.ajouter("buche", BUCHES)
	_sac.ajouter("pierre", PIERRES)
	var fait := true
	var cases: Array[Vector2i] = [_coin, _coin + Vector2i(1, 0), _coin + Vector2i(0, 1), _coin + Vector2i(1, 1)]
	for case in cases:
		fait = _chantier.poser("sol", Plan.sol(case)) and fait
	for case in cases:
		for cote in Plan.VOISINES:
			var bord := Plan.bord(case, cote)
			if not _maison.plan.a_un_sol(case + cote):
				fait = _chantier.poser("porte" if bord == _porte else "mur", bord) and fait
	for case in cases:
		fait = _chantier.poser("toit", Plan.toit(case)) and fait
	_verifier(fait and _maison.plan.pieces.size() == 16, "la maison est bâtie : 16 pièces")


# Dans la maison, sous le toit.
func _dedans() -> Vector3:
	return Plan.centre(Plan.sol(_coin)) + Vector3.UP * (_maison.plan.niveau(Plan.sol(_coin)) + 0.1)


func _au_sud() -> Vector3:
	return _au_sol(Plan.centre(_porte) + Vector3(0.0, 0.0, 4.0))


func _squelette(ou: Vector3) -> Node3D:
	var squelette: Node3D = load(ENNEMI).instantiate()
	squelette.id_pnj = "squelette_guerrier"
	squelette.position = ou
	_scene.add_child(squelette)
	await _images(3)
	squelette._changer_etat(squelette.Etat.POURSUITE)
	return squelette


# Attend que cette pièce tombe ; renvoie les secondes passées depuis le premier coup.
func _jusqu_a_la_chute(ou: Vector3i, limite: float) -> float:
	var attente := 0.0
	while _attaque.solidite(ou) == 1.0 and attente < limite:
		await _images(3)
		attente += 0.05
	var temps := 0.0
	while _maison.plan.pieces.has(ou) and temps < limite:
		await _images(3)
		temps += 0.05
	return temps if attente < limite else INF


func _tester_les_routes() -> void:
	print("\n-- Par où ils entrent --")
	var nav := await _chemins_refaits()
	_joueur.global_position = _dedans()
	await _images(5)
	_verifier(_maison.porte(_dedans()) and _maison.se_force(_dedans()), "une pièce close : ils la cassent au lieu de renoncer")
	_verifier(not _maison.se_force(_dedans() + Vector3.UP * 5.0) and _maison.porte(_dedans() + Vector3.UP * 5.0),
		"sur le toit, il reste hors d'atteinte")
	var nord := _au_sol(_centre() + Vector3(0.0, 0.0, -Plan.CASE - 2.5))
	_verifier(nav.mene_a(nord, _dedans()) and _attaque._cle(_porte) in nav.passages_sur(nav.chemin(nord, _dedans())),
		"du nord, ils font le tour jusqu'à la porte")
	var devant := MurCassable.en_travers(_joueur, _au_sud(), Plan.centre(_porte) + Vector3(0.0, 0.0, -1.0), 8.0)
	_verifier(devant.get("mur") == _maison._corps[_porte], "l'éléphant voit la porte fermée")
	_verifier(nav.mene_a(nord, _dedans()) and not nav.passages_sur(nav.chemin(nord, _dedans())).any(func(cle: String) -> bool: return cle != _attaque._cle(_porte)),
		"et ils ne passent par aucun mur")
	var battant: Node = _maison._corps[_porte].get_node("Battant")
	_verifier(battant.basculer(), "la porte s'ouvre")
	await _secondes(1.0)
	var squelette := await _squelette(_au_sud())
	var temps := 0.0
	while temps < 8.0 and squelette.global_position.distance_to(_joueur.global_position) > 2.2:
		await _images(3)
		temps += 0.05
	_verifier(temps < 8.0 and _attaque._usure.is_empty(), "ouverte, il entre sans rien casser (%.1f s)" % temps)
	squelette.free()
	_verifier(battant.basculer(), "la porte se referme")
	await _secondes(1.0)


func _tester_se_remettre() -> void:
	print("\n-- Une pièce abîmée --")
	_joueur.global_position = _dedans()
	var squelette := await _squelette(_au_sud())
	var temps := 0.0
	while _attaque.solidite(_porte) > 0.6 and temps < 15.0:
		await _images(3)
		temps += 0.05
	_verifier(temps < 15.0, "il frappe la porte (%.1f s)" % temps)
	var battant: MeshInstance3D = _maison._corps[_porte].get_node("Battant")._battants[0].get_child(0)
	var habits: RefCounted = _maison.habits
	_verifier(battant.mesh == habits.maillage("battant_fendu") and _lignes.any(func(l: String) -> bool: return l.contains("la porte se fend (1 sur 3)")),
		"ses planches se fendent, et le journal le dit")
	squelette.free()
	await _secondes(float(_attaque.reglages["se_refait_s"]) + 0.5)
	_verifier(_attaque.solidite(_porte) == 1.0 and battant.mesh == habits.maillage("battant")
		and _lignes.any(func(l: String) -> bool: return l.contains("la porte se remet")), "laissée tranquille, elle se remet seule")


func _tester_la_porte_cede() -> void:
	print("\n-- La porte cède --")
	_joueur.global_position = _dedans()
	var buches: int = _sac.compter("buche")
	var squelette := await _squelette(_au_sud())
	var temps := await _jusqu_a_la_chute(_porte, 25.0)
	_verifier(temps > 8.0 and temps < 14.0, "un squelette seul : la porte tient %.1f s" % temps)
	_verifier(_maison.plan.pieces.size() == 15, "les murs et le toit tiennent encore")
	_verifier(_sac.compter("buche") == buches and _sac.compter("pierre") == 0, "ses matériaux sont perdus")
	_verifier(_lignes.any(func(l: String) -> bool: return l.contains("la porte tombe, 1 pièce")), "le journal le dit")
	temps = 0.0
	while temps < 8.0 and squelette.global_position.distance_to(_joueur.global_position) > 2.2:
		await _images(3)
		temps += 0.05
	_verifier(temps < 8.0, "il entre et arrive sur le héros (%.1f s)" % temps)
	squelette.free()


# Sans porte : ils s'en prennent à un mur.
func _tester_un_mur_cede() -> void:
	print("\n-- Un mur cède --")
	_se_placer()
	await _images(3)
	_sac.ajouter("pierre", 2)
	_verifier(_chantier.poser("mur", _porte), "un mur à la place de la porte")
	await _chemins_refaits()
	_joueur.global_position = _dedans()
	var squelette := await _squelette(_au_sud())
	var pieces: int = _maison.plan.pieces.size()
	var temps := 0.0
	var touche: Array = []
	var vus := {}  # les modèles abîmés dessinés pendant qu'il frappe
	var traverse := false
	while _maison.plan.pieces.size() == pieces and temps < 45.0:
		traverse = traverse or _maison.contient(squelette.global_position)
		for modele: String in _maison._dessins:
			if (modele.ends_with("_fendu") or modele.ends_with("_perce")) and _maison._dessins[modele].multimesh.instance_count > 0:
				vus[modele] = true
		await _images(3)
		temps += 0.05 if not _attaque._usure.is_empty() else 0.0
		touche = _attaque._usure.keys() if not _attaque._usure.is_empty() else touche
		if squelette.etat == squelette.Etat.RETOUR:
			break
	_verifier(temps > 17.0 and temps < 28.0 and touche.size() == 1, "un seul mur frappé, il tient %.1f s" % temps)
	_verifier(vus.size() == 2, "ses rondins se fendent, puis se rompent %s" % [vus.keys()])
	_verifier(not traverse, "tant qu'il est debout, l'ennemi reste dehors")
	squelette.free()


func _tester_en_son_absence() -> void:
	print("\n-- Le héros n'est pas là --")
	_joueur.global_position = _au_sol(_centre() + Vector3(0.0, 0.0, 9.0))
	await _images(3)
	var ou := Plan.bord(_coin, Vector2i.LEFT)
	var squelette := await _squelette(_au_sol(Plan.centre(ou) + Vector3.LEFT * 2.0))
	_verifier(not _attaque.forcer(ou, 1.0, squelette) and _attaque.solidite(ou) == 1.0, "dehors : ils ne touchent pas aux murs")
	squelette.free()
	_joueur.global_position = _au_sol(_centre() + Vector3(40.0, 0.0, 0.0))
	await _images(3)
	_verifier(not _attaque.encaisser(ou, 1, Vector3.RIGHT) and _maison.plan.pieces.has(ou), "loin : une charge n'y fait rien")


func _tester_une_charge() -> void:
	print("\n-- Une charge --")
	_joueur.global_position = _dedans()
	await _images(3)
	var ou := Plan.bord(_coin, Vector2i.LEFT)
	var corps: Node3D = _maison._corps[ou]
	var devant := MurCassable.en_travers(_joueur, _au_sol(Plan.centre(ou) + Vector3.LEFT * 6.0), _dedans(), 12.0)
	_verifier(devant.get("mur") == corps, "l'éléphant voit le mur entre le héros et lui")
	_verifier(MurCassable.de(corps).encaisser(1, Plan.centre(ou), Vector3.RIGHT), "la charge porte")
	await _images(3)
	_verifier(not _maison.plan.pieces.has(ou) and not is_instance_valid(corps), "le mur tombe d'un coup")
	_verifier(MurCassable.de(_maison._corps[Plan.sol(_coin)]).est_perce(), "un sol, lui, ne se casse pas")


func _tester_la_sauvegarde() -> void:
	var garde: Array = root.get_node("Sauvegarde").compte.get("maison", [])
	_verifier(garde.size() == _maison.plan.pieces.size() and garde.size() < 16, "ce qui est tombé l'est aussi dans la sauvegarde")


func _tester_ailleurs() -> void:
	print("\n-- Les autres cartes --")
	Catalogue.revenir_aux_differences()
	for carte: String in Cartes.CARTES:
		Catalogue.choisir_reglages(Cartes.CARTES[carte]["reglages"])
		_verifier_le_systeme("maison_attaquee", carte)
	Catalogue.revenir_aux_differences()
	await process_frame


# Une carte déclarée « comme essai » (monde.json) en prend les réglages, sauf si les siens l'éteignent.
# La carte de jeu et Jeanzantest, jamais.
func _verifier_le_systeme(systeme: String, carte: String) -> void:
	var bloc: Dictionary = Monde.reglages(carte).get("carte", {})
	var allume: bool = carte == "essai" or not bloc.is_empty() and bloc.get("comme", "essai") == "essai" \
		and Monde.lire(carte, "systemes.json", {}).get(systeme, true)
	_verifier(Catalogue.systeme_actif(systeme) == allume, "%s : %s" % [carte, "allumé" if allume else "éteint"])


# --- La place des meubles : test_lit_et_coffre.gd, test_meubles_maison.gd ----------------

# Tout ce qui se voit du meuble : sur le plancher, et hors des rondins, dont le vrai modèle est mesuré.
func _verifier_la_place(nom: String, case: Vector2i) -> void:
	var ou := Plan.meuble(case)
	var boite := _boite(_maison._corps[ou])
	var bas: float = boite.position.y - _maison.plan.niveau(Plan.sol(case))
	_verifier(absf(bas) < 0.04, "%s : posé sur le plancher (%+.2f m)" % [nom, bas])
	var pire := INF
	var milieu := Plan.centre(ou)
	for cote: Vector2i in Plan.VOISINES:
		var bord := Plan.bord(case, cote)
		if not _maison.plan.pieces.has(bord):
			continue
		var mur: Mesh = _maison.habits.maillage(_maison.habits.modele_de("mur", bord))
		var libre := Plan.CASE / 2.0 + mur.get_aabb().position.z  # son dos, vers la pièce
		var vers := Vector3(cote.x, 0.0, cote.y)
		pire = minf(pire, libre - (boite.get_support(vers) - milieu).dot(vers))
	_verifier(pire > -0.04, "%s : hors des murs (%.2f m)" % [nom, pire])


func _boite(meuble: Node3D) -> AABB:
	var points := PackedVector3Array()
	for forme: MeshInstance3D in meuble.find_children("*", "MeshInstance3D", true, false):
		if forme.is_visible_in_tree():
			points.append_array(forme.global_transform * forme.mesh.get_faces())
	var boite := AABB(points[0], Vector3.ZERO)
	for point in points:
		boite = boite.expand(point)
	return boite

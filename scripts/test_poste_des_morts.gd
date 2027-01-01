extends SceneTree
## =============================================================================
## test_poste_des_morts.gd — Un ennemi posé par l'histoire garde son poste là où il apparaît
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_poste_des_morts.gd
## ennemi.gd note son poste en entrant sur la carte. Posé après add_child(), il le gardait au centre
## du monde : trop loin de là, il y rentrait au lieu de se battre. Ici :
##   la nuit au toit (quête 12) : la maison à plus de 100 m du centre, le héros dedans, sans un coup ;
##   la même, plus près, et le héros qui s'en va pour de bon : elle recommence, comme prévu ;
##   les ruines (8), le chemin du nuage (7), l'armée du tumulus (9) ;
##   tout le code : personne ne fait apparaître un ennemi sans lui donner sa place avant, ou son
##   poste après. Code 1 si échec.

const Cartes := preload("res://scripts/cartes.gd")
const OutilsJoueur := preload("res://scripts/boss_final/ossature/outils_joueur.gd")
const Recit := preload("res://scripts/histoire/recit.gd")
const Plan := preload("res://scripts/plan_maison.gd")
const PlaceDeCombat := preload("res://scripts/place_de_combat.gd")
const LieuVivant := preload("res://scripts/lieux/lieu_vivant.gd")
const VENU_M := 3.0        # au contact : la porte a cédé
const TIREUR_M := 20.0     # l'arbalétrier s'arrête à portée de tir
const ICI_M := 3.0
const AUTOUR_M := 50.0     # ceux du chemin du nuage sont à 42 m de son milieu
## Le roi du tumulus : son cerveau (roi.gd) le mène, et il naît déjà dans sa salle.
const MENES_AUTREMENT := ["res://scripts/lieux/tumulus/tumulus.gd"]

var _echecs := 0
var _journal: Array[String] = []
var _histoire: Node
var _heros: CharacterBody3D
var _chantier: Node


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(ok: bool, texte: String) -> void:
	print("[OK]    " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1


func _lancer() -> void:
	print("=== Le poste des morts ===")
	_lire_le_code()
	Recit.oublier()
	root.get_node("Debug").ligne_notee.connect(func(t: String) -> void: _journal.append(t))
	change_scene_to_file(Cartes.CARTES["essai"]["scene"])
	for i in 900:
		await process_frame
		if current_scene != null and root.get_node_or_null("Histoire") != null:
			break
	await _attendre(4.0)
	_histoire = root.get_node_or_null("Histoire")
	_heros = get_first_node_in_group("joueur") as CharacterBody3D
	_chantier = current_scene.find_child("Construction", true, false)
	_verifier(_histoire != null and _heros != null and _chantier != null, "la carte d'essai, son histoire, le chantier")
	if _echecs == 0 or _histoire != null:
		for groupe: String in ["postes_ennemis", "vagues"]:
			for n: Node in get_nodes_in_group(groupe):
				n.process_mode = Node.PROCESS_MODE_DISABLED  # seuls les morts de l'histoire
		for e: Node in get_nodes_in_group("ennemis"):
			e.process_mode = Node.PROCESS_MODE_DISABLED
		await _la_nuit_au_loin()
		await _la_nuit_de_pres_puis_il_part()
		await _les_ruines()
		await _le_chemin_du_nuage()
		await _l_armee()
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


# --- Outils --------------------------------------------------------------------------------

func _attendre(secondes: float) -> void:
	for i in roundi(secondes * 60.0):
		_heros_debout()
		await physics_frame


func _jusqu_a(quoi: Callable, secondes: float) -> bool:
	for i in roundi(secondes * 60.0):
		if quoi.call():
			return true
		_heros_debout()
		await physics_frame
	return quoi.call()


# Il encaisse sans rendre un coup : sa vie revient, le combat n'est pas ce qu'on regarde.
func _heros_debout() -> void:
	var lui: Personnage = root.get_node("Joueur").personnage
	if _heros != null and lui.est_vivant():
		lui.definir_pv(lui.obtenir_pv_max())


func _etape() -> String:
	return str(_histoire.deroulement.etape_en_cours().get("id", ""))


func _aller_a(quete: String, etape: String) -> void:
	_histoire.deroulement.preparer(quete)
	for garde in 14:
		if _etape() == etape:
			break
		_histoire.deroulement.finir_etape(_etape())
	_verifier(_etape() == etape, "quête %s, étape %s (%s)" % [quete, etape, _etape()])


func _poser(x: float, z: float) -> void:
	var y: Variant = PlaceDeCombat.terrain(current_scene, Vector3(x, 60.0, z))
	OutilsJoueur.poser(_heros, Transform3D(Basis.IDENTITY, Vector3(x, (0.0 if y == null else float(y)) + 0.2, z)))


func _les(debut: String) -> Array:
	return get_nodes_in_group("ennemis").filter(func(e: Node) -> bool:
		return e.name.begins_with(debut) and not e.is_queued_for_deletion() and e.est_vivant())


func _plat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _dites(quoi: String) -> int:
	return _journal.filter(func(t: String) -> bool: return quoi in t).size()


func _tuer(morts: Array) -> void:
	for e: Node in morts:
		e.coup_subi = Callable()
		e.subir_degats(e.personnage.obtenir_pv())


# Quatre cases closes, une porte au sud, un toit (la maison de test_maison_attaquee.gd). Le milieu de
# la première, où se tient le héros ; INF sans place.
func _batir(places: Array) -> Vector3:
	root.get_node("Sauvegarde").compte.erase("maison")
	_chantier.maison.plan.lire([])
	_chantier.maison.redessiner()
	var sac: Inventaire = root.get_node("Joueur").inventaire
	for objet: String in ["buche", "pierre"]:
		sac.ajouter(objet, 60)
	for place: Vector2 in places:
		for dx in range(-3, 4):
			for dz in range(-3, 4):
				var coin: Vector2i = Plan.case_de(Vector3(place.x + dx * 4.0, 0.0, place.y + dz * 4.0))
				var milieu: Vector3 = Plan.centre(Plan.sol(coin))
				_poser(milieu.x - 3.0, milieu.z - 3.0)
				await physics_frame
				var cases: Array[Vector2i] = [coin, coin + Vector2i(1, 0), coin + Vector2i(0, 1), coin + Vector2i(1, 1)]
				if cases.any(func(c: Vector2i) -> bool: return _chantier.refus("sol", Plan.sol(c)) != ""):
					continue
				var fait := cases.all(func(c: Vector2i) -> bool: return _chantier.poser("sol", Plan.sol(c)))
				milieu.y = _chantier.maison.plan.niveau(Plan.sol(coin)) + 0.1
				OutilsJoueur.poser(_heros, Transform3D(Basis.IDENTITY, milieu))
				await physics_frame
				for case: Vector2i in cases:
					for cote: Vector2i in Plan.VOISINES:
						if not case + cote in cases:
							var porte := case == cases[2] and cote == Vector2i.DOWN
							fait = _chantier.poser("porte" if porte else "mur", Plan.bord(case, cote)) and fait
				for case: Vector2i in cases:
					fait = _chantier.poser("toit", Plan.toit(case)) and fait
				await _attendre(6.0)  # la carte des chemins se refait autour d'elle
				_verifier(fait, "une maison close en (%.0f, %.0f), à %.0f m du centre, le héros dedans" % [milieu.x, milieu.z, _plat(milieu, Vector3.ZERO)])
				return milieu
	_verifier(false, "aucune place pour bâtir près de %s" % [places])
	return Vector3.INF


# --- Quête 12, « nuit » --------------------------------------------------------------------

func _la_nuit_au_loin() -> void:
	print("\n-- 12, nuit : la maison loin du centre, le héros attend dedans --")
	var maison := await _batir([Vector2(-110.0, 20.0), Vector2(-60.0, 110.0), Vector2(42.0, 105.0), Vector2(0.0, 130.0)])
	if maison == Vector3.INF:
		return
	_verifier(_plat(maison, Vector3.ZERO) > 100.0, "à plus de 100 m du centre (%.0f m)" % _plat(maison, Vector3.ZERO))
	_aller_a("12", "nuit")
	_journal.clear()
	_verifier(await _jusqu_a(func() -> bool: return _les("NuitAuToit").size() == 5, 40.0), "cinq morts viennent")
	var morts := _les("NuitAuToit")
	_verifier(morts.all(func(e: Node3D) -> bool: return _plat(e.poste, e.global_position) < ICI_M), "leur poste est là où ils sortent (%s)" % [
		morts.map(func(e: Node3D) -> int: return roundi(_plat(e.poste, e.global_position)))])
	var pres := {}
	for i in 90 * 60:
		for e: Variant in morts:
			if is_instance_valid(e) and not e.is_queued_for_deletion():
				var loin := _plat(e.global_position, _heros.global_position)
				pres[e.name] = minf(pres.get(e.name, INF), loin)
		if pres.size() == 5 and pres.keys().all(func(n: Variant) -> bool: return pres[n] <= (TIREUR_M if str(n).ends_with("4") else VENU_M)):
			break
		_heros_debout()
		await physics_frame
	_verifier(pres.size() == 5 and pres.keys().all(func(n: Variant) -> bool: return pres[n] <= (TIREUR_M if str(n).ends_with("4") else VENU_M)),
		"sans un coup du héros, ils cassent la porte et viennent jusqu'à lui (au plus près : %s m)" % [pres.values().map(func(m: float) -> float: return snappedf(m, 0.1))])
	_verifier(_dites("ils reviendront") == 0, "la nuit ne recommence pas (%d fois)" % _dites("ils reviendront"))
	_tuer(_les("NuitAuToit"))
	_verifier(await _jusqu_a(func() -> bool: return _etape() != "nuit", 10.0), "abattus : l'étape finit (%s)" % _etape())


func _la_nuit_de_pres_puis_il_part() -> void:
	print("\n-- 12, nuit : plus près du centre, et le héros s'en va --")
	var maison := await _batir([Vector2(-50.0, 30.0), Vector2(-30.0, 50.0), Vector2(-50.0, -30.0), Vector2(20.0, 40.0)])
	if maison == Vector3.INF:
		return
	_verifier(_plat(maison, Vector3.ZERO) < 90.0, "à moins de 90 m du centre (%.0f m)" % _plat(maison, Vector3.ZERO))
	_aller_a("12", "nuit")
	_journal.clear()
	_verifier(await _jusqu_a(func() -> bool: return _les("NuitAuToit").size() == 5, 40.0), "cinq morts viennent")
	await _attendre(8.0)
	_verifier(_dites("ils reviendront") == 0, "le héros là, la nuit ne recommence pas")
	_poser(maison.x - 110.0, maison.z + 20.0)
	_verifier(await _jusqu_a(func() -> bool: return _dites("le héros est parti, ils reviendront") == 1, 10.0), "parti à plus de 90 m : ils s'en vont")
	_verifier(_etape() == "nuit" and await _jusqu_a(func() -> bool: return _les("NuitAuToit").size() == 5, 40.0), "et reviennent, l'étape attend toujours (%s)" % _etape())
	_tuer(_les("NuitAuToit"))
	_verifier(await _jusqu_a(func() -> bool: return _etape() != "nuit", 10.0), "abattus : l'étape finit (%s)" % _etape())


# --- Les autres ----------------------------------------------------------------------------

# [param morts] sont à leur poste ; le héros à portée de vue, ils viennent, aucun ne rentre au centre.
func _ils_restent(morts: Array, combien: int, autour: Vector3) -> void:
	_verifier(morts.size() == combien, "%d morts (%d)" % [combien, morts.size()])
	_verifier(morts.all(func(e: Node3D) -> bool: return _plat(e.poste, autour) < AUTOUR_M), "leur poste est à ce lieu, à tant de mètres (%s)" % [
		morts.map(func(e: Node3D) -> int: return roundi(_plat(e.poste, autour)))])
	if morts.is_empty():
		return
	var milieu: Vector3 = morts[0].global_position
	_poser(milieu.x + 9.0, milieu.z + 3.0)
	await _attendre(5.0)
	var restes := morts.filter(func(e: Variant) -> bool: return is_instance_valid(e) and not e.is_queued_for_deletion())
	_verifier(restes.size() == combien and restes.all(func(e: Node) -> bool: return e.etat != e.Etat.RETOUR), "le héros devant eux, aucun ne s'en retourne (%s)" % [
		restes.map(func(e: Node) -> String: return e.Etat.keys()[e.etat])])
	for e: Node in restes:
		e.queue_free()


func _les_ruines() -> void:
	print("\n-- 8, ruines : ceux qui grattent la porte --")
	_poser(-100.0, 20.0)
	_aller_a("8", "ruines")
	await _jusqu_a(func() -> bool: return _les("GratteLaPorte").size() == 3, 5.0)
	await _ils_restent(_les("GratteLaPorte"), 3, Vector3(-152.0, 0.0, -6.0))


func _le_chemin_du_nuage() -> void:
	print("\n-- 7, nuage : ceux qu'on croise --")
	_poser(0.0, 20.0)
	_aller_a("7", "nuage")
	await _jusqu_a(func() -> bool: return _les("EnChemin").size() == 3, 5.0)
	await _ils_restent(_les("EnChemin"), 3, LieuVivant.trouver(self, "orages").global_position)


func _l_armee() -> void:
	print("\n-- 9, armée : ceux qui se lèvent autour de la butte --")
	var tumulus := LieuVivant.trouver(self, "tumulus")
	_poser(tumulus.global_position.x + 30.0, tumulus.global_position.z + 10.0)
	_aller_a("9", "armee")
	await _jusqu_a(func() -> bool: return _les("LeveDuTumulus").size() == 7, 40.0)
	await _ils_restent(_les("LeveDuTumulus"), 7, tumulus.global_position)


# --- Le code -------------------------------------------------------------------------------

# Qui fait apparaître un ennemi lui donne sa place avant add_child(), ou son poste juste après.
func _lire_le_code() -> void:
	print("\n-- tout le code --")
	var cree := RegEx.create_from_string("(?:var )?(\\w+)(?:: *\\w+)? *:?= .*(?:Apparition\\.creer\\(|ennemi\\.tscn\"\\).*instantiate\\()")
	var lus := 0
	var fautes: Array[String] = []
	for chemin: String in _scripts("res://scripts"):
		var lignes := FileAccess.get_file_as_string(chemin).split("\n")
		for i in lignes.size():
			var trouve := cree.search(lignes[i])
			if trouve == null or lignes[i].strip_edges().begins_with("#"):
				continue
			lus += 1
			var nom := trouve.get_string(1)
			var place := false
			for j in range(i + 1, mini(i + 32, lignes.size())):
				var ligne := lignes[j].strip_edges()
				if ligne.begins_with(nom + ".position =") or ligne.begins_with(nom + ".deplacer_poste(") or ligne.begins_with(nom + ".poste ="):
					place = true
					break
				if lignes[j].begins_with("func "):
					break
				if "add_child(%s" % nom in ligne or "add_sibling(%s" % nom in ligne:
					place = range(j + 1, mini(j + 9, lignes.size())).any(func(k: int) -> bool:
						var apres := lignes[k].strip_edges()
						return apres.begins_with(nom + ".deplacer_poste(") or apres.begins_with(nom + ".poste ="))
					break
			if not place and not chemin in MENES_AUTREMENT:
				fautes.append("%s:%d" % [chemin.trim_prefix("res://scripts/"), i + 1])
	_verifier(lus >= 20, "%d endroits font apparaître un ennemi" % lus)
	_verifier(fautes.is_empty(), "aucun ne laisse un poste au centre du monde %s" % [fautes])


func _scripts(dossier: String) -> Array[String]:
	var tous: Array[String] = []
	for nom: String in DirAccess.get_files_at(dossier):
		if nom.ends_with(".gd") and not nom.begins_with("test_"):
			tous.append(dossier.path_join(nom))
	for sous: String in DirAccess.get_directories_at(dossier):
		tous.append_array(_scripts(dossier.path_join(sous)))
	return tous

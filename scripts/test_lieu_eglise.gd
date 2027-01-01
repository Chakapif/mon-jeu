extends SceneTree
## =============================================================================
## test_lieu_eglise.gd — L'église noire : le regard, l'ombre, le bois fendu, la fuite, la fin
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_lieu_eglise.gd
##   … -- --seulement=pilote --trace
## Le lieu entier est sur la vraie carte d'essai. Code 1 si échec.

const Cartes := preload("res://scripts/cartes.gd")
const Calques := preload("res://scripts/calques.gd")
const Lieu := preload("res://scripts/lieux/lieu_vivant.gd")
const Veille := preload("res://scripts/lieux/eglise/veille.gd")
const Pilote := preload("res://scripts/lieux/eglise/pilote_eglise.gd")
const Butin := preload("res://scripts/butin.gd")
const FICHE := "res://scripts/bdd/data/fiches_essais/lieu_eglise_noire.json"
const PARTIES := ["autres_cartes", "place", "calme", "regard", "poteau", "pause", "ricochet", "ombre", "camera",
	"noir", "fuite", "mort", "pilote", "maladroit", "journal"]
const NIVEAU := 10
const ARMES := {"arme": "epee", "bouclier": "ecu"}
const GRAINES := [11, 7, 5]
const DUREE_MAX_S := 180.0

var _joueur: CharacterBody3D
var _combat: Node
var _perso: Personnage
var _lieu: Node3D
var _debug: Node
var _journal: Node
var _trace := false
var _echecs := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(ok: bool, texte: String) -> void:
	print("[OK]    " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1


func _lancer() -> void:
	var parties: Array = PARTIES
	for argument in OS.get_cmdline_user_args():
		_trace = _trace or argument == "--trace"
		if argument.begins_with("--seulement="):
			parties = Array(argument.get_slice("=", 1).split(","))
	root.get_node("Sauvegarde").actif = false
	_perso = root.get_node("Joueur").personnage
	_ouvrir_le_journal()
	if "autres_cartes" in parties:
		await _tester_autres_cartes()
	Catalogue.choisir_reglages(Cartes.CARTES["essai"]["reglages"])
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)
	Catalogue.forcer_systeme("quete_refaite_a_la_mort", false)
	Catalogue.forcer_systeme("meteorites", false)  # elles tombent aussi près de l'église
	await _ouvrir("essai")
	_lieu = Lieu.trouver(self, "eglise_noire")
	_verifier(_lieu != null, "carte d'essai : l'église existe")
	if _lieu != null:
		_verifier(await _attendre(func() -> bool: return _lieu._pret, 5.0), "elle est bâtie au chargement")
		_equiper()
		for partie: String in parties:
			if partie != "autres_cartes":
				print("-- ", partie, " --")
				await call("_tester_" + partie)
	_fermer_le_journal()
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


# --- Outils -----------------------------------------------------------------------------------

func _ouvrir(carte: String) -> void:
	change_scene_to_file(Cartes.CARTES[carte]["scene"])
	await _images(60)
	_joueur = current_scene.get_node("Player")
	_combat = _joueur.get_node("CombatJoueur")
	_joueur.collision_mask &= ~Calques.DOME
	for groupe in ["postes_ennemis", "vagues"]:
		for noeud in get_nodes_in_group(groupe):
			noeud.set_physics_process(false)


func _images(nombre: int) -> void:
	for i in nombre:
		await physics_frame


func _attendre(quoi: Callable, secondes: float) -> bool:
	for i in roundi(secondes * 60.0):
		if quoi.call():
			return true
		await physics_frame
	return false


# Le héros pour lequel les ennemis sont réglés (equipement_de_reference).
func _equiper() -> void:
	var joueur := root.get_node("Joueur")
	_perso.gagner_niveaux(NIVEAU - _perso.obtenir_niveau())
	for emplacement in Catalogue.lister_emplacements():
		var id: String = ARMES.get(emplacement["id"], "")
		if id == "":
			var pieces := Catalogue.filtrer_objets(func(o) -> bool:
				return o["emplacement"] == emplacement["accepte"] and int(o["armure"]) > 0)
			if pieces.is_empty():
				continue
			pieces.sort_custom(func(a, b) -> bool: return int(a["armure"]) > int(b["armure"]))
			id = pieces[0]["id"]
		var cle := Butin.cle(id, "peu_commun", NIVEAU)
		joueur.inventaire.ajouter(cle, 1)
		joueur.equiper(emplacement["id"], cle)


func _poser(x: float, z: float) -> void:
	_joueur.velocity = Vector3.ZERO
	_joueur.global_position = _lieu.to_global(Vector3(x, 0.1, z))
	_joueur.reset_physics_interpolation()


## Le héros et la vue tournés vers un point du repère du lieu.
func _regarder(x: float, z: float) -> void:
	var vers: Vector3 = _lieu.to_global(Vector3(x, 0.0, z)) - _joueur.global_position
	_joueur.cap = atan2(vers.x, vers.z)
	_joueur.camera_rig.rotation.y = _joueur.cap + PI


func _neuf(x: float, z: float) -> void:
	_perso.restaurer_tout()
	_combat._recharges.clear()
	# D'abord à sa place : resté au fond, le héros relancerait le combat avant le « veille » différé de la fuite.
	_poser(x, z)
	if _lieu.engage:
		_lieu.se_degager(Lieu.QUITTE)  # il remet lui-même « veille », en différé
		await process_frame
		await process_frame
	else:
		_lieu.passer_a("veille")
	_lieu.memoire.clear()
	await _images(20)


## Un seul Veillé debout, à la place voulue ; l'autre est retiré (il a pu se lever pendant l'attente).
func _un_seul(x: float, z: float) -> Node:
	await _attendre(func() -> bool: return _lieu.etape == "eveil", 3.0)
	var autre: Node = _lieu.veilles.pop_back()
	autre.get_parent().queue_free()
	var v: Node = _lieu.veilles[0]
	v._corps.global_position = _lieu.to_global(Vector3(x, 0.05, z))
	if v.temps == Veille.Temps.ASSIS:
		v._se_lever()
	v._recharge = 0.0
	return v


# --- Ce qui ne change pas -----------------------------------------------------------------------

func _tester_autres_cartes() -> void:
	print("-- autres_cartes --")
	for carte: String in ["jeu", "jeanzantest"]:
		Catalogue.choisir_reglages(Cartes.CARTES[carte].get("reglages", ""))
		await _ouvrir(carte)
		_verifier(not Catalogue.systeme_actif("lieu_eglise_noire") and Lieu.trouver(self, "eglise_noire") == null,
			"%s : pas d'église" % carte)


# --- Le lieu --------------------------------------------------------------------------------------

func _tester_place() -> void:
	_verifier(_lieu.global_position.distance_to(Vector3(58.0, _lieu.global_position.y, -170.0)) < 0.1, "elle est à sa place")
	var vers: Vector3 = Vector3(30.0, 0.0, -117.0) - _lieu.global_position
	vers.y = 0.0
	_verifier(rad_to_deg(_lieu.global_basis.z.angle_to(vers)) < 2.0, "sa porte regarde le chemin")
	var feux: int = _lieu.find_children("*", "CPUParticles3D", true, false).size()
	_verifier(feux >= 11, "dix feux dehors, un dedans (%d)" % feux)
	for lande: Node in get_nodes_in_group("herbe_lande"):
		var masque: Image = lande.herbe.material_override.get_shader_parameter("masque").get_image()
		var zone: Vector4 = lande.herbe.material_override.get_shader_parameter("zone")
		for ou: Vector3 in [Vector3.ZERO, Vector3(-5.0, 0.0, -4.0), Vector3(-0.1, 0.0, 7.0)]:
			var la: Vector3 = _lieu.to_global(ou)
			var ici := Vector2i(Vector2(la.x - zone.x, la.z - zone.y) / Vector2(zone.z, zone.w) * Vector2(masque.get_size()))
			_verifier(masque.get_pixelv(ici).g == 0.0, "aucune herbe ne traverse le plancher en %s" % ou)
	var lampes: Array = _lieu.get_children().filter(func(n: Node) -> bool:
		return n is OmniLight3D or is_instance_valid(n.get("lampe")))
	_verifier(lampes.size() <= 3, "trois lampes dehors au plus, celle de la porte comprise (%d)" % lampes.size())
	# Du bas de l'allée au fond de la salle, à pied, sans aide.
	await _neuf(0.0, 50.0)
	var pilote := Pilote.new(_joueur, _lieu)
	var entre := await _attendre(func() -> bool:
		pilote._entrer()
		return _lieu.etape == "eveil", 25.0)
	pilote.lacher_tout()
	_verifier(entre, "on entre par la porte, à pied, jusqu'au fond (%.1v)" % _lieu.to_local(_joueur.global_position))
	_verifier(_lieu._dedans.visible, "de près, la salle se voit")
	_verifier(_lieu.find_children("*", "Label3D", true, false).filter(func(l: Label3D) -> bool: return l.visible).is_empty(),
		"aucun texte dans le lieu")


func _tester_calme() -> void:
	await _neuf(-0.1, 4.0)
	_regarder(-0.1, 20.0)
	await _images(180)
	_verifier(_lieu.etape == "veille" and not _lieu.engage, "près de la porte, rien ne commence")
	_verifier(_lieu.veilles.all(func(v: Node) -> bool: return v.temps == Veille.Temps.ASSIS), "ils restent assis, même dans le dos")
	# Sinon sa chute s'accumule, et il passe au travers du plancher en se levant.
	_verifier(_lieu.veilles.all(func(v: Node) -> bool: return v._corps.velocity.length() < 0.01),
		"assis, ils ne tombent pas %s" % [_lieu.veilles.map(func(v: Node) -> float: return v._corps.velocity.y)])


func _tester_regard() -> void:
	await _neuf(1.5, 0.0)
	var v: Node = await _un_seul(-4.5, 0.0)
	_regarder(-6.0, 0.0)
	await _images(10)
	var depart: Vector3 = v._corps.global_position
	await _images(180)
	_verifier(v.vu and v._corps.global_position.distance_to(depart) < 0.05, "vu à l'écran, il ne bouge pas en 3 s")
	_regarder(6.0, 0.0)
	await _images(60)
	# Il vient vers la lampe, donc devant la caméra : il peut rentrer dans l'image et s'y figer.
	_verifier(v._corps.global_position.distance_to(depart) > 1.0,
		"le dos tourné, il avance (%.1f m en 1 s)" % v._corps.global_position.distance_to(depart))
	_regarder(-6.0, 0.0)
	await _images(4)
	depart = v._corps.global_position
	await _images(60)
	_verifier(v._corps.global_position.distance_to(depart) < 0.1, "regardé de nouveau, il s'arrête aussitôt")


func _tester_poteau() -> void:
	await _neuf(1.5, 0.0)
	var v: Node = await _un_seul(-4.5, 0.0)
	_regarder(-6.0, 0.0)
	await _images(10)
	_verifier(v.vu, "rien devant : il est vu")
	var camera := root.get_camera_3d()
	var mur := StaticBody3D.new()
	mur.collision_layer = Calques.ARBRES
	var forme := CollisionShape3D.new()
	var boite := BoxShape3D.new()
	boite.size = Vector3(4.0, 6.0, 0.4)
	forme.shape = boite
	mur.add_child(forme)
	_lieu.add_child(mur)
	var entre: Vector3 = camera.global_position.lerp(v._corps.global_position + Vector3.UP, 0.8)
	mur.look_at_from_position(entre, camera.global_position)
	await _images(3)
	_verifier(not v.vu, "un poteau devant : il n'est plus vu")
	mur.queue_free()
	await _images(3)


func _tester_pause() -> void:
	await _neuf(1.5, 0.0)
	var v: Node = await _un_seul(-4.5, 0.0)
	_regarder(6.0, 0.0)
	await _images(20)
	paused = true  # ce que fait la longue-vue (longue_vue.gd)
	var depart: Vector3 = v._corps.global_position
	for i in 60:
		await process_frame
	_verifier(v._corps.global_position.is_equal_approx(depart), "le jeu figé, comme en longue-vue : personne n'avance")
	paused = false


func _tester_ricochet() -> void:
	await _neuf(1.5, 0.0)
	var v: Node = await _un_seul(-0.5, 0.0)
	_regarder(-6.0, 0.0)
	await _images(10)
	var vie: int = v._corps.personnage.obtenir_pv()
	v._corps.subir_degats(50)
	_verifier(v._corps.personnage.obtenir_pv() == vie, "figé, nos coups ricochent")
	v._se_fendre()
	v._corps.subir_degats(50)
	_verifier(v._corps.personnage.obtenir_pv() < vie, "fendu, ils passent")
	_verifier(await _attendre(func() -> bool: return v.temps != Veille.Temps.FENDU, 5.0), "la fente se referme")


## Il lève son ombre sur le héros, dos à la lampe. Faux s'il n'y arrive pas.
func _une_ombre() -> Node:
	await _neuf(-2.0, 0.0)
	var v: Node = await _un_seul(2.5, 0.0)
	_regarder(-6.0, 0.0)
	return v if await _attendre(func() -> bool: return v.frappe(), 8.0) else null


func _tester_ombre() -> void:
	var v := await _une_ombre()
	_verifier(v != null, "dos à la lampe, son ombre se lève")
	if v == null:
		return
	var heros: Vector3 = _lieu.to_local(_joueur.global_position)
	var lui: Vector3 = _lieu.to_local(v._corps.global_position)
	_verifier(lui.x > heros.x + 2.0, "il vient toujours du côté de la lampe (%.1f m derrière)" % (lui.x - heros.x))
	_verifier(not v.vu, "et hors de l'image")
	_verifier(v.touche(_joueur.global_position), "le héros est dans l'ombre")
	var vie := _perso.obtenir_pv()
	await _attendre(func() -> bool: return not v.frappe(), 3.0)
	_verifier(_perso.obtenir_pv() < vie, "resté dessous, il est blessé (%d %%)" % roundi(100.0 * (vie - _perso.obtenir_pv()) / _perso.obtenir_pv_max()))
	_regarder(6.0, 0.0)
	_verifier(await _attendre(func() -> bool: return v.temps == Veille.Temps.FENDU, 0.5), "retourné, on le trouve fendu, le bras planté")
	v = await _une_ombre()
	if v == null:
		return
	vie = _perso.obtenir_pv()
	var travers: Vector3 = v._sens.cross(Vector3.UP).normalized() * 2.2
	_joueur.global_position += travers
	await _attendre(func() -> bool: return not v.frappe(), 3.0)
	_verifier(_perso.obtenir_pv() == vie, "sorti de l'ombre, il n'a rien")
	v = await _une_ombre()
	if v == null:
		return
	_regarder(6.0, 0.0)
	await _images(20)
	_verifier(v.temps == Veille.Temps.LEVE, "regardé trop tôt, il reste dur, le bras à demi levé")
	var reste: float = v.tombe_dans()
	await _images(60)
	_verifier(is_equal_approx(v.tombe_dans(), reste), "et son geste n'avance plus")


func _tester_camera() -> void:
	await _neuf(1.5, 0.0)
	var v: Node = await _un_seul(3.5, 0.0)
	_lieu._dernier_coup = INF
	_lieu._camera_serree = 0.5
	_verifier(not _lieu.peut_frapper(v), "la caméra collée au mur : pas de coup")
	_lieu._camera_serree = float(_lieu.fiche["veille"]["camera_attend_s"]) + 0.1
	_verifier(_lieu.peut_frapper(v), "mais rester collé au mur ne protège pas toujours")
	_lieu._camera_serree = 0.0


func _tester_noir() -> void:
	await _neuf(1.5, 0.0)
	var v: Node = await _un_seul(-4.5, 0.0)
	_regarder(-6.0, 0.0)
	await _images(10)  # que la vue ait tourné : avant, il n'est pas vu et il bouge
	_lieu._immobiles = float(_lieu.fiche["vacille"]["apres_s"])
	_verifier(v._corps.modele_racine.get_node("Lueur").visible, "levé, une lueur froide le montre")
	_verifier(await _attendre(func() -> bool: return _lieu.dans_le_noir, 1.0), "personne ne bouge : la lampe baisse")
	await _images(2)
	_verifier(not v._corps.modele_racine.get_node("Lueur").visible, "dans le noir, sa lueur s'éteint aussi")
	var depart: Vector3 = v._corps.global_position
	_verifier(await _attendre(func() -> bool: return not _lieu.dans_le_noir, 3.0), "et remonte")
	_verifier(v._corps.global_position.distance_to(depart) > 0.5, "dans le noir, il a avancé")


func _tester_fuite() -> void:
	await _neuf(1.5, 0.0)
	await _attendre(func() -> bool: return _lieu.engage, 3.0)
	_poser(0.0, 48.0)
	_verifier(await _attendre(func() -> bool: return not _lieu.engage, 6.0), "parti, le combat s'arrête")
	await _images(5)
	_verifier(_lieu.etape == "veille" and int(_lieu.memoire.get("fuites", 0)) == 1, "la fuite est retenue, ils se rassoient")


func _tester_mort() -> void:
	await _neuf(1.5, 0.0)
	await _attendre(func() -> bool: return _lieu.engage, 3.0)
	_combat.recevoir_degats(_perso.obtenir_pv_max() * 20, true, "Veillé")
	_verifier(await _attendre(func() -> bool: return not _lieu.engage, 4.0), "mort, le combat s'arrête")
	await _attendre(func() -> bool: return _combat.est_vivant(), 30.0)
	_perso.restaurer_tout()
	await _images(120)


# --- Jouer pour de bon ------------------------------------------------------------------------------

func _jouer(maladresse: float, graine: int) -> Array:
	await _neuf(-0.1, 4.0)
	seed(graine)
	_lieu.tirage.seed = graine
	var pilote := Pilote.new(_joueur, _lieu)
	pilote.maladresse = maladresse
	pilote.tirage.seed = graine
	var fin := [""]
	var note := func(engage: bool, issue: String) -> void:
		if not engage:
			fin[0] = issue
	_lieu.engage_change.connect(note)
	var images := 0
	while fin[0] == "" and images < DUREE_MAX_S * 60.0:
		pilote.jouer()
		images += 1
		if _trace and images % 60 == 0:
			print("  ", images / 60, " s ", _lieu.to_local(_joueur.global_position).snappedf(0.1), " ",
				_lieu.veilles.filter(is_instance_valid).map(func(v: Node) -> String: return "%d %s vu:%s pv:%d" % [v.temps,
					_lieu.to_local(v._corps.global_position).snappedf(0.1), v.vu, v._corps.personnage.obtenir_pv()]))
		await physics_frame
	pilote.lacher_tout()
	_lieu.engage_change.disconnect(note)
	await _images(5)
	return [fin[0], images / 60.0, float(_perso.obtenir_pv()) / _perso.obtenir_pv_max(), _lieu.regles.duplicate()]


func _tester_pilote() -> void:
	var r: Array
	for graine: int in GRAINES:
		r = await _jouer(0.0, graine)
		print("  pilote, tirage %d : " % graine, r)
		_verifier(r[0] == Lieu.GAGNE, "tirage %d : le pilote gagne en %.0f s, il lui reste %.0f %% de sa vie" % [graine, r[1], r[2] * 100.0])
		if r[0] != Lieu.GAGNE:
			return
	_verifier(_lieu.etape == "ouverte" and _lieu._figes.is_empty(), "tous sont tombés en poussière")
	_verifier(_lieu._offrandes.size() == 3, "trois offrandes")
	var id: String = _lieu.fiche["recompense"]["choix"][1]
	_verifier(_lieu._choisir(id), "on en prend une")
	_verifier(id in str(root.get_node("Joueur").inventaire.cases()), "elle est dans le sac")
	_verifier(_lieu._offrandes.is_empty() and _lieu.memoire.get("choisi", false), "les deux autres s'en vont")
	_verifier(root.get_node("Sauvegarde").lieux["eglise_noire"]["etape"] == "ouverte", "la partie s'en souvient")


func _tester_maladroit() -> void:
	var r := await _jouer(1.0, 3)
	print("  maladroit : ", r)
	_verifier(r[2] < 0.7 or r[0] != Lieu.GAGNE, "qui ne s'écarte pas le paie (%.0f %% de vie)" % (r[2] * 100.0))
	_perso.restaurer_tout()


# --- Le journal -------------------------------------------------------------------------------------

func _ouvrir_le_journal() -> void:
	_debug = root.get_node("Debug")
	_journal = load("res://scripts/debug_log.gd").new()
	_journal.nb_logs_a_conserver = 0  # n'efface aucun ancien fichier
	_journal.verbosite = "minimal"
	root.add_child(_journal)
	_debug._modules["log"] = _journal


func _tester_journal() -> void:
	var texte := FileAccess.get_file_as_string(_journal._chemin_fichier)
	for quoi: String in ["eglise_noire : étape « eveil »", "eglise_noire : engagé", "un Veillé s'est levé",
			"lève son ombre vers le héros", "son ombre touche le héros", "s'abat sans toucher", "le coup ricoche",
			"fendu, il encaisse", "la lampe baisse", "la lampe remonte"]:
		_verifier(quoi in texte, "le fichier de partie dit : %s" % quoi)
	var fiche: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(FICHE))
	var trouve := RegEx.create_from_string(fiche["trace"]).search(texte)
	_verifier(trouve != null, "la ligne annoncée par sa fiche y est : %s" % ("" if trouve == null else trouve.get_string()))


func _fermer_le_journal() -> void:
	var fichiers := [_journal._premier_fichier, _journal._chemin_fichier]
	_debug._modules.clear()
	_journal.free()
	for fichier: String in fichiers:
		DirAccess.remove_absolute(fichier)

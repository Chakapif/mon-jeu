extends SceneTree
## =============================================================================
## test_infernal.gd — L'infernal : sa venue, son coup, sa chaleur, dans une vague
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_infernal.gd
## Sur la carte d'essai : une plate-forme en l'air (sol plat), puis une vraie vague.

const BancTalents := preload("res://scripts/banc_talents.gd")
const ARENE := Vector3(-180.0, 60.0, -180.0)
const Commandes := preload("res://scripts/commandes_terminal.gd")
const Renforts := preload("res://scripts/renforts_vague.gd")
const RegleDegats := preload("res://scripts/regle_degats.gd")
const Apparition := preload("res://scripts/apparition.gd")
const EffetZone := preload("res://scripts/effets_zone/effet_zone.gd")
const Cartes := preload("res://scripts/cartes.gd")
const SOL_FENDU := "infernal_sol_fendu"

# Les tours de frappe d'une vague (tours_de_frappe.gd), jamais libres.
class FauxTours extends RefCounted:
	var d_abord := false
	func demander(_ennemi: Node, presse := false, _parable := false) -> bool:
		d_abord = presse
		return false


var _echecs := 0
var _scene: Node
var _joueur: CharacterBody3D
var _perso: Personnage
var _ciel: Node3D
var _reglages: Dictionary  # la clé « infernal » de sa fiche
var _carnet: Node
var _sans_chemin := SansChemin.new()


## L'arène flotte à 60 m, hors de la carte des chemins : une fois celle-ci prête, il jugerait
## le héros inaccessible et renoncerait. Le résultat dépendait de la vitesse de l'ordinateur.
class SansChemin extends Node:
	func est_prete() -> bool:
		return false

	func chemin(_depart: Vector3, _arrivee: Vector3) -> PackedVector3Array:
		return PackedVector3Array()


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	print("=== Infernal ===")
	_ailleurs()
	var chemin: String = load("res://scripts/cartes.gd").CARTES["essai"]["scene"]
	change_scene_to_file(chemin)
	while current_scene == null or current_scene.scene_file_path != chemin:
		await process_frame
	await _images(5)
	_verifier(Catalogue.lister_erreurs().is_empty(), "données valides %s" % [Catalogue.lister_erreurs()])
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)
	Catalogue.forcer_systeme("quete_refaite_a_la_mort", false)
	_scene = current_scene
	_joueur = _scene.get_node("Player")
	_perso = root.get_node("Joueur").personnage
	BancTalents.savoir(root.get_node("Joueur"))  # sa case 2 pare, sa case 3 esquive
	_ciel = get_first_node_in_group("meteorites")
	_ciel.set_physics_process(false)
	_reglages = Catalogue.obtenir_pnj("infernal")["infernal"]
	_bloc(ARENE + Vector3(0.0, -0.5, 0.0), Vector3(120.0, 1.0, 120.0))
	_ouvrir_le_journal()

	_fiche()
	await _corps()
	await _sortie()
	await _poursuite()
	await _coup()
	await _sans_le_sol_fendu()
	await _derriere_lui()
	await _trop_lourd()
	await _les_deux_a_la_fois()
	await _chaleur()
	await _mort()
	await _devant_la_camera("infernal", 2.6)
	await _devant_la_camera("elephant_guerre", 3.0)
	await _commande()
	await _vague()

	_sans_chemin.free()
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _fiche() -> void:
	var fiche := Catalogue.obtenir_pnj("infernal")
	var petit := Catalogue.obtenir_pnj("squelette_guerrier")
	_verifier(fiche["poids_vague"] == 4 and fiche["tient_s"] == 4.0 * petit["tient_s"], "il vaut quatre squelettes")
	var attendu := RegleDegats.part_annoncee(fiche["delai_impact"])
	_verifier(absf(_reglages["part_de_vie"] / attendu - 1.0) <= RegleDegats.reglage("marge"),
			"son coup suit la règle des dégâts : %d %% de la vie" % roundi(_reglages["part_de_vie"] * 100.0))


# Le colosse de lave, ses gestes et la couleur de son feu : sur la carte d'essai seulement.
func _corps() -> void:
	await _poser(Vector3(20.0, 0.0, 0.0))
	var fiche := Catalogue.obtenir_pnj("infernal")
	var infernal := await _debout(Vector3.ZERO)
	var clips: Array = Array(infernal.lecteur.get_animation_list()).map(func(c: String) -> String: return c.get_file())
	var manquent := ["Repos", "Marche", "Ecrase", "Touche", "Mort", "Surgit", "Passe"].filter(func(c: String) -> bool: return not c in clips)
	_verifier(fiche["modele"].contains("infernal_lave") and manquent.is_empty(), "le colosse de lave a tous ses gestes %s" % [manquent])
	_verifier(infernal.lecteur.get_animation(infernal.bibliotheque_animations + "/Passe").loop_mode == Animation.LOOP_LINEAR, "il marche en boucle dans la porte")
	var squelette: Skeleton3D = infernal.find_children("*", "Skeleton3D", true, false)[0]
	_verifier(["spine", "chest", "head"].all(func(o: String) -> bool: return squelette.find_bone(o) >= 0), "et les os que le siège fait plier")
	var feu: Dictionary = fiche["feu"]
	var origines: Array = feu["selon_l_origine"].values() + [feu["couleur"]]
	_verifier(feu["couleurs"].values().all(func(c: Dictionary) -> bool: return c.has_all(["image", "force", "lueur", "flamme"]))
			and origines.all(func(c: String) -> bool: return feu["couleurs"].has(c)), "chaque feu est complet, et ceux qu'on demande existent")
	for couleur: String in feu["couleurs"]:
		infernal.free()
		infernal = _creer(ARENE)
		infernal.donnees["feu"] = feu.merged({"couleur": couleur, "selon_l_origine": {}}, true)
		infernal.get_node("Feu").allumer()
		var matiere := _matiere(infernal)
		_verifier(matiere != null and matiere.next_pass == null
				and matiere.get_shader_parameter("fentes").resource_path == feu["couleurs"][couleur]["image"]
				and ["pierre", "relief", "rugosite"].all(func(image: String) -> bool: return matiere.get_shader_parameter(image) != null),
				"feu %s : son image et sa pierre, en une seule passe" % couleur)
	_verifier("[infernal] feu %s" % feu["couleur"] in _journal(), "la couleur est dans le journal")
	infernal.free()
	await _flammes(feu["flammes"])
	for carte: String in ["", "jeanzantest"]:
		Catalogue.choisir_reglages(carte)
		var ailleurs := Catalogue.obtenir_pnj("infernal")
		_verifier(ailleurs["feu"].is_empty() and ailleurs["geste_porte"] == "" and not ailleurs["modele"].contains("infernal_lave"),
				"carte %s : l'infernal d'avant, inchangé" % ("de jeu" if carte == "" else carte))
	Catalogue.choisir_reglages("essai")
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)
	Catalogue.forcer_systeme("quete_refaite_a_la_mort", false)


# Elles suivent ses os, montent avec ses poings, se font rares de loin et meurent avec lui.
func _flammes(reglages: Dictionary) -> void:
	var infernal := await _debout(Vector3.ZERO)
	infernal.set_physics_process(false)
	var flammes: MultiMeshInstance3D = infernal.get_node("Feu").flammes
	var camera := Camera3D.new()
	_scene.add_child(camera)
	camera.make_current()
	camera.global_position = ARENE + Vector3(0.0, 3.0, reglages["pres_m"] - 1.0)
	await _images(2)
	var toutes: int = flammes.visibles
	camera.global_position = ARENE + Vector3(0.0, 3.0, reglages["loin_m"] + 1.0)
	await _images(2)
	_verifier(toutes == int(reglages["nombre"]) and flammes.visibles == ceili(toutes * reglages["part_de_loin"]), "%d flammes de près, %d de loin" % [toutes, flammes.visibles])
	camera.global_position = ARENE + Vector3(0.0, 3.0, 10.0)
	await _images(2)
	var sur_lui := range(toutes).all(func(i: int) -> bool:
		var p: Vector3 = flammes.pose(i).origin
		return p.y > -0.3 and p.y < 5.5 and Vector2(p.x, p.z).length() < 3.6)
	_verifier(sur_lui, "toutes plantées sur son corps")
	var poing: int = range(toutes).filter(func(i: int) -> bool: return flammes._points[i]["poing"])[0]
	var avant: float = flammes.pose(poing).basis.y.length()
	flammes._poings = 1.0
	await _images(1)
	_verifier(flammes.pose(poing).basis.y.length() > avant * 1.8, "ses poings s'embrasent quand il les lève")
	infernal.set_physics_process(true)
	infernal.subir_degats(9999999)
	await _images(130)
	_verifier(not flammes.visible, "mort, il s'éteint")
	infernal.free()
	camera.free()


func _matiere(infernal: Node) -> ShaderMaterial:
	var maille: MeshInstance3D = infernal.modele_racine.find_children("*", "MeshInstance3D", true, false)[0]
	return maille.get_active_material(0) as ShaderMaterial


func _sortie() -> void:
	await _poser(Vector3(20.0, 0.0, 0.0))
	var infernal := _creer(ARENE)
	infernal.sortir()
	var pv: int = infernal.personnage.obtenir_pv()
	await _images(5)
	_verifier(not infernal.est_sorti() and infernal.collision.disabled, "il sort de terre, sans gêner personne")
	infernal.subir_degats(50)
	_verifier(infernal.personnage.obtenir_pv() == pv, "et ne craint rien pendant ce temps")
	var images := 5
	while not infernal.est_sorti() and images < 400:
		await physics_frame
		images += 1
	_verifier(absf(images / 60.0 - _reglages["sortie_s"]) < 0.1, "debout en %.1f s" % (images / 60.0))
	await _images(2)
	_verifier(infernal.etat == infernal.Etat.POURSUITE and not infernal.collision.disabled, "il attaque aussitôt")
	var tete := _hauteur_de_la_tete(infernal)
	_verifier(tete > 1.95 and tete < 4.0, "il est grand : même voûté, sa tête est à %.1f m" % tete)
	infernal.free()


func _poursuite() -> void:
	await _poser(Vector3(20.0, 0.0, 0.0))
	var infernal := await _debout(Vector3.ZERO)
	await _images(120)
	var avance: float = infernal.global_position.x - ARENE.x
	_verifier(avance > 5.0, "il marche vers le héros (%.1f m en 2 s)" % avance)
	infernal.free()


func _coup() -> void:
	await _poser(Vector3(3.0, 0.0, 0.0))
	var infernal := await _debout(Vector3.ZERO)
	await _attendre_le_coup(infernal)
	_verifier(not infernal.zone.is_empty() and get_nodes_in_group("annonce_sol").size() == 1, "son coup est annoncé au sol")
	var sol: EffetZone = infernal.get_node("Vue")._sol
	_verifier(sol != null and sol.boss == "feu" and sol.geste == "esquiver" and _dessin_exact(infernal, sol),
			"le sol se fend, exactement là où ses poings touchent")
	_verifier(infernal.dans_la_zone(_joueur.global_position), "le héros est dedans")
	var images := 0
	var place: Vector3 = infernal.global_position
	_perso.restaurer_tout()
	infernal._colle.clear()
	infernal.infernal = _reglages.merged({"chaleur_part_par_s": 0.0}, true)  # le coup seul
	var pv := _perso.obtenir_pv()
	while not infernal.zone.is_empty() and images < 300:
		await physics_frame
		images += 1
	_verifier(absf(images / 60.0 - infernal.delai_impact) < 0.1, "il touche %.1f s plus tard" % (images / 60.0))
	_verifier(infernal.global_position.distance_to(place) < 0.1, "sans bouger pendant ce temps")
	var perte := float(pv - _perso.obtenir_pv()) / _perso.pv_max_sans_equipement()
	var voulue: float = _reglages["part_de_vie"]
	voulue = RegleDegats.avant_armure(voulue, infernal.rarete_de_reference()) * (1.0 - _perso.reduction_armure())
	_verifier(absf(perte - voulue) < 0.02, "immobile : %d %% de la vie perdus, %d attendus" % [roundi(perte * 100.0), roundi(voulue * 100.0)])
	await _images(30)
	_verifier(_joueur.global_position.x - ARENE.x > 5.0, "et repoussé (%.1f m)" % (_joueur.global_position.x - ARENE.x - 3.0))
	_verifier(get_nodes_in_group("annonce_sol").is_empty(), "l'annonce a disparu")
	_verifier("[infernal] frappe le sol, 1 touché(s)" in _journal(), "le coup est dans le journal")
	infernal.free()


# Partout autour, loin du bord de plus de 3 cm : fendu si et seulement si le coup y touche.
func _dessin_exact(infernal: Node3D, sol: EffetZone) -> bool:
	for i in 400:
		var ici := Vector3(randf_range(-1.4, 1.4), 0.0, randf_range(-1.4, 1.4)) * float(_reglages["rayon_m"])
		var bord := sol.jusqu_au_bord(ici)
		if absf(bord) > 0.03 and (bord > 0.0) != infernal.dans_la_zone(infernal.zone["centre"] + ici):
			return false
	return true


# Le système est réservé à la carte d'essai : ailleurs, même de force, il reste éteint.
func _ailleurs() -> void:
	for carte: String in ["jeu", "jeanzantest"]:
		Catalogue.choisir_reglages(Cartes.CARTES[carte]["reglages"])
		Catalogue.forcer_systeme(SOL_FENDU, true)
		_verifier(not Catalogue.systeme_actif(SOL_FENDU), "%s : l'infernal garde sa zone rouge" % carte)


# Ce que voient ces autres cartes : la même zone rouge qu'avant, le même délai, le même coup.
func _sans_le_sol_fendu() -> void:
	Catalogue.forcer_systeme(SOL_FENDU, false)
	await _poser(Vector3(3.0, 0.0, 0.0))
	var infernal := await _debout(Vector3.ZERO)
	await _attendre_le_coup(infernal)
	var zones := get_nodes_in_group("annonce_sol")
	_verifier(infernal.get_node("Vue")._sol == null and zones.size() == 1 and zones[0] is MeshInstance3D
			and zones[0].material_override.albedo_color.is_equal_approx(infernal.get_node("Vue").ROUGE), "système éteint : la zone rouge d'avant")
	_perso.restaurer_tout()
	var pv := _perso.obtenir_pv()
	var images := 0
	while not infernal.zone.is_empty() and images < 300:
		await physics_frame
		images += 1
	_verifier(absf(images / 60.0 - infernal.delai_impact) < 0.1 and _perso.obtenir_pv() < pv, "et le même coup, %.1f s plus tard" % (images / 60.0))
	infernal.free()
	Catalogue.forcer_systeme(SOL_FENDU, true)
	await _images(5)


func _derriere_lui() -> void:
	await _poser(Vector3(3.0, 0.0, 0.0))
	var infernal := await _debout(Vector3.ZERO)
	await _attendre_le_coup(infernal)
	_joueur.global_position = ARENE + Vector3(-2.6, 0.05, 0.0)  # dans son dos, pas contre lui
	_perso.restaurer_tout()
	var pv := _perso.obtenir_pv()
	while not infernal.zone.is_empty():
		await physics_frame
	_verifier(_perso.obtenir_pv() >= pv, "passé dans son dos : rien")
	# Interrompu par la mort du héros, ou parce qu'il rentre : la zone s'en va.
	await _attendre_le_coup(infernal)
	infernal.oublier_joueur()
	await _images(3)
	_verifier(infernal.zone.is_empty() and get_nodes_in_group("annonce_sol").is_empty(), "coup abandonné : l'annonce part avec lui")
	infernal.free()


func _trop_lourd() -> void:
	await _poser(Vector3(3.0, 0.0, 0.0))
	var infernal := await _debout(Vector3.ZERO)
	await _attendre_le_coup(infernal)
	var place: Vector3 = infernal.global_position
	infernal.repousser(Vector3.LEFT, 5.0)
	infernal.etourdir(2.0)
	await _images(20)
	_verifier(not infernal.zone.is_empty() and infernal.global_position.distance_to(place) < 0.1,
			"trop lourd : ni repoussé, ni étourdi")
	var combat: Node = _joueur.get_node("CombatJoueur")
	_perso.restaurer_tout()
	combat.lancer_case(1)
	await physics_frame
	var garde: bool = combat.bouclier_leve()
	var pv := _perso.obtenir_pv()
	while not infernal.zone.is_empty():
		garde = garde and combat.bouclier_leve()
		await physics_frame
	_verifier(garde and _perso.obtenir_pv() < pv, "le bouclier n'arrête pas son coup")
	if combat.bouclier_leve():
		combat._baisser_le_bouclier()
	infernal.free()


# Au pire, une météorite et son coup touchent au même instant, tous deux centrés sur le
# héros. Il comprend en une demi-seconde : chaque geste du jeu doit le sortir de là.
func _les_deux_a_la_fois() -> void:
	const REACTION := 30  # images
	for geste: String in ["pas_droite", "reculer", "dash"]:
		await _poser(Vector3(3.0, 0.0, 0.0))
		var infernal := await _debout(Vector3.ZERO)
		await _attendre_le_coup(infernal)
		_joueur.global_position = infernal.zone["centre"] + Vector3.UP * 0.05
		_joueur.cap = 0.0 if geste == "dash" else -PI / 2.0  # de côté, ou face à lui
		var chute: Node3D = _ciel.faire_tomber(infernal.zone["centre"])
		chute.temps = float(chute.reglages["annonce_s"]) - infernal.delai_impact
		_perso.restaurer_tout()
		var pv := _perso.obtenir_pv()
		await _images(REACTION)
		if geste == "dash":
			_joueur.get_node("CombatJoueur").lancer_case(2)
		else:
			Input.action_press(geste)
		var images := REACTION
		var sorti := 0
		while images < 300 and (not infernal.zone.is_empty() or chute.etape == chute.Etape.ANNONCE):
			await physics_frame
			images += 1
			if sorti == 0 and not infernal.dans_la_zone(_joueur.global_position) \
					and not chute.dans_la_zone(_joueur.global_position):
				sorti = images
		if geste != "dash":
			Input.action_release(geste)
		_verifier(sorti > 0 and _perso.obtenir_pv() >= pv,
				"les deux coups à la fois, « %s » : dehors en %.2f s, réaction comprise, sur %.1f" % [
				geste, sorti / 60.0, infernal.delai_impact])
		chute.free()
		infernal.free()
		await _images(10)


func _chaleur() -> void:
	await _poser(Vector3(1.2, 0.0, 0.0))
	var infernal := await _debout(Vector3.ZERO)
	infernal._recharge = 1000.0  # il ne frappe pas : la chaleur seule
	infernal._colle.clear()
	_perso.restaurer_tout()
	var pv := _perso.obtenir_pv()
	await _images(54)
	_verifier(_perso.obtenir_pv() >= pv, "collé à lui moins d'une seconde : rien")
	await _images(80)
	var perte := float(pv - _perso.obtenir_pv()) / _perso.pv_max_sans_equipement()
	_verifier(perte > 0.005 and perte < 0.06, "ensuite, sa chaleur brûle un peu (%.1f %%)" % (perte * 100.0))
	_verifier(_joueur.find_child("Brulure*", false, false) != null, "et cela se voit")
	_joueur.global_position = ARENE + Vector3(6.0, 0.05, 0.0)
	await _images(3)
	_verifier(infernal._colle.is_empty(), "loin de lui, il refroidit")
	infernal.free()


func _mort() -> void:
	await _poser(Vector3(3.0, 0.0, 0.0))
	var infernal := await _debout(Vector3.ZERO)
	await _attendre_le_coup(infernal)
	infernal.subir_degats(1)
	_verifier(not infernal.zone.is_empty(), "un coup reçu ne l'interrompt pas")
	infernal.subir_degats(infernal.personnage.obtenir_pv())
	await _images(3)
	_verifier(not infernal.est_vivant() and infernal.zone.is_empty() and get_nodes_in_group("annonce_sol").is_empty(),
			"mort : son coup s'arrête")
	_verifier(not infernal.get_node("Vue").get_child(0).get_node("Etincelles").emitting, "et il s'éteint")
	infernal.free()


# Un géant entre la caméra et le héros : on voit au travers, et seulement là.
func _devant_la_camera(id: String, ecart: float) -> void:
	await _poser(Vector3.ZERO)
	var rig: Node3D = _joueur.camera_rig
	rig.spring_arm.spring_length = 6.0
	rig.pitch_pivot.rotation.x = deg_to_rad(-12.0)
	var geant := Apparition.creer(id)
	geant.position = ARENE + Vector3(0.0, 0.0, 30.0)
	geant.set_meta("poste_bulle", true)
	_scene.add_child(geant)
	geant.set_physics_process(false)
	await _images(20)
	var vers_la_camera: Vector3 = _joueur.global_position.direction_to(root.get_camera_3d().global_position)
	vers_la_camera = Vector3(vers_la_camera.x, 0.0, vers_la_camera.z).normalized()
	var voulue := Catalogue.reglage("geant_transparence")
	for cas: Array in [["devant le héros", vers_la_camera * ecart, voulue], ["derrière lui", -vers_la_camera * ecart, 0.0],
			["à côté", vers_la_camera.cross(Vector3.UP) * (ecart + 1.5), 0.0]]:
		geant.global_position = ARENE + cas[1]
		geant.reset_physics_interpolation()
		await _images(20)
		var mailles: Array = geant.modele_racine.find_children("*", "MeshInstance3D", true, false)
		_verifier(not mailles.is_empty() and mailles.all(func(m: MeshInstance3D) -> bool:
			return is_equal_approx(m.transparency, cas[2])), "%s %s : transparent à %d %%" % [
			id, cas[0], roundi(mailles[0].transparency * 100.0)])
	_verifier("[camera] %s cache le héros" % root.get_node("Debug").id_de(geant) in _journal(), "et le journal le dit")
	# Son attaque part pendant qu'il est transparent : l'annonce, elle, reste pleine.
	geant.global_position = ARENE + vers_la_camera * ecart
	geant.reset_physics_interpolation()
	await _images(20)
	if id == "infernal":
		geant.get_node("Vue")._montrer_la_zone({"centre": ARENE, "rayon": 3.0, "duree": 1.3})
	else:
		geant.charger(-vers_la_camera, ecart)
	await _images(20)
	var signes: Array = get_nodes_in_group("annonce_sol").filter(func(z: Node) -> bool: return geant.is_ancestor_of(z))
	var dessins: Array = []
	for signe: Node in signes:
		dessins.append_array([signe] + signe.find_children("*", "GeometryInstance3D", true, false))
	dessins = dessins.filter(func(d: Node) -> bool: return d is GeometryInstance3D)
	var corps: Array = geant.modele_racine.find_children("*", "MeshInstance3D", true, false)
	_verifier(corps.all(func(m: MeshInstance3D) -> bool: return is_equal_approx(m.transparency, voulue))
		and not dessins.is_empty() and dessins.all(func(d: GeometryInstance3D) -> bool: return d.transparency == 0.0),
		"%s attaque, transparent : son annonce au sol reste bien visible" % id)
	geant.global_position = ARENE + vers_la_camera * ecart
	geant.reset_physics_interpolation()
	geant.subir_degats(geant.personnage.obtenir_pv())
	await _images(30)
	_verifier(geant.modele_racine.find_children("*", "MeshInstance3D", true, false)[0].transparency == 0.0, "mort : son corps redevient plein")
	geant.free()


func _commande() -> void:
	await _poser(Vector3.ZERO)
	_joueur.global_position = Vector3(-120.0, 3.0, 60.0)
	await _images(30)
	var reponse := Commandes.executer("/infernal")
	_verifier(reponse.begins_with("Une météorite tombe") and _ciel.get_child_count() == 1, "/infernal : %s" % reponse)
	await _images(int(Catalogue.reglages_meteorites()["annonce_s"] * 60.0) + 10)
	var venus := get_nodes_in_group("ennemis").filter(func(e: Node) -> bool: return e.get("id_pnj") == "infernal")
	_verifier(venus.size() == 1 and "[infernal] sort de terre" in _journal(), "il sort du cratère, et c'est dans le journal")
	for venu: Node in venus:
		venu.free()
	_ciel.get_child(0).free()


# Une carte écrit « renforts_vague » dans ses données : la règle suffit.
func _vague() -> void:
	var vagues: Node = _scene.get_node("Vagues")
	var ou := [{"x": -120.0, "z": 60.0, "rayon": 6.0}, {"x": -100.0, "z": 60.0, "rayon": 6.0}]
	Catalogue.reglages_vagues()["renforts_vague"] = [{"vague": 2, "jusqu_a": 2, "nombre": 2, "ennemi": "infernal",
			"systeme": "meteorites", "arrivee": "meteorite", "ou": ou}]
	_verifier(Renforts.de_la_vague(1).is_empty() and Renforts.de_la_vague(2) == ["infernal", "infernal"], "deux infernaux à la vague 2 seulement")
	_joueur.global_position = Vector3(-110.0, 3.0, 50.0)
	_perso.invulnerable = true
	vagues.lancer(2)
	var chutes := 0
	for i in 600:
		await physics_frame
		chutes = maxi(chutes, get_nodes_in_group("meteorites")[0].get_child_count())
		if vagues.restants() > 0 and vagues._a_creer.is_empty() and vagues._retenues.is_empty():
			break
	var venus: Array = vagues.ennemis_vivants().filter(func(e: Node) -> bool: return e.id_pnj == "infernal")
	_verifier(chutes == 2 and venus.size() == 2, "deux météorites, puis deux infernaux (%d, %d)" % [chutes, venus.size()])
	var bien_places := venus.size() == 2
	for i in venus.size():
		var ici: Vector3 = venus[i].poste
		bien_places = bien_places and Vector2(ici.x - ou[i]["x"], ici.z - ou[i]["z"]).length() <= 6.1
	_verifier(bien_places, "là où la carte le demande")
	var couleurs := venus.map(func(e: Node) -> String: return e.get_node("Feu").couleur)
	_verifier(couleurs == ["orange", "orange"], "ceux des vagues ont le feu orange %s" % [couleurs])
	var attendus: int = Catalogue.reglages_vagues()["premiere_vague"] + Catalogue.reglages_vagues()["par_vague"] - 8
	_verifier(vagues.ennemis_vivants().size() - venus.size() == maxi(attendus, 0), "chacun prend la place de quatre squelettes")
	for infernal: Node in venus:
		_verifier(is_equal_approx(infernal.force, vagues.renfort("degats_par_vague", 2)), "renforcé comme la vague")
	var tours := FauxTours.new()
	venus[0].tours = tours
	venus[0]._recharge = 0.0
	_verifier(not venus[0]._peut_frapper(Vector3(venus[0]._devant().x, 0.0, venus[0]._devant().y)) and tours.d_abord,
			"il attend son tour, et passe avant les coups simples")
	# Sans le système, la règle ne vaut rien.
	vagues.arreter()
	await _images(3)
	_verifier(get_nodes_in_group("meteorites")[0].get_child_count() == 0, "vague arrêtée : plus de cratère ni de météorite")
	Catalogue.forcer_systeme("meteorites", false)
	_verifier(Renforts.de_la_vague(2).is_empty(), "météorites éteintes : aucun infernal dans les vagues")
	Catalogue.forcer_systeme("meteorites", true)


# --- Aides ---------------------------------------------------------------------

func _creer(lieu: Vector3) -> CharacterBody3D:
	var infernal := Apparition.creer("infernal")
	infernal.position = lieu
	infernal.set_meta("poste_bulle", true)
	_scene.add_child(infernal)
	infernal._navigation = _sans_chemin
	return infernal


# Déjà sorti de terre, prêt à se battre.
func _debout(ecart: Vector3) -> CharacterBody3D:
	var infernal := _creer(ARENE + ecart)
	infernal.sortir()
	infernal._sort = 0.01
	await _images(2)
	return infernal


func _attendre_le_coup(infernal: Node) -> void:
	for i in 600:
		if not infernal.zone.is_empty():
			return
		_perso.restaurer_tout()
		await physics_frame


func _hauteur_de_la_tete(infernal: Node3D) -> float:
	var squelette: Skeleton3D = infernal.find_children("*", "Skeleton3D", true, false)[0]
	var tete := squelette.get_bone_global_pose(squelette.find_bone("head"))
	return (squelette.global_transform * tete).origin.y - infernal.global_position.y


func _poser(ecart: Vector3) -> void:
	_perso.restaurer_tout()
	_joueur.global_position = ARENE + ecart + Vector3.UP * 0.05
	_joueur.velocity = Vector3.ZERO
	await _images(10)
	_perso.restaurer_tout()


func _ouvrir_le_journal() -> void:
	_carnet = load("res://scripts/debug_log.gd").new()
	_carnet.nb_logs_a_conserver = 0  # n'efface aucun ancien fichier
	_carnet.verbosite = "minimal"
	root.add_child(_carnet)
	root.get_node("Debug")._modules["log"] = _carnet


func _journal() -> String:
	return FileAccess.get_file_as_string(_carnet._chemin_fichier)


func _bloc(centre: Vector3, taille: Vector3) -> void:
	var corps := StaticBody3D.new()
	var collision := CollisionShape3D.new()
	var forme := BoxShape3D.new()
	forme.size = taille
	collision.shape = forme
	corps.add_child(collision)
	corps.position = centre
	_scene.add_child(corps)


func _images(n: int) -> void:
	for i in n:
		await physics_frame


func _verifier(condition: bool, texte: String) -> void:
	if not condition:
		_echecs += 1
	print(("[OK]    " if condition else "[ECHEC] ") + texte)

extends SceneTree
## =============================================================================
## test_gardes_des_feux.gd — Les gardes des bûchers d'alarme ne sont là que pendant la quête 10 bis
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_gardes_des_feux.gd
## Sur la vraie carte d'essai : une partie neuve (le loup de la quête 1 est au pied de leur colline),
## la quête 10 bis, une partie écrite puis rouverte au milieu, et la suite de l'histoire.
## Hors de l'histoire, le bouton « Y aller », /lieu feux et /lieu feux veille les montrent toujours.

const Cartes := preload("res://scripts/cartes.gd")
const LieuVivant := preload("res://scripts/lieux/lieu_vivant.gd")
const GARDES := ["feux_fonceur", "feux_souffleur"]
const LOUP := Vector3(25.0, 0.0, 40.0)
const AUTOUR_DU_LOUP_M := 30.0
const COPIE := "user://test_gardes_des_feux.json"

var _nb := 0
var _echecs := 0
var _lignes: Array[String] = []
var _auto: Node


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, intitule: String) -> void:
	_nb += 1
	if not condition:
		_echecs += 1
	print(("[OK]    " if condition else "[ECHEC] ") + intitule)


func _lancer() -> void:
	print("=== Les gardes des feux, pendant la quête 10 bis seulement ===")
	root.size = Vector2i(1280, 720)
	_auto = root.get_node("Sauvegarde")
	_effacer()
	_auto.chemin = COPIE
	root.get_node("Debug").ligne_notee.connect(func(t: String) -> void: _lignes.append(t))
	await _ouvrir()
	await _partie_neuve()
	await _pendant_la_quete()
	await _rouverte()
	await _apres()
	await _hors_de_l_histoire()
	_auto.actif = false
	_effacer()
	print("\nBilan : %d / %d tests réussis" % [_nb - _echecs, _nb])
	quit(1 if _echecs > 0 else 0)


func _effacer() -> void:
	for reste: String in [COPIE, COPIE + ".precedent"]:
		if FileAccess.file_exists(reste):
			DirAccess.remove_absolute(reste)


func _ouvrir() -> void:
	Catalogue.choisir_reglages("essai")
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)
	Catalogue.forcer_systeme("quete_refaite_a_la_mort", false)
	_auto.demarrer()
	change_scene_to_file(Cartes.CARTES["essai"]["scene"])
	await _images(5)
	for i in 60 * 60:
		var lieu := LieuVivant.trouver(self, "feux")
		if lieu != null and lieu.etape != "" and root.get_node_or_null("Histoire") != null:
			break
		await physics_frame
	root.get_node("Joueur").personnage.immortel = true  # ce test compte des gardes, il ne juge aucun combat
	await _images(180)


func _images(nombre: int) -> void:
	for i in nombre:
		await physics_frame


func _d() -> RefCounted:
	return root.get_node("Histoire").deroulement


func _en_cours() -> String:
	return str(_d().quete_en_cours().get("id", ""))


# Ceux de la carte entière, où qu'ils soient : pas seulement ceux que le lieu connaît.
func _gardes() -> Array:
	return get_nodes_in_group("ennemis").filter(func(e: Node) -> bool:
		return e.get("id_pnj") in GARDES and not e.is_queued_for_deletion() and e.est_vivant())


func _aucun(quand: String) -> void:
	_verifier(_gardes().is_empty(), "%s : aucun garde des feux (%d, quête « %s »)" % [quand, _gardes().size(), _en_cours()])


func _tous_la(quand: String) -> void:
	var lieu := LieuVivant.trouver(self, "feux")
	var voulus := 0
	for bucher: Dictionary in lieu.fiche["buchers"]:
		voulus += bucher.get("gardes", []).size()
	_verifier(voulus == 2 and _gardes().size() == voulus, "%s : les %d gardes sont debout (%d, quête « %s »)" % [quand, voulus, _gardes().size(), _en_cours()])


func _histoire(numero: String) -> void:
	root.get_node("Histoire")._commande({"numero": numero})
	await _images(90)


# --- L'histoire -------------------------------------------------------------------------------

func _partie_neuve() -> void:
	print("\n-- Partie neuve --")
	_verifier(_en_cours() == "01_trois_tas_d_os", "la première quête est en cours (%s)" % _en_cours())
	_aucun("partie neuve")
	var pres := get_nodes_in_group("ennemis").filter(func(e: Node) -> bool:
		return e is Node3D and e.has_method("est_vivant") and e.est_vivant() and Vector2(e.global_position.x - LOUP.x, e.global_position.z - LOUP.z).length() < AUTOUR_DU_LOUP_M)
	var du_loup := pres.filter(func(e: Node) -> bool: return e.get_meta("origine", "") == "gardien du loup")
	var noms := du_loup.map(func(e: Node) -> String: return e.id_pnj)
	noms.sort()
	_verifier(noms == ["squelette_bretteur", "squelette_guerrier", "squelette_guerrier"], "le loup garde ses trois squelettes %s" % [noms])
	print("   à moins de %d m du loup : %s" % [AUTOUR_DU_LOUP_M, pres.map(func(e: Node) -> String:
		return "%s niveau %s, %d de vie" % [e.id_pnj, Catalogue.obtenir_pnj(e.id_pnj).get("niveau", "?"), e.personnage.obtenir_pv_max()])])


func _pendant_la_quete() -> void:
	print("\n-- Quête 10 bis --")
	_d().preparer("10")
	await _images(60)
	_aucun("quête 10, juste avant")
	await _histoire("10b")
	_verifier(_en_cours() == "10b_les_sept_feux", "la quête 10 bis est en cours (%s)" % _en_cours())
	_tous_la("quête 10 bis")
	var lieu := LieuVivant.trouver(self, "feux")
	_verifier(not _gardes().is_empty() and _gardes().all(func(g: Node3D) -> bool: return lieu._a_plat(g.global_position, lieu.buchers[1].global_position) < 15.0),
		"ils tiennent la colline, à moins de 15 m du deuxième bûcher")


func _rouverte() -> void:
	print("\n-- Écrite pendant la quête, puis rouverte --")
	_verifier(_auto._sauvegarder_partie(), "la partie s'écrit")
	await _ouvrir()
	_verifier(_en_cours() == "10b_les_sept_feux", "rouverte, la même quête (%s)" % _en_cours())
	_tous_la("rouverte")


func _apres() -> void:
	print("\n-- Après la quête --")
	for garde in 10:
		if _en_cours() != "10b_les_sept_feux":
			break
		_d().finir_etape()
	await _images(90)
	_verifier(_en_cours() == "11_la_nuit_du_grand_siege", "la quête d'après est en cours (%s)" % _en_cours())
	_aucun("quête finie")
	_verifier(_lignes.any(func(l: String) -> bool: return l.begins_with("[lieu] feux : gardes levés")) \
		and _lignes.any(func(l: String) -> bool: return l.begins_with("[lieu] feux : gardes repartis")), "leur venue et leur départ sont au journal")


# --- Y venir pour l'essayer ---------------------------------------------------------------------

func _hors_de_l_histoire() -> void:
	print("\n-- Hors de l'histoire --")
	var panneau := current_scene.find_child("PanneauEssais", true, false)
	var ligne := {"id": "feux", "lieu": [-32.0, 0.5, 156.0], "commande": "", "retour": ""}
	await _histoire("2")
	_aucun("quête 2")
	panneau.essayer(ligne)
	await _images(60)
	_tous_la("bouton « Y aller »")
	await _histoire("3")
	_aucun("l'histoire reprend, à une autre quête")
	for commande: String in ["/lieu feux", "/lieu feux veille"]:
		load("res://scripts/commandes_terminal.gd").executer(commande)
		await _images(60)
		_tous_la(commande)
		await _histoire("3")
		_aucun("puis la même quête, reprise à son début")

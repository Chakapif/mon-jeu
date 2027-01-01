extends SceneTree
## =============================================================================
## trace_ennemis.gd — Ce que font les ennemis, pas à pas, pour comparer deux versions
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://outils/trace_ennemis.gd -- genres
##   godot --headless --fixed-fps 60 --path . -s res://outils/trace_ennemis.gd -- carte jeanzantest
## Même hasard à chaque fois. Une ligne « TRACE » par relevé : place, état, geste, vie du héros.
## Deux versions qui se conduisent pareil écrivent les mêmes lignes (diff). Ne se sert que de ce
## que les deux versions ont : rien de cibles_des_ennemis.gd ici.

const BancCombat := preload("res://scripts/banc_combat.gd")
const Apparition := preload("res://scripts/apparition.gd")
const Cartes := preload("res://scripts/cartes.gd")
const Assaut := preload("res://scripts/assaut.gd")
const TOUS_LES := 6      # pas de physique entre deux relevés
const DUREE := 1200      # pas par genre
const GENRES := ["squelette_guerrier", "squelette_hache", "squelette_bretteur", "squelette_hache_bouclier", "squelette_chevalier",
	"squelette_golem", "noye_gabier", "noye_harponneur", "infernal", "squelette_arbaletrier", "squelette_mage_feu",
	"squelette_mage_foudre", "necromancien", "elephant_guerre", "seigneur_draugr", "garde_du_seigneur", "feux_fonceur",
	"feux_souffleur", "garde_du_tumulus", "garde_du_tumulus_hache", "gardien_etoile", "gardien_ogre", "gardien_yeti",
	"gardien_elementaire", "gardien_geant", "gobelin_voleur", "groupe"]
## Ceux des vagues du château : Jeanzantest seulement, avec ses réglages.
const GENRES_DU_CHATEAU := ["brute", "tireur_de_vague", "squelette_guerrier", "squelette_mage_feu", "groupe"]

## Le banc flotte à 300 m, hors de la carte des chemins : ici tout est plat, on va tout droit.
class ToutDroit extends Node:
	func est_prete() -> bool:
		return false
	func chemin(_depart: Vector3, _arrivee: Vector3) -> PackedVector3Array:
		return PackedVector3Array()
	func mene_a(_depart: Vector3, _arrivee: Vector3) -> bool:
		return true
	func point_praticable(point: Vector3) -> Vector3:
		return point
	func au_plus_pres(point: Vector3) -> Vector3:
		return point
	func par_un_passage(_chemin: PackedVector3Array) -> bool:
		return false

class FauxLieu extends Node3D:
	var heros: Node3D

var _banc := BancCombat.new()
var _tout_droit := ToutDroit.new()


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	root.get_node("Sauvegarde").actif = false
	var mots := OS.get_cmdline_user_args()
	if mots[0] == "carte":
		await _carte(mots[1])
	else:
		await _genres(mots.slice(1))
	print("FIN DE LA TRACE")
	_tout_droit.free()
	quit(0)


func _semer() -> void:
	seed(20270101)
	load("res://scripts/ennemi.gd").tirage.seed = 7


func _genres(voulus: PackedStringArray) -> void:
	root.add_child(_banc)
	await _genres_de("essai", GENRES, voulus)
	await _genres_de("jeanzantest", GENRES_DU_CHATEAU, voulus)


func _genres_de(carte: String, genres: Array, voulus: PackedStringArray) -> void:
	_banc.ennemis.clear()
	Catalogue.choisir_reglages(Cartes.CARTES[carte]["reglages"])
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)
	Catalogue.forcer_systeme("quete_refaite_a_la_mort", false)
	await _banc.ouvrir(carte)
	for genre: String in genres:
		if not voulus.is_empty() and not genre in voulus:
			continue
		await _banc.vider()
		_semer()
		var eux := []
		if genre == "groupe":
			for i in 6:
				eux.append(await _venir(GENRES[i + 7 if i > 3 else i], Vector3(3.0 * i - 7.0, 0.0, 9.0)))
		else:
			eux.append(await _venir(genre, Vector3(0.0, 0.0, 9.0)))
		await _relever("%s (%s)" % [genre, carte], eux, DUREE)


func _venir(genre: String, ecart: Vector3) -> Node3D:
	var id: String = {"brute": "squelette_hache", "tireur_de_vague": "squelette_arbaletrier"}.get(genre, genre)
	var e: Node3D = Apparition.creer(id)
	if id.begins_with("gardien_") and id != "gardien_etoile":
		var iles: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://scripts/bdd/data/gardiens_iles.json"))
		e.set_script(load("res://scripts/gardien.gd"))
		e.id_pnj = id
		e.reglage = iles["monstres"][id]
		e.gains = iles["butin"]
		e.centre_ile = BancCombat.SOL
		e.rayon_ile = 40.0
		e.actif = true
	elif id == "gardien_etoile" or id == "gobelin_voleur":
		e.set_script(load("res://scripts/%s.gd" % ("gardien_etoile" if id == "gardien_etoile" else "voleur")))
		e.id_pnj = id
	e.position = BancCombat.SOL + ecart + Vector3.UP * 0.05
	_banc.scene.add_child(e)
	e.reapparition = 0.0
	e._navigation = _tout_droit
	_banc.ennemis.append(e)
	for geste: Node in e.gestes:
		if "_hasard" in geste and geste._hasard is RandomNumberGenerator:
			geste._hasard.seed = 11
			geste.attendre(3.0)
	if id.begins_with("feux_"):
		var feux: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://scripts/bdd/data/lieux_vivants/feux.json"))
		var lieu := FauxLieu.new()
		lieu.heros = _banc.joueur
		_banc.scene.add_child(lieu)
		lieu.global_position = BancCombat.SOL
		_banc.ennemis.append(lieu)
		(load("res://scripts/lieux/coup_de_garde.gd") as GDScript).new().preparer(e, feux["gardes"][id.trim_prefix("feux_")]["coup"], lieu)
	if genre == "brute":
		e.coup_leve = (load("res://scripts/coup_de_brute.gd") as GDScript).new(e, Assaut.reglages()["speciaux"]["brute"]["coup"])
		e.add_child(e.coup_leve)
	elif genre == "tireur_de_vague":
		e.approche = float(Assaut.reglages()["tirs"]["approche_m"])
		e.coup_leve = (load("res://scripts/tir_de_vague.gd") as GDScript).new(e, Assaut.reglages()["tirs"])
		e.add_child(e.coup_leve)
	if e.has_method("sortir"):
		e.sortir()
	return e


# Les vrais ennemis d'une carte : le héros va de l'un à l'autre, et les laisse faire.
func _carte(nom: String) -> void:
	var chemin: String = Cartes.CARTES[nom]["scene"]
	Catalogue.choisir_reglages(Cartes.CARTES[nom]["reglages"])
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)
	Catalogue.forcer_systeme("quete_refaite_a_la_mort", false)
	change_scene_to_file(chemin)
	while current_scene == null or current_scene.scene_file_path != chemin:
		await process_frame
	var navigation: Node = load("res://scripts/navigation_ennemis.gd").pour(current_scene.get_node("Player"))
	for i in 7200:
		if navigation.est_prete():
			break
		await physics_frame
	for i in 120:
		await physics_frame
	_semer()
	_effacer_le_hasard_du_chargement()
	var heros: CharacterBody3D = current_scene.get_node("Player")
	var vus := {}
	for essai in 8:
		var choisi: Node3D = null
		for e: Node in get_nodes_in_group("ennemis"):
			if e.get("id_pnj") != null and e.est_vivant() and not vus.has(e.id_pnj) and e.get("donnees") != null and e.donnees["attitude"] == "hostile":
				choisi = e
				break
		if choisi == null:
			break
		vus[choisi.id_pnj] = true
		heros.global_position = choisi.global_position + Vector3(3.0, 0.5, 3.0)
		heros.velocity = Vector3.ZERO
		await _relever("%s, près de %s" % [nom, choisi.id_pnj], [choisi], 600)
	print("TRACE %s : %d ennemis, %d genres" % [nom, get_nodes_in_group("ennemis").size(), vus.size()])


# Chaque ennemi a tiré au hasard, en naissant avec la carte, son geste de repos et ses attentes :
# avant que le hasard soit fixé. On donne les mêmes à tous, dans les deux versions.
func _effacer_le_hasard_du_chargement() -> void:
	for e: Node in get_nodes_in_group("ennemis"):
		if not "gestes" in e or not "anim_repos" in e:
			continue
		if e.donnees.get("famille", "") == "squelette":
			e.anim_repos = "Idle"
			if e.etat == e.Etat.REPOS:
				e._jouer("Idle")
		for geste: Node in e.gestes:
			for attente: String in ["_attente_bond", "_attente_esquive", "_attente_pas"]:
				if attente in geste:
					geste.set(attente, 1.0)
			if "_hasard" in geste and geste._hasard is RandomNumberGenerator:
				geste._hasard.seed = 11


func _relever(quoi: String, eux: Array, pas: int) -> void:
	var moi: Personnage = root.get_node("Joueur").personnage
	var pris := 0
	var vie := moi.obtenir_pv()
	for i in pas:
		await physics_frame
		seed(20270101 + i)  # le reste du jeu tire aussi au hasard, à l'heure de la vraie horloge
		pris += maxi(vie - moi.obtenir_pv(), 0)
		if moi.obtenir_pv() < moi.obtenir_pv_max() * 0.9 or not moi.est_vivant():
			moi.restaurer_tout()
		vie = moi.obtenir_pv()
		if i % TOUS_LES != 0:
			continue
		var morceaux := PackedStringArray()
		for e: Variant in eux:
			if is_instance_valid(e):
				morceaux.append("%s %d %s %d" % [(e as Node3D).global_position.snappedf(0.01), e.etat, e.lecteur.current_animation, e.personnage.obtenir_pv()])
		print("TRACE %s %d | %s | pris %d" % [quoi, i, " ; ".join(morceaux), pris])

extends SceneTree
## =============================================================================
## test_cibles_des_ennemis.gd — Un allié attire les ennemis, puis ils reviennent au héros
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_cibles_des_ennemis.gd
## Après « -- », une ou plusieurs parties : seulement celles-là (lancer(), plus bas).
## Chaque genre d'ennemi : il vise l'allié et le blesse, l'allié tombe, l'allié disparaît, la durée
## finit, le héros reprend des coups. « Sans allié, rien ne change » : outils/trace_ennemis.gd.

const BancCombat := preload("res://scripts/banc_combat.gd")
const Apparition := preload("res://scripts/apparition.gd")
const Cibles := preload("res://scripts/cibles_des_ennemis.gd")
const AllieVise := preload("res://scripts/allie_vise.gd")
const AllieDEssai := preload("res://scripts/allie_d_essai.gd")
const CibleDeMission := preload("res://scripts/cible_de_mission.gd")
const Mission := preload("res://scripts/mission.gd")
const MarcheDeVague := preload("res://scripts/marche_de_vague.gd")
const Assaut := preload("res://scripts/assaut.gd")
const Cartes := preload("res://scripts/cartes.gd")

const MELEE := ["squelette_guerrier", "squelette_hache", "squelette_bretteur", "squelette_hache_bouclier", "noye_gabier"]
const TIREURS := ["squelette_arbaletrier", "squelette_mage_feu", "squelette_mage_foudre", "noye_harponneur", "necromancien"]
const LOURDS := ["squelette_chevalier", "squelette_golem", "infernal", "elephant_guerre"]
const GARDES := ["garde_du_seigneur", "feux_fonceur", "feux_souffleur", "garde_du_tumulus", "garde_du_tumulus_hache"]
const BOSS_PRETS := ["seigneur_draugr", "gardien_etoile", "gardien_ogre", "gardien_yeti", "gardien_elementaire", "gardien_geant"]
const SCRIPTS_D_ATTAQUE := ["ennemi", "coup_annonce", "conduite_vive", "charge_parable", "coup_de_brute", "infernal", "necromancien",
	"gardien", "gardien_etoile", "elephant", "lieux/coup_de_garde", "bousculade", "explosion"]
const LONGTEMPS := {"duree_s": 60.0, "rayon_m": 30.0, "lache_m": 60.0}
const PLACE := Vector3(7.0, 0.0, 8.0)   # de l'allié, le héros est au milieu
const DEVANT := Vector3(0.0, 0.0, 8.0)  # de l'ennemi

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

var _echecs := 0
var _controles := 0
var _banc := BancCombat.new()
var _tout_droit := ToutDroit.new()
var _lignes: Array[String] = []


func _initialize() -> void:
	lancer.call_deferred()


func lancer() -> void:
	print("=== Cibles des ennemis ===")
	root.get_node("Sauvegarde").actif = false
	root.get_node("Debug").ligne_notee.connect(func(ligne: String) -> void: _lignes.append(ligne))
	root.add_child(_banc)
	await _ouvrir("essai")
	var demandees := OS.get_cmdline_user_args()
	for partie: Array in [["regles", _regles], ["melee", _chacun.bind(MELEE)], ["tireurs", _chacun.bind(TIREURS)],
			["lourds", _chacun.bind(LOURDS)], ["gardes", _chacun.bind(GARDES)], ["boss", _boss], ["vagues", _vagues],
			["passe", _qui_passe], ["fins", _fins], ["heros", _mort_du_heros], ["monde", _autre_monde]]:
		if demandees.is_empty() or partie[0] in demandees:
			print("-- %s --" % partie[0])
			await partie[1].call()
	print("=== %d contrôle(s), %d échec(s) ===" % [_controles, _echecs])
	_tout_droit.free()
	quit(1 if _echecs > 0 else 0)


func _verifier(condition: bool, texte: String) -> void:
	_controles += 1
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	if not condition:
		_echecs += 1


## Secondes écoulées avant que ce soit vrai, -1.0 si jamais.
func _attendre(condition: Callable, limite: float) -> float:
	for i in roundi(limite * 60.0):
		if condition.call():
			return i / 60.0
		if _banc.combat.est_vivant() and _pv() * 2 < _banc.donnees.personnage.obtenir_pv_max():
			_banc.donnees.personnage.restaurer_tout()  # le héros d'essai n'a pas de quoi tenir contre un boss
		await physics_frame
	return -1.0


func _pv() -> int:
	return _banc.donnees.personnage.obtenir_pv()


func _journal(morceau: String) -> int:
	return _lignes.filter(func(ligne: String) -> bool: return "[cible]" in ligne and morceau in ligne).size()


# --- Faire venir chacun comme le jeu le fait -------------------------------------------------

func _venir(id: String, ecart := DEVANT) -> Node3D:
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
	elif id == "gardien_etoile":
		e.set_script(load("res://scripts/gardien_etoile.gd"))
		e.id_pnj = id
	e.position = BancCombat.SOL + ecart + Vector3.UP * 0.05
	_banc.scene.add_child(e)
	e.reapparition = 0.0
	e.distance_abandon = 0.0
	e._navigation = _tout_droit
	e.pv_max = 1000000
	e.personnage.definir_pv_max(1000000)
	e.personnage.definir_pv(1000000)
	_banc.ennemis.append(e)
	if id.begins_with("feux_"):
		_donner_son_coup(e, id.trim_prefix("feux_"))
	if e.has_method("sortir"):
		e.sortir()
		await _attendre(e.est_sorti, 8.0)
	await _banc.images(5)
	return e


func _donner_son_coup(e: Node3D, sorte: String) -> void:
	var feux: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://scripts/bdd/data/lieux_vivants/feux.json"))
	var lieu := FauxLieu.new()
	lieu.heros = _banc.joueur
	_banc.scene.add_child(lieu)
	lieu.global_position = BancCombat.SOL
	_banc.ennemis.append(lieu)
	(load("res://scripts/lieux/coup_de_garde.gd") as GDScript).new().preparer(e, feux["gardes"][sorte]["coup"], lieu)


func _allie(ou := PLACE, a_lui := {"solidite": 50.0}) -> Node3D:
	var allie := AllieDEssai.poser(_banc.scene, BancCombat.SOL + ou, a_lui)
	_banc.ennemis.append(allie)  # le banc les retire ensemble
	return allie


# --- Les règles, sans combat ----------------------------------------------------------------

func _regles() -> void:
	# Un ennemi neuf doit être rangé quelque part : ordinaire et essayé, boss, ou jamais.
	var regles := Cibles.reglages()
	var ranges: Array = MELEE + TIREURS + LOURDS + GARDES + regles["boss"].keys() + regles["jamais"].keys()
	var oublies := Catalogue.filtrer_pnjs(func(p: Dictionary) -> bool:
		return (p["attitude"] == "hostile" or p["rang"] == "boss") and not p["essai"]).map(func(p: Dictionary) -> String: return p["id"]) \
		.filter(func(id: String) -> bool: return not id in ranges)
	_verifier(oublies.is_empty(), "chaque ennemi de la table est rangé ; oubliés : %s" % [oublies])
	_verifier(regles["boss"].values().all(func(oui: bool) -> bool: return not oui), "aucun boss ne se laisse attirer pour l'instant")
	# Ce qu'une attaque demande au combat de sa cible, l'allié doit savoir y répondre.
	var siens: Array = (AllieVise as GDScript).get_script_method_list().map(func(f: Dictionary) -> String: return f["name"]) \
		+ (AllieVise as GDScript).get_script_property_list().map(func(f: Dictionary) -> String: return f["name"]) \
		+ (AllieVise as GDScript).get_script_signal_list().map(func(f: Dictionary) -> String: return f["name"])
	var demande := {}
	for nom: String in SCRIPTS_D_ATTAQUE:
		for trouve in RegEx.create_from_string("\\bcombat\\.(\\w+)").search_all(FileAccess.get_file_as_string("res://scripts/%s.gd" % nom)):
			demande[trouve.get_string(1)] = nom
	var manquent := demande.keys().filter(func(nom: String) -> bool: return not nom in siens and not nom in ["has_method", "insaisissable"])
	_verifier(demande.size() > 8 and manquent.is_empty(), "%d questions posées au combat, sans réponse : %s" % [demande.size(), manquent])
	# Une seule vie : celle qu'il a déjà.
	var corps := Node3D.new()
	_banc.scene.add_child(corps)
	var vie := CibleDeMission.poser(corps, "un défenseur", 60, 0.35)
	var moi := AllieVise.declarer(corps, "un défenseur")
	_verifier(moi.vie == vie and AllieVise.declarer(corps, "encore") == moi and AllieVise.de(corps) == moi, "sa vie d'avant sert, et il ne se déclare qu'une fois")
	var heros: int = _banc.donnees.personnage.pv_max_sans_equipement()
	moi.recevoir_degats(roundi(heros * 0.5))
	_verifier(vie.pv == 30, "un coup d'une demi-vie de héros lui prend la moitié de la sienne : %d sur 60" % vie.pv)
	_verifier(not corps.is_in_group("joueur") and moi.attirer("à vide") == 0, "il n'est pas un héros, et n'attire personne quand il est seul")
	corps.free()
	# Ceux qu'on n'attire jamais, et les boss.
	await _banc.vider()
	var allie := _allie()
	for id: String in ["mannequin", "seigneur_draugr", "gardien_ogre"]:
		var e := await _venir(id)
		_verifier(allie.moi.attirer("essai", LONGTEMPS) == 0 and e.attire_par == null and _journal(id) > 0, "%s : non, et le journal dit pourquoi" % id)
		e.free()


# --- Chaque genre ------------------------------------------------------------------------------

func _chacun(genres: Array) -> void:
	for id: String in genres:
		await _un_genre(id)


func _un_genre(id: String, preparer := Callable()) -> void:
	await _banc.vider()
	_banc.donnees.personnage.invulnerable = false
	var e := await _venir(id)
	if preparer.is_valid():
		preparer.call(e)
	_verifier(e._joueur == _banc.joueur and e.attire_par == null, "%s : d'abord le héros" % id)
	var allie := _allie()
	var lui: String = root.get_node("Debug").id_de(e) + " en"  # l'éléphant vient avec deux archers, attirés aussi
	var siennes := func() -> int: return _lignes.filter(func(l: String) -> bool: return lui in l and "s'en prend à" in l).size()
	allie.moi.attirer("essai", LONGTEMPS)
	var pris := await _attendre(func() -> bool: return e.attire_par == allie.moi, 8.0)
	_verifier(pris >= 0.0 and e._joueur == allie and siennes.call() == 1, "%s : il se tourne vers l'allié en %.1f s, une ligne au journal" % [id, pris])
	await _banc.images(90)  # une flèche partie avant finit son vol
	var vie := _pv()
	var blesse := await _attendre(func() -> bool: return allie.perdu() > 0, 25.0)
	_verifier(blesse >= 0.0, "%s : il blesse l'allié en %.1f s" % [id, blesse])
	await _banc.secondes(4.0)
	_verifier(_pv() >= vie, "%s : le héros, à l'écart, n'a rien pris (%d, puis %d)" % [id, vie, _pv()])
	_verifier(siennes.call() == 1, "%s : pas une ligne de plus en se battant" % id)
	# La durée finit.
	allie.moi.attirer("encore", LONGTEMPS.merged({"duree_s": 0.3}, true))
	var libre := await _attendre(func() -> bool: return e.attire_par == null, 12.0)
	_verifier(libre >= 0.2 and e._joueur == _banc.joueur, "%s : la durée finie, il revient au héros (%.1f s)" % [id, libre])
	await _reprend_le_heros(e, "%s : et il le blesse de nouveau" % id)
	# L'allié tombe, au milieu d'un coup si possible.
	await _remettre(e)
	allie.moi.attirer("essai", LONGTEMPS)
	await _attendre(func() -> bool: return e.attire_par != null and e.coup_en_cours(), 15.0)
	allie.moi.vie.recevoir(1000000, null)
	_verifier(e.attire_par == null and e._joueur == _banc.joueur and not allie.moi.est_vivant(), "%s : l'allié tombé, il revient aussitôt" % id)
	await _reprend_le_heros(e, "%s : sans rester planté" % id)
	# L'allié disparaît d'un coup.
	await _remettre(e)
	var autre := _allie(Vector3(-7.0, 0.0, 8.0))
	autre.moi.attirer("essai", LONGTEMPS)
	await _attendre(func() -> bool: return e.attire_par != null and e.coup_en_cours(), 15.0)
	_banc.ennemis.erase(autre)
	autre.free()
	_verifier(e.attire_par == null and e._joueur == _banc.joueur, "%s : l'allié effacé, il revient aussitôt" % id)
	await _reprend_le_heros(e, "%s : sans rester planté non plus" % id)


# Le héros et l'ennemi à leurs places du début, plus rien en l'air.
func _remettre(e: Node3D) -> void:
	call_group("projectiles_ennemis", "queue_free")
	_banc.donnees.personnage.restaurer_tout()
	_banc.joueur.global_position = BancCombat.SOL + Vector3.UP * 0.05
	_banc.joueur.velocity = Vector3.ZERO
	e.global_position = BancCombat.SOL + DEVANT + Vector3.UP * 0.05
	e.reset_physics_interpolation()
	await _banc.images(10)


func _reprend_le_heros(e: Node3D, texte: String) -> void:
	_banc.donnees.personnage.restaurer_tout()
	var vie := _pv()
	var s := await _attendre(func() -> bool: return _pv() < vie, 25.0)
	_verifier(s >= 0.0, "%s, en %.1f s%s" % [texte, s, "" if s >= 0.0 else " ; état %d, à %.1f m, héros vivant %s, répit %s, en %s" % [
		e.etat, e.global_position.distance_to(_banc.joueur.global_position), _banc.combat.est_vivant(),
		_banc.donnees.personnage.repit, _banc.joueur.global_position.snappedf(0.1)]])


func _boss() -> void:
	for id: String in BOSS_PRETS:
		Cibles.reglages()["boss"][id] = true  # ce que changerait une réponse « oui »
		await _un_genre(id)
		Cibles.reglages()["boss"][id] = false
	Cibles.reglages()["boss"]["garm"] = true
	var faux := await _venir("squelette_guerrier")
	faux.id_pnj = "garm"
	_verifier(Cibles.refus(faux) == "boss : pas encore prêt", "un boss à la conduite bien à lui refuse encore, et le dit")
	Cibles.reglages()["boss"]["garm"] = false


# --- Les vagues ----------------------------------------------------------------------------------

func _ouvrir(carte: String) -> void:
	_banc.ennemis.clear()
	Catalogue.choisir_reglages(Cartes.CARTES[carte]["reglages"])
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)
	Catalogue.forcer_systeme("quete_refaite_a_la_mort", false)
	await _banc.ouvrir(carte)
	# Les coups comptent, aucun ne le tue. Sans armure, trois étoiles du gardien de l'étoile, appelées
	# avant que l'allié l'attire, le tuaient : il se relevait au départ de la carte, à 348 m, et
	# l'ennemi n'avait plus personne à reprendre (11 tours sur 64).
	_banc.donnees.personnage.immortel = true


func _vagues() -> void:
	# La Brute et le tireur qui vise n'existent que dans les vagues du château : Jeanzantest.
	await _ouvrir("jeanzantest")
	await _un_genre("squelette_hache", func(e: Node3D) -> void:
		e.coup_leve = (load("res://scripts/coup_de_brute.gd") as GDScript).new(e, Assaut.reglages()["speciaux"]["brute"]["coup"])
		e.add_child(e.coup_leve)
		e.inebranlable = true)
	await _un_genre("squelette_arbaletrier", func(e: Node3D) -> void:
		var fiche: Dictionary = Assaut.reglages()["tirs"]
		e.approche = float(fiche["approche_m"])
		e.coup_leve = (load("res://scripts/tir_de_vague.gd") as GDScript).new(e, fiche)
		e.add_child(e.coup_leve))
	await _ouvrir("essai")
	# Sa route attend, puis lui est rendue ; le héros est loin.
	await _banc.vider()
	_banc.joueur.global_position = BancCombat.SOL + Vector3(0.0, 0.05, -70.0)
	var e := await _venir("squelette_guerrier", Vector3(20.0, 0.0, 20.0))
	var marche := MarcheDeVague.new(e, {"repere_m": 14, "lache_m": 24, "talonne_m": 5, "rancune_s": 1}, Vector3.ZERO)
	marche.aller(BancCombat.SOL + Vector3(-60.0, 0.0, 20.0), BancCombat.SOL + Vector3(-70.0, 0.0, 20.0))
	e.marche = marche
	e._changer_etat(e.Etat.MARCHE)  # le héros est si loin qu'il dormirait
	await _banc.images(20)
	_verifier(e.etat == e.Etat.MARCHE, "en vague : il suit sa route")
	var allie := _allie(Vector3(12.0, 0.0, 26.0))
	allie.moi.attirer("essai", LONGTEMPS.merged({"duree_s": 8.0}, true))
	var blesse := await _attendre(func() -> bool: return allie.perdu() > 0, 8.0)
	_verifier(blesse >= 0.0 and e.marche == marche, "en vague : il quitte sa route pour l'allié, en %.1f s" % blesse)
	await _attendre(func() -> bool: return e.attire_par == null, 12.0)
	var reprise := await _attendre(func() -> bool: return e.etat == e.Etat.MARCHE, 12.0)
	_verifier(reprise >= 0.0, "en vague : ensuite il la reprend (%.1f s)" % reprise)
	# Une mission : même chose, son coffre l'attend.
	await _banc.vider()
	_banc.joueur.global_position = BancCombat.SOL + Vector3(0.0, 0.05, -70.0)
	var mineur := await _venir("squelette_guerrier", Vector3(20.0, 0.0, 20.0))
	var coffre := Node3D.new()
	_banc.scene.add_child(coffre)
	_banc.ennemis.append(coffre)
	coffre.global_position = BancCombat.SOL + Vector3(-10.0, 0.0, 20.0)
	var vie := CibleDeMission.poser(coffre, "le coffre", 100000, 1.0)
	Mission.donner(mineur, vie)
	await _banc.images(20)
	allie = _allie(Vector3(12.0, 0.0, 26.0))
	allie.moi.attirer("essai", LONGTEMPS.merged({"duree_s": 8.0}, true))
	blesse = await _attendre(func() -> bool: return allie.perdu() > 0, 8.0)
	_verifier(blesse >= 0.0, "en mission : il la quitte pour l'allié, en %.1f s" % blesse)
	var repris := await _attendre(func() -> bool: return vie.pv < vie.pv_max, 40.0)
	_verifier(repris >= 0.0, "en mission : ensuite il va frapper son coffre (%.1f s)" % repris)


# --- Le héros passe dans le coup ------------------------------------------------------------------

func _qui_passe() -> void:
	for id: String in ["squelette_guerrier", "squelette_golem", "infernal", "squelette_arbaletrier", "feux_souffleur"]:
		await _banc.vider()
		var e := await _venir(id)
		var allie := _allie(Vector3(0.0, 0.0, 18.0))
		allie.moi.attirer("essai", LONGTEMPS)
		await _attendre(func() -> bool: return e.attire_par != null, 8.0)
		await _attendre(func() -> bool: return allie.perdu() > 0, 20.0)
		_banc.donnees.personnage.restaurer_tout()
		var vie := _pv()
		# Entre les deux, tout près de l'allié : dans le coup, ou sur la route de la flèche.
		var s := await _attendre(func() -> bool:
			_banc.joueur.global_position = allie.global_position.move_toward(e.global_position, 0.7) + Vector3.UP * 0.05
			_banc.joueur.velocity = Vector3.ZERO
			return _pv() < vie, 20.0)
		_verifier(s >= 0.0 and e.attire_par == allie.moi, "%s : le héros entre les deux prend le coup aussi, en %.1f s" % [id, s])


# --- Les autres fins ------------------------------------------------------------------------------

func _fins() -> void:
	await _banc.vider()
	var e := await _venir("squelette_guerrier")
	var allie := _allie()
	var signes := [0, 0]  # qui montre un signe sur ceux qu'il tient doit toujours pouvoir l'enlever
	allie.moi.a_attire.connect(func(_e: Node3D) -> void: signes[0] += 1)
	allie.moi.a_lache.connect(func(_e: Node3D, _p: String) -> void: signes[1] += 1)
	# Trop loin.
	allie.moi.attirer("essai", {"duree_s": 60.0, "rayon_m": 30.0, "lache_m": 12.0})
	await _attendre(func() -> bool: return e.attire_par != null, 8.0)
	allie.global_position += Vector3(60.0, 0.0, 0.0)
	var s := await _attendre(func() -> bool: return e.attire_par == null, 8.0)
	_verifier(s >= 0.0 and _journal("trop loin") > 0, "l'allié s'éloigne : il revient au héros en %.1f s, et c'est écrit" % s)
	# Un second allié le prend au premier ; le premier finit sa durée sans le lui reprendre.
	allie.global_position = BancCombat.SOL + PLACE
	var second := _allie(Vector3(-7.0, 0.0, 8.0))
	allie.moi.attirer("le premier", LONGTEMPS.merged({"duree_s": 4.0}, true))
	await _attendre(func() -> bool: return e.attire_par == allie.moi, 8.0)
	second.moi.attirer("le second", LONGTEMPS)
	s = await _attendre(func() -> bool: return e.attire_par == second.moi, 8.0)
	await _banc.secondes(6.0)
	_verifier(s >= 0.0 and e.attire_par == second.moi and allie.moi.combien_le_visent() == 0, "le dernier allié qui attire l'emporte, et le garde")
	# La fumée : il lâche tout.
	e.perdre_de_vue(1.0)
	await _banc.secondes(0.5)
	_verifier(e.attire_par == null, "dans la fumée, il lâche l'allié")
	await _banc.secondes(1.0)
	# Hors du rayon : personne. À la limite, seulement les proches.
	second.free()
	_banc.ennemis.erase(second)
	_verifier(allie.moi.attirer("trop court", {"rayon_m": 0.5}) == 0 and e.attire_par == null, "hors du rayon, il reste au héros")
	# Un ennemi retiré de la carte puis remis, pendant qu'il est attiré.
	allie.moi.attirer("essai", LONGTEMPS)
	await _attendre(func() -> bool: return e.attire_par != null, 8.0)
	_banc.scene.remove_child(e)
	await _banc.secondes(0.5)
	_verifier(e.attire_par == null and allie.moi.combien_le_visent() == 0, "retiré de la carte, il est lâché")
	_banc.scene.add_child(e)
	e._navigation = _tout_droit
	await _reprend_le_heros(e, "remis, il s'en prend au héros")
	# Un ennemi tué pendant qu'il est attiré.
	allie.moi.attirer("essai", LONGTEMPS)
	await _attendre(func() -> bool: return e.attire_par != null, 8.0)
	e.personnage.definir_pv(1)
	e.subir_degats(10)
	await _banc.secondes(0.5)
	_verifier(signes[0] == 4 and signes[1] == 4, "chaque ennemi annoncé pris est annoncé lâché, quelle que soit la fin : %s" % [signes])
	_verifier(not e.est_vivant() and allie.moi.combien_le_visent() == 0 and not allie.moi.is_physics_processing(), "tué, il ne compte plus, et l'allié ne surveille plus rien")


# --- Le héros meurt ------------------------------------------------------------------------------

func _mort_du_heros() -> void:
	_banc.donnees.personnage.immortel = false  # ici, il meurt pour de vrai
	for id: String in ["squelette_guerrier", "squelette_arbaletrier", "elephant_guerre", "infernal"]:
		await _banc.vider()
		var e := await _venir(id)
		var allie := _allie()
		allie.moi.attirer("essai", LONGTEMPS)
		await _attendre(func() -> bool: return allie.perdu() > 0, 25.0)
		var tenait: bool = e.attire_par == allie.moi
		_banc.combat.tuer(true, "essai")
		await _banc.images(3)
		_verifier(tenait and e.attire_par == null and (e._joueur == null or e._joueur == _banc.joueur), "%s : le héros mort, il lâche l'allié" % id)
		var perdu: int = allie.perdu()
		await _banc.secondes(5.0)
		_verifier(allie.perdu() == perdu, "%s : et ne le frappe plus" % id)
		await _attendre(func() -> bool: return _banc.combat.est_vivant(), 20.0)
		_verifier(_banc.combat.est_vivant() and is_instance_valid(e), "%s : le héros est revenu au château, la partie continue" % id)
	_banc.donnees.personnage.immortel = true


# --- Un autre monde --------------------------------------------------------------------------------

func _autre_monde() -> void:
	await _banc.vider()
	var e := await _venir("squelette_guerrier")
	var tireur := await _venir("squelette_arbaletrier", Vector3(3.0, 0.0, 12.0))
	var allie := _allie()
	allie.moi.attirer("essai", LONGTEMPS)
	await _attendre(func() -> bool: return e.attire_par != null and tireur.attire_par != null and allie.perdu() > 0, 25.0)
	_verifier(e.attire_par != null and tireur.attire_par != null, "deux ennemis attirés quand on change de monde")
	_banc.ennemis.clear()  # ils partent avec la carte
	var ailleurs: String = Cartes.CARTES["grand_siege"]["scene"]
	Cartes.aller(self, ailleurs)
	await _attendre(func() -> bool: return current_scene != null and current_scene.scene_file_path == ailleurs, 120.0)
	await _banc.secondes(2.0)
	_verifier(current_scene.scene_file_path == ailleurs and get_nodes_in_group(Cibles.GROUPE).is_empty() \
		and get_nodes_in_group("ennemis").all(func(n: Node) -> bool: return n.get("attire_par") == null),
		"l'autre monde s'ouvre : ni l'allié, ni personne qu'il attire")
	await _ouvrir("essai")
	await _banc.vider()
	var la := await _venir("squelette_guerrier")
	await _reprend_le_heros(la, "de retour, un ennemi s'en prend au héros")

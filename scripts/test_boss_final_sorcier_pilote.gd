extends SceneTree
## =============================================================================
## test_boss_final_sorcier_pilote.gd — Le combat final joué en entier par pilote.gd
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_boss_final_sorcier_pilote.gd
##   … -- 3 : à partir de la phase 3 seulement ; … -- 3 trace : une ligne par seconde ;
##   … -- 1 graine=12 : un autre tirage des attaques
##   … -- trajets : ses déplacements seulement, autour des armes et par-dessus des trous
##
## Dans le vrai jeu (carte d'essai), avec le héros que le combat attend (niveau 60, tout
## en épique, à l'arc), par la commande /phase : à 1 point de vie, la phase recommence. Les
## plateformes sont les mannequins de l'ossature ; les fantômes sont les vrais, s'ils existent.
## Code de sortie 1 si un test échoue.

const Pilote := preload("res://scripts/boss_final/sorcier/pilote.gd")
const CombatFinal := preload("res://scripts/boss_final/ossature/combat_final.gd")
const Butin := preload("res://scripts/butin.gd")
const Cartes := preload("res://scripts/cartes.gd")
const OutilsJoueur := preload("res://scripts/boss_final/ossature/outils_joueur.gd")
const Commandes := preload("res://scripts/commandes_terminal.gd")
const Etape := CombatFinal.Etape
const NIVEAU := 60  # celui qui ouvre le portail
const PIECES := ["arc", "casque", "collier", "epaulieres", "cape", "cuirasse", "brassards", "gantelets",
	"ceinturon", "jambieres", "bottes", "anneau_vie", "anneau_esprit", "gemme"]
const LIMITE_S := 1500.0
const PAS_S := 1.0 / 60.0
const MANA_D_UN_SORT := 35

var _joueur: CharacterBody3D
var _final: CombatFinal
var _pilote: Pilote
var _personnage: Personnage
var _echecs := 0
var _trace := false
var _phase := 1            # celle qui se joue
var _reprises := {}        # phase -> fois où il a fallu la recommencer
var _erreurs := {}         # phase -> erreurs
var _durees := {}          # phase -> secondes passées contre le Sorcier
var _a_sec := {}           # phase -> dont sans assez de mana pour la foudre
var _suites := {}          # phase -> ce que le Sorcier lui a demandé, dans l'ordre
var _avant := ""
var _reste_avant := 0.0
var _gagne := false
var _force := []           # ce qui fait la force du héros au départ
var _perte := ""           # mort, arme perdue ou coups affaiblis en route : c'est un échec
var _vie_min := 100
var _perdus := 0           # éléments détruits par le Sorcier : un passage trop long


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(ok: bool, texte: String) -> void:
	print("[OK]    " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1


func _lancer() -> void:
	var arguments := OS.get_cmdline_user_args()
	var depart := int(arguments[0]) if not arguments.is_empty() else 1
	_trace = "trace" in arguments
	var graine := 7
	for argument in arguments:
		if argument.begins_with("graine="):
			graine = int(argument.trim_prefix("graine="))
	seed(graine)
	await _ouvrir_la_carte()
	if "trajets" in arguments:
		await _tester_les_armes()
		await _tester_les_trous()
		print("\n%s" % ("TOUT EST OK" if _echecs == 0 else "%d ECHEC(S)" % _echecs))
		quit(1 if _echecs > 0 else 0)
		return
	var temps := await _jouer(depart)
	_verifier(_gagne, "le pilote bat le Sorcier, de la phase %d à la fin, en %s" % [depart, _minutes(temps)])
	for phase: int in _durees:
		print("        phase %d : %.0f s contre lui, dont %.0f s sans mana, %d reprise(s), erreurs %s"
			% [phase, _durees[phase], _a_sec.get(phase, 0.0), _reprises.get(phase, 0), _erreurs.get(phase, [])])
		print("            %s" % " ".join(_suites.get(phase, [])))
	_verifier(_perte == "", "en vie, avec son niveau et toutes ses pièces du début à la fin %s" % _perte)
	print("        vie : %d %% à la fin, %d %% au plus bas" % [_vie(), _vie_min])
	_verifier(_perdus == 0, "aucun élément perdu (%d)" % _perdus)
	_verifier(_reprises.is_empty(), "sans jamais tomber à 1 point de vie %s" % _reprises)
	print("\n%s" % ("TOUT EST OK" if _echecs == 0 else "%d ECHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)


func _ouvrir_la_carte() -> void:
	Catalogue.choisir_reglages("essai")
	Catalogue.forcer_systeme("boss_final", true)
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)
	root.get_node("Joueur").reinitialiser()
	change_scene_to_file(Cartes.CARTES["essai"]["scene"])
	for i in 900:
		await process_frame
		if i > 10 and current_scene != null and current_scene.is_node_ready():
			break
	root.get_node("Sauvegarde").actif = false
	_joueur = current_scene.get_node("Player")
	_personnage = root.get_node("Joueur").personnage
	_final = get_first_node_in_group("boss_final")
	_personnage.gagner_niveaux(NIVEAU - _personnage.obtenir_niveau())  # avec la vie de ces niveaux
	for id: String in PIECES:
		var objet := Butin.cle(id, ReglagesBossFinal.rarete(ReglagesBossFinal.SORCIER), NIVEAU)
		root.get_node("Joueur").inventaire.ajouter(objet, 1)
		if not root.get_node("Joueur").equiper(Catalogue.obtenir_objet(id).get("emplacement", ""), objet):
			_verifier(false, "équipé : " + id)
	_personnage.restaurer_tout()


## Joue de la phase [param depart] à la dernière arme. Rend la durée, en secondes.
func _jouer(depart: int) -> float:
	_phase = depart
	_final.termine.connect(func(gagne: bool) -> void: _gagne = gagne)
	_final.essai.vaincu.connect(func() -> void: _reprises[_phase] = _reprises.get(_phase, 0) + 1)
	print(Commandes.executer("/phase %d" % depart))
	_pilote = Pilote.new(_joueur, _final)
	_final.mannequins = true  # le Sorcier est là ; pour les plateformes, voir plus haut
	var ecoutees: Punitions
	var etape := -1
	var temps := 0.0
	_force = _force_du_heros()
	while _final.en_cours() and temps < LIMITE_S:
		_vie_min = mini(_vie_min, _vie())
		if not _personnage.est_vivant():
			_perte = "mort"
		elif _final.etape != Etape.FIN and _force_du_heros() != _force:
			_perte = "affaibli : %s au lieu de %s" % [_force_du_heros(), _force]
		if _perte != "":
			_perte += ", phase %d, à %s" % [_phase, _minutes(temps)]
			break
		if _final.punitions != ecoutees and is_instance_valid(_final.punitions):
			ecoutees = _final.punitions
			ecoutees.commencee.connect(_noter_l_erreur)
		if _final.etape != etape:
			etape = _final.etape
			var avant := _phase
			_phase = _final.regles.poses.size() + 1
			if _phase < avant:
				_perdus += 1
			print("%s  %s, phase %d, vie %d %%, mana %d %%, Sorcier %.0f %%" % [_minutes(temps), Etape.keys()[etape], _phase,
				_vie(), _mana(), _vie_du_sorcier()])
		if etape in [Etape.DUEL, Etape.A_TERRE, Etape.DERNIER_DUEL]:
			_durees[_phase] = _durees.get(_phase, 0.0) + PAS_S
			_a_sec[_phase] = _a_sec.get(_phase, 0.0) + (PAS_S if _personnage.obtenir_mana() < MANA_D_UN_SORT else 0.0)
		_noter_l_attaque()
		if _trace and fmod(temps, 1.0) < PAS_S:
			_tracer(temps)
		_pilote.jouer(PAS_S)
		await physics_frame
		temps += PAS_S
	_pilote.lacher_tout()
	return temps


# D'où qu'il parte, il doit atteindre l'arc : les autres armes sont sur son chemin.
func _tester_les_armes() -> void:
	print(Commandes.executer("/phase 6"))
	_pilote = Pilote.new(_joueur, _final)
	for i in 90 * 60:
		if _final._armes.size() > 1:
			break
		_pilote.jouer(PAS_S)
		await physics_frame
	_pilote.lacher_tout()
	var arc: Node3D = _final._armes.filter(func(socle: Node3D) -> bool: return socle.objet == "arc_neant")[0]
	arc.ouvert = false  # il l'atteint sans la prendre, pour recommencer
	for socle: Node3D in _final._armes:
		if socle == arc:
			continue
		var derriere := socle.global_position + (socle.global_position - arc.global_position).normalized() * 1.5
		OutilsJoueur.poser(_joueur, Transform3D(Basis.IDENTITY, derriere))
		var temps := 0.0
		while temps < 10.0 and _joueur.global_position.distance_to(arc.global_position) > 3.1:
			_pilote.jouer(PAS_S)
			await physics_frame
			temps += PAS_S
		_pilote.lacher_tout()
		_verifier(temps < 10.0, "parti de derrière %s, il atteint l'arc en %.1f s" % [socle.objet, temps])


# Des bandes effacées au hasard, comme par le rayon, et des trajets au hasard.
func _tester_les_trous() -> void:
	var terrain: Node3D = _final.sorcier.terrain
	for socle: Node3D in _final._armes:  # le sol doit être libre
		socle.queue_free()
	_final._armes.clear()
	_pilote._socles = []
	var faits := 0
	var hors_d_atteinte := 0
	var rates := []
	for bande in 14:
		var angle := randf() * TAU
		terrain.annoncer_le_rayon(terrain.global_position + Vector3(randf_range(-14, 14), 0, randf_range(-14, 14)),
			Vector3.RIGHT.rotated(Vector3.UP, angle))
		terrain.effacer_le_rayon()
		for trajet in 6:
			var depart: Vector3 = terrain.place_sure(terrain.global_position + _au_hasard(20.0))
			var but: Vector3 = terrain.place_sure(terrain.global_position + _au_hasard(20.0))
			OutilsJoueur.poser(_joueur, Transform3D(Basis.IDENTITY, depart))
			_pilote.lacher_tout()
			var temps := 0.0
			var tombe := false
			while temps < 12.0 and not tombe and not _pilote._aller(but):
				_pilote._relacher_le_saut()
				await physics_frame
				temps += PAS_S
				tombe = _joueur.global_position.y < terrain.global_position.y - 1.0
			_pilote.lacher_tout()
			if temps < 12.0 and not tombe:
				faits += 1
			elif not tombe and _pilote._etape_a_pied(depart, _pilote._case(depart), _pilote._case(but)) == Vector3.INF \
					and _pilote._chercher_un_saut(_pilote._case(depart), _pilote._case(but)).is_empty():
				hors_d_atteinte += 1
			else:
				rates.append("%s : de %s à %s, resté en %s, %s" % ["tombé" if tombe else "bloqué", _pilote._case(depart),
					_pilote._case(but), _joueur.global_position - terrain.global_position, _pilote._saut_prevu])
	for rate: String in rates:
		print("        ", rate)
	_verifier(rates.is_empty(), "%d trajets réussis entre les trous, %d hors d'atteinte, %d ratés (il reste %.0f m² de sol)" % [
		faits, hors_d_atteinte, rates.size(), terrain.bas.surface()])


func _au_hasard(rayon: float) -> Vector3:
	return Vector3.RIGHT.rotated(Vector3.UP, randf() * TAU) * rayon * sqrt(randf())


func _force_du_heros() -> Array:
	return [_personnage.obtenir_niveau(), _personnage.bonus_de_degats(), _personnage.equipement.objets_actifs()]


func _noter_l_erreur(_j: Node3D, esprit: String, erreur: String, majeure: bool) -> void:
	_erreurs[_phase] = _erreurs.get(_phase, []) + [esprit + "/" + erreur + (" !" if majeure else "")]
	if _trace:
		var combat := _joueur.get_node("CombatJoueur")
		var fantomes := _final.fantomes.elements().filter(func(element: String) -> bool:
			return _final.fantomes.de(element).en_attaque())
		print("      ERREUR %s/%s : %s, Sorcier à %.0f m, fantômes %s, incante %s, en action %s, but %s, atterrissage %s" % [esprit, erreur,
			_joueur.global_position - _final.dalle.global_position,
			_joueur.global_position.distance_to(_final.sorcier.global_position), fantomes,
			combat.incante(), combat.en_action(), _pilote._but - _final.dalle.global_position, _pilote._atterrissage])


# lances, griffe, implosion, orbe, rayon, sceau ; en majuscules, les grands gestes.
func _noter_l_attaque() -> void:
	var sorcier: Node3D = _final.sorcier
	var nom := ""
	if sorcier == null or not sorcier.se_bat:
		nom = ""
	elif sorcier.moment != sorcier.Moment.COMBAT:
		nom = "(à terre)" if sorcier.moment == sorcier.Moment.A_TERRE else _avant
	elif sorcier.terrain.eclaire() or sorcier.terrain.en_retournement:
		nom = "BASCULE"
	elif sorcier.magies["neant"].l_occupe():
		nom = "REGARD"
	elif sorcier._sorte != "":
		nom = sorcier._attaque
		if sorcier._reste > _reste_avant:
			_avant = ""  # une nouvelle annonce : deux fois la même de suite compte deux fois
	else:
		nom = _avant
	if nom != "" and nom != _avant:
		if sorcier.magies["ombre"].ton_ombre != null and nom == nom.to_lower():
			nom += "+OMBRE"
		_suites[_phase] = _suites.get(_phase, []) + [nom]
		nom = nom.trim_suffix("+OMBRE")
	_avant = nom
	_reste_avant = sorcier._reste if sorcier != null else 0.0


func _tracer(temps: float) -> void:
	var sorcier: Node3D = _final.sorcier
	var ici := _joueur.global_position - _final.dalle.global_position
	print("   %s (%.0f %.1f %.0f) vie %d %% mana %d %% Sorcier %.1f %% à %.0f m, %s %s dans %.1f, %s%s%s sol %.0f m²" % [_minutes(temps),
		ici.x, ici.y, ici.z, _vie(), _mana(), _vie_du_sorcier(), sorcier.global_position.distance_to(_joueur.global_position),
		sorcier._magie_en_cours, sorcier._sorte, sorcier._reste, "incante " if _pilote._combat.incante() else "",
		"court " if _joueur.en_deplacement else "", "bouclier " if _pilote._combat.bouclier_leve() else "",
		sorcier.terrain.bas.surface()])
	if is_instance_valid(_final.passage):
		var lieu := _final.passage.global_position - _final.dalle.global_position
		print("      passage (%.1f %.1f %.1f), au sec : %s, saut prévu %s, élan %s" % [lieu.x, lieu.y, lieu.z,
			sorcier.terrain.porte(_final.passage.global_position), _pilote._saut_prevu, _pilote._elan])


func _vie() -> int:
	return roundi(100.0 * _personnage.obtenir_pv() / _personnage.obtenir_pv_max())


func _mana() -> int:
	return roundi(100.0 * _personnage.obtenir_mana() / _personnage.obtenir_mana_max())


func _vie_du_sorcier() -> float:
	var sien: Personnage = _final.sorcier.personnage
	return 100.0 * sien.obtenir_pv() / sien.obtenir_pv_max()


func _minutes(secondes: float) -> String:
	return "%d min %02d" % [int(secondes / 60.0), int(secondes) % 60]

extends SceneTree
## =============================================================================
## test_boss_final_sorcier_pilote.gd — Le combat final joué en entier par pilote.gd
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_boss_final_sorcier_pilote.gd
##   … -- 3 : à partir de la phase 3 seulement ; … -- 3 trace : une ligne par seconde ;
##   … -- 1 graine=12 : un autre tirage des attaques
##   … -- 1 maladroit : il réagit en 0,4 s et rate un geste sur cinq ; il doit perdre
##   … -- 1 imprudent : il esquive parfaitement, mais ne choisit pas où tombent les zones
##   … -- trajets : ses déplacements seulement, entre les zones et par-dessus des trous
##
## Dans le vrai jeu (carte d'essai), avec le héros que le combat attend (niveau 60, tout
## en épique, à l'arc), par la commande /phase : à 1 point de vie, c'est perdu. Les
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
var _maladroit := false
var _imprudent := false
var _hors_du_sol := 0      # images de suite où le Sorcier dépasse du sol
var _hors_du_sol_max := 0
var _sol := {}             # phase -> ce qui reste à la fin : [en bas, en haut]
var _casses := {}          # phase -> fois où du sol est tombé
var _acces := {}           # phase -> comment on va à l'arche qui s'allume
var _changements := -1
var _entiers := 0      # à la fin, combien d'esprits entiers à l'image, au mieux
var _hors_vue_s := 0.0 # et combien de temps le Sorcier n'y est pas en entier
var _vie_avant_la_fin := -1
var _fin_s := 0.0      # du dernier coup au coffre
var _coups_de_la_fin := 0  # la vie perdue pendant ce temps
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
	_maladroit = "maladroit" in arguments
	_imprudent = "imprudent" in arguments
	await _ouvrir_la_carte()
	if "trajets" in arguments:
		print(Commandes.executer("/phase 1"))
		_pilote = Pilote.new(_joueur, _final)
		_final.sorcier.set_physics_process(false)
		await _tester_les_ronds_rouges()
		await _tester_les_trous()
		await _tester_le_dash_en_sautant()
		print("\n%s" % ("TOUT EST OK" if _echecs == 0 else "%d ECHEC(S)" % _echecs))
		quit(1 if _echecs > 0 else 0)
		return
	var temps := await _jouer(depart)
	if _maladroit:
		_verifier(not _gagne and not _reprises.is_empty(), "maladroit, il perd : phase %d, au bout de %s" % [_phase, _minutes(temps)])
		print("        erreurs %s, gestes ratés %s" % [_erreurs, _pilote.rates])
		_dire_le_sol()
		quit(1 if _echecs > 0 else 0)
		return
	_dire_le_sol()
	_verifier(_gagne, "le pilote bat le Sorcier, de la phase %d à la fin, en %s" % [depart, _minutes(temps)])
	for phase: int in _durees:
		print("        phase %d : %.0f s contre lui, dont %.0f s sans mana, %d reprise(s), erreurs %s"
			% [phase, _durees[phase], _a_sec.get(phase, 0.0), _reprises.get(phase, 0), _erreurs.get(phase, [])])
		print("            %s" % " ".join(_suites.get(phase, [])))
	print("        il a gardé ses derniers coups pendant %.0f s en tout, le temps de passer du bon côté" % _pilote.retenue_s)
	_verifier(_perte == "", "en vie, avec son niveau et toutes ses pièces du début à la fin %s" % _perte)
	print("        vie : %d %% à la fin, %d %% au plus bas" % [_vie(), _vie_min])
	_verifier(_hors_du_sol_max <= 1, "à chaque image de la partie, le Sorcier est sur du sol plein, corps entier (%d image dehors au pire)" % _hors_du_sol_max)
	_verifier(_perdus == 0, "aucun élément perdu (%d)" % _perdus)
	_verifier(_reprises.is_empty(), "sans jamais tomber à 1 point de vie %s" % _reprises)
	_verifier(_entiers == 5 and _hors_vue_s < 1.0, "à la fin, %d esprits entiers à l'image ; le Sorcier n'y est pas en entier pendant %.1f s" % [_entiers, _hors_vue_s])
	var fiche: Dictionary = ReglagesBossFinal.lire("ossature")["fin"]
	_fin_s += float(fiche["blanc_s"]) + float(fiche["eclaircit_s"])
	_verifier(_fin_s >= 10.0 and _fin_s <= 15.0 and _coups_de_la_fin == 0, "du dernier coup au coffre : %.1f s, sans rien perdre" % _fin_s)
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


## Joue de la phase [param depart] jusqu'à l'arme du coffre. Rend la durée, en secondes.
func _jouer(depart: int) -> float:
	_phase = depart
	_final.termine.connect(func(gagne: bool) -> void: _gagne = gagne)
	_final.essai.vaincu.connect(func() -> void: _reprises[_phase] = _reprises.get(_phase, 0) + 1)
	print(Commandes.executer("/phase %d" % depart))
	_tester_un_nouvel_essai(depart)
	_pilote = Pilote.new(_joueur, _final)
	_pilote.se_place = not _imprudent
	if _maladroit:
		_pilote.retard_s = 0.4
		_pilote.part_ratee = 0.2
	_final.mannequins = true  # le Sorcier est là ; pour les plateformes, voir plus haut
	var ecoutees: Punitions
	var etape := -1
	var temps := 0.0
	_force = _force_du_heros()
	while _final.en_cours() and temps < LIMITE_S and _reprises.is_empty():  # vaincu : c'est fini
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
			if etape == Etape.BARRIERE and "arches" in _final.sorcier:
				_acces[_phase] = _final.sorcier.arches.acces(_final.regles.suivant(), _joueur.global_position,
					OutilsJoueur.elan_du_dash(_joueur, INF))
			print("%s  %s, phase %d, vie %d %%, mana %d %%, Sorcier %.0f %%" % [_minutes(temps), Etape.keys()[etape], _phase,
				_vie(), _mana(), _vie_du_sorcier()])
		if etape in [Etape.DUEL, Etape.A_TERRE, Etape.DERNIER_DUEL]:
			_durees[_phase] = _durees.get(_phase, 0.0) + PAS_S
			_a_sec[_phase] = _a_sec.get(_phase, 0.0) + (PAS_S if _personnage.obtenir_mana() < MANA_D_UN_SORT else 0.0)
		_noter_l_attaque()
		_surveiller_le_sol(temps)
		if etape == Etape.FIN:
			_regarder_la_fin()
		if _trace and fmod(temps, 1.0) < PAS_S:
			_tracer(temps)
		_pilote.jouer(PAS_S)
		await physics_frame
		temps += PAS_S
	for i in 20 * 60:  # devant le portail : le coffre
		if not _gagne or i > 60 and not is_instance_valid(_final.coffre):
			break
		_pilote.jouer(PAS_S)
		await physics_frame
	_pilote.lacher_tout()
	return temps


## Mourir ou recommencer remet deux dalles entières, même après avoir tout cassé.
func _tester_un_nouvel_essai(depart: int) -> void:
	var terrain: Node3D = _final.sorcier.terrain
	for dalle: Node3D in [terrain.bas, terrain.haut]:
		terrain.effacer(dalle, [_final.sorcier.magies["vide"].zone_ronde(terrain.global_position, 12.0)])
	var casse: Array = terrain.parts()
	Commandes.executer("/phase %d" % depart)
	_verifier(casse.max() < 0.9 and _final.sorcier.terrain.parts() == [1.0, 1.0],
		"un nouvel essai repart de deux dalles entières (cassées à %s, puis %s)" % [casse, _final.sorcier.terrain.parts()])


# Une image dehors est permise : celle où le sol part sous lui.
func _surveiller_le_sol(temps: float) -> void:
	var sorcier: Node3D = _final.sorcier
	if sorcier == null or not "terrain" in sorcier or _final.etape == Etape.FIN:
		return
	var terrain: Node3D = sorcier.terrain
	_sol[_phase] = terrain.parts().map(func(part: float) -> int: return roundi(part * 100.0))
	var changements: int = terrain.bas.changements + terrain.haut.changements
	if _changements >= 0 and changements != _changements:
		_casses[_phase] = _casses.get(_phase, 0) + 1
	_changements = changements
	var pose: bool = not terrain.en_retournement and sorcier.moment != sorcier.Moment.RETOMBE
	_hors_du_sol = _hors_du_sol + 1 if pose and not sorcier.en_saut() and not terrain.tient(sorcier.global_position, sorcier.rayon_corps * 0.98) else 0
	_hors_du_sol_max = maxi(_hors_du_sol_max, _hors_du_sol)
	if _hors_du_sol == 2:
		var tenu := 0.0
		while terrain.tient(sorcier.global_position, tenu + 0.1):
			tenu += 0.1
		print("      SOL %s, phase %d : Sorcier de %.1f m, corps de %.2f m, tenu sur %.1f m, en %s, « %s » ; la place la plus proche à sa taille : %s" % [
			_minutes(temps), _phase, sorcier.taille, sorcier.rayon_corps, tenu, sorcier.global_position - terrain.global_position,
			sorcier._magie_en_cours, terrain.place_du_corps(sorcier.global_position, sorcier.rayon_corps) - terrain.global_position])


func _dire_le_sol() -> void:
	for phase: int in _sol:
		print("        fin de la phase %d : il reste %s %% des deux dalles, le sol est tombé %d fois, l'arche allumée est %s" % [phase, _sol[phase], _casses.get(phase, 0), _acces.get(phase, "-")])


# Ce que montre la vraie caméra pendant que les esprits font exploser le Sorcier.
func _regarder_la_fin() -> void:
	_fin_s += PAS_S
	if _vie_avant_la_fin < 0:
		_vie_avant_la_fin = _personnage.obtenir_pv()
	_coups_de_la_fin += maxi(_vie_avant_la_fin - _personnage.obtenir_pv(), 0)
	var camera := root.get_camera_3d()
	var entiers := 0
	for element: String in _final.regles.poses:
		entiers += int(_entier_a_l_image(camera, _boite_de(_final.fantomes.de(element))))
	_entiers = maxi(_entiers, entiers)
	if _final.sorcier.visible and not _entier_a_l_image(camera, _boite_de(_final.sorcier.apparence)):
		_hors_vue_s += PAS_S


func _entier_a_l_image(camera: Camera3D, corps: AABB) -> bool:
	return corps.size != Vector3.ZERO and range(8).map(corps.get_endpoint).all(camera.is_position_in_frustum)


func _boite_de(noeud: Node3D) -> AABB:
	var boite := AABB()
	for maille: MeshInstance3D in noeud.find_children("*", "MeshInstance3D", true, false):
		if maille.is_visible_in_tree():
			var morceau := maille.global_transform * maille.get_aabb()
			boite = morceau if boite.size == Vector3.ZERO else boite.merge(morceau)
	return boite


# Un rond rouge va éclater à côté de lui, un autre le chasse loin : il ne coupe pas par le premier.
func _tester_les_ronds_rouges() -> void:
	var terrain: Node3D = _final.sorcier.terrain
	var coupe := 0
	for essai in 40:
		var ici: Vector3 = terrain.place_sure(terrain.global_position + _au_hasard(8.0))
		OutilsJoueur.poser(_joueur, Transform3D(Basis.IDENTITY, ici))
		await physics_frame
		var rond := ici + Vector3.RIGHT.rotated(Vector3.UP, randf() * TAU) * 7.0
		var but: Vector3 = _pilote._meilleure_place([[_pilote._dans_le_rond.bind(rond, 5.7), 0.4],
			[_pilote._dans_le_rond.bind(ici, 14.5), 2.5]])
		coupe += int(ici.move_toward(but, 4.0).distance_to(rond) < 5.0)
	_verifier(coupe == 0, "chassé par un second danger, il ne traverse jamais un rond rouge (%d fois sur 40)" % coupe)


# Des bandes effacées au hasard, comme par le rayon, et des trajets au hasard.
func _tester_les_trous() -> void:
	var terrain: Node3D = _final.sorcier.terrain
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
			elif not tombe and terrain.place_a_portee(but, depart).distance_to(but) > terrain.PAS_M * 1.5:
				hors_d_atteinte += 1  # c'est le jeu qui le dit, comme pour une arche
			else:
				rates.append("%s : de %s à %s, resté en %s, %s" % ["tombé" if tombe else "bloqué", _pilote._case(depart),
					_pilote._case(but), _joueur.global_position - terrain.global_position, _pilote._saut_prevu])
	for rate: String in rates:
		print("        ", rate)
	_verifier(rates.is_empty(), "%d trajets réussis entre les trous, %d hors d'atteinte, %d ratés (il reste %.0f m² de sol)" % [
		faits, hors_d_atteinte, rates.size(), terrain.bas.surface()])


# La barrière levée, un trou trop large pour un saut : il dashe en l'air. Pendant un duel, il
# garde son dash pour esquiver.
func _tester_le_dash_en_sautant() -> void:
	Commandes.executer("/phase 1")
	_final.set_physics_process(false)
	_final.sorcier.set_physics_process(false)
	var terrain: Node3D = _final.sorcier.terrain
	var milieu := terrain.global_position
	terrain.effacer(terrain.bas, [_final.sorcier.magies["vide"].zone_droite(milieu + Vector3.RIGHT * 35.0, Vector3.LEFT, 7.5, 70.0)])
	for etape: int in [Etape.DUEL, Etape.BARRIERE]:
		_final.etape = etape
		OutilsJoueur.poser(_joueur, Transform3D(Basis.IDENTITY, milieu + Vector3(4.0, 0.1, -10.0)))
		_pilote.lacher_tout()
		var arrive := false
		var bas := INF
		for i in 8 * 60:
			arrive = _pilote._aller(milieu + Vector3(4.0, 0.0, 10.0))
			_pilote._relacher_le_saut()
			await physics_frame
			bas = minf(bas, _joueur.global_position.y - milieu.y)
			if arrive:
				break
		_pilote.lacher_tout()
		_verifier(arrive == (etape == Etape.BARRIERE) and bas > -0.5, "un trou de 7,5 m, %s : %s, sans tomber (au plus bas %.1f m)" % [
			"la barrière levée" if etape == Etape.BARRIERE else "en plein duel", "il le passe en dashant" if arrive else "il reste au bord", bas])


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


# Les attaques par leur nom ; en majuscules, les grands gestes.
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
		if sorcier._reste > _reste_avant and sorcier.coup == 0:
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

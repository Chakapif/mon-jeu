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
##   … -- demi_tour : seulement la bascule près du bord, et le passage vers l'arche coupé
##   … -- regards : cinq regards où il se retourne à temps (la dalle reste entière), cinq où il oublie
##   … -- portee : une mesure, le plus large trou passé d'un saut, avec et sans dash
##   … -- 1 parties=10 : dix parties de suite, pour compter les victoires
##   … -- 1 parties=5 couleur=rare : tout en bleu (commun, peu_commun, rare, epique), ou
##        couleur=moitie : une pièce sur deux en violet, l'arc compris, les autres en bleu
##
## Il ne doit PAS gagner à chaque fois : trois parties sur cinq, c'est la difficulté voulue
## (décision du 29 décembre). Ce pilote-ci n'y est pas encore : 3 victoires sur 16, il se coupe
## souvent de l'arche. Seul, ce test joue donc une partie et vérifie ce qui est vrai gagnée ou
## perdue : aucun coup injuste (chaque attaque qui touche s'est annoncée à temps), le Sorcier
## toujours sur du sol plein, le héros jamais affaibli, au moins DUELS_MIN duels passés ; et, si
## elle est gagnée, une durée normale (DUREE_MIN). Avec « parties=10 », il exige aussi une
## victoire. Une partie est perdue à 1 point de vie, ou quand le Sorcier reprend un esprit parce
## que l'arche n'a pas été atteinte : laisser casser son passage se paie, ce n'est pas un défaut.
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
const DUELS_MIN := 2             # une partie perdue avant, c'est un défaut du jeu ou du pilote
const DUREE_MIN := [11.0, 15.0]  # une victoire entière, en minutes : 12 à 14, et un peu de marge
const ANNONCE_JUSTE_S := 0.9     # le plus court : le second coup des deux griffes, 1 s après le premier
const PAS_S := 1.0 / 60.0
const MANA_D_UN_SORT := 35

var _joueur: CharacterBody3D
var _final: CombatFinal
var _pilote: Pilote
var _personnage: Personnage
var _echecs := 0
var _trace := false
var _phase := 1            # celle qui se joue
var _relie := {}           # dalle -> l'arche de ce duel s'y rejoint en sautant : « saut » ou « coupé »
var _relie_au_duel := 0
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
var _couleur := ""         # "" : celle que le combat attend ; "moitie" : violet et bleu mêlés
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
var _vie_vue := -1         # celle du Sorcier, à la dernière ligne de la trace
var _sans_effet_s := 0     # secondes de trace sans qu'elle baisse
var _sans_passage := false # la dernière défaite : plus aucun chemin vers l'arche
var _perdus := 0           # éléments détruits par le Sorcier : un passage trop long
var _faites := {}          # attaque du Sorcier -> combien de fois elle s'est annoncée
var _coups := {}           # attaque du Sorcier -> combien de ses coups sont tombés
var _vues := {}            # attaque ou esprit -> l'heure de son annonce, ou de son coup d'avant
var _heure := 0.0
var _injustes: Array = []  # les coups reçus sans annonce assez longue
var _pendant_le_tour: Array = []  # les coups reçus, chutes à part, pendant que la bascule le porte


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
	for argument in arguments:
		if argument.begins_with("couleur="):
			_couleur = argument.trim_prefix("couleur=")
	_maladroit = "maladroit" in arguments
	_imprudent = "imprudent" in arguments
	await _ouvrir_la_carte()
	if "demi_tour" in arguments or arguments.is_empty():
		await _tester_le_demi_tour_au_bord()
		await _tester_le_passage_coupe()
		if not arguments.is_empty():
			print("\n%s" % ("TOUT EST OK" if _echecs == 0 else "%d ECHEC(S)" % _echecs))
			quit(1 if _echecs > 0 else 0)
			return
	if "regards" in arguments:
		await _tester_les_regards()
		print("\n%s" % ("TOUT EST OK" if _echecs == 0 else "%d ECHEC(S)" % _echecs))
		quit(1 if _echecs > 0 else 0)
		return
	if "portee" in arguments:
		await _mesurer_la_portee()
		quit(0)
		return
	if "trajets" in arguments:
		print(Commandes.executer("/phase 1"))
		_pilote = Pilote.new(_joueur, _final)
		_final.sorcier.set_physics_process(false)
		await _tester_les_ronds_rouges()
		await _tester_les_trous()
		await _tester_les_arches_apres_les_zones()
		await _tester_le_dash_en_sautant()
		print("\n%s" % ("TOUT EST OK" if _echecs == 0 else "%d ECHEC(S)" % _echecs))
		quit(1 if _echecs > 0 else 0)
		return
	var parties := 0
	for argument in arguments:
		if argument.begins_with("parties="):
			parties = int(argument.trim_prefix("parties="))
	if parties > 0 or depart == 1 and not _maladroit and not _imprudent:
		await _jouer_plusieurs_parties(depart, parties)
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
	_verifier(_gagne, "le pilote bat le Sorcier, de la phase %d à la fin, en %s" % [depart, _minutes(temps)])
	_dire_la_partie(temps)
	_verifier_la_partie()
	print("\n%s" % ("TOUT EST OK" if _echecs == 0 else "%d ECHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)


## [param parties] : autant, et une victoire au moins ; 0 : une seule, gagnée ou perdue.
func _jouer_plusieurs_parties(depart: int, parties: int) -> void:
	var gagnees: Array = []
	var perdues: Array = []
	var force := _force_du_heros()
	for i in maxi(parties, 1):
		_oublier_la_partie()
		if i > 0:
			_verifier(_force_du_heros() == force, "partie %d : le même héros qu'à la première" % [i + 1])
		var temps := await _jouer(depart)
		var resume := "partie %d : %s en %s, vie %d %% au plus bas" % [i + 1, "gagnée" if _gagne else "perdue", _minutes(temps), _vie_min]
		if _gagne:
			gagnees.append(temps / 60.0)
		else:
			perdues.append("phase %d, %s" % [_phase, _pourquoi_perdue(temps)])
			resume += ", " + perdues[-1]
		print("\n== ", resume)
		_dire_la_partie(temps)
		_verifier_la_partie()
		if depart == 1:
			_verifier(_durees.size() > DUELS_MIN, "au moins %d duels passés : %s" % [DUELS_MIN, _durees.keys()])
	print("\n== %d gagnée(s) sur %d, équipement %s ; perdues : %s" % [gagnees.size(), gagnees.size() + perdues.size(),
		_couleur if _couleur != "" else "attendu", perdues])
	if parties > 0:
		_verifier(not gagnees.is_empty(), "le combat peut être gagné (%d partie(s) jouée(s))" % (gagnees.size() + perdues.size()))
	if depart == 1:
		_verifier(gagnees.all(func(duree: float) -> bool: return duree >= DUREE_MIN[0] and duree <= DUREE_MIN[1]),
			"une victoire prend de %d à %d minutes : %s" % [DUREE_MIN[0], DUREE_MIN[1], gagnees.map(func(duree: float) -> String: return "%.1f" % duree)])


func _pourquoi_perdue(temps: float) -> String:
	if _perte != "":
		return _perte
	if _sans_passage:
		return "plus aucun chemin vers l'arche"
	if not _reprises.is_empty():
		return "1 point de vie"
	return "l'arche n'a pas été atteinte" if _perdus > 0 else "trop long (%s)" % _minutes(temps)


func _oublier_la_partie() -> void:
	for note: Variant in [_reprises, _erreurs, _durees, _a_sec, _suites, _sol, _casses, _acces, _faites, _coups, _vues, _injustes, _pendant_le_tour, _relie]:
		note.clear()
	_gagne = false
	_perte = ""
	_vie_min = 100
	_hors_du_sol = 0
	_hors_du_sol_max = 0
	_entiers = 0
	_hors_vue_s = 0.0
	_vie_avant_la_fin = -1
	_fin_s = 0.0
	_coups_de_la_fin = 0
	_perdus = 0
	_sans_passage = false
	_avant = ""
	_personnage.restaurer_tout()


func _dire_la_partie(temps: float) -> void:
	_dire_le_sol()
	for phase: int in _durees:
		print("        phase %d : %.0f s contre lui, dont %.0f s sans mana, %d reprise(s), erreurs %s"
			% [phase, _durees[phase], _a_sec.get(phase, 0.0), _reprises.get(phase, 0), _erreurs.get(phase, [])])
		print("            %s" % " ".join(_suites.get(phase, [])))
	print("        il a gardé ses derniers coups pendant %.0f s en tout, le temps de passer du bon côté" % _pilote.retenue_s)
	print("        vie : %d %% à la fin, %d %% au plus bas, en %s" % [_vie(), _vie_min, _minutes(temps)])
	print("        touché pendant que la bascule le portait : %s" % [_pendant_le_tour])


# Ce qui doit être vrai de chaque partie, gagnée ou perdue ; la scène de fin, seulement gagnée.
func _verifier_la_partie() -> void:
	_verifier(_perte == "", "ni mort ni affaibli : il garde son niveau et toutes ses pièces %s" % _perte)
	_verifier(_injustes.is_empty(), "aucun coup injuste : ceux qui l'ont touché s'étaient annoncés %s" % [_injustes])
	_verifier(_hors_du_sol_max <= 1, "à chaque image de la partie, le Sorcier est sur du sol plein, corps entier (%d image dehors au pire)" % _hors_du_sol_max)
	if not _gagne:
		return
	_verifier(_entiers == 5 and _hors_vue_s < 1.0, "à la fin, %d forces entières à l'image ; le Sorcier n'y est pas en entier pendant %.1f s" % [_entiers, _hors_vue_s])
	var fiche: Dictionary = ReglagesBossFinal.lire("ossature")["fin"]
	_fin_s += float(fiche["blanc_s"]) + float(fiche["eclaircit_s"])
	_verifier(_fin_s >= 10.0 and _fin_s <= 15.0 and _coups_de_la_fin == 0, "du dernier coup au coffre : %.1f s, sans rien perdre" % _fin_s)


func _ouvrir_la_carte() -> void:
	Catalogue.choisir_reglages("essai")
	Catalogue.forcer_systeme("boss_final", true)
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)
	Catalogue.forcer_systeme("quete_refaite_a_la_mort", false)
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
		var rarete := ReglagesBossFinal.rarete(ReglagesBossFinal.SORCIER) if _couleur == "" else _couleur
		if _couleur == "moitie":
			rarete = "epique" if PIECES.find(id) % 2 == 0 else "rare"
		var objet := Butin.cle(id, rarete, NIVEAU)
		root.get_node("Joueur").inventaire.ajouter(objet, 1)
		if not root.get_node("Joueur").equiper(Catalogue.obtenir_objet(id).get("emplacement", ""), objet):
			_verifier(false, "équipé : " + id)
	_personnage.restaurer_tout()


## Joue de la phase [param depart] jusqu'à l'arme du coffre. Rend la durée, en secondes.
func _jouer(depart: int) -> float:
	_phase = depart
	if not _final.termine.is_connected(_sur_la_fin):
		_final.termine.connect(_sur_la_fin)
		_final.essai.vaincu.connect(_sur_une_defaite)
	_final.mannequins = false  # la partie d'avant l'a changé : c'est le vrai Sorcier qu'il faut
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
	while _final.en_cours() and temps < LIMITE_S and _reprises.is_empty() and _perdus == 0:  # vaincu : c'est fini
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
		_noter_les_annonces(temps)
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


func _sur_la_fin(gagne: bool) -> void:
	_gagne = gagne


func _sur_une_defaite() -> void:
	_sans_passage = _final.passage_coupe
	_reprises[_phase] = _reprises.get(_phase, 0) + 1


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
		_noter_le_chemin(temps)
	_changements = changements
	var pose: bool = not terrain.en_retournement and sorcier.moment != sorcier.Moment.RETOMBE
	# Tout à la fin, il ne reste parfois aucun morceau de sol à sa taille : il se tient là où il
	# dépasse le moins, c'est la règle.
	if _hors_du_sol == 1 and terrain.place_du_corps(sorcier.global_position, sorcier.rayon_corps) == Vector3.INF:
		pose = false
	# À sa taille exacte aussi : c'est ce que vérifie le jeu. Une fente de quelques centimètres entre
	# deux morceaux de sol ne compte pas.
	var tenu_entier: bool = terrain.tient(sorcier.global_position, sorcier.rayon_corps * 0.98) \
		or terrain.tient(sorcier.global_position, sorcier.rayon_corps)
	_hors_du_sol = _hors_du_sol + 1 if pose and not sorcier.en_saut() and not tenu_entier else 0
	_hors_du_sol_max = maxi(_hors_du_sol_max, _hors_du_sol)
	if _hors_du_sol == 2:
		var tenu := 0.0
		while terrain.tient(sorcier.global_position, tenu + 0.1):
			tenu += 0.1
		print("      SOL %s, phase %d : Sorcier de %.1f m, corps de %.2f m, tenu sur %.1f m, en %s, « %s » ; la place la plus proche à sa taille : %s" % [
			_minutes(temps), _phase, sorcier.taille, sorcier.rayon_corps, tenu, sorcier.global_position - terrain.global_position,
			sorcier._magie_en_cours, terrain.place_du_corps(sorcier.global_position, sorcier.rayon_corps) - terrain.global_position])


# Du sol vient de tomber : l'arche de ce duel se rejoint-elle encore de là, sur chaque dalle ? Une
# ligne « CHEMIN » quand ça change, avec l'attaque et les places de chacun.
func _noter_le_chemin(temps: float) -> void:
	var sorcier: Node3D = _final.sorcier
	var terrain: Node3D = sorcier.terrain
	if _final.regles.suivant() == "" or _pilote._pilote_sol == null:
		return
	if _relie_au_duel != _phase:
		_relie_au_duel = _phase
		_relie.clear()  # une autre arche
	var ici := _joueur.global_position
	for dalle: Node3D in [terrain.bas, terrain.haut]:
		var devant: Vector3 = _pilote._prochaine_arche(dalle)
		var maintenant := "saut" if _pilote._pilote_sol.mene_a(dalle, devant, ici) else "coupé"
		if _relie.get(dalle, maintenant) != maintenant:
			print("      CHEMIN %s, duel %d, %s : %s -> %s ; %s (%s), héros %s, Sorcier %s, arche %s, il lui reste %.0f %%, sol %s" % [
				_minutes(temps), _phase, "dalle du bas" if dalle == terrain.bas else "dalle d'en face", _relie[dalle], maintenant,
				sorcier._attaque, "à %.0f m" % (ici - sorcier.global_position).length(), _au_sol(ici), _au_sol(sorcier.global_position), _au_sol(devant),
				100.0 * _pilote._reste_du_duel(sorcier), terrain.parts().map(func(part: float) -> int: return roundi(part * 100.0))])
		_relie[dalle] = maintenant


func _au_sol(point: Vector3) -> String:
	var ici := point - _final.dalle.global_position
	return "(%.0f, %.0f)" % [ici.x, ici.z]


func _dire_le_sol() -> void:
	for phase: int in _sol:
		print("        fin de la phase %d : il reste %s %% des deux dalles, le sol est tombé %d fois, l'arche allumée est %s" % [phase, _sol[phase], _casses.get(phase, 0), _acces.get(phase, "-")])


# Ce que montre la vraie caméra pendant que les cinq forces déchirent le Sorcier.
func _regarder_la_fin() -> void:
	_fin_s += PAS_S
	if _vie_avant_la_fin < 0:
		_vie_avant_la_fin = _personnage.obtenir_pv()
	_coups_de_la_fin += maxi(_vie_avant_la_fin - _personnage.obtenir_pv(), 0)
	var camera := root.get_camera_3d()
	var entiers := 0
	var scene: Node = _final.get_node_or_null("MortDuSorcier")
	for force: Variant in (scene.forces.values() if scene != null else []):
		entiers += int(is_instance_valid(force) and _entier_a_l_image(camera, force.boite()))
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


# Porté par la bascule, un joueur au bord décrit un arc qui passe à 20 m sous la dalle : ce n'est
# pas une chute. Une vraie chute, avant ou après, se paie toujours.
func _tester_le_demi_tour_au_bord() -> void:
	print("\n-- Emporté par le demi-tour, au bord --")
	for loin: float in [25.0, 26.0, 27.0, 28.0]:
		var punitions: Array = await _basculer_a(loin, false)
		_verifier(punitions.is_empty(), "à %.0f m de l'axe : porté d'une dalle à l'autre sans punition %s" % [loin, punitions])
	var dessous: Array = await _basculer_a(27.0, true)
	_verifier(dessous.size() == 1 and dessous[0].begins_with("air/"), "sans sol en face, il tombe après la bascule, et le paie une fois %s" % [dessous])
	await _preparer_le_bord()
	var recues := _punitions_recues()
	OutilsJoueur.poser(_joueur, Transform3D(Basis.IDENTITY, _final.dalle.global_position + Vector3(27.0, 0.1, 0.0)))
	await _un_moment(0.3)
	_joueur.cap = PI / 2.0  # vers +X : dehors
	Input.action_press("avancer")
	await _un_moment(1.0)
	Input.action_release("avancer")
	await _un_moment(2.0)
	_verifier(recues.size() == 1 and recues[0].begins_with("air/"), "passé par-dessus le bord, sans bascule, il le paie une fois %s" % [recues])


# L'arche allumée derrière un trou : tant qu'un saut et un dash suffisent, le chrono court ; plus
# aucun chemin, c'est perdu tout de suite. Et tomber en y allant tue, même avec l'Esprit du vent.
func _tester_le_passage_coupe() -> void:
	print("\n-- Le passage vers l'arche --")
	var perdu := [0]
	var compter := func() -> void: perdu[0] += 1
	_final.essai.vaincu.connect(compter)
	for cas: Array in [[0.0, false], [7.5, false], [18.0, true]]:
		await _barriere_derriere_un_trou(cas[0])
		perdu[0] = 0
		var arche: Node3D = _final.passage
		var temps := 0.0
		var brisee := false
		while temps < 8.0 and perdu[0] == 0:
			await physics_frame
			temps += PAS_S
			brisee = brisee or is_instance_valid(arche) and arche.scale.x < 0.5
		_verifier((perdu[0] > 0) == cas[1] and brisee == cas[1], "un trou de %.1f m : %s" % [cas[0],
			"perdu en %.1f s, l'arche se brise d'abord" % temps if perdu[0] > 0 else "le combat continue, il reste %.0f s" % _final.chrono])
	await _barriere_derriere_un_trou(7.5)
	await _un_moment(0.5)
	perdu[0] = 0
	_tomber_dans_le_vide()
	await _un_moment(3.0)
	_verifier(perdu[0] > 0, "l'arche allumée, tomber dans le trou : perdu")
	# Déjà en l'air quand la barrière se lève : ce n'est pas en allant vers l'arche qu'il tombe.
	await _preparer_le_bord()
	perdu[0] = 0
	_tomber_dans_le_vide()
	await _un_moment(0.7)
	var en_l_air := not _joueur.is_on_floor()
	_lever_la_barriere()
	await _un_moment(3.0)
	_verifier(en_l_air and perdu[0] == 0 and _final.etape == Etape.BARRIERE, "tombé juste avant qu'elle s'allume : rattrapé comme pendant le duel")
	_final.essai.vaincu.disconnect(compter)


func _barriere_derriere_un_trou(largeur: float) -> void:
	await _preparer_le_bord()
	var terrain: Node3D = _final.sorcier.terrain
	var arches: Node = _final.sorcier.arches
	var vers: Vector3 = ((arches.de(terrain.bas, _final.regles.suivant()).global_position - terrain.global_position) * Vector3(1, 0, 1)).normalized()
	var travers := vers.cross(Vector3.UP)
	if largeur > 0.0:  # le sol de l'arche commence à 25 m du milieu
		terrain.effacer(terrain.bas, [_final.sorcier.magies["vide"].zone_droite(
			terrain.global_position + vers * (25.0 - largeur / 2.0) + travers * 35.0, -travers, largeur, 70.0)])
	OutilsJoueur.poser(_joueur, Transform3D(Basis.IDENTITY, terrain.global_position + Vector3.UP * 0.1))
	await _un_moment(0.3)
	_lever_la_barriere()


func _lever_la_barriere() -> void:
	_final.sorcier.personnage.definir_pv(_final.sorcier.plancher)
	_final._dresser_la_barriere()


# Par-dessus le bord de la dalle, en marchant.
func _tomber_dans_le_vide() -> void:
	_joueur.global_position = _final.dalle.global_position + Vector3(29.0, 0.1, 0.0)
	_joueur.reset_physics_interpolation()
	_joueur.velocity = Vector3(10.0, 0.0, 0.0)
	_joueur.cap = PI / 2.0
	Input.action_press("avancer")
	create_timer(0.6, false, true).timeout.connect(func() -> void: Input.action_release("avancer"))


func _preparer_le_bord() -> void:
	Commandes.executer("/phase 4")  # l'Esprit du vent est là : tomber ne tue pas
	_final.fantomes.activer(false)
	_final.sorcier._avant_bascule = 1000.0
	_final.sorcier._attente = 1000.0
	_final.sorcier._avant_grand = 1000.0
	_personnage.restaurer_tout()
	await _un_moment(6.0)  # la punition d'avant est passée


func _punitions_recues() -> Array:
	var recues := []
	_final.punitions.commencee.connect(func(_j: Node3D, esprit: String, erreur: String, _majeure: bool) -> void:
		recues.append(esprit + "/" + erreur))
	return recues


# L'axe du demi-tour est la ligne du regard, vers -Z : à [param loin] m de lui, sur +X.
func _basculer_a(loin: float, sans_sol_en_face: bool) -> Array:
	await _preparer_le_bord()
	var terrain: Node3D = _final.sorcier.terrain
	var ici: Vector3 = terrain.global_position + Vector3(loin, 0.0, 0.0)
	if sans_sol_en_face:
		var tout := [Plane(Vector3.RIGHT, 100.0), Plane(Vector3.LEFT, 100.0)] as Array[Plane]
		terrain.effacer(terrain.haut, [tout])
	_joueur.camera_rig.rotation.y = 0.0
	OutilsJoueur.poser(_joueur, Transform3D(Basis.IDENTITY, ici + Vector3.UP * 0.1))
	await _un_moment(0.3)
	var recues := _punitions_recues()
	_final.sorcier._avant_bascule = 0.02
	for i in 5 * 60:
		_final.sorcier._attente = 1000.0  # à chaque bascule il attaquerait aussitôt : ce n'est pas ce qu'on mesure
		await physics_frame
	return recues


func _un_moment(secondes: float) -> void:
	for i in roundi(secondes / PAS_S):
		await physics_frame


# Le sol cassé par ses vraies zones, au hasard, la barrière levée : quand le jeu dit qu'une arche
# s'atteint, il doit y arriver.
func _tester_les_arches_apres_les_zones() -> void:
	var faits := {}
	var rates := []
	for usure in 4:
		Commandes.executer("/phase %d" % (usure + 2))
		_final.set_physics_process(false)
		var sorcier: Node3D = _final.sorcier
		sorcier.set_physics_process(false)
		_final.etape = Etape.BARRIERE
		_pilote = Pilote.new(_joueur, _final)
		var terrain: Node3D = sorcier.terrain
		for zone in 14 + 6 * usure:
			var attaque: Array = [["ombre", "lances"], ["ombre", "croix"], ["vide", "implosion"], ["neant", "rayon"]].pick_random()
			sorcier.global_position = terrain.global_position + _au_hasard(22.0)
			terrain.effacer(terrain.bas, sorcier.magies[attaque[0]].zones(attaque[1], terrain.global_position + _au_hasard(27.0)))
		for element: String in ReglagesBossFinal.ELEMENTS:
			var devant: Vector3 = sorcier.arches.seuil(sorcier.arches.de(terrain.bas, element))
			for depart in 3:
				var la: Vector3 = terrain.sol_le_plus_proche(terrain.global_position + _au_hasard(27.0))
				OutilsJoueur.poser(_joueur, Transform3D(Basis.IDENTITY, la + Vector3.UP * 0.1))
				_pilote.lacher_tout()
				await _un_moment(2.1)  # son dash est revenu
				var acces: String = sorcier.arches.acces(element, _joueur.global_position, OutilsJoueur.elan_du_dash(_joueur, INF))
				if acces == "hors d'atteinte":
					continue
				var temps := 0.0
				var tombe := false
				while temps < 20.0 and not tombe and not _pilote._aller(devant):
					_pilote._relacher_le_saut()
					await physics_frame
					temps += PAS_S
					tombe = _joueur.global_position.y < terrain.global_position.y - 1.0
				_pilote.lacher_tout()
				if temps < 20.0 and not tombe:
					faits[acces] = faits.get(acces, 0) + 1
				else:
					rates.append("%s, arche %s %s : de %s à %s, resté en %s, saut prévu %s" % ["tombé" if tombe else "bloqué", element, acces,
						la - terrain.global_position, devant - terrain.global_position, _joueur.global_position - terrain.global_position, _pilote._saut_prevu])
					print("        ", rates[-1])
					_dessiner_le_sol(terrain, devant)
	_verifier(rates.is_empty(), "arches rejointes entre de vraies zones : %s, %d ratées" % [faits, rates.size()])


func _mesurer_la_portee() -> void:
	for phase: int in [1, 2, 4]:
		for dash_apres: float in [-1.0, 0.05, 0.3, 0.5, 0.65]:
			var passe := 0.0
			for trou: float in [6.0, 7.0, 8.0, 9.0, 10.0, 11.0, 12.0, 13.0, 14.0]:
				Commandes.executer("/phase %d" % phase)
				_final.set_physics_process(false)
				_final.fantomes.activer(false)
				_final.sorcier.set_physics_process(false)
				_personnage.restaurer_tout()
				var terrain: Node3D = _final.sorcier.terrain
				var milieu := terrain.global_position
				terrain.effacer(terrain.bas, [_final.sorcier.magies["vide"].zone_droite(milieu + Vector3(35.0, 0.0, trou / 2.0), Vector3.LEFT, trou, 70.0)])
				OutilsJoueur.poser(_joueur, Transform3D(Basis(Vector3.UP, PI), milieu + Vector3(4.0, 0.1, -9.0)))
				await _un_moment(0.5)
				_joueur.cap = 0.0
				Input.action_press("avancer")
				var vol := -1.0
				for i in 5 * 60:
					var z: float = _joueur.global_position.z - milieu.z
					if vol < 0.0 and z > -0.25:
						Input.action_press("sauter")
						vol = 0.0
					elif vol >= 0.0:
						vol += PAS_S
						if vol > 0.05:
							Input.action_release("sauter")
						if dash_apres > 0.0 and vol >= dash_apres and vol < dash_apres + PAS_S:
							_joueur.get_node("CombatJoueur").lancer("dash")
					await physics_frame
					if _joueur.global_position.y < milieu.y - 1.0 or z > trou + 0.5 and _joueur.is_on_floor():
						break
				Input.action_release("avancer")
				Input.action_release("sauter")
				if _joueur.global_position.y > milieu.y - 0.3 and _joueur.global_position.z - milieu.z > trou:
					passe = trou
				else:
					break
			print("phase %d, vitesse %.1f, dash à %.2f s : trou passé %.0f m" % [phase, _joueur.vitesse, dash_apres, passe])


func _dessiner_le_sol(terrain: Node3D, but: Vector3) -> void:
	for z in range(-30, 31):
		var ligne := ""
		for x in range(-30, 31):
			var point: Vector3 = terrain.global_position + Vector3(x, 0.0, z)
			var signe := "#" if terrain.porte(point) else "."
			for qui: Array in [[but, "A"], [_joueur.global_position, "J"]]:
				if absf(qui[0].x - point.x) <= 0.5 and absf(qui[0].z - point.z) <= 0.5:
					signe = qui[1]
			ligne += signe
		print("      ", ligne)


func _au_hasard(rayon: float) -> Vector3:
	return Vector3.RIGHT.rotated(Vector3.UP, randf() * TAU) * rayon * sqrt(randf())


func _force_du_heros() -> Array:
	return [_personnage.obtenir_niveau(), _personnage.bonus_de_degats(), _personnage.equipement.objets_actifs()]


# L'heure où chaque attaque s'est montrée : celles du Sorcier, puis celle de chaque esprit. Le
# second coup d'une attaque se compte depuis le premier.
func _noter_les_annonces(temps: float) -> void:
	_heure = temps
	var sorcier: Node3D = _final.sorcier
	if sorcier == null or not "_faites" in sorcier:
		return
	for attaque: String in sorcier._faites:
		var coup: int = sorcier.coup if sorcier._attaque == attaque else 0
		if _faites.get(attaque, 0) != sorcier._faites[attaque] or coup > _coups.get(attaque, 0):
			_vues[attaque] = temps
		_faites[attaque] = sorcier._faites[attaque]
		_coups[attaque] = coup
	for element: String in _final.fantomes.elements():
		if not _final.fantomes.de(element).en_attaque():
			_vues.erase(element)
		elif not _vues.has(element):
			_vues[element] = temps


# Une attaque du Sorcier porte dans sa fiche l'erreur qu'elle fait commettre. Les chutes et
# l'ombre du joueur n'en sont pas : elles suivent une attaque, une bascule ou nos propres gestes.
func _verifier_l_annonce(esprit: String, erreur: String) -> void:
	var fautives: Array = []
	for magie: String in _final.sorcier.magies if "magies" in _final.sorcier else {}:
		for attaque: String in _final.sorcier.magies[magie].attaques("rouge") + _final.sorcier.magies[magie].attaques("jaune"):
			if _final.sorcier._fiche_de(attaque).get("erreur", []) == [esprit, erreur]:
				fautives.append(attaque)
	var esprits := {"fantome_griffon": "air", "fantome_kraken": "eau", "fantome_phenix": "feu", "bruit": "terre", "fantome_foudre": "foudre"}
	if esprits.has(erreur):
		fautives.append(esprits[erreur])
	if fautives.is_empty():
		return
	var vues := fautives.filter(func(nom: String) -> bool: return _vues.has(nom))
	var depuis: Array = vues.map(func(nom: String) -> float: return _heure - _vues[nom])
	if depuis.is_empty() or depuis.max() < ANNONCE_JUSTE_S:
		_injustes.append("%s/%s à %s, annoncé depuis %s s" % [esprit, erreur, _minutes(_heure), depuis])


func _noter_l_erreur(_j: Node3D, esprit: String, erreur: String, majeure: bool) -> void:
	_erreurs[_phase] = _erreurs.get(_phase, []) + [esprit + "/" + erreur + (" !" if majeure else "")]
	if "terrain" in _final.sorcier and _final.sorcier.terrain.en_retournement:
		if esprit == "air":
			_injustes.append("%s/%s à %s, emporté par le demi-tour" % [esprit, erreur, _minutes(_heure)])
		else:
			_pendant_le_tour.append("%s/%s à %s" % [esprit, erreur, _minutes(_heure)])
	_verifier_l_annonce(esprit, erreur)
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
		if not sorcier.magies["ombre"].ombres.is_empty() and nom == nom.to_lower():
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
	_dire_pourquoi_rien_ne_part(sorcier)
	if is_instance_valid(_final.passage):
		var lieu := _final.passage.global_position - _final.dalle.global_position
		print("      passage (%.1f %.1f %.1f), au sec : %s, saut prévu %s, élan %s" % [lieu.x, lieu.y, lieu.z,
			sorcier.terrain.porte(_final.passage.global_position), _pilote._saut_prevu, _pilote._elan])


# Sa vie ne baisse plus : ce qui empêche de tirer, et, toutes les 10 s, le sol vu de dessus
# (# du sol, S le Sorcier, J le joueur).
func _dire_pourquoi_rien_ne_part(sorcier: Node3D) -> void:
	var vie: int = sorcier.personnage.obtenir_pv()
	_sans_effet_s = _sans_effet_s + 1 if vie == _vie_vue else 0
	_vie_vue = vie
	if _sans_effet_s < 3 or _final.etape != Etape.DUEL:
		return
	var combat: Node = _pilote._combat
	var ciblage := _joueur.get_node("Ciblage")
	print("      rien depuis %d s : cible %s, touchable %s, refus « %s », occupé %.1f, effet dans %.1f, retenu %s, à terre %s, Sorcier en %s, portée %s" % [
		_sans_effet_s, ciblage.cible_actuelle(), sorcier.touchable, combat._refus_de_visee(sorcier, {"portee": 40.0}),
		combat._occupe, combat._effet_dans, _pilote._retenu, _joueur.is_on_floor(),
		sorcier.global_position - _final.dalle.global_position,
		Pilote.SORTS.map(func(sort: String) -> float: return combat.recharge_restante(sort))])
	if _sans_effet_s % 10 != 3:
		return
	var terrain: Node3D = sorcier.terrain
	for z in range(-30, 31, 2):
		var ligne := ""
		for x in range(-30, 31, 1):
			var point: Vector3 = terrain.global_position + Vector3(x, 0.0, z)
			var signe := "#" if terrain.porte(point) else "."
			for qui: Array in [[sorcier, "S"], [_joueur, "J"]]:
				var ecart: Vector3 = (qui[0].global_position - point).abs()
				if ecart.x <= 0.5 and ecart.z <= 1.0:
					signe = qui[1]
			ligne += signe
		print("      ", ligne)


func _vie() -> int:
	return roundi(100.0 * _personnage.obtenir_pv() / _personnage.obtenir_pv_max())


func _mana() -> int:
	return roundi(100.0 * _personnage.obtenir_mana() / _personnage.obtenir_mana_max())


func _vie_du_sorcier() -> float:
	var sien: Personnage = _final.sorcier.personnage
	return 100.0 * sien.obtenir_pv() / sien.obtenir_pv_max()


func _minutes(secondes: float) -> String:
	return "%d min %02d" % [int(secondes / 60.0), int(secondes) % 60]


## Le regard, au pilote : qui se retourne à temps ne perd rien ; qui oublie perd ce que son
## écran montre. Le Sorcier ne fait rien d'autre pendant ce temps.
func _tester_les_regards() -> void:
	print("\n-- Le regard, au pilote : cinq à temps, cinq oubliés --")
	print(Commandes.executer("/phase 1"))
	for i in 120:
		await physics_frame
	var notes := []
	root.get_node("Debug").ligne_notee.connect(func(ligne: String) -> void:
		if "regard " in ligne and "tombé" in ligne:
			notes.append(ligne))
	for oublie: bool in [false, true]:
		var intactes := 0
		var jugees := 0
		for n in 5:
			_pilote = Pilote.new(_joueur, _final)
			var avant := notes.size()
			var lance := false
			for i in 1200:
				var sorcier: Node3D = _final.sorcier  # un autre après une chute : le duel recommence
				var neant: Node3D = sorcier.magies["neant"]
				sorcier._avant_bascule = 1000.0
				sorcier._avant_grand = 1000.0
				_pilote.jouer(PAS_S)
				if oublie:
					_pilote._oublie_le_gong = true
				# Comme dans le combat : entre deux de ses attaques, le héros debout.
				if not lance and sorcier._sorte == "" and not neant.l_occupe() and not sorcier.terrain.en_retournement \
						and _joueur.is_on_floor() and i > 60:
					lance = neant.lancer_le_grand()
				await physics_frame
				if lance and notes.size() > avant:
					break
			_pilote.lacher_tout()
			if notes.size() > avant:
				jugees += 1
				var note: String = notes[-1]
				intactes += 1 if "rien ne tombe" in note else 0
				print("        %s %d : %s" % ["oublié" if oublie else "à temps", n + 1, note.get_slice("regard ", 1)])
			for i in 180:  # tombé : le duel recommence de lui-même ; on attend qu'il soit debout
				if _final.sorcier != null and _joueur.is_on_floor() and _personnage.obtenir_pv() > 1:
					break
				await physics_frame
		if oublie:
			_verifier(jugees == 5 and intactes == 0, "cinq regards oubliés : la dalle tombe chaque fois, comme avant (%d sur %d)" % [jugees - intactes, jugees])
		else:
			_verifier(jugees == 5 and intactes == 5, "cinq regards à temps : la dalle reste entière (%d sur %d)" % [intactes, jugees])

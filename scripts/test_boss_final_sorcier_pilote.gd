extends SceneTree
## =============================================================================
## test_boss_final_sorcier_pilote.gd — Le combat final joué en entier par pilote.gd
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_boss_final_sorcier_pilote.gd
##   … -- 3 : à partir de la phase 3 seulement ; … -- 3 trace : une ligne par seconde
##
## Dans le vrai jeu (carte d'essai), avec l'arc que le combat attend (épique, du niveau
## du héros), par la commande /phase : à 1 point de vie, la phase recommence. Les
## plateformes sont les mannequins de l'ossature si les vraies n'ont pas de pilote.
## Code de sortie 1 si un test échoue.

const Pilote := preload("res://scripts/boss_final/sorcier/pilote.gd")
const CombatFinal := preload("res://scripts/boss_final/ossature/combat_final.gd")
const Butin := preload("res://scripts/butin.gd")
const Cartes := preload("res://scripts/cartes.gd")
const Commandes := preload("res://scripts/commandes_terminal.gd")
const Etape := CombatFinal.Etape
const LIMITE_S := 1500.0
const PAS_S := 1.0 / 60.0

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
var _gagne := false


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(ok: bool, texte: String) -> void:
	print("[OK]    " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1


func _lancer() -> void:
	seed(7)
	var arguments := OS.get_cmdline_user_args()
	var depart := int(arguments[0]) if not arguments.is_empty() else 1
	_trace = "trace" in arguments
	await _ouvrir_la_carte()
	var temps := await _jouer(depart)
	_verifier(_gagne, "le pilote bat le Sorcier, de la phase %d à la fin, en %s" % [depart, _minutes(temps)])
	for phase: int in _durees:
		print("        phase %d : %.0f s contre lui, %d reprise(s), erreurs %s"
			% [phase, _durees[phase], _reprises.get(phase, 0), _erreurs.get(phase, [])])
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
	var arc := Butin.cle("arc", ReglagesBossFinal.rarete(ReglagesBossFinal.SORCIER), _personnage.obtenir_niveau())
	root.get_node("Joueur").inventaire.ajouter(arc, 1)
	root.get_node("Joueur").equiper("arme", arc)


## Joue de la phase [param depart] à la dernière arme. Rend la durée, en secondes.
func _jouer(depart: int) -> float:
	_phase = depart
	_final.termine.connect(func(gagne: bool) -> void: _gagne = gagne)
	_final.essai.vaincu.connect(func() -> void: _reprises[_phase] = _reprises.get(_phase, 0) + 1)
	print(Commandes.executer("/phase %d" % depart))
	_pilote = Pilote.new(_joueur, _final)
	var ecoutees: Punitions
	var etape := -1
	var temps := 0.0
	while _final.en_cours() and temps < LIMITE_S:
		if _final.punitions != ecoutees and is_instance_valid(_final.punitions):
			ecoutees = _final.punitions
			ecoutees.commencee.connect(_noter_l_erreur)
		if _final.etape != etape:
			etape = _final.etape
			_phase = _final.regles.poses.size() + 1
			print("%s  %s, phase %d, vie %d %%, Sorcier %.0f %%" % [_minutes(temps), Etape.keys()[etape], _phase, _vie(), _vie_du_sorcier()])
		if etape in [Etape.DUEL, Etape.A_TERRE, Etape.DERNIER_DUEL]:
			_durees[_phase] = _durees.get(_phase, 0.0) + PAS_S
		if _trace and fmod(temps, 1.0) < PAS_S:
			_tracer(temps)
		_pilote.jouer(PAS_S)
		await physics_frame
		temps += PAS_S
	_pilote.lacher_tout()
	return temps


func _noter_l_erreur(_j: Node3D, esprit: String, erreur: String, majeure: bool) -> void:
	_erreurs[_phase] = _erreurs.get(_phase, []) + [esprit + "/" + erreur + (" !" if majeure else "")]


func _tracer(temps: float) -> void:
	var sorcier: Node3D = _final.sorcier
	var ici := _joueur.global_position - _final.dalle.global_position
	print("   %s (%.0f %.1f %.0f) vie %d %% Sorcier %.1f %% à %.0f m, %s %s dans %.1f, %s%s%s sol %.0f m²" % [_minutes(temps),
		ici.x, ici.y, ici.z, _vie(), _vie_du_sorcier(), sorcier.global_position.distance_to(_joueur.global_position),
		sorcier._magie_en_cours, sorcier._sorte, sorcier._reste, "incante " if _pilote._combat.incante() else "",
		"court " if _joueur.en_deplacement else "", "bouclier " if _pilote._combat.bouclier_leve() else "",
		sorcier.terrain.bas.surface()])


func _vie() -> int:
	return roundi(100.0 * _personnage.obtenir_pv() / _personnage.obtenir_pv_max())


func _vie_du_sorcier() -> float:
	var sien: Personnage = _final.sorcier.personnage
	return 100.0 * sien.obtenir_pv() / sien.obtenir_pv_max()


func _minutes(secondes: float) -> String:
	return "%d min %02d" % [int(secondes / 60.0), int(secondes) % 60]

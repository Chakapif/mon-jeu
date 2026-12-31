extends SceneTree
## =============================================================================
## pilote_forme_tisseombre.gd — Combien de temps tient la forme du Vide, et ce qu'elle fait
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://outils/pilote_forme_tisseombre.gd
##   ... -- tenue       : les secondes de forme, par mélange de talents, joueur parfait,
##                        moyen et immobile, contre un boss et contre une vague (« FORME : »)
##   ... -- chiffres    : dégâts et vie rendue par seconde à 20, 40 et 60 s de forme,
##                        contre un boss (« FORME, TROIS CHIFFRES : »)
## Sans mot : les deux. Le vrai héros, ses vraies recharges ; ennemis plantés là,
## increvables, qui ne frappent pas : seule la barre compte. Le parfait lance dès que c'est
## prêt ; le moyen attend RETARD_S avant chaque sort. Ni Dernier mot ni Dispersion. N'écrit rien.

const BancCombat := preload("res://scripts/banc_combat.gd")
const Tisseombre := preload("res://scripts/tisseombre.gd")
const NIVEAU := 20
const RETARD_S := 1.0
const PLUS_LONGUE_S := 150.0
const MELANGES := {
	"sans talent": {},
	"Tenir": {"forme": "tenir"},
	"Brûler": {"forme": "bruler"},
	"La barre": {"nourrir": "barre"},
	"La puissance": {"nourrir": "puissance"},
	"La faim": {"nourrir": "faim"},
	"Tisseur": {"trait": "tisseur"},
	"Brûler, La puissance, Tisseur": {"forme": "bruler", "nourrir": "puissance", "trait": "tisseur"},
}
const JEUX := {"parfait": 0.0, "moyen": RETARD_S, "immobile": -1.0}

var _banc := BancCombat.new()
var _combat: Node
var _donnees: Node
var _facons: Node
var _t: Node
var _faits := 0
var _ronge := 0
var _refus := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	var demandes := Array(OS.get_cmdline_user_args())
	Catalogue.choisir_reglages("essai")
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)
	root.add_child(_banc)
	await _banc.ouvrir("essai")
	_combat = _banc.combat
	_donnees = _banc.donnees
	_facons = _banc.scene.get_node("FaconsDeJouer")
	_t = _facons.get_node("Tisseombre")
	_t.talents.tout_su = true
	_donnees.personnage.gagner_niveaux(NIVEAU - 1)
	_donnees.coup_donne.connect(func(_c: Node3D, sort: String, _v: int, pris: int, _e: String, _cr: bool) -> void:
		_faits += pris
		if sort == Tisseombre.MALEDICTION:
			_ronge += pris)
	if demandes.is_empty() or "tenue" in demandes:
		print("=== Secondes de forme, niveau %d ===" % NIVEAU)
		for nom: String in MELANGES:
			var ligne := []
			for cas: int in [1, 8]:
				for jeu: String in JEUX:
					ligne.append("%s %s %.0f s" % ["boss" if cas == 1 else "vague", jeu, await _tenir(MELANGES[nom], cas, JEUX[jeu])])
			print("FORME : %s — %s" % [nom, ", ".join(ligne)])
	if demandes.is_empty() or "chiffres" in demandes:
		print("=== À 20, 40 et 60 s de forme, contre un boss, trois charges ===")
		var ligne := []
		for s: float in [20.0, 40.0, 60.0]:
			var r: Array = await _chiffres(s)
			ligne.append("%.0f s : %.0f dégâts par s, %.0f de vie rendue par s" % [s, r[0], r[1]])
		print("FORME, TROIS CHIFFRES : " + " ; ".join(ligne))
	print("=== fini ===")
	quit()


func _preparer(choix: Dictionary, combien: int) -> Array:
	_facons.rendre()
	await _banc.vider("baton")
	var p: Personnage = _donnees.personnage
	p.immortel = true
	p.restaurer_tout()
	var ennemis: Array = []
	for k in combien:
		var angle := TAU * k / combien
		var ecart := Vector3(cos(angle), 0.0, sin(angle)) * 3.0 if combien > 1 else Vector3.ZERO
		ennemis.append(_banc.poser(Vector3(0.0, 0.0, 9.0) + ecart, "squelette_golem" if combien == 1 else "squelette_guerrier"))
	_facons.prendre("tisseombre")
	_t.talents.oublier_les_forces()
	for point: String in choix:
		_t.talents.forcer(point, choix[point])
	await physics_frame
	p.restaurer_tout()
	_banc.choisir(ennemis[0])
	_combat._recharges.clear()
	_combat.lancer(Tisseombre.FORME)
	for i in 30:
		await physics_frame
	return ennemis


# Les secondes entre l'entrée dans la forme et sa fin. [param retard] < 0 : il ne fait rien.
func _tenir(choix: Dictionary, combien: int, retard: float) -> float:
	var ennemis: Array = await _preparer(choix, combien)
	var temps := 0.0
	var attente := 0.0
	while _t.en_forme() and temps < PLUS_LONGUE_S:
		await physics_frame
		temps += 1.0 / 60.0
		if retard < 0.0 or _combat.en_action():
			continue
		attente += 1.0 / 60.0
		if attente < retard:
			continue
		if _jouer(ennemis):
			attente = 0.0
	return temps + 0.5


# Le sort le plus utile qui soit prêt : maudire (trois maudits au plus, trois charges sur
# le boss), sinon le trait.
func _jouer(ennemis: Array) -> bool:
	var a_maudire: Array = ennemis.slice(0, 3).filter(func(e: Node3D) -> bool:
		return _t.charges_de_malediction(e) < (3 if ennemis.size() == 1 else 1) or _t.reste_de_malediction(e) < 1.5)
	if not a_maudire.is_empty() and _combat.recharge_restante(Tisseombre.MALEDICTION) == 0.0:
		_banc.choisir(a_maudire[0])
		if _combat.lancer(Tisseombre.MALEDICTION):
			return true
		_refus += 1
		if _refus == 1:
			print("  (la malédiction ne part pas : en forme %s, mana %d, en action %s)" % [_t.en_forme(), _donnees.personnage.obtenir_mana(), _combat.en_action()])
	_banc.choisir(ennemis[0])
	return _combat.recharge_restante(Tisseombre.TRAIT) == 0.0 and _combat.lancer(Tisseombre.TRAIT)


func _chiffres(secondes: float) -> Array:
	var ennemis: Array = await _preparer({}, 1)
	for i in 3:
		_combat._recharges.clear()
		_combat.lancer(Tisseombre.MALEDICTION)
		for j in 30:
			await physics_frame
	_t._temps = secondes
	_faits = 0
	_ronge = 0
	var duree := 5.0
	for i in roundi(duree * 60.0):
		await physics_frame
		_t.reste = 1.0
		_t._temps = secondes + i / 60.0
		if not _combat.en_action():
			_jouer(ennemis)
	return [_faits / duree, _ronge * float(Tisseombre.reglages()["malediction"]["vie_rendue"]) / duree]

extends SceneTree
## =============================================================================
## pilote_tisseombre.gd — Les dégâts du Tisseombre, comparés à l'arc, l'épée et le bâton
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://outils/pilote_tisseombre.gd
##   ... -- arc forme     : ces façons-là seulement
##   ... -- s=60          : durée du combat, en secondes (160 sinon)
##
## Un ennemi planté là, increvable ; le vrai héros, ses vraies recharges et sa vraie mana.
## Chaque façon lance le premier sort prêt de sa liste, comme un joueur appliqué. Aucun
## critique, aucun talent : les mêmes pour tous. N'écrit rien, ne juge rien.

const BancCombat := preload("res://scripts/banc_combat.gd")
const Tisseombre := preload("res://scripts/tisseombre.gd")
const NIVEAU := 60
const ABANDON_S := 60.0      # les dernières secondes du combat
const DERNIERS_MOTS := 3     # sans soin, un quart de vie à chaque fois
const RETARD_S := 1.2        # le mal joué : un sort prêt attend ce temps avant de partir
const FACONS := {
	"arc": {"arme": "arc", "a": 12.0, "sorts": ["fleche_explosive", "tir_en_eventail", "coup_puissant", "boule_de_feu"]},
	"arc_seul": {"arme": "arc", "a": 12.0, "sorts": ["coup_puissant"]},
	"epee": {"arme": "epee", "a": 2.0, "sorts": ["coup_brutal_chevalier", "tourbillon_lames", "coup_puissant"]},
	"baton": {"arme": "baton", "a": 2.0, "sorts": ["foudre", "boule_de_feu", "coup_puissant"]},
	"hors": {"arme": "baton", "a": 2.0, "tisse": true},
	"hors_loin": {"arme": "baton", "a": 15.0, "tisse": true},
	"forme": {"arme": "baton", "a": 2.0, "tisse": true, "forme": true},
	"forme_loin": {"arme": "baton", "a": 15.0, "tisse": true, "forme": true},
	"mal_jouee": {"arme": "baton", "a": 2.0, "tisse": true, "forme": true, "mal": true},
	"abandon": {"arme": "baton", "a": 2.0, "tisse": true, "forme": true, "abandon": true},
	"abandon_mal": {"arme": "baton", "a": 2.0, "tisse": true, "forme": true, "abandon": true, "mal": true},
}

var _banc := BancCombat.new()
var _combat: Node
var _donnees: Node
var _t: Node
var _duree := 160.0
var _faits := {}
var _formes: Array = []      # secondes de chaque forme finie


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	var demandees := Array(OS.get_cmdline_user_args())
	for mot: String in demandees.duplicate():
		if mot.begins_with("s="):
			_duree = float(mot.substr(2))
			demandees.erase(mot)
	Catalogue.choisir_reglages("essai")
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)
	root.add_child(_banc)
	await _banc.ouvrir("essai")
	_combat = _banc.combat
	_donnees = _banc.donnees
	_t = _banc.scene.get_node("FaconsDeJouer/Tisseombre")
	_t.explique = true
	_t.talents.tout_su = true  # tous ses sorts, sans point dans son arbre
	_donnees.personnage.gagner_niveaux(NIVEAU - 1)
	_donnees.coup_donne.connect(func(_c: Node3D, sort: String, voulu: int, _p: int, _e: String, _cr: bool) -> void:
		_faits[sort] = _faits.get(sort, 0) + voulu)
	print("=== Dégâts par seconde, %d s, niveau %d ===" % [roundi(_duree), NIVEAU])
	var reference := 0.0
	for nom: String in FACONS:
		if demandees.is_empty() or nom in demandees:
			var par_s := await _jouer(nom, FACONS[nom])
			if nom == "arc":
				reference = par_s
			if reference > 0.0:
				print("    %s : %d %% de l'arc" % [nom, roundi(100.0 * par_s / reference)])
	if reference == 0.0:
		print("(sans « arc » dans la liste, rien à comparer)")
	print("=== fini ===")
	quit()


func _jouer(nom: String, f: Dictionary) -> float:
	_banc.scene.get_node("FaconsDeJouer").rendre()
	await _banc.vider(f["arme"])
	var p: Personnage = _donnees.personnage
	p.immortel = true
	p.restaurer_tout()
	var ennemi: Node3D = _banc.poser(Vector3(0.0, 0.0, f["a"]), "squelette_guerrier")
	ennemi.personnage.definir_pv_max(2000000000)
	ennemi.personnage.definir_pv(2000000000)
	if f.get("tisse", false):
		_banc.scene.get_node("FaconsDeJouer").prendre("tisseombre")
	await physics_frame
	p.restaurer_tout()
	_banc.choisir(ennemi, true)
	_faits = {}
	_formes = []
	var mots := DERNIERS_MOTS
	var attente := 0.0
	var temps := 0.0
	var dedans := 0.0
	var abandon_s := 0.0
	var fin := -1.0
	var place := ennemi.global_position
	while temps < _duree:
		await physics_frame
		# Repoussé, il ne reviendrait pas : il est planté là, et tout finirait hors de portée.
		ennemi.global_position = place
		temps += 1.0 / 60.0
		p.definir_pv(p.obtenir_pv_max())
		if f.get("tisse", false):
			var en_forme: bool = _t.en_forme()
			if en_forme:
				dedans += 1.0 / 60.0
				if _t.etat == Tisseombre.Etat.ABANDON:
					abandon_s += 1.0 / 60.0
			elif dedans > 0.0:
				_formes.append(snappedf(dedans, 0.1))
				dedans = 0.0
				if abandon_s > 0.0 and fin < 0.0:
					fin = temps  # il est mort là
					break
			if f.get("abandon", false) and _t.etat == Tisseombre.Etat.FORME and temps > _duree - ABANDON_S:
				_t._abandonner()
		if _combat.en_action():
			continue
		var voulus: Array = f.get("sorts", [])
		if f.get("tisse", false):
			voulus = []
			if f.get("forme", false) and _t.etat == Tisseombre.Etat.HORS and p.obtenir_mana() >= p.obtenir_mana_max() * 0.95:
				voulus.append(Tisseombre.FORME)
			if not _t.est_maudit(ennemi):
				voulus.append(Tisseombre.MALEDICTION)
			if mots > 0 and (not f.get("forme", false) or _t._temps > 15.0 and _t.en_forme()):
				voulus.append(Tisseombre.DERNIER_MOT)
			voulus.append(Tisseombre.TRAIT)
		voulus = voulus.filter(func(id: String) -> bool: return _combat.recharge_restante(id) == 0.0)
		attente = attente + 1.0 / 60.0 if not voulus.is_empty() else 0.0
		if f.get("mal", false) and attente < RETARD_S:
			continue
		for id: String in voulus:
			if _combat.lancer(id):
				attente = 0.0
				if id == Tisseombre.DERNIER_MOT:
					mots -= 1
				break
	var total := 0
	for sort: String in _faits:
		total += _faits[sort]
	var joue := fin if fin > 0.0 else _duree
	var par_s := total / _duree  # mort avant la fin : les secondes qui manquent comptent
	var parts: Array = _faits.keys()
	parts.sort_custom(func(a: String, b: String) -> bool: return _faits[a] > _faits[b])
	print("%s : %d par s (attaque automatique %d) ; %s" % [nom, roundi(par_s), _donnees.attaque_automatique(),
		", ".join(parts.map(func(s: String) -> String: return "%s %d %%" % [s, roundi(100.0 * _faits[s] / maxi(total, 1))]))])
	if f.get("forme", false):
		print("    formes de %s s ; mana finale %d %%%s" % [_formes, roundi(100.0 * p.obtenir_mana() / p.obtenir_mana_max()),
			" ; barre vide à %.0f s, après %.0f s d'abandon" % [joue, abandon_s] if fin > 0.0 else ""])
	return par_s

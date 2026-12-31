extends SceneTree
## =============================================================================
## pilote_vie_tisseombre.gd — La vie que sa malédiction rend au Tisseombre, contre une
## vague et contre un gros ennemi seul, sans (0) puis avec (1) la vie rendue
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://outils/pilote_vie_tisseombre.gd
##   ... -- fois=5 s=90    : manches par cas, secondes au plus par manche
##   ... -- forme          : chaque cas aussi en entrant dans la forme du Vide dès qu'il peut
##
## Le vrai héros, ses vraies recharges et sa vraie mana ; des ennemis qui frappent. Il maudit
## chaque ennemi qui ne l'est pas, lance Dernier mot dès qu'il est prêt (il en paie le prix
## si l'ennemi survit), des traits sinon. Mêmes tirages avant et après. N'écrit rien.

const BancCombat := preload("res://scripts/banc_combat.gd")
const Tisseombre := preload("res://scripts/tisseombre.gd")
const NIVEAU := 20
const VAGUE := ["squelette_guerrier", "squelette_bretteur", "squelette_hache"]
const CAS := {"vague de 8": 8, "gros ennemi seul": 1}
const BOSS_FOIS_PV := 8        # le gros ennemi seul : un golem, sa vie multipliée

var _banc := BancCombat.new()
var _combat: Node
var _donnees: Node
var _facons: Node
var _t: Node
var _fois := 5
var _duree := 90.0
var _rendu := 0
var _faits := 0
var _forme := false


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	for mot: String in OS.get_cmdline_user_args():
		if mot.begins_with("fois="):
			_fois = int(mot.substr(5))
		elif mot.begins_with("s="):
			_duree = float(mot.substr(2))
		elif mot == "forme":
			_forme = true
	Catalogue.choisir_reglages("essai")
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)
	root.add_child(_banc)
	await _banc.ouvrir("essai")
	_combat = _banc.combat
	_donnees = _banc.donnees
	_facons = _banc.scene.get_node("FaconsDeJouer")
	_t = _facons.get_node("Tisseombre")
	_t.talents.tout_su = true  # tous ses sorts, sans point dans son arbre
	_donnees.personnage.gagner_niveaux(NIVEAU - 1)
	root.get_node("Debug").ligne_notee.connect(func(l: String) -> void:
		if l.begins_with("[tisseombre] la malédiction le nourrit : +"):
			_rendu += int(l.get_slice("+", 1).get_slice(" ", 0)))
	_donnees.coup_donne.connect(func(_c: Node3D, _s: String, _v: int, pris: int, _e: String, _cr: bool) -> void:
		_faits += pris)
	var voulue: float = Tisseombre.reglages()["malediction"]["vie_rendue"]
	print("=== La vie rendue, %d manches par cas, %d s au plus, niveau %d ===" % [_fois, roundi(_duree), NIVEAU])
	var cas_joues: Array = []
	for cas: String in CAS:
		cas_joues.append([cas, false])
		if _forme:
			cas_joues.append([cas, true])
	for joue: Array in cas_joues:
		var cas: String = joue[0]
		var avec_forme: bool = joue[1]
		for part: float in [0.0, voulue]:
			Tisseombre.reglages()["malediction"]["vie_rendue"] = part
			var morts := 0
			var plus_bas := 1.0
			var rendu_s := 0.0
			var tenu := 0.0
			var finies := 0
			var faits_s := 0.0
			for i in _fois:
				var r: Dictionary = await _manche(CAS[cas], i, avec_forme)
				faits_s += r["faits"] / maxf(r["temps"], 1.0)
				morts += int(r["mort"])
				finies += int(r["fini"])
				plus_bas = minf(plus_bas, r["plus_bas"])
				rendu_s += r["rendu"] / maxf(r["temps"], 1.0)
				tenu += r["temps"]
				print("  %s, vie rendue %d %%, manche %d : %s" % [cas, roundi(part * 100.0), i + 1, r])
			print("CHIFFRES VIE : %s%s, vie rendue %d %% : %.1f de vie rendue par s, %.0f dégâts par s, vie la plus basse %d %%, %d mort(s) sur %d, %d gagnée(s), %.0f s en moyenne" % [
				cas, ", forme du Vide" if avec_forme else "", roundi(part * 100.0), rendu_s / _fois, faits_s / _fois, roundi(plus_bas * 100.0), morts, _fois, finies, tenu / _fois])
	Tisseombre.reglages()["malediction"]["vie_rendue"] = voulue
	print("=== fini ===")
	quit()


func _manche(combien: int, graine: int, avec_forme := false) -> Dictionary:
	_facons.rendre()
	await _banc.vider("baton")
	seed(1000 + graine * 7 + combien)
	var p: Personnage = _donnees.personnage
	p.immortel = false
	p.repit = false
	p.restaurer_tout()
	for k in combien:
		var angle := TAU * k / combien + randf_range(-0.3, 0.3)
		var loin := randf_range(6.0, 10.0) if combien > 1 else 7.0
		var e: Node3D = _banc.poser(Vector3(cos(angle), 0.0, sin(angle)) * loin, VAGUE[k % VAGUE.size()] if combien > 1 else "squelette_golem", true, false)
		if combien == 1:
			var pv: int = e.personnage.obtenir_pv_max() * BOSS_FOIS_PV
			e.pv_max = pv
			e.personnage.definir_pv_max(pv)
			e.personnage.definir_pv(pv)
	_facons.prendre("tisseombre")
	await physics_frame
	p.restaurer_tout()
	_rendu = 0
	_faits = 0
	var temps := 0.0
	var plus_bas := 1.0
	var mort := false
	var fini := false
	while temps < _duree:
		await physics_frame
		temps += 1.0 / 60.0
		if not p.est_vivant():
			mort = true
			break
		plus_bas = minf(plus_bas, float(p.obtenir_pv()) / p.obtenir_pv_max())
		var vivants: Array = _banc.ennemis.filter(func(e: Variant) -> bool: return is_instance_valid(e) and e.is_inside_tree() and e.est_vivant())
		if vivants.is_empty():
			fini = true
			break
		if _combat.en_action():
			continue
		var p_mana := float(p.obtenir_mana()) / maxi(p.obtenir_mana_max(), 1)
		if avec_forme and _t.etat == Tisseombre.Etat.HORS and p_mana >= 0.95 and _combat.recharge_restante(Tisseombre.FORME) == 0.0:
			if _combat.lancer(Tisseombre.FORME):
				continue
		var heros: Vector3 = _banc.joueur.global_position
		vivants.sort_custom(func(a: Node3D, b: Node3D) -> bool:
			return a.global_position.distance_to(heros) < b.global_position.distance_to(heros))
		var a_maudire: Array = vivants.filter(func(e: Node3D) -> bool: return not _t.est_maudit(e))
		if not a_maudire.is_empty() and _combat.recharge_restante(Tisseombre.MALEDICTION) == 0.0:
			_banc.choisir(a_maudire[0])
			if _combat.lancer(Tisseombre.MALEDICTION):
				continue
		_banc.choisir(vivants[0])
		for id: String in [Tisseombre.DERNIER_MOT, Tisseombre.TRAIT]:
			if _combat.recharge_restante(id) == 0.0 and _combat.lancer(id):
				break
	var r := {"mort": mort, "fini": fini, "temps": snappedf(temps, 0.1), "plus_bas": snappedf(plus_bas, 0.01), "rendu": _rendu, "faits": _faits}
	if mort:
		for i in 1200:
			await physics_frame
			if p.est_vivant() and not _banc.joueur.get_node("RetourAuSpawn").en_cours():
				break
	return r

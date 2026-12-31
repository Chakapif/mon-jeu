extends "res://scripts/test_duels_et_histoire.gd"
## =============================================================================
## test_riposte_boss.gd — Un boss tué par une parade, pendant son propre coup, reste mort
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_riposte_boss.gd
## Le talent « Riposte » blesse au moment même de la parade, donc au milieu du coup du boss : la fin
## du coup le relevait, mort et intouchable, et il attaquait encore. Garm, le gardien des orages,
## Benkei et Talos, sur la carte d'essai, à l'étape de l'histoire qui les attend, plus Garlon. La
## vraie garde et le vrai coup doré de chacun ; seule leur vie est mise à 1.
## Le Griffon : test_riposte_griffon.gd. Code 1 si échec.

const Lieu := preload("res://scripts/lieux/lieu_vivant.gd")


func _garm() -> void:
	print("\n-- garm --")
	await _a_l_etape("8", "garm")
	var avant := _cle()
	await _par_la_porte("cour_de_garm")
	var garm: Node3D = _passage().monde.combat.garm
	_placer(garm.global_position + garm.avant() * 9.0)
	await _secondes(0.2)
	garm._changer_etat(garm.Etat.ATTAQUE)
	garm._changer(garm.Garm.COURT)
	garm._preparer_la_morsure()
	await _jusqu_a(func() -> bool: return garm.fait_quoi == garm.Garm.MORD or garm.fait_quoi == garm.Garm.GRONDE and garm._reste < 0.3, 6.0)
	await _parer_et_tuer(garm)
	_verifier(garm.fait_quoi == garm.Garm.TOMBE and not garm.en_combat(), "Garm reste à terre (%s)" % garm.Garm.keys()[garm.fait_quoi])
	_verifier(_cle() != avant, "l'étape finit (%s)" % _cle())
	await _rentrer()
	await _orages()


func _orages() -> void:
	print("\n-- gardien des orages --")
	await _a_l_etape("7", "gardien")
	var avant := _cle()
	var lieu := Lieu.trouver(self, "orages")
	_placer(lieu.global_position + Vector3(0.0, 0.0, 6.0))
	_verifier(await _jusqu_a(func() -> bool: return lieu.etape == "combat" and lieu.gardien.fait_quoi == lieu.gardien.Gardien.MARCHE, 15.0),
		"le gardien est debout (étape %s)" % lieu.etape)
	var gardien: Node3D = lieu.gardien
	_placer(gardien.global_position + Vector3(0.0, 0.0, 3.0))
	gardien._annoncer("revers")
	await _jusqu_a(func() -> bool: return gardien._reste < 0.3, 3.0)
	await _parer_et_tuer(gardien)
	_verifier(gardien.fait_quoi == gardien.Gardien.TOMBE and not gardien.en_combat(), "il reste à terre (%s)" % gardien.Gardien.keys()[gardien.fait_quoi])
	_verifier(lieu.etape == "calme" and _cle() != avant, "l'étape finit (%s, lieu « %s »)" % [_cle(), lieu.etape])


func _gagner_benkei() -> void:
	var benkei: Node3D = _passage().monde.combat
	benkei.commencer("lance")
	await _secondes(0.3)
	_placer(benkei.global_position + Vector3(-2.0, 0.2, 0.0))
	await _secondes(0.1)
	benkei._lancer_l_or(_heros())
	await _jusqu_a(func() -> bool: return benkei.etat == benkei.Etat.ELAN, 4.0)
	await _parer_et_tuer(benkei.cible)
	_verifier(benkei.etat == benkei.Etat.MORT and not benkei.cible.touchable, "Benkei reste mort (%s)" % benkei.Etat.keys()[benkei.etat])


func _gagner_talos() -> void:
	var talos: Node3D = _passage().monde.combat
	talos._commencer()
	_placer(talos.to_global(talos._sol(talos.ici() + Vector2(1.5, 0.0))) + Vector3.UP * 0.2)
	await _secondes(0.4)
	talos._lancer("balayage")
	await _jusqu_a(func() -> bool: return talos._temps > talos._duree - 0.3, 4.0)
	await _parer_et_tuer(talos.cible)
	_verifier(talos.etat == talos.Etat.MORT and not talos.cible.touchable, "Talos reste face contre terre (%s)" % talos.Etat.keys()[talos.etat])


# Seulement par la porte : ce qu'un essai ne compte pas est dans test_duels_et_histoire.gd.
func _derriere_une_porte(etape: String, monde: String, qui: String, gagner: Callable) -> void:
	print("\n-- %s --" % qui)
	await _a_l_etape("12", etape)
	var avant := _cle()
	await _par_la_porte(monde)
	await gagner.call()
	await _rentrer()
	_verifier(_cle() != avant and _su(monde), "de retour, l'étape finit et la victoire reste (%s)" % _cle())


func _garlon() -> void:
	print("\n-- garlon --")
	await _par_la_porte("clairiere")
	var garlon: Node3D = _passage().monde.combat
	garlon.recommencer()
	await _secondes(0.3)
	_placer(garlon.to_global(garlon._sol(garlon.ici() + Vector2(1.8, 0.0))) + Vector3.UP * 0.2)
	garlon._s_arreter("pique", _heros())
	_verifier(await _jusqu_a(func() -> bool: return garlon.etat == garlon.Etat.COUP, 5.0), "Garlon pique")
	await _parer_et_tuer(garlon.cible)
	_verifier(garlon.etat == garlon.Etat.MORT, "Garlon reste mort (%s)" % garlon.Etat.keys()[garlon.etat])
	await _rentrer()


# --- La garde et la riposte -----------------------------------------------------------------

func _placer(ou: Vector3) -> void:
	_heros().velocity = Vector3.ZERO
	_heros().global_position = ou
	_heros().reset_physics_interpolation()


## Le coup tombe dans moins de 0,8 s, le temps de la garde. Trois secondes après, on regarde.
func _parer_et_tuer(cible: Node3D) -> void:
	var talents = root.get_node("Joueur").talents
	if not talents.permet("riposte"):
		talents._permis.append("riposte")
	var combat := _heros().get_node("CombatJoueur")
	combat.interrompre()
	combat._recharges.clear()
	if "plancher" in cible:
		cible.plancher = 0
	cible.personnage.definir_pv(1)
	var pares := [0]
	var compter := func(_id: String) -> void: pares[0] += 1
	combat.coup_pare.connect(compter)
	_verifier(combat.lancer("detourner"), "la garde se lève")
	await _jusqu_a(func() -> bool: return pares[0] > 0, 0.9)
	await physics_frame
	_verifier(pares[0] > 0 and cible.personnage.obtenir_pv() <= 0, "paré, et la riposte le tue (parés %d, vie %d)" % [pares[0], cible.personnage.obtenir_pv()])
	combat.coup_pare.disconnect(compter)
	await _secondes(3.0)

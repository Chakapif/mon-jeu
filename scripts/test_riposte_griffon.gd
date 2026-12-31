extends "res://scripts/test_boss_final_air.gd"
## =============================================================================
## test_riposte_griffon.gd — Le Griffon tué par une parade, pendant ses serres : l'autel s'allume
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_riposte_griffon.gd
## Le talent « Riposte » blesse au moment même de la parade, donc au milieu du coup du boss. La fin
## du coup le remettait en vol, mort : plus rien à frapper, et l'autel ne s'allumait jamais.
## La vraie garde, le vrai talent, les vraies serres ; seule sa vie est mise à 1. Les autres boss :
## test_riposte_boss.gd. Code 1 si échec.


func _parties() -> Array:
	return ["au_nid", "loin_du_nid"]


func _au_nid() -> void:
	await _tuer_en_parant("nid", Vector3(0.0, 0.0, 3.5))


func _loin_du_nid() -> void:
	await _tuer_en_parant("roc", Vector3.ZERO)


func _tuer_en_parant(ou: String, ecart: Vector3) -> void:
	var coups: Array = await _neuf_serres(ou, ecart)
	var vaincu := [0]
	_arene.miniboss_vaincu.connect(func() -> void: vaincu[0] += 1)
	if ou == "nid":
		_attaquer("nid")
	await _jusqu_a(func() -> bool: return not _zones().is_empty() and _zones()[0].est_coloree, 8.0)
	_verifier(not _zones().is_empty() and _zones()[0].jaune, "%s : ses serres arrivent, à parer" % ou)
	await _jusqu_a(func() -> bool: return _zones().is_empty() or _zones()[0].restant <= 0.3, 4.0)
	var vie: Personnage = _griffon.cible.personnage
	vie.definir_pv(1)
	var talents = root.get_node("Joueur").talents
	if not talents.permet("riposte"):
		talents._permis.append("riposte")
	_verifier(_combat.lancer("detourner"), "la garde se lève")
	await _jusqu_a(func() -> bool: return not coups.is_empty(), 2.0)
	_verifier(coups == [[true, true, true]] and vie.obtenir_pv() == 0 and vaincu[0] == 1, "paré, et la riposte le tue, une seule fois (vie %d)" % vie.obtenir_pv())
	await _attendre(4.0)
	_verifier(_griffon.etat == _griffon.Etat.VAINCU, "il reste vaincu (%s)" % _griffon.Etat.keys()[_griffon.etat])
	_verifier(_griffon.corps.posture == "salut", "il se pose et s'incline")
	_verifier(_arene.autel.allume, "l'autel s'allume")

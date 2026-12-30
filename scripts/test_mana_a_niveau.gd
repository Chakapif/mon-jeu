extends "res://outils/mesurer_sorts.gd"
## =============================================================================
## test_mana_a_niveau.gd — La mana compte à tout niveau, sans jamais bloquer le héros
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_mana_a_niveau.gd
## Carte d'essai : un sort prend la même part de la barre à tout niveau ; barre vide, il
## reste l'attaque automatique, le dash, le bouclier et un sort rapide ; une parade et une
## esquive parfaite rendent de la mana. Carte de jeu et Jeanzantest : rien ne change.

const Mana := preload("res://scripts/mana_des_sorts.gd")
const NIVEAUX := [1, 20, 40, 60]

var _echecs := 0


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	if not condition:
		_echecs += 1


func _lancer() -> void:
	for carte: String in ["", "essai+jeanzantest"]:
		Catalogue.choisir_reglages(carte)
		var heros := _heros(60)
		var changes := Catalogue.lister_capacites().filter(func(c: Dictionary) -> bool:
			return heros.presser(c)["cout_mana"] != c["cout_mana"])
		_verifier(not Mana.actif() and changes.is_empty(), "%s : le prix des sorts ne change pas %s" % ["carte de jeu" if carte == "" else "Jeanzantest", changes])
	Catalogue.choisir_reglages("essai")
	_les_prix()
	await _preparer()
	for nom: String in ["arc", "epee", "baton"]:
		for niveau: int in [20, 60]:
			await _barre_vide(nom, niveau)
	await _beaux_gestes()
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _heros(niveau: int) -> Personnage:
	return Personnage.depuis_classe("Essai", Personnage.CLASSE_PAR_DEFAUT, niveau)


# Le tableau des prix, et la même part à tout niveau.
func _les_prix() -> void:
	print("\n-- Le prix de chaque sort aux niveaux %s --" % [NIVEAUX])
	for c: Dictionary in Catalogue.lister_capacites():
		if int(c["cout_mana"]) <= 0 or c.get("systeme", "arbre_talents") != "arbre_talents":
			continue
		var prix := NIVEAUX.map(func(n: int) -> int: return _heros(n).presser(c)["cout_mana"])
		if not Mana.suit_le_niveau(c):
			_verifier(prix.all(func(m: int) -> bool: return m == c["cout_mana"]), "%s : toujours %d" % [c["nom"], c["cout_mana"]])
			continue
		var parts := NIVEAUX.map(func(n: int) -> float: return 100.0 * _heros(n).presser(c)["cout_mana"] / _heros(n).mana_max_sans_equipement())
		_verifier(parts.max() - parts.min() < 0.1, "%s : %s de mana, %.1f %% de la barre" % [c["nom"], prix, parts[0]])
	var facon := {"id": "x", "cout_mana": 20, "effet": "projectile", "facon": "tisseombre"}
	_verifier(_heros(60).presser(facon) == facon, "un sort qui a sa propre façon garde son prix")


# Tout vient d'être dépensé : pendant 12 s, il enchaîne tout ce qu'il peut.
func _barre_vide(nom: String, niveau: int) -> void:
	print("\n-- Barre vide : %s, niveau %d --" % [nom, niveau])
	var arme: String = PROFILS[nom]["arme"]
	await _equiper(PROFILS[nom], niveau)
	var p: Personnage = _banc.donnees.personnage
	var rapide: String = _banc.donnees.capacite("coup_puissant")["id"]
	var ids := _sorts(arme).filter(func(id: String) -> bool: return p.sorts.connait(id))
	await _poser(arme, 1)
	p.definir_mana(int(Mana.reglages()["reserve"]))
	_lancers.clear()
	_total = 0
	var debut := _banc.temps
	var trop_cher := 0.0  # le plus long moment où il est prêt, et seule la mana manque ; avec sa recharge de 1,4 s : 3 s au plus
	var attend := 0.0
	while _banc.temps - debut < 12.0:
		_banc.auto.engagee = true
		var prix := p.presser(_banc.donnees.capacite(rapide))
		var seule_la_mana: bool = _banc.combat.recharge_restante(rapide) == 0.0 and not _banc.combat.en_action() and not Mana.assez(prix, p.obtenir_mana())
		attend = attend + 1.0 / 60.0 if seule_la_mana else 0.0
		trop_cher = maxf(trop_cher, attend)
		for id: String in ids:
			if _banc.combat.lancer(id):
				break
		await physics_frame
		_remettre()
	var instants := _lancers.filter(func(l: Array) -> bool: return l[1] == rapide).map(func(l: Array) -> float: return l[0] - debut)
	_verifier(instants.size() >= 4 and trop_cher <= 1.6, "%d fois %s en 12 s, et la mana ne le fait jamais attendre plus de %.1f s" % [instants.size(), rapide, trop_cher])
	_verifier(_total > 0 and _banc.combat.stats.mana_courante >= int(Mana.reglages()["reserve"]), "la réserve reste (%d)" % _banc.combat.stats.mana_courante)
	_banc.auto.engagee = false
	await _banc.secondes(1.5)
	p.definir_mana(int(Mana.reglages()["reserve"]))
	_banc.combat._recharges.clear()
	_verifier(_banc.combat.lancer("dash"), "le dash part")
	await _banc.secondes(0.6)
	_verifier(_banc.combat.lancer("blocage"), "et le bouclier se lève juste après")
	await _banc.secondes(0.3)
	_banc.combat.interrompre()


func _beaux_gestes() -> void:
	print("\n-- Un beau geste rend de la mana --")
	await _equiper(PROFILS["epee"], 60)
	await _poser("epee", 1)
	var p: Personnage = _banc.donnees.personnage
	var combat := _banc.combat
	p.definir_mana(1000)
	combat.lancer("blocage")
	var avant := p.obtenir_mana()
	combat.recevoir_degats(100)
	var gain := p.obtenir_mana() - avant
	_verifier(gain == ceili(p.obtenir_mana_max() * float(Mana.reglages()["rendue"]["parade"])), "un coup paré : +%d" % gain)
	combat.recevoir_degats(100)
	_verifier(p.obtenir_mana() - avant == gain, "un second sur la même garde : rien de plus")
	combat.interrompre()
	await _banc.secondes(1.2)
	avant = p.obtenir_mana()
	combat.get_node("CoupEvite").evite.emit(null, "gros coup", "dash")
	_verifier(p.obtenir_mana() - avant == ceili(p.obtenir_mana_max() * float(Mana.reglages()["rendue"]["esquive_parfaite"])), "une esquive parfaite : +%d" % (p.obtenir_mana() - avant))
	avant = p.obtenir_mana()
	combat.recevoir_degats(100)
	_verifier(p.obtenir_mana() == avant, "un coup reçu sans bouclier : rien")

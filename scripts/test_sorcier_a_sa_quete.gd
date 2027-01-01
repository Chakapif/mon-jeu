extends "res://scripts/test_dragons_a_leur_quete.gd"
## =============================================================================
## test_sorcier_a_sa_quete.gd — Le portail du sorcier ne s'ouvre qu'une fois l'histoire finie
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_sorcier_a_sa_quete.gd
## Partie neuve, quêtes 15, 16 et 18, puis après la fin ; chacune rouverte. Avant la fin il ne vient
## pas de lui-même ; à la 15 on le voit passer, sans pouvoir entrer. Une partie d'avant où son portail
## est ouvert trop tôt : il se referme, sans rien coûter. /lieu sorcier marche à tout moment.
## Son attente est raccourcie, ses étapes gardent leur durée. Code 1 si échec.

const LieuVivant := preload("res://scripts/lieux/lieu_vivant.gd")
const PassageMonde := preload("res://scripts/mondes/passage_monde.gd")
const AU_MOINS := 30


func _lancer() -> void:
	DirAccess.remove_absolute(CHEMIN)
	_dragons_a_leur_heure = false
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)
	Catalogue.forcer_systeme("quete_refaite_a_la_mort", false)
	await _il_ne_vient_pas(1)
	await _une_partie_d_avant()
	await _par_un_essai()
	await _a_la_15()
	await _il_ne_vient_pas(16)
	await _il_ne_vient_pas(18)
	await _apres_l_histoire()
	_verifier(_nb >= AU_MOINS, "tout a été vérifié : %d sur %d au moins" % [_nb, AU_MOINS])
	print("\n%s" % ("TOUT EST BON" if _echecs == 0 else "%d ÉCHEC(S)" % _echecs))
	DirAccess.remove_absolute(CHEMIN)
	quit(1 if _echecs > 0 else 0)


func _le_lieu() -> Node3D:
	return LieuVivant.trouver(self, "sorcier")


func _rouverte() -> void:
	await _quitter()
	await _rouvrir()
	await _secondes(2.0)


# Le héros au milieu du portail : y entre-t-il ?
func _entre() -> bool:
	_placer(_le_lieu().portail.global_position + Vector3.UP * 0.2)
	await _secondes(1.0)
	return _le_lieu().engage or PassageMonde.de(_corps).ailleurs() \
		or get_nodes_in_group("boss_final").any(func(b: Node) -> bool: return b.en_cours())


# Son attente finie depuis longtemps, le héros loin de tout.
func _attendre_sa_venue() -> bool:
	_placer(LOIN)
	for i in 10:
		if _le_lieu().etape not in ["bientot", "absent"]:
			return true
		_le_lieu()._fin_dans = 0.5
		await _secondes(1.0)
	return _le_lieu().etape not in ["bientot", "absent"]


func _il_ne_vient_pas(quete: int) -> void:
	print("\n-- Quête %d --" % quete)
	await _neuve(quete)
	for quand: String in ["", ", rouverte"]:
		if quand != "":
			await _rouverte()
		_verifier(not await _attendre_sa_venue(), "à la %d%s : il ne vient pas (%s)" % [quete, quand, _le_lieu().etape])
		_verifier(not _le_lieu()._ouvert and not await _entre(), "à la %d%s : aucun portail, on n'entre nulle part" % [quete, quand])


func _une_partie_d_avant() -> void:
	print("\n-- Une partie où il est ouvert trop tôt --")
	for etape: String in ["ouvert", "s_en_va"]:
		await _neuve(5)
		var pieces: int = _joueur.inventaire.pieces
		var niveau: int = _joueur.personnage.obtenir_niveau()
		_le_lieu().etape = etape
		_le_lieu()._garder()
		_verifier(root.get_node("Sauvegarde").lieux["sorcier"]["etape"] == etape, "la partie le garde « %s »" % etape)
		await _rouverte()
		_verifier(_le_lieu().etape == "absent" and not _le_lieu()._ouvert and not _le_lieu().portail.visible, "rouverte à la 5 : refermé (%s)" % _le_lieu().etape)
		_verifier(not await _entre(), "on n'y entre pas")
		_verifier(_joueur.inventaire.pieces == pieces and _joueur.personnage.obtenir_niveau() == niveau and _joueur.personnage.est_vivant(),
			"rien de perdu")


func _par_un_essai() -> void:
	print("\n-- /lieu sorcier, à la quête 5 --")
	await _neuve(5)
	LieuVivant.commande(PackedStringArray(["sorcier"]), self)
	_le_lieu()._fin_dans = 0.5
	await _secondes(2.0)
	_verifier(_le_lieu().etape == "signe", "/lieu sorcier : il vient à son heure (%s)" % _le_lieu().etape)
	await _neuve(5)
	LieuVivant.commande(PackedStringArray(["sorcier", "ouvert"]), self)
	await _secondes(1.5)
	_verifier(_le_lieu().etape == "ouvert" and _le_lieu().portail.visible, "/lieu sorcier ouvert : le portail est là (%s)" % _le_lieu().etape)
	_le_lieu().passer_a("ferme")
	await _secondes(4.0)
	_verifier(not await _attendre_sa_venue(), "l'essai refermé, l'histoire le tient de nouveau")


func _a_la_15() -> void:
	print("\n-- Quête 15 --")
	await _neuve(15)
	_verifier(not await _attendre_sa_venue(), "avant son étape, il ne vient pas")
	_histoire().finir_etape("oeuf")
	await _rouverte()
	_verifier(_histoire().etape_en_cours().get("id", "") == "sorcier" and _le_lieu().etape in ["absent", "bientot"],
		"rouverte à son étape : il attend (%s)" % _le_lieu().etape)
	var vues: Array[String] = []
	_le_lieu().etape_changee.connect(func(_a: String, apres: String) -> void: vues.append(apres))
	_placer(_le_lieu().to_global(Vector3(0.0, 0.5, 34.0)))
	for i in 80:
		if _le_lieu()._ouvert:
			break
		await _secondes(0.5)
	_verifier(_le_lieu()._ouvert, "le héros approche : il vient et passe son portail (%s)" % [vues])
	_verifier(not await _entre(), "le héros dans le portail : il n'entre pas")
	for i in 40:
		if not _le_lieu()._ouvert:
			break
		await _secondes(0.5)
	await _secondes(1.5)
	_verifier(not _le_lieu()._ouvert and "ouvert" not in vues, "il est reparti, tout se referme (%s)" % [vues])
	_verifier(_histoire().etape_en_cours().get("id", "") == "tour", "vu passer : l'étape est faite (%s)" % _histoire().etape_en_cours().get("id", ""))
	await _secondes(4.0)  # ses crocs rentrent sous terre
	_verifier(not await _attendre_sa_venue(), "il ne revient pas de lui-même")


func _apres_l_histoire() -> void:
	print("\n-- L'histoire finie --")
	_joueur.histoire.noter(FIN)
	for quand: String in ["", ", rouverte"]:
		if quand != "":
			_le_lieu().passer_a("absent")
			await _rouverte()
		_verifier(await _attendre_sa_venue(), "finie%s : il revient à son heure (%s)" % [quand, _le_lieu().etape])
	_le_lieu().passer_a("ouvert")
	await _rouverte()
	_verifier(_le_lieu().etape == "ouvert" and _le_lieu()._ouvert, "finie : son portail ouvert l'est encore, la partie rouverte (%s)" % _le_lieu().etape)
	_verifier(await _entre(), "et on y entre")

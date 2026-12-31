extends "res://scripts/test_duel_dragons.gd"
## =============================================================================
## test_vorndrak_sans_vol.gd — Vorndrak tué de la rive, sans s'envoler : c'est gagné aussi
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_vorndrak_sans_vol.gd
## Les deux dragons morts, le héros jamais envolé : sans atterrissage, la victoire ne s'écrivait
## pas, et le portail noir de la quête 16 ne s'ouvrait jamais. Vu en jouant, par le pilote.
## Fabriqué : /dragons montee pose le héros au pied de l'escalier, Cethiel déjà vaincue, et
## Vorndrak meurt d'un seul coup énorme. Code 1 si échec.


const Histoire := preload("res://scripts/histoire/histoire.gd")


func _lancer() -> void:
	print("=== Vorndrak tué sans s'envoler ===")
	for partie: String in ["de_la_rive", "sorcier_trop_tot", "en_l_air", "mort_entre_les_deux", "partie_bloquee"]:
		print("--- ", partie)
		await call("_" + partie)
	print("=== %d vérifications, %d échec(s) ===" % [_nb, _echecs])
	quit(1 if _echecs > 0 or _nb == 0 else 0)


func _au_pied() -> void:
	await _ouvrir()
	_evenement.reprise_imposee = false
	Commandes.executer("/dragons montee")
	await _images(90)
	_retrouver()
	_heros.get_node("CombatJoueur").intouchable = true
	_verifier(_evenement._boss_vaincu() and not _gagne(), "Cethiel est vaincue, le chemin des îles est ouvert, rien n'est gagné")


func _gagne() -> bool:
	return _evenement.memoire.etat.get("cycle_fini", false) and _evenement.victoire()


func _tuer_vorndrak() -> void:
	CoupDonne.porter(_duel.combat.cible, 100000000, false)


func _attendre_la_victoire(secondes: float) -> bool:
	for i in int(secondes * 60.0):
		if _gagne():
			return true
		await physics_frame
	return _gagne()


func _portail() -> bool:
	root.get_node("Joueur").histoire.noter("fait:15_celle_qui_attendait")  # avant, l'histoire le garde fermé
	var final := get_first_node_in_group("boss_final")
	for i in 600:
		if final.portail != null:
			return true
		await physics_frame
	return false


func _de_la_rive() -> void:
	await _au_pied()
	var pieces: int = root.get_node("Joueur").inventaire.pieces
	_tuer_vorndrak()
	_verifier(await _attendre_la_victoire(20.0), "Vorndrak tué de la rive, sans un vol : c'est la victoire")
	_verifier(root.get_node("Joueur").inventaire.pieces > pieces, "et sa récompense est arrivée")
	_verifier(_evenement._barriere == null, "plus de barrière au pied de l'escalier")
	_verifier(await _portail(), "le portail noir s'ouvre")


## Suite de la précédente. Le Sorcier battu avant que l'histoire en parle : le portail se ferme, et se
## rouvre à l'étape qui l'attend. Fabriqué : la victoire sur le Sorcier est écrite à la main.
func _sorcier_trop_tot() -> void:
	var final := get_first_node_in_group("boss_final")
	final._deja_gagne = true
	await _images(120)
	_verifier(final.portail == null, "le Sorcier battu : le portail noir se ferme")
	var d = Histoire.ici(_scene).deroulement
	d.preparer(16)
	d.finir_etape("dragon")
	_verifier(d.cle_de_l_etape() == final.ETAPE_DU_PORTAIL, "l'histoire arrive à l'étape du portail (%s)" % d.cle_de_l_etape())
	_verifier(await _portail(), "il se rouvre pour elle")


## Comme avant : tué en vol, il faut encore se poser.
func _en_l_air() -> void:
	await _au_pied()
	var tremplin: Node3D = get_nodes_in_group("tremplin").filter(func(t: Node) -> bool: return t.vol_de_combat and not t.eteint).front()
	var vol: Node = _heros.get_node("VolPlane")
	_heros.global_position += Vector3.UP * 30.0
	vol.decoller(tremplin.reglages_propres, true, "test")
	await _images(30)
	_tuer_vorndrak()
	await _images(120)
	_verifier(vol.actif() and "dragon_volant" in _evenement.memoire.etat.get("morts", []) and not _gagne(), "tué en vol, le héros encore en l'air : pas encore la victoire")
	vol.arreter("pour l'essai")
	_heros.global_position = _attaques._sol(Vector3(128.0, 5.0, -78.0)) + Vector3.UP * 0.3
	_verifier(await _attendre_la_victoire(20.0), "posé : c'est la victoire")
	_verifier(int(_evenement.memoire.etat.get("releves", 0)) == 0, "Cethiel ne se relève pas")


## Mort après Cethiel, avant Vorndrak : tout est oublié, rien n'est gagné.
func _mort_entre_les_deux() -> void:
	await _au_pied()
	_heros.get_node("CombatJoueur").intouchable = false
	_personnage().definir_pv(0)
	_verifier(not _personnage().est_vivant(), "le héros est bien mort")
	await _images(60 * 12)
	_verifier(not _gagne() and _evenement.memoire.etat.get("morts", []).is_empty(), "le héros meurt entre les deux : rien n'est gagné, les deux dragons reviendront")


## Une partie enregistrée pendant le blocage, puis rouverte.
func _partie_bloquee() -> void:
	await _au_pied()
	_evenement.memoire.etat = {"etape": 2, "phase": "montee", "morts": ["boss", "dragon_volant"]}
	_evenement.reprise_imposee = true
	_evenement._commencer()
	_verifier(await _attendre_la_victoire(20.0), "rouverte, les deux dragons déjà morts : la victoire s'écrit")
	await _images(60)
	var cethiel: Node3D = _evenement._acteur("boss")
	_verifier(cethiel == null or not cethiel.is_visible_in_tree(), "Cethiel ne revient pas")
	_verifier(_evenement._barriere == null, "la barrière est ouverte")
	_verifier(await _portail(), "le portail noir s'ouvre")

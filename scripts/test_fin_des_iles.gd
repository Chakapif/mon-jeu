extends "res://scripts/test_retour_au_sol.gd"
## =============================================================================
## test_fin_des_iles.gd — Le dragon vaincu, plus aucun monstre sur les îles
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_fin_des_iles.gd
## Vraie carte d'essai, tout dans l'ordre. Tant que le dragon volant vit, chaque
## île a son monstre. Ensuite : plus rien, ponts ouverts, même après un nouveau
## vol ou « /vague stop ». Une nouvelle manche 10 les fait revenir.


func _tout() -> void:
	DirAccess.remove_absolute(FICHIER)
	Sorcier.chemin_modele = "res://assets/quaternius/sorcier/sorcier.glb"
	await _ouvrir_la_carte()
	await _jusqu_au_combat("départ")
	await _attendre(func(): return _gardiens() != null, 900)
	await _monstre_attendu("pendant l'évènement", 0)
	await _dans_l_ordre()
	await _plus_rien("dragon vaincu")
	await _apres_un_vol("dragon vaincu")
	_dire("/vague stop")
	await _images(60)
	await _plus_rien("/vague stop après la victoire")
	await _apres_un_vol("/vague stop après la victoire")
	await _nouvelle_manche()
	await _arret_en_pleine_scene()
	print("%d réussis, %d échecs" % [_reussis, _echecs])
	DirAccess.remove_absolute(FICHIER)
	quit(1 if _echecs > 0 else 0)


## Comme en jeu : une partie quittée ou perdue ne se reprend pas.
func _ouvrir_la_carte() -> void:
	await super()
	_ev.reprise_imposee = false


func _dire(commande: String) -> void:
	load("res://scripts/commandes_terminal.gd").executer(commande)


func _iles() -> Node3D:
	return _carte.get_node("Essais/IlesVolantes")


func _gardiens() -> Node:
	return _iles().get_node_or_null("Gardiens")


func _images(nombre: int) -> void:
	await _attendre(func(): return false, nombre)


func _poser_sur(i: int) -> void:
	_joueur().get_node("VolPlane").arreter()
	_joueur().velocity = Vector3.ZERO
	_joueur().global_position = _iles().to_global(_iles().centre(i)) \
		+ Vector3(0.0, 0.2, float(_iles().positions[i].w) * 0.5)
	await _images(20)


func _monstre_attendu(quoi: String, i: int) -> void:
	await _poser_sur(i)
	_verifier(await _attendre(func(): return is_instance_valid(_gardiens().gardien) and _gardiens().gardien.actif, 600),
		"%s : un monstre garde l'île %d" % [quoi, i])


## Cethiel, vol, Cethiel relevé, vol... et le dragon tombe au troisième, pendant
## qu'un monstre attend encore sur une île.
func _dans_l_ordre() -> void:
	for tour: int in 2:
		await _tuer_et_decoller("vol %d" % (tour + 1))
		await _attendre(func(): return not _joueur().get_node("VolPlane").actif() and _joueur().is_on_floor(), 2400)
		_verifier(await _attendre(func(): return _ev.memoire.etat.get("phase") == "combat" and not _ev._en_cours, 1500),
			"vol %d : Cethiel est relevé" % (tour + 1))
	await _monstre_attendu("après deux vols", 1)
	var monstre: Node = _gardiens().gardien
	await _tuer_et_decoller("vol 3")
	_verifier(is_instance_valid(monstre) and monstre.est_vivant(), "vol 3 : le monstre de l'île vit encore")
	await _images(60)
	_combat_dragon().cible.subir_degats(1000000)
	_verifier(await _attendre(func(): return "dragon_volant" in _ev.memoire.etat.get("morts", []), 300), "vol 3 : le dragon est vaincu")
	await _images(5)
	_verifier(not is_instance_valid(monstre) or not monstre.est_vivant(), "le monstre encore en vie meurt avec lui")
	_verifier(not is_instance_valid(monstre) or monstre.butin.is_empty(), "sans butin")
	_verifier(await _attendre(func(): return "victoire" in _ev.journal, 3000), "victoire")
	_verifier(await _attendre(func(): return not is_instance_valid(monstre), 60 * 60), "son corps disparaît")


## Sur chaque île, assez longtemps pour qu'un portail s'ouvre : rien.
func _plus_rien(quoi: String) -> void:
	var iles := _iles()
	_verifier(iles.presentes and iles.is_visible_in_tree(), quoi + " : les îles restent")
	var venus := 0
	var fermees := 0
	for i: int in iles.positions.size():
		await _poser_sur(i)
		await _attendre(func(): return _gardiens().ile >= 0, 60)
		if _gardiens().ile >= 0:
			venus += 1
			await _attendre(func(): return is_instance_valid(_gardiens().gardien) and _gardiens().gardien.actif, 400)
			_gardiens().reinitialiser()
	for liste: Array in _gardiens().barrieres.values():
		fermees += liste.filter(func(b): return b.fermee).size()
	_verifier(venus == 0, "%s : aucun monstre (%d île(s) sur %d en appellent un)" % [quoi, venus, iles.positions.size()])
	_verifier(fermees == 0, "%s : tous les ponts ouverts (%d fermé(s))" % [quoi, fermees])


## Se reposer après un vol refermait tout : plus maintenant.
func _apres_un_vol(quoi: String) -> void:
	var vol: Node = _joueur().get_node("VolPlane")
	await _poser_sur(2)
	vol.decoller({"hauteur_saut": 2.0})
	await _images(5)
	await _attendre(func(): return not vol.actif() and _joueur().is_on_floor(), 1200)
	await _images(10)
	await _plus_rien(quoi + ", après un vol")


func _nouvelle_manche() -> void:
	_joueur().global_position = Vector3(0.0, 1.0, 0.0)
	await _jusqu_au_combat("nouvelle manche 10")
	await _attendre(func(): return _gardiens() != null, 900)
	await _monstre_attendu("nouvelle manche 10", 0)
	# Arrêt en plein milieu : le monstre et tout ce qui était prévu partent.
	_dire("/vague stop")
	await _images(300)
	_verifier(get_nodes_in_group("ennemis").filter(func(e): return e.est_vivant() and "Gardiens" in str(e.get_path())).is_empty(),
		"/vague stop en plein combat : plus de monstre des îles")
	_verifier(_sorciers() == 0, "/vague stop en plein combat : plus de sorcier")


## Arrêt pendant que le sorcier appelle Cethiel : ce qui était prévu n'arrive pas.
func _arret_en_pleine_scene() -> void:
	_joueur().global_position = Vector3(0.0, 1.0, 0.0)
	_dire("/vague 10")
	await _attendre(func(): return _ev.est_la_manche())
	_ev.allure = 1.0
	_ev._mise.allure = 1.0
	await _poser_au_lac(_ev)
	_verifier(await _attendre(func(): return is_instance_valid(_ev._sorcier), 1500), "arrêt en pleine scène : le sorcier est là")
	_dire("/vague stop")
	await _images(60 * 40)
	_verifier(_sorciers() == 0, "arrêt en pleine scène : plus de sorcier")
	_verifier(not _ev._corps_du_boss().is_visible_in_tree(), "arrêt en pleine scène : Cethiel ne vient pas")


# Sans le témoin caché qui prépare les matières (prechauffage_evenement.gd).
func _sorciers() -> int:
	return root.find_children("*", "", true, false).filter(
		func(n): return n.get_script() == Sorcier and n.is_visible_in_tree()).size()

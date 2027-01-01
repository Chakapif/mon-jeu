extends "res://scripts/test_horloge_du_monde.gd"
## =============================================================================
## test_rouvrir_apres_chaque_quete.gd — Fermer après une quête, rouvrir, et pouvoir continuer
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_rouvrir_apres_chaque_quete.gd
## Après chaque quête : la partie s'écrit, le jeu se ferme, puis la rouvre. L'histoire n'a pas reculé
## (une scène coupée au milieu, ou une étape facultative, peut être passée), le héros peut bouger, et l'endroit où elle l'envoie s'atteint à pied, par la carte des chemins de la
## carte ; pour les îles, il monte l'escalier lui-même, aux touches.
## Fabriqué : les quêtes 1 à 12 et 15 à 18 sont passées par la commande de l'histoire ; les dragons des
## quêtes 13 et 14 viennent vraiment, et meurent par la fonction de /kill. La 17 suit la 16 sans
## sortir du combat final, où le jeu ne se ferme pas : rien à rouvrir entre les deux.
## Code 1 si échec.

const Histoire := preload("res://scripts/histoire/histoire.gd")
const EcranHistoire := preload("res://scripts/histoire/ecran_histoire.gd")
const Navigation := preload("res://scripts/navigation_ennemis.gd")
const LAC := Vector3(67.0, 1.5, -104.0)
const COUR := Vector3(80.0, 1.0, 0.0)
const PRES_M := 9.0          # le bout du chemin, à cette distance de l'endroit : on y est, ou on le voit
const NORD_Z := -200.0       # au-delà, le pays du Nord, posé quand on s'en approche
const PORTE_DU_NORD := Vector3(-75.0, 0.0, -196.0)
const PAR_COMMANDE := ["2", "3", "4", "5", "6", "7", "8", "9", "10", "10b", "11", "12", "13"]

var _faites := 0


func _lancer() -> void:
	DirAccess.remove_absolute(CHEMIN)
	_dragons_a_leur_heure = false
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)
	Catalogue.forcer_systeme("quete_refaite_a_la_mort", false)
	await _rouvrir()
	for numero: String in PAR_COMMANDE:
		Histoire.ici(current_scene)._commande({"numero": numero})
		await _secondes(1.0)
		await _fermer_et_continuer("avant la %s" % numero)
	await _les_dragons()
	for numero: String in ["16", "18"]:
		_finir_jusqu_a(numero)
		await _secondes(1.0)
		await _fermer_et_continuer("avant la %s" % numero)
	_verifier(_faites >= PAR_COMMANDE.size() + 4, "tout a été rouvert : %d fois" % _faites)
	print("\n%s" % ("TOUT EST BON" if _echecs == 0 else "%d ÉCHEC(S)" % _echecs))
	DirAccess.remove_absolute(CHEMIN)
	quit(1 if _echecs > 0 else 0)


func _d():
	return Histoire.ici(current_scene).deroulement


func _evenement() -> Node:
	return get_first_node_in_group("evenement_manche")


func _finir_jusqu_a(numero: String) -> void:
	for i in 40:
		if str(int(_d().quete_en_cours().get("numero", 0))) == numero:
			return
		_d().finir_etape(str(_d().etape_en_cours().get("id", "")))


# La 13 et la 14, avec leurs vrais dragons.
func _les_dragons() -> void:
	for i in 6:
		if _d().etape_en_cours().get("id", "") == "cethiel":
			break
		_d().finir_etape(str(_d().etape_en_cours().get("id", "")))
	_placer(LAC)
	Horloge.imposee = 1
	for i in 60:
		if _horloge.etat("dragons") != Horloge.ATTENTE:
			break
		await _secondes(0.5)
	Horloge.imposee = -1
	_avancer_jusqu_a(func() -> bool: return _horloge.etat("dragons") == Horloge.LA, 1000.0)
	_verifier(_horloge.etat("dragons") == Horloge.LA, "les dragons sont là, pour la 13")
	var evenement := _evenement()
	for i in 180:
		if int(evenement.memoire.etat.get("etape", 0)) >= 2 and not evenement._en_cours:
			break
		await _secondes(0.5)
	await _tuer(func() -> bool: return "boss" in evenement.memoire.etat.get("morts", []), "boss")
	await _attendre_la_quete(14)
	await _fermer_et_continuer("Cethiel morte, avant la 14")
	await _tuer(func() -> bool: return _evenement().memoire.etat.get("cycle_fini", false), "")
	await _attendre_la_quete(15)
	_finir_jusqu_a("15")
	await _fermer_et_continuer("Vorndrak mort, avant la 15")


func _tuer(fini: Callable, qui: String) -> void:
	for i in 40:
		if fini.call():
			break
		for dragon: Node in _evenement().dragons_du_combat():
			if qui == "" or dragon == _evenement()._corps_du_boss():
				_evenement().tuer_par_commande(dragon)
				break
		await _secondes(0.5)
	await _secondes(3.0)


func _attendre_la_quete(numero: int) -> void:
	for i in 60:
		if int(_d().quete_en_cours().get("numero", 0)) >= numero:
			break
		await _secondes(0.5)


func _fermer_et_continuer(quand: String) -> void:
	var cle: String = _d().cle_de_l_etape()
	var rang: int = _d().numero_etape()
	await _quitter()
	await _rouvrir()
	await _secondes(2.0)
	_faites += 1
	print("\n-- %s : %s --" % [quand, cle])
	_verifier(_d().cle_de_l_etape().get_slice("/", 0) == cle.get_slice("/", 0) and _jouees_entre(rang, _d().numero_etape()) in [0, 1],
		"rouverte, la même quête, sans reculer (%s)" % _d().cle_de_l_etape())
	var ici := _corps.global_position
	_verifier(await _il_bouge(), "le héros bouge, en %s" % ici.snappedf(0.1))
	_placer(ici)
	await _secondes(0.3)
	var but: Variant = EcranHistoire.ici(current_scene).ou_aller()
	if not but is Vector3:
		_verifier(not str(_d().etape_en_cours().get("ou", "")).is_empty() or not str(_d().etape_en_cours().get("journal", "")).is_empty(), "pas d'endroit, la consigne suffit")
		return
	var de := ici if ici.y > -5.0 and absf(ici.y) < 8.0 else COUR
	if but.z < NORD_Z:
		but = PORTE_DU_NORD
	var reste := await _au_bout_du_chemin(de, but)
	_verifier(reste <= PRES_M, "son endroit %s s'atteint à pied : le chemin finit à %.1f m" % [but.snappedf(1.0), reste])
	if cle.begins_with("14_") or cle.begins_with("16_"):
		var haut := await _monter_l_escalier()
		_verifier(haut > 10.0, "l'escalier des îles se monte à pied : %.1f m" % haut)


# Combien d'étapes de la quête, sans les retirées, du rang [param de] au rang [param a] ; -1 : il a reculé.
func _jouees_entre(de: int, a: int) -> int:
	return -1 if a < de else _d().quete_en_cours()["etapes"].slice(de, a).filter(func(e: Dictionary) -> bool: return not e.get("retiree", false)).size()


func _il_bouge() -> bool:
	var ici := _corps.global_position
	for k in 8:
		_corps.tourner(angle_difference(_corps.cap, k * TAU / 8.0))
		Input.action_press("avancer")
		await _secondes(0.6)
		Input.action_release("avancer")
		if _corps.global_position.distance_to(ici) > 1.5:
			return true
	return false


func _au_bout_du_chemin(de: Vector3, a: Vector3) -> float:
	var navigation := Navigation.pour(current_scene)
	for i in 60 * 60:
		if navigation.est_prete():
			break
		await physics_frame
		OS.delay_msec(2)  # calculée en tâche de fond : le temps vrai compte
	var route: PackedVector3Array = navigation.chemin_complet(de, a)
	if route.is_empty():
		return INF
	var bout := route[route.size() - 1]
	return Vector2(bout.x - a.x, bout.z - a.z).length()


func _monter_l_escalier() -> float:
	var iles: Node3D = get_first_node_in_group("iles_volantes")
	var bas: Vector3 = iles.to_global(iles.trajets[0][0])
	var haut: Vector3 = iles.to_global(iles.trajets[0][2])
	var vers := ((haut - bas) * Vector3(1, 0, 1)).normalized()
	_placer(Vector3(bas.x, 0.6, bas.z) - vers * 6.0)
	await _secondes(0.5)
	_corps.tourner(angle_difference(_corps.cap, atan2(vers.x, vers.z)))
	Input.action_press("avancer")
	await _secondes(5.0)
	Input.action_release("avancer")
	return _corps.global_position.y

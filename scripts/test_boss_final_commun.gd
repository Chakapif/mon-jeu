extends SceneTree
## Les classes communes du boss final : punitions, examen des dégâts, voix des
## esprits, fantôme et plateforme.
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_boss_final_commun.gd
## Code de sortie 1 si un test échoue.

const Etourdissement := preload("res://scripts/etourdissement.gd")
const Butin := preload("res://scripts/butin.gd")
const TOUS := ["air", "eau", "feu", "terre", "foudre"]

var _monde: Node3D
var _joueur: CharacterBody3D
var _combat: Node
var _personnage: Personnage
var _echecs := 0


## Une cible comme les autres : elle a un « personnage ».
class Cible extends Node3D:
	var personnage := Personnage.new("Cible", 1, 100000, 0)

	func _init() -> void:
		var maille := MeshInstance3D.new()
		maille.mesh = BoxMesh.new()
		add_child(maille)

	func est_vivant() -> bool:
		return personnage.est_vivant()


class FantomeEssai extends Fantome:
	var frappes := 0
	var annonces := 0

	func _annoncer(_j: Node3D) -> void:
		annonces += 1

	func _frapper(_j: Node3D) -> void:
		frappes += 1
		await get_tree().create_timer(0.5, true, true).timeout


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(ok: bool, texte: String) -> void:
	print("[OK] " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1


func _secondes(duree: float) -> void:
	for i in roundi(duree * 60.0):
		await physics_frame
	await process_frame


func _lancer() -> void:
	Catalogue.choisir_reglages("essai")
	root.get_node("Joueur").reinitialiser()
	_personnage = root.get_node("Joueur").personnage
	_monde = Node3D.new()
	root.add_child(_monde)
	current_scene = _monde
	var sol := StaticBody3D.new()
	var forme := CollisionShape3D.new()
	forme.shape = WorldBoundaryShape3D.new()
	sol.add_child(forme)
	_monde.add_child(sol)
	_joueur = load("res://scenes/player.tscn").instantiate()
	_monde.add_child(_joueur)
	_combat = _joueur.get_node("CombatJoueur")
	await _secondes(0.5)
	await _punitions()
	await _journal()
	await _voix()
	await _examen()
	await _fantome()
	await _plateforme()
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _soigner() -> void:
	_personnage.restaurer_tout()


func _punitions() -> void:
	print("\n-- Étourdi : une jauge, et un mot seulement hors du combat final --")
	Etourdissement.appliquer(_joueur, 1.0)
	var etat := _joueur.get_node("Etourdissement")
	_verifier(etat._calque.visible and etat._texte.visible and etat._texte.text.begins_with("Étourdi") and etat.se_voit(),
		"ailleurs : « %s »" % etat._texte.text)
	await _secondes(1.2)

	print("\n-- Les punitions --")
	var punitions := Punitions.pour(_monde)
	_verifier(Punitions.pour(_joueur) == punitions, "une seule instance pour tout le combat")
	punitions.acquis = ["air"]
	var recu := []
	punitions.commencee.connect(func(j, esprit, erreur, majeure): recu.append([j, esprit, erreur, majeure]))
	var finies := [0]
	punitions.terminee.connect(func(_j): finies[0] += 1)
	var vie := _personnage.obtenir_pv_max()

	_verifier(punitions.appliquer(_joueur, "air", "chute") and recu == [[_joueur, "air", "chute", false]],
		"esprit acquis : punition mineure")
	_verifier(vie - _personnage.obtenir_pv() == ceili(vie * 0.15), "15 %% de la vie (%d sur %d)" % [
		vie - _personnage.obtenir_pv(), vie])
	_verifier(not Etourdissement.est_etourdi(_joueur), "une mineure se rattrape : on peut bouger")
	_verifier(not punitions.appliquer(_joueur, "feu", "brule") and vie - _personnage.obtenir_pv() == ceili(vie * 0.15),
		"jamais deux punitions à la fois")
	await _secondes(2.1)
	_verifier(finies[0] == 1 and not punitions.en_cours(_joueur) and punitions.protege(_joueur), "finie après 2 s, puis protégé")
	_verifier(not punitions.appliquer(_joueur, "feu", "brule"), "protégé : pas de seconde punition")
	await _secondes(2.5)
	_soigner()
	_verifier(not punitions.protege(_joueur) and punitions.appliquer(_joueur, "feu", "brule") and recu[-1][3],
		"2,5 s plus tard, une erreur coûte de nouveau ; esprit pas acquis : majeure")
	_verifier(vie - _personnage.obtenir_pv() == ceili(vie * 0.25) and Etourdissement.est_etourdi(_joueur),
		"25 % de la vie, et on ne peut plus agir")
	_verifier(etat._calque.visible and not etat._texte.visible and etat._jauge.value > 0.9 and etat.se_voit(),
		"rien d'écrit : il titube, et la jauge dit le temps qui reste")
	await _secondes(4.8)
	_verifier(punitions.en_cours(_joueur) and Etourdissement.est_etourdi(_joueur), "encore puni à 4,8 s")
	await _secondes(0.4)
	_verifier(finies[0] == 2 and not Etourdissement.est_etourdi(_joueur), "libre après 5 s")
	punitions.tout_lever()

	punitions.regler("air", "touche", {"etourdi_s": 2.0})
	_soigner()
	_combat.lancer_case(1)
	await _secondes(0.1)
	_verifier(_combat.bouclier_leve() and punitions.appliquer(_joueur, "air", "touche") and Etourdissement.est_etourdi(_joueur)
		and vie - _personnage.obtenir_pv() == ceili(vie * 0.15),
		"une erreur réglée à part étourdit, même bouclier levé, au même prix")
	punitions.tout_lever()
	_verifier(finies[0] == 3 and not punitions.en_cours(_joueur) and not punitions.protege(_joueur), "tout_lever() libère aussitôt")
	await _secondes(2.2)
	_personnage._pv_d_equipement = 500  # comme des bijoux de vie
	_soigner()
	punitions.appliquer(_joueur, "air", "chute")
	_verifier(vie + 500 - _personnage.obtenir_pv() == ceili(vie * 0.15), "un bijou de vie n'alourdit pas la punition")
	punitions.tout_lever()
	_personnage._pv_d_equipement = 0
	_soigner()
	_verifier(not punitions.appliquer(_joueur, "vent", "chute"), "un esprit inconnu est refusé (erreur attendue au-dessus)")

	print("\n-- Trop peu de vie : l'esprit ne sauve pas --")
	# Sans la scène de la mort, qui rechargerait la carte.
	var retour := _joueur.get_node("RetourAuSpawn")
	_personnage.pv_change.disconnect(retour._sur_pv_change)
	for cas in [["air", 0.15, "mineure"], ["feu", 0.25, "majeure"]]:
		var prix := ceili(vie * cas[1])
		for reste in [prix + 1, prix, prix - 1]:
			punitions.tout_lever()
			_soigner()
			_personnage.definir_pv(reste)
			var avant := recu.size()
			_verifier(punitions.appliquer(_joueur, cas[0], "essai"), "%s à %d PV, prix %d" % [cas[2], reste, prix])
			_verifier(_personnage.obtenir_pv() == maxi(reste - prix, 0) and _personnage.est_vivant() == (reste > prix),
				"-> %s" % ("il reste 1 PV, on vit" if reste > prix else "on meurt"))
			_verifier(recu.size() == avant + (1 if reste > prix else 0) and punitions.en_cours(_joueur) == (reste > prix),
				"-> %s" % ("punition commencée" if reste > prix else "rien d'autre ne commence"))
	punitions.tout_lever()
	_soigner()
	_personnage.pv_change.connect(retour._sur_pv_change)
	punitions.free()


## Comme Debug quand le journal de combat (#325) sera là.
class DebugEssai extends "res://scripts/debug.gd":
	var annonces := []
	var notes := []

	func annoncer_attaque(qui, nom: String) -> void:
		annonces.append([qui, nom])

	func noter(categorie: String, message: String) -> void:
		notes.append("[%s] %s" % [categorie, message])


func _journal() -> void:
	print("\n-- Le nom des attaques au journal --")
	var vrai := root.get_node("Debug")
	Punitions.annoncer(_monde, "essai")  # sans erreur, même si Debug ne sait pas encore
	print("  annoncer_attaque() dans le Debug du jeu : ", vrai.has_method("annoncer_attaque"))
	root.remove_child(vrai)
	var essai := DebugEssai.new()
	essai.name = "Debug"
	root.add_child(essai)
	var punitions := Punitions.pour(_monde)
	_soigner()
	punitions.appliquer(_joueur, "air", "chute")
	punitions.appliquer(_joueur, "air", "chute")
	_verifier(essai.annonces == [["boss_final", "air/chute"]], "une punition laisse son nom, une seule fois ; refusée, rien")
	_verifier(essai.notes.slice(0, 2) == ["[boss final] voix prévue : air/chute_1",
			"[boss final] punition majeure air/chute, vie %d" % _personnage.obtenir_pv()]
			and essai.notes.size() == 3 and essai.notes[2].begins_with("[boss final] chute en "),
		"au journal de partie, la phrase prévue, la punition et d'où il est tombé : %s" % [essai.notes])
	punitions.tout_lever()
	punitions.appliquer(_joueur, "eau", "fantome", _monde)
	Punitions.annoncer("griffon", "serres")
	essai.notes.clear()
	punitions.voix.taire()  # la chute d'avant a sa voix : elle parle encore
	punitions.voix.dire("feu", "sans_voix", 9)  # une erreur qui n'a pas de fichier
	_verifier(essai.notes == ["[boss final] voix prévue : feu/sans_voix_3"] and not punitions.voix.parle(),
		"une phrase sans punition ni fichier : son nom au journal, en silence")
	_verifier(essai.annonces.slice(1) == [[_monde, "eau/fantome"], ["griffon", "serres"]], "avec celui qui frappe, et pour un coup direct")
	punitions.free()
	_soigner()
	root.remove_child(essai)
	essai.free()
	root.add_child(vrai)
	await _secondes(5.2)  # la fin de l'étourdissement


func _voix() -> void:
	print("\n-- La voix des esprits --")
	var voix := VoixEsprits.new()
	_monde.add_child(voix)
	voix.acquis = ["air"]
	var dites := []
	voix.phrase_dite.connect(func(esprit, erreur, indice): dites.append("%s %s %d" % [esprit, erreur, indice]))
	voix.dire("air", "sans_voix", 1)  # une erreur qui n'a pas de fichier
	_verifier(dites.is_empty() and not voix.parle(), "sans fichier : silence, sans erreur")
	var gardes := []
	for phrase in ["air/essai_1", "air/essai_2", "air/essai_3", "feu/essai_1"]:
		var son := AudioStreamWAV.new()
		son.mix_rate = 8000
		var octets := PackedByteArray()
		octets.resize(8000 * 2)
		son.data = octets
		son.take_over_path("res://assets/voix/boss_final/%s.ogg" % phrase)
		gardes.append(son)
	var bus := AudioServer.get_bus_index("Musique")
	var avant := AudioServer.get_bus_effect_count(bus)
	voix.dire("air", "essai", 1)
	_verifier(dites == ["air essai 1"] and voix.parle() and AudioServer.get_bus_effect_count(bus) == avant + 1,
		"premier indice, le reste du son baisse")
	voix.dire("air", "essai", 2)
	_verifier(dites.size() == 1, "une seule voix à la fois")
	voix.dire("feu", "essai", 3)
	_verifier(dites == ["air essai 1", "feu essai 3"] and voix.parle(), "la majeure coupe la mineure (indice manquant : le précédent)")
	voix.dire("air", "essai", 1)
	voix.dire("feu", "essai", 1)
	_verifier(dites.size() == 2, "rien ne coupe une majeure")
	voix.taire()
	_verifier(not voix.parle() and AudioServer.get_bus_effect_count(bus) == avant, "le son du jeu revient")
	voix.dire("air", "essai", 7)
	_verifier(dites[-1] == "air essai 3", "trois erreurs et plus : le troisième indice")
	voix.taire()
	voix.dire("air", "essai", 8)
	_verifier(dites[-1] == "air essai 2", "jamais deux fois de suite la même phrase : l'indice d'avant")
	voix.taire()
	var trou := AudioStreamWAV.new()
	trou.mix_rate = 8000
	var silence := PackedByteArray()
	silence.resize(8000 * 4)
	trou.data = silence
	trou.take_over_path("res://assets/voix/boss_final/terre/trou_1.ogg")
	gardes.append(trou)
	voix.dire("terre", "trou", 1)
	_verifier(voix.sous_titre() == "Esprit de la terre — Un trou. Profond.", "ce qu'il dit s'écrit sous l'image : « %s »" % voix.sous_titre())
	paused = true
	_verifier(voix._lecteur.stream_paused and voix.sous_titre() == "", "en pause : la voix attend, plus rien d'écrit")
	paused = false
	_verifier(not voix._lecteur.stream_paused and voix.sous_titre() != "", "la pause finie, elle reprend")
	voix._sur_pv(0, 100)  # ce que le personnage lui envoie à sa mort
	_verifier(not voix.parle() and voix.sous_titre() == "" and AudioServer.get_bus_effect_count(bus) == avant,
		"le joueur meurt : elle se tait, le son du jeu revient")
	voix.free()
	_verifier(AudioServer.get_bus_effect_count(bus) == avant, "supprimée en pleine phrase, elle rend aussi le son")


func _examen() -> void:
	print("\n-- L'examen des dégâts --")
	for niveau in [1, 30]:
		_personnage.perdre_les_niveaux()
		_personnage.gagner_niveaux(niveau - 1)
		print("       niveau %d : joueur parfait %.0f en 8 s, seuil %.0f ; %.0f en 60 s" % [niveau,
			ExamenDegats.degats_parfaits(_personnage, 8.0), ExamenDegats.seuil_pour(_monde, 8.0),
			ExamenDegats.degats_parfaits(_personnage, 60.0)])
	_personnage.perdre_les_niveaux()
	var parfait := ExamenDegats.degats_parfaits(_personnage, 8.0)
	_verifier(is_equal_approx(ExamenDegats.seuil_pour(_monde, 8.0), 0.8 * parfait) and parfait > 0.0, "seuil : 80 % du joueur parfait")
	var sorcier := ExamenDegats.degats_parfaits(_personnage, 8.0, ReglagesBossFinal.SORCIER)
	_verifier(ReglagesBossFinal.rarete("miniboss") == "rare" and ReglagesBossFinal.rarete("sorcier") == "epique" and sorcier > parfait,
		"équipement rare contre un miniboss (%.0f), épique contre le Sorcier (%.0f)" % [parfait, sorcier])
	var tient := ExamenDegats.vie_pour(_monde, 60.0)
	var vie_sorcier := ExamenDegats.vie_pour(_monde, 60.0, ReglagesBossFinal.SORCIER)
	var part := tient / ExamenDegats.degats_parfaits(_personnage, 60.0)
	_verifier(vie_sorcier > tient and part > 0.2 and part < 0.9,
		"vie pour 60 s : miniboss %d, Sorcier %d ; un joueur moyen fait %.2f d'un parfait" % [tient, vie_sorcier, part])
	ReglagesBossFinal._lus[ReglagesBossFinal.REGLE_DEGATS] = {"miniboss": "legendaire"}
	_verifier(ReglagesBossFinal.rarete("miniboss") == "legendaire" and ReglagesBossFinal.rarete("sorcier") == "epique"
		and ExamenDegats.vie_pour(_monde, 60.0) > vie_sorcier, "la référence commune à tout le jeu passe avant, dès qu'elle existe")
	ReglagesBossFinal.recharger()
	_personnage.equipement.equiper_objet("arme", Butin.cle("epee", "legendaire"))
	_verifier(ExamenDegats.degats_parfaits(_personnage, 8.0) == parfait and ExamenDegats.vie_pour(_monde, 60.0) == tient,
		"l'arme portée ne change ni le seuil ni la vie : mieux équipé, c'est plus court")
	_personnage.gagner_niveaux(9)
	_verifier(ExamenDegats.degats_parfaits(_personnage, 8.0) > parfait * 1.5, "le niveau, si")
	_personnage.perdre_les_niveaux()

	var cible := Cible.new()
	_monde.add_child(cible)
	var maille: MeshInstance3D = cible.get_child(0)
	var examen := ExamenDegats.new()
	_monde.add_child(examen)
	var resultats := []
	var seuils := [0]
	examen.fini.connect(func(reussi): resultats.append(reussi))
	examen.seuil_atteint.connect(func(): seuils[0] += 1)
	examen.ouvrir(cible, 1.0)
	cible.personnage.modifier_pv(-roundi(examen.seuil * 0.5))
	_verifier(absf(examen.avance() - 0.5) < 0.01 and maille.material_overlay is ShaderMaterial
		and absf(maille.material_overlay.get_shader_parameter("avance") - 0.5) < 0.01, "à mi-seuil, des fissures à moitié")
	cible.personnage.modifier_pv(500)
	_verifier(absf(examen.avance() - 0.5) < 0.01, "un soin de la cible n'enlève rien")
	var vie: int = cible.personnage.obtenir_pv()
	await _secondes(1.1)
	_verifier(resultats == [false] and cible.personnage.obtenir_pv() == vie and maille.material_overlay == null,
		"raté : les dégâts restent faits, les fissures s'effacent")
	examen.ouvrir(cible, 1.0)
	cible.personnage.modifier_pv(-ceili(examen.seuil) - 1)
	_verifier(seuils[0] == 1 and resultats.size() == 1, "seuil passé : signalé, l'examen continue")
	await _secondes(1.1)
	_verifier(resultats == [false, true], "réussi à la fin du temps")
	examen.ouvrir(cible, 5.0)
	cible.personnage.definir_pv(0)
	await _secondes(0.1)
	_verifier(resultats == [false, true, true], "une cible qui meurt : réussi aussitôt")
	cible.personnage.definir_pv(1000)
	examen.ouvrir(cible, 0.5)
	examen.annuler()
	await _secondes(0.7)
	_verifier(resultats.size() == 3, "annulé : aucun résultat")
	examen.free()
	cible.free()


func _fantome() -> void:
	print("\n-- Le fantôme --")
	var fantome := FantomeEssai.new()
	_monde.add_child(fantome)
	var finies := [0]
	fantome.finie.connect(func(): finies[0] += 1)
	fantome.attaquer(_joueur)
	fantome.attaquer(_joueur)
	_verifier(fantome.annonces == 1 and fantome.visible and fantome.en_attaque(), "un cri, une annonce, une attaque à la fois")
	await _secondes(2.3)
	_verifier(fantome.frappes == 0, "rien avant 2,5 s")
	await _secondes(0.4)
	_verifier(fantome.frappes == 1 and finies[0] == 0, "l'attaque part à 2,5 s")
	await _secondes(0.6)
	_verifier(finies[0] == 1 and not fantome.visible and not fantome.en_attaque(), "puis il disparaît")
	fantome.attaquer(_joueur)
	fantome.arreter()
	await _secondes(3.3)
	_verifier(fantome.frappes == 1 and finies[0] == 1 and not fantome.visible, "arrêté pendant son cri : rien ne part")
	fantome.free()


func _plateforme() -> void:
	print("\n-- La plateforme --")
	var plateforme := PlateformeElement.new()
	plateforme.element = "eau"
	var arrivee := Marker3D.new()
	arrivee.name = "Arrivee"
	arrivee.position = Vector3(3, 2, 1)
	plateforme.add_child(arrivee)
	_monde.add_child(plateforme)
	plateforme.demarrer([_joueur], ["air"])
	_verifier(plateforme.en_cours and plateforme.punitions.acquis == ["air"] and plateforme.arrivee().origin == Vector3(3, 2, 1),
		"essayée seule : ses punitions connaissent les esprits acquis")
	plateforme.renvoyer()
	_verifier(not plateforme.en_cours, "renvoyer() arrête tout")
	plateforme.free()
	_verifier(ReglagesBossFinal.ELEMENTS == TOUS, "cinq éléments, dans l'ordre des passages")

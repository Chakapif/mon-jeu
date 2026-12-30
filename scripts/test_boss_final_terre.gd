extends SceneTree
## La plateforme de la terre : le Ver géant, joué par le vrai héros.
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_boss_final_terre.gd
## Une partie seulement : ajouter « -- modele », « vue », « sol », « dos », « ventre », « coeur », « fantome »,
## « passif », « combat » ou « branchement ». Code de sortie 1 si un test échoue.
## Coupé en quatre morceaux qui se jouent chacun seul, en même temps, sous cinq minutes ; ensemble, les mêmes
## 698 vérifications que le test entier (805 s d'affilée le 30/12) :
##   test_boss_final_terre.gd            modele, vue, sol, ventre, fantome, passif, combat, branchement (180 s)
##   test_boss_final_terre_dos.gd        dos (245 s)
##   test_boss_final_terre_coeur.gd      coeur (109 s)
##   test_boss_final_terre_maladroit.gd  maladroit (268 s)
## « -- tout » : toutes les parties d'affilée, comme avant.
const MORCEAU := ["modele", "vue", "sol", "ventre", "fantome", "passif", "combat", "branchement"]

const SCENE := "res://scenes/boss_final/terre/plateforme.tscn"
const FANTOME := "res://scenes/boss_final/terre/fantome.tscn"
const PhaseSol := preload("res://scripts/boss_final/terre/phase_sol.gd")
const Butin := preload("res://scripts/butin.gd")
const ButinJoueur := preload("res://scripts/butin_joueur.gd")
const RegleDegats := preload("res://scripts/regle_degats.gd")
const Pilote := preload("res://scripts/boss_final/terre/pilote_ver.gd")
const NoeudRacines := preload("res://scripts/boss_final/terre/noeud_racines.gd")
const CombatFinal := preload("res://scripts/boss_final/ossature/combat_final.gd")
const Etourdissement := preload("res://scripts/etourdissement.gd")
const IMAGE := 1.0 / 60.0
const LIEU := Vector3(0.0, 600.0, 0.0)
const ACQUIS := ["air", "eau", "feu"]
const Formes := preload("res://scripts/boss_final/terre/formes_ver.gd")
const Annonces := preload("res://scripts/boss_final/terre/annonces_ver.gd")
const SigneEtourdi := preload("res://scripts/signe_etourdi.gd")
const E := PhaseSol.Etape

var _monde: Node3D
var _joueur: CharacterBody3D
var _accroche := 0.0  # celle du héros avant le combat (déplacements fins)
var _masque := 0      # ses couches avant le combat
var _combat: Node
var _plateforme: Node3D
var _pilote: RefCounted     # qui sait bien jouer (pilote_ver.gd)
var _base := 1              # la graine de l'essai en cours, et ses images depuis
var _image := 0
var _arme := "epee"         # ce que le héros du prochain essai a en main
var _niveau := 1
# Vrai : il porte ce que porte celui pour qui le Ver est réglé, seize pièces rares. Faux : son
# arme seule, pour que sa vie soit celle de son niveau et les parts perdues, exactes.
var _complet := false
var _punitions: Array = []  # "esprit.erreur" dans l'ordre
var _instants: Array = []   # quand chacune a commencé
var _conseils: Array = []
var _coups: Array = []      # coups sans punition reçus, par leur nom
var _coup_a := 0.0          # quand le dernier est tombé
var _temps := 0.0
var _echecs := 0
var _journal := false
var _notes: Array = []      # ce qui s'écrit au journal de partie (--debug)


# Le journal de partie, le temps du test.
class JournalEssai extends Node:
	var notes: Array = []

	func info(categorie: String, message: String) -> void:
		notes.append("[%s] %s" % [categorie, message])


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	Catalogue.choisir_reglages("essai")
	_base = _graine()
	seed(_base)
	_ecouter_le_journal()
	var choix := Array(OS.get_cmdline_user_args())
	var parties := {"modele": _tester_le_modele, "vue": _tester_la_vue, "sol": _tester_le_sol, "dos": _tester_le_dos, "ventre": _tester_le_ventre, "coeur": _tester_la_salle,
		"fantome": _tester_le_fantome, "passif": _tester_sans_rien_faire, "combat": _tester_le_combat,
		"maladroit": _tester_un_combat_maladroit,
		"branchement": _tester_le_branchement}
	if not "tout" in choix and not parties.keys().any(func(nom: String) -> bool: return nom in choix):
		choix.append_array(_morceau())  # rien de demandé : les parties de ce morceau-ci
	var tout := "tout" in choix
	for nom: String in parties:
		if tout or nom in choix:
			print("=== ", nom, " ===")
			await parties[nom].call()
	_lacher()
	_monde.free()
	await _images(5)
	print("Terminé : %d échec(s)" % _echecs)
	quit(1 if _echecs > 0 else 0)


## Les parties jouées quand rien n'est demandé ; chaque autre morceau (test_boss_final_terre_*.gd) donne les siennes.
func _morceau() -> Array:
	return MORCEAU


func _ecouter_le_journal() -> void:
	var journal := JournalEssai.new()
	root.add_child(journal)
	root.get_node("Debug")._modules["log"] = journal
	_notes = journal.notes


# Vrai si une ligne du journal contient ce texte.
func _note(texte: String) -> bool:
	return _notes.any(func(ligne: String) -> bool: return texte in ligne)


# Le sable tombe au hasard : « graine=3 » rejoue un autre tirage.
func _graine() -> int:
	for mot in OS.get_cmdline_user_args():
		if mot.begins_with("graine="):
			return int(mot.trim_prefix("graine="))
	return 1


func _verifier(ok: bool, texte: String) -> void:
	print("[OK] " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1


# --- Outils ------------------------------------------------------------------------

func _monter(rang := 0, avec_plateforme := true) -> void:
	_lacher()
	if _monde != null:
		_monde.free()
	var modele = root.get_node("Joueur")
	modele.reinitialiser()
	modele.personnage.gagner_niveaux(_niveau - 1)
	var rarete := ReglagesBossFinal.rarete(ReglagesBossFinal.MINIBOSS)
	var pieces := RegleDegats.objets_de_reference(rarete, _niveau, _arme) if _complet \
		else {"arme": Butin.cle(_arme, rarete, _niveau)}
	for place: String in pieces:
		modele.personnage.equipement.equiper_objet(place, pieces[place])
		_verifier(modele.personnage.equipement.obtenir(place) == pieces[place], "il porte %s" % pieces[place])
	modele.personnage.restaurer_tout()
	_monde = Node3D.new()
	root.add_child(_monde)
	_joueur = load("res://scenes/player.tscn").instantiate()
	_monde.add_child(_joueur)
	_accroche = _joueur.floor_snap_length
	_masque = _joueur.collision_mask
	_combat = _joueur.get_node("CombatJoueur")
	# La vraie fouille du jeu : à chaque image, elle lit tous les ennemis morts.
	var fouille := ButinJoueur.new()
	fouille._joueur = _joueur
	_monde.add_child(fouille)
	_joueur.vitesse = 10.0
	_pilote = null
	_punitions = []
	_instants = []
	_conseils = []
	_coups = []
	if not avec_plateforme:
		return
	_plateforme = load(SCENE).instantiate()
	_plateforme.position = LIEU
	_monde.add_child(_plateforme)
	_joueur.global_position = _plateforme.arrivee().origin
	_joueur.reset_physics_interpolation()
	await _images(3)
	_plateforme.demarrer([_joueur], ACQUIS)
	_noter(_plateforme.punitions)
	_plateforme.conseil_donne.connect(func(erreur: String) -> void: _conseils.append(erreur))
	_plateforme.blesse.connect(func(_j, nom: String) -> void:
		_coups.append(nom)
		_coup_a = _temps)
	# Le dos a ses propres tirages.
	_plateforme._phases[1].rodeo.tirage.seed = _base
	_plateforme._phases[1].petits_vers.tirage.seed = _base
	_pilote = Pilote.new(_joueur, _plateforme)
	if rang > 0:
		_plateforme.phase.arreter()
		_plateforme._phases[0].montrer_l_ile(false)
		_plateforme._commencer_la_phase(rang)


func _noter(punitions: Punitions) -> void:
	punitions.commencee.connect(func(_j, esprit: String, erreur: String, majeure: bool) -> void:
		_punitions.append(esprit + "." + erreur)
		_instants.append(_temps)
		if _journal:
			print("    %.1f s : %s.%s%s, %s" % [_temps, esprit, erreur, " (majeure)" if majeure else "", _ou_est_il()]))


# Ce qui vient de lui coûter de la vie, et où il en est.
func _pourquoi() -> String:
	var cause: String = "?"
	if not _coups.is_empty() and _temps - _coup_a < 0.1:
		cause = _coups.back()
	elif not _punitions.is_empty() and _temps - _instants.back() < 0.1:
		cause = _punitions.back()
	return cause + (", " + _ou_est_il() if _plateforme.rang == 1 else "")


# Pour comprendre une faute du pilote.
func _ou_est_il() -> String:
	if _plateforme == null or not is_instance_valid(_plateforme) or _plateforme.rang != 1:
		return ""
	var dos: Node3D = _plateforme.phase
	return "à %.1f m de la queue, %.1f du milieu, à %.1f m/s, le dos penche de %.2f, ruade « %s », %.2f s avant qu'elle tombe, %.2f m au-dessus du dos%s%s%s" % [
		dos.distance_de(_joueur.global_position), dos.travers_de(_joueur.global_position), _joueur.velocity.length(),
		dos.rodeo.penche, dos.rodeo.ruade, dos.rodeo.reste(),
		dos.hauteur_au_dessus(_joueur), "" if _joueur.is_on_floor() else ", en l'air",
		", saut appuyé" if Input.is_action_pressed("sauter") else "", ", étourdi" if Etourdissement.est_etourdi(_joueur) else ""]


# Le tirage commun repart d'une graine à chaque image : un effet chargé un peu plus tôt ou plus
# tard ne change plus l'essai, qui se rejoue à l'identique.
func _images(n: int) -> void:
	for i in n:
		_temps += IMAGE
		_image += 1
		seed(_base * 100000 + _image)
		await physics_frame
		if _pilote != null:
			_pilote.passer(IMAGE)


## Attend que [param condition] soit vraie, au plus [param limite] secondes.
## [param agir] est appelée à chaque image.
func _attendre(condition: Callable, limite: float, agir := Callable()) -> bool:
	var fin := _temps + limite
	while _temps < fin:
		if condition.call():
			return true
		if agir.is_valid():
			agir.call()
		await _images(1)
	return condition.call()


func _vie() -> float:
	return float(_combat.stats.pv_courants) / _combat.stats.pv_max


func _soigner() -> void:
	root.get_node("Joueur").personnage.restaurer_tout()


## Plus de punition ni de protection, et la vie pleine.
func _repartir_propre() -> void:
	await _attendre(func() -> bool: return not _plateforme.punitions.en_cours(_joueur) \
		and not _plateforme.punitions.protege(_joueur) and not _plateforme.porte(_joueur), 12.0, _sans_faute)
	_soigner()
	_combat._recharges.clear()
	_punitions.clear()
	_instants.clear()


func _lacher() -> void:
	Pilote.tout_relacher()


# Tourner en rond, sans s'éloigner : ce que demande le grondement.
func _pietiner() -> void:
	_joueur.cap += 0.12
	Input.action_press("avancer")


# --- Sous nos pieds ---------------------------------------------------------------------

func _sol() -> Node3D:
	return _plateforme.phase


## Mène au début de l'étape voulue sans faute : on court quand il gronde, on se fige
## après. Au début seulement : une étape déjà entamée finirait au milieu de l'essai.
func _jusqu_a(etape: int, attaque := "") -> bool:
	return await _attendre(func() -> bool:
		return _sol().etape == etape and _sol()._temps < 0.1 and (attaque == "" or _sol()._attaque == attaque), 40.0,
		_sans_faute)


## Le début d'un tour [param attaque], ou de son écoute : île neuve, héros ni puni ni
## protégé. En chemin, le pilote prend parfois le sable ou le vent : on attend alors le tour
## d'après. Encore puni, le jeu lui épargnerait la faute que l'essai attend.
func _tour_propre(attaque: String, etape := E.GRONDE) -> void:
	for essai in 12:
		await _repartir_propre()
		await _jusqu_a(E.GRONDE, attaque)
		if etape != E.GRONDE:
			await _jusqu_a(etape)
		if _punitions.is_empty():
			break
		if essai == 11:
			_verifier(false, "un tour sans punition en douze essais (%s)" % [_punitions])
	_reboucher_tout()


# Obéir au Ver : courir quand il gronde, se figer quand il écoute, fuir le rond.
func _sans_faute() -> void:
	if _plateforme.rang != 0:
		_lacher()
		return
	match _sol().etape:
		E.GRONDE:
			if _sol()._attaque == "queue" and _sol()._temps > 1.6:
				_combat.lancer("blocage")
			_courir_sans_risque()
		E.TRAQUE:
			_pilote.courir_vers(LIEU if _joueur.global_position.distance_to(LIEU) > 8.0 else LIEU + Vector3.BACK * 14.0)
			if _sol()._fige:
				_combat._recharges.clear()
				_combat.lancer("dash")
		_:
			_lacher()


# Au milieu de l'île, loin des colonnes, des trous et du sable.
func _courir_sans_risque() -> void:
	if _joueur.global_position.distance_to(LIEU) > 6.0:
		_pilote.courir_en_evitant(LIEU)
	else:
		_pilote.courir_en_evitant(_joueur.global_position + _joueur.devant().rotated(Vector3.UP, 0.12) * 3.0)


# Une île neuve : les trous des essais d'avant ne comptent pas.
func _reboucher_tout() -> void:
	for ancien in _sol().trous.duplicate():
		_sol()._reboucher(ancien)


## Les modèles de « terre.json » prennent la taille des formes simples ; le dos où
## l'on court reste une forme simple.
func _tester_le_modele() -> void:
	await _monter(0, false)
	var fiche: Dictionary = ReglagesBossFinal.lire("terre")["ver"]
	for nom in ["modele_tete", "modele_anneau"]:
		_verifier(ResourceLoader.exists(str(fiche[nom])), "%s : %s" % [nom, fiche[nom]])
	var anneau := _boite(Formes.anneau(2.0, 3.0))
	_verifier(absf(anneau.size.z - 3.0) < 0.6 and anneau.size.x > 3.6 and anneau.size.x < 5.2,
		"un anneau de 2 m de rayon et 3 m de long (%v)" % anneau.size)
	_verifier(absf(anneau.get_center().z) < 0.3, "centré sur son milieu")
	var tete := _boite(Formes.tete(2.0))
	_verifier(tete.size.x > 3.6 and tete.size.x < 6.0, "une tête de 2 m de rayon (%v)" % tete.size)
	_verifier(tete.end.z > -tete.position.z, "la gueule vers +Z")
	# Le dos où l'on court : la même peau, et jamais plus de 20 cm au-dessus de l'obstacle.
	var dos: Node3D = Formes.anneau(2.0, 3.0, true)
	var habit := dos.get_child(0) as MeshInstance3D
	var ecart := 0.0
	for place: Vector3 in habit.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
		if place.y > 1.0:
			ecart = maxf(ecart, place.y - Formes.dos_a(place.x, 2.0))
	_verifier(ecart < 0.2, "sur son dos, les pieds touchent la peau (%.2f m au plus)" % ecart)
	_verifier(habit.material_override == Formes.Chairs.matiere("ecailles"), "avec la peau du modèle")
	dos.free()
	_tester_la_peau()
	# Chaque tronçon est tourné d'un nombre entier de côtés : le dos garde ses facettes.
	await _monter(1)
	var tours := []
	for anneau_vu: Dictionary in _plateforme.phase.anneaux:
		for vu: Node3D in anneau_vu["habit"].get_children():
			var haut: Vector3 = vu.basis.inverse() * Vector3.UP
			tours.append(atan2(haut.x, haut.y) / (TAU / Formes.COTES))
	_verifier(tours.size() == 90 and tours.all(func(t: float) -> bool: return absf(t - roundf(t)) < 0.01),
		"%d tronçons, tous le côté plat en haut" % tours.size())


# Sur la peau, tout ce qui prévient se voit : la braise et l'or du bord, et les racines,
# assez pour rester lisibles (1,3 sur la peau d'origine : trop peu).
func _tester_la_peau() -> void:
	var peau := _clarte(Formes.Chairs.matiere("ecailles"))
	var clartes := {"racines": [_clarte(Formes.Chairs.matiere("ecorce")), 1.8]}
	for geste in ["esquiver", "parer"]:
		clartes[geste] = [Annonces.EffetZone.couleur_du_geste(geste, "vif").srgb_to_linear().get_luminance(), 1.5]
	for quoi: String in clartes:
		var vue := _contraste(clartes[quoi][0], peau)
		_verifier(vue >= clartes[quoi][1], "« %s » se voit sur la peau (%.2f, au moins %.2f)" % [quoi, vue, clartes[quoi][1]])


# La clarté moyenne d'une matière : son image, fois sa teinte.
func _clarte(matiere: StandardMaterial3D) -> float:
	var image := matiere.albedo_texture.get_image()
	if image.is_compressed():
		image.decompress()
	var somme := 0.0
	for x in range(0, image.get_width(), 8):
		for y in range(0, image.get_height(), 8):
			somme += image.get_pixel(x, y).srgb_to_linear().get_luminance()
	somme /= ceilf(image.get_width() / 8.0) * ceilf(image.get_height() / 8.0)
	return somme * matiere.albedo_color.srgb_to_linear().get_luminance()


func _contraste(a: float, b: float) -> float:
	return (maxf(a, b) + 0.05) / (minf(a, b) + 0.05)


# L'encombrement de [param piece], qui est libérée.
func _boite(piece: Node3D) -> AABB:
	_monde.add_child(piece)
	var boite := AABB()
	var premiere := true
	for maille: MeshInstance3D in piece.find_children("*", "MeshInstance3D", true, false):
		var ici := maille.global_transform * maille.get_aabb()
		boite = ici if premiere else boite.merge(ici)
		premiere = false
	piece.free()
	return boite


## On voit toujours le héros : rien n'arrête la caméra sur l'île, et ce qui passe devant
## lui s'efface.
func _tester_la_vue() -> void:
	await _monter()
	var bras: SpringArm3D = _joueur.get_node("CameraPivot/PitchPivot/SpringArm3D")
	var pres := [0, 0]  # images à moins de 3 m du héros, images en tout
	var touches := {}
	await _attendre(func() -> bool: return _plateforme.rang != 0, 45.0, func() -> void:
		_pilote.jouer(IMAGE)
		pres[1] += 1
		if bras.get_hit_length() < 3.0:
			pres[0] += 1
			for nom in _devant_la_camera(bras):
				touches[nom] = touches.get(nom, 0) + 1)
	_lacher()
	_verifier(pres[0] == 0, "sous nos pieds : la caméra se colle au héros %d images sur %d %s" % [pres[0], pres[1], touches])

	await _monter()
	await _images(10)
	var decor := [_sol().colonnes[0]["noeud"]]
	decor.append_array(_sol().get_children().filter(func(n: Node) -> bool:
		return (n.find_children("*", "Node3D", true, false) + [n]).any(func(m: Node) -> bool:
			return PhaseSol.BORD.any(func(b: Array) -> bool: return b[0] == m.scene_file_path))))
	_verifier(decor.size() > PhaseSol.GROUPES, "%d objets sur l'île : une colonne, le bord" % decor.size())
	_verifier(decor.all(_s_efface), "de près, ils s'effacent devant la caméra")
	_verifier([_sol().corps, _sol().sillon._bosse, _sol()._queue].all(_s_efface.bind(true)), "le Ver, sa bosse et sa queue aussi, mais il en reste une trace")
	_verifier(not _s_efface(_sol()._ile), "pas le sol")
	# Couché entre la caméra et le héros, il s'efface d'un seul tenant : dedans, on ne verrait
	# que ses anneaux. Sur le côté, il reste entier.
	var corps: Node3D = _sol().corps
	_sol().set_physics_process(false)
	var ici: Vector3 = _joueur.global_position
	var derriere: Vector3 = ((root.get_camera_3d().global_position - ici) * Vector3(1, 0, 1)).normalized()
	var cote := derriere.cross(Vector3.UP)
	corps.se_coucher(ici - derriere * 7.0, ici, 5.0)
	await _images(60)
	var dedans: float = corps._efface
	corps.se_coucher(ici - derriere * 5.0 + cote * 5.0, ici - derriere * 5.0 - cote * 20.0, 5.0)
	await _images(90)
	_verifier(dedans == 1.0 and corps._efface == 0.0, "le Ver devant la caméra s'efface en entier (%.1f), puis revient (%.1f)" % [dedans, corps._efface])
	var decousus := range(corps.ANNEAUX).filter(func(i: int) -> bool:
		var os: Vector3 = corps._fourreau.to_global(corps._fourreau.get_bone_global_pose(i).origin)
		return os.distance_to(corps._anneaux[i].global_position) > 0.05)
	_verifier(decousus.is_empty(), "sous chaque anneau, la peau qui bouche les trous (%s)" % [decousus])
	# À le toucher, la tête devant le héros : elle ne coupe rien, il ne s'efface pas.
	corps.se_coucher(ici - derriere * (corps._rayon + 0.6), ici - derriere * 20.0, 5.0)
	await _images(60)
	_verifier(corps._efface == 0.0, "au contact, il reste entier (%.1f)" % corps._efface)
	corps.cacher()

	var ventre := await _sur_la_pente(30.0, 0.0)
	var chutes: Node3D = ventre.chutes
	chutes._lancer("les_deux")
	await _images(5)
	_verifier(_s_efface(chutes.pierres[0]["boule"], true) and _s_efface(chutes.gouttes[0]["goutte"], true),
		"dans son ventre : la pierre et la goutte aussi, il en reste une trace")
	_verifier(not _s_efface(chutes.pierres[0]["marque"]), "l'annonce au sol reste entière")


# Ce que touche le bras de la caméra.
func _devant_la_camera(bras: SpringArm3D) -> Array:
	var requete := PhysicsShapeQueryParameters3D.new()
	requete.shape = bras.shape
	requete.transform.origin = bras.global_position + bras.global_basis.z * (bras.get_hit_length() + 0.1)
	requete.collision_mask = bras.collision_mask
	requete.exclude = [_joueur.get_rid()]
	return bras.get_world_3d().direct_space_state.intersect_shape(requete).map(func(r) -> String:
		var forme = r["collider"].find_children("*", "CollisionShape3D", true, false)
		return "%s %s" % [r["collider"].get_parent().name, forme[0].shape.get_class() if not forme.is_empty() else ""])


# Toutes ses matières s'effacent jusqu'au héros, au bout du bras de la caméra. D'un
# danger, il reste toujours quelque chose.
func _s_efface(objet: Node3D, danger := false) -> bool:
	var bras: SpringArm3D = _joueur.get_node("CameraPivot/PitchPivot/SpringArm3D")
	var mailles := objet.find_children("*", "MeshInstance3D", true, false)
	if objet is MeshInstance3D:
		mailles.append(objet)
	return not mailles.is_empty() and mailles.all(func(m: MeshInstance3D) -> bool:
		if m.get_active_material(0) is ShaderMaterial:
			var habit: ShaderMaterial = m.get_active_material(0)
			var trace = habit.get_shader_parameter("distance_fade_reste")
			return trace != null and (float(trace) >= 0.25) == danger \
				and absf(float(habit.get_shader_parameter("distance_fade_max_distance")) - (bras.get_hit_length() - 0.3)) < 0.1
		var matiere := m.get_active_material(0) as BaseMaterial3D
		var reste := matiere.next_pass as BaseMaterial3D
		return matiere.distance_fade_mode == BaseMaterial3D.DISTANCE_FADE_PIXEL_DITHER \
			and (reste != null and reste.albedo_color.a >= 0.25 and reste.distance_fade_mode == BaseMaterial3D.DISTANCE_FADE_DISABLED) == danger \
			and absf(matiere.distance_fade_max_distance - (bras.get_hit_length() - 0.3)) < 0.1)


func _tester_le_sol() -> void:
	await _monter()
	var entendus := []
	var jaillis := []
	_sol().bruit_entendu.connect(func(_j) -> void: entendus.append(_temps))
	_sol().jailli.connect(func(p) -> void: jaillis.append(p))

	# Le silence respecté, puis un sort incanté pendant l'écoute.
	await _jusqu_a(E.ECOUTE)
	_lacher()
	_verifier(_plateforme.ver.touchable, "il écoute : sa tête sort, on peut le frapper")
	var vie_avant: int = _plateforme.ver.personnage.obtenir_pv()
	var incante := [false]
	var suite := await _attendre(func() -> bool: return _sol().etape != E.ECOUTE, 4.0, func() -> void:
		if not incante[0]:
			incante[0] = _combat.lancer("foudre"))
	_verifier(suite and _sol().etape == E.GRONDE and entendus.is_empty(), "sans un pas, il n'entend rien et repart")
	_verifier(incante[0], "un sort a été incanté pendant l'écoute sans faire de bruit")
	await _images(5)
	_verifier(_plateforme.ver.personnage.obtenir_pv() <= vie_avant, "les coups pendant l'écoute comptent (%d -> %d)" \
		% [vie_avant, _plateforme.ver.personnage.obtenir_pv()])
	_verifier(_punitions.is_empty(), "aucune punition jusqu'ici (%s)" % [_punitions])

	await _tester_la_ligne(entendus, jaillis)

	# Entendu, puis pris par un trou ou par le sable pendant que la ligne arrive : il a
	# déjà payé, un seul bruit ne coûte jamais deux punitions.
	for faute: String in ["terre.trou", "eau.sable"]:
		await _au_milieu(entendus, jaillis)
		_abattre_les_colonnes()  # sans elles, la ligne va au bout
		await _attendre(func() -> bool: return _sol().etape == E.TRAQUE, 3.0, _pietiner)
		_lacher()
		var depart := _temps
		var ici: Vector3 = _sol()._au_sol(_joueur.global_position)
		if faute == "terre.trou":
			_sol()._creuser(ici)
		else:
			_sol()._cracher(ici)
			for i in _sol().flaques.size():  # la première tombe sur lui, les autres disparaissent
				_sol().flaques[i]["reste"] = float(_sol().reglages["sable_reste_s"]) if i == 0 else 0.0
		await _attendre(func() -> bool: return not jaillis.is_empty(), 12.0)
		await _images(60)
		_relever_les_colonnes()
		_verifier(jaillis.size() == 1 and _punitions == [faute],
			"%s pendant la traque : il sort, mais ne punit pas une deuxième fois (%s, à %s s de l'alerte)" % [faute, _punitions,
			_instants.map(func(t: float) -> String: return "%.1f" % (t - depart))])

	# Rester sur place pendant le grondement.
	await _tour_propre("rien")
	_lacher()
	await _attendre(func() -> bool: return not _punitions.is_empty(), 2.4)
	_verifier(_punitions == ["feu.racines"], "immobile pendant le grondement : les racines (%s)" % [_punitions])

	# Le sable.
	await _tour_propre("sable")
	await _attendre(func() -> bool: return not _punitions.is_empty(), 5.0, func() -> void:
		var flaque: Dictionary = _sol().flaques[0] if not _sol().flaques.is_empty() else {}
		if flaque.is_empty():
			return
		var autour: Vector3 = _joueur.global_position - flaque["centre"]
		if autour.length() > 1.5:
			_pilote.courir_vers(flaque["centre"])
		else:
			_pietiner())
	_verifier(_punitions == ["eau.sable"], "dans le sable : l'Esprit de l'eau (%s)" % [_punitions])
	_verifier(_plateforme.gestes.etourdi(_joueur), "englué : 2 s étourdi")

	# La queue, parée puis non.
	await _tour_propre("queue")
	await _attendre(func() -> bool: return _sol().etape == E.ECOUTE, 4.0, func() -> void:
		_courir_sans_risque()
		if _sol()._temps > 1.6:
			_combat.lancer("blocage"))
	_verifier(_punitions.is_empty(), "la queue, bouclier levé : rien")
	_lacher()
	await _tour_propre("queue")
	await _attendre(func() -> bool: return _sol().etape == E.ECOUTE, 4.0, _courir_sans_risque)
	_verifier(_punitions == ["air.queue"], "la queue, sans parer (%s)" % [_punitions])

	# Tomber dans un trou.
	await _tour_propre("rien")
	_sol()._creuser(_sol()._au_sol(LIEU + Vector3(0.0, 0.0, -6.0)))
	var trou: Dictionary = _sol().trous[-1]
	await _attendre(func() -> bool: return not _punitions.is_empty(), 5.0, func() -> void:
		_pilote.courir_vers(trou["centre"]))
	_lacher()
	_verifier(_punitions == ["terre.trou"], "tombé dans un trou : l'Esprit de la terre (%s)" % [_punitions])
	_verifier(absf(1.0 - _vie() - 0.25) < 0.02, "majeure : 25 %% de vie (%d %%)" % roundi((1.0 - _vie()) * 100.0))
	await _images(100)
	_verifier(absf(_joueur.global_position.y - LIEU.y) < 0.2 and _joueur.is_on_floor(),
		"une colonne l'a remonté (%.2f m)" % (_joueur.global_position.y - LIEU.y))
	_verifier(_sol().trous.is_empty(), "et le trou est rebouché")
	await _attendre(func() -> bool: return not _plateforme.punitions.en_cours(_joueur), 6.0)
	_verifier(_punitions.size() == 1, "une seule punition pour une chute (%s)" % [_punitions])

	# Le piège de la colonne : racines, puis examen.
	await _repartir_propre()
	var assommes := []
	_sol().assomme.connect(func(n: int) -> void: assommes.append(n))
	await _attendre(func() -> bool: return _sol().etape == E.ASSOMME, 40.0, _pilote.jouer_le_sol)
	_verifier(assommes == [3], "il fonce dans la colonne et s'assomme (%s)" % [assommes])
	_verifier(SigneEtourdi.de(_sol().corps) != null, "étourdi : du sable tombe de sa gueule")
	_verifier(get_nodes_in_group("ennemis").size() == 4, "trois nœuds de racines autour de lui")
	await _attendre(func() -> bool: return _sol().etape != E.ASSOMME, 12.0, _pilote.jouer_le_sol)
	_verifier(_sol()._manche == 1, "les racines brûlées avec n'importe quelle attaque")
	_verifier(SigneEtourdi.de(_sol().corps) == null, "il se reprend : plus rien ne tombe")
	await _attendre(func() -> bool: return _sol().etape == E.EXAMEN, 90.0, _pilote.jouer_le_sol)
	_verifier(assommes == (_sol().reglages["noeuds"] as Array).map(func(n: float) -> int: return int(n)) + [0] and _plateforme.examen.ouvert(),
		"assommé encore, jusqu'à ne plus avoir de racines : l'examen des dégâts (%s)" % [assommes])
	# Raté, puis réussi.
	_lacher()
	_conseils.clear()
	await _attendre(func() -> bool: return _sol().etape != E.EXAMEN, 9.0)
	_verifier(_sol().etape == E.GRONDE and _plateforme.rang == 0, "examen raté : il repart, rien n'est rendu")
	_verifier(_conseils == ["examen"], "l'Esprit de la terre explique, sans punir (%s)" % [_conseils])
	await _attendre(func() -> bool: return _plateforme.examen.ouvert(), 60.0, _pilote.jouer_le_sol)
	_plateforme.ver.subir_degats(100000)
	await _attendre(func() -> bool: return _plateforme.rang == 1, 3.0)
	_verifier(_plateforme.rang == 1, "examen réussi : il nous emporte sur son dos")
	_verifier(_plateforme.ver.personnage.obtenir_pv() == _plateforme.vie_par_phase * 2, "un tiers de sa vie est parti")

	# Tout est rendu en partant.
	_plateforme.arreter()
	_verifier(_joueur.collision_mask == _masque and is_equal_approx(_joueur.floor_snap_length, _accroche) \
		and _joueur.is_physics_processing(), "arreter() : le héros est rendu comme il est venu")


# Il a entendu : une ligne de sable part de lui, et on la guide.
func _tester_la_ligne(entendus: Array, jaillis: Array) -> void:
	var fiche: Dictionary = _sol().reglages["ligne"]
	var sillon: Node3D = _sol().sillon

	# Elle part de l'endroit où il s'enfonce et suit celui qui court, sans tourner trop vite.
	await _au_milieu(entendus, jaillis)
	var ou: Vector3 = _plateforme.ver.global_position
	_verifier(await _attendre(func() -> bool: return not entendus.is_empty(), 3.0, _pietiner), "bouger pendant l'écoute : il entend")
	_verifier(_sol().etape == E.TRAQUE and sillon.tete.distance_to(ou) < 0.5, "la ligne part de l'endroit où il s'enfonce")
	_verifier(_sol()._rond == null, "aucun rond ne suit le héros")
	var suivi := {"cap": sillon.cap, "vire": 0.0, "total": 0.0, "rapide": 0.0, "tete": sillon.tete, "chemin": 0.0}
	await _attendre(func() -> bool: return _sol()._fige or _sol()._temps > 2.8, 5.0, func() -> void:
		_tourner_autour_du_milieu()
		var pas: float = absf(angle_difference(suivi["cap"], sillon.cap))
		suivi["vire"] = maxf(suivi["vire"], rad_to_deg(pas) / IMAGE)
		suivi["total"] += rad_to_deg(pas)
		suivi["rapide"] = maxf(suivi["rapide"], sillon.allure)
		suivi["cap"] = sillon.cap
		suivi["chemin"] += sillon.tete.distance_to(suivi["tete"])
		suivi["tete"] = sillon.tete)
	_verifier(suivi["total"] > 25.0, "elle suit celui qui court : elle a tourné de %.0f°" % suivi["total"])
	_verifier(suivi["vire"] <= float(fiche["virage_deg_s"]) + 0.5, "mais jamais plus vite que %.0f° par seconde" % suivi["vire"])
	_verifier(suivi["rapide"] < 10.0, "elle avance moins vite que nous (%.1f m/s)" % suivi["rapide"])
	# Plus il part près de nous, plus elle nous rejoint vite : la trace se juge sur le chemin fait.
	var attendus: float = suivi["chemin"] / sillon.PAS_M
	_verifier(sillon._trace.size() >= 5 and sillon._trace.size() > attendus * 0.7,
		"sa trace reste derrière elle (%d points pour %.0f m)" % [sillon._trace.size(), suivi["chemin"]])
	# Il s'arrête : tout droit.
	_lacher()
	await _images(12)
	var garde: float = sillon.cap
	await _images(20)
	_verifier(_sol()._fige or absf(angle_difference(garde, sillon.cap)) < 0.001, "sans bruit, elle va tout droit")

	# Au large, sans piège, elle finit par nous rattraper ; au dash, on lui échappe.
	await _au_milieu(entendus, jaillis)
	_abattre_les_colonnes()
	await _attendre(func() -> bool: return not entendus.is_empty(), 3.0, _pietiner)
	var debut := _temps
	var suite := []
	var rattrape := await _attendre(func() -> bool: return _sol()._fige, 9.0, func() -> void:
		_tourner_autour_du_milieu(20.0)
		if Engine.get_physics_frames() % 30 == 0:
			suite.append("%.1f s héros %.0f/%.0f à %.0f m/s, ligne %.0f/%.0f à %.0f m/s, étape %d" % [_temps - debut,
				_joueur.global_position.x - LIEU.x, _joueur.global_position.z - LIEU.z, _joueur.velocity.length(),
				sillon.tete.x - LIEU.x, sillon.tete.z - LIEU.z, sillon.allure, _sol().etape]))
	_verifier(rattrape, "à courir au large, elle nous rattrape en %.1f s" % (_temps - debut))
	if not rattrape:
		print("    " + "\n    ".join(suite))
	var la: Vector3 = _sol()._point
	_verifier(_sol()._rond != null and _sol().a_plat(la, _joueur.global_position) < 0.5, "tout près, le sable se creuse")
	debut = _temps
	_combat._recharges.clear()
	_combat.lancer("dash")
	await _attendre(func() -> bool: return not jaillis.is_empty(), 3.0, func() -> void:
		if _sol().a_plat(la, _joueur.global_position) < 7.0:
			_pilote.courir_vers(_joueur.global_position + _joueur.devant()))
	_verifier(absf(_temps - debut - 0.6) < 0.05 and _sol()._point == la, "il jaillit là, 0,6 s après, sans nous suivre (%.2f s)" % (_temps - debut))
	_verifier(not "air.jaillissement" in _punitions, "au dash, on lui échappe")
	_verifier(_sol().trous.size() == 1, "sa sortie laisse un trou")
	_relever_les_colonnes()

	# Bouger, puis rester dessus.
	await _au_milieu(entendus, jaillis)
	var haut := [0.0]
	await _attendre(func() -> bool: return not jaillis.is_empty(), 12.0, func() -> void:
		if _sol().etape == E.ECOUTE:
			_pietiner()
		else:
			_lacher())
	var pv := _vie()
	await _attendre(func() -> bool: return haut[0] > 1.0 and _joueur.is_on_floor(), 4.0, func() -> void:
		haut[0] = maxf(haut[0], _joueur.global_position.y - LIEU.y)
		if haut[0] > 3.0:
			_pilote.courir_vers(_sol()._point + Vector3(8.0, 0.0, 0.0)))
	_verifier(_punitions == ["air.jaillissement"], "resté dessus : le vent (%s)" % [_punitions])
	_verifier(absf(1.0 - pv - 0.15) < 0.02, "mineure : 15 %% de vie (%d %%)" % roundi((1.0 - pv) * 100.0))
	_verifier(haut[0] > 6.0, "il est lancé en l'air (%.1f m)" % haut[0])
	_verifier(not _sol()._tombes.has(_joueur) and _joueur.global_position.y > LIEU.y - 0.5,
		"il a choisi où retomber, à côté du trou")

	# Le même, qui ne fait rien en l'air : jamais dans le trou d'où il vient.
	await _au_milieu(entendus, jaillis)
	await _attendre(func() -> bool: return not jaillis.is_empty(), 12.0, func() -> void:
		if _sol().etape == E.ECOUTE:
			_pietiner()
		else:
			_lacher())
	_lacher()
	await _images(30)
	await _attendre(func() -> bool: return _joueur.is_on_floor(), 4.0)
	await _images(20)
	_verifier(_punitions == ["air.jaillissement"] and absf(_joueur.global_position.y - LIEU.y) < 0.2,
		"projeté sans rien faire : le trou est rebouché sous lui (%s, %.2f m)" % [_punitions, _joueur.global_position.y - LIEU.y])

	# Un écart, puis plus un bruit : elle passe à côté et ressort au bord, pour rien.
	await _au_milieu(entendus, jaillis)
	await _attendre(func() -> bool: return not entendus.is_empty(), 3.0, _pietiner)
	_lacher()
	_plateforme.poser(_joueur, sillon.tete + Vector3(cos(sillon.cap), 0.0, -sin(sillon.cap)) * 8.0)
	await _attendre(func() -> bool: return not jaillis.is_empty(), 12.0)
	_verifier(_punitions.is_empty() and _sol().a_plat(_sol()._point, LIEU) > 20.0 or _sol().etape == E.ASSOMME,
		"silencieux, à côté : elle le manque (%s, à %.0f m du milieu)" % [_punitions, _sol().a_plat(_sol()._point, LIEU)])


# Un tour sans attaque, le Ver à l'écoute et le héros au milieu, sans trou.
func _au_milieu(entendus: Array, jaillis: Array) -> void:
	await _tour_propre("rien", E.ECOUTE)
	_lacher()
	var loin: Vector3 = LIEU - _plateforme.ver.global_position
	loin.y = 0.0
	_plateforme.poser(_joueur, LIEU + (loin.normalized() if loin.length() > 0.1 else Vector3.RIGHT) * 4.0)
	_punitions.clear()
	entendus.clear()
	jaillis.clear()


# Vraiment par terre : seulement marquées tombées, elles arrêteraient encore le héros.
func _abattre_les_colonnes() -> void:
	for colonne in _sol().colonnes:
		if colonne["noeud"] != null:
			colonne["noeud"].queue_free()
		colonne["noeud"] = null
		colonne["debout"] = false


func _relever_les_colonnes() -> void:
	for colonne in _sol().colonnes:
		if not colonne["debout"]:
			_sol()._dresser(colonne)


# En rond autour du milieu ; à 7 m, on reste à l'intérieur des colonnes.
func _tourner_autour_du_milieu(rayon := 7.0) -> void:
	var ici := _joueur.global_position - LIEU
	ici.y = 0.0
	_pilote.courir_vers(LIEU + ici.normalized().rotated(Vector3.UP, 0.4) * rayon)


# --- Sur son dos ------------------------------------------------------------------------------

func _tester_le_dos() -> void:
	for vitesse: float in [10.0, 12.0]:
		await _monter(1)
		_joueur.vitesse = vitesse
		_journal = true
		var dos: Node3D = _plateforme.phase
		dos.rodeo.tirage.seed = roundi(vitesse)
		var prets := [99]
		var tombees := []  # [ruade, quand elle tombe, quand elle s'annonçait]
		var annonces := []
		dos.rodeo.annoncee.connect(func(_r: String) -> void: annonces.append(_temps))
		dos.rodeo.tombee.connect(func(r: String) -> void: tombees.append([r, _temps, annonces.back()]))
		var arrive := await _attendre(func() -> bool: return dos.a_la_tete, 90.0, func() -> void:
			_pilote.jouer_le_dos()
			_compter_les_anneaux(dos, prets))
		_journal = false
		_verifier(arrive, "à %d m/s, la tête est atteinte (%.1f s de course)" % [vitesse, dos.horloge])
		_verifier(_pilote.attente == 0.0 and prets[0] >= 1,
			"il n'attend jamais un anneau (%.1f s ; toujours au moins %d prêts devant lui)" % [_pilote.attente, prets[0]])
		_verifier(_punitions.is_empty() and _coups.size() <= 3, "sans une seule faute (%s, %d morsures)" % [_punitions, _coups.size()])
		_lire_le_rythme(dos, tombees)
		_lacher()
		await _images(2)
		_verifier(dos.rodeo.ruade == "", "à la tête, plus de ruade")
		_verifier(dos.petits_vers.vivants().all(func(v: Node3D) -> bool: return not v.touchable), "les petits vers sont rentrés dans sa peau")
		# Debout sur le cou pendant 3 s de houle : il ne glisse ni ne traverse.
		await _attendre(func() -> bool: return _joueur.is_on_floor(), 2.0)
		await _images(30)
		var avant: Vector3 = dos.anneaux[-1]["corps"].to_local(_joueur.global_position)
		var au_sol := 0
		var chemin := []
		for i in 180:
			await _images(1)
			au_sol += 1 if _joueur.is_on_floor() else 0
			if i % 30 == 0:
				var la: Vector3 = dos.anneaux[-1]["corps"].to_local(_joueur.global_position)
				chemin.append("%.2f/%.2f/%.2f" % [la.x, la.y, la.z])
		var apres: Vector3 = dos.anneaux[-1]["corps"].to_local(_joueur.global_position)
		_verifier(avant.distance_to(apres) < 0.15 and au_sol > 170,
			"à la tête il s'est calmé : immobile, on ne glisse pas (%.2f m en 3 s, au sol %d %%)" % [avant.distance_to(apres), au_sol * 100 / 180])
		if avant.distance_to(apres) >= 0.15:
			print("    travers/hauteur/long, toutes les demi-secondes : %s, vitesse %s, %s" % [chemin, _joueur.velocity, _plateforme.occupe(_joueur)])
		_verifier(absf(_joueur.knight.rotation.z) < 0.01, "et le héros se tient droit")

	# Ne rien faire : on glisse, une colonne remonte, et on a le temps de repartir.
	await _monter(1)
	var dos: Node3D = _plateforme.phase
	await _attendre(func() -> bool: return not _punitions.is_empty(), 12.0)
	_verifier(_punitions == ["terre.dos"], "resté sur place : tombé (%s)" % [_punitions])
	await _attendre(func() -> bool: return not _plateforme.occupe(_joueur), 8.0)
	_verifier(dos.enfoncement(dos.rang_de(_joueur.global_position)) < 0.05 and _joueur.is_on_floor(), "reposé sur un anneau sorti")
	var pose := _temps
	_soigner()
	await _attendre(func() -> bool: return _joueur.global_position.y < LIEU.y + 1.0, 12.0)
	_verifier(_temps - pose >= 1.0, "avec %.1f s avant de tomber encore, s'il ne fait toujours rien" % (_temps - pose))

	# Les racines.
	await _repartir_propre()
	await _monter(1)
	var rue_entre: Array = _plateforme.phase.reglages["rodeo"]["anneaux"]
	_plateforme.phase.reglages["rodeo"]["anneaux"] = [98, 99]
	_pilote.frapper = false
	await _attendre(func() -> bool: return not _punitions.is_empty(), 12.0, _pilote.jouer_le_dos)
	_verifier(_punitions == ["feu.racines"], "sans frapper : les racines agrippent (%s)" % [_punitions])
	await _images(70)
	_verifier(_joueur.global_position.y > LIEU.y + 3.0, "et il n'est pas tombé pour autant")
	_plateforme.phase.reglages["rodeo"]["anneaux"] = rue_entre
	_lacher()

	# L'examen raté : renvoyé en arrière.
	await _monter(1)
	dos = _plateforme.phase
	await _attendre(func() -> bool: return dos.a_la_tete, 90.0, _pilote.jouer_le_dos)
	_lacher()
	await _attendre(func() -> bool: return not dos.a_la_tete, 9.0)
	_verifier(_plateforme.rang == 1 and dos._premier == dos.anneaux.size() - 5, "examen raté : renvoyé quatre anneaux en arrière")
	_verifier(await _attendre(func() -> bool: return dos.a_la_tete, 30.0, _pilote.jouer_le_dos), "et la tête se rejoint de nouveau")
	_plateforme.ver.subir_degats(100000)
	await _attendre(func() -> bool: return _plateforme.rang == 2, 3.0)
	_verifier(_plateforme.rang == 2, "examen réussi : il nous avale")
	for ruade: String in ["penche", "cabre", "fouette"]:
		await _tester_une_ruade(ruade)
	await _tester_le_retour()
	await _tester_les_petits_vers()
	await _tester_cent_ruades()
	await _tester_un_maladroit()


## Le dos, à partir de cet anneau.
func _monter_au_dos(rang: int) -> Node3D:
	await _monter(1)
	var dos: Node3D = _plateforme.phase
	dos._repartir_de(rang)
	dos._porter_les_heros()
	await _attendre(func() -> bool: return dos._entree <= 0.0 and not _plateforme.porte(_joueur), 5.0)
	return dos


func _compter_les_anneaux(dos: Node3D, prets: Array) -> void:
	if dos._entree > 0.0 or dos.a_la_tete:
		return
	var rang: int = dos.rang_de(_joueur.global_position)
	var devant := 0
	while rang + devant + 1 < dos.anneaux.size() and dos.enfoncement(rang + devant + 1) < 0.05:
		devant += 1
	if rang + devant + 1 < dos.anneaux.size():
		prets[0] = mini(prets[0], devant)


# De plus en plus vite, jamais deux fois la même, et toujours un dash prêt.
func _lire_le_rythme(dos: Node3D, tombees: Array) -> void:
	var noms := tombees.map(func(t: Array) -> String: return t[0])
	_verifier(noms.slice(0, 3) == ["penche", "cabre", "fouette"] and noms.size() >= dos.horloge / 3.0,
		"%d ruades, une toutes les %.1f s : %s" % [noms.size(), dos.horloge / noms.size(), noms])
	_verifier(range(1, noms.size()).all(func(i: int) -> bool: return noms[i] != noms[i - 1]), "jamais deux fois la même de suite")
	var prevenu := tombees.map(func(t: Array) -> float: return t[1] - t[2])
	var penchees := range(tombees.size()).filter(func(i: int) -> bool: return noms[i] == "penche").map(func(i: int) -> float: return prevenu[i])
	_verifier(penchees.min() >= 2.45, "quand il penche, %.2f s au moins pour courir de l'autre côté (%d fois)" % [penchees.min(), penchees.size()])
	_verifier(prevenu[1] > 1.0 and prevenu.min() >= 0.75 and prevenu.min() < 0.9,
		"toujours annoncées : %.2f s avant au début, %.2f s au plus court" % [prevenu[1], prevenu.min()])
	# Dans une série, la suivante s'annonce avant qu'il se soit remis de la précédente.
	var foulees := range(1, tombees.size()).filter(func(i: int) -> bool: return tombees[i][2] - tombees[i - 1][1] < 0.35).size()
	_verifier(foulees >= 4, "%d ruades dans la foulée de la précédente" % foulees)
	var fouets := tombees.filter(func(t: Array) -> bool: return t[0] == "fouette").map(func(t: Array) -> float: return t[1])
	var recharge: float = Catalogue.capacite_selon_arme("dash", "epee")["delai_recharge"]
	var serre := INF
	for i in range(1, fouets.size()):
		serre = minf(serre, fouets[i] - fouets[i - 1])
	_verifier(serre > recharge + 0.4, "%d coups de queue, le dash est toujours revenu (%.1f s entre deux, il en faut %.1f)" % [fouets.size(), serre, recharge])


## Une seule ruade, de chaque côté : le bon geste tient, les autres non.
func _tester_une_ruade(ruade: String) -> void:
	for geste: String in ["rien", "penche", "cabre", "fouette"]:
		for cote: float in [-1.0, 1.0]:
			var dos: Node3D = await _monter_au_dos(16)
			for anneau in dos.anneaux:  # seule la ruade compte ici
				dos._vider(anneau)
			var racines: Array = dos.reglages["racines"]
			dos.reglages["racines"] = []
			dos.reglages["pas_s"] = 60.0
			dos.reglages["immobile_s"] = 60.0
			dos.reglages["petits_vers"]["au_moins"] = 0
			_combat._recharges.clear()
			var rodeo: Node3D = dos.rodeo
			rodeo._annoncer(ruade)
			rodeo.cote = cote
			var jetes := []
			dos.ejecte.connect(func(_j: Node3D, r: String) -> void: jetes.append(r))
			var fait := [false]
			await _attendre(func() -> bool: return rodeo.ruade == "", 5.0, func() -> void:
				_pilote.passer(IMAGE)
				var ici: float = dos.distance_de(_joueur.global_position)
				var monte: bool = geste == "penche" and rodeo.depuis() > 0.4
				_pilote.courir_vers(dos.place_a(ici + (2.0 if monte else 4.0), rodeo.cote * _pilote.COTE_HAUT_M if monte else 0.0))
				if geste == "cabre" and rodeo.reste() < _pilote.SAUT_AVANT_S:
					_pilote.sauter()
				elif geste == "fouette" and not fait[0] and rodeo.reste() < _pilote.DASH_AVANT_S:
					fait[0] = _combat.lancer("dash"))
			_lacher()
			await _images(50)  # tomber prend un moment
			var tient := geste == ruade
			_verifier(_punitions.is_empty() == tient and jetes.is_empty() == (tient or ruade == "penche"),
				"il %s, côté %d, %s : %s" % [ruade, cote, {"rien": "courir tout droit", "penche": "courir du côté haut",
				"cabre": "sauter", "fouette": "dasher"}[geste], "il tient" if _punitions.is_empty() else "éjecté"])
			if not tient:
				_verifier(is_equal_approx(_vie(), 0.75) and _punitions == ["terre.dos"], "un quart de sa vie (%s, %.2f)" % [_punitions, _vie()])
			dos.reglages["racines"] = racines
			dos.reglages["pas_s"] = 2.5
			dos.reglages["immobile_s"] = 0.8
			dos.reglages["petits_vers"]["au_moins"] = 2


## Éjecté : on revient là où l'on était, les racines arrachées le restent, et la ruade
## d'après laisse le temps de se reprendre.
func _tester_le_retour() -> void:
	var dos: Node3D = await _monter_au_dos(8)
	dos.reglages["pas_s"] = 60.0  # sinon la queue, qui s'enfonce, le repousse vers l'avant
	dos.rodeo._repit = 60.0
	var brulees := func() -> int: return dos.anneaux[9]["noeuds"].filter(func(n: Dictionary) -> bool:
		return is_instance_valid(n["noeud"]) and n["noeud"].est_vivant()).size()
	await _attendre(func() -> bool: return dos.distance_de(_joueur.global_position) > 9.8 * 12.0, 8.0, func() -> void:
		_pilote.passer(IMAGE)
		_pilote.jouer_le_dos())
	_verifier(brulees.call() == 0 and _punitions.is_empty(), "racines arrachées en passant")
	_lacher()
	var la: float = dos.distance_de(_joueur.global_position)
	var parti := _temps
	var plus_haut := [0.0]
	dos.rodeo._annoncer("fouette")
	await _attendre(func() -> bool: return not _punitions.is_empty(), 4.0)
	la = dos.distance_de(_joueur.global_position)
	parti = _temps
	await _attendre(func() -> bool: return not _plateforme.occupe(_joueur) and not dos._vols.has(_joueur), 9.0, func() -> void:
		plus_haut[0] = maxf(plus_haut[0], absf(dos.ecart_de(_joueur.global_position))))
	var ici: float = dos.distance_de(_joueur.global_position)
	_verifier(plus_haut[0] > 6.0, "il est jeté par-dessus bord (à %.1f m du milieu)" % plus_haut[0])
	_verifier(absf(_temps - parti - 5.0) < 0.3, "%.1f s perdues" % (_temps - parti))
	_verifier(absf(ici - la) < 1.0 and _joueur.is_on_floor(), "remonté là où il était (à %.1f m)" % absf(ici - la))
	_verifier(brulees.call() == 0, "les racines arrachées le restent")
	var libre := _temps
	await _attendre(func() -> bool: return dos.rodeo.ruade != "", 6.0, _pilote.jouer_le_dos)
	_verifier(_temps - libre >= 1.4, "%.1f s de répit avant qu'il rue encore" % (_temps - libre))
	await _attendre(func() -> bool: return _punitions.size() > 1 or dos.rodeo.historique.size() > 2, 9.0, _pilote.jouer_le_dos)
	_verifier(_punitions.size() == 1, "et il a le temps de répondre (%s)" % [_punitions])
	dos.reglages["pas_s"] = 2.5
	_lacher()


## Seul avec deux petits vers à ses trousses, sans ruade.
func _avec_des_petits_vers() -> Node3D:
	var dos: Node3D = await _monter_au_dos(16)
	dos.reglages["pas_s"] = 60.0
	dos.reglages["immobile_s"] = 60.0
	dos.rodeo._repit = 60.0
	dos.petits_vers.sortir(dos.distance_de(_joueur.global_position) + 6.0)
	await _images(30)
	return dos


func _tester_les_petits_vers() -> void:
	# Un coup suffit, et il en ressort.
	var dos: Node3D = await _avec_des_petits_vers()
	var ver: Node3D = dos.petits_vers.vivants()[0]
	var recus := []
	ver.blesse.connect(func(degats: int) -> void: recus.append(degats))
	await _attendre(func() -> bool: return not ver.est_vivant(), 6.0, func() -> void:
		_pilote.passer(IMAGE)
		_pilote.approcher_et_attaquer(ver))
	_verifier(recus.size() == 1, "un petit ver meurt en un coup (%s)" % [recus])
	_lacher()
	# Laissés vivants, ils viennent, se dressent, mordent et étourdissent.
	dos = await _avec_des_petits_vers()
	var dresses := []
	var etourdi := [0.0, 0]  # secondes étourdi, combien de fois
	var instants := []
	var l_est := [false]
	await _attendre(func() -> bool: return _coups.size() >= 4, 12.0, func() -> void:
		_pilote.passer(IMAGE)
		var ver_dresse: Node3D = dos.petits_vers.qui_se_dresse()
		if ver_dresse != null and _coups.is_empty():
			dresses.append(ver_dresse.depuis)
		var maintenant: bool = _plateforme.gestes.etourdi(_joueur)
		etourdi[0] += IMAGE if maintenant else 0.0
		if maintenant and not l_est[0]:
			etourdi[1] += 1
			instants.append(_temps)
		l_est[0] = maintenant)
	_verifier(_coups.size() == 4 and _coups[0] == "morsure d'un petit ver" and is_equal_approx(_vie(), 0.8), "laissés là, ils mordent : 5 %% de vie à chaque fois (%s, %.2f)" % [_coups, _vie()])
	_verifier(not dresses.is_empty() and dresses.max() > 0.6, "il se dresse %.2f s avant de mordre" % (dresses.max() if not dresses.is_empty() else 0.0))
	_verifier(etourdi[1] >= 2 and absf(etourdi[0] / etourdi[1] - 0.5) < 0.12, "chaque fois, étourdi une demi-seconde (%d fois, %.2f s en tout)" % [etourdi[1], etourdi[0]])
	var ecarts := range(1, instants.size()).map(func(i: int) -> float: return instants[i] - instants[i - 1])
	_verifier(ecarts.all(func(e: float) -> bool: return e >= 1.45), "jamais deux fois de suite : une seconde de répit après (%s)" % [ecarts])
	# Parée, elle ne fait rien.
	dos = await _avec_des_petits_vers()
	var parees := [0]
	await _attendre(func() -> bool: return parees[0] > 0, 8.0, func() -> void:
		_pilote.passer(IMAGE)
		var ver_dresse: Node3D = dos.petits_vers.qui_se_dresse()
		if ver_dresse != null and dos.petits_vers.mord_dans(ver_dresse) < 0.2:
			_combat.lancer("blocage")
		parees[0] = _notes.filter(func(l: String) -> bool: return "morsure parée" in l).size())
	_verifier(parees[0] > 0 and _coups.is_empty() and not _plateforme.gestes.etourdi(_joueur), "bouclier levé : ni blessé, ni étourdi (%s)" % [_coups])
	# Une arme à deux mains la pare aussi, contre une petite part de la morsure.
	dos = await _avec_des_petits_vers()
	var heros: Personnage = root.get_node("Joueur").personnage
	var arme: String = heros.equipement.obtenir("arme")
	var bouclier: String = heros.equipement.retirer_objet("bouclier")
	heros.equipement.equiper_objet("arme", "epee_deux_mains")
	var garde: bool = _combat.lancer("blocage")
	var vie_avant := _vie()
	dos.petits_vers._mordre(_joueur)
	_verifier(garde and _vie() < vie_avant and vie_avant - _vie() < 0.02 and not _plateforme.gestes.etourdi(_joueur),
		"l'épée à deux mains pare la morsure, pour %.1f %% de vie" % (100.0 * (vie_avant - _vie())))
	_combat.interrompre()
	heros.equipement.equiper_objet("arme", arme)
	if bouclier != "":
		heros.equipement.equiper_objet("bouclier", bouclier)
	# Distancé, il plonge et ressort devant.
	dos = await _avec_des_petits_vers()
	ver = dos.petits_vers.vivants()[0]
	var ici: float = dos.distance_de(_joueur.global_position)
	ver.distance = ici - 9.0
	ver.recharge = 60.0
	await _images(3)
	_verifier(ver.pose == ver.Pose.PLONGE and not ver.touchable, "loin derrière, il plonge dans la peau")
	await _attendre(func() -> bool: return ver.pose == ver.Pose.RAMPE, 2.0)
	_verifier(ver.distance > ici + 4.0 and ver.touchable, "et ressort %.1f m devant" % (ver.distance - ici))
	# Aucune morsure quand il faut sauter, dasher ou gagner le côté haut, même s'il est
	# déjà dressé.
	for ruade: String in ["penche", "cabre", "fouette"]:
		dos = await _avec_des_petits_vers()
		for petit in dos.petits_vers.vivants():
			petit.recharge = 60.0
			petit.accroche = true
		dos.rodeo._annoncer(ruade)
		await _attendre(func() -> bool: return dos.rodeo.reste() < 0.9, 4.0)
		ver = dos.petits_vers.vivants()[0]
		ver.distance = dos.distance_de(_joueur.global_position) + 0.8
		ver.ecart = dos.travers_de(_joueur.global_position)
		ver.passer(ver.Pose.DRESSE)
		_combat._recharges.clear()
		await _attendre(func() -> bool: return dos.rodeo.etape == dos.rodeo.Etape.COUP, 1.5, func() -> void:
			_pilote.passer(IMAGE)
			if ruade == "penche" and dos.rodeo.reste() < 0.15:
				_pilote.courir_vers(dos.place_a(dos.distance_de(_joueur.global_position) + 1.0, dos.rodeo.cote * _pilote.COTE_HAUT_M))
			elif ruade == "cabre" and dos.rodeo.reste() < _pilote.SAUT_AVANT_S:
				_pilote.sauter()
			elif ruade == "fouette" and dos.rodeo.reste() < _pilote.DASH_AVANT_S:
				_combat.lancer("dash"))
		_verifier(_coups.is_empty() and _punitions.is_empty() and ver.pose == ver.Pose.DRESSE,
			"%s : dressé contre lui, il attend (%s, %s)" % [ruade, _coups, _punitions])
	# Mordu pendant une annonce : réveillé à temps pour dasher.
	dos = await _avec_des_petits_vers()
	for petit in dos.petits_vers.vivants():
		petit.recharge = 60.0
		petit.accroche = true
	_combat._recharges.clear()
	dos.rodeo._annoncer("fouette")
	ver = dos.petits_vers.vivants()[0]
	await _attendre(func() -> bool: return dos.rodeo.reste() < 0.62, 4.0)
	ver.distance = dos.distance_de(_joueur.global_position) + 0.8
	ver.ecart = dos.travers_de(_joueur.global_position)
	ver.passer(ver.Pose.DRESSE)
	ver.depuis = float(dos.reglages["petits_vers"]["dresse_s"]) - 0.05  # le temps d'être posé contre lui
	await _attendre(func() -> bool: return dos.rodeo.etape == dos.rodeo.Etape.COUP, 1.5, func() -> void:
		_pilote.passer(IMAGE)
		if dos.rodeo.reste() < _pilote.DASH_AVANT_S:
			_combat.lancer("dash"))
	_verifier(_coups.size() == 1 and _punitions.is_empty(), "mordu juste avant un coup de queue : réveillé à temps, il dashe (%s, %s)" % [_coups, _punitions])
	# Une ruade emporte ceux qui ne s'accrochent pas, là où l'on tient bon.
	for ruade: String in ["penche", "cabre", "fouette"]:
		for tient: bool in [false, true]:
			dos = await _avec_des_petits_vers()
			var fiche: Dictionary = dos.reglages["petits_vers"]
			fiche["au_moins"] = 0
			fiche["accroche_part"] = 1.0 if tient else 0.0
			var petits: Array = dos.petits_vers.vivants()
			for petit in petits:
				petit.recharge = 60.0
			dos.rodeo._annoncer(ruade)
			await _attendre(func() -> bool: return dos.rodeo.ruade == "", 5.0, func() -> void:
				for i in petits.size():
					if is_instance_valid(petits[i]) and petits[i].est_vivant():
						petits[i].distance = dos.distance_de(_joueur.global_position) + 1.0
						petits[i].ecart = 1.1 if i == 0 else -1.1
				_soigner())
			var restent: int = dos.petits_vers.vivants().size()
			var voulus := petits.size() if tient else (1 if ruade == "penche" else 0)
			_verifier(restent == voulus, "%s, %s : il en reste %d sur %d" % [ruade, "accrochés" if tient else "surpris", restent, petits.size()])
			await _images(90)
			_verifier(dos.petits_vers.vers.filter(func(v) -> bool: return is_instance_valid(v)).size() == restent, "tombés dans le sable, ils disparaissent")
			fiche["au_moins"] = 2
			fiche["accroche_part"] = 0.5
	dos.reglages["pas_s"] = 2.5
	dos.reglages["immobile_s"] = 0.8
	_lacher()


## Bien jouer suffit toujours : cent ruades de suite, petits vers et racines compris.
func _tester_cent_ruades() -> void:
	var ruades := 0
	var ratees := []
	var morsures := 0
	var ensemble := [0]
	var attaques := [0, 0]  # celles des petits vers : en tout, pendant une ruade
	var courses := 0
	while ruades < 100 and courses < 14:
		await _monter(1)
		var dos: Node3D = _plateforme.phase
		dos.rodeo.tirage.seed = 100 + courses
		_journal = true
		dos.ejecte.connect(func(_j: Node3D, r: String) -> void:
			ratees.append("%s, course %d, %s" % [r, courses, _ou_est_il()]))
		await _attendre(func() -> bool: return dos.a_la_tete, 90.0, func() -> void:
			_pilote.jouer_le_dos()
			ensemble[0] = maxi(ensemble[0], dos.petits_vers.vivants().size())
			for petit in dos.petits_vers.vivants():
				if petit.pose == petit.Pose.MORD and petit.depuis < IMAGE * 1.5:
					attaques[0] += 1
					attaques[1] += int(dos.rodeo.ruade != "")
			_soigner())
		ruades += dos.rodeo.historique.size()
		morsures += _coups.size()
		if not _punitions.is_empty():
			ratees.append("course %d : %s" % [courses, _punitions])
		courses += 1
	_lacher()
	_journal = false
	_verifier(ruades >= 100 and ratees.is_empty(), "%d ruades en %d courses, bien jouées : aucune ne l'a eu (%s)" % [ruades, courses, ratees])
	_verifier(ensemble[0] in [2, 3], "deux ou trois petits vers à la fois (%d au plus)" % ensemble[0])
	_verifier(attaques[1] > 0, "les petits vers attaquent %d fois, dont %d pendant une ruade" % attaques)
	_verifier(morsures <= courses * 3, "%d morsures reçues en tout" % morsures)


## Le repère de difficulté : il réagit en 0,4 s et rate un geste sur cinq.
func _tester_un_maladroit() -> void:
	var fautes := []
	for graine in 6:
		await _monter(1)
		var dos: Node3D = _plateforme.phase
		dos.rodeo.tirage.seed = graine
		_pilote.hasard.seed = graine
		_pilote.reaction = 0.4
		_pilote.rate = 0.2
		await _attendre(func() -> bool: return dos.a_la_tete, 150.0, func() -> void:
			_pilote.passer(IMAGE)
			_pilote.jouer_le_dos()
			_soigner())
		fautes.append(_punitions.size())
	_lacher()
	print("    un maladroit : %s chutes par course" % [fautes])
	var moyenne: float = fautes.reduce(func(a: int, b: int) -> int: return a + b, 0) / float(fautes.size())
	_verifier(moyenne >= 1.5, "un geste sur cinq raté coûte %.1f chutes en moyenne, soit %d %% de sa vie, rien que sur le dos" % [moyenne, roundi(moyenne * 25.0)])


# --- Dans son ventre -----------------------------------------------------------------------------

func _tester_le_ventre() -> void:
	# La montée, bien jouée.
	await _monter(2)
	var ventre: Node3D = _plateforme.phase
	var suivi := _suivi_de_la_montee()
	var debut := _temps
	var monte := await _attendre(func() -> bool: return ventre.au_coeur, 90.0, func() -> void:
		_pilote.decider()
		_suivre_la_montee(ventre, suivi))
	print("    pente : %.0f m de large, %.0f degrés ; montée : %.1f s" % [ventre.pente.demi_largeur * 2.0,
		rad_to_deg(atan(ventre.pente.raideur)), _temps - debut])
	_verifier(monte, "le cœur est atteint en %.1f s, dont %.1f s à attendre ou à reculer" % [_temps - debut, suivi["perdu"]])
	_verifier(_punitions.is_empty() and _coups.is_empty(), "sans un coup (%s, %s)" % [_punitions, _coups])
	_verifier(suivi["pierres"].size() >= 4 and suivi["dash"] == 0 and suivi["ecart"] > ventre.chutes.portee_pierre(),
		"%d pierres croisées en se décalant, sans dash (la plus proche à %.1f m, elle touche à %.1f m)" % [
		suivi["pierres"].size(), suivi["ecart"], ventre.chutes.portee_pierre()])
	_verifier(suivi["cotes"].size() == 2, "tantôt à gauche, tantôt à droite")
	_verifier(suivi["acide"] > 3.0, "l'acide du bas laisse la place de reculer (au plus près : %.1f m sous lui)" % suivi["acide"])
	_verifier(suivi["max"] <= 8, "jamais plus de %d pierres et gouttes à la fois" % suivi["max"])
	await _images(120)
	_verifier(ventre.chutes.gouttes.is_empty(), "devant le cœur, plus rien ne tombe du plafond")

	# Un joueur moyen : il s'arrête un tiers du temps.
	await _monter(2)
	ventre = _plateforme.phase
	debut = _temps
	suivi = _suivi_de_la_montee()
	var arrive := await _attendre(func() -> bool: return ventre.au_coeur, 120.0, func() -> void:
		if fmod(_temps, 1.5) < 0.5:
			_lacher()
		else:
			_pilote.decider()
		_suivre_la_montee(ventre, suivi)
		_soigner())
	_verifier(arrive and not "terre.acide" in _punitions, "même en s'arrêtant un tiers du temps (%.1f s, acide au plus près : %.1f m, %d coups)" \
		% [_temps - debut, suivi["acide"], _coups.size()])
	await _tester_les_chutes()
	var lignes := ["pierre qui dévale, 15 % de vie", "acide du plafond, 15 % de vie"]
	_verifier(lignes.all(_note), "au journal : %s" % [lignes.filter(_note)])
	await _tester_les_bords()

	# Ne pas grimper : l'acide, une seule punition, et une vraie avance ensuite.
	await _monter(2)
	ventre = _plateforme.phase
	var pris := await _attendre(func() -> bool: return "terre.acide" in _punitions, 30.0, _soigner)
	_verifier(pris, "resté en bas : pris par l'acide (%s)" % [_punitions])
	await _attendre(func() -> bool: return not _plateforme.occupe(_joueur), 8.0)
	var repris := _temps
	_punitions.clear()
	await _attendre(func() -> bool: return "terre.acide" in _punitions \
		or ventre.to_local(_joueur.global_position).y < ventre.acide, 20.0, _soigner)
	_verifier(_temps - repris >= 2.5, "remonté avec %.1f s d'avance sur l'acide" % (_temps - repris))

	# Le cœur : raté, puis réussi, et la sortie.
	await _au_coeur()
	ventre = _plateforme.phase
	await _attendre(func() -> bool: return _plateforme.ver.distance_bord(_joueur.global_position) <= 2.0, 3.0,
		func() -> void: _pilote.courir_vers(_plateforme.ver.global_position))
	_lacher()
	_verifier(_plateforme.ver.distance_bord(_joueur.global_position) <= 2.0, "le cœur est à portée d'épée (%.1f m)" \
		% _plateforme.ver.distance_bord(_joueur.global_position))
	_verifier(await _attendre(func() -> bool: return not ventre.au_coeur, 27.0, _soigner), "examen raté : le cœur se referme")
	_verifier(await _attendre(func() -> bool: return ventre.au_coeur, 9.0, _soigner), "puis il s'ouvre encore")
	var vaincu := []
	var touche := []
	_plateforme.miniboss_vaincu.connect(func() -> void: vaincu.append(true))
	_plateforme.autel_touche.connect(func(e: String) -> void: touche.append(e))
	_plateforme.ver.subir_degats(100000)
	await _attendre(func() -> bool: return _plateforme.has_node("Autel"), 6.0)
	_verifier(vaincu == [true], "le Ver est mort, une seule fois")
	_verifier(_joueur.global_position.y > LIEU.y - 0.5, "le héros est recraché sur l'île")
	await _images(70)
	await _attendre(func() -> bool: return _joueur.global_position.distance_to(LIEU) < 3.0, 6.0, _pilote.courir_vers.bind(LIEU))
	_lacher()
	_appuyer_sur_f()
	await _attendre(func() -> bool: return not touche.is_empty(), 2.0)
	_verifier(touche == ["terre"], "F devant l'autel : l'élément est pris (%s)" % [touche])


## Dans la salle, le cœur ouvert.
func _au_coeur(en_main := "epee") -> void:
	_arme = en_main
	await _monter(2)
	_arme = "epee"
	var ventre: Node3D = _plateforme.phase
	ventre._entree = 0.0
	_plateforme.ver.personnage.definir_pv(_plateforme.vie_par_phase)  # les deux autres tiers sont déjà partis
	_plateforme.poser(_joueur, ventre.pente.place(ventre.pente.longueur) + Vector3.UP * 0.1)
	await _attendre(func() -> bool: return ventre.au_coeur, 5.0)


func _suivi_de_la_montee() -> Dictionary:
	return {"pierres": [], "cotes": {}, "ecart": INF, "dash": 0, "perdu": 0.0, "avance": INF, "acide": INF, "max": 0}


func _suivre_la_montee(ventre: Node3D, suivi: Dictionary) -> void:
	if ventre._entree > 0.0 or ventre.au_coeur:
		return
	var ici: Vector3 = ventre.pente.to_local(_joueur.global_position)
	suivi["acide"] = minf(suivi["acide"], ici.y - ventre.acide)
	suivi["max"] = maxi(suivi["max"], ventre.chutes.pierres.size() + ventre.chutes.gouttes.size())
	var avance: float = ventre.pente.avance_de(_joueur.global_position)
	if avance - suivi["avance"] < 0.5 * _joueur.vitesse * IMAGE:
		suivi["perdu"] += IMAGE
	suivi["avance"] = avance
	for pierre in ventre.chutes.pierres:
		var la: Vector3 = pierre["noeud"].position
		var ecart := Vector2(la.x - ici.x, la.z - ici.z).length()
		if absf(pierre["avance"] - avance) < 1.0:
			suivi["ecart"] = minf(suivi["ecart"], ecart)
			suivi["cotes"][pierre["cote"]] = true
			if not pierre["noeud"] in suivi["pierres"]:
				suivi["pierres"].append(pierre["noeud"])
			if _plateforme.gestes.esquive(_joueur):
				suivi["dash"] += 1


## Seul sur la pente, sans rien qui tombe tout seul.
func _sur_la_pente(avance: float, ecart: float) -> Node3D:
	await _monter(2)
	var ventre: Node3D = _plateforme.phase
	ventre._entree = 0.0
	ventre.chutes._depuis = -9999.0
	_plateforme.poser(_joueur, ventre.pente.place(avance, ecart))
	ventre.acide = -50.0
	await _images(20)
	return ventre


func _tester_les_chutes() -> void:
	for cote: int in [-1, 1]:
		# Le pire départ : en pleine course dans son couloir, contre le bord. Il réagit
		# 0,7 s après l'avoir vue.
		for bord: float in [5.4, 2.7, 0.0]:
			var ventre: Node3D = await _sur_la_pente(60.0, cote * bord)
			var courir := func(ecart: float) -> void:
				_pilote.courir_vers(ventre.pente.place(ventre.pente.avance_de(_joueur.global_position) + 3.0, ecart))
			for i in 30:
				courir.call(cote * bord)
				await _images(1)
			ventre.chutes._lancer_une_pierre(cote)
			var pierre: Dictionary = ventre.chutes.pierres[0]
			var vue: float = pierre["avance"] - ventre.pente.avance_de(_joueur.global_position)
			var debut := _temps
			await _attendre(func() -> bool: return pierre["avance"] < ventre.pente.avance_de(_joueur.global_position) - 4.0, 6.0,
				func() -> void: courir.call(cote * bord if _temps - debut < 0.7 else -cote * 3.0))
			_verifier(_coups.is_empty() and vue > 40.0, "pierre à %s, héros à %.1f m du milieu en pleine course : évitée (vue à %.0f m, croisée en %.1f s)" % [
				"droite" if cote > 0 else "gauche", bord, vue, _temps - debut])
	# Rester devant : 15 %, rien d'autre. Et elle disparaît.
	var ventre: Node3D = await _sur_la_pente(60.0, 0.0)
	ventre.chutes._lancer_une_pierre(1)
	var place := _joueur.global_position
	_lacher()
	await _attendre(func() -> bool: return not _coups.is_empty(), 8.0)
	await _images(10)
	_verifier(_coups == ["pierre qui dévale"] and is_equal_approx(_vie(), 0.85), "restée en face : %d %% de vie, une seule fois (%s)" % [
		roundi((1.0 - _vie()) * 100.0), _coups])
	_verifier(_joueur.global_position.distance_to(place) < 0.2 and not _plateforme.occupe(_joueur) and _punitions.is_empty(),
		"ni repoussé ni étourdi")
	await _attendre(func() -> bool: return ventre.chutes.pierres.is_empty(), 8.0)
	await _images(3)
	_verifier(ventre.chutes.pierres.is_empty() and ventre.chutes.get_children().all(func(n: Node) -> bool: return n is not Node3D or n.is_queued_for_deletion() or n.get_child_count() == 0),
		"une fois passée, elle disparaît")

	# L'acide du plafond : arrêté, puis en pleine course ; il réagit une seconde après.
	ventre = await _sur_la_pente(60.0, 0.0)
	ventre.chutes._poser_une_goutte(_joueur, 0.0)
	var goutte: Dictionary = ventre.chutes.gouttes[0]
	_verifier(_joueur.global_position.distance_to(goutte["ancre"].global_position) < 1.0 and goutte["depuis"] > 6.0,
		"arrêté : la zone est sous lui, la goutte pend %.1f m plus haut" % goutte["depuis"])
	var haut := [INF]
	await _attendre(func() -> bool: return ventre.chutes.gouttes.is_empty(), 4.0, func() -> void:
		if goutte["reste"] < 1.5:
			_pilote.courir_vers(ventre.pente.place(54.0))
		if goutte["reste"] > 0.05:
			haut[0] = goutte["goutte"].global_position.y - goutte["ancre"].global_position.y)
	_lacher()
	_verifier(_coups.is_empty() and haut[0] < 3.0, "il recule de quelques pas : évitée (on la voit tomber jusqu'à %.1f m du sol)" % haut[0])
	ventre = await _sur_la_pente(60.0, 0.0)
	ventre.chutes._poser_une_goutte(_joueur, 0.0)
	await _attendre(func() -> bool: return ventre.chutes.gouttes.is_empty(), 4.0)
	_verifier(_coups == ["acide du plafond"] and is_equal_approx(_vie(), 0.85) and not _plateforme.occupe(_joueur),
		"resté dessous : %d %% de vie, sans étourdir" % roundi((1.0 - _vie()) * 100.0))
	await _attendre(func() -> bool: return false, 1.0)
	_verifier(_coups.size() == 1 and is_equal_approx(_vie(), 0.85), "et aucune flaque ne reste")

	# Les deux ensemble. Tout droit à pleine vitesse, chaque côté a son coup ; un pas en
	# arrière ou un arrêt, et on passe.
	for cote: int in [-1, 1]:
		for droit: float in [cote * 2.7, -cote * 2.7, INF]:
			ventre = await _sur_la_pente(60.0, 0.0 if droit == INF else droit)
			for i in 40:
				_pilote.courir_vers(ventre.pente.place(ventre.pente.avance_de(_joueur.global_position) + 3.0, 0.0 if droit == INF else droit))
				await _images(1)
			ventre.chutes._lancer_une_pierre(cote)
			ventre.chutes._poser_une_goutte(_joueur, -cote * 2.7)
			var suivi := _suivi_de_la_montee()
			var fin := _temps + 5.0
			await _attendre(func() -> bool: return _temps > fin, 6.0, func() -> void:
				if droit == INF:
					_pilote.decider()
				else:
					_pilote.courir_vers(ventre.pente.place(ventre.pente.avance_de(_joueur.global_position) + 3.0, droit))
				_suivre_la_montee(ventre, suivi))
			_lacher()
			if droit == INF:
				_verifier(_coups.is_empty() and suivi["perdu"] > 0.1, "pierre et acide ensemble : il ralentit ou recule %.1f s et passe (%s)" % [
					suivi["perdu"], _coups])
			else:
				_verifier(_coups == ["pierre qui dévale" if droit * cote > 0.0 else "acide du plafond"],
					"pierre et acide ensemble, tout droit sans ralentir : touché (%s)" % [_coups])


# Le long de la colonne et le long de la peau : rien n'accroche.
func _tester_les_bords() -> void:
	for cas: Array in [[-5.6, 40.0], [-5.6, 52.0], [-5.6, 66.0], [5.6, 40.0], [5.6, 52.0], [5.6, 66.0]]:
		var bord: float = cas[0]
		var ventre: Node3D = await _sur_la_pente(cas[1], bord)
		var parti: float = ventre.pente.avance_de(_joueur.global_position)
		var en_l_air := 0
		for i in 240:
			# Il appuie vers le mur en courant.
			_pilote.courir_vers(ventre.pente.place(ventre.pente.avance_de(_joueur.global_position) + 3.0, bord * 1.2))
			await _images(1)
			en_l_air += 0 if _joueur.is_on_floor() else 1
		_lacher()
		var fait: float = (ventre.pente.avance_de(_joueur.global_position) - parti) * (ventre.pente.rayon_milieu + bord) / ventre.pente.rayon_milieu
		_verifier(fait > 28.0 and en_l_air < 5, "le long du bord %s : %.0f m en 4 s, sans accrocher ni sauter (%d images en l'air)" % [
			"de la peau" if bord > 0.0 else "de la colonne", fait, en_l_air])
	# Collé à un mur, à l'arrêt, il regarde tout autour : la caméra n'entre jamais dedans.
	for ou: String in ["la colonne", "la peau", "la peau, dans la salle"]:
		var ventre: Node3D = await _sur_la_pente(66.0, -5.6 if ou == "la colonne" else 5.6)
		if "salle" in ou:
			ventre.pente.fermer_la_trappe(true)
			_plateforme.poser(_joueur, ventre.to_global(Vector3(0.0, ventre.pente.haut() + 0.05, float(ventre.reglages["rayon"]) - 0.4)))
		await _images(20)
		var vue: Node3D = _joueur.camera_rig
		var bras: SpringArm3D = vue.spring_arm
		var dedans := []
		var court := INF
		for i in 48:
			vue.rotation.y = i * TAU / 48.0
			await _images(2)
			court = minf(court, bras.get_hit_length())
			if not ventre.pente.se_voit(bras.global_position + bras.global_basis.z * bras.get_hit_length()):
				dedans.append(roundi(i * 7.5))
		_verifier(dedans.is_empty(), "collé contre %s, il regarde tout autour : la caméra reste du bon côté (au plus près de lui : %.1f m ; dans le mur : %s)" % [ou, court, dedans])


# --- Devant le cœur -------------------------------------------------------------------------------

func _tester_la_salle() -> void:
	await _tester_les_reponses()
	var lignes := ["onde du cœur, 15 % de vie", "onde du cœur : parée", "griffe, 15 % de vie", "griffe : sautée",
		"jet d'acide, 15 % de vie", "jet d'acide : évité"]
	_verifier(lignes.all(_note), "au journal : %s" % [lignes.filter(_note)])
	await _tester_l_ordre()
	# L'examen, à l'épée et à l'arc, en répondant à tout.
	_complet = true
	for style: String in ["epee", "arc"]:
		await _au_coeur(style)
		var fini := []
		_plateforme.examen.fini.connect(func(reussi: bool) -> void: fini.append(reussi))
		var debut := _temps
		await _attendre(func() -> bool: return not fini.is_empty(), 30.0, _pilote.jouer_le_coeur)
		_verifier(fini == [true] and _coups.is_empty() and _punitions.is_empty(),
			"%s : le cœur cède en %.1f s sur %.0f, sans un coup (%s)" % ["à l'épée" if style == "epee" else "à l'arc", _temps - debut,
			_plateforme.phase.reglages["examen_s"] + _plateforme.phase.reglages["esquives_s"], _coups])
	_complet = false
	# Sans jamais toucher à son arme : plus long, mais ce qui est fait reste fait.
	await _au_coeur()
	_pilote.sorts_seuls = true
	var vaincu := []
	_plateforme.miniboss_vaincu.connect(func() -> void: vaincu.append(true))
	var debut := _temps
	await _attendre(func() -> bool: return not vaincu.is_empty(), 90.0, _pilote.jouer_le_coeur)
	_verifier(vaincu == [true] and _coups.is_empty(), "avec les sorts seuls : le cœur cède en %.1f s, sans un coup (%s)" % [_temps - debut, _coups])


# Chaque attaque, seule, de tout près, au milieu et contre le mur.
func _tester_les_reponses() -> void:
	for quoi: String in ["onde", "griffe", "jet"]:
		for ou: float in [3.2, 10.0, 18.3]:
			# Sans rien faire : 15 %, une seule fois, ni étourdi ni déplacé.
			var salle: Node3D = await _seul_au_coeur(ou)
			var place := _joueur.global_position
			salle.lancer(quoi)
			await _attendre(func() -> bool: return salle.attaques.is_empty(), 6.0)
			_verifier(_coups.size() == 1 and is_equal_approx(_vie(), 0.85) and _punitions.is_empty() \
				and not _plateforme.occupe(_joueur) and _joueur.global_position.distance_to(place) < 0.1,
				"%s à %.0f m du cœur, sans rien faire : %d %% de vie, une fois, sans étourdir ni pousser (%s)" % [
				quoi, ou, roundi((1.0 - _vie()) * 100.0), _coups])
			# Le bon geste suffit, et le journal le dit.
			salle = await _seul_au_coeur(ou)
			var juges := []
			salle.jugee.connect(func(_j, _quoi, comment: String) -> void: juges.append(comment))
			salle.lancer(quoi)
			await _attendre(func() -> bool: return salle.attaques.is_empty(), 6.0, _pilote.repondre)
			_lacher()
			_verifier(_coups.is_empty() and juges.size() == 1 and juges[0] != "touché",
				"%s à %.0f m : %s" % [quoi, ou, juges])
	# L'onde ne se saute ni ne se dashe.
	for geste: String in ["dash", "saut"]:
		var salle: Node3D = await _seul_au_coeur(8.0)
		var onde: Node3D = salle.lancer("onde")
		await _attendre(func() -> bool: return salle.attaques.is_empty(), 5.0, func() -> void:
			if onde.arrive_dans(_joueur) < 0.2 and onde.arrive_dans(_joueur) > 0.0:
				if geste == "saut":
					_pilote.sauter()
				else:
					_combat.lancer("dash"))
		_verifier(_coups.size() == 1, "l'onde ne s'évite pas d'un %s : elle se pare" % geste)
	# Elle ne touche qu'au passage : la vie part quand la vague est sur lui.
	var salle: Node3D = await _seul_au_coeur(15.0)
	var onde: Node3D = salle.lancer("onde")
	await _attendre(func() -> bool: return not _coups.is_empty(), 5.0)
	_verifier(absf(onde.front - onde.distance_de(_joueur)) < 0.3 and onde._vague.visible,
		"l'onde touche quand la vague est sur lui, pas avant (à %.1f m du cœur, vague à %.1f m)" % [onde.distance_de(_joueur), onde.front])
	# Jaune veut dire parer : le cœur ne l'est qu'avant l'onde, jamais avant le jet.
	for quoi: String in ["onde", "jet"]:
		salle = await _seul_au_coeur(10.0)
		var attaque: Node3D = salle.lancer(quoi)
		await _attendre(func() -> bool: return attaque._temps >= float(attaque.reglages["annonce_s"]) - 0.05, 3.0)
		var vue := _teinte_vue(salle.coeur.material_override)
		_verifier(vue.g > 0.7 and (vue.r > 0.9 if quoi == "onde" else vue.r < 0.6), "avant %s, le cœur est %s (rouge %.1f, vert %.1f)" % [
			"l'onde" if quoi == "onde" else "le jet", "doré" if quoi == "onde" else "vert acide", vue.r, vue.g])
	await _tester_le_jet()


# Ce que l'œil voit d'une matière qui brille : trop forte, elle tourne au jaune ou au blanc.
func _teinte_vue(matiere: StandardMaterial3D) -> Color:
	var vue := matiere.emission.srgb_to_linear() * matiere.emission_energy_multiplier
	return vue.clamp().linear_to_srgb()


# Courir ne suffit pas, un dash suffit, d'un côté comme de l'autre.
func _tester_le_jet() -> void:
	for ou: float in [3.2, 10.0, 18.3]:
		var rates := []
		for cas: String in ["court toujours", "court ensuite", "s'arrête", "fait demi-tour", "dash", "dash tard"]:
			for cote: float in [-1.0, 1.0]:
				var salle: Node3D = await _seul_au_coeur(ou)
				var jet: Node3D = salle.lancer("jet")
				var depuis := [-1.0]
				await _attendre(func() -> bool: return salle.attaques.is_empty(), 5.0, func() -> void:
					if jet.fixe and depuis[0] < 0.0:
						depuis[0] = _temps
					var apres: float = _temps - depuis[0] if depuis[0] >= 0.0 else -1.0
					# Où il court, ou 0 : il s'arrête. Le dash part 0,25 s ou 0,42 s après.
					var va := cote
					if cas == "court ensuite" and apres <= 0.25:
						va = 0.0
					elif cas == "s'arrête" and apres >= 0.15:
						va = 0.0
					elif cas == "fait demi-tour" and apres >= 0.25:
						va = -cote
					elif cas.begins_with("dash"):
						va = cote if apres > (0.25 if cas == "dash" else 0.42) else 0.0
					if va == 0.0:
						_lacher()
						return
					_pilote.tourner_autour(va)
					if cas.begins_with("dash"):
						_combat.lancer("dash"))
				_lacher()
				if _coups.is_empty() == not cas.begins_with("dash"):
					rates.append("%s %d" % [cas, cote])
		_verifier(rates.is_empty(), "jet à %.0f m : courir, s'arrêter ou faire demi-tour ne suffit pas, un dash oui, des deux côtés (%s)" % [ou, rates])


# Une longue série : jamais deux gestes ensemble, jamais plus vite que les recharges.
func _tester_l_ordre() -> void:
	await _au_coeur()
	var salle: Node3D = _plateforme.phase.salle
	var parties := []
	var juges := []
	var sens := {}
	salle.lancee.connect(func(quoi: String) -> void:
		parties.append([quoi, _temps])
		if quoi == "griffe":
			sens[salle.attaques[-1].sens] = true)
	salle.jugee.connect(func(_j, quoi: String, comment: String) -> void: juges.append([quoi, _temps, comment]))
	var debut := _temps
	await _attendre(func() -> bool: return _temps - debut > 90.0, 100.0, func() -> void:
		_pilote.repondre()
		root.get_node("Joueur").personnage.restaurer_tout())
	var compte := {"onde": 0, "griffe": 0, "jet": 0}
	var ecarts := {"onde": INF, "jet": INF}
	var vues := {}
	var attente: float = parties[0][1] - debut
	for i in parties.size():
		compte[parties[i][0]] += 1
		if ecarts.has(parties[i][0]):
			ecarts[parties[i][0]] = minf(ecarts[parties[i][0]], parties[i][1] - vues.get(parties[i][0], -INF))
		vues[parties[i][0]] = parties[i][1]
		if i > 0:
			attente = maxf(attente, parties[i][1] - parties[i - 1][1])
	print("    90 s devant le cœur : %s, au plus court %s" % [compte, ecarts])
	_verifier(_coups.is_empty(), "90 s devant le cœur : tout s'évite (%s)" % [_coups])
	_verifier(compte.values().min() >= 5 and sens.size() == 2, "les trois attaques reviennent, la griffe dans les deux sens")
	_verifier(ecarts["onde"] >= 7.0 and ecarts["jet"] >= 3.3, "jamais plus vite que le bouclier (7 s) et le dash (3,3 s)")
	_verifier(attente <= 2.1, "une attaque au moins toutes les 2 s, sans trou (au pire %.1f s)" % attente)
	var serre := INF
	for i in range(1, juges.size()):
		if juges[i][0] != juges[i - 1][0]:
			serre = minf(serre, juges[i][1] - juges[i - 1][1])
	_verifier(serre >= 0.5, "jamais deux gestes en même temps (au plus serré : %.1f s)" % serre)
	# Un bouclier levé pour rien : l'onde attend qu'il soit de nouveau prêt.
	await _au_coeur()
	salle = _plateforme.phase.salle
	_combat.lancer("blocage")
	var leve := _temps
	var ondes := []
	salle.lancee.connect(func(quoi: String) -> void:
		if quoi == "onde":
			ondes.append(_temps + float(salle.reglages["onde"]["annonce_s"]) - leve))
	await _images(5)
	_verifier(not salle.possible("onde"), "bouclier levé pour rien : pas d'onde tout de suite")
	await _attendre(func() -> bool: return not ondes.is_empty(), 20.0, func() -> void:
		if _temps - leve > 2.5:
			_pilote.repondre())
	_verifier(not ondes.is_empty() and ondes[0] >= 7.0, "la première onde part du cœur %.1f s après, bouclier prêt" % (ondes[0] if not ondes.is_empty() else 0.0))


## Au cœur, à [param ou] mètres du milieu, sans attaque : on les lance une à une.
func _seul_au_coeur(ou: float) -> Node3D:
	await _au_coeur()
	var salle: Node3D = _plateforme.phase.salle
	salle._prochaine = INF
	_plateforme.poser(_joueur, salle.to_global(Vector3(sin(1.0), 0.0, cos(1.0)) * ou + Vector3.UP * 0.05))
	await _images(10)
	_soigner()
	_coups.clear()
	return salle


# La vraie touche : autel.gd écoute le clavier, pas les actions fabriquées.
func _appuyer_sur_f() -> void:
	for enfoncee: bool in [true, false]:
		var f: InputEventKey = InputMap.action_get_events("fouiller")[0].duplicate()
		f.pressed = enfoncee
		Input.parse_input_event(f)


# --- Le fantôme --------------------------------------------------------------------------------------

func _tester_le_fantome() -> void:
	for cas: String in ["immobile", "bouge", "dash"]:
		await _monter(0, false)
		var sol := StaticBody3D.new()
		var forme := CollisionShape3D.new()
		forme.shape = BoxShape3D.new()
		forme.shape.size = Vector3(80.0, 2.0, 80.0)
		forme.position.y = -1.0
		sol.add_child(forme)
		_monde.add_child(sol)
		var punitions := Punitions.new()
		_monde.add_child(punitions)
		punitions.acquis = ["air", "eau", "feu", "terre"]
		_noter(punitions)
		var fantome: Node3D = load(FANTOME).instantiate()
		_monde.add_child(fantome)
		await _images(10)
		var finies := []
		var cris := []
		var bruits := []
		fantome.finie.connect(func() -> void: finies.append(_temps))
		fantome.crie.connect(func() -> void: cris.append(_temps))
		fantome.bruit_entendu.connect(func(_j) -> void: bruits.append(_temps))
		var debut := _temps
		fantome.attaquer(_joueur)
		await _attendre(func() -> bool: return _temps - debut > 2.4, 4.0, _pietiner)
		await _attendre(func() -> bool: return not finies.is_empty(), 6.0, func() -> void:
			if cas == "immobile":
				_lacher()
			elif cas == "bouge" or bruits.is_empty():
				_pietiner()
			elif _temps - bruits[0] > 0.45:
				_combat.lancer("dash"))
		_lacher()
		_verifier(cris.size() == 1 and finies.size() == 1, "fantôme, %s : un cri, une attaque, c'est fini" % cas)
		match cas:
			"immobile":
				_verifier(bruits.is_empty() and _punitions.is_empty(), "il ne trouve pas celui qui ne bouge plus")
			"bouge":
				_verifier(_punitions == ["terre.bruit"], "il jaillit sous celui qui bouge (%s)" % [_punitions])
			"dash":
				_verifier(bruits.size() == 1 and _punitions.is_empty(), "le dash rattrape l'erreur (%s)" % [_punitions])
		_verifier(not fantome.visible, "et il disparaît")


# --- Ne rien faire du tout ---------------------------------------------------------------------------------

# Le pire joueur : puni souvent, mais toujours avec un vrai temps pour réagir.
func _tester_sans_rien_faire() -> void:
	for rang in 3:
		await _monter(rang)
		var fins := []
		_plateforme.punitions.terminee.connect(func(_j) -> void: fins.append(_temps))
		await _attendre(func() -> bool: return false, 40.0, _soigner)
		var repit := INF
		for i in range(1, _instants.size()):
			repit = minf(repit, _instants[i] - fins[i - 1])
		_verifier(_punitions.size() >= 2 and repit >= 2.5,
			"phase %d, immobile 40 s : au moins %.1f s de répit après chaque punition (%s)" % [rang + 1, repit, _punitions])
		if rang == 0:
			_verifier("colonne" in _conseils, "longtemps sans l'assommer : on lui parle de la colonne (%s)" % [_conseils])


# --- Le combat entier ------------------------------------------------------------------------------------

func _tester_le_combat() -> void:
	# Au niveau 1, à l'épée ; puis celui que le boss final attend, à l'arc.
	_complet = true
	for heros: Array in [["epee", 1], ["arc", 60]]:
		_arme = heros[0]
		_niveau = heros[1]
		await _un_combat()
	_arme = "epee"
	_niveau = 1
	_complet = false
	var racines := NoeudRacines.new()
	_monde.add_child(racines)
	racines.bruler()
	for corps: Node in [_plateforme.ver, racines]:
		_verifier(not corps.est_vivant() and "butin" in corps and corps.butin.is_empty(),
			"%s : mort, et la fouille n'y trouve rien" % corps.personnage.obtenir_nom())
	await _images(5)


# Son arme, son niveau, et ce que vaut un coup de 100.
func _forces() -> Array:
	var personnage: Object = root.get_node("Joueur").personnage
	return [personnage.equipement.obtenir("arme"), personnage.obtenir_niveau(),
		personnage.degats_de(100, _combat.bonus_degats)]


# De l'arrivée à l'autel, comme dans le combat complet.
func _un_combat() -> void:
	_journal = true
	await _monter()
	print("  à l'%s, niveau %d, %d points de vie" % ["épée" if _arme == "epee" else _arme, _niveau, _combat.stats.pv_max])
	var pilote := _pilote
	_pilote = null  # il compte son temps lui-même
	var debut := _temps
	var phases := []
	_plateforme.phase_commencee.connect(func(rang: int) -> void: phases.append(snappedf(_temps - debut, 0.1)))
	var vaincu := []
	_plateforme.miniboss_vaincu.connect(func() -> void: vaincu.append(_temps - debut))
	var autels := []
	_plateforme.autel_touche.connect(func(_e: String) -> void: autels.append(_temps - debut))
	var examens := []
	_plateforme.examen.fini.connect(func(reussi: bool) -> void:
		examens.append(reussi)
		print("    %.1f s : examen %s (%d %%)" % [_temps - debut, "réussi" if reussi else "raté",
			roundi(_plateforme.examen.avance() * 100.0)]))
	# Une mort lui prendrait son arme et ses niveaux : la victoire ne compterait plus.
	var depart := _forces()
	var pire := [1.0, depart]
	await _attendre(func() -> bool: return not autels.is_empty() or not _combat.est_vivant(), 240.0, func() -> void:
		pilote.jouer(IMAGE)
		pire[0] = minf(pire[0], _vie())
		if _forces() != depart:
			pire[1] = _forces())
	_lacher()
	_verifier(_combat.est_vivant() and pire[0] > 0.0, "jamais mort : %d %% de vie à la fin, %d %% au plus bas" % [
		roundi(_vie() * 100.0), roundi(pire[0] * 100.0)])
	_verifier(pire[1] == depart, "la même arme et des coups aussi forts du début à la fin (%s)" % [pire[1]])
	print("    le dos à %s s, le ventre à %s s ; vie %d %%, mana %d / %d ; coups %s" % (phases + [roundi(_vie() * 100.0),
		_combat.stats.mana_courante, _combat.stats.mana_max, _coups]) if phases.size() == 2 else "    phases : %s" % [phases])
	_verifier(not vaincu.is_empty() and not autels.is_empty(), "le pilote tue le Ver et touche l'autel")
	if autels.is_empty():
		return
	_verifier(vaincu[0] >= 90.0 and autels[0] <= 165.0, "en %.0f s, autel touché à %.0f s (3 min au plus)" % [vaincu[0], autels[0]])
	_verifier(not false in examens, "les trois examens du premier coup (%s)" % [examens])
	_verifier(_punitions.is_empty(), "sans une faute (%s)" % [_punitions])
	_journal = false


## Le repère de difficulté : il réagit en 0,4 s et rate un geste sur cinq. Il perd s'il n'a
## plus de vie, rendue ici à mesure pour finir le combat, ou plus de temps.
func _tester_un_combat_maladroit() -> void:
	const ESSAIS := 10
	var perdus := 0
	_arme = "arc"
	_niveau = 60
	_complet = true
	for essai in ESSAIS:
		var graine := _graine() - 1 + essai  # « graine=11 » joue les dix suivants
		_base = graine
		_image = 0
		seed(graine)
		await _monter()
		var pilote := _pilote
		_pilote = null
		pilote.hasard.seed = graine
		pilote.reaction = 0.4
		pilote.rate = 0.2
		var fini := [false]
		_plateforme.autel_touche.connect(func(_e: String) -> void: fini[0] = true)
		var perdu := [0.0]
		var pertes := []  # [quand, combien, pourquoi]
		var debut := _temps
		await _attendre(func() -> bool: return fini[0], 300.0, func() -> void:
			pilote.jouer(IMAGE)
			if _vie() < 1.0:
				perdu[0] += 1.0 - _vie()
				pertes.append([_temps - debut, 1.0 - _vie(), _pourquoi()])
			_soigner())
		_lacher()
		perdus += int(perdu[0] >= 1.0 or _temps - debut > 180.0)
		print("    maladroit %d : %d %% de vie perdue, %.0f s" % [graine + 1, roundi(perdu[0] * 100.0), _temps - debut])
		for i in pertes.size():
			# Moins d'une seconde après la précédente : a-t-il eu le temps de répondre ?
			var enchaine: bool = i > 0 and pertes[i][0] - pertes[i - 1][0] < 1.0
			print("      %5.1f s : -%d %%, %s%s" % [pertes[i][0], roundi(pertes[i][1] * 100.0), pertes[i][2], " (ENCHAINE)" if enchaine else ""])
	_arme = "epee"
	_niveau = 1
	_complet = false
	# Le but : perdre une fois sur deux (15 fois sur 30, graines 100 à 129, le 29/12). Entre 2 et 8
	# sur 10, le hasard seul ne fait rougir que deux fois sur cent ; trop facile ou trop dur se voit.
	_verifier(perdus >= 2 and perdus <= 8, "un geste sur cinq raté : perdu %d fois sur %d (de 2 à 8)" % [perdus, ESSAIS])


# --- Dans le vrai combat final --------------------------------------------------------------------------

## Le temps est fini, où qu'il en soit : on voit le Ver le recracher, puis il est rendu intact.
func _tester_le_renvoi(boss: Node, ou: int) -> void:
	boss.aller_a_la_plateforme("terre")
	await _images(5)
	_plateforme = boss.plateforme
	for rang in ou:
		await _attendre(func() -> bool: return _plateforme.rang == rang and not _plateforme._change, 5.0, _soigner)
		await _images(30)
		_plateforme.phase.finie.emit()
	await _attendre(func() -> bool: return _plateforme.rang == ou and not _plateforme._change, 5.0, _soigner)
	await _images(60)
	var camera := root.get_camera_3d()
	var debout: Transform3D = _joueur.knight.transform
	var vie := _vie()
	var vus := {"zero": true, "phrase": false, "dehors": false, "haut": 0.0, "loin": 0.0}
	var ici := _plateforme.global_position
	boss.chrono = 0.05
	await _images(6)
	var debut := _temps
	await _attendre(func() -> bool: return boss.plateforme == null, 8.0, func() -> void:
		if boss.plateforme == null:
			return
		vus["zero"] = vus["zero"] and boss.ecran.temps_affiche().ends_with("0:00")
		vus["phrase"] = vus["phrase"] or "recraché" in boss.ecran.phrase_affichee()
		vus["dehors"] = vus["dehors"] or root.get_camera_3d() != camera
		if _joueur.visible and vus["dehors"]:
			vus["haut"] = maxf(vus["haut"], _joueur.global_position.y - ici.y)
			vus["loin"] = maxf(vus["loin"], Vector2(_joueur.global_position.x - ici.x, _joueur.global_position.z - ici.z).length()))
	var nom: String = ["sous nos pieds", "sur son dos", "dans son ventre"][ou]
	_verifier(boss.plateforme == null and _temps - debut < 4.0, "temps fini %s : renvoyé en %.1f s" % [nom, _temps - debut])
	_verifier(vus["zero"] and vus["phrase"], "le temps reste à 0:00, et la phrase dit qu'il l'a recraché %s" % [vus])
	_verifier(vus["dehors"] and vus["haut"] > 8.0 and vus["loin"] > 8.0, "vu du dehors, il le crache à %.0f m, et %.0f m de haut" % [vus["loin"], vus["haut"]])
	await _images(3)
	_verifier(_joueur.collision_mask == _masque and _joueur.is_physics_processing() and _joueur.visible and root.get_camera_3d() == camera
		and _joueur.knight.position.is_equal_approx(debout.origin) and absf(_joueur.knight.rotation.x) + absf(_joueur.knight.rotation.z) < 0.01 and _vie() >= vie, "puis le héros est rendu intact, avec sa vue")
	_verifier(boss.dalle != null and _joueur.global_position.distance_to(boss.dalle.global_position) < 40.0, "dans le Néant")


# L'ossature crée la plateforme, y pose le héros, et reprend la main à l'autel.
func _tester_le_branchement() -> void:
	Catalogue.forcer_systeme("boss_final", true)
	await _monter(0, false)
	current_scene = _monde
	var sol := PhaseSol.boite(Vector3(60.0, 1.0, 60.0))
	sol.position.y = -0.5
	_monde.add_child(sol)
	var boss := CombatFinal.new()
	_monde.add_child(boss)
	await _images(20)
	for abandon: bool in [true, false]:
		boss.aller_a_la_plateforme("terre")
		await _images(5)
		_plateforme = boss.plateforme
		_pilote = Pilote.new(_joueur, _plateforme)
		_verifier(_plateforme != null and _plateforme.scene_file_path == SCENE and _plateforme.en_cours,
			"le combat final ouvre la plateforme du Ver")
		if _plateforme == null:
			return
		_verifier(_joueur.global_position.distance_to(_plateforme.global_position) < 20.0 \
			and _plateforme.acquis == ACQUIS, "le héros y est, avec %s" % [_plateforme.acquis])
		if abandon:
			for rang in 3:
				await _tester_le_renvoi(boss, rang)
			continue
		for rang in 3:
			await _attendre(func() -> bool: return _plateforme.rang == rang and not _plateforme._change, 5.0, _soigner)
			await _images(30)
			_plateforme.phase.finie.emit()
		await _attendre(func() -> bool: return _plateforme.has_node("Autel") and _plateforme.get_node("Autel").ouvert,
			8.0, _soigner)
		await _attendre(func() -> bool: return _joueur.global_position.distance_to(_plateforme.global_position) < 3.0, 6.0,
			func() -> void: _pilote.courir_vers(_plateforme.global_position))
		_lacher()
		_appuyer_sur_f()
		await _attendre(func() -> bool: return "terre" in boss.regles.poses, 30.0, _soigner)
		_verifier("terre" in boss.regles.poses, "l'autel touché : la terre est posée dans le Néant (%s)" % [boss.regles.poses])
		_verifier(_joueur.collision_mask == _masque and is_equal_approx(_joueur.floor_snap_length, _accroche), "et le héros est rendu intact")
	Catalogue.forcer_systeme("boss_final", false)

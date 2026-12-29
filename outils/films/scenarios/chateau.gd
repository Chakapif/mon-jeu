extends "res://outils/films/film.gd"
## L'attaque du château, sur Jeanzantest : Luthien et la première vague, un chevalier qui
## tient la porte à la vague 7, puis le château qui tombe.
## Aucun chiffre du jeu n'est changé. Ce qui est choisi pour le film est dit à l'écran :
## les sauts de vague, la foule posée à la porte, la vie du château, le héros.

const Heros := preload("res://outils/films/heros_film.gd")
const PORTE := Vector3(60, 0, -10)
const POSTE := Vector3(54.5, 0, -10)  # dos à la porte, sans arbre à moins de 7 m
const COUR := Vector3(103, 0, -17)    # l'autre bout de la cour
const CHEVALIER := ["epee", "ecu", "casque", "cuirasse"]
const NOUVEAUX_SORTS_S := 24.0        # le temps que passent les messages « Nouveau sort »

var _vagues: Node
var _combat: Node
var _tient_la_porte := true


func quelle_carte() -> String:
	return "jeanzantest"


func preparer() -> void:
	_vagues = carte.get_node("Vagues")
	_combat = joueur.get_node("CombatJoueur")
	donnees.quetes.passer("quete_premiers_os")  # les trois squelettes que Luthien demande d'abord
	placer(Vector3(74, 0, -9.5), Vector3(92, 0, -4))


func raconter() -> void:
	await _la_premiere_vague()
	await _tenir_la_porte()
	await _le_chateau_tombe()


# --- 1. Luthien, la marche, la porte, la cour -----------------------------------------

func _la_premiere_vague() -> void:
	var luthien: Node3D = carte.get_node("Pnjs/Maelle")
	var dialogue: Node = carte.get_node("Dialogue")
	titrer("L'attaque du château", "Carte Jeanzantest")
	textes.annoncer("Luthien", "Elle attend dans la cour et lance les vagues.", "Clic droit sur elle.")
	await pilote.aller(self, luthien.global_position, 2.6, 8.0)
	await secondes(0.6)
	dialogue._ouvrir(luthien)
	await secondes(3.5)
	textes.annoncer("Lancer la vague", "Elle dit combien ils sont et par où ils arrivent.", "Clique sur « %s »." % dialogue.bouton_accepter.text)
	await secondes(2.5)
	dialogue.bouton_accepter.pressed.emit()
	await secondes(1.6)
	dialogue.fermer()
	verifier("la vague 1 part", await attendre(func() -> bool: return _vagues.ennemis_vivants().size() >= 6, 8.0))

	placer(Vector3(113, 0, -24), PORTE)
	camera.suivre(_groupe_de_tete, 9.0)
	titrer("", "Le héros est mis à l'écart exprès, pour les voir entrer")
	textes.annoncer("La vague 1", "Douze squelettes en deux groupes. Ils ne te voient qu'à 12 mètres.", "Attends-les à la porte.")
	await attendre(func() -> bool: return _tete().x > 50.0, 25.0)
	camera.fixe(Vector3(79, 5, 5), Vector3(82, 4.2, 5), 14.0, func() -> Vector3: return Vector3(clampf(_tete().x, 61.0, 90.0), 1.0, -7.5))
	textes.annoncer("La porte", "D'où qu'ils viennent, ils passent tous par ici.", "C'est l'endroit à tenir.")
	await attendre(func() -> bool: return _vagues.dedans() > 0, 12.0)
	textes.annoncer("La vie du château", "La barre bleue. Elle baisse tant qu'il y a des squelettes dans la cour.", "Tue vite ceux qui sont entrés.")
	verifier("ils arrivent sur Luthien", await attendre(func() -> bool: return donnees.assaut.atteinte, 16.0))
	textes.annoncer("Luthien est touchée", "Elle se cache. Plus de récompense pour cette vague.", "Mets-toi entre elle et eux.")
	await secondes(6.0)


# --- 2. La vague 7, du premier groupe à la Brute ---------------------------------------

func _tenir_la_porte() -> void:
	await _changer_de_scene()
	placer(POSTE, POSTE + Vector3(-10, 0, 2))
	await secondes(NOUVEAUX_SORTS_S)
	_vagues.commande(PackedStringArray(["7"]))
	await attendre(func() -> bool: return _plus_pres_de(POSTE) < 32.0, 60.0)
	camera.suivre(_groupe_de_tete, 9.0)
	await _ouvrir_la_scene("Plus tard : la vague 7", "Commande /vague 7. Chevalier de niveau 10, équipement bleu, joué par un pilote")
	textes.annoncer("La vague 7", "Trente-deux squelettes en quatre groupes, par l'ouest et par le sud.", "Garde le dos à la porte.")
	pilote.remettre_a_zero()
	var brute_vue := false
	var plan_s := 0.0
	for i in 60 * 200:  # 200 secondes au plus
		if not _combat.est_vivant() or not _vagues.en_cours():
			break
		_se_battre()
		var brute := _brute()
		var pres := _plus_pres_de(joueur.global_position)
		plan_s = maxf(plan_s - 1.0 / 60.0, 0.0)
		if brute != null and not brute_vue and brute.global_position.distance_to(POSTE) < 24.0:
			brute_vue = true
			plan_s = 4.5
			camera.suivre(brute)
			textes.annoncer("La Brute", "Géante. Beaucoup de vie, coups deux fois plus forts, rien ne la fait reculer.", "Frappe-la : elle se retourne contre toi.")
		elif camera.filme() and plan_s <= 0.0 and pres < 13.0:
			camera.rendre()
		elif not camera.filme() and pres > 22.0 and not _vagues.ennemis_vivants().is_empty():
			camera.suivre(_groupe_de_tete, 9.0)  # entre deux groupes : le suivant arrive
			plan_s = 2.0
		await physics_frame
	pilote.arreter()
	verifier("la vague 7 est repoussée", _combat.est_vivant() and brute_vue and not _vagues.en_cours())
	if camera.filme():
		camera.rendre()
	await secondes(2.5)


# --- 3. Le château tombe ----------------------------------------------------------------

func _le_chateau_tombe() -> void:
	await _changer_de_scene()
	_tient_la_porte = false
	await secondes(4.0)
	placer(COUR, PORTE)  # trop loin : il arrive trop tard
	_vagues.commande(PackedStringArray(["7"]))
	await attendre(func() -> bool: return _vagues.ennemis_vivants().size() >= 8, 8.0)
	_vagues.commande(PackedStringArray(["porte"]))
	_vagues._commande_chateau(PackedStringArray(["8"]))
	camera.fixe(Vector3(79, 5, 5), Vector3(83, 5, 5), 7.0, func() -> Vector3: return Vector3(clampf(_tete().x, 61.0, 88.0), 0.8, -7))
	await _ouvrir_la_scene("S'ils passent la porte", "Commandes d'essai : foule posée devant la porte, château déjà à 8 %")
	textes.annoncer("Le château va tomber", "Chaque squelette dans la cour lui prend de la vie.", "Reviens vider la cour avant tout le reste.")
	await attendre(func() -> bool: return _vagues.dedans() > 3 and donnees.assaut.vie < 0.055, 14.0)
	camera.rendre()
	verifier("le héros tombe avec le château", await attendre(func() -> bool: return not _combat.est_vivant(), 30.0, _se_battre))
	pilote.arreter()
	textes.annoncer("Le château est tombé", "Le héros tombe avec lui, même s'il lui restait de la vie.", "Tout recommence à la vague 1.")
	verifier("l'écran de fin s'ouvre", await attendre(func() -> bool: return _vagues._ecran != null, 8.0))
	await secondes(6.0)


# --- Entre deux scènes -------------------------------------------------------------------

# Sur le noir, et retiré du film : la vague s'arrête, le héros est prêt pour la suite.
func _changer_de_scene() -> void:
	await fondu(1.0)
	couper(true)
	if camera.filme():
		camera.rendre()
	_vagues.commande(PackedStringArray(["stop"]))
	donnees.assaut.nouvelle_partie()
	Heros.preparer(donnees, 10, "rare", CHEVALIER)
	for i in donnees.ameliorations.choix_dus():
		donnees.ameliorations.choisir(donnees.ameliorations.tirage_en_cours(3)[0]["id"])


func _ouvrir_la_scene(titre: String, sous_titre: String) -> void:
	await secondes(0.5)
	couper(false)
	titrer(titre, sous_titre)
	await fondu(0.0)


# --- Le pilote du chevalier --------------------------------------------------------------

func _se_battre() -> void:
	var ici := joueur.global_position
	var cible := _choisir_une_cible(ici)
	if cible == null:
		if not _tient_la_porte:
			pilote.arreter()
		elif Vector2(POSTE.x - ici.x, POSTE.z - ici.z).length() > 1.5:
			pilote.vers(POSTE)
		else:
			pilote.regarder(_groupe_de_tete())
		return
	var ciblage: Node = joueur.get_node("Ciblage")
	if ciblage.cible_actuelle() != cible:
		ciblage.attaquer(cible)
	var la := cible.global_position
	if _combat.pouvoirs.jauge >= 1.0 and _jeter("geant"):
		textes.annoncer("Géant (coup ultime)", "20 secondes : il grandit, frappe plus fort et résiste mieux.", "Garde-le pour un gros groupe.")
		return
	if not pilote.voie_libre(la):  # un arbre ou un mur entre eux : il en fait le tour
		pilote.vers(la)
		return
	var bord: float = cible.distance_bord(ici)
	var sens := Vector3(la.x - ici.x, 0.0, la.z - ici.z).normalized()
	if absf(angle_difference(joueur.cap, atan2(sens.x, sens.z))) < 0.3:
		if bord > 4.5 and bord < 12.0 and pilote.voie_libre(ici + sens * minf(14.0, bord + 5.0)) and _jeter("charge"):
			textes.annoncer("Charge", "Il fonce sur 14 mètres et bouscule tout sur son passage.", "Pour casser un groupe, ou en sortir.")
			return
		if bord < 4.6 and _combat._charges >= 4 and _jeter("coup_brutal"):
			textes.annoncer("Coup brutal", "Un grand coup qui repousse et sonne une seconde.", "Il se charge avec quatre coups simples.")
			return
		if bord > 3.0 and bord < 11.0 and _jeter("lancer_hache"):
			textes.annoncer("Lancer de hache", "La hache traverse les ennemis, puis revient les frapper.", "Lance-la quand ils sont en file.")
			return
	if bord > 2.0:
		pilote.vers(la)
		return
	pilote.regarder(la)
	_jeter("coup_simple")


func _jeter(sort: String) -> bool:
	return _combat.recharge_restante(sort) <= 0.0 and _combat.lancer(sort)


# Le plus proche ; la Brute d'abord ; devant la porte, il ne s'éloigne pas.
func _choisir_une_cible(ici: Vector3) -> Node3D:
	var choisie: Node3D = null
	var mieux := INF
	for ennemi: Node3D in _debout():
		var loin: float = ennemi.distance_bord(ici)
		if _tient_la_porte and loin > 4.0 and ennemi.global_position.distance_to(POSTE) > 13.0:
			continue
		if ennemi == _brute():
			loin -= 6.0
		if loin < mieux:
			mieux = loin
			choisie = ennemi
	return choisie


# --- La foule ------------------------------------------------------------------------------

func _debout() -> Array:
	return _vagues.ennemis_vivants().filter(func(e: Node3D) -> bool: return e.est_vivant())


func _brute() -> Node3D:
	for ennemi: Node3D in _debout():
		if ennemi.get_meta("sorte", "") == "brute":
			return ennemi
	return null


# Le plus avancé vers la cour.
func _tete() -> Vector3:
	var mieux := Vector3(-100, 0, 0)
	for ennemi: Node3D in _debout():
		if ennemi.global_position.x > mieux.x:
			mieux = ennemi.global_position
	return mieux


func _plus_pres_de(lieu: Vector3) -> float:
	var mieux := INF
	for ennemi: Node3D in _debout():
		mieux = minf(mieux, ennemi.global_position.distance_to(lieu))
	return mieux


# Le milieu du groupe le plus proche de la porte.
func _groupe_de_tete() -> Vector3:
	var premier: Node3D = null
	for ennemi: Node3D in _debout():
		if premier == null or ennemi.global_position.distance_to(POSTE) < premier.global_position.distance_to(POSTE):
			premier = ennemi
	if premier == null:
		return POSTE + Vector3(-10, 0, 2)
	var somme := Vector3.ZERO
	var nombre := 0
	for ennemi: Node3D in _debout():
		if ennemi.global_position.distance_to(premier.global_position) < 9.0:
			somme += ennemi.global_position
			nombre += 1
	return somme / nombre

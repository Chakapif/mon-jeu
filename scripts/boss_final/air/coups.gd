extends RefCounted
## =============================================================================
## coups.gd — Ce que retire un coup du Griffon, et son bruit
## =============================================================================
## Rouge : seul le fait de ne pas être là sauve, le bouclier n'arrête rien.
## Jaune : le bouclier l'arrête (combat_joueur.gd), bouger ne sert à rien.
## « part » : une part de la vie maximale, armure déduite ensuite, comme partout.
## « qui » et « nom » : pour le journal de combat.
## Jaune non paré : il étourdit aussi (coup_dore.gd).

const CoupDore := preload("res://scripts/coup_dore.gd")


static func vivant(joueur: Node3D) -> bool:
	var combat := joueur.get_node_or_null("CombatJoueur")
	var retour := joueur.get_node_or_null("RetourAuSpawn")
	return combat != null and combat.est_vivant() and not (retour != null and retour.en_cours())


static func rouge(joueur: Node3D, part: float, qui: Node, nom: String) -> void:
	if not vivant(joueur):
		return
	var combat := joueur.get_node("CombatJoueur")
	Punitions.annoncer(qui, nom)
	combat.stats.blesser(maxi(roundi(combat.stats.pv_max * part * (1.0 - combat.reduction_armure())), 1))


## Vrai si le bouclier l'a arrêté.
static func jaune(joueur: Node3D, part: float, qui: Node, nom: String) -> bool:
	if not vivant(joueur):
		return false
	var combat := joueur.get_node("CombatJoueur")
	var pare: bool = combat.bouclier_leve()
	Punitions.annoncer(qui, nom)
	combat.recevoir_degats(roundi(combat.stats.pv_max * part))
	CoupDore.toucher(joueur, nom, qui, pare)
	return pare


## Joue une ligne de « sons » d'air.json sur [param noeud]. La table commune des
## sons n'est pas touchée : tout le module se retire d'un bloc.
static func son(noeud: Node3D, ligne: Array) -> void:
	if DisplayServer.get_name() == "headless":
		return
	if not ResourceLoader.exists(ligne[0]):
		push_warning("coups.gd : son du Griffon absent, %s" % ligne[0])
		return
	var lecteur := AudioStreamPlayer3D.new()
	lecteur.stream = load(ligne[0])
	lecteur.pitch_scale = ligne[1]
	lecteur.volume_db = ligne[2]
	lecteur.bus = &"Bruitages"
	lecteur.unit_size = 25.0
	noeud.add_child(lecteur)
	lecteur.play()
	# Un son en boucle (le vent) ne finit pas tout seul.
	lecteur.create_tween().tween_property(lecteur, "volume_db", -40.0, 0.6).set_delay(1.6)
	lecteur.get_tree().create_timer(2.3).timeout.connect(lecteur.queue_free)

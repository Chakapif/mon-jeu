extends Node
## =============================================================================
## duel_dragons.gd — Cethiel et Vorndrak se battent ensemble contre le joueur
## =============================================================================
## Système « duel_dragons », réservé à la carte d'essai. Enfant de dragon_attaques.gd.
## Vorndrak réduit la place, Cethiel tue dans ce qui reste : un seul chef d'orchestre
## remplace leurs deux horloges. Trois temps, sans pause, qui recommencent :
##   FERMER    il pose un mur du côté le plus ouvert autour du joueur ;
##   ATTAQUER  elle choisit son attaque selon la place et la distance ;
##   ENSEMBLE  un coup à deux.
## Ce qu'ils ont le droit de faire, et ce qui ouvre la roche, change cinq fois avec la vie
## de Cethiel : moments_dragons.gd. Elle ne se relève pas. Ensuite Vorndrak se bat seul, en
## vol, jusqu'à sa mort : vol_vorndrak.gd.
## Au troisième coup qu'ils se donnent : DISPUTE. Ils oublient le joueur quelques
## secondes et la roche de Cethiel s'ouvre.
##
## Les attaques restent celles de boss.gd, dragon_attaques.gd et salve_meteores.gd :
## elles demandent ici où viser, qui est touché (coups_dragons.gd) et quand partir,
## par leur variable « duel ». Vide (autres cartes), rien ne change pour elles.
## Réglages : bdd/data/duel_dragons.json.

signal temps_commence(nom: String)
## Une attaque de Cethiel, ou un coup à deux (« ensemble : … »), vient d'être choisie.
signal attaque_choisie(nom: String)
signal roche_ouverte(pourquoi: String)

enum Temps { FERMER, ATTAQUER, ENSEMBLE, DISPUTE }

const Coulisses := preload("res://scripts/coulisses.gd")
const Coups := preload("res://scripts/duel_dragons/coups_dragons.gd")
const Espace := preload("res://scripts/duel_dragons/espace_libre.gd")
const Griffes := preload("res://scripts/duel_dragons/griffes_annoncees.gd")
const Moments := preload("res://scripts/duel_dragons/moments_dragons.gd")
const Vol := preload("res://scripts/duel_dragons/vol_vorndrak.gd")
const Arbres := preload("res://scripts/arbres.gd")
const CourseJoueur := preload("res://scripts/course_joueur.gd")
const CoupDonne := preload("res://scripts/coup_donne.gd")
const Calques := preload("res://scripts/calques.gd")
const SigneEtourdi := preload("res://scripts/signe_etourdi.gd")
const RochersDeRage := preload("res://scripts/duel_dragons/rochers_de_rage.gd")
const Bulle := preload("res://scripts/bulle_monde.gd")
const Arc := preload("res://scripts/arc_de_feu.gd")
const Boss := preload("res://scripts/boss.gd")
const Effets := preload("res://scripts/effets_danger.gd")
const Etourdissement := preload("res://scripts/etourdissement.gd")
const Couvee := preload("res://scripts/duel_dragons/couvee.gd")
const Commandes := preload("res://scripts/commandes_terminal.gd")
const SignesControles := preload("res://scripts/signes_controles.gd")
const VolMJ := preload("res://scripts/vol_mj.gd")
const Tornades := preload("res://scripts/duel_dragons/tornades.gd")
const CHEMIN := "res://scripts/bdd/data/duel_dragons.json"
const EFFETS_DRAGONS := "res://scripts/effets_dragons/effets_dragons.gd"
const SYSTEME := "duel_dragons"
const GROUPE := &"duel_dragons"
## Pendant un essai lancé par /dragons, jamais pendant une vraie vague : ce qui déplace le
## héros (/lieu, /teleporter…) appelle d'abord arreter().
const ESSAI := &"essai_en_cours"
const FEU := "res://scenes/effets/feu.tscn"
const BRAISE := Color(1.0, 0.42, 0.12, 0.85)

var reglages: Dictionary
var attaques: Node            ## dragon_attaques.gd
var combat: Node              ## dragon_combat.gd
var cethiel: Node3D           ## boss.gd, ou null
var joueur: CharacterBody3D
var espace: Espace
var _espace_bientot: Espace   # la place vue de là où il sera quand un feu s'allume
var course: CourseJoueur
var coups := Coups.new()
var corrections := 0          ## feux éteints après coup, parce que la limite était dépassée
var moments := Moments.new()  ## ce que Cethiel fait selon la vie qui lui reste
var vol := Vol.new()          ## Vorndrak seul, en vol, jusqu'à sa mort
var rochers := RochersDeRage.new()  # ceux que Cethiel fait sortir, seule
var couvee := Couvee.new()              ## deux de ses petits, le temps d'un moment
## Système « tornades_vorndrak » : contre Vorndrak seul, on plane et on remonte avec elles.
var tornades: Node3D = null
var temps := Temps.FERMER
## Le côté que ferme le mur en train d'être posé. Vector3.ZERO : un mur ordinaire.
var fermeture := Vector3.ZERO
## Où tombe le piqué qui part ; null : sur le joueur.
var point_du_pique: Variant = null

var _griffes := Griffes.new()
var _depuis := 0.0            # depuis le début du temps en cours
var _lancee := false          # l'attaque ou le coup à deux de ce temps est parti
var _attend := 0.0            # secondes où elle est libre et lui encore au sol
var _encore := false          # le second mur de ce temps est décidé
var _derniere := {}           # usage -> la dernière attaque choisie
var _prevu: Array = []        # [heure, Callable] : la suite du coup à deux
var _a_deux := false
var _ouverte := 0.0           # secondes de roche ouverte restantes
var _fentes := false          # effets_dragons.gd dessine la roche ouverte
var _trop := 0.0              # secondes de suite avec plus de feu que la limite
var _au_loin := 0.0           # secondes que le joueur passe loin d'elle
var _collees := 0             # attaques choisies de suite avec le joueur au contact
var _percee: Variant = null   # où finit la charge en préparation, si elle ne le vise pas lui
var _lac_desert := false      # les squelettes du bord du lac ont fui
var _choc := false            # la charge en cours finira dans un mur
var _combo := ""
var _pique_origine: Dictionary
var _pique_du_duel: Dictionary
var _pique_en_route: Dictionary  # seul, sur le chemin du lac et d'île en île
var _braise: Node3D
var _a_commence := false      # l'essai a vu l'évènement ouvert
var _rage := false            # la charge en cours est sa charge rageuse
var _rage_dans := 0.0         # secondes avant la prochaine
var _dernier_mur: Object = null  # ce que _mur_devant() a vu de plus proche
var _butoir: Object = null    # ce que la charge en cours va percuter ; null : la rive
var _brises: Array[StaticBody3D] = []  # les rochers qu'elle a brisés : ils reviennent au combat suivant
var _retire := false          # Vorndrak s'est retiré au loin
var _retire_s := 0.0          # depuis combien de temps
var _au_large := Vector3.ZERO  # où il se tient alors, depuis le joueur
var _passage := {}            # son vol au-dessus du héros, en partant
var _cache_s := 0.0           # depuis combien de temps le décor le cache
var _avant_l_essai := {}      # ce qu'il faut rendre : {"acquis" : de l'évènement, "place" : du héros}


func _ready() -> void:
	name = "Duel"
	add_to_group(GROUPE)
	add_to_group(Etourdissement.SANS_TEXTE)  # aucun mot à l'écran
	reglages = JSON.parse_string(FileAccess.get_file_as_string(CHEMIN))
	attaques = get_parent()
	combat = attaques.get_parent().get_node("Combat")
	joueur = attaques._joueur
	course = CourseJoueur.new(reglages["visee"]["lissage_s"])
	coups.duel = self
	coups.dispute.connect(_sur_dispute)
	add_child(coups)
	_griffes.duel = self
	add_child(_griffes)
	for partie: Node in [moments, vol, rochers, couvee]:
		partie.duel = self
		add_child(partie)
	_poser_les_tornades()
	attaques.duel = self
	combat.duel = self
	_pique_origine = attaques.reglages["pique"]
	_pique_du_duel = _fusion(_pique_origine, reglages["vorndrak"]["pique"])
	_pique_en_route = _fusion(_pique_origine, reglages["vorndrak"]["pique_en_route"])
	attaques.reglages["pique"] = _pique_en_route
	attaques.reglages["mur_boss"] = _fusion(attaques.reglages["mur_boss"], reglages["vorndrak"]["mur_boss"])
	combat.reglages["paliers_en_vol_sixiemes"] = [0]  # un seul long duel : il peut mourir au premier vol
	combat.reglages["paliers_au_sol_sixiemes"] = [0]  # ni du sol : voir plancher_de_vorndrak()
	combat.reglages["vol"]["attaques"] = _fusion(combat.reglages["vol"]["attaques"], reglages["vol"])
	_agrandir_la_reserve(attaques.arcs, int(reglages["fermer"]["arcs"]), "mur")
	_agrandir_la_reserve(attaques.flaques, int(reglages["fermer"]["flaques"]), "flaque")
	Commandes.ajouter("dragons", "le combat de Cethiel et Vorndrak, tout de suite : /dragons 1 à 6 (le moment), /dragons montee, /dragons vol, /dragons tornades (le duel en vol aux tornades, carte d'essai)", commande)


# Les tornades du duel en vol, si elles sont de ce combat (tornades.gd, actif()).
func _poser_les_tornades() -> void:
	if tornades == null and Tornades.actif():
		tornades = Tornades.new()
		tornades.duel = self
		add_child(tornades)


func _physics_process(delta: float) -> void:
	if not is_instance_valid(joueur):
		return
	_adopter()
	course.suivre(joueur.global_position, delta)
	if is_in_group(ESSAI):
		var evenement := get_tree().get_first_node_in_group("evenement_manche")
		var ouvert: bool = evenement != null and evenement._cycle_ouvert()
		if _a_commence and not ouvert:
			remove_from_group(ESSAI)  # gagné : l'essai est fini
			_rendre_le_heros("gagné")
		_a_commence = ouvert
	var ensemble := _peuvent_se_battre_a_deux()
	if espace != null and est_la("cethiel"):
		espace.suivre(joueur, _feux(), attaques._horloge)
	coups.vivre(delta)
	_s_arracher_du_sol()
	_se_retirer(delta)
	_tenir_la_roche(delta)
	_tenir_le_lac_desert(ensemble)
	if ensemble != _a_deux:
		_a_deux = ensemble
		if ensemble:
			_commencer()
		else:
			_arreter()
	if attaques.phase == attaques.Phase.REPOS:
		attaques.reglages["pique"] = _pique_du_duel if _a_deux else _pique_en_route
	if mene_cethiel():
		moments.suivre()
	_rage_dans = maxf(_rage_dans - delta, 0.0) if seule() else float(reglages["rage"]["premiere_s"])
	if _a_deux:
		_diriger(delta)


## Réponse à /dragons : les îles et Cethiel sont là, sans la scène du sorcier. Un nombre :
## le moment où elle en est. « montee » : elle est morte, le chemin des îles est ouvert.
## « vol » : au sommet, devant le tremplin.
## Statique : un essai qui vient d'être arrêté a pu emporter ce nœud, la commande marche encore.
static func commande(arguments: PackedStringArray) -> String:
	var arbre := Engine.get_main_loop() as SceneTree
	var ou := arguments[0].replace("é", "e") if not arguments.is_empty() else "1"
	var liste := Moments.permis(JSON.parse_string(FileAccess.get_file_as_string(CHEMIN))["moments"])
	var evenement := arbre.get_first_node_in_group("evenement_manche")
	var heros := arbre.get_first_node_in_group("joueur") as Node3D
	if not (ou in ["montee", "vol", "tornades"] or ou.is_valid_int() and int(ou) >= 1 and int(ou) <= liste.size()) \
			or evenement == null or heros == null:
		return "Usage : /dragons 1 à %d, /dragons montee, /dragons vol, /dragons tornades" % liste.size()
	if ou == "tornades" and not Catalogue.systeme_actif(Tornades.SYSTEME):
		return "Les tornades de Vorndrak ne sont que sur la carte d'essai."
	var vagues := arbre.get_first_node_in_group("vagues")
	if vagues != null and vagues.has_method("en_cours") and vagues.en_cours():
		return "Des vagues sont en cours : /vague stop, puis /dragons"
	var avant := {"acquis": evenement.memoire.acquis.duplicate(true), "place": heros.global_position}
	var duel := arbre.get_first_node_in_group(GROUPE)
	if duel != null:
		if duel.is_in_group(ESSAI):
			avant = duel._avant_l_essai
		duel._tout_lacher()  # en plein combat : il repart de zéro
	# Aux tornades : pour cet essai seulement ; à la fin, le héros est rendu tel qu'il était.
	Tornades.essai_force = ou == "tornades"
	if ou == "tornades" and not avant.has("heros"):
		avant["heros"] = _retenir_le_heros(heros)
	evenement.commencer_un_essai()
	evenement.memoire.oublier_la_manche(int(evenement._fiche.get("premiere_manche", 10)))
	evenement.memoire.etat = {"etape": 2, "phase": "combat"}
	evenement._commencer()
	_passer_la_main(ou, evenement, avant)
	if ou.is_valid_int():
		return "Cethiel et Vorndrak, moment %s : %s" % [ou, liste[int(ou) - 1]["nom"]]
	if ou == "tornades":
		return "Vorndrak, avec les tornades : tu planes, remonte dans une tornade ; à pied, un souffle chaud te relance"
	return "Cethiel est vaincue : " + ("monte aux îles" if ou == "montee" else "le tremplin est devant toi")


# Ce qu'il faut lui rendre à la fin de l'essai des tornades : sa partie, sa vie, son sac, sa barre.
static func _retenir_le_heros(heros: Node3D) -> Dictionary:
	var donnees := heros.get_node("/root/Joueur")
	var sauvegarde := heros.get_node("/root/Sauvegarde")
	sauvegarde.suspendre()  # rien ne s'écrit pendant l'essai
	return {"joueur": donnees.vers_dictionnaire(), "pv": donnees.personnage.obtenir_pv(),
		"mana": donnees.personnage.obtenir_mana(), "places": donnees.inventaire.cases(),
		"potion": donnees.attente_potion}


# La fin de l'essai des tornades, gagné ou arrêté : tout redevient comme avant.
func _rendre_le_heros(raison: String) -> void:
	Tornades.essai_force = false
	if not _avant_l_essai.has("heros"):
		return
	var avant: Dictionary = _avant_l_essai["heros"]
	_avant_l_essai.erase("heros")
	var donnees := get_node("/root/Joueur")
	donnees.personnage.filet = Callable()
	donnees.charger_dictionnaire(avant["joueur"])
	if donnees.inventaire.se_range():
		donnees.inventaire.ranger_comme(avant["places"])
	donnees.personnage.definir_pv(avant["pv"])
	donnees.personnage.definir_mana(avant["mana"])
	donnees.attente_potion = avant["potion"]
	get_node("/root/Sauvegarde").reprendre()
	noter("essai des tornades fini (%s) : le héros est rendu tel qu'il était" % raison)


func _tout_lacher() -> void:
	if _a_deux:
		_a_deux = false
		_arreter()
	vol.arreter()
	for feu: Arc in _feux():
		feu.retirer()


# L'évènement a pu recréer les deux dragons, et ce nœud avec : c'est le duel qui est sur la
# carte qui continue.
static func _passer_la_main(ou: String, evenement: Node, avant: Dictionary) -> void:
	var arbre := evenement.get_tree()
	for i in 120:
		await arbre.physics_frame
		var duel := arbre.get_first_node_in_group(GROUPE)
		if duel != null and not duel.is_queued_for_deletion() and is_instance_valid(duel.joueur) \
				and is_instance_valid(duel.combat.cible):
			duel._avant_l_essai = avant
			duel.add_to_group(ESSAI)
			duel._commencer_ici(ou, evenement)
			return


func _commencer_ici(ou: String, evenement: Node) -> void:
	for i in 3:
		await get_tree().physics_frame  # les acteurs entrent sur la carte
		if not is_in_group(ESSAI):
			return  # arrêté entre-temps
	_adopter()
	if not is_instance_valid(cethiel) or not is_instance_valid(joueur):
		return
	evenement._regler_la_vie(cethiel)
	if ou.is_valid_int():
		cethiel.personnage.definir_pv(maxi(roundi(cethiel.pv_max * moments.debut(int(ou) - 1)), 1))
		cethiel._barre.actualiser(cethiel.personnage.obtenir_pv())
		if _a_deux:
			moments.reprendre()
			_regler_les_runes()
		for i in 16:
			var point: Vector3 = attaques._sol(cethiel.global_position
					+ Vector3.FORWARD.rotated(Vector3.UP, i * TAU / 16.0) * 14.0 + Vector3.UP * 3.0)
			if point.y > 0.0 and absf(point.y - cethiel.global_position.y) < 1.5:
				_poser_le_joueur(point)
				break
		cethiel.traquer()
		noter("combat lancé au moment %s (/dragons)" % ou)
		return
	cethiel.traquer()
	await get_tree().physics_frame
	if not is_in_group(ESSAI):
		return
	cethiel.sans_recompense = true  # personne ne l'a vaincue : ni argent, ni objet, ni niveau, ni quête
	cethiel.personnage.definir_pv(0)
	cethiel._mourir()
	for i in 10:
		await get_tree().physics_frame  # le chemin s'ouvre
		if not is_in_group(ESSAI):
			return
	var pied := get_tree().get_first_node_in_group("pied_escalier_iles") as Node3D
	if ou == "montee" and pied != null:
		_poser_le_joueur(attaques._sol(pied.global_position + pied.global_basis.z * 4.0 + Vector3.UP * 3.0))
	elif ou in ["vol", "tornades"]:
		var gardiens := get_tree().get_first_node_in_group("gardiens_iles")
		if gardiens != null:
			gardiens.tout_gagner()
		var tremplin := get_tree().get_first_node_in_group("emplacement_tremplin") as Node3D
		var iles: Node3D = get_tree().get_first_node_in_group("iles_volantes")
		if tremplin != null and iles != null:
			var centre: Vector3 = iles.to_global(iles.centre(iles.positions.size() - 1))
			_poser_le_joueur(tremplin.global_position.move_toward(centre, 4.0) + Vector3.UP * 0.5)
		if ou == "tornades":
			# En pleine vie, et déjà en l'air : le planeur de ce combat est prêt.
			_poser_les_tornades()
			get_node("/root/Joueur").personnage.restaurer_tout()
			# Tombé pendant l'essai : il ne meurt pas, l'essai s'arrête et rien n'est perdu.
			get_node("/root/Joueur").personnage.filet = func() -> void: arreter("le héros est tombé")
			joueur.get_node("VolPlane").decoller(vol.reglages_du_vol(), true, "essai des tornades")
	noter("combat lancé : %s (/dragons)" % ou)


## Termine tout de suite l'essai de /dragons : dragons, feux et îles s'en vont, l'évènement
## redevient ce qu'il était. Le héros garde sa vie et /immortel ; il revient là où il était,
## ou au refuge, quelques secondes à l'abri (retour_sur.gd). Rien à attendre après. Un second
## appel, ou une vraie vague : aucun effet.
func arreter(raison: String) -> void:
	if not is_in_group(ESSAI):
		return
	remove_from_group(ESSAI)
	noter("essai arrêté : " + raison)
	var heros := joueur
	var place: Vector3 = _avant_l_essai["place"]
	var abri := get_tree().get_first_node_in_group(&"retour_sur")
	var envol := heros.get_node_or_null("VolPlane")
	if envol != null and envol.actif():
		envol.arreter("essai des dragons arrêté")
	Etourdissement.lever(heros)
	if tornades != null:
		tornades.arreter()
	_tout_lacher()
	_rendre_le_heros(raison)
	# D'ordinaire, ce nœud quitte la carte ici, avec le dragon volant qu'on remplace.
	get_tree().get_first_node_in_group("evenement_manche").finir_l_essai(_avant_l_essai["acquis"])
	if abri != null:
		abri.mettre_a_l_abri(heros, place)
		abri.proteger("dragons arrêtés", true)
	else:
		_poser(heros, place)


# Les dragons s'en vont, quelle que soit la raison : les squelettes du lac peuvent revenir.
func _exit_tree() -> void:
	_remettre_les_rochers()
	var bulle := get_tree().get_first_node_in_group("postes_ennemis")
	if _lac_desert and bulle != null:
		bulle.laisser_revenir()
	_lac_desert = false


static func _poser(heros: CharacterBody3D, ou: Vector3) -> void:
	heros.global_position = ou + Vector3.UP * 0.2
	heros.velocity = Vector3.ZERO
	heros.reset_physics_interpolation()


func _poser_le_joueur(ou: Vector3) -> void:
	_poser(joueur, ou)


## Vrai : c'est ici que se décident les attaques des deux dragons.
func mene() -> bool:
	return _a_deux


func en_dispute() -> bool:
	return _a_deux and temps == Temps.DISPUTE


## Ce qui multiplie la vie calculée de Cethiel (evenement_manche.gd).
func part_de_vie() -> float:
	return float(reglages["vie_part"])


## Vrai pendant le duel aux tornades : contre Vorndrak seul, qu'on plane, qu'on monte dans une
## tornade ou qu'on soit retombé au sol, le combat en vol continue (tornades.gd).
func vol_aux_tornades() -> bool:
	return tornades != null and tornades.engage


## Ce qui multiplie celle de Vorndrak (dragon_combat.gd).
func part_de_vie_de_vorndrak() -> float:
	return float(reglages["duel_en_vol"]["vie_part"])


## Elle vient de changer de moment (moments_dragons.gd) : elle se dresse et rugit, pendant
## que Vorndrak ferme déjà. Sans pause.
func changer_de_moment() -> void:
	cethiel._annuler_attaque()
	cethiel._salve.annuler()
	cethiel._entrer(cethiel.Phase.SONNEE, float(reglages["passage_s"]))
	cethiel._geste("recul_tete", float(reglages["passage_s"]))
	attaques._jouer_son("rugissement", cethiel.global_position + Vector3.UP * 3.0)
	coups.compte = 0
	_collees = 0
	_derniere.clear()
	_regler_les_runes()
	_passer(Temps.FERMER)


# En certains moments, elle les allume elle-même, même contre l'épée.
func _regler_les_runes() -> void:
	var runes: Node = cethiel.get_node_or_null("Runes") if is_instance_valid(cethiel) else null
	if runes != null:
		runes.seules_s = float(moments.fiche().get("runes_s", 0.0)) if mene_cethiel() else 0.0


func corps(qui: String) -> Node3D:
	return cethiel if qui == "cethiel" else combat.cible


## Ce dragon peut-il recevoir un coup de l'autre ?
func est_la(qui: String) -> bool:
	if qui == "cethiel":
		return is_instance_valid(cethiel) and cethiel.est_vivant() and cethiel.en_combat() \
				and cethiel.phase != cethiel.Phase.RELEVE and not Coulisses.y_est(cethiel)
	return not _retire and combat.situation == combat.Situation.VIVANT and is_instance_valid(combat.cible) \
			and not Coulisses.y_est(combat)


func noter(message: String) -> void:
	get_node("/root/Debug").noter("duel", message)


# --- Vorndrak posé ---------------------------------------------------------------------

## Où tombe son prochain piqué. Seul, il vise là où le joueur va : posé sous ses pieds, le
## rond était quitté bien avant l'impact par quiconque courait.
func ou_piquer() -> Vector3:
	if point_du_pique != null:
		return point_du_pique
	var fiche: Dictionary = reglages["vorndrak"]["pique_en_route"]
	return joueur.global_position + (Vector3.ZERO if _a_deux else course.avance(fiche["avance_s"], reglages["visee"]["avance_max_m"]))


## Sa vie ne descend pas sous ce nombre : il ne meurt ni posé, ni le temps de s'envoler, ni
## avant Cethiel (il s'est retiré, voir _se_retirer()).
func plancher_de_vorndrak() -> int:
	return 1 if attaques.phase in [attaques.Phase.AU_SOL, attaques.Phase.REMONTEE] or not _cethiel_vaincue() else 0


func _cethiel_vaincue() -> bool:
	var evenement := get_tree().get_first_node_in_group("evenement_manche")
	return is_instance_valid(cethiel) and not cethiel.est_vivant() or evenement != null and evenement._boss_vaincu()


# Posé, à bout de vie : il s'arrache du sol avec un cri. C'est en l'air qu'il doit mourir.
func _s_arracher_du_sol() -> void:
	if attaques.phase != attaques.Phase.AU_SOL or not is_instance_valid(combat.cible) or not _a_bout() \
			or attaques._temps >= float(attaques.reglages["pique"]["au_sol_s"]):
		return
	attaques._temps = float(attaques.reglages["pique"]["au_sol_s"])  # il décolle à cette image
	attaques._jouer_son("rugissement", attaques._dragon.corps().global_position)
	noter("Vorndrak s'arrache du sol")


func _a_bout() -> bool:
	var vie: Personnage = combat.cible.personnage
	return vie.obtenir_pv() <= float(reglages["duel_en_vol"]["envol_part"]) * vie.obtenir_pv_max()


## À bout de vie avant Cethiel : il se retire au loin, blessé, hors de portée. Elle continue
## seule, furieuse (moments_dragons.gd), et il revient à sa mort, avec la vie qui lui reste.
func retire() -> bool:
	return _retire


## Cethiel se bat sans lui : il s'est retiré, ou il est mort (/kill).
func seule() -> bool:
	return est_la("cethiel") and (_retire or combat.situation != combat.Situation.VIVANT)


## C'est ici que Cethiel est menée, avec lui ou seule.
func mene_cethiel() -> bool:
	return _a_deux or seule()


# En partant, il rase la tête du héros, puis remonte. Le chemin est cherché libre d'îles et de
# ponts ; s'il n'y en a pas, il part tout droit, comme avant.
func _preparer_le_passage() -> void:
	_passage = {}
	var fiche: Dictionary = reglages["retrait"]["passage"]
	var corps: Node3D = attaques._dragon.corps()
	var ici := corps.global_position
	var dessus := joueur.global_position + Vector3.UP * float(fiche["au_dessus_m"])
	var fuite := (dessus - ici) * Vector3(1, 0, 1)
	fuite = fuite.normalized() if fuite.length() > 0.5 else corps.global_basis.z.slide(Vector3.UP).normalized()
	var la_bas: Vector3 = joueur.global_position + attaques._dragon.place_sur_le_cercle() + Vector3.UP * float(attaques._dragon.hauteur) + _au_large
	for angle: float in fiche["angles_deg"]:
		var fin := dessus + fuite.rotated(Vector3.UP, deg_to_rad(angle)) * float(fiche["loin_m"]) + Vector3.UP * float(fiche["remonte_m"])
		if _ciel_libre(ici + Vector3.UP * 2.0, dessus) and _ciel_libre(dessus, fin) and _ciel_libre(fin, la_bas):
			_passage = {"de": ici, "par": dessus * 2.0 - (ici + fin) / 2.0, "a": fin, "pose": corps.global_transform.orthonormalized(), "t": 0.0,
				"duree": (ici.distance_to(dessus) + dessus.distance_to(fin)) / float(fiche["vitesse_m_s"])}
			noter("il passe au-dessus du héros")
			return


# Sur toute la largeur de ses ailes : il ne traverse ni île, ni pont.
func _ciel_libre(depuis: Vector3, vers: Vector3) -> bool:
	var travers := (vers - depuis).cross(Vector3.UP).normalized() * float(reglages["retrait"]["passage"]["aile_m"])
	return [Vector3.ZERO, travers, -travers, travers * 0.5, travers * -0.5].all(func(ecart: Vector3) -> bool:
		return joueur.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(
				depuis + ecart, vers + ecart, Calques.OBSTACLES, [joueur.get_rid()])).is_empty())


# Une courbe qui passe par le point au-dessus du héros. La remontée d'ordinaire
# (dragon_attaques.gd) attend : elle le mènera ensuite, en douceur, là où il se tient.
func _passer_au_dessus(delta: float) -> void:
	if _passage.is_empty():
		return
	_passage["t"] += delta
	var part: float = minf(_passage["t"] / _passage["duree"], 1.0)
	var ou: Vector3 = _passage["de"].lerp(_passage["par"], part).lerp(_passage["par"].lerp(_passage["a"], part), part)
	var sens: Vector3 = _passage["par"].lerp(_passage["a"], part) - _passage["de"].lerp(_passage["par"], part)
	var cap := Basis.looking_at(sens.normalized(), Vector3.UP, true)
	attaques._pose = Transform3D(_passage["pose"].basis.slerp(cap, smoothstep(0.0, 0.5, _passage["t"])), ou)
	attaques._temps = 0.0
	if part >= 1.0 or attaques.phase != attaques.Phase.REMONTEE:
		_passage = {}


# Où il se tient, retiré : là où rien, ni île, ni pont, ni tour, ne le cache au joueur. Un peu
# de marge autour de lui ; à égalité, le plus près de là où il est déjà. [param en_partant] : à
# l'opposé, il passe au-dessus du joueur pour y aller.
func _ciel_degage(en_partant := false) -> Vector3:
	var fiche: Dictionary = reglages["retrait"]
	var dragon: Node3D = attaques._dragon
	var depuis: Vector3 = dragon.place_sur_le_cercle() + Vector3.UP * float(dragon.hauteur)
	var la: Vector3 = (dragon.corps().global_position - joueur.global_position) * Vector3(1, 0, 1)
	var choisi := Vector3.ZERO
	var meilleur := -INF
	for i in 24:
		var sens := Vector3.FORWARD.rotated(Vector3.UP, i * TAU / 24.0)
		var ecart := sens * float(fiche["loin_m"]) + Vector3.UP * float(fiche["haut_m"])
		var vus := 0
		for autour: Vector3 in [Vector3.ZERO, Vector3.UP * 6.0, sens.cross(Vector3.UP) * 12.0, sens.cross(Vector3.UP) * -12.0]:
			vus += int(_se_voit(joueur.global_position + depuis + ecart + autour))
		var note: float = vus - (((depuis + ecart) * Vector3(1, 0, 1)).normalized().dot(la.normalized()) if en_partant else ecart.distance_to(_au_large) / 1000.0)
		if note > meilleur:
			meilleur = note
			choisi = ecart
	return choisi


func _se_voit(point: Vector3) -> bool:
	return joueur.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(
			joueur.global_position + Vector3.UP * 2.0, point, Calques.OBSTACLES, [joueur.get_rid()])).is_empty()


func _se_retirer(delta: float) -> void:
	var la: bool = combat.situation == combat.Situation.VIVANT and is_instance_valid(combat.cible)
	var fiche: Dictionary = reglages["retrait"]
	if not _retire:
		if la and _a_bout() and not _cethiel_vaincue() \
				and not attaques.phase in [attaques.Phase.PIQUE, attaques.Phase.AU_SOL]:
			attaques.annuler()
			if attaques.phase == attaques.Phase.REPOS:
				# Il posait un mur : il quitte cette pose en douceur, sinon il y resterait.
				attaques._pose = attaques._dragon.corps().global_transform
				attaques._entrer(attaques.Phase.REMONTEE)
			_retire = true
			_retire_s = 0.0
			_au_large = _ciel_degage(true)
			_preparer_le_passage()
			attaques._jouer_son("rugissement", attaques._dragon.corps().global_position)
			noter("Vorndrak se retire, blessé : Cethiel est seule")
			if est_la("cethiel"):
				cethiel.s_enerver()
				_regler_les_runes()
	elif not la or not _a_bout() or _cethiel_vaincue():
		_retire = false
		_passage = {}
		_au_large = Vector3.ZERO
		if la:
			combat.cible.toujours_ciblable = Catalogue.systeme_actif("dragon_toujours_ciblable")
			attaques._attendre_le_depart()
			noter("Vorndrak revient")
	_passer_au_dessus(delta)
	var dragon: Node3D = attaques._dragon
	dragon.sur_place = _retire
	dragon.ecart = dragon.ecart.move_toward(_au_large, float(fiche["vitesse_m_s"]) * delta)
	if not la:
		return
	combat.cible.s_envole = _retire or combat.cible.personnage.obtenir_pv() <= combat.cible.plancher
	if _retire:
		_retire_s += delta
		# Le joueur a bougé, une île passe devant : il change de coin.
		_cache_s = 0.0 if _se_voit(dragon.corps().global_position) else _cache_s + delta
		if _cache_s >= float(fiche["cache_max_s"]):
			_cache_s = 0.0
			_au_large = _ciel_degage()
		vol.saigner()
		# Les coups déjà partis comptent encore ; ensuite, on ne le vise plus.
		if _retire_s >= float(fiche["encore_touchable_s"]) and combat.cible.toujours_ciblable:
			combat.cible.toujours_ciblable = false
			var ciblage := joueur.get_node_or_null("Ciblage")
			if ciblage != null and ciblage.cible_actuelle() == combat.cible:
				ciblage.perdre()


# --- Quand le duel a lieu -----------------------------------------------------------

func _peuvent_se_battre_a_deux() -> bool:
	return est_la("cethiel") and est_la("vorndrak") and attaques.etape_courante() == "boss" \
			and not attaques.suspendu and attaques.reglages["actives"] \
			and joueur.get_node("CombatJoueur").est_vivant() and not VolMJ.en_vol(joueur)


# Cethiel arrive en cours de partie : elle prend ici ses réglages de duel.
func _adopter() -> void:
	if is_instance_valid(cethiel):
		return
	cethiel = null
	for candidat in get_tree().get_nodes_in_group("boss"):
		if candidat is Boss and candidat.is_node_ready():
			cethiel = candidat
			cethiel.duel = self
			cethiel.reglages = _fusion(cethiel.donnees["boss"], reglages["cethiel"])
			cethiel.reglages["niveau_eau"] = Espace.fond_praticable(float(cethiel.reglages["niveau_eau"]))
			cethiel._salve._reglages.merge(reglages["meteorites"], true)
			espace = Espace.new(reglages["espace"], float(cethiel.reglages["niveau_eau"]))
			_espace_bientot = Espace.new(reglages["espace"], float(cethiel.reglages["niveau_eau"]))
			return


func _commencer() -> void:
	noter("Cethiel et Vorndrak se battent ensemble")
	_remettre_les_rochers()
	cethiel.add_to_group(SignesControles.SANS_MOT)  # rien d'écrit au-dessus d'elle ; Vorndrak n'a pas de contrôles
	attaques._prevus.clear()
	espace.mesurer_tout(joueur, _feux(), attaques._horloge)
	_derniere.clear()
	_collees = 0
	_au_loin = 0.0
	moments.reprendre()
	_regler_les_runes()
	_passer(Temps.FERMER)


# Cethiel est tombée, ou le joueur : la place revient, le chemin des îles est libre.
func _arreter() -> void:
	noter("fin du combat à deux")
	_regler_les_runes()
	_prevu.clear()
	coups.tout_oublier()
	if not attaques.suspendu and not _retire:
		attaques._attendre_le_depart()  # il ne plonge pas à l'instant où elle tombe
	_ouverte = 0.0
	_choc = false
	for feu: Arc in _feux():
		feu.eteindre(attaques._horloge, float(reglages["fermer"]["extinction_s"]))


# Les squelettes du bord du lac fuient quand les deux dragons se battent, et ne reviennent
# qu'une fois tout fini : ni pendant la montée, ni pendant le vol.
func _tenir_le_lac_desert(ensemble: bool) -> void:
	var evenement := get_tree().get_first_node_in_group("evenement_manche")
	var engage: bool = ensemble or _lac_desert and evenement != null and evenement._cycle_ouvert()
	if engage == _lac_desert:
		return
	_lac_desert = engage
	var bulle := get_tree().get_first_node_in_group("postes_ennemis")
	if bulle == null or not Catalogue.systeme_actif("lac_deserte"):
		return
	var fiche: Dictionary = reglages["alentours"]
	if engage:
		noter("%d squelettes en vue fuient le lac" % bulle.faire_fuir(
				Vector3(fiche["centre"][0], 0.0, fiche["centre"][1]), float(fiche["rayon_m"]), float(fiche["loin_des_yeux_m"])))
	else:
		bulle.laisser_revenir()
		noter("les squelettes peuvent revenir au lac")


# --- Les trois temps ------------------------------------------------------------------

func _passer(suivant: Temps) -> void:
	temps = suivant
	_depuis = 0.0
	_lancee = false
	_encore = false
	_attend = 0.0
	_combo = ""
	_prevu.clear()
	temps_commence.emit(Temps.keys()[temps])


func _diriger(delta: float) -> void:
	_depuis += delta
	_tenir_la_limite(delta)
	_surveiller_la_distance(delta)
	while not _prevu.is_empty() and _depuis >= _prevu[0][0]:
		(_prevu.pop_front()[1] as Callable).call()
	match temps:
		Temps.FERMER:
			if not _lancee:
				_lancee = true
				if not fermer(_derriere_lui()):
					_depuis = float(reglages["cadence"]["fermer_s"])  # rien à fermer : à elle, tout de suite
			elif _depuis >= float(reglages["cadence"]["fermer_s"]) and _cethiel_libre():
				_passer(Temps.ATTAQUER)
				cethiel.temps = 0.0  # sans pause
		Temps.ATTAQUER:
			if _lancee and not _encore and _depuis >= float(reglages["fermer"]["encore_apres_s"]):
				_encore = true
				if espace.part() > float(reglages["fermer"]["encore_si_part"]):
					fermer()
			if _cethiel_libre() and (_lancee or _depuis > float(reglages["cadence"]["attaque_max_s"])):
				_passer(Temps.ENSEMBLE)
		Temps.ENSEMBLE:
			if not _lancee:
				_lancee = true
				_frapper_ensemble()
			elif not _prevu.is_empty() or not _cethiel_libre():
				_attend = 0.0
			else:
				# Cloué par elle, il peut rester longtemps au sol : le combat ne l'attend pas.
				_attend += delta
				if _vorndrak_libre() or _attend >= float(reglages["cadence"]["attend_s"]):
					_passer(Temps.FERMER)
		Temps.DISPUTE:
			if _depuis >= float(reglages["dispute"]["duree_s"]) and _prevu.is_empty() \
					and cethiel.phase in [cethiel.Phase.PAUSE, cethiel.Phase.DISPUTE]:
				cethiel._pause()
				_passer(Temps.FERMER)


func _surveiller_la_distance(delta: float) -> void:
	if temps == Temps.DISPUTE:
		return
	var fiche: Dictionary = reglages["traque"]
	var avant := traque()
	var loin: bool = cethiel.distance_bord(joueur.global_position) > float(fiche["loin_m"])
	_au_loin = clampf(_au_loin + (delta if loin else -2.0 * delta), 0.0, float(fiche["apres_s"]) + 2.0 * float(fiche["oubli_s"]))
	if traque() and not avant:
		noter("le joueur reste loin : les deux dragons le prennent pour cible")


## Vrai : le joueur est resté loin d'elle trop longtemps.
func traque() -> bool:
	return _au_loin >= float(reglages["traque"]["apres_s"])


# S'il est traqué, le côté où il recule, dans l'axe où elle va charger. Vector3.ZERO :
# rien à y fermer.
func _derriere_lui() -> Vector3:
	if not traque():
		return Vector3.ZERO
	var bientot := joueur.global_position + course.avance(float(reglages["traque"]["mur_avance_s"]), reglages["visee"]["avance_max_m"])
	var vers: Vector3 = attaques._a_plat(bientot - cethiel.global_position).normalized()
	if espace.longueur_vers(vers) < attaques._rayon_du_rang(attaques.rang) + 2.0:
		return Vector3.ZERO
	return vers


func _cethiel_libre() -> bool:
	return cethiel.phase == cethiel.Phase.PAUSE and not cethiel._salve.en_cours() and not griffe()


## Vrai pendant l'annonce d'un coup de griffe : elle ne tourne plus et n'avance plus.
func griffe() -> bool:
	return _griffes.en_cours()


func _vorndrak_libre() -> bool:
	return attaques.phase == attaques.Phase.REPOS or attaques.phase == attaques.Phase.REMONTEE


## Cethiel n'a rien à faire (boss.gd) : elle attaque si c'est son tour, sinon elle
## continue de s'approcher.
func choisir() -> void:
	cethiel._entrer(cethiel.Phase.PAUSE, 0.1)
	# Une salve dorée demande déjà un dash ou une parade : rien d'autre ne part avant l'impact.
	# Non parée, elle étourdit dans runes_boss.gd, _juger_la_doree (CoupDore).
	if _salve_doree_en_cours() or griffe() or cethiel._salve.en_cours() or _a_deux and (temps != Temps.ATTAQUER or _lancee) or not espace.pret:
		return
	if seule() and _rage_dans <= 0.0:
		_charger_de_rage()
	elif _attaquer(moments.garder(_selon_l_espace()), "attaque"):
		_lancee = true


## Seule, elle n'a plus Vorndrak pour ouvrir sa roche : c'est le joueur qui l'ouvre. Elle
## charge loin derrière lui ; s'il l'attire contre un grand rocher, un mur ou la rive, elle
## s'y fracasse et le rocher se brise. Dans le vide, rien ne s'ouvre.
func _charger_de_rage() -> void:
	_rage_dans = float(reglages["rage"]["tous_les_s"])
	_preparer_la_charge()
	_rage = true
	noter("Cethiel, seule : charge rageuse")
	attaque_choisie.emit("charge rageuse")


## Va-t-elle charger de rage d'ici [param secondes] ?
func rage_bientot(secondes: float) -> bool:
	return seule() and (_rage or _rage_dans <= secondes)


## Mètres que son museau ferait dans cette direction avant de se fracasser ; INF : rien.
func jusqu_au_butoir(devant: Vector3, longueur: float) -> float:
	var eau: float = cethiel._avant_l_eau(devant, longueur)
	return minf(_mur_devant(longueur, devant), eau if eau < longueur else INF)


# Le choc : l'écran tremble, la terre et la pierre volent devant elle, et elle titube.
func _montrer_le_fracas() -> void:
	var nez: Vector3 = attaques._sol(cethiel.global_position + cethiel.avant() * cethiel._avant_du_corps() + Vector3.UP * 3.0)
	attaques._secouer(Bulle.distance_a_plat(nez, joueur.global_position))
	Effets.poussiere_ronde(cethiel, 1.0, cethiel._avant_du_corps() + 5.0, 4.0)
	var effets := effets_dragons()
	if effets != null and effets.reglages()["attaques"].has("chute"):
		var eclats: Node3D = effets.annoncer(cethiel, "chute", "cethiel", effets.tour_rond(nez, 4.5), nez, 0.05)
		eclats.frapper()
	if SigneEtourdi.actif():
		SigneEtourdi.montrer(cethiel, float(reglages["rage"]["sonne_s"]))


# Les vrais rochers de la carte qu'elle a brisés reviennent pour le combat suivant, même si
# l'évènement a recréé les deux dragons, et ce nœud avec.
func _remettre_les_rochers() -> void:
	var mineur := get_tree().get_first_node_in_group("mineur")
	for rocher in _brises:
		if mineur != null and is_instance_valid(rocher):
			mineur.remettre(rocher)
	_brises.clear()


# Le rocher qu'elle vient de percuter se fend et ne barre plus le chemin (mineur.gd).
func _briser_le_rocher() -> void:
	var rocher := _butoir as StaticBody3D
	if not is_instance_valid(rocher) or not Arbres.est_un_arbre(rocher, Arbres.ROCHER):
		return
	var mineur := get_tree().get_first_node_in_group("mineur")
	if mineur != null and mineur.renverser(rocher, cethiel.avant(), false):
		if rocher.get_parent() != rochers:  # les siens ne reviennent pas
			_brises.append(rocher)
		noter("un rocher se brise")


# --- Vorndrak ferme ---------------------------------------------------------------------

## Un mur du côté [param vers], sinon du côté le plus ouvert autour du joueur. S'il
## prenait trop de place ou la dernière issue, un ou deux vieux feux s'éteignent pour lui,
## jamais plus : un mur ne rend pas tout le terrain. Faux s'il n'y a rien à fermer.
func fermer(vers := Vector3.ZERO) -> bool:
	var fiche: Dictionary = reglages["fermer"]
	var ou := joueur.global_position
	var feux := _feux()
	feux.sort_custom(func(a: Arc, b: Arc) -> bool: return a.debut < b.debut)
	fermeture = Vector3.ZERO
	for voulu: Vector3 in ([vers, Vector3.ZERO] if vers != Vector3.ZERO else [Vector3.ZERO]):
		for combien in mini(feux.size(), int(fiche["eteint_max"])) + 1:
			espace.relire_les_feux(ou, feux.slice(combien), attaques._horloge)
			fermeture = _cote_a_fermer(voulu)
			if fermeture == Vector3.ZERO:
				continue
			for vieux: Arc in feux.slice(0, combien):
				vieux.eteindre(attaques._horloge, float(fiche["extinction_s"]))
			break
		if fermeture != Vector3.ZERO:
			break
	if fermeture == Vector3.ZERO:
		espace.relire_les_feux(ou, feux, attaques._horloge)
		noter("pas de mur : la place est déjà prise, %d feux" % feux.size())
		return false
	var pose: bool = attaques.lancer_mur()
	noter("mur de feu à %d°, place libre %d %%, %d feux" % [roundi(rad_to_deg(atan2(fermeture.x, fermeture.z))),
			roundi(espace.part() * 100.0), _feux().size()] if pose else "pas de mur : aucun sol où le poser")
	fermeture = Vector3.ZERO
	if pose and joueur.global_position.y < float(cethiel.reglages["niveau_eau"]) and Catalogue.systeme_actif("eau_qui_bout"):
		noter("l'eau du lac bout autour du joueur")
	return pose


# Un côté où un mur tient dans la limite et laisse des issues, avec les feux que l'espace
# vient de lire : [param voulu] ou, s'il est nul, le plus ouvert. Vector3.ZERO : aucun.
func _cote_a_fermer(voulu: Vector3) -> Vector3:
	var fiche: Dictionary = reglages["fermer"]
	var demi: float = fiche["demi_angle_deg"]
	var rayon: float = attaques._rayon_du_rang(attaques.rang)
	var cotes: Array[Vector3] = [voulu]
	if voulu == Vector3.ZERO:
		cotes = espace.ouvertures(demi, cethiel.global_position - joueur.global_position, fiche["garde_deg"], fiche["ouverture_min_m"])
	var deja: float = espace.part_brulee()
	for cote in cotes:
		var apres: float = espace.part_brulee(cote, demi, rayon)
		if apres <= float(fiche["brule_max"]) and (voulu != Vector3.ZERO or apres - deja >= float(fiche["gain_min"])) \
				and espace.sorties(fiche["sortie_m"], cote, demi) >= int(fiche["sorties_min"]):
			return cote
	return Vector3.ZERO


## Un feu va s'allumer à [param allumage] : [param nouveau], déjà dessiné. Tant qu'il est
## annoncé, un mur suit le joueur ; la place se compte donc quand il se fige, avec ce mur-là,
## l'eau et les autres feux, d'où le joueur est et de [param ou] il sera, d'après sa course. S'il en prenait trop, de vieux feux s'éteignent maintenant, avant qu'il brûle.
func faire_de_la_place(nouveau: Arc, ou: Vector3, allumage: float) -> void:
	var fiche: Dictionary = reglages["fermer"]
	if not _a_deux or not fiche["prevoir"]:
		return
	var limite: float = fiche["brule_max"]
	var feux := _feux().filter(func(a: Arc) -> bool: return a.actif(allumage))
	var ici := joueur.global_position
	_espace_bientot.mesurer_en(ou, joueur, feux, allumage)
	for tour in int(fiche["eteint_max"]):
		var pire := _pire_part(feux, ici, ou, allumage)
		if pire <= limite:
			return
		var genant: Arc = null
		for feu: Arc in feux:
			if feu == nouveau:
				continue
			var sans := _pire_part(feux.filter(func(a: Arc) -> bool: return a != feu), ici, ou, allumage)
			if sans < pire - 0.01:
				pire = sans
				genant = feu
		if genant == null:
			break
		genant.eteindre(attaques._horloge, float(fiche["extinction_s"]))
		feux.erase(genant)
		noter("place faite avant le prochain feu : un vieux s'éteint, feu %d %% au pire" % roundi(pire * 100.0))
	espace.relire_les_feux(ici, _feux(), attaques._horloge)


# La plus grande part du terrain que ces feux prennent, vue de ses deux places.
func _pire_part(feux: Array, ici: Vector3, bientot: Vector3, heure: float) -> float:
	espace.relire_les_feux(ici, feux, heure)
	_espace_bientot.relire_les_feux(bientot, feux, heure)
	return maxf(espace.part_brulee(), _espace_bientot.part_brulee())


# Le joueur bouge, un piqué laisse ses flammes : ce qui tenait dans la limite à la pose du
# mur peut la dépasser. Si ça dure, un seul feu s'éteint : celui dont le départ rend le plus
# de place. Éteindre le plus vieux ne servait à rien quand le joueur en longeait un autre,
# et ils y passaient tous.
func _tenir_la_limite(delta: float) -> void:
	var fiche: Dictionary = reglages["fermer"]
	_trop += delta
	if espace.part_brulee() <= float(fiche["brule_max"]):
		_trop = 0.0
	elif _trop >= float(fiche["brule_max_s"]):
		_trop = 0.0
		var ou := joueur.global_position
		var feux := _feux()
		if fiche["prevoir"]:  # ceux qui ne sont qu'annoncés ont leur calcul : faire_de_la_place()
			feux = feux.filter(func(a: Arc) -> bool: return a.debut <= attaques._horloge)
			espace.relire_les_feux(ou, feux, attaques._horloge)
			if espace.part_brulee() <= float(fiche["brule_max"]):
				espace.relire_les_feux(ou, _feux(), attaques._horloge)
				_trop = -0.1  # rien de grave : on regarde de nouveau dans un dixième de seconde
				return
		var genant: Arc = null
		espace.relire_les_feux(ou, feux, attaques._horloge)
		var reste: float = espace.part_brulee() - 0.01  # un feu qui n'y est pour rien reste
		for feu: Arc in feux:
			if feu.debut > attaques._horloge:
				continue  # seulement annoncé
			espace.relire_les_feux(ou, feux.filter(func(a: Arc) -> bool: return a != feu), attaques._horloge)
			if espace.part_brulee() < reste:
				reste = espace.part_brulee()
				genant = feu
		if genant != null:
			genant.eteindre(attaques._horloge, float(fiche["extinction_s"]))
			espace.relire_les_feux(ou, _feux(), attaques._horloge)
			corrections += 1
			noter("trop de feu : celui qui ferme le plus s'éteint, place libre %d %%, feu %d %%" % [
					roundi(espace.part() * 100.0), roundi(reste * 100.0)])
		espace.relire_les_feux(ou, _feux(), attaques._horloge)


## Un mur ou les flammes d'un piqué, là où le fond est à [param fond] : dans l'eau trop
## profonde pour Cethiel, l'eau bout au lieu de les éteindre. Le lac n'est donc pas un abri.
## Les gués, eux, restent sans feu.
func l_eau_bout(fond: float) -> bool:
	return _a_deux and Catalogue.systeme_actif("eau_qui_bout") and fond < float(cethiel.reglages["niveau_eau"])


func duree_des_murs() -> float:
	return reglages["fermer"]["duree_s"]


# Vrai si le piqué part. [param ou] : son point d'impact ; null : là où est le joueur.
func _piquer(ou: Variant = null) -> bool:
	if not _vorndrak_libre():
		return false
	if attaques.phase == attaques.Phase.REMONTEE:
		attaques._finir()
	attaques.reglages["pique"] = _pique_du_duel
	if ou == null and traque():
		var pas := course.avance(float(reglages["traque"]["pique_avance_s"]), reglages["visee"]["avance_max_m"])
		ou = joueur.global_position + pas.limit_length(maxf(espace.longueur_vers(pas) - 1.0, 0.0))
	point_du_pique = ou
	attaques.lancer_pique()
	point_du_pique = null
	return attaques.genre == "pique"


func _feux() -> Array:
	return (attaques.arcs + attaques.flaques).filter(func(a: Arc) -> bool: return a.actif(attaques._horloge))


# --- Cethiel choisit ---------------------------------------------------------------------

# Ses attaques, de la meilleure à la moins bonne, selon la distance et la place autour
# du joueur.
func _selon_l_espace() -> Array:
	var fiche: Dictionary = reglages["choix"]
	var bord: float = cethiel.distance_bord(joueur.global_position)
	if cethiel._perche:
		return ["souffle", "souffle long"]
	if bord <= float(fiche["contact_m"]):
		_collees += 1
		if _collees > int(moments.fiche()["percee_apres"]):
			return ["percée", "coup de pied", "souffle"]
		return ["coup de pied", "souffle"]
	_collees = 0
	if traque() and _couloir_de_charge():
		return ["charge"]  # à chaque fois : c'est elle qui l'empêche de tirer tranquille, et qui s'ouvre
	if espace.part() < float(fiche["poche_part"]):
		return ["souffle", "souffle long", "météorites"]
	if bord > float(fiche["loin_m"]) or traque():
		return ["charge", "souffle long", "météorites"] if _couloir_de_charge() else ["météorites", "souffle long"]
	return ["souffle long", "charge", "souffle"] if _couloir_de_charge() else ["souffle", "souffle long"]


# Lance la première qui soit possible, jamais deux fois de suite la même si une autre
# l'est aussi. Faux si aucune ne l'est.
func _attaquer(possibles: Array, usage: String) -> bool:
	var derniere: String = _derniere.get(usage, "")
	var ordre := possibles.filter(func(nom: String) -> bool: return nom != derniere)
	if derniere in possibles:
		ordre.append(derniere)
	for nom: String in ordre:
		if not _lancer(nom):
			continue
		_derniere[usage] = nom
		attaque_choisie.emit(nom)
		noter("Cethiel : %s, à %.0f m, place libre %d %%" % [nom,
				cethiel.distance_bord(joueur.global_position), roundi(espace.part() * 100.0)])
		return true
	return false


func _lancer(nom: String) -> bool:
	match nom:
		"souffle":
			return _souffler("souffle")
		"souffle long":
			return _souffler("souffle_long")
		"météorites":
			return cethiel._salve.lancer()
		"charge":
			if not _couloir_de_charge():
				return false
			_preparer_la_charge()
		"percée":
			var vers := _choisir_la_percee()
			if vers == Vector3.ZERO:
				return false
			_preparer_la_charge()
			_percee = cethiel.global_position + vers
			_collees = 0
		"coup de pied":
			cethiel.preparer_coup_de_pied()
	return true


func _souffler(variante: String) -> bool:
	var fiche: Dictionary = reglages["cethiel"][variante]
	var loin := Bulle.distance_a_plat(cethiel.global_position, _but().global_position)
	if loin > float(fiche["portee"]) * float(reglages["choix"]["part_du_souffle"]) \
			or not en_dispute() and not cethiel._perche and not cethiel._voit_le_joueur():
		return false
	cethiel._annuler_attaque()
	cethiel.reglages["souffle"] = fiche
	var duree := _duree(variante)
	cethiel._entrer(cethiel.Phase.RECUL, duree)
	cethiel._geste("recul_tete", duree)
	return true


func _preparer_la_charge() -> void:
	cethiel._annuler_attaque()
	_choc = false
	_rage = false
	_percee = null
	var duree := _duree("charge")
	cethiel._entrer(cethiel.Phase.BALANCE, duree)
	cethiel._geste("balance_tete", duree)


# Le long couloir par où elle quitte un joueur collé à elle : sur lui et à travers un feu
# si c'est possible. Vector3.ZERO : aucun d'assez long.
func _choisir_la_percee() -> Vector3:
	var fiche: Dictionary = reglages["choix"]
	var ici := cethiel.global_position
	var lui: Vector3 = attaques._a_plat(joueur.global_position - ici).normalized()
	var museau: float = cethiel._avant_du_corps()
	var choisi := Vector3.ZERO
	var meilleur := 0.0
	for i in espace.directions:
		var sens := espace.sens(i)
		var longueur: float = cethiel._avant_l_eau(sens, float(fiche["percee_max_m"]))
		while longueur >= float(fiche["percee_min_m"]) and not cethiel._va_tout_droit(sens, longueur):
			longueur -= 4.0
		if longueur < float(fiche["percee_min_m"]):
			continue
		var note := longueur + 8.0 * sens.dot(lui)
		if espace.jusqu_au_feu(ici, sens, _feux(), attaques._horloge) < longueur:
			note += 8.0
		if note > meilleur:
			meilleur = note
			choisi = sens * (museau + longueur)
	return choisi


# Du premier geste au coup.
func _duree(variante: String) -> float:
	return float(reglages["vise"][variante]["vise_s"]) + float(reglages["vise"][variante]["annonce_s"])


# Rien entre elle et lui, sur toute sa largeur. Il peut avoir un rocher dans le dos :
# c'est même ainsi qu'il l'y attire.
func _couloir_de_charge() -> bool:
	if cethiel._perche or not cethiel._voit_le_joueur():
		return false
	var vers: Vector3 = attaques._a_plat(joueur.global_position - cethiel.global_position)
	var trajet := vers.length() - float(cethiel._avant_du_corps())
	# Un muret, ou un coin de mur contre son flanc : elle le voit, mais ne peut pas prendre son élan.
	return trajet > 0.0 and _mur_devant(trajet - 0.5, vers.normalized()) >= trajet - 0.5 \
			and cethiel._avant_l_eau(vers.normalized(), trajet) >= trajet \
			and cethiel._va_tout_droit(vers.normalized(), maxf(trajet - cethiel.rayon_corps, 0.1))


# --- Elle vise où il va -------------------------------------------------------------------

## À chaque image de sa préparation : elle suit celui qu'elle vise, puis se fige et la
## zone paraît. Ensuite, elle ne tourne plus.
func viser(delta: float) -> void:
	if cethiel._zone != null:
		return
	var charge: bool = cethiel.phase == cethiel.Phase.BALANCE
	var variante := "charge" if charge else _variante_du_souffle()
	var vers: Vector3 = _ou_viser(charge) - cethiel.global_position
	if cethiel.temps > float(reglages["vise"][variante]["annonce_s"]):
		cethiel._tourner_vers(vers, delta)
	elif charge:
		_figer_la_charge(attaques._a_plat(vers).length())
	else:
		_figer_le_souffle()


func _variante_du_souffle() -> String:
	return "souffle_long" if cethiel.reglages["souffle"]["portee"] == reglages["cethiel"]["souffle_long"]["portee"] \
			else "souffle"


# Où il sera quand le coup l'atteindra, s'il continue comme ça.
func _ou_viser(charge: bool) -> Vector3:
	if charge and _percee != null:
		return _percee
	if _but() != joueur:
		return _but().global_position
	var loin := Bulle.distance_a_plat(cethiel.global_position, joueur.global_position)
	var trajet: float = loin / (cethiel.vitesse * float(cethiel.reglages["charge"]["multiple_vitesse"])) if charge \
			else cethiel.DUREE_FLAMME * loin / float(cethiel.reglages["souffle"]["portee"])
	return joueur.global_position + course.avance(cethiel.temps + trajet, reglages["visee"]["avance_max_m"])


func _but() -> Node3D:
	return combat.cible if en_dispute() else joueur


func _figer_le_souffle() -> void:
	var souffle: Dictionary = cethiel.reglages["souffle"]
	var centre := cethiel.global_position
	var portee: float = souffle["portee"]
	var demi := deg_to_rad(float(souffle["demi_angle"]))
	var tour := PackedVector3Array([centre])
	for i in 25:
		var sens: Vector3 = cethiel.avant().rotated(Vector3.UP, lerpf(-demi, demi, i / 24.0))
		# Le même rayon que celui qui dit qui est touché (boss.gd, dans_le_souffle).
		var haut := centre + Vector3.UP * 2.0
		var mur := Effets._rayon(cethiel, haut, haut + sens * portee)
		tour.append(centre + sens * (portee if mur.is_empty() else Bulle.distance_a_plat(centre, mur["position"])))
	cethiel._zone = annoncer(_variante_du_souffle(), tour, cethiel.temps,
			{"gueule": cethiel._gueule, "arrive_s": cethiel.DUREE_FLAMME, "souffle_s": souffle["duree"]})


# Jusqu'un peu après lui, ou jusqu'au mur s'il y en a un sur la course.
func _figer_la_charge(loin: float) -> void:
	var charge: Dictionary = cethiel.reglages["charge"]
	var voulue := maxf(float(charge["distance_min"]), loin + float(charge["depassement"]))
	if _rage:
		voulue = maxf(voulue, loin + float(reglages["rage"]["depasse_m"]))
	elif _percee != null:
		voulue = loin - cethiel._avant_du_corps()
		_percee = null
	elif traque() or moments.fiche().get("traverse", false):
		# Jusqu'au bout du feu qui brûle derrière lui.
		var feu := espace.jusqu_au_feu(cethiel.global_position + cethiel.avant() * loin, cethiel.avant(), _feux(), attaques._horloge)
		if feu <= float(reglages["traque"]["traverse_m"]):
			voulue = maxf(voulue, loin + feu + float(reglages["vorndrak"]["mur_boss"]["largeur_m"]))
	var jusqu_au_mur := _mur_devant(voulue)
	_choc = jusqu_au_mur < voulue and jusqu_au_mur >= float(reglages["roche"]["elan_m"]) and cethiel._avant_l_eau(cethiel.avant(), jusqu_au_mur) >= jusqu_au_mur
	if _rage and not _choc:
		# La rive l'arrête comme un mur.
		var rive: float = cethiel._avant_l_eau(cethiel.avant(), voulue)
		if rive < minf(voulue, jusqu_au_mur) and rive >= float(reglages["roche"]["elan_m"]):
			_choc = true
			jusqu_au_mur = rive
			_dernier_mur = null
	_butoir = _dernier_mur if _choc else null
	cethiel._longueur = jusqu_au_mur if _choc else minf(cethiel._course_libre(voulue), jusqu_au_mur)
	noter("charge de %.0f m, premier feu à %.0f m%s" % [cethiel._longueur, maxf(espace.jusqu_au_feu(cethiel.global_position,
			cethiel.avant(), _feux(), attaques._horloge) - cethiel._avant_du_corps(), 0.0), (", jusqu'à un mur" if _butoir != null else ", jusqu'à la rive") if _choc else ""])
	var cote: Vector3 = cethiel.avant().cross(Vector3.UP).normalized() * cethiel._demi_couloir()
	var depart: Vector3 = cethiel.global_position + cethiel.avant() * cethiel._avant_du_corps()
	var bout: Vector3 = depart + cethiel.avant() * cethiel._longueur
	cethiel._zone = annoncer("charge", PackedVector3Array([depart - cote, depart + cote, bout + cote, bout - cote]),
			cethiel.temps, {"depart_m": cethiel._avant_du_corps(),
			"course_s": cethiel._longueur / (cethiel.vitesse * float(charge["multiple_vitesse"]))})


# Mètres que son museau peut parcourir avant un rocher ou un mur (INF : aucun).
func _mur_devant(longueur: float, devant: Vector3 = cethiel.avant()) -> float:
	var cote: Vector3 = devant.cross(Vector3.UP).normalized() * cethiel.rayon_corps * 0.8
	var museau: float = cethiel._avant_du_corps()
	var plus_pres := INF
	_dernier_mur = null
	for k: float in [-1.0, 0.0, 1.0]:
		var depart: Vector3 = cethiel.global_position + Vector3.UP * 1.5 + cote * k
		var mur := Effets._rayon(cethiel, depart, depart + devant * (museau + longueur))
		if not mur.is_empty() and mur["normal"].y < Espace.MARCHABLE:
			var loin := maxf(Bulle.distance_a_plat(depart, mur["position"]) - museau, 0.0)
			if loin < plus_pres:
				plus_pres = loin
				_dernier_mur = mur["collider"]
	return plus_pres


## La zone d'une attaque de Cethiel, au bord exact de ce qui blesse. Le dessin en relief
## vient d'effets_dragons.gd ; sans lui, un mince liseré de braise.
## [param centre] : d'où le sol se fend ; sans lui, de Cethiel.
func annoncer(attaque: String, tour: PackedVector3Array, duree: float, plus := {}, centre := Vector3.INF) -> Node3D:
	var effets := effets_dragons()
	if effets != null:
		var connues: Dictionary = effets.reglages()["attaques"]
		var cle := attaque if connues.has(attaque) else attaque.trim_suffix("_long")
		if connues.has(cle) and connues[cle].has("scene"):
			return effets.annoncer(cethiel, cle, "cethiel", tour, centre if centre.is_finite() else cethiel.global_position, duree, plus)
	# Un point tous les deux mètres : le liseré suit le relief.
	var points := PackedVector3Array()
	for i in tour.size():
		var suivant := tour[(i + 1) % tour.size()]
		var pas := maxi(ceili(tour[i].distance_to(suivant) / 2.0), 1)
		for k in pas:
			points.append(tour[i].lerp(suivant, float(k) / pas))
	return Effets.lisere(cethiel, points, 0.3, BRAISE, attaques.RECHERCHE_SOL)


## Les dessins en relief (scripts/effets_dragons/), ou null s'ils manquent ou sont éteints.
func effets_dragons(methode := "annoncer") -> GDScript:
	if not ResourceLoader.exists(EFFETS_DRAGONS) or not Catalogue.systeme_actif("effets_dragons"):
		return null
	var effets: GDScript = load(EFFETS_DRAGONS)
	return effets if effets.get_script_method_list().any(func(m: Dictionary) -> bool: return m["name"] == methode) else null


## Après le coup de pied (boss.gd) : le souffle, sauf si c'est Vorndrak qui enchaîne.
func apres_le_pied() -> void:
	if _combo == "coup de pied et piqué" or not _souffler("souffle"):
		_reprendre_son_souffle()


func _reprendre_son_souffle() -> void:
	cethiel._entrer(cethiel.Phase.ESSOUFFLE, float(cethiel.reglages["charge"]["essoufflement"]))
	cethiel._geste("essouffle")


## La charge vient de finir (boss.gd). Contre un rocher, elle s'assomme.
func fin_de_charge() -> void:
	var rage := _rage
	_rage = false
	if _choc and rage:
		_choc = false
		attaques._jouer_son("dragon_impact", cethiel.global_position)
		ouvrir_la_roche(float(reglages["rage"]["ouvre_s"]), "charge rageuse")
		_sonner(float(reglages["rage"]["sonne_s"]))
		coups.se_blesser("cethiel", float(reglages["rage"]["blesse_part"]), "charge rageuse")
		_montrer_le_fracas()
		_briser_le_rocher()
	elif _choc:
		_choc = false
		attaques._jouer_son("dragon_impact", cethiel.global_position)
		ouvrir_la_roche(float(reglages["roche"]["choc_ouvre_s"]), "charge dans un mur")
		_sonner(float(reglages["roche"]["choc_s"]))
		_passer(Temps.FERMER)  # sans pause : il ferme pendant qu'on la frappe


# --- Ensemble ---------------------------------------------------------------------------------

# Leur coup à deux, choisi comme le reste : selon la place et la distance.
func _frapper_ensemble() -> void:
	var fiche: Dictionary = reglages["choix"]
	var bord: float = cethiel.distance_bord(joueur.global_position)
	var loin: bool = bord > float(fiche["loin_m"]) or traque()
	var possibles := ["piqué puis Cethiel", "souffle et piqué"]
	if bord <= float(fiche["contact_m"]):
		possibles = ["coup de pied et piqué", "piqué puis Cethiel"]
	elif espace.part() < float(fiche["poche_part"]):
		possibles = ["souffle et piqué", "piqué puis Cethiel"]
	elif loin:
		possibles = ["mur et charge" if _couloir_de_charge() else "météorites et mur", "piqué puis Cethiel"]
	# Ceux-là se jouent à toute distance.
	possibles += ["mur et souffle", "météorites et mur", "double charge", "percée et piqué", "météorites et souffle"]
	if _couloir_de_charge():
		possibles.append("mur et charge")
	_combo = moments.coup_a_deux(possibles, _derniere.get("ensemble", ""))
	_derniere["ensemble"] = _combo
	attaque_choisie.emit("ensemble : " + _combo)
	noter("ensemble : %s, à %.0f m, place libre %d %%" % [_combo, bord, roundi(espace.part() * 100.0)])
	var ecarts: Dictionary = reglages["ensemble"]
	var pique: float = _pique_du_duel["annonce_s"]
	var impact := 0.0  # quand tombe le piqué
	match _combo:
		"coup de pied et piqué":
			cethiel.preparer_coup_de_pied()
			impact = float(cethiel.reglages["pied"]["annonce"]) + float(ecarts["pied_puis_pique_s"])
			_dans(impact - pique, _piquer)
		"souffle et piqué":
			if _souffler("souffle"):
				impact = _duree("souffle") + float(ecarts["souffle_puis_pique_s"])
				_dans(impact - pique, _piquer_la_sortie)
			else:
				impact = pique
				_piquer()
		"mur et charge":
			fermer(_derriere_lui() if traque() else attaques._a_plat(joueur.global_position - cethiel.global_position).normalized())
			_dans(float(reglages["vorndrak"]["mur_boss"]["annonce_s"]) + float(ecarts["mur_puis_charge_s"]) - _duree("charge"),
					_attaquer.bind(["charge", "souffle long", "souffle"], "avec Vorndrak"))
			if traque() and moments.pique():
				impact = float(reglages["vorndrak"]["mur_boss"]["annonce_s"]) + float(ecarts["mur_puis_pique_s"]) + pique
				_dans(impact - pique, _piquer)
		"mur et souffle":
			fermer()
			_dans(float(reglages["vorndrak"]["mur_boss"]["annonce_s"]) + float(ecarts["mur_puis_charge_s"]) - _duree("souffle"),
					_attaquer.bind(["souffle", "souffle long"], "avec Vorndrak"))
		"double charge":
			_attaquer(["charge", "percée", "souffle long"], "avec Vorndrak")
			_quand_libre(float(ecarts["double_charge_s"]), ["charge", "percée", "souffle"])
			_dans(0.5, fermer)
		"percée et piqué":
			if _lancer("percée") or _lancer("charge"):
				impact = _duree("charge") + float(ecarts["percee_puis_pique_s"]) + pique
				_dans(impact - pique, _piquer)
			else:
				impact = pique
				_piquer()
		"météorites et souffle":
			if cethiel._salve.lancer():
				_quand_libre(float(ecarts["meteorites_puis_souffle_s"]), ["souffle long", "souffle", "charge"])
			else:
				_attaquer(["souffle long", "souffle"], "avec Vorndrak")
			_dans(0.5, fermer)
		"météorites et mur":
			if not cethiel._salve.lancer():
				_attaquer(["souffle long", "souffle"], "avec Vorndrak")
			_dans(0.5, fermer)
		"piqué puis Cethiel":
			impact = pique
			_piquer()
	# Assez tard pour que celui qui a esquivé le piqué puisse aussi l'esquiver, elle.
	if impact > 0.0:
		_dans(impact + float(ecarts["apres_pique_s"]) - _duree("souffle"), _enchainer.bind(loin))


# Étourdie par ce même piqué, elle n'enchaîne pas. Occupée ou sans attaque possible, elle
# essaie encore tant qu'il est au sol : sinon plus rien ne menacerait le joueur.
func _enchainer(loin: bool) -> void:
	if _cethiel_libre() and _attaquer(["charge", "souffle long", "souffle"] if loin
			else ["souffle", "souffle long"], "avec Vorndrak"):
		return
	if not _vorndrak_libre():
		_dans(0.2, _enchainer.bind(loin))


# Sa seconde attaque, dès qu'elle a fini la première, et [param apres] secondes de plus.
func _quand_libre(apres: float, voulues: Array) -> void:
	_dans(0.3, func() -> void:
		if not _cethiel_libre():
			_quand_libre(apres, voulues)
		else:
			_dans(apres, func() -> void:
				if _cethiel_libre():
					_attaquer(voulues, "avec Vorndrak")))


func _dans(secondes: float, faire: Callable) -> void:
	_prevu.append([_depuis + maxf(secondes, 0.0), faire])
	_prevu.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])


# Le piqué tombe dans le seul couloir que le souffle laisse, s'il reste une issue.
func _piquer_la_sortie() -> void:
	var souffle: Dictionary = cethiel.reglages["souffle"]
	var axe: Vector3 = cethiel.avant()
	var ou := joueur.global_position
	var dans_le_cone := func(p: Vector3) -> bool:
		var vers: Vector3 = attaques._a_plat(p - cethiel.global_position)
		return vers.length() < float(souffle["portee"]) and rad_to_deg(axe.angle_to(vers)) < float(souffle["demi_angle"])
	var choisi := ou
	var longueur := 0.0
	for i in espace.directions:
		var loin := minf(espace.libre[i] - 1.0, float(reglages["ensemble"]["couloir_m"]))
		if loin > longueur and not dans_le_cone.call(ou + espace.sens(i) * loin):
			longueur = loin
			choisi = ou + espace.sens(i) * loin
	var dans_le_rond := func(p: Vector3) -> bool:
		return Bulle.distance_a_plat(p, choisi) < float(_pique_du_duel["rayon_m"])
	if longueur > 0.0 and _reste_une_issue([dans_le_cone, dans_le_rond], _pique_du_duel["annonce_s"]):
		_piquer(choisi)
	else:
		noter("piqué retenu : il n'y aurait plus d'issue")


## Une zone de plus, qui frappera dans [param secondes] : le joueur peut-il encore fuir tout
## ce qui le menace, elle comprise ? Sinon elle doit attendre (runes_boss.gd).
func laisse_une_issue(zone: Callable, secondes: float) -> bool:
	var toutes := _menaces()
	toutes.append([zone, secondes])
	for menace: Array in toutes:
		if not menace[0].call(joueur.global_position):
			continue
		# Ce qui frappe bien après se fuit ensuite.
		var ensemble := toutes.filter(func(z: Array) -> bool: return z[1] < menace[1] + float(reglages["ensemble"]["ensuite_s"]))
		if not _reste_une_issue(ensemble.map(func(z: Array) -> Callable: return z[0]), menace[1]):
			return false
	return true


# Ce qui est annoncé ou frappe en ce moment : [où (Callable), dans combien de secondes].
func _menaces() -> Array:
	var zones := []
	if attaques.genre == "pique" and attaques.phase in [attaques.Phase.ANNONCE, attaques.Phase.PIQUE]:
		var pique: Dictionary = attaques.reglages["pique"]
		var centre: Vector3 = attaques.zone_centre
		zones.append([func(p: Vector3) -> bool: return Bulle.distance_a_plat(p, centre) < float(pique["rayon_m"]),
			float(pique["annonce_s" if attaques.phase == attaques.Phase.ANNONCE else "descente_s"]) - attaques._temps])
	if is_instance_valid(cethiel._zone):
		match cethiel.phase:
			cethiel.Phase.PIED:
				zones.append([cethiel.dans_le_coup_de_pied, cethiel.temps])
			cethiel.Phase.RECUL, cethiel.Phase.SOUFFLE:
				zones.append([cethiel.dans_le_souffle, cethiel.temps if cethiel.phase == cethiel.Phase.RECUL else 0.0])
			cethiel.Phase.BALANCE:
				zones.append([cethiel._fauche.bind(cethiel.global_position, cethiel._longueur), cethiel.temps])
	if griffe():
		zones.append([cethiel.get_node("Griffes").a_portee, _griffes._annonce])
	var salve: Node = cethiel._salve
	for i in range(salve._impacts, salve.zones.size()):
		zones.append([func(p: Vector3) -> bool: return salve.dans_la_zone(i, p),
			float(salve._reglages["annonce"]) + i * float(salve._reglages["intervalle"]) - salve.temps])
	zones.append_array(couvee.menaces())
	for porteur: Variant in [cethiel, combat.cible]:  # sans type : son corps a pu être retiré
		var runes: Node = porteur.get_node_or_null("Runes") if is_instance_valid(porteur) else null
		if runes != null and runes.salve_en_cours() and runes.doree == null:
			zones.append([runes.dans_la_zone, runes._salve_dans])
	return zones


# Peut-il sortir de toutes ces zones en [param secondes], sans passer par un feu ?
func _reste_une_issue(zones: Array, secondes: float) -> bool:
	var ecarts: Dictionary = reglages["ensemble"]
	var atteint := (secondes - float(ecarts["reaction_s"])) * float(ecarts["vitesse_joueur_m_s"])
	for i in espace.directions:
		var loin := 0.0
		while loin <= minf(atteint, espace.libre[i] - 0.5):
			var point := joueur.global_position + espace.sens(i) * loin
			if zones.all(func(zone: Callable) -> bool: return not zone.call(point)):
				return true
			loin += 2.0
	return false


## Ses propres runes, parées par le joueur (runes_boss.gd). Vorndrak y perd une part de sa
## vie même en vol, où les coups de Cethiel ne comptent plus.
func recevoir_ses_runes(qui := "cethiel") -> void:
	if qui == "cethiel":
		coups.toucher_un_dragon("cethiel", "cethiel", "runes renvoyées")
	elif est_la("vorndrak"):
		# Un coup du joueur comme un autre (coup_donne.gd) ; « fois » n'y ajoute rien.
		get_node("/root/Debug").annoncer_coup("parade")
		var part: float = float(coups.fiche("runes renvoyées")["entre_eux"]) / combat.cible.fois
		CoupDonne.porter(combat.cible, roundi(combat.cible.personnage.obtenir_pv_max() * part), false)
		attaques._jouer_son("rugissement", combat.cible.global_position)
		noter("Vorndrak reçoit ses propres runes")


## Ce qui va frapper le joueur, runes à part : [dans combien de secondes, imparable].
func menaces_a_venir() -> Array:
	var ici := joueur.global_position
	var liste := _menaces().filter(func(z: Array) -> bool: return z[0].call(ici)).map(func(z: Array) -> Array: return [z[1], false])
	for feu: Arc in _feux():
		# Il brûle « delai_mortel_s » après s'être allumé : jusque-là, on peut encore en sortir.
		var delai: float = attaques.reglages["pique"]["flaque"]["delai_mortel_s"] if feu in attaques.flaques \
				else attaques.reglages["mur"]["delai_mortel_s"]
		var mord: float = feu.debut + delai
		if mord > attaques._horloge and feu.menace(ici, mord, 1.0):
			liste.append([mord - attaques._horloge, true])
	return liste


func _salve_doree_en_cours() -> bool:
	for runes: Node in get_tree().get_nodes_in_group(&"runes_boss"):
		if runes.doree != null and runes.salve_en_cours():
			return true
	return false


# --- Les coups qu'ils se donnent -----------------------------------------------------------------

## Celui qui vient d'être touché réagit (coups_dragons.gd).
func reagir(victime: String, fiche: Dictionary) -> void:
	attaques._jouer_son("rugissement", corps(victime).global_position + Vector3.UP * 3.0)
	if victime == "vorndrak":
		if fiche.has("cloue_s") and attaques.est_au_sol():
			attaques.clouer(float(fiche["cloue_s"]))
		return
	if fiche.has("ouvre_s"):
		ouvrir_la_roche(float(fiche["ouvre_s"]), fiche.get("dit", "piqué de Vorndrak"))
	if fiche.has("sonne_s") and not en_dispute():
		_sonner(float(fiche["sonne_s"]))
		_passer(Temps.FERMER)  # sans pause : il ferme pendant qu'on la frappe


func _sonner(duree: float) -> void:
	_rage = false
	cethiel._annuler_attaque()
	cethiel._entrer(cethiel.Phase.SONNEE, duree)
	cethiel._geste("essouffle")
	noter("Cethiel étourdie %.1f s" % duree)


func _sur_dispute() -> void:
	if not _a_deux or not moments.ouvre("dispute"):
		return
	_passer(Temps.DISPUTE)
	noter("dispute de Cethiel et Vorndrak")
	var fiche: Dictionary = reglages["dispute"]
	cethiel._annuler_attaque()
	cethiel._entrer(cethiel.Phase.DISPUTE, float(fiche["duree_s"]))
	cethiel._geste("attente")
	ouvrir_la_roche(float(fiche["duree_s"]), "dispute")
	attaques._jouer_son("rugissement", cethiel.global_position + Vector3.UP * 3.0)
	# Il lui tombe dessus, elle lui crache au visage. Qui reste entre eux prend tout.
	_dans(float(fiche["pique_a_s"]), func() -> void: _piquer(cethiel.global_position))
	_dans(float(fiche["souffle_a_s"]), _souffler.bind("souffle"))


# --- La roche ----------------------------------------------------------------------------------------

## Ce qui reste d'un coup du joueur une fois la roche passée.
func a_travers_la_roche(degats: int) -> int:
	var passe := degats if _ouverte > 0.0 else maxi(roundi(degats * float(moments.fiche()["roche"])), 1)
	return moments.retenir(passe) if mene_cethiel() else passe


## [param pourquoi] : ce qui vient d'arriver. Seul ce que demande le moment ouvre sa roche.
func ouvrir_la_roche(duree: float, pourquoi: String) -> void:
	if couvee.protege():
		noter("roche fermée : le gardien veille, « %s » n'y fait rien" % pourquoi)
		return
	if not moments.ouvre(pourquoi):
		noter("roche fermée : « %s » ne l'ouvre pas en ce moment" % pourquoi)
		return
	duree *= float(moments.fiche()["ouvre_fois"]) if pourquoi != "dispute" else 1.0
	_ouverte = maxf(_ouverte, duree)
	var effets := effets_dragons("ouvrir_la_roche")
	_fentes = effets != null and effets.ouvrir_la_roche(cethiel, "cethiel", _ouverte) != null
	noter("roche de Cethiel ouverte %.1f s : %s" % [duree, pourquoi])
	roche_ouverte.emit(pourquoi)


func est_ouverte() -> bool:
	return _ouverte > 0.0


# Ouverte, la braise sort de son dos.
func _tenir_la_roche(delta: float) -> void:
	_ouverte = maxf(_ouverte - delta, 0.0)
	if _ouverte <= 0.0 or _fentes or not is_instance_valid(cethiel):
		if is_instance_valid(_braise):
			_braise.queue_free()
		_braise = null
		return
	var haut := float(cethiel.hauteur_visee)
	if _braise == null:
		_braise = Node3D.new()
		_braise.name = "Braise"
		for i in 4:
			var feu := (load(FEU) as PackedScene).instantiate() as Node3D
			feu.scale = Vector3.ONE * 4.0
			_braise.add_child(feu)
		var lueur := OmniLight3D.new()
		lueur.light_color = Color(1.0, 0.4, 0.1)
		lueur.light_energy = 5.0
		lueur.omni_range = 12.0
		lueur.position.y = haut
		_braise.add_child(lueur)
		_braise.top_level = true
		add_child(_braise)
	_braise.global_position = cethiel.global_position
	for i in 4:
		(_braise.get_child(i) as Node3D).position = Vector3.UP * haut * 0.7 + cethiel.avant() \
				* lerpf(cethiel.reglages["corps_arriere"], cethiel.reglages["corps_avant"], i / 3.0)


# --- Outils ---------------------------------------------------------------------------------------------

func _agrandir_la_reserve(liste: Array, nombre: int, dessin: String) -> void:
	while liste.size() < nombre:
		var feu := Arc.new()
		if dessin == "mur":
			feu.hauteur = liste[0].hauteur
		if attaques.has_method("_habiller"):
			attaques._habiller(feu, dessin)
		attaques.add_child(feu)
		liste.append(feu)


# Une copie de [param dessous] avec ce que [param dessus] change, à toute profondeur.
static func _fusion(dessous: Dictionary, dessus: Dictionary) -> Dictionary:
	var somme := dessous.duplicate(true)
	for cle in dessus:
		somme[cle] = _fusion(somme[cle], dessus[cle]) if dessus[cle] is Dictionary and somme.get(cle) is Dictionary \
				else dessus[cle]
	return somme

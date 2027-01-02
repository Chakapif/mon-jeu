extends Node3D
## =========================================================================
## main.gd — Raccords entre les éléments de la scène principale
## =========================================================================
## Les enfants sont prêts avant le parent : Player et Hud existent ici.

const SCENE_COFFRES := preload("res://scenes/coffres.tscn")
const VersionJoueurs := preload("res://scripts/livraison/joueurs.gd")
const Butin := preload("res://scripts/butin.gd")
const ButinJoueur := preload("res://scripts/butin_joueur.gd")
const LancerObjets := preload("res://scripts/lancer_objets.gd")
const Bucheron := preload("res://scripts/bucheron.gd")
const ChiffresDegats := preload("res://scripts/chiffres_degats.gd")
const Mineur := preload("res://scripts/mineur.gd")
const Metiers := preload("res://scripts/metiers.gd")
const Curseur := preload("res://scripts/curseur.gd")
const PartieDecouverte := preload("res://scripts/partie_decouverte.gd")
const DegatsRecus := preload("res://scripts/degats_recus.gd")
const AlerteDonnees := preload("res://scripts/alerte_donnees.gd")
const FournisseurJoueur := preload("res://scripts/fournisseur_donnees_personnage_joueur.gd")
const Prechauffage := preload("res://scripts/prechauffage.gd")
const Ouverture := preload("res://scripts/ouverture.gd")
const MenuPause := preload("res://scripts/menu_pause.gd")
const Cartes := preload("res://scripts/cartes.gd")
const Vagues := preload("res://scripts/vagues.gd")
const HorlogeDuMonde := preload("res://scripts/horloge_du_monde.gd")
const GestesBoss := preload("res://scripts/gestes_boss.gd")
const VaguesChateau := preload("res://scripts/vagues_chateau.gd")
const Assaut := preload("res://scripts/assaut.gd")
const ActionsEssai := preload("res://scripts/actions_essai.gd")
const ObstaclesVisibles := preload("res://scripts/obstacles_visibles.gd")
const LongueVue := preload("res://scripts/longue_vue.gd")
const ThemeInterface := preload("res://scripts/theme_interface.gd")
const CarteParchemin := preload("res://scripts/carte_parchemin.gd")
const SuiviQuetes := preload("res://scripts/suivi_quetes.gd")
const BeauxSorts := preload("res://scripts/beaux_sorts/beaux_sorts.gd")
const BoutiqueOnglets := preload("res://scripts/boutique_onglets.gd")
const HorsCarte := preload("res://scripts/hors_carte.gd")
const RetourSur := preload("res://scripts/retour_sur.gd")
const Maquette := preload("res://scripts/maquette.gd")
const ValeursEnDirect := preload("res://scripts/valeurs_en_direct.gd")
const DegatsDeChute := preload("res://scripts/degats_de_chute.gd")
const BarreEffets := preload("res://scripts/barre_effets.gd")
const EcranChoix := preload("res://scripts/ecran_choix.gd")
const CompteurCartes := preload("res://scripts/compteur_cartes.gd")
const BarreAmeliorations := preload("res://scripts/barre_ameliorations.gd")
const ApparenceHeros := preload("res://scripts/apparence_heros.gd")
const LueurDague := preload("res://scripts/lueur_dague.gd")
const JaugeUltime := preload("res://scripts/jauge_ultime.gd")
const RecompenseQuete := preload("res://scripts/recompense_quete.gd")
const CommandesStyles := preload("res://scripts/commandes_styles.gd")
const CommandesSorts := preload("res://scripts/commandes_sorts.gd")
const SignesAdresse := preload("res://scripts/signes_adresse.gd")
const AnnonceSort := preload("res://scripts/annonce_sort.gd")
const Paysage := preload("res://scripts/lieux/paysage.gd")
const MarcheVersLeNord := preload("res://scripts/marche_vers_le_nord.gd")
const Gare := preload("res://scripts/gare.gd")
const Offrandes := preload("res://scripts/offrandes.gd")
const Reveil := preload("res://scripts/reveil.gd")

## Façons de jouer (facons_de_jouer.gd) : le système, et le nœud qui s'y ajoute.
const FACONS := {
	"soldat_du_futur": "res://scripts/soldat/soldat_du_futur.gd",
	"tisseombre": "res://scripts/tisseombre.gd",
}

## "jeu", "essai" ou "jeanzantest" (scripts/cartes.gd). Chaque scène le change.
@export var carte := "jeu"


# Avant tout _ready : les nœuds de la carte lisent un Joueur déjà chargé.
func _enter_tree() -> void:
	if Catalogue.choisir_reglages(Cartes.CARTES[carte]["reglages"]):
		get_node("/root/Joueur").relire_donnees()
		# Ce héros-là date d'avant la partie, lue juste après : il n'a perdu aucun sort.
		get_node("/root/Joueur").talents.perdus = []
	get_node("/root/Sons").ouvrir_la_carte()
	get_node("/root/Sauvegarde").ouvrir_carte(carte)
	get_node("/root/Exemplaires").ouvrir(carte)
	if Catalogue.systeme_actif("boutique_a_onglets"):
		$Boutique.set_script(BoutiqueOnglets)  # avant son _ready
	if Catalogue.systeme_actif("chateau_nord"):
		_changer_de_chateau()  # avant la carte des chemins, et avant ce qui s'y pose
	if PartieDecouverte.en_cours:  # F2 est la liste des chapitres (decouverte_fenetres.gd)
		for panneau: String in ["Essais/PanneauEssais", "PanneauEssais"]:  # le second : au grand siège
			if has_node(panneau):
				get_node(panneau).free()
	VersionJoueurs.retirer_coulisses(self)  # version des joueurs seulement : F1, « À tester »
	if Catalogue.reglage("gros_rochers") <= 0.0 and has_node("Essais/Rochers"):
		$Essais/Rochers.free()  # avant la carte des chemins, qui les contournerait
	Paysage.relever(self)  # d'abord : tout le reste se pose sur ce relief
	if MarcheVersLeNord.actif():
		MarcheVersLeNord.deplacer(self)
		get_node("/root/Debug").noter("carte", "marche vers le Nord : départ en (%.0f ; %.0f)" % [$SpawnPoint.position.x, $SpawnPoint.position.z])
	get_node("/root/Joueur").donner_le_depart()


func _ready() -> void:
	if MarcheVersLeNord.actif():
		MarcheVersLeNord.habiller(self)  # la nature est prête : elle est dans la carte
	if ThemeInterface.actif():
		add_child(ThemeInterface.new())  # en premier : ce qui suit naît déjà habillé
		add_child(CarteParchemin.new(self))
	if Catalogue.systeme_actif("reglages_image"):
		add_child(load("res://scripts/reglages_image.gd").new())
	var premiers_pas: GDScript = load("res://scripts/premiers_pas_panneau.gd")
	if premiers_pas.voulu(carte, get_node("/root/Joueur").personnage.obtenir_niveau()):
		add_child(premiers_pas.new())  # partie neuve : Premiers pas à l'écran, sans « À tester »
	if Catalogue.systeme_actif("affiche_fps"):
		$Minimap.add_child(load("res://scripts/affiche_fps.gd").new())
	$Hud.definir_stats_vitales($Player/StatsVitales)
	$Hud.definir_fournisseur_donnees(FournisseurJoueur.new(get_node("/root/Joueur")))
	$Hud.sort_demande.connect($Player/CombatJoueur.lancer_case)
	$Player/CombatJoueur.recharge_change.connect($Hud.definir_recharge)
	$Player/VolPlane.vol_change.connect($Hud.bloquer_sorts)
	if Catalogue.systeme_actif("arbre_talents"):
		add_child(CommandesSorts.new($Player/CombatJoueur))
	$Hud/Racine/ZoneVitales/BarreVitesse.vol = $Player/VolPlane
	# Les cases reviennent pour le vol de combat et la descente.
	$Player/VolPlane.vol_combat_commence.connect(func(_duree: float) -> void:
		$Hud.bloquer_sorts(false))
	get_node("/root/Joueur").quetes.change.connect($Hud.rafraichir_journal)
	get_node("/root/Joueur").quetes.change.connect($Hud.rafraichir_profil)
	if Catalogue.systeme_actif("suivi_quetes"):
		var suivi := SuiviQuetes.new()
		add_child(suivi)
		suivi.ajouter_source(get_node("/root/Joueur").quetes)
	if Catalogue.systeme_actif("potions_en_plus"):
		add_child(BarreEffets.new(get_node("/root/Joueur").personnage.effets))
	if Catalogue.systeme_actif("petites_fenetres"):
		add_child(load("res://scripts/petites_fenetres.gd").new())
	_raccorder_cartes()
	_raccorder_boutique()
	if Catalogue.systeme_actif("une_seule_fenetre"):
		_une_seule_fenetre()
	if Catalogue.systeme_actif("coffres"):
		_ajouter_au_decor(SCENE_COFFRES.instantiate())
	if Catalogue.systeme_actif("donjon_ouvert"):
		$Chateau/Donjon.add_child(load("res://scenes/donjon_ouvert.tscn").instantiate())
	if Catalogue.systeme_actif("tour_ouverte"):
		$Chateau/Tour_Guet.add_child(load("res://scenes/tour_ouverte.tscn").instantiate())
	if Catalogue.systeme_actif("boss_final"):
		add_child(load("res://scripts/boss_final/ossature/combat_final.gd").new())
	if Catalogue.systeme_actif("gare"):
		Gare.poser(self)  # elle perce un mur : avant ce qui les lit
	if Catalogue.systeme_actif("oeuf_dragon"):
		add_child(load("res://scripts/oeuf_de_la_carte.gd").new())
	if Catalogue.systeme_actif("murs_cassables"):
		add_child(load("res://scripts/murs_cassables.gd").new())
	# Après les murs isolés, qui copient un pan du château encore ordinaire.
	if Catalogue.systeme_actif("chateau_cassable"):
		add_child(load("res://scripts/chateau_cassable.gd").new())
	if Catalogue.systeme_actif("barres_plates") or Catalogue.systeme_actif("noms_au_dessus"):  # barres des ennemis et noms des gens, à plat
		add_child(load("res://scripts/barres_plates.gd").new())
	if Catalogue.systeme_actif("corps_au_sol"):
		add_child(load("res://scripts/corps_au_sol.gd").new())
	if Catalogue.systeme_actif("gestes_lointains"):
		add_child(load("res://scripts/gestes_lointains.gd").new())
	if Catalogue.systeme_actif("loup_compagnon"):
		add_child(load("res://scripts/loup_de_la_carte.gd").new())
	if Catalogue.systeme_actif("decoincer"):
		$Player.add_child(load("res://scripts/decoincer.gd").new())
	if Catalogue.systeme_actif("elephants_guerre"):
		add_child(load("res://scripts/elephants_guerre.gd").new())
	if Catalogue.systeme_actif("particules_hors_de_vue"):
		add_child(load("res://scripts/particules_hors_de_vue.gd").new())
	if load("res://scripts/registre_fantomes.gd").actif():
		add_child(load("res://scripts/fantomes_de_la_carte.gd").new())
	if Catalogue.systeme_actif("galerie"):
		add_child(load("res://scripts/galerie/arene.gd").new())  # avant la carte des chemins
	if Catalogue.systeme_actif("lieu_feux"):
		add_child(load("res://scenes/lieux/feux.tscn").instantiate())
	if Catalogue.systeme_actif("lieu_eglise_noire"):
		add_child(load("res://scenes/lieux/eglise_noire.tscn").instantiate())
	if Catalogue.systeme_actif("lieu_tumulus"):
		add_child(load("res://scenes/lieux/tumulus.tscn").instantiate())
	if Catalogue.systeme_actif("histoire"):  # quêtes 4 à 6 : le phare, la cale, la messe ; carte d'essai seule
		add_child(load("res://scripts/histoire_acte1b/acte1b.gd").new())
	if Catalogue.systeme_actif("lieu_tombe_du_geant"):
		add_child(load("res://scenes/lieux/tombe_du_geant.tscn").instantiate())
	if Catalogue.systeme_actif("lieu_village_abandonne"):
		add_child(load("res://scenes/lieux/village_abandonne.tscn").instantiate())
	if Catalogue.systeme_actif("lieu_champs_des_morts"):  # les squelettes dorment sous terre, carte d'essai
		add_child(load("res://scenes/lieux/champ_des_morts.tscn").instantiate())
	if Catalogue.reglage("obstacles_visibles") > 0.0:
		ObstaclesVisibles.ajuster(self)
	if Catalogue.systeme_actif("beaux_sorts"):
		add_child(BeauxSorts.new())
	load("res://scripts/histoire/histoire.gd").demarrer(self)  # s'en va seul là où elle est éteinte
	if Catalogue.systeme_actif("signes_realistes"):
		add_child(load("res://scripts/signes/premier_dessin.gd").new())
	var butin := ButinJoueur.new()
	add_child(butin)
	butin.configurer($Player, $Hud)
	if Catalogue.systeme_actif("nourriture"):  # manger pour remonter sa vie, carte d'essai
		add_child(load("res://scripts/nourriture/repas.gd").new())
	if Catalogue.systeme_actif(LancerObjets.SYSTEME):
		var lancer := LancerObjets.new()
		add_child(lancer)
		lancer.configurer($Player, $Hud, butin.message)
	if has_node("Gare"):
		_raccorder_gare(butin)
	if has_node("Dialogue"):
		$Dialogue.objet_recu.connect(func(cle: String) -> void:
			var rarete := Catalogue.obtenir_rarete(Catalogue.obtenir_objet(cle)["rarete"])
			butin.message("Reçu : %s (%s)" % [Butin.nom(cle), rarete["nom"]], Color(rarete["couleur"])))
		$Dialogue.argent_recu.connect(func(montant: int) -> void:
			butin.message("Reçu : %s" % Butin.texte_monnaie(montant)))
	for metier: Node in [Bucheron.new(), Mineur.new()]:
		add_child(metier)
		metier.configurer($Player, get_node_or_null("Dialogue"), butin)
	Metiers.installer(self, $Player, get_node_or_null("Dialogue"), butin)
	if Catalogue.systeme_actif("chiffres_degats") or Styles.actif():
		add_child(ChiffresDegats.new())
	if Catalogue.systeme_actif("construction"):
		var construction: Node = load("res://scripts/construction.gd").new()
		construction.configurer($Player, get_node_or_null("Dialogue"), butin)
		add_child(construction)
		if Catalogue.systeme_actif(Maquette.SYSTEME):
			add_child(Maquette.new())  # après la construction, dont elle suit les règles
	if ValeursEnDirect.actif():
		add_child(ValeursEnDirect.new())
	if Catalogue.systeme_actif("longue_vue"):
		LongueVue.poser(self)
	if FACONS.keys().any(Catalogue.systeme_actif):
		var facons: Node = load("res://scripts/facons_de_jouer.gd").new()
		add_child(facons)
		for systeme: String in FACONS.keys().filter(Catalogue.systeme_actif):
			facons.add_child(load(FACONS[systeme]).new())
	if Catalogue.systeme_actif("curseur"):
		var curseur := Curseur.new()
		curseur.name = "Curseur"
		curseur.configurer($Player/Ciblage, butin)
		add_child(curseur)
	if Catalogue.systeme_actif("degats_recus"):
		$Hud.barre_pv.add_child(DegatsRecus.new($Player/StatsVitales))
	if RetourSur.actif():
		add_child(RetourSur.new())  # avant suivre(), qui lui demande une place sûre
	if Catalogue.systeme_actif("pays_du_nord"):  # avant la partie relue : elle peut reprendre là-bas
		add_child(load("res://scripts/monde/pays_voisin.gd").new())
	get_node("/root/Sauvegarde").suivre($Player)
	get_node("/root/Debug").regler_terminal(Catalogue.systeme_actif("terminal"), carte)
	get_node("/root/Debug").regler_porte(ActionsEssai.actif())
	if Catalogue.systeme_actif(HorlogeDuMonde.SYSTEME):  # avant ceux qui l'écoutent
		add_child(HorlogeDuMonde.new())
	if Catalogue.systeme_actif("vagues"):
		var vagues: Node3D = VaguesChateau.new() if Assaut.actif() else Vagues.new()
		vagues.name = "Vagues"
		add_child(vagues)
		if Assaut.actif() and has_node("SuiviQuetes"):
			$SuiviQuetes.ajouter_source(vagues)
		if Catalogue.systeme_actif("geants_vague"):
			vagues.add_child(load("res://scripts/geants_vague.gd").new())
		if Catalogue.systeme_actif(HorlogeDuMonde.SYSTEME) and not Assaut.actif():
			vagues.add_child(load("res://scripts/vague_seule.gd").new(vagues))
		if Catalogue.systeme_actif("etals_pilles"):
			add_child(load("res://scripts/etals_pilles.gd").new())
	if Catalogue.systeme_actif("navire_fantome"):
		add_child(load("res://scripts/navire/navire_fantome.gd").new())
	if Catalogue.systeme_actif("gobelin_voleur"):  # après les vagues : il vient dans l'une d'elles
		add_child(load("res://scripts/gobelin_voleur.gd").new())
	if Catalogue.systeme_actif("gestes_boss"):
		var gestes := GestesBoss.new()
		gestes.name = "GestesBoss"
		add_child(gestes)
	var hors_carte := HorsCarte.new()
	hors_carte.name = "HorsCarte"
	add_child(hors_carte)
	if Catalogue.systeme_actif("necromancien"):  # après les vagues : il vient dans l'une d'elles
		add_child(load("res://scripts/necromanciens.gd").new())
	if Catalogue.systeme_actif("degats_de_chute"):
		var degats_de_chute := DegatsDeChute.new()
		degats_de_chute.name = "DegatsDeChute"
		add_child(degats_de_chute)
	if not Catalogue.lister_erreurs().is_empty():
		add_child(AlerteDonnees.new(Catalogue.lister_erreurs()))
	add_child(Ouverture.new())
	var prechauffage := Prechauffage.new()
	prechauffage.pivot = $Player/CameraPivot
	add_child(prechauffage)
	# En dernier : son Échap passe avant celui des autres.
	add_child(MenuPause.new(carte))
	if Catalogue.systeme_actif("ameliorations"):
		var barre := BarreAmeliorations.new()
		$Hud/Racine.add_child(barre)
		if has_node("SuiviQuetes"):
			barre.pousser($SuiviQuetes.panneau)
		$Hud/Racine.add_child(CompteurCartes.new($Hud))
		add_child(EcranChoix.new())  # après le menu, pour arrêter son Échap
	if Styles.actif():
		_raccorder_les_styles()
	if Catalogue.systeme_actif("esquive_parfaite") or Catalogue.systeme_actif("mise_a_mort"):
		add_child(SignesAdresse.new($Hud, $Player/CombatJoueur))
	if PartieDecouverte.en_cours and Catalogue.systeme_actif(PartieDecouverte.SYSTEME):
		add_child(load("res://scripts/decouverte.gd").new())  # après le menu : F1, F2 et Échap passent par elle


# La Forteresse du Nord prend la place du château : mêmes noms, mêmes emplacements.
func _changer_de_chateau() -> void:
	var ancien := $Chateau
	var nouveau: Node3D = load("res://scenes/chateau_nord.tscn").instantiate()
	nouveau.transform = ancien.transform
	var rang := ancien.get_index()
	ancien.free()
	nouveau.name = "Chateau"
	add_child(nouveau)
	move_child(nouveau, rang)
	# À part : tout ce qui est sous Chateau en est un bâtiment (carte, murs cassables).
	add_child(load("res://scenes/chateau_nord/cour.tscn").instantiate())
	# Les étals changent d'allure, collisions comprises : mêmes noms, mêmes places.
	var marche := get_node_or_null("Essais/Marche")
	if marche != null:
		for vieux in marche.find_children("Etal*", "StaticBody3D", false, false):
			vieux.free()
		var etals: Node = load("res://scenes/chateau_nord/etals.tscn").instantiate()
		for etal in etals.get_children():
			etal.owner = null
			etal.reparent(marche, false)
		etals.free()
	add_child(load("res://scripts/tour_des_remparts.gd").new())  # le tour par le chemin de ronde, au journal
	get_node("/root/Debug").noter("chateau", "Forteresse du Nord en place : %d bâtiments" % nouveau.get_child_count())


# Chevalier, elfe et magicien (#239) : voir styles.gd.
func _raccorder_les_styles() -> void:
	var combat := $Player/CombatJoueur
	$Player.add_child(ApparenceHeros.new())
	$Player.add_child(LueurDague.new())
	$Hud/Racine.add_child(JaugeUltime.new($Hud, combat))
	add_child(RecompenseQuete.new())
	add_child(CommandesStyles.new(combat))
	add_child(AnnonceSort.new($Hud, combat))
	if Catalogue.systeme_actif(Assaut.REVEIL) or Catalogue.systeme_actif("epreuves"):
		add_child(Offrandes.new())
	if Catalogue.systeme_actif(Assaut.REVEIL):
		var reveil := Reveil.new()
		add_child(reveil)
		if Assaut.actif() and has_node("Vagues"):
			reveil.change.connect($Vagues.change.emit)
	combat.pouvoirs.instantanee_change.connect(func(prete: bool) -> void:
		$Hud.faire_briller(0, prete))
	combat.recharge_avancee.connect($Hud.eclairer_la_case)


# Le terminal est posé à la racine : il part avec la carte. Pas quand elle se
# recharge : une phrase en train d'être écrite serait perdue.
func _exit_tree() -> void:
	if not get_node("/root/Sauvegarde").rechargement:
		get_node("/root/Debug").regler_terminal(false)
		get_node("/root/Debug").regler_porte(false)
	get_node("/root/Exemplaires").fermer()  # après Player, qui vient d'écrire la partie


## Un monde (scripts/monde/carte_monde.gd) y met chaque chose à sa place.
func _ajouter_au_decor(ajout: Node3D) -> void:
	add_child(ajout)


## La boutique et les talents du maître d'armes s'ouvrent depuis le dialogue ; un
## seul panneau à la fois.
func _raccorder_boutique() -> void:
	$Dialogue.commerce_demande.connect(func(pnj: Node3D) -> void:
		_noter_les_fermees($Boutique)
		$Hud._fermer_tous_les_panneaux()
		$Carte.fermer()
		$Boutique.ouvrir(pnj))
	$Dialogue.maitre_demande.connect(func(pnj: Node3D) -> void:
		_noter_les_fermees(null)
		$Boutique.fermer()
		$Carte.fermer()
		$Hud.ouvrir_talents_chez(pnj))
	$Hud.panneau_ouvert_change.connect(func() -> void:
		if $Hud.panneau_ouvert != null:
			$Boutique.fermer())
	$Carte.ouverte.connect($Boutique.fermer)


## Le chauffeur ouvre la fenêtre du départ ; une autre fenêtre la ferme.
func _raccorder_gare(butin: ButinJoueur) -> void:
	$Dialogue.chauffeur_demande.connect(func(_pnj: Node3D) -> void:
		_fermer_les_autres(null)
		$Gare.proposer())
	for ouverture: Signal in [$Dialogue.conversation_ouverte, $Carte.ouverte]:
		ouverture.connect($Gare.fenetre.fermer)
	$Dialogue.commerce_demande.connect($Gare.fenetre.fermer.unbind(1))
	$Hud.panneau_ouvert_change.connect(func() -> void:
		if $Hud.panneau_ouvert != null:
			$Gare.fenetre.fermer())
	$Gare.message.connect(butin.message)


## Ouvrir une fenêtre ferme toutes les autres. Le coffre personnel le fait déjà
## pour lui-même (fenetre_coffre.gd).
func _une_seule_fenetre() -> void:
	$Dialogue.conversation_ouverte.connect(_fermer_les_autres.bind($Dialogue))
	$Dialogue.commerce_demande.connect(_fermer_les_autres.bind($Boutique).unbind(1))
	$Dialogue.enchanteur_demande.connect(_fermer_les_autres.bind(null).unbind(1))
	$Dialogue.montreur_demande.connect(_fermer_les_autres.bind(null).unbind(1))
	$Carte.ouverte.connect(_fermer_les_autres.bind($Carte))
	$Hud.panneau_ouvert_change.connect(func() -> void:
		if $Hud.panneau_ouvert != null:
			_fermer_les_autres($Hud))


func _fermer_les_autres(ouverte: Node) -> void:
	_noter_les_fermees(ouverte)
	for fenetre in [$Dialogue, $Boutique, $Carte]:
		if fenetre != ouverte:
			fenetre.fermer()
	if ouverte != $Hud:
		$Hud._fermer_tous_les_panneaux()
	for fenetre in get_tree().get_nodes_in_group("fenetres_ouvertes"):
		if fenetre.has_method("fermer"):
			fenetre.fermer()
		elif ouverte not in [$Carte, $Hud]:  # F1 et F2 : au même endroit de l'écran
			fenetre.basculer()


# Pour le fichier de partie, juste avant de les fermer.
func _noter_les_fermees(ouverte: Node) -> void:
	var noms: Array[String] = []
	if ouverte != $Hud and $Hud.panneau_ouvert != null:
		noms.append($Hud._nom_du_panneau($Hud.panneau_ouvert))
	var autres := {$Dialogue: "conversation", $Boutique: "marchand", $Carte: "carte"}
	for fenetre: Node in autres:
		if fenetre != ouverte and fenetre.panneau.visible:
			noms.append(autres[fenetre])
	if not noms.is_empty():
		get_node("/root/Debug").noter("fenetre", "fermée par une autre : " + ", ".join(noms))


## Minimap et grande carte.
func _raccorder_cartes() -> void:
	var depart := Vector2($SpawnPoint.position.x, $SpawnPoint.position.z)
	# Le centre du château : le milieu de ses éléments.
	var emprise := AABB($Chateau.get_child(0).global_position, Vector3.ZERO)
	for element in $Chateau.get_children():
		emprise = emprise.expand(element.global_position)
	var chateau := Vector2(emprise.get_center().x, emprise.get_center().z)
	$Minimap/ZoneMinimap/Cadre/Bord/Vue.configurer($Player, depart, chateau)
	$Carte.configurer($Player, depart, chateau)

	# Le bouton et la touche de la carte sont dans le HUD.
	if $Hud.has_signal("carte_demandee"):
		$Hud.connect("carte_demandee", $Carte.basculer)
	# Un seul panneau à la fois, carte comprise.
	$Carte.ouverte.connect(func() -> void:
		if $Hud.has_method("_fermer_tous_les_panneaux"):
			$Hud._fermer_tous_les_panneaux())
	for panneau in $Hud/Racine.get_children():
		if panneau is Panel:
			panneau.visibility_changed.connect(func() -> void:
				if panneau.visible:
					$Carte.fermer())

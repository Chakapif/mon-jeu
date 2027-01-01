extends CanvasLayer
## =========================================================================
## hud.gd — Interface de jeu : barres de vie/mana, barre de sorts,
##          boutons + panneaux (journal de quête, sac, profil du personnage)
## =========================================================================
## INTÉGRATION dans scenes/main.tscn (fait par quelqu'un d'autre) :
##   1) Ajouter un ext_resource PackedScene vers "res://scenes/hud.tscn"
##   2) Instancier un nœud enfant de Main avec cette scène (un CanvasLayer
##      s'affiche par-dessus la vue 3D tout seul, peu importe où il est
##      placé dans l'arbre).
##   3) Quand le joueur aura un composant StatsVitales (scripts/stats_vitales.gd) :
##          $Hud.definir_stats_vitales(joueur.get_node("StatsVitales"))
##      Sans cet appel, le HUD garde son StatsVitales interne par défaut
##      (PV/mana pleins), ce qui ne gêne en rien le reste du jeu.
##   4) Quand le vrai modèle de personnage existera :
##          $Hud.definir_fournisseur_donnees(MonVraiFournisseur.new())
##      (contrat détaillé dans fournisseur_donnees_personnage.gd)
##
## CLAVIER (touches PHYSIQUES, donc indépendantes du clavier QWERTZ suisse) :
##   action "inventaire" (B) -> ouvre/ferme le sac
##   action "profil" (C)     -> ouvre/ferme le profil du personnage
##   action "pause" (Échap)  -> ferme tout
##   actions "journal" (J), "carte" (M), "talents" (N) -> journal, carte, talents
##   actions "objet_1" à "objet_6" (Alt + 1 à 6) -> barre d'objets
##   actions "sort_1" à "sort_9" (1 à 9) -> déclenchent les emplacements de la barre de sorts
##                              (autant que la classe a de cases) ; un sort se
##                              glisse d'une case à l'autre, la touche reste à la case
## Le joueur les change dans Options, Touches (touches.gd) ; un bouton de souris aussi.

## Émis quand un emplacement de la barre de sorts est déclenché (clic ou
## chiffre) ET qu'il contient un sort. `index` commence à 0. main.gd le
## relie aux capacités du joueur (combat_joueur.gd).
signal sort_demande(index: int)

## Émis par le bouton Carte et la touche M. La carte s'y abonne ; le HUD ne la
## connaît pas, et sans abonné il ne se passe rien.
signal carte_demandee

## Émis au clic droit sur un objet du sac (clé d'objet, voir butin.gd).
signal objet_utilise(cle: String)

## Émis à Maj + clic droit sur un objet du sac, avec le système « tout_vendre ».
signal protection_demandee(cle: String)

## Émis au clic droit sur un objet porté, dans le profil à 16 emplacements.
signal objet_retire(emplacement: String)

## Émis quand un panneau (journal, sac, profil) s'ouvre : la carte peut se fermer.
signal panneau_ouvert_change

const AffichageMonnaie := preload("res://scripts/affichage_monnaie.gd")
const GrilleSac := preload("res://scripts/grille_sac.gd")
const Sacs := preload("res://scripts/sacs.gd")
const BarreObjets := preload("res://scripts/barre_objets.gd")
const PanneauEquipement := preload("res://scripts/panneau_equipement.gd")
const FenetreEquipement := preload("res://scripts/fenetre_equipement.gd")
const Joueur := preload("res://scripts/joueur.gd")
const ListeCaracteristiques := preload("res://scripts/liste_caracteristiques.gd")
const PanneauTalents := preload("res://scripts/panneau_talents.gd")
const ThemeInterface := preload("res://scripts/theme_interface.gd")
const BoutonTalents := preload("res://scripts/bouton_talents.gd")
const AnnonceTalents := preload("res://scripts/annonce_talents.gd")
const BouchonDonnees := preload("res://scripts/fournisseur_donnees_personnage_bouchon.gd")

## Espace minimal, en pixels, entre la barre de sorts et les boutons.
const MARGE_BARRE_SORTS := 12.0
## Système « barre_au_centre » : ces boutons passent en bas à gauche, et plus rien ne pousse
## la barre des sorts.
const SYSTEME_CENTRE := "barre_au_centre"
const A_GAUCHE := ["BoutonJournal", "BoutonSac", "BoutonProfil"]
## Entre la barre d'objets et celle des sorts.
const ECART_BARRE_OBJETS := 6.0
## Du profil à 16 emplacements ; sa hauteur est celle de la scène.
const LARGEUR_PROFIL_16 := 720.0
const HAUTEUR_PROFIL_CARACTERISTIQUES := 476.0  # sept lignes, puis l'arme, le bouclier et la longue-vue

const NOMS_EMPLACEMENTS_EQUIPEMENT := ["arme", "bouclier", "casque", "torse"]
const LIBELLES_EMPLACEMENTS_EQUIPEMENT := {
	"arme": "Arme",
	"bouclier": "Bouclier",
	"casque": "Casque",
	"torse": "Torse",
}

@onready var stats_vitales: StatsVitales = $Racine/StatsVitalesParDefaut

@onready var barre_pv: ProgressBar = $Racine/ZoneVitales/BarrePV
@onready var etiquette_pv: Label = $Racine/ZoneVitales/BarrePV/EtiquettePV
@onready var barre_mana: ProgressBar = $Racine/ZoneVitales/BarreMana
@onready var etiquette_mana: Label = $Racine/ZoneVitales/BarreMana/EtiquetteMana

@onready var bouton_journal: Button = $Racine/BarreActions/BoutonJournal
@onready var bouton_sac: Button = $Racine/BarreActions/BoutonSac
@onready var bouton_profil: Button = $Racine/BarreActions/BoutonProfil
@onready var bouton_carte: Button = $Racine/BarreActions/BoutonCarte

@onready var panneau_journal: Panel = $Racine/PanneauJournal
@onready var panneau_sac: Panel = $Racine/PanneauSac
@onready var panneau_profil: Panel = $Racine/PanneauProfil

@onready var liste_quetes: VBoxContainer = $Racine/PanneauJournal/Marge/Contenu/ListeQuetes
@onready var grille_objets: GridContainer = $Racine/PanneauSac/Marge/Contenu/GrilleObjets

@onready var etiquette_identite_profil: Label = $Racine/PanneauProfil/Marge/Contenu/EtiquetteIdentite
var _etiquette_titre: Label  # sous le nom, créée au premier titre (_montrer_le_titre)
@onready var etiquette_stats_profil: Label = $Racine/PanneauProfil/Marge/Contenu/EtiquetteStatsVitales
@onready var liste_equipement_profil: VBoxContainer = $Racine/PanneauProfil/Marge/Contenu/ListeEquipement

@onready var barre_sorts: HBoxContainer = $Racine/BarreSorts
@onready var barre_actions: HBoxContainer = $Racine/BarreActions
@onready var barre_experience: Control = $Racine/BarreExperience
## Le reste des boutons, en bas à gauche ; null : ils sont tous dans barre_actions.
var barre_actions_gauche: HBoxContainer = null

@onready var emplacements_sorts: Array[EmplacementSort] = [
	$Racine/BarreSorts/EmplacementSort1,
	$Racine/BarreSorts/EmplacementSort2,
	$Racine/BarreSorts/EmplacementSort3,
	$Racine/BarreSorts/EmplacementSort4,
]

## Source des données "personnage complet" (identité, inventaire, équipement,
## sorts, quêtes - les stats vitales des barres passent par stats_vitales,
## pas par ici). Voir fournisseur_donnees_personnage.gd pour le contrat.
var fournisseur_donnees: FournisseurDonneesPersonnage

## Le bouton et la fenêtre de l'arbre de talents ; null sur une carte sans arbre.
var bouton_talents: Button = null
var panneau_talents: Panel = null
## Le message des sorts à reprendre dans l'arbre (partie d'avant les talents).
var annonce_talents: PanelContainer = null

var _bourse: Control  # en bas à gauche du sac
var _barre_objets: HBoxContainer
var _equipement_montre = null  # celui des lignes du profil, null : pas encore faites

## Les 16 emplacements du profil, ou null sur une carte qui n'en a que quatre.
var panneau_equipement: HBoxContainer = null
## Le héros en 3D et ses quatre objets à la place du profil, ou null (système « fenetre_equipement »).
var fenetre_equipement: FenetreEquipement = null
var _caracteristiques: ListeCaracteristiques = null

## Panneau actuellement ouvert, ou null si aucun.
var panneau_ouvert: Panel = null

## Relectures déjà prévues pour la fin de l'image : plusieurs changements
## d'affilée n'en font qu'une.
var _relectures := {}
var _autre_ressource := false  # montrer_ressource() tient la barre de mana


func _ready() -> void:
	fournisseur_donnees = BouchonDonnees.new()
	$Racine.theme = GrilleSac.theme_des_infobulles()

	stats_vitales.pv_change.connect(_sur_pv_change)
	stats_vitales.mana_change.connect(_sur_mana_change)
	_sur_pv_change(stats_vitales.pv_courants, stats_vitales.pv_max)
	_sur_mana_change(stats_vitales.mana_courante, stats_vitales.mana_max)

	bouton_journal.pressed.connect(_basculer_panneau.bind(panneau_journal))
	bouton_sac.pressed.connect(_basculer_panneau.bind(panneau_sac))
	bouton_profil.pressed.connect(_basculer_panneau.bind(panneau_profil))
	bouton_carte.pressed.connect(_demander_carte)

	for emplacement in emplacements_sorts:
		_relier_case(emplacement)
	for panneau: Panel in [panneau_journal, panneau_sac, panneau_profil]:
		panneau.add_to_group("panneaux")
		ThemeInterface.habiller(panneau, _nom_du_panneau(panneau))

	if Catalogue.systeme_actif(SYSTEME_CENTRE):
		_repartir_les_boutons()
	# La barre est centrée, sauf quand la fenêtre est trop étroite pour ses
	# cases et les boutons : elle se décale alors vers la gauche.
	$Racine.resized.connect(_placer_barre_sorts)
	barre_actions.resized.connect(_placer_barre_sorts)

	grille_objets.utilise.connect(objet_utilise.emit)
	grille_objets.protege_avec_maj = Catalogue.systeme_actif("tout_vendre")
	grille_objets.protection_demandee.connect(protection_demandee.emit)
	_rendre_journal_defilable()
	_ajouter_bourse()
	_ajouter_barre_objets()
	if Catalogue.systeme_actif("equipement_16"):
		_passer_a_16_emplacements()
	elif Catalogue.systeme_actif(FenetreEquipement.SYSTEME):
		fenetre_equipement = FenetreEquipement.new(panneau_profil)
	_fermer_tous_les_panneaux()
	_peupler_barre_sorts()


## Les noms de la barre changent avec l'arme tenue.
func rafraichir_barre() -> void:
	_peupler_barre_sorts()


## --- Point de raccord 1/2 : les PV/mana ---------------------------------

## Remplace le composant StatsVitales par défaut par celui d'un vrai
## personnage (ex. le joueur). À appeler une seule fois, dès que ce
## composant existe ailleurs dans la scène. Rien d'autre à changer ici.
func definir_stats_vitales(nouvelles_stats: StatsVitales) -> void:
	if stats_vitales != null:
		if stats_vitales.pv_change.is_connected(_sur_pv_change):
			stats_vitales.pv_change.disconnect(_sur_pv_change)
		if stats_vitales.mana_change.is_connected(_sur_mana_change):
			stats_vitales.mana_change.disconnect(_sur_mana_change)
	stats_vitales = nouvelles_stats
	stats_vitales.pv_change.connect(_sur_pv_change)
	stats_vitales.mana_change.connect(_sur_mana_change)
	_sur_pv_change(stats_vitales.pv_courants, stats_vitales.pv_max)
	_sur_mana_change(stats_vitales.mana_courante, stats_vitales.mana_max)


## --- Point de raccord 2/2 : inventaire, équipement, sorts, quêtes --------

## Remplace le bouchon de données factices par le vrai modèle de personnage.
## À appeler une seule fois quand ce modèle existe (voir
## fournisseur_donnees_personnage.gd pour le contrat exact).
func definir_fournisseur_donnees(nouveau: FournisseurDonneesPersonnage) -> void:
	fournisseur_donnees = nouveau
	nouveau.profil_change.connect(_prevoir.bind(_relire_panneau.bind(panneau_profil)))
	nouveau.sorts_change.connect(_prevoir.bind(_peupler_barre_sorts))
	nouveau.barre_change.connect(_prevoir.bind(_peupler_barre_objets))
	grille_objets.relier(nouveau.obtenir_sac() if nouveau.has_method("obtenir_sac") else null)
	_peupler_barre_objets()
	_peupler_barre_sorts()
	if Catalogue.systeme_actif("arbre_talents") and nouveau.has_method("obtenir_talents"):
		_ajouter_les_talents(nouveau.obtenir_talents())
	if panneau_ouvert != null:
		_rafraichir_panneau(panneau_ouvert)


func _prevoir(relecture: Callable) -> void:
	if _relectures.has(relecture):
		return
	_relectures[relecture] = true
	_relire.call_deferred(relecture)


func _relire(relecture: Callable) -> void:
	_relectures.erase(relecture)
	relecture.call()


func _relire_panneau(panneau: Panel) -> void:
	if panneau_ouvert == panneau:
		_rafraichir_panneau(panneau)


func _sur_pv_change(pv_courants: int, pv_max: int) -> void:
	barre_pv.max_value = pv_max
	barre_pv.value = pv_courants
	etiquette_pv.text = "%d / %d" % [pv_courants, pv_max]


## La barre de mana montre autre chose (façon de jouer) : un chargeur, une folie. La mana du
## héros n'est pas touchée. À rappeler à chaque changement.
func montrer_ressource(valeur: float, maximum: float, texte: String, couleur: Color) -> void:
	if not _autre_ressource:
		_autre_ressource = true
		var plein := barre_mana.get_theme_stylebox("fill").duplicate()
		if plein is StyleBoxFlat:
			plein.bg_color = couleur
		elif plein is StyleBoxTexture:
			plein.modulate_color = couleur
		barre_mana.add_theme_stylebox_override("fill", plein)
	barre_mana.max_value = maximum
	barre_mana.value = valeur
	etiquette_mana.text = texte


func rendre_la_mana() -> void:
	if not _autre_ressource:
		return
	_autre_ressource = false
	barre_mana.remove_theme_stylebox_override("fill")
	_sur_mana_change(stats_vitales.mana_courante, stats_vitales.mana_max)


func _sur_mana_change(mana_courante: int, mana_max: int) -> void:
	if _autre_ressource:
		return
	barre_mana.max_value = mana_max
	barre_mana.value = mana_courante
	etiquette_mana.text = "%d / %d" % [mana_courante, mana_max]


## --- Panneaux : ouverture/fermeture, un seul à la fois --------------------

## Journal, sac, profil, boutique ou coffre : ce qui passerait par-dessus doit attendre.
func un_panneau_est_ouvert() -> bool:
	return get_tree().get_nodes_in_group("panneaux").any(func(panneau: Control) -> bool: return panneau.is_visible_in_tree())


func _basculer_panneau(panneau: Panel) -> void:
	var etait_ouvert := panneau.visible
	_fermer_tous_les_panneaux()
	if not etait_ouvert:
		_ouvrir_panneau(panneau)


func _ouvrir_panneau(panneau: Panel) -> void:
	panneau.visible = true
	panneau_ouvert = panneau
	_rafraichir_panneau(panneau)
	get_node("/root/Debug").noter("fenetre", "ouverte : " + _nom_du_panneau(panneau))
	panneau_ouvert_change.emit()


func _nom_du_panneau(panneau: Panel) -> String:
	return {panneau_journal: "journal", panneau_sac: "sac", panneau_profil: "profil",
		panneau_talents: "talents"}[panneau]


func _demander_carte() -> void:
	_fermer_tous_les_panneaux()
	carte_demandee.emit()


func _fermer_tous_les_panneaux() -> void:
	panneau_journal.visible = false
	panneau_sac.visible = false
	panneau_profil.visible = false
	if panneau_talents != null:
		panneau_talents.visible = false
	panneau_ouvert = null


func _rafraichir_panneau(panneau: Panel) -> void:
	if panneau == panneau_journal:
		_peupler_journal()
	elif panneau == panneau_sac:
		_peupler_sac()
	elif panneau == panneau_profil:
		_peupler_profil()


# Le bouton prend place dans BarreActions : sans « barre_au_centre », la barre de sorts se décale toute
# seule. La fenêtre se relit elle-même quand elle s'ouvre.
func _ajouter_les_talents(talents: RefCounted) -> void:
	if panneau_talents != null:
		annonce_talents.free()
		panneau_talents.free()
		bouton_talents.free()
	panneau_talents = PanneauTalents.new(talents)
	panneau_talents.modifie.connect(func() -> void: get_node("/root/Sauvegarde").demander_sauvegarde())
	panneau_talents.trop_loin.connect(_fermer_tous_les_panneaux)
	$Racine.add_child(panneau_talents)
	panneau_talents.brancher_la_barre(self, get_node("/root/Joueur").personnage.sorts)
	bouton_talents = BoutonTalents.new(talents, bouton_carte)
	bouton_talents.pressed.connect(_basculer_panneau.bind(panneau_talents))
	barre_actions.add_child(bouton_talents)
	annonce_talents = AnnonceTalents.new(talents, panneau_talents)
	$Racine.add_child(annonce_talents)
	$Racine.move_child(annonce_talents, 0)  # derrière les fenêtres


## La fenêtre des talents, à l'onglet [param branche] ("" : le dernier ouvert). Faux sans arbre.
func ouvrir_talents(branche := "") -> bool:
	if panneau_talents == null:
		return false
	_fermer_tous_les_panneaux()
	_ouvrir_panneau(panneau_talents)
	if branche != "":
		panneau_talents.montrer(branche)
	return true


## La fenêtre des talents, ouverte par le maître d'armes [param pnj].
func ouvrir_talents_chez(pnj: Node3D) -> void:
	if panneau_talents == null:
		return
	_fermer_tous_les_panneaux()
	panneau_talents.aller_chez(pnj)
	_ouvrir_panneau(panneau_talents)


## À appeler quand une quête change (voir main.gd) : un journal ouvert se met
## à jour tout seul.
func rafraichir_journal() -> void:
	if panneau_ouvert == panneau_journal:
		_peupler_journal()


# Plusieurs quêtes ne doivent pas déborder du panneau : la liste défile.
func _rendre_journal_defilable() -> void:
	var defilement := ScrollContainer.new()
	defilement.name = "Defilement"
	defilement.size_flags_vertical = Control.SIZE_EXPAND_FILL
	defilement.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	liste_quetes.get_parent().add_child(defilement)
	liste_quetes.reparent(defilement)
	liste_quetes.size_flags_horizontal = Control.SIZE_EXPAND_FILL


## Le profil affiche la réputation : à jour s'il est ouvert.
func rafraichir_profil() -> void:
	if panneau_ouvert == panneau_profil:
		_peupler_profil()


func _peupler_journal() -> void:
	for enfant in liste_quetes.get_children():
		liste_quetes.remove_child(enfant)
		enfant.queue_free()
	var terminees: Array[Dictionary] = []
	var actives := 0
	var quetes := fournisseur_donnees.obtenir_quetes()
	for quete in quetes:
		if quete.get("etat", "") == "terminée":
			terminees.append(quete)
			continue
		actives += 1
		_ligne_journal(String(quete.get("titre", "?")), 18)
		for cle in ["description", "donneur", "objectif", "recompense", "consigne"]:
			if String(quete.get(cle, "")) != "":
				_ligne_journal(String(quete[cle]))
	if quetes.is_empty():
		_ligne_journal("Aucune quête pour le moment.")
	if not terminees.is_empty():
		_ligne_journal("Terminées", 18)
		for quete in terminees:
			_ligne_journal(String(quete.get("titre", "?")))


func _ligne_journal(texte: String, taille := 0) -> void:
	var etiquette := Label.new()
	etiquette.text = texte
	etiquette.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if taille > 0:
		etiquette.add_theme_font_size_override("font_size", taille)
	liste_quetes.add_child(etiquette)


## À appeler quand le sac change : un sac ouvert se met à jour tout seul.
func rafraichir_sac() -> void:
	if panneau_ouvert == panneau_sac:
		_peupler_sac()
	elif panneau_ouvert == panneau_profil:
		_peupler_profil()


func _ajouter_bourse() -> void:
	_bourse = AffichageMonnaie.new()
	_bourse.name = "Bourse"
	_bourse.size_flags_vertical = Control.SIZE_SHRINK_END | Control.SIZE_EXPAND
	_bourse.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	grille_objets.get_parent().add_child(_bourse)


func _peupler_sac() -> void:
	var objets := fournisseur_donnees.obtenir_inventaire()
	var sac = fournisseur_donnees.obtenir_sac() if fournisseur_donnees.has_method("obtenir_sac") else null
	var cases: int = sac.nombre_de_cases() if sac is Inventaire else int(Catalogue.reglages_butin().get("cases_sac", 0))
	grille_objets.afficher(objets, cases)
	Sacs.faire_defiler(grille_objets, cases)
	_bourse.afficher(fournisseur_donnees.obtenir_bourse() if fournisseur_donnees.has_method("obtenir_bourse") else 0)
	var pris := objets.filter(func(o: Dictionary) -> bool: return not o.is_empty()).size()
	$Racine/PanneauSac/Marge/Contenu/Titre.text = "Sac — %d / %d" % [pris, cases]


## Vue "personnage" : identité + stats vitales + équipement, rassemblées
## dans un seul panneau (demande explicite : pas un panneau équipement isolé).
func _peupler_profil() -> void:
	if fenetre_equipement != null:
		fenetre_equipement.afficher(fournisseur_donnees)
		return
	var identite := fournisseur_donnees.obtenir_identite()
	etiquette_identite_profil.text = "%s — Niveau %d" % [
		identite.get("nom", "?"), int(identite.get("niveau", 1))
	]
	_montrer_le_titre(identite.get("titre", {}))
	if identite.has("reputation"):
		etiquette_identite_profil.text += "\nRéputation : %s" % identite["reputation"]

	# Instantané de lecture ; les barres en haut à gauche restent, elles,
	# branchées en direct sur stats_vitales (voir le haut de ce fichier).
	var ecart := "    " if panneau_equipement == null else "\n"
	var stats := fournisseur_donnees.obtenir_stats_vitales()
	etiquette_stats_profil.text = "PV : %d / %d%sMana : %d / %d" % [
		int(stats.get("pv_courants", 0)), int(stats.get("pv_max", 0)), ecart,
		int(stats.get("mana_courante", 0)), int(stats.get("mana_max", 0)),
	]
	if fournisseur_donnees.has_method("obtenir_totaux"):
		var totaux: Dictionary = fournisseur_donnees.obtenir_totaux()
		if totaux.has("caracteristiques"):
			_montrer_les_caracteristiques(totaux["caracteristiques"])
		else:
			etiquette_stats_profil.text += "\n" + _texte_totaux(totaux, ecart)

	# Refaites seulement si l'équipement change : les PV remontent plusieurs fois
	# par seconde, et recréer l'icône sous la souris annule son info-bulle.
	var equipement := _equipement_a_montrer()
	if _equipement_montre == equipement:
		return
	_equipement_montre = equipement
	if panneau_equipement != null:
		panneau_equipement.afficher(equipement)
		return
	for enfant in liste_equipement_profil.get_children():
		enfant.queue_free()
	# Avec les styles, la main gauche porte aussi un livre ou un anneau.
	var autres_noms: Dictionary = Styles.reglages()["noms_des_emplacements"] if Styles.actif() else {}
	for cle in NOMS_EMPLACEMENTS_EQUIPEMENT:
		liste_equipement_profil.add_child(_ligne_equipement(
			autres_noms.get(cle, LIBELLES_EMPLACEMENTS_EQUIPEMENT[cle]), equipement.get(cle, {})))


# Sous la vie et la mana, une ligne chacune.
func _montrer_les_caracteristiques(lignes: Array) -> void:
	if _caracteristiques == null:
		_caracteristiques = ListeCaracteristiques.new()
		etiquette_stats_profil.add_sibling(_caracteristiques)
		# Vers le haut : dessous, il y a la barre d'objets.
		panneau_profil.offset_top = panneau_profil.offset_bottom - HAUTEUR_PROFIL_CARACTERISTIQUES
	_caracteristiques.afficher(lignes)


# "Dégâts : ×2,6 +11    Armure : 24 (−48 % de dégâts reçus)". Le "×" n'est écrit
# que si quelque chose multiplie les dégâts, le "+" que si quelque chose s'ajoute.
func _texte_totaux(totaux: Dictionary, ecart: String) -> String:
	var facteur := String.num(totaux["facteur_degats"], 2).trim_suffix(".0")
	var morceaux: PackedStringArray = []
	if facteur != "1" or not totaux.has("bonus_degats"):  # avec les styles, rien ne s'ajoute
		morceaux.append("×" + facteur.replace(".", ","))
	var bonus: int = totaux.get("bonus_degats", 0)
	if bonus != 0 or morceaux.is_empty():
		morceaux.append("+%d" % bonus)
	var degats := "Dégâts : " + " ".join(morceaux)
	if not totaux.has("armure"):  # avec les styles, une part et non des points
		return degats + ecart + "Armure : %d %% des coups arrêtés" % roundi(totaux["reduction"] * 100.0)
	var armure := "Armure : %d" % totaux["armure"]
	if totaux["armure"] > 0:
		armure += " (−%d %% de dégâts reçus)" % roundi(totaux["reduction"] * 100.0)
	return degats + ecart + armure


# Sous le nom, dans sa couleur, le titre que porte le joueur (titres.gd). Sans titre, rien :
# ni ligne vide, ni place gardée.
func _montrer_le_titre(titre: Dictionary) -> void:
	if _etiquette_titre == null:
		if titre.is_empty():
			return
		_etiquette_titre = Label.new()
		_etiquette_titre.name = "EtiquetteTitre"
		_etiquette_titre.add_theme_font_size_override("font_size", 16)
	var parent := etiquette_identite_profil.get_parent()
	if _etiquette_titre.get_parent() != parent:
		if _etiquette_titre.get_parent() != null:
			_etiquette_titre.get_parent().remove_child(_etiquette_titre)
		parent.add_child(_etiquette_titre)
		parent.move_child(_etiquette_titre, etiquette_identite_profil.get_index() + 1)
	_etiquette_titre.autowrap_mode = etiquette_identite_profil.autowrap_mode
	_etiquette_titre.horizontal_alignment = etiquette_identite_profil.horizontal_alignment
	_etiquette_titre.visible = not titre.is_empty()
	_etiquette_titre.text = titre.get("nom", "")
	_etiquette_titre.add_theme_color_override("font_color", titre.get("couleur", Color.WHITE))


# Le profil s'élargit : les emplacements en deux colonnes, les textes au milieu.
func _passer_a_16_emplacements() -> void:
	panneau_equipement = PanneauEquipement.new()
	panneau_equipement.retire.connect(objet_retire.emit)
	panneau_equipement.pris.connect(objet_utilise.emit)
	liste_equipement_profil.get_parent().add_child(panneau_equipement)
	for etiquette: Label in [etiquette_identite_profil, etiquette_stats_profil]:
		etiquette.reparent(panneau_equipement.textes)
		etiquette.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		etiquette.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	liste_equipement_profil.hide()
	liste_equipement_profil.get_node("../LabelEquipementTitre").hide()
	panneau_profil.offset_left = -LARGEUR_PROFIL_16 / 2.0
	panneau_profil.offset_right = LARGEUR_PROFIL_16 / 2.0


# Emplacement -> objet ; un fournisseur simple n'en donne que le nom.
func _equipement_a_montrer() -> Dictionary:
	if fournisseur_donnees.has_method("obtenir_equipement_detaille"):
		return fournisseur_donnees.obtenir_equipement_detaille()
	var objets := {}
	var noms := fournisseur_donnees.obtenir_equipement()
	for cle in noms:
		if String(noms[cle]) != "":
			objets[cle] = {"nom": noms[cle]}
	return objets


# L'icône encadrée, puis "Arme : Épée" et "Rare — Dégâts +16", à sa couleur.
func _ligne_equipement(libelle: String, objet: Dictionary) -> HBoxContainer:
	var ligne := HBoxContainer.new()
	ligne.add_theme_constant_override("separation", 8)
	var icone := GrilleSac.case_icone(objet)
	ligne.add_child(icone)
	var etiquette := Label.new()
	etiquette.text = "%s : %s" % [libelle, objet.get("nom", "(vide)")]
	etiquette.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var infos: PackedStringArray = []
	for cle in ["rarete", "detail"]:
		if String(objet.get(cle, "")) != "":
			infos.append(String(objet[cle]).replace("\n", ", "))
	if not infos.is_empty():
		etiquette.text += "\n" + " — ".join(infos)
	if not objet.is_empty():
		icone.tooltip_text = GrilleSac.infobulle(String(objet["nom"]), objet)
		etiquette.add_theme_color_override("font_color", icone.couleur)
		# Lisible sur n'importe quel thème.
		etiquette.add_theme_constant_override("outline_size", 4)
		etiquette.add_theme_color_override("font_outline_color", Color.BLACK)
	if Styles.actif():  # leurs textes sont longs : ils vont à la ligne dans le panneau
		etiquette.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		etiquette.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		etiquette.add_theme_font_size_override("font_size", 13)
		etiquette.add_theme_constant_override("line_spacing", -3)
		icone.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	ligne.add_child(etiquette)
	return ligne


## --- Barre de sorts --------------------------------------------------------

func _peupler_barre_sorts() -> void:
	var sorts := fournisseur_donnees.obtenir_sorts()
	_ajuster_nombre_cases(sorts.size())
	for i in emplacements_sorts.size():
		var donnees: Dictionary = sorts[i] if i < sorts.size() else {}
		emplacements_sorts[i].definir_sort(donnees)


# La scène contient 4 cases ; la classe peut en demander plus ou moins.
func _ajuster_nombre_cases(nombre: int) -> void:
	while emplacements_sorts.size() > maxi(nombre, 1):
		var en_trop: EmplacementSort = emplacements_sorts.pop_back()
		barre_sorts.remove_child(en_trop)
		en_trop.queue_free()
	while emplacements_sorts.size() < nombre:
		var emplacement := emplacements_sorts[0].duplicate() as EmplacementSort
		emplacement.index_emplacement = emplacements_sorts.size()
		emplacement.name = "EmplacementSort%d" % (emplacements_sorts.size() + 1)
		_relier_case(emplacement)
		barre_sorts.add_child(emplacement)
		emplacements_sorts.append(emplacement)
	_placer_barre_sorts.call_deferred()


func _relier_case(emplacement: EmplacementSort) -> void:
	emplacement.sort_declenche.connect(_sur_sort_declenche)
	emplacement.sort_pose.connect(_sur_sort_pose)
	emplacement.vidage_demande.connect(_sur_vidage_demande)
	emplacement.glissement_rate.connect(_sur_glissement_rate)


func _ajouter_barre_objets() -> void:
	_barre_objets = BarreObjets.new(Joueur.CASES_BARRE_OBJETS)
	$Racine.add_child(_barre_objets)
	$Racine.move_child(_barre_objets, barre_sorts.get_index())  # sous les panneaux
	_barre_objets.objet_utilise.connect(objet_utilise.emit)
	_barre_objets.composition_changee.connect(
		func() -> void: get_node("/root/Sauvegarde").demander_sauvegarde())
	_peupler_barre_objets()


func _peupler_barre_objets() -> void:
	_barre_objets.visible = Catalogue.systeme_actif("barre_objets")
	_barre_objets.afficher(fournisseur_donnees)


# Une rangée pareille à celle de droite, à la même distance du bord. Le chat s'arrête plus haut.
func _repartir_les_boutons() -> void:
	barre_actions_gauche = HBoxContainer.new()
	barre_actions_gauche.name = "BarreActionsGauche"
	barre_actions_gauche.mouse_filter = barre_actions.mouse_filter
	barre_actions_gauche.add_theme_constant_override("separation", barre_actions.get_theme_constant("separation"))
	$Racine.add_child(barre_actions_gauche)
	$Racine.move_child(barre_actions_gauche, barre_actions.get_index())  # sous les panneaux
	barre_actions_gauche.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	barre_actions_gauche.offset_left = -barre_actions.offset_right
	barre_actions_gauche.offset_right = barre_actions_gauche.offset_left
	barre_actions_gauche.offset_top = barre_actions.offset_top
	barre_actions_gauche.offset_bottom = barre_actions.offset_bottom
	for nom: String in A_GAUCHE:
		barre_actions.get_node(nom).reparent(barre_actions_gauche, false)
	barre_actions.offset_left = barre_actions.offset_right  # juste la place de ceux qui restent


func _placer_barre_sorts() -> void:
	var largeur := barre_sorts.get_combined_minimum_size().x
	var gauche: float = ($Racine.size.x - largeur) / 2.0
	if barre_actions_gauche == null:
		gauche = minf(gauche, barre_actions.position.x - MARGE_BARRE_SORTS - largeur)
	barre_sorts.size.x = largeur
	barre_sorts.position.x = maxf(gauche, 0.0)
	var objets := _barre_objets.get_combined_minimum_size()
	_barre_objets.size = objets
	_barre_objets.position = Vector2(barre_sorts.position.x + (largeur - objets.x) / 2.0,
		barre_sorts.position.y - objets.y - ECART_BARRE_OBJETS)
	# La barre d'expérience reste centrée sous les cases.
	barre_experience.position.x = barre_sorts.position.x + (largeur - barre_experience.size.x) / 2.0


## Voile les cases quand aucun sort ne peut partir (vol plané).
func bloquer_sorts(bloques: bool) -> void:
	barre_sorts.modulate = Color(1, 1, 1, 0.35) if bloques else Color.WHITE


## Affiche le temps de recharge restant sur la case [param index].
func definir_recharge(index: int, restant: float) -> void:
	if index >= 0 and index < emplacements_sorts.size():
		emplacements_sorts[index].definir_recharge(restant)


## La recharge de la case [param index] vient d'avancer d'un coup.
func eclairer_la_case(index: int) -> void:
	if index >= 0 and index < emplacements_sorts.size():
		emplacements_sorts[index].eclairer()


## Entoure la case [param index] d'un liseré, doré ou [param teinte] : elle a mieux que
## d'habitude.
func faire_briller(index: int, oui: bool, motif := "pret", teinte := EmplacementSort.LISERE) -> void:
	if index >= 0 and index < emplacements_sorts.size():
		emplacements_sorts[index].briller(oui, motif, teinte)


## Le temps qu'il reste à la case [param index] allumée, de 1 à 0. 0 : éteinte.
func montrer_le_temps(index: int, part: float) -> void:
	if index >= 0 and index < emplacements_sorts.size():
		emplacements_sorts[index].montrer_le_temps(part)


func _sur_sort_declenche(emplacement: EmplacementSort) -> void:
	sort_demande.emit(emplacement.index_emplacement)


# L'affichage suit tout seul : la barre a changé (sorts_change).
func _sur_sort_pose(id_sort: String, emplacement: EmplacementSort) -> void:
	var avant: Array = get_node("/root/Joueur").personnage.sorts.obtenir_barre()
	var case := emplacement.index_emplacement
	if panneau_talents != null and not id_sort in avant:
		panneau_talents.pose.poser(case, id_sort, "glissé")
		return
	if fournisseur_donnees.has_method("deplacer_sort") \
			and fournisseur_donnees.deplacer_sort(case, id_sort):
		get_node("/root/Sauvegarde").demander_sauvegarde()
		get_node("/root/Debug").noter("sorts", "rangé : %s, case %d -> case %d%s" % [id_sort,
			avant.find(id_sort) + 1, case + 1,
			", échangé avec " + avant[case] if avant[case] != "" else ""])
	else:
		_sur_glissement_rate(id_sort, "lâché sur sa propre case" if avant.find(id_sort) == case else "case %d refusée" % (case + 1))


func _sur_glissement_rate(id_sort: String, raison := "lâché hors de la barre") -> void:
	get_node("/root/Debug").noter("sorts", "glissement raté : %s, %s" % [id_sort, raison])


# Fenêtre des talents ouverte seulement : c'est là que le sort se reprend. En plein combat, un
# clic droit de travers ne fait donc rien perdre.
func _sur_vidage_demande(emplacement: EmplacementSort) -> void:
	if panneau_talents != null and panneau_talents.is_visible_in_tree():
		panneau_talents.pose.vider(emplacement.index_emplacement)
	else:
		get_node("/root/Debug").noter("sorts", "clic droit sur la case %d : rien, la fenêtre des talents est fermée" % [
			emplacement.index_emplacement + 1])


func _declencher_emplacement_sort(index: int) -> void:
	if index >= 0 and index < emplacements_sorts.size():
		emplacements_sorts[index].declencher()


## --- Clavier (voir note en tête de fichier) -------------------------------

func _unhandled_key_input(event: InputEvent) -> void:
	_sur_appui(event)


# Un bouton de souris que le joueur a donné à une action (touches.gd).
func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		_sur_appui(event)


func _sur_appui(touche: InputEvent) -> void:
	if not touche.is_pressed() or touche.is_echo():
		return

	# Avant les sorts : Alt + 1 ne lance pas le sort 1.
	if _barre_objets.visible:
		for i in _barre_objets.get_child_count():
			if touche.is_action_pressed("objet_%d" % (i + 1)):
				_barre_objets.utiliser(i)
				get_viewport().set_input_as_handled()
				return

	if touche.is_action_pressed("inventaire"):
		_basculer_panneau(panneau_sac)
	elif touche.is_action_pressed("profil"):
		_basculer_panneau(panneau_profil)
	elif touche.is_action_pressed("pause"):
		_fermer_tous_les_panneaux()
	elif touche.is_action_pressed("journal"):
		_basculer_panneau(panneau_journal)
	elif touche.is_action_pressed("carte"):
		_demander_carte()
	elif touche.is_action_pressed("talents") and panneau_talents != null:
		_basculer_panneau(panneau_talents)
	elif case_de(touche) >= 0:
		_declencher_emplacement_sort(case_de(touche))
	else:
		return
	get_viewport().set_input_as_handled()


## La case de la barre de sorts dont [param evenement] est la touche (sort_1…), ou -1.
func case_de(evenement: InputEvent) -> int:
	for i in mini(emplacements_sorts.size(), 9):
		if evenement.is_action_pressed("sort_%d" % (i + 1)):
			return i
	return -1

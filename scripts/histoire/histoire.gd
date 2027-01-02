extends Node
## =============================================================================
## histoire.gd — L'histoire en jeu : « Là où rien ne meurt »
## =============================================================================
## Système « histoire » (carte d'essai et grand siège ; éteint sur la carte de jeu
## et sur Jeanzantest). main.gd appelle demarrer() : un seul nœud, /root/Histoire,
## qui reste d'une carte à l'autre (le grand siège est une visite).
## Il passe à deroulement.gd ce qui se passe : les lignes du journal de partie, les
## quêtes rendues, la place du héros. Il cache les morts, montre les phrases dites
## en bas de l'écran, et ajoute la commande d'essai « /histoire N ».
## Mode d'emploi : scripts/bdd/data/essai/histoire/LISEZMOI.md.

const SurPlace := preload("res://scripts/histoire/relever_sur_place.gd")
const Deroulement := preload("res://scripts/histoire/deroulement.gd")
const Recit := preload("res://scripts/histoire/recit.gd")
const SousTitre := preload("res://scripts/histoire/sous_titre.gd")
const PiecesDesQuetes := preload("res://scripts/pieces_des_quetes.gd")
const PlaceDUnMort := preload("res://scripts/histoire/place_d_un_mort.gd")
const Commandes := preload("res://scripts/commandes_terminal.gd")
const EmmeneMoi := preload("res://scripts/emmene_moi.gd")
const PlaceDeCombat := preload("res://scripts/place_de_combat.gd")
const RetourAuSpawn := preload("res://scripts/retour_au_spawn.gd")
const ApresLaNuit := preload("res://scripts/histoire_acte2b/apres_la_nuit.gd")

const SYSTEME := "histoire"
const NOM := "Histoire"
const INTERVALLE_S := 0.5
## Une phrase reste à l'écran le temps de la lire : tant de secondes, plus tant par lettre,
## bornées ; puis un écart avant la suivante (choix provisoires).
const PHRASE_BASE_S := 2.0
const PHRASE_PAR_LETTRE_S := 0.06
const PHRASE_MIN_S := 3.0
const PHRASE_MAX_S := 8.0
const ECART_PHRASES_S := 0.6

## À chaque ouverture de carte, après la relance des étapes (pour le code ; les données ont
## a_l_ouverture.json).
signal carte_rouverte(carte: Node)

var deroulement: Deroulement
var _attente := 0.0
var _sous_titre: Label
var _calque: CanvasLayer
var _reste_phrase := 0.0
var _copie := ""  # la partie d'avant le premier essai de ce lancement
var _ecart := 0.0
var _file_phrases: Array = []  # [qui, texte, voix], dans l'ordre où elles sont dites
var _decors := {}  # "id de la quête/numéro" -> le nœud posé
var _scripts := {}  # id d'étape -> nœud de son script
var _ecoute: Node  # ecoute_du_jeu.gd : les vrais signaux du jeu
var _cartes_ouvertes := 0
var _caches := {}  # qui -> le nœud du mort, caché : son métier peut être repris
var _places := {}  # qui -> ce qu'on lit à sa place (place_d_un_mort.gd)


static func actif() -> bool:
	return Catalogue.a_un_systeme(SYSTEME) and Catalogue.systeme_actif(SYSTEME)


## À l'ouverture d'une carte. Sur une carte sans l'histoire, le nœud s'en va.
static func demarrer(scene: Node) -> void:
	var racine := scene.get_tree().root
	var ancien := racine.get_node_or_null(NOM)
	if not actif():
		if ancien != null:
			ancien.queue_free()
		_rendre_la_parole(racine, ancien)
		return
	if ancien == null:
		ancien = (load("res://scripts/histoire/histoire.gd") as GDScript).new()
		ancien.name = NOM
		racine.add_child.call_deferred(ancien)
	ancien.call_deferred("carte_ouverte")


# Ceux que l'histoire faisait taire (deroulement.gd, faire_taire()) redonnent leurs quêtes : le
# gestionnaire de quêtes vit d'une carte à l'autre, et Luthien a l'identifiant de Maëlle.
static func _rendre_la_parole(racine: Node, ancien: Node) -> void:
	var quetes: GestionnaireQuetes = racine.get_node("Joueur").quetes
	quetes.donneurs_appeles.clear()  # personne ne vient plus au héros pour l'histoire
	if quetes.donneurs_muets.is_empty():
		return
	racine.get_node("Debug").noter("histoire", "éteinte sur cette carte : %s redonnent leurs quêtes" % ", ".join(quetes.donneurs_muets.keys()))
	quetes.donneurs_muets.clear()
	# Le « ! » au-dessus d'eux, une fois l'histoire partie : tant qu'elle est là, elle répond pour eux.
	if ancien != null:
		ancien.tree_exited.connect(func() -> void: quetes.change.emit.call_deferred(), CONNECT_ONE_SHOT)
	else:
		quetes.change.emit()


## Le nœud de l'histoire, null hors de la carte d'essai.
static func ici(noeud: Node) -> Node:
	return noeud.get_tree().root.get_node_or_null(NOM) if noeud.is_inside_tree() else null


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE
	var joueur := get_node("/root/Joueur")
	deroulement = Deroulement.new(joueur)
	deroulement.signaux = true
	_ecoute = load("res://scripts/histoire/ecoute_du_jeu.gd").new()
	_ecoute.name = "EcouteDuJeu"
	_ecoute.deroulement = deroulement
	add_child(_ecoute)
	deroulement.lire_compte = func() -> Dictionary: return get_node("/root/Sauvegarde").compte
	deroulement.lire_le_monde = func() -> Dictionary: return get_node("/root/Sauvegarde").monde_de_la_partie()
	deroulement.note.connect(func(message: String) -> void: get_node("/root/Debug").noter("histoire", message))
	PiecesDesQuetes.ranger(joueur)
	deroulement.dit.connect(_montrer_phrase)
	deroulement.script_demande.connect(_lancer_script)
	deroulement.change.connect(_rafraichir)
	deroulement.quete_finie.connect(_dire_la_reputation)
	deroulement.quete_finie.connect(func(_fiche: Dictionary) -> void: joueur.marchand.regarnir())
	get_node("/root/Debug").ligne_notee.connect(deroulement.sur_trace)
	joueur.quetes.quete_rendue.connect(_sur_quete_rendue)
	joueur.histoire.change.connect(_sur_fait_change)
	_calque = CanvasLayer.new()
	_calque.layer = 5
	add_child(_calque)
	_sous_titre = SousTitre.new()
	_sous_titre.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_sous_titre.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_sous_titre.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_sous_titre.offset_left = -420.0
	_sous_titre.offset_right = 420.0
	_sous_titre.offset_top = -170.0
	_sous_titre.offset_bottom = -120.0
	_sous_titre.add_theme_font_size_override("font_size", 20)
	_sous_titre.add_theme_color_override("font_shadow_color", Color.BLACK)
	_sous_titre.mouse_filter = Control.MOUSE_FILTER_STOP  # un clic dessus : la suivante (ecran_histoire.gd)
	_sous_titre.gui_input.connect(func(evenement: InputEvent) -> void:
		if evenement is InputEventMouseButton and evenement.pressed and evenement.button_index == MOUSE_BUTTON_LEFT:
			passer_la_phrase())
	_sous_titre.visible = false
	_calque.add_child(_sous_titre)
	add_child(load("res://scripts/histoire/ecran_histoire.gd").new())  # titre, objectif, repère, page à venir


func _exit_tree() -> void:
	Commandes.oublier("histoire")
	Commandes.oublier("histoire_choix")
	Commandes.oublier("histoire_passer")
	Commandes.oublier("histoire_reprendre")
	_ne_plus_ecouter()


# Le jeu qui se ferme retire ce nœud avant la carte et le Joueur, qui changent encore. Hors de l'arbre,
# get_node() et get_tree() rendent null : le jeu livré tomberait, avant d'avoir fini d'écrire.
func _ne_plus_ecouter() -> void:
	var joueur := get_node("/root/Joueur")
	joueur.histoire.change.disconnect(_sur_fait_change)
	joueur.quetes.quete_rendue.disconnect(_sur_quete_rendue)
	get_node("/root/Debug").ligne_notee.disconnect(deroulement.sur_trace)
	_ecoute.deroulement = null
	for signal_: Dictionary in deroulement.get_signal_list():
		for lien: Dictionary in deroulement.get_signal_connection_list(signal_["name"]):
			lien["signal"].disconnect(lien["callable"])


func _sur_quete_rendue(id: String, _nombre: int) -> void:
	deroulement.sur_quete_rendue(id)


func _sur_fait_change(_cle: String, _valeur: Variant) -> void:
	_cacher_les_morts()


## La carte vient de s'ouvrir (ou de se recharger après une mort) : la partie lue
## est peut-être un autre héros.
func carte_ouverte() -> void:
	# Une carte de plus (pas la première, où la partie vient d'être lue) : « carte_ouverte ».
	if _cartes_ouvertes > 0:
		_ecoute.dire("carte_ouverte", str(get_node("/root/Sauvegarde").carte))
	_cartes_ouvertes += 1
	SurPlace.retenir_les_places(get_tree())
	_ajouter_les_commandes()
	deroulement.faire_taire()
	deroulement.appeler()
	deroulement.avancer()
	deroulement.retenir_le_depart()
	if deroulement.memoire().a_refaire:
		_oublier_ce_qui_se_disait()
	if not deroulement.recommencer():
		deroulement.relancer()
	# Les pièces des quêtes finies qui manquent : sac plein alors, ou une partie d'avant.
	PiecesDesQuetes.rattraper(deroulement.joueur, deroulement, deroulement._noter)
	_lancer_l_ouverture()
	_cacher_les_morts()
	ApresLaNuit.veiller(self)
	_rafraichir()
	carte_rouverte.emit(get_tree().current_scene)


## La carte va être remise en place sans être rechargée (relever_sur_place.gd) : les scripts d'étape et les
## décors s'en vont, comme avec une carte qu'on quitte. carte_ouverte() les refera.
func retirer_de_la_carte() -> void:
	_lever_le_secours()
	for noeud: Variant in _scripts.values() + _decors.values():
		if is_instance_valid(noeud) and noeud is Node:
			(noeud as Node).free()
	_scripts.clear()
	_decors.clear()


# Le héros est mort : les phrases qui attendaient leur tour et le combat en pause étaient d'avant.
func _oublier_ce_qui_se_disait() -> void:
	_file_phrases.clear()
	_reste_phrase = 0.0
	_sous_titre.visible = false
	combat_en_pause = false
	_provoque_cle = ""


# Une quête finie fait monter la réputation (reputation.json) : le journal, la barre, l'annonce.
func _dire_la_reputation(fiche: Dictionary) -> void:
	var gagne := GestionnaireQuetes.reputation_donnee_par(str(fiche["id"]))
	if gagne <= 0:
		return
	var quetes: GestionnaireQuetes = deroulement.joueur.quetes
	get_node("/root/Debug").noter("histoire", "réputation +%d (quête %s) : %s" % [gagne, Recit.dite_de(fiche), quetes.texte_reputation()])
	quetes.change.emit()
	quetes.reputation_montee.emit()


# Chaque carte a ses commandes : elles sont remises à chaque ouverture.
func _ajouter_les_commandes() -> void:
	Commandes.ajouter("histoire", "va au début d'une quête de l'histoire (1 à 18, ou 10b), avec le héros et la mémoire qui vont avec",
		_commande, {"parametres": {"numero": {"type": "texte",
			"description": "le numéro de la quête (10, 10b)"}, "etape": {"type": "texte", "defaut": "",
			"description": "une de ses étapes : tout ce qui est avant est fait, le héros est posé sur place"}}})
	Commandes.ajouter("histoire_choix", "choisit une option de l'étape en cours de l'histoire",
		_commande_choix, {"parametres": {"option": {"type": "texte", "description": "l'option voulue"}}})
	Commandes.ajouter("histoire_passer", "l'étape en cours de l'histoire est faite (pour un essai)",
		_commande_passer, {"parametres": {}})
	Commandes.ajouter("histoire_reprendre", "reprend le combat de la quête arrêté par /vague stop (pour un essai)",
		_commande_reprendre, {"parametres": {}})


func _process(delta: float) -> void:
	_avancer_les_phrases(delta)
	_attente -= delta
	if _attente > 0.0:
		return
	_attente = INTERVALLE_S
	var heros := get_tree().get_first_node_in_group("joueur") as Node3D
	if heros != null:
		deroulement.sur_position(heros.global_position, str(get_node("/root/Sauvegarde").carte))
	if heros != null:
		_verifier_le_secours(heros)
	if not deroulement.memoire().a_rendre.is_empty():  # le sac était plein : dès qu'il y a une place
		deroulement.rendre_ce_qui_a_ete_pris(false)
	_provoquer(INTERVALLE_S)


# --- L'histoire provoque ce qu'elle attend --------------------------------------
# Une étape « provoque »: "vague_seule" appelle la vraie vague (horloge du monde, celle de
# /vague seule : elle s'annonce, marche sur le château et frappe la porte) quand le héros
# approche du château, au plus tard après « au_plus_tard_s ». Le champ « vague » de l'étape
# règle le nombre d'ennemis, le délai avant leur venue et l'intention (« porte » : elle frappe
# et casse). Rien venu, ou repartie sans être repoussée : rappelée après « relance_s ».

const VAGUE_PAR_DEFAUT := {"ennemis": 11, "avant_s": 8.0, "pres_du_chateau_m": 45.0,
	"au_plus_tard_s": 60.0, "relance_s": 90.0, "intention": "porte"}
var _provoque_cle := ""
var _provoque_depuis := 0.0  # depuis le début de l'étape, ou depuis le dernier appel
var _appelee := false


func _provoquer(pas: float) -> void:
	_lever_la_pause_perimee()
	if combat_en_pause:
		return
	var etape := deroulement.etape_en_cours()
	if str(etape.get("provoque", "")) != "vague_seule":
		_provoque_cle = ""
		return
	var voulu: Dictionary = VAGUE_PAR_DEFAUT.merged(etape.get("vague", {}), true)
	var cle := "%s#%d" % [deroulement.cle_de_l_etape(), deroulement.compte_de_l_etape()]
	if cle != _provoque_cle:
		_provoque_cle = cle
		_provoque_depuis = 0.0
		_appelee = false
	_provoque_depuis += pas
	if deroulement.vague_venue() > 0:
		return
	if _appelee:
		if _provoque_depuis >= float(voulu["relance_s"]):
			_appeler_la_vague("rien n'est venu, ou elle est repartie, en %d s" % roundi(float(voulu["relance_s"])), voulu)
		return
	var heros := get_tree().get_first_node_in_group("joueur") as Node3D
	var centre: Array = Catalogue.reglages_horloge()["vague"].get("centre", [90, 0])
	var pres := heros != null and Vector2(heros.global_position.x - float(centre[0]),
		heros.global_position.z - float(centre[1])).length() <= float(voulu["pres_du_chateau_m"])
	if pres:
		_appeler_la_vague("le héros est au château", voulu)
	elif _provoque_depuis >= float(voulu["au_plus_tard_s"]):
		_appeler_la_vague("%d s sans venir au château" % roundi(float(voulu["au_plus_tard_s"])), voulu)


func _appeler_la_vague(pourquoi: String, voulu: Dictionary = VAGUE_PAR_DEFAUT) -> void:
	_appelee = true
	_provoque_depuis = 0.0
	var horloge := get_tree().get_first_node_in_group("horloge_du_monde")
	if horloge == null:
		get_node("/root/Debug").noter("histoire", "vague appelée (%s) : pas d'horloge du monde sur cette carte" % pourquoi)
		return
	var refus: String = horloge.appeler("vagues")
	if refus != "":
		get_node("/root/Debug").noter("histoire", "vague appelée (%s) : %s" % [pourquoi, refus])
		return
	var cote := _regler_la_vague(horloge, voulu)
	get_node("/root/Debug").noter("histoire", "vague appelée (%s) : %d ennemis par %s, là dans %d s" % [
		pourquoi, int(voulu["ennemis"]), cote, roundi(horloge.dans("vagues"))])
	_montrer_phrase("", "La cloche sonne. Des torches, vers %s. Ils arrivent !" % cote if cote != "" \
		else "La cloche sonne. Ils arrivent !", "")


# --- Le combat d'une quête, arrêté pour un essai -------------------------------
# /vague stop, ou « Arrêter ce combat » (panneau des essais, panneau_essais.gd) : la vague
# s'en va et la quête attend, rien ne la rappelle (porte.gd, _provoquer) jusqu'à « Reprendre
# ce combat » ou /histoire_reprendre. Seuls ces outils d'essai la posent : le jeu, jamais.
# Une autre étape la lève (passée, ou finie autrement).

const COMBATS := &"combats_de_quete"  # combat_en_cours(), reprendre() : porte.gd
var combat_en_pause := false
var _pause_cle := ""


## Une quête a un combat en cours : sa vague est appelée, ou va l'être.
func combat_en_cours() -> bool:
	if deroulement == null or deroulement.quete_en_cours().is_empty():
		return false
	if str(deroulement.etape_en_cours().get("provoque", "")) == "vague_seule":
		return true
	return get_tree().get_nodes_in_group(COMBATS).any(func(n: Node) -> bool: return n.combat_en_cours())


func _numero_en_cours() -> String:
	return Recit.dite_de(deroulement.quete_en_cours())


## Arrête le combat de la quête et la met en pause. Renvoie la réponse à montrer.
func arreter_le_combat(par: String) -> String:
	if not combat_en_cours():
		return "Aucune quête n'a de combat en cours."
	combat_en_pause = true
	_pause_cle = deroulement.cle_de_l_etape()
	var vagues := get_tree().get_first_node_in_group("vagues")
	if vagues != null and vagues.en_cours():
		vagues.arreter()
	var horloge := get_tree().get_first_node_in_group("horloge_du_monde")
	if horloge != null and horloge.en_cours() == "vagues":
		horloge.arreter()
	get_node("/root/Debug").noter("histoire", "combat de la quête %s arrêté (%s) : la quête attend, rien ne le rappelle" % [_numero_en_cours(), par])
	return "Combat arrêté : la quête %s attend. Pour le reprendre : /histoire_reprendre, ou « Reprendre ce combat » dans les essais (F2)." % _numero_en_cours()


## La quête rappelle son combat, tout de suite.
func reprendre_le_combat(par: String) -> String:
	if not combat_en_pause:
		return "Aucun combat arrêté."
	combat_en_pause = false
	get_node("/root/Debug").noter("histoire", "combat de la quête %s repris (%s) : elle rappelle sa vague" % [_numero_en_cours(), par])
	get_tree().call_group(COMBATS, "reprendre")
	var etape := deroulement.etape_en_cours()
	if str(etape.get("provoque", "")) == "vague_seule":
		_provoque_cle = "%s#%d" % [deroulement.cle_de_l_etape(), deroulement.compte_de_l_etape()]
		_appeler_la_vague("le combat est repris", VAGUE_PAR_DEFAUT.merged(etape.get("vague", {}), true))
	return "Combat repris : la quête %s rappelle sa vague." % _numero_en_cours()


## Toutes les étapes de la quête en cours sont faites (/histoire_passer jusqu'à la suivante).
func passer_la_quete(par: String) -> String:
	var fiche := deroulement.quete_en_cours()
	if fiche.is_empty():
		return "Aucune quête en cours."
	if combat_en_cours():
		arreter_le_combat(par)
	for garde in 40:
		if str(deroulement.quete_en_cours().get("id", "")) != str(fiche["id"]):
			break
		deroulement.finir_etape()
	_lever_la_pause_perimee()
	var suivante := deroulement.quete_en_cours()
	get_node("/root/Debug").noter("histoire", "quête %s passée (%s) ; en cours : %s" % [Recit.dite_de(fiche), par,
		"quête %s" % Recit.dite_de(suivante) if not suivante.is_empty() else "aucune"])
	return "Quête %s passée." % Recit.dite_de(fiche) if suivante.is_empty() \
		else "Quête %s passée : la quête %s commence." % [Recit.dite_de(fiche), Recit.dite_de(suivante)]


func _lever_la_pause_perimee() -> void:
	if combat_en_pause and deroulement.cle_de_l_etape() != _pause_cle:
		combat_en_pause = false
		get_node("/root/Debug").noter("histoire", "combat en pause levé : l'étape a changé")


# La vague que l'horloge vient de préparer (vague_seule.gd) : son nombre, son intention, son
# heure. Renvoie le côté d'où elle vient, "" sans vague seule sur la carte.
func _regler_la_vague(horloge: Node, voulu: Dictionary) -> String:
	var evenement: Dictionary = horloge.memoire["evenements"]["vagues"]
	evenement["quand_s"] = float(horloge.memoire["temps_s"]) + float(voulu["avant_s"])
	var vagues := get_tree().get_first_node_in_group("vagues")
	var seule: Node = vagues.get_node_or_null("VagueSeule") if vagues != null else null
	if seule == null:
		return ""
	var garde: Dictionary = seule._garde
	garde["intention"] = str(voulu["intention"])
	garde["numero"] = maxi(int(garde.get("numero", 0)), 1)
	var fiches: Array = garde.get("fiches", []).duplicate()
	for essai in 6:
		if fiches.size() >= int(voulu["ennemis"]):
			break
		fiches.append_array(vagues.composer(int(garde["numero"])))
	garde["fiches"] = fiches.slice(0, int(voulu["ennemis"]))
	var cotes: Array = seule.reglages["cotes"]
	return str(cotes[int(garde.get("cote", 0))]["nom"]) if int(garde.get("cote", -1)) in range(cotes.size()) else ""


# --- Le secours : une étape que rien du jeu ne termine encore -----------------
# deroulement.secours() dit lesquelles. Un repère (un par option d'un choix) est posé à
# SECOURS_DISTANCE_M devant le héros ; y arriver, ou appuyer sur F tout près, fait l'étape.

const SECOURS_DISTANCE_M := 6.0
const SECOURS_ECART_M := 5.0
const SECOURS_RAYON_M := 2.0
const SECOURS_RAYON_F_M := 3.5
var _reperes: Array = []  # [{"noeud", "option"}]
var _cle_des_reperes := ""


## Les repères de secours posés en ce moment (pour les tests).
func reperes_de_secours() -> Array:
	return _reperes.filter(func(r: Dictionary) -> bool: return is_instance_valid(r["noeud"]))


func _poser_le_secours() -> void:
	var voulus := deroulement.secours()
	var cle := deroulement.cle_de_l_etape()
	if cle == _cle_des_reperes and reperes_de_secours().size() == voulus.size():
		return
	_lever_le_secours()
	var heros := get_tree().get_first_node_in_group("joueur") as Node3D
	var carte := get_tree().current_scene
	if voulus.is_empty() or heros == null or carte == null:
		return
	_cle_des_reperes = cle
	var devant := -heros.global_transform.basis.z
	devant.y = 0.0
	devant = devant.normalized() if devant.length() > 0.1 else Vector3.FORWARD
	var cote := devant.cross(Vector3.UP)
	for i in voulus.size():
		var noeud := _repere(str(voulus[i]["texte"]))
		noeud.name = "Secours_%d" % i
		noeud.add_to_group(&"de_l_histoire")
		carte.add_child(noeud)
		noeud.global_position = heros.global_position + devant * SECOURS_DISTANCE_M \
			+ cote * (i - (voulus.size() - 1) / 2.0) * SECOURS_ECART_M
		_reperes.append({"noeud": noeud, "option": str(voulus[i]["option"])})
	get_node("/root/Debug").noter("histoire", "repère de secours posé : %s (%d)" % [cle, voulus.size()])


func _lever_le_secours() -> void:
	for r: Dictionary in _reperes:
		if is_instance_valid(r["noeud"]):
			(r["noeud"] as Node).queue_free()
	_reperes.clear()
	_cle_des_reperes = ""


func _verifier_le_secours(heros: Node3D) -> void:
	for r: Dictionary in reperes_de_secours():
		var ecart: Vector3 = (r["noeud"] as Node3D).global_position - heros.global_position
		ecart.y = 0.0
		if ecart.length() <= SECOURS_RAYON_M or ecart.length() <= SECOURS_RAYON_F_M and Input.is_action_pressed("fouiller"):
			_lever_le_secours()
			deroulement.secours_atteint(str(r["option"]))
			return


# Une colonne de lumière froide, et ce qu'il y a à faire au-dessus.
func _repere(texte: String) -> Node3D:
	var repere := Node3D.new()
	var colonne := MeshInstance3D.new()
	var forme := CylinderMesh.new()
	forme.top_radius = 0.3
	forme.bottom_radius = 0.3
	forme.height = 2.4
	colonne.mesh = forme
	colonne.position.y = 1.2
	var matiere := StandardMaterial3D.new()
	matiere.albedo_color = Color(0.55, 0.62, 0.7, 0.45)
	matiere.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	matiere.emission_enabled = true
	matiere.emission = Color(0.45, 0.55, 0.65)
	matiere.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	colonne.material_override = matiere
	repere.add_child(colonne)
	var ecrit := Label3D.new()
	ecrit.text = texte
	ecrit.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	ecrit.position.y = 2.9
	ecrit.font_size = 40
	ecrit.outline_size = 8
	ecrit.width = 600.0
	ecrit.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	repere.add_child(ecrit)
	return repere


## Vrai si l'étape en cours attend [param id_pnj] : il parle avant son métier.
func attend(id_pnj: String) -> bool:
	return deroulement.attend(id_pnj)


## Les métiers que fait [param pnj] : le sien et ceux des morts qu'il reprend (dialogue.gd).
## {} s'il ne reprend rien ; sinon {"texte", "metiers": [[libellé, métier, nœud], …]}.
func reprise(pnj: Node) -> Dictionary:
	var morts := deroulement.reprises(str(pnj.get("id_pnj")))
	if morts.is_empty():
		return {}
	var metiers: Array = []
	var sien := _metier_de(pnj)
	if sien != "":
		metiers.append([LIBELLES[sien] % "", sien, pnj])
	for mort: String in morts:
		var noeud: Variant = _caches.get(mort)
		if not is_instance_valid(noeud):
			continue
		var le_sien := _metier_de(noeud)
		if le_sien != "":
			metiers.append([LIBELLES[le_sien] % (" de " + Recit.nom_de(mort, deroulement.dossier)), le_sien, noeud])
	if metiers.size() < (2 if sien != "" else 1):
		return {}
	var qui := Recit.qui_est(str(pnj.get("id_pnj")), deroulement.dossier)
	var phrase := str(Recit.personnages(deroulement.dossier).get(qui, {}).get("phrase_reprise", "…"))
	return {"texte": phrase, "metiers": metiers}


const LIBELLES := {"marchand": "L'étal%s", "maitre_d_armes": "L'entraînement%s",
	"enchanteur": "Les enchantements%s", "montreur": "Les bêtes%s"}


func _metier_de(pnj: Node) -> String:
	var donnees: Dictionary = Catalogue.obtenir_pnj(str(pnj.get("id_pnj")))
	for metier: String in LIBELLES:
		if donnees.get(metier, false):
			return metier
	return ""


## Ce que dit un PNJ quand on lui parle (dialogue.gd) ; "" : son texte habituel.
## [param libre] : il n'a pas de quête du catalogue à proposer ou à reprendre.
func replique(id_pnj: String, libre := true) -> String:
	return deroulement.replique(id_pnj, not libre)


func _commande(recus: Dictionary) -> Dictionary:
	var numero := str(recus["numero"])
	if Recit.trouver(numero, deroulement.dossier).is_empty():
		return Commandes.reponse(false, "aucune quête %s dans l'histoire" % numero)
	var etape := str(recus.get("etape", ""))
	var etapes: Array = Recit.etapes_jouees(Recit.trouver(numero, deroulement.dossier)).map(func(e: Dictionary) -> String: return str(e.get("id", "")))
	if etape != "" and not etape in etapes:
		return Commandes.reponse(false, "ses étapes : %s" % ", ".join(etapes))
	# Ses quêtes et la mémoire du monde vont changer pour de bon : sa partie d'avant reste à côté.
	if not _garder_la_partie():
		return Commandes.reponse(false, "ta partie n'a pas pu être copiée : rien n'a changé")
	# Ce que la quête d'avant a lancé sur la carte (vague, dragons, essai) s'arrête : /stop.
	var arrete: String = load("res://scripts/arret_general.gd").tout(get_tree())
	if arrete.begins_with("Arrêté"):
		get_node("/root/Debug").noter("histoire", "/histoire %s : d'abord, %s" % [numero, arrete.to_lower()])
	var avant := _etat_de_la_partie()
	var fiche := deroulement.preparer(numero)
	_noter_ce_qui_change(numero, avant, _etat_de_la_partie(), _copie)
	_montrer_phrase("", "Ta partie est copiée." if _copie != "" else "Ta partie n'est pas encore écrite : rien à copier.", "")
	# Une quête « à venir » : sa page, puis la suivante ; rien ne bouge, rien n'est appelé.
	var essai: Dictionary = {} if fiche.get("a_venir", false) else fiche.get("a_tester", {})
	_remettre_a_neuf(essai.get("remettre", []))
	if etape != "":
		_aller_a_l_etape(etape)
		get_node("/root/Sauvegarde").demander_sauvegarde()
		return Commandes.reponse(true, "histoire : quête %s, %s, étape %s" % [Recit.dite_de(fiche), fiche["titre"], etape])
	var lieu: Variant = essai.get("lieu")
	var heros := get_tree().get_first_node_in_group("joueur") as Node3D
	if lieu is Array and lieu.size() == 3 and heros != null:
		heros.global_position = Vector3(lieu[0], lieu[1], lieu[2])
		if heros is CharacterBody3D:
			heros.velocity = Vector3.ZERO
	var suite := str(essai.get("commande", ""))
	if suite != "":
		Commandes.executer(suite)
	get_node("/root/Sauvegarde").demander_sauvegarde()
	return Commandes.reponse(true, "histoire : quête %s, %s" % [Recit.dite_de(fiche), fiche["titre"]])


# Pour un bouton « Y aller » : les étapes d'avant sont faites (la première option des choix), le héros
# est posé au « lieu » de celle-ci, le pays derrière la porte de guerre prêt s'il est là-bas.
func _aller_a_l_etape(voulue: String) -> void:
	for garde in 40:
		var ici := deroulement.etape_en_cours()
		if ici.is_empty() or str(ici.get("id", "")) == voulue:
			break
		if ici["type"] == "choisir":
			deroulement.choisir(str(ici["options"][0]["id"]))
		else:
			deroulement.finir_etape(str(ici["id"]))
	var lieu: Variant = deroulement.etape_en_cours().get("lieu")
	var heros := get_tree().get_first_node_in_group("joueur") as CharacterBody3D
	if not lieu is Array or heros == null:
		return
	EmmeneMoi.preparer_le_pays(get_tree(), Vector3(lieu[0], 0.0, lieu[2]))
	var ici_meme := Vector3(lieu[0], 0.0, lieu[2])
	var y: Variant = PlaceDeCombat.terrain(get_tree().current_scene, ici_meme + Vector3.UP * 60.0)
	var sol := maxf(float(y) if y != null else float(lieu[1]), EmmeneMoi.hauteur_au_pays(get_tree(), ici_meme))
	heros.velocity = Vector3.ZERO
	heros.global_position = ici_meme + Vector3.UP * (sol + 0.3)
	heros.reset_physics_interpolation()
	get_node("/root/Debug").noter("histoire", "essai : posé à l'étape %s, en %s" % [voulue, heros.global_position.snappedf(0.1)])


# La partie telle qu'elle est à cet instant, copiée une seule fois par lancement du jeu : les essais
# suivants ne recouvrent pas la vraie. Hors du roulement des copies (sauvegarde.gd, COPIES_AUTO), elle
# ne s'efface jamais seule. Faux : il y avait une partie, et elle n'est pas copiée.
func _garder_la_partie() -> bool:
	var sauvegarde := get_node("/root/Sauvegarde")
	if not sauvegarde.actif or _copie != "":
		return true
	sauvegarde._sauvegarder_partie()
	var copie: String = sauvegarde.garder_une_copie("histoire")
	var a_part := copie.replace(".copie-", ".avant-histoire-")
	if copie == "" or DirAccess.rename_absolute(copie, a_part) != OK:
		return false
	_copie = a_part
	return true


func _etat_de_la_partie() -> Dictionary:
	var joueur = get_node("/root/Joueur")
	return {"niveau": joueur.personnage.obtenir_niveau(), "quetes": joueur.quetes.vers_dictionnaire().duplicate(true),
		"faits": joueur.histoire.faits.duplicate(true)}


# Au journal, une ligne : niveau, quêtes et mémoire du monde avant et après, et la copie.
func _noter_ce_qui_change(numero: String, avant: Dictionary, apres: Dictionary, copie: String) -> void:
	var parties: Array[String] = ["niveau %d → %d" % [avant["niveau"], apres["niveau"]]]
	for quoi: String in ["quetes", "faits"]:
		var changes: Array[String] = []
		for cle: Variant in avant[quoi].keys() + apres[quoi].keys():
			if str(cle) not in changes and (not avant[quoi].has(cle) or not apres[quoi].has(cle) or str(avant[quoi][cle]) != str(apres[quoi][cle])):  # un fait peut passer d'un nombre à « faux »
				changes.append(str(cle))
		parties.append("%s %d → %d, changés : %s" % ["quêtes" if quoi == "quetes" else "mémoire du monde",
			avant[quoi].size(), apres[quoi].size(),
			", ".join(changes.slice(0, 8)) + (" …" if changes.size() > 8 else "") if not changes.is_empty() else "aucun"])
	get_node("/root/Debug").noter("histoire", "/histoire %s : %s ; copie : %s" % [numero, " ; ".join(parties),
		copie.get_file() if copie != "" else "aucune"])


# Le bouton d'une quête : « a_tester.remettre », les commandes qui remettent son boss à neuf
# (« /lieu orages orage », « /stop »), même s'il a déjà été battu dans cette partie.
func _remettre_a_neuf(commandes: Variant) -> void:
	if not commandes is Array:
		return
	for commande: String in commandes:
		var dit: String = Commandes.executer(commande)
		get_node("/root/Debug").noter("histoire", "bouton : %s, remis à neuf (%s)" % [commande, dit])


func _commande_choix(recus: Dictionary) -> Dictionary:
	var option := str(recus["option"])
	if deroulement.choisir(option):
		return Commandes.reponse(true, "choisi : %s" % option)
	return Commandes.reponse(false, "aucun choix de ce nom en ce moment")


func _commande_passer(_recus: Dictionary) -> Dictionary:
	var etape := deroulement.etape_en_cours()
	if etape.is_empty():
		return Commandes.reponse(false, "aucune étape en cours")
	deroulement.finir_etape(str(etape.get("id", "")))
	return Commandes.reponse(true, "étape passée : %s" % etape["journal"])


func _commande_reprendre(_recus: Dictionary) -> Dictionary:
	var ok := combat_en_pause
	return Commandes.reponse(ok, reprendre_le_combat("/histoire_reprendre"))


# Les phrases dites d'un coup attendent leur tour : une à la fois, un écart entre deux.
# Chacune est déjà au journal (« dit : »), et l'est encore quand elle s'affiche.
func _montrer_phrase(qui: String, texte: String, voix: String) -> void:
	_file_phrases.append([qui, texte, voix])
	if _reste_phrase <= 0.0 and _ecart <= 0.0:
		_phrase_suivante()


func _avancer_les_phrases(delta: float) -> void:
	if _reste_phrase > 0.0:
		_reste_phrase -= delta
		if _reste_phrase <= 0.0:
			_sous_titre.visible = false
			_ecart = ECART_PHRASES_S
		return
	if _ecart > 0.0:
		_ecart -= delta
		if _ecart > 0.0:
			return
	_phrase_suivante()  # rien à l'écran : la suivante, si elle n'attend pas la fin du combat


func _phrase_suivante() -> void:
	if _file_phrases.is_empty() or get_tree().get_first_node_in_group(RetourAuSpawn.GROUPE_ECRAN) != null:
		return  # derrière l'écran noir de la mort, personne ne la lirait
	var ecran := get_node_or_null("EcranHistoire")  # ecran_histoire.gd : les importantes attendent la fin du combat
	if ecran != null and ecran.phrase_attend(_file_phrases[0]):
		return
	var phrase: Array = _file_phrases.pop_front()
	var nom := Recit.nom_de(phrase[0]) if phrase[0] != "" else ""
	_sous_titre.text = phrase[1] if nom == "" else "%s — %s" % [nom, phrase[1]]
	_sous_titre.visible = true
	_reste_phrase = clampf(PHRASE_BASE_S + PHRASE_PAR_LETTRE_S * str(phrase[1]).length(), PHRASE_MIN_S, PHRASE_MAX_S)
	get_node("/root/Debug").noter("histoire", "à l'écran : %s%s (%.1f s, encore %d)" % [
		"%s : " % nom if nom != "" else "", phrase[1], _reste_phrase, _file_phrases.size()])


## La phrase à l'écran s'en va (un clic dessus) : la suivante vient après l'écart.
func passer_la_phrase() -> void:
	if _reste_phrase <= 0.0:
		return
	get_node("/root/Debug").noter("histoire", "bouton cliqué : phrase passée (%s), encore %d" % [_sous_titre.text, _file_phrases.size()])
	_reste_phrase = 0.0
	_sous_titre.visible = false
	_ecart = ECART_PHRASES_S


## Combien de phrases attendent leur tour (tests).
func phrases_en_attente() -> int:
	return _file_phrases.size()


func _rafraichir() -> void:
	deroulement.appeler()
	_lacher_les_scripts_finis()
	_poser_les_decors()
	_poser_le_secours()
	var hud := get_tree().current_scene.get_node_or_null("Hud") if get_tree().current_scene != null else null
	if hud != null and hud.has_method("rafraichir_journal"):
		hud.rafraichir_journal()
	get_node("/root/Sauvegarde").demander_sauvegarde()


## Un mort ne revient pas : sa place reste vide. Celui qui n'est plus mort (« /histoire N »
## qui remet la mémoire, ou « revient » d'une étape) reprend la sienne, tel qu'il y était.
func _cacher_les_morts() -> void:
	var memoire = get_node("/root/Joueur").histoire
	for qui: String in _caches.keys():
		var noeud: Variant = _caches[qui]
		if not is_instance_valid(noeud):
			_caches.erase(qui)  # sa carte est partie
		elif not memoire.est_mort(qui):
			_caches.erase(qui)
			_remontrer(noeud as Node3D, qui)
	for pnj: Node in get_tree().get_nodes_in_group("pnj_amicaux"):
		var qui := Recit.qui_est(str(pnj.get("id_pnj")), deroulement.dossier)
		if qui != "" and memoire.est_mort(qui) and pnj is Node3D:
			_caches[qui] = pnj
			pnj.set_meta(&"histoire_avant", [pnj.process_mode, (pnj as Node3D).visible])
			(pnj as Node3D).visible = false
			pnj.process_mode = Node.PROCESS_MODE_DISABLED  # sa collision part avec lui
			pnj.remove_from_group("pnj_amicaux")
			get_node("/root/Debug").noter("histoire", "place vide : %s" % qui)
			_places[qui] = PlaceDUnMort.poser(get_tree().current_scene, pnj,
				Recit.personnages(deroulement.dossier)[qui].get("place", {}))


# Il n'a pas bougé pendant qu'il était caché : sa place, son métier et sa boutique sont les siens.
func _remontrer(pnj: Node3D, qui: String) -> void:
	if is_instance_valid(_places.get(qui)):
		_places[qui].queue_free()
	_places.erase(qui)
	var avant: Array = pnj.get_meta(&"histoire_avant", [Node.PROCESS_MODE_INHERIT, true])
	pnj.remove_meta(&"histoire_avant")
	pnj.process_mode = avant[0]
	pnj.visible = avant[1]
	pnj.add_to_group("pnj_amicaux")
	var p := pnj.global_position
	get_node("/root/Debug").noter("histoire", "de retour à sa place : %s (%.0f, %.0f)" % [qui, p.x, p.z])


## Le script d'une étape « script » : un nœud posé sur la carte (il part avec elle), ou un
## objet gardé ici. commencer(deroulement, etape) est appelé à chaque lancement, et de nouveau
## à chaque ouverture de carte : un script doit accepter d'être relancé.
func _lancer_script(etape: Dictionary) -> void:
	var cle := deroulement.cle_de_l_etape()
	_lacher_script(cle)
	var modele: Variant = load(str(etape["script"]))
	if not modele is GDScript:
		push_warning("histoire.gd : script d'étape introuvable : %s" % etape.get("script", ""))
		get_node("/root/Debug").noter("histoire", "script d'étape introuvable : %s" % etape.get("script", ""))
		return
	var fait = modele.new()
	_scripts[cle] = fait
	if fait is Node:
		var carte := get_tree().current_scene
		(carte if carte != null else self).add_child(fait)
	if fait.has_method("commencer"):
		fait.commencer(deroulement, etape)
	get_node("/root/Debug").noter("histoire", "script d'étape lancé : %s (%s)" % [etape["script"], cle])


# a_l_ouverture.json : chaque script dont « si » est vrai est posé sur la carte qui s'ouvre
# (un nœud) ; ouvrir(deroulement) est appelé. Rien n'est gardé : la carte suivante refait tout.
func _lancer_l_ouverture() -> void:
	for entree: Dictionary in Recit.a_l_ouverture(deroulement.dossier):
		if not deroulement.verifie(entree.get("si", {})):
			continue
		var modele: Variant = load(str(entree["script"])) if ResourceLoader.exists(str(entree["script"])) else null
		if not modele is GDScript:
			get_node("/root/Debug").noter("histoire", "ouverture : script introuvable : %s" % entree["script"])
			continue
		var fait = modele.new()
		if fait is Node and get_tree().current_scene != null:
			fait.add_to_group(&"de_l_histoire")
			get_tree().current_scene.add_child(fait)
		if fait.has_method("ouvrir"):
			fait.ouvrir(deroulement)
		get_node("/root/Debug").noter("histoire", "ouverture : %s" % entree["script"])


# Les décors qui durent après leur quête (champ « decor » d'une fiche) : posés sur la carte
# ouverte tant que leur « si » est vrai (par défaut : la quête est finie), retirés sinon.
# Une carte qui s'ouvre les a perdus : ils sont reposés.
func _poser_les_decors() -> void:
	var carte := get_tree().current_scene
	if carte == null:
		return
	for fiche: Dictionary in Recit.quetes(deroulement.dossier):
		var decors: Array = fiche.get("decor", [])
		for i in decors.size():
			var decor: Dictionary = decors[i]
			var cle := "%s/%d" % [fiche["id"], i]
			var voulu := deroulement.verifie(decor.get("si", {"fait:" + str(fiche["id"]): true}))
			var pose: Variant = _decors.get(cle)
			var la := is_instance_valid(pose) and pose is Node and (pose as Node).is_inside_tree()
			if voulu and not la:
				_decors[cle] = _poser(decor, cle, carte)
			elif not voulu and la:
				(pose as Node).queue_free()
				_decors.erase(cle)
				get_node("/root/Debug").noter("histoire", "décor retiré : %s" % cle)


func _poser(decor: Dictionary, cle: String, carte: Node) -> Node:
	var chemin := str(decor.get("scene", decor.get("script", "")))
	var modele: Variant = load(chemin) if ResourceLoader.exists(chemin) else null
	var noeud: Node = null
	if modele is PackedScene:
		noeud = (modele as PackedScene).instantiate()
	elif modele is GDScript:
		noeud = (modele as GDScript).new() as Node
	if noeud == null:
		get_node("/root/Debug").noter("histoire", "décor introuvable : %s (%s)" % [chemin, cle])
		return null
	noeud.name = "Decor_" + cle.replace("/", "_")
	noeud.add_to_group(&"de_l_histoire")
	carte.add_child(noeud)
	var lieu: Variant = decor.get("lieu")
	if noeud is Node3D and lieu is Array and lieu.size() == 3:
		(noeud as Node3D).global_position = Vector3(lieu[0], lieu[1], lieu[2])
	if noeud.has_method("poser"):
		noeud.poser(deroulement, decor)
	get_node("/root/Debug").noter("histoire", "décor posé : %s, %s, %s" % [cle, chemin, lieu])
	return noeud


# Les scripts des étapes finies s'en vont. Celui qui sait quand partir (« encore_la », voir
# acte2a/etape_jouee.gd) range d'abord ce qu'il a posé, puis s'en va tout seul.
func _lacher_les_scripts_finis() -> void:
	for cle: String in _scripts.keys():
		if cle == deroulement.cle_de_l_etape():
			continue
		var fait: Variant = _scripts[cle]
		if is_instance_valid(fait) and fait is Node and (fait as Node).has_method("encore_la"):
			_scripts.erase(cle)
		else:
			_lacher_script(cle)


func _lacher_script(cle: String) -> void:
	var ancien: Variant = _scripts.get(cle)
	_scripts.erase(cle)
	if is_instance_valid(ancien) and ancien is Node:
		(ancien as Node).queue_free()

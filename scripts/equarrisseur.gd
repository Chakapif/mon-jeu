extends "res://scripts/metier_sur_place.gd"
## =============================================================================
## equarrisseur.gd — Dépecer les bêtes : la dernière frappe décide de la matière
## =============================================================================
## Créé par metiers.gd. Seule une bête se dépèce (« animaux » de metiers.json) : son corps
## déjà fouillé (ou qui n'avait rien) se dépèce d'un clic droit bref, tout près : le héros
## travaille tout seul, puis on choisit ce qu'on garde. Achevée par le feu, elle donne des os
## calcinés ; par la foudre, des os foudroyés ; à l'arme pendant qu'elle est étourdie, des
## crânes intacts. Un boss, un gardien ou un dragon : de la moelle noire. Une seule part par
## corps ; les os longs sont toujours possibles, et la seule part d'une bête tuée simplement
## à l'arme.
##
## Un mort ne se dépèce jamais. Ses os sont dans son butin (« os_des_morts ») : une seule
## sorte, celle de sa mort, en nombre fixe, ramassée en le fouillant. Ils y sont dès qu'il
## tombe (son signal « mort », _sur_mort()) ; le coup du héros, connu juste après, dit lesquels.
##
## Le losange (signe_butin.gd) ne veut dire que « butin » : une bête à dépecer porte un autre
## signe, discret (signe_depecage.gd), et l'invite dit quoi faire tout près.
##
## Un objet ou une porte sous la souris, un ennemi vivant, un corps à fouiller, un
## arbre ou un rocher tout proche passent avant. Réglages : data/metiers.json.
##
## L'invite et le clic suivent la même règle (a_depecer(), puis propose()) : l'invite n'est
## que sur le corps qu'un clic droit bref dépècerait. Un corps qui ne se voit plus ou fait de
## pierre (« sans_peau ») ne propose rien. Un clic sur une invite affichée qui ne fait rien
## écrit toujours pourquoi au journal.

const GesteTravail := preload("res://scripts/geste_travail.gd")
const PanneauChoix := preload("res://scripts/panneau_choix_os.gd")
const PanneauCoupe := preload("res://scripts/panneau_coupe.gd")
const SigneButin := preload("res://scripts/signe_butin.gd")
const SigneDepecage := preload("res://scripts/signe_depecage.gd")
const ToucheFouiller := preload("res://scripts/touche_fouiller.gd")
const ControlesEnnemi := preload("res://scripts/controles_ennemi.gd")
const CoupDonne := preload("res://scripts/coup_donne.gd")
const JournalObjets := preload("res://scripts/journal_objets.gd")
const FACON := &"facon_de_mort"
const DEPECE := &"depece"
const OUVERT := &"depece_a_choisir"  # le travail est fait, il reste à choisir
const OS_LAISSES := &"os_laisses"    # ce mort a déjà laissé ses os dans son butin
const SURSIS := &"os_en_sursis"      # mort en sursis (ennemi.gd) : ses os viendront s'il est achevé
const SUIVI := &"os_suivi_par"       # sa mort est écoutée par cet équarrisseur
## Dans un butin, la clé qui marque les os laissés ici.
const PART := "os_d_un_mort"
const GROUPE_FENETRE := &"fenetres_ouvertes"  # Échap ferme le choix, sans ouvrir le menu
const OS_LONG := "os_long"
const TasDOs := preload("res://scripts/tas_d_os.gd")
const RECENSEMENT := 0.2  # s entre deux recherches de corps

var _corps_proches: Array = []  # à dépecer, à moins de « vue_m »
var _tas: MultiMeshInstance3D   # les os des squelettes partis en éclats, tant qu'ils sont à prendre
var _corps: Node3D              # celui qu'on dépèce
var _matiere := ""
var _options: Array = []  # [{"id", "quantite"}] : ce que ce corps peut donner
var _comment := ""        # comment il est mort, pour le journal
var _choix: Control       # la question posée, null sinon
var _lieu := ""
var _attente := 0.0
var _propose: Node3D       # le corps qui porte l'invite, null s'il n'y en a pas
var _signes: Array = []    # les corps où l'équarrisseur a posé son signe


func _init() -> void:
	name = "Equarrisseur"
	metier = "equarrisseur"


func configurer(joueur: CharacterBody3D, dialogue: Node, messages: Node) -> void:
	super(joueur, dialogue, messages)
	_donnees.coup_donne.connect(_sur_coup)
	_tas = TasDOs.new(reglages["tas_d_os"])
	add_child(_tas)
	if dialogue != null:
		dialogue.clic_dans_le_vide.connect(_sur_clic)
	get_tree().node_added.connect(_suivre_la_mort)
	for noeud: Node in get_tree().root.find_children("*", "CharacterBody3D", true, false):
		_suivre_la_mort(noeud)


# --- Comment il est mort ------------------------------------------------------------

func _sur_coup(cible: Node3D, sort: String, _voulu: int, _pris: int, evite: String, _critique: bool) -> void:
	if evite == CoupDonne.DEJA_MORT or not is_instance_valid(cible) or not cible.has_method("est_vivant"):
		return
	if cible.est_vivant():
		return
	cible.set_meta(FACON, facon_du_coup(sort, cible.has_meta(ControlesEnnemi.MORT_ETOURDI)))
	_selon_sa_mort(cible)


## "feu", "foudre", "etourdi" ou "normal" (« facons » de metiers.json).
func facon_du_coup(sort: String, etourdi: bool) -> String:
	var element := str(Catalogue.obtenir_capacite(sort).get("element", ""))
	for facon: String in reglages["facons"]:
		if facon == element or sort in reglages["facons"][facon]["coups"]:
			return facon
	return "etourdi" if etourdi else "normal"


# Un ennemi tombé sans un coup du héros (chute, allié) : comme à l'arme.
func _fiche_de(corps: Node3D) -> Dictionary:
	return reglages["facons"][corps.get_meta(FACON, "normal")]


## Les parts que ce corps peut donner, une seule à garder : [{"id", "quantite"}]. Sa mort
## décide des sortes, le rang du nombre.
func options_de(corps: Node3D) -> Array:
	var nombre := int(Metiers.fiche_du_rang(self, metier)["quantite"])
	var options: Array = [{"id": OS_LONG, "quantite": nombre + int(reglages["os_longs_en_plus"])}]
	var matiere: String = _fiche_de(corps)["matiere"]
	if matiere != OS_LONG:
		options.append({"id": matiere, "quantite": nombre})
	if est_unique(corps):
		options.append({"id": reglages["unique"]["matiere"], "quantite": int(reglages["unique"]["quantite"])})
	return options


func est_unique(corps: Node3D) -> bool:
	var regle: Dictionary = reglages["unique"]
	return corps.donnees.get("famille", "") in regle["familles"] or corps.donnees.get("rang", "") in regle["rangs"] \
		or regle["groupes"].any(func(groupe: String) -> bool: return corps.is_in_group(groupe))


## Seule une bête se dépèce (« animaux » de metiers.json) : sa famille, son nom de fiche ou
## un de ses groupes.
func est_un_animal(corps: Node3D) -> bool:
	if not corps.get("donnees") is Dictionary:
		return false
	return fiche_d_animal(corps.donnees) or fiche_d_animal({"id": str(corps.get("id_pnj"))}) \
		or reglages["animaux"]["groupes"].any(func(groupe: String) -> bool: return corps.is_in_group(groupe))


## La même question pour une fiche de pnjs.json.
func fiche_d_animal(fiche: Dictionary) -> bool:
	var regle: Dictionary = reglages["animaux"]
	return str(fiche.get("famille", "")) in regle["familles"] or str(fiche.get("id", "")) in regle["id"]


# --- Les os des morts ---------------------------------------------------------------

# Comme ecoute_du_jeu.gd : tout ennemi qui paraît, sa mort est écoutée une fois.
func _suivre_la_mort(noeud: Node) -> void:
	if noeud.has_signal(&"mort") and "retenir_mort" in noeud and noeud.get_meta(SUIVI, 0) != get_instance_id():
		noeud.set_meta(SUIVI, get_instance_id())
		noeud.connect(&"mort", _sur_mort.bind(noeud))


# Il vient de tomber, son butin est fait (ennemi.gd, _mourir()). Le coup du héros n'est pas
# encore connu : des os ordinaires, que _sur_coup() change aussitôt s'il est mort autrement.
func _sur_mort(corps: Node) -> void:
	if not is_instance_valid(corps):
		return
	for marque: StringName in [FACON, OS_LAISSES, SURSIS]:
		corps.remove_meta(marque)
	if corps.get("_en_sursis") == true:
		corps.set_meta(SURSIS, true)  # relevé ou achevé : _process() le suit
		return
	_laisser_les_os(corps)


## Ce qu'un mort laisse dans son butin : {"id", "quantite"}. Une seule sorte, sans hasard : la
## moelle d'un corps rare, sinon l'os de sa mort. Le nombre : « os_des_morts ».
func part_d_un_mort(corps: Node3D) -> Dictionary:
	var matiere: String = reglages["unique"]["matiere"] if est_unique(corps) else str(_fiche_de(corps)["matiere"])
	return {"id": matiere, "quantite": int(reglages["os_des_morts"][matiere])}


## Vrai pour un mort qui doit encore laisser ses os : ni une bête, ni de la pierre, ni un
## mannequin, ni un corps du combat final, ni une mort en sursis (ennemi.gd : son butin vient
## quand elle est achevée).
func _doit_ses_os(corps) -> bool:
	return is_instance_valid(corps) and corps is Node3D and corps.is_inside_tree() and not corps.is_queued_for_deletion() \
		and corps.has_method("est_vivant") and not corps.est_vivant() and not corps.has_meta(OS_LAISSES) \
		and corps.get("butin") is Dictionary and corps.get("autres_butins") is Array and corps.get("donnees") is Dictionary \
		and corps.get("_en_sursis") != true and corps.has_method("_marquer_butin") \
		and corps.donnees.get("famille", "") not in reglages["sans_os"] and not corps.is_in_group("hors_carte") \
		and a_une_peau(corps) and not est_un_animal(corps)


# Ses os rejoignent son butin : ramassés avec le reste, sous le même losange. Une fois par mort.
func _laisser_les_os(corps) -> void:
	if not _doit_ses_os(corps):
		return
	corps.set_meta(OS_LAISSES, true)
	var os := {PART: true}
	_ecrire_la_part(os, part_d_un_mort(corps))
	if corps.butin.is_empty():
		corps.butin = os
		corps._marquer_butin(2.0 if corps.rayon_corps > 1.5 else 0.9)
	else:
		corps.autres_butins.append(os)
	_noter_les_os.call_deferred(corps)  # une fois le coup qui l'a tué connu


func _ecrire_la_part(os: Dictionary, part: Dictionary) -> void:
	os.merge({"id": part["id"], "cle": part["id"], "quantite": part["quantite"],
		"rarete": str(Catalogue.obtenir_objet(part["id"])["rarete"])}, true)


# Le coup du héros vient d'être connu (_sur_coup()) : les os laissés sont ceux de cette mort.
func _selon_sa_mort(corps: Node3D) -> void:
	if not corps.has_meta(OS_LAISSES) or not corps.get("autres_butins") is Array:
		return
	var part := part_d_un_mort(corps)
	for reste: Dictionary in [corps.butin] + corps.autres_butins:
		if not reste.get(PART, false) or reste["id"] == part["id"]:
			continue
		_ecrire_la_part(reste, part)
		if is_same(reste, corps.butin):  # seul butin : le losange prend sa couleur
			SigneButin.retirer(corps)
			corps._marquer_butin(2.0 if corps.rayon_corps > 1.5 else 0.9)


func _noter_les_os(corps) -> void:
	if not is_instance_valid(corps) or not corps.get("donnees") is Dictionary:
		return
	var part := part_d_un_mort(corps)
	var debug := get_node("/root/Debug")
	debug.noter("metier", "os laissés : %s, %s, %d %s dans son butin" % [debug.id_et_lieu(corps),
		_fiche_de(corps)["dit"], part["quantite"], part["id"]])


## Vrai s'il reste des os à ramasser sur ce corps.
func os_a_prendre(corps) -> bool:
	if not is_instance_valid(corps) or not corps.get("butin") is Dictionary:
		return false
	var restes: Array = [corps.butin] + (corps.autres_butins if corps.get("autres_butins") is Array else [])
	return restes.any(func(reste: Dictionary) -> bool: return reglages["os_des_morts"].has(str(reste.get("id", ""))))


# --- Les corps à dépecer ------------------------------------------------------------

# Sans type : le corps a pu être effacé depuis le dernier recensement. Pas ceux du combat
# final (« hors_carte ») : un sbire tombé n'est pas une carcasse, et le combat continue.
func a_depecer(corps) -> bool:
	return is_instance_valid(corps) and corps.is_inside_tree() and not corps.is_queued_for_deletion() \
		and corps.has_method("est_vivant") and not corps.est_vivant() and corps.get("butin") is Dictionary \
		and corps.butin.is_empty() and corps.get("donnees") is Dictionary and not corps.has_meta(DEPECE) \
		and corps.donnees.get("famille", "") not in reglages["sans_os"] and not corps.is_in_group("hors_carte") \
		and a_une_peau(corps) and est_un_animal(corps) and se_voit(corps)


## La pierre n'a pas de peau (« sans_peau » de metiers.json).
func a_une_peau(corps: Node3D) -> bool:
	var pierre: Dictionary = reglages.get("sans_peau", {})
	return str(corps.get("id_pnj")) not in pierre.get("id", []) \
		and corps.donnees.get("famille", "") not in pierre.get("familles", [])


## Son corps se voit, ou c'est un squelette parti en éclats dont le tas d'os reste.
func se_voit(corps: Node3D) -> bool:
	if not corps.is_visible_in_tree():
		return false
	var modele = corps.get("modele_racine")
	if not modele is Node3D or not is_instance_valid(modele) or (modele as Node3D).is_visible_in_tree():
		return true
	return corps.has_method("_vole_en_eclats") and corps._vole_en_eclats()


## Pourquoi ce corps ne se dépèce pas ; "" s'il se dépèce. Pour le journal.
func pourquoi_pas(corps) -> String:
	if not is_instance_valid(corps) or not corps.is_inside_tree() or corps.is_queued_for_deletion():
		return "le corps a disparu"
	if corps.has_method("est_vivant") and corps.est_vivant():
		return "il est vivant"
	if corps.get("donnees") is Dictionary and not est_un_animal(corps):
		return "%s n'est pas une bête : un mort ne se dépèce pas" % str(corps.get("id_pnj"))
	if corps.get("butin") is Dictionary and not corps.butin.is_empty():
		return "à fouiller d'abord"
	if corps.has_meta(DEPECE):
		return "déjà dépecé"
	if not corps.get("donnees") is Dictionary or corps.donnees.get("famille", "") in reglages["sans_os"] \
			or not a_une_peau(corps):
		return "rien à dépecer sur %s" % str(corps.get("id_pnj"))
	if corps.is_in_group("hors_carte"):
		return "un corps du combat final"
	if not se_voit(corps):
		return "son corps ne se voit plus"
	if not a_portee(corps):
		return "trop loin (%.1f m)" % corps.distance_bord(_joueur.global_position)
	if au_travail():
		return "déjà au travail"
	if not _donnees.personnage.est_vivant():
		return "le héros est mort"
	return ""


## Le corps qui porte l'invite : celui qu'un clic droit bref dépècerait. null : aucun.
func propose() -> Node3D:
	return _propose if a_depecer(_propose) and a_portee(_propose) and not au_travail() else null


# Un corps dont le tas d'os reste à voir : ses os ne sont pas encore ramassés.
func _est_tombe(corps: Node) -> bool:
	return corps is Node3D and corps.is_inside_tree() and corps.has_method("est_vivant") and not corps.est_vivant() \
		and not corps.has_meta(DEPECE) and not corps.is_in_group("hors_carte") \
		and (not corps.has_meta(OS_LAISSES) or os_a_prendre(corps))


func a_portee(corps: Node3D) -> bool:
	return corps.distance_bord(_joueur.global_position) <= float(reglages["portee_m"])


func _process(delta: float) -> void:
	if _joueur == null:
		return
	_attente -= delta
	if _attente <= 0.0:
		_attente = RECENSEMENT
		var ennemis := get_tree().get_nodes_in_group("ennemis")
		for ennemi: Node in ennemis:
			if ennemi.has_meta(SURSIS) and ennemi.get("_en_sursis") != true:
				ennemi.remove_meta(SURSIS)
				_laisser_les_os(ennemi)  # achevé : ses os ; relevé : rien, il est vivant
		_corps_proches = ennemis.filter(func(e: Node) -> bool:
			return a_depecer(e) and e.distance_bord(_joueur.global_position) <= float(reglages["vue_m"]))
		_tas.montrer(ennemis.filter(_est_tombe), _joueur.global_position)
	_montrer_les_signes()


# Le signe du couteau, pas le losange du butin ; un seul dit quoi faire, le plus proche.
func _montrer_les_signes() -> void:
	var proche: Node3D = null
	_corps_proches = _corps_proches.filter(a_depecer)
	for corps in _signes:  # il a disparu, ou n'a plus rien à donner : plus d'invite
		if is_instance_valid(corps) and corps not in _corps_proches and corps != _corps:
			SigneDepecage.retirer(corps)
	_signes = _corps_proches.duplicate()
	for corps: Node3D in _corps_proches:
		if a_portee(corps) and (proche == null
				or corps.distance_bord(_joueur.global_position) < proche.distance_bord(_joueur.global_position)):
			proche = corps
	_propose = proche
	for corps: Node3D in _corps_proches:
		if corps == _corps:
			continue
		if not corps.has_node(SigneDepecage.NOM):
			SigneDepecage.poser(corps, ToucheFouiller.invite("choisir ce que tu gardes" if corps.has_meta(OUVERT)
				else "dépecer (%s)" % _fiche_de(corps)["dit"]), 2.0 if corps.rayon_corps > 1.5 else 0.9)
		SigneDepecage.montrer_portee(corps, corps == proche and not au_travail())


## Le corps à dépecer le plus proche du curseur, à portée ; sinon celui qui porte
## l'invite, que le clic droit bref dépèce comme elle le dit ; ou null.
func corps_sous(point: Vector2) -> Node3D:
	var vise := _corps_vise(point)
	return vise if vise != null else propose()


func _corps_vise(point: Vector2) -> Node3D:
	var camera := get_viewport().get_camera_3d()
	var meilleur: Node3D = null
	var ecart := float(reglages["rayon_clic_pixels"])
	for corps: Node3D in _corps_proches.filter(a_depecer):
		var milieu := corps.global_position + Vector3.UP * 0.5
		if camera == null or not a_portee(corps) or camera.is_position_behind(milieu):
			continue
		var rayon := camera.unproject_position(milieu).distance_to(
			camera.unproject_position(milieu + camera.global_basis.x * corps.rayon_corps))
		var loin := maxf(point.distance_to(camera.unproject_position(milieu)) - rayon, 0.0)
		if loin < ecart:
			ecart = loin
			meilleur = corps
	return meilleur


# Avec le système « clic_ce_qui_est_vise », butin_joueur.gd dit à qui revient le clic.
func _sur_clic(point: Vector2) -> void:
	if au_travail():
		return
	var affiche: Node3D = _propose if is_instance_valid(_propose) else null  # l'invite à l'écran
	if _pris_par_un_autre(point):
		if affiche != null:
			var raison := pourquoi_pas(affiche)
			_noter_le_clic(affiche, raison if raison != "" else "le clic va d'abord à %s" % _ce_qui_prend(point))
		return
	var corps := corps_sous(point)
	if corps == null:
		if affiche != null:
			_noter_le_clic(affiche, pourquoi_pas(affiche) if pourquoi_pas(affiche) != "" else "pas sous le curseur")
	elif not depecer(corps):
		_noter_le_clic(corps, pourquoi_pas(corps) if pourquoi_pas(corps) != "" else "sac plein")


# Un clic droit sur une invite affichée qui ne fait rien : le journal dit pourquoi.
func _noter_le_clic(corps: Node3D, pourquoi: String) -> void:
	get_node("/root/Debug").noter("metier", "clic droit sans dépeçage : %s, %s" % [
		get_node("/root/Debug").id_et_lieu(corps) if is_instance_valid(corps) else "?", pourquoi])


func _ce_qui_prend(point: Vector2) -> String:
	if Catalogue.systeme_actif(_messages.SYSTEME_VISE):
		return {_messages.Vise.PERSONNAGE: "un personnage", _messages.Vise.OBJET: "un objet ou une porte",
			_messages.Vise.ARBRE: "un arbre ou un rocher", _messages.Vise.ENNEMI: "un ennemi vivant",
			_messages.Vise.CORPS: "un corps à fouiller"}.get(_messages.premier_sous(point), "autre chose")
	return "autre chose sous le curseur"


func _pris_par_un_autre(point: Vector2) -> bool:
	if Catalogue.systeme_actif(_messages.SYSTEME_VISE):
		return _messages.premier_sous(point) != _messages.Vise.DEPOUILLE
	var arbre := get_tree().get_nodes_in_group(Bucheron.GROUPE).any(func(autre: Node) -> bool:
		return autre._joueur == _joueur and autre.clic_pour_un_arbre(point))
	return arbre or _ciblage != null and _ciblage.ennemi_sous(point) != null \
		or _messages.clic_pour_un_corps(point) or ToucheFouiller.sous(self, point) != null


# --- Le travail, puis le choix --------------------------------------------------------

## Renvoie false (avec un message) si ce n'est pas possible.
func depecer(corps: Node3D) -> bool:
	if au_travail() or not a_depecer(corps) or not a_portee(corps) or not _donnees.personnage.est_vivant():
		return false
	fermer_le_choix("un autre corps")
	_options = options_de(corps)
	if not _options.any(_a_la_place):
		_messages.message("Sac plein : pas de place pour les os", RATE)
		return false
	_corps = corps
	_comment = _fiche_de(corps)["dit"]
	_matiere = _options[-1]["id"]
	_lieu = get_node("/root/Debug").id_et_lieu(corps)
	SigneDepecage.retirer(corps)
	if corps.has_meta(OUVERT):  # déjà travaillé : il ne restait qu'à choisir
		_proposer()
		return true
	var travail := GesteTravail.new(reglages["travail"])
	travail.frappe.connect(func(_numero: int) -> void: _son("coup_dague", _joueur.global_position))
	_se_mettre_au_travail(travail, PanneauCoupe.new(travail, _matiere), corps.global_position, reglages["couteau"])
	_animer()
	return true


func _a_la_place(option: Dictionary) -> bool:
	return _donnees.inventaire.peut_recevoir(option["id"], option["quantite"])


func _physics_process(delta: float) -> void:
	if _choix != null:
		if not _donnees.personnage.est_vivant():
			fermer_le_choix("mort")
		elif _joueur.global_position.distance_to(_depart) > float(reglages["portee_m"]):
			fermer_le_choix("parti")
	if not au_travail():
		return
	var pourquoi := _derange()
	if pourquoi != "":
		interrompre(pourquoi)
		return
	_faire_un_pas(delta)
	geste.avancer(delta)
	if geste.fini():
		_ranger()
		if is_instance_valid(_corps):
			_corps.set_meta(OUVERT, true)
		_proposer()


## Arrêté avant la fin : le corps attend toujours.
func interrompre(pourquoi := "autre chose à faire") -> void:
	var arrete := au_travail()
	super(pourquoi)
	if arrete:
		_corps = null


func _dire_l_arret(pourquoi: String) -> String:
	return "dépeçage arrêté : %s, %s" % [_lieu, pourquoi]


# Une seule part possible : elle vient seule. Sinon, la question, sans limite de temps.
func _proposer() -> void:
	if _options.size() == 1:
		_garder(_options[0])
		return
	_depart = _joueur.global_position
	_choix = PanneauChoix.new(_options)
	_choix.choisi.connect(_garder)
	var calque := CanvasLayer.new()
	calque.name = "Choix"
	calque.layer = 3
	add_child(calque)
	calque.add_child(_choix)
	add_to_group(GROUPE_FENETRE)


## Échap et les autres fenêtres (groupe « fenetres_ouvertes »).
func fermer() -> void:
	fermer_le_choix()


## Fermé sans choisir : le corps attend. S'il a disparu entre-temps, la première part qui
## tient dans le sac est donnée.
func fermer_le_choix(pourquoi := "fermé") -> void:
	if _choix == null:
		return
	_effacer_le_choix()
	get_node("/root/Debug").noter("metier", "choix des os laissé : %s, %s" % [_lieu, pourquoi])
	if is_instance_valid(_corps):
		_corps = null
	elif pourquoi != "mort":
		_garder((_options.filter(_a_la_place) + _options)[0])


func _effacer_le_choix() -> void:
	if _choix != null:
		_choix.get_parent().queue_free()
		_choix = null
		remove_from_group(GROUPE_FENETRE)


# Avant le menu : Échap ne ferme que la question.
func _input(evenement: InputEvent) -> void:
	if _choix != null and evenement.is_action_pressed("pause"):
		fermer_le_choix("Échap")
		get_viewport().set_input_as_handled()


func _garder(option: Dictionary) -> void:
	var fiche := Catalogue.obtenir_objet(option["id"])
	if not _a_la_place(option):
		_messages.message("Sac plein : pas de place pour %d %s" % [option["quantite"], str(fiche["nom"]).to_lower()], RATE)
		if _choix == null:
			_corps = null
		return
	_effacer_le_choix()
	_donnees.inventaire.ramasser(option["id"], option["quantite"])
	var debug := get_node("/root/Debug")
	debug.noter("metier", "dépecé %s : %s, gardé %d %s parmi %s, rang %s" % [_lieu, _comment, option["quantite"], option["id"],
		", ".join(_options.map(func(o: Dictionary) -> String: return "%d %s" % [o["quantite"], o["id"]])),
		Metiers.fiche_du_rang(self, metier)["nom"]])
	debug.noter_objet("dépecé", option["id"], option["quantite"])
	if is_instance_valid(_corps):
		_corps.set_meta(DEPECE, true)
		debug.raconter(_corps, "dépecé", {"objet": option["id"], "quantite": option["quantite"]})
	_corps = null
	JournalObjets.noter({option["id"]: option["quantite"]}, "corps dépecé")
	_messages.message("+%d %s" % [option["quantite"], fiche["nom"]], Color(Catalogue.obtenir_rarete(fiche["rarete"])["couleur"]))
	_son("butin", _joueur.global_position)
	_annoncer_le_rang(Metiers.gagner(self, metier, int(reglages["points_par_corps"])))
	get_node("/root/Sauvegarde").demander_sauvegarde()

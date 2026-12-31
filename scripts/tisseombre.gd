extends Node
## =============================================================================
## tisseombre.gd — Le Tisseombre : la forme du Vide, ses sorts et L'Abandon
## =============================================================================
## Système « tisseombre », réservé à la carte d'essai. Une façon de jouer
## (facons_de_jouer.gd) : tant qu'on ne l'a pas prise, ce nœud ne fait rien.
## CombatJoueur garde les recharges, la mana et les gestes, et demande le reste ici par
## « facon ». Tous les nombres sont dans data/facons/tisseombre.json, la force des sorts
## dans data/force_des_sorts.json. L'écran est ecran_tisseombre.gd, le corps et les fils
## signes_tisseombre.gd : ils suivent les signaux.
##
## Il garde son équipement. HORS : ses sorts coûtent de la mana comme les autres.
## HORS -> FORME : la touche de la forme, avec assez de mana. Le temps de la forme seulement,
##   la barre de mana devient la barre du Vide : elle se vide de plus en plus vite, les sorts
##   la remplissent.
## FORME -> ABANDON : la même touche, tenue. Barre à zéro, on meurt. On en sort vivant en
##   coupant (la même touche, un appui, même étourdi) ou en tuant la cible marquée.
## -> EPUISE quelques secondes, puis HORS.
##
## Pris par /facon, il n'a pas de bouclier : Dispersion le remplace. Quelques secondes, rien ne l'atteint
## (part_recue, limiter, insaisissable : ni coup, ni étourdissement, ni recul ; seule une
## mort imposée, le vide, passe), il ne fait rien d'autre que marcher (interdit), et la
## barre comme la puissance s'arrêtent (_est_figee).
##
## Le temps est celui du jeu : une pause ne vide rien. La mort ne se décide qu'une fois
## par image affichée (_process), jamais dans une image trop longue pour être vue.

signal etat_change(etat: Etat)
## Une part d'« alertes » vient d'être franchie en descendant.
signal alerte(part: float)
signal maudit(cible: Node3D)
signal deferle(ou: Vector3, rayon: float)
## Relancée sur [param cible] déjà maudite : elle a maintenant [param charges] charges.
signal empile(cible: Node3D, charges: int)
signal frappe_du_dernier_mot(cible: Node3D)
## La touche est tenue pour la première fois : il faut dire au joueur ce que c'est.
signal a_expliquer
## Dans la forme, [param quoi] vient de remonter la barre du Vide de [param part].
signal remontee(quoi: String, part: float)
## Dispersion commence (vrai) ou finit (faux) : signes_tisseombre.gd fait la brume.
signal dispersion(oui: bool)

enum Etat { HORS, FORME, ABANDON, EPUISE }

const Coulisses := preload("res://scripts/coulisses.gd")
const CoupDonne := preload("res://scripts/coup_donne.gd")
const Projectile := preload("res://scripts/projectile.gd")
const Butin := preload("res://scripts/butin.gd")
const Caracteristiques := preload("res://scripts/caracteristiques.gd")
const ECRAN := "res://scripts/ecran_tisseombre.gd"
const SIGNES := "res://scripts/signes_tisseombre.gd"
const TalentsTisseombre := preload("res://scripts/talents_tisseombre.gd")
const Commandes := preload("res://scripts/commandes_terminal.gd")
## Le bouton « Forme du Vide, une minute » de la carte d'essai.
const COMMANDE_MINUTE := "forme_minute"
const CHEMIN := "res://scripts/bdd/data/facons/tisseombre.json"
const SYSTEME := "tisseombre"
const NOM := "Tisseombre"
## Pour l'arrêter d'ailleurs : call_group("tisseombre", "partir", "raison"), qui se paie comme
## une coupure, ou "couper_sans_mal" quand un essai rend de toute façon sa vie au héros.
const GROUPE := &"tisseombre"
const TRAIT := "trait_du_vide"
const MALEDICTION := "malediction"
const DERNIER_MOT := "dernier_mot"
const FORME := "forme_du_vide"
const DEFERLANTE := "deferlante"  # à la place de la malédiction, avec le talent du même nom
const SORTS := [TRAIT, MALEDICTION, DERNIER_MOT, FORME, DEFERLANTE]
## Hors de SORTS : ni l'allure ni l'épuisement n'y touchent.
const DISPERSION := "dispersion"
## Ce qui reste au moins dans la barre après une image trop longue.
const SURSIS := 0.005
## La mana affichée suit la barre à ce rythme : l'interface n'est pas refaite à chaque image.
const ENTRE_DEUX_ECRITURES := 0.1
const DEJA_VU := "user://tisseombre.cfg"
## Un habitant qui l'a vu faire s'en souvient (« reactions » de pnjs.json) : un fait de la
## mémoire du monde de ce héros, « fait:<habitant>_a_vu_le_vide ».
const A_VU := "fait:%s_a_vu_le_vide"
const RECUL_S := 0.35         # le temps de son pas en arrière

static var _reglages := {}

var etat := Etat.HORS
## Ce qui reste dans la barre du Vide, de 0 à 1.
var reste := 0.0
var figee := false
var explique := false         ## l'explication a déjà été montrée

var _combat: Node
var _joueur: CharacterBody3D
var _donnees: Node            # l'autoload Joueur
var _hud: Node
var _vus: Array = []          # l'écran et les signes, tant que le style est pris
var _temps := 0.0             # vraies secondes dans la forme, L'Abandon compris
var _pousse := 0.0            # secondes de forme en plus, données par « La puissance »
var _abandon_s := 0.0         # dont celles de L'Abandon
var _epuise := 0.0
var _marquee = null           # la cible de L'Abandon ; sans type : elle peut être libérée
var _case := -1               # la case de la forme, tant que sa touche est tenue
var _touche := ""             # et l'action de sa case (sort_1…)
var _tenu := 0.0
var _lachee := false          # la touche qui a lancé L'Abandon a été relâchée
var _relachee := 0.0          # et depuis combien de secondes
var _figee_s := 0.0           # secondes figées parce que la cible est intouchable
var _gel := 0.0               # après une image trop longue
var _image := -1              # l'image affichée en cours, et le temps de jeu qu'elle contient
var _dans_l_image := 0.0
var _mana_ecrite := 0
var _mana_max := 0
var _prochaine_ecriture := 0.0
var _maudits: Array = []      # {cible, ou, reste, morsure}
var _mot_paye := 0            # la vie déjà payée pour ce Dernier mot, relances comprises
var _nourri := 0              # vie rendue par la malédiction, pas encore montrée
var _nourri_depuis := 0.0
var _nourri_par := {}         # les ennemis rongés pendant ce temps
var _faits := 0               # dégâts faits depuis l'entrée, pour le journal
var _disperse := 0.0          # secondes de Dispersion qui restent
## Son arbre : ce que chaque choix change (talents_tisseombre.gd).
var talents: TalentsTisseombre
var _par_l_arbre := false     # éveillé par un point de sa branche, sans /facon
## La forme du Vide d'une minute (« forme_d_une_minute ») : « partout », ou par son bouton sur
## la carte d'essai, jusqu'au style rendu. Faux : la forme d'avant.
var minute := false
var _su_par_le_bouton := false  # le bouton lui a appris tous ses sorts, jusqu'au style rendu
var _boss_du_bouton: Node3D = null  # celui qu'il a planté devant


static func actif() -> bool:
	return Catalogue.systeme_actif(SYSTEME)


static func reglages() -> Dictionary:
	if _reglages.is_empty():
		_reglages = JSON.parse_string(FileAccess.get_file_as_string(CHEMIN))
	return _reglages


func _init() -> void:
	name = NOM
	add_to_group(GROUPE)


# Sous FaconsDeJouer, lui-même posé par main.gd une fois le héros et l'interface en place.
func _ready() -> void:
	var facons := get_parent()
	_joueur = facons.get_parent().get_node("Player")
	_hud = facons.get_parent().get_node("Hud")
	_combat = _joueur.get_node("CombatJoueur")
	_donnees = get_node("/root/Joueur")
	_donnees.coup_donne.connect(_sur_coup_donne)
	_combat.capacite_lancee.connect(_sur_sort_lance)
	_combat.capacite_lancee.connect(_partager_la_recharge)
	var garde := ConfigFile.new()
	explique = garde.load(DEJA_VU) == OK and bool(garde.get_value("tisseombre", "explique", false))
	# Le jeu se ferme pour de bon : L'Abandon se paie avant que la partie s'écrive. Un plantage,
	# lui, ne prévient pas : la dernière partie écrite a toute sa vie, il n'est jamais puni.
	get_node("/root/Sauvegarde").bientot_fermee.connect(partir.bind("jeu quitté"))
	talents = TalentsTisseombre.new()
	add_child(talents)
	minute = _minute_partout()
	Commandes.ajouter(COMMANDE_MINUTE, "la forme du Vide d'une minute, à l'essai : un héros prêt et un boss debout", _commande_minute)
	facons.ajouter(SYSTEME, ["tisse ombre", "tisseur d'ombre"], prendre, rendre)
	_eveiller(false)
	if _donnees.get("talents") != null:
		_donnees.talents.change.connect(_sur_l_arbre)
		# Une façon rendue (/heros style normal) : ses points sont toujours là, il se réveille.
		facons.change.connect(func(_id: String) -> void: _sur_l_arbre.call_deferred())
		_sur_l_arbre.call_deferred()


func _exit_tree() -> void:
	Commandes.oublier(COMMANDE_MINUTE)


static func _minute_partout() -> bool:
	return bool(reglages()["forme_d_une_minute"]["partout"])


# Sur la carte d'essai seulement : le style, tous ses sorts, vie et mana pleines, aucune
# recharge, et un boss planté devant, qui ne frappe pas. Jusqu'au style rendu.
func _commande_minute(_mots: PackedStringArray) -> String:
	var panneau := get_tree().get_first_node_in_group("panneau_f1")
	if not actif() or not Catalogue.systeme_actif("actions_essai") or panneau == null:
		return "La forme d'une minute ne s'essaie que sur la carte d'essai."
	var deja: bool = talents.tout_su
	talents.tout_su = true
	var refus: String = get_parent().prendre(SYSTEME)
	if refus != "":
		talents.tout_su = deja
		return refus
	_su_par_le_bouton = not deja
	minute = true
	relire_la_barre()
	var regle: Dictionary = reglages()["forme_d_une_minute"]
	var boss: Node3D = panneau.appeler(str(regle["boss"]))
	boss.set_meta("origine", "forme d'une minute")
	if is_instance_valid(_boss_du_bouton):
		_boss_du_bouton.queue_free()  # rappuyé : un seul à la fois
	_boss_du_bouton = boss
	boss.vitesse = 0.001
	boss.portee_attaque = 0.0
	var conduite: Node = boss.get("_vif")
	if conduite != null:
		conduite._attente_bond = INF
		conduite._attente_esquive = INF
	boss.pv_max = int(regle["boss_vie"])
	boss.personnage.definir_pv_max(int(regle["boss_vie"]))
	boss.personnage.definir_pv(int(regle["boss_vie"]))
	_donnees.personnage.restaurer_tout()
	_combat._recharges.clear()
	_noter("forme d'une minute : prête, %s planté devant, %d points de vie" % [boss.name, int(regle["boss_vie"])])
	return "Forme d'une minute : 1 maudit (relance-la sur lui, elle s'empile), touche 4 pour la forme, et tiens."


## Un point mis dans sa branche suffit, sans /facon : il s'éveille avec les sorts que son arbre
## lui donne, dans la barre de tous (talents.json, « debloque »), sans tenue prêtée. Le
## dernier point repris, il se rendort. /facon tisseombre reste l'outil d'essai.
func _sur_l_arbre() -> void:
	if not actif() or not is_inside_tree():
		return
	var appris: Array = talents.sorts_de_l_arbre()
	if not appris.is_empty() and _combat.facon == null and _donnees.personnage.est_vivant():
		_combat.facon = self
		_par_l_arbre = true
		if _vus.is_empty():
			_poser_les_vus()
		_eveiller(true)
		_noter("éveillé par son arbre : " + ", ".join(appris))
	elif appris.is_empty() and _par_l_arbre and _combat.facon == self:
		rendre()


## Ses sorts selon son arbre (talents_tisseombre.gd) : un point mis ou repris, la barre suit.
func relire_la_barre() -> void:
	if not _donnees.personnage.sorts.est_pretee():  # éveillé par l'arbre : la barre est à lui
		return
	var cases: Array = talents.barre(reglages()["barre"])
	if cases != _donnees.personnage.sorts.obtenir_barre():
		_donnees.personnage.sorts.preter(cases)
		_noter("barre selon l'arbre : " + ", ".join(cases.map(func(c: String) -> String: return c if c != "" else "—")))


## Appelée par FaconsDeJouer ; "" : c'est fait.
func prendre() -> String:
	if not _donnees.personnage.est_vivant():
		return "Trop tard, tu es mort"
	_combat.facon = self
	if _combat.bouclier_leve():  # il n'en a pas : celui qui était levé se baisse
		_combat.interrompre()
	_donnees.personnage.sorts.preter(talents.barre(reglages()["barre"]))
	# Rien de prêté : il joue avec son équipement à lui (equipement.rendre(), plus bas, ne
	# rend que la tenue prêtée par une version d'avant, dans une partie déjà ouverte).
	if _vus.is_empty():
		_poser_les_vus()
	_par_l_arbre = false
	_eveiller(true)
	_noter("style pris")
	return ""


# L'écran (barre du Vide, malédiction sous la cible) et les signes (corps, fumées, fils).
func _poser_les_vus() -> void:
	for chemin: String in [ECRAN, SIGNES]:
		var vu: Node = (load(chemin) as GDScript).new()
		_vus.append(vu)
		add_child(vu)


## Style rendu, mort ou carte quittée : la barre du Vide ne suit pas le héros, et rien ne
## le tue. Peut être appelée deux fois.
func rendre() -> void:
	if _combat.facon != self:
		return
	# Mort, ou une autre partie en train de se lire (le prêt est déjà perdu) : rien à payer.
	if _donnees.personnage.est_vivant() and _donnees.personnage.sorts.est_pretee():
		partir("style rendu")
	else:
		couper_sans_mal("style rendu")
	_combat.facon = null
	_maudits.clear()
	_epuise = 0.0
	_disperse = 0.0
	_passer_a(Etat.HORS)
	for vu: Node in _vus:
		vu.queue_free()
	_vus.clear()
	_donnees.personnage.sorts.rendre()
	_donnees.personnage.equipement.rendre()
	_hud.rendre_la_mana()
	_eveiller(false)
	if _su_par_le_bouton:
		talents.tout_su = false
		_su_par_le_bouton = false
	minute = _minute_partout()
	if is_instance_valid(_boss_du_bouton):  # « Revenir » rend tout : le boss planté s'en va aussi
		_boss_du_bouton.queue_free()
		_noter("forme d'une minute : finie, son boss s'en va")
	_boss_du_bouton = null
	_noter("rendormi : plus aucun point dans sa branche" if _par_l_arbre else "style rendu")
	_par_l_arbre = false


func _eveiller(oui: bool) -> void:
	set_process(oui)
	set_physics_process(oui)


# --- Ce que CombatJoueur demande --------------------------------------------------

func en_forme() -> bool:
	return etat == Etat.FORME or etat == Etat.ABANDON


## La touche de la case [param index] : vrai si elle est pour la forme en cours. Appelée
## avant tout contrôle, donc même étourdi, en plein sort ou bouclier levé.
func toucher(index: int) -> bool:
	if disperse():  # lancer() la refuse, comme tout le reste
		return false
	var barre: Array = _combat._barre()
	if etat == Etat.HORS or index < 0 or index >= barre.size() or barre[index] != FORME:
		return false
	match etat:
		Etat.EPUISE:
			_dire("Épuisé")
		Etat.FORME:
			_case = index
			_touche = "sort_%d" % (index + 1)
			_tenu = 0.0
		Etat.ABANDON:
			if coupe_prete():
				couper()
			else:
				_noter("coupe trop tôt : pas encore prête")
	return true


## Vrai quand un appui coupe le fil.
func coupe_prete() -> bool:
	return etat == Etat.ABANDON and _lachee and _relachee >= float(reglages()["abandon"]["coupe_prete_apres_s"]) \
		and talents.coupe_permise()


## De 0 à 1 : la touche tenue pour s'abandonner.
func part_tenue() -> float:
	return clampf(_tenu / float(reglages()["abandon"]["tenir_s"]), 0.0, 1.0) if _case >= 0 else 0.0


## Pourquoi cette capacité ne part pas ; "" : elle part.
func refus(capacite: Dictionary) -> String:
	if not capacite["id"] in SORTS:
		return ""
	if etat == Etat.EPUISE:
		return "Épuisé"
	if capacite["id"] == FORME:
		var p: Personnage = _donnees.personnage
		if p.obtenir_mana() < p.obtenir_mana_max() * float(reglages()["forme"]["mana_min"]):
			return "Pas assez de mana pour la forme"
	return ""


## Dispersé, il ne fait rien d'autre que marcher. Dans le style complet, il ne lève jamais de
## bouclier ; éveillé par son arbre, il garde le sien, comme tout héros (sans_bouclier()).
func interdit(capacite: Dictionary) -> bool:
	return disperse() and not talents.permise_dispersee(capacite) or capacite.get("effet", "") == "blocage" and sans_bouclier()


## Dispersée, il pare comme une parade réussie : le gros coup doré laisse l'ennemi ouvert
## (CombatJoueur.pare(), coup_annonce.gd). « comme_une_parade » dans les données.
func pare() -> bool:
	return disperse() and bool(reglages()["dispersion"]["comme_une_parade"])


## Sa recharge, comptée depuis le début : la durée, puis celle de la parade (« recharge_de »),
## comme la parade la compte depuis la fin de sa garde.
func recharge_de_dispersion() -> float:
	var regle: Dictionary = reglages()["dispersion"]
	return float(regle["duree_s"]) + float(Catalogue.obtenir_capacite(str(regle["recharge_de"]))["delai_recharge"])


# La parade et Dispersion n'ont qu'une recharge à elles deux (« recharge_partagee ») : on ne
# les enchaîne pas. Les deux cases montrent le même compte.
func _partager_la_recharge(capacite: Dictionary) -> void:
	var regle: Dictionary = reglages()["dispersion"]
	if _combat.facon != self or not bool(regle["recharge_partagee"]):
		return
	var parade := str(regle["recharge_de"])
	if capacite.get("id", "") == DISPERSION:
		_combat.geler(parade, recharge_de_dispersion())
		_noter("dispersion : la parade attend avec elle, %.0f s" % recharge_de_dispersion())
	elif capacite.get("id", "") == parade:
		var fiche: Dictionary = Catalogue.obtenir_capacite(parade)
		_combat.geler(DISPERSION, float(fiche.get("duree_blocage", 0.0)) + float(fiche["delai_recharge"]))
		_noter("parade : Dispersion attend avec elle, %.0f s" % _combat.recharge_restante(DISPERSION))


## Ce qui passe de chaque coup reçu, les dorés comme les autres.
## Pendant la Dispersion, un coup doré n'étourdit pas (CoupDore le demande à disperse()).
func part_recue() -> float:
	return 1.0 - float(reglages()["dispersion"]["reduction"]) if disperse() else 1.0


## Toute perte de vie qui n'est pas imposée (StatsVitales.blesser) : dispersé, plus rien,
## et le journal dit ce qui est absorbé. La mort imposée (le vide, sans appel) passe.
func limiter(perte: int) -> int:
	if not disperse() or float(reglages()["dispersion"]["reduction"]) < 1.0:
		return perte
	_noter("dispersion : coup absorbé (%s)%s" % [_combat.derniere_attaque if _combat.derniere_attaque != "" else "sans nom",
		", %d de vie gardés" % perte if perte > 0 else ""])
	return 0


## Vrai quand rien ne le saisit : ni étourdissement, ni recul (CombatJoueur.insaisissable).
func insaisissable() -> bool:
	return disperse() and float(reglages()["dispersion"]["reduction"]) >= 1.0


## Vrai : ni bouclier ni parade, une salve dorée ne compte que sur le dash (salve_doree.gd).
## Faux quand un point de sa branche l'a éveillé : sa barre est à lui, sa parade aussi.
func sans_bouclier() -> bool:
	return not _par_l_arbre


func disperse() -> bool:
	return _disperse > 0.0


## [param capacite] à l'allure du moment. Elle-même si elle n'est pas de la branche.
func presser(capacite: Dictionary) -> Dictionary:
	if capacite.get("id", "") == DISPERSION:
		return capacite.merged({"delai_recharge": recharge_de_dispersion()}, true)
	if not capacite.get("id", "") in SORTS:
		return capacite
	capacite = talents.presser(capacite)
	if not en_forme():
		return capacite
	var pressee := capacite.duplicate()
	for champ in ["delai_recharge", "delai_impact", "duree_action", "incantation_s"]:
		if capacite.has(champ):
			pressee[champ] = float(capacite[champ]) / allure()
	pressee["allure"] = float(capacite.get("allure", 1.0)) * allure()
	return pressee


## Une incantation coupée avant de partir (combat_joueur.gd) : un choix peut s'en servir.
func incantation_coupee(capacite: Dictionary, cible, pourquoi: String) -> void:
	talents.incantation_coupee(capacite, cible, pourquoi)


## Par combien la forme multiplie les dégâts de ce sort.
func facteur(id: String) -> float:
	return puissance() if id in SORTS or id == "auto_attaque" else 1.0


func puissance() -> float:
	if not en_forme():
		return 1.0
	var forme: Dictionary = reglages()["forme"]
	var t := talents.temps_de_forme(_temps + _pousse)
	var bonus := maxf(float(forme["puissance_entree"]) + float(forme["puissance_par_s"]) * t \
		+ float(forme["puissance_de_plus"]) * t * t, talents.bonus_au_moins())
	return 1.0 + (bonus if etat == Etat.ABANDON else minf(bonus, float(forme["puissance_max"])))


func allure() -> float:
	var forme: Dictionary = reglages()["forme"]
	return minf(1.0 + float(forme["allure_par_s"]) * temps_compte(), float(forme["allure_max"])) if en_forme() else 1.0


## Les secondes de forme qui comptent pour l'allure, le corps et « Le trophée » : dans la forme
## d'avant, celles que donne « La puissance » en sont, comme toujours ; dans celle d'une minute, non.
func temps_compte() -> float:
	return _temps if minute else _temps + _pousse


## Ce que Dernier mot prend, en points de vie : « part_de_vie » de sa vie maximale, fois la part
## de vie qui reste à la cible après le coup. Sans [param reste] : le plus qu'il puisse coûter.
func prix_du_dernier_mot(reste_a_la_cible := 1.0) -> int:
	return roundi(_donnees.personnage.obtenir_pv_max() * float(reglages()["dernier_mot"]["part_de_vie"])
		* clampf(reste_a_la_cible, 0.0, 1.0))


## Fait l'effet de [param capacite] ; faux s'il n'est pas d'ici.
func appliquer(capacite: Dictionary, cible: Node3D) -> bool:
	match capacite.get("effet", ""):
		"forme_du_vide":
			_entrer()
		"dispersion":
			_disperser()
		"malediction":
			if cible != null and cible.est_vivant():
				_maudire(cible, talents.duree_lancee(), true)
				talents.malediction_lancee(cible)
				_rendre(MALEDICTION)
		"deferlante":
			if cible != null and cible.est_vivant():
				_deferler(cible)
		"dernier_mot":
			if cible != null and cible.est_vivant():
				_dire_le_dernier_mot(cible)
		_:
			return false
	return true


# --- La forme -----------------------------------------------------------------------

func _entrer() -> void:
	var p: Personnage = _donnees.personnage
	reste = float(p.obtenir_mana()) / maxi(p.obtenir_mana_max(), 1)
	_temps = 0.0
	_pousse = 0.0
	_abandon_s = 0.0
	_figee_s = 0.0
	_gel = 0.0
	_faits = 0
	_case = -1
	_mana_ecrite = p.obtenir_mana()
	_mana_max = p.obtenir_mana_max()
	_noter("forme du Vide : entrée avec %d %% de la barre" % roundi(reste * 100.0))
	_passer_a(Etat.FORME)
	talents.entree()


func _disperser() -> void:
	_disperse = float(reglages()["dispersion"]["duree_s"])
	talents.dispersion_commence()
	_noter("dispersion : %.0f s, %d %% de dégâts en moins%s" % [_disperse,
		roundi(float(reglages()["dispersion"]["reduction"]) * 100.0),
		", barre du Vide mise en pause à %.1f %%, puissance ×%.2f" % [reste * 100.0, puissance()] if en_forme() else ""])
	dispersion.emit(true)


func _passer_a(nouvel: Etat) -> void:
	etat = nouvel
	etat_change.emit(etat)


func _physics_process(delta: float) -> void:
	if _disperse > 0.0:
		_disperse = maxf(_disperse - delta, 0.0)
		if _disperse == 0.0:
			_noter("dispersion finie" + (", la barre du Vide reprend à %.1f %%, puissance ×%.2f" % [
				reste * 100.0, puissance()] if en_forme() else ""))
			dispersion.emit(false)
			talents.dispersion_finie()
	_mordre(delta)
	_montrer_la_vie_rendue(delta)
	if etat == Etat.EPUISE:
		_epuise -= delta
		if _epuise <= 0.0:
			_noter("plus épuisé")
			_passer_a(Etat.HORS)
	if etat == Etat.ABANDON:
		_surveiller_la_cible()
	if en_forme():
		_suivre_la_touche(delta)
	if en_forme():
		_vider(delta)


func _vider(delta: float) -> void:
	_compter_ce_qui_est_paye()
	# Godot rattrape une image longue par plusieurs pas : elle ne compte que pour ce temps.
	if _image != Engine.get_process_frames():
		_image = Engine.get_process_frames()
		_dans_l_image = 0.0
	_dans_l_image += delta
	if _dans_l_image > float(reglages()["figee"]["image_longue_s"]) + 0.001:
		return
	figee = _est_figee(delta)
	if figee or not en_forme():
		return
	var avant := reste
	var forme: Dictionary = reglages()["forme"]
	reste = maxf(reste - fonte() * delta, 0.0)
	_temps += delta
	if etat == Etat.ABANDON:
		_abandon_s += delta
		for part: float in reglages()["abandon"]["alertes"]:
			if avant > part and reste <= part:
				_noter("abandon : alerte à %d %%" % roundi(part * 100.0))
				_son("tisseombre_alerte")
				alerte.emit(part)
	_prochaine_ecriture -= delta
	if _prochaine_ecriture <= 0.0:
		_ecrire_la_mana()


# Une fois par image affichée, avec sa vraie durée : le seul endroit où la barre vide a une
# suite. Après un arrêt d'image, le joueur a le temps de voir et de couper.
func _process(delta: float) -> void:
	if not en_forme():
		return
	var regle: Dictionary = reglages()["figee"]
	if delta > float(regle["image_longue_s"]) + 0.001:
		_gel = float(regle["apres_image_longue_s"])
		reste = maxf(reste, SURSIS)
		if get_node("/root/Debug").une_par_seconde("tisseombre_image_longue"):
			_noter("image longue (%d ms) : barre figée à %.1f %%" % [roundi(delta * 1000.0), reste * 100.0])
	elif reste <= 0.0:
		if etat == Etat.ABANDON:
			_mourir()
		else:
			_finir("barre vide")


func _est_figee(delta: float) -> bool:
	if _gel > 0.0:
		_gel -= delta
		return true
	var p: Personnage = _donnees.personnage
	# Pas la longue-vue en main : le jeu continue, le Vide aussi. Quand elle vise, tout est en
	# pause, ce nœud compris.
	if p.invulnerable or p.repit or _combat.stats.invincible or _combat._en_mort() or disperse():
		return true
	if not intouchable(_marquee if etat == Etat.ABANDON else _combat._cible_du_clic()):
		return false
	var au_plus := float(reglages()["figee"]["au_plus_s"])
	if _figee_s >= au_plus:
		if etat == Etat.ABANDON:
			_gagner("cible intouchable depuis %d s" % roundi(au_plus))
		return false
	if _figee_s == 0.0:
		_noter("barre figée : cible intouchable")
	_figee_s += delta
	return true


## Vrai si aucun coup ne peut atteindre [param cible] en ce moment.
static func intouchable(cible) -> bool:
	if not is_instance_valid(cible) or not cible.est_vivant():
		return false
	return Coulisses.y_est(cible) or cible.get("touchable") == false \
		or cible.has_method("hors_d_atteinte") and cible.hors_d_atteinte() \
		or cible.has_method("pourquoi_intouchable") and cible.pourquoi_intouchable() != ""


# Une esquive ou une parade se paie aussi pendant la forme : la barre en perd autant. Ce qui
# remonte (repos, potion) ne compte pas : seuls ses sorts la remplissent.
func _compter_ce_qui_est_paye() -> void:
	var p: Personnage = _donnees.personnage
	var mana := p.obtenir_mana()
	if p.obtenir_mana_max() == _mana_max and mana < _mana_ecrite:
		reste = maxf(reste - float(_mana_ecrite - mana) / maxi(_mana_max, 1), 0.0)
	_mana_ecrite = mana
	_mana_max = p.obtenir_mana_max()


func _ecrire_la_mana() -> void:
	_prochaine_ecriture = ENTRE_DEUX_ECRITURES
	var p: Personnage = _donnees.personnage
	p.definir_mana(roundi(reste * p.obtenir_mana_max()))
	_mana_ecrite = p.obtenir_mana()
	_mana_max = p.obtenir_mana_max()


## Ce que la barre du Vide perd par seconde en ce moment (« vide_par_s », plus « vide_de_plus »
## par seconde passée dedans, « La puissance » comprise ; les talents la multiplient).
func fonte() -> float:
	var forme: Dictionary = reglages()["forme_d_une_minute" if minute else "forme"]
	return (float(forme["vide_par_s"]) + float(forme["vide_de_plus"]) * talents.temps_de_forme(_temps + _pousse)) \
		* talents.vide_fois()


## [param quoi] remonte la barre : dans la forme, sa part de « remonte » ; hors de la forme,
## sa part de « rend », en mana. [param fois] : ce qu'un talent y ajoute.
func _rendre(quoi: String, fois := 1.0) -> void:
	# Figée par une cible intouchable ou une scène, rien ne la remplit : ce serait un abri. Après
	# un arrêt d'image, si : un trait déjà parti n'est pas perdu.
	if figee and _gel <= 0.0:
		return
	if en_forme():
		var part := float(reglages()["remonte" if minute else "rend"].get(quoi, 0.0)) * fois \
			* (float(reglages()["abandon"]["rend_fois"]) if etat == Etat.ABANDON else 1.0)
		if part > 0.0:
			reste = minf(reste + part, 1.0)
			remontee.emit(quoi, part)
	elif etat == Etat.HORS:
		var p: Personnage = _donnees.personnage
		p.modifier_mana(roundi(float(reglages()["rend"].get(quoi, 0.0)) * fois * p.obtenir_mana_max()))


func _sur_coup_donne(_cible: Node3D, sort: String, _voulu: int, pris: int, evite: String, _critique: bool) -> void:
	if _combat.facon != self:
		return
	if en_forme():
		_faits += pris
	if sort == MALEDICTION and pris > 0:
		_nourrir(_cible, pris)
	if sort == TRAIT and (pris > 0 or evite == CoupDonne.MANNEQUIN) and talents.trait_touche(_cible):
		_rendre(TRAIT)


# Ce que la malédiction a vraiment ôté lui revient en vie (« vie_rendue »), sans passer son
# maximum : un ennemi presque mort ne rend que ce qui lui restait, un intouchable rien.
func _nourrir(cible: Node3D, pris: int) -> void:
	var p: Personnage = _donnees.personnage
	if not p.est_vivant():
		return
	var avant := p.obtenir_pv()
	p.modifier_pv(roundi(pris * float(reglages()["malediction"]["vie_rendue"])))
	_nourri += p.obtenir_pv() - avant
	_nourri_par[cible.get_instance_id()] = true


# Regroupé : un seul chiffre vert au-dessus du héros, une seule ligne au journal.
func _montrer_la_vie_rendue(delta: float) -> void:
	if _nourri_par.is_empty():
		return
	_nourri_depuis += delta
	if _nourri_depuis < float(reglages()["malediction"]["vie_regroupee_s"]):
		return
	if _nourri > 0:
		var scene := get_tree().current_scene
		var chiffres: Node = scene.get_node_or_null("ChiffresDegats") if scene != null else null
		if chiffres != null:
			chiffres.soin(_joueur, _nourri)
		_noter("la malédiction le nourrit : +%d de vie en %.1f s, %d ennemi%s rongé%s (%d/%d)" % [_nourri,
			_nourri_depuis, _nourri_par.size(), "s" if _nourri_par.size() > 1 else "", "s" if _nourri_par.size() > 1 else "",
			_donnees.personnage.obtenir_pv(), _donnees.personnage.obtenir_pv_max()])
	_nourri = 0
	_nourri_depuis = 0.0
	_nourri_par.clear()


# Un de ses sorts, sous les yeux d'un habitant qui a quelque chose à en dire : une fois par
# héros, écrit dans sa mémoire du monde (memoire_du_monde.gd), qui se perd avec lui.
func _sur_sort_lance(capacite: Dictionary) -> void:
	if _combat.facon != self or capacite.get("facon", "") != SYSTEME:
		return
	for pnj: Node in get_tree().get_nodes_in_group("pnj_amicaux"):
		var reaction: Dictionary = pnj.donnees.get("reactions", {}).get(SYSTEME, {})
		if reaction.is_empty() or _joueur.global_position.distance_to(pnj.global_position) > float(reaction["rayon_m"]):
			continue
		var fait := A_VU % pnj.id_pnj
		if _donnees.histoire.sait(fait):
			continue
		_donnees.histoire.noter(fait)
		_reagir(pnj, reaction)


## Il recule d'un pas, loin du héros, se tourne vers lui et le dit.
func _reagir(pnj: Node3D, reaction: Dictionary) -> void:
	var loin := (pnj.global_position - _joueur.global_position) * Vector3(1, 0, 1)
	var pas := loin.normalized() * float(reaction["recul_m"]) if loin.length() > 0.01 else Vector3.ZERO
	pnj.create_tween().tween_property(pnj, "global_position", pnj.global_position + pas, RECUL_S)
	pnj.tourner_vers(_joueur.global_position)
	var nom: String = pnj.donnees["nom"]
	_joueur.get_node("Ciblage").message("%s : « %s »" % [nom, reaction["phrase"]], float(reaction["duree_s"]))
	_noter("%s, à %.1f m, recule d'un pas et dit : « %s » (mémoire du monde : %s)" % [nom,
		_joueur.global_position.distance_to(pnj.global_position), reaction["phrase"], A_VU % pnj.id_pnj])


# --- L'Abandon ------------------------------------------------------------------------

func _suivre_la_touche(delta: float) -> void:
	var tenue := InputMap.has_action(_touche) and Input.is_action_pressed(_touche)
	if etat == Etat.ABANDON:
		if _lachee:
			_relachee += delta
		elif not tenue:
			_lachee = true
	elif _case >= 0:
		if not tenue:
			_case = -1
			talents.respirer()
			return
		_tenu += delta
		if _tenu >= float(reglages()["abandon"]["tenir_s"]):
			if talents.sait("abandon"):
				_abandonner()
			else:
				_case = -1
				_dire("L'Abandon s'apprend dans l'arbre")


func _abandonner() -> void:
	_case = -1
	var cible: Node3D = _combat._cible_du_clic()
	if cible == null or not cible.est_vivant():
		_dire("Choisis d'abord la cible à marquer")
		return
	if not explique:
		explique = true
		var garde := ConfigFile.new()
		garde.set_value("tisseombre", "explique", true)
		garde.save(DEJA_VU)
		_noter("abandon : expliqué, pas encore lancé")
		a_expliquer.emit()
		return
	_marquee = cible
	_lachee = false
	_relachee = 0.0
	_figee_s = 0.0
	_noter("abandon : commencé avec %d %% de la barre, cible %s" % [
		roundi(reste * 100.0), get_node("/root/Debug").id_de(cible)])
	_son("tisseombre_abandon")
	_passer_a(Etat.ABANDON)


func _surveiller_la_cible() -> void:
	if not is_instance_valid(_marquee) or _marquee.is_queued_for_deletion():
		_gagner("cible retirée")
	elif not _marquee.est_vivant() and not talents.festin(_marquee):
		_gagner("cible morte")


## Coupe le fil : la vie descend à la part de barre qui reste. Elle ne remonte jamais.
func couper() -> void:
	if etat != Etat.ABANDON:
		return
	var p: Personnage = _donnees.personnage
	var vie := clampi(roundi(p.obtenir_pv_max() * reste), 1, maxi(p.obtenir_pv(), 1))
	_son("tisseombre_coupe")
	_noter("abandon : fil coupé à %.1f %%, vie de %d à %d" % [reste * 100.0, p.obtenir_pv(), vie])
	var coupe_a := reste
	talents.avant_la_coupure(coupe_a)
	p.definir_pv(vie)
	_finir("fil coupé")
	talents.apres_la_coupure(coupe_a)


func _gagner(pourquoi: String) -> void:
	var regle: Dictionary = reglages()["abandon"]
	var p: Personnage = _donnees.personnage
	var vie := maxi(roundi(p.obtenir_pv_max() * float(regle["gagner_vie"])), 1)
	if _abandon_s < float(regle["gagner_apres_s"]):
		vie = mini(vie, p.obtenir_pv())
	_son("tisseombre_gagne")
	_noter("abandon : gagné (%s) après %.1f s, vie de %d à %d" % [pourquoi, _abandon_s, p.obtenir_pv(), vie])
	if vie > p.obtenir_pv():
		get_node("/root/Debug").annoncer_soin(p, "abandon gagné")
	p.definir_pv(vie)
	talents.apres_la_victoire()
	_finir(pourquoi)


func _mourir() -> void:
	_noter("abandon : barre vide après %.1f s, puissance ×%.2f, %d dégâts" % [_abandon_s, puissance(), _faits])
	_payer(_donnees.personnage.obtenir_pv(), "L'Abandon")
	# /immortel, ou un essai sans risque : il vit encore.
	if _donnees.personnage.est_vivant() and en_forme():
		_finir("barre vide, protégé de la mort")


## Changement de monde, carte quittée, style rendu : L'Abandon se coupe, au prix ordinaire.
## Partir ne tue jamais, et ne fait rien éviter.
func partir(pourquoi: String) -> void:
	if etat == Etat.ABANDON:
		_noter("il part : " + pourquoi)
		couper()
	else:
		couper_sans_mal(pourquoi)


## Fin d'un essai, retour en lieu sûr : tout s'arrête, sans rien coûter.
func couper_sans_mal(pourquoi: String) -> void:
	if en_forme():
		_finir(pourquoi)


func _finir(pourquoi: String) -> void:
	_noter("forme finie (%s) : %.1f s, dont %.1f d'abandon, puissance ×%.2f, %d dégâts" % [
		pourquoi, _temps, _abandon_s, puissance(), _faits])
	_ranger()
	_epuise = float(reglages()["forme"]["epuise_s"])
	var p: Personnage = _donnees.personnage
	p.definir_mana(roundi(p.obtenir_mana_max() * float(reglages()["forme"]["mana_apres"])))
	_son("tisseombre_epuise")
	_passer_a(Etat.EPUISE)


func _ranger() -> void:
	_marquee = null
	_case = -1
	figee = false
	reste = 0.0


## La mort : plus rien ne reste en cours.
func tout_arreter() -> void:
	_maudits.clear()
	talents.tout_arreter()
	if disperse():
		_disperse = 0.0
		dispersion.emit(false)
	_ranger()
	_epuise = 0.0
	if etat != Etat.HORS:
		_noter("mort : tout s'arrête")
		_passer_a(Etat.HORS)


# La vie qu'il donne lui-même : ni armure, ni bouclier, ni bulle n'y changent rien.
# /immortel, lui, l'arrête à 1. La mort qui suit est la mort ordinaire.
func _payer(pv: int, cause: String) -> void:
	var p: Personnage = _donnees.personnage
	var bulle := p.protege
	p.protege = false
	_combat.derniere_attaque = cause
	get_node("/root/Debug").annoncer_attaque("tisseombre", cause)
	_combat.stats.blesser(pv, true)
	if p.est_vivant():
		p.protege = bulle


# --- Les sorts --------------------------------------------------------------------------

## [param premier] : faux quand un talent le relance (Chaîne) ; le prix d'un même lancer, relances
## comprises, ne passe jamais prix_du_dernier_mot().
func _dire_le_dernier_mot(cible: Node3D, premier := true) -> void:
	if premier:
		_mot_paye = 0
	var coup: int = talents.coup_du_dernier_mot(cible, _combat._degats("degats"))
	get_node("/root/Debug").annoncer_coup(DERNIER_MOT)
	var donnes := CoupDonne.porter(cible, coup)
	frappe_du_dernier_mot.emit(cible)
	_combat.coup_porte.emit(cible, donnes)
	Projectile.journaliser(get_tree(), DERNIER_MOT, cible,
		[[cible, donnes, _joueur.global_position.distance_to(cible.global_position)]])
	if not cible.est_vivant():
		_noter("dernier mot : achevé, rien à payer")
		_rendre(DERNIER_MOT)
		talents.apres_le_dernier_mot(cible, true)
		return
	var fiche: Personnage = cible.get("personnage")
	var reste_a_la_cible := float(fiche.obtenir_pv()) / maxi(fiche.obtenir_pv_max(), 1) if fiche != null else 1.0
	var prix := mini(prix_du_dernier_mot(reste_a_la_cible), prix_du_dernier_mot() - _mot_paye)
	_mot_paye += prix
	_noter("dernier mot : il survit à %d %% de sa vie, %d de vie payés sur %d (au plus %d)" % [roundi(reste_a_la_cible * 100.0),
		prix, _donnees.personnage.obtenir_pv(), prix_du_dernier_mot()])
	talents.apres_le_dernier_mot(cible, false)
	_payer(prix, "Dernier mot")


## La même malédiction, d'un coup, sur tous les ennemis autour de [param cible].
func _deferler(cible: Node3D) -> void:
	var rayon := float(reglages()["deferlante"]["rayon_m"])
	var ou := cible.global_position
	var pris: Array = talents._ennemis_vivants().filter(func(e: Node3D) -> bool:
		return e.global_position.distance_to(ou) <= rayon)
	pris.sort_custom(func(a: Node3D, b: Node3D) -> bool: return a.global_position.distance_to(ou) > b.global_position.distance_to(ou))
	for e: Node3D in pris:  # la cible en dernier : plus de « maximum », c'est un loin qui cède
		_maudire(e, -1.0, true)
	deferle.emit(ou, rayon)
	_rendre(MALEDICTION)
	_noter("déferlante : %d ennemi%s maudit%s d'un coup à moins de %.0f m de %s" % [pris.size(), "s" if pris.size() > 1 else "",
		"s" if pris.size() > 1 else "", rayon, talents._id(cible)])


## [param duree] : celle des données si négative, pour une charge. [param empiler] : un sort
## lancé par le joueur ; sur une cible déjà maudite, une charge de plus (« empile »), et son
## temps repart, plus long. Sinon, elle garde ses charges et le plus long des deux temps.
func _maudire(cible: Node3D, duree := -1.0, empiler := false) -> void:
	var regle: Dictionary = reglages()["malediction"]
	if duree < 0.0:
		duree = float(regle["duree_s"])
	for m: Dictionary in _maudits:
		if is_instance_valid(m["cible"]) and m["cible"] == cible:
			if empiler and minute:
				m["charges"] = mini(int(m["charges"]) + 1, regle["empile"]["durees_s"].size())
				m["reste"] = duree * _part_de_duree(int(m["charges"]))
				empile.emit(cible, int(m["charges"]))
				_noter("malédiction relancée sur %s : %d charges, %.1f s, morsures ×%.1f" % [talents._id(cible),
					m["charges"], m["reste"], float(regle["empile"]["degats_fois"][int(m["charges"]) - 1])])
			else:
				m["reste"] = maxf(float(m["reste"]), duree * _part_de_duree(int(m["charges"])))
			return
	if _maudits.size() >= int(regle["maximum"]):
		_maudits.pop_front()
	_maudits.append({"cible": cible, "ou": cible.global_position, "charges": 1,
		"reste": duree, "morsure": float(regle["toutes_les_s"])})
	maudit.emit(cible)


# Une malédiction de [param charges] charges dure tant de fois celle d'une seule.
func _part_de_duree(charges: int) -> float:
	var durees: Array = reglages()["malediction"]["empile"]["durees_s"]
	return float(durees[charges - 1]) / float(durees[0])


## Les charges de malédiction sur [param cible] (1 à 3) ; 0 : pas maudite.
func charges_de_malediction(cible: Node3D) -> int:
	for m: Dictionary in _maudits:
		if is_instance_valid(m["cible"]) and m["cible"] == cible:
			return int(m["charges"])
	return 0


## Une morsure de [param m] : la force du sort sans la puissance de la forme, fois ses charges
## (sur la valeur de base), fois ce que la forme ajoute pour elle seule (en_forme_par_s).
func force_de_morsure(m: Dictionary) -> int:
	if not minute:
		return force(MALEDICTION)
	var regle: Dictionary = reglages()["malediction"]
	var fiche: Dictionary = _donnees.capacite(MALEDICTION)
	var base: float = _donnees.degats_du_sort(int(fiche["degats"]), fiche, _combat.bonus_degats)
	return roundi(base * float(regle["empile"]["degats_fois"][int(m["charges"]) - 1]) * _morsures_en_forme())


## Dans la forme : chaque seconde, ses morsures « en_forme_par_s » plus vite et plus fortes,
## additionnées, sans plafond. Hors de la forme : 1.
func _morsures_en_forme() -> float:
	return 1.0 + float(reglages()["malediction"]["en_forme_par_s"]) * _temps if en_forme() and minute else 1.0


## Vrai si [param cible] est rongée en ce moment.
func est_maudit(cible: Node3D) -> bool:
	return reste_de_malediction(cible) > 0.0


## Les secondes de malédiction qui restent sur [param cible] ; 0 : aucune.
func reste_de_malediction(cible: Node3D) -> float:
	for m: Dictionary in _maudits:
		if is_instance_valid(m["cible"]) and m["cible"] == cible:
			return maxf(m["reste"], 0.001)
	return 0.0


func _mordre(delta: float) -> void:
	if _maudits.is_empty() or not _combat.est_vivant():
		return
	var regle: Dictionary = reglages()["malediction"]
	var rang := 0
	for m: Dictionary in _maudits.duplicate():
		if not is_instance_valid(m["cible"]) or not m["cible"].est_vivant():
			_maudits.erase(m)
			if talents.maudit_tombe(m["ou"]):
				_propager(m["ou"])
			continue
		# Sortie de la carte sans mourir : un essai arrêté remplace son dragon par un neuf
		# (evenement_manche.gd). Elle n'a plus de place dans le monde, et rien à transmettre.
		if not m["cible"].is_inside_tree():
			_maudits.erase(m)
			_noter("malédiction : la cible a quitté la carte")
			continue
		rang += 1
		m["ou"] = m["cible"].global_position
		m["reste"] -= delta
		# Forme d'une minute : pas allure(), ce serait compter la forme deux fois.
		m["morsure"] -= delta * (_morsures_en_forme() if minute else allure())
		if m["morsure"] <= 0.0:
			m["morsure"] += talents.entre_deux_morsures(m)
			get_node("/root/Debug").annoncer_coup(MALEDICTION)
			CoupDonne.porter(m["cible"], force_de_morsure(m))
			talents.morsure()
			if rang <= int(reglages()["rend"]["morsures_comptees"]):
				_rendre("morsure", talents.fois_de_morsure_rendue())
		if m["reste"] <= 0.0:
			_maudits.erase(m)
			talents.malediction_finie(m["cible"], m["ou"])


func _propager(ou: Vector3) -> void:
	var regle: Dictionary = reglages()["malediction"]
	var proches := get_tree().get_nodes_in_group("ennemis").filter(func(e: Node3D) -> bool:
		return e.est_vivant() and not intouchable(e) and not est_maudit(e) \
			and not (e.has_method("est_neutre") and e.est_neutre()) \
			and e.global_position.distance_to(ou) <= float(regle["rayon_m"]))
	proches.sort_custom(func(a: Node3D, b: Node3D) -> bool:
		return a.global_position.distance_squared_to(ou) < b.global_position.distance_squared_to(ou))
	proches = proches.slice(0, int(regle["voisins"]))
	for e: Node3D in proches:
		_maudire(e)
	if not proches.is_empty():
		_noter("malédiction : passe à %d voisin%s" % [proches.size(), "s" if proches.size() > 1 else ""])


## Ce que retire un coup de ce sort en ce moment, avant le critique.
func force(id: String) -> int:
	var fiche: Dictionary = _donnees.capacite(id)
	return roundi(_donnees.degats_du_sort(int(fiche["degats"]), fiche, _combat.bonus_degats) * facteur(id))


# --- Outils ------------------------------------------------------------------------------

func _dire(texte: String) -> void:
	_joueur.get_node("Ciblage").message(texte)
	_noter("refusé : " + texte.to_lower())


# La carte quittée rend le style une fois ses nœuds sortis de l'arbre : plus de journal ici,
# facons_de_jouer.gd y écrit la fin.
func _noter(texte: String) -> void:
	if is_inside_tree():
		get_node("/root/Debug").noter("tisseombre", texte)


# Les emplacements sont vides pour l'instant (« _sons » dans les données).
func _son(nom: String) -> void:
	var sons := get_node_or_null("/root/Sons") if is_inside_tree() else null
	if sons != null and sons.evenements.has(nom):
		sons.jouer(nom)

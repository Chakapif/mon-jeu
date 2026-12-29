extends Node
## =============================================================================
## debug_deplacements.gd — Où vont les ennemis, où ils se coincent
## =============================================================================
## Module de debug.gd (--debug). Regarde les ennemis quatre fois par seconde,
## jamais à chaque image, sans rien changer à ce qu'ils font.
##
## 1. BLOCAGES, dans le fichier de partie, une paire de lignes par blocage :
##   [ennemi] coincé : <ID> en (x, y, z), voulait aller en (x, y, z), joueur en (x, y, z), contre <quoi>
##   [ennemi] dégagé : <ID> en (x, y, z), après 3.2 s, <comment>
## Coincé : il veut avancer (ennemi.gd, "vitesse_voulue") et n'a pas quitté 1 m
## en 1 s, ou 3 m en 3 s (il court le long d'un mur, dans un sens puis l'autre).
## Dégagé : à plus de 4 m de là. <comment> : tout seul, déblocage (le détour
## d'ennemi.gd ou celui de boss.gd), déplacé d'un coup (ramené par une vague),
## arrêté exprès (état), mort, disparu.
##
## 2. TRAJETS, dans deplacements_<date>.csv à côté de lui, un relevé toutes les
## "releve_deplacements_s" secondes (data/reglages.json, 0 = éteint) :
##   temps,id,x,y,z,but_x,but_y,but_z,etat,veut_avancer
## "temps" en secondes, la même horloge que le fichier de partie. Une ligne par
## ennemi qui a bougé, changé d'état ou qui veut avancer ; et une du "joueur".
##
## Lecture : outils/lire_partie.py

const Coulisses := preload("res://scripts/coulisses.gd")

const PAS := 0.25            # secondes entre deux regards
## [secondes, mètres] : resté tout ce temps dans ce rayon, il est coincé.
const COINCE := [[1.0, 1.0], [3.0, 3.0]]
const RAYON_DEGAGE := 4.0    # mètres
const VITESSE_MIN := 0.5     # m/s
const SAUT := 6.0            # mètres en un regard : on l'a déplacé
const BOUGE := 0.3           # mètres depuis la dernière ligne du CSV
const ECRITURE_TOUS_LES := 5.0
const ENTETE := "temps,id,x,y,z,but_x,but_y,but_z,etat,veut_avancer"


class Suivi:
	var id: String
	var ici: Vector3
	var passages: Array = []  # [position, ce qu'il touchait], le plus récent d'abord
	var coince := false
	var ancre: Vector3        # là où il s'est coincé
	var depuis := 0.0         # secondes
	var se_debloque := false  # au regard précédent
	var ici_note := Vector3.INF
	var etat_note := ""


var fichiers_gardes := 5             ## 0 : n'en efface aucun
var taille_max := 20 * 1024 * 1024   ## octets ; au-delà, le relevé s'arrête
var chemin := ""              ## le CSV, "" tant que rien n'est écrit
var _suivis := {}             # identifiant d'instance -> Suivi
var _tampon := PackedStringArray()
var _fichier: FileAccess
var _octets := 0
var _avant_releve := 0.0
var _avant_ecriture := ECRITURE_TOUS_LES
var _plein := false

@onready var _debug: Node = get_node("/root/Debug")


func _ready() -> void:
	var minuterie := Timer.new()
	minuterie.process_callback = Timer.TIMER_PROCESS_PHYSICS
	minuterie.wait_time = PAS
	minuterie.autostart = true
	minuterie.timeout.connect(regarder)
	add_child(minuterie)


func _exit_tree() -> void:
	_ecrire()
	_fichier = null


func regarder() -> void:
	var joueur := get_tree().get_first_node_in_group("joueur") as Node3D
	var tous_les := Catalogue.reglage("releve_deplacements_s")
	_avant_releve -= PAS
	var releve := tous_les > 0.0 and not _plein and _avant_releve <= 0.0
	if releve:
		_avant_releve = tous_les
	var vus := {}
	var lignes: Array[String] = []
	for ennemi: Node3D in get_tree().get_nodes_in_group("ennemis"):
		if not ennemi.est_vivant() or Coulisses.y_est(ennemi):
			continue
		var cle := ennemi.get_instance_id()
		vus[cle] = true
		if not _suivis.has(cle):
			var neuf := Suivi.new()
			neuf.id = _debug.id_de(ennemi)
			neuf.ici = ennemi.global_position
			_suivis[cle] = neuf
		var suivi: Suivi = _suivis[cle]
		var veut := _veut_avancer(ennemi)
		var etat := _etat(ennemi)
		_chercher_blocage(ennemi, suivi, veut, etat, joueur)
		if releve:
			_relever(ennemi, suivi, veut, etat, lignes, joueur)
	for cle in _suivis.keys():
		if not vus.has(cle):
			if _suivis[cle].coince:
				var corps := instance_from_id(cle)
				_finir(_suivis[cle], "disparu" if corps == null or corps.est_vivant() else "mort")
			_suivis.erase(cle)
	if not lignes.is_empty():
		if joueur != null:
			lignes.append("%s,joueur,%s,,,,," % [_temps(), _nombres(joueur.global_position)])
		_tampon.append_array(lignes)
	_avant_ecriture -= PAS
	if _avant_ecriture <= 0.0:
		_avant_ecriture = ECRITURE_TOUS_LES
		_ecrire()


# --- Blocages ------------------------------------------------------------------

func _veut_avancer(ennemi: Node) -> bool:
	var voulue = ennemi.get("vitesse_voulue")
	return voulue is Vector3 and ennemi.can_process() and Vector2(voulue.x, voulue.z).length() > VITESSE_MIN


func _chercher_blocage(ennemi: Node3D, suivi: Suivi, veut: bool, etat: String, joueur: Node3D) -> void:
	var ici := ennemi.global_position
	var pas := ici.distance_to(suivi.ici)
	suivi.ici = ici
	var se_debloque := _se_debloque(ennemi)
	if pas > SAUT or suivi.coince and _a_plat(ici, suivi.ancre) > RAYON_DEGAGE:
		if suivi.coince:
			_finir(suivi, "déplacé d'un coup" if pas > SAUT
				else "déblocage" if se_debloque or suivi.se_debloque else "tout seul")
		_oublier(suivi)
	elif suivi.coince and (veut or _interrompu(etat, se_debloque)):
		suivi.depuis += PAS
	elif suivi.coince:
		_finir(suivi, "arrêté exprès (%s)" % etat)
		_oublier(suivi)
	elif veut:
		suivi.passages.push_front([ici, _contacts(ennemi) if pas < 1.0 else {}])
		_juger(ennemi, suivi, etat, joueur)
	elif not _interrompu(etat, se_debloque):
		_oublier(suivi)
	suivi.se_debloque = se_debloque


# Arrêté malgré lui, ou pour un instant : un boss ne marche qu'entre deux attaques.
func _interrompu(etat: String, se_debloque: bool) -> bool:
	return se_debloque or etat == "touche" or etat.begins_with("attaque:")


func _juger(ennemi: Node3D, suivi: Suivi, etat: String, joueur: Node3D) -> void:
	for regle: Array in COINCE:
		var nombre := roundi(regle[0] / PAS) + 1
		if suivi.passages.size() < nombre:
			return
		var derniers := suivi.passages.slice(0, nombre)
		if not derniers.all(func(p: Array) -> bool: return _a_plat(p[0], suivi.ici) <= regle[1]):
			continue
		var contre := {}
		for passage: Array in derniers:
			contre.merge(passage[1])
		suivi.coince = true
		suivi.ancre = suivi.ici
		suivi.depuis = regle[0]
		var quoi := " + ".join(contre.keys()) if not contre.is_empty() else "rien"
		_debug.noter("ennemi", "coincé : %s en %s, voulait aller en %s, joueur en %s, contre %s" % [
			suivi.id, _debug.lieu(suivi.ici), _debug.lieu(_but(ennemi, etat, joueur)),
			_debug.lieu(joueur.global_position) if joueur != null else "?", quoi])
		_debug.raconter(suivi.id, "coincé", {"contre": quoi})
		return
	suivi.passages.resize(mini(suivi.passages.size(), roundi(COINCE[-1][0] / PAS)))


func _a_plat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _oublier(suivi: Suivi) -> void:
	suivi.passages.clear()
	suivi.coince = false


func _finir(suivi: Suivi, comment: String) -> void:
	_debug.noter("ennemi", "dégagé : %s en %s, après %.1f s, %s" % [
		suivi.id, _debug.lieu(suivi.ici), suivi.depuis, comment])
	_debug.raconter(suivi.id, "dégagé", {"apres_s": suivi.depuis, "comment": comment})


# Le détour d'ennemi.gd, ou boss.gd qui passe à travers ce qui le retient.
func _se_debloque(ennemi: Node) -> bool:
	return "_detour_restant" in ennemi and ennemi._detour_restant > 0.0 \
		or "_sans_choc" in ennemi and ennemi._sans_choc > 0.0


# Ce qu'il touche, sol excepté : {nom: true}.
func _contacts(ennemi: Node3D) -> Dictionary:
	var noms := {}
	if ennemi is CharacterBody3D:
		for i in ennemi.get_slide_collision_count():
			var choc: KinematicCollision3D = ennemi.get_slide_collision(i)
			for c in choc.get_collision_count():
				if absf(choc.get_normal(c).y) <= 0.7:
					noms[_nom(choc.get_collider(c))] = true
	return noms


# Un corps sans nom à lui porte celui de l'objet qui le contient.
func _nom(corps: Object) -> String:
	var noeud := corps as Node
	if noeud == null:
		return "?"
	if noeud.is_in_group("ennemis"):
		return _debug.id_de(noeud)
	if noeud.is_in_group("joueur"):
		return "joueur"
	while noeud.get_parent() != null and noeud.get_parent() != get_tree().current_scene \
			and (str(noeud.name).begins_with("@") or str(noeud.name).begins_with(noeud.get_class())):
		noeud = noeud.get_parent()
	return str(noeud.name)


# --- Trajets -------------------------------------------------------------------

func _relever(ennemi: Node3D, suivi: Suivi, veut: bool, etat: String, lignes: Array[String], joueur: Node3D) -> void:
	if not veut and etat == suivi.etat_note and suivi.ici.distance_to(suivi.ici_note) <= BOUGE:
		return
	suivi.ici_note = suivi.ici
	suivi.etat_note = etat
	lignes.append("%s,%s,%s,%s,%s,%d" % [_temps(), suivi.id, _nombres(suivi.ici),
		_nombres(_but(ennemi, etat, joueur)) if veut else ",,", etat, int(veut)])


# Le prochain point de son chemin, sinon là où il va.
func _but(ennemi: Node3D, etat: String, joueur: Node3D) -> Vector3:
	if "_route" in ennemi:  # boss.gd
		if etat != "repos" and ennemi._rang < ennemi._route.size():
			return ennemi._route[ennemi._rang]
	elif etat in ["poursuite", "retour"] and "_chemin" in ennemi and ennemi._point < ennemi._chemin.size():
		return ennemi._chemin[ennemi._point]
	if etat == "retour":
		return ennemi.poste
	if etat == "repos" and "circuit" in ennemi and ennemi._indice < ennemi.circuit.size():
		return ennemi.circuit[ennemi._indice]  # le boss fait son tour
	return joueur.global_position if joueur != null else ennemi.global_position


# Le nom de l'état dans le script de l'ennemi ; la phase en plus pour un boss.
func _etat(ennemi: Node) -> String:
	if "centre_ile" in ennemi:  # gardien.gd ne se sert pas de "etat"
		return "attaque" if not ennemi.zones.is_empty() else "poursuite"
	var etat := str(ennemi.Etat.find_key(ennemi.etat)).to_lower()
	if etat == "attaque" and ennemi.get("phase") is int:  # le Sorcier en fait une fonction
		etat += ":" + str(ennemi.Phase.find_key(ennemi.phase)).to_lower()
	return etat


func _temps() -> String:
	return "%.2f" % _debug.module("log").temps()


func _nombres(point: Vector3) -> String:
	return "%.1f,%.1f,%.1f" % [point.x, point.y, point.z]


func _ecrire() -> void:
	if _tampon.is_empty() or _plein:
		return
	if _fichier == null:
		var log: Node = _debug.module("log")
		if log == null:
			return
		if fichiers_gardes > 0:
			log.purger("deplacements_", ".csv", fichiers_gardes - 1)
		chemin = log.chemin_a_cote("deplacements_", ".csv")
		_fichier = FileAccess.open(chemin, FileAccess.WRITE)
		if _fichier == null:
			_plein = true
			_debug.noter("debug", "relevé des déplacements impossible : %s" % chemin)
			return
		_fichier.store_line(ENTETE)
	var texte := "\n".join(_tampon) + "\n"
	_tampon.clear()
	_fichier.store_string(texte)
	_fichier.flush()
	_octets += texte.length()
	if _octets >= taille_max:
		_plein = true
		_debug.noter("debug", "relevé des déplacements arrêté : %d Mo atteints" % (taille_max / 1048576))

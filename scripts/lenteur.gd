extends Node
## =============================================================================
## lenteur.gd — Quand une image traîne, ce qu'il y avait à ce moment-là
## =============================================================================
## Posé par temps_image.gd, donc seulement avec --debug. Une image de plus de SEUIL_MS :
## une ligne au journal, une par seconde au plus.
##   [lenteur] image 182 ms : carte 20, dessin 28, scripts 38, physique 96 en 8 pas, affichage 41 ;
##   6 images lentes en 1.0 s ; 12 ennemis, 3 corps, 4 tirs, 7 effets, 1 débris ; 6480 nœuds,
##   55 paires ; calcul témoin 0.21 à 0.50 ms, d'habitude 0.06 ; mémoire libre du PC 900 Mo
##
## « carte » et « dessin » viennent de Godot et parlent de l'image d'il y a trois tours. « affichage » est à
## nous, pour cette image-ci : de la fin des scripts à l'image rendue, attente de l'écran comprise. Une image
## figée où lui seul est long : Godot prépare une matière ou une image qu'il n'avait encore jamais dessinée.
##
## Le calcul témoin est toujours le même, et ne dépend de rien dans le jeu :
##  - aussi rapide que d'habitude : c'est le jeu qui a trop à faire ;
##  - plus lent dans la même proportion que le reste : c'est le PC qui a ralenti (chaleur) ;
##  - rapide au mieux, lent au pire : un autre programme prend le processeur par moments.
## Rien n'est compté tant que tout va bien, sauf ce calcul, toutes les TEMOIN_S secondes.
## Les fichiers lus en plein jeu ont leur propre ligne : lectures_disque.gd.

const LecturesDisque := preload("res://scripts/lectures_disque.gd")
const SEUIL_MS := 50.0
const ENTRE_DEUX_US := 1000000
const TEMOIN_S := 5.0
const TOURS := 2000        # du calcul témoin : moins d'un dixième de milliseconde
const ESSAIS := 5
const GARDES := 31         # derniers témoins gardés, pour savoir ce qui est habituel
const TIRS: Array[StringName] = [&"projectiles_joueur", &"projectiles_ennemis"]
const EFFETS: Array[StringName] = [&"effets_sorts", &"effets_heros", &"effets_lances", &"effets_objets",
	&"effets_sorts_heros", &"effets_bois", &"grands_effets", &"annonce_sol"]
const DEBRIS := &"effets_os"

var _derniere := -ENTRE_DEUX_US  # µs, à la dernière ligne
var _lentes := 0                 # depuis la dernière ligne
var _temoins: Array[float] = []
var _temoin_dans := 0.0
var _lectures := LecturesDisque.new()


func _enter_tree() -> void:
	ResourceLoader.add_resource_format_loader(_lectures, true)


func _exit_tree() -> void:
	ResourceLoader.remove_resource_format_loader(_lectures)


## Les scripts de cette image ont fini, son dessin commence : ce qui suit n'est plus une lecture.
func scripts_finis() -> void:
	_lectures.marquer_la_fin()


## Une image vient de finir. [param temps] : carte, dessin, scripts et physique, en
## millisecondes ; [param duree] : en secondes ; [param pas] : ses pas de physique ; [param affichage] : ms.
func regarder(temps: Array, duree: float, pas: int, affichage := 0.0) -> void:
	var lu := _lectures.bilan()
	if lu != "":
		get_node("/root/Debug").noter("disque", lu)
	_temoin_dans -= duree
	if duree * 1000.0 <= SEUIL_MS:
		if _temoin_dans <= 0.0:
			_temoin_dans = TEMOIN_S
			_temoins.append(_temoin().x)
			if _temoins.size() > GARDES:
				_temoins.pop_front()
		return
	_lentes += 1
	var ici := Time.get_ticks_usec()
	if ici - _derniere < ENTRE_DEUX_US:
		return
	get_node("/root/Debug").noter("lenteur", _ligne(temps, duree, pas, affichage, (ici - _derniere) / 1000000.0))
	_derniere = ici
	_lentes = 0


func _ligne(temps: Array, duree: float, pas: int, affichage: float, depuis: float) -> String:
	var arbre := get_tree()
	var vivants := 0
	var corps := 0
	for ennemi: Node in arbre.get_nodes_in_group("ennemis"):
		if ennemi.has_method("est_vivant") and not ennemi.est_vivant():
			corps += 1
		else:
			vivants += 1
	var temoin := _temoin()
	return "image %d ms : carte %.0f, dessin %.0f, scripts %.0f, physique %.0f en %d pas, affichage %.0f ; %d image(s) lente(s)%s ; " % [
			roundi(duree * 1000.0), temps[0], temps[1], temps[2], temps[3], pas, affichage, _lentes,
			" en %.1f s" % depuis if depuis < 10.0 else ""] \
		+ "%d ennemis, %d corps, %d tirs, %d effets, %d débris ; %d nœuds, %d paires ; " % [
			vivants, corps, _compter(TIRS), _compter(EFFETS), arbre.get_node_count_in_group(DEBRIS),
			Performance.get_monitor(Performance.OBJECT_NODE_COUNT),
			Performance.get_monitor(Performance.PHYSICS_3D_COLLISION_PAIRS)] \
		+ "calcul témoin %.2f à %.2f ms, d'habitude %s ; mémoire libre du PC %d Mo" % [
			temoin.x, temoin.y, _habituel(), OS.get_memory_info()["available"] / 1048576]


func _compter(groupes: Array[StringName]) -> int:
	return groupes.reduce(func(n: int, groupe: StringName) -> int: return n + get_tree().get_node_count_in_group(groupe), 0)


# La valeur du milieu : une image sur trente mesurée dans un mauvais moment ne la change pas.
func _habituel() -> String:
	if _temoins.is_empty():
		return "inconnu"
	var tries := _temoins.duplicate()
	tries.sort()
	return "%.2f" % tries[tries.size() / 2]


# Le plus court et le plus long des ESSAIS, en millisecondes.
static func _temoin() -> Vector2:
	var mieux := INF
	var pire := 0.0
	for essai in ESSAIS:
		var debut := Time.get_ticks_usec()
		var x := 1
		for i in TOURS:
			x = (x * 31 + i) & 0xffff
		var duree := (Time.get_ticks_usec() - debut) / 1000.0
		mieux = minf(mieux, duree)
		pire = maxf(pire, duree)
	return Vector2(mieux, pire)

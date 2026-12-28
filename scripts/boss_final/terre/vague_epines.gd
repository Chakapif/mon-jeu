extends Node3D
## =============================================================================
## vague_epines.gd — La vague d'épines qui remonte le dos derrière les héros
## =============================================================================
## Les rangées ne se déplacent pas : elles sortent du dos l'une après l'autre au
## passage de la vague, puis rentrent. Elle suit le dernier héros, un peu moins
## vite que lui, et le laisse souffler après l'avoir touché ou pendant qu'il paie.
## Elle arrive dans son dos, hors de la vue : devant elle, des pointes rouges percent
## déjà la peau. Quand il les voit à ses pieds, elle est là.
## Réglages : terre.json, « dos », « vague ».

const Formes := preload("res://scripts/boss_final/terre/formes_ver.gd")
const RANGEES := 5
const ECART := 1.2
const POUSSES := 5  # rangées rouges, devant elle
## Un héros qui paie garde au moins ça devant elle.
const RESPIRE := 6.0

## Où en est la vague, en mètres depuis la queue.
var front := 0.0
var active := false

var _dos: Node3D
var _reglages: Dictionary
var _hauteur := 0.0
var _pause := 0.0
var _rangees: Array = []
var _pousses: Array = []


func preparer(dos: Node3D) -> void:
	_dos = dos
	_reglages = dos.reglages["vague"]
	_hauteur = float(dos.reglages["epines_hauteur"]) * 1.4
	for i in RANGEES:
		var rangee := Formes.epines(_hauteur, dos.RAYON_CORPS)
		add_child(rangee)
		_rangees.append(rangee)
	for i in POUSSES:
		var pousse := Formes.epines(_hauteur, dos.RAYON_CORPS)
		pousse.material_override = Formes.matiere(Formes.couleur("esquiver"), 1.0)
		add_child(pousse)
		_pousses.append(pousse)
	arreter()


func arreter() -> void:
	active = false
	for rangee in _rangees + _pousses:
		rangee.visible = false


func avancer(delta: float, voulue: bool) -> void:
	var exposes: Array = _dos.exposes()
	if not voulue:
		if active:
			arreter()
		return
	var dernier: float = _dos.dernier_heros()
	var avance := float(_reglages["avance_m"])
	if not active:
		active = true
		front = dernier - avance
		_dos.plateforme.noter("la vague d'épines part")
	_pause = maxf(_pause - delta, 0.0)
	if _pause <= 0.0:
		front += float(_reglages["allure"]) * delta
	front = maxf(front, dernier - avance)
	if _dos.plateforme.quelqu_un_paie():
		front = minf(front, dernier - RESPIRE)
	for joueur in exposes:
		if _dos.distance_de(joueur.global_position) - front < 0.5 \
				and _dos.hauteur_au_dessus(joueur) < float(_dos.reglages["epines_hauteur"]) \
				and _dos.plateforme.blesser(joueur, float(_reglages["part"]), "vague d'épines"):
			_pause = float(_reglages["pause_s"])
			front = dernier - avance
			break
	_montrer()


# La rangée de tête sort, les suivantes sont dressées, la dernière rentre.
func _montrer() -> void:
	var premiere := floori(front / ECART)
	for i in _rangees.size():
		var rangee: Node3D = _rangees[i]
		var place := (premiere - i) * ECART
		rangee.visible = place > 0.0
		if not rangee.visible:
			continue
		var part := (front - place) / ((RANGEES - 1) * ECART)
		_percer(rangee, place, sin(clampf(part, 0.02, 0.98) * PI) ** 0.5)
	for i in _pousses.size():
		_pousses[i].visible = true
		_percer(_pousses[i], (premiere + 1 + i) * ECART, lerpf(0.5, 0.25, float(i) / POUSSES))


# Enfoncée, pas aplatie : la rangée garde l'arrondi du dos, aucune pointe ne flotte.
func _percer(rangee: Node3D, place: float, sortie: float) -> void:
	rangee.transform = _dos.repere_du_dos(place).translated_local(Vector3.DOWN * _hauteur * (1.0 - sortie))

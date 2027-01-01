extends "res://scripts/boss_final/foudre/phase.gd"
## =============================================================================
## phase_morceaux.gd — 2 : deux morceaux positifs, deux négatifs, tous ensemble
## =============================================================================
## Au sanctuaire, il éclate en quatre et donne une charge au joueur. Les morceaux de
## charge contraire le poursuivent ; ceux de la même s'éloignent et tirent. Une parade
## échange donc les rôles. D'abord, et après chaque percussion, ils tendent des cordes de
## foudre à sauter : deux en croix, puis une seule quand il ne reste qu'une paire.
##
## Les contraires s'attirent : un poursuivant à moins de choc_m d'un fuyard, un arc les
## relie ; un dash à ce moment, et ils se percutent (signal percussion). C'est l'heure
## de frapper. La paire est perdue si l'examen est réussi, sinon elle se reforme.
## Réglages : « morceaux » dans foudre.json.

signal percussion(point: Vector3)

enum Temps { CORDES, CHASSE, CHOC, EXAMEN }

const Elementaire := preload("res://scripts/boss_final/foudre/elementaire.gd")
const Lien := preload("res://scripts/boss_final/foudre/lien.gd")
const CombatsDynamiques := preload("res://scripts/combats_dynamiques.gd")
const PLIS := 25
const PLIS_S := 0.1
const A_LA_POITRINE := Vector3(0.0, 1.8, 0.0)

var temps := Temps.CORDES
var morceaux: Array[Node3D] = []
## {"axe": le long de la corde, "marche": où elle va, "avance": mètres depuis le milieu,
##  "retard": secondes, "bouts": les deux morceaux qui la tendent, "departs"}
var cordes: Array[Dictionary] = []
var paire: Array = []   # les deux qui se percutent
var salves := 0         # combien de fois ils ont tendu leurs cordes

var _r: Dictionary = Formes.reglages()["morceaux"]
var _reste := 0.0
var _departs: Array[Vector3] = []
var _choc := Vector3.ZERO
var _dessin := ImmediateMesh.new()
var _traits: MeshInstance3D
var _lien: Lien  # entre les deux qu'un dash ferait se percuter
var _plis: PackedVector3Array = []
var _avant_plis := 0.0


func commencer() -> void:
	_suite = _r["suite"]
	p.elementaire.montrer(false)
	p.perdre_de_vue()
	var centre: Vector3 = p.arene.global_position
	for charge: int in [Formes.UN, Formes.UN, Formes.ZERO, Formes.ZERO]:
		morceaux.append(_un_morceau(charge, centre))
	_traits = Formes.maille(_dessin, Formes.lumineuse(Color(Formes.couleur("case"), 0.95)))
	_traits.top_level = true
	add_child(_traits)
	_lien = Lien.new()
	add_child(_lien)
	for joueur: Node3D in p.joueurs:
		joueur.get_node("CombatJoueur").capacite_appliquee.connect(_sur_capacite)
		p.aimants[joueur].prendre(randi() % 2)
	Formes.EffetsSorts.explosion(p, centre + Vector3.UP * 2.0, 4.0)
	Formes.son(self, "cri", centre)
	_tendre_les_cordes()


func _un_morceau(charge: int, ou: Vector3) -> Node3D:
	var morceau := Elementaire.new(charge, 1)
	morceau.fin_gagnee = p.gagner
	add_child(morceau)
	morceau.placer(ou)
	for joueur: Node3D in p.joueurs:
		morceau.add_collision_exception_with(joueur)
	return morceau


## Combien de paires il reste, celle qui se percute comprise.
func paires() -> int:
	return morceaux.size() / 2


func ou_frapper(joueur: Node3D) -> Dictionary:
	return {"point": devant_lui(joueur)} if temps in [Temps.CORDES, Temps.CHASSE] else {}


## Les deux contraires qu'un dash ferait se percuter maintenant ; vide sinon.
func pretes() -> Array:
	if temps != Temps.CHASSE:
		return []
	var choix := []
	var plus_pres := float(_r["choc_m"])
	for positif in morceaux:
		for negatif in morceaux:
			if positif.charge != Formes.UN or negatif.charge != Formes.ZERO:
				continue
			var ecart := Formes.a_plat(positif.global_position, negatif.global_position)
			if ecart < plus_pres:
				plus_pres = ecart
				choix = [positif, negatif]
	return choix


## L'examen est fini. Réussi, la paire n'existe plus.
func suite(reussi: bool) -> void:
	if reussi:
		for morceau: Node3D in paire:
			morceaux.erase(morceau)
			morceau.queue_free()
		if morceaux.is_empty():
			set_physics_process(false)
			finie.emit()
			return
	else:
		for i in 2:
			paire[i].montrer(true)
			paire[i].placer(p.arene.ramener(_choc + Vector3.RIGHT * float(_r["ecart_m"]) * (1.0 if i == 0 else -1.0), float(_r["bord_m"])))
	paire = []
	# Ils repartent des bords : la percussion suivante est toujours à préparer.
	_tendre_les_cordes()


func _physics_process(delta: float) -> void:
	_reste -= delta
	match temps:
		Temps.CORDES:
			_balayer(delta)
		Temps.CHASSE:
			_suivre(delta)
			if _reste <= 0.0:
				p.expliquer("morceaux")
				_tendre_les_cordes()
		Temps.CHOC:
			_percuter(1.0 - _reste / float(_r["choc_s"]))
		Temps.EXAMEN:
			# Les autres attendent au bord : l'examen se passe sans rien à esquiver.
			for morceau in morceaux:
				if not morceau in paire:
					var loin: Vector3 = morceau.global_position - _choc
					_avancer(morceau, loin, 8.0 * delta if loin.length() < float(_r["distance_m"]) else 0.0)
					morceau.regarder(_choc)
	_dessiner()


# --- Les cordes à sauter ------------------------------------------------------------

func _tendre_les_cordes() -> void:
	temps = Temps.CORDES
	salves += 1
	_reste = float(_r["cordes"]["annonce_s"])
	cordes.clear()
	var ici := Vector3.ZERO
	var proche: Node3D = p.le_plus_proche(p.arene.global_position)
	if proche != null:
		ici = p.arene.to_local(proche.global_position)
	# Chacune part du bord le plus loin de lui : il a le temps de la voir venir.
	var sens := [
		[Vector3.RIGHT, Vector3.FORWARD if ici.z < 0.0 else Vector3.BACK],
		[Vector3.BACK, Vector3.LEFT if ici.x < 0.0 else Vector3.RIGHT]]
	sens.shuffle()
	for i in paires():
		var bouts := [morceaux[i], morceaux[i + paires()]]  # un positif, un négatif
		cordes.append({"axe": sens[i][0], "marche": sens[i][1], "avance": -p.arene.demi_cote(),
			"retard": i * float(_r["cordes"]["decalage_s"]), "bouts": bouts,
			"departs": bouts.map(func(bout: Node3D) -> Vector3: return bout.global_position)})
	Formes.son(self, "allumage", p.arene.global_position)
	p.annoncer_attaque("eau/corde", _reste + (paires() - 1) * float(_r["cordes"]["decalage_s"])
		+ 2.0 * p.arene.demi_cote() / float(_r["cordes"]["vitesse_ms"]))


func _balayer(delta: float) -> void:
	if _reste > 0.0:
		var part := smoothstep(0.0, 1.0, minf(1.6 * (1.0 - _reste / float(_r["cordes"]["annonce_s"])), 1.0))
		for corde in cordes:
			for i in 2:
				corde["bouts"][i].global_position = (corde["departs"][i] as Vector3).lerp(_bout(corde, i), part)
		return
	var finies := 0
	for corde in cordes:
		corde["retard"] -= delta
		if corde["retard"] > 0.0:
			continue
		corde["avance"] = minf(corde["avance"] + float(_r["cordes"]["vitesse_ms"]) * delta, p.arene.demi_cote())
		for i in 2:
			corde["bouts"][i].global_position = _bout(corde, i)
		if corde["avance"] >= p.arene.demi_cote():
			finies += 1
			continue
		for joueur: Node3D in p.joueurs_debout():
			if prend(corde, joueur.global_position):
				p.punir(joueur, "eau", "corde")
	if finies == cordes.size():
		_chasser()


func _bout(corde: Dictionary, i: int) -> Vector3:
	return p.arene.global_position + corde["axe"] * p.arene.demi_cote() * (1.0 if i == 0 else -1.0) \
		+ corde["marche"] * corde["avance"]


## Combien de mètres avant que la corde soit sur ce point ; négatif : elle est passée.
func devant_la_corde(corde: Dictionary, point: Vector3) -> float:
	return (point - p.arene.global_position).dot(corde["marche"]) - corde["avance"]


## Les pieds sous la corde, et assez près : pris.
func prend(corde: Dictionary, pieds: Vector3) -> bool:
	return absf(devant_la_corde(corde, pieds)) < float(_r["cordes"]["rayon_m"]) + 0.35 \
		and pieds.y - p.arene.global_position.y < float(_r["cordes"]["hauteur_m"])


# --- La chasse ----------------------------------------------------------------------

func _chasser() -> void:
	temps = Temps.CHASSE
	cordes.clear()
	_reste = float(_r["chasse_s"])
	_attente = 0.4
	p.annoncer_attaque("eau/morceau", _reste)


func _suivre(delta: float) -> void:
	var tireurs: Array[Node3D] = []
	for morceau in morceaux:
		var proie := _proie_de(morceau)
		if proie != null:
			_poursuivre(morceau, proie, delta)
		else:
			_fuir(morceau, delta)
			tireurs.append(morceau)
	if tireurs.is_empty():
		tireurs = morceaux
	_derouler(delta, tireurs[_rang % tireurs.size()])


func _allure(nom: String) -> float:
	return float(_r[nom][2 - paires()])


# Le joueur le plus proche de charge contraire ; null s'il n'y en a pas. Sans aimant, il a quitté
# la plateforme : le temps vient de finir, et la phase calcule encore une image.
func _proie_de(morceau: Node3D) -> Node3D:
	return p.le_plus_proche(morceau.global_position, func(joueur: Node3D) -> bool:
		return p.aimants.has(joueur) and p.aimants[joueur].charge == Formes.contraire(morceau.charge))


func _poursuivre(morceau: Node3D, proie: Node3D, delta: float) -> void:
	morceau.regarder(proie.global_position)
	var vers := proie.global_position - morceau.global_position
	vers.y = 0.0
	# Pendant une punition, il attend à distance : jamais deux coups de suite.
	var arret := float(_r["contact_m"]) * (2.5 if p.a_l_abri(proie) else 0.8)
	_avancer(morceau, vers, minf(_allure("chasse_ms") * delta, vers.length() - arret))
	if vers.length() <= float(_r["contact_m"]) and absf(proie.global_position.y - morceau.global_position.y) < 2.5:
		p.punir(proie, "eau", "morceau")


func _fuir(morceau: Node3D, delta: float) -> void:
	var proche: Node3D = p.le_plus_proche(morceau.global_position)
	if proche == null:
		return
	morceau.regarder(proche.global_position)
	var loin := morceau.global_position - proche.global_position
	loin.y = 0.0
	if loin.length() < float(_r["distance_m"]):
		_avancer(morceau, loin, _allure("fuite_ms") * delta)


# Un pas, sans sortir du sanctuaire ni entrer dans un morceau de même charge : ils se
# repoussent, et on en voit toujours deux.
func _avancer(morceau: Node3D, sens: Vector3, pas: float) -> void:
	var la := morceau.global_position
	sens.y = 0.0
	if pas > 0.0 and sens.length() > 0.05:
		la += sens.normalized() * pas
	for autre in morceaux:
		if autre == morceau or autre.charge != morceau.charge:
			continue
		var ecart := la - autre.global_position
		ecart.y = 0.0
		if ecart.length() < float(_r["ecart_m"]) and ecart.length() > 0.05:
			la += ecart.normalized() * minf(float(_r["ecart_m"]) - ecart.length(), 0.12)
	la = p.arene.ramener(la, float(_r["bord_m"]))
	la.y = p.arene.global_position.y
	morceau.global_position = la


# --- La percussion ------------------------------------------------------------------

func _sur_capacite(capacite: Dictionary) -> void:
	if not capacite.get("effet", "") in CombatsDynamiques.ESQUIVES or pretes().is_empty():
		return
	paire = pretes()
	temps = Temps.CHOC
	_reste = float(_r["choc_s"])
	_departs = [paire[0].global_position, paire[1].global_position]
	_choc = (_departs[0] + _departs[1]) / 2.0
	p.attaques.effacer()
	p.calmer_le_ciel()
	p.arene.tout_eteindre()
	p.noter("percussion, il restait %d paires" % paires())


func _percuter(part: float) -> void:
	for i in 2:
		paire[i].global_position = _departs[i].lerp(_choc, clampf(part, 0.0, 1.0))
	if part < 1.0:
		return
	temps = Temps.EXAMEN
	for morceau: Node3D in paire:
		morceau.montrer(false)
	Formes.EffetsSorts.explosion(p, _choc + Vector3.UP, 3.0)
	Formes.son(self, "choc", _choc)
	percussion.emit(_choc)


# --- Les traits de foudre -------------------------------------------------------------

func _dessiner() -> void:
	_dessin.clear_surfaces()
	_avant_plis -= get_physics_process_delta_time()
	if _avant_plis <= 0.0:
		_avant_plis = PLIS_S
		_plis.resize(PLIS)
		for i in range(1, PLIS - 1):
			_plis[i] = Vector3(randf_range(-1, 1), randf_range(-0.5, 0.5), randf_range(-1, 1))
	for corde in cordes:
		# Annoncée, un fil fin ; en route, elle est épaisse.
		var vraie: bool = _reste <= 0.0 and corde["retard"] <= 0.0
		_tracer(corde["bouts"][0].global_position, corde["bouts"][1].global_position,
			float(_r["cordes"]["hauteur_m"]), 0.12, 0.22 if vraie else 0.06)
	var relies := paire if temps == Temps.CHOC else pretes()
	if relies.is_empty():
		_lien.lacher()
	else:
		_lien.tendre(relies[0].global_position + A_LA_POITRINE, relies[1].global_position + A_LA_POITRINE)


func _tracer(depuis: Vector3, vers: Vector3, haut: float, tremble: float, demi_largeur: float) -> void:
	var points := PackedVector3Array()
	for i in PLIS:
		points.append(depuis.lerp(vers, i / float(PLIS - 1)) + Vector3.UP * haut + _plis[i] * tremble)
	Formes.ruban(_dessin, points, demi_largeur)

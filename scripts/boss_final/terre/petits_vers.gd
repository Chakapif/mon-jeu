extends Node3D
## =============================================================================
## petits_vers.gd — Les petits du Ver, sur son dos, pendant tout le rodéo
## =============================================================================
## Deux ou trois à la fois. Ils rampent vers nous, contournent, et plongent dans la peau
## pour ressortir plus près. Un coup les tue. Ils attaquent aussi pendant les ruades,
## qui en éjectent parfois ; d'autres sortent peu après.
##
## La morsure : l'un d'eux se dresse, bordé d'or, puis se jette. On la pare, on s'écarte ou
## on le tue. Elle étourdit : étourdi quand une ruade arrive, on est éjecté. Mais aucune
## ne tombe à l'instant où il faut sauter ou dasher : jamais deux gestes contraires.
## Réglages : terre.json, « dos », « petits_vers ».

const PetitVer := preload("res://scripts/boss_final/terre/petit_ver.gd")
const Etourdissement := preload("res://scripts/etourdissement.gd")
const Gestes := preload("res://scripts/boss_final/terre/gestes.gd")
const Pose := PetitVer.Pose
## Où ils tiennent : au-delà, son dos est trop raide.
const BORD := 3.0
const EN_TRAVERS := 4.0  # m/s

var vers: Array = []
var tirage := RandomNumberGenerator.new()

var _dos: Node3D
var _reglages: Dictionary
var _entre_morsures := 0.0
var _absents := 0.0  # secondes depuis qu'il en manque
var _repits := {}    # héros -> secondes avant de pouvoir être étourdi de nouveau
var _places := {}    # héros -> où il était à l'image d'avant
var _allures := {}   # héros -> sa vitesse le long du dos


func preparer(dos: Node3D) -> void:
	_dos = dos
	_reglages = dos.reglages["petits_vers"]
	tirage.randomize()
	dos.rodeo.annoncee.connect(_sur_annonce)
	dos.rodeo.tombee.connect(_sur_ruade)


func vider() -> void:
	for ver in vers:
		if is_instance_valid(ver):
			ver.queue_free()
	vers.clear()
	_absents = 0.0
	_repits.clear()
	_places.clear()
	_allures.clear()


func vivants() -> Array:
	return vers.filter(func(v) -> bool: return is_instance_valid(v) and v.est_vivant())


## Celui qui se dresse, ou null : un seul à la fois.
func qui_se_dresse() -> Node3D:
	for ver in vivants():
		if ver.pose == Pose.DRESSE:
			return ver
	return null


## Secondes avant la morsure de [param ver], dressé.
func mord_dans(ver: Node3D) -> float:
	return maxf(float(_reglages["dresse_s"]) - ver.depuis, 0.0)


## Ils sortent à [param distance] mètres de la queue, côte à côte.
func sortir(distance: float) -> void:
	var nombre := mini(int(_reglages["par_sortie"]), int(_reglages["au_plus"]) - vivants().size())
	for i in nombre:
		var ver := PetitVer.new()
		ver.distance = minf(distance, _dos.longueur_totale() - 2.0)
		ver.ecart = (i - (nombre - 1) / 2.0) * 2.2
		add_child(ver)
		ver.placer(_dos.repere_du_dos(distance, ver.ecart), -1.0, 0.0, 0.0)
		ver.reset_physics_interpolation()
		# On le vise et on le frappe comme les autres, mais il ne bloque personne.
		for joueur: CharacterBody3D in _dos.plateforme.joueurs:
			joueur.add_collision_exception_with(ver)
		vers.append(ver)


## La course repart de [param distance] : ils attendent juste derrière.
func ramener(distance: float) -> void:
	_entre_morsures = float(_reglages["repit_etourdi_s"])
	for ver in vivants():
		ver.passer(Pose.RAMPE)
		ver.distance = minf(ver.distance, distance - 6.0)


## [param actif] : le rodéo est en cours, et personne ne paie : il en ressort.
func avancer(delta: float, actif: bool) -> void:
	_entre_morsures = maxf(_entre_morsures - delta, 0.0)
	for joueur in _repits:
		_repits[joueur] = maxf(_repits[joueur] - delta, 0.0)
	_mesurer(delta)
	vers = vers.filter(func(v) -> bool: return is_instance_valid(v))
	if actif and vivants().size() < int(_reglages["au_moins"]):
		_absents += delta
		if _absents >= float(_reglages["reviennent_s"]):
			_absents = 0.0
			sortir(_dos.premier_heros() + float(_reglages["devant_m"]))
	for ver in vers:
		ver.voler(delta)
	_secouer()
	if _dos.a_la_tete:
		_rentrer()
	for ver in vivants():
		ver.recharge = maxf(ver.recharge - delta, 0.0)
		var proie := _proie(ver)
		var devant := 1.0
		var pret := 0.0
		if proie != null:
			match ver.pose:
				Pose.RAMPE:
					_ramper(ver, proie, delta)
				Pose.PLONGE:
					_ressortir(ver, proie)
				Pose.DRESSE:
					_guetter(ver, proie)
				Pose.MORD:
					if ver.depuis >= PetitVer.MORD_S:
						ver.passer(Pose.RAMPE)
			if _dos.distance_de(proie.global_position) < ver.distance:
				devant = -1.0
			if ver.pose == Pose.DRESSE:
				pret = minf(ver.depuis / float(_reglages["dresse_s"]), 1.0)
		ver.placer(_dos.repere_du_dos(ver.distance, ver.ecart), devant, pret, delta)


# À la tête, l'examen demande tous nos coups : ils restent sous la peau. S'il est raté,
# ils ressortent avec la course.
func _rentrer() -> void:
	for ver in vivants():
		if ver.pose != Pose.PLONGE:
			ver.passer(Pose.PLONGE)


func _mesurer(delta: float) -> void:
	for joueur in _dos.joueurs():
		var la: float = _dos.distance_de(joueur.global_position)
		_allures[joueur] = lerpf(_allures.get(joueur, 0.0),
			clampf((la - _places.get(joueur, la)) / delta, -12.0, 12.0), minf(delta * 12.0, 1.0))
		_places[joueur] = la


func _proie(ver: Node3D) -> Node3D:
	var proche: Node3D = null
	for joueur in _dos.joueurs():
		if proche == null or absf(_dos.distance_de(joueur.global_position) - ver.distance) \
				< absf(_dos.distance_de(proche.global_position) - ver.distance):
			proche = joueur
	return proche


# --- Il vient ---------------------------------------------------------------------------

# Vers le héros, de face ou dans son dos, en visant son côté. Trop loin derrière, ou si
# la peau s'enfonce sous lui, il plonge.
func _ramper(ver: Node3D, proie: Node3D, delta: float) -> void:
	var la: float = _dos.distance_de(proie.global_position)
	var cote: float = _dos.travers_de(proie.global_position)
	if ver.distance < la - float(_reglages["plonge_des_m"]) or _dos.enfoncement(_dos.rang_a(ver.distance)) > 0.05 \
			and ver.distance < la:
		ver.passer(Pose.PLONGE)
		return
	if _peut_mordre(ver) and _sera_la(ver, proie, la, cote):
		_dos.plateforme.son("sable", ver.global_position)
		ver.passer(Pose.DRESSE)
		return
	var allure := float(_reglages["allure"] if ver.distance < la else _reglages["allure_de_face"])
	if absf(la - ver.distance) > 0.6:
		ver.distance = move_toward(ver.distance, la, allure * delta)
	ver.ecart = move_toward(ver.ecart, clampf(cote + _ecart_des_autres(ver), -BORD, BORD), EN_TRAVERS * delta)


# Deux vers côte à côte s'écartent : l'un prend la gauche du héros, l'autre la droite.
func _ecart_des_autres(ver: Node3D) -> float:
	for autre in vivants():
		if autre != ver and absf(autre.distance - ver.distance) < 1.5 and absf(autre.ecart - ver.ecart) < 1.4:
			return 0.9 if ver.get_index() > autre.get_index() else -0.9
	return 0.0


func _peut_mordre(ver: Node3D) -> bool:
	return ver.recharge <= 0.0 and _entre_morsures <= 0.0 and qui_se_dresse() == null and ver._sorti >= 1.0


# Le héros sera-t-il à portée quand il aura fini de se dresser ?
func _sera_la(ver: Node3D, proie: Node3D, la: float, cote: float) -> bool:
	return proie in _dos.exposes() \
		and absf(la + _allures.get(proie, 0.0) * float(_reglages["dresse_s"]) - ver.distance) < 1.0 \
		and absf(cote - ver.ecart) < float(_reglages["morsure_m"])


# Sous la peau, il va plus vite que nous et ressort devant.
func _ressortir(ver: Node3D, proie: Node3D) -> void:
	if ver.depuis < float(_reglages["plonge_s"]) or _dos.a_la_tete:
		return
	ver.distance = minf(_dos.distance_de(proie.global_position) + float(_reglages["ressort_m"]), _dos.longueur_totale() - 2.0)
	ver.ecart = clampf(_dos.travers_de(proie.global_position) + tirage.randf_range(-1.5, 1.5), -BORD, BORD)
	ver.passer(Pose.RAMPE)


# --- Il mord ----------------------------------------------------------------------------

# Dressé, il ne bouge plus. La ruade demande un geste : il attend qu'elle soit passée.
func _guetter(ver: Node3D, proie: Node3D) -> void:
	if ver.depuis < float(_reglages["dresse_s"]) or _dos.rodeo.demande_un_geste(proie):
		return
	ver.passer(Pose.MORD)
	ver.recharge = float(_reglages["morsure_s"])
	_entre_morsures = float(_reglages["entre_morsures_s"])
	for joueur in _dos.exposes():
		if joueur.global_position.distance_to(ver.global_position) < float(_reglages["morsure_m"]) \
				and not _dos.gestes().esquive(joueur):
			_mordre(joueur)


func _mordre(joueur: Node3D) -> void:
	if Gestes.pare(joueur):
		_dos.plateforme.noter("morsure parée")
		_dos.plateforme.punitions.payer_une_part(joueur, float(_reglages["morsure_part"]), "morsure d'un petit ver")
		return
	if not _dos.plateforme.blesser(joueur, float(_reglages["morsure_part"]), "morsure d'un petit ver") \
			or _repits.get(joueur, 0.0) > 0.0:
		return
	# Il est toujours réveillé à temps pour répondre à la ruade d'après.
	var duree := minf(float(_reglages["etourdit_s"]), _dos.rodeo.avant_le_geste() - float(_reglages["reveil_s"]))
	if duree > 0.0:
		Etourdissement.appliquer(joueur, duree)
	_repits[joueur] = maxf(duree, 0.0) + float(_reglages["repit_etourdi_s"])


# --- Les ruades le secouent aussi ---------------------------------------------------------

func _sur_annonce(_ruade: String) -> void:
	for ver in vivants():
		ver.accroche = tirage.randf() < float(_reglages["accroche_part"])


# Penché, ceux du côté bas roulent dans le vide. La bosse lance en l'air ceux sous qui
# elle passe.
func _secouer() -> void:
	var rodeo: Node3D = _dos.rodeo
	for ver in vivants():
		if ver.accroche or ver.pose == Pose.PLONGE:
			continue
		if absf(rodeo.penche) > 0.85 and ver.ecart * rodeo.penche < 0.0:
			_jeter(ver, signf(ver.ecart), 3.0)
		elif rodeo.bosse_a(ver.distance) > 0.5 and rodeo.passee(ver.distance):
			_jeter(ver, signf(ver.ecart + 0.01), 9.0)


# La queue balaie ceux qui sont sur son passage.
func _sur_ruade(ruade: String) -> void:
	if ruade != "fouette":
		return
	for ver in vivants():
		if not ver.accroche and ver.pose != Pose.PLONGE \
				and absf(ver.distance - _dos.premier_heros()) < float(_reglages["fouettes_m"]):
			_jeter(ver, -_dos.rodeo.cote, 6.0)


func _jeter(ver: Node3D, vers_ou: float, haut: float) -> void:
	_dos.plateforme.noter("petit ver éjecté")
	ver.jeter(_dos.repere_a(ver.distance).basis.x * vers_ou * 10.0 + Vector3.UP * haut)

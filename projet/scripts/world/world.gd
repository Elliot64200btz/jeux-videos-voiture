class_name World
extends Node3D
## Le quartier : boucle de course, rues, maisons, place, garage, casse et décor.
## Repère : x vers l'est, z vers le sud.

const RING := [Vector3(-95, 0, 90), Vector3(-30, 0, 90), Vector3(40, 0, 90), Vector3(95, 0, 90),
	Vector3(122, 0, 78), Vector3(130, 0, 48), Vector3(130, 0, -45), Vector3(119, 0, -76),
	Vector3(90, 0, -90), Vector3(45, 0, -88), Vector3(18, 0, -68), Vector3(-22, 0, -62),
	Vector3(-48, 0, -84), Vector3(-80, 0, -92), Vector3(-105, 0, -90), Vector3(-126, 0, -70),
	Vector3(-130, 0, -40), Vector3(-130, 0, 42), Vector3(-122, 0, 77)]

const GarageDecor := preload("res://scripts/world/garage_decor.gd")
const Homes := preload("res://scripts/world/homes.gd")
const City := preload("res://scripts/world/city.gd")
const GARAGE_ZONE := Rect2(-101, 24, 42, 44)
const JUNKYARD_ZONE := Scrapyard.ZONE
const START_POINT := Vector3(-30, 0, 90)

var race_path := PackedVector3Array()
var start_index := 0
var traffic_path := PackedVector3Array()
var walk_paths: Array = []
var minimap_roads: Array = []
var yard: Scrapyard                        # la casse
var environment: Environment
var sun: DirectionalLight3D
var scenery: Scenery
var region: Region
var places: Places
var houses: Houses
var streets: Streets
var homes: Homes                         # l'impasse où chaque joueur a sa maison
var city: City                           # Grandval, la grande ville
var night := 0.0
var rain := 0.0
var weather: Weather
var lamp_heads: Array = []             # têtes de lampadaires [position, portée]

var _mats := {}
var _mb := MeshBuilder.new()
var _paved := PackedVector3Array()
var _dirt := PackedVector3Array()
var _solid: StaticBody3D
var _rng := RandomNumberGenerator.new()
const MURALS := ["mur_gommard", "mur_limonade", "mur_moustache", "mur_savon"]
## Pignons à vieille réclame : maison (x, z) -> 1 à droite de la façade, 2 à gauche, 3 des deux côtés.
const OLD_ADS := {Vector2i(-98, -1): 3, Vector2i(-75, -1): 2, Vector2i(-62, -1): 2, Vector2i(-40, -1): 2, Vector2i(-26, -1): 1,
	Vector2i(-93, -28): 1, Vector2i(-77, -28): 2}
## Maisons de la rue principale, d'ouest en est : devant pavé avec une place de stationnement, sinon un petit jardin.
const PAVED := [true, false, true, false, false, true, true, true]
var parking: Array = []                    # places devant les maisons : centre (x, z)
var _murals := 0
var _mural_mats := {}
var _deco := RandomNumberGenerator.new()  # détails : n'influence pas le plan du quartier


func build() -> void:
	_rng.seed = 2024
	_solid = StaticBody3D.new()
	_solid.collision_layer = 1
	add_child(_solid)
	_deco.seed = 31
	add_child(SkidMarks.new())
	scenery = Scenery.new()
	add_child(scenery)
	scenery.setup(self)
	region = Region.new()
	region.world = self
	add_child(region)
	_make_materials()
	_mb.ground = 0.02
	houses = Houses.new()
	add_child(houses)
	houses.setup(scenery.noise())
	streets = Streets.new()
	add_child(streets)
	region.setup(self)
	_sky_and_sun()
	_ground()
	_roads()
	_village()
	_square()
	_garage()
	_stadium()
	_start_area()
	_trees()
	_lamps()
	_poles()
	homes = Homes.new()
	add_child(homes)
	homes.build(self)
	_reflections()
	city = City.new()
	add_child(city)
	city.build(self)
	places = Places.new()
	add_child(places)
	places.setup(self)
	_mb.commit(self)
	streets.finish(houses.wall_material())
	houses.finish()
	_commit_surface(_paved, "Road")
	_commit_surface(_dirt, "Dirt")
	scenery.finish()
	weather = Weather.new()
	add_child(weather)
	weather.setup(self)


## Lampadaires et fenêtres : 0 éteints, 1 allumés.
func set_lamps(on: float, dark: float) -> void:
	_mats["lamp_glass"].emission_energy_multiplier = 7.0 * on
	for id in ["window", "door", "shop_cafe", "shop_bakery"]:
		_mats[id].set_shader_parameter("lit", dark)
	houses.set_night(dark, weather.hour)
	city.set_night(on, dark, weather.hour)


func material(id: String) -> Material:
	return _mats[id]


# --- Matériaux et ciel -------------------------------------------------------------

## Rugosité moyenne des cartes mesurées (outils/matieres_pbr.py) : « rough » garde le sens qu'il a dans une matière ordinaire.
const MEASURED := {"cobble": 0.63, "concrete": 0.77, "gravel": 0.86, "metal": 0.70, "plaster": 0.91, "rock": 0.82, "rust": 0.42, "sidewalk": 0.74}


func _textured(texture: String, scale: float, tint := Color.WHITE, rough := 0.9) -> Material:
	if MEASURED.has(texture):
		var made := _shaded("matter")
		made.set_shader_parameter("diff", load("res://assets/textures/%s_diff.jpg" % texture))
		made.set_shader_parameter("pbr", load("res://assets/textures/%s_pbr.png" % texture))
		made.set_shader_parameter("noise", scenery.noise())
		made.set_shader_parameter("tint", tint)
		made.set_shader_parameter("scale", scale)
		made.set_shader_parameter("rough", lerpf(1.0, rough / float(MEASURED[texture]), 0.5))
		made.set_shader_parameter("depth", 0.35 if texture == "plaster" else 1.0)      # un mur lissé n'a presque pas de creux
		# la tôle nue brille comme du métal ; peinte, non
		made.set_shader_parameter("metal", 0.6 if texture == "metal" and tint.s < 0.2 else 0.0)
		return made
	var m := StandardMaterial3D.new()
	m.albedo_texture = load("res://assets/textures/%s_diff.jpg" % texture)
	m.albedo_color = tint
	var normal := "res://assets/textures/%s_nor.jpg" % texture
	if ResourceLoader.exists(normal):
		m.normal_enabled = true
		m.normal_texture = load(normal)
	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	m.uv1_scale = Vector3.ONE * scale
	m.roughness = rough
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return m


## Mur ou toit : photo posée selon la pente, salissures ("grime") au pied et en coulures.
func _wall(texture: String, scale: float, tint := Color.WHITE, grime := 0.0, rough := 0.9) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://scripts/world/wall.gdshader")
	m.set_shader_parameter("diff", load("res://assets/textures/%s_diff.jpg" % texture))
	m.set_shader_parameter("pbr", load("res://assets/textures/%s_pbr.png" % texture))
	m.set_shader_parameter("noise", scenery.noise())
	m.set_shader_parameter("tint", tint)
	m.set_shader_parameter("scale", scale)
	m.set_shader_parameter("grime", grime)
	m.set_shader_parameter("rough", rough)
	return m


func _shutter(color: Color, slats: bool) -> ShaderMaterial:
	var m := _shaded("shutter")
	m.set_shader_parameter("tint", color)
	m.set_shader_parameter("slats", slats)
	m.set_shader_parameter("noise", scenery.noise())
	return m


func _shaded(shader: String) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://scripts/world/%s.gdshader" % shader)
	return m


func _shop_window(kind: int, paint: Color) -> ShaderMaterial:
	var m := _shaded("shop_window")
	m.set_shader_parameter("kind", kind)
	m.set_shader_parameter("paint", paint)
	return m


func _awning(stripe: Color) -> ShaderMaterial:
	var m := _shaded("awning")
	m.set_shader_parameter("stripe", stripe)
	return m


func _ivy() -> ShaderMaterial:
	var m := _shaded("foliage_card")
	m.set_shader_parameter("leaf", load("res://assets/world/leaves_b.png"))
	return m


func _geranium(bloom: Color) -> ShaderMaterial:
	var m := _shaded("foliage_card")
	m.set_shader_parameter("leaf", load("res://assets/world/geranium.png"))
	m.set_shader_parameter("bloom", bloom)
	return m


func _flat(color: Color, rough := 0.8, metal := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = rough
	m.metallic = metal
	return m


func _glowing(color: Color, energy: float) -> StandardMaterial3D:
	var m := _flat(color, 0.5)
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = energy
	return m


func _lamp() -> StandardMaterial3D:
	var m := _flat(Color(0.5, 0.52, 0.5), 0.15, 0.2)
	m.emission_enabled = true
	m.emission = Color(1.0, 0.72, 0.42)
	m.emission_energy_multiplier = 0.0
	return m


func _windows() -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://scripts/world/window.gdshader")
	return m


func _make_materials() -> void:
	_mats = {
		"grass": scenery.ground_material(),
		"shoulder": _textured("gravel", 0.3, Color(0.66, 0.58, 0.47), 1.0),
		"manhole": _flat(Color(0.15, 0.145, 0.14), 0.5, 0.6),
		"zinc": _flat(Color(0.42, 0.44, 0.46), 0.5, 0.35),
		"pole": _flat(Color(0.17, 0.12, 0.08), 0.9),
		"curtain": _flat(Color(0.70, 0.68, 0.62), 1.0),
		"curtain_red": _flat(Color(0.33, 0.07, 0.05), 1.0),
		"curtain_blue": _flat(Color(0.10, 0.17, 0.33), 1.0),
		"flower_red": _geranium(Color.WHITE),
		"flower_pink": _geranium(Color(0.95, 0.9, 5.0)),
		"foliage": _flat(Color(0.05, 0.12, 0.02), 0.9),
		"lamp_glass": _lamp(),
		"asphalt": region.road_material(),
		"sidewalk": _textured("sidewalk", 0.55, Color(0.80, 0.82, 0.84)),
		"cobble": _textured("cobble", 0.3),
		"gravel": region.road_material(true),
		"concrete": _textured("gravel", 0.45, Color(0.92, 0.92, 0.90), 0.6),
		"ceiling": _flat(Color(0.46, 0.47, 0.48), 0.95),
		"workshop_wall": _textured("plaster", 0.35, Color(0.86, 0.85, 0.80)),
		"workshop_band": _flat(Color(0.05, 0.13, 0.30), 0.5),
		"stone": _wall("stone", 0.62, Color(1.62, 1.72, 1.95), 0.7),
		"plaster_cream": _wall("plaster", 0.3, Color(0.98, 0.90, 0.74), 1.0),
		"plaster_ochre": _wall("plaster", 0.3, Color(0.93, 0.76, 0.54), 1.0),
		"plaster_pink": _wall("plaster", 0.3, Color(0.94, 0.78, 0.70), 1.0),
		"plaster_white": _wall("plaster", 0.3, Color(1.06, 1.05, 1.02), 1.0),
		"brick": _wall("brick", 0.4, Color.WHITE, 0.6),
		"roof": _wall("roof", 0.3, Color(0.74, 0.74, 0.76), 0.55, 0.85),
		"metal": _textured("metal", 0.45, Color(0.75, 0.78, 0.8), 0.55),
		"rust": _textured("rust", 0.5),
		"white": _flat(Color(0.86, 0.86, 0.84), 0.6),
		"neon": _glowing(Color(0.95, 0.97, 1.0), 3.0),
		"pitch_a": _textured("lawn", 0.35, Color(0.72, 0.86, 0.56), 1.0),
		"pitch_b": _textured("lawn", 0.35, Color(0.92, 1.06, 0.70), 1.0),
		"line": _flat(Color(0.82, 0.82, 0.8), 0.7),
		"window": _windows(),
		"frame": _flat(Color(0.82, 0.81, 0.78), 0.6),
		"shutter_blue": _shutter(Color(0.22, 0.36, 0.50), true),
		"shutter_green": _shutter(Color(0.18, 0.33, 0.24), true),
		"shutter_red": _shutter(Color(0.42, 0.15, 0.12), false),
		"shutter_grey": _shutter(Color(0.55, 0.58, 0.58), false),
		"door": _shaded("house_door"),
		"trim": _wall("plaster", 0.5, Color(1.10, 1.08, 1.02), 0.8),
		"awning_red": _awning(Color(0.40, 0.03, 0.03)),
		"awning_green": _awning(Color(0.05, 0.19, 0.10)),
		"shop_cafe": _shop_window(0, Color(0.17, 0.035, 0.03)),
		"shop_bakery": _shop_window(1, Color(0.05, 0.13, 0.085)),
		"shop_red": _flat(Color(0.17, 0.035, 0.03), 0.45),
		"shop_green": _flat(Color(0.05, 0.13, 0.085), 0.45),
		"ivy": _ivy(),
		"black": _flat(Color(0.015, 0.015, 0.017), 0.6),
		"steel": _flat(Color(0.40, 0.41, 0.43), 0.42, 0.5),
		"red": _flat(Color(0.45, 0.03, 0.02), 0.45, 0.2),
		"blue": _flat(Color(0.02, 0.08, 0.4), 0.6),
		"yellow": _flat(Color(0.8, 0.55, 0.03), 0.6),
		"wicker": _flat(Color(0.42, 0.28, 0.13), 0.75),
		"wood": _flat(Color(0.28, 0.17, 0.08), 0.8),
		"water": _flat(Color(0.05, 0.22, 0.28), 0.04, 0.3),
	}


func _sky_and_sun() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var pano := PanoramaSkyMaterial.new()
	pano.panorama = load("res://assets/sky/sky.hdr")
	var sky := Sky.new()
	sky.sky_material = pano
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 1.0
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.15
	env.tonemap_agx_contrast = 1.2
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.12
	# Ombres de contact sous les voitures, dans les angles et les plis
	env.ssao_radius = 0.9
	env.ssao_intensity = 2.4
	env.ssao_power = 1.6
	env.ssao_light_affect = 0.15
	# Halo léger autour des phares, néons et reflets du soleil
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	env.fog_enabled = true
	env.fog_density = 0.00042
	env.fog_light_color = Color(0.66, 0.73, 0.83)
	env.fog_sky_affect = 0.0
	env.fog_aerial_perspective = 0.6
	environment = env
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	sun = DirectionalLight3D.new()
	# même direction que le soleil visible dans la photo du ciel
	sun.rotation_degrees = Vector3(-47.3, -34.2, 0)
	sun.light_energy = 1.7
	sun.light_color = Color(1.0, 0.93, 0.82)
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_split_1 = 0.08
	sun.directional_shadow_split_2 = 0.2
	sun.directional_shadow_split_3 = 0.48
	sun.directional_shadow_blend_splits = true
	sun.directional_shadow_max_distance = 90.0
	add_child(sun)


## Reflets du décor sur les carrosseries et les vitres (calculés une seule fois au chargement).
func _reflections() -> void:
	# centre, taille, atelier couvert ?
	for spot in [[Vector3(-80, 2.6, 36), Vector3(31.6, 5.6, 20.6), true],
			[Vector3(14, 5, 32), Vector3(60, 14, 46), false],
			[Vector3(-70, 5, 12), Vector3(92, 14, 46), false],
			[Vector3(84, 5, 272), Vector3(34, 13, 44), false],
			[Vector3(-20, 5, 92), Vector3(130, 14, 40), false]]:
		var probe := ReflectionProbe.new()
		probe.position = spot[0]
		probe.size = spot[1]
		probe.box_projection = true
		probe.interior = spot[2]
		if spot[2]:
			# lumière renvoyée par les murs de l'atelier
			probe.ambient_mode = ReflectionProbe.AMBIENT_COLOR
			probe.ambient_color = Color(0.62, 0.62, 0.66)
			probe.ambient_color_energy = 0.9
		probe.enable_shadows = true
		probe.cull_mask = 1  # ni les voitures ni les personnages (calque 2)
		probe.update_mode = ReflectionProbe.UPDATE_ONCE
		probe.blend_distance = 3.0
		probe.max_distance = 180.0
		add_child(probe)


# --- Sol et routes -------------------------------------------------------------------

func _solid_box(center: Vector3, size: Vector3, yaw := 0.0) -> void:
	var shape := BoxShape3D.new()
	shape.size = size
	var cs := CollisionShape3D.new()
	cs.shape = shape
	cs.position = center
	cs.rotation.y = yaw
	_solid.add_child(cs)


func _block(mat: String, center: Vector3, size: Vector3, yaw := 0.0, solid := true) -> void:
	_mb.box(_mats[mat], center, size, yaw)
	if center.y - size.y * 0.5 < 0.4:
		scenery.footprint_box(center, size, yaw)
	if solid:
		_solid_box(center, size, yaw)


func _surface_quad(mat: String, a: Vector3, b: Vector3, c: Vector3, d: Vector3, collision := "road") -> void:
	_mb.quad(_mats[mat], a, b, c, d)
	if mat != "grass":
		scenery.footprint([a, b, c, d])
	var tris := PackedVector3Array([a, c, b, a, d, c])
	if collision == "road":
		_paved.append_array(tris)
	elif collision == "dirt":
		_dirt.append_array(tris)


func _slab(mat: String, x0: float, x1: float, z0: float, z1: float, y: float, collision := "road") -> void:
	_surface_quad(mat, Vector3(x0, y, z0), Vector3(x0, y, z1), Vector3(x1, y, z1), Vector3(x1, y, z0), collision)


func _commit_surface(tris: PackedVector3Array, group: String) -> void:
	if tris.is_empty():
		return
	var body := StaticBody3D.new()
	body.add_to_group(group)
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(tris)
	var cs := CollisionShape3D.new()
	cs.shape = shape
	body.add_child(cs)
	add_child(body)


func _ground() -> void:
	var body := StaticBody3D.new()
	body.add_to_group("Grass")
	var shape := BoxShape3D.new()
	shape.size = Vector3(440, 2, 340)
	var cs := CollisionShape3D.new()
	cs.shape = shape
	cs.position.y = -1.0
	body.add_child(cs)
	add_child(body)
	_slab("grass", -220, 220, -170, 170, 0.0, "none")


static func resample(points: PackedVector3Array, step: float) -> PackedVector3Array:
	var total := 0.0
	var n := points.size()
	for i in n:
		total += points[i].distance_to(points[(i + 1) % n])
	var count := int(round(total / step))
	var spacing := total / count
	var out := PackedVector3Array()
	var seg := 0
	var walked := 0.0
	var seg_len := points[0].distance_to(points[1])
	for k in count:
		var target := k * spacing
		while walked + seg_len < target:
			walked += seg_len
			seg += 1
			seg_len = points[seg % n].distance_to(points[(seg + 1) % n])
		var t := 0.0 if seg_len < 0.0001 else (target - walked) / seg_len
		out.append(points[seg % n].lerp(points[(seg + 1) % n], t))
	return out


static func smooth_loop(ctrl: Array, step: float) -> PackedVector3Array:
	var dense := PackedVector3Array()
	var n := ctrl.size()
	for i in n:
		var p0: Vector3 = ctrl[(i - 1 + n) % n]
		var p1: Vector3 = ctrl[i]
		var p2: Vector3 = ctrl[(i + 1) % n]
		var p3: Vector3 = ctrl[(i + 2) % n]
		for k in 24:
			dense.append(p1.cubic_interpolate(p2, p0, p3, k / 24.0))
	return resample(dense, step)


func _ribbon(mat: String, points: PackedVector3Array, width: float, y: float, closed: bool, collision := "road") -> void:
	var n := points.size()
	var lefts: Array = []
	var rights: Array = []
	for i in n:
		var prev := points[(i - 1 + n) % n] if closed or i > 0 else points[i]
		var next := points[(i + 1) % n] if closed or i < n - 1 else points[i]
		var right := (next - prev).normalized().cross(Vector3.UP).normalized()
		var p := Vector3(points[i].x, y, points[i].z)
		lefts.append(p - right * width * 0.5)
		rights.append(p + right * width * 0.5)
	for i in (n if closed else n - 1):
		var j := (i + 1) % n
		_surface_quad(mat, lefts[i], rights[i], rights[j], lefts[j], collision)


## Une rue du village, avec le même revêtement que les routes de la région.
func _lane(points: PackedVector3Array, width: float, y: float, closed: bool, style: int) -> void:
	var side := RoadMesh.rights(points, closed)
	var n := points.size()
	for i in (n if closed else n - 1):
		var j := (i + 1) % n
		var w := width * 0.5
		scenery.footprint([points[i] - side[i] * w, points[j] - side[j] * w, points[j] + side[j] * w, points[i] + side[i] * w])
	RoadMesh.build(self, points, width, style, closed, region.road_material(), null, _paved, PackedVector3Array(), {}, y)


func _street(a: Vector3, b: Vector3, width: float, y: float, marked: bool) -> void:
	var count := int(ceil(a.distance_to(b) / 3.0))
	var pts := PackedVector3Array()
	for i in count + 1:
		pts.append(a.lerp(b, float(i) / count))
	_lane(pts, width, y, false, RoadMesh.CENTER if marked else RoadMesh.PLAIN)
	minimap_roads.append([PackedVector2Array([Vector2(a.x, a.z), Vector2(b.x, b.z)]), width])


func _sidewalk(x0: float, x1: float, z0: float, z1: float, curb: String, road := 0.030) -> void:
	streets.sidewalk(x0, x1, z0, z1, curb, road)
	scenery.footprint_box(Vector3((x0 + x1) / 2, 0.04, (z0 + z1) / 2), Vector3(absf(x1 - x0), 0.08, absf(z1 - z0)))
	_surface_quad_collision_only(x0, x1, z0, z1, 0.08)


func _surface_quad_collision_only(x0: float, x1: float, z0: float, z1: float, y: float) -> void:
	var a := Vector3(x0, y, z0)
	var b := Vector3(x0, y, z1)
	var c := Vector3(x1, y, z1)
	var d := Vector3(x1, y, z0)
	_paved.append_array(PackedVector3Array([a, c, b, a, d, c]))


func _roads() -> void:
	race_path = smooth_loop(RING, 3.0)
	_ribbon("shoulder", race_path, 12.6, 0.012, true, "dirt")
	_lane(race_path, 10.0, 0.02, true, RoadMesh.EDGES)
	var best := INF
	for i in race_path.size():
		var d := race_path[i].distance_squared_to(START_POINT)
		if d < best:
			best = d
			start_index = i
	var ring2d := PackedVector2Array()
	for p in race_path:
		ring2d.append(Vector2(p.x, p.z))
	ring2d.append(ring2d[0])
	minimap_roads.append([ring2d, 10.0])

	_street(Vector3(-127, 0, 12), Vector3(127, 0, 12), 8.0, 0.027, true)
	_street(Vector3(-8, 0, -61), Vector3(-8, 0, 87), 8.0, 0.034, true)
	_street(Vector3(-43.5, 0, 52), Vector3(58.5, 0, 52), 7.0, 0.041, false)
	_street(Vector3(-40, 0, 12), Vector3(-40, 0, 52), 7.0, 0.048, false)
	_street(Vector3(55, 0, 12), Vector3(55, 0, 52), 7.0, 0.055, false)

	for seg in [[-124.0, -12.5], [-3.5, 36.0], [46.0, 124.0]]:
		_sidewalk(seg[0], seg[1], 6.2, 7.9, "s")
	for seg in [[-124.0, -44.0], [-36.0, -12.5], [-3.5, 51.0], [59.0, 124.0]]:
		_sidewalk(seg[0], seg[1], 16.1, 17.8, "n")
	for seg in [[-56.0, 7.9], [17.8, 48.2], [56.0, 83.0]]:
		_sidewalk(-13.8, -12.1, maxf(seg[0], -49.4), seg[1], "e", 0.036)    # l'impasse des Tilleuls débouche au-delà
		_sidewalk(-3.9, -2.2, seg[0], seg[1], "o", 0.036)
	for seg in [[-36.4, -12.1], [-3.9, 51.4]]:
		_sidewalk(seg[0], seg[1], 46.8, 48.4, "s", 0.043)
	_sidewalk(-43.5, -12.1, 55.6, 57.2, "n", 0.043)
	_sidewalk(-3.9, 58.5, 55.6, 57.2, "n", 0.043)
	_street_details()

	var corners := [Vector3(-40, 0, 12), Vector3(55, 0, 12), Vector3(55, 0, 52), Vector3(-40, 0, 52)]
	var loop := PackedVector3Array()
	for i in 4:
		var a: Vector3 = corners[i]
		var b: Vector3 = corners[(i + 1) % 4]
		var d := (b - a).normalized()
		loop.append(a + d * 6.0)
		loop.append(b - d * 6.0)
	traffic_path = resample(loop, 3.0)
	walk_paths = [
		PackedVector3Array([Vector3(-35, 0.08, 17), Vector3(20, 0.08, 17), Vector3(50.5, 0.08, 17.2), Vector3(50.5, 0.08, 47.5), Vector3(20, 0.08, 47.6), Vector3(-35, 0.08, 47.6)]),
		PackedVector3Array([Vector3(-110, 0.08, 7.0), Vector3(-60, 0.08, 7.0), Vector3(-18, 0.08, 7.0), Vector3(-60, 0.08, 6.6)]),
		PackedVector3Array([Vector3(3, 0.05, 25.4), Vector3(26, 0.05, 25.4), Vector3(26, 0.05, 39.4), Vector3(3, 0.05, 39.4)]),
	]


func _flat_quad(mat: String, x0: float, x1: float, z0: float, z1: float, y: float) -> void:
	_mb.quad(_mats[mat], Vector3(x0, y, z0), Vector3(x0, y, z1), Vector3(x1, y, z1), Vector3(x1, y, z0))


func _street_details() -> void:
	# Passages piétons près du carrefour
	for k in 8:
		for cx in [-15.2, -0.8]:
			_flat_quad("line", cx - 1.4, cx + 1.4, 8.7 + k * 0.92, 9.15 + k * 0.92, 0.033)
		for cz in [3.6, 20.2]:
			_flat_quad("line", -11.3 + k * 0.92, -10.85 + k * 0.92, cz - 1.4, cz + 1.4, 0.041)
	for x in [-103.0, -77.0, -52.0, -27.0, 17.0, 47.0, 82.0, 108.0]:
		_mb.cylinder(_mats["manhole"], Vector3(x, 0.027, 13.7), 0.32, 0.006, 18)
	for z in [-44.0, -19.0, 34.0, 71.0]:
		_mb.cylinder(_mats["manhole"], Vector3(-6.4, 0.034, z), 0.32, 0.006, 18)


# --- Bâtiments -----------------------------------------------------------------------

## Portes d'entrée du village : [seuil, orientation], pour les livraisons à pied.
var doors: Array = []


func _house(center: Vector3, width: float, depth: float, floors: int, yaw: float, wall: String, shutter: String, sign := "") -> void:
	var h := floors * 2.8 + 0.4
	var size := Vector3(width, h, depth)
	var middle := center + Vector3(0, h / 2, 0)
	if center.y < 0.4:
		scenery.footprint_box(middle, size, yaw)
	_solid_box(middle, size, yaw)
	var ads: int = OLD_ADS.get(Vector2i(roundi(center.x), roundi(center.z)), 0)
	var extra := {"mural": ads, "number": center.z < -20.0 and not Homes.ZONE.has_point(Vector2(center.x, center.z))}
	if sign == "MAIRIE":
		extra.merge({"hall": true, "roof": Shell.SLATE, "roof_tint": Color.WHITE, "layer": Shell.OLD_STONE, "tint": Color(0.95, 0.92, 0.86), "trim": "stone",
			"stone": Color(0.86, 0.80, 0.68), "quoins": true, "cornice": true, "course": true, "door": 2, "leaf": 0, "frames": 0.05, "chimneys": 2, "age": 0.45, "tall": 1.56, "dormers": false})
	elif sign != "":
		extra.merge({"shop": 0 if sign.begins_with("CAFÉ") else 1, "layer": Shell.SMOOTH, "trim": "stone", "quoins": true, "cornice": true, "dormers": false, "tall": 1.45, "age": 0.5})
	houses.add(center, width, depth, floors, yaw, wall, shutter, extra)
	var basis := Basis(Vector3.UP, yaw)
	var columns := maxi(2, int(width / 2.6))
	doors.append([center + basis * Vector3(-width / 2 + width * (columns / 2 + 0.5) / columns, 0.14, depth / 2 + 0.05), yaw])
	for side in [1.0, -1.0]:
		if ads & (1 if side > 0.0 else 2):
			places_image(MURALS[_murals % MURALS.size()], center + basis * Vector3(side * (width / 2 + 0.03), 3.35, 0), Vector2(5.6, 4.08), yaw + side * PI / 2)
			_murals += 1
	if ads == 0 and sign == "" and roundi(absf(center.x)) % 3 == 0:
		# lierre sur un pignon
		var turned := Basis(Vector3.UP, yaw - PI / 2)
		_climb(center - basis * Vector3(width / 2 + 0.02, 0, 0), -basis.x, turned, minf(h, 5.2), depth)
	if extra.has("shop"):
		_shop_front(center, width, depth, yaw, basis, sign)
	elif extra.has("hall"):
		_town_hall(center, depth, h, yaw, basis)


## Enseigne peinte, store banne incliné et lambrequin.
func _shop_front(center: Vector3, width: float, depth: float, yaw: float, basis: Basis, sign: String) -> void:
	var cafe := sign.begins_with("CAFÉ")
	var z := depth / 2
	var w := width * 0.47
	var canvas: Material = _mats["awning_red" if cafe else "awning_green"]
	var at := func(x: float, y: float, out: float) -> Vector3:
		return center + basis * Vector3(x, y, z + out)
	_mb.quad(canvas, at.call(-w, 2.44, 1.45), at.call(w, 2.44, 1.45), at.call(w, 2.96, 0.08), at.call(-w, 2.96, 0.08))
	_mb.quad(canvas, at.call(-w, 2.22, 1.46), at.call(w, 2.22, 1.46), at.call(w, 2.45, 1.45), at.call(-w, 2.45, 1.45))
	_mb.beam(_mats["steel"], at.call(-w, 2.44, 1.44), at.call(w, 2.44, 1.44), 0.04)
	for side in [-1.0, 1.0]:
		_mb.beam(_mats["steel"], at.call(side * (w - 0.06), 2.40, 0.08), at.call(side * (w - 0.06), 2.44, 1.42), 0.03)
	var label := Label3D.new()
	label.text = sign
	label.font_size = 96
	label.pixel_size = 0.0042
	label.outline_size = 0
	label.shaded = true
	label.modulate = Color(0.93, 0.78, 0.45)
	label.double_sided = false
	label.position = center + basis * Vector3(0, 3.26, z + 0.105)
	label.rotation.y = yaw
	add_child(label)
	# lampes en col de cygne au-dessus de l'enseigne
	for x in [-0.30, 0.0, 0.30]:
		var foot: Vector3 = at.call(x * width, 3.62, 0.05)
		var bend: Vector3 = at.call(x * width, 3.72, 0.42)
		_mb.beam(_mats["black"], foot, bend, 0.025)
		_mb.beam(_mats["black"], bend, at.call(x * width, 3.60, 0.50), 0.09)
	if cafe:
		for p in [Vector2(-3.4, 2.3), Vector2(-1.5, 2.6), Vector2(1.9, 2.3), Vector2(3.6, 2.6)]:
			_bistro(center + basis * Vector3(p.x, 0.0, z + p.y), _deco.randf() * TAU)


## Guéridon et deux chaises de terrasse.
func _bistro(at: Vector3, turn: float) -> void:
	at.y = 0.14
	_mb.cylinder(_mats["black"], at, 0.22, 0.03, 10)
	_mb.cylinder(_mats["steel"], at, 0.03, 0.72, 6)
	_mb.cylinder(_mats["trim"], at + Vector3(0, 0.71, 0), 0.32, 0.035, 14)
	_solid_box(at + Vector3(0, 0.4, 0), Vector3(0.5, 0.8, 0.5))
	for side in [0.0, PI]:
		var b := Basis(Vector3.UP, turn + side + _deco.randf_range(-0.25, 0.25))
		var seat := at + b * Vector3(0, 0.45, 0.62)
		var yaw := b.get_euler().y
		_mb.box(_mats["wicker"], seat, Vector3(0.42, 0.035, 0.40), yaw)
		_mb.box(_mats["wicker"], seat + b * Vector3(0, 0.30, 0.20), Vector3(0.40, 0.26, 0.03), yaw)
		for x in [-0.19, 0.19]:
			_mb.beam(_mats["black"], seat + b * Vector3(x, -0.45, -0.18), seat + b * Vector3(x, 0.0, -0.17), 0.025)
			_mb.beam(_mats["black"], seat + b * Vector3(x, -0.45, 0.21), seat + b * Vector3(x, 0.44, 0.20), 0.025)


## Fronton avec horloge, devise et drapeaux.
func _town_hall(center: Vector3, depth: float, h: float, yaw: float, basis: Basis) -> void:
	var z := depth / 2
	var at := func(x: float, y: float, out: float) -> Vector3:
		return center + basis * Vector3(x, y, z + out)
	_solid_box(at.call(0, h / 2, -0.35), Vector3(3.9, h, 0.95), yaw)
	# horloge
	var middle: Vector3 = at.call(0, h + 0.62, 0.14)
	for ring in [["black", 0.56, 0.0], ["white", 0.50, 0.012]]:
		for k in 20:
			var a0 := TAU * k / 20.0
			var a1 := TAU * (k + 1) / 20.0
			var o: Vector3 = middle + basis * Vector3(0, 0, ring[2])
			_mb.tri(_mats[ring[0]], o, o + basis * Vector3(cos(a0), sin(a0), 0) * ring[1], o + basis * Vector3(cos(a1), sin(a1), 0) * ring[1])
	for k in 12:
		var a := TAU * k / 12.0
		_mb.beam(_mats["black"], middle + basis * Vector3(cos(a) * 0.40, sin(a) * 0.40, 0.018), middle + basis * Vector3(cos(a) * 0.46, sin(a) * 0.46, 0.018), 0.022)
	_mb.beam(_mats["black"], middle + Vector3(0, 0, 0) + basis * Vector3(0, 0, 0.025), middle + basis * Vector3(0.22, 0.13, 0.025), 0.035)
	_mb.beam(_mats["black"], middle + basis * Vector3(0, 0, 0.028), middle + basis * Vector3(-0.12, 0.36, 0.028), 0.026)
	for row in [["MAIRIE", 3.415, 0.0032], ["LIBERTÉ · ÉGALITÉ · FRATERNITÉ", 2.80, 0.0020]]:
		var label := Label3D.new()
		label.text = row[0]
		label.font_size = 96
		label.pixel_size = row[2]
		label.outline_size = 0
		label.shaded = true
		label.modulate = Color(0.12, 0.10, 0.09)
		label.double_sided = false
		label.position = at.call(0, row[1], 0.155)
		label.rotation.y = yaw
		add_child(label)
	# deux drapeaux au-dessus de la porte
	for side in [-1.0, 1.0]:
		var root: Vector3 = at.call(side * 0.95, 3.45, 0.14)
		var tip: Vector3 = at.call(side * 1.45, 4.55, 1.05)
		_mb.beam(_mats["wood"], root, tip, 0.035)
		for k in 3:
			var a: Vector3 = root.lerp(tip, 0.45 + 0.18 * k)
			var b: Vector3 = root.lerp(tip, 0.45 + 0.18 * (k + 1))
			var hang := Vector3(0, -0.62, 0) + basis * Vector3(side * 0.05, 0, 0.02 * k)
			var tint: Material = _mats[["blue", "white", "red"][k]]
			_mb.quad(tint, a + hang, b + hang, b, a)
			_mb.quad(tint, b + hang, a + hang, a, b)


## Vigne vierge qui grimpe le long d'un mur.
func _climb(foot: Vector3, out: Vector3, turned: Basis, top: float, depth: float) -> void:
	var from := _deco.randf_range(-0.30, 0.10) * depth
	for k in 34:
		var y := pow(_deco.randf(), 0.75) * top
		var spread := lerpf(0.5, 2.1, y / top)
		var at := foot + turned * Vector3(from + _deco.randf_range(-spread, spread), y, 0) + out * _deco.randf_range(0.05, 0.17)
		var s := _deco.randf_range(0.34, 0.56)
		var roll := _deco.randf() * TAU
		var tilt := out * _deco.randf_range(-0.10, 0.14)
		var r := turned * Vector3(cos(roll), sin(roll), 0) * s + tilt
		var u := turned * Vector3(-sin(roll), cos(roll), 0) * s + tilt
		_mb.quad(_mats["ivy"], at - r - u, at + r - u, at + r + u, at - r + u)


func _village() -> void:
	var walls := ["plaster_cream", "plaster_ochre", "plaster_pink", "plaster_white", "stone"]
	var shutters := ["shutter_blue", "shutter_green", "shutter_red", "shutter_grey"]
	var pick := func(list: Array) -> String:
		return list[_rng.randi() % list.size()]
	# Nord-ouest, le long de la rue principale
	var x := -116.0
	var k := 0
	while x < -24.0:
		var w := _rng.randf_range(8.0, 11.5)
		_house(Vector3(x + w / 2, 0, -0.5), w, 8.5, 2 + _rng.randi() % 2, 0.0, pick.call(walls), pick.call(shutters))
		var gap := _rng.randf_range(0.2, 3.0)
		_front(x, x + w, 3.75, 6.2, w, gap, PAVED[k])
		k += 1
		x += w + gap
	x = -112.0
	while x < -30.0:
		var w := _rng.randf_range(8.0, 12.0)
		_house(Vector3(x + w / 2, 0, -28.0), w, 8.0, 1 + _rng.randi() % 2, 0.0, pick.call(walls), pick.call(shutters))
		x += w + _rng.randf_range(3.0, 9.0)
	# Sud-est, façades tournées vers l'ouest
	for z in [28.0, 41.0, 54.0, 68.0]:
		_house(Vector3(69, 0, z), 10.0, 8.5, 2, -PI / 2, pick.call(walls), pick.call(shutters))
	for p in [Vector3(94, 0, 30), Vector3(108, 0, 46), Vector3(92, 0, 62)]:
		_house(p, 10.0, 8.0, 1 + _rng.randi() % 2, _rng.randf_range(-0.3, 0.3), pick.call(walls), pick.call(shutters))
	# Entre la rue basse et la ligne de course
	for hx in [-30.0, -19.0, 8.0, 20.0, 33.0, 45.0]:
		_house(Vector3(hx, 0, 67), 9.5, 8.0, 1 + _rng.randi() % 2, 0.0, pick.call(walls), pick.call(shutters))


## Sol pavé jusqu'au pied des façades, à la hauteur du trottoir.
func _paving(x0: float, x1: float, z0: float, z1: float) -> void:
	var center := Vector3((x0 + x1) / 2, 0.035, (z0 + z1) / 2)
	var size := Vector3(absf(x1 - x0), 0.08, absf(z1 - z0))
	streets.ground(Shell.SETTS, minf(x0, x1), maxf(x0, x1), minf(z0, z1), maxf(z0, z1), 0.075, Color(1.0, 0.96, 0.90), 0.8)
	scenery.footprint_box(center, size)
	_surface_quad_collision_only(x0, x1, z0, z1, 0.075)


## Pavés en éventail de la place.
func _cobbles(x0: float, x1: float, z0: float, z1: float) -> void:
	streets.ground(Shell.FAN, x0, x1, z0, z1, 0.05, Color(1.0, 0.98, 0.95), 0.7)
	scenery.footprint([Vector3(x0, 0, z0), Vector3(x0, 0, z1), Vector3(x1, 0, z1), Vector3(x1, 0, z0)])
	_surface_quad_collision_only(x0, x1, z0, z1, 0.05)


## Devant une maison de la rue principale : pavés, ou petit jardin derrière un muret.
func _front(x0: float, x1: float, z0: float, z1: float, width: float, gap: float, paved: bool) -> void:
	if paved:
		_paving(x0 - 0.1, x1 + gap, z0, z1)
		_planter(Vector3(x0 + 0.75, 0.08, z0 + 0.4))
		parking.append(Vector2((x0 + x1) * 0.5 + 1.2, z1 - 1.0))
		return
	var columns := maxi(2, int(width / 2.6))
	var door := x0 + width * (columns / 2 + 0.5) / columns
	_paving(door - 0.7, door + 0.7, z0, z1)
	for part in [[x0, door - 0.8], [door + 0.8, x1]]:
		if part[1] - part[0] < 0.9:
			continue
		_low_wall(Vector3(part[0], 0, z1 - 0.2), Vector3(part[1], 0, z1 - 0.2))
		var n := int((part[1] - part[0]) / 1.05)
		for k in n:
			_shrub(Vector3(lerpf(part[0], part[1], (k + 0.5) / n), 0, z0 + _deco.randf_range(0.9, 1.6)), _deco.randf_range(0.42, 0.72))


func _low_wall(a: Vector3, b: Vector3) -> void:
	var middle := (a + b) * 0.5
	var along := b - a
	var turned := absf(along.z) > absf(along.x)
	var size := Vector3(0.26, 0.62, along.length()) if turned else Vector3(along.length(), 0.62, 0.26)
	streets.low_wall(middle + Vector3(0, 0.31, 0), size, Color(1.0, 0.95, 0.86))
	scenery.footprint_box(middle + Vector3(0, 0.31, 0), size)
	_solid_box(middle + Vector3(0, 0.31, 0), size)


## Buisson fleuri ou non, fait de rameaux droits.
func _shrub(at: Vector3, r: float) -> void:
	var bloom := _deco.randf()
	for k in 13:
		var a := _deco.randf() * TAU
		var up := _deco.randf_range(0.25, 1.35)
		var reach := r * sqrt(clampf(1.15 - pow((up - 0.7) / 0.85, 2.0), 0.0, 1.0)) * _deco.randf_range(0.35, 0.85)
		var c := at + Vector3(cos(a) * reach, up * r, sin(a) * reach)
		var turn := a + PI / 2 + _deco.randf_range(-0.7, 0.7)
		var side := Vector3(cos(turn), _deco.randf_range(-0.25, 0.25), sin(turn)) * r * 0.62
		var tall := Vector3(-side.y * 0.6, r * 0.62, 0)
		var mat: Material = _mats["ivy"]
		if bloom < 0.35 and k % 4 == 0:
			mat = _mats["flower_red" if bloom < 0.18 else "flower_pink"]
		_mb.quad(mat, c - side - tall, c + side - tall, c + side + tall, c - side + tall)


## Bac à fleurs en bois.
func _planter(at: Vector3) -> void:
	_block("wood", at + Vector3(0, 0.22, 0), Vector3(1.1, 0.44, 0.45))
	for k in 6:
		var x := -0.42 + 0.17 * k
		var turn := _deco.randf_range(-0.8, 0.8)
		var side := Vector3(cos(turn), 0, sin(turn)) * 0.24
		var foot := at + Vector3(x, 0.40, _deco.randf_range(-0.08, 0.08))
		var up := Vector3(0, _deco.randf_range(0.36, 0.48), 0)
		_mb.quad(_mats["flower_red" if k % 2 == 0 else "flower_pink"], foot - side, foot + side, foot + side + up, foot - side + up)


func _square() -> void:
	scenery.footprint_box(Vector3(18, 0, -4), Vector3(9.4, 0.1, 6.4))       # la dalle du chantier (job_yard.gd)
	_cobbles(-2.0, 34.0, 18.2, 46.6)
	_house(Vector3(43, 0, 32), 14.0, 9.0, 2, -PI / 2, "stone", "shutter_blue", "MAIRIE")
	_house(Vector3(-24, 0, 25), 10.0, 8.0, 2, PI / 2, "plaster_ochre", "shutter_red", "CAFÉ DE LA PLACE")
	_house(Vector3(-24, 0, 39), 10.0, 8.0, 2, PI / 2, "plaster_white", "shutter_green", "BOULANGERIE")
	_paving(-20.0, -13.8, 17.8, 45.4)
	_cobbles(34.0, 38.5, 24.0, 40.0)
	_sidewalk(58.8, 60.4, 18.4, 74.0, "o", 0.050)
	for z in [28.0, 41.0, 54.0, 68.0]:
		_paving(60.4, 64.75, z - 2.0, z + 2.0)
		_low_wall(Vector3(60.7, 0, z + 2.3), Vector3(60.7, 0, z + 6.0))
		_low_wall(Vector3(60.7, 0, z - 5.0), Vector3(60.7, 0, z - 2.3))
		for k in 3:
			_shrub(Vector3(61.6 + _deco.randf() * 0.4, 0, z + 2.9 + k * 1.1), _deco.randf_range(0.45, 0.65))
	# Drapeau
	_block("steel", Vector3(36.5, 2.8, 25), Vector3(0.08, 5.6, 0.08), 0.0, false)
	for i in 3:
		_mb.box(_mats[["blue", "white", "red"][i]], Vector3(36.5, 5.2, 25.3 + i * 0.45), Vector3(0.03, 0.85, 0.45))
	# Fontaine
	var c := Vector3(14, 0, 32)
	_mb.cylinder(_mats["stone"], c, 3.0, 0.55, 24)
	_mb.cylinder(_mats["water"], c + Vector3(0, 0.56, 0), 2.6, 0.02, 24)
	_mb.cylinder(_mats["stone"], c, 0.45, 1.9, 12)
	_mb.cylinder(_mats["stone"], c + Vector3(0, 1.9, 0), 1.0, 0.2, 16)
	_solid_box(c + Vector3(0, 0.45, 0), Vector3(5.0, 0.9, 5.0), PI / 4)
	for b in [Vector3(7, 0.05, 24), Vector3(22, 0.05, 24), Vector3(7, 0.05, 41), Vector3(22, 0.05, 41)]:
		scenery.prop("painted_wooden_bench", b, 0.0 if b.z < 32.0 else PI, Vector3.ZERO, 1.35, true)


## Affiche peinte directement sur un mur.
func places_image(id: String, at: Vector3, size: Vector2, yaw: float) -> MeshInstance3D:
	if not _mural_mats.has(id):
		var m := StandardMaterial3D.new()
		m.albedo_texture = load("res://assets/panneaux/%s.png" % id)
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.roughness = 0.95
		m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		_mural_mats[id] = m
	var quad := QuadMesh.new()
	quad.size = size
	var mi := MeshInstance3D.new()
	mi.mesh = quad
	mi.material_override = _mural_mats[id]
	mi.position = at
	mi.rotation.y = yaw
	mi.visibility_range_end = 260.0
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi


func _sign_text(text: String, pos: Vector3, yaw: float, size := 0.01, color := Color(1.0, 0.85, 0.35)) -> void:
	var label := Label3D.new()
	label.text = text
	label.font_size = 96
	label.pixel_size = size
	label.outline_size = 20
	label.modulate = color
	label.double_sided = false
	label.position = pos
	label.rotation.y = yaw
	add_child(label)


func _garage() -> void:
	_slab("concrete", -96, -64, 26, 46, 0.045)
	_slab("concrete", -100, -60, 46, 66, 0.035)
	_slab("asphalt", -84, -76, 66, 86, 0.03)
	minimap_roads.append([PackedVector2Array([Vector2(-80, 66), Vector2(-80, 86)]), 8.0])
	_block("brick", Vector3(-80, 2.6, 25.8), Vector3(32.4, 5.2, 0.4))
	_block("brick", Vector3(-96, 2.6, 36), Vector3(0.4, 5.2, 20))
	_block("brick", Vector3(-64, 2.6, 36), Vector3(0.4, 5.2, 20))
	for px in [-95.6, -80.0, -64.4]:
		_block("brick", Vector3(px, 2.1, 46), Vector3(0.8, 4.2, 0.8))
	places_image("mur_marcel", Vector3(-76.5, 2.75, 25.58), Vector2(11.0, 4.6), PI)
	for lx in [-91.5, -66.5]:
		_climb(Vector3(lx, 0, 25.6), Vector3(0, 0, -1), Basis(Vector3.UP, PI), 4.6, 9.0)
	_block("metal", Vector3(-80, 4.75, 46), Vector3(32.4, 1.1, 0.5), 0.0, false)
	_block("metal", Vector3(-80, 5.35, 35.9), Vector3(32.8, 0.18, 20.8), 0.0, false)
	_sign_text("GARAGE MARCEL", Vector3(-80, 4.75, 46.3), 0.0, 0.011)
	# Intérieur peint en clair avec une bande bleue, comme un vrai atelier
	for wall in [[Vector3(-80, 0, 26.02), Vector3(31.6, 0, 0.04)], [Vector3(-95.78, 0, 36), Vector3(0.04, 0, 19.6)],
			[Vector3(-64.22, 0, 36), Vector3(0.04, 0, 19.6)]]:
		var at: Vector3 = wall[0]
		var flat: Vector3 = wall[1]
		_mb.box(_mats["workshop_wall"], at + Vector3(0, 3.2, 0), flat + Vector3(0, 4.0, 0))
		_mb.box(_mats["workshop_band"], at + Vector3(0, 0.6, 0), flat + Vector3(0, 1.2, 0))
	# Plafond et néons de l'atelier
	_block("ceiling", Vector3(-80, 5.22, 35.9), Vector3(31.8, 0.04, 19.8), 0.0, false)
	for lx in [-88.0, -72.0]:
		for lz in [31.5, 41.0]:
			_mb.box(_mats["neon"], Vector3(lx, 5.16, lz), Vector3(2.4, 0.06, 0.3))
			var lamp := OmniLight3D.new()
			lamp.position = Vector3(lx, 4.5, lz)
			lamp.omni_range = 11.0
			lamp.light_energy = 1.9
			lamp.light_color = Color(0.95, 0.97, 1.0)
			add_child(lamp)
	# Établi, armoire à outils, pont élévateur
	_block("wood", Vector3(-70, 0.9, 27.3), Vector3(7.0, 0.12, 1.1), 0.0, false)
	_solid_box(Vector3(-70, 0.5, 27.3), Vector3(7.0, 0.9, 1.1))
	for lx in [-73.2, -70.0, -66.8]:
		_mb.box(_mats["steel"], Vector3(lx, 0.44, 27.3), Vector3(0.1, 0.88, 0.9))
	_block("red", Vector3(-65.0, 0.75, 31), Vector3(0.9, 1.5, 2.2))
	for lift_x in [-76.0, -69.8]:
		_block("yellow", Vector3(lift_x, 1.6, 38), Vector3(0.3, 3.2, 0.3))
	# Cabine de peinture
	_slab("sidewalk", -94.5, -83, 28, 41, 0.052)
	for pz in [28.0, 41.0]:
		for px in [-94.5, -83.0]:
			_block("steel", Vector3(px, 1.6, pz), Vector3(0.12, 3.2, 0.12), 0.0, false)
	for tools: Node3D in [scenery.prop("tool_cart", Vector3(-66.4, 0.045, 33.6), -PI / 2 + 0.2, Vector3.ZERO, 1.0, true),
			scenery.prop("metal_tool_chest", Vector3(-71.6, 0.96, 27.35))]:
		for part: MeshInstance3D in tools.find_children("*", "MeshInstance3D", true, false):
			# 40 000 triangles à eux deux : simplifiés plus tôt, et leur ombre est peinte au sol (sous ce toit, le soleil ne les touche pas)
			part.lod_bias = 0.35
			part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	scenery.prop("bench_vice_01", Vector3(-68.1, 1.05, 27.55), PI)
	scenery.prop("Barrel_01", Vector3(-62.9, 0.0, 47.3), 1.0, Vector3.ZERO, 1.0, true)
	scenery.prop("barrel_03", Vector3(-62.2, 0.0, 46.6), 2.0, Vector3.ZERO, 1.0, true)
	# Tout le reste (étagères, pneus, affiches, taches du sol) tient en un seul maillage
	add_child(GarageDecor.new())
	for solid: Array in GarageDecor.SOLIDS:
		_solid_box(solid[0], solid[1])


## Le stade municipal, à la place de l'ancienne casse : pelouse tondue en bandes, buts, tribune, vestiaires.
func _stadium() -> void:
	_deco.state = -475613024211093025        # la position des caisses ne dépend pas du détail des maisons
	var x0 := 17.0
	var x1 := 101.0
	var z0 := -49.0
	var z1 := -7.0
	for i in 12:
		var a := lerpf(x0, x1, i / 12.0)
		_slab("pitch_a" if i % 2 == 0 else "pitch_b", a, lerpf(x0, x1, (i + 1) / 12.0), z0, z1, 0.016, "dirt")
	_slab("gravel", 14, 105, z1, -2, 0.014, "dirt")
	_slab("gravel", 36, 46, -2, 8.4, 0.022, "dirt")
	var c := Vector3((x0 + x1) * 0.5, 0.022, (z0 + z1) * 0.5)
	var stripe := func(ax: float, bx: float, az: float, bz: float) -> void: _flat_quad("line", ax, bx, az, bz, 0.022)
	var gx0 := x0 + 3.0
	var gx1 := x1 - 3.0
	var gz0 := z0 + 2.5
	var gz1 := z1 - 2.5
	for z: float in [gz0, gz1]:
		stripe.call(gx0, gx1, z - 0.06, z + 0.06)
	for x: float in [gx0, c.x, gx1]:
		stripe.call(x - 0.06, x + 0.06, gz0, gz1)
	for side: float in [-1.0, 1.0]:
		var goal := gx0 if side < 0.0 else gx1
		for box: Array in [[11.0, 13.0], [4.0, 6.5]]:          # surfaces de réparation et de but
			var edge := goal - side * float(box[0])
			stripe.call(edge - 0.06, edge + 0.06, c.z - box[1], c.z + box[1])
			for z: float in [c.z - float(box[1]), c.z + float(box[1])]:
				stripe.call(minf(goal, edge), maxf(goal, edge), z - 0.06, z + 0.06)
		for z: float in [-3.66, 3.66]:
			_block("white", Vector3(goal, 1.22, c.z + z), Vector3(0.12, 2.44, 0.12))
			_mb.beam(_mats["steel"], Vector3(goal, 2.40, c.z + z), Vector3(goal + side * 1.9, 0.05, c.z + z), 0.05)
		_block("white", Vector3(goal, 2.44, c.z), Vector3(0.12, 0.12, 7.44), 0.0, false)
		_mb.beam(_mats["steel"], Vector3(goal + side * 1.9, 0.05, c.z - 3.66), Vector3(goal + side * 1.9, 0.05, c.z + 3.66), 0.05)
	for k in 40:                                          # rond central
		var a := TAU * k / 40.0
		var b := TAU * (k + 1) / 40.0
		var p := Vector3(cos(a), 0, sin(a))
		var q := Vector3(cos(b), 0, sin(b))
		_mb.quad(_mats["line"], c + p * 7.44, c + p * 7.56, c + q * 7.56, c + q * 7.44)
	# main courante autour du terrain, ouverte côté rue
	for run: Array in [[Vector3(14, 0, -52), Vector3(105, 0, -52)], [Vector3(105, 0, -52), Vector3(105, 0, -2)], [Vector3(14, 0, -52), Vector3(14, 0, -2)],
			[Vector3(14, 0, -2), Vector3(36, 0, -2)], [Vector3(46, 0, -2), Vector3(105, 0, -2)]]:
		var a: Vector3 = run[0]
		var b: Vector3 = run[1]
		var count := int(a.distance_to(b) / 3.0)
		for i in count + 1:
			_mb.box(_mats["white"], a.lerp(b, float(i) / count) + Vector3(0, 0.5, 0), Vector3(0.07, 1.0, 0.07))
		_mb.beam(_mats["white"], a + Vector3(0, 1.0, 0), b + Vector3(0, 1.0, 0), 0.07)
		_solid_box((a + b) * 0.5 + Vector3(0, 0.55, 0), Vector3(a.distance_to(b), 1.1, 0.12), atan2(-(b.z - a.z), b.x - a.x))
	# vestiaires et petite tribune, le long de la rue
	_block("plaster_white", Vector3(25, 1.5, -4.6), Vector3(14, 3.0, 4.2))
	_block("roof", Vector3(25, 3.1, -4.6), Vector3(14.8, 0.22, 5.0), 0.0, false)
	for x: float in [20.6, 25.0, 29.4]:
		_mb.box(_mats["frame"], Vector3(x, 1.07, -2.49), Vector3(1.05, 2.14, 0.06))
		_mb.box(_mats["steel"], Vector3(x, 1.04, -2.46), Vector3(0.93, 2.04, 0.06))
		_mb.box(_mats["black"], Vector3(x + 0.36, 1.02, -2.41), Vector3(0.13, 0.03, 0.05))
	_sign_text("STADE MUNICIPAL", Vector3(25, 2.62, -2.44), 0.0, 0.0046, Color(0.10, 0.13, 0.22))
	for step_ in 3:
		_block("concrete", Vector3(66, 0.22 + step_ * 0.22, -5.9 + step_ * 0.85), Vector3(30, 0.44 + step_ * 0.44, 0.85))
	for k in 6:
		_block("steel", Vector3(52.0 + k * 5.6, 1.9, -3.0), Vector3(0.12, 3.8, 0.12), 0.0, false)
	_mb.box(_mats["metal"], Vector3(66, 3.75, -4.4), Vector3(30.6, 0.10, 4.0))
	for z: float in [-50.4, -3.6]:
		for x: float in [15.6, 103.4]:
			_block("zinc", Vector3(x, 6.0, z), Vector3(0.22, 12.0, 0.22))
			_mb.box(_mats["steel"], Vector3(x, 12.0, z), Vector3(1.8, 0.9, 0.25), atan2(c.x - x, c.z - z))
	_rng.state = 5512854937075994309          # la suite (les arbres) ne dépend pas de ce qu'il y a ici


func _start_area() -> void:
	_slab("asphalt", -46, -26, 95, 104, 0.03)
	var z0 := 85.0
	for i in 20:
		for k in 2:
			var mat := "white" if (i + k) % 2 == 0 else "black"
			var x := -30.0 + k * 0.5
			_mb.quad(_mats[mat], Vector3(x, 0.028, z0 + i * 0.5), Vector3(x, 0.028, z0 + i * 0.5 + 0.5), Vector3(x + 0.5, 0.028, z0 + i * 0.5 + 0.5), Vector3(x + 0.5, 0.028, z0 + i * 0.5))
	for pz in [84.3, 95.7]:
		_block("steel", Vector3(-29.5, 2.7, pz), Vector3(0.3, 5.4, 0.3))
	_block("red", Vector3(-29.5, 5.2, 90), Vector3(0.25, 0.9, 11.6), 0.0, false)
	_sign_text("DÉPART · ARRIVÉE", Vector3(-29.66, 5.2, 90), -PI / 2, 0.007, Color.WHITE)
	_sign_text("DÉPART · ARRIVÉE", Vector3(-29.34, 5.2, 90), PI / 2, 0.007, Color.WHITE)
	for i in 9:
		_mb.cylinder(_mats["yellow"], Vector3(-58.0 + i * 5.0, 0, 105.0), 0.3, 0.9, 10)
		_solid_box(Vector3(-58.0 + i * 5.0, 0.45, 105.0), Vector3(0.6, 0.9, 0.6))


# --- Décor ----------------------------------------------------------------------------

func _trees() -> void:
	# Rangée de peupliers le long de la ligne droite, comme sur nos routes de campagne
	var x := -112.0
	while x < 100.0:
		if x < -60.0 or x > 0.0:
			scenery.tree("poplar", Vector3(x, 0, 108), _rng.randf_range(0.85, 1.15))
		x += 9.0
	x = -104.0
	while x < -20.0:
		_tree(_some_tree(), Vector3(x, 0, -42), _rng.randf_range(0.8, 1.1))
		x += 17.0
	for z in [28.0, 44.0, 60.0, 74.0, -10.0, -30.0, -50.0]:
		scenery.tree(_some_tree(), Vector3(-118, 0, z), _rng.randf_range(0.9, 1.25))
		scenery.tree(_some_tree(), Vector3(118, 0, z), _rng.randf_range(0.9, 1.25))
	for p in [Vector3(-55, 0, 30), Vector3(-52, 0, 42), Vector3(-57, 0, 72), Vector3(-45, 0, 76), Vector3(-108, 0, 34),
			Vector3(-110, 0, 58), Vector3(-30, 0, -50), Vector3(30, 0, 20), Vector3(30, 0, 44), Vector3(84, 0, 76), Vector3(115, 0, 24)]:
		_tree(_some_tree(), p, _rng.randf_range(0.85, 1.15))
	# Vergers derrière les maisons
	for p in [Vector3(-101, 0, -17), Vector3(-72, 0, -16.5), Vector3(-47, 0, -18)]:
		scenery.tree("tree_b", p, _rng.randf_range(0.6, 0.75))
	for i in 46:
		var a := TAU * i / 46.0 + _rng.randf_range(-0.05, 0.05)
		var p := Vector3(cos(a) * _rng.randf_range(160, 195), 0, sin(a) * _rng.randf_range(122, 150))
		scenery.tree(_some_tree(), p, _rng.randf_range(1.2, 1.7))
	# Haies des jardins
	for run in [[Vector3(-116, 0, -13.5), Vector3(-82, 0, -13.5)], [Vector3(-76, 0, -13.5), Vector3(-46, 0, -13.5)],
			[Vector3(-41, 0, -13.5), Vector3(-19, 0, -13.5)], [Vector3(74.5, 0, 34.5), Vector3(83, 0, 34.5)],
			[Vector3(74.5, 0, 47.5), Vector3(83, 0, 47.5)], [Vector3(74.5, 0, 61), Vector3(83, 0, 61)],
			[Vector3(-35, 0, 74), Vector3(-13, 0, 74)], [Vector3(3, 0, 74), Vector3(51, 0, 74)]]:
		scenery.hedge(run[0], run[1])
	scenery.prop("covered_car", Vector3(100.5, 0, 37.5), 0.35, Vector3.ZERO, 1.0, true)


## Un arbre du village, sauf sur les parcelles de l'impasse.
func _tree(kind: String, at: Vector3, size: float) -> void:
	if not Homes.ZONE.has_point(Vector2(at.x, at.z)):
		scenery.tree(kind, at, size)


func _some_tree() -> String:
	return "tree_a" if _rng.randf() < 0.6 else "tree_b"


func _lamps() -> void:
	var positions: Array = []
	var x := -115.0
	while x <= 115.0:
		if absf(x + 8.0) > 8.0 and absf(x - 41.0) > 8.0:
			positions.append([Vector3(x, 0, 6.6), 0.0])
		x += 23.0
	for z in [-40.0, -16.0, 30.0, 64.0]:
		positions.append([Vector3(-2.7, 0, z), -PI / 2])
	for entry in positions:
		_lamp_post(entry[0], entry[1])


func _lamp_post(p: Vector3, yaw: float) -> void:
	var basis := Basis(Vector3.UP, yaw)
	_mb.cylinder(_mats["zinc"], p, 0.13, 0.45, 10)
	_mb.cylinder(_mats["steel"], p, 0.07, 4.6, 8)
	_mb.box(_mats["lamp_glass"], p + Vector3(0, 4.42, 0) + basis * Vector3(0, 0, 0.9), Vector3(0.22, 0.05, 0.34), yaw)
	_mb.box(_mats["steel"], p + Vector3(0, 4.55, 0) + basis * Vector3(0, 0, 0.45), Vector3(0.08, 0.08, 0.95), yaw)
	_mb.box(_mats["black"], p + Vector3(0, 4.5, 0) + basis * Vector3(0, 0, 0.9), Vector3(0.3, 0.14, 0.45), yaw)
	_solid_box(p + Vector3(0, 1.5, 0), Vector3(0.18, 3.0, 0.18))
	lamp_heads.append([p + Vector3(0, 4.36, 0) + basis * Vector3(0, 0, 0.9), 15.0])


## Poteaux électriques et leurs fils, le long de la boucle.
func _poles() -> void:
	var west: Array = []
	for i in 7:
		west.append(Vector3(-139, 0, -66.0 + i * 22.0))
	var south_a: Array = []
	for i in 4:
		south_a.append(Vector3(-118.0 + i * 24.0, 0, 99.5))
	var south_b: Array = []
	for i in 5:
		south_b.append(Vector3(-2.0 + i * 24.0, 0, 99.5))
	for line: Array in [west, south_a, south_b]:
		for i in line.size():
			var p: Vector3 = line[i]
			var along: Vector3 = (line[mini(i + 1, line.size() - 1)] - line[maxi(i - 1, 0)]).normalized()
			var side := along.cross(Vector3.UP).normalized()
			_mb.cylinder(_mats["pole"], p, 0.13, 7.4, 8)
			_solid_box(p + Vector3(0, 1.5, 0), Vector3(0.28, 3.0, 0.28))
			_mb.beam(_mats["pole"], p + Vector3(0, 7.1, 0) - side * 0.55, p + Vector3(0, 7.1, 0) + side * 0.55, 0.09)
			if i + 1 == line.size():
				continue
			for off in [-0.45, 0.45]:
				var from: Vector3 = p + Vector3(0, 7.18, 0) + side * off
				var to: Vector3 = line[i + 1] + Vector3(0, 7.18, 0) + side * off
				var last := from
				for k in range(1, 9):
					var f := k / 8.0
					var at := from.lerp(to, f) - Vector3(0, 1.6 * f * (1.0 - f), 0)
					_mb.beam(_mats["black"], last, at, 0.018)
					last = at


## Altitude du sol à cet endroit (chaussée comprise), mesurée par la physique.
func ground_at(x: float, z: float) -> float:
	var from := region.height(x, z) + 6.0
	var query := PhysicsRayQueryParameters3D.create(Vector3(x, from, z), Vector3(x, from - 14.0, z), 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	return hit.position.y if hit else region.height(x, z)

class_name Rehearsal
## Draws one of everything that can appear in a fight, so the graphics card has it ready. Otherwise the game stops for a
## moment the first time each is seen. Play it once, behind the black screen: anything new that fights, drops or stands in
## a world belongs in here too.

const FRAMES := 4  # it takes this many to be sure all are drawn
const DARK := 0.5  # as in a world, where the lantern casts shadows
const GroundAura := preload("res://combat/ground_aura.gd")
const CHIP := Vector3(0, 0, -2)  # from the player: where the shots are, clear of the monsters

static var _kept: Array[Material] = []  # what they were drawn with: Godot drops a shader nothing uses, and makes it again (10 ms) for the next

static func play(world: World, normal: MonsterGrade, skin: MonsterSkin) -> void:
	var still := Node3D.new()  # on it nothing moves, bites or ends by itself
	still.process_mode = Node.PROCESS_MODE_DISABLED
	still.position = world.player.position
	var moving := Node3D.new()  # particles only start if they run
	world.add_child(still)
	world.add_child(moving)
	world.light(DARK, World.HOME_REACH, Color.WHITE, Color.WHITE)

	var spot := Vector3(-4, 0, 2)
	for kind: PackedScene in [World.SPIDER, World.BUG, World.SCORPION, World.TANK]:
		for look: MonsterSkin in [null, skin]:
			for fading in [0.0, 0.5]:  # dying
				var monster: Monster = kind.instantiate()
				monster.world = world
				monster.grade = normal
				monster.skin = look
				monster.position = spot
				still.add_child(monster)
				for mesh: MeshInstance3D in monster.meshes:
					mesh.transparency = fading
				spot += Vector3(0.5, 0, 0)
	for fading in [0.0, 0.5]:
		var boss: Insolitus = World.INSOLITUS.instantiate()
		boss.world = world
		boss.grade = World.INSOLITUS_GRADE
		still.add_child(boss)
		for mesh: MeshInstance3D in boss.meshes:
			mesh.transparency = fading
	for scene: PackedScene in [World.CHEST, World.BARREL, World.CRATE, World.LAMP_POST, World.HEARTH, World.NPC]:
		var prop := scene.instantiate()
		still.add_child(prop)
		if prop is Interactable:
			prop.hovered = true
	for state in [QuestMarker.State.NEW, QuestMarker.State.UNDERWAY]:
		var marker: QuestMarker = World.QUEST_MARKER.instantiate()
		marker.state = state
		still.add_child(marker)
	for frame in [0, World.TREE_TURNS]:
		still.add_child(world.new_tree(frame))

	for item: ItemData in Inventory.all_items() + Stats.load_all("res://quests/items/"):
		var pickup: Pickup = World.PICKUP.instantiate()
		pickup.item = item
		pickup.player = world.player
		still.add_child(pickup)
		if item.beams or item is PartData:
			pickup.add_beam()

	for element: StringName in Bolt.COLORS:
		var bolt := _bolt(world, still)
		bolt.element = element
		bolt.fire(still.position + CHIP, still.position + CHIP, 1.0)
		Puff.burst(moving, still.position, Puff.SPARKS, element)
	var shell := _bolt(world, still)
	shell.hit_player = func(_from: Vector3): pass
	shell.fire(still.position + CHIP, still.position + CHIP, 1.0)
	Puff.burst(moving, still.position, Puff.SHARDS, &"frost")
	still.add_child(World.METEOR.instantiate())
	still.add_child(World.EXPLOSION.instantiate())
	for element: StringName in RingWave.LOOKS:
		var wave := RingWave.new()
		wave.element = element
		still.add_child(wave)
	still.add_child(ShockDome.new())
	for element: StringName in FloorMark.GLOWS:
		FloorMark.leave(still, Vector3.ZERO, 1.0, element)
	StrikeMark.warn(still, Vector3.ZERO, 1.0, 1.0)
	var arc := Lightning.new()
	arc.to = Vector3.UP * 3.0
	still.add_child(arc)
	arc.zig()
	still.add_child(GroundAura.new())
	still.add_child(World.ClickMarker.new())
	var label := World.FloatingText.new()
	label.text = "+0123456789 XP"
	still.add_child(label)

	for i in FRAMES:
		await world.get_tree().process_frame
	_keep(still)
	_keep(moving)
	still.queue_free()
	moving.queue_free()
	world.apply_home_mood()

static func _keep(under: Node) -> void:
	for mesh: MeshInstance3D in under.find_children("*", "MeshInstance3D", true, false):
		for i in mesh.get_surface_override_material_count():
			_kept.append(mesh.get_active_material(i))
		_kept.append(mesh.material_overlay)

static func _bolt(world: World, onto: Node3D) -> Bolt:
	var bolt: Bolt = World.BOLT.instantiate()
	bolt.world = world
	onto.add_child(bolt)
	return bolt

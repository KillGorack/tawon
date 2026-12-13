class_name ArcFork
extends Node
## Arc Fork: an arc to the first monster, then from each monster hit two arcs to the nearest monsters
## not hit yet within `reach`, one hop after another, until `jumps` are used up or none are near.
## Each hop does FALLOFF of the one before. Frees itself when done.

const FALLOFF := 0.85     # damage of each hop, of the one before
const HOP_SECONDS := 0.08  # between hops, so the split can be seen
const SPLIT := 2

var damage := 8.0
var jumps := 3
var reach := 350.0
var element := &"lightning"
var added := {}
var monsters: Array  # to pick from
var layer: Node      # where the arcs are drawn

var _hit := {}

func start(from: Vector2, first: Node2D) -> void:
	var hops := [[from, first]]  # [from point, monster] this hop
	var hit_damage := damage
	while not hops.is_empty():
		var next := []
		for hop in hops:
			var monster: Node2D = hop[1]
			if not is_instance_valid(monster):
				continue
			_hit[monster] = true
			_arc(hop[0], monster)
			var at := _body(monster)
			monster.hit(hit_damage, 0.0, 0.0, element, added)
			for target in _nearest(at):
				if jumps <= 0:
					break
				jumps -= 1
				_hit[target] = true  # taken: the other branches pick someone else
				next.append([at, target])
		hops = next
		hit_damage *= FALLOFF
		if not hops.is_empty():
			await get_tree().create_timer(HOP_SECONDS).timeout
	queue_free()

# Up to SPLIT monsters not hit yet within reach of `at`, nearest first
func _nearest(at: Vector2) -> Array:
	var near := monsters.filter(func(m): return is_instance_valid(m) and not _hit.has(m) and m.is_physics_processing() \
		and _body(m).distance_to(at) <= reach)
	near.sort_custom(func(a, b): return _body(a).distance_to(at) < _body(b).distance_to(at))
	return near.slice(0, SPLIT)

func _body(monster: Node2D) -> Vector2:
	return monster.position + monster.sprite.position

func _arc(from: Vector2, monster: Node2D) -> void:
	var bolt := LightningBolt.new()
	bolt.position = _body(monster)
	bolt.from = from - bolt.position
	bolt.ground_flash = false
	layer.add_child(bolt)

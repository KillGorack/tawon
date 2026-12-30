class_name ArcFork
extends Node
## Arc Recursion: an arc to the first target (a monster, barrel or crate), then from each hit two arcs to the nearest not hit yet
## within `reach`, one hop after another, until `jumps` are used up or none are near.
## Each hop does FALLOFF of the one before. Frees itself when done.

const FALLOFF := 0.85     # damage of each hop, of the one before
const HOP_SECONDS := 0.08  # between hops, so the split can be seen
const SPLIT := 2

var damage := 8.0
var jumps := 3
var reach := 5.5  # metres
var element := &"lightning"
var added := {}
var world: World

var _hit := {}

func start(from: Vector3, first: Node3D) -> void:
	var hops := [[from, first]]  # [from point, target] this hop
	var hit_damage := damage
	while not hops.is_empty():
		var next := []
		for hop in hops:
			var struck = hop[1]  # untyped: it may have been freed since the last hop
			if not is_instance_valid(struck):
				continue
			_hit[struck] = true
			var at := World.body(struck)
			world.arc(hop[0], at)
			struck.hit(hit_damage, 0.0, 0.0, element, added)
			for target in _nearest(at):
				if jumps <= 0:
					break
				jumps -= 1
				_hit[target] = true  # taken: the other branches pick someone else
				next.append([at, target])
		hops = next
		hit_damage *= FALLOFF
		if not hops.is_empty():
			await get_tree().create_timer(HOP_SECONDS, false).timeout
			if not is_inside_tree():  # its world was left meanwhile
				return
	queue_free()

# Up to SPLIT targets not hit yet within reach of `at`, nearest first
func _nearest(at: Vector3) -> Array:
	var near := get_tree().get_nodes_in_group(&"targets").filter(func(m): return not _hit.has(m) and World.body(m).distance_to(at) <= reach)
	near.sort_custom(func(a, b): return World.body(a).distance_to(at) < World.body(b).distance_to(at))
	return near.slice(0, SPLIT)

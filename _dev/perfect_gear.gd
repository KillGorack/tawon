extends SceneTree
## Finds the gear that does the most damage, and writes it as a page with the parts' pictures: _dev/perfect_gear.html.
## Not part of the game. It reads a character's save and never writes one.
##
##   godot --headless --path . -s _dev/perfect_gear.gd
##   godot --headless --path . -s _dev/perfect_gear.gd -- character=2 weapon=fireball
##
## character  the folder in user://characters/ whose skill points are used; without it, the one last played
## weapon     a weapon id (fireball, napalm, ...) or "shot"; without it, the attack that character has selected.
##            One not learned yet counts as 10 points in it and in its element's Genius
##
## Every part is at item level LEVEL with the best roll of each stat, so only which stats go where is left to find.
## Each start picks random parts, then keeps making the best swap until none helps; the best start is then tried with
## every two swaps at once. All numbers come from the game's own code (Inventory, Stats), so they follow any change to it.

const LEVEL := 300  # item level: every affix is full grown here (AffixData.max_level)
const STARTS := 12
const OUT := "res://_dev/perfect_gear.html"
const DEPTHS := [225, 250, 275, 300, 350, 400, 500]  # where the boss's health is compared
const BOSS := preload("res://monsters/grades/insolitus.tres")

var stats: Node
var inventory: Node
var weapon: WeaponSettings
var parts := []    # PartData per body slot
var gems := []     # per body slot, the gem that adds damage there (all sockets), or null
var options := []  # per body slot, every part worth trying (rolls)

func _initialize() -> void:
	await process_frame  # the autoloads have loaded their files by then
	stats = root.get_node("Stats")
	inventory = root.get_node("Inventory")
	var args := {character = "", weapon = ""}
	for arg in OS.get_cmdline_user_args():
		if not args.has(arg.get_slice("=", 0)):
			return _stop("Unknown option: " + arg)
		args[arg.get_slice("=", 0)] = arg.get_slice("=", 1)
	var id: String = args.character if args.character != "" else root.get_node("Characters").current
	var folder := "user://characters/%s/" % id
	if id == "" or not FileAccess.file_exists(folder + "progress.cfg"):
		return _stop("No character " + id)
	stats.save_path = folder + "progress.cfg"
	inventory.save_path = folder + "inventory.cfg"
	stats.load_saved()
	inventory.load_saved()
	stats.save_path = ""  # nothing can save from here on
	inventory.save_path = ""

	weapon = stats.selected_weapon()
	if args.weapon != "":
		var at: int = stats.weapons.find_custom(func(w): return w.id == (&"" if args.weapon == "shot" else StringName(args.weapon)))
		if at < 0:
			return _stop("No weapon " + args.weapon)
		weapon = stats.weapons[at]
	if weapon.kind == WeaponSettings.Kind.CHARGE:
		return _stop("%s is let go once, it has no damage a second: add -- weapon=arc_fork, or another attack" % weapon.display_name)
	var assumed: bool = weapon.id != &"" and not stats.knows(weapon.id)
	if assumed:
		for skill in [weapon.id, StringName(weapon.element + "_genius")]:
			stats._levels[skill] = maxi(stats._levels.get(skill, 0), 10)

	var worn: Array = inventory.slots(&"body").map(func(s): return s.rolls)
	var worn_dps := _dps(worn)
	for name in inventory.BODY_PARTS:
		parts.append(inventory._items.values().filter(func(i): return i is PartData and i.part == name)[0])
	_find_options()
	seed(1)  # the same result every time
	var best := []
	var best_dps := 0.0
	var same := 0  # starts that ended on the best
	for start in STARTS:
		var set_now := _climb(options.map(func(list): return list.pick_random()))
		var dps := _dps(set_now)
		print("start %d: %d a second" % [start + 1, dps])
		same = same + 1 if is_equal_approx(dps, best_dps) else (1 if dps > best_dps else same)
		if dps > best_dps:
			best_dps = dps
			best = set_now
	while _pair_swap(best):
		best = _climb(best)
	best_dps = _dps(best)
	print("Best: %d a second (%d of %d starts found it before the pair swaps). Worn now: %d" % [best_dps, same, STARTS, worn_dps])
	_write(best, worn, assumed)
	quit()

# --- the search

# What can matter: an affix or gem that changes the attack's numbers on a bare robot
func _find_options() -> void:
	var bare := _numbers([])
	var matters := func(stat: StringName, amount: float) -> bool: return _numbers([_bonus([stat, amount])]) != bare
	for part: PartData in parts:
		var gem: GemData = null
		for item in inventory._items.values():
			if item is GemData and PartData.SOCKETS.has(part.part) and not item.bonus_in(part.part).is_empty() \
					and matters.callv(item.bonus_in(part.part)):
				gem = item
		gems.append(gem)
		var prefixes := []
		var suffixes := []
		for affix: AffixData in inventory._affixes.values():
			if not affix.inherent_only and matters.call(affix.stat, affix.cap if affix.prefix_max > 0.0 else -affix.cap):
				prefixes.append(affix.stat)
				if affix.suffix != "":
					suffixes.append(affix.stat)
		var inherents := part.inherents.filter(func(a): return matters.call(a.stat, part.inherent_max))
		var list := []
		for prefix in prefixes:
			for suffix in suffixes:
				if prefix != suffix:
					for inherent in inherents if not inherents.is_empty() else part.inherents.slice(0, 1):
						list.append(_perfect(part, prefix, suffix, inherent.stat))
		for p: ProcuredData in inventory._procured.values():
			if p.part.part == part.part:
				list.append({grade = inventory.PROCURED, level = LEVEL, procured = p.id})
		for rolls in list:
			if gem:
				rolls.gems = range(PartData.SOCKETS[part.part]).map(func(_i): return gem.id)
		options.append(list)

func _perfect(part: PartData, prefix: StringName, suffix: StringName, inherent: StringName) -> Dictionary:
	var rolls := {grade = inventory.BESPOKE, level = LEVEL, prefix = prefix, suffix = suffix, inherent = inherent}
	for line in ["prefix", "suffix", "inherent"]:
		rolls[line + "_value"] = inventory._roll_ends(part, rolls, line)[1]
	return rolls

# Each slot in turn gets its best part, until a whole round changes nothing
func _climb(worn: Array) -> Array:
	worn = worn.duplicate()
	var dps := _dps(worn)
	var better := true
	while better:
		better = false
		for slot in worn.size():
			for rolls in options[slot]:
				var old: Dictionary = worn[slot]
				worn[slot] = rolls
				var now := _dps(worn)
				if now > dps + 0.001:
					dps = now
					better = true
				else:
					worn[slot] = old
	return worn

# Two slots changed at once, a line in each (or a Procured part): true if that helped (worn is changed)
func _pair_swap(worn: Array) -> bool:
	var dps := _dps(worn)
	var near := range(worn.size()).map(func(slot): return options[slot].filter(func(r): return _lines_changed(r, worn[slot]) <= 1))
	for a in worn.size():
		for b in range(a + 1, worn.size()):
			var old := [worn[a], worn[b]]
			for one in near[a]:
				for two in near[b]:
					worn[a] = one
					worn[b] = two
					if _dps(worn) > dps + 0.001:
						return true
			worn[a] = old[0]
			worn[b] = old[1]
	return false

func _lines_changed(a: Dictionary, b: Dictionary) -> int:
	if a.has("procured") or b.has("procured"):
		return 1
	return ["prefix", "suffix", "inherent"].filter(func(line): return a[line] != b[line]).size()

# --- the damage

func _bonus(b: Array) -> Array:
	return [b[0], b[1], inventory._affixes[b[0]].percent if inventory._affixes.has(b[0]) else false]

func _numbers(bonuses: Array) -> Array:
	stats.set_gear(bonuses)
	var n: Dictionary = stats.attack_numbers(weapon)
	return [n.damage + n.added.values().reduce(func(a, b): return a + b, 0.0), n.cooldown, n.energy, stats.value(&"energy_regen")]

# Damage a second to one monster with these parts on (rolls per slot), as long as the energy can keep up
func _dps(worn: Array) -> float:
	var n := _numbers(_bonuses(worn))
	return n[0] * _rate(n)

func _rate(n: Array) -> float:
	return minf(1.0 / n[1], n[3] / n[2]) if n[2] > 0.0 else 1.0 / n[1]

func _bonuses(worn: Array) -> Array:
	var list := []
	for slot in worn.size():
		var rolls: Dictionary = worn[slot]
		if rolls.is_empty() or inventory.is_shattered(rolls):
			continue
		for stat in inventory.part_stats(rolls):
			list.append(_bonus(stat))
		for gem in rolls.get("gems", []):
			var bonus: Array = inventory._items[gem].bonus_in(inventory.BODY_PARTS[slot])
			if not bonus.is_empty():
				list.append(_bonus(bonus))
	return list

# --- the page

func _write(best: Array, worn: Array, assumed: bool) -> void:
	var dps := _dps(best)
	var now := _dps(worn)
	var n := _numbers(_bonuses(best))
	var was := _numbers(_bonuses(worn))
	var cards := ""
	for slot in best.size():
		var swapped := worn.duplicate()
		swapped[slot] = best[slot]
		var gain := roundi((_dps(swapped) / now - 1.0) * 100)
		cards += "<article><h2>%s</h2><div class=pair>%s%s</div><p class=gain>%s</p></article>\n" % [parts[slot].display_name,
			_part_html("Perfect", slot, best[slot], best), _part_html("Worn now", slot, worn[slot], []),
			"Swapping only this part: <b>%+d%%</b> damage" % gain]
	var rows := ""
	var ramp := DifficultyRamp.current()
	for depth in DEPTHS:
		var health := ramp.health(depth) * BOSS.health
		rows += "<tr><td>%d<td>%s<td>%s<td>%s</tr>" % [depth, _thousands(health), _time(health / now), _time(health / dps)]
	var notes := "Level %d parts with the best roll on every stat, and %s's own skill points. Damage to one monster, no potions, and none of the doubled stats a lucky full reroll can give." % [LEVEL, stats.player_name]
	if assumed:
		notes += " %s isn't learned yet: counted as 10 points in it and in its Genius skill." % weapon.display_name
	var html := FileAccess.open(OUT, FileAccess.WRITE)
	html.store_string(PAGE.format({name = stats.player_name.xml_escape(), weapon = weapon.display_name, notes = notes.xml_escape(),
		now = _thousands(now), best = _thousands(dps), share = roundi(now / dps * 100),
		hit_now = _thousands(was[0]), hit = _thousands(n[0]), rate_now = "%.2f" % _rate(was), rate = "%.2f" % _rate(n),
		cards = cards, boss = BOSS.display_name, rows = rows}))
	html.close()
	print("Written: ", ProjectSettings.globalize_path(OUT))

func _part_html(title: String, slot: int, rolls: Dictionary, best: Array) -> String:
	if rolls.is_empty():
		return "<section><h3>%s</h3><p>Nothing</p></section>" % title
	var part: PartData = parts[slot]
	var lines := ""
	var texts: PackedStringArray = inventory.roll_lines(rolls)
	for i in texts.size():
		lines += "<li>%s</li>" % (texts[i].xml_escape() if best.is_empty() or _counts(best, slot, i) else "<i>Any stat: this one adds no damage</i>")
	var sockets := ""
	for gem in rolls.get("gems", []):
		sockets += "<img src='%s' title='%s' alt='%s'>" % [_picture(inventory._items[gem].icon()), inventory._items[gem].display_name, inventory._items[gem].display_name]
	if sockets == "" and PartData.SOCKETS.has(part.part):
		sockets = "Any gems: none add damage here" if not best.is_empty() else "No gems"
	return "<section><h3>%s</h3><img class=part src='%s' alt=''><strong style='color:%s'>%s</strong><small>Item level %s</small><ul>%s</ul><div class=gems>%s</div></section>" % [
		title, _picture(inventory.icon(part, rolls), inventory.tint(rolls) if not (inventory.procured(rolls) and inventory.procured(rolls).icon) else Color(0, 0, 0, 0)),
		"#" + inventory.grade_color(rolls).to_html(false), inventory.full_name(part, rolls).xml_escape(),
		"any" if inventory.procured(rolls) else str(rolls.level), lines, sockets]

# Whether a line of the best set does anything: a skill already at its most bonus levels doesn't
func _counts(best: Array, slot: int, line: int) -> bool:
	if inventory.procured(best[slot]):
		return true
	var bonuses := _bonuses(best)
	var with := _numbers(bonuses)
	bonuses.erase(_bonus(inventory.part_stats(best[slot])[line]))
	return _numbers(bonuses) != with

# A texture as a data: address, read from its .png (a headless run has no textures to read back) and tinted as
# part_tint.gdshader does
func _picture(texture: Texture2D, tint := Color(0, 0, 0, 0)) -> String:
	var image := _image(texture)
	if tint.a > 0.0:
		for y in image.get_height():
			for x in image.get_width():
				var c := image.get_pixel(x, y)
				var light := c.r * 0.299 + c.g * 0.587 + c.b * 0.114
				var k := clampf(light / 0.45, 0.0, 1.6)
				var t := Color(tint.r * k, tint.g * k, tint.b * k).lerp(Color.WHITE, smoothstep(0.6, 1.0, light) * 0.35).clamp()
				image.set_pixel(x, y, Color(t.r, t.g, t.b, c.a))
	return "data:image/png;base64," + Marshalls.raw_to_base64(image.save_png_to_buffer())

func _image(texture: Texture2D) -> Image:
	if texture is AtlasTexture:
		return _image(texture.atlas).get_region(Rect2i(texture.region))
	var image := Image.load_from_file(ProjectSettings.globalize_path(texture.resource_path))
	image.convert(Image.FORMAT_RGBA8)
	return image

func _thousands(value: float) -> String:
	var text := str(roundi(value))
	for at in range(text.length() - 3, 0, -3):
		text = text.insert(at, ",")
	return text

func _time(seconds: float) -> String:
	return "%d s" % ceili(seconds) if seconds < 60 else "%d min %02d s" % [int(seconds) / 60, int(seconds) % 60]

func _stop(why: String) -> void:
	printerr(why)
	quit(1)

const PAGE := """<!DOCTYPE html>
<html lang="en"><meta charset="utf-8"><meta name="viewport" content="width=device-width"><title>Perfect gear: {weapon}</title>
<style>
* { box-sizing: border-box; margin: 0; }
body { background: #15171a; color: #d6dbdf; font: 16px/1.5 system-ui, sans-serif; max-width: 1240px; margin: auto; padding: 32px 16px; }
h1 { font-size: 28px; } h2 { font-size: 18px; } h3 { font-size: 13px; color: #9aa5b1; font-weight: normal; }
.notes { color: #9aa5b1; margin-bottom: 24px; }
table { border-collapse: collapse; margin-bottom: 32px; font-variant-numeric: tabular-nums; }
th, td { padding: 4px 24px 4px 0; text-align: right; border-bottom: 1px solid #2c3137; }
th { color: #9aa5b1; font-weight: normal; } th:first-child, td:first-child { text-align: left; }
main { display: grid; grid-template-columns: repeat(auto-fill, minmax(380px, 1fr)); gap: 16px; margin: 16px 0 32px; }
article { background: #1e2126; border: 1px solid #2c3137; border-radius: 6px; padding: 16px; display: flex; flex-direction: column; gap: 8px; }
.pair { display: grid; grid-template-columns: 1fr 1fr; gap: 16px; flex: 1; }
.pair section + section { opacity: .75; }
.part { display: block; width: 96px; height: 96px; object-fit: contain; margin: 8px 0; }
strong, small { display: block; line-height: 1.3; } small { color: #9aa5b1; margin: 4px 0 8px; }
ul { list-style: none; padding: 0; font-size: 14px; } i { color: #9aa5b1; }
.gems { font-size: 13px; color: #9aa5b1; margin-top: 8px; } .gems img { width: 28px; height: 28px; object-fit: contain; }
.gain { border-top: 1px solid #2c3137; padding-top: 8px; font-size: 14px; }
</style>
<h1>{name}: perfect gear for {weapon}</h1>
<p class="notes">{notes}</p>
<table><tr><th><th>Worn now<th>Perfect</tr>
<tr><td>Damage a second<td>{now} ({share}%)<td>{best}</tr>
<tr><td>One hit<td>{hit_now}<td>{hit}</tr>
<tr><td>Hits a second<td>{rate_now}<td>{rate}</tr></table>
<main>{cards}</main>
<h2>How long {boss} lasts, if every hit lands</h2>
<table><tr><th>Under depth<th>His health<th>Worn now<th>Perfect</tr>{rows}</table>
</html>
"""

extends Node
## Sound: background in two layers that each crossfade on their own, music (menu, home) and
## ambience (each world's quiet loop); and play_sfx() for one-off effects (a chest opening). play()/play_ambience() crossfade from what is playing to
## the new stream, which loops; null fades out to silence. The same stream again changes nothing.
## The master volume (Settings) scales all of it, saved to save_path.

const FADE_SECONDS := 1.5
const MUSIC_DB := -8.0
const AMBIENCE_DB := -18.0  # just noticeable, under everything else
const SFX_DB := -4.0
const SILENT_DB := -60.0

var save_path := "user://audio.cfg"
var _music: Layer
var _ambience: Layer

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS  # keeps playing while a world is paused
	_music = Layer.new(self, MUSIC_DB)
	_ambience = Layer.new(self, AMBIENCE_DB)
	var file := ConfigFile.new()
	if file.load(save_path) == OK:
		AudioServer.set_bus_volume_linear(0, file.get_value("volume", "master", 1.0))

# 0 (silent) to 1 (full), on the Master bus: everything the game plays
func master_volume() -> float:
	return AudioServer.get_bus_volume_linear(0)

func set_master_volume(amount: float) -> void:
	AudioServer.set_bus_volume_linear(0, amount)
	var file := ConfigFile.new()
	file.set_value("volume", "master", amount)
	file.save(save_path)

func play(stream: AudioStream) -> void:
	_music.play(stream)

func play_ambience(stream: AudioStream) -> void:
	_ambience.play(stream)

# Plays once; several can overlap (each gets its own player, freed when done)
func play_sfx(stream: AudioStream) -> void:
	if stream == null:
		return
	var player := AudioStreamPlayer.new()
	player.stream = stream
	player.volume_db = SFX_DB
	player.finished.connect(player.queue_free)
	add_child(player)
	player.play()

# Two players: the one playing fades out while the other fades in
class Layer:
	var host: Node
	var volume_db: float
	var players: Array[AudioStreamPlayer] = []
	var current := 0
	var stream: AudioStream

	func _init(owner_node: Node, db: float) -> void:
		host = owner_node
		volume_db = db
		for i in 2:
			var player := AudioStreamPlayer.new()
			player.volume_db = SILENT_DB
			host.add_child(player)
			players.append(player)

	func play(new_stream: AudioStream) -> void:
		if new_stream == stream:
			return
		stream = new_stream
		var old := players[current]
		current = 1 - current
		var new := players[current]
		var tween := host.create_tween().set_parallel()
		tween.tween_property(old, "volume_db", SILENT_DB, FADE_SECONDS)
		if new_stream:
			new.stream = new_stream
			new.volume_db = SILENT_DB
			new.play()
			tween.tween_property(new, "volume_db", volume_db, FADE_SECONDS)
		tween.chain().tween_callback(old.stop)

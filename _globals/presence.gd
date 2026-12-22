extends Node

# Discord Rich Presence ("Playing Norkelp" with a couple of status lines). The wire protocol is the addon's job
# (addons/discord_rich_presence, MIT); this decides what to say. It reads the game's state once a second instead of
# being told about every change, so no game code has to know Discord exists, and it only talks to Discord when the
# wording changes (Discord throttles presence updates, hence MIN_SEND_SECONDS).
#
# Discord not running, a headless run, or an unsupported platform is all fine: the addon just does nothing.

const DISCORD := preload("res://addons/discord_rich_presence/discord_rich_presence.gd")
# The game's application in the Discord Developer Portal (its Rich Presence art assets are where "icon" lives).
# "" = presence off.
const APP_ID := "1584638046236840018"
const LARGE_IMAGE := "icon"
const LARGE_TEXT := "The Absolute Wonder of Norkelp"
const CHECK_SECONDS := 1.0
const MIN_SEND_SECONDS := 15.0

var _discord: Node
var _check_left := 0.0
var _place := ""
var _place_start := 0  # Unix time the current place started: Discord shows it as "elapsed"
var _sent := {}
var _pending := {}
var _last_send_msec := -100000


func _ready() -> void:
	if APP_ID == "":
		set_process(false)
		return
	_discord = DISCORD.new()
	_discord.app_id = APP_ID
	add_child(_discord)


func _process(delta: float) -> void:
	_check_left -= delta
	if _check_left <= 0.0:
		_check_left = CHECK_SECONDS
		var activity := _activity()
		if activity != _sent:
			_pending = activity
	_flush_pending()


func _activity() -> Dictionary:
	var details := "In the menus"
	var state := "Getting ready"
	var game := get_tree().current_scene
	if game != null and "at_home" in game and not game.ui.menu.visible:
		if game.at_home:
			details = "At home"
		elif Stats.map_depth > 0:
			details = "Running a Depth Map - Depth %d" % Stats.map_depth
		else:
			details = "Exploring Depth %d" % Stats.depth
		state = "%s - Level %d" % [Stats.player_name, Stats.level]
	if details != _place:
		_place = details
		_place_start = int(Time.get_unix_time_from_system())
	return {
		"details": details,
		"state": state,
		"timestamps": {"start": _place_start},
		"assets": {"large_image": LARGE_IMAGE, "large_text": LARGE_TEXT},
	}


# Sends the latest wanted activity, no more often than MIN_SEND_SECONDS apart (the wording catches up on the next
# send; only the newest one is ever sent).
func _flush_pending() -> void:
	if _pending.is_empty():
		return
	if Time.get_ticks_msec() - _last_send_msec < int(MIN_SEND_SECONDS * 1000.0) and not _sent.is_empty():
		return
	_discord.set_activity(_pending)
	_sent = _pending
	_pending = {}
	_last_send_msec = Time.get_ticks_msec()

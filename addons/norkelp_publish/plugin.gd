@tool
extends EditorPlugin
## Five entries in Project > Tools; each asks first:
## - Publish to itch, Publish to killgorack.com: run ~/dev/godot/_publish_workflows/publish_game.py --game norkelp (export
##   both builds, then replace the ones there) and print its output in the Output panel. It exports through a second,
##   headless Godot, which takes a minute or two; it runs on a thread, so the editor stays usable meanwhile.
## - Push affixes to killgorack.com: runs push_affixes.py there, which replaces the site's table of what each affix can roll.
## - Clear all game data: deletes the game's saves (characters, the shared chest) so the next Play starts fresh; the
##   audio and key settings stay.
## - Reset all quests: deletes only the quest progress (Quests) of every character.

const SCRIPTS_REL := "dev/godot/_publish_workflows/"
const ITCH_ITEM := "Publish to itch..."
const SITE_ITEM := "Publish to killgorack.com..."
const AFFIXES_ITEM := "Push affixes to killgorack.com..."
const WIPE_ITEM := "Clear all game data..."
const QUESTS_ITEM := "Reset all quests..."
# In user:// and kept by the wipe: settings, logs and the engine's caches; everything else goes
const WIPE_KEEPS := ["audio.cfg", "controls.cfg", "logs", "shader_cache", "vulkan", "objectdb_snapshots"]

var _confirm: ConfirmationDialog
var _done: AcceptDialog
var _pending: Callable  # what the confirm dialog's OK runs
var _thread: Thread
var _busy: bool = false

func _enter_tree() -> void:
	_confirm = ConfirmationDialog.new()
	_confirm.confirmed.connect(_on_confirmed)
	EditorInterface.get_base_control().add_child(_confirm)
	add_tool_menu_item(ITCH_ITEM, _ask.bind(_start.bind("publish_game.py", PackedStringArray(["--game", "norkelp", "--itch-push"])),
		"Export both builds and push them to killgorack.itch.io/the-absolute-wonder-of-norkelp (linux and windows channels) with butler?\n\nThey replace the builds there now."))
	add_tool_menu_item(SITE_ITEM, _ask.bind(_start.bind("publish_game.py", PackedStringArray(["--game", "norkelp", "--profile", "live", "--go"])),
		"Export both builds, upload them, and DELETE every other file of the Norkelp downloads part on the LIVE site (killgorack.com)?\n\nThere is no backup."))
	add_tool_menu_item(AFFIXES_ITEM, _ask.bind(_start.bind("push_affixes.py", PackedStringArray(["--profile", "live", "--go"])),
		"Replace the Norkelp Affixes table on killgorack.com with the affixes as they are saved now?"))
	add_tool_menu_item(WIPE_ITEM, _ask.bind(_wipe_saves,
		"Delete every Norkelp save (all characters, the home chest, the shop) from\n%s?\n\nThe audio and key settings stay. There is no backup." % OS.get_user_data_dir()))
	add_tool_menu_item(QUESTS_ITEM, _ask.bind(_reset_quests,
		"Reset the quests of every character? All of them can be done again; one under way loses its count.\n\nLevels, items and homes stay. Close the game first."))

func _exit_tree() -> void:
	remove_tool_menu_item(ITCH_ITEM)
	remove_tool_menu_item(SITE_ITEM)
	remove_tool_menu_item(AFFIXES_ITEM)
	remove_tool_menu_item(WIPE_ITEM)
	remove_tool_menu_item(QUESTS_ITEM)
	if _thread and _thread.is_started():
		_thread.wait_to_finish()
	if _confirm:
		_confirm.queue_free()
	if _done:
		_done.queue_free()

func _ask(action: Callable, question: String) -> void:
	_pending = action
	_confirm.dialog_text = question
	_confirm.popup_centered()

func _on_confirmed() -> void:
	_pending.call()

# Deletes everything in user:// but WIPE_KEEPS (run the game afterwards: it starts with no characters)
func _wipe_saves() -> void:
	var dir := OS.get_user_data_dir()
	var gone: PackedStringArray = []
	for entry in DirAccess.get_files_at(dir) + DirAccess.get_directories_at(dir):
		if entry in WIPE_KEEPS:
			continue
		var path := dir.path_join(entry)
		if DirAccess.dir_exists_absolute(path):
			_delete_dir(path)
		else:
			DirAccess.remove_absolute(path)
		gone.append(entry)
	print("Norkelp: save data wiped (%s)." % (", ".join(gone) if not gone.is_empty() else "nothing there"))
	_done_dialog().title = "Norkelp"
	_done_dialog().dialog_text = "Save data wiped. The next Play starts fresh."
	_done_dialog().popup_centered()

func _reset_quests() -> void:
	var dir := OS.get_user_data_dir().path_join("characters")
	var count := 0
	for character in DirAccess.get_directories_at(dir) if DirAccess.dir_exists_absolute(dir) else PackedStringArray():
		if DirAccess.remove_absolute(dir.path_join(character).path_join("quests.cfg")) == OK:
			count += 1
	print("Norkelp: quests reset (%d characters had any)." % count)
	_done_dialog().title = "Norkelp"
	_done_dialog().dialog_text = "Quests reset. Every character can do them again."
	_done_dialog().popup_centered()

func _delete_dir(path: String) -> void:
	for entry in DirAccess.get_files_at(path):
		DirAccess.remove_absolute(path.path_join(entry))
	for entry in DirAccess.get_directories_at(path):
		_delete_dir(path.path_join(entry))
	DirAccess.remove_absolute(path)

func _start(script: String, args: PackedStringArray) -> void:
	if _busy:
		push_warning("Norkelp publish: a run is already in progress.")
		return
	var script_path := OS.get_environment("HOME").path_join(SCRIPTS_REL + script)
	if not FileAccess.file_exists(script_path):
		push_error("Norkelp publish: %s not found." % script_path)
		return
	# It reads the files on disk, so save what's open first.
	EditorInterface.save_all_scenes()
	var full_args := PackedStringArray([script_path, "--project", ProjectSettings.globalize_path("res://")])
	full_args.append_array(args)
	print("Norkelp publish: python3 %s" % " ".join(full_args.slice(1)))
	print("Norkelp publish: running - this can take a minute or two...")
	_busy = true
	_thread = Thread.new()
	_thread.start(_run.bind(full_args))

func _run(args: PackedStringArray) -> void:
	var output: Array = []
	var code := OS.execute("python3", args, output, true)
	_finished.call_deferred(code, "".join(output))

# Made on first use rather than in _enter_tree: the editor hot-reloads this script when it
# changes on disk without running _enter_tree again, which left this null.
func _done_dialog() -> AcceptDialog:
	if _done == null:
		_done = AcceptDialog.new()
		_done.title = "Norkelp publish"
		EditorInterface.get_base_control().add_child(_done)
	return _done

func _finished(code: int, text: String) -> void:
	_thread.wait_to_finish()
	_busy = false
	for line in text.split("\n"):
		print("  " + line)
	# The script's last "FINISHED" line is the summary; show it in a popup too, since
	# the Output panel is easy to miss.
	var summary := ""
	for line in text.split("\n"):
		if line.begins_with("FINISHED"):
			summary = line
	_done_dialog().title = "Norkelp publish"
	if code == 0:
		print("Norkelp publish: finished.")
		_done_dialog().dialog_text = summary if summary != "" else "Finished."
	else:
		# The tail of the script's output is the reason, so it goes in the error and the popup itself.
		var tail := text.strip_edges()
		if tail.length() > 700:
			tail = "..." + tail.substr(tail.length() - 700)
		if tail == "":
			tail = "(the script printed nothing - is python3 installed and on the editor's PATH?)"
		push_error("Norkelp publish: failed (exit code %d):\n%s" % [code, tail])
		_done_dialog().dialog_text = "FAILED (exit code %d).\n\n%s" % [code, tail]
	_done_dialog().popup_centered()

@tool
extends EditorPlugin

# Project > Tools > "Wipe Norkelp save data...": deletes the game's saves (characters, the shared chest)
# so the next Play starts fresh; the audio and key settings stay.
#
# Project > Tools > "Publish Norkelp ...". Runs ~/dev/godot/_publish_workflows/publish_game.py --game norkelp
# (export both builds, zip them, replace the Linux/Windows builds on Portal-X) and
# prints its output in the editor's Output panel. The real runs ask first.
#
# The script exports through a second headless Godot process, so a run takes a
# minute or two; it runs on a thread, so the editor stays usable meanwhile.

# Brings back the dry-run, local-site and zip-only entries (see _extra_items).
const SHOW_EXTRA_ITEMS := false
const SCRIPT_REL := "dev/godot/_publish_workflows/publish_game.py"
const WIPE_ITEM := "Wipe Norkelp save data..."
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
	# The two real publishes. Both export fresh first.
	add_tool_menu_item("Publish Norkelp to itch...", _ask.bind(_start.bind(PackedStringArray(["--itch-push"])),
		"Export both builds and push them to killgorack.itch.io/the-absolute-wonder-of-norkelp (linux and windows channels) with butler?"))
	add_tool_menu_item("Publish Norkelp to LIVE site...", _ask.bind(_start.bind(PackedStringArray(["--profile", "live", "--go"])),
		"Export both builds, upload them, and DELETE every other file of the Norkelp downloads part on the LIVE site (killgorack.com)?\n\nThere is no backup."))
	if SHOW_EXTRA_ITEMS:
		for item in _extra_items():
			add_tool_menu_item(item[0], item[1])
	add_tool_menu_item(WIPE_ITEM, _ask.bind(_wipe_saves,
		"Delete every Norkelp save (all characters, the home chest, the shop) from\n%s?\n\nThe audio and key settings stay. There is no backup." % OS.get_user_data_dir()))


# The dry runs, the local-site copies and the zip-only pack: still here, just not in the menu.
# Set SHOW_EXTRA_ITEMS to true to bring them back.
func _extra_items() -> Array:
	return [
		["Publish Norkelp to itch: dry run", _start.bind(PackedStringArray(["--itch-push", "--dry-run"]))],
		["Pack Norkelp for itch (export + zip)", _start.bind(PackedStringArray(["--itch"]))],
		["Publish Norkelp: dry run (local site)", _start.bind(PackedStringArray(["--profile", "local"]))],
		["Publish Norkelp: to LOCAL site...", _ask.bind(_start.bind(PackedStringArray(["--profile", "local", "--go"])),
			"Export both builds, upload them, and DELETE every other file of the Norkelp downloads part on the LOCAL site?")],
	]


func _exit_tree() -> void:
	remove_tool_menu_item("Publish Norkelp to itch...")
	remove_tool_menu_item("Publish Norkelp to LIVE site...")
	remove_tool_menu_item(WIPE_ITEM)
	if SHOW_EXTRA_ITEMS:
		for item in _extra_items():
			remove_tool_menu_item(item[0])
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


func _delete_dir(path: String) -> void:
	for entry in DirAccess.get_files_at(path):
		DirAccess.remove_absolute(path.path_join(entry))
	for entry in DirAccess.get_directories_at(path):
		_delete_dir(path.path_join(entry))
	DirAccess.remove_absolute(path)


func _start(args: PackedStringArray) -> void:
	if _busy:
		push_warning("Norkelp publish: a run is already in progress.")
		return
	var script_path := OS.get_environment("HOME").path_join(SCRIPT_REL)
	if not FileAccess.file_exists(script_path):
		push_error("Norkelp publish: %s not found." % script_path)
		return
	# The export reads the files on disk, so save what's open first.
	EditorInterface.save_all_scenes()
	var full_args := PackedStringArray([script_path, "--game", "norkelp", "--project", ProjectSettings.globalize_path("res://")])
	full_args.append_array(args)
	print("Norkelp publish: python3 %s" % " ".join(full_args.slice(1)))
	print("Norkelp publish: running - this takes a minute or two...")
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

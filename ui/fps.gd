extends Label
## Frames per second, and the slowest single frame lately: a tiny freeze shows there, not in the average. Only when run from
## the editor; the published game hides it. Under it how far the view is zoomed, unless that is the usual.

const EVERY := 0.5   # seconds between updates
const RECENT := 4    # updates a slow frame stays on show

var _speed := ""  # the first line
var _last := Time.get_ticks_usec()
var _since := 0.0
var _frames := 0
var _worst: Array[float] = [0.0]  # ms, of this update and the ones before

func _ready() -> void:
	visible = OS.has_feature("editor")
	set_process(visible)

func _process(_delta: float) -> void:
	var now := Time.get_ticks_usec()
	var ms := (now - _last) / 1000.0  # not delta: that is smoothed
	_last = now
	_since += ms / 1000.0
	_frames += 1
	_worst[0] = maxf(_worst[0], ms)
	var zoomed := roundi(World.ZOOM_USUAL / World.zoom * 100.0)
	text = _speed + ("\nZoom %d%%" % zoomed if zoomed != 100 else "")
	if _since < EVERY:
		return
	_speed = "%d fps, slowest frame %d ms" % [roundi(_frames / _since), roundi(_worst.max())]
	_since = 0.0
	_frames = 0
	_worst.push_front(0.0)
	_worst.resize(mini(_worst.size(), RECENT))

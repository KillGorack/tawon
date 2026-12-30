extends Label
## Frames per second, and the slowest single frame lately: a tiny freeze shows there, not in the average. Only when run from
## the editor; the published game hides it.

const EVERY := 0.5   # seconds between updates
const RECENT := 4    # updates a slow frame stays on show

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
	if _since < EVERY:
		return
	text = "%d fps, slowest frame %d ms" % [roundi(_frames / _since), roundi(_worst.max())]
	_since = 0.0
	_frames = 0
	_worst.push_front(0.0)
	_worst.resize(mini(_worst.size(), RECENT))

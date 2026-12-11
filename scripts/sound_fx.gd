extends Node
## 程序化音效（无需外部素材）：落子 / 吃子 / 将军 / 终局。
## 用数学合成 PCM 并封装为 AudioStreamWAV，播放交给 AudioStreamPlayer。

const SR := 44100

var _streams: Dictionary = {}
var _players: Dictionary = {}


func _ready() -> void:
	_streams["move"] = _knock(150.0, 0.09, 0.7)
	_streams["capture"] = _knock(300.0, 0.14, 1.0)
	_streams["check"] = _beep([880.0, 660.0], 0.24)
	_streams["end"] = _beep([523.0, 659.0, 784.0], 0.55)
	for key in _streams:
		var p := AudioStreamPlayer.new()
		p.stream = _streams[key]
		add_child(p)
		_players[key] = p


func play(name: String) -> void:
	if _players.has(name):
		_players[name].play()


# ---------------------------------------------------------------- 合成

func _hash(i: int) -> float:
	var x := sin(float(i) * 12.9898) * 43758.5453
	return x - floor(x)


## 木质“无锡/哒”声：正弦衰减 + 一小段噪声 click。
func _knock(freq: float, dur: float, amp: float) -> AudioStreamWAV:
	var n := int(dur * SR)
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in n:
		var t := float(i) / SR
		var s := sin(TAU * freq * t) * exp(-t * 30.0)
		s += (_hash(i) - 0.5) * 0.6 * exp(-t * 70.0)
		s *= amp
		data.encode_s16(i * 2, int(clampf(s, -1.0, 1.0) * 32000.0))
	return _wrap(data)


## 简单 tones 序列（带指数衰减包络）。
func _beep(freqs: Array, dur: float) -> AudioStreamWAV:
	var n := int(dur * SR)
	var data := PackedByteArray()
	data.resize(n * 2)
	var seg := dur / float(freqs.size())
	for i in n:
		var t := float(i) / SR
		var idx := int(t / seg)
		if idx >= freqs.size():
			idx = freqs.size() - 1
		var f := float(freqs[idx])
		var lt := t - idx * seg
		var s := sin(TAU * f * lt) * 0.5 * exp(-lt * 8.0)
		data.encode_s16(i * 2, int(clampf(s, -1.0, 1.0) * 32000.0))
	return _wrap(data)


func _wrap(data: PackedByteArray) -> AudioStreamWAV:
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = SR
	w.stereo = false
	w.data = data
	return w
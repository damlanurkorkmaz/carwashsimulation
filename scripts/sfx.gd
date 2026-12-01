class_name Sfx
extends Node
## Koddan üretilen sesler: su/köpük hışırtısı (filtrelenmiş gürültü) ve kısa tonlar.
## Gerçek ses dosyaları gelince bunların yerine AudioStreamPlayer'lar kullanılabilir.

const RATE := 22050.0

var player: AudioStreamPlayer
var playback: AudioStreamGeneratorPlayback
var target_amp := 0.0
var cutoff := 0.3
var muted := false
var _amp := 0.0
var _lp := 0.0
var _tones: Array = []   # [frekans, başlangıç (sn), süre, genlik]
var _t := 0.0


func _ready() -> void:
	var gen := AudioStreamGenerator.new()
	gen.mix_rate = RATE
	gen.buffer_length = 0.12
	player = AudioStreamPlayer.new()
	player.stream = gen
	player.volume_db = -4.0
	add_child(player)
	player.play()
	playback = player.get_stream_playback() as AudioStreamGeneratorPlayback


func water(on: bool, kind := "su") -> void:
	target_amp = 0.0 if not on else (0.32 if kind == "su" else 0.2)
	cutoff = 0.42 if kind == "su" else 0.12


func chime() -> void:
	for i in 4:
		_tones.append([[523.0, 659.0, 784.0, 1047.0][i], _t + i * 0.09, 0.45, 0.16])


func error() -> void:
	_tones.append([220.0, _t, 0.25, 0.18])
	_tones.append([165.0, _t + 0.14, 0.3, 0.16])


func blip(f := 660.0) -> void:
	_tones.append([f, _t, 0.14, 0.12])


func _process(_delta: float) -> void:
	if playback == null:
		return
	var frames := playback.get_frames_available()
	var tgt := 0.0 if muted else target_amp
	for _i in frames:
		_amp += (tgt - _amp) * 0.0015
		_lp += (randf() * 2.0 - 1.0 - _lp) * cutoff
		var s := _lp * _amp
		if not _tones.is_empty() and not muted:
			for tn in _tones:
				var e: float = _t - tn[1]
				if e >= 0.0 and e < tn[2]:
					var env: float = minf(1.0, e / 0.01) * (1.0 - e / float(tn[2]))
					s += sin(TAU * tn[0] * e) * tn[3] * env
		playback.push_frame(Vector2(s, s))
		_t += 1.0 / RATE
	if not _tones.is_empty():
		_tones = _tones.filter(func(tn): return _t - tn[1] < tn[2])

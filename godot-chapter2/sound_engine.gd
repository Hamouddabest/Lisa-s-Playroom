extends Node
## Port of SoundEngine.swift.
## - AVAudioSourceNode noise (white noise * 0.65 + crackle + 60 Hz hum) -> AudioStreamGenerator
## - AudioServicesPlaySystemSound(1104 / 1105) -> two small generated sounds

const MIX_RATE := 22050.0

var static_gain := 0.0
var phase := 0.0
var _gen_player: AudioStreamPlayer
var _playback: AudioStreamGeneratorPlayback
var _click: AudioStreamPlayer
var _creak: AudioStreamPlayer


func _ready() -> void:
    var gen := AudioStreamGenerator.new()
    gen.mix_rate = MIX_RATE
    gen.buffer_length = 0.25
    _gen_player = AudioStreamPlayer.new()
    _gen_player.stream = gen
    add_child(_gen_player)
    _gen_player.play()
    _playback = _gen_player.get_stream_playback()

    _click = AudioStreamPlayer.new()
    _click.stream = _make_click()
    add_child(_click)
    _creak = AudioStreamPlayer.new()
    _creak.stream = _make_creak()
    add_child(_creak)


func _process(_delta: float) -> void:
    if _playback == null:
        return
    var frames := _playback.get_frames_available()
    if static_gain <= 0.0001:
        for i in frames:
            _playback.push_frame(Vector2.ZERO)
        phase = 0.0
        return
    for i in frames:
        var white := randf_range(-1.0, 1.0)
        var crackle := randf_range(-0.9, 0.9) if randf() > 0.996 else 0.0
        var hum := sin(phase) * 0.14
        phase += (TAU * 60.0) / MIX_RATE
        if phase > TAU:
            phase -= TAU
        var s := clampf((white * 0.65 + crackle + hum) * static_gain, -1.0, 1.0)
        _playback.push_frame(Vector2(s, s))


func update_static(danger_level: float, is_muffling: bool, is_active: bool) -> void:
    if not is_active:
        static_gain = 0.0
        return
    var base := maxf(0.015, minf(0.38, danger_level * 0.36))
    static_gain = base * 0.15 if is_muffling else base


func play_breaker_click() -> void:
    _click.play()


func play_door_creak() -> void:
    _creak.play()


# --- tiny generated one-shot sounds -------------------------------------------
func _wav(samples: PackedFloat32Array) -> AudioStreamWAV:
    var w := AudioStreamWAV.new()
    w.format = AudioStreamWAV.FORMAT_16_BITS
    w.mix_rate = 22050
    w.stereo = false
    var bytes := PackedByteArray()
    bytes.resize(samples.size() * 2)
    for i in samples.size():
        bytes.encode_s16(i * 2, int(clampf(samples[i], -1.0, 1.0) * 32000.0))
    w.data = bytes
    return w


func _make_click() -> AudioStreamWAV:
    var n := int(22050 * 0.09)
    var s := PackedFloat32Array()
    s.resize(n)
    for i in n:
        var t := float(i) / 22050.0
        s[i] = (sin(TAU * 1250.0 * t) * 0.6 + randf_range(-0.4, 0.4)) * exp(-t * 55.0) * 0.8
    return _wav(s)


func _make_creak() -> AudioStreamWAV:
    var n := int(22050 * 0.8)
    var s := PackedFloat32Array()
    s.resize(n)
    var ph := 0.0
    for i in n:
        var t := float(i) / 22050.0
        var f := 95.0 - 40.0 * t + sin(t * 31.0) * 12.0
        ph += TAU * f / 22050.0
        var saw := fmod(ph, TAU) / PI - 1.0
        s[i] = saw * 0.35 * (0.5 + 0.5 * sin(t * 47.0)) * minf(1.0, t * 12.0) * (1.0 - t / 0.8)
    return _wav(s)

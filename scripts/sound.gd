extends Node

# Short mono one-shots. The new layers leave extra headroom for concurrent hits.
const RATE := 24000
var _noise := RandomNumberGenerator.new()
var sounds := {}
var muted := false

func setup() -> void:
	if not sounds.is_empty():
		return
	_noise.seed = 725019
	_make_accent("wind", 0.23, -10, 3)
	_make_accent("crack", 0.21, -9, 3)
	_make("blast", 0.43, 88, 0.7, 0.6, 0.14, -10)
	_make("pain", 0.29, 130, 0.64, 0.38, 0.12, -9)
	_make("land", 0.58, 76, 0.71, 0.64, 0.21, -6)
	_make_accent("armor", 0.23, -10)
	_make_accent("dash", 0.21, -10)
	_make_accent("vortex", 0.36, -9)
	_make_accent("soul", 0.32, -14, 3)
	_make_accent("flesh", 0.16, -8, 4)

func _make(key: String, duration: float, base: float, body: float, hiss: float, cutoff: float, db: float) -> void:
	var buffer := PackedByteArray()
	var n := int(RATE * duration)
	buffer.resize(n * 2)
	var smooth_noise := 0.0
	var phase := 0.0
	for i in n:
		var t := float(i) / n
		var env := exp(-5.4 * t) * minf(1, t * 280.0)
		var noise := _noise.randf_range(-1.0, 1.0)
		smooth_noise += (noise - smooth_noise) * cutoff
		phase += TAU * base * (0.54 + 1.65 * exp(-10.0 * t)) / RATE
		var value := body * sin(phase) + hiss * smooth_noise
		buffer.encode_s16(i * 2, int(clampf(env * value, -1, 1) * 31500))
	_store(key, buffer, db, 3)

func _make_accent(key: String, duration: float, db: float, polyphony: int = 1) -> void:
	var buffer := PackedByteArray()
	var count := roundi(RATE * duration)
	buffer.resize(count * 2)
	var low_noise := 0.0
	var high_noise := 0.0
	var phase := 0.0
	var bass_phase := 0.0
	for i in count:
		var seconds := float(i) / RATE
		var progress := seconds / duration
		var noise := _noise.randf_range(-1.0, 1.0)
		low_noise = lerpf(low_noise, noise, 0.075)
		high_noise = lerpf(high_noise, noise, 0.5)
		var air := high_noise - low_noise
		var value := 0.0
		match key:
			"wind":
				var sweep := pow(sin(PI * pow(progress, 0.64)), 2.4)
				var edge := exp(-pow((progress - 0.34) * 6.4, 2))
				phase += TAU * lerpf(480.0, 160.0, progress) / RATE
				value = (air * 1.42 + sin(phase) * 0.20) * sweep
				value += (noise - high_noise) * edge * 0.38
			"crack":
				phase += TAU * (57.0 + 145.0 * exp(-seconds * 75.0)) / RATE
				var thump := sin(phase) * 0.66 * exp(-seconds * 28.0)
				var snap := (air + (noise - high_noise) * 0.38) * 1.65 * exp(-seconds * 155.0)
				var ring := sin(TAU * 922.0 * seconds) * 0.24 * exp(-seconds * 52.0)
				ring += sin(TAU * 1643.0 * seconds) * 0.16 * exp(-seconds * 72.0)
				value = (thump + snap + ring) * 0.76
			"armor":
				var ring := sin(TAU * 593.0 * seconds) * 0.48 * exp(-seconds * 23.0)
				ring += sin(TAU * 1147.0 * seconds) * 0.29 * exp(-seconds * 36.0)
				ring += sin(TAU * 1961.0 * seconds) * 0.20 * exp(-seconds * 61.0)
				value = ring + (noise - low_noise) * 0.62 * exp(-seconds * 225.0)
			"dash":
				var sweep := exp(-seconds * 22.0) * (1.0 - exp(-seconds * 180.0))
				phase += TAU * (155.0 + 740.0 * exp(-seconds * 29.0)) / RATE
				value = (air * 1.37 + sin(phase) * 0.24) * sweep
			"vortex":
				var whirl := pow(sin(PI * pow(progress, 0.70)), 1.8)
				var orbit := 0.74 + 0.26 * cos(TAU * progress * 2.6)
				phase += TAU * lerpf(690.0, 260.0, progress) / RATE
				var impact_time := maxf(0.0, seconds - 0.033)
				bass_phase += TAU * (54.0 + 59.0 * exp(-impact_time * 39.0)) / RATE
				var thump := sin(bass_phase) * exp(-impact_time * 17.0)
				thump *= smoothstep(0.033, 0.050, seconds)
				value = (air * 0.86 * orbit + sin(phase) * 0.18) * whirl + thump * 0.61
			"soul":
				var draw := smoothstep(0.0, 0.080, seconds) * exp(-seconds * 8.5)
				var frequency := lerpf(340.0, 790.0, smoothstep(0.0, 0.15, seconds))
				phase += TAU * frequency / RATE
				var sparkle := smoothstep(0.07, 0.10, seconds) * exp(-maxf(0.0, seconds - 0.10) * 16.0)
				var chime := sin(TAU * 1187.0 * seconds) * 0.14 + sin(TAU * 2138.0 * seconds) * 0.058
				value = (sin(phase) * 0.60 + sin(phase * 2.0) * 0.20 + air * 0.28) * draw + chime * sparkle
			"flesh":
				# Dry meaty smack: a short falling thud, damp low noise and a tiny soft dab.
				# No metallic partials or bright snap, so it reads clearly beside armor and crack.
				phase += TAU * (78.0 + 134.0 * exp(-seconds * 52.0)) / RATE
				var thump := sin(phase) * 0.58 * exp(-seconds * 31.0)
				var meat := low_noise * 1.35 * exp(-seconds * 36.0) * (1.0 - exp(-seconds * 300.0))
				var tear := (high_noise - low_noise) * 0.46 * exp(-seconds * 88.0) * (1.0 - exp(-seconds * 220.0))
				var dab := air * 0.24 * exp(-seconds * 135.0)
				value = (thump + meat + tear + dab) * 0.80
		var envelope := smoothstep(0.0, 0.0014, seconds) * (1.0 - smoothstep(0.79, 1.0, progress))
		var soft_peak := value / (1.0 + 0.36 * absf(value))
		buffer.encode_s16(i * 2, int(soft_peak * envelope * 29000.0))
	_store(key, buffer, db, polyphony)

func _store(key: String, buffer: PackedByteArray, db: float, polyphony: int) -> void:
	var sample := AudioStreamWAV.new()
	sample.format = AudioStreamWAV.FORMAT_16_BITS
	sample.mix_rate = RATE
	sample.data = buffer
	var voice := AudioStreamPlayer.new()
	voice.stream = sample
	voice.volume_db = db
	voice.max_polyphony = polyphony
	add_child(voice)
	sounds[key] = voice

func play(key: String, pitch: float = 1.0) -> void:
	if not muted:
		var voice: AudioStreamPlayer = sounds[key]
		voice.pitch_scale = pitch * randf_range(0.94, 1.07)
		voice.play()

extends Node
## All sounds are generated in code, so the project needs no audio files.

const RATE := 22050
var bank := {}
var pool: Array = []
var hum: AudioStreamPlayer3D

func _ready() -> void:
	bank.click = tone([[1400, 0.03]], 0.25, 60)
	bank.plug = tone([[2100, 0.02], [900, 0.05]], 0.4, 50)
	bank.unplug = tone([[900, 0.03], [500, 0.05]], 0.35, 50)
	bank.clunk = tone([[130, 0.12], [90, 0.12]], 0.7, 18, 0.35)
	bank.clip = tone([[600, 0.04]], 0.3, 60, 0.4)
	bank.cash = tone([[1175, 0.07], [1568, 0.2]], 0.25, 14)
	bank.good = tone([[659, 0.1], [784, 0.1], [1047, 0.3]], 0.25, 9)
	bank.bad = tone([[330, 0.16], [247, 0.3]], 0.35, 8)
	bank.ring = tone([[880, 0.1], [988, 0.1], [880, 0.1], [988, 0.2]], 0.2, 8)
	bank.step = tone([[95, 0.07]], 0.2, 40, 0.8)
	for i in 8:
		var p := AudioStreamPlayer.new()
		add_child(p)
		pool.append(p)

func tone(notes: Array, vol: float, decay: float, noise := 0.0) -> AudioStreamWAV:
	var data := PackedByteArray()
	for n in notes:
		var c := int(n[1] * RATE)
		var off := data.size()
		data.resize(off + c * 2)
		for i in c:
			var t := float(i) / RATE
			var s := sin(TAU * n[0] * t) * (1.0 - noise) + (randf() * 2 - 1) * noise
			s += 0.3 * sin(TAU * n[0] * 2 * t) * (1.0 - noise)
			s *= exp(-t * decay) * vol * minf(1.0, i / 40.0) * minf(1.0, (c - i) / 60.0)
			data.encode_s16(off + i * 2, int(clampf(s, -1, 1) * 32000))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.data = data
	return w

func play(n: String, pitch := 1.0) -> void:
	for p: AudioStreamPlayer in pool:
		if not p.playing:
			p.stream = bank[n]
			p.pitch_scale = pitch
			p.play()
			return

## Looping fan noise for the server room.
func fan_loop() -> AudioStreamWAV:
	var c := RATE * 2
	var data := PackedByteArray()
	data.resize(c * 2)
	var lp := 0.0
	var raw := PackedFloat32Array()
	for i in c:
		lp = lerpf(lp, randf() * 2 - 1, 0.09)
		raw.append(lp * 0.8 + 0.09 * sin(TAU * 120 * i / RATE) + 0.05 * sin(TAU * 241 * i / RATE))
	for i in c:
		var k := minf(1.0, i / 3000.0)   # crossfade so the loop has no seam
		var s := raw[i] * k + raw[(i + c - 3000) % c] * (1.0 - k) if i < 3000 else raw[i]
		data.encode_s16(i * 2, int(clampf(s, -1, 1) * 20000))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.data = data
	w.loop_mode = AudioStreamWAV.LOOP_FORWARD
	w.loop_end = c - 3000
	return w

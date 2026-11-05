extends AudioStreamPlayer
## Original short synthesized cues; no network or audio asset dependencies.
func cue(kind: String) -> void:
	var rate = 22050
	var samples = 3300 if kind != "victory" else 11025
	var bytes = PackedByteArray()
	bytes.resize(samples*2)
	var frequency = {"card":440.0,"hit":120.0,"click":660.0,"victory":523.25,"death":110.0}.get(kind,660.0)
	for i in range(samples):
		var t = float(i)/rate
		var envelope = pow(1.0-float(i)/samples,2)
		var f = frequency * (1.0 + 0.5*floor(float(i)/3300)) if kind == "victory" else frequency
		var sample = int(sin(TAU*f*t)*envelope*5000)
		bytes.encode_s16(i*2,sample)
	var wave = AudioStreamWAV.new()
	wave.format = AudioStreamWAV.FORMAT_16_BITS
	wave.mix_rate = rate
	wave.data = bytes
	stream = wave
	play()

extends AudioStreamPlayer
## Original cached, synthesized cues with a small voice pool for layered impact.
var cache = {}
var voices: Array = []
var next_voice = 0

func _ready():
	voices.append(self)
	for i in range(3):
		var voice = AudioStreamPlayer.new()
		voice.volume_db = -5
		add_child(voice)
		voices.append(voice)
	volume_db = -5

func cue(kind: String) -> void:
	if not cache.has(kind): cache[kind] = synthesize(kind)
	if voices.is_empty(): return
	var voice = voices[next_voice]
	next_voice = (next_voice+1)%voices.size()
	voice.stream = cache[kind]
	voice.play()

func synthesize(kind: String) -> AudioStreamWAV:
	var rate = 22050
	var samples = 11025 if kind in ["victory","death"] else (6600 if kind in ["heal","magic"] else 3300)
	var bytes = PackedByteArray()
	bytes.resize(samples*2)
	var frequency = {"card":420.0,"hit":100.0,"click":660.0,"victory":523.25,"death":110.0,"block":740.0,"heal":620.0,"magic":520.0,"poison":180.0}.get(kind,660.0)
	for i in range(samples):
		var t = float(i)/rate
		var envelope = pow(1.0-float(i)/samples,2)
		var progress = float(i)/samples
		var f = frequency * (1.0 + 0.5*floor(float(i)/3300)) if kind == "victory" else frequency
		if kind in ["hit","death","card"]: f *= 1.4-progress*0.8
		if kind in ["heal","magic"]: f *= 1.0+progress*0.6
		var tone = sin(TAU*f*t)
		if kind == "hit": tone = tone*0.6+sin(t*17391)*sin(t*9317)*0.4
		if kind == "block": tone = tone*0.55+sin(TAU*f*2.3*t)*0.45
		var sample = int(tone*envelope*4500)
		bytes.encode_s16(i*2,sample)
	var wave = AudioStreamWAV.new()
	wave.format = AudioStreamWAV.FORMAT_16_BITS
	wave.mix_rate = rate
	wave.data = bytes
	return wave

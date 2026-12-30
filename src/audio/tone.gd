class_name Tone
extends RefCounted
## Short synthesized cues, used where no recorded sound is assigned.

const MIX_RATE := 22050
const SAMPLES := 2646

static func make(frequency: float) -> AudioStreamWAV:
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = MIX_RATE
	var pcm := PackedByteArray()
	pcm.resize(SAMPLES * 2)
	for i in range(SAMPLES):
		var t := float(i) / MIX_RATE
		var envelope := (1.0 - float(i) / SAMPLES) * minf(1.0, t * 90.0)
		var wave := sin(TAU * frequency * t) * 0.55 + sin(TAU * frequency * 1.49 * t) * 0.2
		pcm.encode_s16(i * 2, int(clampf(wave * envelope * 26000.0, -32767.0, 32767.0)))
	stream.data = pcm
	return stream

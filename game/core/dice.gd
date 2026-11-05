extends RefCounted
## Small explicit integer PRNG. All stream states survive JSON without precision loss.
var state: int = 1

func _init(value: int = 1):
	state = posmod(value, 2147483646) + 1

func next() -> int:
	state = (state * 48271) % 2147483647
	return state

func pick(values: Array):
	return values[next() % values.size()]

func between(low: int, high: int) -> int:
	return low + next() % (high - low + 1)

func shuffle(values: Array) -> void:
	for i in range(values.size() - 1, 0, -1):
		var j = next() % (i + 1)
		var temp = values[i]
		values[i] = values[j]
		values[j] = temp

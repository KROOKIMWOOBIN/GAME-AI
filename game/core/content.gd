extends RefCounted
var data: Dictionary

func _init():
	data = normalize(JSON.parse_string(FileAccess.get_file_as_string("res://game/data/content.json")))
	for pack in [{"file":"expansion.json","version":2},{"file":"expansion2.json","version":3}]:
		var extra = normalize(JSON.parse_string(FileAccess.get_file_as_string("res://game/data/"+pack.file)))
		for group in extra:
			if group in ["cards","relics","events","equipment"]:
				for item in extra[group]: item.introduced = pack.version
			if data.has(group): data[group].append_array(extra[group])
			else: data[group] = extra[group]

static func normalize(value, key: String = ""):
	if value is Dictionary:
		var result = {}
		for k in value: result[k] = normalize(value[k],k)
		return result
	if value is Array:
		return value.map(func(v): return normalize(v))
	if value is float and value == floor(value) and not key in ["elapsed","score"]:
		return int(value)
	return value

func get_item(group: String, id: String) -> Dictionary:
	for item in data[group]:
		if item.id == id:
			return item.duplicate(true)
	return {}

func card(id: String, dice, random_option: bool = false, rules_version: int = 2) -> Dictionary:
	var c = get_item("cards", id)
	c.upgraded = false
	c.affix = ""
	if random_option and dice.between(0, 3) == 0:
		add_affix(c, dice,rules_version)
	return c

func add_affix(c: Dictionary, dice, rules_version: int = 2) -> void:
	if c.get("affix", "") != "":
		return
	var options = ["ward"]
	if c.effects.has("attack") or c.effects.has("all_attack") or c.effects.has("pierce"):
		options.append("keen")
	if rules_version >= 2 and c.target == "enemy" and (c.effects.has("attack") or c.effects.has("pierce")):
		options.append("cruel")
	if rules_version >= 2 and c.effects.has("block"):
		options.append("barbed")
	if not c.effects.has("draw") and not c.effects.has("energy"):
		options.append("mending")
	c.affix = dice.pick(options)
	match c.affix:
		"ward": c.effects.block = c.effects.get("block", 0) + 2
		"keen":
			var key = "attack" if c.effects.has("attack") else ("pierce" if c.effects.has("pierce") else "all_attack")
			c.effects[key] += 2
		"mending": c.effects.heal = c.effects.get("heal", 0) + 1
		"cruel": c.effects.bleed = c.effects.get("bleed", 0) + 1
		"barbed": c.effects.thorns = c.effects.get("thorns", 0) + 1

func upgrade(c: Dictionary, dice, rules_version: int = 2) -> void:
	if c.get("upgraded", false):
		return
	enhance_numbers(c)
	add_affix(c, dice,rules_version)

func enhance_numbers(c: Dictionary) -> void:
	c.upgraded = true
	for key in c.effects:
		if key in ["attack", "all_attack", "pierce", "block", "heal"]:
			c.effects[key] += 3
		elif key in ["poison", "strength", "bleed", "thorns"]:
			c.effects[key] += 1

func upgrade_preview(c: Dictionary) -> Dictionary:
	var copy = c.duplicate(true)
	if not copy.get("upgraded",false): enhance_numbers(copy)
	return copy

func describe(c: Dictionary) -> String:
	var terms = {"attack":"피해 %d", "all_attack":"모든 적에게 피해 %d", "block":"방어 %d", "draw":"카드 %d장 뽑기", "energy":"에너지 +%d", "heal":"체력 %d 회복", "poison":"중독 %d", "weak":"약화 %d턴", "vulnerable":"취약 %d턴", "strength":"힘 +%d"}
	terms.merge({"pierce":"방어 관통 피해 %d","bleed":"출혈 %d","evade":"회피 %d회 (최대 3)","thorns":"가시 +%d","cleanse":"해로운 상태 모두 제거"})
	var lines: Array = []
	for key in c.effects:
		lines.append(terms[key] % c.effects[key] if key != "cleanse" else terms[key])
	if c.get("exhaust", false):
		lines.append("소멸")
	if c.get("affix", "") != "":
		lines.append("각인: " + {"ward":"수호", "keen":"예리", "mending":"재생","cruel":"잔혹","barbed":"가시"}[c.affix])
	return "\n".join(lines)

func equipment(id: String, dice, rules_version: int = 3) -> Dictionary:
	var e = get_item("equipment", id)
	e.value = maxi(1, roundi(e.base * dice.between(80, 120) / 100.0))
	e.affixes = []
	var options = ["vigor", "barrier", "fortune"]
	if rules_version >= 3:
		options = data.gear_affixes.filter(func(a): return e.slot in a.slots).map(func(a): return a.id)
	dice.shuffle(options)
	for i in range(dice.between(0, 2)):
		e.affixes.append(options[i])
	return e

func gear_description(gear: Dictionary) -> String:
	var lines = [("공격 피해 +%d" if gear.slot == "weapon" else "카드 방어 +%d") % gear.value]
	if gear.has("intrinsic_description"): lines.append(gear.intrinsic_description)
	for id in gear.affixes:
		var affix = get_item("gear_affixes",id)
		lines.append("%s: %s" % [affix.name,affix.description])
	return "\n".join(lines)

func gear_bonuses(gear: Dictionary) -> Dictionary:
	if gear.is_empty(): return {}
	var result = {"attack" if gear.slot == "weapon" else "block":gear.value}
	for key in gear.get("implicit",{}): result[key] = result.get(key,0)+gear.implicit[key]
	for id in gear.affixes:
		var affix = get_item("gear_affixes",id)
		for key in affix.bonus: result[key] = result.get(key,0)+affix.bonus[key]
	return result

extends Control
## Procedural pixel strokes and floating numbers; no gameplay RNG is used.
signal cue(event)
signal finished
const Presenter = preload("res://game/ui/combat_presenter.gd")
var elapsed = 0.0
var duration = 0.0
var schedule: Array = []
var active: Array = []
var bounds = Rect2()
var anchors = {}
var reduced = false
var running = false
var source_stage
var fractions = {}
var texts: Array = []

func _ready():
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	set_process(false)

func play(events: Array, stage: Control, battle: Dictionary, settings: Dictionary):
	source_stage = stage
	reduced = settings.get("reduced_motion",false)
	fractions = {-1:0.2}
	for i in range(battle.enemies.size()):
		fractions[battle.enemies[i].uid] = preload("res://game/ui/stage.gd").enemy_x(i,battle.enemies.size())
	update_anchors()
	elapsed = 0
	schedule = []
	active = []
	for item in texts: item.label.queue_free()
	texts = []
	var visible_events = events.filter(func(e): return e.type in ["intent","hit","evade","heal","block","poison","bleed","reflect","explosion","status","cleanse","boss_phase","weather"])
	var gap = 0.045 if settings.get("fast_effects",false) else 0.095
	gap = minf(gap,1.1/maxi(1,visible_events.size()))
	for i in range(visible_events.size()): schedule.append({"at":i*gap,"event":visible_events[i].duplicate(true),"index":i})
	duration = maxf(0.25,(visible_events.size()-1)*gap+0.52)
	running = true
	set_process(true)

func _process(delta):
	elapsed += delta
	update_anchors()
	while not schedule.is_empty() and schedule[0].at <= elapsed:
		var item = schedule.pop_front()
		item.born = elapsed
		active.append(item)
		cue.emit(item.event)
		floating_text(item.event,item.index)
	active = active.filter(func(item): return elapsed-item.born < 0.44)
	for item in texts:
		var age = elapsed-item.born
		var point = anchors.get(item.uid,bounds.get_center()) if not item.center else bounds.get_center()
		item.label.position = Vector2(clampf(point.x-35+((item.index%3)-1)*13,bounds.position.x,bounds.end.x-150),point.y-30-(item.index%3)*18)
		if not reduced: item.label.position.y -= 34*(1-pow(1-clampf(age/0.48,0,1),2))
		item.label.modulate.a = 1-clampf((age-0.28)/0.2,0,1)
		if age >= 0.48: item.label.queue_free()
	texts = texts.filter(func(item): return elapsed-item.born < 0.48)
	queue_redraw()
	if elapsed >= duration:
		running = false
		set_process(false)
		finished.emit()

func update_anchors():
	if not is_instance_valid(source_stage): return
	bounds = source_stage.get_global_rect()
	for uid in fractions: anchors[uid] = Vector2(bounds.position.x+bounds.size.x*fractions[uid],bounds.end.y-60)

func floating_text(e: Dictionary, index: int):
	if e.type == "intent": return
	var value = str(e.get("value",0))
	var text_value = ""
	match e.type:
		"hit": text_value = "-%s" % value if e.value > 0 else "방어!"
		"heal": text_value = "+%s 회복" % value
		"block": text_value = "+%s 방어" % value
		"evade": text_value = "회피!"
		"cleanse": text_value = "정화"
		"poison", "bleed", "reflect", "explosion": text_value = {"poison":"중독","bleed":"출혈","reflect":"가시","explosion":"폭발"}[e.type]+" -"+value
		"status": text_value = Presenter.NAMES.get(e.key,e.key)+" +"+value
		"boss_phase": text_value = "각성"
		"weather": text_value = e.text
	if text_value == "": return
	var l = Label.new()
	l.text = text_value
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_size_override("font_size",23 if e.type == "hit" else 17)
	l.add_theme_color_override("font_color",Presenter.effect_color(e.type))
	l.add_theme_color_override("font_shadow_color",Color("090e17"))
	l.add_theme_constant_override("shadow_offset_x",2)
	l.add_theme_constant_override("shadow_offset_y",2)
	add_child(l)
	texts.append({"label":l,"born":elapsed,"index":index,"uid":e.get("target",-1),"center":e.type in ["boss_phase","weather"]})

func _draw():
	if reduced: return
	for item in active:
		var e = item.event
		var t = clampf((elapsed-item.born)/0.44,0,1)
		var p = anchors.get(e.get("target",-1),bounds.get_center())
		var ink = Presenter.effect_color(e.type)
		ink.a = (1-t)*0.85
		match e.type:
			"hit", "reflect", "explosion":
				var diagonal = Vector2(30,-35)*(0.5+t)
				draw_line(p-diagonal,p+diagonal,ink,4)
				for i in range(9):
					var angle = i*TAU/9+item.index
					var spark = p+Vector2(cos(angle),sin(angle))*(12+t*48)
					draw_rect(Rect2(spark,Vector2(3,3)),ink)
			"block", "evade":
				draw_arc(p,22+t*30,0,TAU,12,ink,3)
				if e.type == "block": draw_polyline(PackedVector2Array([p+Vector2(-20,-20),p+Vector2(20,-20),p+Vector2(16,12),p+Vector2(0,25),p+Vector2(-16,12),p+Vector2(-20,-20)]),ink,3)
			"heal", "status", "poison", "bleed":
				for i in range(6):
					var q = p+Vector2(sin(i*2.4)*30,-t*45+i*5)
					draw_rect(Rect2(q,Vector2(4,4)),ink)
					if e.type == "heal": draw_line(q-Vector2(3,0),q+Vector2(7,0),ink,2)
			"weather", "boss_phase":
				draw_rect(bounds,Color(ink,0.08*(1-t)))

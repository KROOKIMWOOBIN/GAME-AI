extends Control
const Session = preload("res://game/core/session.gd")
const Save = preload("res://game/core/save_store.gd")
const Stage = preload("res://game/ui/stage.gd")
const Glyph = preload("res://game/ui/glyph.gd")
const Sound = preload("res://game/ui/sound.gd")
const Policy = preload("res://game/core/enemy_policy.gd")
const Expedition = preload("res://game/core/expedition.gd")
const Presenter = preload("res://game/ui/combat_presenter.gd")
const BattleFx = preload("res://game/ui/battle_fx.gd")
const CardBrowser = preload("res://game/ui/card_browser.gd")
const CardModel = preload("res://game/ui/card_browser_model.gd")
const GOLD = Color("dfb373")
const MUTED = Color("899599")
const PAPER = Color("eee4d1")
const TEAL = Color("91c9bd")
var session
var store
var sound
var base: Control
var main: VBoxContainer
var selected = -1
var overlay: Control
var status_label: Label
var active_stage
var npc = ""
var save_clock = 0.0
var fx
var busy = false
var hovered_card = -1
var hovered_enemy = -1
var preview_label: Label
var rendered_phase = ""
var inspected_card = -1
var prediction_bars = {}
var save_status_label: Label
var settings_save_label: Label

func _ready():
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	get_window().unresizable = false
	get_window().maximize_disabled = false
	var args = OS.get_cmdline_user_args()
	var save_path = "user://ember-oath.json"
	for i in range(args.size()-1):
		if args[i] == "--save-file": save_path = args[i+1]
	store = Save.new(save_path)
	session = Session.new(store.load_game())
	if store.recovered: session.message = "백업 저장에서 진행을 복구했습니다."
	elif store.error != "": session.message = store.error
	var font = preload("res://game/assets/Korean-Regular.otf")
	var ui_theme = Theme.new()
	ui_theme.default_font = font
	ui_theme.default_font_size = 14
	theme = ui_theme
	sound = Sound.new()
	add_child(sound)
	fx = BattleFx.new()
	add_child(fx)
	fx.cue.connect(on_effect)
	get_tree().auto_accept_quit = false
	if store.last_saved_at == 0 and store.error == "": persist()
	render()
	# Exported integration smoke exercises the real embedded rules and user save directory.
	if "--smoke-test" in args:
		call_deferred("smoke", args)

func smoke(args: PackedStringArray):
	var index = args.find("--smoke-test")
	var result_path = args[index+1] if index+1 < args.size() else "user://smoke.json"
	var probe = session if "--resume-probe" in args else Session.new()
	if not "--resume-probe" in args:
		probe.apply({"type":"new","seed":472})
		probe.apply({"type":"blessing","index":0})
		probe.apply({"type":"node","lane":0})
		probe.apply({"type":"play","index":0,"target":0})
		probe.apply({"type":"end_turn"})
	var ok = probe.state.phase == "combat" and probe.state.run.combat.turn == 2
	if not "--resume-probe" in args: ok = ok and store.save_game(probe.state)
	var fingerprint_state = probe.state.duplicate(true)
	fingerprint_state.run.elapsed = 0.0
	var fingerprint = JSON.stringify(fingerprint_state).sha256_text()
	session = probe
	render()
	await get_tree().process_frame
	var output = FileAccess.open(result_path,FileAccess.WRITE)
	output.store_string(JSON.stringify({"ok":ok,"engine":Engine.get_version_info().string,"game_version":ProjectSettings.get_setting("application/config/version",""),"phase":probe.state.phase,"turn":probe.state.run.combat.turn,"fingerprint":fingerprint,"resumed":"--resume-probe" in args,"save_dir":OS.get_user_data_dir(),"cards":probe.content.data.cards.size(),"weather":probe.content.data.weather.size(),"synergies":probe.content.data.synergies.size(),"equipment":probe.content.data.equipment.size(),"styles":probe.content.data.styles.size(),"quests":probe.content.data.quests.size(),"salvages":probe.content.data.salvages.size()}))
	output.close()
	get_tree().quit(0 if ok else 1)

func _notification(what):
	if what == NOTIFICATION_WM_CLOSE_REQUEST and session != null:
		if persist(): get_tree().quit()
		else: show_quit_error()

func _process(delta):
	if session != null and not session.state.run.is_empty() and not session.state.run.get("settled",false):
		session.state.run.elapsed += delta
		save_clock += delta
		if save_clock >= 20:
			persist()
			save_clock = 0

func persist() -> bool:
	var previous_error = store.error
	var saved = store.save_game(session.state)
	if saved:
		save_clock = 0
		if session.message == previous_error: session.message = "진행 상황을 로컬에 저장했습니다."
	else: session.message = store.error
	update_save_status()
	return saved

func save_status_text() -> String:
	if store.error != "": return "저장 실패 · " + store.error
	if store.last_saved_at == 0: return "아직 저장된 기록이 없습니다."
	var local_time = store.last_saved_at + int(Time.get_time_zone_from_system().bias) * 60
	return ("백업에서 복구 · " if store.recovered else "마지막 저장 · ") + Time.get_datetime_string_from_unix_time(local_time).replace("T", " ")

func update_save_status():
	for target in [save_status_label, settings_save_label]:
		if is_instance_valid(target):
			target.text = save_status_text()
			target.add_theme_color_override("font_color",TEAL if store.error == "" else Color("df998b"))
	if is_instance_valid(status_label): status_label.text = session.message

func save_now():
	if persist():
		session.message = "현재 진행 상황을 로컬에 저장했습니다. 다음 실행에서 이어집니다."
		update_save_status()

func open_save_folder():
	var result = OS.shell_open(ProjectSettings.globalize_path(store.path).get_base_dir())
	if result != OK and is_instance_valid(settings_save_label):
		settings_save_label.text = "저장 폴더를 열 수 없습니다: " + error_string(result)

func show_quit_error():
	var v = scroll_modal("저장하지 못했습니다")
	paragraph(v,store.error,16,Color("df998b"))
	paragraph(v,"최근 진행을 저장하지 못해 종료를 멈췄습니다. 저장 위치의 접근 권한과 여유 공간을 확인하세요.",15,PAPER)
	v.add_child(button("다시 저장 후 종료",func():
		if persist(): get_tree().quit()
		else: show_quit_error(),true))
	v.add_child(button("게임으로 돌아가기",close_modal))
	v.add_child(button("저장하지 않고 종료",func(): get_tree().quit()))

func box_style(fill: Color, border: Color = Color("343d43"), width: int = 1) -> StyleBoxFlat:
	var style = StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = border
	style.set_border_width_all(width)
	style.set_content_margin_all(12)
	style.corner_radius_top_left = 4
	style.corner_radius_top_right = 4
	style.corner_radius_bottom_left = 4
	style.corner_radius_bottom_right = 4
	return style

func label(text_value: String, font_size: int = 14, color: Color = PAPER) -> Label:
	var l = Label.new()
	l.text = text_value
	l.add_theme_font_size_override("font_size",font_size)
	l.add_theme_color_override("font_color",color)
	return l

func paragraph(parent, text_value: String, font_size: int = 15, color: Color = MUTED):
	var l = label(text_value,font_size,color)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(l)
	return l

func button(text_value: String, callback: Callable, prominent: bool = false, disabled: bool = false) -> Button:
	var b = Button.new()
	b.text = text_value
	b.custom_minimum_size.y = 42
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.add_theme_stylebox_override("normal",box_style(Color("4a3426") if prominent else Color("182129"),GOLD if prominent else Color("3b464e")))
	b.add_theme_stylebox_override("hover",box_style(Color("3c3429"),GOLD))
	b.add_theme_stylebox_override("pressed",box_style(Color("594027"),GOLD,2))
	b.add_theme_stylebox_override("disabled",box_style(Color("121920"),Color("293137")))
	b.add_theme_stylebox_override("focus",box_style(Color(0,0,0,0),TEAL,2))
	b.add_theme_color_override("font_color",GOLD if prominent else PAPER)
	b.add_theme_color_override("font_disabled_color",Color("505b61"))
	b.pressed.connect(callback)
	b.disabled = disabled
	return b

func panel(parent, fill: Color = Color("101820")) -> VBoxContainer:
	var p = PanelContainer.new()
	p.add_theme_stylebox_override("panel",box_style(fill))
	parent.add_child(p)
	var v = VBoxContainer.new()
	v.add_theme_constant_override("separation",10)
	p.add_child(v)
	return v

func command(data: Dictionary):
	if busy: return
	var before = session.state.run.get("combat",{}).duplicate(true) if session.state.phase == "combat" and data.type in ["play","end_turn"] else {}
	if session.apply(data):
		selected = -1
		inspected_card = -1
		hovered_card = -1
		hovered_enemy = -1
		if not before.is_empty() or (data.type == "node" and session.state.phase == "combat"): record_combat(before,data)
		persist()
		if not session.state.mute:
			sound.cue("card" if data.type == "play" else "click")
		if not before.is_empty() and active_stage != null and is_instance_valid(active_stage):
			busy = true
			lock_controls(base)
			active_stage.present(before)
			status_label.text = "적의 행동을 확인하는 중…" if data.type == "end_turn" else "카드 효과 적용 중…"
			fx.play(session.events,active_stage,before,settings())
			await fx.finished
			busy = false
			if not session.state.mute and session.state.phase in ["reward","result"]:
				sound.cue("death" if session.state.run.get("result",{}).get("outcome","") == "death" else "victory")
		render()
	elif status_label != null: status_label.text = session.message

func settings() -> Dictionary: return session.state.get("settings",{})

func lock_controls(node):
	if node is Button: node.disabled = true
	for child in node.get_children(): lock_controls(child)

func on_effect(event: Dictionary):
	if active_stage != null and is_instance_valid(active_stage): active_stage.cue(event)
	if session.state.mute: return
	var kind = {"hit":"hit","block":"block","heal":"heal","poison":"poison","bleed":"hit","reflect":"hit","evade":"magic","boss_phase":"magic"}.get(event.type,"")
	if event.type == "hit" and event.value == 0: kind = "block"
	if kind != "": sound.cue(kind)

func record_combat(before: Dictionary, data: Dictionary):
	var run = session.state.run
	var battle = before if not before.is_empty() else run.combat
	if before.is_empty(): run.ui_log = ["전투 시작"]
	if not run.has("ui_log"): run.ui_log = []
	if data.type == "play" and data.index >= 0 and data.index < before.hand.size(): run.ui_log.append("▶ "+before.hand[data.index].name+" 사용")
	if data.type == "end_turn": run.ui_log.append("─ %d턴 종료 ─" % before.turn)
	for event in session.events:
		if event.type == "card": continue
		var text_value = Presenter.event_text(event,battle)
		if text_value != "": run.ui_log.append(text_value)
	while run.ui_log.size() > 50: run.ui_log.pop_front()

func _input(event):
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT and selected >= 0 and not busy:
		selected = -1
		render()
		get_viewport().set_input_as_handled()
	if not event is InputEventKey or not event.pressed or event.echo: return
	if event.keycode == KEY_ESCAPE:
		if overlay != null: close_modal()
		elif selected >= 0 and not busy:
			selected = -1
			render()
		get_viewport().set_input_as_handled()
		return
	if busy or overlay != null or session.state.phase != "combat": return
	if event.keycode == KEY_SPACE:
		get_viewport().set_input_as_handled()
		command({"type":"end_turn","serial":session.state.serial})
	elif event.keycode >= KEY_1 and event.keycode <= KEY_9:
		get_viewport().set_input_as_handled()
		activate_card(event.keycode-KEY_1)

func activate_card(index: int):
	if busy or session.state.phase != "combat" or index < 0 or index >= session.state.run.combat.hand.size(): return
	var card = session.state.run.combat.hand[index]
	if card.cost > session.state.run.combat.energy: return
	inspected_card = index
	if card.target == "enemy":
		selected = index if selected != index else -1
		render()
	else: command({"type":"play","index":index,"target":-1,"serial":session.state.serial})

func update_preview():
	if busy or preview_label == null or not is_instance_valid(preview_label) or session.state.phase != "combat": return
	for health in prediction_bars.values(): health.visible = false
	var battle = session.state.run.combat
	var index = selected if selected >= 0 else (hovered_card if hovered_card >= 0 else inspected_card)
	if index < 0 or index >= battle.hand.size():
		preview_label.text = "카드에 마우스를 올려 효과 확인 · 1~9 카드 / Space 턴 종료 / Esc·우클릭 선택 취소"
		preview_label.add_theme_color_override("font_color",MUTED)
		return
	var card = battle.hand[index]
	if card.cost > battle.energy:
		preview_label.text = "%s · 에너지 %d 필요 / 현재 %d" % [card.name,card.cost,battle.energy]
		preview_label.add_theme_color_override("font_color",Color("ed9d90"))
		return
	if card.target == "enemy" and hovered_enemy < 0:
		preview_label.text = card.name+" · "+session.content.describe(card).replace("\n"," / ")+"  → 적에 마우스를 올려 예상 결과 확인"
		preview_label.add_theme_color_override("font_color",GOLD)
		return
	var projected = Presenter.preview(battle,index,hovered_enemy,int(session.state.run.rng.combat))
	if projected.ok:
		for actor in projected.actors:
			if prediction_bars.has(actor.uid) and actor.hp_after != actor.hp_before:
				prediction_bars[actor.uid].value = actor.hp_after
				prediction_bars[actor.uid].visible = true
	preview_label.text = card.name+" → "+Presenter.preview_text(projected)
	preview_label.add_theme_color_override("font_color",Color("ed9d90") if projected.fatal else TEAL)

func action(type: String, extra: Dictionary = {}) -> Callable:
	var data = extra.duplicate(true)
	data.type = type
	data.serial = session.state.serial
	return func(): command(data)

func render():
	preview_label = null
	prediction_bars = {}
	if base != null:
		remove_child(base)
		base.queue_free()
	base = Control.new()
	base.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(base)
	var backdrop = ColorRect.new()
	backdrop.color = Color("0a1017")
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	base.add_child(backdrop)
	var margin = MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left",24)
	margin.add_theme_constant_override("margin_right",24)
	margin.add_theme_constant_override("margin_top",15)
	margin.add_theme_constant_override("margin_bottom",12)
	base.add_child(margin)
	var all = VBoxContainer.new()
	all.add_theme_constant_override("separation",12)
	margin.add_child(all)
	var header = HBoxContainer.new()
	header.custom_minimum_size.y = 54
	all.add_child(header)
	var emblem = Glyph.new()
	emblem.custom_minimum_size = Vector2(46,46)
	header.add_child(emblem)
	var brand = VBoxContainer.new()
	header.add_child(brand)
	brand.add_child(label("잔불의 서약",25,GOLD))
	brand.add_child(label("E M B E R   O A T H",10,MUTED))
	var space = Control.new()
	space.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(space)
	var chapter = "불씨가 머무는 곳  /  잿골 마을"
	if not session.state.run.is_empty(): chapter = ("제1막  /  잊힌 숲" if session.state.run.act == 0 else "제2막  /  왕의 폐성") + "   ·   %d / 6" % mini(session.state.run.depth+1,6)
	header.add_child(label(chapter,14,MUTED))
	if not session.state.run.is_empty() and session.state.phase != "result":
		header.add_child(button("원정 효과",show_variants))
	header.add_child(button("도움말",show_help))
	header.add_child(button("설정",show_settings))
	header.add_child(button("소리 " + ("끔" if session.state.mute else "켬"),action("mute")))
	var line = HSeparator.new()
	all.add_child(line)
	var body = HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation",20)
	all.add_child(body)
	var sidebar_scroll = ScrollContainer.new()
	sidebar_scroll.custom_minimum_size.x = 218
	sidebar_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	body.add_child(sidebar_scroll)
	var sidebar = VBoxContainer.new()
	sidebar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sidebar.add_theme_constant_override("separation",12)
	sidebar_scroll.add_child(sidebar)
	make_sidebar(sidebar)
	main = VBoxContainer.new()
	main.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	main.add_theme_constant_override("separation",12)
	body.add_child(main)
	match session.state.phase:
		"town": town()
		"blessing": blessing()
		"map": map_screen()
		"combat": combat()
		"reward": reward()
		"event": event_screen()
		"rest": rest_screen()
		"shop": shop()
		"deck_choice": deck_selection()
		"result": result_screen()
	status_label = label(session.message,12,MUTED)
	status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	all.add_child(status_label)
	if store.error != "": status_label.text = store.error
	if fx != null: move_child(fx,get_child_count()-1)
	if overlay != null: move_child(overlay,get_child_count()-1)
	if rendered_phase != session.state.phase and not settings().get("reduced_motion",false):
		base.modulate.a = 0
		create_tween().tween_property(base,"modulate:a",1.0,0.14)
	rendered_phase = session.state.phase

func make_sidebar(sidebar):
	var meta = session.state.meta
	var run = session.state.run
	sidebar.add_child(label("THE LAST LIGHT",11,GOLD))
	sidebar.add_child(label("불씨를 지키는 자",20))
	paragraph(sidebar,"돌아올 곳이 있다는 것.\n그것이 우리의 첫 번째 맹세였다.",13)
	var info = panel(sidebar)
	if run.is_empty() or session.state.phase == "result":
		info.add_child(label("보관한 잔불     %d" % meta.embers,18,GOLD))
		info.add_child(label("원정 %d회   ·   왕의 안식 %d회" % [meta.runs,meta.victories],12,MUTED))
		info.add_child(label("마을 발전     %d / 3" % meta.unlocks.size(),13,TEAL))
	else:
		info.add_child(label("체력   %d / %d" % [run.hp,run.max_hp],20,Color("df998b")))
		var hp = ProgressBar.new()
		hp.max_value = run.max_hp
		hp.value = run.hp
		hp.show_percentage = false
		hp.custom_minimum_size.y = 8
		var hp_fill = StyleBoxFlat.new()
		hp_fill.bg_color = Color("a95343")
		var hp_back = StyleBoxFlat.new()
		hp_back.bg_color = Color("38252a")
		hp.add_theme_stylebox_override("fill",hp_fill)
		hp.add_theme_stylebox_override("background",hp_back)
		info.add_child(hp)
		info.add_child(label("골드   %d     /     덱   %d장" % [run.gold,run.deck.size()],14,GOLD))
		info.add_child(button("덱 / 장비 / 유물",show_inventory))
		var quest = panel(sidebar)
		quest.add_child(label("이번 원정의 의뢰",11,GOLD))
		paragraph(quest,run.quest.text,14,PAPER)
		quest.add_child(label("%d / %d   ·   잔불 +%d" % [Expedition.quest_progress(run),run.quest.goal,run.quest.reward],12,TEAL))
		paragraph(sidebar,"SEED  %d" % run.seed,11)
		var elapsed = int(run.elapsed)
		sidebar.add_child(label("원정 시간  %02d:%02d" % [elapsed/60,elapsed%60],12,MUTED))
	var spacer = Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sidebar.add_child(spacer)
	if not run.is_empty() and not session.state.phase in ["blessing","result","deck_choice"]:
		sidebar.add_child(button("마을로 귀환",confirm_return))
	paragraph(sidebar,"진행은 자동으로 저장됩니다.\n창을 닫아도 이어할 수 있습니다.",11)
	save_status_label = paragraph(sidebar,save_status_text(),11,TEAL if store.error == "" else Color("df998b"))

func heading(kicker: String, title: String, description: String = ""):
	main.add_child(label(kicker,11,GOLD))
	main.add_child(label(title,26))
	if description != "": paragraph(main,description,14)

func stage(height: float = 220) -> Control:
	var frame = PanelContainer.new()
	frame.add_theme_stylebox_override("panel",box_style(Color("10151b"),Color("4a4640")))
	main.add_child(frame)
	active_stage = Stage.new()
	active_stage.session = session
	active_stage.reduced_motion = settings().get("reduced_motion",false)
	active_stage.target = selected_target()
	active_stage.custom_minimum_size.y = height
	active_stage.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	frame.add_child(active_stage)
	return active_stage

func town():
	heading("SANCTUARY", "잿골 마을", "세상 끝의 작은 모닥불. 당신의 다음 이야기는 여기서 시작됩니다.")
	stage(225)
	var row = HBoxContainer.new()
	row.add_theme_constant_override("separation",10)
	main.add_child(row)
	var npcs = [{"name":"대장장이 로엔","role":"무너진 시장 복구","id":"market","cost":15,"text":"상점 가격 10% 할인"},{"name":"기록관 세라","role":"잃어버린 기술 복원","id":"cards","cost":10,"text":"전설 카드 3종 해금"},{"name":"등불지기 이안","role":"새로운 시작의 축복","id":"blessings","cost":12,"text":"유물 축복 선택지 해금"}]
	for person in npcs:
		var card = panel(row)
		card.get_parent().size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.add_child(label(person.name,17,GOLD))
		paragraph(card,person.text,13)
		card.add_child(button("이야기 나누기",func(): show_npc(person)))
	var bottom = HBoxContainer.new()
	main.add_child(bottom)
	var seed_input = LineEdit.new()
	seed_input.name = "SeedInput"
	seed_input.placeholder_text = "원정 시드 (비우면 무작위)"
	seed_input.custom_minimum_size.x = 290
	bottom.add_child(seed_input)
	var depart = button("새 원정 떠나기   →",func():
		var seed_value = int(Time.get_unix_time_from_system()) if seed_input.text.strip_edges() == "" else seed_input.text.to_int()
		command({"type":"new","seed":seed_value,"serial":session.state.serial}),true)
	depart.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bottom.add_child(depart)

func blessing():
	heading("A SMALL MERCY","출발의 축복","이번 여정에 함께할 작은 불빛 하나를 고르세요.")
	var climate = session.variants.weather(session.state.run)
	if not climate.is_empty(): paragraph(main,"숲의 환경 · "+climate.name+" / "+climate.description,13,TEAL)
	if session.state.run.get("rules_version",1) >= 3:
		paragraph(main,"시작 전술 · 세 후보 중 하나를 선택한 뒤 축복을 받으세요. 덱은 각 12장입니다.",13,GOLD)
		var styles = HBoxContainer.new()
		main.add_child(styles)
		for i in range(session.state.run.styles.size()):
			var style = session.state.run.styles[i]
			var selected_style = session.state.run.style.id == style.id
			var b = button(("◆ " if selected_style else "")+style.name+"\n"+style.description,action("style",{"index":i}),selected_style)
			b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			b.custom_minimum_size.y = 90
			b.set_meta("style_index",i)
			b.tooltip_text = "\n".join(style.deck.map(func(id): return session.content.get_item("cards",id).name))
			styles.add_child(b)
		stage(90)
	else: stage(210)
	var row = HBoxContainer.new()
	row.add_theme_constant_override("separation",14)
	main.add_child(row)
	for i in range(3):
		var gift = session.state.run.blessings[i]
		var p = panel(row)
		p.get_parent().size_flags_horizontal = Control.SIZE_EXPAND_FILL
		p.add_child(label("0%d  /  BLESSING" % (i+1),11,GOLD))
		p.add_child(label(gift.name,22))
		paragraph(p,gift.text,15)
		p.add_child(button("축복 받기",action("blessing",{"index":i}),true))

func map_screen():
	var run = session.state.run
	heading("THE JOURNEY", "잊힌 숲" if run.act == 0 else "왕의 폐성", "연결된 길에서 다음 목적지를 고르세요. 모닥불에서는 체력을 회복하거나 카드를 강화합니다.")
	var climate = session.variants.weather(run)
	if not climate.is_empty(): paragraph(main,climate.name+" · "+climate.description,13,TEAL)
	stage(135)
	var scroll = ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	main.add_child(scroll)
	var path_row = HBoxContainer.new()
	path_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	path_row.add_theme_constant_override("separation",6)
	scroll.add_child(path_row)
	var names = {"combat":"교전","event":"흔적","rest":"모닥불","shop":"행상인","elite":"정예","boss":"수문장" if run.act == 0 else "재의 왕"}
	var marks = {"combat":"⚔","event":"?","rest":"♨","shop":"◇","elite":"✦","boss":"♛"}
	for depth in range(6):
		var column = VBoxContainer.new()
		column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		column.custom_minimum_size.x = 115
		path_row.add_child(column)
		column.add_child(label("%02d" % (depth+1),12,GOLD if depth == run.depth else MUTED))
		for lane in range(run.map[run.act][depth].size()):
			var node = run.map[run.act][depth][lane]
			var enabled = depth == run.depth and lane in Expedition.available(run)
			var text_value = ("✓ " if node.visited else "") + marks[node.kind]+"  "+names[node.kind]
			var omen = session.variants.omen(node)
			if node.has("omen"): text_value += "\n"+omen.name
			var b = button(text_value,action("node",{"lane":lane}),enabled,not enabled)
			b.add_theme_font_size_override("font_size",12)
			b.tooltip_text = omen.description if node.has("omen") else names[node.kind]
			if omen.id in ["ambush","cursed","swarm","forged"]: b.tooltip_text += "\n돌파 시 정산 잔불 +2"
			b.add_theme_color_override("font_disabled_color",MUTED)
			b.custom_minimum_size.y = 68
			column.add_child(b)
			if depth < 5: column.add_child(label("→ " + "/".join(node.links.map(func(n): return str(int(n)+1))),10,MUTED))
	paragraph(main,"숲 6지점 → 수문장 → 폐성 6지점 → 재의 왕   ·   다음 막 진입 시 체력 18 회복",12,TEAL)

func selected_target() -> int:
	if session.state.phase != "combat" or selected < 0: return -1
	for enemy in session.state.run.combat.enemies:
		if enemy.hp > 0 and enemy.uid == hovered_enemy: return enemy.uid
	return -1

func combat():
	var battle = session.state.run.combat
	var top = HBoxContainer.new()
	main.add_child(top)
	top.add_child(label("TURN %02d" % battle.turn,16,GOLD))
	var help_text = label("    카드를 선택한 뒤 대상을 클릭하세요" if selected >= 0 else "    적의 의도를 살피고 카드를 선택하세요",13,MUTED)
	help_text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	help_text.clip_text = true
	top.add_child(help_text)
	if not battle.environment.is_empty():
		var climate = label(battle.environment.name+" · "+battle.omen.get("name",""),12,TEAL)
		climate.tooltip_text = battle.environment.description+"\n"+battle.omen.get("description","")
		top.add_child(climate)
	var scene = stage(195)
	# Enemy hit areas contain public status and locked intents.
	for i in range(battle.enemies.size()):
		var enemy = battle.enemies[i]
		var target_button = Button.new()
		target_button.clip_text = true
		target_button.set_meta("enemy_uid",enemy.uid)
		var title_text = enemy.name
		if enemy.get("boss",false): title_text += " · " + {"fury":"격노","bulwark":"성채","plague":"역병"}[enemy.variant]
		if enemy.has("trait"): title_text += " · "+enemy.trait.name
		target_button.text = title_text+"\n체력 %d/%d · 방어 %d · 힘 %d\n" % [enemy.hp,enemy.max_hp,enemy.block,enemy.get("strength",0)] + (Policy.label(enemy.intent) if enemy.hp > 0 else "쓰러짐") + status_text(enemy)
		target_button.tooltip_text = enemy.name+"\n"+Presenter.status_help(enemy)+"\n"+enemy.get("trait",{}).get("description","")
		if enemy.get("phase_rules",false): target_button.tooltip_text += "\n턴 시작에 체력이 절반 이하이면 1회 각성: 힘 +2 (격노는 +3), 성채 방어 +8, 역병은 플레이어 중독 +2. 예고는 턴 중 바뀌지 않습니다."
		target_button.position = Vector2(0,6)
		var center = Stage.enemy_x(i,battle.enemies.size())
		var half_width = 0.1 if battle.enemies.size() == 3 else 0.135
		target_button.set_anchor(SIDE_LEFT,center-half_width)
		target_button.set_anchor(SIDE_RIGHT,center+half_width)
		target_button.offset_bottom = 100
		target_button.add_theme_font_size_override("font_size",11 if battle.enemies.size() == 3 else 12)
		target_button.add_theme_stylebox_override("normal",box_style(Color(0.04,0.07,0.09,0.85),GOLD if selected >= 0 else Color("49605e")))
		target_button.add_theme_stylebox_override("hover",box_style(Color("273c3d"),GOLD,2))
		target_button.disabled = enemy.hp <= 0
		target_button.mouse_entered.connect(func():
			hovered_enemy = enemy.uid
			active_stage.target = enemy.uid if selected >= 0 else -1
			update_preview())
		target_button.mouse_exited.connect(func():
			if hovered_enemy == enemy.uid: hovered_enemy = -1
			active_stage.target = -1
			update_preview())
		target_button.pressed.connect(func():
			if selected >= 0: command({"type":"play","index":selected,"target":enemy.uid,"serial":session.state.serial}))
		scene.add_child(target_button)
		var health = ProgressBar.new()
		health.mouse_filter = Control.MOUSE_FILTER_IGNORE
		health.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
		health.offset_top = -7
		health.max_value = enemy.max_hp
		health.value = enemy.hp
		health.show_percentage = false
		var fill = StyleBoxFlat.new()
		fill.bg_color = Color("b76856")
		health.add_theme_stylebox_override("fill",fill)
		target_button.add_child(health)
		var predicted = ProgressBar.new()
		predicted.mouse_filter = Control.MOUSE_FILTER_IGNORE
		predicted.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
		predicted.offset_top = -7
		predicted.max_value = enemy.max_hp
		predicted.show_percentage = false
		predicted.visible = false
		var predicted_fill = StyleBoxFlat.new()
		predicted_fill.bg_color = GOLD
		predicted.add_theme_stylebox_override("fill",predicted_fill)
		predicted.add_theme_stylebox_override("background",StyleBoxEmpty.new())
		target_button.add_child(predicted)
		prediction_bars[enemy.uid] = predicted
	var hero_status = label("방어 %d  ·  힘 %d" % [battle.hero.block,battle.hero.get("strength",0)] + status_text(battle.hero),13,TEAL)
	hero_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hero_status.set_anchor(SIDE_RIGHT,0.32)
	hero_status.position = Vector2(12,12)
	scene.add_child(hero_status)
	hero_status.tooltip_text = Presenter.status_help(battle.hero)
	preview_label = paragraph(main,"",13,TEAL)
	preview_label.custom_minimum_size.y = 40
	preview_label.max_lines_visible = 2
	preview_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	var bar = HBoxContainer.new()
	main.add_child(bar)
	bar.add_child(label("◈  에너지 %d / 3" % battle.energy,20,GOLD))
	for pile in [{"id":"draw","name":"뽑기"},{"id":"discard","name":"버림"},{"id":"exhaust","name":"소멸"}]:
		var b = button("%s %d" % [pile.name,battle[pile.id].size()],func(): show_pile(pile.id,pile.name))
		b.add_theme_font_size_override("font_size",12)
		b.set_meta("pile",pile.id)
		bar.add_child(b)
	var spacer = Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.add_child(spacer)
	bar.add_child(button("카드 자세히",show_combat_card))
	bar.add_child(button("전투 기록",show_log))
	bar.add_child(button("턴 종료   →",action("end_turn"),true))
	var scroll = ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.follow_focus = true
	main.add_child(scroll)
	var hand = HBoxContainer.new()
	hand.add_theme_constant_override("separation",8)
	scroll.add_child(hand)
	for i in range(battle.hand.size()):
		var card = battle.hand[i]
		var b = card_view(card,145,selected == i)
		b.disabled = card.cost > battle.energy
		b.set_meta("hand_index",i)
		b.tooltip_text += "\n단축키 %d" % (i+1)
		if b.disabled: b.tooltip_text += "\n에너지 부족 · %d 필요 / 현재 %d" % [card.cost,battle.energy]
		b.mouse_entered.connect(func():
			hovered_card = i
			inspected_card = i
			update_preview())
		b.mouse_exited.connect(func():
			if hovered_card == i: hovered_card = -1
			update_preview())
		b.pressed.connect(func(): activate_card(i))
		hand.add_child(b)
		if selected == i: b.call_deferred("grab_focus")
	update_preview()

func status_text(actor: Dictionary) -> String:
	var parts: Array = []
	for key in ["poison","weak","vulnerable","bleed","thorns","evade"]:
		if actor.get(key,0) > 0: parts.append({"poison":"독","weak":"약화","vulnerable":"취약","bleed":"출혈","thorns":"가시","evade":"회피"}[key]+" %d" % actor[key])
	if actor.get("awakened",false): parts.append("각성")
	return "\n"+" · ".join(parts) if not parts.is_empty() else ""

func card_view(card: Dictionary, width: int = 180, highlighted: bool = false, context: String = "", compact: bool = false) -> Button:
	var b = button("",func(): pass)
	b.custom_minimum_size = Vector2(width,104 if compact else 208)
	b.add_theme_stylebox_override("normal",box_style(Color("24272a") if not highlighted else Color("373027"),GOLD if highlighted else Color("655947"),2 if highlighted else 1))
	b.tooltip_text = card.name + "\n" + session.content.describe(card)
	var margin = MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for key in ["margin_left","margin_right","margin_top","margin_bottom"]: margin.add_theme_constant_override(key,10)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(margin)
	var v = VBoxContainer.new()
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_theme_constant_override("separation",3)
	margin.add_child(v)
	v.add_child(label("%d  /  %s" % [card.cost,card.rarity],11,GOLD))
	var name_label = label(card.name + (" +" if card.get("upgraded",false) else ""),15,PAPER)
	name_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if compact:
		name_label.max_lines_visible = 2
		name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	v.add_child(name_label)
	var glyph = Glyph.new()
	glyph.kind = card.icon
	glyph.ink = TEAL if card.icon in ["shield","poison","eye"] else GOLD
	glyph.custom_minimum_size = Vector2(width-20,50 if width < 160 else 58)
	glyph.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if compact: glyph.free()
	else: v.add_child(glyph)
	var description = label(session.content.describe(card),12,PAPER)
	description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if compact:
		description.max_lines_visible = 2
		description.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	v.add_child(description)
	if context != "": v.add_child(label(context,11,TEAL))
	for child in v.get_children(): child.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return b

func reward():
	var loot = session.state.run.reward
	heading("VICTORY", "어둠 너머의 전리품", "골드 +%d   ·   카드 한 장%s 선택하세요." % [loot.gold," 또는 재정비 하나를" if loot.has("alternatives") else "을"])
	var scroll = ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	main.add_child(scroll)
	var page = VBoxContainer.new()
	page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	page.add_theme_constant_override("separation",12)
	scroll.add_child(page)
	if not loot.extras.is_empty(): paragraph(page," / ".join(loot.extras),14,TEAL)
	var row = HBoxContainer.new()
	row.add_theme_constant_override("separation",18)
	page.add_child(row)
	for i in range(loot.cards.size()):
		var column = VBoxContainer.new()
		row.add_child(column)
		var b = card_view(loot.cards[i],225,false,"덱에 같은 기술 %d장" % session.state.run.deck.filter(func(c): return c.id == loot.cards[i].id).size())
		b.custom_minimum_size.y = 238
		b.pressed.connect(action("reward",{"index":i}))
		column.add_child(b)
		var compare = button("효과 / 덱과 비교",func(): show_reward_card(i))
		compare.set_meta("reward_details",i)
		column.add_child(compare)
	if loot.has("alternatives"):
		paragraph(page,"카드를 받는 대신 · 재정비 하나 선택 (둘 다 받을 수는 없습니다)",13,GOLD)
		var options = HBoxContainer.new()
		page.add_child(options)
		for i in range(loot.alternatives.size()):
			var offer = loot.alternatives[i]
			var b = button(offer.name+"\n"+offer.description,action("salvage",{"index":i}))
			b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			b.custom_minimum_size.y = 68
			b.set_meta("salvage_index",i)
			options.add_child(b)
	if not session.state.run.get("pending_gear",{}).is_empty(): main.add_child(button("발견한 장비 확인 / 착용",show_gear_compare,true))
	main.add_child(button("카드를 받지 않고 계속",action("reward",{"index":-1})))

func event_screen():
	var encounter = session.state.run.event
	heading("A TRACE OF THE PAST",encounter.name)
	stage(180)
	paragraph(main,encounter.text,19,PAPER)
	for i in range(encounter.choices.size()):
		var choice = encounter.choices[i]
		var duplicate = choice.kind == "pact" and session.state.run.get("pacts",[]).any(func(p): return p.id == choice.id)
		main.add_child(button(choice.label,action("event",{"index":i}),false,duplicate or session.state.run.gold < choice.get("cost",0)))

func rest_screen():
	heading("BY THE FIRE", "잠시, 검을 내려놓고", "바람이 잦아들었다. 작은 불 옆에서 다음 발걸음을 준비한다.")
	stage(250)
	main.add_child(button("휴식 · 최대 체력의 32% 회복",action("rest",{"mode":"heal"}),true))
	main.add_child(button("연마 · 카드 한 장 강화",action("rest",{"mode":"upgrade"})))
	if session.state.run.get("rules_version",1) >= 3:
		main.add_child(button("정찰 · 다음 전투 첫 턴 카드 +1장 / 시작 방어 +5",action("rest",{"mode":"prepare"})))

func shop():
	heading("THE WANDERING MERCHANT","안개 속 행상인","골드로 기술과 장비를 준비하세요. 할인 품목은 원정마다 달라집니다.")
	var scroll = ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	main.add_child(scroll)
	var grid = GridContainer.new()
	grid.columns = 3
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(grid)
	for i in range(session.state.run.shop.size()):
		var product = session.state.run.shop[i]
		var p = panel(grid)
		p.get_parent().size_flags_horizontal = Control.SIZE_EXPAND_FILL
		p.get_parent().custom_minimum_size.x = 225
		p.add_child(label(product.item.name,17,GOLD))
		var desc = ""
		match product.kind:
			"card": desc = session.content.describe(product.item).replace("\n"," · ")
			"relic": desc = product.item.description
			"equipment": desc = gear_description(product.item)
			"remove": desc = "덱에서 카드 1장 제거"
			_: desc = "카드 1장 강화 / 각인"
		paragraph(p,desc,12)
		var owned = product.kind == "relic" and session.state.run.relics.any(func(r): return r.id == product.item.id)
		p.add_child(button(("보유 중" if owned else ("품절" if product.sold else "%d 골드%s" % [product.price," · 할인" if product.get("discount",false) else ""])),action("buy",{"index":i}),false,product.sold or owned or session.state.run.gold < product.price))
	main.add_child(button("길을 이어간다",action("leave_shop"),true))

func deck_selection():
	var remove = session.state.run.choice.mode == "remove"
	heading("MEMORIES", "지울 기억을 고르세요" if remove else "강화할 기술을 고르세요", "선택한 카드가 이번 원정의 덱에서 사라집니다." if remove else "강화 시 기본 수치가 증가하며, 호환되는 각인이 하나까지 새겨집니다.")
	if session.state.run.choice.get("reward_selection",false):
		paragraph(main,"카드를 확정하면 체력 %d 지불 · 취소하면 원래 보상 선택으로 돌아갑니다." % session.state.run.choice.cost_hp,13,GOLD)
	if session.state.run.choice.back == "shop": paragraph(main,"상점 비용은 이미 지불했습니다. 취소해도 환불되지 않습니다.",13,GOLD)
	var browser = add_browser(main,session.state.run.deck,"remove" if remove else "upgrade")
	var token = session.state.serial
	browser.chosen.connect(func(index): command({"type":"choose_card","index":index,"serial":token}))
	main.add_child(button("선택하지 않고 계속",action("choose_card",{"index":-1})))

func result_screen():
	var run = session.state.run
	var outcome = run.result.outcome
	var title = {"victory":"마침내, 새벽","death":"불꽃은 재가 되어","return":"돌아온 발걸음"}[outcome]
	heading("THE OATH REMAINS",title)
	stage(180)
	var narrative = "왕은 마지막 불씨를 당신에게 건넸다. 지키려 했던 것은 왕좌가 아니라, 돌아올 사람들을 기다리는 작은 불이었다.\n당신은 마을로 돌아가 등불을 걸었다. 이번에는 아무도 어둠 속에서 길을 잃지 않도록."
	if outcome == "death": narrative = "검은 바닥에 떨어졌지만, 약속까지 사라진 것은 아니다.\n마을의 등불지기는 오늘도 문을 열어 둔다. 다음 불씨가 깨어날 때까지."
	elif outcome == "return": narrative = "당신은 살아서 돌아왔다. 마을 사람들은 묻지 않고 불 옆에 자리를 내주었다.\n남은 이야기는 다음 여정에서 이어질 것이다."
	paragraph(main,narrative,18,PAPER)
	main.add_child(label("잔불 +%d   ·   방문 %d지점   ·   처치 %d마리" % [run.result.payout,run.visited,run.kills],20,GOLD))
	paragraph(main,"의뢰 완료" if run.result.quest_done else "의뢰 미완료",14,TEAL)
	if run.get("risk_clears",0) > 0: paragraph(main,"위험 경로 %d회 돌파 · 정산 잔불 +%d 포함" % [run.risk_clears,run.risk_clears*2],13,GOLD)
	main.add_child(button("잿골 마을로   →",action("town"),true))

func modal(title: String) -> VBoxContainer:
	if overlay != null: overlay.queue_free()
	overlay = ColorRect.new()
	overlay.color = Color(0,0,0,0.8)
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(overlay)
	var outer = PanelContainer.new()
	outer.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	outer.offset_left = -420
	outer.offset_right = 420
	outer.offset_top = -285
	outer.offset_bottom = 285
	outer.add_theme_stylebox_override("panel",box_style(Color("111b24"),GOLD))
	overlay.add_child(outer)
	overlay.gui_input.connect(func(event):
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT and not outer.get_global_rect().has_point(event.global_position): close_modal())
	var v = VBoxContainer.new()
	v.add_theme_constant_override("separation",14)
	outer.add_child(v)
	var top = HBoxContainer.new()
	v.add_child(top)
	var title_label = label(title,23,GOLD)
	title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(title_label)
	top.add_child(button("닫기",close_modal))
	return v

func close_modal():
	if overlay != null:
		overlay.queue_free()
		overlay = null

func scroll_modal(title: String) -> VBoxContainer:
	var v = modal(title)
	# Keep save controls accessible when the window is resized.
	var outer = v.get_parent()
	outer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	outer.anchor_left = 0.08
	outer.anchor_right = 0.92
	outer.anchor_top = 0.06
	outer.anchor_bottom = 0.94
	var scroll = ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(scroll)
	var page = VBoxContainer.new()
	page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	page.add_theme_constant_override("separation",10)
	scroll.add_child(page)
	return page

func show_settings():
	var v = scroll_modal("설정 · 저장과 조작")
	paragraph(v,"로컬 저장과 이어하기",20,GOLD)
	paragraph(v,"진행은 이 PC에 자동 저장됩니다. 다음 실행 시 마지막으로 저장한 화면에서 이어집니다.",14)
	settings_save_label = paragraph(v,save_status_text(),14,TEAL if store.error == "" else Color("df998b"))
	var save_path = LineEdit.new()
	save_path.name = "SavePath"
	save_path.text = ProjectSettings.globalize_path(store.path)
	save_path.editable = false
	save_path.tooltip_text = save_path.text
	v.add_child(save_path)
	var actions = HBoxContainer.new()
	v.add_child(actions)
	actions.add_child(button("지금 저장",save_now,true))
	actions.add_child(button("저장 폴더 열기",open_save_folder))
	paragraph(v,"저장 파일을 다른 곳에 복사하면 직접 보관할 수 있습니다. 옮겨서 이어하려면 게임을 종료한 뒤 같은 위치에 덮어쓰세요. .bak은 직전 저장의 자동 백업입니다.",13)
	v.add_child(HSeparator.new())
	paragraph(v,"변경한 설정은 자동 저장되며 다음 실행에도 유지됩니다.",14)
	for option in [{"id":"fast_effects","title":"빠른 전투 연출","text":"효과 사이의 대기 시간을 줄입니다. 규칙과 보상은 같습니다."},{"id":"reduced_motion","title":"움직임 줄이기","text":"화면 흔들림·타격 번쩍임·떠오르는 입자와 배경 움직임을 끕니다. 결과 숫자는 표시합니다."}]:
		var check = CheckButton.new()
		check.text = option.title
		check.button_pressed = settings().get(option.id,false)
		check.set_meta("setting",option.id)
		check.toggled.connect(func(value):
			if not session.state.has("settings"): session.state.settings = {}
			session.state.settings[option.id] = value
			if active_stage != null and is_instance_valid(active_stage): active_stage.reduced_motion = settings().get("reduced_motion",false)
			persist())
		v.add_child(check)
		paragraph(v,option.text,14)
	paragraph(v,"1~9 · 손패 카드 선택 / 사용\nSpace · 턴 종료\nEsc / 우클릭 · 카드 선택 취소\nEsc / 창 바깥 클릭 · 설명 창 닫기\n창 테두리 드래그 · 크기 조절",15,TEAL)

func show_log():
	var v = modal("전투 기록 · 최근 50개")
	var scroll = ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(scroll)
	var page = VBoxContainer.new()
	page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(page)
	var history = session.state.run.get("ui_log",[]).duplicate()
	history.reverse()
	if history.is_empty(): paragraph(page,"다음 행동부터 기록이 쌓입니다. 적의 의도는 전투 화면에서 확인하세요.")
	for line in history: paragraph(page,line,14,TEAL if line.begins_with("▶") else PAPER)

func show_pile(id: String, title: String):
	var v = modal(title+" 더미")
	paragraph(v,"남은 카드의 목록입니다. 표시 순서는 실제 뽑기 순서와 무관합니다." if id == "draw" else ("이번 전투에서 다시 뽑을 수 없는 카드입니다." if id == "exhaust" else "뽑기 더미가 비면 다시 섞이는 카드입니다."),14,TEAL)
	var cards = Presenter.pile_cards(session.state.run.combat[id])
	add_browser(v,cards)

func add_browser(parent, cards: Array, mode: String = "inspect"):
	var browser = CardBrowser.new()
	parent.add_child(browser)
	browser.configure(cards,session.content,card_view,mode)
	return browser

func show_combat_card():
	if busy or session.state.phase != "combat": return
	var index = selected if selected >= 0 else inspected_card
	var battle = session.state.run.combat
	if index < 0 or index >= battle.hand.size():
		var help = modal("카드 상세")
		paragraph(help,"먼저 손패 카드에 마우스를 올리거나 공격 카드를 선택하세요.",18,PAPER)
		return
	var card = battle.hand[index]
	var v = modal(card.name+" · 전투 결과 비교")
	paragraph(v,"비용 %d · 카드 기본 표기: %s" % [card.cost,session.content.describe(card).replace("\n"," / ")],14)
	paragraph(v,"지금 전투의 장비·유물·환경·상태를 반영합니다. 다음 적 턴 전체를 예측하지는 않습니다.",13,TEAL)
	var scroll = ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(scroll)
	var page = VBoxContainer.new()
	page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(page)
	var targets = battle.enemies.filter(func(e): return e.hp > 0).map(func(e): return e.uid) if card.target == "enemy" else [-1]
	for uid in targets:
		var projection = Presenter.preview(battle,index,uid,int(session.state.run.rng.combat))
		var p = panel(page)
		if uid >= 0: p.add_child(label(Presenter.actor_name(battle,uid),17,GOLD))
		paragraph(p,Presenter.preview_text(projection),15,Color("ed9d90") if projection.fatal else PAPER)
	var token = session.state.serial
	v.add_child(button("이 카드 선택" if card.target == "enemy" else "이 카드 사용",func():
		if session.state.serial != token: return
		close_modal()
		if card.target == "enemy":
			selected = index
			render()
		else: activate_card(index),true,card.cost > battle.energy))

func show_reward_card(index: int):
	if session.state.phase != "reward" or index < 0 or index >= session.state.run.reward.cards.size(): return
	var run = session.state.run
	var card = run.reward.cards[index]
	var v = modal(card.name+" · 덱과 비교")
	paragraph(v,session.content.describe(card),17,PAPER)
	var before = CardModel.stats(run.deck)
	var after = CardModel.stats(run.deck+[card])
	paragraph(v,"획득 시 덱 %d → %d장 / 평균 비용 %.2f → %.2f\n공격 %d → %d · 방어 %d → %d · 상태 %d → %d (중복 집계)" % [before.count,after.count,before.average,after.average,before.attack,after.attack,before.block,after.block,before.status,after.status],14,TEAL)
	var owned = run.deck.filter(func(c): return c.id == card.id)
	var scroll = ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(scroll)
	var page = VBoxContainer.new()
	page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(page)
	paragraph(page,"같은 기술 보유 %d장 · 강화와 각인을 포함한 현재 효과" % owned.size(),14,GOLD)
	for old in Presenter.pile_cards(owned): paragraph(page,old.name+(" +" if old.get("upgraded",false) else "")+" · "+session.content.describe(old).replace("\n"," / "),14,PAPER)
	if owned.is_empty(): paragraph(page,"새로운 기술입니다. 덱의 비용 분포와 함께 판단하세요.",14)
	var token = session.state.serial
	v.add_child(button("이 카드 획득",func():
		close_modal()
		command({"type":"reward","index":index,"serial":token}),true))

func show_gear_compare():
	var gear = session.state.run.get("pending_gear",{})
	if gear.is_empty(): return
	var current = session.state.run.equipment[gear.slot]
	var v = modal("장비 비교 · "+("무기" if gear.slot == "weapon" else "방어구"))
	var row = HBoxContainer.new()
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(row)
	for entry in [{"title":"현재 착용","gear":current},{"title":"발견한 장비","gear":gear}]:
		var p = panel(row)
		p.get_parent().size_flags_horizontal = Control.SIZE_EXPAND_FILL
		p.add_child(label(entry.title,13,TEAL))
		p.add_child(label(entry.gear.get("name","미착용"),20,GOLD))
		paragraph(p,gear_description(entry.gear),15,PAPER)
	var before = session.content.gear_bonuses(current)
	var after = session.content.gear_bonuses(gear)
	var changes = []
	var terms = {"attack":"공격 피해","block":"카드 방어","heal":"시작 회복","start_block":"시작 방어","gold":"전투 골드","poison_bonus":"카드 중독","bleed_bonus":"카드 출혈","thorns":"시작 가시","start_evade":"시작 회피","draw":"첫 턴 드로우","exhaust_block":"소멸 시 방어"}
	for key in terms:
		var delta = after.get(key,0)-before.get(key,0)
		if delta != 0: changes.append("%s %+d" % [terms[key],delta])
	paragraph(v,"교체 시 변화 · "+("수치 변화 없음" if changes.is_empty() else " / ".join(changes)),14,TEAL)
	v.add_child(button("새 장비 착용 (같은 슬롯 교체)",func():
		if session.equip_pending():
			persist()
			close_modal()
			render(),true,session.state.phase == "combat"))

func show_help():
	var v = modal("잔불을 지키는 법")
	var scroll = ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(scroll)
	var page = VBoxContainer.new()
	page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(page)
	v = page
	paragraph(v,"1.4 덱 관리 · 목록에서 이름·효과·각인을 검색하고 분류·정렬합니다. 강화·제거는 카드를 고른 뒤 확정합니다. 새 각인은 미리 뽑지 않고 보장 수치만 보여줍니다. 전투의 카드 자세히에서 적별 결과를, 보상의 효과 / 덱과 비교에서 획득 후 구성을 확인하세요.",14,TEAL)
	paragraph(v,"1. 마을에서 출발하고 축복 하나를 고릅니다. 지도에서 연결된 지점을 선택하세요.\n\n2. 매 턴 에너지 3, 손패 5장. 카드 비용은 왼쪽 위 숫자입니다. 공격 카드를 누른 뒤 적을 클릭하세요. 방어·회복 카드는 즉시 사용됩니다.\n\n3. 턴 종료 시 예고된 적 행동이 실행됩니다. 방어는 다음 내 턴 시작에 초기화되고, 버린 카드는 뽑기 더미가 비면 다시 섞입니다. 소멸은 이번 전투에서 제외됩니다.\n\n4. 중독은 적은 행동 전, 플레이어는 모든 적 행동 후 발동하며 1 감소합니다. 약화는 공격 피해 −25%, 취약은 받는 피해 +50%. 힘은 전투 동안 유지됩니다. 방어 파괴는 현재 방어를 없앱니다.\n\n5. 전투 보상과 상점으로 덱을 성장시키세요. 장비는 무기·방어구 하나씩, 각인은 카드 1개 / 장비 2개까지입니다.\n\n6. 숲과 폐성에서 각각 6지점을 지나 왕을 쓰러뜨리세요. 사망·귀환 시 원정 물품은 사라지고 잔불과 마을 해금은 남습니다.\n\n마우스로 조작합니다. 카드가 많으면 가로 스크롤할 수 있습니다. 모든 행동 뒤 자동 저장됩니다.",15,PAPER)
	paragraph(v,"1.2 전술 확장 · 출발 화면에서 시작 전술 3개 중 하나를 선택한 뒤 축복을 받습니다. 전술마다 12장 덱과 이익·대가가 다릅니다. 전투 후에는 카드 3장 중 1장 또는 무작위 재정비 2개 중 1개를 고릅니다. 카드 제거의 체력 5는 카드를 확정할 때 지불하며 취소하면 보상으로 돌아갑니다. 모닥불의 정찰은 회복·강화 대신 다음 전투 첫 턴 카드 +1장과 방어 +5를 준비합니다. 준비는 첫 턴 카드 +2장 / 방어 +12까지 누적되고 다음 전투에서 한 번 소비됩니다.",14,GOLD)

	paragraph(v,"확장 규칙 · 출혈은 공격 카드 사용 / 공격 행동 직전에 중첩만큼 체력을 잃고 1 감소합니다. 가시는 회피되지 않은 공격마다 공격자에게 방어 무시 피해를 반사합니다. 회피는 다음 공격을 막고 1 감소하며 최대 3입니다. 정화는 독·출혈·약화·취약을 지웁니다.\n환경은 막마다 고정되고, 지도에 표시된 징조와 적의 특성은 원정 효과에서 확인할 수 있습니다. 유물 2개를 모으면 조합 효과가 발동하며 계약은 이번 원정 동안 유지됩니다. 재의 왕은 턴 시작에 체력이 절반 이하이면 1회 각성합니다.\nv1.4.0 · 창 테두리를 드래그해 크기를 바꿀 수 있습니다.",14,TEAL)

func show_variants():
	var v = modal("이번 원정의 효과")
	var scroll = ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(scroll)
	var page = VBoxContainer.new()
	page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(page)
	var run = session.state.run
	var climate = session.variants.weather(run)
	if run.get("rules_version",1) >= 3:
		paragraph(page,"시작 전술 · "+run.style.name+" / "+run.style.description,15,GOLD)
		var queued = run.next_bonuses
		if not queued.is_empty(): paragraph(page,"다음 전투 준비 · 첫 턴 카드 +%d장 / 시작 방어 +%d (누적 상한 2장 / 12)" % [queued.get("draw",0),queued.get("start_block",0)],14,TEAL)
	paragraph(page,"환경 · "+(climate.name+" / "+climate.description if not climate.is_empty() else "이전 버전 원정 · 기존 규칙으로 이어집니다."),17,TEAL)
	if run.get("rules_version",1) >= 2:
		if session.state.phase in ["combat","reward","event","shop","rest","deck_choice"]:
			var node = run.map[run.act][run.depth][run.lane]
			if node.has("omen"):
				var omen = session.variants.omen(node)
				paragraph(page,"현재 징조 · "+omen.name+" / "+omen.description,15,GOLD)
		paragraph(page,"매복·금단의 유적·군집·강철 행렬에서 승리하면 정산 잔불이 각각 2개 증가합니다.",13)
	for pact in run.get("pacts",[]): paragraph(page,"계약 · "+pact.name+" / "+pact.description,14,Color("df998b"))
	if session.state.phase == "combat":
		for enemy in run.combat.enemies:
			if enemy.has("trait"): paragraph(page,enemy.name+" · "+enemy.trait.name+" / "+enemy.trait.description,14,PAPER)
	paragraph(page,"유물 조합은 덱 / 장비 / 유물에서 필요한 유물과 발동 상태를 확인하세요.",14)

func show_npc(person: Dictionary):
	var v = modal(person.name)
	var quotes = {"market":"좋은 검도 빈 배를 채워주진 못하지. 시장에 다시 불을 켜자고.","cards":"우리가 잊어버린 이름을 기록하는 일이에요. 당신의 이야기도 여기에 남겠죠.","blessings":"등불 하나면 충분할 때도 있소. 돌아올 길을 기억하게 해주니까."}
	paragraph(v,"“"+quotes[person.id]+"”",22,PAPER)
	paragraph(v,person.role + "\n" + person.text,17,TEAL)
	paragraph(v,"보관한 잔불 %d / 필요한 잔불 %d" % [session.state.meta.embers,person.cost],16,GOLD)
	var owned = person.id in session.state.meta.unlocks
	v.add_child(button("복구 완료" if owned else "잔불 %d개로 복구" % person.cost,func():
		close_modal()
		command({"type":"unlock","id":person.id,"serial":session.state.serial}),true,owned or session.state.meta.embers < person.cost))
	paragraph(v,"이번 원정 의뢰는 출발할 때 자동으로 배정됩니다. 완료 후 귀환하면 보상이 함께 정산됩니다.",14)

func confirm_return():
	var v = modal("불빛을 따라 돌아갈까요")
	paragraph(v,"현재 원정을 마치고 진행도와 완료한 의뢰에 따른 잔불을 받습니다.\n이번 원정의 카드·장비·유물·골드는 모두 사라집니다.",20,PAPER)
	v.add_child(button("원정을 마치고 마을로 귀환",func():
		close_modal()
		command({"type":"return","serial":session.state.serial}),true))

func gear_description(gear: Dictionary) -> String:
	if gear.is_empty(): return "없음"
	return session.content.gear_description(gear)

func show_inventory(view: String = "deck"):
	var v = modal("기억과 유산")
	var run = session.state.run
	var tabs = HBoxContainer.new()
	v.add_child(tabs)
	for item in [{"id":"deck","name":"덱 관리"},{"id":"gear","name":"장비"},{"id":"relics","name":"유물·조합"}]:
		tabs.add_child(button(item.name,func(): show_inventory(item.id),view == item.id))
	if view == "deck":
		add_browser(v,run.deck)
		return
	var scroll = ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(scroll)
	var contents = VBoxContainer.new()
	contents.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(contents)
	if view == "relics":
		paragraph(contents,"유물  /  " + ("없음" if run.relics.is_empty() else "\n".join(run.relics.map(func(r): return r.name+" · "+r.description))),14,TEAL)
		if run.get("rules_version",1) >= 2:
			var owned = run.relics.map(func(r): return r.id)
			for synergy in session.content.data.synergies:
				var count = synergy.requires.filter(func(id): return id in owned).size()
				var required = synergy.requires.map(func(id): return session.content.get_item("relics",id).name)
				paragraph(contents,("발동 " if count == 2 else "준비 ")+synergy.name+" (%d/2) · " % count+" + ".join(required)+"\n"+synergy.description,13,GOLD if count == 2 else MUTED)
		return
	for slot in ["weapon","armor"]:
		var gear = run.equipment[slot]
		paragraph(contents,("무기" if slot == "weapon" else "방어구") + "  /  " + (gear.name if not gear.is_empty() else "미착용") + "\n" + gear_description(gear),15,PAPER)
	if not run.get("pending_gear",{}).is_empty():
		var gear = run.pending_gear
		paragraph(contents,"새 장비  /  " + gear.name + "\n" + gear_description(gear),15,GOLD)
		contents.add_child(button("새 장비 비교 / 착용",show_gear_compare))

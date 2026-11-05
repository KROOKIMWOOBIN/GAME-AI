extends VBoxContainer
signal chosen(index)
const Model = preload("res://game/ui/card_browser_model.gd")
var cards: Array = []
var content
var maker: Callable
var mode = "inspect"
var search: LineEdit
var category: OptionButton
var ordering: OptionButton
var summary: Label
var detail: Label
var grid: GridContainer
var confirm_button: Button
var selected_index = -1
var visible_indices: Array = []

func configure(source: Array, definitions, card_maker: Callable, selection_mode: String = "inspect"):
	cards = source.duplicate(true)
	content = definitions
	maker = card_maker
	mode = selection_mode
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation",8)
	var tools = HBoxContainer.new()
	add_child(tools)
	search = LineEdit.new()
	search.name = "CardSearch"
	search.placeholder_text = "이름·효과·각인 검색"
	search.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	search.custom_minimum_size.y = 38
	tools.add_child(search)
	category = OptionButton.new()
	category.name = "CardFilter"
	for item in Model.FILTERS: category.add_item(item.name)
	tools.add_child(category)
	ordering = OptionButton.new()
	ordering.name = "CardSort"
	for title in Model.SORTS: ordering.add_item(title)
	tools.add_child(ordering)
	var clear = Button.new()
	clear.text = "초기화"
	clear.pressed.connect(func():
		search.text = ""
		category.select(0)
		ordering.select(0)
		refresh())
	tools.add_child(clear)
	summary = make_label("",13,Color("91c9bd"))
	add_child(summary)
	var inspector = PanelContainer.new()
	inspector.custom_minimum_size.y = 106
	add_child(inspector)
	var inspection_scroll = ScrollContainer.new()
	inspection_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	inspector.add_child(inspection_scroll)
	detail = make_label("카드를 클릭해 자세한 효과를 확인하세요.",14,Color("eee4d1"))
	detail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	inspection_scroll.add_child(detail)
	var scroll = ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.follow_focus = true
	add_child(scroll)
	grid = GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation",8)
	grid.add_theme_constant_override("v_separation",8)
	scroll.add_child(grid)
	if mode != "inspect":
		confirm_button = Button.new()
		confirm_button.text = "강화 확정" if mode == "upgrade" else "제거 확정"
		confirm_button.custom_minimum_size.y = 42
		var style = StyleBoxFlat.new()
		style.bg_color = Color("4a3426")
		style.border_color = Color("dfb373")
		style.set_border_width_all(1)
		style.set_corner_radius_all(4)
		confirm_button.add_theme_stylebox_override("normal",style)
		confirm_button.add_theme_color_override("font_color",Color("dfb373"))
		confirm_button.pressed.connect(func():
			if selected_index >= 0: chosen.emit(selected_index))
		add_child(confirm_button)
	search.text_changed.connect(func(_value): refresh())
	category.item_selected.connect(func(_index): refresh())
	ordering.item_selected.connect(func(_index): refresh())
	refresh()

func make_label(text_value: String, font_size: int, color: Color) -> Label:
	var result = Label.new()
	result.text = text_value
	result.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	result.add_theme_font_size_override("font_size",font_size)
	result.add_theme_color_override("font_color",color)
	return result

func refresh():
	selected_index = -1
	detail.text = "카드를 클릭해 자세한 효과를 확인하세요." if mode == "inspect" else "카드를 고르고 효과를 확인한 뒤 아래에서 확정하세요."
	if confirm_button != null: confirm_button.disabled = true
	for child in grid.get_children():
		grid.remove_child(child)
		child.queue_free()
	var entries = Model.query(cards,content,search.text,Model.FILTERS[category.selected].id,ordering.selected)
	visible_indices = entries.map(func(e): return e.index)
	var s = Model.stats(cards)
	summary.text = "총 %d장 · 결과 %d장 · 평균 비용 %.2f · 강화 %d · 소멸 %d\n비용 0 / 1 / 2 / 3+ : %d / %d / %d / %d   |   공격 %d · 방어 %d · 상태 %d (중복 집계)" % [s.count,entries.size(),s.average,s.upgraded,s.exhaust,s.curve[0],s.curve[1],s.curve[2],s.curve[3],s.attack,s.block,s.status]
	for entry in entries:
		var b = maker.call(entry.card,174,false,"",true)
		b.set_meta("browser_index",entry.index)
		b.pressed.connect(func(): inspect(entry.index))
		grid.add_child(b)
	if entries.is_empty(): grid.add_child(make_label("조건에 맞는 카드가 없습니다. 검색어나 분류를 초기화하세요.",14,Color("dfb373")))

func inspect(index: int):
	if index < 0 or index >= cards.size(): return
	selected_index = index
	var card = cards[index]
	detail.text = "%s%s · 비용 %d · %s\n%s" % [card.name," +" if card.get("upgraded",false) else "",card.cost,card.rarity,content.describe(card).replace("\n"," / ")]
	for child in grid.get_children():
		if child is Button: child.modulate = Color(1.15,1.12,0.92) if child.get_meta("browser_index",-1) == index else Color.WHITE
	if mode == "upgrade":
		if card.get("upgraded",false): detail.text += "\n이미 강화된 카드입니다. 다른 카드를 고르세요."
		else:
			detail.text += "\n강화 보장 효과 → "+content.describe(content.upgrade_preview(card)).replace("\n"," / ")
			if card.get("affix","") == "": detail.text += "\n호환 각인 1개가 추가로 무작위 부여됩니다. 미리 보기에서는 재추첨하지 않습니다."
	elif mode == "remove": detail.text += "\n확정하면 이 카드만 원정 덱에서 제거합니다."
	if confirm_button != null: confirm_button.disabled = (mode == "upgrade" and card.get("upgraded",false)) or (mode == "remove" and cards.size() <= 5)

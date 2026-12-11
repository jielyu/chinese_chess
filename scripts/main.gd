extends Node2D
## 游戏总控：持有规则对象与棋盘视图，构建 HUD，处理走子流程 / 悔棋 / 人机对战。

const LogicScript := preload("res://scripts/game_logic.gd")
const AIScript := preload("res://scripts/ai.gd")
const FontScript := preload("res://scripts/cjk_font.gd")
const CardScript := preload("res://scripts/ui_side_card.gd")
const RowScript := preload("res://scripts/ui_captured_row.gd")
const BtnScript := preload("res://scripts/ui_game_button.gd")
const NotationScript := preload("res://scripts/notation.gd")
const FlightScript := preload("res://scripts/capture_flight.gd")

const HELP_TEXT := "玩法说明\n\n" \
	+ "· 点击己方棋子：高亮所有可走点，点击落点完成走子，右键取消选择。\n" \
	+ "· 人机对战：你执红（下方），AI 执黑自动应招；双人同玩：红黑轮流走子。\n" \
	+ "· 自动判定：将军、将杀、困毙、三次重复局面判和。\n" \
	+ "· 快捷键：H 或 ? 开关本说明；Esc 关闭。"

enum Mode { TWO_PLAYER, VS_AI }

var game  # XiangqiGame 实例，由 _ready 注入
var mode: int = Mode.VS_AI  # 默认人机对战：你执红，AI 执黑自动走棋
var busy := false        # 动画 / AI 期间锁输入
var ai_job := 0          # AI 任务代号，用于取消过期的 AI 调用
var sel := Vector2i(-1, -1)
var hints: Array = []
var red_captured: Array = []    # 红方吃掉的棋子（黑子编码）
var black_captured: Array = []  # 黑方吃掉的棋子（红子编码）

var _hud_font: Font
var result_dialog: Panel
var result_title: Label
var result_sub: Label
var _result_shown := false
var mode_btn: Button
var diff_btn: Button
var export_btn: Button
var save_dialog: FileDialog
var toast: Label
var red_card: CardScript
var black_card: CardScript
var red_cap_row: RowScript
var black_cap_row: RowScript
var help_panel: Control
var _flights: Array = []  # 进行中的吃子飞行动画
var sfx: Node
var difficulty: int = 1  # 0=简单 1=普通 2=困难
const DIFF_NAMES := ["简单", "普通", "困难"]


func _ready() -> void:
	game = LogicScript.new()
	sfx = preload("res://scripts/sound_fx.gd").new()
	add_child(sfx)
	_hud_font = FontScript.make()
	var board := $Board
	board.game = game
	board.cell_clicked.connect(_on_cell_clicked)
	board.cancel_requested.connect(_on_cancel)
	_build_hud()
	_refresh()


# ---------------------------------------------------------------- HUD

func _build_hud() -> void:
	var hud: CanvasLayer = $HUD
	var x := 800.0

	# 上：黑方状态区（与棋盘方位一致：黑上红下）
	black_card = CardScript.new()
	black_card.side = game.BLACK
	black_card.glyph = "將"
	black_card.position = Vector2(x, 16)
	black_card.size = Vector2(110, 150)
	hud.add_child(black_card)
	black_cap_row = RowScript.new()
	black_cap_row.position = Vector2(x, 174)
	black_cap_row.size = Vector2(395, 96)
	black_cap_row.by_color = Color(0.45, 0.47, 0.54)
	hud.add_child(black_cap_row)

	# 中：功能按钮 + 结果文本
	var btn_new := BtnScript.new()
	btn_new.text = "新对局"
	btn_new.position = Vector2(x, 282)
	btn_new.size = Vector2(190, 52)
	btn_new.add_theme_font_override("font", _hud_font)
	btn_new.add_theme_font_size_override("font_size", 22)
	btn_new.pressed.connect(_on_new)
	hud.add_child(btn_new)
	var btn_undo := BtnScript.new()
	btn_undo.text = "悔棋"
	btn_undo.position = Vector2(x + 205, 282)
	btn_undo.size = Vector2(190, 52)
	btn_undo.add_theme_font_override("font", _hud_font)
	btn_undo.add_theme_font_size_override("font_size", 22)
	btn_undo.pressed.connect(_on_undo)
	hud.add_child(btn_undo)
	mode_btn = BtnScript.new()
	mode_btn.position = Vector2(x, 350)
	mode_btn.size = Vector2(395, 52)
	mode_btn.add_theme_font_override("font", _hud_font)
	mode_btn.add_theme_font_size_override("font_size", 22)
	mode_btn.pressed.connect(_on_mode_toggle)
	hud.add_child(mode_btn)
	diff_btn = BtnScript.new()
	diff_btn.position = Vector2(x, 418)
	diff_btn.size = Vector2(395, 52)
	diff_btn.add_theme_font_override("font", _hud_font)
	diff_btn.add_theme_font_size_override("font_size", 22)
	diff_btn.pressed.connect(_on_diff_toggle)
	hud.add_child(diff_btn)
	export_btn = BtnScript.new()
	export_btn.text = "导出棋谱"
	export_btn.position = Vector2(x, 486)
	export_btn.size = Vector2(395, 52)
	export_btn.add_theme_font_override("font", _hud_font)
	export_btn.add_theme_font_size_override("font_size", 22)
	export_btn.pressed.connect(_on_export)
	hud.add_child(export_btn)
	save_dialog = FileDialog.new()
	save_dialog.file_mode = FileDialog.FILE_MODE_SAVE_FILE
	save_dialog.access = FileDialog.ACCESS_FILESYSTEM
	save_dialog.title = "保存棋谱（JSON）"
	save_dialog.filters = PackedStringArray(["*.json ; JSON 棋谱"])
	save_dialog.file_selected.connect(_on_export_chosen)
	add_child(save_dialog)
	var exp_dir := ProjectSettings.globalize_path("res://exports")
	DirAccess.make_dir_recursive_absolute(exp_dir)
	save_dialog.current_dir = exp_dir
	toast = Label.new()
	toast.position = Vector2(198, 6)
	toast.size = Vector2(420, 30)
	toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	toast.add_theme_font_override("font", _hud_font)
	toast.add_theme_font_size_override("font_size", 18)
	toast.add_theme_color_override("font_color", Color(0.95, 0.85, 0.55))
	toast.visible = false
	hud.add_child(toast)

	# 下：红方状态区（与黑方镜像对称：吃子行在上、帥徽章在下）
	red_card = CardScript.new()
	red_card.side = game.RED
	red_card.glyph = "帥"
	red_card.position = Vector2(x, 694)
	red_card.size = Vector2(110, 150)
	hud.add_child(red_card)
	red_cap_row = RowScript.new()
	red_cap_row.position = Vector2(x, 600)
	red_cap_row.size = Vector2(395, 96)
	red_cap_row.by_color = Color(0.70, 0.16, 0.12)
	hud.add_child(red_cap_row)

	# 帮助按钮与快捷键提示
	var help_btn := BtnScript.new()
	help_btn.text = "?"
	help_btn.position = Vector2(x + 340, 16)
	help_btn.size = Vector2(55, 55)
	help_btn.add_theme_font_override("font", _hud_font)
	help_btn.add_theme_font_size_override("font_size", 26)
	help_btn.pressed.connect(_toggle_help)
	hud.add_child(help_btn)
	_build_result_dialog(hud)
	_build_help(hud)


## 终局对话框：悬于棋盘正上方，展示胜负与成因
func _build_result_dialog(hud: CanvasLayer) -> void:
	var d := Panel.new()
	d.position = Vector2(198, 308)
	d.size = Vector2(420, 260)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.12, 0.08, 0.05, 0.97)
	sb.border_color = Color(0.80, 0.62, 0.28)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(12)
	sb.shadow_color = Color(0, 0, 0, 0.6)
	sb.shadow_size = 14
	sb.set_content_margin_all(0)
	d.add_theme_stylebox_override("panel", sb)
	d.mouse_filter = Control.MOUSE_FILTER_STOP
	d.visible = false
	hud.add_child(d)
	result_dialog = d

	result_title = _mk_child_label(d, "", Vector2(30, 56), 360, 64, 48,
		HORIZONTAL_ALIGNMENT_CENTER, Color(0.95, 0.75, 0.30))
	result_sub = _mk_child_label(d, "", Vector2(30, 126), 360, 32, 22,
		HORIZONTAL_ALIGNMENT_CENTER, Color(0.85, 0.78, 0.60))

	var b_new := BtnScript.new()
	b_new.text = "新对局"
	b_new.position = Vector2(40, 180)
	b_new.size = Vector2(160, 52)
	b_new.add_theme_font_override("font", _hud_font)
	b_new.add_theme_font_size_override("font_size", 22)
	b_new.pressed.connect(_on_new)
	d.add_child(b_new)

	var b_close := BtnScript.new()
	b_close.text = "关闭"
	b_close.position = Vector2(220, 180)
	b_close.size = Vector2(160, 52)
	b_close.add_theme_font_override("font", _hud_font)
	b_close.add_theme_font_size_override("font_size", 22)
	b_close.pressed.connect(_on_dialog_close)
	d.add_child(b_close)


func _mk_child_label(parent: Control, text: String, pos: Vector2, w: int, h: int,
		fs: int, align: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.position = pos
	l.size = Vector2(w, h)
	l.horizontal_alignment = align
	l.add_theme_font_override("font", _hud_font)
	l.add_theme_font_size_override("font_size", fs)
	l.add_theme_color_override("font_color", color)
	parent.add_child(l)
	return l


func _show_result() -> void:
	var title := "和 棋"
	var sub := "三次重复局面"
	var color := Color(0.80, 0.80, 0.78)
	if not game.draw_by_repetition():
		var w: int = game.winner()
		title = "红方胜" if w == game.RED else "黑方胜"
		sub = "将杀" if game.is_in_check(game.turn) else "困毙"
		color = Color(0.95, 0.75, 0.30) if w == game.RED else Color(0.75, 0.78, 0.85)
	result_title.text = title
	result_title.add_theme_color_override("font_color", color)
	result_sub.text = sub
	result_dialog.visible = true
	_result_shown = true


func _on_dialog_close() -> void:
	result_dialog.visible = false


func _build_help(hud: CanvasLayer) -> void:
	help_panel = Control.new()
	help_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	help_panel.visible = false
	var bg := ColorRect.new()
	bg.color = Color(0.0, 0.0, 0.0, 0.55)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.gui_input.connect(_on_help_bg)
	help_panel.add_child(bg)
	var panel := Panel.new()
	panel.position = Vector2(280, 240)
	panel.size = Vector2(680, 380)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.13, 0.09, 0.06, 0.97)
	sb.border_color = Color(0.72, 0.55, 0.25)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(12)
	panel.add_theme_stylebox_override("panel", sb)
	help_panel.add_child(panel)
	var lbl := Label.new()
	lbl.text = HELP_TEXT
	lbl.position = Vector2(28, 24)
	lbl.size = Vector2(624, 332)
	lbl.add_theme_font_override("font", _hud_font)
	lbl.add_theme_font_size_override("font_size", 20)
	lbl.add_theme_color_override("font_color", Color(0.92, 0.86, 0.72))
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	panel.add_child(lbl)
	hud.add_child(help_panel)


func _mk_label(hud: CanvasLayer, text: String, pos: Vector2, size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.position = pos
	l.add_theme_font_override("font", _hud_font)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	hud.add_child(l)
	return l


# ---------------------------------------------------------------- 帮助开关

func _unhandled_key_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	var kc: int = event.keycode
	if kc == KEY_H or kc == KEY_F1 or kc == KEY_SLASH or kc == KEY_QUESTION:
		_toggle_help()
	elif kc == KEY_ESCAPE and help_panel != null and help_panel.visible:
		help_panel.visible = false


func _toggle_help() -> void:
	if help_panel != null:
		help_panel.visible = not help_panel.visible


func _on_help_bg(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		help_panel.visible = false


# ---------------------------------------------------------------- 交互流程

func _on_cell_clicked(r: int, c: int) -> void:
	if busy or game.is_over():
		return
	# 若点击的是合法落点，执行走子
	for h in hints:
		if h.tr == r and h.tc == c:
			_do_move(h)
			return
	var p: int = game.board[r][c]
	if p != 0 and game.side_of(p) == game.turn:
		if mode == Mode.VS_AI and game.turn == game.BLACK:
			return  # 人机模式下只允许执红
		sel = Vector2i(c, r)
		hints = game.legal_moves_from(r, c)
	else:
		sel = Vector2i(-1, -1)
		hints = []
	_sync_board()


func _on_cancel() -> void:
	if sel.x >= 0:
		sel = Vector2i(-1, -1)
		hints = []
		_sync_board()


func _do_move(m: Dictionary) -> void:
	busy = true
	sel = Vector2i(-1, -1)
	hints = []
	if m.captured != 0:
		var is_red: bool = game.side_of(m.piece) == game.RED
		var list: Array = red_captured if is_red else black_captured
		var dst: RowScript = red_cap_row if is_red else black_cap_row
		var idx: int = list.size()
		list.append(m.captured)
		dst.pending.append(idx)
		dst.queue_redraw()
		_spawn_flight(m.captured, m.tr, m.tc, dst, idx)
		sfx.play("capture")
	else:
		sfx.play("move")
	game.apply_move(m)
	_sync_board()
	$Board.play_move_anim(m, _on_move_done)


func _on_move_done() -> void:
	busy = false
	_refresh()
	if game.is_over():
		sfx.play("end")
	elif game.is_in_check(game.turn):
		sfx.play("check")
	if mode == Mode.VS_AI and game.turn == game.BLACK and not game.is_over():
		_ai_turn()


func _ai_turn() -> void:
	ai_job += 1
	var job := ai_job
	black_card.thinking = true
	black_card.queue_redraw()
	await get_tree().create_timer(0.3).timeout
	if job != ai_job:
		return
	var depth := 2
	var budget := 1200
	if difficulty == 0:
		depth = 1
		budget = 0
	elif difficulty == 2:
		depth = 3
		budget = 3500
	var m: Dictionary = {}
	var all_moves: Array = game.legal_moves(game.turn)
	if difficulty == 0 and not all_moves.is_empty() and randf() < 0.35:
		m = all_moves[randi() % all_moves.size()]
	else:
		m = AIScript.best_move(game, depth, budget)
	black_card.thinking = false
	black_card.queue_redraw()
	if job != ai_job or m.is_empty():
		return
	_do_move(m)


# ---------------------------------------------------------------- 按钮

func _on_export() -> void:
	save_dialog.popup_centered()


func _result_text() -> String:
	if not game.is_over():
		return "对局进行中"
	if game.draw_by_repetition():
		return "和棋（三次重复局面）"
	var w: int = game.winner()
	var side: String = "红方" if w == game.RED else "黑方"
	return side + "胜（" + ("将杀" if game.is_in_check(game.turn) else "困毙") + "）"


func _on_export_chosen(path: String) -> void:
	var meta := {
		"date": Time.get_datetime_string_from_system(false, true),
		"mode": "人机（你执红）" if mode == Mode.VS_AI else "双人同玩",
		"diff": DIFF_NAMES[difficulty],
		"result": _result_text(),
	}
	var text: String = JSON.stringify(NotationScript.game_dict(game.history, meta), "\t")
	var f := FileAccess.open(path, FileAccess.WRITE)
	var target := path
	if f == null:
		# 首选位置无写权限（macOS 目录授权限制等）→ 回退到项目内 exports/
		var exp_dir := ProjectSettings.globalize_path("res://exports")
		DirAccess.make_dir_recursive_absolute(exp_dir)
		var ts := Time.get_date_string_from_system() + "_" + Time.get_time_string_from_system().replace(":", "-")
		target = exp_dir.path_join("棋谱_%s.json" % ts)
		f = FileAccess.open(target, FileAccess.WRITE)
	if f == null:
		_show_toast("导出失败：" + error_string(FileAccess.get_open_error()))
		return
	f.store_string(text)
	f.close()
	export_btn.text = "已导出 ✓"
	var t := get_tree().create_timer(1.6)
	t.timeout.connect(_reset_export_label)
	_show_toast("已导出：" + target)


func _show_toast(msg: String) -> void:
	toast.text = msg
	toast.visible = true
	var t := get_tree().create_timer(3.5)
	t.timeout.connect(_hide_toast)


func _hide_toast() -> void:
	toast.visible = false


func _reset_export_label() -> void:
	export_btn.text = "导出棋谱"


func _on_new() -> void:
	ai_job += 1
	black_card.thinking = false
	black_card.queue_redraw()
	_cancel_flights()
	busy = false
	game.reset()
	red_captured.clear()
	black_captured.clear()
	sel = Vector2i(-1, -1)
	hints = []
	_refresh()


func _on_undo() -> void:
	if busy or game.history.is_empty():
		return
	ai_job += 1  # 取消可能正在等待的 AI
	black_card.thinking = false
	black_card.queue_redraw()
	_cancel_flights()
	var pops := 1
	if mode == Mode.VS_AI:
		pops = 2  # 人机模式一次退回人族这一步之前
	while pops > 0 and not game.history.is_empty():
		game.undo_move()
		pops -= 1
	_rebuild_captures()
	sel = Vector2i(-1, -1)
	hints = []
	_refresh()


func _on_mode_toggle() -> void:
	mode = (mode + 1) % 2
	ai_job += 1
	black_card.thinking = false
	black_card.queue_redraw()
	_refresh()
	if mode == Mode.VS_AI and game.turn == game.BLACK and not busy and not game.is_over():
		_ai_turn()


func _on_diff_toggle() -> void:
	difficulty = (difficulty + 1) % 3
	_refresh()


func _rebuild_captures() -> void:
	red_captured.clear()
	black_captured.clear()
	for m in game.history:
		if m.captured != 0:
			if game.side_of(m.piece) == game.RED:
				red_captured.append(m.captured)
			else:
				black_captured.append(m.captured)


# ------------------------------------------------- 吃子飞行动画

func _spawn_flight(piece: int, row: int, col: int, dst: RowScript, idx: int) -> void:
	var f := FlightScript.new()
	f.piece = piece
	f.from = $Board.global_position + $Board.cell_pos(col, row)
	f.to = dst.position + dst.slot_center(idx)
	f.duration = 0.55
	f.landed.connect(_on_flight_landed.bind(dst, idx))
	$HUD.add_child(f)
	_flights.append(f)


func _on_flight_landed(dst: RowScript, idx: int) -> void:
	dst.pending.erase(idx)
	dst.queue_redraw()


func _cancel_flights() -> void:
	for f in _flights:
		if is_instance_valid(f):
			f.queue_free()
	_flights.clear()
	red_cap_row.pending.clear()
	black_cap_row.pending.clear()


# ---------------------------------------------------------------- 状态刷新

func _sync_board() -> void:
	var board := $Board
	board.sel = sel
	board.hints = hints
	board.queue_redraw()


func _refresh() -> void:
	_sync_board()
	var over: bool = game.is_over()
	# 棋盘上的将军标记
	if not over and game.is_in_check(game.turn):
		$Board.check_cell = game.find_king(game.turn)
	else:
		$Board.check_cell = Vector2i(-1, -1)
	# 状态卡：轮到谁 / 是否被将军
	red_card.active = not over and game.turn == game.RED
	black_card.active = not over and game.turn == game.BLACK
	red_card.checked = not over and game.is_in_check(game.RED)
	black_card.checked = not over and game.is_in_check(game.BLACK)
	red_card.queue_redraw()
	black_card.queue_redraw()
	# 终局对话框（只弹一次；悔棋回到对局时隐藏并复位，故可再次弹出）
	if over:
		if not _result_shown:
			_show_result()
	else:
		_result_shown = false
		result_dialog.visible = false
	# 缴获图标
	red_cap_row.pieces = red_captured
	black_cap_row.pieces = black_captured
	red_cap_row.queue_redraw()
	black_cap_row.queue_redraw()
	mode_btn.text = "模式：人机（你执红）" if mode == Mode.VS_AI else "模式：双人同玩"
	diff_btn.text = "难度：" + DIFF_NAMES[difficulty]
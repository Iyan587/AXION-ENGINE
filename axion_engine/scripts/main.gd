extends Control

const APP_TITLE := "AXION Engine"
const APP_VERSION := "0.3.7"
const LOCALHOST_NAME := "localhost"
const LOOPBACK_HOST := "127.0.0.1"
const LAN_BIND_HOST := "0.0.0.0"
const DEFAULT_PORT := 8080
const INTERNAL_ROOT := "user://htdocs"
const STARTER_FILE := "index.php"
const USER_SETTINGS_PATH := "user://axion_settings.cfg"

const C_BG := Color("#080D18")
const C_SURFACE := Color("#111B2C")
const C_SURFACE_2 := Color("#17253A")
const C_LINE := Color("#263852")
const C_TEXT := Color("#F3F7FF")
const C_MUTED := Color("#8EA2BE")
const C_CYAN := Color("#4ED8E8")
const C_BLUE := Color("#648BFF")
const C_GREEN := Color("#56E0A2")
const C_RED := Color("#FF7385")
const C_AMBER := Color("#F4C66A")

var server_pid: int = -1
var server_running := false
var server_starting := false
var auto_start_enabled := true
var lan_access_enabled := true
var selected_file := "index.php"
var root_dir := INTERNAL_ROOT
var bridge: Object = null  # plugin Android, dipakai bila htdocs publik siap
var sql_state_label: Label
var pma_state_label: Label
var loaded_text := ""  # isi editor saat dimuat, untuk tahu apakah diubah
var file_names: Array[String] = []
var log_messages: Array[String] = []
var active_page := "Overview"

var status_label: Label
var status_panel: PanelContainer
var runtime_label: Label
var url_label: Label
var lan_url_label: Label
var lan_access_toggle: CheckButton
var auto_start_toggle: CheckButton
var files_list: ItemList
var editor: TextEdit
var filename_input: LineEdit
var log_box: RichTextLabel
var start_button: Button
var stop_button: Button
var save_button: Button
var page_content: VBoxContainer
var tab_buttons: Dictionary = {}
var brand_mark: PanelContainer
var file_count_label: Label
var diagnostics_summary_label: Label
var diagnostics_list: VBoxContainer
var diagnostic_results: Array[Dictionary] = []

# Responsive layout state. All project files and settings remain local in user://.
var outer_margin: MarginContainer
var navigation_grid: GridContainer
var overview_columns: BoxContainer
var responsive_boxes: Array[BoxContainer] = []
var compact_layout := false
var editor_page_control: CodeEdit
var offline_status_label: Label


func _ready() -> void:
	_load_user_preferences()
	compact_layout = _is_compact_view()
	get_viewport().size_changed.connect(_on_viewport_size_changed)
	_build_interface()
	_setup_root_dir()
	_ensure_project_folder()
	_refresh_files()
	_start_file_watcher()
	_load_file(STARTER_FILE)
	_log("AXION Engine UI siap.")
	_log("Document root: " + ProjectSettings.globalize_path(root_dir))
	if OS.get_name() == "Android":
		_log("Offline workspace aktif: antarmuka, editor, dan htdocs tersimpan lokal.")
		_log("Android: pemeriksaan runtime PHP native akan dilakukan saat auto-start.")
	else:
		_log("Desktop: PHP CLI harus tersedia di PATH.")
	_switch_page("Overview")
	_apply_responsive_layout()
	_update_runtime_info()
	_refresh_network_addresses()
	_start_brand_animation()
	call_deferred("_auto_start_on_launch")


func _build_interface() -> void:
	var background := ColorRect.new()
	background.color = C_BG
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(background)

	# Soft decorative lights in the background.
	var glow_a := _make_glow(Color("#143B5C"), Vector2(230, 230))
	glow_a.position = Vector2(255, -105)
	add_child(glow_a)
	var glow_b := _make_glow(Color("#25235D"), Vector2(190, 190))
	glow_b.position = Vector2(-105, 410)
	add_child(glow_b)
	_start_glow_animation(glow_a, Vector2(18, 28), 4.8)
	_start_glow_animation(glow_b, Vector2(24, -22), 5.8)

	outer_margin = MarginContainer.new()
	outer_margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	outer_margin.add_theme_constant_override("margin_left", 18)
	outer_margin.add_theme_constant_override("margin_top", 12)
	outer_margin.add_theme_constant_override("margin_right", 18)
	outer_margin.add_theme_constant_override("margin_bottom", 12)
	add_child(outer_margin)

	var shell := VBoxContainer.new()
	shell.add_theme_constant_override("separation", 13)
	outer_margin.add_child(shell)

	_build_header(shell)
	_build_tabs(shell)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	shell.add_child(scroll)

	page_content = VBoxContainer.new()
	page_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	page_content.add_theme_constant_override("separation", 13)
	scroll.add_child(page_content)

	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 6)
	shell.add_child(footer)
	var footer_dot := Label.new()
	footer_dot.text = "●"
	footer_dot.add_theme_color_override("font_color", C_GREEN)
	footer.add_child(footer_dot)
	var footer_text := Label.new()
	footer_text.text = "LOCAL WORKSPACE  •  DEVELOPMENT MODE"
	footer_text.add_theme_font_size_override("font_size", 9)
	footer_text.add_theme_color_override("font_color", C_MUTED)
	footer.add_child(footer_text)
	var footer_spacer := Control.new()
	footer_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	footer.add_child(footer_spacer)
	var version := Label.new()
	version.text = "v" + APP_VERSION
	version.add_theme_font_size_override("font_size", 9)
	version.add_theme_color_override("font_color", C_MUTED)
	footer.add_child(version)


func _is_compact_view() -> bool:
	var view_size := get_viewport_rect().size
	if view_size.x <= 0.0 or view_size.y <= 0.0:
		return true
	return view_size.x < 760.0 or view_size.x < view_size.y * 1.12


func _make_adaptive_box(parent: Control, separation: int = 8) -> BoxContainer:
	var row := BoxContainer.new()
	row.vertical = compact_layout
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_theme_constant_override("separation", separation)
	parent.add_child(row)
	responsive_boxes.append(row)
	return row


func _on_viewport_size_changed() -> void:
	call_deferred("_apply_responsive_layout")


func _apply_responsive_layout() -> void:
	var view_size := get_viewport_rect().size
	if view_size.x <= 0.0 or view_size.y <= 0.0:
		return
	compact_layout = _is_compact_view()
	if outer_margin != null and is_instance_valid(outer_margin):
		var side_margin := 10 if compact_layout else 20
		outer_margin.add_theme_constant_override("margin_left", side_margin)
		outer_margin.add_theme_constant_override("margin_right", side_margin)
		outer_margin.add_theme_constant_override("margin_top", 8 if compact_layout else 12)
		outer_margin.add_theme_constant_override("margin_bottom", 8 if compact_layout else 12)
	if navigation_grid != null and is_instance_valid(navigation_grid):
		if view_size.x < 460.0:
			navigation_grid.columns = 2
		elif view_size.x < 780.0:
			navigation_grid.columns = 3
		else:
			navigation_grid.columns = 5
		for child in navigation_grid.get_children():
			if child is Button:
				child.custom_minimum_size = Vector2(108 if compact_layout else 116, 38 if compact_layout else 40)
	if overview_columns != null and is_instance_valid(overview_columns):
		overview_columns.vertical = compact_layout
	for responsive_box in responsive_boxes:
		if is_instance_valid(responsive_box):
			responsive_box.vertical = compact_layout
	if editor_page_control != null and is_instance_valid(editor_page_control):
		editor_page_control.custom_minimum_size.y = clampf(view_size.y * 0.48, 230.0, 440.0)
	if files_list != null and is_instance_valid(files_list):
		files_list.custom_minimum_size.y = clampf(view_size.y * 0.27, 145.0, 300.0)
	if log_box != null and is_instance_valid(log_box):
		log_box.custom_minimum_size.y = clampf(view_size.y * 0.43, 210.0, 430.0)


func _build_header(parent: VBoxContainer) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 11)
	parent.add_child(row)

	brand_mark = PanelContainer.new()
	brand_mark.custom_minimum_size = Vector2(48, 48)
	brand_mark.add_theme_stylebox_override("panel", _panel_style(Color("#173B54"), C_CYAN, 15, 1, 0))
	row.add_child(brand_mark)
	var mark_label := Label.new()
	mark_label.text = "A"
	mark_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	mark_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	mark_label.add_theme_font_size_override("font_size", 27)
	mark_label.add_theme_color_override("font_color", C_CYAN)
	brand_mark.add_child(mark_label)

	var titles := VBoxContainer.new()
	titles.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	titles.add_theme_constant_override("separation", 0)
	row.add_child(titles)
	var title := Label.new()
	title.text = APP_TITLE
	title.add_theme_font_size_override("font_size", 22)
	title.add_theme_color_override("font_color", C_TEXT)
	titles.add_child(title)
	var subtitle := Label.new()
	subtitle.text = "YOUR LOCAL PHP WORKSPACE"
	subtitle.add_theme_font_size_override("font_size", 9)
	subtitle.add_theme_color_override("font_color", C_MUTED)
	titles.add_child(subtitle)

	var version_badge := PanelContainer.new()
	version_badge.add_theme_stylebox_override("panel", _pill_style(Color("#153344")))
	var version_text := _label("BETA", 10, C_CYAN)
	version_badge.add_child(version_text)
	row.add_child(version_badge)


func _build_tabs(parent: VBoxContainer) -> void:
	var nav_panel := PanelContainer.new()
	nav_panel.add_theme_stylebox_override("panel", _panel_style(C_SURFACE, C_LINE, 15, 1, 0))
	parent.add_child(nav_panel)
	navigation_grid = GridContainer.new()
	navigation_grid.columns = 5
	navigation_grid.add_theme_constant_override("h_separation", 5)
	navigation_grid.add_theme_constant_override("v_separation", 5)
	nav_panel.add_child(navigation_grid)
	for page in ["Overview", "Files", "Editor", "Errors", "Console"]:
		var button := Button.new()
		button.text = page
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.custom_minimum_size = Vector2(108, 40)
		button.add_theme_font_size_override("font_size", 10)
		button.pressed.connect(_switch_page.bind(page))
		_style_tab_button(button, false)
		navigation_grid.add_child(button)
		tab_buttons[page] = button


func _switch_page(page: String) -> void:
	if active_page == "Editor" and page != "Editor":
		_save_before_switch_if_needed()
	active_page = page
	responsive_boxes.clear()
	overview_columns = null
	files_list = null
	log_box = null
	editor_page_control = null
	offline_status_label = null
	for key in tab_buttons.keys():
		_style_tab_button(tab_buttons[key], key == page)
	for child in page_content.get_children():
		child.queue_free()
	match page:
		"Overview":
			_build_overview_page()
		"Files":
			_build_files_page()
		"Editor":
			_build_editor_page()
		"Errors":
			_build_diagnostics_page()
		"Console":
			_build_console_page()
	_apply_responsive_layout()
	call_deferred("_animate_page_in")


func _build_overview_page() -> void:
	var intro := VBoxContainer.new()
	intro.add_theme_constant_override("separation", 3)
	page_content.add_child(intro)
	intro.add_child(_label("Build. Run. Create.", 23, C_TEXT))
	intro.add_child(_label("Responsive local PHP workspace for phone and tablet screens.", 12, C_MUTED))

	overview_columns = BoxContainer.new()
	overview_columns.vertical = compact_layout
	overview_columns.add_theme_constant_override("separation", 14)
	overview_columns.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	page_content.add_child(overview_columns)
	responsive_boxes.append(overview_columns)

	var left_column := VBoxContainer.new()
	left_column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_column.size_flags_stretch_ratio = 1.0
	left_column.add_theme_constant_override("separation", 12)
	overview_columns.add_child(left_column)

	var right_column := VBoxContainer.new()
	right_column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_column.size_flags_stretch_ratio = 1.0
	right_column.add_theme_constant_override("separation", 12)
	overview_columns.add_child(right_column)

	var hero := _make_card(left_column, "SERVER CONTROL", C_SURFACE_2, C_LINE, 18)
	var hero_top := HBoxContainer.new()
	hero_top.add_theme_constant_override("separation", 8)
	hero.add_child(hero_top)
	var server_tag := _label("PHP LOCAL SERVER", 10, C_CYAN)
	server_tag.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hero_top.add_child(server_tag)
	status_panel = PanelContainer.new()
	status_panel.add_theme_stylebox_override("panel", _pill_style(Color("#452535")))
	hero_top.add_child(status_panel)
	status_label = _label("STOPPED", 10, C_RED)
	status_panel.add_child(status_label)

	hero.add_child(_label("Your server. Your workspace.", 23, C_TEXT))
	hero.add_child(_label("Run a local PHP project on this device.", 11, C_MUTED))
	runtime_label = _label("", 9, C_MUTED)
	hero.add_child(runtime_label)

	var button_row := _make_adaptive_box(hero, 9)
	start_button = Button.new()
	start_button.text = "▶   START SERVER"
	start_button.custom_minimum_size.y = 46
	start_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	start_button.pressed.connect(_start_server)
	_style_button(start_button, true)
	button_row.add_child(start_button)
	stop_button = Button.new()
	stop_button.text = "■  STOP"
	stop_button.custom_minimum_size.y = 46
	stop_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stop_button.disabled = true
	stop_button.pressed.connect(_stop_server)
	_style_button(stop_button, false)
	button_row.add_child(stop_button)

	var metrics := HBoxContainer.new()
	metrics.add_theme_constant_override("separation", 9)
	left_column.add_child(metrics)
	file_count_label = _make_metric(metrics, "PROJECT FILES", str(file_names.size()), C_CYAN)
	_make_metric(metrics, "DEFAULT PORT", str(DEFAULT_PORT), C_BLUE)

	var address := _make_card(right_column, "LOCAL ADDRESS", C_SURFACE, C_LINE, 16)
	var address_row := _make_adaptive_box(address, 8)
	var url_column := VBoxContainer.new()
	url_column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	url_column.add_theme_constant_override("separation", 2)
	address_row.add_child(url_column)
	url_column.add_child(_label("SERVER URL", 9, C_MUTED))
	url_label = _label("http://localhost:8080/", 15, C_CYAN)
	url_column.add_child(url_label)
	lan_url_label = _label("Wi-Fi URL: checking network…", 10, C_MUTED)
	lan_url_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	url_column.add_child(lan_url_label)
	var copy_button := Button.new()
	copy_button.text = "COPY"
	copy_button.custom_minimum_size = Vector2(68, 38)
	copy_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	copy_button.pressed.connect(_copy_address)
	_style_button(copy_button, false)
	address_row.add_child(copy_button)
	var open_button := Button.new()
	open_button.text = "OPEN"
	open_button.custom_minimum_size = Vector2(68, 38)
	open_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	open_button.pressed.connect(_open_browser)
	_style_button(open_button, true)
	address_row.add_child(open_button)

	var lan_row := _make_adaptive_box(address, 8)
	lan_access_toggle = CheckButton.new()
	lan_access_toggle.text = "Allow phones on this Wi-Fi"
	lan_access_toggle.button_pressed = lan_access_enabled
	lan_access_toggle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lan_access_toggle.add_theme_font_size_override("font_size", 10)
	lan_access_toggle.add_theme_color_override("font_color", C_TEXT)
	lan_access_toggle.toggled.connect(_on_lan_access_toggled)
	lan_row.add_child(lan_access_toggle)
	var copy_lan_button := Button.new()
	copy_lan_button.text = "COPY WI-FI"
	copy_lan_button.custom_minimum_size = Vector2(92, 36)
	copy_lan_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	copy_lan_button.pressed.connect(_copy_lan_address)
	_style_button(copy_lan_button, false)
	lan_row.add_child(copy_lan_button)
	var network_hint := _label("This phone uses localhost. Other phones use the Wi-Fi address shown above.", 9, C_MUTED)
	network_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	address.add_child(network_hint)

	var startup := _make_card(right_column, "STARTUP BEHAVIOR", C_SURFACE, C_LINE, 16)
	var startup_row := _make_adaptive_box(startup, 8)
	var startup_copy := VBoxContainer.new()
	startup_copy.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	startup_copy.add_theme_constant_override("separation", 2)
	startup_row.add_child(startup_copy)
	startup_copy.add_child(_label("Auto-start PHP server", 12, C_TEXT))
	var startup_note := _label("Try to start automatically whenever AXION opens.", 9, C_MUTED)
	startup_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	startup_copy.add_child(startup_note)
	auto_start_toggle = CheckButton.new()
	auto_start_toggle.button_pressed = auto_start_enabled
	auto_start_toggle.toggled.connect(_on_auto_start_toggled)
	startup_row.add_child(auto_start_toggle)

	var modules := _make_card(right_column, "ENGINE MODULES", C_SURFACE, C_LINE, 16)
	_add_module_row(modules, "PHP", "PHP language runtime", "REQUIRES PHP CLI / ANDROID RUNTIME", C_AMBER)
	sql_state_label = _add_module_row(modules, "SQL", "MySQL database service", "CHECKING", C_MUTED)
	pma_state_label = _add_module_row(modules, "PMA", "phpMyAdmin dashboard", "CHECKING", C_MUTED)
	_refresh_server_status()

	var offline_card := _make_card(right_column, "OFFLINE WORKSPACE", C_SURFACE, C_LINE, 16)
	offline_status_label = _label("READY  •  LOCAL FILES", 12, C_GREEN)
	offline_card.add_child(offline_status_label)
	var offline_note := _label("AXION's interface, editor, basic diagnostics, settings, and htdocs files work without an internet connection. On Android, htdocs is in Android/data/com.destian.axionengine/htdocs.", 10, C_MUTED)
	offline_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	offline_card.add_child(offline_note)
	var php_offline_note := _label("Uninstalling AXION also deletes htdocs. Keep a backup of your project.", 9, C_AMBER)
	php_offline_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	offline_card.add_child(php_offline_note)

	var hint := _label("Place project files in htdocs. Editing works offline; executing PHP needs the PHP runtime.", 10, C_MUTED)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	page_content.add_child(hint)
	_update_server_controls()
	_update_runtime_info()


func _build_files_page() -> void:
	page_content.add_child(_label("Project files", 22, C_TEXT))
	page_content.add_child(_label("Manage the files inside your htdocs folder.", 11, C_MUTED))
	var file_card := _make_card(page_content, "HTDOCS DIRECTORY", C_SURFACE, C_LINE, 16)
	var path := _label(ProjectSettings.globalize_path(root_dir), 9, C_CYAN)
	path.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	file_card.add_child(path)
	var create_row := _make_adaptive_box(file_card, 8)
	filename_input = LineEdit.new()
	filename_input.placeholder_text = "example.php"
	filename_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	filename_input.custom_minimum_size.y = 42
	_style_line_edit(filename_input)
	create_row.add_child(filename_input)
	var new_button := Button.new()
	new_button.text = "+ NEW"
	new_button.custom_minimum_size = Vector2(76, 42)
	new_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	new_button.pressed.connect(_new_file)
	_style_button(new_button, true)
	create_row.add_child(new_button)

	files_list = ItemList.new()
	files_list.custom_minimum_size.y = 220
	files_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	files_list.select_mode = ItemList.SELECT_SINGLE
	files_list.add_theme_stylebox_override("panel", _panel_style(Color("#0B1422"), C_LINE, 12, 1, 10))
	files_list.add_theme_color_override("font_color", C_TEXT)
	files_list.add_theme_color_override("font_selected_color", Color.WHITE)
	files_list.add_theme_color_override("guide_color", C_LINE)
	files_list.add_theme_constant_override("v_separation", 9)
	files_list.item_selected.connect(_on_file_selected)
	file_card.add_child(files_list)
	_refresh_files()

	var note := _label("Select a file to open it in the code editor. Files copied into this folder appear here automatically.", 10, C_MUTED)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	file_card.add_child(note)


func _build_editor_page() -> void:
	page_content.add_child(_label("Code editor", 22, C_TEXT))
	page_content.add_child(_label("Edit your PHP and web project files.", 11, C_MUTED))
	var editor_card := _make_card(page_content, "EDITOR  /  HTDOCS", C_SURFACE, C_LINE, 15)
	var file_row := _make_adaptive_box(editor_card, 8)
	filename_input = LineEdit.new()
	filename_input.text = selected_file
	filename_input.placeholder_text = "filename.php"
	filename_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	filename_input.custom_minimum_size.y = 42
	_style_line_edit(filename_input)
	file_row.add_child(filename_input)
	var reload_button := Button.new()
	reload_button.text = "LOAD"
	reload_button.custom_minimum_size = Vector2(70, 42)
	reload_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	reload_button.pressed.connect(_reload_editor_file)
	_style_button(reload_button, false)
	file_row.add_child(reload_button)
	var code_editor := CodeEdit.new()
	editor_page_control = code_editor
	code_editor.gutters_draw_line_numbers = true
	code_editor.indent_size = 4
	editor = code_editor
	editor.custom_minimum_size = Vector2(0, 355)
	editor.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	editor.size_flags_vertical = Control.SIZE_EXPAND_FILL
	editor.placeholder_text = "<?php\necho 'Hello AXION';\n"
	editor.add_theme_color_override("background_color", Color("#091321"))
	editor.add_theme_color_override("font_color", Color("#E6F1FF"))
	editor.add_theme_color_override("caret_color", C_CYAN)
	editor.add_theme_color_override("selection_color", Color("#294B70"))
	editor.add_theme_font_size_override("font_size", 13)
	editor.add_theme_stylebox_override("normal", _panel_style(Color("#091321"), C_LINE, 12, 1, 10))
	editor_card.add_child(editor)
	var save_row := _make_adaptive_box(editor_card, 8)
	save_button = Button.new()
	save_button.text = "SAVE FILE"
	save_button.custom_minimum_size.y = 45
	save_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	save_button.pressed.connect(_save_selected_file)
	_style_button(save_button, true)
	save_row.add_child(save_button)
	var open_folder_button := Button.new()
	open_folder_button.text = "OPEN FOLDER"
	open_folder_button.custom_minimum_size.y = 45
	open_folder_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	open_folder_button.pressed.connect(_open_project_folder)
	_style_button(open_folder_button, false)
	save_row.add_child(open_folder_button)
	_load_file(selected_file)


func _build_console_page() -> void:
	page_content.add_child(_label("Activity console", 22, C_TEXT))
	page_content.add_child(_label("Server events and runtime messages.", 11, C_MUTED))
	var console_card := _make_card(page_content, "LIVE OUTPUT", C_SURFACE, C_LINE, 15)
	var console_top := HBoxContainer.new()
	console_top.add_child(_label("AXION / SYSTEM", 10, C_CYAN))
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	console_top.add_child(spacer)
	var clear_button := Button.new()
	clear_button.text = "CLEAR"
	clear_button.custom_minimum_size = Vector2(70, 34)
	clear_button.pressed.connect(_clear_log)
	_style_button(clear_button, false)
	console_top.add_child(clear_button)
	console_card.add_child(console_top)
	log_box = RichTextLabel.new()
	log_box.custom_minimum_size = Vector2(0, 330)
	log_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	log_box.fit_content = false
	log_box.scroll_following = true
	log_box.bbcode_enabled = true
	log_box.add_theme_color_override("default_color", Color("#C8D7E9"))
	log_box.add_theme_font_size_override("normal_font_size", 11)
	log_box.add_theme_stylebox_override("normal", _panel_style(Color("#091321"), C_LINE, 12, 1, 10))
	console_card.add_child(log_box)
	for message in log_messages:
		_append_log_line(message)
	_log("Console dibuka.")


func _build_diagnostics_page() -> void:
	page_content.add_child(_label("Error Inspector", 22, C_TEXT))
	page_content.add_child(_label("Find the exact file, line, and cause of PHP problems.", 11, C_MUTED))

	var scan_card := _make_card(page_content, "CODE ANALYSIS", C_SURFACE_2, C_LINE, 17)
	var scan_row := _make_adaptive_box(scan_card, 8)
	var scan_current := Button.new()
	scan_current.text = "CHECK CURRENT"
	scan_current.custom_minimum_size.y = 43
	scan_current.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scan_current.pressed.connect(_run_diagnostics_selected)
	_style_button(scan_current, true)
	scan_row.add_child(scan_current)
	var scan_all := Button.new()
	scan_all.text = "CHECK ALL PHP"
	scan_all.custom_minimum_size.y = 43
	scan_all.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scan_all.pressed.connect(_run_diagnostics_all)
	_style_button(scan_all, false)
	scan_row.add_child(scan_all)

	diagnostics_summary_label = _label("Belum ada pemeriksaan. Pilih CHECK CURRENT atau CHECK ALL PHP.", 10, C_MUTED)
	diagnostics_summary_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	scan_card.add_child(diagnostics_summary_label)

	var info := _label("Works offline. Desktop uses PHP CLI for full syntax checks. Android without the bundled PHP runtime only gets a basic structure scan.", 9, C_AMBER)
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	scan_card.add_child(info)

	page_content.add_child(_label("FINDINGS", 10, C_MUTED))
	diagnostics_list = VBoxContainer.new()
	diagnostics_list.add_theme_constant_override("separation", 10)
	page_content.add_child(diagnostics_list)
	_render_diagnostics()


func _run_diagnostics_selected() -> void:
	diagnostic_results.clear()
	if selected_file.is_empty():
		_add_diagnostic("INFO", "", 0, 0, "Belum ada file yang dipilih.", "Buka tab Files atau Editor, lalu pilih file PHP.", "NO_FILE")
	else:
		_analyze_php_file(selected_file)
	_finish_diagnostics("File aktif: " + selected_file)


func _run_diagnostics_all() -> void:
	diagnostic_results.clear()
	var php_files: Array[String] = []
	for file_name in file_names:
		if file_name.to_lower().ends_with(".php"):
			php_files.append(file_name)
	if php_files.is_empty():
		_add_diagnostic("INFO", "", 0, 0, "Tidak ditemukan file .php di htdocs.", "Buat file PHP terlebih dahulu melalui tab Files.", "NO_PHP_FILES")
	else:
		for file_name in php_files:
			_analyze_php_file(file_name)
	_finish_diagnostics("Pemeriksaan seluruh file PHP: " + str(php_files.size()) + " file")


func _analyze_php_file(filename: String) -> void:
	var relative_path := _path(filename)
	if not _file_exists(filename):
		_add_diagnostic("ERROR", filename, 0, 0, "File tidak ditemukan.", "Periksa nama file atau muat ulang daftar htdocs.", "FILE_NOT_FOUND")
		return
	var source := _read_file(filename)

	if OS.get_name() == "Android" and Engine.has_singleton("AXIONPhpRuntime"):
		var runtime = Engine.get_singleton("AXIONPhpRuntime")
		if runtime.has_method("lintFile"):
			var native_report = runtime.call("lintFile", ProjectSettings.globalize_path(relative_path))
			if native_report is Dictionary:
				var native_message := str(native_report.get("message", "PHP lint selesai."))
				var native_line := int(native_report.get("line", 0))
				var native_column := int(native_report.get("column", 0))
				if bool(native_report.get("success", false)):
					_add_diagnostic("OK", filename, 0, 0, "No syntax errors detected.", "Pemeriksaan dilakukan oleh PHP native runtime.", "PHP_NATIVE_LINT_OK")
				else:
					_add_diagnostic("ERROR", filename, native_line, native_column, native_message, _suggest_php_fix(native_message), str(native_report.get("code", "PHP_NATIVE_LINT_ERROR")))
				return

	if OS.get_name() != "Android":
		var php_path := _find_php_executable()
		var version_output: Array = []
		var version_code := OS.execute(php_path, PackedStringArray(["-v"]), version_output, true)
		if version_code >= 0 and _join_process_output(version_output).contains("PHP"):
			var lint_output: Array = []
			var absolute_path := ProjectSettings.globalize_path(relative_path)
			var exit_code := OS.execute(php_path, PackedStringArray(["-l", absolute_path]), lint_output, true)
			var report := _join_process_output(lint_output).strip_edges()
			if exit_code == 0:
				_add_diagnostic("OK", filename, 0, 0, "No syntax errors detected.", "PHP CLI berhasil memeriksa sintaks file ini.", "PHP_LINT_OK")
			else:
				var line_number := _extract_error_line(report)
				var severity := "ERROR"
				if report.to_lower().contains("warning") and not report.to_lower().contains("parse error"):
					severity = "WARNING"
				_add_diagnostic(severity, filename, line_number, 0, _clean_php_report(report), _suggest_php_fix(report), "PHP_LINT_ERROR")
			return

	# Android fallback: lightweight structural checks when the PHP runtime/parser is not bundled.
	_run_basic_php_structure_check(filename, source)


func _run_basic_php_structure_check(filename: String, source: String) -> void:
	var stack: Array[Dictionary] = []
	var in_php := false
	var state := "html"
	var quote_start_line := 0
	var quote_start_column := 0
	var block_start_line := 0
	var block_start_column := 0
	var line_number := 1
	var column_number := 1
	var index := 0
	var length := source.length()
	var found_issue := false

	while index < length:
		var ch := source.substr(index, 1)
		var pair := source.substr(index, 2)

		if not in_php:
			if pair == "<?":
				in_php = true
				state = "code"
				index += 2
				column_number += 2
				continue
			if ch == "\n":
				line_number += 1
				column_number = 1
			else:
				column_number += 1
			index += 1
			continue

		if state == "line_comment":
			if pair == "?>":
				in_php = false
				state = "html"
				index += 2
				column_number += 2
				continue
			if ch == "\n":
				state = "code"
				line_number += 1
				column_number = 1
			else:
				column_number += 1
			index += 1
			continue

		if state == "block_comment":
			if pair == "*/":
				state = "code"
				index += 2
				column_number += 2
				continue
			if ch == "\n":
				line_number += 1
				column_number = 1
			else:
				column_number += 1
			index += 1
			continue

		if state == "single_string" or state == "double_string":
			if ch == "\\":
				index += 2
				column_number += 2
				continue
			if (state == "single_string" and ch == "'") or (state == "double_string" and ch == '"'):
				state = "code"
			if ch == "\n":
				line_number += 1
				column_number = 1
			else:
				column_number += 1
			index += 1
			continue

		if pair == "?>":
			in_php = false
			state = "html"
			index += 2
			column_number += 2
			continue
		if pair == "//":
			state = "line_comment"
			index += 2
			column_number += 2
			continue
		if pair == "/*":
			state = "block_comment"
			block_start_line = line_number
			block_start_column = column_number
			index += 2
			column_number += 2
			continue
		if ch == "#" and source.substr(index, 2) != "#[":
			state = "line_comment"
			index += 1
			column_number += 1
			continue
		if ch == "'" or ch == '"':
			state = "single_string" if ch == "'" else "double_string"
			quote_start_line = line_number
			quote_start_column = column_number
			index += 1
			column_number += 1
			continue

		if ch == "{" or ch == "(" or ch == "[":
			stack.append({"char": ch, "line": line_number, "column": column_number})
		elif ch == "}" or ch == ")" or ch == "]":
			var expected := "{" if ch == "}" else "(" if ch == ")" else "["
			if stack.is_empty():
				_add_diagnostic("ERROR", filename, line_number, column_number, "Penutup '" + ch + "' tidak memiliki pembuka yang cocok.", "Cari pasangan {, (, atau [ yang hilang sebelum baris ini.", "UNMATCHED_CLOSER")
				found_issue = true
			elif str(stack[-1]["char"]) != expected:
				var opener: Dictionary = stack[-1]
				_add_diagnostic("ERROR", filename, line_number, column_number, "Penutup '" + ch + "' tidak cocok dengan pembuka '" + str(opener["char"]) + "' di baris " + str(opener["line"]) + ".", "Cocokkan kembali pasangan kurung pada kedua lokasi tersebut.", "MISMATCHED_BRACKET")
				found_issue = true
			else:
				stack.pop_back()

		if ch == "\n":
			line_number += 1
			column_number = 1
		else:
			column_number += 1
		index += 1

	if state == "single_string" or state == "double_string":
		_add_diagnostic("ERROR", filename, quote_start_line, quote_start_column, "String tidak ditutup sebelum akhir kode PHP.", "Tambahkan tanda kutip penutup yang sesuai pada string ini.", "UNCLOSED_STRING")
		found_issue = true
	elif state == "block_comment":
		_add_diagnostic("ERROR", filename, block_start_line, block_start_column, "Komentar blok /* ... */ tidak ditutup.", "Tambahkan */ untuk menutup komentar blok.", "UNCLOSED_COMMENT")
		found_issue = true

	if not stack.is_empty():
		var opener: Dictionary = stack[-1]
		_add_diagnostic("ERROR", filename, int(opener["line"]), int(opener["column"]), "Kurung '" + str(opener["char"]) + "' belum ditutup.", "Tambahkan pasangan penutup yang sesuai sebelum akhir blok PHP.", "UNCLOSED_BRACKET")
		found_issue = true

	if not found_issue:
		_add_diagnostic("WARNING", filename, 0, 0, "Tidak ditemukan ketidaksesuaian kurung atau string pada pemeriksaan dasar.", "Ini bukan pemeriksaan sintaks PHP penuh. Pasang/bundel PHP ARM64 agar semua parse error dapat dideteksi di Android.", "BASIC_CHECK_ONLY")


func _add_diagnostic(severity: String, filename: String, line_number: int, column_number: int, message: String, suggestion: String, code: String) -> void:
	diagnostic_results.append({
		"severity": severity,
		"file": filename,
		"line": line_number,
		"column": column_number,
		"message": message,
		"suggestion": suggestion,
		"code": code
	})


func _finish_diagnostics(scope_text: String) -> void:
	var errors := 0
	var warnings := 0
	var passed := 0
	for result in diagnostic_results:
		match str(result["severity"]):
			"ERROR": errors += 1
			"WARNING": warnings += 1
			"OK": passed += 1
	var summary := scope_text + "  •  " + str(errors) + " error  •  " + str(warnings) + " warning  •  " + str(passed) + " passed"
	if diagnostics_summary_label != null and is_instance_valid(diagnostics_summary_label):
		diagnostics_summary_label.text = summary
		diagnostics_summary_label.add_theme_color_override("font_color", C_RED if errors > 0 else C_GREEN if warnings == 0 else C_AMBER)
	_render_diagnostics()
	_log("Diagnostics selesai: " + str(errors) + " error, " + str(warnings) + " warning, " + str(passed) + " passed.")


func _render_diagnostics() -> void:
	if diagnostics_list == null or not is_instance_valid(diagnostics_list):
		return
	for child in diagnostics_list.get_children():
		child.queue_free()
	if diagnostic_results.is_empty():
		diagnostics_list.add_child(_label("Belum ada hasil. Jalankan pemeriksaan untuk membaca error.", 11, C_MUTED))
		return
	for index in range(diagnostic_results.size()):
		var item: Dictionary = diagnostic_results[index]
		var severity := str(item["severity"])
		var accent := C_RED if severity == "ERROR" else C_AMBER if severity == "WARNING" else C_GREEN
		var fill := Color("#321F2B") if severity == "ERROR" else Color("#342D1E") if severity == "WARNING" else Color("#17352F")
		var card := _make_card(diagnostics_list, "", C_SURFACE, C_LINE, 14)
		var top := HBoxContainer.new()
		top.add_theme_constant_override("separation", 8)
		card.add_child(top)
		var badge_panel := PanelContainer.new()
		badge_panel.add_theme_stylebox_override("panel", _pill_style(fill))
		top.add_child(badge_panel)
		badge_panel.add_child(_label(severity, 9, accent))
		var code_label := _label(str(item["code"]), 9, C_MUTED)
		code_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		top.add_child(code_label)
		var filename := str(item["file"])
		if filename.is_empty():
			filename = "Project"
		var location_text := filename
		var line_number := int(item["line"])
		var column_number := int(item["column"])
		if line_number > 0:
			location_text += "  •  Line " + str(line_number)
			location_text += "  •  Column " + str(column_number) if column_number > 0 else "  •  Column not reported"
		card.add_child(_label(location_text, 10, C_CYAN))
		var message_label := _label(str(item["message"]), 11, C_TEXT)
		message_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		card.add_child(message_label)
		var suggestion_label := _label("Saran: " + str(item["suggestion"]), 10, C_MUTED)
		suggestion_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		card.add_child(suggestion_label)
		if line_number > 0 and not str(item["file"]).is_empty():
			_add_source_context(card, str(item["file"]), line_number)
			var go_button := Button.new()
			go_button.text = "GO TO LINE " + str(line_number)
			go_button.custom_minimum_size.y = 38
			go_button.pressed.connect(_open_diagnostic_location.bind(index))
			_style_button(go_button, false)
			card.add_child(go_button)


func _add_source_context(parent: VBoxContainer, filename: String, target_line: int) -> void:
	if not _file_exists(filename):
		return
	var lines := _read_file(filename).split("\n")
	var preview := _make_card(parent, "SOURCE CONTEXT", Color("#091321"), C_LINE, 10)
	var first_line := maxi(0, target_line - 3)
	var last_line := mini(lines.size() - 1, target_line + 1)
	for line_index in range(first_line, last_line + 1):
		var prefix := "▶ " if line_index == target_line - 1 else "  "
		var line_text := prefix + str(line_index + 1).pad_zeros(4) + " | " + str(lines[line_index])
		var color := C_RED if line_index == target_line - 1 else C_MUTED
		var code_line := _label(line_text, 9, color)
		code_line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		preview.add_child(code_line)


func _open_diagnostic_location(index: int) -> void:
	if index < 0 or index >= diagnostic_results.size():
		return
	var item: Dictionary = diagnostic_results[index]
	var filename := str(item["file"])
	var line_number := int(item["line"])
	if filename.is_empty() or line_number <= 0:
		return
	_load_file(filename)
	_switch_page("Editor")
	if editor != null and is_instance_valid(editor):
		editor.set_caret_line(clampi(line_number - 1, 0, editor.get_line_count() - 1))
		editor.set_caret_column(0)
		editor.grab_focus()


func _join_process_output(output: Array) -> String:
	var combined := ""
	for item in output:
		combined += str(item)
	return combined


func _extract_error_line(report: String) -> int:
	var pattern := RegEx.new()
	pattern.compile("on line\\s+(\\d+)")
	var found := pattern.search(report)
	if found == null:
		return 0
	return int(found.get_string(1))


func _clean_php_report(report: String) -> String:
	var cleaned := report.strip_edges()
	var parts := cleaned.split("\n")
	if parts.size() > 0:
		return str(parts[0]).strip_edges()
	return "PHP melaporkan error, tetapi detail pesan tidak tersedia."


func _suggest_php_fix(report: String) -> String:
	var lower := report.to_lower()
	if lower.contains("unexpected end of file"):
		return "Ada struktur yang belum selesai. Periksa kurung }, ), ], tanda kutip, atau blok PHP yang belum ditutup sebelum akhir file."
	if lower.contains("unexpected token") and lower.contains("expected"):
		return "Baca token yang disebut setelah 'unexpected' dan token yang diharapkan setelah 'expected'. Periksa baris ini serta satu atau dua baris sebelumnya."
	if lower.contains("unexpected variable"):
		return "Periksa apakah pernyataan sebelumnya sudah diakhiri titik koma (;) dan apakah variabel ditulis dengan benar."
	if lower.contains("undefined function"):
		return "Pastikan nama fungsi benar, file definisinya dimuat, dan ekstensi PHP yang diperlukan tersedia."
	return "Periksa sintaks pada baris yang dilaporkan dan konteks kode di sekitarnya. Pesan asli PHP ditampilkan pada bagian error."


func _make_card(parent: Control, heading_text: String, fill: Color, border_color: Color, radius: int) -> VBoxContainer:
	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.add_theme_stylebox_override("panel", _panel_style(fill, border_color, radius, 1, 15))
	parent.add_child(panel)
	var inner := VBoxContainer.new()
	inner.add_theme_constant_override("separation", 11)
	panel.add_child(inner)
	if not heading_text.is_empty():
		var heading := _label(heading_text, 10, C_MUTED)
		inner.add_child(heading)
	return inner


func _make_metric(parent: HBoxContainer, title: String, value: String, accent: Color) -> Label:
	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.add_theme_stylebox_override("panel", _panel_style(C_SURFACE, C_LINE, 14, 1, 12))
	parent.add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 4)
	panel.add_child(column)
	column.add_child(_label(title, 8, C_MUTED))
	var value_label := _label(value, 20, accent)
	column.add_child(value_label)
	return value_label


func _add_module_row(parent: VBoxContainer, code: String, description: String, state: String, state_color: Color) -> Label:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 9)
	parent.add_child(row)
	var icon_panel := PanelContainer.new()
	icon_panel.custom_minimum_size = Vector2(38, 38)
	icon_panel.add_theme_stylebox_override("panel", _panel_style(Color("#0C192A"), C_LINE, 10, 1, 2))
	row.add_child(icon_panel)
	var icon_label := _label(code, 10, C_CYAN)
	icon_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	icon_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	icon_panel.add_child(icon_label)
	var details := VBoxContainer.new()
	details.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	details.add_theme_constant_override("separation", 1)
	row.add_child(details)
	details.add_child(_label(description, 11, C_TEXT))
	var state_label := _label(state, 8, state_color)
	details.add_child(state_label)
	var divider := HSeparator.new()
	divider.add_theme_color_override("separator_color", C_LINE)
	parent.add_child(divider)
	return state_label


# MySQL dan phpMyAdmin berjalan di Termux; di sini hanya dicek apakah portnya terbuka.
func _port_open(port: int) -> bool:
	var peer := StreamPeerTCP.new()
	if peer.connect_to_host("127.0.0.1", port) != OK:
		return false
	for attempt in 40:
		peer.poll()
		if peer.get_status() != StreamPeerTCP.STATUS_CONNECTING:
			break
		OS.delay_msec(5)
	var opened := peer.get_status() == StreamPeerTCP.STATUS_CONNECTED
	peer.disconnect_from_host()
	return opened


func _refresh_server_status() -> void:
	_show_port_state(sql_state_label, 3306, "127.0.0.1:3306")
	_show_port_state(pma_state_label, 8081, "http://localhost:8081/")


func _show_port_state(label: Label, port: int, address: String) -> void:
	if label == null or not is_instance_valid(label):
		return
	var running := _port_open(port)
	label.text = ("RUNNING  •  " + address) if running else "NOT RUNNING  •  START IT IN TERMUX"
	label.add_theme_color_override("font_color", C_GREEN if running else C_MUTED)


func _label(text_value: String, size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text_value
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	return label


func _panel_style(fill: Color, border: Color, radius: int, border_width: int, padding: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = border
	style.set_border_width_all(border_width)
	style.set_corner_radius_all(radius)
	style.set_content_margin_all(padding)
	style.shadow_color = Color(0, 0, 0, 0.16)
	style.shadow_size = 8
	style.shadow_offset = Vector2(0, 3)
	return style


func _pill_style(fill: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.set_corner_radius_all(30)
	style.set_content_margin(SIDE_LEFT, 9)
	style.set_content_margin(SIDE_RIGHT, 9)
	style.set_content_margin(SIDE_TOP, 4)
	style.set_content_margin(SIDE_BOTTOM, 4)
	return style


func _style_button(button: Button, primary: bool) -> void:
	button.add_theme_stylebox_override("normal", _button_box(primary, false))
	button.add_theme_stylebox_override("hover", _button_box(primary, true))
	button.add_theme_stylebox_override("pressed", _button_box(primary, true))
	button.add_theme_stylebox_override("disabled", _button_box(false, false, true))
	button.add_theme_color_override("font_color", Color("#06121D") if primary else C_TEXT)
	button.add_theme_color_override("font_hover_color", Color("#06121D") if primary else C_CYAN)
	button.add_theme_color_override("font_pressed_color", C_TEXT)
	button.add_theme_color_override("font_disabled_color", C_MUTED)
	button.add_theme_font_size_override("font_size", 10)
	button.pressed.connect(_button_feedback.bind(button))


func _button_box(primary: bool, hover: bool, disabled: bool = false) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	if disabled:
		style.bg_color = Color("#202D3F")
		style.border_color = C_LINE
	elif primary:
		style.bg_color = Color("#75E7E5") if hover else C_CYAN
		style.border_color = Color("#A3F6EE")
	else:
		style.bg_color = Color("#243A54") if hover else Color("#1A2A40")
		style.border_color = Color("#4A718E") if hover else C_LINE
	style.set_border_width_all(1)
	style.set_corner_radius_all(11)
	style.set_content_margin(SIDE_LEFT, 12)
	style.set_content_margin(SIDE_RIGHT, 12)
	style.set_content_margin(SIDE_TOP, 8)
	style.set_content_margin(SIDE_BOTTOM, 8)
	return style


func _style_tab_button(button: Button, selected: bool) -> void:
	var style := StyleBoxFlat.new()
	style.bg_color = Color("#21465C") if selected else Color(0, 0, 0, 0)
	style.border_color = Color("#36768B") if selected else Color(0, 0, 0, 0)
	style.set_border_width_all(1)
	style.set_corner_radius_all(10)
	style.set_content_margin_all(7)
	button.add_theme_stylebox_override("normal", style)
	button.add_theme_stylebox_override("hover", _button_box(false, true))
	button.add_theme_stylebox_override("pressed", style)
	button.add_theme_color_override("font_color", C_CYAN if selected else C_MUTED)
	button.add_theme_color_override("font_hover_color", C_TEXT)


func _style_line_edit(field: LineEdit) -> void:
	field.add_theme_color_override("font_color", C_TEXT)
	field.add_theme_color_override("font_placeholder_color", C_MUTED)
	field.add_theme_color_override("caret_color", C_CYAN)
	field.add_theme_stylebox_override("normal", _panel_style(Color("#0B1422"), C_LINE, 10, 1, 9))
	field.add_theme_stylebox_override("focus", _panel_style(Color("#0B1422"), C_CYAN, 10, 1, 9))


func _make_glow(color: Color, size: Vector2) -> Control:
	var glow := Control.new()
	glow.custom_minimum_size = size
	glow.size = size
	glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	glow.draw.connect(func():
		var center := size / 2.0
		for i in range(8, 0, -1):
			var radius := float(i) * minf(size.x, size.y) * 0.065
			var tint := color
			tint.a = 0.012 + (0.006 * float(8 - i))
			glow.draw_circle(center, radius, tint)
	)
	return glow


func _start_glow_animation(glow: Control, travel: Vector2, duration: float) -> void:
	var origin := glow.position
	var tween := create_tween().set_loops()
	tween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tween.tween_property(glow, "position", origin + travel, duration)
	tween.tween_property(glow, "position", origin, duration)


func _start_brand_animation() -> void:
	if brand_mark == null:
		return
	var tween := create_tween().set_loops()
	tween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tween.tween_property(brand_mark, "modulate", Color(1.0, 1.0, 1.0, 0.78), 1.0)
	tween.tween_property(brand_mark, "modulate", Color.WHITE, 1.0)


func _animate_page_in() -> void:
	if not is_instance_valid(page_content):
		return
	var tween := create_tween()
	for child in page_content.get_children():
		if child is CanvasItem:
			child.modulate = Color(1, 1, 1, 0)
			tween.tween_property(child, "modulate", Color.WHITE, 0.24).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
			tween.tween_interval(0.035)


func _button_feedback(button: Button) -> void:
	if not is_instance_valid(button):
		return
	var tween := create_tween()
	tween.tween_property(button, "scale", Vector2(0.97, 0.97), 0.055)
	tween.tween_property(button, "scale", Vector2.ONE, 0.10).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _setup_root_dir() -> void:
	if OS.get_name() != "Android" or not Engine.has_singleton("AXIONPhpRuntime"):
		return
	var plugin: Object = Engine.get_singleton("AXIONPhpRuntime")
	var folder := str(plugin.call("prepareHtdocs"))
	if folder.is_empty():
		_log("htdocs di Android/data tidak bisa ditulisi. Hapus folder htdocs di sana lalu buka ulang aplikasi. Sementara memakai penyimpanan internal.")
		return
	bridge = plugin
	root_dir = folder


func _path(filename: String) -> String:
	return root_dir.path_join(filename)


func _file_exists(filename: String) -> bool:
	if bridge != null:
		return bool(bridge.call("fileExists", _path(filename)))
	return FileAccess.file_exists(_path(filename))


func _read_file(filename: String) -> String:
	if bridge != null:
		return str(bridge.call("readText", _path(filename)))
	return FileAccess.get_file_as_string(_path(filename))


func _write_file(filename: String, content: String) -> bool:
	if bridge != null:
		return bool(bridge.call("writeText", _path(filename), content))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(_path(filename).get_base_dir()))
	var file := FileAccess.open(_path(filename), FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(content)
	file.close()
	return true


func _is_text_file(filename: String) -> bool:
	if bridge != null:
		return bool(bridge.call("isTextFile", _path(filename)))
	return not FileAccess.get_file_as_bytes(_path(filename)).has(0)


func _list_files() -> Array[String]:
	var result: Array[String] = []
	if bridge != null:
		for entry in bridge.call("listFiles", root_dir):
			result.append(str(entry))
	else:
		_collect_files("", 0, result)
		result.sort()
	return result


func _collect_files(prefix: String, depth: int, result: Array[String]) -> void:
	var dir := DirAccess.open(root_dir.path_join(prefix))
	if dir == null:
		return
	for entry in dir.get_files():
		if not entry.begins_with("."):
			result.append(prefix + entry)
	if depth >= 6:
		return
	for entry in dir.get_directories():
		if not entry.begins_with("."):
			_collect_files(prefix + entry + "/", depth + 1, result)


func _ensure_project_folder() -> void:
	if bridge == null:
		var err := DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(root_dir))
		if err != OK:
			_log("Gagal membuat htdocs. Kode: " + str(err))
			return
	# file contoh hanya untuk htdocs yang masih kosong, supaya proyek salinan tidak tercampur
	if not _list_files().is_empty():
		return
	_write_file(STARTER_FILE, "<?php\necho '<h1>AXION Engine is ready!</h1>';\necho '<p>Your project is running from htdocs.</p>';\n")
	_write_file("db.php", "<?php\n// Tes koneksi ke MySQL dari server Termux\nmysqli_report(MYSQLI_REPORT_OFF);\n$db = @new mysqli('127.0.0.1', 'root', '', '', 3306);\necho $db->connect_errno\n    ? 'MySQL belum tersambung: ' . htmlspecialchars($db->connect_error)\n    : 'MySQL tersambung: ' . $db->server_info;\n")


func _refresh_files() -> void:
	var latest := _list_files()
	var unchanged := latest == file_names
	file_names = latest
	if files_list != null and is_instance_valid(files_list) and (not unchanged or files_list.item_count != file_names.size()):
		files_list.clear()
		for file_name in file_names:
			files_list.add_item("  " + file_name)
	if file_count_label != null and is_instance_valid(file_count_label):
		file_count_label.text = str(file_names.size())


# File yang disalin lewat ZArchiver dll. langsung muncul tanpa membuka ulang aplikasi.
func _start_file_watcher() -> void:
	var timer := Timer.new()
	timer.wait_time = 2.0
	timer.autostart = true
	timer.timeout.connect(_on_file_watch)
	add_child(timer)


func _on_file_watch() -> void:
	if active_page == "Files" or active_page == "Overview":
		_refresh_files()


func _notification(what: int) -> void:
	if what != NOTIFICATION_APPLICATION_RESUMED and what != NOTIFICATION_APPLICATION_FOCUS_IN:
		return
	if not is_node_ready():
		return
	_refresh_files()
	if active_page == "Overview":
		_refresh_server_status()
	# muat ulang isi editor hanya bila belum diubah di aplikasi
	if active_page == "Editor" and editor != null and is_instance_valid(editor) and editor.text == loaded_text:
		if _file_exists(selected_file) and _read_file(selected_file).replace("\r\n", "\n") != loaded_text.replace("\r\n", "\n"):
			_load_file(selected_file)


func _on_file_selected(index: int) -> void:
	if index < 0 or index >= file_names.size():
		return
	_save_before_switch_if_needed()
	var picked := file_names[index]
	_load_file(picked)
	if selected_file == picked:
		_switch_page("Editor")


func _load_file(filename: String) -> void:
	var exists := _file_exists(filename)
	if exists and not _is_text_file(filename):
		_log("File biner atau lebih dari 1 MB tidak dibuka di editor: " + filename)
		return
	selected_file = filename
	if filename_input != null and is_instance_valid(filename_input):
		filename_input.text = filename
	if editor != null and is_instance_valid(editor):
		editor.text = _read_file(filename) if exists else ""
		loaded_text = editor.text


func _save_before_switch_if_needed() -> void:
	if selected_file.is_empty() or editor == null or not is_instance_valid(editor):
		return
	# tanpa perubahan tidak ditulis, agar file baru dari luar tidak tertimpa isi lama
	if editor.text == loaded_text:
		return
	if _file_exists(selected_file) and _write_file(selected_file, editor.text):
		loaded_text = editor.text


func _save_selected_file() -> void:
	if editor == null or not is_instance_valid(editor) or filename_input == null:
		return
	var name := filename_input.text.strip_edges()
	if not _is_safe_filename(name):
		_log("Nama file tidak valid. Contoh: index.php")
		return
	if _file_exists(name) and not _is_text_file(name):
		_log("File biner tidak boleh ditimpa dari editor: " + name)
		return
	if not _write_file(name, editor.text):
		_log("Gagal menyimpan file: " + name)
		return
	selected_file = name
	loaded_text = editor.text
	_refresh_files()
	_log("[color=#56E0A2]Saved:[/color] " + name)


func _new_file() -> void:
	if filename_input == null:
		return
	var name := filename_input.text.strip_edges()
	if not _is_safe_filename(name):
		_log("Masukkan nama file yang valid, misalnya about.php.")
		return
	if _file_exists(name):
		_log("File sudah ada: " + name)
		_load_file(name)
		_switch_page("Editor")
		return
	if not _write_file(name, "<?php\n\n"):
		_log("Tidak bisa membuat file: " + name)
		return
	_refresh_files()
	_load_file(name)
	_log("File baru dibuat: " + name)
	_switch_page("Editor")


func _reload_editor_file() -> void:
	if filename_input == null:
		return
	var name := filename_input.text.strip_edges()
	if not _is_safe_filename(name):
		_log("Nama file tidak valid.")
		return
	_load_file(name)
	_log("File dimuat: " + name)


func _is_safe_filename(name: String) -> bool:
	if name.is_empty() or name.begins_with("/") or name.ends_with("/") or name.contains("\\") or name.contains("..") or name.contains(":"):
		return false
	return true


func _load_user_preferences() -> void:
	var config := ConfigFile.new()
	if config.load(USER_SETTINGS_PATH) == OK:
		auto_start_enabled = bool(config.get_value("startup", "auto_start", true))


func _save_user_preferences() -> void:
	var config := ConfigFile.new()
	config.set_value("startup", "auto_start", auto_start_enabled)
	var save_error := config.save(USER_SETTINGS_PATH)
	if save_error != OK:
		_log("Gagal menyimpan preferensi auto-start. Kode: " + str(save_error))


func _on_auto_start_toggled(enabled: bool) -> void:
	auto_start_enabled = enabled
	_save_user_preferences()
	_log("Auto-start saat aplikasi dibuka: " + ("AKTIF" if enabled else "NONAKTIF") + ".")


func _auto_start_on_launch() -> void:
	if not auto_start_enabled:
		_log("Auto-start dinonaktifkan. Tekan START SERVER untuk menjalankan secara manual.")
		return
	_log("Auto-start aktif. Mencoba menyalakan PHP server...")
	_start_server()


func _start_server() -> void:
	if server_running or server_starting:
		return
	server_starting = true
	_set_server_starting()
	var root_path := ProjectSettings.globalize_path(root_dir)
	var bind_host := LAN_BIND_HOST if lan_access_enabled else LOOPBACK_HOST
	if OS.get_name() == "Android":
		if Engine.has_singleton("AXIONPhpRuntime"):
			var bridge = Engine.get_singleton("AXIONPhpRuntime")
			var result = bridge.call("startServer", root_path, bind_host, DEFAULT_PORT)
			server_starting = false
			if bool(result):
				_set_server_state(true)
				_refresh_network_addresses()
				_log("Android PHP runtime melaporkan server aktif pada " + bind_host + ":" + str(DEFAULT_PORT) + ".")
			else:
				_set_server_state(false)
				_log("PHP runtime Android gagal memulai server. Periksa log native runtime.")
		else:
			server_starting = false
			_set_server_state(false)
			_log("AUTO-START TIDAK DAPAT MENJALANKAN PHP: AXIONPhpRuntime belum terpasang di APK ini.")
			_log("UI dan folder htdocs siap, tetapi APK membutuhkan PHP Android runtime + plugin native.")
		return

	var php_path := _find_php_executable()
	if php_path.is_empty():
		server_starting = false
		_set_server_state(false)
		runtime_label.text = "PHP CLI not found"
		_log("Auto-start gagal: PHP CLI tidak ditemukan. Pasang PHP dan tambahkan ke PATH.")
		return
	var args := PackedStringArray(["-S", bind_host + ":" + str(DEFAULT_PORT), "-t", root_path])
	server_pid = OS.create_process(php_path, args, false)
	if server_pid <= 0:
		server_starting = false
		_set_server_state(false)
		_log("Gagal membuat proses PHP. Periksa izin executable dan apakah port 8080 sedang digunakan.")
		return
	_log("PHP process dibuat. Memeriksa apakah localhost:" + str(DEFAULT_PORT) + " benar-benar menerima koneksi...")
	var is_listening := await _probe_local_server()
	server_starting = false
	if is_listening:
		_set_server_state(true)
		_refresh_network_addresses()
		_log("PHP server terverifikasi aktif pada " + bind_host + ":" + str(DEFAULT_PORT) + " (PID " + str(server_pid) + ").")
		if lan_access_enabled:
			_log("Akses Wi-Fi aktif. Perangkat lain harus memakai Wi-Fi URL yang ditampilkan.")
	else:
		if server_pid > 0:
			OS.kill(server_pid)
		server_pid = -1
		_set_server_state(false)
		_log("PHP process berjalan tetapi localhost:" + str(DEFAULT_PORT) + " tidak menerima koneksi. Periksa port, runtime, dan console.")


func _stop_server() -> void:
	if OS.get_name() == "Android":
		if Engine.has_singleton("AXIONPhpRuntime"):
			Engine.get_singleton("AXIONPhpRuntime").call("stopServer")
	elif server_pid > 0:
		OS.kill(server_pid)
	server_pid = -1
	_set_server_state(false)
	_log("PHP server dihentikan.")


func _probe_local_server() -> bool:
	for attempt in range(20):
		if server_pid <= 0 or not OS.is_process_running(server_pid):
			return false
		var peer := StreamPeerTCP.new()
		var connect_error := peer.connect_to_host(LOOPBACK_HOST, DEFAULT_PORT)
		if connect_error == OK:
			for poll_attempt in range(3):
				peer.poll()
				if peer.get_status() == StreamPeerTCP.STATUS_CONNECTED:
					peer.disconnect_from_host()
					return true
				if peer.get_status() == StreamPeerTCP.STATUS_ERROR:
					break
				await get_tree().create_timer(0.05).timeout
			peer.disconnect_from_host()
		await get_tree().create_timer(0.1).timeout
	return false


func _set_server_starting() -> void:
	if status_label != null and is_instance_valid(status_label):
		status_label.text = "STARTING"
		status_label.add_theme_color_override("font_color", C_AMBER)
	if status_panel != null and is_instance_valid(status_panel):
		status_panel.add_theme_stylebox_override("panel", _pill_style(Color("#45351F")))
	if start_button != null and is_instance_valid(start_button):
		start_button.disabled = true
	if stop_button != null and is_instance_valid(stop_button):
		stop_button.disabled = true
	if runtime_label != null and is_instance_valid(runtime_label):
		runtime_label.text = "CHECKING PHP SERVER..."


func _find_php_executable() -> String:
	if OS.get_name() == "Windows":
		if FileAccess.file_exists("res://bin/php/php.exe"):
			return ProjectSettings.globalize_path("res://bin/php/php.exe")
		return "php.exe"
	return "php"


func _set_server_state(running: bool) -> void:
	server_running = running
	server_starting = false
	if status_label != null and is_instance_valid(status_label):
		status_label.text = "RUNNING" if running else "STOPPED"
		status_label.add_theme_color_override("font_color", C_GREEN if running else C_RED)
	if status_panel != null and is_instance_valid(status_panel):
		status_panel.add_theme_stylebox_override("panel", _pill_style(Color("#153B35") if running else Color("#452535")))
	if start_button != null and is_instance_valid(start_button):
		start_button.disabled = running
	if stop_button != null and is_instance_valid(stop_button):
		stop_button.disabled = not running
	if runtime_label != null and is_instance_valid(runtime_label):
		runtime_label.text = "PHP SERVER ACTIVE" if running else "PHP SERVER IDLE"


func _update_server_controls() -> void:
	_set_server_state(server_running)


func _update_runtime_info() -> void:
	if runtime_label == null or not is_instance_valid(runtime_label):
		return
	if server_running:
		runtime_label.text = "PHP SERVER ACTIVE"
		runtime_label.add_theme_color_override("font_color", C_GREEN)
	elif OS.get_name() == "Android" and Engine.has_singleton("AXIONPhpRuntime"):
		runtime_label.text = "PHP RUNTIME SIAP"
		runtime_label.add_theme_color_override("font_color", C_MUTED)
	elif OS.get_name() == "Android":
		runtime_label.text = "OFFLINE FILE WORKSPACE READY • PHP RUNTIME NOT BUNDLED"
		runtime_label.add_theme_color_override("font_color", C_AMBER)
	else:
		runtime_label.text = "PHP CLI • Desktop runtime"
		runtime_label.add_theme_color_override("font_color", C_MUTED)


func _open_browser() -> void:
	if not server_running:
		_log("Server belum aktif. Tekan START SERVER terlebih dahulu.")
		return
	OS.shell_open(_get_localhost_url())
	_log("Membuka localhost di browser perangkat ini.")


func _copy_address() -> void:
	DisplayServer.clipboard_set(_get_localhost_url())
	_log("Localhost URL copied: " + _get_localhost_url())


func _copy_lan_address() -> void:
	var address := _get_lan_url()
	if address.is_empty():
		_log("Wi-Fi URL belum tersedia. Sambungkan perangkat ke Wi-Fi dan mulai server.")
		return
	DisplayServer.clipboard_set(address)
	_log("Wi-Fi URL copied: " + address)


func _get_localhost_url() -> String:
	return "http://" + LOCALHOST_NAME + ":" + str(DEFAULT_PORT) + "/"


func _get_lan_url() -> String:
	if not lan_access_enabled:
		return ""
	var ip_address := _get_lan_ipv4()
	if ip_address.is_empty():
		return ""
	return "http://" + ip_address + ":" + str(DEFAULT_PORT) + "/"


func _refresh_network_addresses() -> void:
	if url_label != null and is_instance_valid(url_label):
		url_label.text = _get_localhost_url()
	if lan_url_label == null or not is_instance_valid(lan_url_label):
		return
	if not lan_access_enabled:
		lan_url_label.text = "Wi-Fi URL: disabled (local device only)"
		lan_url_label.add_theme_color_override("font_color", C_MUTED)
		return
	var lan_url := _get_lan_url()
	if lan_url.is_empty():
		lan_url_label.text = "Wi-Fi URL: connect to Wi-Fi to detect this phone's address"
		lan_url_label.add_theme_color_override("font_color", C_AMBER)
	else:
		lan_url_label.text = "WI-FI URL: " + lan_url
		lan_url_label.add_theme_color_override("font_color", C_CYAN)


func _get_lan_ipv4() -> String:
	var preferred: Array[String] = []
	var other_private: Array[String] = []
	for address in IP.get_local_addresses():
		var ip_address := str(address)
		if ip_address.count(".") != 3:
			continue
		var parts := ip_address.split(".")
		if parts.size() != 4:
			continue
		var first := int(parts[0])
		var second := int(parts[1])
		if first == 127 or first == 0 or first == 169:
			continue
		if first == 192 and second == 168:
			preferred.append(ip_address)
		elif first == 10 or (first == 172 and second >= 16 and second <= 31):
			other_private.append(ip_address)
	if not preferred.is_empty():
		return preferred[0]
	if not other_private.is_empty():
		return other_private[0]
	return ""


func _on_lan_access_toggled(enabled: bool) -> void:
	lan_access_enabled = enabled
	if server_running:
		_log("Menerapkan ulang pengaturan akses jaringan...")
		_stop_server()
		_start_server()
	else:
		_refresh_network_addresses()


func _open_project_folder() -> void:
	var folder := ProjectSettings.globalize_path(root_dir)
	if OS.get_name() == "Android":
		DisplayServer.clipboard_set(folder)
		_log("Path htdocs disalin: " + folder)
	else:
		OS.shell_open(folder)


func _clear_log() -> void:
	log_messages.clear()
	if log_box != null and is_instance_valid(log_box):
		log_box.clear()
	_log("Console cleared.")


func _log(message: String) -> void:
	var timestamp := Time.get_time_string_from_system()
	var entry := "[" + timestamp + "] " + message
	log_messages.append(entry)
	if log_messages.size() > 300:
		log_messages.pop_front()
	if log_box != null and is_instance_valid(log_box):
		_append_log_line(entry)


func _append_log_line(message: String) -> void:
	if log_box != null and is_instance_valid(log_box):
		log_box.append_text("[color=#4ED8E8]●[/color] " + message + "\n")


func _exit_tree() -> void:
	if server_running:
		_stop_server()

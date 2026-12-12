extends CanvasLayer
## Kontrola a instalace nové verze přímo v aplikaci (jen Android). Při startu se zeptá
## GitHub Releases na nejnovější release; je-li novější než application/config/version,
## ukáže proužek „Nová verze“ s tlačítkem Aktualizovat. Hra APK stáhne sama (s procenty)
## a předá ho systémovému instalátoru; uživatel jen potvrdí instalaci. Při selhání
## (chybí oprávnění, síť, nepodporovaný systém) nabídne stažení v prohlížeči.
## Proužek leží v horní části displeje, kterou CarInput ignoruje (ne zatáčení).

const REPO := "Ugga83/apex-blitz"
const API_URL := "https://api.github.com/repos/%s/releases/latest" % REPO
const APK_MIME := "application/vnd.github+json"

var _panel: PanelContainer
var _label: Label
var _button: Button
var _download_url := ""
var _page_url := ""
var _apk_path := ""
var _latest := ""
var _dl: HTTPRequest
var _installing := false


func _ready() -> void:
	layer = 100
	_build_ui()
	set_process(false)
	if OS.get_name() != "Android" and not OS.get_cmdline_user_args().has("--check-update"):
		return
	var http := HTTPRequest.new()
	http.timeout = 10.0
	add_child(http)
	http.request_completed.connect(_on_response.bind(http))
	if http.request(API_URL, ["Accept: " + APK_MIME, "User-Agent: ApexBlitz"]) != OK:
		http.queue_free()


func _build_ui() -> void:
	_panel = PanelContainer.new()
	_panel.visible = false
	_panel.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_panel.position.y = 60.0
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.03, 0.03, 0.08, 0.92)
	sb.border_color = Color(1.0, 0.55, 0.12)
	sb.set_border_width_all(2)
	sb.set_content_margin_all(8)
	_panel.add_theme_stylebox_override("panel", sb)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	_panel.add_child(row)
	_label = Label.new()
	_label.add_theme_font_size_override("font_size", 20)
	row.add_child(_label)
	_button = Button.new()
	_button.text = "Aktualizovat"
	_button.focus_mode = Control.FOCUS_NONE
	_button.pressed.connect(_on_update_pressed)
	row.add_child(_button)
	var close := Button.new()
	close.text = "✕"
	close.focus_mode = Control.FOCUS_NONE
	close.pressed.connect(func() -> void:
		if _dl:
			_dl.cancel_request()
			_dl.queue_free()
			_dl = null
		set_process(false)
		_panel.hide())
	row.add_child(close)
	add_child(_panel)


func _on_response(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray,
		http: HTTPRequest) -> void:
	http.queue_free()
	if result != HTTPRequest.RESULT_SUCCESS or code != 200:
		return
	var data: Variant = JSON.parse_string(body.get_string_from_utf8())
	if not data is Dictionary:
		return
	_latest = str(data.get("tag_name", "")).trim_prefix("v")
	var current := str(ProjectSettings.get_setting("application/config/version", "0.0.0"))
	if not _is_newer(_latest, current):
		return
	_page_url = str(data.get("html_url", ""))
	for a: Variant in data.get("assets", []):
		if a is Dictionary and str(a.get("name", "")).ends_with(".apk"):
			_download_url = str(a.get("browser_download_url", ""))
			break
	_show("Nová verze %s (máš %s)" % [_latest, current])


func _show(text: String) -> void:
	_label.text = text
	_panel.show()
	_panel.reset_size()
	_panel.position.x = (get_viewport().get_visible_rect().size.x - _panel.size.x) * 0.5


func _on_update_pressed() -> void:
	if _installing:
		return
	if _download_url == "" or OS.get_name() != "Android":
		_open_page()
		return
	if _apk_path != "" and FileAccess.file_exists(_apk_path):
		_install()  # už staženo (např. po povolení instalace z této aplikace)
		return
	var dir := _external_cache_dir()
	if dir == "":
		_open_page()
		return
	_apk_path = dir.path_join("apex-blitz-%s.apk" % _latest)
	_dl = HTTPRequest.new()
	_dl.download_file = _apk_path
	_dl.download_chunk_size = 262144
	_dl.timeout = 0.0
	add_child(_dl)
	_dl.request_completed.connect(_on_downloaded)
	if _dl.request(_download_url, ["User-Agent: ApexBlitz"]) != OK:
		_dl.queue_free()
		_dl = null
		_fail("Stažení se nepodařilo")
		return
	_installing = true
	_button.disabled = true
	set_process(true)


func _process(_delta: float) -> void:
	if _dl == null:
		return
	var total := _dl.get_body_size()
	var got := _dl.get_downloaded_bytes()
	if total > 0:
		_label.text = "Stahuji %s: %d %%" % [_latest, int(100.0 * got / total)]
	else:
		_label.text = "Stahuji %s: %.1f MB" % [_latest, got / 1048576.0]


func _on_downloaded(result: int, code: int, _h: PackedStringArray, _b: PackedByteArray) -> void:
	set_process(false)
	if _dl:
		_dl.queue_free()
		_dl = null
	_installing = false
	_button.disabled = false
	if result != HTTPRequest.RESULT_SUCCESS or code != 200:
		DirAccess.remove_absolute(_apk_path)
		_apk_path = ""
		_fail("Stažení se nepodařilo")
		return
	_install()


## Spustí systémový instalátor s staženým APK. Vyžaduje povolení „Instalovat neznámé
## aplikace“ pro tuto hru (REQUEST_INSTALL_PACKAGES); když chybí, otevře příslušné nastavení.
func _install() -> void:
	var rt: Object = Engine.get_singleton("AndroidRuntime") if Engine.has_singleton("AndroidRuntime") else null
	if rt == null:
		_open_page()
		return
	var ctx: Variant = rt.call("getApplicationContext")
	var intent_cls: Variant = JavaClassWrapper.wrap("android.content.Intent")
	var uri_cls: Variant = JavaClassWrapper.wrap("android.net.Uri")
	if ctx == null or intent_cls == null or uri_cls == null:
		_open_page()
		return
	if not ctx.getPackageManager().canRequestPackageInstalls():
		var settings: Variant = intent_cls.new("android.settings.MANAGE_UNKNOWN_APP_SOURCES",
				uri_cls.parse("package:" + str(ctx.getPackageName())))
		settings.addFlags(0x10000000)
		ctx.startActivity(settings)
		_label.text = "Povol instalaci z této aplikace a stiskni Aktualizovat"
		_button.text = "Instalovat"
		_panel.reset_size()
		return
	# Uri.fromFile bez FileProvideru: vypnout kontrolu file:// URI (StrictMode).
	var sm_cls: Variant = JavaClassWrapper.wrap("android.os.StrictMode")
	var vm_builder: Variant = JavaClassWrapper.wrap("android.os.StrictMode$VmPolicy$Builder")
	if sm_cls != null and vm_builder != null:
		sm_cls.setVmPolicy(vm_builder.new().build())
	var file_cls: Variant = JavaClassWrapper.wrap("java.io.File")
	var uri: Variant = uri_cls.fromFile(file_cls.new(_apk_path))
	var intent: Variant = intent_cls.new("android.intent.action.VIEW")
	intent.setDataAndType(uri, "application/vnd.android.package-archive")
	intent.addFlags(0x10000000 | 0x1)  # NEW_TASK | GRANT_READ_URI_PERMISSION
	ctx.startActivity(intent)
	_label.text = "Potvrď instalaci verze %s" % _latest
	_panel.reset_size()


func _external_cache_dir() -> String:
	if not Engine.has_singleton("AndroidRuntime"):
		return ""
	var ctx: Variant = Engine.get_singleton("AndroidRuntime").call("getApplicationContext")
	if ctx == null:
		return ""
	var f: Variant = ctx.getExternalCacheDir()
	if f == null:
		return ""
	return str(f.getAbsolutePath())


func _fail(msg: String) -> void:
	_label.text = msg
	_button.text = "V prohlížeči"
	_button.pressed.disconnect(_on_update_pressed)
	_button.pressed.connect(_open_page)
	_panel.reset_size()


func _open_page() -> void:
	OS.shell_open(_download_url if _download_url != "" else _page_url)


static func _is_newer(a: String, b: String) -> bool:
	var pa := a.split(".")
	var pb := b.split(".")
	for i in maxi(pa.size(), pb.size()):
		var x := int(pa[i]) if i < pa.size() else 0
		var y := int(pb[i]) if i < pb.size() else 0
		if x != y:
			return x > y
	return false

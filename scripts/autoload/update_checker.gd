extends CanvasLayer
## Kontrola nové verze (jen Android). Při startu se zeptá GitHub Releases na nejnovější
## release; je-li novější než application/config/version, ukáže proužek „Nová verze“
## s tlačítkem Aktualizovat, které otevře stažení APK v prohlížeči (stažený soubor pak
## uživatel nainstaluje z oznámení). Přímá instalace z hry se nepovedla: instalátor
## Androidu nepřečte soubor z privátní složky hry bez FileProvideru.
## Proužek leží v horní části displeje, kterou CarInput ignoruje (ne zatáčení).

const REPO := "Ugga83/apex-blitz"
const API_URL := "https://api.github.com/repos/%s/releases/latest" % REPO
const APK_MIME := "application/vnd.github+json"

var _panel: PanelContainer
var _label: Label
var _button: Button
var _download_url := ""
var _page_url := ""
var _latest := ""


func _ready() -> void:
	layer = 100
	_build_ui()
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
	close.pressed.connect(_panel.hide)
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
	_open_page()
	_label.text = "Stáhni APK a nainstaluj ho z oznámení"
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

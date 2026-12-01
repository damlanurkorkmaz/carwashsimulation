extends Node
## İş emri: adımlar, iş kuralları, puan ve cezalar (autoload adı: Job).

signal changed
signal toast(text: String, bad: bool)
signal finished

const STEPS := [
	{"id": "onyikama", "name": "Ön yıkama"},
	{"id": "kopuk", "name": "Köpük + bekleme"},
	{"id": "durulama", "name": "Durulama"},
]

## Her kural: p = ceza puanı, t = kuralın açıklaması, m = ihlal mesajı.
const RULES := {
	"R2": {"p": 6, "t": "Önce ön yıkama: kaba kir suyla gider, köpük ondan sonra.", "m": "Ön yıkama yapmadan köpükledin"},
	"R5": {"p": 4, "t": "Köpük alttan yukarı sıkılır; en kirli alt kısım en uzun bekler.", "m": "Köpüğe tavandan başladın"},
	"R3": {"p": 6, "t": "Köpük birkaç dakika bekletilir (oyunda 10 sn), sonra durulanır.", "m": "Köpüğü beklemeden duruladın"},
	"R3k": {"p": 6, "t": "Köpük araç üstünde asla kurumaz.", "m": "Köpük kurudu: leke riski"},
	"R4": {"p": 4, "t": "Ön yıkama ve durulama yukarıdan aşağı yapılır.", "m": "Suya alttan başladın"},
}
const RULE_ORDER := ["R2", "R5", "R3", "R3k", "R4"]

var done := {}
var score := 100
var hits := {}
var mistakes: Array[String] = []
var start_msec := 0


func _ready() -> void:
	reset()


func reset() -> void:
	done = {}
	score = 100
	hits = {}
	mistakes.clear()
	start_msec = Time.get_ticks_msec()
	changed.emit()


func is_done(id: String) -> bool:
	return done.get(id, false)


func current_step() -> String:
	for s in STEPS:
		if not is_done(s["id"]):
			return s["id"]
	return ""


func step_name(id: String) -> String:
	for s in STEPS:
		if s["id"] == id:
			return s["name"]
	return id


func penal(id: String) -> void:
	if hits.has(id):
		return
	hits[id] = true
	var r: Dictionary = RULES[id]
	score = maxi(0, score - int(r["p"]))
	mistakes.append("%s (−%d)" % [r["m"], r["p"]])
	toast.emit("Kural ihlali: %s · −%d" % [r["m"], r["p"]], true)
	changed.emit()


func complete(id: String, silent := false) -> void:
	if is_done(id):
		return
	done[id] = true
	if not silent:
		toast.emit("%s tamam!" % step_name(id), false)
	changed.emit()
	if current_step() == "":
		finished.emit()


func elapsed_text() -> String:
	var sec := int((Time.get_ticks_msec() - start_msec) / 1000)
	return "%d:%02d" % [sec / 60, sec % 60]

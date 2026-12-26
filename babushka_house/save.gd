class_name Save
extends RefCounted
# Память игры: пройден ли сюжет, с какого места продолжать, настройки.

static var file := "user://save.cfg"
static var done := false          # сюжет пройден — открыта прогулка по селу
static var part := ""             # с какой части продолжать ("" — нечего продолжать)
static var volume := 1.0
static var sens := 1.0


static func read() -> void:
	var c := ConfigFile.new()
	if c.load(file) != OK:
		return
	done = c.get_value("игра", "пройдена", false)
	part = c.get_value("игра", "часть", "")
	volume = clampf(c.get_value("настройки", "громкость", 1.0), 0.0, 1.0)
	sens = clampf(c.get_value("настройки", "чувствительность", 1.0), 0.3, 2.0)


static func write() -> void:
	var c := ConfigFile.new()
	c.set_value("игра", "пройдена", done)
	c.set_value("игра", "часть", part)
	c.set_value("настройки", "громкость", volume)
	c.set_value("настройки", "чувствительность", sens)
	c.save(file)


static func apply() -> void:
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(volume, 0.0001)))
	AudioServer.set_bus_mute(0, volume < 0.01)

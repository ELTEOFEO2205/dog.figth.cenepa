extends AirplaneBase
class_name Cheetah


func _init() -> void:
	configure_airframe(0, 3.8, 320.0, 210.0, "res://mirage.jpeg")
	call_sign = "PILOTO ROJO"


func create_missile() -> Missile:
	var missile: Missile = super.create_missile()
	missile.configure_profile(5.8, 590.0, 7.5)
	return missile


func create_flare() -> Flare:
	var flare: Flare = super.create_flare()
	flare.configure_profile(1.8, 1.15)
	return flare

extends AirplaneBase
class_name Sukhoi


func _init() -> void:
	configure_airframe(1, 2.4, 450.0, 260.0, "res://sukoi.jpeg")
	call_sign = "CH-EAGLE"


func create_missile() -> Missile:
	var missile: Missile = super.create_missile()
	missile.configure_profile(4.5, 650.0, 8.0)
	return missile


func create_flare() -> Flare:
	var flare: Flare = super.create_flare()
	flare.configure_profile(1.8, 1.35)
	return flare

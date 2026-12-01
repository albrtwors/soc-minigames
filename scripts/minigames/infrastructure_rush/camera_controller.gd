# res://scripts/minigames/infrastructure_rush/camera_controller.gd
extends Node3D

## Controla la cámara del minijuego entre MACRO (mesa completa), MICRO
## (enfoque a un dispositivo), zoom y FREECAM (navegación FPS con WASD).

signal freecam_cambiada(activa: bool)

const FOV_MIN: float = 20.0
const FOV_MAX: float = 90.0
const FOV_STEP: float = 5.0
const VELOCIDAD_FREECAM: float = 9.0
const SENSIBILIDAD_FREECAM: float = 0.0025
const PITCH_LIMITE: float = 1.5
const PAN_LIMITE_X: float = 10.0
const PAN_LIMITE_Z: float = 6.5

@onready var camara: Camera3D = $MainCamera3D
@onready var marker_macro: Marker3D = $MarkerMacro
@onready var marker_micro: Marker3D = $MarkerMicro

var _tween: Tween
var _fov_default: float = 60.0
var _fov_actual: float = 60.0
var _transform_previo: Transform3D = Transform3D.IDENTITY
var _yaw: float = 0.0
var _pitch: float = 0.0
var freecam_activa: bool = false
var _paneando: bool = false

func _ready() -> void:
	if camara:
		_fov_default = camara.fov
		_fov_actual = camara.fov
	if marker_macro:
		_transform_previo = marker_macro.global_transform
	set_process(true)

func _exit_tree() -> void:
	_paneando = false
	if freecam_activa:
		Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)

## Ubica la cámara en la vista macro. Llamar tras montar la escena.
func configurar_vista_macro() -> void:
	if not camara or not marker_macro:
		return
	_salir_freecam_sin_restaurar()
	_paneando = false
	camara.global_transform = marker_macro.global_transform
	camara.fov = _fov_actual
	camara.make_current()

## Interpola la cámara hasta el marker de enfoque de un dispositivo.
func enfocar_objetivo(marker: Marker3D) -> void:
	if not marker or not camara:
		return
	_salir_freecam_sin_restaurar()
	camara.fov = _fov_actual
	_animar_hacia(marker.global_position, marker.global_rotation)

## Devuelve la cámara a la vista general de la mesa.
func volver_a_macro() -> void:
	if not camara or not marker_macro:
		return
	_salir_freecam_sin_restaurar()
	camara.fov = _fov_actual
	_animar_hacia(marker_macro.global_position, marker_macro.global_rotation)

func zoom_in() -> void:
	_aplicar_fov(_fov_actual - FOV_STEP)

func zoom_out() -> void:
	_aplicar_fov(_fov_actual + FOV_STEP)

func _aplicar_fov(valor: float) -> void:
	if freecam_activa:
		return
	_fov_actual = clampf(valor, FOV_MIN, FOV_MAX)
	if camara:
		camara.fov = _fov_actual

func restablecer_vista_default() -> void:
	freecam_activa = false
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	_fov_actual = _fov_default
	if camara:
		camara.fov = _fov_default
	configurar_vista_macro()
	freecam_cambiada.emit(false)

func toggle_freecam() -> void:
	if freecam_activa:
		desactivar_freecam()
	else:
		activar_freecam()

func activar_freecam() -> void:
	if not camara or freecam_activa:
		return
	detener_transiciones()
	_paneando = false
	_transform_previo = camara.global_transform
	freecam_activa = true
	_yaw = camara.global_rotation.y
	_pitch = camara.global_rotation.x
	camara.fov = maxf(_fov_actual, 70.0)
	Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
	freecam_cambiada.emit(true)

func desactivar_freecam() -> void:
	if not freecam_activa:
		return
	freecam_activa = false
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	if camara:
		camara.global_transform = _transform_previo
		camara.fov = _fov_actual
	freecam_cambiada.emit(false)

func _salir_freecam_sin_restaurar() -> void:
	if not freecam_activa:
		return
	freecam_activa = false
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	freecam_cambiada.emit(false)

func _process(delta: float) -> void:
	if not freecam_activa or not camara:
		return
	var cam_basis := camara.global_transform.basis
	var direccion := Vector3.ZERO
	if Input.is_key_pressed(KEY_W):
		direccion -= cam_basis.z
	if Input.is_key_pressed(KEY_S):
		direccion += cam_basis.z
	if Input.is_key_pressed(KEY_A):
		direccion -= cam_basis.x
	if Input.is_key_pressed(KEY_D):
		direccion += cam_basis.x
	if Input.is_key_pressed(KEY_E) or Input.is_key_pressed(KEY_SPACE):
		direccion += Vector3.UP
	if Input.is_key_pressed(KEY_Q) or Input.is_key_pressed(KEY_CTRL):
		direccion -= Vector3.UP
	if direccion.length_squared() <= 0.0:
		return
	var velocidad: float = VELOCIDAD_FREECAM
	if Input.is_key_pressed(KEY_SHIFT):
		velocidad *= 2.5
	camara.global_position += direccion.normalized() * velocidad * delta

func _unhandled_input(event: InputEvent) -> void:
	if freecam_activa:
		if event is InputEventMouseMotion:
			var motion := event as InputEventMouseMotion
			_yaw -= motion.relative.x * SENSIBILIDAD_FREECAM
			_pitch = clampf(_pitch - motion.relative.y * SENSIBILIDAD_FREECAM, -PITCH_LIMITE, PITCH_LIMITE)
			camara.global_rotation = Vector3(_pitch, _yaw, 0.0)
			get_viewport().set_input_as_handled()
		return

	if event is InputEventMouseButton:
		var boton := event as InputEventMouseButton
		if boton.button_index == MOUSE_BUTTON_MIDDLE:
			_paneando = boton.pressed
			if _paneando:
				detener_transiciones()
			get_viewport().set_input_as_handled()
			return

	if _paneando and event is InputEventMouseMotion:
		_panear((event as InputEventMouseMotion).relative)
		get_viewport().set_input_as_handled()


func _panear(relativo: Vector2) -> void:
	if not camara:
		return
	var altura: float = maxf(camara.global_position.y, 1.0)
	var alto_visible: float = 2.0 * altura * tan(deg_to_rad(camara.fov * 0.5))
	var alto_pantalla: float = maxf(get_viewport().get_visible_rect().size.y, 1.0)
	var escala: float = alto_visible / alto_pantalla

	var derecha := camara.global_basis.x
	derecha.y = 0.0
	var arriba := camara.global_basis.y
	arriba.y = 0.0
	if derecha.length_squared() < 0.0001:
		derecha = Vector3.RIGHT
	if arriba.length_squared() < 0.0001:
		arriba = Vector3.FORWARD

	var desplazamiento := (-derecha.normalized() * relativo.x + arriba.normalized() * relativo.y) * escala
	var nueva := camara.global_position + desplazamiento
	nueva.x = clampf(nueva.x, -PAN_LIMITE_X, PAN_LIMITE_X)
	nueva.z = clampf(nueva.z, -PAN_LIMITE_Z, PAN_LIMITE_Z)
	camara.global_position = nueva

func _animar_hacia(pos: Vector3, rot: Vector3) -> void:
	detener_transiciones()
	_tween = create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	_tween.tween_property(camara, "global_position", pos, 0.5)
	_tween.tween_property(camara, "global_rotation", rot, 0.5)

func detener_transiciones() -> void:
	if _tween:
		_tween.kill()
	_tween = null

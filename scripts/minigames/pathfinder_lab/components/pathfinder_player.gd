extends CharacterBody3D
class_name PathfinderPlayer

@export var velocidad: float = 3.0
@export var sensibilidad_mouse: float = 0.002
@export var nodo_camara: NodePath = ^"Camera3D"

var activo: bool = false
var terminal_abierta: bool = false
var camara: Camera3D

func _ready() -> void:
	camara = get_node_or_null(nodo_camara) as Camera3D
	if camara != null:
		camara.current = true

func configurar_control(esta_activo: bool, con_terminal_abierta: bool) -> void:
	activo = esta_activo
	terminal_abierta = con_terminal_abierta
	if not activo or terminal_abierta:
		velocity = Vector3.ZERO

func reiniciar_en(posicion: Vector3, rotacion_y: float = 0.0) -> void:
	global_position = posicion
	rotation.y = rotacion_y
	velocity = Vector3.ZERO
	if camara != null:
		camara.rotation.x = 0.0

func _physics_process(_delta: float) -> void:
	if not activo or terminal_abierta:
		velocity = Vector3.ZERO
		return
	var entrada := Vector2.ZERO
	if Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP):
		entrada.y -= 1.0
	if Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN):
		entrada.y += 1.0
	if Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT):
		entrada.x -= 1.0
	if Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT):
		entrada.x += 1.0
	entrada = entrada.normalized()
	if entrada.length() > 0.0:
		var direccion := transform.basis * Vector3(entrada.x, 0.0, entrada.y)
		velocity = direccion.normalized() * velocidad
	else:
		velocity = Vector3.ZERO
	move_and_slide()

func _unhandled_input(event: InputEvent) -> void:
	if not activo or terminal_abierta:
		return
	if event is InputEventMouseMotion and camara != null and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		rotate_y(-event.relative.x * sensibilidad_mouse)
		camara.rotate_x(-event.relative.y * sensibilidad_mouse)
		camara.rotation.x = clamp(camara.rotation.x, deg_to_rad(-89.0), deg_to_rad(89.0))
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)

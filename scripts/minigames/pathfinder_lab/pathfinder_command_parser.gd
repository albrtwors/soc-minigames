extends RefCounted
class_name PathfinderCommandParser

signal comando_ejecutado(texto: String, nombre: String, argumento: String)
signal directorio_cambiado(ruta: String)
signal archivo_leido(ruta: String, contenido: String)
signal permiso_cambiado(ruta: String, lectura: bool)
signal flag_leida(ruta: String)
signal salida(texto: String, color: Color)
signal limpiar_solicitado

const COLOR_ERROR := Color(1.0, 0.69, 0.13)
const COLOR_SISTEMA := Color(0.55, 0.68, 0.78)

var _vfs: PathfinderVFS
var _data: PathfinderLevelData
var _validador_cd: Callable

func configurar(vfs: PathfinderVFS, data: PathfinderLevelData, validador_cd: Callable = Callable()) -> void:
	_vfs = vfs
	_data = data
	_validador_cd = validador_cd

func ejecutar(texto: String) -> void:
	if _vfs == null:
		return
	var limpio := texto.strip_edges()
	if limpio.is_empty():
		return
	var separador := limpio.find(" ")
	var nombre := limpio.to_lower()
	var argumento := ""
	if separador >= 0:
		nombre = limpio.substr(0, separador).to_lower()
		argumento = limpio.substr(separador + 1).strip_edges()
	comando_ejecutado.emit(limpio, nombre, argumento)
	match nombre:
		"help":
			_emitir("Comandos: pwd, ls [-a] [ruta], cd <ruta>, cat <archivo>, chmod +r <ruta>, clear, help", COLOR_SISTEMA)
		"clear":
			limpiar_solicitado.emit()
		"pwd":
			_emitir(_vfs.actual)
		"ls":
			_ejecutar_ls(argumento)
		"cd":
			_ejecutar_cd(argumento)
		"cat":
			_ejecutar_cat(argumento)
		"chmod":
			_ejecutar_chmod(argumento)
		_:
			_emitir("%s: command not found" % nombre, COLOR_ERROR)

func _ejecutar_ls(argumento: String) -> void:
	var incluir_ocultos := false
	var ruta := _vfs.actual
	for parte in argumento.split(" ", false):
		if parte == "-a" or parte == "--all":
			incluir_ocultos = true
		elif not parte.is_empty():
			ruta = _vfs.resolver(parte, _vfs.actual)
	if ruta.is_empty():
		_emitir("ls: cannot access '%s': No such file or directory" % argumento, COLOR_ERROR)
		return
	if not _vfs.existe(ruta):
		_emitir("ls: cannot access '%s': No such file or directory" % argumento, COLOR_ERROR)
		return
	if not _vfs.tiene_permiso(ruta):
		_emitir("ls: cannot open directory '%s': Permission denied" % ruta, COLOR_ERROR)
		return
	var anterior := _vfs.mostrar_ocultos
	_vfs.mostrar_ocultos = incluir_ocultos
	var lineas := _vfs.listar(ruta)
	_vfs.mostrar_ocultos = anterior
	for linea in lineas:
		_emitir(str(linea))
	if lineas.is_empty():
		_emitir("", COLOR_SISTEMA)

func _ejecutar_cd(argumento: String) -> void:
	if argumento.is_empty():
		_emitir("cd: missing argument", COLOR_ERROR)
		return
	var ruta := _vfs.resolver(argumento, _vfs.actual)
	if ruta.is_empty() or not _vfs.existe(ruta):
		_emitir("cd: no such file or directory: %s" % argumento, COLOR_ERROR)
		return
	if not _vfs.es_directorio(ruta):
		_emitir("cd: not a directory: %s" % argumento, COLOR_ERROR)
		return
	if not _vfs.puede_entrar(ruta):
		_emitir("cd: permission denied: %s" % argumento, COLOR_ERROR)
		return
	if _validador_cd.is_valid():
		var bloqueo := str(_validador_cd.call(ruta))
		if not bloqueo.is_empty():
			_emitir(bloqueo, COLOR_ERROR)
			return
	if not _vfs.cambiar(ruta):
		_emitir("cd: permission denied: %s" % argumento, COLOR_ERROR)
		return
	directorio_cambiado.emit(_vfs.actual)

func _ejecutar_cat(argumento: String) -> void:
	if argumento.is_empty():
		_emitir("cat: missing argument", COLOR_ERROR)
		return
	var ruta := _vfs.resolver(argumento, _vfs.actual)
	if ruta.is_empty() or not _vfs.existe(ruta):
		_emitir("cat: %s: No such file or directory" % argumento, COLOR_ERROR)
		return
	if _vfs.es_directorio(ruta):
		_emitir("cat: %s: Is a directory" % ruta, COLOR_ERROR)
		return
	if not _vfs.tiene_permiso(ruta):
		_emitir("cat: %s: Permission denied" % ruta, COLOR_ERROR)
		return
	var contenido := _vfs.leer(ruta)
	_emitir(contenido)
	archivo_leido.emit(ruta, contenido)
	if _data != null and ruta == _data.flag_ruta:
		flag_leida.emit(ruta)

func _ejecutar_chmod(argumento: String) -> void:
	var partes := argumento.split(" ", false)
	if partes.size() < 2:
		_emitir("chmod: usage: chmod +r|-r <ruta>", COLOR_ERROR)
		return
	var modo := str(partes[0])
	var ruta := _vfs.resolver(str(partes[1]), _vfs.actual)
	if ruta.is_empty() or not _vfs.existe(ruta):
		_emitir("chmod: cannot access '%s': No such file or directory" % str(partes[1]), COLOR_ERROR)
		return
	var lectura := false
	if modo == "+r" or modo == "u+r" or modo == "4":
		lectura = true
	elif modo != "-r" and modo != "u-r" and modo != "0":
		_emitir("chmod: invalid mode: %s" % modo, COLOR_ERROR)
		return
	_vfs.cambiar_permiso(ruta, lectura)
	permiso_cambiado.emit(ruta, lectura)
	if lectura:
		_emitir("chmod: permiso de lectura concedido a %s" % ruta, COLOR_SISTEMA)
	else:
		_emitir("chmod: permiso de lectura retirado de %s" % ruta, COLOR_SISTEMA)

func _emitir(texto: String, color: Color = Color.WHITE) -> void:
	salida.emit(texto, color)

# res://scripts/data/NivelWebAuditData.gd
extends NivelArcadeData
class_name NivelWebAuditData

enum Fase {
	TUTORIAL = 0,
	SQLI_DOBLE = 1,
	XSS_SVG = 2,
	PRIVESC_SUID = 3
}

@export_group("Identidad de Fase")
@export var fase: Fase = Fase.SQLI_DOBLE
@export var nombre_fase: String = "DOBLE SQLI"
@export var host_objetivo: String = "lab.target.htb"
@export_multiline var briefing: String = ""
@export_multiline var objetivo: String = ""
@export var pistas: Array[String] = []

@export_group("Tutorial")
@export var pasos_tutorial: Array[Dictionary] = []

@export_group("SQLi · Acceso inicial")
@export var endpoint_login: String = "/login.php"
@export var usuario_objetivo: String = "admin"
@export var opciones_payload_login: Array[String] = []
@export var payloads_login_validos: Array[String] = []
@export_multiline var respuesta_login: String = "Sesión iniciada como administrador."

@export_group("SQLi · Extracción de datos")
@export var endpoint_busqueda: String = "/search.php"
@export var parametro_busqueda: String = "q"
@export var opciones_payload_dump: Array[String] = []
@export var payloads_dump_validos: Array[String] = []
@export var filas_dump: Array[String] = []
@export var flag_sql: String = ""
@export_multiline var respuesta_dump: String = "Datos extraídos de la base de datos."

@export_group("XSS · SVG y cookies")
@export var endpoint_perfil: String = "/profile.php"
@export var endpoint_admin: String = "/admin.php"
@export var endpoint_colector: String = "/collector.php"
@export var archivo_svg: String = "avatar.svg"
@export_multiline var contenido_svg: String = ""
@export var payloads_xss: Array[String] = []
@export var payloads_xss_validos: Array[String] = []
@export var nombre_cookie: String = "session"
@export var cookie_victima: String = "session=guest"
@export var cookie_admin: String = "session=admin"
@export var flag_cookie: String = ""
@export_multiline var respuesta_admin: String = "Panel de administración desbloqueado."

@export_group("Auditoría LinPEAS / SUID")
@export var usuario_inicial: String = "www-data"
@export var binario_vulnerable: String = "/usr/bin/find"
@export var lineas_linpeas: Array[String] = []
@export var comandos_explotacion: Array[String] = []
@export var tokens_comando: Array[String] = []
@export var flag_root: String = "FLAG{root_flag}"

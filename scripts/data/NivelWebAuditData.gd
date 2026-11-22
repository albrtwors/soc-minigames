# res://scripts/data/NivelWebAuditData.gd
# ============================================================
# DATOS DE FASE PARA "Web Audit Lab" (laboratorio estilo Hack The Box)
# ============================================================
# Cada archivo .tres de fase (res://scripts/data/web_audit_levels/)
# hidrata un objeto de esta clase. web_audit_lab.gd consume la fase
# mediante inicializar_minijuego(data_nivel: NivelArcadeData).
#
# PARA AÑADIR UNA FASE:
#   1. Crea un .tres nuevo en scripts/data/web_audit_levels/
#   2. Configura los exports de abajo según la fase.
#   3. Regístralo en minigame_frame_updated.gd -> level_data_resources.
extends NivelArcadeData
class_name NivelWebAuditData

enum Fase {
	TUTORIAL = 0,
	RECON_SQLI = 1,
	BYPASS_WAF = 2,
	PRIVESC_SUID = 3
}

@export_group("Identidad de Fase")
@export var fase: Fase = Fase.RECON_SQLI
@export var nombre_fase: String = "RECONOCIMIENTO"
@export var host_objetivo: String = "lab.target.htb"
@export_multiline var briefing: String = ""
@export_multiline var objetivo: String = ""
## Pistas mostradas en la barra lateral y en la pestaña GUÍA.
@export var pistas: Array[String] = []

@export_group("Tutorial")
## Pasos guiados: {"titulo": String, "texto": String}
@export var pasos_tutorial: Array[Dictionary] = []

@export_group("Reconocimiento / SQL Injection")
@export var endpoint_login: String = "/login.php"
@export var usuario_objetivo: String = "admin"
## Payloads que se ofrecen como botones en el formulario.
@export var opciones_payload: Array[String] = []
## Payloads que el servidor simulado acepta como bypass válido.
@export var payloads_validos: Array[String] = []
@export_multiline var respuesta_exito: String = "Sesión iniciada como administrador."

@export_group("WAF / Web Shell")
@export var waf_activo: bool = true
## Reglas que muestra el panel del WAF.
@export var reglas_waf: Array[String] = []
## Extensiones que el WAF bloquea si aparecen al final del nombre.
@export var extensiones_bloqueadas: Array[String] = ["php", "phtml", "phar"]
## Nombres de archivo que logran evadir el WAF (validación data-driven).
@export var nombres_archivo_validos: Array[String] = []
@export_multiline var contenido_shell: String = "<?php system($_GET['cmd']); ?>"
@export var nombre_shell_desplegada: String = "shell.pHp"

@export_group("Auditoría LinPEAS / SUID")
@export var usuario_inicial: String = "www-data"
@export var binario_vulnerable: String = "/usr/bin/find"
## Salida simulada de LinPEAS. Acepta BBCode para resaltar hallazgos.
@export var lineas_linpeas: Array[String] = []
## Comandos exactos que explotan el binario SUID.
@export var comandos_explotacion: Array[String] = []
## Fichas que el jugador puede pulsar para ensamblar el comando.
@export var tokens_comando: Array[String] = []
@export var flag_root: String = "FLAG{root_flag}"

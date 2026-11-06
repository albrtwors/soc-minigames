# res://scripts/data/NivelAccessControlData.gd
# ============================================================
# DATOS DE NIVEL PARA "Access Control" (verificación de credenciales)
# ============================================================
# Cada archivo .tres de nivel (res://scripts/data/access_control/)
# hidrata un objeto de esta clase. access_control_3d.gd lo consume a través de
# inicializar_minijuego(data_nivel: NivelArcadeData).
#
# PARA AÑADIR UN NIVEL:
#   1. Crea un .tres nuevo en scripts/data/access_control/
#   2. Configura los exports de abajo (banco_usuarios con sus reglas).
#   3. Regístralo en minigame_frame_updated.gd -> level_data_resources.
extends NivelArcadeData
class_name NivelAccessControlData

@export_group("Configuración Control de Acceso")
## Usuarios (credenciales) que pasan por el turno.
## Cada usuario:
## {
##   "nombre": String,
##   "email": String,
##   "password": String,
##   "campos_requeridos": Array[String],  # qué muestra la tarjeta de credenciales
##   "reglas_turno": Array[Dictionary]    # opcional: reglas fijas del turno
## }
## Regla (mismo formato que access_control_3d.gd / enum TipoRegla):
## {
##   "tipo": int  (0: MIN_LONGITUD_PASS, 1: REQUIERE_ESPECIAL, 2: DOMINIO_ESPECIFICO),
##   "parametro": Variant,   # ej. 8 para MIN_LONGITUD, "@empresa.com" para DOMINIO
##   "texto": String
## }
@export var banco_usuarios: Array[Dictionary] = []
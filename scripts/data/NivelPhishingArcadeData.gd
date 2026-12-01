# res://scripts/data/minigames/phishing/nivel_phishing_arcade_data.gd
extends NivelArcadeData
class_name NivelPhishingArcadeData

@export_group("Lote de Auditoría")
## Array de correos que se presentarán en la bandeja del cliente MailGuard.
## Estructura recomendada de cada Dictionary:
## {
##   "id_correo": "arc1_aws_factura",
##   "remitente_nombre": "AWS Billing",
##   "emisor": "facturacion@aws.amazon.com",
##   "reply_to": "facturacion@aws.amazon.com",
##   "return_path": "bounce@aws.amazon.com",
##   "para": "compras@empresa.com",
##   "fecha": "Lun, 24 Nov 2026 09:14 -0500",
##   "dominio_oficial": "aws.amazon.com",
##   "asunto": "Factura mensual de servicios cloud",
##   "cuerpo": "Texto completo del correo...",
##   "enlace_texto": "Ver factura",
##   "enlaces": [{
##       "texto": "Ver factura",
##       "href": "https://console.aws.amazon.com/billing",
##       "seguro": true,
##       "motivo": ""
##   }],
##   "adjuntos": [{
##       "nombre": "factura_noviembre_2026.pdf",
##       "tipo": "PDF",
##       "seguro": true,
##       "detalle": "Documento PDF de 2 páginas"
##   }],
##   "auth_spf": "PASS",   # PASS | FAIL | NONE
##   "auth_dkim": "PASS",
##   "auth_dmarc": "PASS",
##   "ssl_valido": true,   # TLS del transporte: NO demuestra legitimidad
##   "senales": ["Urgencia artificial", "Solicita credenciales"],
##   "es_fraude": false,
##   "motivo_fraude": "",
##   "monto": "$0.00"
## }
## Nota: hash_impreso/hash_real se conservan solo por compatibilidad con
## versiones anteriores; la auditoría actual NO valida un hash en el cuerpo
## del correo. La decisión se apoya en remitente, cabeceras, autenticación,
## enlaces, adjuntos y señales de ingeniería social.
@export var items_auditoria: Array[Dictionary] = []

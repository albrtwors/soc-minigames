# Guía de diseño: Nmap Library Stealth

Simulador táctico 2D cenital que reemplaza a `cyber_tools`. El auditor se desplaza por una librería **solo cuando ejecuta un comando `nmap` válido**: cada acierto mueve el sprite con un Tween hacia la siguiente estación, emite una onda de escaneo y dispara una reacción visual. No hay control manual con `WASD` ni flechas.

## Movimiento y feedback

| Elemento | Comportamiento |
| --- | --- |
| Comando válido | El sprite avanza desde su posición actual hasta la estación del paso, con easing cúbico y duración calculada desde `velocidad_jugador`. |
| Onda de escaneo | Línea cian desde el origen hasta la estación, con destello que viaja y anillo expansivo al llegar. |
| Estaciones | Marcadores numerados `P1`…`P4` unidos por una ruta cian tenue. La estación activa se resalta en ámbar. |
| Hosts revelados | La etiqueta del host pasa a verde con `servicio/puerto versión`. |
| Comando sigiloso correcto | Si había enjambre activo, los guardias se dispersan, los conos recuperan su color rojo tenue y la detección baja 12 puntos. |
| IP/rango incorrecto | Rebote: chispas rojas en estanterías cercanas, sacudida leve, log `REBOTE` y +8% de detección. |
| `-A`, `-T3`, `-T4`, `-T5` o escaneo amplio sin `-p`/`-sn`/`-T1` | Enjambre: 6 guardias con `!` corren hacia el sprite, conos rojos en cadena, overlay rojo, sacudida fuerte y +46% de detección. |
| 100% de detección | Panel `DETECTADO POR EL IDS`; `R` reinicia la fase. |

## Comandos de consola

| Entrada | Efecto |
| --- | --- |
| `help`, `?`, `--help`, `ayuda` | Muestra la referencia rápida en pantalla. |
| `clear`, `cls` | Limpia el log táctico. |
| `nmap ...` | Ejecuta/intenta el escaneo y guía el movimiento. |
| `T`, `F3`, botón `TERMINAL` | Abre u oculta la consola. |
| `Esc` | Cierra ayuda o consola. |
| `Enter`, botón `EJECUTAR` | Envía la línea escrita. |
| Botones `P1`…`P4` | Referencia rápida de los comandos del nivel; el paso actual queda activo. |

Flag principal: `-sn` y `-T0`/`-T1` = bajo ruido. `-sS` con `-p` = sigiloso. `-sV`, `-sC`, `-O` = más información, más ruido; compensa con `-p` y `-T1`.

## Guion de movimientos y reacciones

### Nivel 1 · Sala de lectura · 4 pasos

| Paso | Estación destino | Comando principal | Movimiento y reacción |
| --- | --- | --- | --- |
| 1 | `ESTANTERÍA A` (320, 365) | `nmap -sn 192.168.1.0/24 -T1` | Desde la entrada (180, 700) el sprite bordea la estantería inferior; pulso cian revela tres hosts. |
| 2 | `MESA LATERAL` (900, 470) | `nmap -sS -p 22,80 192.168.1.10 -T1` | Cruza por debajo del cono de la cámara; onda cian y etiquetas `22/tcp`, `80/tcp`. |
| 3 | `ARCHIVO` (650, 600) | `nmap -p 22,80,443 192.168.1.10 -T1` | Baja junto a la estantería vertical; pulso ámbar con el mapa de puertos. |
| 4 | `EXTRACCIÓN` (180, 220) | `nmap -sV -p 22 192.168.1.10 -T1` | Vuelve al lado de la entrada; pulso verde, `OpenSSH 9.3` y flag `FLAG{nmap_sn_host_discovery}`. |

Si el jugador escribe `nmap -A 192.168.1.10`, aparece el enjambre y el medidor sube. Si después escribe el comando del paso 1, los guardias se dispersan y el medidor baja 12 puntos.

### Nivel 2 · Servicios bajo vigilancia · 4 pasos

| Paso | Estación destino | Comando principal | Movimiento y reacción |
| --- | --- | --- | --- |
| 1 | `COBERTURA ESTE` (1260, 520) | `nmap -sn 192.168.1.0/24 -T1` | Entrada (1330, 600) → cobertura tras la estantería vertical; pulso cian con dos hosts. |
| 2 | `MESA DE MAPAS` (1050, 470) | `nmap -sS -sV -p 443 192.168.1.20 -T1` | Avanza por el pasillo este por encima de la mesa; revela `443/tcp https nginx 1.25` fuera del cono del IDS. |
| 3 | `TERMINAL SSH` (1380, 430) | `nmap -sS -sV -p 22 192.168.1.21 -T1` | Se desplaza hacia la derecha, rodeando el IDS; pulso cian y `OpenSSH 9.6`. |
| 4 | `COBERTURA CENTRAL` (650, 700) | `nmap -sS -sV -p 443,22 192.168.1.20 192.168.1.21 -T1` | Cruza hacia la cobertura central entre patrulla y estanterías; pulso verde y flag `FLAG{nmap_sv_syn_stealth}`. |

La patrulla y el IDS de mapas cambian sus conos a rojo en cadena si se usa ruido alto. Un `-sS` sin `-p` ni `-T1` se considera escaneo amplio y dispara la reacción.

### Nivel 3 · Auditoría restringida · 4 pasos

| Paso | Estación destino | Comando principal | Movimiento y reacción |
| --- | --- | --- | --- |
| 1 | `ZONA SEGURA` (1450, 800) | `nmap -sn 192.168.1.0/24 -T1` | Terminal segura (1250, 850) → esquina inferior derecha, fuera del IDS de terminal; pulso cian. |
| 2 | `ACCESO ARCHIVO` (1220, 480) | `nmap -sS -p 445 192.168.1.30 -T1` | La onda atraviesa la mesa y el sprite se sitúa bajo la sombra de la estantería; revela `445/tcp`. |
| 3 | `ARCHIVO RESTRINGIDO` (1500, 400) | `nmap -sV -p 445 192.168.1.30 -T1` | Entra en la zona roja protegido por la estantería vertical;marca `Samba 4.19`, conos estables. |
| 4 | `EXTRACCIÓN FINAL` (1450, 760) | `nmap -sC -sV -O -p 22,445 192.168.1.30 -T1` | Regresa a la terminal segura; pulso verde amplio, flag `FLAG{nmap_advanced_audit}` y cierre de misión. |

Los dos IDS y la patrulla forman la cadena de alerta. `-sC` y `-O` son ruidosos, pero el nivel los acepta porque llevan `-p` y `-T1`: el sprite avanza y, si había enjambre, lo calma.

## Referencia rápida visible

```text
help
clear
nmap -sn 192.168.1.0/24 -T1
nmap -sS -p 22,80 192.168.1.10 -T1
nmap -p 22,80,443 192.168.1.10 -T1
nmap -sV -p 22 192.168.1.10 -T1
nmap -sS -sV -p 443 192.168.1.20 -T1
nmap -sS -sV -p 22 192.168.1.21 -T1
nmap -sS -sV -p 443,22 192.168.1.20 192.168.1.21 -T1
nmap -sS -p 445 192.168.1.30 -T1
nmap -sV -p 445 192.168.1.30 -T1
nmap -sC -sV -O -p 22,445 192.168.1.30 -T1
```

## Notas de integración

- ID del minijuego: `nmap_library_stealth`; reemplaza a `cyber_tools` en el menú y el frame.
- Escena: `res://scenes/minigames/nmap_library_stealth/NmapLibraryStealth.tscn`.
- Datos: `scripts/data/nmap_library_stealth_levels/`; cada fase tiene 4 `objetivos` con `comandos`, `destino_x/y`, `etiqueta`, `reaccion` y `pista`.
- señal: `minijuego_completado(puntos: int)`.
- El frame registra el minijuego como 2D normal, sin cámara 3D.
- `MundoViewport/SubViewport/Mundo` mantiene la `Camera2D` recortada dentro del frame; el HUD vive fuera del viewport.

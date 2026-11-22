# Pathfinder Lab

Documentacion de arquitectura, autoria de niveles y validacion del minijuego `pathfinder_lab`.

## 1. Principios

- El mapa no se genera por codigo. Se autora en el editor y se referencia con `PackedScene`.
- El sistema de archivos virtual se define en recursos `.tres`.
- Las rutas VFS se vinculan a nodos de la escena mediante `PathfinderMapBinding`.
- Las puertas reaccionan a eventos del parser de comandos.
- Las habitaciones reaccionan al directorio actual del VFS.
- El terminal es un componente reutilizable, no logica incrustada en `PathfinderMain`.

## 2. Archivos principales

### Núcleo

- `scripts/minigames/pathfinder_lab/pathfinder_main.gd`
  Orquesta mapa, jugador, terminal, VFS, parser, puertas, habitaciones y puntuacion.
- `scripts/minigames/pathfinder_lab/pathfinder_command_parser.gd`
  Interpreta comandos y emite eventos.
- `scripts/minigames/pathfinder_lab/pathfinder_vfs.gd`
  Construye y consulta el sistema de archivos virtual desde `PathfinderLevelData`.

### Componentes

- `scripts/minigames/pathfinder_lab/components/pathfinder_player.gd`
- `scripts/minigames/pathfinder_lab/components/pathfinder_terminal_console.gd`
- `scripts/minigames/pathfinder_lab/components/directory_room_3d.gd`
- `scripts/minigames/pathfinder_lab/components/interactive_door_3d.gd`

### Recursos de datos

- `scripts/data/PathfinderLevelData.gd`
- `scripts/data/PathfinderVFSNodeData.gd`
- `scripts/data/PathfinderMapBinding.gd`
- `scripts/data/PathfinderDoorRule.gd`
- `scripts/data/PathfinderVFSReveal.gd`

### Escenas

- `scenes/minigames/pathfinder_lab/PathfinderMain.tscn`
- `scenes/minigames/pathfinder_lab/PathfinderPlayer.tscn`
- `scenes/minigames/pathfinder_lab/PathfinderTerminalConsole.tscn`
- `scenes/minigames/pathfinder_lab/components/DirectoryRoom3D.tscn`
- `scenes/minigames/pathfinder_lab/components/InteractiveDoor3D.tscn`
- `scenes/minigames/pathfinder_lab/maps/PathfinderLabShell.tscn`
- `scenes/minigames/pathfinder_lab/maps/Level1Map.tscn`
- `scenes/minigames/pathfinder_lab/maps/Level2Map.tscn`
- `scenes/minigames/pathfinder_lab/maps/Level3Map.tscn`

### Niveles

- `scripts/data/pathfinder_levels/pathfinder_lab_nivel_1_basico.tres`
- `scripts/data/pathfinder_levels/pathfinder_lab_nivel_2_restricciones.tres`
- `scripts/data/pathfinder_levels/pathfinder_lab_nivel_3_enlace.tres`

## 3. Flujo de ejecucion

1. `minigame_frame_updated.gd` instancia `PathfinderMain.tscn`.
2. `PathfinderMain` crea `PathfinderVFS` y `PathfinderCommandParser`.
3. `inicializar_minijuego(data)` carga `data.mapa_escena` dentro de `MapRoot`.
4. El VFS se construye con `data.vfs_nodos`.
5. `data.mapa_bindings` asocia rutas VFS con nodos de la escena.
6. Las puertas se conectan a las senales del parser.
7. El terminal envia comandos al parser.
8. El parser emite eventos; las puertas, habitaciones y revelaciones reaccionan.
9. Al leer `data.flag_ruta` se emite `minijuego_completado(puntos)`.

## 4. Crear un nivel nuevo paso a paso

### Paso 1: crear el mapa

1. Abre `scenes/minigames/pathfinder_lab/maps/PathfinderLabShell.tscn` como referencia.
2. Crea una escena nueva, por ejemplo `Level4Map.tscn`.
3. Instancia `PathfinderLabShell.tscn` como hijo.
4. Agrega un `Marker3D` llamado `Spawn`.
5. Agrega un nodo `Rooms`.
6. Dentro de `Rooms`, instancia `DirectoryRoom3D.tscn` una vez por zona.
7. Asigna a cada instancia su ruta visible en `ruta_vfs`.
8. Agrega un nodo `Doors`.
9. Dentro de `Doors`, instancia `InteractiveDoor3D.tscn` y configura sus reglas.

No agregues scripts que construyan geometria en tiempo de ejecucion.

### Paso 2: crear las entradas del VFS

Crea un recurso `PathfinderVFSNodeData` por cada directorio, archivo o enlace.

Campos:

| Campo | Uso |
| --- | --- |
| `tipo` | `directorio`, `archivo` o `enlace` |
| `ruta` | Ruta absoluta dentro del VFS |
| `contenido` | Texto del archivo, solo para `archivo` |
| `enlace` | Destino relativo o absoluto, solo para `enlace` |
| `oculto` | No aparece en `ls` sin `-a` |
| `bloqueado` | Bloquea lectura/entrada |
| `permiso` | Permisos numericos. `4` concede lectura |

Los directorios padre se crean automaticamente si no existen.

### Paso 3: vincular rutas con nodos

Crea un `PathfinderMapBinding` por cada ruta que deba iluminar una habitacion o apuntar a un nodo.

| Campo | Uso |
| --- | --- |
| `tipo` | `habitacion`, `puerta` u `objeto` |
| `ruta_vfs` | Ruta logica |
| `nodo_escena` | `NodePath` relativo a la escena del mapa |

Ejemplo:

- `ruta_vfs = "/home/agent"`
- `nodo_escena = NodePath("Rooms/Home")`

### Paso 4: crear revelaciones opcionales

Un `PathfinderVFSReveal` permite que un evento revele una ruta o un nodo del mapa.

| Campo | Uso |
| --- | --- |
| `tipo_disparo` | `leer_archivo`, `ejecutar_comando`, `ruta_actual` o `permiso` |
| `valor_disparo` | Ruta, comando o ruta actual que dispara |
| `ruta_objetivo` | Ruta VFS que se vuelve visible |
| `nodo_escena` | Nodo opcional del mapa que se vuelve visible |

### Paso 5: crear el recurso de nivel

Crea un `.tres` basado en `PathfinderLevelData`.

Campos importantes:

| Campo | Uso |
| --- | --- |
| `id_nivel` | Identificador unico |
| `titulo_ui` | Texto del boton de nivel |
| `nombre_fase` | Nombre mostrado en el HUD |
| `inicio_ruta` | Directorio inicial del VFS |
| `objetivo_ruta` | Ruta objetivo mostrada al jugador |
| `flag_ruta` | Archivo que completa el nivel |
| `mapa_escena` | Escena del mapa |
| `nodo_inicio` | `NodePath` del spawn dentro del mapa |
| `vfs_nodos` | Array de `PathfinderVFSNodeData` |
| `mapa_bindings` | Array de `PathfinderMapBinding` |
| `revelaciones` | Array de `PathfinderVFSReveal` |

### Paso 6: registrar el nivel

Agrega la ruta del `.tres` en `scripts/ui/minigames/minigame_frame/minigame_frame_updated.gd`, dentro de:

```gdscript
"pathfinder_lab": [
    "res://scripts/data/pathfinder_levels/pathfinder_lab_nivel_1_basico.tres",
    "res://scripts/data/pathfinder_levels/pathfinder_lab_nivel_2_restricciones.tres",
    "res://scripts/data/pathfinder_levels/pathfinder_lab_nivel_3_enlace.tres",
    "res://scripts/data/pathfinder_levels/pathfinder_lab_nivel_4_nuevo.tres"
]
```

## 5. Configurar puertas

Cada `InteractiveDoor3D` tiene:

| Campo | Uso |
| --- | --- |
| `id_puerta` | Nombre para depuracion |
| `rutas_bloqueadas` | Rutas VFS que bloquea mientras esta cerrada |
| `reglas` | Reglas que la abren |
| `nodo_puerta` | `MeshInstance3D` de la puerta |
| `nodo_colision` | `CollisionShape3D` de la puerta |
| `color_abierta` | Color/emision al abrir |
| `color_cerrada` | Color/emision al cerrar |
| `altura_apertura` | Altura a la que sube la puerta al abrir |

Tipos de regla:

| Tipo | Se abre cuando |
| --- | --- |
| `leer_archivo` | Se lee la ruta indicada en `valor` |
| `ejecutar_comando` | Se ejecuta el comando indicado en `valor` |
| `ruta_actual` | El jugador entra en la ruta indicada en `valor` |
| `permiso` | Se concede lectura a la ruta indicada en `valor` |

Ejemplo de nivel 1:

- `rutas_bloqueadas = ["/var/escape"]`
- `reglas[0].tipo = "leer_archivo"`
- `reglas[0].valor = "/home/agent/nota.txt"`

La puerta se abre al leer la nota, cambia a verde, desactiva su colision y sube.

## 6. Comandos disponibles

- `help`
- `pwd`
- `ls`
- `ls -a`
- `ls -a <ruta>`
- `cd <ruta>`
- `cat <archivo>`
- `chmod +r <ruta>`
- `chmod -r <ruta>`
- `clear`

`cd` valida primero el VFS y despues las puertas. Una puerta cerrada puede bloquear una ruta aunque el VFS la conozca.

## 7. Permisos

- `permiso = 4` permite lectura.
- `permiso = 0` deniega lectura.
- `bloqueado = true` deniega lectura sin importar el valor numerico.
- `chmod +r` activa lectura y quita `bloqueado`.
- `chmod -r` retira lectura.

Los directorios con permiso `0` no permiten `cd` ni `ls` hasta conceder lectura.

## 8. Habitaciones reactivas

`DirectoryRoom3D` cambia el color de su luz, la emision de su piso y su etiqueta cuando la ruta VFS coincide con `vfs.actual`.

Campos:

| Campo | Uso |
| --- | --- |
| `ruta_vfs` | Ruta que activa la habitacion |
| `nodo_piso` | `MeshInstance3D` del piso |
| `nodo_luz` | `OmniLight3D` |
| `nodo_etiqueta` | `Label3D` |
| `color_activo` | Color cuando la ruta esta activa |
| `color_inactivo` | Color cuando no lo esta |
| `nodos_revelables` | Nodos que se ocultan hasta llamar `revelar()` |

## 9. Terminal

`PathfinderTerminalConsole` contiene:

- Objetivo del nivel.
- Pista de controles.
- Salida del terminal.
- Prompt dinamico.
- Entrada de comandos.

El terminal emite `comando_ingresado`. `PathfinderMain` lo envia al parser.

Controles:

- `WASD` o flechas: mover.
- Mouse: mirar.
- `TAB`: abrir o cerrar terminal.
- `ESC`: cerrar terminal o liberar/capturar mouse.

## 10. Validacion

### Carga headless

```bash
"/home/albrt/Documents/Coding Programs/Godot_v4.7.1-stable_linux.x86_64" \
  --headless \
  --path /home/albrt/Godot/soc-minigames \
  res://scenes/minigames/pathfinder_lab/PathfinderMain.tscn \
  --quit
```

### Flujos esperados

Nivel 1:

1. `cat /home/agent/nota.txt`
2. La puerta de `/var/escape` se abre.
3. `cd /var/escape`
4. `cat flag.txt`
5. El nivel termina con 100 puntos.

Nivel 2:

1. `ls -a`
2. `chmod +r /var/secret/.debug`
3. La puerta se abre y `.debug` se revela.
4. `cd /var/secret`
5. `cd .debug`
6. `cat flag.txt`
7. El nivel termina con 100 puntos.

Nivel 3:

1. `cat nota.txt`
2. La puerta se abre y `.portal` se revela.
3. `cd .portal`
4. `cat flag.txt`
5. El nivel termina con 100 puntos.

## 11. Solucion de problemas

### El mapa no aparece

- Verifica que `mapa_escena` apunte a una `PackedScene` valida.
- Verifica que la escena tenga un nodo raiz `Node3D`.

### El jugador aparece en el lugar equivocado

- Verifica `nodo_inicio` en el nivel.
- Verifica que el mapa tenga un `Marker3D` con ese nombre.

### Una habitacion no se ilumina

- Verifica que exista un `PathfinderMapBinding` con la ruta correcta.
- Verifica que `nodo_escena` apunte al `DirectoryRoom3D`.

### Una puerta no se abre

- Verifica el tipo y valor de la regla.
- Verifica que el evento emitido coincida con la regla.
- Para `permiso`, el comando debe ser `chmod +r <ruta>`.

### Una ruta no se revela

- Verifica `tipo_disparo` y `valor_disparo`.
- Verifica que `ruta_objetivo` exista en `vfs_nodos`.
- Si usas `nodo_escena`, verifica que sea relativo a la escena del mapa.

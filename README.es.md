# 🧹 AAClean

> **Limpiador de Google Services Framework (GSF) para Android 14, 15 y 16 con root**

[![CI](https://github.com/nerdcuba/AAClean/actions/workflows/ci.yml/badge.svg)](https://github.com/nerdcuba/AAClean/actions/workflows/ci.yml)
[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)

AAClean resetea los identificadores de Google de un Android desde tu PC por ADB:
- un **GSF ID** nuevo;
- los datos de Google Play Services y de la Play Store limpios;
- opcionalmente, un **Android ID (SSAID)** nuevo por app.

Sirve para arreglar notificaciones push que no llegan o errores de sincronización de Google sin hacer un reset de fábrica.

Antes de limpiar hace una copia de seguridad, y con `--restore` puedes deshacerlo.

🇬🇧 [Read in English](README.md)

---

## ✨ Funciones

- 🔧 Limpia **Google Services Framework** → GSF ID nuevo
- 📱 Limpia **Google Play Services** (esto también resetea el Advertising ID)
- 🏪 Limpia la **Google Play Store**
- 🆔 Opcional: **Android ID (SSAID)** nuevo para una app o para todas, sin módulo Magisk (`--ssaid`)
- 💾 **Copia de seguridad automática** antes de limpiar y `--restore` para deshacer
- 🩺 `--doctor`: solo muestra un diagnóstico, no cambia nada
- 🧪 `--dry-run`: muestra lo que haría
- 🔢 Muestra el GSF ID **antes y después**
- 📟 Con varios dispositivos conectados: lo eliges de una lista o con `--serial`
- 🔓 `--no-root`: limpieza parcial en dispositivos sin root
- ✅ Cada paso muestra lo que pasó de verdad (`✓` / `✗` / `⏭`) y el código de salida indica el resultado

## 📋 Requisitos

| | |
|---|---|
| PC | Linux, macOS, o Windows con WSL / Git Bash |
| ADB | `apt install adb` · `pacman -S android-tools` · `dnf install android-tools` · `brew install android-platform-tools` |
| sqlite3 *(opcional)* | Para ver el GSF ID: `apt install sqlite3` (macOS ya lo trae) |
| Dispositivo | Android 14–16 con la **depuración USB** activada |
| Root | **Magisk, KernelSU o APatch**, con root concedido a *Shell* (o `--no-root` para una limpieza parcial) |

## 🚀 Uso

```bash
chmod +x aclean.sh
./aclean.sh                 # limpieza completa interactiva (pide escribir YES)
```

Ejemplos:

```bash
./aclean.sh --doctor                      # diagnóstico, no cambia nada
./aclean.sh --dry-run                     # ver qué haría
./aclean.sh -p notifications -y -w        # arreglar notificaciones, sin preguntas, esperar al arranque
./aclean.sh --only vending                # solo la Play Store
./aclean.sh --ssaid com.ejemplo.app       # Android ID nuevo para una app
./aclean.sh --ssaid all                   # Android ID nuevo para todas las apps
./aclean.sh --backup-only                 # solo hacer una copia de seguridad
./aclean.sh --restore ./aaclean-backups/ABC123_20261204-101500
```

### Opciones

| Opción | Qué hace |
|---|---|
| `--doctor` | Muestra la info del dispositivo, las versiones, el GSF ID y el estado del archivo SSAID. No cambia nada |
| `--backup-only` | Guarda el GSF ID y los SSAID, y termina |
| `--restore DIR` | Restaura una copia de AAClean y reinicia |
| `-p, --profile NOMBRE` | `full` (por defecto: gsf, gms, vending) · `notifications` (gsf, gms) · `store` (vending) |
| `--only LISTA` / `--skip LISTA` | Pasos separados por comas: `gsf`, `gms`, `vending` |
| `--ssaid PKG\|all` | Android ID nuevo para una app o para todas (necesita root) |
| `-s, --serial SERIAL` | Dispositivo a usar (también lee `$ANDROID_SERIAL`) |
| `--no-root` | Sin root: solo hace `pm clear`; sin copia, sin SSAID y sin leer el GSF ID |
| `-b, --backup DIR` | Dónde guardar la copia (por defecto `./aaclean-backups/<serial>_<fecha>`) |
| `--no-backup` | Sin copia de seguridad (entonces no se puede deshacer) |
| `-n, --dry-run` | Muestra lo que haría, sin cambiar nada |
| `-y, --yes` | No pide confirmación (obligatorio si no se ejecuta en una terminal) |
| `--no-reboot` | No reinicia al final |
| `-w, --wait` | Espera a que el teléfono arranque y muestra el GSF ID nuevo |
| `-v, --verbose` | Muestra cada comando adb |
| `--log ARCHIVO` | Guarda también la salida en ARCHIVO |
| `--no-color` | Sin colores ni emojis (también con `NO_COLOR=1`) |

**Códigos de salida:**
- `0`: todo bien
- `1`: error (sin dispositivo, sin root…)
- `2`: uso incorrecto
- `3`: falló uno o más pasos

## 🔍 Qué hace exactamente

| Paso | Comando en el dispositivo | Efecto |
|---|---|---|
| `gsf` | `pm clear com.google.android.gsf` | **GSF ID** nuevo tras el siguiente check-in de Google |
| `gms` | `pm clear com.google.android.gms` | Borra los datos de Play Services y resetea el **Advertising ID** |
| `vending` | `pm clear com.android.vending` | Borra los datos y los ajustes de la Play Store |
| `--ssaid PKG` | edita `/data/system/users/0/settings_ssaid.xml` | Android ID aleatorio nuevo para esa app |
| `--ssaid all` | borra la clave SSAID y todas las entradas | Android genera una clave nueva e IDs nuevos para todas las apps |

Desde Android 12, `settings_ssaid.xml` se guarda en XML binario (ABX). AAClean hace esto:
1. Lo convierte a XML normal con `abx2xml`, la herramienta del propio teléfono.
2. Lo edita y comprueba que el resultado es válido.
3. Lo vuelve a convertir con `xml2abx` y lo guarda con el dueño, los permisos y la etiqueta SELinux correctos.

> **Por qué ya no hay un paso "Bluetooth address":** las versiones anteriores ejecutaban `settings delete secure android_id / advertising_id / bluetooth_address`. Desde Android 8 esos comandos no sirven:
> - el Android ID es por app (SSAID);
> - el Advertising ID está dentro de Play Services;
> - la MAC de Bluetooth sale del hardware.
>
> Se sustituyeron por pasos que sí funcionan.

### Copia de seguridad y restauración

Antes de limpiar, AAClean guarda en `./aaclean-backups/<serial>_<fecha>/`:

- `gsf-databases.tar`: la base de datos de GSF (tu GSF ID)
- `settings_ssaid.xml`: el Android ID de cada app
- `aaclean-backup.txt`: el dispositivo, la versión de Android, la fecha y el GSF ID

`--restore DIR` vuelve a poner los dos archivos y reinicia. **El resto de datos de Play Services y de la Play Store no se puede restaurar.**

## ⚠️ Antes de usarlo

- Tu cuenta de Google sigue en el teléfono, pero **puede que tengas que volver a iniciar sesión**.
- Puede que se reseteen las tarjetas de **Google Wallet**, **Encontrar mi dispositivo** y los ajustes de la Play Store.
- Las apps que usan el Android ID (bancos, algunas de mensajería) pueden pedirte que inicies sesión otra vez. Con `--ssaid`, lo harán seguro. Antes, haz copia de los chats que no estén en la nube (WhatsApp, Signal, chats secretos de Telegram…).
- **GSF ID nuevo en ROMs custom:** Play Protect puede mostrar *"dispositivo no certificado"*. Registra el ID nuevo (lo muestra `--doctor`) en <https://www.google.com/android/uncertified>.
- El teléfono se reinicia al final (salvo con `--no-reboot`).

## 🔧 Problemas comunes

| Mensaje | Solución |
|---|---|
| `adb not found` | Instala ADB (mira los Requisitos) |
| `No Android device found` | Revisa el cable, que la depuración USB esté activada y que aceptaste el aviso en el teléfono. Comprueba con `adb devices` |
| `not authorized` | Desbloquea el teléfono y acepta *Permitir depuración USB* |
| `Several devices are connected` | Usa `--serial SERIAL` (lo ves con `adb devices`) |
| `Root access not available` | En Magisk/KernelSU concede root a **Shell** y acepta el aviso, o usa `--no-root` |
| `✗ ... protected package` | La app es administradora del dispositivo (p. ej. Encontrar mi dispositivo). Desactívala en *Ajustes › Seguridad › Apps de administración* |
| GSF ID "not generated yet" | El check-in de Google tarda unos minutos y necesita internet. Ejecuta `--doctor` más tarde |
| `install sqlite3` | Solo hace falta para mostrar el GSF ID |

Para reportar un fallo, abre un issue y adjunta la salida de `./aclean.sh --doctor`.

## 🧑‍💻 Desarrollo

```bash
bats tests/              # tests (https://github.com/bats-core/bats-core)
shellcheck aclean.sh     # lint
```

`tests/fake-adb` simula un dispositivo. Su comportamiento se controla con variables de entorno: sin root, paquetes que faltan, `pm clear` que falla, etc. La lista está al principio del archivo.

## 🤝 Créditos

- **Autor:** [@nerdcuba](https://github.com/nerdcuba)
- La idea del cambio de SSAID por app viene de [DeviceIDChanger de sidex15](https://github.com/sidex15/deviceidchanger)

## 📜 Licencia

[MIT](LICENSE). Úsalo bajo tu responsabilidad: modifica datos del sistema en dispositivos con root.

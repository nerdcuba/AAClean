# 🧹 AAClean

> **Limpiador de Google Services Framework (GSF) para Android 14, 15 y 16 con root**

[![CI](https://github.com/nerdcuba/AAClean/actions/workflows/ci.yml/badge.svg)](https://github.com/nerdcuba/AAClean/actions/workflows/ci.yml)
[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)

AAClean resetea los identificadores de Google de un Android desde tu PC por ADB. Obtienes un **GSF ID** nuevo, los datos de Play Services y de la Play Store limpios y, si quieres, un **Android ID (SSAID)** nuevo por app. Sirve para arreglar notificaciones que no llegan o errores de sincronización de Google sin hacer un reset de fábrica. Antes de limpiar hace una copia de seguridad, así que se puede deshacer.

🇬🇧 [Read in English](README.md)

## 📋 Requisitos

- Linux, macOS, o Windows con WSL
- **ADB**: `apt install adb` · `pacman -S android-tools` · `brew install android-platform-tools`
- Android 14–16 con la **depuración USB** activada
- **Root** (Magisk, KernelSU o APatch), con root concedido a *Shell*. Sin root, `--no-root` hace una limpieza parcial.
- *Opcional:* `sqlite3` en el PC, para ver el GSF ID

## 🚀 Uso

```bash
chmod +x aclean.sh
./aclean.sh                  # limpieza completa, pide confirmación
./aclean.sh --doctor         # solo diagnóstico, no cambia nada
./aclean.sh --dry-run        # ver qué haría
./aclean.sh --ssaid com.ejemplo.app   # además, Android ID nuevo para una app
./aclean.sh --restore ./aaclean-backups/<carpeta>   # deshacer
```

| Opción | Qué hace |
|---|---|
| `-p, --profile` | `full` (por defecto) · `notifications` (GSF + Play Services) · `store` (Play Store) |
| `--only` / `--skip` | Elegir pasos: `gsf`, `gms`, `vending` |
| `--ssaid PKG\|all` | Android ID nuevo para una app o para todas |
| `--backup-only` / `--restore DIR` | Solo hacer una copia / restaurar una |
| `-s, --serial` | Qué dispositivo usar si hay varios conectados |
| `-y, --yes` · `--no-reboot` · `-w, --wait` | Sin preguntar · no reiniciar · esperar al arranque y mostrar el GSF ID nuevo |
| `--no-root` · `--no-backup` | Limpieza parcial sin root · sin copia de seguridad |
| `-v, --verbose` · `--log ARCHIVO` · `--no-color` | Opciones de salida |

Con `./aclean.sh --help` ves todas las opciones.

## 📱 Módulo (Magisk, KernelSU, APatch)

Usa AAClean en el propio teléfono, sin PC. Descarga `AAClean-vX.zip` de [Releases](https://github.com/nerdcuba/AAClean/releases) e instálalo desde tu gestor de root.

- **Botón Action**: el primer toque muestra la info del dispositivo; vuelve a tocar antes de 60 segundos para limpiar.
- **WebUI**: abre el módulo en KernelSU o APatch para limpiar, dar un Android ID nuevo a una app, hacer copias, restaurar y reiniciar. En Magisk usa [KsuWebUI](https://github.com/5ec1cff/KsuWebUIStandalone) o [MMRL](https://github.com/MMRLApp/MMRL).
- **Terminal** (Termux, adb shell): `su -c aaclean help`
- Los ajustes están en `/data/adb/aaclean/config` y las copias en `/data/adb/aaclean/backups/`. Estas copias tienen el mismo formato que las del script de PC.
- Las actualizaciones aparecen solas en el gestor de root.

## 🔍 Qué hace

| Paso | En el dispositivo | Resultado |
|---|---|---|
| `gsf` | `pm clear com.google.android.gsf` | GSF ID nuevo |
| `gms` | `pm clear com.google.android.gms` | Play Services limpio y Advertising ID nuevo |
| `vending` | `pm clear com.android.vending` | Play Store limpia |
| `--ssaid` | edita `settings_ssaid.xml` | Android ID nuevo para la(s) app(s) |

Antes de limpiar guarda en `./aaclean-backups/` la base de datos de GSF y el Android ID de cada app. `--restore` vuelve a ponerlos. El resto de datos de Google no se puede restaurar.

## ⚠️ Antes de usarlo

- Puede que tengas que **volver a iniciar sesión en Google**. Las tarjetas de Wallet, Encontrar mi dispositivo y los ajustes de la Play Store pueden resetearse.
- Las apps que usan el Android ID (bancos, mensajería) pueden pedirte iniciar sesión otra vez. Antes, haz copia de los chats que no estén en la nube.
- En ROMs custom, con un GSF ID nuevo Play Protect puede mostrar *"dispositivo no certificado"*. Registra el ID nuevo en <https://www.google.com/android/uncertified>.

## 🔧 Problemas comunes

| Problema | Solución |
|---|---|
| `No Android device found` / `not authorized` | Activa la depuración USB y acepta el aviso en el teléfono |
| `Several devices are connected` | Usa `--serial` (lo ves con `adb devices`) |
| `Root access not available` | Concede root a **Shell** en Magisk/KernelSU, o usa `--no-root` |
| `protected package` | Desactiva Encontrar mi dispositivo en *Ajustes › Seguridad › Apps de administración* |
| GSF ID "not generated yet" | El check-in de Google necesita internet y unos minutos. Ejecuta `--doctor` más tarde |

Para reportar un fallo, abre un [issue](https://github.com/nerdcuba/AAClean/issues) y adjunta la salida de `./aclean.sh --doctor`.

## 📜 Licencia

[MIT](LICENSE) · Hecho por [@nerdcuba](https://github.com/nerdcuba). Úsalo bajo tu responsabilidad: modifica datos del sistema en dispositivos con root.

# AAClean — Plan de mejoras

_Análisis: 2026-12-04 · Versión actual: 2.0.0_

## Estado

| Fase | Estado |
|---|---|
| 1. Correcto y honesto | ✅ Hecho |
| 2. CLI usable | ✅ Hecho |
| 3. Funcionalidad nueva (menos el módulo Magisk) | ✅ Hecho |
| 4. Proyecto y distribución | ✅ Hecho: la release v2.0.0 está publicada como pre-release hasta probarla en un teléfono |
| 5. Módulo Magisk | ⏳ Pendiente, se dejó para el final |

**Decisión tomada:** todo sigue en un solo archivo (`aclean.sh`), para que sea fácil de descargar.

## Fase 1 — Correcto y honesto ✅

- [x] Cada paso comprueba su resultado real (✓ / ✗ / ⏭). Resumen al final y código de salida 3 si algo falla.
- [x] Comprobaciones previas: adb instalado → dispositivo (único, `--serial` o elegido de una lista) → root → versión de Android.
- [x] `su -c` con las comillas correctas (también funciona con KernelSU/APatch).
- [x] Los paquetes que no están instalados se omiten (`pm path`). Se quitó `gms.setup`.
- [x] Se quitaron los pasos que no hacían nada (`android_id`, `advertising_id`, `bluetooth_address`).
- [x] README corregido: lo que se pierde de verdad y el aviso de Play Protect "no certificado".
- [x] `LICENSE` (MIT) y `CHANGELOG.md`.

## Fase 2 — CLI usable ✅

- [x] `--help --version --yes --dry-run --serial --no-reboot --profile --only --skip --verbose --log --no-color`
- [x] GSF ID antes y después (`--wait`).
- [x] Copia de seguridad automática + `--backup DIR`, `--no-backup`, `--backup-only`, `--restore DIR`.
- [x] Espera al arranque (`--wait`, `sys.boot_completed`).
- [x] `--no-root`: limpieza parcial con `pm clear`.
- [x] Colores y emojis solo en una terminal; respeta `NO_COLOR`. Se quitaron las pausas decorativas.

## Fase 3 — Funcionalidad nueva ✅

- [x] `--ssaid PKG|all`: Android ID nuevo sin DeviceIDChanger (soporta ABX con `abx2xml`/`xml2abx`).
- [x] Perfiles: `full`, `notifications`, `store`.
- [x] `--doctor`: diagnóstico sin cambiar nada.
- [x] Compatible con bash 3.2 (macOS); instrucciones de adb por distro y para WSL.

## Fase 4 — Proyecto ✅

- [x] 50 tests con bats y un `adb` falso (`tests/`).
- [x] GitHub Actions: ShellCheck, tests en Linux y macOS, y tests con bash 3.2.
- [x] Plantillas de issue (el bug report pide la salida de `--doctor`).
- [x] README en inglés y en español.
- [x] Branding en el CLI: logo ASCII, lema, autor, enlace al repo e iconos.
- [x] Tag `v2.0.0` y release en GitHub (pre-release: pasarla a estable cuando se pruebe en un teléfono real).
- [ ] GIF/asciinema de demo (hay que grabarlo con un teléfono real).

## Pendiente de probar en un dispositivo real

Los tests usan un `adb` falso, así que esto falta comprobarlo en un teléfono:

1. `--doctor` y `--dry-run` en Android 14, 15 y 16 (no cambian nada, así que se pueden probar primero).
2. Limpieza completa + `--wait`: comprobar que cambia el GSF ID.
3. `--backup-only`, y luego `--restore` de esa copia: comprobar que el GSF ID vuelve al valor anterior.
4. `--ssaid com.alguna.app` con una app que muestre su Android ID (p. ej. "Device ID").
5. Que funcione con KernelSU o APatch, además de con Magisk.

## Fase 5 — Módulo Magisk ⏳ (al final)

- [ ] Empaquetar AAClean como módulo Magisk/KernelSU con botón **Action**, para ejecutarlo en el propio teléfono, sin PC.
- [ ] Opción de hacer el cambio de SSAID en `post-fs-data`, antes de que arranque el sistema. Así no hay riesgo de que Android sobrescriba el archivo antes del reinicio.

# Q'UPA WASI

App Android de reciclaje universitario UNP con dos variantes: **conectada C06**,
con login Supabase Auth, historial, saldo y canjes del servidor; y **académica
offline**, con SQLite y EcoPuntos/canjes simulados. Los datos de simulación no
se acreditan como saldo remoto. El build predeterminado conserva la variante
académica. La activación conectada requiere configurar el proyecto y comprobar
el despliegue de las migraciones C05/C06; tener el código no demuestra esa activación.
Consulta [contrato QR/catálogo](docs/QR_Y_UBICACIONES.md) y
[plan C01](prps/C01-QR-MAPA-CONEXION.md).

## Validar y compilar con login

Después de aplicar y verificar el contrato del servidor descrito en la
[entrega C05](docs/entregas/C05.md), ejecutar desde la raíz con la URL y clave
publicable del proyecto autorizado (nunca una clave administrativa):

```powershell
powershell -File scripts/validar_mobile.ps1 -Connected -SupabaseUrl https://TU-PROYECTO.supabase.co -SupabasePublishableKey sb_publishable_REEMPLAZAR
```

El script detiene la compilación si falta configuración o falla cualquier
verificación. Incluye `SUPABASE_TRANSACTIONS=true`; pasar solo URL/clave no
activa el login. Sin `-Connected`, valida y compila SQLite. Para el estado de la
recuperación y las pruebas reales, ver [C06](docs/entregas/C06.md).

## Servidor y firma release de C06

`scripts/preparar_sql_mobile.ps1` genera
`artifacts/c06-despliegue/aplicar-mobile.sql`, una transacción con preflight.
Revisar y autorizar antes de aplicarla al proyecto alojado. Se conservan los
accesos que usa la web desplegada; su alta manual existente permanece bajo las
reglas originales del servidor. El móvil usa capturas por UUID. Esto no acredita
una verificación física del depósito en el flujo manual web.

`scripts/validar_servidor_local.ps1` prueba los contratos en PostgreSQL 18 local
con esquema sintético; no se conecta a Supabase ni sustituye su aceptación.

`scripts/preparar_firma_android.ps1` genera una identidad privada solo si no
existe configuración previa. Conservar una copia privada de
`apps/mobile/android/key.properties` y del keystore referenciado; ambos están
excluidos de Git. Release exige esa configuración. Desde `apps/mobile`, compilar
con `flutter build apk --release` y los mismos tres `--dart-define` del
modo conectado. La firma release es distinta de debug; no desinstalar una app
con datos para resolver una incompatibilidad de firma.

El validador admite `-Release` junto con `-Connected` para generar esa variante
después de los checks. En release se permite regenerar el registro de plugins;
`--no-pub` puede conservar `integration_test` del build debug anterior.

## Ejecutar desde un clon limpio

Instalar Flutter **3.47.8** (Dart **3.13.7**), Java 21 y Android SDK; configurar sus rutas según [entorno/APK](docs/ENTORNO_Y_APK.md). Desde la raíz:

```powershell
python scripts/validar_contexto.py
powershell -File scripts/validar_mobile.ps1
cd apps/mobile
flutter devices
flutter test integration_test -d emulator-5554 --no-pub
flutter build apk --debug
flutter install --debug -d emulator-5554
```

Sustituir `emulator-5554` por el ID disponible. El script ejecuta pub get, generación Drift, formato, análisis, tests y build. Manualmente: `flutter pub get --enforce-lockfile`, `dart run build_runner build`, `dart format --output=none --set-exit-if-changed lib test integration_test`, `flutter analyze`, `flutter test`. La compilación descarga dependencias; **el recorrido instalado funciona en modo avión**.

Las integraciones deben ejecutarse en un emulador dedicado **sin datos personales**: instalan su app de prueba y al terminar la desinstalan. Después instalar el APK normal y probar persistencia con forzar detención y reabrir, sin reinstalar ni borrar datos. [Casos M01–M15](docs/VALIDACION.md), [resultados F05](docs/entregas/F05.md).

## Versiones fijadas

| Componente | Versión |
| --- | --- |
| App / applicationId | 0.4.0+4 / `pe.edu.unp.qupawasi` |
| Flutter / Dart | 3.47.8 / 3.13.7 |
| Gradle / AGP / Kotlin | 9.3.1 / 9.1.0 / 2.4.0 |
| Android min / compile / target | 24 / 36 / 36 |
| Drift / sqlite3 | 2.35.3 / 3.8.0 |
| Shared Preferences / Provider / go_router | 2.5.6 / 6.1.5+1 / 18.1.1 |
| drift_dev / build_runner | 2.35.2 / 2.17.1 |

`apps/mobile/pubspec.lock` conserva todas las versiones y hashes. Java de CI: Temurin 21; el entorno local efectivo se registra en F05. APK debug: `apps/mobile/build/app/outputs/flutter-apk/app-debug.apk`; hash, certificado y prueba de instalación en F05. No se versionan binarios ni claves. C06 exige una firma privada para release; el estado de verificación de cada artefacto consta en su entrega.

## Arquitectura y datos

`apps/mobile/lib/app` compone dependencias y rutas por IDs; `presentation` contiene vistas y ViewModels (Provider/ChangeNotifier); `domain` contiene entidades, políticas y casos de uso Dart puros; `data` implementa repositorios. Las vistas no abren SQLite.

Drift abre `qupawasi.sqlite` v2 en soporte interno mediante isolate, migrando
v1 sin borrar datos. Nuevos registros provienen del QR: UUID, tacho, material,
cantidad, fecha/hora, coordenadas e ID único del depósito. No se editan los
datos del tacho. Reescaneo no duplica puntos; borrar conserva el recibo para
impedir reacreditación. Históricos manuales siguen editables con borrador.
Canjes idempotentes bloquean borrar/editar si compromete saldo. [Contratos](docs/CONTRATOS.md).

Shared Preferences guarda tema, alias, onboarding y confirmación pendiente de canje; el saldo y el historial permanecen en SQLite. El formulario guarda incrementalmente y al pausar; un cierre antes del debounce puede perder el último cambio aún no confirmado.

## Contribuciones verificables

| Fase | Autor de implementación | Evidencia |
| --- | --- | --- |
| F01 | Cristopher Carrasco (`CRISTOPHER`) | [PR #2](https://github.com/juan-chero-sandoval/QUPAWASI/pull/2), commit `291881e`, [informe](docs/entregas/F01.md) |
| F02 | Juan Chero | [PR #4](https://github.com/juan-chero-sandoval/QUPAWASI/pull/4), commit `5ac9450`, [informe](docs/entregas/F02.md) |
| F03 | Brianna Becerra | [PR #6](https://github.com/juan-chero-sandoval/QUPAWASI/pull/6), commit `1088394`, [informe](docs/entregas/F03.md) |
| F04 | Adriana Nizama | [PR #7](https://github.com/juan-chero-sandoval/QUPAWASI/pull/7), commit `79d4d4d`, [informe](docs/entregas/F04.md) |
| F05 | Carla Novillo | [PR #9](https://github.com/juan-chero-sandoval/QUPAWASI/pull/9), commits `c367b2e`/`1cb94a3`, [informe y QA](docs/entregas/F05.md) |

Los commits se conservan sin squash ni atribuciones artificiales. Los dos commits documentales de cierre F04 firmados por Carla no sustituyen su contribución técnica F05.

## Entrega académica

[Estado](docs/ESTADO.md), [rúbrica y trazabilidad](docs/TRAZABILIDAD.md), [guion de hasta cinco minutos](docs/VIDEO_Y_SUSTENTACION.md). El video real y su enlace siguen pendientes; un guion no acredita U2-11. No se ha publicado en Drive, YouTube ni tiendas.

Mapa esquemático local sin coordenadas verificadas; mascota con widgets y selección manual de punto, sin lector QR real. Impacto sin factores validados: “Estimación no configurada”. Ranking ficticio. La consigna genérica MYPE se adapta al reciclaje UNP trabajado en Lab01; el equipo debe explicarlo y confirmar aceptación docente. No se declara iOS, TalkBack ni teléfono físico probado.

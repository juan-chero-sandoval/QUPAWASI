# C06 · Recuperación de main y cierre funcional

Solicitud del owner: recuperar la implementación de `main`, conservar lo que
funcionaba y ejecutar pasos secuenciales con validación antes de avanzar.
La solicitud amplía el alcance histórico offline para incluir C05 y login real.

## Plan y puertas de aceptación

1. **Recuperación Git — APROBADA.** Respaldar los tres archivos locales de
   C04 con SHA-256, retirarlos del camino de actualización y avanzar `main`
   exclusivamente por fast-forward al `origin/main` ya descargado. Confirmar
   igualdad de HEAD y origin/main y ausencia de modificaciones versionadas.
   Resultado: `43bc224`; originales y manifiesto en
   `artifacts/recuperacion-main-20261203/`. No usar reset, clean ni force.
2. **Línea base recuperada — APROBADA.** Restaurar dependencias respetando
   `pubspec.lock`, generar Drift, verificar formato, análisis, suite completa y
   contexto documental. Resultado: 202 pruebas, análisis limpio y formato OK.
3. **Correcciones verificables — APROBADAS LOCALMENTE.** Reproducir con pruebas los
   defectos aún presentes: borrador administrativo descartado con error,
   tacho desactivado entre lectura y confirmación del QR y recuperación del
   arranque. Revisar además login/sesión/reintentos C05; añadir pruebas de
   comportamiento donde falten. Corregir de una unidad en una y repetir su
   prueba antes de continuar. Resultado: QR (7), admin (18), login/arranque/
   repositorio remoto (8) aprobados; regresión completa: 210 pruebas.
4. **Compilación y regresión — PARTE LOCAL APROBADA.** Repetir análisis y suite completos;
   compilar variante SQLite y variante conectada. Las configuraciones de
   prueba no acreditan conexión a un proyecto real. No sobrescribir el APK
   histórico sin conservarlo. Resultado: APK SQLite, firma debug verificada,
   210 pruebas y cuatro integraciones Android offline (16:41) aprobadas.
   La compilación conectada con destino real ya fue aprobada y se instaló
   conservando datos; la entrada de credenciales es manual y sigue pendiente.
5. **Servidor y aceptación real — LECTURAS INICIADAS, CIERRE BLOQUEADO.** El informe C05 de main deja
   pendiente la migración alojada. Antes de operar en Supabase, obtener del
   owner destino, operación y cuenta/sesión autorizados. Revisar consumidores
   web, aplicar migración solo en el destino autorizado y verificar aislamiento,
   login, QR, saldo, canje, cancelación y persistencia con datos de prueba.
   Si falta esa autorización/configuración, registrar el bloqueo y no certificar
   esta puerta ni avanzar a despliegues o publicaciones.
   Con la clave publicable del owner, Auth y catálogo responden HTTP 200;
   se confirmó que faltan `activity.capture_id` y `redemptions.operation_id`.
   No se ejecutaron migraciones ni operaciones de negocio sobre la cuenta real.

## Ampliación de cierre solicitada por el owner

El pedido «resuelve lo que falta» añade estas unidades, con validación antes
de avanzar y sin publicar ni operar sesiones remotas no autorizadas:

1. **Transporte Google:** el SDK crea PKCE; la app resuelve el primer salto
   HTTPS sin seguir redirecciones y abre solo el destino Google HTTPS válido.
   Timeout/error muestran reintento. Sesión y verificador usan almacenamiento
   seguro. Validar rechazo de destinos ajenos y transporte Android real.
2. **Administración conectada:** rol de `profiles`, repositorio remoto,
   formularios por ID, catálogo con desactivados y permisos de servidor. Alta
   con ID estable para reintentos; revisión optimista para no pisar cambios;
   eliminación conserva entidades usadas mediante desactivación. Validar
   dominio, cliente, widgets accesibles y SQL con cuentas sintéticas.
3. **SQL compatible:** conservar `register_recycling` y la política de
   capturas pendientes que consume la web desplegada; proteger rol/saldos de
   escrituras directas del cliente. Generar paquete atómico con preflight y
   probarlo en PostgreSQL local. El helper de acreditación del fixture es
   mínimo; esta prueba no sustituye el export y aceptación alojados.
4. **Firma y artefactos:** generar identidad local privada sin sobrescribir
   claves existentes, excluir secretos de Git, impedir release firmado con
   debug y comprobar la firma del APK release. Validación móvil completa.
5. **Aplicación alojada:** presentar el SQL validado y solicitar autorización
   específica para destino, operación y sesión administrativa. Solo después
   ejecutar y comprobar login y operaciones con datos autorizados. La clave
   publicable no permite aplicar migraciones.

Las unidades permanecen sin commit ni push. Rollback local: cada unidad elimina
sus archivos nuevos y revierte solo sus adaptaciones; el rollback del código
de firma no borra la identidad privada generada. El paquete SQL incluye DDL
transaccional y aborta ante estado parcial; no se propone borrar saldos o
historial para revertir una migración aplicada.

## Evidencia y límites

- CodeGraph no está disponible como MCP ni CLI; lectura directa tras comprobarlo.
- `git reset --hard` eliminó modificaciones versionadas anteriores. Los archivos
  restantes se preservan; un informe o APK no permite reconstruir todas las
  fuentes perdidas. No restaurar un test de C04 incompatible sobre la versión
  recuperada sin revisar los consumidores.
- `python scripts/validar_contexto.py`: usar Python instalado, no el alias de
  WindowsApps. Primera ejecución tras sincronizar: 43 Markdown, 185 enlaces, OK.
- No hacer commit/push, cambiar identidades ni desplegar automáticamente.
- Cada corrección mantiene su prueba y documentación en la misma unidad.
  El rollback revierte únicamente esa unidad; la recuperación Git no se revierte.

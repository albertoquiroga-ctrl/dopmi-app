# Avisos push de chat

Seguimiento en la [ficha #15](https://github.com/albertoquiroga-ctrl/dopmi-operaciones/issues/15). En Notificaciones, «Avisos de chat en este teléfono» activa el registro de esa cuenta e instalación tras conceder el permiso del sistema. La bandeja y el hilo siguen funcionando sin ese permiso. Al tocar un aviso, Dopmi busca su identificador con la sesión activa y comprueba el acceso al hilo antes de abrirlo.

## Activación en QA

1. Confirmar el proyecto Firebase de TEST que coincide con la configuración nativa de ambos paquetes. Revisar que FCM HTTP v1 esté habilitado. Configurar una identidad de envío con el permiso `cloudmessaging.messages.create` y guardar sus credenciales en los secretos del runtime con el nombre `DOPMI_CHAT_PUSH_FCM_CREDENTIALS`. Comprobar en Firebase la configuración de APNs para el identificador iOS y en Apple la capacidad Push Notifications del App ID. La firma del IPA debe incluir `aps-environment` y su perfil debe autorizar ese valor. Verificar también el permiso y canal `dopmi_chat` del APK.
2. Conciliar historial y catálogo de Supabase. Aplicar únicamente las migraciones de esta entrega, en el orden de sus archivos con el modo predeterminado `off`. Desplegar `chat-push-worker` con sus variables de entorno, `DOPMI_CHAT_PUSH_WORKER_ENABLED=true` y un secreto dedicado en `DOPMI_CHAT_PUSH_WORKER_SECRET`. Guardar ese mismo valor en Vault como `dopmi_chat_push_worker_secret` y la URL HTTPS del proyecto como `dopmi_chat_push_project_url`. Nunca incluir valores secretos en el cron ni en el repositorio.
3. Configurar el cron después de comprobar que ambas entradas de Vault existen. Mantener sólo un job con este nombre.

```sql
select cron.schedule('dopmi-chat-push', '15 seconds', $job$
  select net.http_post(
    url := endpoint.decrypted_secret || '/functions/v1/chat-push-worker',
    headers := jsonb_build_object('x-dopmi-push-secret', secret.decrypted_secret),
    timeout_milliseconds := 50000
  )
  from vault.decrypted_secrets endpoint, vault.decrypted_secrets secret
  where endpoint.name = 'dopmi_chat_push_project_url'
    and secret.name = 'dopmi_chat_push_worker_secret';
$job$);
```

4. Cambiar la fila de configuración privada a `mode = 'qa'` y asignar a `qa_users` los UUID de las dos cuentas sintéticas autorizadas. En ambas instalaciones, abrir Dopmi, entrar en Notificaciones y activar los avisos. Las sesiones deben estar verificadas.
5. Para cada plataforma, enviar adoptante → rescatista y rescatista → adoptante. En cada sentido repetir con la app fuera de ejecución normal y con la pantalla bloqueada. Registrar versión, build, SHA, instante y que el aviso genérico llegó. Tocar cada aviso y comprobar el hilo y la lectura. Repetir con permiso denegado, cuenta cerrada y cuenta cambiada. Comprobar ausencia de avisos de otra cuenta y de texto privado en pantalla bloqueada. Si se cierra sesión sin red, el servidor puede seguir teniendo una sesión válida hasta que se restablezca la comunicación. Un aviso genérico ya en tránsito también puede llegar después de salir. Ninguno puede abrir el hilo bajo otra cuenta. Al volver a abrir Dopmi con red, se retira el token anterior antes de registrar otra cuenta. Android distingue cerrar la app de usar «Forzar detención» en Ajustes y el sistema puede suspender la entrega tras esa acción hasta abrir Dopmi otra vez.
6. Comprobar respuesta del worker y estado `accepted` por instalación. Eso acredita que FCM aceptó el envío. La recepción requiere observación en el dispositivo con el build firmado aplicable.

Registrar resultados en la ficha #15 y avisar al integrador al terminar la prueba instalada. Para producción, usar sus propios Firebase, Supabase y secretos, aplicar inicialmente con `off` y repetir con cuentas sintéticas en `qa`. Activar `all` tras las comprobaciones de los candidatos y la autorización vigente del integrador. Verificar que las versiones estén disponibles en las tiendas de México y volver a comprobar la entrega entre cuentas sintéticas en esos mismos artefactos. Para pausar, cambiar el modo a `off` y desactivar el cron. Los avisos internos siguen operando.

- [FlutterFire y Cloud Messaging](https://firebase.google.com/docs/cloud-messaging/flutter/get-started)
- [Mensajes en segundo plano y apertura desde un aviso](https://firebase.google.com/docs/cloud-messaging/flutter/receive-messages)
- [Supabase Cron y Vault](https://supabase.com/docs/guides/functions/schedule-functions)

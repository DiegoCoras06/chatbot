# Menthia

Tutor socrático en español para practicar pensamiento crítico con seis casos de Ingeniería de Sistemas. Cada sesión arranca con una propuesta del estudiante y pasa por interpretación, análisis, evaluación, inferencia, explicación y revisión. Las pistas y repreguntas conservan la decisión en manos del estudiante.

La [especificación SDD](docs/SDD.md) aclara qué se tomó de la tesis y cómo se verifica el alcance. Esta versión es un prototipo de práctica. Las conversaciones de cuentas autenticadas se conservan en PostgreSQL.

La [especificación del rediseño](specs/007-interfaz-experiencia-usuario/requirements.md) describe el avatar, los temas y los controles de voz.

## Avatar y voz

Arrastra el avatar o mueve el puntero sobre él para cambiar su mirada. En el chat, **Escuchar al avatar** reproduce el último turno. **Conversar por voz** habilita la lectura automática de nuevas respuestas; usa el micrófono después de que termine la lectura o detenla con el control del avatar. El icono de audio de la barra superior cambia la lectura automática.

La mentora usa un GLB provisional de dos articulaciones y seis morph targets. El retrato identifica la bienvenida y sirve de respaldo visual. La boca se mueve con formas aproximadas según los eventos de Flutter TTS y el texto. El motor de voz del dispositivo determina la precisión temporal. Configura el volumen y el ahorro de batería desde el escenario. La preferencia de movimiento reducido del sistema permite conservar la voz con el movimiento ambiental en pausa.

La [SDD del avatar](specs/010-avatar-3d-interactivo/design.md) documenta el perfil del GLB y su sustitución. Ejecuta `python scripts/generate_avatar.py` para regenerar la malla con Python 3.

## Probar sin una clave

Requisitos: Flutter estable (desarrollado con 3.50.3), Node.js 22 o posterior para el servidor y, para Android, el SDK y un dispositivo o emulador configurados. Desde la raíz del proyecto:

```powershell
flutter pub get
flutter run -d web-server --web-hostname localhost --web-port 8090
```

Abre `http://localhost:8090`. En este modo las preguntas están preparadas y aparecen como **Demostración**. El dictado web depende del navegador y de su disponibilidad de reconocimiento de voz. En Android funciona mediante el servicio de reconocimiento del dispositivo. En ambos casos se puede escribir cuando el dictado no está disponible.

## Conectar OpenRouter

1. Usa `server/.env.example` como plantilla para `server/.env`. Pon tu clave de OpenRouter en ese archivo privado. La API usa `openrouter/free` por defecto y admite variantes explícitas `:free`.
2. Inicia el servidor local:

   ```powershell
   npm --prefix server ci
   npm --prefix server start
   ```

3. Inicia Flutter apuntando al servidor.

   - **Vista web local**. Configura `WEB_ORIGIN=http://localhost:8090` en `server/.env` y ejecuta:

     ```powershell
     flutter run -d web-server --web-hostname localhost --web-port 8090 --dart-define=AGORA_API_URL=http://127.0.0.1:8787
     ```

   - **Emulador Android**. Ejecuta:

     ```powershell
     flutter run -d emulator-5554 --dart-define=AGORA_API_URL=http://10.0.2.2:8787
     ```

   - **Android físico**. Para pruebas por USB puedes usar `adb reverse tcp:8787 tcp:8787` y `AGORA_API_URL=http://127.0.0.1:8787`. Para construir una versión distribuible, configura un servidor institucional con HTTPS y autenticación. El servidor de desarrollo escucha en loopback, sin acceso público ni gestión de participantes. El HTTP sin cifrar se permite solo en las compilaciones Android de desarrollo.

   Sustituye `emulator-5554` por el identificador que devuelve `flutter devices`. `GET /health` indica el modo del servidor, el modelo y la versión del prompt, sin exponer la clave.

El texto dictado aparece primero en el cuadro de edición y se envía solo al pulsar el botón de envío. El icono del altavoz lee la pregunta y su retroalimentación. El motor de voz del dispositivo puede procesar audio según su configuración. Con OpenRouter activo, el servidor envía el texto y el contexto reciente. Usa contenido sin información identificable.

## Registro con Neon Auth

Desde la raíz de la app, vincula el proyecto y aplica la configuración de Postgres y Neon Auth que generó el CLI:

```powershell
neon init -y --project-id bitter-term-17842171 --branch production --services postgres,auth
neon deploy
npm --prefix server ci
npm --prefix server run migrate
```

El servidor carga `NEON_AUTH_BASE_URL` y `DATABASE_URL` de los archivos de entorno de la raíz y carga OpenRouter de `server/.env`. Agrega `WEB_ORIGIN=http://localhost:8091` y `REQUIRE_AUTH=true` a `server/.env`. Autoriza ese origen en la configuración de Neon Auth si el proveedor lo solicita. Las credenciales se quedan en el servidor.

```powershell
npm --prefix server start
flutter run -d web-server --web-hostname localhost --web-port 8091 --dart-define=AGORA_API_URL=http://127.0.0.1:8787 --dart-define=AGORA_REQUIRE_AUTH=true
```

Selecciona **Crear cuenta** e ingresa nombre, correo y contraseña. Si Neon exige verificar el correo, abre el enlace de confirmación y después inicia sesión. La respuesta de `GET /v1/session` con autorización devuelve el identificador del usuario actual. Al recargar Flutter o reiniciar la API, vuelve a iniciar sesión para recuperar el historial.

## Verificar

```powershell
npm --prefix server test
flutter analyze
flutter test
flutter build web
```

La prueba del servicio usa respuestas simuladas. Para comprobar calidad pedagógica y voz con usuarios, aplica el plan de aceptación de la SDD.

- [API Chat Completions de OpenRouter](https://openrouter.ai/docs/api/api-reference/chat/create-a-chat-completion)
- [Enrutador gratuito de OpenRouter](https://openrouter.ai/openrouter/free)
- [Configuración para Android en Flutter](https://docs.flutter.dev/platform-integration/android/setup)

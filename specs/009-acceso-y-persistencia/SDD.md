# SDD 009 · Acceso y persistencia

## Requisitos

- El estudiante puede crear una cuenta con nombre, correo y contraseña, iniciar sesión y cerrarla. Si Neon Auth requiere confirmar el correo, se indica antes de volver al formulario de acceso. El demo sigue disponible con la configuración predeterminada.
- Un estudiante conectado puede continuar una conversación guardada y eliminarla desde el historial. Better Auth administra las credenciales en su esquema de Neon. El esquema de Sócrates conserva el identificador de usuario, el caso, la etapa y los turnos de la conversación.
- El servidor rechaza peticiones sin sesión válida y devuelve 404 al intentar consultar, modificar o eliminar la conversación de otra cuenta.
- Un reintento con el mismo identificador recupera el turno ya guardado. Un cliente atrasado recibe un conflicto en lugar de sobrescribir la sesión.
- El acceso por correo habilita cuentas. La asignación experimental y los códigos de investigación quedan en una fase del piloto.

## Diseño

Flutter → API Sócrates → Neon Auth (Managed Better Auth) para autenticar y Neon PostgreSQL para persistir. La API usa el SDK `@neon/auth/server` para registrar, iniciar y verificar sesiones. El servidor conserva las cookies del proveedor en memoria y emite un identificador opaco de sesión para Flutter. La app mantiene ese identificador en memoria y el usuario vuelve a iniciar sesión tras recargar o reiniciar el servidor. El servidor sigue siendo el intermediario de OpenRouter.

PostgreSQL usa el esquema `socrates`: perfiles seudónimos por identificador de Better Auth, conversaciones por propietario y pares de turnos por conversación. Cada guardado adquiere un bloqueo breve en PostgreSQL, comprueba su versión y registra la respuesta en la misma transacción. La llamada al modelo se realiza fuera de la transacción.

El inicio de sesión conserva la tipografía de la app, panel #111B32, fondo #080D1C, texto #F0F5FF, cian #74E3FF y violeta #B4A5FF. El formulario se apila en móvil y comparte escenario con el avatar en escritorio. La biblioteca firmada muestra historial y cierre de sesión.

## Verificación

1. Validar la identidad contra Neon Auth y el propietario en toda consulta.
2. Probar migración, guardado, recuperación, borrado, aislamiento y reintento con PostgreSQL local de pruebas.
3. Ejecutar las pruebas Flutter y verificar que la app compile con autenticación y en demo.
4. Conectar la rama de Neon, aplicar la migración, registrar una cuenta de prueba y comprobar su identidad mediante `GET /v1/session`.

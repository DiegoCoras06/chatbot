# Interfaz y avatar 3D

- UX01. Como estudiante quiero abrir un caso o una pregunta libre desde un inicio reconocible y conversar desde móvil o escritorio. Aceptación: biblioteca y chat responden a ventanas estrechas y amplias; acciones de voz, texto, caso y pista siguen accesibles.
- UX02. Como estudiante quiero ver al tutor reaccionar al estado de la sesión. Aceptación: una malla tridimensional con perspectiva gira y cambia la mirada, parpadea y diferencia escucha, preparación y lectura. El indicador de estado es textual además de visual.
- UX03. Como estudiante quiero que la boca acompañe la voz. Aceptación: comienza con el evento de audio, cambia de forma con el progreso disponible y se cierra al finalizar, detener o fallar. La aproximación entre eventos usa el texto y un reloj, sin analizar ni grabar audio. Las plataformas sin progreso fino conservan esa aproximación.
- UX04. Como estudiante quiero elegir cuándo escuchar y cuándo usar el micrófono. Aceptación: leer, detener y cambiar a dictado son acciones explícitas; el reconocimiento arranca después de detener la reproducción. La lectura automática de nuevos turnos es opcional.
- UX05. El diseño ofrece temas oscuro y claro, controles etiquetados y movimiento reducido según el sistema. La escena se dibuja en Flutter, sin modelos remotos ni dependencia de WebView.

Esta entrega amplía el prototipo existente. El historial persistente, Riverpod, streaming y la migración a un cliente directo para OpenRouter corresponden al documento de alcance general.

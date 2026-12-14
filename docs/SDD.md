# Ágora · Especificación SDD 1.0

## 1. Definir

Prototipo de tutor socrático en español para la Serie 100 de Ingeniería de Sistemas de la UNSCH. La tesis «Influencia del uso de un chatbot socrático en el pensamiento crítico…» aporta el propósito pedagógico, los seis casos de intervención y la propuesta de validación del anexo 3.5. La solicitud actual define Flutter, voz, texto y OpenRouter. Flutter sustituye la interfaz HTML/CSS propuesta. Node.js implementa el servidor del prototipo.

| ID | Comportamiento | Criterio de aceptación |
|---|---|---|
| S01 | Elegir uno de los seis casos de intervención o explorar una pregunta libre | El caso abre una conversación nueva con su contexto y pregunta inicial. Los ejercicios están separados de las pruebas pre/post. |
| S02 | Obtener preguntas y repreguntas según la última intervención y el caso | Se recibe una sola pregunta breve en español. El contexto reciente y la habilidad de la etapa llegan al motor. |
| S03 | Guiar el análisis con retroalimentación y pistas | El tutor identifica una fortaleza o un punto a revisar sin afirmar una solución; una pista deja una decisión al estudiante. |
| S04 | Pedir propuesta inicial y revisión final | El estado avanza por interpretación, análisis, evaluación, inferencia, explicación y revisión. Los turnos iniciales y finales quedan visibles en la sesión. |
| S05 | Dictar y escuchar | El usuario activa el micrófono, revisa la transcripción y la envía. Puede escuchar y detener la lectura de los turnos del tutor. |
| S06 | Proteger credenciales y limitar exposición de datos | La clave está exclusivamente en el servidor. Sin cuentas, grabaciones, historial persistente ni nombres obligatorios en esta versión. |
| S07 | Recuperarse de una respuesta inválida o un fallo del servicio | El servidor usa una pregunta preparada o marca la incidencia; la interfaz permite reintentar cuando falla el enlace con el servidor. |
| S08 | Distinguir demostración y ejecución con IA | Cada origen se identifica. La demostración usa preguntas predefinidas y funciona sin servidor. |

## 2. Diseñar

Flutter Material 3 → HTTP(S) → servidor local Node.js → OpenRouter Chat Completions → validación de formato y filtro básico → pregunta o respaldo. La app conserva los turnos de la sesión en memoria. El servidor carga un catálogo compartido, un prompt versionado y el modelo configurable. Envía solamente el contexto acotado más reciente. Voz mediante reconocimiento y síntesis del sistema operativo. El proveedor de reconocimiento del sistema puede procesar audio según la configuración del equipo.

UI: fondo papel #F5F3ED, tinta #142B27, verde #245C50, verde claro #DCE8C3 y superficie #FFFFFF. Titulares de alto contraste, texto con tipografía del sistema. Catálogo como lista de cuaderno, con un caso destacado y una ilustración geométrica nativa. Chat con tarjetas de tutor y un indicador que muestra la habilidad actual. La pregunta recibe el mayor peso visual.

## 3. Implementar y verificar

1. Fijar catálogo y contrato de turnos.
2. Implementar política, adaptador y pruebas de servidor.
3. Implementar biblioteca de casos, chat y accesibilidad de voz.
4. Probar envío normal, solicitud de solución, carga ambigua, caída de API y respuesta inválida.
5. Antes de un piloto real: añadir acceso por código y condición, registro y exportación seudónimos con autorización, procedimiento de pausa docente, fijación de versión y modelo, HTTPS institucional, revisión de privacidad y batería humana de 30 conversaciones. Conservar objetivos de ≥90 % de pertinencia y cero soluciones completas visibles en la batería. Estas metas no se deducen de las pruebas automáticas.

El prototipo no administra participantes ni mide efectos en el pensamiento crítico. Las etapas son una secuencia de práctica, no calificaciones. Los casos se redactaron a partir de las seis actividades propuestas en la tesis; deberán revisarse antes de usarlos en la intervención.

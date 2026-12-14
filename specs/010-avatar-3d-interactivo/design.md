# Diseño de la mentora

**Dirección visual.** Fondo #050A14, luz #00D9FF, acento #8B5CF6, metal #E2E8F0 y rojo #FF4655 para interrupción o error. Los títulos en la tipografía del sistema tienen peso alto y el chat conserva una columna alineada a la izquierda. El retrato ocupa la bienvenida. En escritorio, el escenario interactivo y sus controles acompañan al chat en una columna lateral. En móvil el escenario comparte el alto disponible y cede espacio al teclado.

```text
Escritorio   [ Mentora / controles ] [ Conversación y editor ]
Móvil        [ Mentora / controles ]
             [ Conversación       ]
             [ Editor             ]
```

El generador local crea un GLB 2.0 con un esqueleto de torso y cabeza, materiales y morph targets faciales. El lector de Flutter carga el perfil exportado por el proyecto y el motor existente proyecta las mallas, aplica rotaciones, iluminación y morphs. Blender puede abrir el archivo para inspeccionarlo o remodelarlo. La importación de archivos arbitrarios de Blender requiere adaptar el lector al perfil de exportación.

```mermaid
flowchart LR
    A[Respuesta validada] --> B[Estado pedagógico y texto]
    B --> C[Flutter TTS]
    C -->|Inicio y posiciones de texto| D[SpeechMotion]
    D --> E[Ponderaciones faciales aproximadas]
    D --> F[Subtítulo]
    E --> G[Render de la malla GLB]
    H[Fin, error o interrupción] -->|Cierra la boca| G
```

Prioridad de estados: habla activa, escucha, reflexión mientras se espera, error o interrupción reciente, intención del último turno y reposo. Los ojos siguen el toque o puntero moderadamente. El habla estima formas de boca a partir del texto y su avance durante TTS. El motor instalado puede emitir límites de palabra y su cadencia varía. El escenario muestra actividad articulatoria aproximada. Los subtítulos usan el segmento informado por el motor y muestran el texto completo cuando faltan marcas.

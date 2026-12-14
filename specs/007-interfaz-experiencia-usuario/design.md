# Diseño

La referencia aporta un entorno oscuro, luz de escenario cian y violeta y un rostro tecnológico. Identidad propia: mentor de cerámica azul con visor, mandíbula móvil, cuello y cápsulas laterales sobre una base iluminada. La fecha, la telemetría y los indicadores ficticios quedan fuera de la interfaz.

Paleta: fondo #080D1C, panel #111B32, texto #F0F5FF, cian #74E3FF, violeta #B4A5FF. Tipografía de sistema con peso alto para títulos y ritmo amplio en los turnos de conversación. En modo claro cambia la interfaz y permanece el contraste propio del escenario.

Inicio amplio: [introducción y acción | escena 3D] / [casos]. Inicio estrecho: [escena] / [introducción] / [casos].
Chat amplio: [escena, voz y caso | conversación]. Chat estrecho: [escena compacta] / [conversación] / [compositor]. Al abrir el teclado se prioriza el compositor. Los mensajes no se desplazan cuando cambia la señal del avatar.

Render: mallas con coordenadas 3D, proyección perspectiva, ocultación aproximada por profundidad y sombreado. El gesto explora el giro dentro de límites. El parpadeo y la respiración son discretos. El estado de voz proviene del inicio y progreso de Flutter TTS. Las formas de boca se interpolan durante los eventos y se restablecen al terminar.

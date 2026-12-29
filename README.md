# JARVIS móvil

JARVIS como app para el iPhone. Funciona sin el Mac. El cerebro es Gemini de Google (gratis, con una clave de aistudio.google.com/apikey) o Claude (de pago, con tu clave de Anthropic). La voz es ElevenLabs (opcional).

## Instalar en el iPhone
1. Abre la dirección de la app en **Safari**.
2. Toca **Compartir → Añadir a pantalla de inicio**.
3. Abre JARVIS desde su icono, toca el engranaje y pega tu clave de Gemini (gratis) y, si quieres voz, la de ElevenLabs.

Las claves, la memoria y los ajustes se guardan solo en ese iPhone. Este repositorio no contiene ninguna clave.

## Qué hace
- Conversación por voz o texto, en español o inglés.
- Busca en internet (con fuentes).
- Memoria: «recuerda que…».
- Prepara correos, WhatsApps y eventos de calendario como borradores: tú los envías o los añades.

## Qué cuesta
Con Gemini es gratis dentro del límite diario de Google (unas 250 preguntas con Flash); en el plan gratuito Google puede usar las conversaciones para mejorar sus productos. Con Claude, cada pregunta cuesta unos 2 a 6 céntimos con Opus 5.6. La voz de ElevenLabs gasta créditos de tu plan.

## Archivos
`index.html`, `styles.css`, `app.js` (toda la lógica), `anthropic.js` (el SDK oficial de Anthropic 1.25.0, empaquetado), `sw.js` (para que abra al instante), `manifest.webmanifest` e iconos.

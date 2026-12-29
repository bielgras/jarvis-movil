# JARVIS móvil

JARVIS como app para el iPhone. Funciona sin el Mac: el cerebro es Claude, que se llama directamente desde el teléfono con tu propia clave, y la voz es ElevenLabs (opcional).

## Instalar en el iPhone
1. Abre la dirección de la app en **Safari**.
2. Toca **Compartir → Añadir a pantalla de inicio**.
3. Abre JARVIS desde su icono, toca el engranaje y pega tu clave de Claude (console.anthropic.com → API keys) y, si quieres voz, la de ElevenLabs.

Las claves, la memoria y los ajustes se guardan solo en ese iPhone. Este repositorio no contiene ninguna clave.

## Qué hace
- Conversación por voz o texto, en español o inglés.
- Busca en internet (con fuentes).
- Memoria: «recuerda que…».
- Prepara correos, WhatsApps y eventos de calendario como borradores: tú los envías o los añades.

## Qué cuesta
Cada pregunta gasta tokens de tu cuenta de Anthropic: unos 2 a 6 céntimos con Opus 5.6, menos con Sonnet o Haiku (elígelo en Ajustes). La voz de ElevenLabs gasta créditos de tu plan.

## Archivos
`index.html`, `styles.css`, `app.js` (toda la lógica), `anthropic.js` (el SDK oficial de Anthropic 1.25.0, empaquetado), `sw.js` (para que abra al instante), `manifest.webmanifest` e iconos.

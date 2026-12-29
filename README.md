# JARVIS para iPhone (app nativa)

App de SwiftUI. El cerebro es Apple Intelligence (el modelo que va dentro del iPhone, con el framework Foundation Models): gratis, privado y sin internet. Para lo que no sabe hacer (internet, noticias, preguntas difíciles) pregunta a Gemini de Google, gratis con una clave de aistudio.google.com/apikey que se pega en Ajustes. Si Apple Intelligence no está disponible o falla, responde Gemini.

## Qué hace
- Hablar: toque el reactor, hable, y al callarse lo envía solo. Responde en voz alta y vuelve a escuchar. Toque el reactor para parar.
- Agenda: leer y añadir eventos (con Deshacer).
- Recordatorios: leer y crear. Avisos con sonido a una hora o en X minutos.
- Llamadas, SMS/iMessage y WhatsApp: los deja preparados con el contacto y el texto; usted pulsa enviar.
- Abrir apps, buscar en Google, poner música de su biblioteca.
- Memoria: «recuerda que…».

## Instalar (cuenta gratis de Apple)
1. Abra `JARVIS.xcodeproj` en Xcode.
2. Target JARVIS → Signing & Capabilities → Team: su Apple ID (Personal Team). Si el identificador `com.bielgras.jarvis` está ocupado, cámbielo.
3. Conecte el iPhone, elíjalo arriba y pulse ▶︎.
4. En el iPhone: Ajustes → General → VPN y gestión de dispositivos → confíe en su cuenta.
Con cuenta gratis la app caduca a los 7 días: vuelva a pulsar ▶︎ en Xcode para renovarla.

Requisitos: iPhone con Apple Intelligence activado, iOS 26 o posterior, Xcode 26 o posterior.

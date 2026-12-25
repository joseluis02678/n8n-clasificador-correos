# Clasificador de correos con n8n y Gemini

Flujo que clasifica correos universitarios y convocatorias, asigna una prioridad,
extrae la fecha límite y genera una alerta si vence en 7 días o menos.

![Flujo](assets/flujo.jpg)

## Uso
1. Importa `workflow.json` en n8n.
2. Crea una credencial Header Auth con el encabezado `x-goog-api-key` y tu clave de Gemini.
3. Asígnala al nodo Gemini API y publica el flujo.
4. Ejecuta `.\scripts\probar_webhook.ps1`.

## Alcance
Probado localmente con correos de ejemplo. Aún no se conecta a una bandeja real.

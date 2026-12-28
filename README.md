# Clasificador de correos con n8n y Gemini

Flujo de automatización en **n8n** integrado con **Gemini API** (`gemini-3.1-flash-lite`) que clasifica correos universitarios y convocatorias, extrae fechas límite en zona horaria `America/Lima`, calcula días restantes y genera alertas automáticas cuando un plazo vence en 7 días o menos.

![Flujo en n8n](assets/flujo.jpg)

## Decisiones técnicas
- **Salida estructurada estricta:** uso de `responseMimeType: "application/json"` y `responseSchema` con `enum` en categorías y prioridades.
- **Resiliencia en llamadas a API:** reintentos automáticos (`retryOnFail`, 3 intentos), timeout de 20 s y degradación controlada (`estado: "error_api"` / `"error_parseo"`).
- **Defensa contra prompt injection:** aislamiento del correo dentro de etiquetas `<correo>...</correo>` con reglas explícitas.
- **Pruebas deterministas:** campo opcional `fecha_referencia` (`YYYY-MM-DD`) para evaluar vencimientos sin depender de la fecha actual del sistema.
- **Evaluación automatizada:** dataset de 10 casos (fechas relativas, plazos vencidos, correos reenviados con múltiples fechas y prompt injection) con medición de precisión y latencia.

## Estructura del repositorio
| Ruta | Descripción |
| :--- | :--- |
| `workflow.json` | Flujo exportado de n8n listo para importar |
| `docker-compose.yml` | Entorno reproducible de n8n local con zona horaria `America/Lima` |
| `.env.example` | Plantilla de variables de entorno |
| `data/correos_ejemplo.json` | Dataset de pruebas con 10 casos y salidas esperadas |
| `scripts/probar_webhook.ps1` | Suite de evaluación automatizada (precisión, latencia y reporte JSON) |
| `assets/flujo.jpg` | Diagrama visual del flujo |

## Despliegue rápido
1. Clona el repositorio y levanta n8n con Docker:
```cmd
copy .env.example .env
docker compose up -d
```
2. Abre `http://localhost:5678` e importa `workflow.json`.
3. Crea una credencial **Header Auth** con encabezado `x-goog-api-key` y tu clave de Gemini.
4. Asígnala al nodo **Gemini API** y activa el flujo.

## Contrato del Webhook
**Endpoint:** `POST http://localhost:5678/webhook/clasificar-correo`

**Entrada (JSON):**
```json
{
  "id": "C01",
  "remitente": "tramites@unalm-ejemplo.edu.pe",
  "asunto": "Cierre de matrícula verano 2027 - Base de Datos 2",
  "fecha_recibido": "2026-12-25",
  "fecha_referencia": "2026-12-28",
  "cuerpo": "Recuerde validar su matrícula antes del 29 de diciembre de 2026."
}
```

**Salida (JSON):**
```json
{
  "id": "C01",
  "asunto": "Cierre de matrícula verano 2027 - Base de Datos 2",
  "estado": "ok",
  "categoria": "UNALM",
  "prioridad": "Alta",
  "fecha_limite": "2026-12-29",
  "accion_sugerida": "Validar matrícula de verano antes del cierre",
  "resumen": "Recordatorio para validar la matrícula de verano 2027 antes del 29 de diciembre.",
  "dias_restantes": 1,
  "alerta_cercana": true,
  "fecha_referencia": "2026-12-28",
  "mensaje_alerta": "Vence mañana (1 día): Cierre de matrícula verano 2027 - Base de Datos 2"
}
```

## Evaluación automatizada
Con el flujo activo en n8n, ejecuta la suite de 10 casos desde `cmd`:
```cmd
powershell -ExecutionPolicy Bypass -File .\scripts\probar_webhook.ps1 -GuardarReporte
```
El script reporta tasa HTTP, latencia promedio, precisión en categoría, fecha límite y alertas, y exporta el detalle a `results/` (ignorado por Git).

## Próximos pasos (producción)
- Conectar entrada real mediante **Gmail Trigger** o **IMAP** manteniendo el Webhook para pruebas.
- Enviar alertas urgentes a **Telegram** o **Slack** y crear recordatorios en **Google Calendar**.
- Persistir el historial de correos clasificados en **PostgreSQL** o **Google Sheets** para trazabilidad.

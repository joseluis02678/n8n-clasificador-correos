# Clasificador de correos con n8n y Gemini

![n8n](https://img.shields.io/badge/n8n-Workflow_Automation-EA4B71?style=flat-square&logo=n8n&logoColor=white) ![Gemini](https://img.shields.io/badge/Gemini_API-3.1_Flash--Lite-4285F4?style=flat-square&logo=googlegemini&logoColor=white) ![Docker](https://img.shields.io/badge/Docker-Compose-2496ED?style=flat-square&logo=docker&logoColor=white) ![Eval](https://img.shields.io/badge/Eval_Suite-10%2F10_(100%25)-2EA043?style=flat-square)

## ¿Qué hace?
Automatiza el triage de correos para evitar perder fechas límite críticas. Clasifica cada correo por categoría y prioridad, extrae la fecha límite en zona horaria `America/Lima`, calcula los días restantes y genera alertas automáticas cuando el plazo vence en **7 días o menos**.

Incluye dos flujos listos para importar en n8n:
- **Modo Webhook (`workflow.json`):** clasificación en tiempo real vía API REST con evaluación automatizada.
- **Modo Lote Mensual (`workflow_mensual_gmail.json`):** lectura filtrada de un mes completo en Gmail (`after:/before:`), control de cuota con bucle + espera y exportación automática a CSV.

## ¿Cómo lo hace?
1. **Ingesta:** recibe correos vía **Webhook POST** (tiempo real) o **Gmail Get Many** con `Loop Over Items` (lote mensual).
2. **Clasificación estructurada:** construye un prompt con reglas explícitas y llama a **Gemini API (`gemini-3.1-flash-lite`)** forzando salida JSON estricta mediante `responseSchema`.
3. **Resiliencia y validación:** aplica reintentos automáticos (`3` intentos, timeout de `20 s`), valida los valores permitidos, resuelve fallos de API/parseo con degradación controlada (`error_api` / `error_parseo`) y calcula días restantes exactos.
4. **Decisión y salida:** si el plazo está entre `0` y `7` días genera el mensaje de urgencia (`Vence HOY`, `Vence mañana` o `Vence en N días`) y responde al Webhook o consolida el mes en CSV.

## ¿A quién le puede servir?
- **Estudiantes y postulantes:** para no perder cierres de matrícula, becas, hackathons o pruebas técnicas de prácticas.
- **Equipos comerciales y de operaciones:** la misma arquitectura se adapta directamente para clasificar leads (WhatsApp, formularios o correo), priorizar solicitudes urgentes y disparar alertas de seguimiento.
- **Equipos de automatización:** plantilla base en n8n con prácticas de producción (`responseSchema`, defensa contra *prompt injection*, reintentos, Docker y suite automatizada de evaluación).

![Flujo en n8n](assets/flujo_v2.jpg)

## Arquitectura del flujo

```mermaid
flowchart LR
    A["Webhook POST / Gmail Mes"] --> B["Preparar Prompt + responseSchema"]
    B --> C["Gemini API (3 retries / 20s)"]
    C --> D["Parsear, Validar y Fallback"]
    D --> E{"¿Deadline <= 7 días?"}
    E -- Sí --> F["Preparar Alerta"]
    E -- No --> G["Respond Webhook / Export CSV"]
    F --> G
```

## Resultados de evaluación

### 1. Suite automatizada (10 casos: 6 estándar + 4 casos borde)

| Métrica | Resultado |
| :--- | :--- |
| Solicitudes completadas (HTTP 200) | **10 / 10 (100%)** |
| Precisión en `categoria` | **10 / 10 (100%)** |
| Precisión en extracción de `fecha_limite` | **10 / 10 (100%)** |
| Precisión en disparo de `alerta_cercana` | **10 / 10 (100%)** |
| Latencia mediana (end-to-end) | **~2,470 ms** |
| Resiliencia probada | **Recuperación automática ante timeout en `C05`** |

**Casos borde validados:** fecha relativa (`C07` -> `Vence HOY`), plazo vencido (`C08` -> sin falsa alerta), múltiples fechas en reenvío (`C09` -> plazo más próximo) y *prompt injection* (`C10` -> ignorado).

### 2. Validación en bandeja real (modo lote mensual)
Ejecutado sobre **20 correos reales** vía Gmail OAuth2 (`20 / 20` con `estado: ok`, cero errores de parseo y exportación directa a CSV). La prueba reveló dos mejoras concretas para v2: excluir prioridad `Baja` del disparo de alertas cercanas y ampliar la regla de `Becas` para incluir licencias educativas y plataformas becadas.

## Estructura del repositorio

| Ruta | Descripción |
| :--- | :--- |
| `workflow.json` | Flujo en tiempo real (Webhook POST -> Gemini -> Alerta -> Respuesta) |
| `workflow_mensual_gmail.json` | Flujo por lotes (Gmail mensual -> Loop + Wait -> Gemini -> Exportar CSV) |
| `docker-compose.yml` | Entorno reproducible de n8n local con zona horaria `America/Lima` |
| `.env.example` | Plantilla de variables de entorno |
| `data/correos_ejemplo.json` | Dataset de pruebas con 10 casos y salidas esperadas |
| `scripts/probar_webhook.ps1` | Suite de evaluación automatizada (precisión, latencia y reporte JSON) |
| `assets/flujo_v2.jpg` | Diagrama visual del flujo |

## Despliegue rápido

### Opción A: Con Docker
```cmd
copy .env.example .env
docker compose up -d
```

### Opción B: Sin Docker (Node.js)
```cmd
set GENERIC_TIMEZONE=America/Lima
set TZ=America/Lima
npx -y n8n
```

### Configuración en n8n
1. Abre `http://localhost:5678` e importa `workflow.json` o `workflow_mensual_gmail.json`.
2. Crea una credencial **Header Auth** con encabezado `x-goog-api-key` y tu clave de Gemini y asígnala al nodo **Gemini API**.
3. Para el flujo mensual, conecta tu credencial **Gmail OAuth2** en **Leer Correos del Mes** y ajusta el filtro `after:YYYY/MM/DD before:YYYY/MM/DD`.
4. Guarda y publica/ejecuta el flujo.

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

Con el flujo Webhook publicado en n8n, ejecuta la suite desde `cmd`:

```cmd
powershell -ExecutionPolicy Bypass -File .\scripts\probar_webhook.ps1 -GuardarReporte
```

El script reporta tasa HTTP, latencia y precisión en categoría, fecha límite y alertas, y exporta el detalle en `results/` (ignorado por Git).

## Hoja de ruta a producción

- **Reglas de alerta v2:** excluir prioridad `Baja` de alertas cercanas y disparar alertas inmediatas para correos `Alta` de seguridad sin fecha límite.
- **Alertas y agenda:** notificaciones por **Telegram** o **Slack** y recordatorios automáticos en **Google Calendar**.
- **Persistencia e idempotencia:** almacenamiento en **PostgreSQL** o **Google Sheets** y etiqueta `Clasificado` en Gmail para evitar duplicados.

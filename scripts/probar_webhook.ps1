param(
    [string]$WebhookUrl = "http://localhost:5678/webhook/clasificar-correo",
    [string]$DataPath = ".\data\correos_ejemplo.json",
    [int]$DelaySeconds = 5
)

$correos = Get-Content -Path $DataPath -Raw -Encoding UTF8 | ConvertFrom-Json

foreach ($correo in $correos) {
    $bodyJson = $correo | ConvertTo-Json -Depth 5 -Compress
    $bodyBytes = [System.Text.Encoding]::UTF8.GetBytes($bodyJson)
    Write-Host "Enviando [$($correo.id)] $($correo.asunto)..." -ForegroundColor Cyan

    try {
        $resp = Invoke-RestMethod -Uri $WebhookUrl -Method Post `
            -ContentType "application/json; charset=utf-8" -Body $bodyBytes
        Write-Host "  -> $($resp.categoria) | Prioridad: $($resp.prioridad) | Deadline: $($resp.fecha_limite) | Alerta: $($resp.alerta_cercana)" -ForegroundColor Green
        if ($resp.mensaje_alerta) {
            Write-Host "     $($resp.mensaje_alerta)" -ForegroundColor Yellow
        }
    } catch {
        Write-Host "  -> Error: $($_.Exception.Message)" -ForegroundColor Red
    }

    Start-Sleep -Seconds $DelaySeconds
}

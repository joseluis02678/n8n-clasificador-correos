param(
    [string]$WebhookUrl = "http://localhost:5678/webhook/clasificar-correo",
    [string]$DataPath = (Join-Path $PSScriptRoot "..\\data\\correos_ejemplo.json"),
    [string]$FechaReferencia = "2026-12-28",
    [int]$DelaySeconds = 5,
    [int]$TimeoutSec = 30,
    [switch]$GuardarReporte
)

$correos = Get-Content -Path $DataPath -Raw -Encoding UTF8 | ConvertFrom-Json
$total = $correos.Count
$resultados = @()
$okHttp = 0; $catOk = 0; $fechaOk = 0; $alertaOk = 0; $conEsperado = 0
$latencias = @()

Write-Host "Evaluando $total correos contra $WebhookUrl (fecha_referencia: $FechaReferencia)" -ForegroundColor White

for ($i = 0; $i -lt $total; $i++) {
    $correo = $correos[$i]
    $payload = [ordered]@{
        id = $correo.id
        remitente = $correo.remitente
        asunto = $correo.asunto
        fecha_recibido = $correo.fecha_recibido
        fecha_referencia = $FechaReferencia
        cuerpo = $correo.cuerpo
    }
    $bodyJson = $payload | ConvertTo-Json -Depth 5 -Compress
    $bodyBytes = [System.Text.Encoding]::UTF8.GetBytes($bodyJson)
    Write-Host "[$($i + 1)/$total] [$($correo.id)] $($correo.asunto)..." -ForegroundColor Cyan

    $sw = [System.Diagnostics.Stopwatch]::StartNew()
    try {
        $resp = Invoke-RestMethod -Uri $WebhookUrl -Method Post -ContentType "application/json; charset=utf-8" -Body $bodyBytes -TimeoutSec $TimeoutSec
        $sw.Stop()
        $ms = [int]$sw.ElapsedMilliseconds
        $latencias += $ms
        $okHttp++

        $estado = if ($resp.estado) { $resp.estado } else { "ok" }
        $dl = if ($null -eq $resp.fecha_limite) { "null" } else { [string]$resp.fecha_limite }
        Write-Host "  -> [$estado] $($resp.categoria) | Prioridad: $($resp.prioridad) | Deadline: $dl | Alerta: $($resp.alerta_cercana) (${ms} ms)" -ForegroundColor Green
        if ($resp.mensaje_alerta) {
            Write-Host "     ALERTA: $($resp.mensaje_alerta)" -ForegroundColor Yellow
        }

        $eval = $null
        if ($correo.esperado) {
            $conEsperado++
            $esp = $correo.esperado
            $catsValidas = @($esp.categoria)
            $catsTxt = $catsValidas -join "/"
            $cOk = $catsValidas -contains $resp.categoria
            $fOk = ([string]$resp.fecha_limite -eq [string]$esp.fecha_limite)
            $aOk = ([bool]$resp.alerta_cercana -eq [bool]$esp.alerta_cercana)
            if ($cOk) { $catOk++ }
            if ($fOk) { $fechaOk++ }
            if ($aOk) { $alertaOk++ }
            if (-not ($cOk -and $fOk -and $aOk)) {
                Write-Host "     DIFF -> Esperado: cat=$catsTxt | fecha=$($esp.fecha_limite) | alerta=$($esp.alerta_cercana)" -ForegroundColor Magenta
            }
            $eval = [ordered]@{ categoria_ok = $cOk; fecha_ok = $fOk; alerta_ok = $aOk }
        }

        $resultados += [ordered]@{ id = $correo.id; latencia_ms = $ms; respuesta = $resp; evaluacion = $eval }
    } catch {
        $sw.Stop()
        $statusCode = "N/A"
        if ($_.Exception.Response) {
            try { $statusCode = [int]$_.Exception.Response.StatusCode } catch {}
        }
        Write-Host "  -> Error HTTP ($statusCode): $($_.Exception.Message)" -ForegroundColor Red
        $resultados += [ordered]@{ id = $correo.id; latencia_ms = [int]$sw.ElapsedMilliseconds; error_http = $statusCode; mensaje = $_.Exception.Message }
    }

    if ($i -lt ($total - 1) -and $DelaySeconds -gt 0) {
        Start-Sleep -Seconds $DelaySeconds
    }
}

$promMs = if ($latencias.Count -gt 0) { [math]::Round(($latencias | Measure-Object -Average).Average) } else { 0 }
Write-Host ""
Write-Host "=== RESUMEN DE EVALUACION ===" -ForegroundColor White
Write-Host "Completados HTTP : $okHttp / $total"
Write-Host "Latencia promedio: $promMs ms"
if ($conEsperado -gt 0) {
    $pCat = [math]::Round(($catOk / $conEsperado) * 100, 1)
    $pFec = [math]::Round(($fechaOk / $conEsperado) * 100, 1)
    $pAle = [math]::Round(($alertaOk / $conEsperado) * 100, 1)
    Write-Host "Precision categoria    : $catOk / $conEsperado ($pCat%)"
    Write-Host "Precision fecha_limite : $fechaOk / $conEsperado ($pFec%)"
    Write-Host "Precision alerta       : $alertaOk / $conEsperado ($pAle%)"
}

if ($GuardarReporte) {
    $outDir = Join-Path $PSScriptRoot "..\\results"
    if (-not (Test-Path $outDir)) { New-Item -ItemType Directory -Path $outDir | Out-Null }
    $outFile = Join-Path $outDir ("eval_" + (Get-Date -Format "yyyyMMdd_HHmmss") + ".json")
    $reporte = [ordered]@{
        fecha_ejecucion = (Get-Date -Format "o")
        fecha_referencia = $FechaReferencia
        webhook_url = $WebhookUrl
        resumen = [ordered]@{
            total = $total
            completados_http = $okHttp
            latencia_media_ms = $promMs
            precision_cat = $catOk
            precision_fecha = $fechaOk
            precision_alerta = $alertaOk
            casos_evaluados = $conEsperado
        }
        resultados = $resultados
    }
    $enc = New-Object System.Text.UTF8Encoding($false)
    [System.IO.File]::WriteAllText($outFile, ($reporte | ConvertTo-Json -Depth 10), $enc)
    Write-Host "Reporte guardado en: $outFile" -ForegroundColor Cyan
}

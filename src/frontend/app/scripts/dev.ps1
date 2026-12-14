# scripts/dev.ps1
# Параллельный запуск Vite (dev-сервер) и vue-tsc --watch (type-check).
# Ctrl+C корректно гасит весь process tree через taskkill /T.
# Требуется PowerShell 7+ (модуль идёт в поставке).

[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'

$root = Resolve-Path (Join-Path $PSScriptRoot '..')
Set-Location $root

$npm = (Get-Command npm.cmd -ErrorAction SilentlyContinue).Source
if (-not $npm) {
    Write-Error "npm.cmd не найден в PATH. Установите Node.js."
    exit 1
}

# Ctrl+C: подавляем немедленное завершение, ставим флаг — finally сам всё погасит
$script:cancel = $false
$cancelHandler = [ConsoleCancelEventHandler]{
    param($sender, $e)
    $e.Cancel = $true
    $script:cancel = $true
}
[Console]::add_CancelKeyPress($cancelHandler)

# /T = tree, /F = force — гасит дочерние процессы (npx → node → vite и т.п.)
function Stop-Tree {
    param([int]$ProcessId)
    $null = & taskkill /T /F /PID $ProcessId 2>$null
}

# Запускаем оба процесса. -NoNewWindow без -Redirect*: stdio наследуется,
# вывод идёт в ту же консоль, что и сам скрипт.
$vite = Start-Process -FilePath $npm -ArgumentList @('exec', '--', 'vite') `
    -NoNewWindow -PassThru

$tsc  = Start-Process -FilePath $npm -ArgumentList @('exec', '--', 'vue-tsc', '--build', '--force', '--watch') `
    -NoNewWindow -PassThru

Write-Host "[vite] started (PID $($vite.Id))"  -ForegroundColor Cyan
Write-Host "[tsc]  started (PID $($tsc.Id))"   -ForegroundColor Cyan
Write-Host "Press Ctrl+C to stop both."         -ForegroundColor DarkGray
Write-Host ""

try {
    while (-not $script:cancel -and -not $vite.HasExited -and -not $tsc.HasExited) {
        Start-Sleep -Milliseconds 500
    }
    if ($script:cancel) {
        Write-Host "`nCtrl+C detected, stopping..." -ForegroundColor Yellow
    }
}
finally {
    foreach ($p in @($vite, $tsc)) {
        if ($null -ne $p -and -not $p.HasExited) {
            Stop-Tree -ProcessId $p.Id
        }
    }
    [Console]::remove_CancelKeyPress($cancelHandler)
    Write-Host "Stopped." -ForegroundColor DarkGray
}

# Удаление перевода: убирает mods\Russian и возвращает английский текст.
param([string]$Root)
. (Join-Path $PSScriptRoot 'common.ps1')
try {
    $root = Find-Port $Root; Write-Host "Папка порта: $root"
    Assert-Closed $root; Enter-Setup
    $mods = Join-Path $root 'mods'; $done = Join-Path $mods 'Russian'; $new = Join-Path $mods '_Russian_new'; $found = $false
    if (Test-Ours $done) {                    # renamed first: a deletion that stops half-way can then be repeated
        if (Test-Path -LiteralPath $new) { Remove-Item -LiteralPath $new -Recurse -Force }
        Move-Folder $done $new
    } elseif (Test-Path -LiteralPath $done) { Write-Host "Папка $done создана не этим установщиком. Она оставлена на месте." -ForegroundColor Yellow }
    if (Test-Path -LiteralPath $new) { Remove-Item -LiteralPath $new -Recurse -Force; $found = $true }
    $other = @(Get-ChildItem -LiteralPath $mods -Directory -ErrorAction SilentlyContinue | Where-Object { $_.Name -notin 'textures', 'hd_ui' })
    if ($found -and $other.Count -eq 0) { Set-Mods $root '0' }
    $game = Get-GamePath $root; $cache = Join-Path (Split-Path -Parent (Split-Path -Parent (Split-Path -Parent $game))) 'game\BCUS98107\USRDIR\cache'
    if ((Test-Path -LiteralPath $game) -and (Test-Path -LiteralPath $cache)) {
        try {
            Import-Patcher $root; $n = [RusPatch]::CleanCache($game, (Join-Path $PSScriptRoot 'perevod.bin'), $cache)
            if ($n) { Write-Host "В кэше игры восстановлено файлов: $n" }
        } catch { Write-Host ("Кэш игры проверить не удалось: " + (Get-Reason $_)) }
    }
    Write-Host ''
    if ($found) { Write-Host 'Готово: перевод удалён, игра снова на английском.' -ForegroundColor Green } else { Write-Host 'Перевод не был установлен, удалять нечего.' }
} catch { Stop-Install ("Удаление не удалось: " + (Get-Reason $_)) }

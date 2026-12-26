# Русский перевод Resistance: Fall of Man (ПК-порт). Общие функции установки и удаления.
$ErrorActionPreference = 'Stop'
$latin = [Text.Encoding]::GetEncoding(28591)          # settings files are changed byte for byte, whatever encoding they have

function Stop-Install([string]$text) { Write-Host ''; Write-Host $text -ForegroundColor Yellow; exit 1 }

function Test-Port([string]$p) { $p -and (Test-Path -LiteralPath (Join-Path $p 'run.bat')) -and (Test-Path -LiteralPath (Join-Path $p 'game\EBOOT.elf')) }

function Find-Port([string]$given) {
    if ($given) { if (Test-Port $given) { return (Resolve-Path -LiteralPath $given).ProviderPath }; Stop-Install "В папке нет ПК-порта игры: $given" }
    $p = Split-Path -Parent $PSScriptRoot
    while ($p) { if (Test-Port $p) { return $p }; $p = Split-Path -Parent $p }
    Write-Host 'Укажите папку, в которую установлен ПК-порт (там лежат Launcher.exe и run.bat).'
    Add-Type -AssemblyName System.Windows.Forms
    $d = New-Object System.Windows.Forms.FolderBrowserDialog
    $d.Description = 'Папка с ПК-портом Resistance: Fall of Man (там Launcher.exe и run.bat)'; $d.ShowNewFolderButton = $false
    $top = New-Object System.Windows.Forms.Form -Property @{ TopMost = $true }
    if ($d.ShowDialog($top) -ne 'OK') { Stop-Install 'Папка не выбрана, ничего не изменено.' }
    if (-not (Test-Port $d.SelectedPath)) { Stop-Install "Это не папка ПК-порта: $($d.SelectedPath)`nНичего не изменено." }
    return $d.SelectedPath
}

function Get-BatValue([string]$root, [string]$file, [string]$name) {      # the last  set "NAME=value"  of settings.bat / user.bat
    $s = Join-Path $root $file; if (-not (Test-Path -LiteralPath $s)) { return '' }
    $m = [regex]::Matches([IO.File]::ReadAllText($s, [Text.Encoding]::Default), '(?im)^\s*set\s+"?' + $name + '=([^"\r\n]*)')
    if ($m.Count) { return [Environment]::ExpandEnvironmentVariables($m[$m.Count - 1].Groups[1].Value.Replace('%~dp0', $root.TrimEnd('\') + '\')).Trim() } else { return '' }
}

function Get-GamePath([string]$root) {                                      # same order as run.bat
    foreach ($g in (Get-BatValue $root 'user.bat' 'PS3_VFS_ROOT'), $env:PS3_VFS_ROOT, (Get-BatValue $root 'user.bat' 'PORT_GAMEFILES'), (Get-BatValue $root 'settings.bat' 'PORT_GAMEFILES'), (Join-Path $root 'gamefiles')) {
        if ($g) { return [IO.Path]::Combine($root, $g, 'PS3_GAME\USRDIR\game.psarc') }
    }
}

function Get-GameArchive([string]$root) {
    $a = Get-GamePath $root
    if (-not (Test-Path -LiteralPath $a)) { Stop-Install "Не найден файл игры: $a`nСначала установите порт и запустите игру хотя бы один раз." }
    return $a
}

function Enter-Setup {
    $script:one = New-Object Threading.Mutex($false, 'Local\RFOM_Russian_Setup')
    if (-not $script:one.WaitOne(0)) { Stop-Install 'Установка или удаление перевода уже идёт в другом окне. Дождитесь его окончания.' }
}

function Test-Ours([string]$dir) { Test-Path -LiteralPath (Join-Path $dir 'USRDIR\copy.ok') }

function Move-Folder([string]$from, [string]$to) {                          # an open window or a virus scanner may hold a file for a while
    for ($i = 1; ; $i++) { try { [IO.Directory]::Move($from, $to); return } catch { if ($i -ge 20) { throw }; Start-Sleep -Milliseconds 500 } }
}

function Assert-Closed([string]$root) {
    $in = $root.TrimEnd('\') + '\'
    $p = @(Get-Process ResistanceFoM, ResistanceFoMGame, RFoMSwitch, Launcher -ErrorAction SilentlyContinue | Where-Object { -not $_.Path -or $_.Path.StartsWith($in, 'OrdinalIgnoreCase') })
    if ($p | Where-Object { $_.Name -ne 'Launcher' }) { Stop-Install 'Игра запущена. Закройте её и попробуйте ещё раз.' }
    if ($p | Where-Object { $_.Name -eq 'Launcher' -and $_.Path }) { Stop-Install 'Открыта программа запуска порта (Launcher). Закройте её и попробуйте ещё раз.' }
}

function Set-Mods([string]$root, [string]$value) {
    foreach ($f in @(@('settings.ini', '(?m)^mods=[^\r\n]*', "mods=$value"), @('settings.bat', '(?im)^\s*set "RFOM_MODS=[^"\r\n]*"', "set `"RFOM_MODS=$value`""))) {
        $p = Join-Path $root $f[0]; if (-not (Test-Path -LiteralPath $p)) { continue }
        $t = [IO.File]::ReadAllText($p, $latin); $r = New-Object regex $f[1]
        if ($r.IsMatch($t)) { $n = $r.Replace($t, $f[2]) } else { $n = $t.TrimEnd("`r", "`n") + "`r`n" + $f[2] + "`r`n" }
        if ($n -ne $t) { [IO.File]::WriteAllText($p, $n, $latin) }
    }
}

function Import-Patcher([string]$root) {     # the compiler cannot write to a TEMP path with letters outside the system code page: then other folders are tried
    $src = [IO.File]::ReadAllText((Join-Path $PSScriptRoot 'perevod.cs'), [Text.Encoding]::UTF8); $tmp = $env:TMP; $temp = $env:TEMP
    try {
        foreach ($d in $temp, $root, "$env:SystemRoot\Temp") {
            $env:TMP = $env:TEMP = $d
            try { Add-Type -TypeDefinition $src -Language CSharp; return } catch { $err = $_ }
        }
        throw $err
    } finally { $env:TMP = $tmp; $env:TEMP = $temp }
}

function Get-Reason($e) { $x = $e.Exception; while ($x.InnerException) { $x = $x.InnerException }; return $x.Message }

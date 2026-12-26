# Установка: ставит перевод в mods\Russian. Файлы игры не изменяются. Параметр -Root <папка порта> нужен, только если папка не находится сама.
param([string]$Root)
. (Join-Path $PSScriptRoot 'common.ps1')
try {
    Write-Host 'Русский перевод Resistance: Fall of Man (ПК-порт)' -ForegroundColor Cyan
    $root = Find-Port $Root; Write-Host "Папка порта: $root"
    Assert-Closed $root; Enter-Setup
    if (-not (Test-Path -LiteralPath (Join-Path $root 'settings.ini')) -or -not (Test-Path -LiteralPath (Join-Path $root 'settings.bat'))) { Stop-Install 'Нет файлов настроек порта. Запустите игру один раз через Launcher, закройте её и повторите установку.' }
    $m = [regex]::Match([IO.File]::ReadAllText((Join-Path $root 'settings.ini'), $latin), '(?m)^mods=([^\r\n]*)').Groups[1].Value.Trim()
    if ($m -and $m -notin '0', '1', 'on', 'off') { Stop-Install "В настройках порта указана своя папка модов: $m`nУстановщик её не меняет. Включите в Launcher обычную папку модов (Mods folder - On) и повторите установку." }
    $game = Get-GameArchive $root; $bin = Join-Path $PSScriptRoot 'perevod.bin'
    $mods = Join-Path $root 'mods'; $done = Join-Path $mods 'Russian'; $new = Join-Path $mods '_Russian_new'; $usr = Join-Path $new 'USRDIR'
    Import-Patcher $root; [RusPatch]::Check($game, $bin)
    New-Item -ItemType Directory -Force $mods | Out-Null
    if ((Test-Path -LiteralPath (Join-Path $done 'USRDIR\copy.ok')) -and -not (Test-Path -LiteralPath $new)) { Move-Folder $done $new; Get-ChildItem -LiteralPath $new -Recurse -File | ForEach-Object { $_.IsReadOnly = $false } }     # update: the big copy is used again
    if (-not (Test-Path -LiteralPath (Join-Path $usr 'copy.ok'))) {
        if (Test-Path -LiteralPath $new) { Remove-Item -LiteralPath $new -Recurse -Force }
        $free = (New-Object IO.DriveInfo ([IO.Path]::GetPathRoot($root))).AvailableFreeSpace; $need = (Get-Item -LiteralPath $game).Length + 500MB
        if ($free -lt $need) { Stop-Install ("Не хватает места на диске: нужно {0:N1} ГБ, свободно {1:N1} ГБ." -f ($need / 1GB), ($free / 1GB)) }
        Write-Host 'Копирую архив игры (6,6 ГБ), это займёт от минуты до нескольких минут...'
    }
    New-Item -ItemType Directory -Force $usr | Out-Null
    $show = [Action[int]] { param($p) Write-Progress -Activity 'Копирование архива игры' -Status "$p %" -PercentComplete $p }
    $n = [RusPatch]::Build($game, $bin, $usr, $show); Write-Progress -Activity 'Копирование архива игры' -Completed
    Assert-Closed $root
    $old = Join-Path $mods '_Russian_old'; for ($i = 2; Test-Path -LiteralPath $old; $i++) { $old = Join-Path $mods "_Russian_old$i" }
    if (Test-Path -LiteralPath $done) { Move-Folder $done $old }
    try { Move-Folder $new $done } catch { if (Test-Path -LiteralPath $old) { [IO.Directory]::Move($old, $done) }; throw }
    if (Test-Path -LiteralPath $old) {
        if (Test-Ours $old) { Remove-Item -LiteralPath $old -Recurse -Force }
        else { Write-Host "В папке mods\Russian была другая модификация. Она не удалена, а переименована: $old" -ForegroundColor Yellow }
    }
    $keep = Join-Path $PSScriptRoot 'backup'; New-Item -ItemType Directory -Force $keep | Out-Null
    foreach ($f in 'settings.ini', 'settings.bat') { if (-not (Test-Path -LiteralPath (Join-Path $keep $f))) { Copy-Item -LiteralPath (Join-Path $root $f) -Destination $keep } }
    Set-Mods $root '1'
    $o = Join-Path $mods 'order.txt'          # "-Russian" there = switched off in the Launcher's list of mods
    if (Test-Path -LiteralPath $o) { $t = [IO.File]::ReadAllText($o, $latin); $r = [regex]::Replace($t, '(?im)^[ \t]*-[ \t]*Russian(?=[ \t]*\r?$)', 'Russian'); if ($r -ne $t) { [IO.File]::WriteAllText($o, $r, $latin) } }
    Write-Host ''
    Write-Host "Готово! Перевод $([RusPatch]::Version) установлен и проверен, файлов: $n." -ForegroundColor Green
    Write-Host 'ВАЖНО: субтитры в игре по умолчанию выключены.' -ForegroundColor Yellow
    Write-Host 'Включите их: НАСТРОЙКИ > ЗВУК И ВИДЕО > СУБТИТРЫ > ВКЛ.' -ForegroundColor Yellow
    $u = Get-BatValue $root 'user.bat' 'RFOM_MODS'
    if ($u -and $u -notin '1', 'on') { Write-Host "ВАЖНО: в файле user.bat стоит RFOM_MODS=$u, поэтому перевод не включится. Уберите эту строку." -ForegroundColor Yellow }
    $l = [regex]::Match([IO.File]::ReadAllText((Join-Path $root 'settings.ini'), $latin), '(?m)^language=([^\r\n]*)').Groups[1].Value.Trim(); if (-not $l) { $l = [Globalization.CultureInfo]::CurrentUICulture.TwoLetterISOLanguageName }
    if ($l -in 'fr', 'de', 'it', 'es', 'nl', 'pt', 'ja', 'ko') { Write-Host "ВАЖНО: язык игры сейчас не английский ($l), а перевод заменяет английский текст. Поставьте в Launcher: Game language - English." -ForegroundColor Yellow }
} catch {
    if ($new -and (Test-Path -LiteralPath $new) -and -not (Test-Path -LiteralPath (Join-Path $usr 'copy.ok'))) { Remove-Item -LiteralPath $new -Recurse -Force -ErrorAction SilentlyContinue }
    $x = $_.Exception; while ($x.InnerException) { $x = $x.InnerException }; $tip = ''
    if ($x -is [UnauthorizedAccessException]) { $tip = "`nНет прав на запись в папку порта. Нажмите на УСТАНОВИТЬ.bat правой кнопкой - «Запуск от имени администратора», или перенесите порт из Program Files." }
    if ($usr -and (Test-Path -LiteralPath (Join-Path $usr 'copy.ok'))) { $tip += "`nПеревод сейчас не включён. Закройте окна с папкой mods и запустите установку ещё раз: копировать архив заново не придётся." }
    Stop-Install ("Установка не удалась: " + $x.Message + "`nФайлы игры не изменены." + $tip)
}

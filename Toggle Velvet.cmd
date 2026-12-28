@echo off
setlocal
title Velvet for mpv
"%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe" -NoLogo -NoProfile -Command ^
  "$ErrorActionPreference='Stop';" ^
  "$dir=Join-Path $env:APPDATA 'mpv';" ^
  "$files=@('mpv.conf','input.conf','scripts\velvet.lua');" ^
  "$markers=@('# Velvet for mpv on Windows','# Velvet | keyboard controls','-- Velvet | a compact');" ^
  "if (-not (Test-Path -LiteralPath $dir -PathType Container)) {throw 'The mpv configuration folder is missing.'};" ^
  "foreach ($d in @($dir,(Join-Path $dir 'scripts'))) {if ((Get-Item -LiteralPath $d -Force).Attributes -band [IO.FileAttributes]::ReparsePoint) {throw 'Linked folders are not supported.'}};" ^
  "$off='.velvet-disabled';$enabled=Test-Path -LiteralPath (Join-Path $dir 'scripts\velvet.lua');" ^
  "$src='';$dst=$off;if (-not $enabled) {$src=$off;$dst=''};" ^
  "$steps=@();for ($i=0;$i -lt $files.Count;$i++) {" ^
  "  $file=Join-Path $dir $files[$i];$from=$file+$src;$to=$file+$dst;" ^
  "  if ((Test-Path -LiteralPath $to) -or -not (Test-Path -LiteralPath $from -PathType Leaf)) {throw 'A file is missing or would be overwritten. No changes made.'};" ^
  "  if (-not (Get-Content -LiteralPath $from -TotalCount 1).StartsWith($markers[$i])) {throw 'A configuration file does not belong to Velvet. No changes made.'};" ^
  "  $steps+=@{Source=$from;Target=$to}" ^
  "};$done=0;try {foreach ($step in $steps) {Rename-Item -LiteralPath $step.Source -NewName ([IO.Path]::GetFileName($step.Target));$done++}}" ^
  "catch {while ($done -gt 0) {$done--;$step=$steps[$done];Rename-Item -LiteralPath $step.Target -NewName ([IO.Path]::GetFileName($step.Source))};throw};" ^
  "if ($enabled) {Write-Host 'Velvet disabled. Your settings are preserved. Run this file again to enable Velvet.'} else {Write-Host 'Velvet enabled.'};Write-Host 'Reopen mpv to apply the change.'"
echo.
pause
endlocal

@echo off
cd /d "%~dp0"
set "OUT=Z:\training_polygon\content\dota_addons\training_polygon\panorama\images\custom_game\posters"
set "CSS=Z:\training_polygon\content\dota_addons\training_polygon\panorama\styles\custom_game\posters.css"

if not exist "%OUT%" mkdir "%OUT%"
type nul > "%CSS%"

for %%f in (*.webm) do call :make "%%~nf"
echo Done.
pause
exit /b

:make
ffmpeg -y -loglevel error -i "%~1.webm" -frames:v 1 "%OUT%\%~1.png"
>>"%CSS%" echo .preload_%~1 { background-image: url("file://{images}/custom_game/posters/%~1.png"); }
exit /b
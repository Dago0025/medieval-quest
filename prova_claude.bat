@echo off
rem Prova dal vivo dell'IA con Claude (ADR-202): 2 anni sulla mappa vera, con le direttive di Claude stampate e salvate
rem in tests\esito_claude.txt. Usa la chiave di %APPDATA%\Godot\app_userdata\MTW Remake\claude.cfg. Costa qualche centesimo.
setlocal
cd /d "%~dp0"
if not exist "godot_path.txt" (
  echo Manca godot_path.txt: esegui prima run_tests.bat, che trova Godot e ne ricorda il percorso.
  pause
  exit /b 1
)
set /p GODOT=<"godot_path.txt"
echo Aggiorno il progetto, attendi qualche secondo...
"%GODOT%" --headless --path "%~dp0." --import >nul 2>&1
echo Chiedo le direttive a Claude per due anni di partita (1-2 minuti)...
"%GODOT%" --headless --path "%~dp0." --script res://tests/bench/prova_claude.gd -- giocatore=FN_FRENCH anni=2 > "tests\esito_claude.txt" 2>&1
findstr /v /c:"   at:" /c:"GDScript backtrace" "tests\esito_claude.txt"
echo.
echo Risultato salvato in tests\esito_claude.txt
pause

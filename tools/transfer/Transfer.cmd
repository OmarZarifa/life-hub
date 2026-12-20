@echo off
setlocal
cd /d "%~dp0"
echo Save your work. Open each app once and force-stop both before copying.
echo This copies lists and saved recordings from LifeHub Voice to LifeHub 0.4.
echo Your old files are kept. No session tokens are transferred.
if not exist ".\adb.exe" (
  echo Place Transfer.cmd and transfer.sh beside adb.exe in Android platform-tools.
  pause
  exit /b 1
)
if not exist ".\transfer.sh" exit /b 1
pause
".\adb.exe" -d shell -T sh < ".\transfer.sh"
if errorlevel 1 echo Transfer not completed. Check USB debugging and the message above.
echo Turn USB debugging off again when finished.
pause

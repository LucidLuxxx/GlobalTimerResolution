@echo off
setlocal
title Timer Resolution Optimizer

:: ---- Admin check ----
net session >nul 2>&1
if errorlevel 1 (
    echo This script must be run as Administrator.
    echo Right-click the file and choose "Run as administrator".
    pause
    exit /b 1
)

set "DIR=%ProgramData%\TimerRes"
set "PS1=%DIR%\TimerRes.ps1"
set "TASK=TimerResolution0.5ms"

:menu
cls
echo ==========================================
echo   Timer Resolution Optimizer
echo ==========================================
echo   1. Apply optimizations
echo   2. Revert everything to Windows defaults
echo   3. Show current timer resolution
echo   4. Exit
echo ==========================================
choice /c 1234 /n /m "Select an option: "
if errorlevel 4 exit /b 0
if errorlevel 3 goto show
if errorlevel 2 goto revert
if errorlevel 1 goto apply
goto menu

:apply
echo.
if not exist "%DIR%" mkdir "%DIR%"

echo [1/5] Backing up boot configuration...
bcdedit /export "%DIR%\bcd_backup" >nul 2>&1

echo [2/5] Disabling dynamic tick...
bcdedit /set disabledynamictick yes

echo [3/5] Making sure HPET/platform clock is not forced in Windows...
bcdedit /deletevalue useplatformclock >nul 2>&1
bcdedit /deletevalue useplatformtick >nul 2>&1

echo [4/5] Enabling global timer resolution requests (Win10 2004+ / Win11)...
reg add "HKLM\SYSTEM\CurrentControlSet\Control\Session Manager\kernel" /v GlobalTimerResolutionRequests /t REG_DWORD /d 1 /f >nul

echo [5/5] Installing the 0.5 ms timer holder and starting it...
call :writeps
schtasks /create /tn "%TASK%" /tr "powershell.exe -NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File %PS1%" /sc onstart /ru SYSTEM /rl highest /f >nul
schtasks /run /tn "%TASK%" >nul

echo.
echo Done. Restart your PC so the bcdedit changes take effect.
echo The 0.5 ms timer holder is permanent: it runs at every boot as SYSTEM, before you even log in.
echo.
echo Note: To fully disable HPET you also need to turn it off in your BIOS/UEFI if your BIOS/UEFI exposes HPET setting.
pause
goto menu

:revert
echo.
echo Reverting...
schtasks /end /tn "%TASK%" >nul 2>&1
schtasks /delete /tn "%TASK%" /f >nul 2>&1
bcdedit /deletevalue disabledynamictick >nul 2>&1
bcdedit /deletevalue useplatformclock >nul 2>&1
bcdedit /deletevalue useplatformtick >nul 2>&1
reg delete "HKLM\SYSTEM\CurrentControlSet\Control\Session Manager\kernel" /v GlobalTimerResolutionRequests /f >nul 2>&1
del "%PS1%" >nul 2>&1
echo Done. Restart your PC to finish reverting.
pause
goto menu

:show
echo.
powershell.exe -NoProfile -ExecutionPolicy Bypass -Command "$m=Add-Type -MemberDefinition '[DllImport(\"ntdll.dll\")] public static extern int NtQueryTimerResolution(out uint a, out uint b, out uint c);' -Name Q -Namespace W -PassThru; [uint32]$a=0;[uint32]$b=0;[uint32]$c=0; [void][W.Q]::NtQueryTimerResolution([ref]$a,[ref]$b,[ref]$c); 'Coarsest: ' + ($a/10000) + ' ms'; 'Finest supported: ' + ($b/10000) + ' ms'; 'Current: ' + ($c/10000) + ' ms'"
echo.
pause
goto menu

:writeps
> "%PS1%" echo $t = Add-Type -MemberDefinition '[DllImport("ntdll.dll")] public static extern int NtSetTimerResolution(uint d, bool s, out uint c); [DllImport("ntdll.dll")] public static extern int NtQueryTimerResolution(out uint a, out uint b, out uint c);' -Name TR -Namespace W -PassThru
>> "%PS1%" echo [uint32]$min = 0; [uint32]$max = 0; [uint32]$cur = 0
>> "%PS1%" echo [void][W.TR]::NtQueryTimerResolution([ref]$min, [ref]$max, [ref]$cur)
>> "%PS1%" echo # $max is the finest resolution the system supports (5000 = 0.5 ms)
>> "%PS1%" echo [uint32]$set = 0
>> "%PS1%" echo [void][W.TR]::NtSetTimerResolution($max, $true, [ref]$set)
>> "%PS1%" echo while ($true) { Start-Sleep -Seconds 3600 }
exit /b 0

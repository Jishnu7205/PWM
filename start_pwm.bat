@echo off

echo Opening VS Code in WSL...
wsl -d Ubuntu-20.04 bash -ic "cd ~/repo/pwm && code ."

echo Waiting for Rails server on port 3000...

powershell -Command ^
"while (-not (Test-NetConnection 127.0.0.1 -Port 3000 -WarningAction SilentlyContinue).TcpTestSucceeded) { Start-Sleep -Seconds 2 }"

echo Server detected. Opening browser...
s
start http://127.0.0.1:3000/
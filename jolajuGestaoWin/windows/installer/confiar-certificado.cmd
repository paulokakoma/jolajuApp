@echo off
rem Confia no certificado de assinatura da Jolaju neste PC (uma vez por PC).
rem Depois disto, o Windows mostra "Editor: Jolaju" nos instaladores da
rem Jolaju Gestao. Precisa de administrador: o Windows pede confirmacao.

net session >nul 2>&1
if %errorlevel% neq 0 (
  powershell -NoProfile -Command "Start-Process -FilePath '%~f0' -Verb RunAs"
  exit /b
)

certutil -addstore -f Root "%~dp0jolaju-assinatura.cer" || goto erro
certutil -addstore -f TrustedPublisher "%~dp0jolaju-assinatura.cer" || goto erro
echo.
echo Certificado da Jolaju instalado neste PC.
pause
exit /b 0

:erro
echo Nao foi possivel instalar o certificado.
pause
exit /b 1

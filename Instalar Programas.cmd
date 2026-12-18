@echo off
rem Instalador dos programas: mostra a lista, instala ou atualiza o escolhido (ou todos) para a versao mais recente.
rem Dois cliques. Nao precisa de administrador. Usa o mesmo "Instalar <programa>.cmd" que vem no zip de cada programa.
chcp 65001 >nul
title Instalador dos programas
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0motor\instalador.ps1"
if errorlevel 1 pause

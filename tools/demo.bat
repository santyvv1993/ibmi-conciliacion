@echo off
chcp 65001 >nul
mode con cols=104 lines=34
title Motor de conciliacion - IBM i 7.5
cd /d "D:/Proyectos/ibmi-conciliacion"
python tools/demo.py
timeout /t 6 >nul
exit

@echo off
echo ===================================================
echo Starting FamilyCare Backend with PostgreSQL HealthCare...
echo ===================================================
set "JAVA_HOME=C:\Program Files\Java\jdk-21"
set "PATH=%JAVA_HOME%\bin;%PATH%"
set "DB_PASSWORD=1812"
set "REMEMBER_ME_KEY=HealthcareRememberMeSecureKey20261129"
set "JWT_SECRET=9e75e8943b1079b5adf45c84d21526f0f7507e394389e2e63ca5a54ca5a9427d"

cd /d "%~dp0backend"
call mvnw.cmd spring-boot:run
pause

@echo off
echo ========================================
echo   LMS Auto-Fix Script (Windows)
echo ========================================

:: Create directories
mkdir backend\middleware 2>nul
mkdir backend\models 2>nul
mkdir backend\routes 2>nul
mkdir backend\utils 2>nul
mkdir frontend\src\context 2>nul
mkdir frontend\src\hooks 2>nul
mkdir frontend\src\utils 2>nul
echo [OK] Directories ready

:: Write backend/.env
(
echo MONGO_URI=mongodb://localhost:27017/lms
echo PORT=5000
echo JWT_SECRET=lms_super_secret_jwt_key_2024_change_in_production_abc123xyz789
echo GMAIL_USER=your_gmail@gmail.com
echo GMAIL_APP_PASSWORD=your_16_char_app_password
echo FRONTEND_URL=http://localhost:5173
) > backend\.env
echo [OK] backend/.env

echo.
echo [INFO] Run the shell script (apply-fixes.sh) on Linux/Mac for full file writes.
echo [INFO] On Windows, use Git Bash: bash apply-fixes.sh
echo.
echo After setup:
echo   Terminal 1: cd backend ^&^& npm install ^&^& npm start
echo   Terminal 2: cd frontend ^&^& npm install ^&^& npm run dev
echo.
echo Open: http://localhost:5173
echo Login: super_admin@lms.com / ADMIN123
pause

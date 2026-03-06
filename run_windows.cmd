@echo off
setlocal

set "REPO_ROOT=%~dp0"
if "%REPO_ROOT:~-1%"=="\" set "REPO_ROOT=%REPO_ROOT:~0,-1%"

set "SDL_LIB=%REPO_ROOT%\.deps\sdl\extracted\SDL2\SDL2-2.30.12\lib\x64"
set "IMG_LIB=%REPO_ROOT%\.deps\sdl\extracted\SDL2_image\SDL2_image-2.8.8\lib\x64"

if not exist "%SDL_LIB%\SDL2.lib" (
    echo [run_windows.cmd] Missing SDL2.lib at: "%SDL_LIB%"
    exit /b 1
)
if not exist "%IMG_LIB%\SDL2_image.lib" (
    echo [run_windows.cmd] Missing SDL2_image.lib at: "%IMG_LIB%"
    exit /b 1
)

set "LIB=%SDL_LIB%;%IMG_LIB%;%LIB%"
set "PATH=%SDL_LIB%;%IMG_LIB%;%PATH%"

if "%~1"=="" (
    set "CARGO_ARGS=run -p animal_chess"
) else (
    set "CARGO_ARGS=%*"
)

pushd "%REPO_ROOT%" >nul || exit /b 1
echo [run_windows.cmd] cargo %CARGO_ARGS%
cargo %CARGO_ARGS%
set "EXIT_CODE=%ERRORLEVEL%"
popd >nul

exit /b %EXIT_CODE%

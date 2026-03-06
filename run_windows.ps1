$ErrorActionPreference = "Stop"

$repoRoot = Split-Path -Parent $MyInvocation.MyCommand.Path
$sdlLib = Join-Path $repoRoot ".deps\sdl\extracted\SDL2\SDL2-2.30.12\lib\x64"
$imgLib = Join-Path $repoRoot ".deps\sdl\extracted\SDL2_image\SDL2_image-2.8.8\lib\x64"

if (-not (Test-Path (Join-Path $sdlLib "SDL2.lib"))) {
    Write-Error "Missing SDL2.lib at: $sdlLib`nDownload/extract SDL2 VC dev package first."
}
if (-not (Test-Path (Join-Path $imgLib "SDL2_image.lib"))) {
    Write-Error "Missing SDL2_image.lib at: $imgLib`nDownload/extract SDL2_image VC dev package first."
}

$libPrefix = "$sdlLib;$imgLib"
$env:LIB = if ($env:LIB) { "$libPrefix;$env:LIB" } else { $libPrefix }
$env:PATH = "$libPrefix;$env:PATH"

$cargoArgs = @($MyInvocation.UnboundArguments)
if (-not $cargoArgs -or $cargoArgs.Count -eq 0) {
    $cargoArgs = @("run", "-p", "animal_chess")
}

Push-Location $repoRoot
try {
    Write-Host "[run_windows.ps1] cargo $($cargoArgs -join ' ')"
    & cargo @cargoArgs
    if ($LASTEXITCODE -ne 0) {
        exit $LASTEXITCODE
    }
}
finally {
    Pop-Location
}

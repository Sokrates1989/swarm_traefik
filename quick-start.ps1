# quick-start.ps1
# Quick start tool for swarm-traefik

$ErrorActionPreference = "Stop"

$scriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$setupDir = Join-Path $scriptDir "setup"
$moduleDir = Join-Path $setupDir "modules"

Import-Module "$moduleDir\docker_helpers.ps1" -Force
Import-Module "$moduleDir\config_builder.ps1" -Force
Import-Module "$moduleDir\deploy-stack.ps1" -Force
Import-Module "$moduleDir\menu_handlers.ps1" -Force

Write-Host "Swarm Traefik - Quick Start" -ForegroundColor Cyan
Write-Host "============================" -ForegroundColor Cyan
Write-Host ""

if (-not (Test-DockerSwarm)) {
    exit 1
}
Write-Host ""

if (-not (Test-DockerCompose)) {
    exit 1
}
Write-Host ""

if (-not (Ensure-EnvFile -EnvFile ".env" -TemplateFile ".env.template")) {
    exit 1
}
Write-Host ""

Show-MainMenu

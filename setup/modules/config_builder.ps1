function Ensure-EnvFile {
    <#
    .SYNOPSIS
    Ensures a .env file exists. If missing, offers to create it from .env.template.

    .OUTPUTS
    System.Boolean
    #>
    param(
        [string]$EnvFile = ".env",
        [string]$TemplateFile = ".env.template"
    )

    if (Test-Path $EnvFile) {
        Write-Host "✅ $EnvFile exists" -ForegroundColor Green
        return $true
    }

    if (-not (Test-Path $TemplateFile)) {
        Write-Host "[ERROR] Template file not found: $TemplateFile" -ForegroundColor Red
        return $false
    }

    $create = Read-Host "Create $EnvFile from $TemplateFile? (Y/n)"
    if ($create -match '^[Nn]$') {
        Write-Host "[ERROR] Cannot continue without $EnvFile" -ForegroundColor Red
        return $false
    }

    Copy-Item $TemplateFile $EnvFile -Force
    Write-Host "✅ Created $EnvFile from template" -ForegroundColor Green
    return $true
}

function Ensure-LetsEncryptFiles {
    <#
    .SYNOPSIS
    Ensures letsencrypt/acme.json exists.

    .OUTPUTS
    System.Boolean
    #>
    $dir = "letsencrypt"
    $file = Join-Path $dir "acme.json"

    if (Test-Path $file) {
        Write-Host "✅ $file exists" -ForegroundColor Green
        return $true
    }

    $create = Read-Host "Create $file now? (Y/n)"
    if ($create -match '^[Nn]$') {
        return $false
    }

    New-Item -ItemType Directory -Path $dir -Force | Out-Null
    "{}" | Set-Content -Path $file -Encoding utf8

    Write-Host "✅ Created $file" -ForegroundColor Green
    return $true
}

Export-ModuleMember -Function Ensure-EnvFile, Ensure-LetsEncryptFiles

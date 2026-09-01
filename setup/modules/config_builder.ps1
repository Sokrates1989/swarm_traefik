Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

function Test-NonWindowsPlatform {
    <# Returns true only for PowerShell Core running on a non-Windows host. #>
    return $PSVersionTable.PSEdition -eq "Core" -and -not $IsWindows
}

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
    if (Test-NonWindowsPlatform) {
        & chmod 600 -- $EnvFile
    }
    Write-Host "✅ Created $EnvFile from template" -ForegroundColor Green
    return $true
}

function Get-DotEnvValue {
    <#
    .SYNOPSIS
    Reads one simple KEY=VALUE entry without executing the dotenv file.

    .PARAMETER Key
    Name of the dotenv setting to read.

    .PARAMETER EnvFile
    Dotenv file containing the setting.

    .OUTPUTS
    System.String
    #>
    param(
        [Parameter(Mandatory)]
        [string]$Key,

        [string]$EnvFile = ".env"
    )

    $escapedKey = [Regex]::Escape($Key)
    $matchingLine = Get-Content -LiteralPath $EnvFile |
        Where-Object { $_ -match "^${escapedKey}=" } |
        Select-Object -Last 1

    if ($null -eq $matchingLine) {
        return ""
    }

    $value = $matchingLine.Substring($matchingLine.IndexOf("=") + 1).Trim()
    return $value.Trim('"').Trim("'")
}

function Ensure-LetsEncryptFiles {
    <#
    .SYNOPSIS
    Ensures acme.json exists beneath the configured ROOT_PATH_CONFIG.

    .PARAMETER EnvFile
    Dotenv file containing the absolute ROOT_PATH_CONFIG setting.

    .OUTPUTS
    System.Boolean
    #>
    param(
        [string]$EnvFile = ".env"
    )

    if (-not (Test-Path -LiteralPath $EnvFile -PathType Leaf)) {
        Write-Host "[ERROR] Environment file not found: $EnvFile" -ForegroundColor Red
        return $false
    }

    $rootPath = Get-DotEnvValue -Key "ROOT_PATH_CONFIG" -EnvFile $EnvFile
    if ([string]::IsNullOrWhiteSpace($rootPath) -or
        -not [System.IO.Path]::IsPathRooted($rootPath) -or
        [System.IO.Path]::GetFullPath($rootPath) -eq [System.IO.Path]::GetPathRoot($rootPath)) {
        Write-Host "[ERROR] ROOT_PATH_CONFIG must be an absolute non-root path in $EnvFile" -ForegroundColor Red
        return $false
    }

    $dir = Join-Path $rootPath "letsencrypt"
    $file = Join-Path $dir "acme.json"

    if (Test-Path -LiteralPath $file -PathType Leaf) {
        if (Test-NonWindowsPlatform) {
            & chmod 600 -- $file
        }
        Write-Host "✅ $file exists" -ForegroundColor Green
        return $true
    }

    $create = Read-Host "Create $file now? (Y/n)"
    if ($create -match '^[Nn]$') {
        return $false
    }

    New-Item -ItemType Directory -Path $dir -Force | Out-Null
    "{}" | Set-Content -LiteralPath $file -Encoding utf8NoBOM
    if (Test-NonWindowsPlatform) {
        & chmod 600 -- $file
    }

    Write-Host "✅ Created $file" -ForegroundColor Green
    return $true
}

Export-ModuleMember -Function Ensure-EnvFile, Get-DotEnvValue, Ensure-LetsEncryptFiles

function Import-DeployEnvFile {
    <#
    .SYNOPSIS
    Loads deploy variables from a dotenv file into the current PowerShell process.

    .DESCRIPTION
    Docker Compose prefers process environment variables over values from --env-file.
    Loading .env into the process immediately before rendering ensures repository
    deploy values such as DATA_ROOT and STACK_NAME override stale shell variables.

    .OUTPUTS
    System.Void
    #>
    param([string]$EnvFile = ".env")

    if (-not (Test-Path $EnvFile)) { return }

    Write-Host "Loading deploy variables from $EnvFile" -ForegroundColor Cyan
    Get-Content $EnvFile | ForEach-Object {
        $line = $_.Trim()
        if ([string]::IsNullOrWhiteSpace($line)) { return }
        if ($line.StartsWith("#")) { return }

        $pair = $line -split "=", 2
        if ($pair.Length -ne 2) { return }

        $name = $pair[0].Trim()
        $value = $pair[1].Trim().Trim('"').Trim("'")
        if ($name -match '^[A-Za-z_][A-Za-z0-9_]*$') {
            Set-Item -Path "Env:$name" -Value $value | Out-Null
        }
    }
}
function Invoke-StackDeploy {
    <#
    .SYNOPSIS
    Deploys a Docker Swarm stack from the given compose file.

    .DESCRIPTION
    Renders the compose file via docker-compose/docker compose config (env substitution), then deploys
    the rendered config via docker stack deploy.

    .OUTPUTS
    System.Boolean
    #>
    param(
        [Parameter(Mandatory=$true)][string]$StackName,
        [Parameter(Mandatory=$true)][string]$StackFile,
        [string]$EnvFile = ".env"
    )

    if (-not (Test-Path $StackFile)) {
        Write-Host "[ERROR] Stack file not found: $StackFile" -ForegroundColor Red
        return $false
    }

    Import-DeployEnvFile -EnvFile $EnvFile

    $tempConfig = ".stack-deploy-temp.yml"
    $renderExit = 1

    if (Get-Command docker-compose -ErrorAction SilentlyContinue) {
        $composeSupportsEnvFile = $false
        try {
            $helpText = docker-compose --help 2>$null
            if ($helpText -match '--env-file') { $composeSupportsEnvFile = $true }
        } catch {
        }

        if ((Test-Path $EnvFile) -and $composeSupportsEnvFile) {
            docker-compose -f $StackFile --env-file $EnvFile config | Out-File -FilePath $tempConfig -Encoding utf8
        } else {
            docker-compose -f $StackFile config | Out-File -FilePath $tempConfig -Encoding utf8
        }
        $renderExit = $LASTEXITCODE
    } else {
        docker compose version 2>$null
        if ($LASTEXITCODE -ne 0) {
            Write-Host "[ERROR] Neither docker-compose nor 'docker compose' is available" -ForegroundColor Red
            return $false
        }

        if (Test-Path $EnvFile) {
            docker compose -f $StackFile --env-file $EnvFile config | Out-File -FilePath $tempConfig -Encoding utf8
        } else {
            docker compose -f $StackFile config | Out-File -FilePath $tempConfig -Encoding utf8
        }
        $renderExit = $LASTEXITCODE
    }

    if ($renderExit -ne 0) {
        Write-Host "[ERROR] Failed to render compose config" -ForegroundColor Red
        Remove-Item $tempConfig -ErrorAction SilentlyContinue
        return $false
    }

    docker stack deploy -c $tempConfig $StackName
    Remove-Item $tempConfig -ErrorAction SilentlyContinue

    return ($LASTEXITCODE -eq 0)
}

function Remove-Stack {
    <#
    .SYNOPSIS
    Removes a deployed Docker Swarm stack.

    .OUTPUTS
    System.Boolean
    #>
    param([Parameter(Mandatory=$true)][string]$StackName)

    $confirm = Read-Host "Remove stack '$StackName'? (y/N)"
    if ($confirm -notmatch '^[Yy]$') {
        return $true
    }

    docker stack rm $StackName
    return ($LASTEXITCODE -eq 0)
}

Export-ModuleMember -Function Invoke-StackDeploy, Remove-Stack

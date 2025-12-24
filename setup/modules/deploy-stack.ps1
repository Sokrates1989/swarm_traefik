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

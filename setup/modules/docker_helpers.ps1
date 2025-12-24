function Test-DockerSwarm {
    <#
    .SYNOPSIS
    Checks that Docker is available and that Docker Swarm is active.

    .OUTPUTS
    System.Boolean
    #>
    try {
        $state = docker info --format '{{.Swarm.LocalNodeState}}' 2>$null
        if ($LASTEXITCODE -ne 0) {
            Write-Host "[ERROR] Docker is not available or not running." -ForegroundColor Red
            return $false
        }

        if (-not $state -or ($state.Trim() -ne "active")) {
            Write-Host "[ERROR] Docker Swarm is not active." -ForegroundColor Red
            Write-Host "Initialize with: docker swarm init" -ForegroundColor Yellow
            return $false
        }

        Write-Host "✅ Docker Swarm is active" -ForegroundColor Green
        return $true
    } catch {
        Write-Host "[ERROR] Docker Swarm check failed: $($_.Exception.Message)" -ForegroundColor Red
        return $false
    }
}

function Test-DockerCompose {
    <#
    .SYNOPSIS
    Checks that Docker Compose is available (docker-compose or docker compose).

    .OUTPUTS
    System.Boolean
    #>
    try {
        if (Get-Command docker-compose -ErrorAction SilentlyContinue) {
            $null = docker-compose --version 2>$null
            return ($LASTEXITCODE -eq 0)
        }

        $null = docker compose version 2>$null
        return ($LASTEXITCODE -eq 0)
    } catch {
        Write-Host "[ERROR] Docker Compose check failed: $($_.Exception.Message)" -ForegroundColor Red
        return $false
    }
}

Export-ModuleMember -Function Test-DockerSwarm, Test-DockerCompose

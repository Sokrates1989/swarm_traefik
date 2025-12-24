function Show-MainMenu {
    <#
    .SYNOPSIS
    Main interactive menu loop.
    #>
    $stackName = "traefik"

    while ($true) {
        Write-Host "Choose an option:" -ForegroundColor Yellow
        Write-Host "1) Deploy (HTTPS)" -ForegroundColor Gray
        Write-Host "2) Deploy (HTTP only)" -ForegroundColor Gray
        Write-Host "3) Show stack status" -ForegroundColor Gray
        Write-Host "4) View service logs" -ForegroundColor Gray
        Write-Host "5) Remove stack" -ForegroundColor Gray
        Write-Host "6) Ensure letsencrypt/acme.json" -ForegroundColor Gray
        Write-Host "7) Ensure overlay network 'traefik' exists" -ForegroundColor Gray
        Write-Host "8) Exit" -ForegroundColor Gray
        Write-Host ""

        $choice = Read-Host "Your choice (1-8)"

        switch ($choice) {
            "1" {
                Ensure-LetsEncryptFiles | Out-Null
                Invoke-StackDeploy -StackName $stackName -StackFile "config-stack.yml" -EnvFile ".env" | Out-Null
            }
            "2" {
                Invoke-StackDeploy -StackName $stackName -StackFile "config-stack-no-https.yaml" -EnvFile ".env" | Out-Null
            }
            "3" {
                docker stack services $stackName 2>$null
            }
            "4" {
                Write-Host "Service Logs" -ForegroundColor Cyan
                Write-Host "1) traefik" -ForegroundColor Gray
                Write-Host "2) catapp" -ForegroundColor Gray
                Write-Host "3) catapp_subdomain" -ForegroundColor Gray
                Write-Host "4) All (tail)" -ForegroundColor Gray
                Write-Host "5) Back" -ForegroundColor Gray
                $logChoice = Read-Host "Select (1-5)"

                switch ($logChoice) {
                    "1" { docker service logs -f "${stackName}_traefik" }
                    "2" { docker service logs -f "${stackName}_catapp" }
                    "3" { docker service logs -f "${stackName}_catapp_subdomain" }
                    "4" {
                        $services = docker service ls --filter "label=com.docker.stack.namespace=$stackName" --format "{{.Name}}" 2>$null
                        if (-not $services) {
                            Write-Host "No services found for stack: $stackName" -ForegroundColor Yellow
                        } else {
                            foreach ($svc in $services) {
                                Write-Host "" 
                                Write-Host "===== $svc =====" -ForegroundColor Cyan
                                docker service logs --tail 50 $svc 2>$null
                            }
                        }
                    }
                    Default { }
                }
            }
            "5" {
                Remove-Stack -StackName $stackName | Out-Null
            }
            "6" {
                Ensure-LetsEncryptFiles | Out-Null
            }
            "7" {
                docker network inspect traefik 2>$null
                if ($LASTEXITCODE -eq 0) {
                    Write-Host "✅ Network 'traefik' exists" -ForegroundColor Green
                } else {
                    $create = Read-Host "Create overlay network 'traefik' now? (Y/n)"
                    if ($create -notmatch '^[Nn]$') {
                        docker network create --driver overlay traefik
                    }
                }
            }
            "8" {
                Write-Host "Goodbye!" -ForegroundColor Cyan
                exit 0
            }
            Default {
                Write-Host "Invalid choice" -ForegroundColor Red
            }
        }

        Write-Host ""
    }
}

Export-ModuleMember -Function Show-MainMenu

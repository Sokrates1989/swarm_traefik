<#
.SYNOPSIS
Forwards arguments and exit status to the shared Bash wizard on the manager.
Requires Bash and Docker in the same environment.
#>
$ErrorActionPreference = 'Stop'
Push-Location -LiteralPath $PSScriptRoot
try {
    & bash ./quick-start.sh @args
    $code = $LASTEXITCODE
} finally {
    Pop-Location
}
exit $code

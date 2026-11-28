$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
$root = $PSScriptRoot
$cache = Join-Path $root '.clients'
function Ask([string]$label, [string]$default, [string]$pattern) {
    $value = Read-Host "$label [$default]"
    if (-not $value) { $value = $default }
    if ($value -notmatch $pattern) { throw "Valor invalido: $label" }
    return $value
}
function Find-Client([string]$name) {
    $cmd = Get-Command $name -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($cmd) { return $cmd.Source }
    $paths = @($cache, "$env:ProgramFiles\PostgreSQL", "$env:SystemDrive\oracle", "$env:SystemDrive\app", "$env:SystemDrive\oraclexe", "$env:ProgramFiles\Oracle", "$env:USERPROFILE\app")
    if ($env:ORACLE_HOME) { $paths += $env:ORACLE_HOME }
    foreach ($path in $paths) {
        if (Test-Path -LiteralPath $path) {
            $file = Get-ChildItem -LiteralPath $path -Filter $name -File -Recurse -ErrorAction SilentlyContinue | Select-Object -First 1
            if ($file) { return $file.FullName }
        }
    }
}
function Expand-Verified([string]$url, [string]$sha, [string]$destination) {
    $zip = Join-Path $cache ([IO.Path]::GetFileName($url))
    try {
        Write-Host "Descargando $url"
        Invoke-WebRequest -UseBasicParsing -Uri $url -OutFile $zip
        if ((Get-FileHash -Algorithm SHA256 -LiteralPath $zip).Hash -ne $sha) { throw 'SHA256 incorrecto; descarga rechazada.' }
        Expand-Archive -LiteralPath $zip -DestinationPath $destination -Force
    } finally { Remove-Item -LiteralPath $zip -Force -ErrorAction SilentlyContinue }
}
function Get-Client([string]$engine) {
    $name = if ($engine -eq '1') { 'psql.exe' } else { 'sqlplus.exe' }
    $found = Find-Client $name
    if ($found) { return $found }
    if (-not [Environment]::Is64BitOperatingSystem -or $env:PROCESSOR_ARCHITECTURE -eq 'ARM64') { throw 'Descarga automatica disponible para Windows x64.' }
    Write-Host 'No se encontro el cliente. Se descargaran binarios del proveedor, sin instalar el servidor.'
    if ($engine -eq '2') { Write-Host 'Licencia Oracle: https://www.oracle.com/downloads/licenses/instant-client-lic.html' }
    if ((Read-Host 'Acepta la descarga y las condiciones del proveedor? [SI/NO]') -ne 'SI') { throw 'Descarga cancelada.' }
    New-Item -ItemType Directory -Path $cache -Force | Out-Null
    $destination = Join-Path $cache ([guid]::NewGuid().ToString())
    try {
        if ($engine -eq '1') {
            Expand-Verified 'https://get.enterprisedb.com/postgresql/postgresql-18.7-2-windows-x64-binaries.zip' '74f3740a2e7844118857f297c2067d226f8f2b0652de96022ce54bb27cd60a79' $destination
        } else {
            $base = 'https://download.oracle.com/otn_software/nt/instantclient/2326400'
            Expand-Verified "$base/instantclient-basiclite-windows.x64-23.26.4.0.0.zip" '7586c02a2926f619a0b16a9ae32e85bb3605798aa177155b065fffb48a1ee0b8' $destination
            Expand-Verified "$base/instantclient-sqlplus-windows.x64-23.26.4.0.0.zip" 'e3600a5a56cf174232731f0874cf9f9cb4a6b0334a68fae9b585dc40ab244b05' $destination
        }
        $file = Get-ChildItem -LiteralPath $destination -Recurse -File -Filter $name | Select-Object -First 1
        if (-not $file) { throw 'El paquete no contiene el cliente esperado.' }
        return $file.FullName
    } catch { Remove-Item -LiteralPath $destination -Recurse -Force -ErrorAction SilentlyContinue; throw }
}
try {
    Write-Host "DUAL DB INVENTORY SYSTEM`n1. PostgreSQL`n2. Oracle`n0. Salir"
    $engine = Read-Host 'Motor'
    if ($engine -eq '0') { exit 0 }
    if ($engine -notin @('1','2')) { throw 'Motor invalido.' }
    $client = Get-Client $engine
    Write-Host "Cliente: $client"
    $env:Path = "$(Split-Path $client);$env:Path"
    $server = Ask 'Host' 'localhost' '^[A-Za-z0-9.-]+$'
    Push-Location $root
    try {
        if ($engine -eq '1') {
            $port = Ask 'Puerto' '5432' '^\d{1,5}$'
            $user = Ask 'Administrador PostgreSQL' 'postgres' '^[A-Za-z_][A-Za-z0-9_]*$'
            $adminDb = Ask 'Base administrativa' 'postgres' '^[A-Za-z_][A-Za-z0-9_]*$'
            & $client -X -h $server -p $port -U $user -d $adminDb -f 'database/iniciar_postgres.sql'
        } else {
            $port = Ask 'Puerto' '1521' '^\d{1,5}$'
            $service = Ask 'Servicio PDB' 'FREEPDB1' '^[A-Za-z0-9_.-]+$'
            $user = Ask 'Administrador Oracle' 'system' '^[A-Za-z][A-Za-z0-9_$#]*$'
            $target = "//${server}:${port}/$service"
            & $client -L "$user@$target" '@database/iniciar_oracle.sql' $target
        }
        $code = $LASTEXITCODE
        if ($code -ne 0) { throw "El cliente termino con codigo $code. Revise la salida anterior." }
        Write-Host 'Cliente finalizado. Revise el resultado FIN o el aviso de cancelacion.'
    } finally { Pop-Location }
} catch {
    Write-Host "ERROR: $($_.Exception.Message)" -ForegroundColor Red
    exit 1
}
exit 0

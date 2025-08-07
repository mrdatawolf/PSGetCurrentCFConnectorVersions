param (
    [switch]$More
)

function Load-EnvFile {
    param (
        [string]$envFilePath
    )

    if (-Not (Test-Path $envFilePath)) {
        @"
AUTH_EMAIL=your_email
AUTH_KEY=your_api_key
ACCOUNT_ID=your_account_id
ZONE_ID=your_zone_id
OUTPUT_LOCATION=S:\PBIData\Biztech\CloudFlared_Versions
CURRENT_VERSION=2025.1.0
"@ | Out-File -FilePath $envFilePath -Encoding utf8

        Write-Output "The .env file was not found and has been created with example values. Please update it with your actual credentials."
        exit
    }

    Get-Content $envFilePath | ForEach-Object {
        if ($_ -match "^(.*?)=(.*)$") {
            [System.Environment]::SetEnvironmentVariable($matches[1], $matches[2].Trim())
        }
    }
}

function Check-Login {
    param (
        [string]$authEmail,
        [string]$authKey
    )
    $apiUrl = "https://api.cloudflare.com/client/v4/accounts"
    $headers = @{
        "X-Auth-Email" = $authEmail
        "X-Auth-Key"   = $authKey
        "Content-Type" = "application/json"
    }
    try {
        $response = Invoke-RestMethod -Uri $apiUrl -Method Get -Headers $headers
        if ($response.success) {
            Write-Output "Login successful. Your Account ID is: $($response.result[0].id)"
            return $true
        } else {
            Write-Error "Failed to fetch account details: $($response.errors)"
            return $false
        }
    } catch {
        Write-Error "Exception occurred: $_"
        return $false
    }
}

# Load the .env file
Load-EnvFile -envFilePath ".env"

# Retrieve environment variables
$authEmail = [System.Environment]::GetEnvironmentVariable("AUTH_EMAIL")
$authKey = [System.Environment]::GetEnvironmentVariable("AUTH_KEY")
$accountId = [System.Environment]::GetEnvironmentVariable("ACCOUNT_ID")
$zoneId = [System.Environment]::GetEnvironmentVariable("ZONE_ID")
$currentVersion = [System.Environment]::GetEnvironmentVariable("CURRENT_VERSION")

# Check login
if (-not (Check-Login -authEmail $authEmail -authKey $authKey)) {
    Write-Error "Login failed. Exiting script."
    exit
}

# Define the API URLs
$apiUrlTunnels = "https://api.cloudflare.com/client/v4/accounts/$accountId/cfd_tunnel"
$apiUrlVersion = "https://api.cloudflare.com/client/v4/accounts/$accountId/cfd_tunnel/version"
$headers = @{
    "X-Auth-Email" = $authEmail
    "X-Auth-Key"   = $authKey
    "Content-Type" = "application/json"
}

# Function to get the current connector version
function Get-ConnectorVersion {
    param (
        [string]$apiUrlVersion,
        [hashtable]$headers
    )
    $responseVersion = Invoke-RestMethod -Uri $apiUrlVersion -Method Get -Headers $headers
    if ($responseVersion.success) {
        return $responseVersion.result.version
    } else {
        Write-Output "Failed to retrieve current connector version: $($responseVersion.errors)"
        return $null
    }
}

# Function to get the list of tunnels
function Get-Tunnels {
    param (
        [string]$apiUrlTunnels,
        [hashtable]$headers
    )
    $responseTunnels = Invoke-RestMethod -Uri $apiUrlTunnels -Method Get -Headers $headers
    if ($responseTunnels.success) {
        return $responseTunnels.result
    } else {
        Write-Output "Failed to retrieve tunnels: $($responseTunnels.errors)"
        return $null
    }
}

# Function to group tunnels by status and display them
function Show-TunnelsByStatus {
    param (
        [array]$tunnels
    )
    $groupedTunnels = $tunnels | Group-Object -Property status
    foreach ($group in $groupedTunnels) {
        Write-Output "Status: $($group.Name)"
        foreach ($tunnel in $group.Group) {
            $tunnelName = $tunnel.name
            Write-Output "  $tunnelName"
        }
    }
}

# Function to check if any connector versions are older than the current version and list the tunnel names
function List-OlderVersionTunnels {
    param (
        [array]$tunnels,
        [string]$currentVersion
    )
    $olderVersionTunnels = @()
    foreach ($tunnel in $tunnels) {
        $connectorVersion = $tunnel.connections.client_version
        if ($connectorVersion -lt $currentVersion) {
            $olderVersionTunnels += $tunnel.name
        }
    }
    return $olderVersionTunnels
}

if ($currentVersion) {
    Write-Output "Current Connector Version: $currentVersion"
}

$tunnels = Get-Tunnels -apiUrlTunnels $apiUrlTunnels -headers $headers
if ($tunnels) {
    Write-Output "Number of tunnels: $($tunnels.Count)"
    
    if ($More) {
        Show-TunnelsByStatus -tunnels $tunnels
    }

    # List tunnels with older versions
    $olderVersionTunnels = List-OlderVersionTunnels -tunnels $tunnels -currentVersion $currentVersion
    if ($olderVersionTunnels.Count -gt 0) {
        Write-Output "Tunnels with older connector versions:"
        $olderVersionTunnels | ForEach-Object { Write-Output "  $_" }
    } else {
        Write-Output "No tunnels with older connector versions found."
    }
}
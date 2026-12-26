function Update-DynamicDNS {
    <#
    .SYNOPSIS
        Updates a dynamic DNS record.
    .DESCRIPTION
        Sends an update to a provider that supports the dyndns2 protocol, such as No-IP, Dyn or deSEC.
        The request goes over HTTPS. Returns the provider's answer, and writes an error if the provider
        refuses the update.
    .PARAMETER Server
        The provider's update server, such as dynupdate.no-ip.com. Your provider's help lists it.
    .PARAMETER Credential
        The user name and password, or update token, for the provider.
    .PARAMETER HostName
        The host name to update, including the subdomain.
    .PARAMETER IPAddress
        The address to assign. By default the provider uses the address the request comes from.
    .EXAMPLE
        Update-DynamicDNS -Server 'dynupdate.no-ip.com' -Credential (Get-Credential) -HostName 'home.example.com'

        Points home.example.com at your current public address.
    .EXAMPLE
        $record = @{ Server = 'members.dyndns.org'; HostName = 'home.example.com'; IPAddress = '203.0.113.7' }
        Update-DynamicDNS @record -Credential (Get-Credential)

        Points home.example.com at 203.0.113.7.
    .OUTPUTS
        System.Management.Automation.PSCustomObject
    #>
    [CmdletBinding(SupportsShouldProcess)]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [ValidatePattern('^[A-Za-z0-9.-]+(:\d+)?$')]
        [string]$Server,

        [Parameter(Mandatory)]
        [System.Management.Automation.PSCredential]$Credential,

        [Parameter(Mandatory)]
        [string]$HostName,

        [ipaddress]$IPAddress
    )

    $uri = "https://$Server/nic/update?hostname=$([uri]::EscapeDataString($HostName))"
    if ($IPAddress) { $uri += "&myip=$([uri]::EscapeDataString($IPAddress.ToString()))" }
    $target = if ($IPAddress) { "$IPAddress" } else { 'the current public address' }
    if (-not $PSCmdlet.ShouldProcess($HostName, "Update the record at $Server to $target")) { return }

    # Send the credentials with the first request: some providers don't ask for them.
    $login = '{0}:{1}' -f $Credential.UserName, $Credential.GetNetworkCredential().Password
    $requestParams = @{
        Uri = $uri
        Headers = @{ Authorization = 'Basic ' + [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes($login)) }
        UserAgent = 'PSProfile-Update-DynamicDNS/1.0'
        UseBasicParsing = $true
        ErrorAction = 'Stop'
    }
    try {
        $content = (Invoke-WebRequest @requestParams).Content
    } catch {
        Write-Error "Failed to update $HostName at $Server`: $($_.Exception.Message)"
        return
    }

    if ($content -is [byte[]]) { $content = [Text.Encoding]::UTF8.GetString($content) }
    $answer = "$content".Trim()
    # good means updated and nochg means it already had that address. Anything else is a refusal.
    if ($answer -notmatch '^(good|nochg)\b') {
        Write-Error "$Server refused the update of $HostName`: $answer"
        return
    }
    [pscustomobject]@{
        HostName = $HostName
        Server   = $Server
        Changed  = $answer -match '^good\b'
        Response = $answer
    }
}

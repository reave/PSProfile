function Get-Weather {
    <#
    .SYNOPSIS
        Gets the current weather for a city, a zip code or your location.
    .DESCRIPTION
        Gets the current weather from OpenWeatherMap over HTTPS. Without a city or zip code it uses the
        approximate location of your public IP address, which it looks up at ipinfo.io.
    .PARAMETER City
        The city to get the weather for. When several cities share the name, OpenWeatherMap picks one.
    .PARAMETER ZipCode
        The zip code to get the weather for.
    .PARAMETER Country
        The two-letter code of the country the city or zip code is in. The default is US.
    .PARAMETER Unit
        The units to return: Imperial (the default), Metric or Standard (kelvin).
    .PARAMETER APIKey
        Your OpenWeatherMap API key. Set Get-Weather:APIKey in DefaultParameterValues in config.json to
        avoid typing it.
    .EXAMPLE
        Get-Weather -City 'New York' -Country 'US'

        Returns the current weather in New York in imperial units.
    .EXAMPLE
        Get-Weather -ZipCode 10001 -Unit 'Metric' -APIKey 'your-api-key'

        Returns the current weather for zip code 10001 in metric units.
    .EXAMPLE
        Get-Weather

        Returns the current weather where you are.
    .OUTPUTS
        System.Management.Automation.PSCustomObject
    .LINK
        https://openweathermap.org/current
    .LINK
        https://ipinfo.io/developers
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [string]$City,

        [string]$ZipCode,

        [string]$Country = 'US',

        [ValidateSet('Metric', 'Imperial', 'Standard')]
        [string]$Unit = 'Imperial',

        [string]$APIKey
    )

    if (-not $APIKey) {
        Write-Error ('Get-Weather needs an OpenWeatherMap API key. Pass -APIKey, or set Get-Weather:APIKey in ' +
            'DefaultParameterValues in config.json.')
        return
    }

    $location = if ($ZipCode) {
        'zip=' + [uri]::EscapeDataString("$ZipCode,$Country")
    } elseif ($City) {
        'q=' + [uri]::EscapeDataString("$City,$Country")
    } else {
        try {
            $latitude, $longitude = (Invoke-RestMethod -Uri 'https://ipinfo.io/json' -ErrorAction Stop).loc -split ','
            "lat=$latitude&lon=$longitude"
        } catch {
            Write-Error "Couldn't find your location, so pass -City or -ZipCode. $($_.Exception.Message)"
            return
        }
    }

    $uri = "https://api.openweathermap.org/data/2.5/weather?$location&units=$($Unit.ToLowerInvariant())&mode=xml"
    try {
        $key = [uri]::EscapeDataString($APIKey)
        $response = Invoke-WebRequest -Uri "$uri&appid=$key" -UseBasicParsing -ErrorAction Stop
        $weather = ([xml]$response.Content).current
    } catch {
        Write-Error "OpenWeatherMap didn't return the weather: $($_.Exception.Message)"
        return
    }

    $degrees, $speed = switch ($Unit) {
        'Imperial' { '*F', 'Mph' }
        'Metric' { '*C', 'm/s' }
        'Standard' { '*K', 'm/s' }
    }
    [pscustomobject]@{
        City            = $weather.city.name
        Country         = $weather.city.country
        Latitude        = $weather.city.coord.lat
        Longitude       = $weather.city.coord.lon
        SunRise         = $weather.city.sun.rise
        SunSet          = $weather.city.sun.set
        CurrentWeather  = $weather.weather.value
        NowTemperature  = "$($weather.temperature.value)$degrees"
        HighTemperature = "$($weather.temperature.max)$degrees"
        LowTemperature  = "$($weather.temperature.min)$degrees"
        Humidity        = "$($weather.humidity.value) $($weather.humidity.unit)"
        Clouds          = $weather.clouds.name
        Rain            = $weather.precipitation.mode
        Wind            = $weather.wind.speed.name
        WindSpeed       = "$($weather.wind.speed.value) $speed"
        WindDirection   = "$($weather.wind.direction.value)* $($weather.wind.direction.name)"
        Pressure        = "$($weather.pressure.value) $($weather.pressure.unit)"
    }
}

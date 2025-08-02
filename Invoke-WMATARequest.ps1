# Read information from .secrets file
$apiInfo = Get-Content -Path "$($PSScriptRoot)\.secrets.json" | ConvertFrom-Json

$headers = @{
    'Cache-Control' = 'no-cache';
    'api_key'       = $apiInfo.subscriptionKey;
}
$contextList = @()


# Gather train positions from endpoint
$trainPos = (Invoke-RestMethod -Uri https://api.wmata.com/TrainPositions/TrainPositions?contentType=json -Headers $headers).TrainPositions
# Get only those trains in service
$trainPos = $trainPos | ? {$_.ServiceType -ne "NoPassengers" -and $_.ServiceType -ne "Unknown"}

# Gather respective circuit information 
$circuitInfo = (Invoke-RestMethod -Uri https://api.wmata.com/TrainPositions/TrackCircuits?contentType=json -Headers $headers).TrackCircuits
$circuitHash = $circuitInfo | Group-Object -Property CircuitId -AsHashTable

# Map circuit information to each active train via CircuitId
$trainPos | % {
    $trackNum = $circuitHash[$_.CircuitId].Track
    $trackContextObj = $_.PSObject.Copy()
    # TODO: Sometimes there are two track nums...
    $trackContextObj | Add-Member -MemberType NoteProperty -Name TrackNum -Value $trackNum[0]
    $contextList += $trackContextObj
}

# Gather respective circuit information
$trackInfo = (Invoke-RestMethod -Uri http://api.wmata.com/TrainPositions/StandardRoutes?contentType=json -Headers $headers).StandardRoutes
$hashTrack = $trackInfo | Group-Object -Property LineCode -AsHashTable

# Enrich item with informatoin from track information via CircuitId
$contextList = $contextList | % {
    $lineInfo = $hashTrack[$_.LineCode]  # Get matching line code 
    try {
        $lineInfo = ($lineInfo | Group-Object -Property TrackNum -AsHashTable)[$_.TrackNum].TrackCircuits  # Get list of circuits the train could be running on
        $circuitInfo = ($lineInfo | Group-Object -Property CircuitId -AsHashTable)[$_.CircuitId]  # Get the information about the circuit
        
        # Remap the object because for some reason I could not call Add-Member
        [PSCustomObject]@{
            TrainId                 = $_.TrainId
            TrainNumber             = $_.TrainNumer
            CarCount                = $_.CarCount
            DirectionNum            = $_.DirectionNum
            CircuitId               = $_.CircuitId
            DestinationStationCode  = $_.DestinationStationCode
            LineCode                = $_.LineCode
            SecondsAtLocation       = $_.SecondsAtLocation
            TrackNum                = $_.TrackNum
            StationCode             = $circuitInfo[0].StationCode
            SeqNum                  = $circuitInfo[0].SeqNum
        }
    } catch {
        # TODO: Sometimes the track number is null...
        Write-Warning "ERROR OCCURRED. Could not enrich item: $($_ | Out-String)"
    }
}

# Final list, I believe this output train number will not be the same, this is due to track number issue?
# FIXME: What can we do to mitigate this...
$contextList | Format-Table
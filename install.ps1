# Forever Gold addon: install, update and send your scans, in one line. In PowerShell:
#
#     irm {{ADRESSE}}/api/scans/install.ps1 | iex
#
# 1. Finds your WoW Forever folder.
# 2. Installs the addon into Interface\AddOns, or updates it if a newer version is out (latest: {{VERSION}}).
# 3. Finds your scan files (WTF\Account\*\SavedVariables\ForeverGold.lua) and sends them to {{ADRESSE}}: auction
#    prices and quantities only, never seller names or anything about your account. Scans already received are
#    simply skipped.
# 4. Downloads the latest prices of the markets you play on into the addon (ForeverGold_Data.lua), for the tooltips.
# Nothing else: no background program, no settings changed. Run it again any time (after playing, to send new scans).
# Source code: see the link on {{ADRESSE}}/scan (MIT licence).

& {
    $ErrorActionPreference = 'Stop'
    [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
    $Adresse = '{{ADRESSE}}'
    $Derniere = '{{VERSION}}'
    $Dossier = Join-Path $env:LOCALAPPDATA 'ForeverGold'
    $Config = Join-Path $Dossier 'install.json'

    Write-Host ''
    Write-Host '  Forever Gold addon' -ForegroundColor Yellow
    Write-Host ''
    New-Item -ItemType Directory -Force -Path $Dossier | Out-Null
    $Reglages = if (Test-Path $Config) { Get-Content $Config -Raw -Encoding UTF8 | ConvertFrom-Json } else { $null }

    # 1. The WoW Forever folder: the one that holds Interface (and WTF once the game has run). Remembered for next time.
    function Test-Wow([string]$Path) { $Path -and (Test-Path (Join-Path $Path 'Interface')) }
    $Wow = if ($Reglages -and (Test-Wow $Reglages.wow)) { $Reglages.wow } else { $null }
    if (-not $Wow) {
        $Roots = @()
        foreach ($Drive in (Get-PSDrive -PSProvider FileSystem -ErrorAction SilentlyContinue)) {
            foreach ($Sub in @('', 'Program Files (x86)\', 'Program Files\', 'Games\', 'Jeux\')) {
                $Roots += Get-ChildItem -Path "$($Drive.Root)$Sub" -Directory -ErrorAction SilentlyContinue |
                    Where-Object { $_.Name -match 'warcraft|wow|forever' }
            }
        }
        $Found = @()
        foreach ($Root in $Roots) {
            if ($Root.Name -match 'forever' -and (Test-Wow $Root.FullName)) { $Found += $Root.FullName }
            foreach ($Version in (Get-ChildItem $Root.FullName -Directory -Filter '_forever_' -ErrorAction SilentlyContinue)) {
                if (Test-Wow $Version.FullName) { $Found += $Version.FullName }
            }
        }
        $Found = @($Found | Select-Object -Unique)
        if ($Found.Count -eq 1) {
            $Wow = $Found[0]
        } elseif ($Found.Count -gt 1) {
            Write-Host '  Several WoW Forever installs:'
            for ($i = 0; $i -lt $Found.Count; $i++) { Write-Host "    $($i + 1). $($Found[$i])" }
            $Choice = Read-Host '  Number of the one to use (or paste its path)'
            if ($Choice -match '^\d+$' -and [int]$Choice -ge 1 -and [int]$Choice -le $Found.Count) { $Wow = $Found[[int]$Choice - 1] }
            else { $Wow = $Choice.Trim('"', ' ') }
        }
        while (-not (Test-Wow $Wow)) {
            $Wow = (Read-Host '  Path of your WoW Forever folder (the _forever_ folder, with Interface inside)').Trim('"', ' ')
        }
    }
    Write-Host "  WoW Forever: $Wow"

    # 2. Install or update the addon, only if needed.
    $AddOns = Join-Path $Wow 'Interface\AddOns'
    $Addon = Join-Path $AddOns 'ForeverGold'
    $Toc = Join-Path $Addon 'ForeverGold.toc'
    $Installee = if (Test-Path $Toc) {
        ((Get-Content $Toc -Encoding UTF8 | Where-Object { $_ -match '^## Version:' }) -replace '## Version:', '').Trim()
    } else { $null }
    if ($Installee -eq $Derniere) {
        Write-Host "  Addon up to date ($Derniere)." -ForegroundColor Green
    } else {
        New-Item -ItemType Directory -Force -Path $AddOns | Out-Null
        $Zip = Join-Path $env:TEMP 'ForeverGold.zip'
        Invoke-WebRequest -UseBasicParsing -Uri "$Adresse/api/scans/ForeverGold.zip" -OutFile $Zip
        # The game only lists an addon's files when it starts: a file added by an update can't be loaded after a /reload
        # ("Error loading ...VenteHV.lua" in game on 04/12/2026). Then the game has to be restarted.
        $Avant = @(if (Test-Path $Addon) { Get-ChildItem $Addon -File | ForEach-Object { $_.Name } })
        if (Test-Path $Addon) { Remove-Item -Recurse -Force $Addon }
        Expand-Archive -Path $Zip -DestinationPath $AddOns -Force
        Remove-Item -Force $Zip
        $Nouveaux = @(Get-ChildItem $Addon -File | Where-Object { $_.Extension -in '.lua', '.xml' -and $Avant -notcontains $_.Name })
        if ($Installee -and $Nouveaux.Count -gt 0) {
            Write-Host "  Addon updated: $Installee -> $Derniere. This update adds new files: quit WoW completely and start it again (/reload is not enough)." -ForegroundColor Yellow
        } elseif ($Installee) { Write-Host "  Addon updated: $Installee -> $Derniere. In game: /reload." -ForegroundColor Green }
        else { Write-Host "  Addon installed ($Derniere). In game: /reload, then open the auction house to scan it." -ForegroundColor Green }
    }

    # 3. Send the scans. An anonymous key for this PC, and an optional name for the thank-you page (asked once).
    if (-not $Reglages) {
        $Nom = (Read-Host '  Name for the thank-you page on forevergold.dad (optional, Enter to skip)').Trim()
        $Reglages = [pscustomobject]@{ cle = [guid]::NewGuid().ToString(); nom = $Nom; wow = $Wow }
    }
    $Reglages.wow = $Wow
    $Reglages | ConvertTo-Json | Set-Content -Encoding UTF8 $Config
    $Fichiers = @(Get-ChildItem (Join-Path $Wow 'WTF\Account\*\SavedVariables\ForeverGold.lua') -ErrorAction SilentlyContinue)
    if ($Fichiers.Count -eq 0) {
        Write-Host '  No scan to send yet: open the auction house in game, wait for "scan done", /reload, then run this again.'
    }
    # Never the Blizzard account name (the WTF\Account\... folder): neither shown nor sent. Only the chosen name.
    $Merci = if ([string]$Reglages.nom) { "Thanks, $($Reglages.nom)!" } else { 'Thanks!' }
    $Numero = 0
    foreach ($Fichier in $Fichiers) {
        $Numero++
        $Lequel = if ($Fichiers.Count -gt 1) { " (file $Numero of $($Fichiers.Count))" } else { '' }
        try {
            $Reponse = Invoke-RestMethod -Method Post -Uri "$Adresse/api/scans/envoi" -ContentType 'text/plain; charset=utf-8' `
                -Body ([IO.File]::ReadAllBytes($Fichier.FullName)) `
                -Headers @{ 'X-FG-Cle' = $Reglages.cle; 'X-FG-Pseudo' = [uri]::EscapeDataString([string]$Reglages.nom) }
            if ($Reponse.acceptes -gt 0) {
                Write-Host "  Scans sent$($Lequel): $($Reponse.acceptes) new, $($Reponse.deja) already received. $Merci" -ForegroundColor Green
            } elseif ($Reponse.deja -gt 0) {
                Write-Host "  Scans$($Lequel): nothing new ($($Reponse.deja) already received)."
            } else {
                # The file has no scan yet (on 03/12/2026, a player ran this 8 times without understanding why).
                Write-Host "  No auction house scan in this file yet$($Lequel): open the auction house, wait for ""scan done"", then /reload (or log out) and run this again."
            }
            if ($Reponse.marchands -gt 0 -or $Reponse.rachats -gt 0) {
                Write-Host "  Vendor prices sent: $([int]$Reponse.marchands) vendor lists, $([int]$Reponse.rachats) sell prices. $Merci" -ForegroundColor Green
            }
            if ($Reponse.refuses.Count -gt 0) { Write-Host "  Rejected: $($Reponse.refuses -join ', ')" -ForegroundColor DarkYellow }
        } catch {
            Write-Host "  Could not send the scans$($Lequel): $($_.Exception.Message)" -ForegroundColor DarkYellow
        }
    }
    # 4. The prices of the markets this account plays on (listed by the addon), for the tooltips: written into the
    #    addon folder, loaded by the game at the next /reload.
    $Marches = @()
    foreach ($Fichier in $Fichiers) {
        $Texte = Get-Content $Fichier.FullName -Raw -Encoding UTF8
        $Marches += [regex]::Matches($Texte, '\["((?:eu|us)/(?:normal|pvp|rp|rppvp)/(?:alliance/faction|horde/faction|neutral))"\]\s*=\s*\d+') |
            ForEach-Object { $_.Groups[1].Value }
    }
    $Marches = @($Marches | Select-Object -Unique)
    if ($Marches.Count -gt 0 -and (Test-Path $Addon)) {
        try {
            $Donnees = (Invoke-WebRequest -UseBasicParsing -Uri "$Adresse/api/scans/donnees?marches=$($Marches -join ',')").Content
            if ($Donnees -is [byte[]]) { $Donnees = [Text.Encoding]::UTF8.GetString($Donnees) }
            if ($Donnees -match 'ForeverGoldData') {
                [IO.File]::WriteAllText((Join-Path $Addon 'ForeverGold_Data.lua'), $Donnees, (New-Object Text.UTF8Encoding $false))
                Write-Host "  Prices updated for your markets ($($Marches.Count)). In game: /reload to see them in tooltips." -ForegroundColor Green
            }
        } catch {
            Write-Host "  Could not download the prices: $($_.Exception.Message)" -ForegroundColor DarkYellow
        }
    }
    Write-Host ''
}

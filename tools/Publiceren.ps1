param([string]$Repository='aranaformae/pasfoto-werkplek-manager')
$ErrorActionPreference='Stop'
$root=Split-Path $PSScriptRoot -Parent
foreach($command in 'gh','git'){if(!(Get-Command $command -ErrorAction SilentlyContinue)){throw "Installeer eerst $command."}}
& gh auth status;if($LASTEXITCODE){throw 'Voer gh auth login uit.'}
$login=& gh api user --jq '.login';if($LASTEXITCODE -or $Repository.Split('/')[0] -cne $login){throw "Aangemeld als $login, niet als eigenaar van $Repository."}
$visibility=& gh repo view $Repository --json visibility --jq '.visibility';if($LASTEXITCODE -or $visibility -ne 'PUBLIC'){throw 'De bestaande openbare repository is niet bereikbaar.'}
if((Read-Host "Typ PUBLICEREN om de broncode naar $Repository te pushen") -cne 'PUBLICEREN'){return}
if(!(Test-Path (Join-Path $root '.git'))){throw 'Gebruik een git clone van de bestaande repository. Kopieer alleen de bronbestanden daarheen, zonder config of sleutels.'}
Set-Location $root
$remote=& git remote get-url origin;if($LASTEXITCODE -or $remote -notin @("https://github.com/$Repository.git","https://github.com/$Repository","git@github.com:$Repository.git")){throw 'Origin komt niet overeen met de bedoelde repository.'}
& git add -u -- .github src tests tools README.md CHANGELOG.md .gitignore;if($LASTEXITCODE){throw 'git add mislukt'}
$files=@(& git ls-files);if($files|Where-Object {$_ -match '(^|/)(config\.json(\..*)?|UpdatePublicKey\.xml|.*\.log|.*private-key.*|.*\.pfx|.*\.pem|\.env)$'}){throw 'Een mogelijk lokaal of gevoelig bestand staat in de index.'}
& git diff --cached --stat
if(& git diff --cached --name-only --diff-filter=A){throw 'Controleer en commit nieuwe bestanden afzonderlijk.'}
if((Read-Host 'Typ JA om deze wijzigingen te committen en pushen') -cne 'JA'){return}
& git commit -m 'Update Pasfoto Werkplek Manager';if($LASTEXITCODE){throw 'git commit mislukt; controleer git status en je identiteit.'}
& git push origin HEAD:main;if($LASTEXITCODE){throw 'Push mislukt; controleer GitHub. Er wordt nooit een force-push gedaan.'}
Write-Host 'Geen tag of release gemaakt. Stel eerst de signing key in, controleer de Windows CI en publiceer daarna een beta-tag.'

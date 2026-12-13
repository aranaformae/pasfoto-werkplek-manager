param([string]$Repository='aranaformae/pasfoto-werkplek-manager')
$ErrorActionPreference='Stop'
$root=Split-Path $PSScriptRoot -Parent;$pubPath=Join-Path $root 'release-public-key.xml'
if(Test-Path $pubPath){throw 'Publieke sleutel bestaat al. Gebruik bestaande sleutel; roteer niet zonder migratieplan.'}
if(!(Get-Command gh -ErrorAction SilentlyContinue)){throw 'Installeer GitHub CLI en meld aan met gh auth login.'}
if($env:OS -ne 'Windows_NT'){throw 'Gebruik op macOS python3 -I tools/new_release_key.py'}
function AssertUnused {
 $login=& gh api user --jq '.login'
 if($LASTEXITCODE -or $Repository -cne 'aranaformae/pasfoto-werkplek-manager' -or $login -cne 'aranaformae'){throw 'Verkeerde repository of gebruiker'}
 $names=& gh secret list --repo $Repository --json name --jq '.[].name'
 if($LASTEXITCODE -or $names -contains 'PWM_RELEASE_PRIVATE_KEY'){throw 'Secret bestaat of controle mislukt'}
 $files=& gh api "repos/$Repository/contents?ref=main" --jq '.[].name'
 if($LASTEXITCODE -or $files -contains 'release-public-key.xml' -or (Test-Path $pubPath)){throw 'Publieke sleutel bestaat of controle mislukt'}
}
AssertUnused
& gh auth status;if($LASTEXITCODE){throw 'GitHub CLI is niet aangemeld.'}
Write-Host "Dit genereert een nieuwe RSA-3072 signing key voor $Repository. Private sleutel wordt alleen naar GitHub Actions Secrets gestuurd; maak indien gewenst een eigen veilige offline backup."
if((Read-Host 'Typ JA om door te gaan') -cne 'JA'){return}
AssertUnused
Remove-Item Env:GH_DEBUG -ErrorAction SilentlyContinue
$rsa=[Security.Cryptography.RSACryptoServiceProvider]::new(3072,[Security.Cryptography.CspParameters]::new(24));try{$rsa.PersistKeyInCsp=$false;$private=$rsa.ToXmlString($true);$private|& gh secret set PWM_RELEASE_PRIVATE_KEY --repo $Repository 2>$null;if($LASTEXITCODE){throw 'Secret kon niet worden opgeslagen.'};$rsa.ToXmlString($false)|Set-Content -LiteralPath $pubPath -Encoding ASCII;Write-Host "Publieke sleutel: $pubPath";Write-Host "SHA256: $((Get-FileHash $pubPath).Hash)"}finally{$private=$null;$rsa.Dispose()}
Write-Host 'Commit uitsluitend release-public-key.xml. Kopieer dit bestand na onafhankelijke controle als UpdatePublicKey.xml naar de installatiemap of %LOCALAPPDATA%\PasfotoWerkplek.'

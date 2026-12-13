param([string]$Repository='aranaformae/pasfoto-werkplek-manager')
$ErrorActionPreference='Stop'
$root=Split-Path $PSScriptRoot -Parent;$pubPath=Join-Path $root 'release-public-key.xml'
if(Test-Path $pubPath){throw 'Publieke sleutel bestaat al. Gebruik bestaande sleutel; roteer niet zonder migratieplan.'}
if(!(Get-Command gh -ErrorAction SilentlyContinue)){throw 'Installeer GitHub CLI en meld aan met gh auth login.'}
& gh auth status;if($LASTEXITCODE){throw 'GitHub CLI is niet aangemeld.'}
Write-Host "Dit genereert een nieuwe RSA-3072 signing key voor $Repository. Private sleutel wordt alleen naar GitHub Actions Secrets gestuurd; maak indien gewenst een eigen veilige offline backup."
if((Read-Host 'Typ JA om door te gaan') -cne 'JA'){return}
$rsa=[Security.Cryptography.RSACryptoServiceProvider]::new(3072,[Security.Cryptography.CspParameters]::new(24));try{$rsa.PersistKeyInCsp=$false;$private=$rsa.ToXmlString($true);$private|& gh secret set PWM_RELEASE_PRIVATE_KEY --repo $Repository;if($LASTEXITCODE){throw 'Secret kon niet worden opgeslagen.'};$rsa.ToXmlString($false)|Set-Content -LiteralPath $pubPath -Encoding ASCII;Write-Host "Publieke sleutel: $pubPath";Write-Host "SHA256: $((Get-FileHash $pubPath).Hash)"}finally{$private=$null;$rsa.Dispose()}
Write-Host 'Commit uitsluitend release-public-key.xml. Kopieer dit bestand na onafhankelijke controle als UpdatePublicKey.xml naar de installatiemap of %LOCALAPPDATA%\PasfotoWerkplek.'

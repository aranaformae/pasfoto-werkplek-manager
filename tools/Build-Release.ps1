param([string]$Repository=$env:GITHUB_REPOSITORY,[string]$Tag=$env:GITHUB_REF_NAME)
$ErrorActionPreference='Stop'
$root=Split-Path $PSScriptRoot -Parent;$src=Join-Path $root 'src';$out=Join-Path $root 'dist'
$v=(Get-Content (Join-Path $src 'version.json') -Raw|ConvertFrom-Json).version
if($v -notmatch '^\d+\.\d+\.\d+(-beta\.\d+)?$' -or $Tag -cne ('v'+$v)){throw 'Versie en Git-tag moeten overeenkomen.'}
if($Repository -notmatch '^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$'){throw 'Ongeldige repository'}
if(!$env:PWM_RELEASE_PRIVATE_KEY){throw 'Release signing secret ontbreekt; er wordt geen release gepubliceerd.'}
$pubPath=Join-Path $root 'release-public-key.xml';if(!(Test-Path $pubPath)){throw 'Gecommitteerde publieke sleutel ontbreekt.'}
$null=New-Item -ItemType Directory -Force $out;$zipName='PasfotoWerkplek-'+$v+'.zip';$zip=Join-Path $out $zipName
$names=Get-Content (Join-Path $PSScriptRoot 'package-files.txt')
$files=@(Get-ChildItem -LiteralPath $src -Force)
if((Compare-Object $names $files.Name -CaseSensitive) -or ($files|Where-Object {$_.PSIsContainer -or $_.Attributes -band [IO.FileAttributes]::ReparsePoint})){throw 'Onverwachte pakketinhoud'}
Compress-Archive -Path $files.FullName -DestinationPath $zip -Force
$m=[ordered]@{schema=1;repository=$Repository;version=$v;file=$zipName;bytes=(Get-Item $zip).Length;sha256=(Get-FileHash $zip -Algorithm SHA256).Hash.ToLowerInvariant()}
$mf=Join-Path $out 'manifest.json';$m|ConvertTo-Json|Set-Content -LiteralPath $mf -Encoding UTF8
$rsa=[Security.Cryptography.RSACryptoServiceProvider]::new([Security.Cryptography.CspParameters]::new(24));$pub=[Security.Cryptography.RSACryptoServiceProvider]::new([Security.Cryptography.CspParameters]::new(24));try{$rsa.PersistKeyInCsp=$false;$pub.PersistKeyInCsp=$false;$rsa.FromXmlString($env:PWM_RELEASE_PRIVATE_KEY);$pub.FromXmlString((Get-Content $pubPath -Raw));if($rsa.KeySize -ne 3072 -or $rsa.PublicOnly -or $rsa.ToXmlString($false) -cne $pub.ToXmlString($false)){throw 'Private en publieke signing key komen niet overeen.'};$bytes=[IO.File]::ReadAllBytes($mf);$sig=$rsa.SignData($bytes,'SHA256');if(!$pub.VerifyData($bytes,'SHA256',$sig)){throw 'Handtekening kon niet worden gecontroleerd.'};[IO.File]::WriteAllBytes((Join-Path $out 'manifest.sig'),$sig)}finally{$rsa.Dispose();$pub.Dispose();Remove-Item Env:PWM_RELEASE_PRIVATE_KEY -ErrorAction SilentlyContinue}
Copy-Item $pubPath (Join-Path $out 'UpdatePublicKey.xml') -Force
Write-Host "Ondertekend releasepakket $v gereed."

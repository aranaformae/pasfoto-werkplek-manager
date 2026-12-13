# Pasfoto Werkplek Manager

Windows 11 Pro / Windows PowerShell 5.1 werkplekbeheer voor digiCamControl, ID Photos Pro 8 en Phocs. Startprogramma's, ARSO-ontgrendeling, WPF, systeemvak, hardware- en opslagcontroles. De release 3.2.0-beta.1 is een testkandidaat, niet een productieverklaring.

## Installatie

Sluit de manager via het systeemvak; laat de pasfotoprogramma's open. Pak de installatie-ZIP uit en start `Installeren.bat` uit het normale gebruikersaccount. De bestaande configuratie blijft behouden; een oudere installatie zonder versiebestand krijgt een lokale Legacy-backup. ARSO/BitLocker worden niet gewijzigd door de updater. Voor nieuw gebruik staat een afzonderlijk ARSO-registerbestand in de package. Verwijder eventueel een oude batch-snelkoppeling uit de opstartmap.

Automatische updates zijn pas mogelijk na het apart vertrouwen van de publieke releasesleutel. Kopieer de door jou gecontroleerde `release-public-key.xml` naar `%LOCALAPPDATA%\PasfotoWerkplek\UpdatePublicKey.xml` (of geef hem vóór de eerste installatie die naam in de uitgepakte installatiebron). Controleer de SHA256-vingerafdruk via een onafhankelijk vertrouwd kanaal. Een uit GitHub gedownloade sleutel mag niet zonder controle als vertrouwensanker dienen. De applicatie haalt nooit automatisch een nieuwe sleutel op. Een bestaande sleutel wordt niet overschreven door het installatieprogramma.

## Updates

Via systeemvak > Software-updates: repo, stable/beta, modus, interval, inactiviteit en optioneel onderhoudsvenster. Stable is standaard; beta omvat ook stabiele releases. Modus idle: 10 minuten inactiviteit, iedere 6 uur check; bij gemelde beschikbare release iedere 5 minuten opnieuw beoordelen. Leeg onderhoudsvenster betekent geen tijdsbeperking. Startup: controle en eventuele installatie zodra de eerste systeemvakcontrole na het opstarten mogelijk is. Manual: geen automatische check. Notify: alleen controleren en melding geven. De download gebeurt bij installatie; niet vooraf bij notify. De update start alleen na geldige digitale handtekening en SHA256. De update raakt de pasfotoprogramma's niet. Zij blijven geopend. De updater wacht op vrije startup-/settings-locks, stopt het systeemvak coöperatief, bewaart de configuratie, vervangt App en verwacht een heartbeat van de nieuwe tray. Na een fout probeert hij de oude App terug te zetten. Bij onderbreking zorgt de stabiele bootstrap bij een volgende login voor herstel. Een handmatige rollback zet de modus op manual. Tot drie vorige versies blijven standaard lokaal bewaard. De bootstrap en updateworker buiten App worden bij een handmatige installatie bijgewerkt; automatische updates gebruiken het bestaande protocol 1. Een nieuw bootstrapprotocol vereist een handmatige installatie.

Logboeken en status: `%LOCALAPPDATA%\PasfotoWerkplek\Update.log`, `UpdateHistory.log`, `UpdateStatus.json` en `Opstart.log`. Lokale backups bevatten mogelijk interne instellingen: nooit uploaden.

## Repository opzetten

De openbare repository is `aranaformae/pasfoto-werkplek-manager`. De repo bevat geen werkelijke NAS-paden, lokale configuratie, logboeken of klantfoto's. De standaardhuisstijl is generiek; stel bedrijfsnaam en logo lokaal in. Er wordt bewust geen algemene softwarelicentie verleend; openbaar zichtbare broncode is niet hetzelfde als open-sourcesoftware.

Eenmalig op een vertrouwde beheerpc, met GitHub CLI geauthenticeerd: `powershell.exe -NoProfile -ExecutionPolicy Bypass -File tools/New-ReleaseKey.ps1`. Dit vraagt bevestiging en zet de private sleutel direct als GitHub Actions secret `PWM_RELEASE_PRIVATE_KEY`. Commit alleen de gemaakte `release-public-key.xml`, nooit de private sleutel. Beveilig je GitHub-account met MFA en bescherm main/tags; geef alleen vertrouwde maintainers schrijfrechten. Bewaar zo nodig offline een sleutelbackup via een eigen sleutelbeheerprocedure. Zonder signing secret én publieke sleutel faalt het releaseproces gesloten.

## Release maken

1. Werk `src/version.json`, versieaanduidingen, en CHANGELOG bij.
2. Push main; controleer de Validate-workflow.
3. Maak en push een overeenkomende Git-tag, bijvoorbeeld `v3.2.0-beta.1`. De release-workflow voert validatie opnieuw uit, bouwt ZIP, genereert/ondertekent manifest en publiceert een prerelease. Een versie zonder beta-suffix wordt een stabiele release.
4. Test de prerelease op Windows 11 Pro, met een testinstallatie en daadwerkelijke opvolgende beta-release. Pas na succesvolle test een stabiele tag maken.

## Grenzen van de validatie

De tests voeren Windows PowerShell 5.1-parser, WPF-opbouw, een NotifyIcon-object, configuratiemigratie, versievergelijking en een lokaal hersteljournaalscenario uit. Zij testen niet een volledige ARSO-cold-boot, echte hardware, Windows-taakplanner, netwerkverbindingen of end-to-end update met een echte GitHub-release. Voer die handmatig uit op een testpc. De pipeline is beschikbaar; controleer de werkelijke status onder Actions. Er is geen Pester-suite of Authenticode-certificaat; de ondertekening betreft het release-manifest met RSA en SHA256. De huidige updater is een testimplementatie, geen gegarandeerd foutloos product.

### Lokale publicatiehulp

Gebruik desgewenst `powershell.exe -NoProfile -ExecutionPolicy Bypass -File tools/Publiceren.ps1` in een lokale git-clone van de repository. Vereist Git, GitHub CLI en `gh auth login` met het juiste account. Het script vraagt bevestiging en pusht broncode naar main zonder force-push. Er wordt nog geen release-tag gemaakt.

Na rollback wordt een eerder mislukte versie niet automatisch opnieuw geïnstalleerd; handmatig opnieuw proberen blijft mogelijk. De tests controleren ook RSA-handtekeningverificatie en afwijzing van een gewijzigd manifest.

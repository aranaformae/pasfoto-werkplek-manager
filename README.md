# Werkplek Manager

Werkplekbeheer voor Windows 11 Pro met Windows PowerShell 5.1. De stabiele versie is [3.2.1](https://github.com/aranaformae/pasfoto-werkplek-manager/releases/tag/v3.2.1). Versie 3.3.0-beta.2 breidt de Net Use-toolbox uit met netwerkdiagnose.

## Eerste gebruik

Een nieuwe installatie start zonder programma’s. Gebruik Instellingen → Programma’s → Programma toevoegen om zelf een EXE te kiezen. De lijst mag leeg blijven voor alleen werkplekcontroles. Gebruik Huisstijl voor de eigen naam en het logo. Op bestaande werkplekken blijven de programmalijst, startvolgorde, voorwaarden en lokale huisstijl behouden. De pasfotofuncties blijven beschikbaar voor daarvoor ingerichte werkplekken.

## Automatisch starten

Instellingen > Algemeen > Opstarten > Werkplek Manager automatisch starten.
Vink uit en klik op Opslaan om de drie taken bij aanmelden en ontgrendelen
uit te schakelen. De huidige sessie blijft actief tot je de manager afsluit.
Zonder systeemvak zijn automatische updates en periodieke controles inactief.
Laat Systeemvak inschakelen aan voor handmatig gebruik.
Open met Win+R `%LOCALAPPDATA%\PasfotoWerkplek\App\StartTray.vbs` om het
menu te openen en automatisch starten weer aan te zetten. Gebruik Start.vbs
in dezelfde map voor de volledige opstartprocedure. ARSO blijft ongewijzigd.

## Startproblemen en beveiliging

De manager onderscheidt ontbrekende of onbereikbare bestanden, ontbrekende startvoorwaarden, geweigerde toegang, Windows-blokkades en niet-reagerende vensters. Na een herkende beveiligingsblokkade worden automatische pogingen voor dat EXE-pad overgeslagen, ook na opnieuw aanmelden. Onder Startstatus staat lokaal per pad een foutcode met een SHA256 van het pad als bestandsnaam. Na herstel kies je Ontbrekende programma’s starten. Een geslaagde start of detectie van het actieve programma wist de foutstatus.

Het dashboard leest Microsoft Defender en Smart App Control met Get-MpComputerStatus. Standaard geeft uitgeschakelde beveiliging een waarschuwing. Zet onder Instellingen → Algemeen → Gedrag **Smart App Control meetellen voor de werkplekstatus** uit om die meting alleen als informatie te tonen. Na de volgende controle telt deze niet mee voor meldingen, de waarschuwingenteller of het systeemvakpictogram. Defender blijft meetellen. Passieve modus, evaluatie en ontbrekende gegevens worden apart weergegeven. De manager verandert geen beveiligingsinstellingen. Bij netwerkproblemen geven de details de stationsletter, reden en waar beschikbaar de Windows-foutcode.

## Systeemvak

Een groen rondje met een wit vinkje geeft een geslaagde werkplekcontrole aan. Waarschuwingen en mislukte metingen krijgen een waarschuwingsteken. Tijdens onderhoud, bij een onbekende apparaatstatus en vóór de eerste meting blijft het pictogram neutraal. Niet-ingestelde apparaten tellen niet mee.

Het systeemvak laat de vorige meting met tijdstip staan tijdens verversen. Achtergrond.ps1 start Windows PowerShell-processen voor vaste opdrachten in Probe.ps1. Lokale status en netwerk lopen apart met grenzen van 25 en 10 seconden. Na een time-out toont het dashboard welke controle ontbreekt. Vernieuwen probeert opnieuw. De apparaatkeuze wacht maximaal 15 seconden. De proefcontrole van mappen kan na 120 seconden afbreken. Deze opdracht kan geen bestanden verwijderen. De invoer gaat via een lokale pipe en verschijnt niet in procesargumenten.

## Netwerkstations

Open via het systeemvak de Net Use-toolbox. Kies een verbinding en ga naar Netwerkdiagnose, of vul daar een vertrouwde servernaam, IPv4-adres of UNC-pad in. Verbinding testen controleert de naamomzetting, ping en TCP-poort 445. Een geblokkeerde ping sluit SMB-toegang niet uit. Bij een netwerkpad test de manager ook de leestoegang. Dat kan Windows aanmelden bij de server. De SMB-versie verschijnt alleen als Windows de sessiegegevens beschikbaar stelt. Gebruik bij een accountconflict Referentiebeheer. Er worden geen gebruikersnamen of wachtwoorden getoond.

Schrijftest starten vraagt apart toestemming voor de getoonde map. De test maakt een uniek bestand met 8 MiB willekeurige gegevens, leest het terug en vergelijkt de SHA256-hashes. Windows krijgt bij het aanmaken de opdracht het bestand bij sluiten te verwijderen. De NAS kan kopieën bewaren. Gebruik een testmap zonder automatische verwerking. De doorvoer is een indicatie met caching. De limiet is 45 seconden.

Deze pc en historie toont actieve adapters, IP-adressen, gateways, DNS-servers en de laatste twaalf geregistreerde wijzigingen in de gezamenlijke netwerkstatus van de afgelopen 30 dagen. Dit is geen doorlopende pingmeting. Diagnosegegevens verschijnen alleen lokaal. De bestaande automatische bewaking en het periodieke herstel blijven apart instelbaar.

Open de **Net Use-toolbox** via het systeemvak. Vernieuwen leest de SMB-koppelingen van je Windows-sessie. Een map kan bereikbaar zijn zonder vermelding in die lijst.

1. Kies Nieuw of selecteer een bestaande koppeling. Kies Zonder letter voor een UNC-pad, of kies een beschikbare stationsletter.
2. Geef een vertrouwde servernaam op en kies Mappen ophalen. Alleen deze server wordt bevraagd. Typ een pad zoals `\\server\map` of `\\server\map\submap` als de server geen lijst geeft.
3. Gebruik bij een apart account Referentiebeheer. Voeg in Windows een Windows-referentie toe voor exact dezelfde servernaam. Bewaar geen wachtwoord in het pad. Sluit Referentiebeheer en kies Toegang testen. Dit opent de map voor lezen en kan een Windows-sessie tot stand brengen.
4. Verbinden maakt de koppeling nu. Windows onthoudt gekoppelde stationsletters. Een verbinding zonder letter geldt voor de sessie. Opslaan bewaart de regel apart in de manager. Kies Automatisch verbinden en bewaken om de regel bij opstarten en periodiek te controleren. Het bestaande periodieke stationsherstel staat onder Hardware en netwerk. Zonder Meetellen voor werkplekstatus blijft de controle informatief.
5. Uit beheer halen verwijdert de regel uit de manager. De Windows-verbinding blijft bestaan. Ontkoppelen vraagt om bevestiging en zet een automatische regel eerst op handmatig, ook als ontkoppelen mislukt. Sla open werk op. Windows mag geen bestanden geforceerd sluiten. Ontkoppel een UNC-verbinding via de gedeelde hoofdmap. Dat kan alle verbindingen zonder letter naar die share raken. Andere actieve regels en programma’s kunnen opnieuw verbinding maken.

Bij fout 1219 is al een ander account voor de server actief. Controleer het account en de open verbindingen. De manager verbreekt deze niet automatisch. Een succesvolle leestest garandeert geen schrijfrechten.

Instellingen en de Net Use-toolbox gebruiken dezelfde validatie en opslag in Netwerk.ps1. Netwerkdiagnose.ps1 draait via Probe.ps1 in een afzonderlijk proces. De stationskiezer blijft ook oudere Windows-stations via PowerShell en CIM tonen. De toolbox gebruikt de actuele SMB-koppelingen van Windows.

Automatische stations blijven in NetworkShares. NetworkLocations bevat UNC-paden en handmatige regels. De stationslijst onder Hardware en netwerk toont alleen automatische stations met een letter. Na terugkeer naar 3.2.1 herkent de oudere manager alleen die stations. Laat de Windows-koppelingen bij rollback zo nodig handmatig herstellen.

Stel onder Hardware en netwerk een stationsletter en UNC-pad in. Bewaar het aparte NAS-account eenmalig in [Windows Referentiebeheer](https://support.microsoft.com/en-us/windows/security/credential-manager-in-windows). Zie [de installatiehandleiding](src/LEESMIJ.txt) voor de stappen. De manager krijgt geen wachtwoord. Configuratie en back-ups bevatten de stationsregels. Het dashboard en de diagnose van de netwerkcontrole tonen alleen stationsletters of UNC-nummers en status.

Netwerk.ps1 gebruikt de Windows-netwerkprovider in de interactieve gebruikerssessie. Verschillende servers worden parallel gecontroleerd. De netwerkstap wacht bij de start maximaal vijf seconden. Het systeemvak controleert de letter, de doelmap en de bereikbaarheid opnieuw op het ingestelde interval. De nieuwe optie RepairShares staat standaard aan voor periodiek herstel. Windows onthoudt succesvolle koppelingen. Bij conflicten blijft de bestaande koppeling intact. Kies na correctie van referenties NAS opnieuw verbinden.

Network.ps1 test de koppeling met een tijdelijke SMB-share onder het runneraccount. Controleer op de werkplek met een afzonderlijk NAS-account ook de eerste aanmelding, een vertraagde netwerkverbinding en herstel na slaapstand. Test met een proefbestand zonder klantgegevens.

## Installatie

Controleer de SHA256 van de volledige installatie-ZIP vóór uitpakken via een apart vertrouwd kanaal. De beheerder maakt die ZIP met het onderstaande verificatiescript. Volg [LEESMIJ](src/LEESMIJ.txt) voor de upgrade vanaf 3.1.4, de overstap vanaf 3.2.0 en herstel. Importeer het registerbestand niet bij upgrade.

Sluit de manager via het systeemvak; laat de programma's open. Pak de installatie-ZIP uit en start `Installeren.bat` uit het normale gebruikersaccount. De bestaande configuratie blijft behouden; een oudere installatie zonder versiebestand krijgt een lokale Legacy-backup. ARSO/BitLocker worden niet gewijzigd door de updater. Voor nieuw gebruik staat een afzonderlijk ARSO-registerbestand in de package. Verwijder eventueel een oude batch-snelkoppeling uit de opstartmap.

Automatische updates zijn pas mogelijk na het apart vertrouwen van de publieke releasesleutel. Kopieer de door jou gecontroleerde `release-public-key.xml` naar `%LOCALAPPDATA%\PasfotoWerkplek\UpdatePublicKey.xml` (of geef hem vóór de eerste installatie die naam in de uitgepakte installatiebron). Controleer de SHA256-vingerafdruk via een onafhankelijk vertrouwd kanaal. Een uit GitHub gedownloade sleutel mag niet zonder controle als vertrouwensanker dienen. De applicatie haalt nooit automatisch een nieuwe sleutel op. Een bestaande sleutel wordt niet overschreven door het installatieprogramma.

## Updates

Via systeemvak > Software-updates: repo, stable/beta, modus, interval, inactiviteit en optioneel onderhoudsvenster. Stable is standaard; beta omvat ook stabiele releases. Modus idle: 10 minuten inactiviteit, iedere 6 uur check; bij gemelde beschikbare release iedere 5 minuten opnieuw beoordelen. Leeg onderhoudsvenster betekent geen tijdsbeperking. Startup: controle en eventuele installatie zodra de eerste systeemvakcontrole na het opstarten mogelijk is. Manual: geen automatische check. Notify: alleen controleren en melding geven. De download gebeurt bij installatie; niet vooraf bij notify. De update start alleen na geldige digitale handtekening en SHA256. De update raakt de programma's niet. Zij blijven geopend. De updater wacht op vrije startup-/settings-locks, stopt het systeemvak coöperatief, bewaart de configuratie, vervangt App en verwacht een heartbeat van de nieuwe tray. Na een fout probeert hij de oude App terug te zetten. Bij onderbreking zorgt de stabiele bootstrap bij een volgende login voor herstel. Een handmatige rollback zet de modus op manual. Tot drie vorige versies blijven standaard lokaal bewaard. De bootstrap en updateworker buiten App worden bij een handmatige installatie bijgewerkt; automatische updates gebruiken het bestaande protocol 1. Een nieuw bootstrapprotocol vereist een handmatige installatie.

Logboeken en status: `%LOCALAPPDATA%\PasfotoWerkplek\Update.log`, `UpdateHistory.log`, `UpdateStatus.json` en `Opstart.log`. Lokale backups bevatten mogelijk interne instellingen: nooit uploaden.

## Repository opzetten

De openbare repository is `aranaformae/pasfoto-werkplek-manager`. De repo bevat geen werkelijke NAS-paden, lokale configuratie, logboeken of klantfoto's. De standaardhuisstijl is generiek; stel bedrijfsnaam en logo lokaal in. Er wordt bewust geen algemene softwarelicentie verleend; openbaar zichtbare broncode is niet hetzelfde als open-sourcesoftware.

De publieke RSA-3072 XML heeft SHA256 `dff5b64676381c574550a8044a82c1826aaacd435db7b8c145a5d4bbc1600b5a`. Vergelijk met de onafhankelijk bewaarde waarde. De privésleutel staat uitsluitend in het Actions-secret PWM_RELEASE_PRIVATE_KEY. Er is geen lokale back-up. Bij verlies is een nieuwe, handmatig vertrouwde sleutel vereist. De eenmalige hulpmiddelen `python3 -I tools/new_release_key.py` (macOS, cryptography en gh) en `tools/New-ReleaseKey.ps1` (Windows) weigeren bij een bestaande sleutel. Voer ze niet opnieuw uit. Bescherm schrijfrechten, workflows, main en tags en gebruik MFA. Een schrijver die workflows mag wijzigen kan het secret misbruiken.

## Architectuur en compatibiliteit

De drie taken voor Startup, Unlock en Tray starten Bootstrap.vbs. Die laat bij een lopend journaal eerst UpdateHost.vbs Recover uitvoeren. App/TaskHost.vbs start daarna de WPF-opstartprocedure of TrayHost.ps1 met WinForms. Beheer.ps1 laadt de gedeelde controles en Configuratie.ps1. Die laatste leest de versie, vult ontbrekende instellingen aan en valideert ze ook vóór automatische mapopruiming. Get-WorkDiskRows levert dezelfde schijfgrenzen aan opstartscherm en dashboard. Startdiagnose.ps1 zoekt processen binnen de huidige sessie op het volledige EXE-pad. Een afgeschermd pad voorkomt een dubbele start, maar geeft geen toestemming voor vensteracties. App/config.json blijft lokaal. De manager pauzeert alleen zijn eigen systeemvak.

Installeren.ps1 kopieert Bootstrap.vbs, UpdateHost.vbs en Updater.ps1 (als UpdateWorker.ps1) naar de bovenliggende map. Automatische updates vervangen uitsluitend App. Nieuwe workerlogica, andere taakdefinities, een ander vertrouwensanker of ander bootstrapgedrag vereisen handmatig onderhoud. Verhoog bootstrapProtocol bij incompatibele wijzigingen zodat bestaande workers het pakket weigeren. Een afwijkende sleutel vereist apart geautoriseerd sleutelbeheer.

### Onderhoud van opstarten en systeemvak

Planning.ps1 bepaalt de tijdstippen voor metingen, opruimen en updates. Tray.ps1 houdt de timers bij, controleert onderhoud en de opstarttaak en voert het plan uit. Een handmatig verzoek om stations te koppelen blijft onderscheiden van automatisch herstel. Opstartprogramma.ps1 beheert startvoorwaarden, pogingen, wachttijd en het resultaat per programma. Pasfoto.ps1 verzorgt de taakcoördinatie, de schermweergave en de bestaande venstercontrole.

Logboek.ps1 schrijft lokaal tijdstip, ernst, onderdeel en melding. Bij een geblokkeerd bestand onthoudt het proces alleen het aantal gemiste regels. Een volgende succesvolle schrijfactie meldt dat aantal. Een proces dat verdwijnt tijdens een controle of een niet beschikbare temperatuursensor kan bij de volgende meting opnieuw worden gecontroleerd. Bij beschadigde instellingen is bevestigd herstel nodig. Na een onderbroken controle toont het systeemvak een waarschuwing tot de volgende geslaagde meting. Ruwe uitzonderingen en stacktraces worden niet in het gezamenlijke log overgenomen. Controleer diagnostiek voor delen op apparaatnamen, lokale labels en historische gegevens.

PSScriptAnalyzer blijft fouten blokkeren. Beoordeel waarschuwingen per soort. Meervoudige functienamen voor lijsten en ShouldProcess-adviezen voor interne schermfuncties wegen anders dan fouten in bestandsbeheer. De installatieconsole gebruikt Write-Host voor gebruikersfeedback. Enkele parameters en configuratievariabelen worden via PowerShell-scriptblokken gebruikt. De externe worker heeft eigen foutafhandeling voor het wachten op de heartbeat, het overslaan van ongeldige versies en het melden van een mislukte statusopslag. Wijzigingen daaraan vereisen een afzonderlijke handmatige workerupgrade.

## Releaseprocedure

1. Gebruik X.Y.Z-beta.N met oplopende numerieke N. X.Y.Z komt daarna. Werk src/version.json, tests/Published.ps1 met de vorige versie en de SHA256 van de update-ZIP, en de documentatie bij. Controleer alle staged bestanden op lokale data en pas tools/package-files.txt bewust aan bij nieuwe bestanden.
2. Push main zonder force. Controleer [Actions](https://github.com/aranaformae/pasfoto-werkplek-manager/actions) op dezelfde commit en controleer tags en releases inclusief concepten. Push alleen een nieuwe overeenkomende v-tag op de tip van main. De releaseworkflow gebruikt dezelfde validate.yml als main en accepteert nieuwe bèta’s en de goedgekeurde stabiele tag v3.2.1. Bestaande releases blijven staan.
3. De build tekent de exacte bytes van manifest.json (inclusief BOM) met RSA PKCS#1 v1.5 en SHA256. Het manifest bindt repository, versie, bestandsnaam, grootte en SHA256 van de update-ZIP. manifest.sig is binair. De scripts hebben geen Authenticode-handtekening.
4. Controleer de [gepubliceerde release](https://github.com/aranaformae/pasfoto-werkplek-manager/releases) en voer in de gecontroleerde clone van die versie op de Mac uit met Python 3, cryptography en gh. Gebruik een nieuwe lege doelmap. Het voorbeeld hieronder geldt voor de tag v3.3.0-beta.2 na publicatie. Gebruik de bijbehorende checkout om de bronbestanden te vergelijken.

```sh
gh release download v3.3.0-beta.2 --dir dist/330-beta2
python3 -I tools/verify_release.py dist/330-beta2
```

De beheerder controleert ook de publieke XML tegen de onafhankelijke vingerafdruk. Het script vergelijkt de bestanden met src (afgezien van regeleinden), voegt alleen UpdatePublicKey.xml toe en vergelijkt alle oorspronkelijke bestanden byte voor byte. De aparte .sha256 hoort bij de installatie-ZIP. Deel deze waarde via een vertrouwd kanaal. Het manifest geldt voor de ongewijzigde update-ZIP.

## Van 3.2.0 of RC2 naar 3.2.1

Kies **Software-updates → Stable → Opslaan** en daarna **Beschikbare update installeren**. Stable is de standaard. Ook Beta ontvangt 3.2.1 en blijft daarna testversies ontvangen. De update behoudt je kanaalkeuze. De map PasfotoWerkplek, taaknamen, repository en pakketnaam blijven gelijk voor compatibiliteit. De afzonderlijke updater kan bij een bestaande installatie nog de oude naam tonen. Alleen Installeren.bat vervangt die externe worker. Bootstrapprotocol 1 blijft geldig.

Maak voor het testen een lokale export van de instellingen. Versie 3.2.0 vereist minimaal één programma in de configuratie. Zet vóór een rollback naar die versie zo nodig de eerdere programmalijst terug via Instellingen → Back-ups en herstel.

### Hardwarebewaking en werkplekhistorie

Kies in Instellingen > Hardware en netwerk de gewenste camera, USB-apparaten
en printers. Bij gelijke namen geeft een apparaat-ID de nauwkeurigste keuze.
De controle volgt het ingestelde interval onder Algemeen. Dubbelklik op
het systeemvakpictogram voor een nieuwe meting. Apparaten en wachtrijen
krijgen afzonderlijke regels. Een apparaat kan aangesloten, afwezig,
uitgeschakeld in Windows of in storing zijn. Een stroomloze camera kan
voor Windows hetzelfde lijken als een losgekoppelde camera. Een gemelde
storing kan ook door de driver komen. Bevestig de werking in de camera-app.

Papier-, inkt- of tonerwaarschuwingen en storingen verschijnen voor zover
de printerdriver ze doorgeeft. De manager meet geen voorraadpercentages.
De wachtrijcontrole meldt onder meer geblokkeerde opdrachten. Na minimaal
vijf minuten zonder waargenomen wijziging van status of afgedrukte pagina's
kan de melding Mogelijk vastgelopen verschijnen. Controleer de printer zelf.
De manager annuleert geen opdrachten en herstart de afdrukservice niet.

Kies Werkplekhistorie in het systeemvak. Filter op categorie en status
of kies Vernieuwen. De tijd staat in lokale tijd, nieuwste bovenaan.
Het nummer verwijst naar de volgorde bij de meting. De lokale historie
gebruikt vaste codes en aantallen. De manager bewaart hierin geen
documentnamen, gebruikersnamen, apparaat-ID's, programmapaden of NAS-paden.
De stille periode onderdrukt meldingen. De historie blijft wijzigingen
registreren zolang controles lopen. Korte onderbrekingen tussen twee
metingen kunnen onopgemerkt blijven. Tijdens onderhoud pauzeren de
automatische controles. De historie wordt vanaf installatie opgebouwd.

Werkplekhistorie.tsv staat in %LOCALAPPDATA%\PasfotoWerkplek buiten App.
Bij openen en periodiek tijdens gebruik vervallen gebeurtenissen ouder
dan 30 dagen. De bestaande opstartlog en de 50 rondes van Mapcontrole
blijven afzonderlijke overzichten. Controleer gewone logs vóór extern delen.

### Dashboard, meldingen en onderhoud

Dubbelklik op het systeemvakpictogram voor een actuele meting. Het dashboard
toont per actief ingesteld programma de processtatus, plus camera en USB,
printers, NAS en schijf. Mapcontrole en updates tonen het laatst bekende
resultaat. Gebruik Vernieuwen na een wijziging. Diagnose toont alle details.
Met Ontbrekende starten en Stations koppelen voer je zelf een herstelactie uit.

Per systeemvaksessie meldt de manager nieuwe waarschuwingen, kritieke
schijfruimte en herstel. Een NAS-fout moet bij een volgende meting na
minstens 30 seconden nog aanwezig zijn. Een onbekende status geldt nooit
als herstel. Onder Instellingen > Algemeen stel je de stille periode in,
bijvoorbeeld van 22:00 tot 07:00. Beide velden leeg schakelt de stilte uit.
Tijdens stilte lopen controles en automatische acties door. Ook kritieke
systeemvakmeldingen zijn stil. Na afloop meldt de manager nog actuele
wijzigingen bij de volgende controle.

Kies Onderhoudsmodus in het systeemvak of Onderhoud in het dashboard.
Pauzeer 15 minuten, 1 uur of tot de volgende Windows-herstart. De keuze
blijft bewaard in Onderhoud.json onder %LOCALAPPDATA%\PasfotoWerkplek.
Handmatige acties blijven mogelijk. Automatisch starten, controleren,
herstellen, vensteracties, NAS-herverbinding, mapcontrole en nieuwe
automatische updates pauzeren. Een lopende bewerking kan nog afronden.
Windows, de ingestelde programma's en ARSO blijven ongemoeid.
Na Nu hervatten of automatisch verlopen kunnen mapregels weer bestanden
definitief verwijderen. Een overgeslagen aanmelding wordt niet herhaald.
Gebruik zo nodig Ontbrekende starten. Oudere versies kennen de pauze niet.

### Back-ups en herstel

Instellingen > Back-ups en herstel toont maximaal tien vorige configuraties,
de nieuwste bovenaan. Opslaan in Instellingen en Software-updates bewaart
de oude config.json lokaal onder %LOCALAPPDATA%\PasfotoWerkplek\Configuraties.
Bij een onleesbare configuratie blijven automatisch opstarten en de
systeemvakacties geblokkeerd. Via Instellingen kom je dan direct bij herstel.
Kies een back-up, een eigen vertrouwd JSON-bestand of de standaardwaarden.
Controleer de programmapaden en de updatebron. Alleen na bevestiging worden
de instellingen vervangen. Annuleren bewaart het oorspronkelijke bestand.
Een beschadigd origineel blijft bij herstel apart bewaard.
De export bevat de opgeslagen instellingen, inclusief lokale paden en
netwerkstations. Bewaar hem privé. Het logobestand, de vertrouwde sleutel,
mapregels en logboeken moeten op de nieuwe pc apart worden geregeld.

### Opstartdiagnose

Systeemvak > Laatste opstartcontrole toont per programma het aantal
startopdrachten, de gemeten wachttijd en het resultaat. Een proces zonder
bevestigd venster krijgt een aparte melding. Stel onder Algemeen het aantal
nieuwe pogingen in voor een proces dat na de wachttijd ontbreekt.
De donatiecontrole en voorgrondcontrole kunnen bij ontgrendeling worden
bijgewerkt. Controleer het tijdstip. Een eerdere meting zegt niets over
welk programma op dit moment vooraan staat.

### Mapcontrole

Gebruik Proefcontrole om handmatig te tellen zonder te wissen. Bestanden en
submappen zijn op naam uit te sluiten met dezelfde filters, op elk niveau.
Per regel geldt een limiet van 1 tot 9999 bestanden (standaard 100).
Boven die limiet wordt de hele map overgeslagen en volgt een waarschuwing.
Ook bij een scanfout wordt deze ronde niets uit die map verwijderd.
Bij exact de limiet kan de hele selectie worden verwijderd.
Kies bij een regel het interval voor alle mappen (15 minuten tot 24 uur)
en sla de regel op. De standaard is 60 minuten. Na een verbroken verbinding
volgt bij de volgende ronde een nieuwe poging. Historie toont de laatste
50 rondes met aantallen, zonder paden of bestandsnamen.
Bestaande regels krijgen standaardlimiet 100. Na opslaan gebruikt de manager
schema 2. Bèta 6 en 7 weigeren dit schema om te voorkomen dat ze uitsluitingen
negeren. Pauzeer regels voor rollback. Gebruik bèta 8 of hoger om ze weer
te beheren. Herstel van config.json verandert geen mapregels.


Open het systeemvakmenu en kies Mapcontrole > Nieuwe map. Kies een aparte
werkmap op een vaste schijf of een bereikbare NAS-submap zoals
`\\server\share\uitvoer`. Een gekoppeld station wordt als netwerkpad opgeslagen.
Kies per map 1 tot 36500 dagen van 24 uur sinds de laatste wijziging (UTC).
Ook een nieuwe kopie met een oude wijzigingsdatum kan meteen meetellen.
Scheid filters met een puntkomma. `*.jpg;*.jpeg` kiest beide extensies,
? staat voor één teken en `*` voor nul of meer tekens. Alleen `*` kiest alles.
Hoofdletters maken geen verschil. Submappen zijn standaard uitgesloten.

Gebruik eerst Proefcontrole met testbestanden. Je ziet het totaal en maximaal
100 voorbeelden. De proef zelf wist niets. Regels staan standaard uit.
Vink automatisch verwijderen alleen aan als de selectie klopt, kies Regel
opslaan en bevestig. Na sluiten kan de eerste controle binnen een minuut
beginnen. Daarna controleert het systeemvak op het gekozen interval zolang het
draait. Elke ronde bepaalt opnieuw welke bestanden oud genoeg zijn.

LET OP! Definitief verwijderen slaat de Windows-prullenbak over, ook op de NAS.
Een rollback herstelt geen bestanden. Zorg zelf voor een aparte back-up.
Mappen blijven bestaan. Koppelingen, verborgen, alleen-lezen en vergrendelde
bestanden worden overgeslagen. Bij onvoldoende rechten, een onbereikbare NAS
of een niet te verifiëren bestand kan een controle onvolledig zijn.
Controleer de aantallen bovenaan in Mapcontrole en test op de echte NAS.
Pauzeren schakelt de geselecteerde regel uit. Regel verwijderen wist alleen
de regel. Pauzeer regels voor een rollback. Regels en de laatste aantallen
blijven buiten App bewaard in Mapcontrole.json en Mapcontrole-status.json
onder %LOCALAPPDATA%\PasfotoWerkplek en kunnen na een upgrade weer gelden.

### Programma’s instellen

Open **Instellingen → Programma’s**. Met **Programma toevoegen…** kies je een .exe in de Windows-bestandskiezer. De bestandsnaam zonder extensie wordt de voorgestelde naam. Een nieuwe rij komt onderaan en is actief. Selecteer een bestaande rij en gebruik **EXE wijzigen…** om alleen het pad te vervangen. Je kunt naam en pad ook handmatig bewerken. De wijzigingen gelden pas na **Opslaan**. Een bestand kiezen start het programma niet.

Selecteer onder **Instellingen → Programma’s** het gewenste actieve programma, klik op **Op voorgrond na aanmelden** en sla op. Met **Geen voorkeur** schakel je de keuze uit. De startvolgorde blijft gelijk. Via **Voorkeursprogramma naar voorgrond** in het systeemvak kun je een draaiend programma opnieuw naar voren halen, ook na een eerdere bevestiging. De manager controleert de sessie en het programmapad. Bij meerdere vensters krijgt een dialoog die het hoofdvenster blokkeert voorrang, daarna het grootste bruikbare hoofdvenster. De manager sluit geen dialoog bij deze handmatige actie. In Opstart.log staat onder Focus welke keuze is gemaakt, zonder venstertitels. Bij opstarten moet hetzelfde venster twee seconden vooraan blijven en bij ontgrendeling vier seconden. Bij LockApp of LogonUI stelt de manager de activering uit. De manager probeert eerst het voorkeursvenster rechtstreeks te activeren en controleert daarna opnieuw welk proces vooraan staat. De aanvullende wissel vanuit Windows Verkenner of ShellExperienceHost vereist het verwachte pad in de Windows-map en dezelfde sessie. Opstart.log meet vanaf het begin van het PowerShell-script tot het gekozen venster vooraan is waargenomen. De vier seconden controle volgen daarna. De tijd tussen het ontgrendelen van Windows en het starten van het script valt buiten de meting. Staat na de ingestelde wachttijd bij ontgrendeling Verkenner, ShellExperienceHost of een ander ingeschakeld programma uit de lijst vooraan, dan probeert de manager het nog één keer. In Opstart.log staat dan ‘Late vensterwissel’. Bij een mislukte poging vermeldt Laatste opstartcontrole waar mogelijk de naam van het andere ingestelde programma. Windows kan een wissel weigeren. Na bevestiging bewaakt de manager de voorgrond niet voortdurend.

**Startvoorwaarden** zijn optioneel. Alleen de volgorde aanpassen kan met **Omhoog** en **Omlaag**. Stel dat ID Photos Pro 8 onder digiCamControl staat. Vink je bij ID Photos Pro 8 de optie digiCamControl aan, dan start ID Photos Pro 8 alleen als het proces van digiCamControl draait. Er wordt niet gewacht op cameraverbinding of een gebruiksklaar venster. Een vinkje bepaalt ook niet welk programma op de voorgrond staat. Laat de vinkjes leeg als alleen de volgorde telt.

Kies alleen actieve programma’s die hoger in de lijst staan. Als een voorwaarde door verplaatsen, hernoemen of uitschakelen ongeldig wordt, kun je het rode vinkje weghalen of de volgorde herstellen. Behoud de ingestelde namen voor CameraApp en FocusApp als je alleen een bestand verplaatst.

### Apparaten en netwerkstations

Open **Instellingen → Hardware en netwerk**. Gebruik **Apparaten kiezen…**, **Printers kiezen…** of **Stations kiezen…**. Zoek op naam of pad, vink de gewenste regels aan, klik op **Toevoegen** en daarna op **Opslaan**. Elke keer dat je de lijst opent, leest de manager de lokale Windows-gegevens opnieuw. De netwerkstationslijst toont bestaande koppelingen in je eigen sessie. Er wordt geen netwerk doorzocht.

Je kunt ook rechtstreeks in de velden typen, één regel per apparaat. Gebruik een naam of zoekpatroon met * voor camera/USB, een exacte Windows-naam voor printers en bijvoorbeeld `U:|\\server\share` voor een netwerkstation. Een apparaat met een dubbele naam krijgt bij selectie een unieke id:-regel. Controleer die opnieuw na een andere aansluiting of bij terugkeer naar een oudere bèta die alleen namen begrijpt. Bestaande regels blijven behouden. Verwijder een regel uit het veld om de controle te stoppen.

Houd de muis boven het pictogram bij de klok voor de laatste controles van software, USB, printers, NAS en schijf. **OK** betekent dat de controle slaagde, **Fout** geeft een waarschuwing aan, **Uit** betekent dat geen actieve controle is ingesteld en **?** dat de status onbekend is. Dubbelklik voor een nieuwe controle en details. De USB-controle ziet Windows-apparaten, de printercontrole gebruikt de driverstatus en de NAS-controle controleert bereikbaarheid van het pad. Controleer de daadwerkelijke opname en afdruk op de werkplek.

Het menu bij de klok gebruikt WinForms met een eigen weergave. Instellingen, updates, status en programmaherstel gebruiken de gedeelde WPF-opmaak. De bedrijfsnaam en het logo stel je in via Instellingen > Huisstijl. De Windows-meldingen, bestandskiezer en bevestigingen van de afzonderlijke updateworker blijven systeemvensters.

Bij een vroege ontgrendeling wacht Startup tot de gedeelde taak vrij is. Dubbele opstartverzoeken worden apart tegengehouden. Test bij de volgende normale start of alle ingestelde programma's precies één keer verschijnen. Bij een te vroege Unlock kan het log de overdracht van de venstercontrole tonen. Bij ontbrekende programma's kun je App\Start.vbs gebruiken of via het systeemvak Ontbrekende programma's starten kiezen. Test ook of de donatiemelding van digiCamControl verdwijnt. Alleen bij ingeschakelde donatiecontrole, een herkende melding en het juiste proces wordt de melding gesloten.

## Praktijkcontrole

De applicatiecode van 3.2.1 is gelijk aan die van 3.2.1 RC2. De beheerder meldde dat RC2 goed lijkt te draaien en gaf toestemming voor stabiele publicatie.

Controleer op de Windows 11 Pro-werkplek na de overstap de volgende punten voor zover van toepassing.

- Vernieuw het dashboard tweemaal. Controleer de voortgang, zichtbare vorige meting en terugkeer van de knoppen. Probeer bij een onbereikbaar teststation opnieuw zodra de verbinding terug is. Sluit een zoekvenster en annuleer een proefcontrole tijdens het zoeken.
- Vergelijk de lokale instellingen, bedrijfsnaam, het logo en de netwerkpaden met de oorspronkelijke waarden.
- Controleer bij de update en rollback dat de drie programma's hun proces-ID behouden. Controleer UpdateHistory.log en de versie en PID in TrayReady.json.
- Test bij een geplande aanmelding en koude start de bestaande ARSO-instellingen, ontgrendeling, donatiemelding en focus van ID Photos Pro. Laat het registerbeleid intact.
- Test de camera met een proefopname, de printer met een proefafdruk en de NAS met een testbestand zonder klantgegevens. Controleer de werkplekstatus en het systeemvak.

Na een rollback staat de modus op manual. Kies voor normaal gebruik stable en idle. De geïnstalleerde worker met protocol 1 kan na publicatie rechtstreeks van 3.2.0 naar 3.2.1. Controleer bij vrijgave de versie in de documentatie, pas de tagcontrole alleen voor de goedgekeurde versie aan en valideer de definitieve commit opnieuw vóór de tag.

## Testgrenzen

Diagnostics.ps1 simuleert startblokkades en beveiligingsstatussen. Responsiveness.ps1 test de echte WPF-berichtverwerking en achtergrondprocessen met kunstmatig vertraagde meetgegevens. Monitoring.ps1 gebruikt fictieve PnP-apparaten, printerstatussen en afdruktaken om de detectie, historie, filters en bewaartermijn te testen. Validate.ps1 controleert PowerShell 5.1, WPF/XAML, NotifyIcon, migratie, versies, RSA en herstel. Folders.ps1 controleert proefweergave, filters, bewaartermijn, beveiligde bestanden en definitief verwijderen op tijdelijke bestanden. Integration.ps1 gebruikt een wegwerprunner met een tijdelijke testsleutel, een lokale downloadvervanger, echte taakregistratie, mapwissels, systeemvak en herstel. Published.ps1 installeert na publicatie de via SHA256 gecontroleerde versie 3.3.0-beta.1 op een wegwerprunner en laat het systeemvak de bèta via GitHub installeren. De test controleert versie, back-up, instellingen, updategeschiedenis en nieuwe systeemvak-PID. Startup.ps1 test de taakvolgorde met drie tijdelijke programma’s en twee gelijknamige testmeldingen. De test vergelijkt het echte voorgrondvenster na opstarten en na de afzonderlijk aangeroepen ontgrendeltaak. Een testprogramma verplaatst de focus na de wachttijd naar een ander venster. De test controleert daarna herstel en bevestiging en bedient de systeemvakactie met een geblokkeerd hoofdvenster en een dialoog. De runner simuleert LockApp, Explorer, ShellExperienceHost en een geweigerd activeringsverzoek. De test controleert in beide scenario’s de volgorde, één overdracht en vier seconden stabiele voorgrond met echte testvensters. Views.ps1 meet kort het geheugengebruik van het systeemvak en controleert na afsluiten op overgebleven directe kindprocessen. Windows zelf wordt op de runner niet vergrendeld. Views.ps1 bedient de Windows-bestandskiezer met tijdelijke testbestanden en vraagt de lokale apparaatlijsten van de runner op. Voor het kiezen en opslaan van apparaten en de schermafbeeldingen gebruikt de test fictieve gegevens. Deze integratietests zijn uitsluitend voor GitHub-hosted Windows-runners.

### Lokale publicatiehulp

Gebruik desgewenst `powershell.exe -NoProfile -ExecutionPolicy Bypass -File tools/Publiceren.ps1` in een lokale git-clone van de repository. Vereist Git, GitHub CLI en `gh auth login` met het juiste account. Het script vraagt bevestiging en pusht broncode naar main zonder force-push. Er wordt nog geen release-tag gemaakt.

Na rollback wordt een eerder mislukte versie niet automatisch opnieuw geïnstalleerd; handmatig opnieuw proberen blijft mogelijk. De tests controleren ook RSA-handtekeningverificatie en afwijzing van een gewijzigd manifest.

# Changelog

## 3.3.0-beta.2

- Instellingen en de toolbox controleren servernamen en dubbele stations op dezelfde manier. De keuze om een station mee te tellen blijft ook behouden bij een extra afsluitende backslash.
- De Net Use-toolbox heeft drie pagina’s voor verbindingen, netwerkdiagnose en lokale netwerkgegevens met historie.
- Test één server op naamomzetting, ping en SMB-bereikbaarheid. Controleer een netwerkmap op leestoegang en bekijk waar mogelijk de actieve SMB-versie.
- Een aparte schrijftest meet na toestemming de doorvoer met een tijdelijk bestand van 8 MiB en controleert de inhoud met SHA256.

## 3.3.0-beta.1

- De Net Use-toolbox in het systeemvak beheert netwerkstations en UNC-mappen zonder letter. Je kunt Windows-koppelingen bekijken, gedeelde mappen op een opgegeven server opvragen, de toegang testen en verbindingen maken of ontkoppelen.
- Per verbinding kies je handmatig of automatisch beheer en of de controle meetelt voor de werkplekstatus. Referenties blijven in Windows Referentiebeheer.
- De werkplekcontrole gebruikt voor paden zonder letter een UNC-nummer. De toolbox toont de paden lokaal. Voorheen ingestelde stations blijven behouden.

## 3.2.1

- Stabiele uitgave met dezelfde applicatiecode als 3.2.1 RC2. Updaten kan rechtstreeks vanaf 3.2.0 en RC2. Instellingen en kanaalkeuze blijven behouden.
- Nieuwe werkplekken beginnen zonder programma’s. Bestaande werkplekken behouden hun programma’s. Automatisch starten bij aanmelden en ontgrendelen kan per gebruiker uit.
- De manager controleert de voorgrond na ontgrendeling en herkent Windows Verkenner en ShellExperienceHost. In het systeemvak kun je het voorkeursprogramma handmatig naar voren halen.
- Het dashboard kan de status van Smart App Control afzonderlijk tonen. De instelling verandert de Windows-beveiliging niet.

## 3.2.1 RC2 (3.2.1-beta.9)

- Herstelt de volgorde van bèta 7. De manager probeert eerst het gekozen venster te activeren en controleert daarna opnieuw welk proces vooraan staat.
- Naast Windows Verkenner herkent de manager ShellExperienceHost aan het exacte pad en de Windows-sessie. Opstart.log vermeldt de bron van de wissel en behoudt de tijdmeting van RC1.
- De Windows-tests simuleren beide systeemprocessen en controleren de activering met een echt dialoogvenster. ARSO en de bootstrap blijven ongewijzigd.

## 3.2.1 RC1 (3.2.1-beta.8)

- Bij ontgrendeling wisselt de manager direct vanuit Windows Verkenner na controle van pad en sessie. Het log vermeldt de eerste voorgrondmeting in milliseconden, gevolgd door een aparte bevestiging na vier stabiele seconden.
- De ontgrendeltaak laadt alleen de benodigde onderdelen en slaat venstercontroles over als de voorkeur al is bevestigd en er geen donatiecontrole nodig is.
- De Windows-tests meten de wisseltijd met testvensters, controleren op dubbele activering en meten kort het geheugen en de procesafsluiting van het systeemvak. Het standaardkanaal blijft Stable.

## 3.2.1-beta.7

- De manager stelt de voorgrondactie uit zolang het vergrendelscherm vooraan staat.
- Na een geweigerd activeringsverzoek kan de manager ook vanuit Windows Verkenner naar het voorkeursprogramma wisselen. Hij controleert het pad van Verkenner en de Windows-sessie. Opstart.log vermeldt vanuit welk programma de wisseling is geprobeerd.
- De Windows-test simuleert de overgang van LockApp naar Explorer en controleert het resultaat met een echt dialoogvenster. ARSO en de wachttijden blijven ongewijzigd.

## 3.2.1-beta.6

- Onder Algemeen kun je automatisch starten bij aanmelden en ontgrendelen uitzetten. De drie Windows-taken behouden hun status bij herinstallatie. Handmatig starten blijft mogelijk.
- De ontgrendeltaak controleert of het actieve venster stabiel is en kiest een bruikbaar venster van het geverifieerde programma. Een dialoog die het hoofdvenster blokkeert krijgt voorrang.
- Met **Voorkeursprogramma naar voorgrond** in het systeemvak kun je de keuze opnieuw toepassen. De actie start of sluit geen werkprogramma’s.
- Opstart.log onderscheidt geweigerde activering, een gewijzigde voorgrond en een uitgeschakeld of niet reagerend venster. De diagnose gebruikt procesnummers en aantallen zonder venstertitels.

## 3.2.1-beta.5

- Bij ontgrendeling bevestigt de manager het gekozen hoofdvenster na vier seconden op de voorgrond. Neemt een ander ingeschakeld programma uit de lijst aan het einde van de wachttijd de voorgrond over, dan volgt één extra poging.
- Een Windows-test controleert de late wisseling en het herstel met echte testvensters. ARSO, startvolgorde en bootstrap blijven ongewijzigd.

## 3.2.1-beta.4

- De systeemvaktimer plant en voert taken apart uit. Opstartvoorwaarden, wachttijden, pogingen en rapportage zijn losgemaakt van het scherm. Een laat verschenen proces wordt vóór een nieuwe poging opnieuw gecontroleerd.
- Opstarten, systeemvak en hosts gebruiken een gedeelde logindeling. Bij een schrijfblokkade blijft het systeemvak bereikbaar en meldt het proces na herstel hoeveel regels zijn gemist.
- Extra tests voor intervallen, gemiste logregels, een afgebroken controle en herstel. Geen wijziging aan bootstrap, updateworker, ARSO of voorgrondkeuze.

## 3.2.1-beta.3 (in ontwikkeling)

- Kies onder Programma’s welk hoofdvenster na aanmelding of ontgrendeling vooraan moet staan. De keuze blijft bij verplaatsen en hernoemen behouden.
- De manager controleert twee seconden of het hoofdvenster vooraan blijft en probeert het kort opnieuw. Bij focusverlies toont de diagnose waar mogelijk de andere programmanaam.

## 3.2.1-beta.2

- Onder Algemeen kan Smart App Control alleen als informatie worden getoond. Andere waarschuwingen blijven meetellen.
- Opstarten, afhankelijkheden, vensteracties en herstel delen één procescontrole. Gelijknamige EXE’s in verschillende mappen worden onderscheiden. Handmatig herstarten controleert de selectie en startvoorwaarden vóór het sluiten.
- Schijfruimte wordt bij opstarten en in het dashboard gelijk beoordeeld. Een onleesbare capaciteit geeft een waarschuwing. Oude getallen in tekstvorm worden numeriek vergeleken.
- Uitgesteld automatisch netwerkherstel blijft automatisch en respecteert onderhoud en eerdere aanmeldfouten.
- Automatische mapcontrole valideert de werkplekinstellingen opnieuw vóór de uitvoering. Overlappende actieve mapregels worden beide overgeslagen.
- Versiegegevens komen uit version.json. De release gebruikt dezelfde Windows-tests als main. De installatietest vergelijkt elk pakketbestand.

## 3.2.1-beta.1

- Werkplek Manager begint op nieuwe pc’s met een lege programmalijst. Bestaande werkplekken behouden hun instellingen en pasfotofuncties.
- Herkende blokkades door Windows pauzeren automatische startpogingen per programma. Handmatig opnieuw proberen blijft mogelijk.
- Dashboard met Microsoft Defender, Smart App Control en uitgebreidere foutmeldingen voor netwerkstations.
- De technische namen en het bootstrapprotocol blijven ongewijzigd.

## 3.2.0

- Eerste stabiele GitHub-release na de praktijkcontrole van RC2. Het standaardkanaal blijft Stable en bootstrapprotocol 1 blijft geldig.
- Het systeemvak toont een groen rondje met wit vinkje bij een geslaagde controle. De waarschuwing blijft zichtbaar bij fouten.

## 3.2.0 RC2 (3.2.0-beta.11)

- Logboek en taakhost gebruiken de bovenliggende werkmap zodat de manager de App-map tijdens updates kan vervangen.
- Periodiek herstel van ontbrekende netwerkstations via Windows en een snelkoppeling naar Referentiebeheer.
- Status per stationsletter, controle van de doelmap en bescherming tegen dubbele of bezette letters.
- De netwerkstap bij het opstarten wacht maximaal vijf seconden. Bootstrapprotocol 1 blijft geldig.

## 3.2.0 RC1 (3.2.0-beta.10)

- Voortgang en tijdstip in het dashboard. Een trage NAS houdt lokale resultaten niet tegen. Vernieuwen start geen dubbele controle.
- Tijdens het opstarten blijven netwerk- en apparaatcontroles bedienbaar. De keuzelijsten in Instellingen laden op de achtergrond.
- Proefcontrole van mappen kan worden geannuleerd. Diagnose-export wacht op actuele resultaten.
- Het updatekanaal blijft standaard stable. De bestaande bootstrap blijft bruikbaar.

## 3.2.0-beta.9

- Afzonderlijke status per ingestelde camera, USB-apparaat, printer en wachtrij. Herstel wordt zichtbaar bij een volgende geslaagde meting.
- Meldingen voor papier, inkt of toner en mogelijke afdrukproblemen op basis van beschikbare Windows-gegevens.
- Lokale werkplekhistorie voor 30 dagen met categorie- en statusfilter en zonder klantgegevens. Bootstrapprotocol 1 blijft geldig.

## 3.2.0-beta.8

- Bestandslimiet per map, uitsluitingen, controle-interval en historie met alleen aantallen. De volledige map wordt overgeslagen boven de limiet.
- Tien lokale configuratieback-ups, import en export. Herstel van instellingen vereist bevestiging.
- Laatste opstartcontrole toont processtatus, startpogingen, tijden, donatiemelding en voorgrondcontrole. Bootstrapprotocol 1 blijft geldig.

## 3.2.0-beta.7

- Werkplekdashboard met programma- en apparaatstatus, laatste mapcontrole en updates, diagnose en herstelknoppen.
- Meldingen bij statuswijzigingen en herstel met een instelbare stille periode, vertraagde NAS-waarschuwingen en kritiek niveau voor schijfruimte.
- Onderhoudsmodus voor 15 minuten, één uur of tot de volgende Windows-herstart. Bootstrapprotocol 1 blijft geldig.

## 3.2.0-beta.6

- Mapcontrole in het systeemvak met proefcontrole en een bewaartermijn per lokale werkmap of NAS-map.
- Kies bestandsfilters en optioneel submappen. Automatisch definitief verwijderen staat standaard uit en vereist bevestiging per regel.
- Pauzeer regels en bekijk de aantallen van de laatste ronde. Regels staan buiten App. Bootstrapprotocol 1 blijft geldig.

## 3.2.0-beta.5

- Programma's toevoegen en bestaande EXE-paden wijzigen via de Windows-bestandskiezer.
- Startvoorwaarden kiezen met vinkjes bij eerdere actieve programma's. Ongeldige keuzes blijven zichtbaar om ze te kunnen herstellen.
- Doorzoekbare lijsten voor camera/USB, printers en gekoppelde netwerkstations, naast handmatige invoer.
- Het systeemvakpictogram toont de laatste status van software, USB, printers, NAS en schijf bij aanwijzen.
- De opstartvolgorde, vensterfocus, camera-instellingen en het bootstrapprotocol blijven ongewijzigd bij de update.

## 3.2.0-beta.4

- Vroege ontgrendeling onderdrukt het starten van de programma’s niet meer. Dubbele opstartverzoeken worden apart afgevangen.
- Het systeemvak controleert na programmaherstel ook vertraagde donatiemeldingen van de ingestelde camera-app.
- Gedeelde vormgeving voor systeemvakmenu, instellingen, software-updates, diagnose en herstel. Nederlandse velden, een tabblad Huisstijl en een logokiezer.
- De tests gebruiken tijdelijke vensters, lokale voorbeeldgegevens en de bestaande updater van bèta 3. Bootstrapprotocol 1 blijft geldig.
- De beheerder bevestigde de update van bèta 2 naar bèta 3, rollback en terugkeer naar bèta 3. De nieuwe versie en de overige praktijkcontroles moeten nog op de werkplek worden bevestigd.

## 3.2.0-beta.3

- Testrelease voor de automatische update vanaf de gepubliceerde bèta 2.
- Versie zichtbaar in WPF, het systeemvak en het logboek. Geen functionele wijzigingen aan de werkplek of de updater. Bootstrapprotocol 1 blijft geldig.
- Windows-runner gebruikt het echte voorgaande releasepakket en de automatische systeemvakcontrole. De fysieke Windows 11-proef blijft afzonderlijk nodig.

## 3.2.0-beta.2

- RSA-3072 via macOS, vaste publieke sleutel en onafhankelijke verificatie van de installatie-ZIP.
- Veilige JSON-vervanging in PowerShell 5.1 en hercontrole van de instellingen vlak voor de wissel.
- Expliciete pakketlijst, vastgelegde checkout-versie en verplichte Windows-integratieproef voor publicatie.
- Test van de publieke download na publicatie met kunstmatige beginversie. Praktijkproef met twee releases op Windows 11 Pro staat open.

## 3.2.0-beta.1 — first candidate

- Based on actual 3.1.4 source; ARSO, WPF startup, tray monitoring and local configuration retained.
- GitHub Releases updater, stable/beta selection, manual/notify/idle/startup modes.
- Signed manifest (RSA/SHA-256), pinned local public key, SHA-256 package verification.
- Staged replacement, previous versions, transaction journal, tray startup confirmation and recovery.
- Update menu, status, history and rollback; manual rollback switches automatic updates to manual.
- Windows PowerShell 5.1 validation and tag-triggered signed release workflow.
- New bootstrap protocol 1; bootstrap/worker upgrades that change the protocol require manual installation.
- Candidate: no Windows hardware, ARSO, end-to-end update or release workflow execution verified yet.
- Generic default branding; local company name and logo configurable. No general software license granted.

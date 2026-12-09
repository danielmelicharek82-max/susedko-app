// lib/widgets/profession_picker.dart
// Výber profesií: hľadanie + "Najčastejšie" + 18 kategórií (dlaždice). Rodič drží výber a rozhoduje o pravidlách (max počet, tovar výlučne).
import 'package:flutter/material.dart';
import 'package:easy_localization/easy_localization.dart';

const String kGoodsKey = 'prof_tovary_vyrobky';

class _Cat {
  final String id, icon;
  final int color;
  final List<String> profs;
  const _Cat(this.id, this.icon, this.color, this.profs);
}

const List<_Cat> _kCats = [
  _Cat('domacnost', '🛠️', 0xFFF59E0B, ['prof_instalater', 'prof_elektrikar', 'prof_kurenar', 'prof_plynar', 'prof_klampiar', 'prof_zvarac', 'prof_oprava_spotrebicov', 'prof_zamocnik', 'prof_maliar', 'prof_murar', 'prof_sadrokarton', 'prof_obkladac', 'prof_podlahar', 'prof_montaz_nabytku', 'prof_stolar', 'prof_hodinovy_manzel', 'prof_oprava_naradia', 'prof_brusic_nozov', 'prof_cykloopravar', 'prof_sklenar', 'prof_rolety_zaluzie', 'prof_brany']),
  _Cat('stavba', '🏗️', 0xFFEA580C, ['prof_strechar', 'prof_tesar', 'prof_sindliar', 'prof_kominar', 'prof_kachliar', 'prof_fasadar', 'prof_izolater', 'prof_buracie_prace', 'prof_betonar', 'prof_zeleziar', 'prof_oknar', 'prof_montaz_dveri', 'prof_montaz_kuchyn', 'prof_lecenar', 'prof_dlazdic_exterier', 'prof_dlazba_zamkova', 'prof_studniar', 'prof_bagrista', 'prof_asfalter']),
  _Cat('technika', '❄️', 0xFF0EA5E9, ['prof_klimatizaciar', 'prof_chladiar', 'prof_servis_klimatizacii', 'prof_revizny_technik', 'prof_bleskozvodar', 'prof_alarmy_kamery', 'prof_fotovoltika', 'prof_servis_kotlov', 'prof_servis_okien', 'prof_bazenar', 'prof_servis_bazenov', 'prof_zavlahy', 'prof_tepelne_cerpadla']),
  _Cat('upratovanie', '🧹', 0xFF8B5CF6, ['prof_upratovanie', 'prof_pomoc_domacnosti', 'prof_tepovanie', 'prof_zehlenie', 'prof_umyvanie_okien', 'prof_deratizacia', 'prof_dezinsekcia']),
  _Cat('zahrada', '🌳', 0xFF16A34A, ['prof_zahradnik', 'prof_drevorubac', 'prof_arborista', 'prof_plotar', 'prof_traktorista']),
  _Cat('stahovanie', '🚚', 0xFF64748B, ['prof_stahovacie_sluzby', 'prof_vypratavanie', 'prof_kurier', 'prof_dovoz_materialu', 'prof_odtahova_sluzba', 'prof_transfer_letisko', 'prof_preprava_osob']),
  _Cat('auto', '🚗', 0xFFDC2626, ['prof_automechanik', 'prof_pneuservis', 'prof_autoklampiar', 'prof_autoelektrikar']),
  _Cat('tovary', '🛍️', 0xFF0D9488, ['prof_tovary_stavebny_material', 'prof_tovary_okna_dvere', 'prof_tovary_podlahy_obklady', 'prof_tovary_nabytok_miera', 'prof_tovary_kovovyroba', 'prof_tovary_naradie_stroje', kGoodsKey]),
  _Cat('prenajom', '🔑', 0xFF0891B2, ['prof_prenajom_stroje', 'prof_prenajom_lesenie', 'prof_prenajom_naradie', 'prof_prenajom_plosiny', 'prof_prenajom_dodavky', 'prof_prenajom_privesy', 'prof_prenajom_zahrada', 'prof_prenajom_cistiace']),
  _Cat('starostlivost', '❤️', 0xFFF43F5E, ['prof_opatrovatelka_seniorov', 'prof_opatrovatelka_deti', 'prof_zdravotny_asistent', 'prof_porodna_asistentka', 'prof_fyzioterapeut', 'prof_maser', 'prof_psycholog', 'prof_logoped', 'prof_ergoterapeut', 'prof_nutricny_terapeut', 'prof_trener']),
  _Cat('zvierata', '🐾', 0xFF059669, ['prof_starostlivost_zvierata', 'prof_veterinar_hospodarske', 'prof_strihac_oviec', 'prof_podkuvac_koni', 'prof_psi_strihac', 'prof_vycvik_psov', 'prof_veterinar_domace']),
  _Cat('krasa', '💅', 0xFFD946EF, ['prof_kozmeticka', 'prof_kadernicka', 'prof_barberka', 'prof_nechtarka', 'prof_pedikerka', 'prof_lash_stylistka', 'prof_brow_stylistka', 'prof_skin_expert', 'prof_beauty_konzultantka', 'prof_vizazistka', 'prof_permanentny_makeup', 'prof_piercer', 'prof_spa_terapeutka', 'prof_tater', 'prof_koloristka', 'prof_kozmeticka_maserka', 'prof_laminacia_rias']),
  _Cat('vzdelavanie', '📚', 0xFF2563EB, ['prof_doucovatel', 'prof_lektor', 'prof_jazykovy_lektor', 'prof_hudobny_ucitel', 'prof_instruktor_plavania', 'prof_instruktorka_tanca', 'prof_instruktor_jazdy']),
  _Cat('eventy', '🎉', 0xFFFBBF24, ['prof_organizator_podujati', 'prof_fotograf', 'prof_kameraman', 'prof_dj', 'prof_hudobnik', 'prof_barman', 'prof_grilmajster', 'prof_pilot', 'prof_kuchar', 'prof_cukrar', 'prof_pekar', 'prof_catering']),
  _Cat('remesla', '🏺', 0xFF92400E, ['prof_kovac', 'prof_kosikar', 'prof_hrnciar', 'prof_koziar', 'prof_restaurator', 'prof_calunik', 'prof_lakyrnik', 'prof_krajcir']),
  _Cat('it', '💻', 0xFF6366F1, ['prof_smart_home', 'prof_servis_pc', 'prof_servis_mobilov', 'prof_programator', 'prof_webdesigner', 'prof_grafik']),
  _Cat('financie', '💼', 0xFF0F766E, ['prof_uctovnik', 'prof_pravnik', 'prof_notar', 'prof_financny_poradca', 'prof_realitny_makler', 'prof_poistny_poradca', 'prof_prekladatel']),
  _Cat('projekcia', '📐', 0xFF7C3AED, ['prof_projektant', 'prof_architekt', 'prof_statik', 'prof_geodet', 'prof_stavebny_dozor', 'prof_stavebny_inzinier', 'prof_energeticky_certifikator', 'prof_technik_poziarnej_ochrany', 'prof_znalec']),
  _Cat('ostatne', '➕', 0xFF64748B, ['prof_ostatne']),
];
const List<String> _kTop = ['domacnost', 'stavba', 'upratovanie', 'zahrada', 'stahovanie', 'technika', 'auto', 'tovary', 'prenajom'];
const List<String> _kQuick = ['prof_elektrikar', 'prof_instalater', 'prof_murar', 'prof_maliar', 'prof_upratovanie', 'prof_zahradnik', 'prof_stahovacie_sluzby', 'prof_kurenar', 'prof_oprava_spotrebicov', 'prof_montaz_nabytku'];
const List<String> _kHidden = ['prof_stahovanie', 'prof_it_technik', 'prof_nail_artist'];
// slová, podľa ktorých sa profesia hľadá okrem názvu (zmiešané jazyky, bez diakritiky)
const Map<String, String> _kKw = {
  'prof_elektrikar': 'zasuvka svetlo istic elektrina rozvadzac kabel prud electric socket wiring licht steckdose',
  'prof_instalater': 'voda potrubie bojler wc umyvadlo sifon kohutik odpad kvapkajuci plumber pipe tap leak wasser rohr',
  'prof_kurenar': 'kurenie radiator kotol vykurovanie topeni heating boiler heizung',
  'prof_plynar': 'plyn plynovy gas',
  'prof_klampiar': 'odkvap zlab plech oplechovanie gutter',
  'prof_zvarac': 'zvaranie welding schweissen',
  'prof_oprava_spotrebicov': 'pracka chladnicka sporak mraznicka umyvacka rura washing machine fridge waschmaschine',
  'prof_zamocnik': 'zamok kluc dvere lock key schloss',
  'prof_maliar': 'malovanie natier stena farba paint wall streichen',
  'prof_murar': 'murovanie omietka stena zed brick plaster mauern',
  'prof_sadrokarton': 'sadrokarton priecka podhlad drywall',
  'prof_obkladac': 'kachlicky dlazba obklad kupelna kuchyna tile fliesen',
  'prof_podlahar': 'podlaha laminat parkety vinyl floor boden',
  'prof_montaz_nabytku': 'nabytok skrina postel ikea furniture assembly moebel',
  'prof_stolar': 'okno dvere drevo truhlar wood carpenter tischler',
  'prof_upratovanie': 'uklid cistenie byt dom cleaning putzen reinigung',
  'prof_zahradnik': 'zahrada travnik kosenie zivy plot garden lawn garten rasen',
  'prof_stahovacie_sluzby': 'stahovanie presun moving umzug',
  'prof_hodinovy_manzel': 'drobne opravy handyman muz pre vsetko',
  'prof_automechanik': 'auto servis oprava brzdy olej car repair',
  'prof_strechar': 'strecha krytina roof dach',
  'prof_klimatizaciar': 'klima klimatizacia air conditioning',
  'prof_fotovoltika': 'solar panel fotovoltaika solarni',
  'prof_servis_pc': 'pocitac notebook pc computer virus laptop',
  'prof_servis_mobilov': 'mobil telefon displej phone smartphone handy',
  'prof_doucovatel': 'doucovanie matematika skola ucitel tutor nachhilfe',
  'prof_kadernicka': 'strih vlasy hair friseur',
  'prof_kozmeticka': 'plet tvar kozmetika face facial',
  'prof_maser': 'masaz massage',
  'prof_fotograf': 'foto svadba photo wedding hochzeit',
  'prof_opatrovatelka_seniorov': 'senior babka dedko starostlivost elderly care pece',
  'prof_opatrovatelka_deti': 'deti hlidani pestunka babysitter kinder',
  'prof_umyvanie_okien': 'okna window cleaning fenster',
  'prof_vypratavanie': 'vypratavanie byt pivnica pozostalost clearance entruempelung',
  'prof_tepovanie': 'koberec sedacka cistenie carpet sofa teppich',
  'prof_deratizacia': 'mysi potkany hlodavce mice rats',
  'prof_dezinsekcia': 'mravce stehlata ploštice osy hmyz ants insects wasp',
  'prof_kominar': 'komin chimney schornstein',
  'prof_plotar': 'plot fence zaun',
  'prof_veterinar_domace': 'pes macka zviera vet dog cat tierarzt',
  'prof_psi_strihac': 'pes strihanie dog groom hund',
  'prof_tovary_stavebny_material': 'stavebny material cement tehla betón omietka maltovina sadrokarton izolacia baumaterial building',
  'prof_tovary_okna_dvere': 'okna dvere okno dvere plastove hlinikove drevene fenster tur window door brana',
  'prof_tovary_podlahy_obklady': 'podlahy obklady dlazba laminat parkety vinyl koberec plytky boden fliesen flooring tiles',
  'prof_tovary_nabytok_miera': 'nabytok na mieru kuchyna skrina vstavana nabytek mobel massmobel custom furniture',
  'prof_tovary_kovovyroba': 'kovovyroba zamocnicke vyrobky zabradlie brana plot ocel nerez schody metal metallbau',
  'prof_tovary_naradie_stroje': 'naradie stroje naradi stroje werkzeug maschinen vrtacka brusky tools machinery',
  'prof_tovary_vyrobky': 'tovar vyrobky predaj kupit kupa zbozi goods buy shop produkty jedlo med nabytok domaci produkt waren kaufen',
};

// v187: doplnkove slova (SK/CZ/EN/DE/PL/HU/ES) pre vsetky profesie
const Map<String, String> _kKw2 = {
  'prof_prenajom_stroje': 'prenajom pozicovna stavebne stroje bager minibager zhutnovac vibracna doska pronajem pujcovna rental excavator compactor baumaschine mieten wynajem maszyny budowlane berles epitoipari gep alquiler maquinaria',
  'prof_prenajom_lesenie': 'prenajom lesenie debnenie podlahy pronajem lesení bedneni scaffolding formwork geruest schalung rusztowanie szalunek allvany zsaluzat andamio encofrado',
  'prof_prenajom_naradie': 'prenajom naradie pozicovna vrtacka kladivo brusky pila pronajem nářadí pujcovna tool rental drill werkzeug verleih narzedzia wypozyczalnia szerszam berles herramientas alquiler',
  'prof_prenajom_plosiny': 'prenajom plosina zdvihak nuzkova plosina vysokozdvizny pronajem plosina scissor lift cherry picker hebebuehne podnosnik emelo platform plataforma elevadora grua',
  'prof_prenajom_dodavky': 'prenajom dodavka nakladne auto auto pozicovna pronajem dodavka autopujcovna van truck rental transporter lkw mieten wynajem vana furgon teherauto bereles furgoneta camion alquiler',
  'prof_prenajom_privesy': 'prenajom privesny voziky privesy pronajem privesu trailer anhaenger vermietung przyczepa wynajem utanfuto remolque alquiler',
  'prof_prenajom_zahrada': 'prenajom zahradna technika kosacka drvic stiepok motorova pila vertikutator pronajem zahradni technika lawn mower chipper gartengeraete rasenmaeher kosiarka sprzet ogrodniczy kerti gep cortacesped',
  'prof_prenajom_cistiace': 'prenajom cistiace stroje odvlhcovac vysavac tepovac vysusovac vlhkost pronajem cisticich stroju odvlhcovac cleaning machine dehumidifier carpet cleaner reinigungsmaschine entfeuchter osuszacz maszyna czyszczaca parátlanító deshumidificador',
  'prof_transfer_letisko': 'letisko transfer odvoz na letisko airport transfer taxi shuttle flughafen transfer lotnisko transfer repuloter transzfer aeropuerto traslado',
  'prof_preprava_osob': 'preprava osob skupina minibus autobus zajazd vylet svadba bus group transport passenger charter personenbefoerderung przewoz osob szemelyszallitas transporte personas',
  'prof_oprava_naradia': 'naradie vrtacka brusko pila oprava tools drill repair werkzeug narzedzia szerszam herramientas',
  'prof_brusic_nozov': 'noz nozy nuzky brusenie brusic knife sharpening messer schleifen noze ostrzenie kes elezes cuchillo afilar',
  'prof_cykloopravar': 'bicykel bike koleso retaz bicycle cycle fahrrad rower kerekpar bicicleta',
  'prof_sklenar': 'sklo okno rozbite sklo zrkadlo glass window mirror glas spiegel szklo szklarz uveg tukor cristal vidrio espejo',
  'prof_rolety_zaluzie': 'roleta zaluzia siet proti hmyzu blinds shutter rolladen jalousie rolety zaluzje redony persiana',
  'prof_brany': 'brana garaz garazova brana branka motor gate garage door tor garagentor brama garaz kapu garazs puerta garaje',
  'prof_tesar': 'strecha krov drevena konstrukcia pergola carpenter roof truss zimmermann dachstuhl ciesla acs carpintero techumbre',
  'prof_sindliar': 'sindel strecha krytina shingle roof dachdecker dach gont',
  'prof_kachliar': 'kachle krb pec komb fireplace stove kamin kachelofen kominek kandallo kalyha chimenea estufa',
  'prof_fasadar': 'fasada zatepl omietka facade insulation plaster fassade elewacja homlokzat fachada',
  'prof_izolater': 'izolacia zateplenie polystyren vata insulation isolierung dammung izolacja szigeteles aislamiento',
  'prof_buracie_prace': 'demolacia bursanie vybur kuvanie demolition breaking abbruch rozbiorka bontas demolicion',
  'prof_betonar': 'beton betonaz zaklad podlaha estrich concrete screed fundament betoniarz hormigon',
  'prof_zeleziar': 'armovanie ocel vystuz rebar reinforcement bewehrung zbrojenie vasalas armadura',
  'prof_oknar': 'okna plastove okna montaz okien windows installation fenster einbau okna montaz ablak beszereles ventanas',
  'prof_montaz_dveri': 'dvere zarubna interierove dvere door installation turen einbau drzwi montaz ajto beszereles puertas',
  'prof_montaz_kuchyn': 'kuchyna kuchynska linka pracovna doska kitchen installation kuchenmontage kuchnia montaz konyha beszereles cocina',
  'prof_lecenar': 'lesenie fasada scaffolding geruest rusztowanie allvany andamio',
  'prof_dlazdic_exterier': 'dlazba terasa chodnik pavers patio terrace pflaster terrasse kostka taras burkolas terraza',
  'prof_dlazba_zamkova': 'zamkova dlazba chodnik parkovisko dlazdenie paving driveway pflaster kostka brukowa kocka burkolat',
  'prof_studniar': 'studna vrt voda well drilling brunnen studnia kut pozo',
  'prof_bagrista': 'bager zemne prace vykop excavator digging bagger koparka kotrogep excavadora',
  'prof_asfalter': 'asfalt cesta parkovisko asphalt road driveway paving aszfalt asfalto',
  'prof_chladiar': 'chladenie chladiaci box mraznicka refrigeration cooling kuhlung chlodnictwo hutes refrigeracion',
  'prof_servis_klimatizacii': 'klima servis cistenie plnenie air conditioner service klimaanlage wartung klimatyzacja serwis klima szerviz aire acondicionado',
  'prof_revizny_technik': 'revizia elektro revizia komin plyn inspection certificate electrical inspection pruefung revize przeglad felulvizsgalat revision',
  'prof_bleskozvodar': 'bleskozvod hromosvod lightning protection blitzschutz piorunochron villamvedelem pararrayos',
  'prof_alarmy_kamery': 'alarm kamera zabezpecenie security camera cctv alarmanlage monitoring riaszto alarma camara',
  'prof_servis_kotlov': 'kotol servis plynovy kotol boiler service heizkessel wartung kociol serwis kazan szerviz caldera',
  'prof_servis_okien': 'okna servis nastavenie tesnenie window repair fenster reparatur okna serwis ablak javitas',
  'prof_bazenar': 'bazen jacuzzi sauna pool construction schwimmbad basen medence piscina',
  'prof_servis_bazenov': 'bazen cistenie chemia filtrovanie pool service poolpflege basen serwis medence karbantartas piscina mantenimiento',
  'prof_zavlahy': 'zavlaha polievanie trysky irrigation sprinkler bewasserung nawadnianie ontozes riego',
  'prof_tepelne_cerpadla': 'tepelne cerpadlo vykurovanie heat pump warmepumpe pompa ciepla hoszivattyu bomba de calor',
  'prof_pomoc_domacnosti': 'pomoc v domacnosti varenie nakup house help haushaltshilfe pomoc domowa haztartasi segitseg ayuda domestica',
  'prof_zehlenie': 'zehlenie zehlit pranie bielizen ironing laundry buegeln prasowanie vasalas planchar',
  'prof_drevorubac': 'strom rezanie kacanie drevo tree cutting felling baumfallung scinanie drzew favagas tala arboles',
  'prof_arborista': 'strom orez korun stromolezec tree pruning arborist baumpflege przycinanie drzew fametszes poda',
  'prof_traktorista': 'traktor pole orba kosenie tractor field plowing szantas',
  'prof_kurier': 'kurier balik zasielka courier parcel delivery paczka futar mensajero paquete',
  'prof_dovoz_materialu': 'dovoz piesok stavebny material nakladne auto delivery sand gravel material transport kies sand lieferung piasek zwir szallitas homok',
  'prof_odtahova_sluzba': 'odtah auto porucha tow truck breakdown abschleppdienst laweta automentes grua remolque',
  'prof_pneuservis': 'pneumatiky pneu kolesa prezutie vymena kolies disky tire change wheels reifen reifenwechsel opony wymiana kerek gumi neumaticos',
  'prof_autoklampiar': 'karoseria lakovanie preliacenina body repair paint dent karosserie lackierung lakiernik blacharz karosszeria carroceria pintura',
  'prof_autoelektrikar': 'autoelektrika diagnostika svetla baterie car electrics diagnostics elektryk samochodowy autovillamossag electricidad coche',
  'prof_zdravotny_asistent': 'zdravotna sestra injekcia nurse care injection krankenpflege pielegniarka apolo enfermera',
  'prof_porodna_asistentka': 'porodna asistentka tehotenstvo doula midwife hebamme polozna szuleszno matrona',
  'prof_fyzioterapeut': 'fyzio rehabilitacia chrbat bolest physio physiotherapy back pain krankengymnastik fizjoterapia fizioterapia fisioterapia',
  'prof_psycholog': 'psychologia terapia stres uzkost therapy counselling anxiety psychotherapie pszichologus psicologo',
  'prof_logoped': 'logopedia rec speech therapy sprachtherapie logopeda logopedus',
  'prof_ergoterapeut': 'ergoterapia occupational therapy ergotherapie terapia zajeciowa foglalkozasterapia terapia ocupacional',
  'prof_nutricny_terapeut': 'vyziva dieta chudnutie nutrition diet dietitian ernahrung dietetyk dietetikus nutricionista',
  'prof_trener': 'trener cvicenie fitness posilnovna personal trainer coach training trener personalny edzo entrenador',
  'prof_starostlivost_zvierata': 'zviera hlidanie psov macky pet sitting dog walking tierbetreuung opieka nad zwierzetami allatgondozas cuidado mascotas',
  'prof_veterinar_hospodarske': 'krava kon ovca hospodarske zvierata farm vet livestock tierarzt grossvieh weterynarz nagyallat veterinario',
  'prof_strihac_oviec': 'strihanie oviec ovce sheep shearing schafschur strzyzenie owiec juhnyiras esquila',
  'prof_podkuvac_koni': 'podkovy kon farrier horseshoe hufschmied kowal koni patkolo herrador',
  'prof_vycvik_psov': 'vycvik psa kynolog dog training hundetraining tresura psow kutyakiképzes adiestramiento perros',
  'prof_barberka': 'barber brada fusy holenie beard shave bartschnitt broda borbely barbero',
  'prof_nechtarka': 'nechty manikura gel nails manicure naegel paznokcie korom manicura unas',
  'prof_pedikerka': 'pedikura nohy chodidla pedicure feet fusspflege labapolas pedicura',
  'prof_lash_stylistka': 'riasy mihalnice lashes eyelash extensions wimpern rzesy szempilla pestanas',
  'prof_brow_stylistka': 'oboci obocie brows eyebrow augenbrauen brwi szemoldok cejas',
  'prof_skin_expert': 'plet akne skin acne hautpflege cera borapolas piel',
  'prof_beauty_konzultantka': 'kozmetika poradenstvo make up beauty advice beauty beratung doradztwo kosmetyczne szepsegtanacsadas asesoria belleza',
  'prof_vizazistka': 'licenie makeup svadba make up artist visagist makijaz sminkes maquillaje',
  'prof_permanentny_makeup': 'permanentny makeup oboci pery permanent makeup microblading makijaz permanentny tartos smink maquillaje permanente',
  'prof_piercer': 'piercing nausnica nose ear piercing kolczyki testkekszer',
  'prof_spa_terapeutka': 'spa wellness zabal masaz spa treatment zabieg spa kezeles',
  'prof_tater': 'tetovanie tattoo tatowanie tetovalas tatuaje',
  'prof_koloristka': 'farbenie vlasov balayage melir hair color haarfarbe koloryzacja hajfestes tinte',
  'prof_kozmeticka_maserka': 'masaz tvare kozmeticka masaz facial massage gesichtsmassage masaz twarzy arcmasszazs masaje facial',
  'prof_laminacia_rias': 'laminacia rias lash lift wimpernlifting laminacja rzes laminalas lifting pestanas',
  'prof_lektor': 'lektor kurz skolenie instructor course lecturer kurs schulung kurzus',
  'prof_jazykovy_lektor': 'anglictina nemcina jazyk kurz english german language course sprachkurs jezyk kurs nyelvtanfolyam idiomas',
  'prof_hudobny_ucitel': 'klavir gitara spev husle hodiny hudby piano guitar singing music lessons klavier gitarre musikunterricht pianino lekcje muzyki zongora zene',
  'prof_instruktor_plavania': 'plavanie plavecky kurz swimming lessons schwimmunterricht nauka plywania uszas natacion',
  'prof_instruktorka_tanca': 'tanec tanecny kurz dance lessons tanzunterricht taniec tanc baile',
  'prof_instruktor_jazdy': 'autoskola jazdy vodicak driving lessons instructor fahrschule nauka jazdy jogositvany autoescuela',
  'prof_organizator_podujati': 'svadba oslava event party wedding planner eventmanager organizacja imprez rendezveny organizador eventos',
  'prof_kameraman': 'video natacanie strih film videographer videoproduktion kamerzysta videozas videografo',
  'prof_dj': 'dj hudba zabava party svadba music disc jockey muzyka impreza zene',
  'prof_hudobnik': 'kapela spev ziva hudba live band singer musician muzyk zenekar musico',
  'prof_barman': 'bar kokteily napoje cocktails bartender barkeeper koktajle pincer',
  'prof_grilmajster': 'gril grilovanie bbq barbecue grillen grillowanie grillezes parrilla',
  'prof_pilot': 'dron letecke zabery drone aerial pilot drohne fotozas',
  'prof_kuchar': 'varenie jedlo chef cook cooking koch kuchnia szakacs cocinero',
  'prof_cukrar': 'torta dezert kolac cake pastry dessert torte kuchen tort ciasto tarta',
  'prof_pekar': 'chlieb pecivo bakery bread baker brot backerei chleb piekarz pekseg pan panadero',
  'prof_catering': 'catering obed svadba firemny jedlo buffet cateringu etelszolgaltatas',
  'prof_kovac': 'kovanie ocel zeleza forge blacksmith schmied kowal kovacs herrero',
  'prof_kosikar': 'kosik prutie pletenie basket weaving korb kosz kosar cesta',
  'prof_hrnciar': 'keramika hlina hrniec pottery ceramics ton keramik ceramika fazekas ceramica',
  'prof_koziar': 'koza taska opasok leather bag belt leder tasche skora torba bor cuero',
  'prof_restaurator': 'restauracia obnova antik nabytok restoration antique restaurierung renowacja restauralas restauracion',
  'prof_calunik': 'calunnictvo potahy calunenie sedacka upholstery sofa polster tapicerka karpitos tapiceria',
  'prof_lakyrnik': 'lakovanie nabytok brusenie varnish painting furniture lackierer lakiernik festo pintor',
  'prof_krajcir': 'sitie sivanie opravy odevov uprava oblecenia tailor sewing alteration schneider nahen krawiec szycie szabo sastre costura',
  'prof_smart_home': 'inteligentna domacnost smart home automation hausautomation inteligentny dom okos otthon domotica',
  'prof_programator': 'program aplikacia web kod developer software app programmer entwickler programista fejleszto desarrollador',
  'prof_webdesigner': 'web stranka eshop webdesign website webseite strona internetowa weboldal pagina web',
  'prof_grafik': 'logo grafika vizitka design graphic grafik grafikus disenador',
  'prof_uctovnik': 'ucto dane danove priznanie ucetnictvi accounting tax return accountant buchhaltung steuer ksiegowy konyvelo contable impuestos',
  'prof_pravnik': 'zmluva pravo advokat pravnik lawyer contract law attorney rechtsanwalt anwalt prawnik ugyved abogado',
  'prof_notar': 'notar overenie podpisu notary notariell notariusz kozjegyzo notario',
  'prof_financny_poradca': 'financie hypoteka uver investicie financial advisor mortgage finanzberater doradca finansowy penzugyi tanacsado asesor financiero',
  'prof_realitny_makler': 'realitka predaj bytu dom nehnutelnost real estate agent realtor immobilienmakler posrednik nieruchomosci ingatlan agente inmobiliario',
  'prof_poistny_poradca': 'poistenie insurance advisor versicherung ubezpieczenia biztositas seguros',
  'prof_prekladatel': 'preklad tlmocnik translator translation interpreter ubersetzer tlumacz fordito traductor',
  'prof_projektant': 'projekt stavebne povolenie vykresy design drawings building permit planung tervezo proyectista',
  'prof_architekt': 'architekt navrh domu plan house design epitesz arquitecto',
  'prof_statik': 'statika statik nosne konstrukcie structural engineer statiker konstruktor statyk statikus ingeniero estructuras',
  'prof_geodet': 'geodet zameranie pozemok survey land surveyor vermesser geodeta foldmero topografo',
  'prof_stavebny_dozor': 'stavebny dozor kontrola stavby site supervision bauleitung nadzor budowlany muszaki ellenor direccion obra',
  'prof_stavebny_inzinier': 'stavebny inzinier engineer civil engineer bauingenieur inzynier budownictwa epitomernok ingeniero civil',
  'prof_energeticky_certifikator': 'energeticky certifikat energy certificate energieausweis swiadectwo energetyczne energetikai tanusitvany certificado energetico',
  'prof_technik_poziarnej_ochrany': 'poziarna ochrana hasiaci pristroj fire safety extinguisher brandschutz ochrona przeciwpozarowa tuzvedelem proteccion incendios',
  'prof_znalec': 'znalec posudok odhad expert appraisal valuation gutachter rzeczoznawca szakerto perito',
  'prof_ostatne': 'ine ostatne other iny sonstiges inne egyeb otros',
  'prof_elektrikar': 'elektryk gniazdko prad villanyszerelo konnektor electricista enchufe',
  'prof_instalater': 'hydraulik rura kran cieknie vizszerelo csap csovezetek fontanero grifo tuberia fuga',
  'prof_kurenar': 'ogrzewanie kaloryfer futes calefaccion',
  'prof_plynar': 'gaz gazszerelo gasista',
  'prof_klampiar': 'rynna blacharz badogos lemez canalon',
  'prof_zvarac': 'spawacz hegeszto soldador',
  'prof_oprava_spotrebicov': 'pralka lodowka mosogep hutogep lavadora nevera naprawa agd',
  'prof_zamocnik': 'zamek klucz zar kulcs cerradura llave slusarz',
  'prof_maliar': 'malowanie malarz festes pintura pintor tapeta tapety tapetovanie wallpaper tapete papel pintado',
  'prof_murar': 'murarz komuves albanil pared',
  'prof_sadrokarton': 'plyta gipsowo kartonowa gipszkarton pladur',
  'prof_obkladac': 'plytki glazura csempe burkolo azulejos kachlicku',
  'prof_podlahar': 'podloga panele parkiet padlo suelo parquet',
  'prof_montaz_nabytku': 'meble montaz skladanie butor osszeszereles muebles montaje',
  'prof_stolar': 'stolarz asztalos carpintero',
  'prof_upratovanie': 'sprzatanie sprzataczka takaritas limpieza',
  'prof_zahradnik': 'ogrodnik koszenie trawy kertesz kerti munkak jardinero cesped',
  'prof_stahovacie_sluzby': 'przeprowadzka koltozes mudanza',
  'prof_hodinovy_manzel': 'zlota raczka mestermunkas manitas',
  'prof_automechanik': 'mechanik samochodowy autoszerelo mecanico coche',
  'prof_strechar': 'dekarz tetofedo tejado',
  'prof_klimatizaciar': 'klimatyzacja beszereles aire acondicionado',
  'prof_fotovoltika': 'fotowoltaika panele naplemek paneles solares',
  'prof_servis_pc': 'komputer laptop naprawa szamitogep ordenador',
  'prof_servis_mobilov': 'telefon naprawa ekran mobil javitas movil pantalla',
  'prof_doucovatel': 'korepetycje matematyka tanitas clases particulares',
  'prof_kadernicka': 'fryzjer strzyzenie fodrasz peluquera corte',
  'prof_kozmeticka': 'kosmetyczka kozmetikus cosmetica',
  'prof_maser': 'masaz masszazs masaje',
  'prof_fotograf': 'fotograf fotozas esküvo fotografo boda',
  'prof_opatrovatelka_seniorov': 'opiekunka senior idosgondozo cuidadora ancianos',
  'prof_opatrovatelka_deti': 'niania gyermekfelugyelet dadus canguro ninera',
  'prof_umyvanie_okien': 'mycie okien ablakmosas limpieza ventanas',
  'prof_vypratavanie': 'oproznianie mieszkan lomtalanitas vaciado pisos',
  'prof_tepovanie': 'pranie dywanow szonyegtisztitas limpieza alfombras',
  'prof_deratizacia': 'szczury myszy patkany egerirtas ratas',
  'prof_dezinsekcia': 'owady karaluchy rovarirtas insectos plagas',
  'prof_kominar': 'kominiarz kemenysepro deshollinador',
  'prof_plotar': 'ogrodzenie ker valla cerca',
  'prof_veterinar_domace': 'weterynarz pies kot allatorvos veterinario perro gato',
  'prof_psi_strihac': 'groomer pies strzyzenie kutyakozmetika peluqueria canina',
  'prof_tovary_vyrobky': 'stavebny material cement tehla piesok farba laminat produkty med domace maslo vajcia zelenina ovocie palivove drevo sperky handmade',
};

String _norm(String s) {
  const from = 'áäąàâãåāćčçďéěëęèêēíîïìľĺłňńñóöőôòõřŕśšťúůüűùûýÿźžż';
  const to   = 'aaaaaaaacccdeeeeeeeiiiillnnnoooooorrsstuuuuuuyyzzz';
  final b = StringBuffer();
  for (final r in s.toLowerCase().runes) {
    final ch = String.fromCharCode(r);
    final i = from.indexOf(ch);
    b.write(i >= 0 ? to[i] : ch);
  }
  return b.toString();
}

class ProfessionPicker extends StatefulWidget {
  /// Profesie, ktoré sa smú ponúknuť.
  final List<String> keys;
  /// Aktuálny výber (prvá = hlavná).
  final List<String> selected;
  final void Function(String key) onToggle;
  final bool showPrimary;
  /// Ukáže vysvetlenie, keď je vybraný tovar (len pre dopyt).
  final bool goodsHint;
  const ProfessionPicker({
    super.key,
    required this.keys,
    required this.selected,
    required this.onToggle,
    this.showPrimary = true,
    this.goodsHint = false,
  });
  @override
  State<ProfessionPicker> createState() => _ProfessionPickerState();
}

class _ProfessionPickerState extends State<ProfessionPicker> {
  static const _kPrimary = Color(0xFF2563EB);
  final _ctrl = TextEditingController();
  String? _openCat;
  bool _showAll = false;

  @override
  void dispose() { _ctrl.dispose(); super.dispose(); }

  /// Kategórie len s ponúkanými profesiami; nezaradené profesie idú do "Ostatné".
  List<_Cat> _cats() {
    final allowed = widget.keys.where((k) => !_kHidden.contains(k)).toSet();
    final used = <String>{};
    final out = <_Cat>[];
    for (final c in _kCats) {
      final ps = c.profs.where(allowed.contains).toList();
      used.addAll(ps);
      out.add(_Cat(c.id, c.icon, c.color, ps));
    }
    final rest = allowed.difference(used);
    if (rest.isNotEmpty) {
      final i = out.indexWhere((c) => c.id == 'ostatne');
      final c = out[i];
      out[i] = _Cat(c.id, c.icon, c.color, [...c.profs, ...rest]);
    }
    final res = out.where((c) => c.profs.isNotEmpty).toList();
    // poradie: najprv hlavné (_kTop), potom ostatné
    res.sort((a, b) {
      final ia = _kTop.indexOf(a.id), ib = _kTop.indexOf(b.id);
      final ra = ia < 0 ? 999 : ia, rb = ib < 0 ? 999 : ib;
      if (ra != rb) return ra.compareTo(rb);
      return _kCats.indexWhere((x) => x.id == a.id).compareTo(_kCats.indexWhere((x) => x.id == b.id));
    });
    return res;
  }

  String _catName(_Cat c) => 'profcat_${c.id}'.tr();

  Widget _chip(String key, {bool tag = false}) {
    final sel = widget.selected.contains(key);
    final primary = sel && widget.showPrimary && widget.selected.first == key && widget.selected.length > 1;
    return GestureDetector(
      onTap: () => widget.onToggle(key),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
        decoration: BoxDecoration(
          color: sel ? _kPrimary : Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: sel ? _kPrimary : Colors.grey.shade300, width: sel ? 2 : 1)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Flexible(child: Text(key.tr(), style: TextStyle(fontSize: 13,
              fontWeight: sel ? FontWeight.bold : FontWeight.normal,
              color: sel ? Colors.white : Colors.grey.shade700))),
          if (primary) ...[
            const SizedBox(width: 6),
            Text('(${'broadcastRequest_profession_primary'.tr()})',
                style: const TextStyle(fontSize: 10, color: Colors.white70, fontWeight: FontWeight.bold)),
          ],
          if (tag) ...[
            const SizedBox(width: 6),
            const Icon(Icons.close, size: 14, color: Colors.white),
          ],
        ])));
  }

  Widget _label(String text) => Padding(
      padding: const EdgeInsets.only(top: 16, bottom: 8),
      child: Text(text.toUpperCase(), style: TextStyle(fontSize: 11.5,
          fontWeight: FontWeight.w800, letterSpacing: .6, color: Colors.grey.shade600)));

  // v187: skóre zhody jedného slova (nižšie = lepšie, -1 = nenájdené): presná zhoda, skloňovanie, preklep
  int _lev(String a, String b, int maxD) {
    var prev = List<int>.generate(b.length + 1, (i) => i);
    for (var i = 1; i <= a.length; i++) {
      final cur = List<int>.filled(b.length + 1, 0);
      cur[0] = i;
      var rowMin = cur[0];
      for (var j = 1; j <= b.length; j++) {
        final cost = a.codeUnitAt(i - 1) == b.codeUnitAt(j - 1) ? 0 : 1;
        var v = prev[j] + 1;
        if (cur[j - 1] + 1 < v) v = cur[j - 1] + 1;
        if (prev[j - 1] + cost < v) v = prev[j - 1] + cost;
        cur[j] = v;
        if (v < rowMin) rowMin = v;
      }
      if (rowMin > maxD) return maxD + 1;
      prev = cur;
    }
    return prev[b.length];
  }

  int _tokScore(String t, String hay, List<String> words) {
    if (t.length < 5) return words.any((w) => w.startsWith(t)) ? 0 : -1;
    if (words.any((w) => w.startsWith(t))) return 0;
    if (hay.contains(t)) return 1;
    if (t.length >= 6) {
      final cut = t.length >= 7 ? t.length - 2 : t.length - 1;
      if (hay.contains(t.substring(0, cut))) return 2; // skloňovanie: kachličku -> kachličky
    }
    final maxD = t.length >= 8 ? 2 : 1;
    for (final w in words) {
      if ((w.length - t.length).abs() > maxD) continue;
      if (_lev(t, w, maxD) <= maxD) return 3; // preklep
    }
    return -1;
  }

  List<String> _search(String q) {
    var toks = _norm(q).split(RegExp(r'[\s,;.]+')).where((t) => t.isNotEmpty).toList();
    final longToks = toks.where((t) => t.length >= 3).toList();
    if (longToks.isNotEmpty) toks = longToks;
    if (toks.isEmpty) return const [];
    final need = (toks.length + 1) ~/ 2; // stačí zhoda aspoň polovice slov
    final nq = _norm(q).trim();
    final cats = _cats();
    final hits = <MapEntry<String, int>>[];
    for (final c in cats) {
      for (final k in c.profs) {
        final own = _norm(k.tr());
        final hay = _norm('${k.tr()} ${_kKw[k] ?? ''} ${_kKw2[k] ?? ''} ${_catName(c)}');
        final words = hay.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
        var matched = 0, score = 0;
        for (final t in toks) {
          final s = _tokScore(t, hay, words);
          if (s >= 0) { matched++; score += s; }
        }
        if (matched < need) continue;
        final rank = (toks.length - matched) * 100 +
            (own.startsWith(nq) ? 0 : (own.contains(nq) ? 10 : 20)) + score;
        hits.add(MapEntry(k, rank));
      }
    }
    hits.sort((a, b) => a.value.compareTo(b.value));
    return hits.take(12).map((e) => e.key).toList();
  }

  @override
  Widget build(BuildContext context) {
    final cats = _cats();
    final shown = _showAll ? cats : cats.where((c) => _kTop.contains(c.id)).toList();
    final more = cats.length > shown.length || _showAll;
    final q = _ctrl.text.trim();
    final results = q.isEmpty ? const <String>[] : _search(q);
    final catByProf = <String, _Cat>{for (final c in cats) for (final p in c.profs) p: c};
    final matchedCats = q.isEmpty ? <_Cat>[] : cats.where((c) => c.profs.length > 1 && _norm(_catName(c)).contains(_norm(q))).take(2).toList();
    final goodsSel = widget.selected.any((k) => k.startsWith('prof_tovary_'));
    _Cat? openCat;
    for (final c in cats) { if (c.id == _openCat) openCat = c; }

    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      TextField(
        controller: _ctrl,
        onChanged: (_) => setState(() {}),
        decoration: InputDecoration(
          hintText: 'pp_search_placeholder'.tr(),
          hintStyle: TextStyle(color: Colors.grey.shade400, fontSize: 13),
          prefixIcon: const Icon(Icons.search, size: 20),
          suffixIcon: q.isEmpty ? null : IconButton(icon: const Icon(Icons.close, size: 18),
              onPressed: () => setState(() => _ctrl.clear())),
          filled: true, fillColor: Colors.white,
          contentPadding: const EdgeInsets.symmetric(vertical: 12),
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(14),
              borderSide: BorderSide(color: Colors.grey.shade300)),
          enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14),
              borderSide: BorderSide(color: Colors.grey.shade300)),
          focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14),
              borderSide: const BorderSide(color: _kPrimary, width: 2)))),
      if (q.isNotEmpty) ...[
        const SizedBox(height: 6),
        Container(
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.grey.shade300)),
          child: (results.isEmpty && matchedCats.isEmpty)
              ? Column(crossAxisAlignment: CrossAxisAlignment.start, children: [ // v187
                  Padding(padding: const EdgeInsets.all(12),
                      child: Text('pp_search_none'.tr(), style: TextStyle(fontSize: 12.5, color: Colors.grey.shade600, height: 1.4))),
                  if (widget.keys.contains('prof_ostatne'))
                    ListTile(dense: true, title: Text('prof_ostatne'.tr()),
                        trailing: const Icon(Icons.chevron_right, size: 18),
                        onTap: () {
                          if (!widget.selected.contains('prof_ostatne')) widget.onToggle('prof_ostatne');
                          setState(() => _ctrl.clear());
                        }),
                ])
              : Column(children: [
                  for (final c in matchedCats)
                    ListTile(dense: true, title: Text('${c.icon} ${_catName(c)}'), trailing: const Icon(Icons.chevron_right, size: 18),
                        onTap: () => setState(() { _openCat = c.id; _showAll = true; _ctrl.clear(); })),
                  for (final k in results)
                    ListTile(dense: true, title: Text(k.tr()),
                        subtitle: catByProf[k] == null ? null : Text(_catName(catByProf[k]!), style: const TextStyle(fontSize: 11)),
                        onTap: () { if (!widget.selected.contains(k)) widget.onToggle(k); setState(() => _ctrl.clear()); }),
                ])),
      ],
      const SizedBox(height: 10),
      Wrap(spacing: 8, runSpacing: 8, children: [for (final k in widget.selected) _chip(k, tag: true)]),
      _label('pp_quick'.tr()),
      Wrap(spacing: 8, runSpacing: 8, children: [
        for (final k in _kQuick) if (widget.keys.contains(k)) _chip(k)]),
      _label('pp_cats'.tr()),
      LayoutBuilder(builder: (ctx, bc) {
        final cols = bc.maxWidth >= 560 ? 3 : 2;
        final w = (bc.maxWidth - 10 * (cols - 1)) / cols;
        return Wrap(spacing: 10, runSpacing: 10, children: [
          for (final c in shown)
            SizedBox(width: w, child: GestureDetector(
              onTap: () {
                if (c.profs.length == 1) { setState(() => _openCat = null); widget.onToggle(c.profs.first); }
                else { setState(() => _openCat = _openCat == c.id ? null : c.id); }
              },
              child: Stack(clipBehavior: Clip.none, children: [
                Container(
                  width: w,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: _openCat == c.id ? _kPrimary.withOpacity(.06) : Colors.white,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: (_openCat == c.id || (c.profs.length == 1 && widget.selected.contains(c.profs.first))) ? _kPrimary : Colors.grey.shade300, width: 1.5)),
                  child: Row(children: [
                    Container(width: 34, height: 34, alignment: Alignment.center,
                        decoration: BoxDecoration(color: Color(c.color).withOpacity(.13), borderRadius: BorderRadius.circular(10)),
                        child: Text(c.icon, style: const TextStyle(fontSize: 18))),
                    const SizedBox(width: 10),
                    Expanded(child: Text(_catName(c), style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, height: 1.25))),
                  ])),
                if (c.profs.where(widget.selected.contains).isNotEmpty)
                  Positioned(top: -6, right: -6, child: Container(
                    constraints: const BoxConstraints(minWidth: 20, minHeight: 20),
                    padding: const EdgeInsets.symmetric(horizontal: 5),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(color: _kPrimary, borderRadius: BorderRadius.circular(10)),
                    child: Text('${c.profs.where(widget.selected.contains).length}',
                        style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold)))),
              ]))),
        ]);
      }),
      if (more)
        TextButton(
          onPressed: () => setState(() => _showAll = !_showAll),
          child: Text(_showAll ? 'pp_less'.tr() : 'pp_all_cats'.tr(namedArgs: {'n': '${cats.length}'}))),
      if (widget.goodsHint && goodsSel) ...[
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: Colors.grey.shade50, borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.grey.shade200)),
          child: Text('pp_goods_hint'.tr(), style: TextStyle(fontSize: 12.5, height: 1.4, color: Colors.grey.shade700))),
      ] else if (openCat != null) ...[
        const SizedBox(height: 8),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: Colors.grey.shade50, borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.grey.shade200)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(_catName(openCat), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5)),
            const SizedBox(height: 8),
            Wrap(spacing: 8, runSpacing: 8, children: [for (final k in openCat.profs) _chip(k)]),
          ])),
      ],
    ]);
  }
}

// lib/utils/provider_policy.dart
// Zrkadlo functions/provider_policy.js — ktoré profesie smie robiť súkromná osoba.
// Neuvedená profesia = skupina A (len firma / SZČO). Udržiavať v súlade so serverom.

const Set<String> kPrivateAllowedProfessions = {
  'prof_instalater',
  'prof_maliar',
  'prof_murar',
  'prof_sadrokarton',
  'prof_obkladac',
  'prof_podlahar',
  'prof_stolar',
  'prof_zamocnik',
  'prof_montaz_nabytku',
  'prof_montaz_kuchyn',
  'prof_montaz_dveri',
  'prof_hodinovy_manzel',
  'prof_oprava_spotrebicov',
  'prof_plotar',
  'prof_dlazdic_exterier',
  'prof_dlazba_zamkova',
  'prof_zahradnik',
  'prof_oknar',
  'prof_servis_okien',
  'prof_izolater',
  'prof_fasadar',
  'prof_klampiar',
  'prof_kachliar',
  'prof_tesar',
  'prof_betonar',
  'prof_bazenar',
  'prof_servis_bazenov',
  'prof_zavlahy',
  'prof_upratovanie',
  'prof_zehlenie',
  'prof_umyvanie_okien',
  'prof_tepovanie',
  'prof_pomoc_domacnosti',
  'prof_vypratavanie',
  'prof_stahovanie',
  'prof_stahovacie_sluzby',
  'prof_kurier',
  'prof_dovoz_materialu',
  'prof_doucovatel',
  'prof_lektor',
  'prof_jazykovy_lektor',
  'prof_hudobny_ucitel',
  'prof_fotograf',
  'prof_kameraman',
  'prof_dj',
  'prof_hudobnik',
  'prof_grafik',
  'prof_webdesigner',
  'prof_programator',
  'prof_prekladatel',
  'prof_it_technik',
  'prof_servis_pc',
  'prof_servis_mobilov',
  'prof_cykloopravar',
  'prof_starostlivost_zvierata',
  'prof_psi_strihac',
  'prof_vycvik_psov',
  'prof_organizator_podujati',
  'prof_barman',
  'prof_grilmajster',
  'prof_cukrar',
  'prof_pekar',
  'prof_kuchar',
  'prof_kosikar',
  'prof_hrnciar',
  'prof_restaurator',
  'prof_oprava_naradia',
  'prof_brusic_nozov',
  'prof_tovary_vyrobky',
  'prof_tovary_naradie_stroje',
};

/// Predaj tovaru (cenová ponuka, bez hodín a termínu, poplatok kartou pri potvrdení).
const String kGoodsProfession = 'prof_tovary_vyrobky';
/// v158: tovar = vsetky profesie prof_tovary_*
const Set<String> kGoodsProfessions = {
  'prof_tovary_vyrobky',
  'prof_tovary_stavebny_material',
  'prof_tovary_okna_dvere',
  'prof_tovary_podlahy_obklady',
  'prof_tovary_nabytok_miera',
  'prof_tovary_kovovyroba',
  'prof_tovary_naradie_stroje',
};
bool isGoodsProfession(String p) => (p.startsWith('prof_tovary_')) || isRentalProfession(p); // v195: prenájom beží cez rovnaký tok ako tovar

bool privateAllowed(String profession) =>
    kPrivateAllowedProfessions.contains(profession);

bool privateAllowedAll(Iterable<String> professions) =>
    professions.isNotEmpty && professions.every(privateAllowed);

// v195: PRENÁJOM (cenová ponuka, bez hodín; poplatok pri potvrdení) – iba firma / SZČO (skupina A).
const Set<String> kRentalProfessions = {
  'prof_prenajom_stroje',
  'prof_prenajom_lesenie',
  'prof_prenajom_naradie',
  'prof_prenajom_plosiny',
  'prof_prenajom_dodavky',
  'prof_prenajom_privesy',
  'prof_prenajom_zahrada',
  'prof_prenajom_cistiace',
};
bool isRentalProfession(String p) => p.startsWith('prof_prenajom_');

// v195: profesie, pri ktorých si server/appka vyžaduje potvrdenie oprávnenia na prepravu osôb.
const Set<String> kLicenceProfessions = {'prof_transfer_letisko', 'prof_preprava_osob'};
bool needsTransportLicence(Iterable<String> professions) => professions.any(kLicenceProfessions.contains);

// v195f: preprava / doprava za pevnú cenu – ponuka sa označuje "Cena prepravy" namiesto "Práca".
const Set<String> kRideProfessions = {'prof_transfer_letisko', 'prof_preprava_osob', 'prof_kurier', 'prof_odtahova_sluzba'};
bool isRideProfession(String p) => kRideProfessions.contains(p);

// lib/utils/request_modes.dart
// v195d: ktoré spôsoby zadania dopytu sa ponúknu zákazníkovi pri danej profesii.
//   h = podľa hodín
//   d = cenová ponuka s podkladmi (fotky / súbory)
//   i = cenová ponuka s obhliadkou
//   n = len cenová ponuka (bez podkladov a obhliadky; pevná cena)
// Profesia, ktorá tu NIE JE uvedená, má všetko (hdi). Tovar a prenájom idú vlastným tokom (nie cez túto tabuľku).
// Zmena pravidla = presunúť kľúč do iného riadku.
const Map<String, List<String>> _kModes = {
  'd': [
    'prof_brusic_nozov', 'prof_oprava_naradia', 'prof_cykloopravar',
    'prof_programator', 'prof_webdesigner', 'prof_grafik', 'prof_uctovnik',
    'prof_cukrar', 'prof_pekar',
  ],
  'h': [
    'prof_hodinovy_manzel',
    'prof_opatrovatelka_seniorov', 'prof_opatrovatelka_deti', 'prof_zdravotny_asistent',
    'prof_porodna_asistentka', 'prof_maser', 'prof_trener',
    'prof_doucovatel', 'prof_lektor', 'prof_jazykovy_lektor', 'prof_hudobny_ucitel',
    'prof_instruktor_plavania', 'prof_instruktorka_tanca', 'prof_instruktor_jazdy',
  ],
  'n': [
    'prof_odtahova_sluzba', 'prof_kurier', 'prof_transfer_letisko', 'prof_preprava_osob',
    'prof_pneuservis',
    'prof_fyzioterapeut', 'prof_psycholog', 'prof_logoped', 'prof_ergoterapeut', 'prof_nutricny_terapeut',
    'prof_veterinar_hospodarske', 'prof_veterinar_domace', 'prof_strihac_oviec', 'prof_podkuvac_koni',
    // krása
    'prof_kozmeticka', 'prof_kadernicka', 'prof_barberka', 'prof_nechtarka', 'prof_pedikerka',
    'prof_lash_stylistka', 'prof_brow_stylistka', 'prof_skin_expert', 'prof_beauty_konzultantka',
    'prof_vizazistka', 'prof_permanentny_makeup', 'prof_piercer', 'prof_spa_terapeutka', 'prof_tater',
    'prof_koloristka', 'prof_kozmeticka_maserka', 'prof_laminacia_rias',
  ],
  'hi': ['prof_bagrista', 'prof_asfalter'],
  'i': ['prof_geodet'],
  'hd': [
    'prof_servis_bazenov', 'prof_zavlahy',
    'prof_upratovanie', 'prof_pomoc_domacnosti', 'prof_tepovanie', 'prof_zehlenie', 'prof_umyvanie_okien',
    'prof_traktorista', 'prof_dovoz_materialu',
    'prof_starostlivost_zvierata', 'prof_psi_strihac', 'prof_vycvik_psov',
    'prof_dj', 'prof_hudobnik', 'prof_barman', 'prof_fotograf', 'prof_kameraman',
    'prof_servis_pc', 'prof_servis_mobilov', 'prof_smart_home',
    'prof_pravnik', 'prof_notar', 'prof_financny_poradca', 'prof_realitny_makler',
    'prof_poistny_poradca', 'prof_prekladatel',
  ],
  'di': [
    'prof_revizny_technik', 'prof_bleskozvodar', 'prof_deratizacia', 'prof_dezinsekcia',
    'prof_arborista', 'prof_drevorubac',
    'prof_organizator_podujati', 'prof_catering', 'prof_grilmajster', 'prof_pilot', 'prof_kuchar',
    'prof_kovac', 'prof_kosikar', 'prof_hrnciar', 'prof_koziar', 'prof_restaurator',
    'prof_calunik', 'prof_lakyrnik', 'prof_krajcir',
    'prof_projektant', 'prof_architekt', 'prof_statik', 'prof_stavebny_dozor', 'prof_stavebny_inzinier',
    'prof_energeticky_certifikator', 'prof_technik_poziarnej_ochrany', 'prof_znalec',
  ],
};

const Set<String> _kAll = {'h', 'd', 'i'};

Set<String> _modesOf(String p) {
  for (final e in _kModes.entries) {
    if (e.value.contains(p)) return e.key.split('').toSet();
  }
  return _kAll;
}

/// Povolené spôsoby pre výber profesií: prienik; ak je prázdny, ponúkne sa všetko (h, d, i).
Set<String> requestModes(Iterable<String> professions) {
  Set<String>? out;
  for (final p in professions) {
    final m = _modesOf(p);
    out = out == null ? {...m} : (out..retainAll(m));
  }
  if (out == null || out.isEmpty) return {..._kAll};
  return out;
}

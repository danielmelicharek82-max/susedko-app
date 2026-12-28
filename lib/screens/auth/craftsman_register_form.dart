// lib/screens/auth/craftsman_register_form.dart

import 'package:flutter/material.dart';
import '../../utils/markets.dart'; // v180
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:easy_localization/easy_localization.dart';
import 'dart:math';
import '../../utils/countries.dart';
import '../../services/billing_profile_service.dart';
import '../../utils/billing_validators.dart';
import 'billing_details_form.dart';
import '../../widgets/legal_consent_checkbox.dart';
import '../../utils/legal.dart';
import '../../utils/provider_policy.dart';
import '../../widgets/profession_picker.dart';

const _kPrimary = Color(0xFF2563EB);

// ── Profession keys (used for translation + Firestore) ────────────────────────
const List<String> kAllProfessionKeys = [

  // 🔧 REMESLÁ – TECHNICKÉ
  'prof_instalater',
  'prof_elektrikar',
  'prof_kurenar',
  'prof_plynar',
  'prof_klampiar',
  'prof_zvarac',
  'prof_zamocnik',
  'prof_kachliar',
  'prof_kominar',
  'prof_strechar',
  'prof_tesar',
  'prof_studniar',
  'prof_klimatizaciar',
  'prof_chladiar',
  'prof_revizny_technik',
  'prof_bleskozvodar',
  'prof_alarmy_kamery',
  'prof_fotovoltika',

  // 🏗️ STAVEBNÍCTVO
  'prof_murar',
  'prof_sadrokarton',
  'prof_obkladac',
  'prof_dlazdic_exterier',
  'prof_podlahar',
  'prof_maliar',
  'prof_fasadar',
  'prof_izolater',
  'prof_buracie_prace',
  'prof_oknar',
  'prof_montaz_dveri',
  'prof_lecenar',
  'prof_betonar',
  'prof_zeleziar',

  // 🪵 DREVO & VÝROBA
  'prof_stolar',
  'prof_montaz_nabytku',
  'prof_montaz_kuchyn',
  'prof_calunik',
  'prof_restaurator',

  // ⚙️ OPRAVY & SERVIS
  'prof_hodinovy_manzel',
  'prof_oprava_spotrebicov',
  'prof_oprava_naradia',
  'prof_servis_kotlov',
  'prof_servis_klimatizacii',
  'prof_servis_okien',
  'prof_servis_bazenov',
  'prof_servis_pc',
  'prof_servis_mobilov',
  'prof_brusic_nozov',
  'prof_lakyrnik',
  'prof_cykloopravar',
  'prof_automechanik',
  'prof_pneuservis',
  'prof_autoklampiar',
  'prof_autoelektrikar',

  // 🚚 DOPRAVA
  'prof_stahovacie_sluzby',
  'prof_vypratavanie',
  'prof_kurier',
  'prof_dovoz_materialu',
  'prof_odtahova_sluzba',
  'prof_transfer_letisko',
  'prof_preprava_osob',

  // 🌿 EXTERIÉR / POZEMOK
  'prof_zahradnik',
  'prof_bagrista',
  'prof_traktorista',
  'prof_drevorubac',
  'prof_arborista',
  'prof_plotar',
  'prof_dlazba_zamkova',
  'prof_bazenar',
  'prof_zavlahy',

  // 🧹 DOMÁCNOSŤ & STAROSTLIVOSŤ
  'prof_upratovanie',
  'prof_pomoc_domacnosti',
  'prof_umyvanie_okien',
  'prof_tepovanie',
  'prof_zehlenie',
  'prof_deratizacia',
  'prof_dezinsekcia',
  'prof_opatrovatelka_seniorov',
  'prof_opatrovatelka_deti',
  'prof_starostlivost_zvierata',
  'prof_psi_strihac',
  'prof_vycvik_psov',

  // 🏥 ZDRAVIE & WELLNESS
  'prof_zdravotny_asistent',
  'prof_fyzioterapeut',
  'prof_maser',
  'prof_psycholog',
  'prof_nutricny_terapeut',
  'prof_logoped',
  'prof_ergoterapeut',

  // 💄 BEAUTY & KOZMETIKA
  'prof_kozmeticka',
  'prof_kadernicka',
  'prof_barberka',
  'prof_vizazistka',
  'prof_nechtarka',
  'prof_pedikerka',
  'prof_lash_stylistka',
  'prof_brow_stylistka',
  'prof_skin_expert',
  'prof_permanentny_makeup',
  'prof_piercer',
  'prof_spa_terapeutka',

  // 🍽️ GASTRO
  'prof_kuchar',
  'prof_cukrar',
  'prof_pekar',
  'prof_catering',
  'prof_barman',
  'prof_grilmajster',

  // 🎓 VZDELÁVANIE
  'prof_doucovatel',
  'prof_lektor',
  'prof_jazykovy_lektor',
  'prof_hudobny_ucitel',
  'prof_instruktor_jazdy',

  // 🎭 VOĽNÝ ČAS & MÉDIÁ
  'prof_fotograf',
  'prof_kameraman',
  'prof_dj',
  'prof_hudobnik',
  'prof_tater',
  'prof_instruktor_plavania',
  'prof_instruktorka_tanca',
  'prof_trener',
  'prof_organizator_podujati',
  'prof_grafik',
  'prof_webdesigner',
  'prof_programator',
  'prof_pilot',

  // 💼 PROFESIONÁLNE SLUŽBY
  'prof_pravnik',
  'prof_uctovnik',
  'prof_notar',
  'prof_financny_poradca',
  'prof_realitny_makler',
  'prof_poistny_poradca',
  'prof_prekladatel',

  // 🐄 TRADIČNÉ REMESLÁ
  'prof_kovac',
  'prof_hrnciar',
  'prof_podkuvac_koni',
  'prof_veterinar_hospodarske',

  // 🔑 PRENÁJOM
  'prof_prenajom_stroje',
  'prof_prenajom_lesenie',
  'prof_prenajom_naradie',
  'prof_prenajom_plosiny',
  'prof_prenajom_dodavky',
  'prof_prenajom_privesy',
  'prof_prenajom_zahrada',
  'prof_prenajom_cistiace',

  // 🛍️ TOVARY
  'prof_tovary_vyrobky',
  'prof_tovary_stavebny_material',
  'prof_tovary_okna_dvere',
  'prof_tovary_podlahy_obklady',
  'prof_tovary_nabytok_miera',
  'prof_tovary_kovovyroba',
  'prof_tovary_naradie_stroje',
  // ➕ DOPLNENÉ (zz54)
  'prof_smart_home',
  'prof_tepelne_cerpadla',
  'prof_rolety_zaluzie',
  'prof_brany',
  'prof_sklenar',
  'prof_sindliar',
  'prof_krajcir',
  'prof_asfalter',
  'prof_kosikar',
  'prof_koziar',
  'prof_strihac_oviec',
  'prof_veterinar_domace',
  'prof_koloristka',
  'prof_kozmeticka_maserka',
  'prof_laminacia_rias',
  'prof_beauty_konzultantka',
  'prof_porodna_asistentka',
  'prof_ostatne',

  // 📐 PROJEKTOVANIE A STAVEBNÉ SLUŽBY
  'prof_projektant',
  'prof_architekt',
  'prof_statik',
  'prof_geodet',
  'prof_stavebny_dozor',
  'prof_stavebny_inzinier',
  'prof_energeticky_certifikator',
  'prof_technik_poziarnej_ochrany',
  'prof_znalec',
];


// ── ICONS MAP ────────────────────────────────────────────────────────────────
const Map<String, IconData> kProfessionIcons = {

  // TECHNICKÉ
  'prof_instalater': Icons.water_drop_outlined,
  'prof_elektrikar': Icons.bolt_outlined,
  'prof_kurenar': Icons.local_fire_department_outlined,
  'prof_plynar': Icons.gas_meter_outlined,
  'prof_klampiar': Icons.roofing_outlined,
  'prof_zvarac': Icons.hardware_outlined,
  'prof_zamocnik': Icons.lock_outline,
  'prof_kachliar': Icons.fireplace_outlined,
  'prof_kominar': Icons.vertical_align_top_outlined,
  'prof_strechar': Icons.roofing_outlined,
  'prof_tesar': Icons.carpenter_outlined,
  'prof_studniar': Icons.water_outlined,
  'prof_klimatizaciar': Icons.ac_unit_outlined,
  'prof_chladiar': Icons.severe_cold_outlined,
  'prof_revizny_technik': Icons.fact_check_outlined,
  'prof_bleskozvodar': Icons.flash_on_outlined,
  'prof_alarmy_kamery': Icons.security_outlined,
  'prof_fotovoltika': Icons.solar_power_outlined,

  // STAVEBNÍCTVO
  'prof_murar': Icons.foundation_outlined,
  'prof_sadrokarton': Icons.grid_view_outlined,
  'prof_obkladac': Icons.grid_on_outlined,
  'prof_dlazdic_exterier': Icons.grid_3x3_outlined,
  'prof_podlahar': Icons.square_foot_outlined,
  'prof_maliar': Icons.format_paint_outlined,
  'prof_fasadar': Icons.apartment_outlined,
  'prof_izolater': Icons.layers_outlined,
  'prof_buracie_prace': Icons.domain_disabled_outlined,
  'prof_oknar': Icons.window_outlined,
  'prof_montaz_dveri': Icons.sensor_door_outlined,
  'prof_lecenar': Icons.stairs_outlined,
  'prof_betonar': Icons.construction_outlined,
  'prof_zeleziar': Icons.hardware_outlined,

  // DREVO
  'prof_stolar': Icons.carpenter_outlined,
  'prof_montaz_nabytku': Icons.chair_outlined,
  'prof_montaz_kuchyn': Icons.kitchen_outlined,
  'prof_calunik': Icons.chair_alt_outlined,
  'prof_restaurator': Icons.auto_fix_high_outlined,

  // SERVIS
  'prof_hodinovy_manzel': Icons.handyman_outlined,
  'prof_oprava_spotrebicov': Icons.kitchen_outlined,
  'prof_oprava_naradia': Icons.build_outlined,
  'prof_servis_kotlov': Icons.local_fire_department_outlined,
  'prof_servis_klimatizacii': Icons.ac_unit_outlined,
  'prof_servis_okien': Icons.window_outlined,
  'prof_servis_bazenov': Icons.pool_outlined,
  'prof_servis_pc': Icons.computer_outlined,
  'prof_servis_mobilov': Icons.smartphone_outlined,
  'prof_brusic_nozov': Icons.content_cut_outlined,
  'prof_lakyrnik': Icons.format_paint_outlined,
  'prof_cykloopravar': Icons.pedal_bike_outlined,
  'prof_automechanik': Icons.directions_car_outlined,
  'prof_pneuservis': Icons.tire_repair_outlined,
  'prof_autoklampiar': Icons.car_repair_outlined,
  'prof_autoelektrikar': Icons.electrical_services_outlined,

  // DOPRAVA
  'prof_stahovacie_sluzby': Icons.local_shipping_outlined,
  'prof_vypratavanie': Icons.delete_sweep_outlined,
  'prof_kurier': Icons.delivery_dining_outlined,
  'prof_dovoz_materialu': Icons.local_shipping_outlined,
  'prof_odtahova_sluzba': Icons.car_crash_outlined,
  'prof_transfer_letisko': Icons.airport_shuttle_outlined,
  'prof_preprava_osob': Icons.directions_bus_outlined,

  // EXTERIÉR
  'prof_zahradnik': Icons.grass_outlined,
  'prof_bagrista': Icons.construction_outlined,
  'prof_traktorista': Icons.agriculture_outlined,
  'prof_drevorubac': Icons.park_outlined,
  'prof_arborista': Icons.forest_outlined,
  'prof_plotar': Icons.fence_outlined,
  'prof_dlazba_zamkova': Icons.crop_square_outlined,
  'prof_bazenar': Icons.pool_outlined,
  'prof_zavlahy': Icons.opacity_outlined,

  // DOMÁCNOSŤ
  'prof_upratovanie': Icons.cleaning_services_outlined,
  'prof_pomoc_domacnosti': Icons.home_outlined,
  'prof_umyvanie_okien': Icons.wash_outlined,
  'prof_tepovanie': Icons.cleaning_services_outlined,
  'prof_zehlenie': Icons.iron_outlined,
  'prof_deratizacia': Icons.pest_control_rodent_outlined,
  'prof_dezinsekcia': Icons.pest_control_outlined,
  'prof_opatrovatelka_seniorov': Icons.elderly_outlined,
  'prof_opatrovatelka_deti': Icons.child_care_outlined,
  'prof_starostlivost_zvierata': Icons.pets_outlined,
  'prof_psi_strihac': Icons.content_cut_outlined,
  'prof_vycvik_psov': Icons.pets_outlined,

  // ZDRAVIE
  'prof_zdravotny_asistent': Icons.medical_services_outlined,
  'prof_fyzioterapeut': Icons.healing_outlined,
  'prof_maser': Icons.spa_outlined,
  'prof_psycholog': Icons.psychology_outlined,
  'prof_nutricny_terapeut': Icons.restaurant_menu_outlined,
  'prof_logoped': Icons.record_voice_over_outlined,
  'prof_ergoterapeut': Icons.accessibility_new_outlined,

  // BEAUTY
  'prof_kozmeticka': Icons.face_retouching_natural_outlined,
  'prof_kadernicka': Icons.content_cut_outlined,
  'prof_barberka': Icons.content_cut_outlined,
  'prof_vizazistka': Icons.brush_outlined,
  'prof_nechtarka': Icons.back_hand_outlined,
  'prof_pedikerka': Icons.spa_outlined,
  'prof_lash_stylistka': Icons.remove_red_eye_outlined,
  'prof_brow_stylistka': Icons.architecture_outlined,
  'prof_skin_expert': Icons.face_outlined,
  'prof_permanentny_makeup': Icons.brush_outlined,
  'prof_piercer': Icons.radio_button_unchecked_outlined,
  'prof_spa_terapeutka': Icons.spa_outlined,

  // GASTRO
  'prof_kuchar': Icons.restaurant_outlined,
  'prof_cukrar': Icons.cake_outlined,
  'prof_pekar': Icons.bakery_dining_outlined,
  'prof_catering': Icons.dinner_dining_outlined,
  'prof_barman': Icons.local_bar_outlined,
  'prof_grilmajster': Icons.outdoor_grill_outlined,

  // VZDELÁVANIE
  'prof_doucovatel': Icons.school_outlined,
  'prof_lektor': Icons.school_outlined,
  'prof_jazykovy_lektor': Icons.translate_outlined,
  'prof_hudobny_ucitel': Icons.piano_outlined,
  'prof_instruktor_jazdy': Icons.drive_eta_outlined,

  // VOĽNÝ ČAS & MÉDIÁ
  'prof_fotograf': Icons.camera_alt_outlined,
  'prof_kameraman': Icons.videocam_outlined,
  'prof_dj': Icons.headphones_outlined,
  'prof_hudobnik': Icons.queue_music_outlined,
  'prof_tater': Icons.brush_outlined,
  'prof_instruktor_plavania': Icons.pool_outlined,
  'prof_instruktorka_tanca': Icons.music_note_outlined,
  'prof_trener': Icons.fitness_center_outlined,
  'prof_organizator_podujati': Icons.event_outlined,
  'prof_grafik': Icons.palette_outlined,
  'prof_webdesigner': Icons.web_outlined,
  'prof_programator': Icons.code_outlined,
  'prof_pilot': Icons.flight_outlined,

  // PROFESIE
  'prof_pravnik': Icons.gavel_outlined,
  'prof_uctovnik': Icons.calculate_outlined,
  'prof_notar': Icons.approval_outlined,
  'prof_financny_poradca': Icons.trending_up_outlined,
  'prof_realitny_makler': Icons.real_estate_agent_outlined,
  'prof_poistny_poradca': Icons.shield_outlined,
  'prof_prekladatel': Icons.g_translate_outlined,

  // TRADIČNÉ
  'prof_kovac': Icons.hardware_outlined,
  'prof_hrnciar': Icons.circle_outlined,
  'prof_podkuvac_koni': Icons.pets_outlined,
  'prof_veterinar_hospodarske': Icons.pets_outlined,

  // PRENÁJOM
  'prof_prenajom_stroje': Icons.agriculture_outlined,
  'prof_prenajom_lesenie': Icons.stairs_outlined,
  'prof_prenajom_naradie': Icons.handyman_outlined,
  'prof_prenajom_plosiny': Icons.elevator_outlined,
  'prof_prenajom_dodavky': Icons.local_shipping_outlined,
  'prof_prenajom_privesy': Icons.rv_hookup_outlined,
  'prof_prenajom_zahrada': Icons.grass_outlined,
  'prof_prenajom_cistiace': Icons.cleaning_services_outlined,

  // TOVARY
  'prof_tovary_vyrobky': Icons.storefront_outlined,
  'prof_tovary_stavebny_material': Icons.construction_outlined,
  'prof_tovary_okna_dvere': Icons.window_outlined,
  'prof_tovary_podlahy_obklady': Icons.grid_view_outlined,
  'prof_tovary_nabytok_miera': Icons.chair_outlined,
  'prof_tovary_kovovyroba': Icons.precision_manufacturing_outlined,
  'prof_tovary_naradie_stroje': Icons.handyman_outlined,

  // DOPLNENÉ (zz54)
  'prof_smart_home': Icons.settings_remote_outlined,
  'prof_tepelne_cerpadla': Icons.thermostat_outlined,
  'prof_rolety_zaluzie': Icons.window_outlined,
  'prof_brany': Icons.fence_outlined,
  'prof_sklenar': Icons.window_outlined,
  'prof_sindliar': Icons.home_outlined,
  'prof_krajcir': Icons.content_cut_outlined,
  'prof_asfalter': Icons.add_road_outlined,
  'prof_kosikar': Icons.shopping_basket_outlined,
  'prof_koziar': Icons.checkroom_outlined,
  'prof_strihac_oviec': Icons.content_cut_outlined,
  'prof_veterinar_domace': Icons.pets_outlined,
  'prof_koloristka': Icons.palette_outlined,
  'prof_kozmeticka_maserka': Icons.spa_outlined,
  'prof_laminacia_rias': Icons.visibility_outlined,
  'prof_beauty_konzultantka': Icons.face_retouching_natural_outlined,
  'prof_porodna_asistentka': Icons.child_friendly_outlined,
  'prof_ostatne': Icons.more_horiz_outlined,

  // PROJEKTOVANIE A STAVEBNÉ SLUŽBY
  'prof_projektant': Icons.architecture_outlined,
  'prof_architekt': Icons.home_work_outlined,
  'prof_statik': Icons.engineering_outlined,
  'prof_geodet': Icons.map_outlined,
  'prof_stavebny_dozor': Icons.supervisor_account_outlined,
  'prof_stavebny_inzinier': Icons.precision_manufacturing_outlined,
  'prof_energeticky_certifikator': Icons.energy_savings_leaf_outlined,
  'prof_technik_poziarnej_ochrany': Icons.fire_extinguisher_outlined,
  'prof_znalec': Icons.gavel_outlined,
};

class CraftsmanRegisterForm extends StatefulWidget {
  const CraftsmanRegisterForm({super.key});

  @override
  State<CraftsmanRegisterForm> createState() => _CraftsmanRegisterFormState();
}

class _CraftsmanRegisterFormState extends State<CraftsmanRegisterForm> {
  final _emailController       = TextEditingController();
  final _passwordController    = TextEditingController();
  final _nameController        = TextEditingController();
  final _cityController        = TextEditingController();
  final _streetController      = TextEditingController();
  final _phoneController       = TextEditingController();
  final _descriptionController = TextEditingController();
  final _hourlyRateController  = TextEditingController();
  final BillingFormController _billing = BillingFormController();

  bool _isLoading       = false;
  bool _passwordVisible = false;
  bool _acceptedTerms   = false;
  bool _licenceOk       = false; // v195: oprávnenie na prepravu osôb
  final Set<String> _selectedProfessionKeys = {};

  late List<String> _countryNames; // v195ze: obnoví sa po načítaní config
  String _selectedCountry     = 'Slovakia';
  String _selectedCountryCode = 'SK';
  bool _allowPrivate = false;
  PrivateConfig _privCfg = const PrivateConfig(); // v195zd

  @override
  void initState() {
    super.initState();
    _countryNames = (countryMap.entries.where((e) => Markets.all.containsKey(e.value)).map((e) => e.key).toList()..sort()); // v180
    Markets.loadConfig().then((_) { // v195ze: krajiny otvorené cez config/pricing.enabledMarkets
      if (mounted) setState(() => _countryNames = (countryMap.entries.where((e) => Markets.all.containsKey(e.value)).map((e) => e.key).toList()..sort()));
    });
    _loadPrivateFlag();
    PrivateConfig.load().then((c) { if (mounted) setState(() => _privCfg = c); }); // v195zd
  }

  Future<void> _loadPrivateFlag() async {
    try {
      final d = await FirebaseFirestore.instance
          .collection('config').doc('pricing').get();
      if (mounted) {
        setState(() => _allowPrivate = d.data()?['privateProvidersEnabled'] == true);
      }
    } catch (_) {}
  }

  @override
  void dispose() {
    _emailController.dispose(); _passwordController.dispose();
    _nameController.dispose(); _cityController.dispose();
    _streetController.dispose(); _phoneController.dispose();
    _descriptionController.dispose(); _hourlyRateController.dispose();
    _billing.dispose();
    super.dispose();
  }

  bool _isValidEmail(String email) =>
      RegExp(r'^[\w-\.]+@([\w-]+\.)+[\w-]{2,4}$').hasMatch(email);

  String _generateReferralCode(String name) {
    final prefix = name.trim().length >= 4
        ? name.trim().substring(0, 4).toUpperCase()
        : name.trim().toUpperCase();
    return '$prefix${Random().nextInt(9000) + 1000}';
  }

  void _toggleProfession(String key) => setState(() {
    if (_selectedProfessionKeys.contains(key)) {
      _selectedProfessionKeys.remove(key);
    } else {
      _selectedProfessionKeys.add(key);
    }
  });

  Future<void> _submit() async {
    if (!_acceptedTerms) {
      ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('legal_consent_required'.tr())));
      return;
    }
    if (_nameController.text.trim().isEmpty ||
        _cityController.text.trim().isEmpty ||
        _emailController.text.trim().isEmpty ||
        _passwordController.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('fillAllFields'.tr())));
      return;
    }
    if (!_isValidEmail(_emailController.text.trim())) {
      ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('enterValidEmail'.tr())));
      return;
    }
    if (_passwordController.text.trim().length < 6) {
      ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('passwordMinLength'.tr())));
      return;
    }
    if (_selectedProfessionKeys.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('selectAtLeastOneProfession'.tr()),
          backgroundColor: Colors.orange));
      return;
    }
    // v195: preprava osôb vyžaduje potvrdenie oprávnenia (licencia / koncesia).
    if (needsTransportLicence(_selectedProfessionKeys) && !_licenceOk) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('licence_transport_required'.tr()),
          backgroundColor: Colors.orange));
      return;
    }
    // Hodinová sadzba (aspoň orientačná) je povinná – bez nej nemožno posielať ponuky ani záujem.
    final _goodsOnly = _selectedProfessionKeys.isNotEmpty && _selectedProfessionKeys.every(isGoodsProfession);
    final _rateCheck = double.tryParse(_hourlyRateController.text.trim().replaceAll(',', '.'));
    if (!_goodsOnly && (_rateCheck == null || _rateCheck <= 0)) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('hourlyRateRequired'.tr()),
          backgroundColor: Colors.orange));
      return;
    }

    // Telefón je povinný (využije sa aj na fakturačné údaje) a fakturačný
    // formulár (IČO, DIČ, IBAN, súhlas so samofakturáciou) musí byť platný.
    if (!BillingValidators.isValidPhone(_phoneController.text)) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('billing_err_phone'.tr()),
          backgroundColor: Colors.orange));
      return;
    }
    _billing.phone.text = _phoneController.text.trim();
    _billing.country = _selectedCountry;
    _billing.countryCode = _selectedCountryCode;
    if (!_billing.validate()) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('fillAllFields'.tr()),
          backgroundColor: Colors.orange));
      return;
    }

    // Súkromná osoba smie robiť len vybrané profesie.
    if (_billing.providerType == 'private' &&
        !_privCfg.professionsOk(_selectedCountryCode, _selectedProfessionKeys)) { // v195zd
      final notOk = _selectedProfessionKeys
          .where((k) => !_privCfg.professionOk(_selectedCountryCode, k)).map((k) => k.tr()).join(', ');
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('private_switch_blocked'.tr(namedArgs: {'list': notOk})),
          backgroundColor: Colors.orange));
      return;
    }

    setState(() => _isLoading = true);
    try {
      final credential = await FirebaseAuth.instance
          .createUserWithEmailAndPassword(
        email: _emailController.text.trim(),
        password: _passwordController.text.trim(),
      );
      final uid = credential.user!.uid;
      final professionsList = _selectedProfessionKeys.toList();

      await FirebaseFirestore.instance.collection('craftsmen').doc(uid).set({
        'name':          _nameController.text.trim(),
        'email':         _emailController.text.trim(),
        'cityName':      _cityController.text.trim(),
        'streetAddress': _streetController.text.trim(),
        'phone':         _phoneController.text.trim(),
        'bio':           _descriptionController.text.trim(),
        'profession':    professionsList.first,
        'category':      '',
        'skills':        professionsList,
        if (needsTransportLicence(professionsList)) 'transportLicenceConfirmed': true, // v195
        'country':       _selectedCountry,
        'countryCode':   _selectedCountryCode,
        'hourlyRate':    double.tryParse(_hourlyRateController.text.trim()) ??
            (professionsList.every(isGoodsProfession) ? 0.0 : null),
        'depositPercent': 30.0,
        'isVerified':    false,
        'isActive':      true,
        'rating':        0.0,
        'reviewCount':   0,
        'createdAt':     FieldValue.serverTimestamp(),
      });

      await FirebaseFirestore.instance.collection('users').doc(uid).set({
        'email':           _emailController.text.trim(),
        'role':            'craftsman',
        'createdAt':       FieldValue.serverTimestamp(),
        'termsAcceptedAt': FieldValue.serverTimestamp(),
        'termsVersion':    kTermsVersion,
        'referralCode':    _generateReferralCode(_nameController.text.trim()),
        'discountPercent': 0,
      });

      // Fakturačné údaje — zlyhanie (napr. pravidlá Firestore) nesmie zhodiť
      // registráciu; chýbajúce údaje si vypýta "brána" pri prvej zákazke.
      try {
        await BillingProfileService.save(
          uid,
          _billing.toProfile(
            role: 'craftsman',
            streetOverride: _streetController.text.trim(),
            cityOverride: _cityController.text.trim(),
            countryOverride: _selectedCountry,
            countryCodeOverride: _selectedCountryCode,
          ),
        );
      } catch (e) {
        debugPrint('billing save failed: $e');
      }

      await credential.user!.sendEmailVerification();
      await FirebaseAuth.instance.signOut();
      if (!mounted) return;

      await showDialog(
        context: context, barrierDismissible: false,
        builder: (ctx) => AlertDialog(
          title: Row(children: [
            Icon(Icons.mark_email_unread_outlined, color: _kPrimary),
            const SizedBox(width: 8),
            Text('emailVerification'.tr()),
          ]),
          content: Text('emailVerificationSent'.tr()),
          actions: [
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: _kPrimary,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10))),
              onPressed: () => Navigator.of(ctx).pop(),
              child: Text('ok'.tr()),
            ),
          ],
        ),
      );
      if (!mounted) return;
      Navigator.of(context).popUntil((route) => route.isFirst);
    } on FirebaseAuthException catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.message ?? 'registrationError'.tr())));
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.toString())));
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(
        title: Text('craftsmanRegistration'.tr()),
        backgroundColor: _kPrimary,
        foregroundColor: Colors.white,
        elevation: 0,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const SizedBox(height: 8),
          Image.asset('assets/logo.png', height: 70, width: 70),
          const SizedBox(height: 24),

          _sectionTitle('basicInfo'.tr(), Icons.person_outline_rounded),
          const SizedBox(height: 12),
          _buildField(_emailController, 'email'.tr(), Icons.email_outlined,
              keyboardType: TextInputType.emailAddress),
          const SizedBox(height: 12),
          TextField(
            controller: _passwordController,
            obscureText: !_passwordVisible,
            decoration: InputDecoration(
              labelText: 'password'.tr(),
              prefixIcon: const Icon(Icons.lock_outline_rounded),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
              focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: _kPrimary, width: 2)),
              suffixIcon: IconButton(
                icon: Icon(_passwordVisible
                    ? Icons.visibility_off : Icons.visibility),
                onPressed: () =>
                    setState(() => _passwordVisible = !_passwordVisible),
              ),
            ),
          ),
          const SizedBox(height: 12),
          _buildField(_nameController, 'name'.tr(), Icons.badge_outlined),
          const SizedBox(height: 12),
          _buildField(_phoneController, 'phone'.tr(), Icons.phone_outlined,
              keyboardType: TextInputType.phone),
          const SizedBox(height: 24),

          _sectionTitle('address'.tr(), Icons.location_on_outlined),
          const SizedBox(height: 12),
          _buildField(_cityController, 'city'.tr(), Icons.location_city_outlined),
          const SizedBox(height: 12),
          _buildField(_streetController, 'street'.tr(), Icons.signpost_outlined),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            value: _selectedCountry,
            isExpanded: true,
            decoration: InputDecoration(
              labelText: 'country'.tr(),
              prefixIcon: const Icon(Icons.flag_outlined),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
              focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: _kPrimary, width: 2)),
            ),
            items: _countryNames
                .map((n) => DropdownMenuItem(
                    value: n,
                    child: Text(n, overflow: TextOverflow.ellipsis)))
                .toList(),
            onChanged: (val) => setState(() {
              _selectedCountry = val!;
              _selectedCountryCode = countryMap[val] ?? 'SK';
              _billing.country = _selectedCountry;
              _billing.countryCode = _selectedCountryCode;
            }),
          ),
          const SizedBox(height: 24),

          BillingDetailsForm(
            role: 'craftsman',
            controller: _billing,
            showAddress: false,
            showPhone: false,
            allowPrivate: _allowPrivate,
          ),
          const SizedBox(height: 24),

          _sectionTitle('yourProfessions'.tr(), Icons.handyman_outlined),
          const SizedBox(height: 4),
          Text('selectAllProfessions'.tr(),
              style: TextStyle(fontSize: 13, color: Colors.grey.shade600)),
          const SizedBox(height: 12),
          ProfessionPicker(
            keys: kAllProfessionKeys,
            selected: _selectedProfessionKeys.toList(),
            showPrimary: false,
            onToggle: _toggleProfession,
          ),
          if (_selectedProfessionKeys.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              'selectedCount'.tr(namedArgs: {
                'count': _selectedProfessionKeys.length.toString(),
              }),
              style: const TextStyle(
                  fontSize: 12, color: _kPrimary, fontWeight: FontWeight.w500),
            ),
          ],
          const SizedBox(height: 24),

          _sectionTitle('pricingInfo'.tr(), Markets.of(_selectedCountryCode).symbol == '€' ? Icons.euro_outlined : Icons.payments_outlined),
          const SizedBox(height: 12),
          _buildField(_hourlyRateController, 'hourlyRateLabel'.tr().replaceAll('€', Markets.of(_selectedCountryCode).symbol),
              Markets.of(_selectedCountryCode).symbol == '€' ? Icons.euro_outlined : Icons.payments_outlined, keyboardType: TextInputType.number,
              helper: 'hourlyRateHelper'.tr()),
          const SizedBox(height: 12),
          TextField(
            controller: _descriptionController,
            maxLines: 3,
            maxLength: 400,
            decoration: InputDecoration(
              labelText: 'description'.tr(),
              hintText: 'descriptionHint'.tr(),
              hintStyle: TextStyle(color: Colors.grey.shade400, fontSize: 13),
              prefixIcon: const Icon(Icons.description_outlined),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
              focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: _kPrimary, width: 2)),
            ),
          ),
          const SizedBox(height: 20),
          if (needsTransportLicence(_selectedProfessionKeys)) ...[
            CheckboxListTile(
              value: _licenceOk,
              onChanged: (v) => setState(() => _licenceOk = v ?? false),
              controlAffinity: ListTileControlAffinity.leading,
              contentPadding: EdgeInsets.zero,
              activeColor: _kPrimary,
              title: Text('licence_transport_confirm'.tr(),
                  style: const TextStyle(fontSize: 13, height: 1.35)),
            ),
            const SizedBox(height: 8),
          ],
          LegalConsentCheckbox(
            craftsman: true,
            value: _acceptedTerms,
            onChanged: (v) => setState(() => _acceptedTerms = v),
          ),
          const SizedBox(height: 28),

          _isLoading
              ? const Center(child: CircularProgressIndicator(color: _kPrimary))
              : ElevatedButton(
                  onPressed: _submit,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _kPrimary,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12)),
                  ),
                  child: Text('register'.tr(),
                      style: const TextStyle(
                          fontSize: 16, fontWeight: FontWeight.w700)),
                ),
          const SizedBox(height: 24),
        ]),
      ),
    );
  }

  Widget _sectionTitle(String text, IconData icon) => Row(children: [
        Icon(icon, size: 18, color: _kPrimary),
        const SizedBox(width: 8),
        Text(text,
            style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.bold,
                color: Colors.black87)),
      ]);

  Widget _buildField(
    TextEditingController controller,
    String label,
    IconData icon, {
    TextInputType keyboardType = TextInputType.text,
    String? helper,
  }) =>
      TextField(
        controller: controller,
        keyboardType: keyboardType,
        decoration: InputDecoration(
          labelText: label,
          helperText: helper,
          helperMaxLines: 4,
          prefixIcon: Icon(icon),
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
          focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: _kPrimary, width: 2)),
        ),
      );
}

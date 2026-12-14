// lib/screens/auth/craftsman_google_setup.dart
//
// Dokončenie profilu remeselníka po prvom prihlásení cez Google.
// Pri registrácii e-mailom sa všetko vypĺňa vo formulári; pri Google účte
// vzniká len prázdny dokument, preto sa tu pýtajú rovnaké povinné údaje.

import 'package:flutter/material.dart';
import '../../utils/markets.dart'; // v180
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:easy_localization/easy_localization.dart';
import '../../utils/countries.dart';
import '../../services/billing_profile_service.dart';
import '../../utils/billing_validators.dart';
import 'billing_details_form.dart';
import 'craftsman_register_form.dart' show kAllProfessionKeys;
import '../../utils/provider_policy.dart';
import '../../widgets/profession_picker.dart';
import '../craftsman/craftsman_home.dart';

const _kPrimary = Color(0xFF2563EB);

class CraftsmanGoogleSetupScreen extends StatefulWidget {
  final String uid;
  const CraftsmanGoogleSetupScreen({super.key, required this.uid});

  @override
  State<CraftsmanGoogleSetupScreen> createState() =>
      _CraftsmanGoogleSetupScreenState();
}

class _CraftsmanGoogleSetupScreenState
    extends State<CraftsmanGoogleSetupScreen> {
  final _nameController        = TextEditingController();
  final _cityController        = TextEditingController();
  final _streetController      = TextEditingController();
  final _phoneController       = TextEditingController();
  final _descriptionController = TextEditingController();
  final _hourlyRateController  = TextEditingController();
  final BillingFormController _billing = BillingFormController();

  bool _isLoading    = false;
  bool _allowPrivate = false;
  PrivateConfig _privCfg = const PrivateConfig(); // v195zd
  final Set<String> _selectedProfessionKeys = {};

  late List<String> _countryNames; // v195ze: obnoví sa po načítaní config
  String _selectedCountry     = 'Slovakia';
  String _selectedCountryCode = 'SK';

  @override
  void initState() {
    super.initState();
    _countryNames = (countryMap.entries.where((e) => Markets.all.containsKey(e.value)).map((e) => e.key).toList()..sort()); // v180
    Markets.loadConfig().then((_) { // v195ze: krajiny otvorené cez config/pricing.enabledMarkets
      if (mounted) setState(() => _countryNames = (countryMap.entries.where((e) => Markets.all.containsKey(e.value)).map((e) => e.key).toList()..sort()));
    });
    _nameController.text = FirebaseAuth.instance.currentUser?.displayName ?? '';
    _loadPrivateFlag();
    PrivateConfig.load().then((c) { if (mounted) setState(() => _privCfg = c); }); // v195zd
  }

  @override
  void dispose() {
    _nameController.dispose(); _cityController.dispose();
    _streetController.dispose(); _phoneController.dispose();
    _descriptionController.dispose(); _hourlyRateController.dispose();
    _billing.dispose();
    super.dispose();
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

  void _toggleProfession(String key) => setState(() {
    if (_selectedProfessionKeys.contains(key)) {
      _selectedProfessionKeys.remove(key);
    } else {
      _selectedProfessionKeys.add(key);
    }
  });

  void _warn(String msg) => ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg), backgroundColor: Colors.orange));

  Future<void> _submit() async {
    if (_nameController.text.trim().isEmpty ||
        _cityController.text.trim().isEmpty) {
      _warn('fillAllFields'.tr());
      return;
    }
    if (_selectedProfessionKeys.isEmpty) {
      _warn('selectAtLeastOneProfession'.tr());
      return;
    }
    final keys = _selectedProfessionKeys.toList();
    final goodsOnly = keys.every(isGoodsProfession);
    // Hodinová sadzba je povinná, okrem čisto tovarových profesií (tam sa posiela len cenová ponuka).
    final rate = double.tryParse(
        _hourlyRateController.text.trim().replaceAll(',', '.'));
    if (!goodsOnly && (rate == null || rate <= 0)) {
      _warn('hourlyRateRequired'.tr());
      return;
    }
    if (!BillingValidators.isValidPhone(_phoneController.text)) {
      _warn('billing_err_phone'.tr());
      return;
    }
    _billing.phone.text = _phoneController.text.trim();
    _billing.country = _selectedCountry;
    _billing.countryCode = _selectedCountryCode;
    if (!_billing.validate()) {
      _warn('fillAllFields'.tr());
      return;
    }
    // Súkromná osoba smie robiť len vybrané profesie.
    if (_billing.providerType == 'private' && !_privCfg.professionsOk(_selectedCountryCode, keys)) { // v195zd
      final notOk = keys.where((k) => !_privCfg.professionOk(_selectedCountryCode, k)).map((k) => k.tr()).join(', ');
      _warn('private_switch_blocked'.tr(namedArgs: {'list': notOk}));
      return;
    }

    setState(() => _isLoading = true);
    try {
      await FirebaseFirestore.instance
          .collection('craftsmen').doc(widget.uid).set({
        'name':          _nameController.text.trim(),
        'cityName':      _cityController.text.trim(),
        'streetAddress': _streetController.text.trim(),
        'phone':         _phoneController.text.trim(),
        'bio':           _descriptionController.text.trim(),
        'profession':    keys.first,
        'category':      '',
        'skills':        keys,
        'country':       _selectedCountry,
        'countryCode':   _selectedCountryCode,
        'hourlyRate':    rate ?? (goodsOnly ? 0.0 : null),
        'depositPercent': 30.0,
        'isActive':      true,
      }, SetOptions(merge: true));

      try {
        await BillingProfileService.save(
          widget.uid,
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

      if (!mounted) return;
      Navigator.pushReplacement(context,
          MaterialPageRoute(builder: (_) => const CraftsmanHome()));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(e.toString())));
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return WillPopScope(
      onWillPop: () async => false,
      child: Scaffold(
        backgroundColor: const Color(0xFFF8FAFC),
        appBar: AppBar(
          title: Text('craftsmanRegistration'.tr()),
          backgroundColor: _kPrimary,
          foregroundColor: Colors.white,
          elevation: 0,
          automaticallyImplyLeading: false,
        ),
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const SizedBox(height: 8),
            Image.asset('assets/logo.png', height: 70, width: 70),
            const SizedBox(height: 24),

            _sectionTitle('basicInfo'.tr(), Icons.person_outline_rounded),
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
                      value: n, child: Text(n, overflow: TextOverflow.ellipsis)))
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
                    child: Text('save'.tr(),
                        style: const TextStyle(
                            fontSize: 16, fontWeight: FontWeight.w700)),
                  ),
            const SizedBox(height: 24),
          ]),
        ),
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

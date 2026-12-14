// lib/screens/auth/billing_details_form.dart
//
// Opakovane použiteľný formulár fakturačných údajov.
//  • v registrácii (showAddress: false) — adresu (ulica, mesto, krajina)
//    drží rodičovský formulár, tu sa pýtame len na PSČ a ostatné údaje,
//  • na samostatnej obrazovke (showAddress: true) — všetky polia.
//
// Rodič drží BillingFormController, volá validate() a toProfile().

import 'package:flutter/material.dart';
import 'package:easy_localization/easy_localization.dart';
import '../../models/billing_profile.dart';
import '../../utils/billing_validators.dart';
import '../../utils/provider_policy.dart'; // v195zd

const _kPrimary = Color(0xFF2563EB);

class BillingFormController {
  final TextEditingController phone = TextEditingController();
  final TextEditingController legalName = TextEditingController();
  final TextEditingController street = TextEditingController();
  final TextEditingController city = TextEditingController();
  final TextEditingController zip = TextEditingController();
  final TextEditingController ico = TextEditingController();
  final TextEditingController dic = TextEditingController();
  final TextEditingController icDph = TextEditingController();
  final TextEditingController iban = TextEditingController();
  final TextEditingController payHandle = TextEditingController(); // v185
  final TextEditingController payRouting = TextEditingController();
  final TextEditingController payAccount = TextEditingController();
  final TextEditingController taxId = TextEditingController(); // v195zd
  final TextEditingController birthDate = TextEditingController();
  final GlobalKey<FormState> formKey = GlobalKey<FormState>();

  String country = 'Slovakia';
  String countryCode = 'SK';
  bool isCompany = false;
  /// Remeselník: 'company' | 'sole_trader' | 'private'.
  String providerType = 'company';
  bool vatPayer = false;
  bool selfBillingConsent = false;
  String payMethod = ''; // v185: US/CA zelle | interac | ach | check | cash
  bool privateDeclaration = false; // v195zd: čestné vyhlásenie súkromnej osoby (CZ / PL)
  bool privateNoBusiness60m = false; // PL: 60 mesiacov bez podnikania
  DateTime? privateDeclarationAt;

  /// Spustí validáciu všetkých polí formulára (zobrazí chyby pri poliach).
  bool validate() => formKey.currentState?.validate() ?? false;

  void load(BillingProfile p) {
    phone.text = p.phone;
    legalName.text = p.legalName;
    street.text = p.street;
    city.text = p.city;
    zip.text = p.zip;
    if (p.country.isNotEmpty) country = p.country;
    if (p.countryCode.isNotEmpty) countryCode = p.countryCode;
    isCompany = p.isCompany;
    providerType = p.providerType;
    ico.text = p.ico;
    dic.text = p.dic;
    vatPayer = p.vatPayer;
    icDph.text = p.icDph;
    iban.text = p.iban;
    payMethod = p.payMethod;
    payHandle.text = p.payHandle;
    payRouting.text = p.payRouting;
    payAccount.text = p.payAccount;
    selfBillingConsent = p.selfBillingConsent;
    taxId.text = p.taxId; // v195zd
    birthDate.text = BillingProfile.birthDateForDisplay(p.birthDate);
    privateDeclaration = p.privateDeclaration;
    privateNoBusiness60m = p.privateNoBusiness60m;
    privateDeclarationAt = p.privateDeclarationAt;
  }

  /// Zloží profil z polí formulára. V registrácii (kde adresu drží rodič)
  /// sa adresa a meno dodajú cez *Override parametre.
  BillingProfile toProfile({
    required String role,
    String? fallbackName,
    String? streetOverride,
    String? cityOverride,
    String? countryOverride,
    String? countryCodeOverride,
  }) {
    final isCraftsman = role == 'craftsman';
    final isPrivate = isCraftsman && providerType == 'private';
    final company = isCraftsman ? !isPrivate : isCompany;
    final name =
        (company ? legalName.text : (fallbackName ?? legalName.text)).trim();
    final vat = company && vatPayer && !_noVatCountry(countryCode);

    return BillingProfile(
      role: role,
      phone: phone.text.trim(),
      legalName: name,
      street: (streetOverride ?? street.text).trim(),
      city: (cityOverride ?? city.text).trim(),
      zip: zip.text.trim(),
      country: (countryOverride ?? country).trim(),
      countryCode: countryCodeOverride ?? countryCode,
      isCompany: company,
      providerType: isCraftsman ? providerType : 'company',
      ico: company ? BillingValidators.normIco(ico.text, countryCodeOverride ?? countryCode) : '',
      dic: company ? dic.text.trim() : '',
      vatPayer: vat,
      icDph: vat ? icDph.text.replaceAll(RegExp(r'\s+'), '').toUpperCase() : '',
      iban: isCraftsman
          ? iban.text.replaceAll(RegExp(r'\s+'), '').toUpperCase()
          : '',
      payMethod: isCraftsman ? payMethod : '',
      payHandle: isCraftsman && (payMethod == 'zelle' || payMethod == 'interac') ? payHandle.text.trim() : '',
      payRouting: isCraftsman && payMethod == 'ach' ? payRouting.text.replaceAll(RegExp(r'\s+'), '') : '',
      payAccount: isCraftsman && payMethod == 'ach' ? payAccount.text.replaceAll(RegExp(r'\s+'), '') : '',
      selfBillingConsent: isCraftsman && !isPrivate ? selfBillingConsent : false,
      taxId: isPrivate ? taxId.text.trim() : '', // v195zd
      birthDate: isPrivate ? (BillingProfile.parseBirthDate(birthDate.text) ?? '') : '',
      privateDeclaration: isPrivate && privateDeclaration,
      privateNoBusiness60m: isPrivate && privateNoBusiness60m,
      privateDeclarationAt: isPrivate && privateDeclaration ? privateDeclarationAt : null,
    );
  }

  void dispose() {
    phone.dispose();
    legalName.dispose();
    street.dispose();
    city.dispose();
    zip.dispose();
    ico.dispose();
    dic.dispose();
    icDph.dispose();
    iban.dispose();
    payHandle.dispose();
    payRouting.dispose();
    payAccount.dispose();
    taxId.dispose(); // v195zd
    birthDate.dispose();
  }
}

class BillingDetailsForm extends StatefulWidget {
  final String role; // 'customer' | 'craftsman'
  final BillingFormController controller;

  /// true = vlastné polia adresy (samostatná obrazovka),
  /// false = adresu drží rodičovský formulár (registrácia).
  final bool showAddress;

  /// false = telefón sa pýta inde (napr. registrácia remeselníka).
  final bool showPhone;

  /// Ponúknuť remeselníkovi voľbu "súkromná osoba" (config/pricing.privateProvidersEnabled).
  final bool allowPrivate;

  /// Zavolá sa po zmene typu poskytovateľa (rodič si prekreslí napr. zoznam profesií).
  final VoidCallback? onProviderTypeChanged;

  /// Zoznam krajín — potrebný len pri showAddress: true.
  final List<String> countryNames;
  final Map<String, String> countryMap;

  const BillingDetailsForm({
    super.key,
    required this.role,
    required this.controller,
    this.showAddress = true,
    this.showPhone = true,
    this.allowPrivate = false,
    this.onProviderTypeChanged,
    this.countryNames = const [],
    this.countryMap = const {},
  });

  @override
  State<BillingDetailsForm> createState() => _BillingDetailsFormState();
}

class _BillingDetailsFormState extends State<BillingDetailsForm> {
  BillingFormController get _c => widget.controller;

  // v195zd: nastavenie súkromných osôb (povolené krajiny) z config/pricing
  PrivateConfig _cfg = const PrivateConfig();
  bool _cfgLoaded = false;

  @override
  void initState() {
    super.initState();
    if (widget.role == 'craftsman') {
      PrivateConfig.load().then((c) {
        if (mounted) setState(() { _cfg = c; _cfgLoaded = true; });
      });
    }
  }

  /// Je voľba "súkromná osoba" povolená v krajine zvolenej vo formulári?
  bool get _privOkHere =>
      (widget.allowPrivate || _cfg.enabled) && privateMarketEnabled(_cfg.markets, _c.countryCode);

  String _privateHint() {
    final k = 'provider_private_hint_${_c.countryCode}';
    final t = k.tr();
    return t == k ? 'provider_private_hint'.tr() : t;
  }

  Widget _declBox(bool value, void Function(bool) set, String text) {
    return FormField<bool>(
      initialValue: value,
      validator: (_) => value ? null : 'billing_consent_required'.tr(),
      builder: (state) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            activeColor: _kPrimary,
            value: value,
            onChanged: (v) {
              setState(() => set(v ?? false));
              state.didChange(v);
            },
            title: Text(text, style: const TextStyle(fontSize: 13, height: 1.4)),
          ),
          if (state.hasError)
            Padding(
              padding: const EdgeInsets.only(left: 12),
              child: Text(state.errorText ?? '',
                  style: TextStyle(color: Colors.red.shade700, fontSize: 12)),
            ),
        ],
      ),
    );
  }

  /// Súkromná osoba: upozornenie na nepovolenú krajinu + (CZ / PL) daňové ID, dátum narodenia a čestné vyhlásenia.
  List<Widget> _privateExtras() {
    if (!_isPrivate) return const <Widget>[];
    final cc = _c.countryCode;
    final blocked = _cfgLoaded && !_privOkHere;
    final needDecl = BillingProfile.privateDeclarationRequired(cc);
    return <Widget>[
      FormField<bool>(
        validator: (_) => blocked ? 'private_market_not_enabled'.tr() : null,
        builder: (state) => blocked
            ? Container(
                margin: const EdgeInsets.only(top: 10),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                    color: Colors.orange.shade50,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Colors.orange.shade200)),
                child: Text('private_market_not_enabled'.tr(),
                    style: TextStyle(fontSize: 12.5, color: Colors.orange.shade900, height: 1.35)))
            : const SizedBox.shrink(),
      ),
      if (needDecl) ...[
        const SizedBox(height: 12),
        _field(_c.taxId, 'private_tax_id'.tr(), Icons.badge_outlined,
            validator: (v) => (v == null || v.trim().length < 5) ? 'billing_err_required'.tr() : null),
        _field(_c.birthDate, 'private_birth_date'.tr(), Icons.cake_outlined,
            keyboardType: TextInputType.datetime,
            validator: (v) => BillingProfile.parseBirthDate(v ?? '') == null ? 'billing_err_required'.tr() : null),
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Text('private_dac7_note'.tr(),
              style: TextStyle(fontSize: 12, color: Colors.grey.shade600, height: 1.35)),
        ),
        _declBox(_c.privateDeclaration, (v) => _c.privateDeclaration = v,
            cc == 'PL' ? 'private_decl_PL'.tr() : 'private_decl_CZ'.tr()),
        if (cc == 'PL')
          _declBox(_c.privateNoBusiness60m, (v) => _c.privateNoBusiness60m = v, 'private_decl_pl_60m'.tr()),
      ],
    ];
  }
  bool get _isCraftsman => widget.role == 'craftsman';
  bool get _isPrivate => _isCraftsman && _c.providerType == 'private';

  Widget _title(IconData icon, String text) => Row(children: [
        Container(
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(
            color: _kPrimary.withOpacity(0.08),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(icon, size: 15, color: _kPrimary),
        ),
        const SizedBox(width: 8),
        Text(text,
            style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.bold,
                color: Color(0xFF1E293B))),
      ]);

  // v185: USA/Kanada - platobné údaje namiesto IBANu
  List<Widget> _payFieldsNA() {
    final ca = _c.countryCode == 'CA';
    final methods = ca ? ['interac', 'ach', 'check', 'cash'] : ['zelle', 'ach', 'check', 'cash'];
    final cur = methods.contains(_c.payMethod) ? _c.payMethod : null;
    return [
      Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: DropdownButtonFormField<String>(
          value: cur,
          isExpanded: true,
          validator: (v) => v == null ? 'billing_err_required'.tr() : null,
          decoration: InputDecoration(
            labelText: 'pay_method'.tr(),
            prefixIcon: const Icon(Icons.payments_outlined),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: _kPrimary, width: 2),
            ),
          ),
          items: [
            for (final m in methods)
              DropdownMenuItem(value: m, child: Text('pay_method_$m'.tr())),
          ],
          onChanged: (v) => setState(() => _c.payMethod = v ?? ''),
        ),
      ),
      if (cur == 'zelle' || cur == 'interac')
        _field(
          _c.payHandle,
          'pay_handle_$cur'.tr(),
          Icons.alternate_email,
          keyboardType: TextInputType.emailAddress,
          validator: (v) => (v == null || v.trim().length < 5) ? 'billing_err_required'.tr() : null,
        ),
      if (cur == 'ach') ...[
        _field(
          _c.payRouting,
          (ca ? 'pay_routing_ca' : 'pay_routing_us').tr(),
          Icons.account_balance_outlined,
          keyboardType: TextInputType.number,
          validator: (v) {
            final d = (v ?? '').replaceAll(RegExp(r'[\s-]'), '');
            if (!RegExp(r'^[0-9]+$').hasMatch(d)) return 'billing_err_required'.tr();
            if (!ca && d.length != 9) return 'billing_err_required'.tr();
            if (ca && d.length != 8) return 'billing_err_required'.tr();
            return null;
          },
        ),
        _field(
          _c.payAccount,
          'pay_account'.tr(),
          Icons.numbers_outlined,
          keyboardType: TextInputType.number,
          validator: (v) {
            final d = (v ?? '').replaceAll(RegExp(r'\s'), '');
            return RegExp(r'^[0-9]{4,17}$').hasMatch(d) ? null : 'billing_err_required'.tr();
          },
        ),
      ],
      if (cur == 'check' || cur == 'cash')
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Text('pay_hint_$cur'.tr(),
              style: TextStyle(fontSize: 12.5, color: Colors.grey.shade700, height: 1.35)),
        ),
    ];
  }

  Widget _field(
    TextEditingController ctrl,
    String label,
    IconData icon, {
    String? Function(String?)? validator,
    TextInputType? keyboardType,
    TextCapitalization capitalization = TextCapitalization.none,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextFormField(
        controller: ctrl,
        keyboardType: keyboardType,
        textCapitalization: capitalization,
        validator: validator,
        decoration: InputDecoration(
          labelText: label,
          prefixIcon: Icon(icon),
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: const BorderSide(color: _kPrimary, width: 2),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final showCompany = (_isCraftsman && !_isPrivate) || (!_isCraftsman && _c.isCompany);
    final showLegalName = widget.showAddress || showCompany;

    return Form(
      key: _c.formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _title(Icons.receipt_long_outlined, 'billing_title'.tr()),
          const SizedBox(height: 6),
          Text(
            _isCraftsman
                ? 'billing_subtitle_craftsman'.tr()
                : 'billing_subtitle_customer'.tr(),
            style: TextStyle(
                fontSize: 13, color: Colors.grey.shade600, height: 1.4),
          ),
          const SizedBox(height: 14),

          // Remeselník: firma / živnostník / (ak je povolené) súkromná osoba
          if (_isCraftsman) ...[
            Text('provider_type_title'.tr(),
                style: const TextStyle(
                    fontSize: 14, fontWeight: FontWeight.w600)),
            const SizedBox(height: 8),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final t in [
                'company',
                'sole_trader',
                if (_privOkHere || _c.providerType == 'private') 'private', // v195zd
              ])
                ChoiceChip(
                  label: Text('provider_$t'.tr()),
                  selected: _c.providerType == t,
                  selectedColor: _kPrimary.withOpacity(0.15),
                  onSelected: (_) {
                    setState(() => _c.providerType = t);
                    widget.onProviderTypeChanged?.call();
                  },
                ),
            ]),
            if (_isPrivate)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(_privateHint(), // v195zd
                    style: TextStyle(
                        fontSize: 12, color: Colors.grey.shade600, height: 1.4)),
              ),
            ..._privateExtras(), // v195zd
            const SizedBox(height: 14),
          ],

          if (widget.showPhone)
            _field(_c.phone, 'billing_phone'.tr(), Icons.phone_outlined,
                validator: BillingValidators.phone,
                keyboardType: TextInputType.phone),

          // Zákazník: prepínač "nakupujem ako firma"
          if (!_isCraftsman)
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              activeColor: _kPrimary,
              value: _c.isCompany,
              onChanged: (v) => setState(() => _c.isCompany = v),
              title: Text('billing_buying_as_company'.tr(),
                  style: const TextStyle(
                      fontSize: 14, fontWeight: FontWeight.w600)),
            ),

          if (showLegalName)
            _field(
              _c.legalName,
              showCompany ? 'billing_legal_name'.tr() : 'name'.tr(),
              Icons.badge_outlined,
              validator: BillingValidators.notEmpty,
            ),

          if (widget.showAddress) ...[
            _field(_c.street, 'street'.tr(), Icons.signpost_outlined,
                validator: BillingValidators.notEmpty),
            _field(_c.city, 'city'.tr(), Icons.location_city_outlined,
                validator: BillingValidators.notEmpty),
          ],

          _field(
            _c.zip,
            'billing_zip'.tr(),
            Icons.markunread_mailbox_outlined,
            validator: (v) =>
                BillingValidators.zip(v, countryCode: _c.countryCode),
          ),

          if (widget.showAddress)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: DropdownButtonFormField<String>(
                value: widget.countryNames.contains(_c.country)
                    ? _c.country
                    : null,
                isExpanded: true,
                validator: BillingValidators.notEmpty,
                decoration: InputDecoration(
                  labelText: 'country'.tr(),
                  prefixIcon: const Icon(Icons.flag_outlined),
                  border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12)),
                ),
                items: widget.countryNames
                    .map((n) => DropdownMenuItem(
                          value: n,
                          child: Text(n, overflow: TextOverflow.ellipsis),
                        ))
                    .toList(),
                onChanged: (v) => setState(() {
                  _c.country = v!;
                  _c.countryCode = widget.countryMap[v] ?? 'SK';
                }),
              ),
            ),

          if (showCompany) ...[
            _field(_c.ico, _c.countryCode == 'US' ? 'EIN' : (_c.countryCode == 'CA' ? 'Business No.' : 'billing_ico'.tr()), Icons.numbers_outlined,
                validator: (v) =>
                    BillingValidators.ico(v, countryCode: _c.countryCode),
                keyboardType: TextInputType.text),
            if (_c.countryCode != 'US' && _c.countryCode != 'CA') _field(_c.dic, 'billing_dic'.tr(), Icons.numbers_outlined,
                validator: (v) =>
                    BillingValidators.dic(v, countryCode: _c.countryCode, vatPayer: _c.vatPayer),
                keyboardType: TextInputType.text),
            if (_noVatCountry(_c.countryCode))
              Container(
                margin: const EdgeInsets.only(bottom: 12),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.blue.shade50,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.blue.shade100)),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Icon(Icons.info_outline, size: 18, color: Colors.blue.shade700),
                  const SizedBox(width: 8),
                  Expanded(child: Text('billing_us_tax_note'.tr(),
                      style: TextStyle(fontSize: 12.5, color: Colors.blue.shade900, height: 1.35))),
                ])), // v181
            if (!_noVatCountry(_c.countryCode)) SwitchListTile(
              contentPadding: EdgeInsets.zero,
              activeColor: _kPrimary,
              value: _c.vatPayer,
              onChanged: (v) => setState(() => _c.vatPayer = v),
              title: Text('billing_vat_payer'.tr(),
                  style: const TextStyle(
                      fontSize: 14, fontWeight: FontWeight.w600)),
            ),
            if (_c.vatPayer && !_noVatCountry(_c.countryCode))
              _field(
                _c.icDph,
                'billing_ic_dph'.tr().replaceAll('SK1234567890', _vatExample(_c.countryCode)),
                Icons.numbers_outlined,
                validator: (v) =>
                    BillingValidators.icDph(v, countryCode: _c.countryCode),
                capitalization: TextCapitalization.characters,
              ),
          ],

          if (_isCraftsman) ...[
            const SizedBox(height: 4),
            if (!BillingValidators.needsIban(_c.countryCode)) ..._payFieldsNA(), // v185
            if (BillingValidators.needsIban(_c.countryCode)) _field(
              _c.iban,
              'billing_iban'.tr(),
              Icons.account_balance_outlined,
              validator: (v) => !BillingValidators.needsIban(_c.countryCode) ? null : BillingValidators.iban(v),
              capitalization: TextCapitalization.characters,
            ),
            if (!_isPrivate) FormField<bool>(
              validator: (_) => _c.selfBillingConsent
                  ? null
                  : 'billing_consent_required'.tr(),
              builder: (state) => Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    controlAffinity: ListTileControlAffinity.leading,
                    activeColor: _kPrimary,
                    value: _c.selfBillingConsent,
                    onChanged: (v) {
                      setState(() => _c.selfBillingConsent = v ?? false);
                      state.didChange(v);
                    },
                    title: Text(
                      'billing_selfbilling_consent'.tr(),
                      style: const TextStyle(fontSize: 13, height: 1.4),
                    ),
                  ),
                  if (state.hasError)
                    Padding(
                      padding: const EdgeInsets.only(left: 12),
                      child: Text(
                        state.errorText ?? '',
                        style: TextStyle(
                            color: Colors.red.shade700, fontSize: 12),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
// v172: USA/Kanada nemajú DPH (outside_scope), príklady IČ DPH podľa krajiny
bool _noVatCountry(String c) => c == 'US' || c == 'CA';
String _vatExample(String c) {
  switch (c) {
    case 'CZ': return 'CZ12345678';
    case 'DE': return 'DE123456789';
    case 'AT': return 'ATU12345678';
    case 'PL': return 'PL1234567890';
    case 'HU': return 'HU12345678';
    case 'ES': return 'ESX1234567X';
    case 'GB': return 'GB123456789'; // v195zf
    case 'FR': return 'FR12345678901'; // v195zf
    case 'CH': return 'CHE123456789MWST'; // v195zf
    default: return 'SK1234567890';
  }
}

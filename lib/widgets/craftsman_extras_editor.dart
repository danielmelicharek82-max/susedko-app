// lib/widgets/craftsman_extras_editor.dart
//
// Editor vybavenia, podmienok služieb a certifikátov v profile remeselníka.
// Zoznam vybavenia sa mení podľa vybraných profesií. Zmeny sa priebežne
// posielajú rodičovi cez onChanged (rodič ich uloží spolu s profilom).

import 'package:flutter/material.dart';
import 'package:easy_localization/easy_localization.dart';
import '../models/craftsman_extras.dart';
import '../data/equipment_catalog.dart';
import 'craftsman_extras_view.dart' show kLanguageNames;
import 'package:firebase_auth/firebase_auth.dart';
import '../services/billing_profile_service.dart';

const _kPrimary = Color(0xFF2563EB);
const _kCertTypes = [
  'licence', 'professional', 'manufacturer', 'safety', 'insurance', 'other'
];

class CraftsmanExtrasEditor extends StatefulWidget {
  final CraftsmanExtras initial;
  final Set<String> professions;
  final ValueChanged<CraftsmanExtras> onChanged;

  const CraftsmanExtrasEditor({
    super.key,
    required this.initial,
    required this.professions,
    required this.onChanged,
  });

  @override
  State<CraftsmanExtrasEditor> createState() => _CraftsmanExtrasEditorState();
}

class _CraftsmanExtrasEditorState extends State<CraftsmanExtrasEditor> {
  late final CraftsmanExtras _e;
  late final TextEditingController _team;
  late final TextEditingController _radius;
  late final TextEditingController _years;
  late final TextEditingController _warranty;
  bool? _vatPayer; // z fakturačných údajov (len na čítanie)

  @override
  void initState() {
    super.initState();
    _e = widget.initial.clone();
    _team     = TextEditingController(text: _e.teamSize?.toString() ?? '');
    _radius   = TextEditingController(text: _e.serviceRadiusKm?.toString() ?? '');
    _years    = TextEditingController(text: _e.yearsExperience?.toString() ?? '');
    _warranty = TextEditingController(text: _e.warrantyMonths?.toString() ?? '');
    _loadVat();
    // rodič drží referenciu na upravovanú kópiu
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.onChanged(_e);
    });
  }

  @override
  void dispose() {
    _team.dispose(); _radius.dispose(); _years.dispose(); _warranty.dispose();
    super.dispose();
  }

  void _emit() {
    setState(() {});
    widget.onChanged(_e);
  }

  int? _parse(String s) {
    final v = int.tryParse(s.trim());
    return (v == null || v < 0) ? null : v;
  }

  Future<void> _loadVat() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;
    try {
      final p = await BillingProfileService.load(uid);
      if (mounted) setState(() => _vatPayer = p?.vatPayer ?? false);
    } catch (_) {}
  }

  Widget _vatRow() => _vatPayer == null
      ? const SizedBox.shrink()
      : Padding(
          padding: const EdgeInsets.only(top: 6, bottom: 4),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(child: Text('ex_vat_payer_label'.tr(),
                  style: const TextStyle(fontSize: 14))),
              Text(_vatPayer! ? 'ex_vat_yes'.tr() : 'ex_vat_no'.tr(),
                  style: const TextStyle(fontSize: 14,
                      fontWeight: FontWeight.w600, color: _kPrimary)),
            ]),
            Text('ex_vat_payer_hint'.tr(), style: TextStyle(
                fontSize: 12, color: Colors.grey.shade500)),
          ]));

  Widget _title(String text) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Text(text, style: const TextStyle(fontSize: 15,
        fontWeight: FontWeight.bold, color: Color(0xFF1E293B))));

  Widget _switch(String labelKey, bool value, ValueChanged<bool> set) =>
      SwitchListTile(
        dense: true,
        contentPadding: EdgeInsets.zero,
        title: Text(labelKey.tr(), style: const TextStyle(fontSize: 14)),
        value: value,
        activeColor: _kPrimary,
        onChanged: (v) { set(v); _emit(); });

  Widget _numField(TextEditingController c, String labelKey,
      ValueChanged<int?> set) =>
      TextField(
        controller: c,
        keyboardType: TextInputType.number,
        onChanged: (v) { set(_parse(v)); widget.onChanged(_e); },
        decoration: InputDecoration(
          labelText: labelKey.tr(),
          filled: true, fillColor: Colors.white,
          border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: Colors.grey.shade200)),
          enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: Colors.grey.shade200)),
          focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: _kPrimary, width: 2))));

  Widget _choiceChip(String label, bool selected, VoidCallback onTap) =>
      FilterChip(
        label: Text(label, style: TextStyle(fontSize: 13,
            fontWeight: selected ? FontWeight.bold : FontWeight.normal,
            color: selected ? Colors.white : Colors.grey.shade700)),
        selected: selected,
        showCheckmark: false,
        selectedColor: _kPrimary,
        backgroundColor: Colors.white,
        side: BorderSide(
            color: selected ? _kPrimary : Colors.grey.shade300),
        onSelected: (_) => onTap());

  Future<void> _addCertificate() async {
    final nameC   = TextEditingController();
    final issuerC = TextEditingController();
    final yearC   = TextEditingController();
    final validC  = TextEditingController();
    String type = 'professional';
    final result = await showDialog<CraftsmanCertificate>(
      context: context,
      builder: (ctx) => StatefulBuilder(builder: (ctx, setD) => AlertDialog(
        title: Text('ex_cert_add'.tr()),
        content: SingleChildScrollView(child: Column(
          mainAxisSize: MainAxisSize.min, children: [
          DropdownButtonFormField<String>(
            isExpanded: true,
            value: type,
            decoration: InputDecoration(labelText: 'ex_cert_type'.tr()),
            items: _kCertTypes.map((t) => DropdownMenuItem(
                value: t, child: Text('ex_cert_$t'.tr(),
                    overflow: TextOverflow.ellipsis))).toList(),
            onChanged: (v) => setD(() => type = v ?? type)),
          TextField(controller: nameC, maxLength: 120,
              decoration: InputDecoration(labelText: 'ex_cert_name'.tr())),
          TextField(controller: issuerC, maxLength: 120,
              decoration: InputDecoration(labelText: 'ex_cert_issuer'.tr())),
          TextField(controller: yearC, keyboardType: TextInputType.number,
              maxLength: 4,
              decoration: InputDecoration(labelText: 'ex_cert_year'.tr())),
          TextField(controller: validC, keyboardType: TextInputType.number,
              maxLength: 4,
              decoration: InputDecoration(
                  labelText: 'ex_cert_valid_until_label'.tr())),
        ])),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text('ex_cert_cancel'.tr())),
          TextButton(
              onPressed: () {
                final name = nameC.text.trim();
                if (name.isEmpty) return;
                int? yr(String s) {
                  final v = int.tryParse(s.trim());
                  return (v != null && v >= 1950 && v <= 2100) ? v : null;
                }
                Navigator.pop(ctx, CraftsmanCertificate(
                  type: type, name: name, issuer: issuerC.text.trim(),
                  year: yr(yearC.text), validUntilYear: yr(validC.text)));
              },
              child: Text('ex_cert_save'.tr())),
        ])));
    // Uvoľni až po dobehnutí animácie zatvorenia dialógu (inak červená obrazovka '_dependents.isEmpty').
    Future.delayed(const Duration(milliseconds: 600), () {
      nameC.dispose(); issuerC.dispose(); yearC.dispose(); validC.dispose();
    });
    if (!mounted) return;
    if (result != null) {
      _e.certificates.add(result);
      _emit();
    }
  }

  @override
  Widget build(BuildContext context) {
    final offered = equipmentKeysFor(widget.professions);
    // už zvolené položky, ktoré už nie sú v ponuke (zmena profesií), nezmiznú
    final shown = [
      ...offered,
      ..._e.equipment.where((k) => !offered.contains(k)),
    ];

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _title('ex_title_equipment'.tr()),
      Text('ex_equipment_hint'.tr(),
          style: TextStyle(fontSize: 13, color: Colors.grey.shade500)),
      const SizedBox(height: 10),
      if (shown.isEmpty)
        Text('ex_equipment_empty'.tr(), style: TextStyle(
            fontSize: 13, color: Colors.grey.shade500,
            fontStyle: FontStyle.italic))
      else
        Wrap(spacing: 8, runSpacing: 8, children: shown.map((k) {
          final sel = _e.equipment.contains(k);
          return _choiceChip(equipmentLabelKey(k).tr(), sel, () {
            sel ? _e.equipment.remove(k) : _e.equipment.add(k);
            _emit();
          });
        }).toList()),
      const SizedBox(height: 24),

      _title('ex_title_conditions'.tr()),
      _switch('ex_own_vehicle', _e.ownVehicle, (v) => _e.ownVehicle = v),
      _switch('ex_own_tools', _e.ownTools, (v) => _e.ownTools = v),
      _switch('ex_own_material', _e.ownMaterial, (v) => _e.ownMaterial = v),
      _switch('ex_customer_material', _e.customerMaterial,
          (v) => _e.customerMaterial = v),
      _switch('ex_emergency', _e.emergency, (v) => _e.emergency = v),
      _switch('ex_weekend', _e.weekend, (v) => _e.weekend = v),
      _switch('ex_free_inspection', _e.freeInspection,
          (v) => _e.freeInspection = v),
      _switch('ex_free_travel', _e.freeTravel, (v) => _e.freeTravel = v),
      _switch('ex_insured', _e.insured, (v) => _e.insured = v),
      _vatRow(),
      const SizedBox(height: 12),
      _numField(_years, 'ex_years_experience', (v) => _e.yearsExperience = v),
      const SizedBox(height: 10),
      _numField(_team, 'ex_team_size', (v) => _e.teamSize = v),
      const SizedBox(height: 10),
      _numField(_radius, 'ex_service_radius_km', (v) => _e.serviceRadiusKm = v),
      const SizedBox(height: 10),
      _numField(_warranty, 'ex_warranty_months', (v) => _e.warrantyMonths = v),
      const SizedBox(height: 16),
      Text('ex_languages'.tr(), style: const TextStyle(
          fontSize: 14, fontWeight: FontWeight.w600)),
      const SizedBox(height: 8),
      Wrap(spacing: 8, runSpacing: 8, children: kLanguageNames.entries.map((l) {
        final sel = _e.languages.contains(l.key);
        return _choiceChip(l.value, sel, () {
          sel ? _e.languages.remove(l.key) : _e.languages.add(l.key);
          _emit();
        });
      }).toList()),
      const SizedBox(height: 24),

      _title('ex_title_certificates'.tr()),
      Text('ex_cert_hint'.tr(),
          style: TextStyle(fontSize: 13, color: Colors.grey.shade500)),
      const SizedBox(height: 10),
      ..._e.certificates.asMap().entries.map((en) {
        final c = en.value;
        final meta = <String>[
          'ex_cert_${c.type}'.tr(),
          if (c.issuer.isNotEmpty) c.issuer,
          if (c.year != null) '${c.year}',
          if (c.validUntilYear != null)
            '${'ex_cert_valid_until'.tr()} ${c.validUntilYear}',
        ];
        return Container(
          margin: const EdgeInsets.only(bottom: 8),
          padding: const EdgeInsets.fromLTRB(14, 10, 6, 10),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Colors.grey.shade200)),
          child: Row(children: [
            Expanded(child: Column(
                crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(c.name, style: const TextStyle(
                  fontSize: 14, fontWeight: FontWeight.w600)),
              Text(meta.join(' · '), style: TextStyle(
                  fontSize: 12, color: Colors.grey.shade600)),
            ])),
            TextButton(
                onPressed: () {
                  _e.certificates.removeAt(en.key);
                  _emit();
                },
                child: Text('ex_cert_remove'.tr(),
                    style: const TextStyle(color: Colors.red))),
          ]));
      }),
      OutlinedButton(
        style: OutlinedButton.styleFrom(
          foregroundColor: _kPrimary,
          side: const BorderSide(color: _kPrimary),
          padding: const EdgeInsets.symmetric(vertical: 12),
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12))),
        onPressed: _addCertificate,
        child: Text('ex_cert_add'.tr())),
    ]);
  }
}

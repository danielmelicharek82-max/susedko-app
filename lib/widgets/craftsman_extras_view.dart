// lib/widgets/craftsman_extras_view.dart
//
// Zobrazenie vybavenia, podmienok služieb a certifikátov remeselníka.
// Používa sa na vlastnom profile remeselníka aj v detaile pre zákazníka.
// Bez ikon a odznakov — len text. Prázdne sekcie sa nezobrazia.

import 'package:flutter/material.dart';
import 'package:easy_localization/easy_localization.dart';
import '../models/craftsman_extras.dart';
import '../data/equipment_catalog.dart';

const _kPrimary = Color(0xFF2563EB);

const Map<String, String> kLanguageNames = {
  'sk': 'Slovenčina',
  'cs': 'Čeština',
  'en': 'English',
  'de': 'Deutsch',
  'pl': 'Polski',
  'hu': 'Magyar',
  'es': 'Español',
};

class CraftsmanExtrasView extends StatelessWidget {
  final CraftsmanExtras extras;
  const CraftsmanExtrasView({super.key, required this.extras});

  @override
  Widget build(BuildContext context) {
    final e = extras;
    if (e.isEmpty) return const SizedBox.shrink();

    final flags = <String>[
      if (e.ownVehicle) 'ex_own_vehicle'.tr(),
      if (e.ownTools) 'ex_own_tools'.tr(),
      if (e.ownMaterial) 'ex_own_material'.tr(),
      if (e.customerMaterial) 'ex_customer_material'.tr(),
      if (e.emergency) 'ex_emergency'.tr(),
      if (e.weekend) 'ex_weekend'.tr(),
      if (e.freeInspection) 'ex_free_inspection'.tr(),
      if (e.freeTravel) 'ex_free_travel'.tr(),
      if (e.insured) 'ex_insured'.tr(),
    ];
    final numbers = <String>[
      if (e.yearsExperience != null)
        '${'ex_years_experience'.tr()}: ${e.yearsExperience}',
      if (e.teamSize != null) '${'ex_team_size'.tr()}: ${e.teamSize}',
      if (e.serviceRadiusKm != null)
        '${'ex_service_radius_km'.tr()}: ${e.serviceRadiusKm} km',
      if (e.warrantyMonths != null)
        '${'ex_warranty_months'.tr()}: ${e.warrantyMonths}',
    ];
    final langs = e.languages
        .map((l) => kLanguageNames[l] ?? l)
        .toList();

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (e.equipment.isNotEmpty) ...[
        _card('ex_title_equipment'.tr(),
          Wrap(spacing: 8, runSpacing: 8,
            children: e.equipment
                .map((k) => _chip(equipmentLabelKey(k).tr(), strong: true))
                .toList())),
        const SizedBox(height: 14),
      ],
      if (flags.isNotEmpty || numbers.isNotEmpty || langs.isNotEmpty) ...[
        _card('ex_title_conditions'.tr(),
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (flags.isNotEmpty)
              Wrap(spacing: 8, runSpacing: 8,
                  children: flags.map((t) => _chip(t)).toList()),
            if (flags.isNotEmpty && (numbers.isNotEmpty || langs.isNotEmpty))
              const SizedBox(height: 12),
            ...numbers.map((t) => Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text(t, style: TextStyle(
                  fontSize: 13, color: Colors.grey.shade700)))),
            if (langs.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text('${'ex_languages'.tr()}: ${langs.join(', ')}',
                    style: TextStyle(
                        fontSize: 13, color: Colors.grey.shade700))),
          ])),
        const SizedBox(height: 14),
      ],
      if (e.certificates.isNotEmpty) ...[
        _card('ex_title_certificates'.tr(),
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            ...e.certificates.map((c) {
              final meta = <String>[
                'ex_cert_${c.type}'.tr(),
                if (c.issuer.isNotEmpty) c.issuer,
                if (c.year != null) '${c.year}',
                if (c.validUntilYear != null)
                  '${'ex_cert_valid_until'.tr()} ${c.validUntilYear}',
              ];
              return Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(c.name, style: const TextStyle(
                      fontSize: 14, fontWeight: FontWeight.w600,
                      color: Color(0xFF1E293B))),
                  const SizedBox(height: 2),
                  Text(meta.join(' · '), style: TextStyle(
                      fontSize: 12, color: Colors.grey.shade600)),
                ]));
            }),
            Text('ex_cert_declared'.tr(), style: TextStyle(
                fontSize: 11, color: Colors.grey.shade500,
                fontStyle: FontStyle.italic)),
          ])),
        const SizedBox(height: 14),
      ],
    ]);
  }

  Widget _chip(String text, {bool strong = false}) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
    decoration: BoxDecoration(
      color: strong
          ? _kPrimary.withOpacity(0.08) : Colors.grey.shade100,
      borderRadius: BorderRadius.circular(20),
      border: Border.all(
          color: strong
              ? _kPrimary.withOpacity(0.25) : Colors.grey.shade300)),
    child: Text(text, style: TextStyle(
        fontSize: 13, fontWeight: FontWeight.w600,
        color: strong ? _kPrimary : Colors.grey.shade700)));

  Widget _card(String title, Widget child) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(20),
      boxShadow: [BoxShadow(color: _kPrimary.withOpacity(0.05),
          blurRadius: 12, offset: const Offset(0, 3))]),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(title, style: const TextStyle(fontWeight: FontWeight.bold,
          fontSize: 14, color: Color(0xFF1E293B))),
      const SizedBox(height: 12),
      child,
    ]));
}

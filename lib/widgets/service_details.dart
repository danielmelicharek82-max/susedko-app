// lib/widgets/service_details.dart  (v195w)
// Zdravie a krása: kde má služba prebehnúť. Zvieratá: druh a počet kusov.
// Údaje idú do popisu dopytu (riadok „Údaje k službe: …“) a popri tom do polí servicePlace, animalSpecies, animalCount.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:easy_localization/easy_localization.dart';

const Set<String> kPlaceProfs = {
  'prof_fyzioterapeut', 'prof_psycholog', 'prof_logoped', 'prof_ergoterapeut', 'prof_nutricny_terapeut',
  'prof_kadernicka', 'prof_barberka', 'prof_koloristka', 'prof_kozmeticka', 'prof_kozmeticka_maserka',
  'prof_nechtarka', 'prof_nail_artist', 'prof_pedikerka', 'prof_maser', 'prof_vizazistka',
  'prof_brow_stylistka', 'prof_lash_stylistka', 'prof_laminacia_rias', 'prof_permanentny_makeup',
  'prof_skin_expert', 'prof_spa_terapeutka', 'prof_beauty_konzultantka',
};
const Set<String> kAnimalProfs = {
  'prof_veterinar_domace', 'prof_veterinar_hospodarske', 'prof_strihac_oviec', 'prof_podkuvac_koni',
  'prof_psi_strihac', 'prof_vycvik_psov', 'prof_starostlivost_zvierata',
};
// druh zvieraťa sa pýta len tam, kde ho profesia sama neurčuje
const Set<String> kSpeciesProfs = {
  'prof_veterinar_domace', 'prof_veterinar_hospodarske', 'prof_starostlivost_zvierata',
};
// počet kusov je povinný len tam, kde ide typicky o stádo / viac zvierat
const Set<String> kCountRequiredProfs = {
  'prof_veterinar_hospodarske', 'prof_strihac_oviec', 'prof_podkuvac_koni',
};

const List<String> _kSvcLinePrefixes = [
  'Údaje k službe:', 'Údaje ke službě:', 'Service details:', 'Angaben zur Leistung:',
  'Szczegóły usługi:', 'Szolgáltatási adatok:', 'Datos del servicio:',
];

class SvcData {
  String? place; // home | studio
  String? species; // dog | cat | horse | farm | other
  String count = '';

  bool get isEmpty => place == null && species == null && count.trim().isEmpty;

  void loadFrom(Map<String, dynamic> raw) {
    place = raw['servicePlace']?.toString();
    species = raw['animalSpecies']?.toString();
    final c = raw['animalCount'];
    if (c is num) count = c.toInt().toString();
  }
}

int? svcCountVal(String s) {
  final v = int.tryParse(s.trim());
  if (v == null || v < 1 || v > 9999) return null;
  return v;
}

bool svcNeedsPlace(Iterable<String> profs) => profs.any(kPlaceProfs.contains);
bool svcNeedsSpecies(Iterable<String> profs) => profs.any(kSpeciesProfs.contains);
bool svcNeedsCount(Iterable<String> profs) => profs.any(kAnimalProfs.contains);
bool svcCountRequired(Iterable<String> profs) => profs.any(kCountRequiredProfs.contains);
bool svcNeeded(Iterable<String> profs) => svcNeedsPlace(profs) || svcNeedsCount(profs);

String? svcError(Iterable<String> profs, SvcData d) {
  if (svcNeedsPlace(profs) && d.place == null) return 'svc_place_required';
  if (svcNeedsSpecies(profs) && d.species == null) return 'svc_species_required';
  if (svcCountRequired(profs) && svcCountVal(d.count) == null) return 'svc_count_required';
  if (svcNeedsCount(profs) && d.count.trim().isNotEmpty && svcCountVal(d.count) == null) return 'svc_count_required';
  return null;
}

String svcStrip(String text) {
  final lines = text.split('\n');
  final kept = lines.where((l) => !_kSvcLinePrefixes.any((p) => l.startsWith(p))).toList();
  if (kept.length == lines.length) return text;
  return kept.join('\n').trim();
}

String? svcLine(Iterable<String> profs, SvcData d) {
  final parts = <String>[];
  if (svcNeedsPlace(profs) && d.place != null) {
    parts.add('${'svc_ln_place'.tr()}: ${'svc_pv_${d.place}'.tr()}');
  }
  if (svcNeedsSpecies(profs) && d.species != null) {
    parts.add('${'svc_ln_species'.tr()}: ${'svc_sv_${d.species}'.tr()}');
  }
  final c = svcCountVal(d.count);
  if (svcNeedsCount(profs) && c != null) {
    parts.add('${'svc_ln_count'.tr()}: $c');
  }
  if (parts.isEmpty) return null;
  return '${'svc_line_prefix'.tr()} ${parts.join('; ')}';
}

Map<String, dynamic>? svcExtra(Iterable<String> profs, SvcData d) {
  final m = <String, dynamic>{};
  if (svcNeedsPlace(profs) && d.place != null) m['servicePlace'] = d.place;
  if (svcNeedsSpecies(profs) && d.species != null) m['animalSpecies'] = d.species;
  final c = svcCountVal(d.count);
  if (svcNeedsCount(profs) && c != null) m['animalCount'] = c;
  return m.isEmpty ? null : m;
}

const _kPrimary = Color(0xFF2563EB);

class SvcDetailsPicker extends StatefulWidget {
  final Set<String> profs;
  final SvcData data;
  final VoidCallback onChanged;
  const SvcDetailsPicker({super.key, required this.profs, required this.data, required this.onChanged});

  @override
  State<SvcDetailsPicker> createState() => _SvcDetailsPickerState();
}

class _SvcDetailsPickerState extends State<SvcDetailsPicker> {
  late final TextEditingController _count = TextEditingController(text: widget.data.count);

  @override
  void dispose() {
    _count.dispose();
    super.dispose();
  }

  Widget _title(String t) => Text(t,
      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: Color(0xFF1E293B)));

  Widget _chips(List<String> keys, String? sel, String Function(String) label, ValueChanged<String> on) =>
      Wrap(spacing: 8, runSpacing: 8, children: [
        for (final k in keys)
          ChoiceChip(
            label: Text(label(k)),
            selected: sel == k,
            selectedColor: _kPrimary.withOpacity(0.15),
            onSelected: (_) {
              setState(() => on(k));
              widget.onChanged();
            }),
      ]);

  @override
  Widget build(BuildContext context) {
    final d = widget.data;
    final profs = widget.profs;
    final req = svcCountRequired(profs);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      if (svcNeedsPlace(profs)) ...[
        _title('svc_place_title'.tr()),
        const SizedBox(height: 8),
        _chips(const ['home', 'studio'], d.place, (k) => 'svc_place_$k'.tr(), (k) => d.place = k),
      ],
      if (svcNeedsPlace(profs) && svcNeedsCount(profs)) const SizedBox(height: 16),
      if (svcNeedsSpecies(profs)) ...[
        _title('svc_species_title'.tr()),
        const SizedBox(height: 8),
        _chips(const ['dog', 'cat', 'horse', 'farm', 'other'], d.species, (k) => 'svc_sp_$k'.tr(), (k) => d.species = k),
        const SizedBox(height: 12),
      ],
      if (svcNeedsCount(profs)) ...[
        Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: Colors.grey.shade200),
            boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.03), blurRadius: 8)]),
          child: TextField(
            controller: _count,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            maxLength: 4,
            onChanged: (v) {
              d.count = v;
              widget.onChanged();
            },
            decoration: InputDecoration(
              labelText: req ? 'svc_count_label'.tr() : 'svc_count_label_opt'.tr(),
              hintText: 'svc_count_hint'.tr(),
              hintStyle: TextStyle(color: Colors.grey.shade400, fontSize: 13),
              counterText: '',
              border: InputBorder.none,
              contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12))),
        ),
      ],
    ]);
  }
}

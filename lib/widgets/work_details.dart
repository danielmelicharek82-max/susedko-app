// lib/widgets/work_details.dart  (v195v)
// Remeslá: kto dodá materiál + plocha v m².
// Údaje idú do popisu dopytu (riadok „Materiál a plocha: …“) a popri tom do polí materialBy, areaM2.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:easy_localization/easy_localization.dart';

const Set<String> kMaterialProfs = {
  'prof_maliar', 'prof_podlahar', 'prof_obkladac', 'prof_murar', 'prof_sadrokarton',
  'prof_fasadar', 'prof_tesar', 'prof_stolar', 'prof_strechar', 'prof_klampiar',
  'prof_instalater', 'prof_kurenar', 'prof_zamocnik',
};
const Set<String> kAreaProfs = {
  'prof_upratovanie', 'prof_maliar', 'prof_podlahar', 'prof_obkladac',
  'prof_sadrokarton', 'prof_fasadar', 'prof_zahradnik', // v195x
};

const List<String> _kWorkLinePrefixes = [
  'Materiál a plocha:', 'Materiál a plocha :', 'Material and area:', 'Material und Fläche:',
  'Materiał i powierzchnia:', 'Anyag és terület:', 'Material y superficie:',
];

class WorkData {
  String? material; // me | craft | unsure
  String area = '';

  bool get isEmpty => material == null && area.trim().isEmpty;

  void loadFrom(Map<String, dynamic> raw) {
    material = raw['materialBy']?.toString();
    final a = raw['areaM2'];
    if (a is num) area = workFmtArea(a.toDouble());
  }
}

double? workAreaVal(String s) {
  final v = double.tryParse(s.trim().replaceAll(',', '.'));
  if (v == null || v <= 0 || v > 100000) return null;
  return v;
}

String workFmtArea(double v) => v == v.roundToDouble() ? v.toInt().toString() : v.toString();

bool workNeedsMaterial(Iterable<String> profs) => profs.any(kMaterialProfs.contains);
bool workNeedsArea(Iterable<String> profs) => profs.any(kAreaProfs.contains);
bool workNeeded(Iterable<String> profs) => workNeedsMaterial(profs) || workNeedsArea(profs);

/// Kľúč chybovej hlášky (alebo null, ak je všetko vyplnené).
String? workError(Iterable<String> profs, WorkData d) {
  if (workNeedsMaterial(profs) && d.material == null) return 'work_mat_required';
  if (workNeedsArea(profs) && workAreaVal(d.area) == null) return 'work_area_required';
  return null;
}

/// Odstráni z popisu riadok „Materiál a plocha: …“ (v ktoromkoľvek jazyku).
String workStrip(String text) {
  final lines = text.split('\n');
  final kept = lines.where((l) => !_kWorkLinePrefixes.any((p) => l.startsWith(p))).toList();
  if (kept.length == lines.length) return text;
  return kept.join('\n').trim();
}

String? workLine(Iterable<String> profs, WorkData d) {
  final parts = <String>[];
  if (workNeedsMaterial(profs) && d.material != null) {
    parts.add('${'work_ln_mat'.tr()}: ${'work_mv_${d.material}'.tr()}');
  }
  final a = workAreaVal(d.area);
  if (workNeedsArea(profs) && a != null) {
    parts.add('${'work_ln_area'.tr()}: ${workFmtArea(a)} m²');
  }
  if (parts.isEmpty) return null;
  return '${'work_line_prefix'.tr()} ${parts.join('; ')}';
}

Map<String, dynamic>? workExtra(Iterable<String> profs, WorkData d) {
  final m = <String, dynamic>{};
  if (workNeedsMaterial(profs) && d.material != null) m['materialBy'] = d.material;
  final a = workAreaVal(d.area);
  if (workNeedsArea(profs) && a != null) m['areaM2'] = a;
  return m.isEmpty ? null : m;
}

const _kPrimary = Color(0xFF2563EB);

class WorkDetailsPicker extends StatefulWidget {
  final Set<String> profs;
  final WorkData data;
  final VoidCallback onChanged;
  const WorkDetailsPicker({super.key, required this.profs, required this.data, required this.onChanged});

  @override
  State<WorkDetailsPicker> createState() => _WorkDetailsPickerState();
}

class _WorkDetailsPickerState extends State<WorkDetailsPicker> {
  late final TextEditingController _area = TextEditingController(text: widget.data.area);

  @override
  void dispose() {
    _area.dispose();
    super.dispose();
  }

  Widget _title(String t) => Text(t,
      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: Color(0xFF1E293B)));

  @override
  Widget build(BuildContext context) {
    final d = widget.data;
    final profs = widget.profs;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      if (workNeedsArea(profs)) ...[
        _title('work_area_title'.tr()),
        const SizedBox(height: 8),
        Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: Colors.grey.shade200),
            boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.03), blurRadius: 8)]),
          child: TextField(
            controller: _area,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
            maxLength: 8,
            onChanged: (v) {
              d.area = v;
              widget.onChanged();
            },
            decoration: InputDecoration(
              labelText: 'work_area_label'.tr(),
              hintText: 'work_area_hint'.tr(),
              hintStyle: TextStyle(color: Colors.grey.shade400, fontSize: 13),
              suffixText: 'm²',
              counterText: '',
              border: InputBorder.none,
              contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12))),
        ),
      ],
      if (workNeedsArea(profs) && workNeedsMaterial(profs)) const SizedBox(height: 16),
      if (workNeedsMaterial(profs)) ...[
        _title('work_mat_title'.tr()),
        const SizedBox(height: 8),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final k in const ['me', 'craft', 'unsure'])
            ChoiceChip(
              label: Text('work_mat_$k'.tr()),
              selected: d.material == k,
              selectedColor: _kPrimary.withOpacity(0.15),
              onSelected: (_) {
                setState(() => d.material = k);
                widget.onChanged();
              }),
        ]),
      ],
    ]);
  }
}

// lib/widgets/move_scope_picker.dart  (v195t)
// Sťahovanie a dovoz materiálu: zákazník povinne zvolí rozsah práce
// (len doprava / aj nakladanie a vykladanie / len nosenie) a pri nakladaní poschodie a výťah.
// Voľba sa uloží ako riadok na začiatku popisu dopytu (vidí ho remeselník všade)
// a popri tom aj ako polia moveService / moveFloor.

import 'package:flutter/material.dart';
import 'package:easy_localization/easy_localization.dart';

const Set<String> kMoveProfs = {'prof_stahovacie_sluzby', 'prof_dovoz_materialu'};
const String kMoveCarryProf = 'prof_stahovacie_sluzby';

const List<String> _kMoveLinePrefixes = [
  'Rozsah práce:', 'Rozsah prací:', 'Scope of work:', 'Leistungsumfang:',
  'Zakres prac:', 'A munka terjedelme:', 'Alcance del trabajo:',
];

bool moveNeedsFloor(String? svc) => svc == 'load' || svc == 'carry';

/// Odstráni z popisu riadok „Rozsah práce: …“ (v ktoromkoľvek jazyku).
String moveStrip(String text) {
  final lines = text.split('\n');
  final kept = lines.where((l) => !_kMoveLinePrefixes.any((p) => l.startsWith(p))).toList();
  if (kept.length == lines.length) return text;
  return kept.join('\n').trim();
}

/// Riadok do popisu dopytu, napr. „Rozsah práce: doprava aj nakladanie a vykladanie; poschodie bez výťahu“.
String? moveLine(String? svc, String? floor) {
  if (svc == null) return null;
  final b = StringBuffer('move_line_prefix'.tr())..write(' ')..write('move_what_$svc'.tr());
  if (moveNeedsFloor(svc) && floor != null) {
    b..write('; ')..write('move_fl_$floor'.tr());
  }
  return b.toString();
}

const _kPrimary = Color(0xFF2563EB);

class MoveScopePicker extends StatelessWidget {
  final String? svc; // transport | load | carry
  final String? floor; // ground | lift | nolift
  final bool allowCarry;
  final ValueChanged<String> onSvc;
  final ValueChanged<String> onFloor;

  const MoveScopePicker({
    super.key,
    required this.svc,
    required this.floor,
    required this.allowCarry,
    required this.onSvc,
    required this.onFloor,
  });

  String _cap(String s) => s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);

  Widget _tile(String k) {
    final sel = svc == k;
    return GestureDetector(
      onTap: () => onSvc(k),
      child: Container(
        width: double.infinity,
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: sel ? _kPrimary.withOpacity(0.08) : Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: sel ? _kPrimary : Colors.grey.shade300, width: sel ? 2 : 1),
        ),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Padding(
            padding: const EdgeInsets.only(top: 1),
            child: Icon(sel ? Icons.radio_button_checked : Icons.radio_button_unchecked,
                size: 20, color: sel ? _kPrimary : Colors.grey.shade500),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('move_opt_$k'.tr(),
                  style: TextStyle(
                      fontSize: 14,
                      fontWeight: sel ? FontWeight.bold : FontWeight.w600,
                      color: const Color(0xFF1E293B))),
              const SizedBox(height: 2),
              Text('move_opt_${k}_d'.tr(),
                  style: TextStyle(fontSize: 12, color: Colors.grey.shade600)),
            ]),
          ),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('move_title'.tr(),
          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: Color(0xFF1E293B))),
      const SizedBox(height: 4),
      Text('move_hint'.tr(), style: TextStyle(fontSize: 12, color: Colors.grey.shade500)),
      const SizedBox(height: 10),
      _tile('transport'),
      _tile('load'),
      if (allowCarry) _tile('carry'),
      if (moveNeedsFloor(svc)) ...[
        const SizedBox(height: 6),
        Text('move_floor_title'.tr(),
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: Color(0xFF1E293B))),
        const SizedBox(height: 8),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final f in const ['ground', 'lift', 'nolift'])
            ChoiceChip(
              label: Text(_cap('move_fl_$f'.tr())),
              selected: floor == f,
              selectedColor: _kPrimary.withOpacity(0.15),
              onSelected: (_) => onFloor(f),
            ),
        ]),
      ],
    ]);
  }
}

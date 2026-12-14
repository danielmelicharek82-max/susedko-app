// lib/widgets/extra_details.dart  (v195x)
// IT/web: nové alebo úprava existujúceho. Catering/podujatia: počet osôb. Záhradník: odvoz odpadu.
// Údaje idú do popisu (riadok „Doplňujúce údaje: …“) a do polí extScope, extLink, guestCount, gardenWaste.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:easy_localization/easy_localization.dart';

const Set<String> kScopeProfs = {'prof_grafik', 'prof_webdesigner', 'prof_programator'};
const Set<String> kGuestProfs = {
  'prof_cukrar', 'prof_pekar', 'prof_catering', 'prof_kuchar', 'prof_barman', 'prof_grilmajster',
  'prof_dj', 'prof_hudobnik', 'prof_fotograf', 'prof_kameraman', 'prof_organizator_podujati',
};
const Set<String> kWasteProfs = {'prof_zahradnik'};

const List<String> _kExtLinePrefixes = [
  'Doplňujúce údaje:', 'Doplňující údaje:', 'Additional details:', 'Zusatzangaben:',
  'Dodatkowe informacje:', 'További adatok:', 'Datos adicionales:',
];

class ExtData {
  String? scope; // new | edit
  String link = '';
  String guests = '';
  String? waste; // yes | no | unsure

  bool get isEmpty => scope == null && link.trim().isEmpty && guests.trim().isEmpty && waste == null;

  void loadFrom(Map<String, dynamic> raw) {
    scope = raw['extScope']?.toString();
    link = (raw['extLink'] ?? '').toString();
    final g = raw['guestCount'];
    if (g is num) guests = g.toInt().toString();
    waste = raw['gardenWaste']?.toString();
  }
}

int? extGuestsVal(String s) {
  final v = int.tryParse(s.trim());
  if (v == null || v < 1 || v > 100000) return null;
  return v;
}

bool extNeedsScope(Iterable<String> p) => p.any(kScopeProfs.contains);
bool extNeedsGuests(Iterable<String> p) => p.any(kGuestProfs.contains);
bool extNeedsWaste(Iterable<String> p) => p.any(kWasteProfs.contains);
bool extNeeded(Iterable<String> p) => extNeedsScope(p) || extNeedsGuests(p) || extNeedsWaste(p);

String? extError(Iterable<String> p, ExtData d) {
  if (extNeedsScope(p) && d.scope == null) return 'ext_scope_required';
  if (extNeedsGuests(p) && extGuestsVal(d.guests) == null) return 'ext_guests_required';
  if (extNeedsWaste(p) && d.waste == null) return 'ext_waste_required';
  return null;
}

String extStrip(String text) {
  final lines = text.split('\n');
  final kept = lines.where((l) => !_kExtLinePrefixes.any((p) => l.startsWith(p))).toList();
  if (kept.length == lines.length) return text;
  return kept.join('\n').trim();
}

String? extLine(Iterable<String> p, ExtData d) {
  final parts = <String>[];
  if (extNeedsScope(p) && d.scope != null) {
    parts.add('${'ext_ln_scope'.tr()}: ${'ext_sv_${d.scope}'.tr()}');
    if (d.scope == 'edit' && d.link.trim().isNotEmpty) {
      parts.add('${'ext_ln_link'.tr()}: ${d.link.trim()}');
    }
  }
  final g = extGuestsVal(d.guests);
  if (extNeedsGuests(p) && g != null) parts.add('${'ext_ln_guests'.tr()}: $g');
  if (extNeedsWaste(p) && d.waste != null) {
    parts.add('${'ext_ln_waste'.tr()}: ${'ext_wv_${d.waste}'.tr()}');
  }
  if (parts.isEmpty) return null;
  return '${'ext_line_prefix'.tr()} ${parts.join('; ')}';
}

Map<String, dynamic>? extExtra(Iterable<String> p, ExtData d) {
  final m = <String, dynamic>{};
  if (extNeedsScope(p) && d.scope != null) {
    m['extScope'] = d.scope;
    if (d.scope == 'edit' && d.link.trim().isNotEmpty) m['extLink'] = d.link.trim();
  }
  final g = extGuestsVal(d.guests);
  if (extNeedsGuests(p) && g != null) m['guestCount'] = g;
  if (extNeedsWaste(p) && d.waste != null) m['gardenWaste'] = d.waste;
  return m.isEmpty ? null : m;
}

const _kPrimary = Color(0xFF2563EB);

class ExtDetailsPicker extends StatefulWidget {
  final Set<String> profs;
  final ExtData data;
  final VoidCallback onChanged;
  const ExtDetailsPicker({super.key, required this.profs, required this.data, required this.onChanged});

  @override
  State<ExtDetailsPicker> createState() => _ExtDetailsPickerState();
}

class _ExtDetailsPickerState extends State<ExtDetailsPicker> {
  late final TextEditingController _link = TextEditingController(text: widget.data.link);
  late final TextEditingController _guests = TextEditingController(text: widget.data.guests);

  @override
  void dispose() {
    _link.dispose();
    _guests.dispose();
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

  Widget _box(Widget child) => Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: Colors.grey.shade200),
          boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.03), blurRadius: 8)]),
        child: child);

  InputDecoration _dec(String label, String hint) => InputDecoration(
      labelText: label,
      hintText: hint,
      hintStyle: TextStyle(color: Colors.grey.shade400, fontSize: 13),
      counterText: '',
      border: InputBorder.none,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12));

  @override
  Widget build(BuildContext context) {
    final d = widget.data;
    final p = widget.profs;
    final blocks = <Widget>[];
    if (extNeedsScope(p)) {
      blocks.add(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _title('ext_scope_title'.tr()),
        const SizedBox(height: 8),
        _chips(const ['new', 'edit'], d.scope, (k) => 'ext_scope_$k'.tr(), (k) => d.scope = k),
        if (d.scope == 'edit') ...[
          const SizedBox(height: 10),
          _box(TextField(
            controller: _link,
            keyboardType: TextInputType.url,
            maxLength: 200,
            onChanged: (v) {
              d.link = v;
              widget.onChanged();
            },
            decoration: _dec('ext_link_label'.tr(), 'ext_link_hint'.tr()))),
        ],
      ]));
    }
    if (extNeedsGuests(p)) {
      blocks.add(_box(TextField(
        controller: _guests,
        keyboardType: TextInputType.number,
        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
        maxLength: 6,
        onChanged: (v) {
          d.guests = v;
          widget.onChanged();
        },
        decoration: _dec('ext_guests_label'.tr(), 'ext_guests_hint'.tr()))));
    }
    if (extNeedsWaste(p)) {
      blocks.add(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _title('ext_waste_title'.tr()),
        const SizedBox(height: 8),
        _chips(const ['yes', 'no', 'unsure'], d.waste, (k) => 'ext_waste_$k'.tr(), (k) => d.waste = k),
      ]));
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      for (var i = 0; i < blocks.length; i++) ...[
        if (i > 0) const SizedBox(height: 16),
        blocks[i],
      ],
    ]);
  }
}

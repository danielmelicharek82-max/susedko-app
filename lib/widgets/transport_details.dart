// lib/widgets/transport_details.dart  (v195u)
// Doprava (kuriér, odťahovka, transfery, preprava osôb, sťahovanie, dovoz materiálu):
// cieľová adresa „Kam“ + podľa profesie počet osôb a batožín / veľkosť zásielky / pojazdnosť vozidla.
// Údaje idú do popisu dopytu (riadok „Údaje k doprave: …“) a popri tom do polí
// routeTo, paxCount, luggageCount, parcelSize, vehicleRunning.

import 'package:flutter/material.dart';
import 'package:easy_localization/easy_localization.dart';

const Set<String> kTripProfs = {
  'prof_kurier', 'prof_odtahova_sluzba', 'prof_transfer_letisko',
  'prof_preprava_osob', 'prof_stahovacie_sluzby', 'prof_dovoz_materialu',
};
const Set<String> kPaxProfs = {'prof_transfer_letisko', 'prof_preprava_osob'};
const String kParcelProf = 'prof_kurier';
const String kTowProf = 'prof_odtahova_sluzba';

const List<String> _kTripLinePrefixes = [
  'Údaje k doprave:', 'Údaje k dopravě:', 'Transport details:', 'Angaben zum Transport:',
  'Szczegóły transportu:', 'Szállítási adatok:', 'Datos del transporte:',
];

class TripData {
  String from = ''; // v195zc: odkiaľ (adresa nakládky / vyzdvihnutia)
  String to = '';
  int pax = 1;
  int luggage = 0;
  String? parcel; // s | m | l | p
  String? vehicle; // yes | no

  void loadFrom(Map<String, dynamic> raw) {
    from = (raw['routeFrom'] ?? '').toString(); // v195zc
    to = (raw['routeTo'] ?? '').toString();
    final p = raw['paxCount'];
    if (p is num) pax = p.toInt();
    final l = raw['luggageCount'];
    if (l is num) luggage = l.toInt();
    parcel = raw['parcelSize']?.toString();
    vehicle = raw['vehicleRunning']?.toString();
  }
}

bool tripNeeded(Iterable<String> profs) => profs.any(kTripProfs.contains);

/// Kľúč chybovej hlášky (alebo null, ak je všetko vyplnené).
String? tripError(Iterable<String> profs, TripData d) {
  if (!tripNeeded(profs)) return null;
  if (d.to.trim().isEmpty) return 'trip_to_required';
  if (profs.contains(kParcelProf) && d.parcel == null) return 'trip_parcel_required';
  if (profs.contains(kTowProf) && d.vehicle == null) return 'trip_vehicle_required';
  return null;
}

/// v195zc: názov povinného poľa „Odkiaľ“ podľa profesie (kľúč prekladu).
String tripFromLabelKey(Iterable<String> profs) {
  if (profs.any(kPaxProfs.contains)) return 'trip_from_pax';
  if (profs.contains(kTowProf)) return 'trip_from_tow';
  return 'trip_from_goods';
}

/// Odstráni z popisu riadok „Údaje k doprave: …“ (v ktoromkoľvek jazyku).
String tripStrip(String text) {
  final lines = text.split('\n');
  final kept = lines.where((l) => !_kTripLinePrefixes.any((p) => l.startsWith(p))).toList();
  if (kept.length == lines.length) return text;
  return kept.join('\n').trim();
}

String? tripLine(Iterable<String> profs, TripData d) {
  if (!tripNeeded(profs) || d.to.trim().isEmpty) return null;
  final parts = <String>[
    if (d.from.trim().isNotEmpty) '${'trip_ln_from'.tr()}: ${d.from.trim()}', // v195zc
    '${'trip_ln_to'.tr()}: ${d.to.trim()}',
  ];
  if (profs.any(kPaxProfs.contains)) {
    parts.add('${'trip_ln_pax'.tr()}: ${d.pax}');
    parts.add('${'trip_ln_luggage'.tr()}: ${d.luggage}');
  }
  if (profs.contains(kParcelProf) && d.parcel != null) {
    parts.add('${'trip_ln_parcel'.tr()}: ${'trip_pv_${d.parcel}'.tr()}');
  }
  if (profs.contains(kTowProf) && d.vehicle != null) {
    parts.add('${'trip_ln_vehicle'.tr()}: ${'trip_vv_${d.vehicle}'.tr()}');
  }
  return '${'trip_line_prefix'.tr()} ${parts.join('; ')}';
}

Map<String, dynamic>? tripExtra(Iterable<String> profs, TripData d) {
  if (!tripNeeded(profs) || d.to.trim().isEmpty) return null;
  return {
    if (d.from.trim().isNotEmpty) 'routeFrom': d.from.trim(), // v195zc
    'routeTo': d.to.trim(),
    if (profs.any(kPaxProfs.contains)) 'paxCount': d.pax,
    if (profs.any(kPaxProfs.contains)) 'luggageCount': d.luggage,
    if (profs.contains(kParcelProf) && d.parcel != null) 'parcelSize': d.parcel,
    if (profs.contains(kTowProf) && d.vehicle != null) 'vehicleRunning': d.vehicle,
  };
}

const _kPrimary = Color(0xFF2563EB);

class TripDetailsPicker extends StatefulWidget {
  final Set<String> profs;
  final TripData data;
  final VoidCallback onChanged;
  const TripDetailsPicker({super.key, required this.profs, required this.data, required this.onChanged});

  @override
  State<TripDetailsPicker> createState() => _TripDetailsPickerState();
}

class _TripDetailsPickerState extends State<TripDetailsPicker> {
  late final TextEditingController _to = TextEditingController(text: widget.data.to);

  @override
  void dispose() {
    _to.dispose();
    super.dispose();
  }

  void _upd(VoidCallback f) {
    setState(f);
    widget.onChanged();
  }

  Widget _title(String t) => Text(t,
      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: Color(0xFF1E293B)));

  Widget _stepper(String label, int v, int min, int max, ValueChanged<int> on) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Row(children: [
          Expanded(child: Text(label, style: const TextStyle(fontSize: 14, color: Color(0xFF1E293B)))),
          IconButton(
            icon: const Icon(Icons.remove_circle_outline),
            color: _kPrimary,
            onPressed: v > min ? () => on(v - 1) : null),
          SizedBox(
            width: 32,
            child: Text('$v',
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold))),
          IconButton(
            icon: const Icon(Icons.add_circle_outline),
            color: _kPrimary,
            onPressed: v < max ? () => on(v + 1) : null),
        ]),
      );

  Widget _chips(List<String> keys, String? sel, String Function(String) label, ValueChanged<String> on) =>
      Wrap(spacing: 8, runSpacing: 8, children: [
        for (final k in keys)
          ChoiceChip(
            label: Text(label(k)),
            selected: sel == k,
            selectedColor: _kPrimary.withOpacity(0.15),
            onSelected: (_) => on(k)),
      ]);

  @override
  Widget build(BuildContext context) {
    final d = widget.data;
    final profs = widget.profs;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      _title('trip_title'.tr()),
      const SizedBox(height: 10), // v195zc: poznámka „adresa vyššie je odkiaľ“ zrušená – Odkiaľ je samostatné povinné pole
      Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: Colors.grey.shade200),
          boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.03), blurRadius: 8)]),
        child: TextField(
          controller: _to,
          maxLength: 200,
          onChanged: (v) {
            d.to = v;
            widget.onChanged();
          },
          decoration: InputDecoration(
            labelText: 'trip_to_label'.tr(),
            hintText: 'trip_to_hint'.tr(),
            hintStyle: TextStyle(color: Colors.grey.shade400, fontSize: 13),
            counterText: '',
            border: InputBorder.none,
            contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12))),
      ),
      if (profs.any(kPaxProfs.contains)) ...[
        const SizedBox(height: 10),
        _stepper('trip_pax'.tr(), d.pax, 1, 60, (v) => _upd(() => d.pax = v)),
        _stepper('trip_luggage'.tr(), d.luggage, 0, 40, (v) => _upd(() => d.luggage = v)),
      ],
      if (profs.contains(kParcelProf)) ...[
        const SizedBox(height: 12),
        _title('trip_parcel_title'.tr()),
        const SizedBox(height: 8),
        _chips(const ['s', 'm', 'l', 'p'], d.parcel, (k) => 'trip_parcel_$k'.tr(), (k) => _upd(() => d.parcel = k)),
      ],
      if (profs.contains(kTowProf)) ...[
        const SizedBox(height: 12),
        _title('trip_vehicle_title'.tr()),
        const SizedBox(height: 8),
        _chips(const ['yes', 'no'], d.vehicle, (k) => 'trip_veh_$k'.tr(), (k) => _upd(() => d.vehicle = k)),
      ],
    ]);
  }
}

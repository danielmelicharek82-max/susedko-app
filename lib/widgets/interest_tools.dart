// lib/widgets/interest_tools.dart
// zz60: mapa záujemcov (približná poloha), porovnanie 2-3 záujemcov, výpočet vzdialenosti.

import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:intl/intl.dart';
import '../models/craftsman.dart';
import '../screens/customer/craftsman_detail_screen.dart';

const _kPrimary = Color(0xFF2563EB);

double? zz60Km(GeoPoint? a, GeoPoint? b) {
  if (a == null || b == null) return null;
  const r = 6371.0;
  double rad(double x) => x * math.pi / 180;
  final dLat = rad(b.latitude - a.latitude), dLon = rad(b.longitude - a.longitude);
  final h = math.pow(math.sin(dLat / 2), 2) +
      math.cos(rad(a.latitude)) * math.cos(rad(b.latitude)) * math.pow(math.sin(dLon / 2), 2);
  return 2 * r * math.asin(math.sqrt(h.toDouble()));
}

String zz60KmText(double? km) {
  if (km == null) return '–';
  return '${km < 10 ? km.toStringAsFixed(1) : km.round().toString()} km';
}

class Zz60Entry {
  final Craftsman craftsman;
  final String? price;
  final double? km;
  const Zz60Entry(this.craftsman, {this.price, this.km});
}

// ───────────────────────── MAPA ─────────────────────────
class InterestMapScreen extends StatelessWidget {
  final List<Zz60Entry> entries;
  final GeoPoint? requestLocation;
  const InterestMapScreen({super.key, required this.entries, this.requestLocation});

  // poloha sa zaokrúhli na mriežku ~1 km, presná adresa sa nikdy nezobrazí
  static double _snap(double v) => (v * 100).round() / 100;

  @override
  Widget build(BuildContext context) {
    final markers = <Marker>{};
    final circles = <Circle>{};
    final pts = <LatLng>[];
    for (var i = 0; i < entries.length; i++) {
      final c = entries[i].craftsman;
      final g = c.geoPoint;
      if (g == null) continue;
      final p = LatLng(_snap(g.latitude), _snap(g.longitude));
      pts.add(p);
      circles.add(Circle(
          circleId: CircleId('c${c.id}'), center: p, radius: 1000,
          fillColor: _kPrimary.withOpacity(0.15),
          strokeColor: _kPrimary, strokeWidth: 1));
      final sn = <String>[
        if (c.reviewCount > 0) '★ ${c.rating.toStringAsFixed(1)} (${c.reviewCount})',
        if (entries[i].km != null) zz60KmText(entries[i].km),
        if (entries[i].price != null) entries[i].price!,
      ].join(' · ');
      markers.add(Marker(
          markerId: MarkerId(c.id), position: p,
          infoWindow: InfoWindow(
              title: '${i + 1}. ${c.name}', snippet: sn,
              onTap: () => Navigator.push(context, MaterialPageRoute(
                  builder: (_) => CraftsmanDetailScreen(craftsman: c))))));
    }
    final rl = requestLocation;
    if (rl != null) {
      final p = LatLng(rl.latitude, rl.longitude);
      pts.add(p);
      markers.add(Marker(
          markerId: const MarkerId('zz60_request'), position: p,
          icon: BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueAzure),
          infoWindow: InfoWindow(title: 'zz60_you'.tr())));
    }

    Widget body;
    if (pts.isEmpty) {
      body = Center(child: Padding(padding: const EdgeInsets.all(24),
          child: Text('zz60_map_empty'.tr(), textAlign: TextAlign.center)));
    } else {
      final lats = pts.map((p) => p.latitude), lngs = pts.map((p) => p.longitude);
      final minLat = lats.reduce(math.min), maxLat = lats.reduce(math.max);
      final minLng = lngs.reduce(math.min), maxLng = lngs.reduce(math.max);
      final span = math.max(math.max(maxLat - minLat, maxLng - minLng), 0.02);
      final zoom = (math.log(360 / span) / math.ln2 - 1).clamp(5.0, 14.0).toDouble();
      body = GoogleMap(
          initialCameraPosition: CameraPosition(
              target: LatLng((minLat + maxLat) / 2, (minLng + maxLng) / 2), zoom: zoom),
          markers: markers, circles: circles,
          myLocationButtonEnabled: false, zoomControlsEnabled: true);
    }
    return Scaffold(
      appBar: AppBar(title: Text('zz60_map_title'.tr())),
      body: Column(children: [
        Container(
            width: double.infinity,
            color: _kPrimary.withOpacity(0.07),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            child: Text('zz60_map_hint'.tr(),
                style: TextStyle(fontSize: 12, color: Colors.grey.shade700))),
        Expanded(child: body),
      ]));
  }
}

// ───────────────────────── POROVNANIE ─────────────────────────
Future<Map<String, dynamic>> zz60LoadMeta(String id) async {
  final db = FirebaseFirestore.instance;
  final out = <String, dynamic>{};
  try {
    final cd = await db.collection('craftsmen').doc(id).get();
    final n = (cd.data() ?? {})['completedOrders'];
    if (n is num) out['done'] = n.toInt();
  } catch (e) {
    debugPrint('zz60 done: $e');
  }
  try {
    final d = await db.collection('craftsmen').doc(id)
        .collection('availability').doc('slots').get();
    final today = DateFormat('yyyy-MM-dd').format(DateTime.now());
    final keys = (d.data() ?? {}).entries
        .where((e) => RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(e.key) &&
            e.key.compareTo(today) >= 0 && e.value is List && (e.value as List).isNotEmpty)
        .map((e) => e.key).toList()..sort();
    if (keys.isNotEmpty) out['free'] = DateTime.parse(keys.first);
  } catch (e) {
    debugPrint('zz60 free: $e');
  }
  return out;
}

class InterestCompareSheet extends StatefulWidget {
  final List<Zz60Entry> entries;
  final String currency;
  const InterestCompareSheet({super.key, required this.entries, this.currency = ''});
  @override
  State<InterestCompareSheet> createState() => _InterestCompareSheetState();
}

class _InterestCompareSheetState extends State<InterestCompareSheet> {
  final Map<String, Map<String, dynamic>> _meta = {};

  @override
  void initState() {
    super.initState();
    for (final e in widget.entries) {
      zz60LoadMeta(e.craftsman.id).then((m) {
        if (mounted) setState(() => _meta[e.craftsman.id] = m);
      });
    }
  }

  Widget _cell(String t, {bool bold = false, Color? color}) => Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 9),
      child: Text(t, style: TextStyle(
          fontSize: 12.5, fontWeight: bold ? FontWeight.bold : FontWeight.w500,
          color: color ?? Colors.grey.shade800)));

  TableRow _row(String label, List<String> vals, {bool header = false}) => TableRow(
      decoration: BoxDecoration(
          color: header ? _kPrimary.withOpacity(0.07) : null,
          border: Border(bottom: BorderSide(color: Colors.grey.shade200))),
      children: [
        _cell(label, color: Colors.grey.shade600),
        for (final v in vals) _cell(v, bold: header),
      ]);

  @override
  Widget build(BuildContext context) {
    final es = widget.entries;
    final hasPrice = es.any((e) => e.price != null);
    final hasRate = es.any((e) => e.craftsman.displayRate != null);
    return SafeArea(child: Padding(
      padding: const EdgeInsets.fromLTRB(12, 14, 12, 16),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Text('zz60_cmp_title'.tr(),
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
        const SizedBox(height: 10),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Table(
            defaultColumnWidth: const FixedColumnWidth(118),
            columnWidths: const {0: FixedColumnWidth(96)},
            children: [
              _row('', [for (var i = 0; i < es.length; i++) '${i + 1}. ${es[i].craftsman.name}'], header: true),
              if (hasPrice) _row('zz60_cmp_price'.tr(), [for (final e in es) e.price ?? '–']),
              if (hasRate) _row('zz60_cmp_rate'.tr(), [for (final e in es)
                e.craftsman.displayRate == null ? '–'
                    : '${e.craftsman.displayRate!.toStringAsFixed(0)} ${widget.currency}/h']),
              _row('zz60_cmp_rating'.tr(), [for (final e in es)
                e.craftsman.reviewCount > 0
                    ? '★ ${e.craftsman.rating.toStringAsFixed(1)} (${e.craftsman.reviewCount})' : '–']),
              _row('zz60_cmp_dist'.tr(), [for (final e in es) zz60KmText(e.km)]),
              _row('zz60_cmp_free'.tr(), [for (final e in es)
                _meta[e.craftsman.id] == null ? '…'
                    : (_meta[e.craftsman.id]!['free'] is DateTime
                        ? DateFormat('d. M. yyyy').format(_meta[e.craftsman.id]!['free'] as DateTime) : '–')]),
              _row('zz60_cmp_done'.tr(), [for (final e in es)
                _meta[e.craftsman.id] == null ? '…'
                    : '${_meta[e.craftsman.id]!['done'] ?? 0}']),
            ])),
      ])));
  }
}

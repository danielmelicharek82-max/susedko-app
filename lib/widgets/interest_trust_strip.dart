// lib/widgets/interest_trust_strip.dart
// zz58: na karte záujemcu (hromadný dopyt) ukáže, čo pomáha pri výbere:
// odznaky, vzdialenosť, najbližší voľný termín, posledné hodnotenie a náhľad portfólia.

import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:intl/intl.dart';
import '../models/craftsman.dart';
import '../screens/customer/craftsman_detail_screen.dart';

const _kPrimary = Color(0xFF2563EB);

class InterestTrustStrip extends StatefulWidget {
  final Craftsman craftsman;
  final GeoPoint? requestLocation;
  final List<String> badges; // zz60
  const InterestTrustStrip({super.key, required this.craftsman, this.requestLocation, this.badges = const []});

  @override
  State<InterestTrustStrip> createState() => _InterestTrustStripState();
}

class _InterestTrustStripState extends State<InterestTrustStrip> {
  List<String> _photos = [];
  Map<String, dynamic>? _review;
  DateTime? _nextFree;
  int _done = 0; // zz59

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final db = FirebaseFirestore.instance;
    final id = widget.craftsman.id;
    // zz59: pocet dokoncenych zakaziek (server pocitadlo)
    try {
      final cd = await db.collection('craftsmen').doc(id).get();
      final n = (cd.data() ?? {})['completedOrders'];
      if (mounted && n is num && n > 0) setState(() => _done = n.toInt());
    } catch (e) {
      debugPrint('zz59 done: $e');
    }
    // portfólio (najnovšie fotky)
    try {
      final s = await db.collection('craftsmen').doc(id).collection('portfolio')
          .orderBy('createdAt', descending: true).limit(4).get();
      final urls = s.docs
          .map((d) => (d.data()['imageUrl'] ?? '').toString())
          .where((u) => u.isNotEmpty).toList();
      if (mounted) setState(() => _photos = urls);
    } catch (e) {
      debugPrint('zz58 portfolio: $e');
    }
    // posledné hodnotenie s textom (bez zloženého indexu, triedime v appke)
    try {
      final s = await db.collection('reviews')
          .where('craftsmanId', isEqualTo: id).limit(30).get();
      final list = s.docs.map((d) => d.data())
          .where((m) => (m['comment'] ?? '').toString().trim().isNotEmpty).toList();
      list.sort((a, b) {
        final ta = a['createdAt'], tb = b['createdAt'];
        final da = ta is Timestamp ? ta.millisecondsSinceEpoch : 0;
        final dbb = tb is Timestamp ? tb.millisecondsSinceEpoch : 0;
        return dbb.compareTo(da);
      });
      if (mounted && list.isNotEmpty) setState(() => _review = list.first);
    } catch (e) {
      debugPrint('zz58 review: $e');
    }
    // najbližší voľný termín
    try {
      final d = await db.collection('craftsmen').doc(id)
          .collection('availability').doc('slots').get();
      final data = d.data() ?? {};
      final n = DateTime.now();
      final today = DateFormat('yyyy-MM-dd').format(n);
      final keys = data.entries
          .where((e) => RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(e.key) &&
              e.key.compareTo(today) >= 0 &&
              e.value is List && (e.value as List).isNotEmpty)
          .map((e) => e.key).toList()..sort();
      if (mounted && keys.isNotEmpty) {
        setState(() => _nextFree = DateTime.parse(keys.first));
      }
    } catch (e) {
      debugPrint('zz58 availability: $e');
    }
  }

  double? get _km {
    final a = widget.requestLocation, b = widget.craftsman.geoPoint;
    if (a == null || b == null) return null;
    const r = 6371.0;
    double rad(double x) => x * math.pi / 180;
    final dLat = rad(b.latitude - a.latitude), dLon = rad(b.longitude - a.longitude);
    final h = math.pow(math.sin(dLat / 2), 2) +
        math.cos(rad(a.latitude)) * math.cos(rad(b.latitude)) * math.pow(math.sin(dLon / 2), 2);
    return 2 * r * math.asin(math.sqrt(h.toDouble()));
  }

  Widget _chip(IconData icon, String text, {Color color = const Color(0xFF475569)}) =>
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
            color: color.withOpacity(0.08), borderRadius: BorderRadius.circular(10)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 12, color: color),
          const SizedBox(width: 4),
          Flexible(child: Text(text, style: TextStyle(
              fontSize: 11.5, color: color, fontWeight: FontWeight.w600))),
        ]));

  void _openPhoto(String url) {
    showDialog(context: context, builder: (ctx) => Dialog(
        backgroundColor: Colors.black,
        insetPadding: const EdgeInsets.all(12),
        child: Stack(children: [
          InteractiveViewer(child: Image.network(url, fit: BoxFit.contain)),
          Positioned(top: 4, right: 4, child: IconButton(
              icon: const Icon(Icons.close, color: Colors.white),
              onPressed: () => Navigator.pop(ctx))),
        ])));
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.craftsman;
    final km = _km;
    final chips = <Widget>[];
    for (final b in widget.badges) { // zz60
      chips.add(_chip(Icons.emoji_events_outlined, b.tr(), color: const Color(0xFFB45309)));
    }
    chips.add(c.reviewCount > 0
        ? _chip(Icons.star_rounded, 'zz58_reviews_n'.tr(namedArgs: {'n': '${c.reviewCount}'}),
            color: const Color(0xFFB45309))
        : _chip(Icons.star_border_rounded, 'zz58_no_reviews'.tr()));
    if (_done > 0) { // zz59
      chips.add(_chip(Icons.task_alt_rounded, 'zz59_done'.tr(namedArgs: {'n': '$_done'}),
          color: const Color(0xFF15803D)));
    }
    if (km != null) {
      final t = km < 10 ? km.toStringAsFixed(1) : km.round().toString();
      chips.add(_chip(Icons.near_me_outlined, 'zz58_km'.tr(namedArgs: {'km': t}), color: _kPrimary));
    }
    if (_nextFree != null) {
      chips.add(_chip(Icons.event_available_outlined,
          'zz58_free'.tr(namedArgs: {'date': DateFormat('d. M.').format(_nextFree!)}),
          color: const Color(0xFF15803D)));
    }
    final pt = {'company': 'zz58_company', 'sole_trader': 'zz58_sole', 'private': 'zz58_private'}[c.providerType];
    if (pt != null) chips.add(_chip(Icons.business_center_outlined, pt.tr()));
    if (c.vatPayer) chips.add(_chip(Icons.receipt_long_outlined, 'zz58_vat'.tr()));
    if (c.createdAt != null) {
      chips.add(_chip(Icons.history_toggle_off,
          'zz58_since'.tr(namedArgs: {'date': DateFormat('MM/yyyy').format(c.createdAt!)})));
    }

    final rv = _review;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Wrap(spacing: 6, runSpacing: 6, children: chips),
      if (rv != null) ...[
        const SizedBox(height: 10),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
              color: const Color(0xFFFFFBEB), borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFFFDE68A))),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Icon(Icons.format_quote_rounded, size: 18, color: Color(0xFFB45309)),
            const SizedBox(width: 6),
            Expanded(child: Text(
                '${(rv['comment'] ?? '').toString().trim()}',
                maxLines: 3, overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 12.5, height: 1.35, color: Colors.grey.shade800,
                    fontStyle: FontStyle.italic))),
            if (rv['rating'] is num) ...[
              const SizedBox(width: 6),
              Row(mainAxisSize: MainAxisSize.min, children: [
                const Icon(Icons.star_rounded, size: 13, color: Colors.amber),
                Text((rv['rating'] as num).toStringAsFixed(0),
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
              ]),
            ],
          ])),
      ],
      if (_photos.isNotEmpty) ...[
        const SizedBox(height: 10),
        SizedBox(height: 64, child: ListView.separated(
          scrollDirection: Axis.horizontal,
          itemCount: _photos.length,
          separatorBuilder: (_, __) => const SizedBox(width: 8),
          itemBuilder: (_, i) => GestureDetector(
            onTap: () => _openPhoto(_photos[i]),
            child: ClipRRect(borderRadius: BorderRadius.circular(10),
                child: Image.network(_photos[i], width: 64, height: 64, fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => Container(
                        width: 64, height: 64, color: Colors.grey.shade200,
                        child: Icon(Icons.image_not_supported_outlined,
                            size: 18, color: Colors.grey.shade400))))))),
      ],
      Align(
        alignment: Alignment.centerLeft,
        child: TextButton.icon(
          style: TextButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 4)),
          onPressed: () => Navigator.push(context, MaterialPageRoute(
              builder: (_) => CraftsmanDetailScreen(craftsman: c))),
          icon: const Icon(Icons.person_search_outlined, size: 16),
          label: Text('zz58_profile'.tr(),
              style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)))),
      const SizedBox(height: 4),
    ]);
  }
}

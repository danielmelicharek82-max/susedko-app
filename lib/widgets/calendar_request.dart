// zz11: remeselnik bez kalendara - zakaznik ho moze poziadat o terminy, remeselnik vidi vyzvu
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:easy_localization/easy_localization.dart';
import '../screens/craftsman/craftsman_calendar_screen.dart';

bool zz11HasFutureSlots(Map<String, dynamic>? data) {
  if (data == null) return false;
  final now = DateTime.now();
  final today = '${now.year}-${now.month.toString().padLeft(2, '0')}'
      '-${now.day.toString().padLeft(2, '0')}';
  final re = RegExp(r'^\d{4}-\d{2}-\d{2}$');
  for (final e in data.entries) {
    if (!re.hasMatch(e.key) || e.key.compareTo(today) < 0) continue;
    if (e.value is List && (e.value as List).isNotEmpty) return true;
  }
  return false;
}

Future<bool> zz11CraftsmanNeedsCalendar(String uid) async {
  try {
    final d = await FirebaseFirestore.instance
        .collection('craftsmen').doc(uid)
        .collection('availability').doc('slots').get();
    return !(d.exists && zz11HasFutureSlots(d.data()));
  } catch (_) {
    return false; // pri chybe radsej nic nezobrazuj
  }
}

// ───────────── ZAKAZNIK: tlacidlo "Poziadat remeselnika o terminy" ─────────────
class RequestCalendarBox extends StatefulWidget {
  final String craftsmanId;
  const RequestCalendarBox({super.key, required this.craftsmanId});
  @override
  State<RequestCalendarBox> createState() => _RequestCalendarBoxState();
}

class _RequestCalendarBoxState extends State<RequestCalendarBox> {
  bool _busy = false;
  String? _done; // 'sent' | 'already'

  Future<void> _send() async {
    setState(() => _busy = true);
    try {
      final r = await FirebaseFunctions.instanceFor(region: 'europe-west1')
          .httpsCallable('requestCraftsmanCalendar')
          .call({'craftsmanId': widget.craftsmanId});
      final d = Map<String, dynamic>.from(r.data as Map);
      if (!mounted) return;
      setState(() {
        _busy = false;
        _done = d['already'] == true ? 'already' : 'sent';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('${'error'.tr()}: $e'), backgroundColor: Colors.red));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
          color: Colors.orange.shade50,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: Colors.orange.shade200)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(Icons.event_busy_outlined, color: Colors.orange.shade700, size: 18),
          const SizedBox(width: 8),
          Expanded(
              child: Text('zz11_req_title'.tr(),
                  style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: Colors.orange.shade800,
                      fontSize: 14))),
        ]),
        const SizedBox(height: 6),
        Text(_done == null
            ? 'zz11_req_desc'.tr()
            : (_done == 'sent' ? 'zz11_req_sent'.tr() : 'zz11_req_already'.tr()),
            style: const TextStyle(fontSize: 13, height: 1.4)),
        if (_done == null) ...[
          const SizedBox(height: 10),
          SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                  onPressed: _busy ? null : _send,
                  child: _busy
                      ? const SizedBox(
                          width: 18, height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2))
                      : Text('zz11_req_btn'.tr()))),
        ],
      ]),
    );
  }
}

// ───────────── REMESELNIK: banner "Zakaznik vas chce objednat" ─────────────
class CalendarRequestBanner extends StatelessWidget {
  const CalendarRequestBanner({super.key});

  @override
  Widget build(BuildContext context) {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return const SizedBox.shrink();
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: FirebaseFirestore.instance
          .collection('calendar_requests')
          .where('craftsmanId', isEqualTo: uid)
          .snapshots(),
      builder: (context, snap) {
        final n = (snap.data?.docs ?? [])
            .where((d) => d.data()['status'] == 'open').length;
        if (n == 0) return const SizedBox.shrink();
        return FutureBuilder<bool>(
          future: zz11CraftsmanNeedsCalendar(uid),
          builder: (context, f) {
            if (f.data != true) return const SizedBox.shrink();
            return Container(
              width: double.infinity,
              margin: const EdgeInsets.fromLTRB(12, 10, 12, 0),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                  color: Colors.orange.shade50,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: Colors.orange.shade300)),
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(children: [
                      Icon(Icons.event_busy_outlined,
                          color: Colors.orange.shade700, size: 18),
                      const SizedBox(width: 8),
                      Expanded(
                          child: Text('zz11_banner_title'.tr(),
                              style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  color: Colors.orange.shade800,
                                  fontSize: 14))),
                    ]),
                    const SizedBox(height: 4),
                    Text(
                        'zz11_banner_desc'.tr(namedArgs: {'n': '$n'}),
                        style: const TextStyle(fontSize: 12.5, height: 1.4)),
                    const SizedBox(height: 8),
                    ElevatedButton(
                        onPressed: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                                builder: (_) => const CraftsmanCalendarScreen())),
                        child: Text('zz11_banner_btn'.tr())),
                  ]),
            );
          },
        );
      },
    );
  }
}

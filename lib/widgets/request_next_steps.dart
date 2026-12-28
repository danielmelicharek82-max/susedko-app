// lib/widgets/request_next_steps.dart  (zz3)
// Dalsie kroky po prijati priameho dopytu: chat, ziadost o objednavku, prehlad volnych terminov.
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:easy_localization/easy_localization.dart';
import '../models/service_request.dart';
import '../services/chat_service.dart';
import '../screens/chat_screen.dart';
import 'package:cloud_functions/cloud_functions.dart'; // zz48

const _kPrimary = Color(0xFF2563EB);

Future<void> _openRequestChat(BuildContext context, ServiceRequest r) async {
  final cid = r.craftsmanId;
  if (cid == null || cid.isEmpty) return;
  final me = FirebaseAuth.instance.currentUser?.uid;
  final iAmCustomer = me == r.customerId;
  await showServiceRequestChat(context,
      requestId: r.id,
      customerId: r.customerId,
      craftsmanId: cid,
      otherUserName: iAmCustomer ? (r.craftsmanName ?? 'craftsman'.tr()) : r.customerName);
}

// zz48: informacia o kontaktoch (chat je vypnuty)
Widget zz48ContactsNote({EdgeInsets padding = const EdgeInsets.symmetric(vertical: 6)}) => Padding(
      padding: padding,
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(Icons.lock_outline_rounded, size: 14, color: Colors.grey.shade600),
        const SizedBox(width: 6),
        Expanded(
            child: Text('cht_contacts_after_order'.tr(),
                style: TextStyle(fontSize: 12, color: Colors.grey.shade600, height: 1.4))),
      ]),
    );

/// Poznamka pod odpovedou remeselnika, v ktorej server skryl kontakt.
Widget requestReplyMaskedNote(Map<String, dynamic> raw) {
  if (raw['craftsmanReplyMasked'] != true) return const SizedBox.shrink();
  return Padding(
    padding: const EdgeInsets.only(top: 4),
    child: Text('cht_masked_note'.tr(),
        style: TextStyle(fontSize: 11, fontStyle: FontStyle.italic, color: Colors.grey.shade600)),
  );
}

Widget _outlineBtn(String label, IconData icon, VoidCallback? onTap) => GestureDetector(
      onTap: onTap,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(
            color: _kPrimary.withOpacity(onTap == null ? 0.03 : 0.07),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: _kPrimary.withOpacity(0.25))),
        child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          Icon(icon, size: 16, color: _kPrimary),
          const SizedBox(width: 8),
          Flexible(
              child: Text(label,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: _kPrimary, fontWeight: FontWeight.bold, fontSize: 13))),
        ]),
      ),
    );

/// Zakaznik: tlacidlo "Napisat remeselnikovi" na prijatom dopyte.
class RequestChatButton extends StatelessWidget {
  final ServiceRequest request;
  const RequestChatButton({super.key, required this.request});
  @override
  Widget build(BuildContext context) => zz48ContactsNote(); // zz48: chat vypnuty
}

/// Remeselnik: karta po prijati dopytu - text, volne terminy z kalendara, chat a ziadost o objednavku.
class CraftsmanAcceptedBox extends StatefulWidget {
  final ServiceRequest request;
  const CraftsmanAcceptedBox({super.key, required this.request});
  @override
  State<CraftsmanAcceptedBox> createState() => _CraftsmanAcceptedBoxState();
}

class _CraftsmanAcceptedBoxState extends State<CraftsmanAcceptedBox> {
  late final Future<List<MapEntry<String, List<String>>>> _slots = _loadSlots();
  bool _sending = false;
  bool _sent = false;

  Future<List<MapEntry<String, List<String>>>> _loadSlots() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return [];
    final doc = await FirebaseFirestore.instance
        .collection('craftsmen').doc(uid).collection('availability').doc('slots').get();
    final data = doc.data() ?? {};
    final n = DateTime.now();
    final today = '${n.year}-${n.month.toString().padLeft(2, '0')}-${n.day.toString().padLeft(2, '0')}';
    final out = <MapEntry<String, List<String>>>[];
    data.forEach((k, v) {
      if (k.compareTo(today) < 0 || v is! List || v.isEmpty) return;
      out.add(MapEntry(k, v.map((e) => e.toString()).toList()..sort()));
    });
    out.sort((a, b) => a.key.compareTo(b.key));
    return out;
  }

  String _day(String key) {
    final p = key.split('-');
    if (p.length != 3) return key;
    return '${int.tryParse(p[2]) ?? p[2]}. ${int.tryParse(p[1]) ?? p[1]}.';
  }

  Future<void> _requestOrder() async {
    final r = widget.request;
    final me = FirebaseAuth.instance.currentUser?.uid;
    if (me == null || _sending || _sent) return;
    setState(() => _sending = true);
    try {
      // zz48: namiesto spravy v chate volame server (push zakaznikovi)
      await FirebaseFunctions.instanceFor(region: 'europe-west1')
          .httpsCallable('requestOrderFromCustomer')
          .call({'requestId': r.id});
      if (mounted) {
        setState(() => _sent = true);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('cht_request_sent'.tr())));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('${'error'.tr()}: $e')));
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Widget _calendar() => FutureBuilder<List<MapEntry<String, List<String>>>>(
        future: _slots,
        builder: (context, snap) {
          if (snap.connectionState == ConnectionState.waiting) return const SizedBox.shrink();
          final list = snap.data ?? const [];
          return Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
                color: Colors.grey.shade50,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.grey.shade200)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Icon(Icons.event_available_outlined, size: 15, color: Colors.grey.shade600),
                const SizedBox(width: 6),
                Expanded(
                    child: Text('req_cal_title'.tr(),
                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.grey.shade700))),
              ]),
              const SizedBox(height: 6),
              if (list.isEmpty)
                Text('req_cal_empty'.tr(),
                    style: TextStyle(fontSize: 12, color: Colors.orange.shade800, height: 1.4))
              else
                ...list.take(5).map((e) => Padding(
                      padding: const EdgeInsets.only(bottom: 2),
                      child: Text(
                          '${_day(e.key)}  ${e.value.take(4).join(', ')}${e.value.length > 4 ? ' ... (${e.value.length})' : ''}',
                          style: TextStyle(fontSize: 12, color: Colors.grey.shade700)),
                    )),
            ]),
          );
        },
      );

  @override
  Widget build(BuildContext context) {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
            color: Colors.green.withOpacity(0.05),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Colors.green.withOpacity(0.2))),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Icon(Icons.check_circle_outline, size: 16, color: Colors.green),
          const SizedBox(width: 8),
          Expanded(
              child: Text('req_acc_info'.tr(),
                  style: TextStyle(fontSize: 12, color: Colors.grey.shade700, height: 1.4))),
        ]),
      ),
      const SizedBox(height: 10),
      _calendar(),
      const SizedBox(height: 10),
      zz48ContactsNote(), // zz48: chat vypnuty
      const SizedBox(height: 6),
      _outlineBtn('cht_request_btn'.tr(), Icons.assignment_turned_in_outlined,
          (_sending || _sent) ? null : _requestOrder),
    ]);
  }
}

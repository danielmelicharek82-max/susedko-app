// lib/screens/craftsman/commission_invoices_screen.dart
//
// Faktúry za províziu Susedka (nový model): remeselník vidí, čo má uhradiť,
// a môže zaplatiť kartou (Stripe Checkout). Zapisuje ich iba server.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';

const _kPrimary = Color(0xFF2563EB);
const _kBg = Color(0xFFF0F4FF);

class CommissionInvoicesScreen extends StatelessWidget {
  const CommissionInvoicesScreen({super.key});

  static double _d(dynamic v) => (v as num?)?.toDouble() ?? 0;
  static String _cur(dynamic c) => c == 'CZK' ? 'Kč' : '€';
  static String _money(Map<String, dynamic> m, double v) =>
      '${v.toStringAsFixed(2)} ${_cur(m['currency'])}';

  Future<void> _payCard(BuildContext context, String invoiceId) async {
    try {
      final r = await FirebaseFunctions.instanceFor(region: 'europe-west1')
          .httpsCallable('createCommissionInvoiceCheckout')
          .call(<String, dynamic>{
        'invoiceId': invoiceId,
        'successUrl': 'https://susedko.com/?provizia=zaplatena',
        'cancelUrl': 'https://susedko.com/?provizia=zrusena',
      });
      final url = (r.data as Map)['url'] as String?;
      if (url == null) throw Exception('no url');
      await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text('${'cm_inv_pay_error'.tr()}: $e'),
            backgroundColor: Colors.red));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final uid = FirebaseAuth.instance.currentUser?.uid ?? '';
    return Scaffold(
      backgroundColor: _kBg,
      appBar: AppBar(
        title: Text('cm_inv_title'.tr()),
        backgroundColor: _kPrimary,
        foregroundColor: Colors.white,
      ),
      body: Column(children: [
        // Pozastavenie prijímania zákaziek
        StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
          stream: FirebaseFirestore.instance
              .collection('craftsmen').doc(uid).snapshots(),
          builder: (ctx, snap) {
            if (snap.data?.data()?['commissionBlocked'] != true) {
              return const SizedBox.shrink();
            }
            return Container(
              width: double.infinity,
              margin: const EdgeInsets.fromLTRB(14, 14, 14, 0),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Colors.red.withOpacity(0.07),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: Colors.red.withOpacity(0.3))),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('cm_inv_blocked_title'.tr(), style: const TextStyle(
                    fontWeight: FontWeight.bold, color: Colors.red)),
                const SizedBox(height: 4),
                Text('cm_inv_blocked_desc'.tr(),
                    style: TextStyle(fontSize: 12, color: Colors.grey.shade700)),
              ]));
          }),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: Text('cm_inv_info'.tr(),
              style: TextStyle(fontSize: 12, color: Colors.grey.shade600, height: 1.4))),
        Expanded(child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream: FirebaseFirestore.instance
              .collection('commission_invoices')
              .where('craftsmanId', isEqualTo: uid)
              .snapshots(),
          builder: (ctx, snap) {
            if (snap.connectionState == ConnectionState.waiting) {
              return const Center(child: CircularProgressIndicator(color: _kPrimary));
            }
            final docs = (snap.data?.docs ?? []).toList()
              ..sort((a, b) {
                final x = (a.data()['issuedAt'] as Timestamp?)?.millisecondsSinceEpoch ?? 0;
                final y = (b.data()['issuedAt'] as Timestamp?)?.millisecondsSinceEpoch ?? 0;
                return y.compareTo(x);
              });
            if (docs.isEmpty) {
              return Center(child: Padding(
                padding: const EdgeInsets.all(32),
                child: Text('cm_inv_empty'.tr(), textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.grey.shade500))));
            }
            return ListView.builder(
              padding: const EdgeInsets.fromLTRB(14, 8, 14, 40),
              itemCount: docs.length,
              itemBuilder: (_, i) => _card(context, docs[i].id, docs[i].data()));
          })),
      ]));
  }

  Widget _card(BuildContext context, String id, Map<String, dynamic> m) {
    final status = (m['status'] as String?) ?? 'unpaid';
    final color = status == 'paid'
        ? Colors.green : status == 'overdue' ? Colors.red : Colors.orange;
    final label = status == 'paid'
        ? 'cm_inv_status_paid'.tr()
        : status == 'overdue' ? 'cm_inv_status_overdue'.tr() : 'cm_inv_status_unpaid'.tr();
    final due = (m['dueAt'] as Timestamp?)?.toDate();
    final lines = (m['lines'] as List?)?.length ?? 0;
    final vat = _d(m['vat']);
    final vatMode = m['vatMode'];
    final payTo = m['payTo'] is Map ? Map<String, dynamic>.from(m['payTo']) : null;

    Widget row(String k, String v, {bool bold = false}) => Padding(
      padding: const EdgeInsets.only(bottom: 3),
      child: Row(children: [
        Expanded(child: Text(k, style: TextStyle(fontSize: 12, color: Colors.grey.shade600))),
        Text(v, style: TextStyle(fontSize: 13,
            fontWeight: bold ? FontWeight.bold : FontWeight.w500)),
      ]));

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withOpacity(0.25))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: Text('${m['number'] ?? id}',
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14))),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: color.withOpacity(0.12), borderRadius: BorderRadius.circular(20)),
            child: Text(label, style: TextStyle(
                color: color, fontSize: 11, fontWeight: FontWeight.bold))),
        ]),
        const SizedBox(height: 4),
        Text('cm_inv_jobs'.tr(namedArgs: {'n': '$lines'}) +
            (due != null ? '  ·  ' + 'cm_inv_due'.tr(namedArgs: {
              'date': DateFormat('d.M.yyyy').format(due)}) : ''),
            style: TextStyle(fontSize: 12, color: Colors.grey.shade500)),
        const SizedBox(height: 10),
        row('cm_inv_net'.tr(), _money(m, _d(m['net']))),
        if (vatMode == 'reverse_charge')
          row('cm_inv_vat_rc'.tr(), _money(m, 0))
        else if (vat > 0)
          row('cm_inv_vat'.tr(namedArgs: {'pct': '${_d(m['vatPercent']).toStringAsFixed(0)}'}),
              _money(m, vat)),
        const Divider(height: 14),
        row('cm_inv_gross'.tr(), _money(m, _d(m['gross'])), bold: true),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            style: TextButton.styleFrom(padding: EdgeInsets.zero, visualDensity: VisualDensity.compact),
            onPressed: () => launchUrl(
                Uri.parse('https://susedko.com/faktura.html?id=$id'),
                mode: LaunchMode.externalApplication),
            icon: const Icon(Icons.picture_as_pdf_outlined, size: 18),
            label: Text('cm_inv_pdf'.tr()))),
        if (status != 'paid') ...[
          const SizedBox(height: 10),
          SizedBox(width: double.infinity, child: ElevatedButton.icon(
            onPressed: () => _payCard(context, id),
            icon: const Icon(Icons.credit_card, size: 18),
            label: Text('cm_inv_pay_card'.tr()),
            style: ElevatedButton.styleFrom(
              backgroundColor: _kPrimary, foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 12),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))))),
          if (payTo != null && (payTo['iban'] ?? '').toString().isNotEmpty) ...[
            const SizedBox(height: 10),
            Text('cm_inv_transfer'.tr(), style: TextStyle(
                fontSize: 11, color: Colors.grey.shade500, fontWeight: FontWeight.w600)),
            const SizedBox(height: 2),
            Row(children: [
              Expanded(child: SelectableText('${payTo['iban']}',
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600))),
              IconButton(
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.copy_rounded, size: 18),
                onPressed: () {
                  Clipboard.setData(ClipboardData(text: '${payTo['iban']}'));
                  ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('cm_copied'.tr())));
                }),
            ]),
            Text('${'cm_inv_vs'.tr()}: ${payTo['vs'] ?? ''}',
                style: TextStyle(fontSize: 12, color: Colors.grey.shade600)),
          ],
        ],
      ]));
  }
}

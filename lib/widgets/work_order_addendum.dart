// zz9: dodatok k zakazke s pevnou cenou - rozsirenie rozsahu schvaluje zakaznik v appke
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:image_picker/image_picker.dart';
import 'package:easy_localization/easy_localization.dart';
import '../models/work_order.dart';

const _kP = Color(0xFF2563EB);

final _fn = FirebaseFunctions.instanceFor(region: 'europe-west1');

String _money(double v, String sym) => '${v.toStringAsFixed(2)} $sym';

String _err(Object e) {
  final s = e.toString();
  if (s.contains('ADDENDUM_TOO_LARGE')) return 'adm_err_too_large'.tr();
  if (s.contains('ADDENDUM_PENDING')) return 'adm_err_pending'.tr();
  if (s.contains('ADDENDUM_BAD_STATUS')) return 'adm_err_status'.tr();
  return '${'error'.tr()}: $e';
}

class _Addendum {
  final String id;
  final String status;
  final String description;
  final double labor;
  final double material;
  final double net;
  final List<String> photos;
  final DateTime? createdAt;
  _Addendum(this.id, Map<String, dynamic> m)
      : status = (m['status'] ?? '').toString(),
        description = (m['description'] ?? '').toString(),
        labor = (m['laborNet'] as num?)?.toDouble() ?? 0,
        material = (m['materialNet'] as num?)?.toDouble() ?? 0,
        net = (m['net'] as num?)?.toDouble() ?? 0,
        photos = List<String>.from(m['photoUrls'] ?? const []),
        createdAt = m['createdAt'] is Timestamp
            ? (m['createdAt'] as Timestamp).toDate() : null;
}

Stream<List<_Addendum>> _watch(String orderId, String field) {
  final uid = FirebaseAuth.instance.currentUser?.uid;
  if (uid == null) return const Stream.empty();
  return FirebaseFirestore.instance
      .collection('work_order_addenda')
      .where('orderId', isEqualTo: orderId)
      .where(field, isEqualTo: uid)
      .snapshots()
      .map((q) {
    final l = q.docs.map((d) => _Addendum(d.id, d.data())).toList();
    l.sort((a, b) => (b.createdAt ?? DateTime(2100))
        .compareTo(a.createdAt ?? DateTime(2100)));
    return l;
  });
}

Widget _box(Color c, List<Widget> children) => Container(
    width: double.infinity,
    margin: const EdgeInsets.only(top: 10),
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
        color: c.withOpacity(0.07),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: c.withOpacity(0.3))),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: children));

void _snack(BuildContext c, String m, {bool ok = true}) =>
    ScaffoldMessenger.of(c).showSnackBar(
        SnackBar(content: Text(m), backgroundColor: ok ? Colors.green : Colors.red));

bool _supports(WorkOrder o) => o.isFixed && o.isCommission;
bool _active(WorkOrder o) =>
    o.status == WorkOrderStatus.confirmed || o.status == WorkOrderStatus.inProgress;

// ───────────────────────── REMESELNIK ─────────────────────────
class AddendumCraftsmanSection extends StatelessWidget {
  final WorkOrder order;
  const AddendumCraftsmanSection({super.key, required this.order});

  Future<void> _propose(BuildContext context) async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;
    final desc = TextEditingController();
    final labor = TextEditingController();
    final material = TextEditingController();
    final photos = <XFile>[];
    String? err;
    bool busy = false;
    final ok = await showDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (ctx) => StatefulBuilder(builder: (ctx, setS) {
              double p(TextEditingController c) =>
                  double.tryParse(c.text.trim().replaceAll(',', '.')) ?? 0;
              Future<void> send() async {
                if (desc.text.trim().length < 5) {
                  setS(() => err = 'adm_err_desc'.tr());
                  return;
                }
                if (p(labor) + p(material) <= 0) {
                  setS(() => err = 'adm_err_amount'.tr());
                  return;
                }
                setS(() { busy = true; err = null; });
                try {
                  final urls = <String>[];
                  for (final x in photos) {
                    final ref = FirebaseStorage.instance.ref(
                        'material_proofs/$uid/addendum_${order.id}_${DateTime.now().millisecondsSinceEpoch}_${urls.length}.jpg');
                    await ref.putFile(File(x.path),
                        SettableMetadata(contentType: 'image/jpeg'));
                    urls.add(await ref.getDownloadURL());
                  }
                  await _fn.httpsCallable('proposeWorkOrderAddendum').call({
                    'orderId': order.id,
                    'description': desc.text.trim(),
                    'laborNet': p(labor),
                    'materialNet': p(material),
                    'photoUrls': urls,
                  });
                  if (ctx.mounted) Navigator.pop(ctx, true);
                } catch (e) {
                  setS(() { busy = false; err = _err(e); });
                }
              }

              return AlertDialog(
                title: Text('adm_title'.tr()),
                content: SingleChildScrollView(
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Text('adm_hint'.tr(),
                      style: const TextStyle(fontSize: 12.5, height: 1.4)),
                  const SizedBox(height: 10),
                  TextField(
                      controller: desc, maxLines: 3, maxLength: 600,
                      decoration: InputDecoration(labelText: 'adm_desc_label'.tr())),
                  TextField(
                      controller: labor,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      decoration: InputDecoration(
                          labelText: '${'adm_labor_label'.tr()} (${order.currencySymbol})')),
                  TextField(
                      controller: material,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      decoration: InputDecoration(
                          labelText: '${'adm_material_label'.tr()} (${order.currencySymbol})')),
                  const SizedBox(height: 8),
                  Wrap(spacing: 8, children: [
                    for (final x in photos)
                      Chip(
                          label: Text(x.name.length > 14
                              ? '${x.name.substring(0, 14)}...' : x.name),
                          onDeleted: busy ? null : () => setS(() => photos.remove(x))),
                    if (photos.length < 3)
                      ActionChip(
                          avatar: const Icon(Icons.add_a_photo_outlined, size: 16),
                          label: Text('adm_photo_add'.tr()),
                          onPressed: busy ? null : () async {
                            final f = await ImagePicker().pickImage(
                                source: ImageSource.gallery, imageQuality: 75);
                            if (f != null) setS(() => photos.add(f));
                          }),
                  ]),
                  if (err != null) ...[
                    const SizedBox(height: 8),
                    Text(err!, style: const TextStyle(color: Colors.red, fontSize: 12.5)),
                  ],
                ])),
                actions: [
                  TextButton(
                      onPressed: busy ? null : () => Navigator.pop(ctx, false),
                      child: Text('cancel'.tr())),
                  TextButton(
                      onPressed: busy ? null : send,
                      child: Text(busy ? '...' : 'adm_send'.tr())),
                ],
              );
            }));
    if (ok == true && context.mounted) _snack(context, 'adm_sent_snack'.tr());
  }

  @override
  Widget build(BuildContext context) {
    if (!_supports(order)) return const SizedBox.shrink();
    return StreamBuilder<List<_Addendum>>(
        stream: _watch(order.id, 'craftsmanId'),
        builder: (context, snap) {
          final list = snap.data ?? const <_Addendum>[];
          final pending = list.where((a) => a.status == 'pending').toList();
          final accepted = list.where((a) => a.status == 'accepted').toList();
          final last = list.isNotEmpty ? list.first : null;
          final sym = order.currencySymbol;
          final children = <Widget>[];
          for (final a in accepted) {
            children.add(_box(Colors.green, [
              Text('${'adm_accepted_line'.tr()}: +${_money(a.net, sym)}',
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
              Text(a.description, style: const TextStyle(fontSize: 12.5)),
            ]));
          }
          if (pending.isNotEmpty) {
            final a = pending.first;
            children.add(_box(Colors.orange, [
              Text('adm_pending_craftsman'.tr(),
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
              const SizedBox(height: 4),
              Text('${a.description}\n+${_money(a.net, sym)}',
                  style: const TextStyle(fontSize: 12.5)),
              TextButton(
                  onPressed: () async {
                    try {
                      await _fn.httpsCallable('withdrawWorkOrderAddendum')
                          .call({'addendumId': a.id});
                    } catch (e) {
                      if (context.mounted) _snack(context, _err(e), ok: false);
                    }
                  },
                  child: Text('adm_withdraw'.tr())),
            ]));
          } else if (last != null && last.status == 'declined') {
            children.add(_box(Colors.red, [
              Text('adm_declined_craftsman'.tr(),
                  style: const TextStyle(fontSize: 12.5, height: 1.4)),
            ]));
          }
          if (pending.isEmpty && _active(order)) {
            children.add(Padding(
                padding: const EdgeInsets.only(top: 10),
                child: OutlinedButton.icon(
                    onPressed: () => _propose(context),
                    icon: const Icon(Icons.add_circle_outline, size: 16),
                    label: Text('adm_btn'.tr()))));
          }
          if (children.isEmpty) return const SizedBox.shrink();
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children);
        });
  }
}

// ───────────────────────── ZAKAZNIK ─────────────────────────
class AddendumCustomerSection extends StatelessWidget {
  final WorkOrder order;
  const AddendumCustomerSection({super.key, required this.order});

  Future<void> _respond(BuildContext context, _Addendum a, bool accept) async {
    try {
      await _fn.httpsCallable('respondWorkOrderAddendum')
          .call({'addendumId': a.id, 'accept': accept});
      if (context.mounted) {
        _snack(context, accept ? 'adm_accepted_snack'.tr() : 'adm_declined_snack'.tr());
      }
    } catch (e) {
      if (context.mounted) _snack(context, _err(e), ok: false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_supports(order)) return const SizedBox.shrink();
    return StreamBuilder<List<_Addendum>>(
        stream: _watch(order.id, 'customerId'),
        builder: (context, snap) {
          final list = snap.data ?? const <_Addendum>[];
          final sym = order.currencySymbol;
          final vat = order.workVatPercent;
          final children = <Widget>[];
          for (final a in list.where((a) => a.status == 'accepted')) {
            children.add(_box(Colors.green, [
              Text('${'adm_accepted_line'.tr()}: +${_money(a.net, sym)}',
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
              Text(a.description, style: const TextStyle(fontSize: 12.5)),
            ]));
          }
          for (final a in list.where((a) => a.status == 'pending')) {
            final newNet = (order.totalAmount ?? 0) + a.net;
            final newTotal = vat > 0 ? newNet * (1 + vat / 100) : newNet;
            children.add(_box(_kP, [
              Text('adm_customer_title'.tr(),
                  style: const TextStyle(
                      fontWeight: FontWeight.bold, fontSize: 14, color: _kP)),
              const SizedBox(height: 6),
              Text(a.description, style: const TextStyle(fontSize: 13, height: 1.4)),
              if (a.photos.isNotEmpty) ...[
                const SizedBox(height: 8),
                SizedBox(
                    height: 70,
                    child: ListView(scrollDirection: Axis.horizontal, children: [
                      for (final u in a.photos)
                        Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: ClipRRect(
                                borderRadius: BorderRadius.circular(8),
                                child: Image.network(u, width: 70, height: 70,
                                    fit: BoxFit.cover))),
                    ])),
              ],
              const SizedBox(height: 8),
              if (a.labor > 0)
                Text('${'adm_labor'.tr()}: ${_money(a.labor, sym)}',
                    style: const TextStyle(fontSize: 12.5)),
              if (a.material > 0)
                Text('${'adm_material'.tr()}: ${_money(a.material, sym)}',
                    style: const TextStyle(fontSize: 12.5)),
              Text('${'adm_add_total'.tr()}: +${_money(a.net, sym)}${vat > 0 ? ' ${'adm_excl_vat'.tr()}' : ''}',
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
              Text('${'adm_new_total'.tr()}: ${_money(newTotal, sym)}${vat > 0 ? ' ${'price_incl_vat'.tr()}' : ''}',
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
              const SizedBox(height: 4),
              Text('adm_customer_hint'.tr(),
                  style: TextStyle(fontSize: 12, color: Colors.grey.shade600)),
              const SizedBox(height: 8),
              Row(children: [
                Expanded(
                    child: ElevatedButton(
                        onPressed: () => _respond(context, a, true),
                        child: Text('adm_accept'.tr()))),
                const SizedBox(width: 8),
                Expanded(
                    child: OutlinedButton(
                        onPressed: () => _respond(context, a, false),
                        child: Text('adm_decline'.tr()))),
              ]),
            ]));
          }
          if (children.isEmpty) return const SizedBox.shrink();
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children);
        });
  }
}

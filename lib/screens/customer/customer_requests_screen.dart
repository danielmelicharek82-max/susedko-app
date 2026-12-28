// lib/screens/customer/customer_requests_screen.dart
// v145 — Jeden prehľad dopytov zákazníka: Aktívne | História.
// Hromadné aj priame dopyty spolu, s prepojením na objednávku, ktorá z dopytu vznikla.

import 'package:flutter/material.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:intl/intl.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../../models/service_request.dart';
import '../../models/craftsman.dart';
import '../../models/work_order.dart';
import '../../services/service_request_service.dart';
import '../../services/work_order_service.dart';
import 'create_work_order_screen.dart';
import 'customer_craftsmen.dart' show RequestOverviewCard;
import 'broadcast_request_screen.dart';
import 'customer_home.dart';
import 'customer_work_orders_screen.dart';
import '../../widgets/open_chat_button.dart'; // zz6:

const _kPrimary = Color(0xFF2563EB);
const _kDeep    = Color(0xFF1E40AF);
const _kAccent  = Color(0xFF60A5FA);
const _kBg      = Color(0xFFF0F4FF);

class CustomerRequestsScreen extends StatefulWidget {
  const CustomerRequestsScreen({super.key});
  @override
  State<CustomerRequestsScreen> createState() =>
      _CustomerRequestsScreenState();
}

class _CustomerRequestsScreenState extends State<CustomerRequestsScreen> {
  bool _history = false; // false = Aktívne, true = História

  // ── Pomocné: stav dopytu a prepojenie na objednávku ───────────────────────
  String _raw(ServiceRequest r) => (r.rawData['status'] ?? '').toString();

  /// Objednávka, ktorá z dopytu vznikla: väzba cez serviceRequestId (pevná cena)
  /// alebo rovnaký remeselník + objednávka vytvorená po dopyte (hodinový model).
  WorkOrder? _orderFor(ServiceRequest r, List<WorkOrder> orders) {
    WorkOrder? best;
    for (final o in orders) {
      if (o.status == WorkOrderStatus.cancelled) continue;
      final linked = o.serviceRequestId == r.id;
      final byCraftsman = r.craftsmanId != null &&
          o.craftsmanId == r.craftsmanId &&
          !o.createdAt.isBefore(r.createdAt);
      if (!linked && !byCraftsman) continue;
      if (best == null || o.createdAt.isAfter(best.createdAt)) best = o;
    }
    return best;
  }

  bool _isHistory(ServiceRequest r, WorkOrder? order) {
    final raw = _raw(r);
    return order != null ||
        r.isCancelled ||
        (r.status == ServiceRequestStatus.declined && !_isTargetedDeclined(r)) || // v195za
        r.status == ServiceRequestStatus.expired ||
        raw == 'filled' || raw == 'rejected' || raw == 'completed';
  }

  PreferredSizeWidget _modeBar(int active, int history) {
    Widget chip(String label, bool selected, VoidCallback onTap) => Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 4),
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(
            color: selected ? Colors.white : Colors.white.withOpacity(0.15),
            borderRadius: BorderRadius.circular(20)),
          child: Center(child: Text(label,
              maxLines: 1, overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold,
                  color: selected ? _kPrimary : Colors.white))))));
    return PreferredSize(
      preferredSize: const Size.fromHeight(48),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
        child: Row(children: [
          chip('${'requestsTabActive'.tr()} ($active)', !_history,
              () => setState(() => _history = false)),
          chip('${'requestsTabHistory'.tr()} ($history)', _history,
              () => setState(() => _history = true)),
        ])));
  }

  @override
  Widget build(BuildContext context) {
    final uid = FirebaseAuth.instance.currentUser?.uid ?? '';

    return StreamBuilder<List<ServiceRequest>>(
      stream: ServiceRequestService.watchCustomerRequests(uid),
      builder: (ctx, reqSnap) => StreamBuilder<List<WorkOrder>>(
        stream: WorkOrderService.watchCustomer(uid),
        builder: (ctx2, ordSnap) {
          final waiting =
              reqSnap.connectionState == ConnectionState.waiting;
          final requests = (reqSnap.data ?? [])
              .where((r) => !r.hiddenByCustomer)
              .toList();
          final orders = ordSnap.data ?? const <WorkOrder>[];

          final active = <_Item>[];
          final history = <_Item>[];
          for (final r in requests) {
            final o = _orderFor(r, orders);
            final item = _Item(r, o);
            (_isHistory(r, o) ? history : active).add(item);
          }
          final shown = _history ? history : active;

          return Scaffold(
            backgroundColor: _kBg,
            body: NestedScrollView(
              headerSliverBuilder: (c, _) => [
                SliverAppBar(
                  expandedHeight: 120,
                  pinned: true,
                  automaticallyImplyLeading: false,
                  backgroundColor: _kPrimary,
                  elevation: 0,
                  flexibleSpace: FlexibleSpaceBar(
                    background: Container(
                      decoration: const BoxDecoration(
                        gradient: LinearGradient(
                          colors: [_kDeep, _kPrimary, Color(0xFF3B82F6)],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight)),
                      child: Stack(children: [
                        Positioned(right: -30, top: -30,
                          child: Container(width: 150, height: 150,
                            decoration: BoxDecoration(
                              color: Colors.white.withOpacity(0.05),
                              shape: BoxShape.circle))),
                        Positioned(left: -20, bottom: -20,
                          child: Container(width: 100, height: 100,
                            decoration: BoxDecoration(
                              color: Colors.white.withOpacity(0.04),
                              shape: BoxShape.circle))),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(20, 52, 20, 0),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text('myRequests'.tr(),
                                style: const TextStyle(
                                  color: Colors.white, fontSize: 22,
                                  fontWeight: FontWeight.bold,
                                  letterSpacing: -0.5)),
                              const SizedBox(height: 2),
                              Text('requestsCustomerSubtitle'.tr(),
                                style: const TextStyle(
                                  color: Colors.white70, fontSize: 13)),
                            ])),
                      ])),
                  ),
                  bottom: _modeBar(active.length, history.length),
                ),
              ],
              body: waiting
                  ? const Center(
                      child: CircularProgressIndicator(color: _kPrimary))
                  : Column(children: [
                      _newRequestBar(context),
                      Expanded(child: shown.isEmpty
                          ? _empty(_history
                              ? 'requestsHistoryEmpty'.tr()
                              : 'requestsEmpty'.tr())
                          : ListView.builder(
                              padding: const EdgeInsets.fromLTRB(16, 16, 16, 100),
                              itemCount: shown.length,
                              itemBuilder: (c, i) => _buildItem(shown[i]))),
                    ]),
            ),
          );
        }),
    );
  }

  Widget _newRequestBar(BuildContext context) => Container(
    color: Colors.white,
    padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
    child: Row(children: [
      Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: _kPrimary.withOpacity(0.08),
          borderRadius: BorderRadius.circular(10)),
        child: const Icon(Icons.campaign_outlined, size: 18, color: _kPrimary)),
      const SizedBox(width: 12),
      Expanded(child: Text('broadcastRequest_title'.tr(),
          style: const TextStyle(fontWeight: FontWeight.bold,
              fontSize: 15, color: Color(0xFF1E293B)))),
      GestureDetector(
        onTap: () => Navigator.push(context,
            MaterialPageRoute(builder: (_) => const BroadcastRequestScreen())),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
          decoration: BoxDecoration(
            gradient: const LinearGradient(colors: [_kDeep, _kPrimary],
              begin: Alignment.topLeft, end: Alignment.bottomRight),
            borderRadius: BorderRadius.circular(12)),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            const Icon(Icons.add, color: Colors.white, size: 16),
            const SizedBox(width: 6),
            Text('newRequest'.tr(), style: const TextStyle(
                color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13)),
          ]))),
    ]));

  Widget _buildItem(_Item it) {
    // Dopyt, ktorý vznikol z hromadného (aj po výbere remeselníka), má bohatšiu kartu.
    // v195r: cielený dopyt bez ponuky sa zobrazuje ako priamy dopyt
    if (_isTargetedWaiting(it.request) || _isTargetedDeclined(it.request)) return _buildDirectCard(it.request, it.order); // v195za
    if (it.request.cameFromBroadcast) {
      return RequestOverviewCard(request: it.request, order: it.order);
    }
    return _buildDirectCard(it.request, it.order);
  }

  // v195r: cielený dopyt (type broadcast, targetCraftsmanId) – ešte bez ponuky od remeselníka
  bool _isTargeted(ServiceRequest r) =>
      (r.rawData['targetCraftsmanId'] ?? '').toString().isNotEmpty;
  String? _targetName(ServiceRequest r) {
    final n = (r.rawData['targetCraftsmanName'] ?? '').toString();
    return n.isEmpty ? null : n;
  }
  bool _isTargetedWaiting(ServiceRequest r) =>
      _isTargeted(r) &&
      r.status == ServiceRequestStatus.open &&
      r.interestedCraftsmanIds.isEmpty;
  // v195za: cielený dopyt, ktorý remeselník odmietol
  bool _isTargetedDeclined(ServiceRequest r) =>
      _isTargeted(r) && r.status == ServiceRequestStatus.declined;
  String _declinedText(ServiceRequest r) {
    final name = _targetName(r) ?? 'craftsman'.tr();
    final reason = (r.rawData['declineReason'] ?? '').toString().trim();
    final base = 'targetedDeclinedInfo'.tr(namedArgs: {'name': name});
    return reason.isEmpty ? base : '$base\n${'targetedDeclineReason'.tr()}: $reason';
  }

  // ── DIRECT REQUESTS ────────────────────────────────────────────────────────
  Widget _buildDirectCard(ServiceRequest r, WorkOrder? order) {
    final dateStr = DateFormat('d. MMM yyyy').format(r.createdAt);
    final profLabel = r.profession.startsWith('prof_')
        ? r.profession.tr() : r.profession;
    final inHistory = _isHistory(r, order);

    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: _kPrimary.withOpacity(0.08)),
        boxShadow: [BoxShadow(
          color: Colors.black.withOpacity(0.05),
          blurRadius: 16, offset: const Offset(0, 4))]),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [

        // Header
        Container(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
          decoration: BoxDecoration(
            gradient: LinearGradient(colors: [
              _kDeep.withOpacity(0.06), _kAccent.withOpacity(0.04)],
              begin: Alignment.topLeft, end: Alignment.bottomRight),
            borderRadius: const BorderRadius.vertical(
                top: Radius.circular(20))),
          child: Row(children: [
            Container(
              width: 40, height: 40,
              decoration: BoxDecoration(
                color: _kPrimary.withOpacity(0.1), shape: BoxShape.circle,
                border: Border.all(color: _kPrimary.withOpacity(0.2))),
              child: const Icon(Icons.handyman, size: 18, color: _kPrimary)),
            const SizedBox(width: 10),
            Expanded(child: Column(
                crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(r.craftsmanName ?? _targetName(r) ?? 'craftsman'.tr(),
                  style: const TextStyle(fontWeight: FontWeight.bold,
                      fontSize: 14, color: Color(0xFF1E293B))),
              Row(children: [
                Icon(Icons.calendar_today_outlined,
                    size: 11, color: Colors.grey.shade400),
                const SizedBox(width: 4),
                Text(dateStr, style: TextStyle(
                    color: Colors.grey.shade500, fontSize: 12)),
              ]),
            ])),
            // zz6: chat s oslovenym / vybranym remeselnikom
            if ((r.craftsmanId ?? (r.rawData['targetCraftsmanId'] ?? '').toString()).isNotEmpty)
              OpenChatButton(
                  otherUserId: r.craftsmanId ?? (r.rawData['targetCraftsmanId'] ?? '').toString(),
                  otherUserName: r.craftsmanName ?? _targetName(r) ?? '',
                  requestId: r.id,
                  customerId: r.customerId,
                  craftsmanId: r.craftsmanId ?? (r.rawData['targetCraftsmanId'] ?? '').toString()),
            _statusBadge(r),
          ])),

        // Body
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          child: Column(
              crossAxisAlignment: CrossAxisAlignment.start, children: [
            _infoChip(Icons.handyman_outlined,
                profLabel,
                _kPrimary.withOpacity(0.08), _kPrimary),
            const SizedBox(height: 8),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.grey.shade50,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.grey.shade200)),
              child: Text(r.description,
                  maxLines: 2, overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 13,
                      color: Colors.grey.shade700, height: 1.4))),
            if (r.address != null) ...[
              const SizedBox(height: 6),
              _row(Icons.location_on_outlined, r.address!),
            ],

            // Craftsman reply
            if (r.craftsmanReply != null &&
                r.craftsmanReply!.isNotEmpty) ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: _kPrimary.withOpacity(0.05),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: _kPrimary.withOpacity(0.15))),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                  Icon(Icons.reply_rounded,
                      size: 14, color: _kPrimary.withOpacity(0.6)),
                  const SizedBox(width: 8),
                  Expanded(child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                    Text('requestReply'.tr(),
                        style: TextStyle(fontSize: 11,
                            color: _kPrimary.withOpacity(0.7),
                            fontWeight: FontWeight.w600)),
                    const SizedBox(height: 4),
                    Text(r.craftsmanReply!,
                        style: TextStyle(fontSize: 13,
                            color: Colors.grey.shade700)),
                  ])),
                ])),
            ],

            // Objednávka z tohto dopytu už existuje
            if (order != null) ...[
              const SizedBox(height: 10),
              _orderBox(),
            ]
            // Accepted — zatiaľ bez objednávky
            else if (r.status == ServiceRequestStatus.accepted) ...[
              const SizedBox(height: 10),
              _alertBox(color: Colors.green,
                  icon: Icons.check_circle_outline,
                  text: 'craftsmanAccepted'.tr()),
              // zz48: chat vypnuty - info o kontaktoch
              Padding(padding: const EdgeInsets.symmetric(vertical: 6), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Icon(Icons.lock_outline_rounded, size: 14, color: Colors.grey.shade600),
                const SizedBox(width: 6),
                Expanded(child: Text('cht_contacts_after_order'.tr(), style: TextStyle(fontSize: 12, color: Colors.grey.shade600, height: 1.4))),
              ])),
              const SizedBox(height: 4),
              _gradientBtn(
                label: 'createOrder'.tr(),
                icon: Icons.work_outline,
                onTap: () => _openWorkOrder(r)),
            ],

            // v195q: čakajúci priamy dopyt – zákazník ho môže upraviť alebo zrušiť
            if ((r.status == ServiceRequestStatus.pending || _isTargetedWaiting(r)) && order == null && !r.isCancelled) ...[
              const SizedBox(height: 10),
              Row(children: [
                Expanded(child: GestureDetector(
                  onTap: () => _editDirect(r),
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    decoration: BoxDecoration(
                      color: _kPrimary.withOpacity(0.06),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: _kPrimary.withOpacity(0.2))),
                    child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                      const Icon(Icons.edit_outlined, size: 15, color: _kPrimary),
                      const SizedBox(width: 6),
                      Text('edit'.tr(), style: const TextStyle(
                          color: _kPrimary, fontWeight: FontWeight.bold, fontSize: 13)),
                    ])))),
                const SizedBox(width: 10),
                GestureDetector(
                  onTap: () => _cancelDirect(r),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                    decoration: BoxDecoration(
                      color: Colors.red.withOpacity(0.06),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: Colors.red.withOpacity(0.25))),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      const Icon(Icons.delete_outline, size: 15, color: Colors.red),
                      const SizedBox(width: 6),
                      Text('requestCancelBtn'.tr(), style: const TextStyle(
                          color: Colors.red, fontWeight: FontWeight.bold, fontSize: 13)),
                    ]))),
              ]),
            ],

            // Declined
            if (r.status == ServiceRequestStatus.declined) ...[
              const SizedBox(height: 10),
              _alertBox(color: Colors.red,
                  icon: Icons.cancel_outlined,
                  text: _isTargetedDeclined(r) ? _declinedText(r) : 'requestDeclinedInfo'.tr()), // v195za
              if (_isTargetedDeclined(r)) ...[
                const SizedBox(height: 10),
                _gradientBtn(
                  label: 'requestSendToOther'.tr(),
                  icon: Icons.campaign_outlined,
                  onTap: () => _sendToOthers(r)),
              ],
            ],

            // Zrušený
            if (r.isCancelled) ...[
              const SizedBox(height: 10),
              _alertBox(color: Colors.grey,
                  icon: Icons.cancel_outlined,
                  text: 'requestStatusCancelled'.tr()),
            ],

            // História: skryť z prehľadu (remeselníkovi ostáva)
            if (inHistory || _isTargetedDeclined(r)) ...[ // v195za
              const SizedBox(height: 10),
              GestureDetector(
                onTap: () => ServiceRequestService.hideRequestForCustomer(r.id),
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  decoration: BoxDecoration(
                    color: Colors.grey.shade100,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Colors.grey.shade300)),
                  child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                    Icon(Icons.visibility_off_outlined, size: 15,
                        color: Colors.grey.shade700),
                    const SizedBox(width: 6),
                    Text('requestHideBtn'.tr(), style: TextStyle(
                        color: Colors.grey.shade700,
                        fontWeight: FontWeight.bold, fontSize: 13)),
                  ]))),
            ],

            const SizedBox(height: 16),
          ])),
      ]));
  }

  /// „Objednávka vytvorená“ + prepnutie na záložku Objednávky.
  Widget _orderBox() => GestureDetector(
    onTap: () {
      CustomerWorkOrdersScreen.requestedTab.value = 0;
      CustomerHomeScreen.requestedIndex.value = 2;
    },
    child: Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: _kPrimary.withOpacity(0.06),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _kPrimary.withOpacity(0.25))),
      child: Row(children: [
        const Icon(Icons.assignment_turned_in_outlined,
            size: 16, color: _kPrimary),
        const SizedBox(width: 10),
        Expanded(child: Text('requestOrderCreated'.tr(),
            style: const TextStyle(fontSize: 13, color: _kPrimary,
                fontWeight: FontWeight.w600))),
        const Icon(Icons.chevron_right, size: 18, color: _kPrimary),
      ])));

  // ── v195q: úprava a zrušenie čakajúceho priameho dopytu ─────────────────────
  Future<void> _editDirect(ServiceRequest r) async {
    final desc = TextEditingController(text: r.description);
    final addr = TextEditingController(text: r.address ?? '');
    final bud = TextEditingController(
        text: r.budget == null ? '' : (r.budget! % 1 == 0 ? r.budget!.toStringAsFixed(0) : r.budget!.toString()));
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('describeIssue'.tr(), style: const TextStyle(
                fontWeight: FontWeight.bold, fontSize: 15)),
            const SizedBox(height: 8),
            TextField(controller: desc, maxLines: 4, maxLength: 600,
                decoration: const InputDecoration(border: OutlineInputBorder())),
            const SizedBox(height: 8),
            Text('addressOptional'.tr(), style: const TextStyle(
                fontWeight: FontWeight.bold, fontSize: 15)),
            const SizedBox(height: 8),
            TextField(controller: addr,
                decoration: const InputDecoration(border: OutlineInputBorder())),
            const SizedBox(height: 12),
            Text('budgetEur'.tr().replaceAll('€', r.currencySymbol), style: const TextStyle(
                fontWeight: FontWeight.bold, fontSize: 15)),
            const SizedBox(height: 8),
            TextField(controller: bud, keyboardType: TextInputType.number,
                decoration: const InputDecoration(border: OutlineInputBorder())),
            const SizedBox(height: 16),
            Row(children: [
              Expanded(child: OutlinedButton(
                  onPressed: () => Navigator.pop(ctx, false),
                  child: Text('requestCancelNo'.tr()))),
              const SizedBox(width: 12),
              Expanded(child: ElevatedButton(
                  onPressed: () => Navigator.pop(ctx, true),
                  child: Text('save'.tr()))),
            ]),
          ]))));
    if (ok != true || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    final d = desc.text.trim();
    final b = bud.text.trim().isEmpty ? null : double.tryParse(bud.text.trim().replaceAll(',', '.'));
    if (d.isEmpty) {
      messenger.showSnackBar(SnackBar(
          content: Text('descRequired'.tr()), backgroundColor: Colors.orange));
      return;
    }
    if (bud.text.trim().isNotEmpty && b == null) {
      messenger.showSnackBar(SnackBar(
          content: Text('requestBudgetError'.tr()), backgroundColor: Colors.orange));
      return;
    }
    try {
      await FirebaseFirestore.instance.collection('service_requests').doc(r.id).update({
        'description': d,
        'address': addr.text.trim().isEmpty ? null : addr.text.trim(),
        'budget': b,
        'updatedAt': FieldValue.serverTimestamp(),
      });
      messenger.showSnackBar(SnackBar(
          content: Text('req_edited'.tr()), backgroundColor: Colors.green));
    } catch (e) {
      messenger.showSnackBar(SnackBar(
          content: Text('${'error'.tr()}: $e'), backgroundColor: Colors.red));
    }
  }

  Future<void> _cancelDirect(ServiceRequest r) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('requestCancelTitle'.tr()),
        content: Text('requestCancelDesc'.tr()),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false),
              child: Text('requestCancelNo'.tr())),
          TextButton(onPressed: () => Navigator.pop(ctx, true),
              child: Text('requestCancelConfirm'.tr(),
                  style: const TextStyle(color: Colors.red))),
        ]));
    if (ok != true || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      try {
        await ServiceRequestService.cancelRequest(r.id);
      } catch (_) {
        // server dopyt nezrušil (napr. nie je hromadný) – zruší ho vlastník priamo
        await FirebaseFirestore.instance.collection('service_requests').doc(r.id).update({
          'status': 'cancelled',
          'cancelReason': 'customer',
          'cancelledAt': FieldValue.serverTimestamp(),
        });
      }
      messenger.showSnackBar(SnackBar(
          content: Text('requestCancelledSnack'.tr()), backgroundColor: Colors.green));
    } catch (e) {
      messenger.showSnackBar(SnackBar(
          content: Text(e.toString().replaceFirst('Exception: ', '')),
          backgroundColor: Colors.red));
    }
  }

  // v195za: odmietnutý cielený dopyt -> hromadný (ďalší remeselníci)
  Future<void> _sendToOthers(ServiceRequest r) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ServiceRequestService.reopenDeclinedTargeted(r.id);
      messenger.showSnackBar(SnackBar(
          content: Text('sendToOtherSnack'.tr()),
          backgroundColor: Colors.green));
    } catch (e) {
      messenger.showSnackBar(SnackBar(
          content: Text('${'error'.tr()}: $e'),
          backgroundColor: Colors.red));
    }
  }

  // ── Open work order ────────────────────────────────────────────────────────
  Future<void> _openWorkOrder(ServiceRequest r) async {
    if (r.craftsmanId == null) return;
    try {
      final doc = await FirebaseFirestore.instance
          .collection('craftsmen').doc(r.craftsmanId).get();
      if (!doc.exists || !mounted) return;
      final craftsman = Craftsman.fromFirestore(doc);
      if (!mounted) return;
      Navigator.push(context, MaterialPageRoute(
          builder: (_) => CreateWorkOrderScreen(
              craftsman: craftsman,
              serviceRequestId: r.id,
              initialProfession: r.profession)));
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('${'error'.tr()}: $e'),
              backgroundColor: Colors.red));
    }
  }

  // ── Helpers ────────────────────────────────────────────────────────────────
  Widget _empty(String text) => Center(
    child: Column(mainAxisSize: MainAxisSize.min, children: [
      Container(
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(
          color: _kPrimary.withOpacity(0.07), shape: BoxShape.circle),
        child: Icon(Icons.inbox_outlined, size: 48,
            color: _kPrimary.withOpacity(0.4))),
      const SizedBox(height: 16),
      Text(text, textAlign: TextAlign.center,
          style: const TextStyle(fontWeight: FontWeight.bold,
              fontSize: 16, color: Color(0xFF1E293B))),
    ]));

  Widget _gradientBtn({
    required String label,
    required IconData icon,
    required VoidCallback onTap,
    Color? color,
  }) =>
      GestureDetector(
        onTap: onTap,
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(vertical: 13),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: color != null
                  ? [color, color.withOpacity(0.8)]
                  : [_kDeep, _kPrimary],
              begin: Alignment.topLeft, end: Alignment.bottomRight),
            borderRadius: BorderRadius.circular(12),
            boxShadow: [BoxShadow(
              color: (color ?? _kPrimary).withOpacity(0.3),
              blurRadius: 8, offset: const Offset(0, 3))]),
          child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            Icon(icon, color: Colors.white, size: 16),
            const SizedBox(width: 8),
            Text(label, style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.bold, fontSize: 14)),
          ])));

  Widget _alertBox({
    required Color color,
    required IconData icon,
    required String text,
  }) =>
      Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: color.withOpacity(0.06),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: color.withOpacity(0.25))),
        child: Row(children: [
          Container(
            padding: const EdgeInsets.all(5),
            decoration: BoxDecoration(
              color: color.withOpacity(0.12),
              borderRadius: BorderRadius.circular(8)),
            child: Icon(icon, size: 14, color: color)),
          const SizedBox(width: 10),
          Expanded(child: Text(text, style: TextStyle(
              fontSize: 13, color: Colors.grey.shade700, height: 1.4))),
        ]));

  Widget _infoChip(IconData icon, String text, Color bg, Color fg) =>
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
            color: bg, borderRadius: BorderRadius.circular(20)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 13, color: fg),
          const SizedBox(width: 6),
          Flexible(child: Text(text, overflow: TextOverflow.ellipsis,
              style: TextStyle(
                  fontSize: 13, color: fg, fontWeight: FontWeight.w600))),
        ]));

  Widget _row(IconData icon, String text) => Padding(
    padding: const EdgeInsets.only(bottom: 4),
    child: Row(children: [
      Icon(icon, size: 13, color: Colors.grey.shade400),
      const SizedBox(width: 6),
      Expanded(child: Text(text, style: TextStyle(
          fontSize: 13, color: Colors.grey.shade600))),
    ]));

  Widget _statusBadge(ServiceRequest r) {
    final filled = _raw(r) == 'filled';
    if (_isTargetedWaiting(r)) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: Colors.orange.withOpacity(0.1),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: Colors.orange.withOpacity(0.35))),
        child: Text('statusPending'.tr(), style: const TextStyle(
            color: Colors.orange, fontSize: 11, fontWeight: FontWeight.bold)));
    }
    final cfg = {
      ServiceRequestStatus.pending:   (Colors.orange, 'statusPending'),
      ServiceRequestStatus.open:      (_kPrimary,     'requestOpen'),
      ServiceRequestStatus.accepted:  (Colors.green,  'requestAcceptedStatus'),
      ServiceRequestStatus.declined:  (Colors.red,    'requestDeclinedStatus'),
      ServiceRequestStatus.expired:   (Colors.grey,   'requestExpiredStatus'),
      ServiceRequestStatus.cancelled: (Colors.grey,   'requestStatusCancelled'),
    };
    final (Color, String)? entry =
        filled ? (Colors.green, 'requestStatusFilled') : cfg[r.status];
    final color = entry?.$1 ?? Colors.grey;
    final label = entry != null ? entry.$2.tr() : '?';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color.withOpacity(0.1),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withOpacity(0.35))),
      child: Text(label, style: TextStyle(
          color: color, fontSize: 11, fontWeight: FontWeight.bold)));
  }
}

class _Item {
  final ServiceRequest request;
  final WorkOrder? order;
  _Item(this.request, this.order);
}

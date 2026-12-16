// lib/screens/craftsman/craftsman_work_orders_screen.dart

import 'package:flutter/material.dart';
import 'package:easy_localization/easy_localization.dart';
import '../../utils/markets.dart'; // v195zh
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';
import 'dart:io';
import 'package:image_picker/image_picker.dart';
import 'package:firebase_storage/firebase_storage.dart';
import '../../models/work_order.dart';
import '../../widgets/goods_photo.dart';
import '../../widgets/order_changes.dart'; // zw
import '../../services/work_order_service.dart';
import '../chat_screen.dart';
import '../auth/billing_profile_screen.dart';
import 'commission_invoices_screen.dart';


// ── Helper: čistá sadzba remeselníka (bez 10% poplatku platformy) ──────────
extension WorkOrderNetExtension on WorkOrder {
  double? get netHourlyRate => hourlyRate == null
      ? null
      : (isCommission ? hourlyRate! : hourlyRate! / 1.1);
  double? get netTotal =>
      isFixed ? craftsmanFixedNet :
      loggedHours != null && netHourlyRate != null
          ? double.parse((loggedHours! * netHourlyRate!).toStringAsFixed(2))
          : null;
}

const _kPrimary   = Color(0xFF2563EB);
const _kDeep      = Color(0xFF1E40AF);
const _kAccent    = Color(0xFF60A5FA);
const _kBg        = Color(0xFFF0F4FF);
const _kCard      = Colors.white;

const _kSupportEmail = 'info@susedko.sk';
const _kSupportPhone = '+421 902 744 743';

class CraftsmanWorkOrdersScreen extends StatefulWidget {
  const CraftsmanWorkOrdersScreen({super.key});
  @override
  State<CraftsmanWorkOrdersScreen> createState() =>
      _CraftsmanWorkOrdersScreenState();
}

class _CraftsmanWorkOrdersScreenState extends State<CraftsmanWorkOrdersScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  String? _craftsmanId;
  double? _myHourlyRate;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    _loadRate();
  }

  @override
  void dispose() { _tabController.dispose(); super.dispose(); }

  Future<void> _loadRate() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;
    setState(() => _craftsmanId = uid);
    final doc = await FirebaseFirestore.instance
        .collection('craftsmen').doc(uid).get();
    if (doc.exists) {
      setState(() {
        // BASE sadzba remeselníka (bez 10% poplatku)
        _myHourlyRate = (doc.data()?['hourlyRate'] as num?)?.toDouble();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_craftsmanId == null) {
      return const Scaffold(
          backgroundColor: _kBg,
          body: Center(child: CircularProgressIndicator(color: _kPrimary)));
    }

    return Scaffold(
      backgroundColor: _kBg,
      body: NestedScrollView(
        headerSliverBuilder: (ctx, _) => [
          SliverAppBar(
            expandedHeight: 120,
            pinned: true,
            automaticallyImplyLeading: false,
            backgroundColor: _kPrimary,
            actions: [
              IconButton(
                tooltip: 'cm_inv_title'.tr(),
                icon: const Icon(Icons.receipt_long_outlined, color: Colors.white),
                onPressed: () => Navigator.push(context, MaterialPageRoute(
                    builder: (_) => const CommissionInvoicesScreen()))),
            ],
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
                    child: Container(width: 140, height: 140,
                      decoration: BoxDecoration(
                        color: Colors.white.withOpacity(0.05),
                        shape: BoxShape.circle))),
                  Positioned(left: -20, bottom: -20,
                    child: Container(width: 100, height: 100,
                      decoration: BoxDecoration(
                        color: Colors.white.withOpacity(0.04),
                        shape: BoxShape.circle))),
                  Padding(
                    padding: EdgeInsets.fromLTRB(20, 52, 20, 0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text('workOrders_title'.tr(),
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 22,
                            fontWeight: FontWeight.bold,
                            letterSpacing: -0.5)),
                        SizedBox(height: 2),
                        Text('workOrders_subtitle'.tr(),
                          style: TextStyle(
                            color: Colors.white70,
                            fontSize: 13)),
                      ]),
                  ),
                ])),
            ),
            bottom: TabBar(
              controller: _tabController,
              indicatorColor: Colors.white,
              indicatorWeight: 3,
              labelColor: Colors.white,
              unselectedLabelColor: Colors.white60,
              labelStyle: const TextStyle(
                  fontWeight: FontWeight.bold, fontSize: 13),
              tabs: [
                Tab(text: 'workOrders_tab_active'.tr()),
                Tab(text: 'workOrders_tab_hours'.tr()),
                Tab(text: 'workOrders_tab_done'.tr()),
              ]),
          ),
        ],
        body: StreamBuilder<List<WorkOrder>>(
          stream: WorkOrderService.watchCraftsman(_craftsmanId!),
          builder: (ctx, snap) {
            if (snap.connectionState == ConnectionState.waiting) {
              return const Center(
                  child: CircularProgressIndicator(color: _kPrimary));
            }
            final all = snap.data ?? [];

            // Zrušené zákazky so zálohou čakajúcou na rozhodnutie remeselníka
            // ostávajú medzi aktívnymi, aby ich nikto neprehliadol.
            final active = all.where((o) => [
              WorkOrderStatus.pending,
              WorkOrderStatus.confirmed,
              WorkOrderStatus.inProgress,
            ].contains(o.status) || (o.status == WorkOrderStatus.cancelled && o.depositNeedsDecision)).toList();

            final hours = all.where((o) => [
              WorkOrderStatus.hoursLogged,
              WorkOrderStatus.daysApproved,
              WorkOrderStatus.hoursApproved,
              WorkOrderStatus.reworkRequested,
              WorkOrderStatus.craftsmanInsisting,
              WorkOrderStatus.disputed,
              WorkOrderStatus.paymentDue,
            ].contains(o.status)).toList();

            final done = all.where((o) => [
              WorkOrderStatus.paid,
              WorkOrderStatus.completed,
              WorkOrderStatus.cancelled,
            ].contains(o.status) && !(o.status == WorkOrderStatus.cancelled && o.depositNeedsDecision)).toList();

            return TabBarView(controller: _tabController, children: [
              _buildList(active, tab: 'active'),
              _buildList(hours, tab: 'hours'),
              _buildList(done, tab: 'done'),
            ]);
          }),
      ),
    );
  }

  // ── Zoznam ─────────────────────────────────────────────────────────────────
  Widget _buildList(List<WorkOrder> orders, {required String tab}) {
    if (orders.isEmpty) {
      final cfg = {
        'active': (Icons.work_outline, 'workOrders_empty_active_title'.tr(),
            'workOrders_empty_active_desc'.tr()),
        'hours':  (Icons.timer_outlined, 'workOrders_empty_hours_title'.tr(),
            'workOrders_empty_hours_desc'.tr()),
        'done':   (Icons.check_circle_outline, 'workOrders_empty_done_title'.tr(),
            'workOrders_empty_done_desc'.tr()),
      };
      final (icon, title, subtitle) = cfg[tab]!;
      return Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
        Container(
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: _kPrimary.withOpacity(0.07),
            shape: BoxShape.circle),
          child: Icon(icon, size: 48, color: _kPrimary.withOpacity(0.4))),
        const SizedBox(height: 16),
        Text(title, style: const TextStyle(
            fontWeight: FontWeight.bold, fontSize: 16,
            color: Color(0xFF1E293B))),
        const SizedBox(height: 6),
        Text(subtitle, textAlign: TextAlign.center,
            style: TextStyle(fontSize: 13, color: Colors.grey.shade500,
                height: 1.5)),
      ]));
    }
    return ListView.builder(
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 100),
        itemCount: orders.length,
        itemBuilder: (ctx, i) => _buildCard(orders[i]));
  }

  // ── Karta objednávky ───────────────────────────────────────────────────────
  Widget _buildCard(WorkOrder o) {
    final dateStr = DateFormat('EEE d. MMM, HH:mm').format(o.scheduledAt);
    final customer = o.customerSnapshot;
    final customerName = customer?['name'] ?? customer?['email'] ?? 'customer'.tr();
    final statusCfg = _statusConfig(o.status);

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        color: _kCard,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: o.status == WorkOrderStatus.reworkRequested
              ? Colors.orange.withOpacity(0.4)
              : statusCfg.color.withOpacity(0.12),
          width: o.status == WorkOrderStatus.reworkRequested ? 1.5 : 1),
        boxShadow: [BoxShadow(
          color: statusCfg.color.withOpacity(0.06),
          blurRadius: 16, offset: const Offset(0, 4))]),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [

        // ── Farebný header ──────────────────────────────────────────────
        Container(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
          decoration: BoxDecoration(
            color: statusCfg.color.withOpacity(0.06),
            borderRadius: const BorderRadius.vertical(
                top: Radius.circular(20))),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            // Avatar
            Container(
              width: 44, height: 44,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    statusCfg.color.withOpacity(0.2),
                    statusCfg.color.withOpacity(0.1)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight),
                shape: BoxShape.circle),
              child: Center(child: Text(
                customerName.isNotEmpty
                    ? customerName[0].toUpperCase() : '?',
                style: TextStyle(
                    color: statusCfg.color,
                    fontWeight: FontWeight.bold,
                    fontSize: 18)))),
            const SizedBox(width: 12),
            Expanded(child: Column(
                crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(customerName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                  fontWeight: FontWeight.bold, fontSize: 15,
                  color: Color(0xFF1E293B))),
              const SizedBox(height: 2),
              Row(children: [
                Icon(Icons.access_time_rounded,
                    size: 12, color: Colors.grey.shade400),
                const SizedBox(width: 4),
                Flexible(child: Text(dateStr,
                    overflow: TextOverflow.ellipsis,
                    maxLines: 1,
                    style: TextStyle(
                    color: Colors.grey.shade500,
                    fontSize: 12, fontWeight: FontWeight.w500))),
              ]),
            ])),
            const SizedBox(width: 8),
            // ── Chat + status badge — POD SEBOU, nie vedľa seba ──────────
            // Predtým boli chat ikona a badge vedľa seba v tom istom Row;
            // pri dlhšom mene zákazníka + dlhšom preloženom texte statusu
            // (napr. anglické "Payment due") sa už nezmestili a Row
            // pretekal (RIGHT OVERFLOWED). Vodorovný nárok na miesto teraz
            // určuje len ŠIRŠÍ z dvoch prvkov (zvyčajne badge), nie ich
            // súčet — a celý blok je navyše vo Flexible, takže ani
            // extrémne dlhý preložený text nikdy nepretečie mimo karty
            // (v krajnom prípade sa text v badge skráti výpustkou).
            Flexible(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      color: statusCfg.color.withOpacity(0.12),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                          color: statusCfg.color.withOpacity(0.3))),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      Icon(statusCfg.icon, size: 11, color: statusCfg.color),
                      const SizedBox(width: 4),
                      Flexible(child: Text(statusCfg.label,
                          overflow: TextOverflow.ellipsis,
                          maxLines: 1,
                          style: TextStyle(
                              color: statusCfg.color, fontSize: 11,
                              fontWeight: FontWeight.bold))),
                    ])),
                  const SizedBox(height: 6),
                  // Chat s zákazníkom
                  GestureDetector(
                    onTap: () => showServiceRequestChat(context,
                        requestId: o.id,
                        customerId: o.customerId,
                        craftsmanId: _craftsmanId!,
                        otherUserName: customerName),
                    child: Container(
                      padding: const EdgeInsets.all(9),
                      decoration: BoxDecoration(
                        color: _kPrimary.withOpacity(0.1),
                        shape: BoxShape.circle),
                      child: Icon(Icons.chat_bubble_outline_rounded,
                          size: 16, color: _kPrimary)),
                  ),
                ])),
          ])),

        // ── Obsah ────────────────────────────────────────────────────────
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          child: Column(
              crossAxisAlignment: CrossAxisAlignment.start, children: [

            // Info riadky
            if (o.profession != null)
              _infoChip(Icons.handyman_rounded,
                  o.profession!.startsWith('prof_')
                      ? o.profession!.tr() : o.profession!,
                  _kPrimary.withOpacity(0.08), _kPrimary),
            if (o.description != null) ...[
              const SizedBox(height: 6),
              _row(Icons.description_outlined, o.description!, maxLines: 2),
            ],
            if (o.address != null) ...[
              const SizedBox(height: 4),
              _row(Icons.location_on_outlined, o.address!),
            ],
            const SizedBox(height: 4),
            if (!o.isFixed)
              _row(Icons.timer_outlined,
                  'workOrders_estimated_hours'.tr(namedArgs: {'hours': o.estimatedHours.toString()})),
            if (o.isFixed) _fixedPriceBox(o),
            if (o.contacts != null && o.status != WorkOrderStatus.cancelled)
              _contactBox(o),
            if (o.isFixed) _materialProofSection(o),

            // Hodiny box
            if (o.loggedHours != null) ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [Colors.green.shade50, Colors.teal.shade50],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.green.shade200)),
                child: Row(children: [
                  Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: Colors.green.shade100,
                      borderRadius: BorderRadius.circular(8)),
                    child: Icon(Icons.check_rounded,
                        color: Colors.green.shade700, size: 16)),
                  const SizedBox(width: 10),
                  Expanded(child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                    Text('workOrders_logged_hours_label'.tr(),
                        style: TextStyle(fontSize: 11,
                            color: Colors.green.shade700,
                            fontWeight: FontWeight.w600)),
                    Text(
                      Markets.cur('workOrders_logged_hours_detail'.tr(namedArgs: {'hours': o.loggedHours!.toStringAsFixed(1), 'rate': o.netHourlyRate?.toStringAsFixed(0) ?? '?', 'total': (o.netTotal?.toStringAsFixed(2) ?? '?') +
                          (o.isCommission && o.workVatPercent > 0 ? ' ${'quote_without_vat'.tr()}' : '')}), o.currency),
                      style: TextStyle(fontSize: 13,
                          color: Colors.green.shade800,
                          fontWeight: FontWeight.bold)),
                  ])),
                ])),
            ],

            // Akcie
            const SizedBox(height: 14),
            _buildActions(o),
            const SizedBox(height: 16),
          ])),
      ]));
  }

  // ── Akcie ──────────────────────────────────────────────────────────────────
  Widget _buildActions(WorkOrder o) {
    if (o.isCommission) {
      final cm = _commissionActions(o);
      if (cm != null) return cm;
    }
    switch (o.status) {

      case WorkOrderStatus.pending:
        return Column(children: [
          _infoBanner(
            icon: Icons.info_outline,
            color: Colors.orange,
            title: 'workOrders_new_order_title'.tr(),
            text: 'workOrders_new_order_desc'.tr()),
          const SizedBox(height: 12),
          Column(children: [
            _primaryBtn(
              label: 'workOrders_confirm_order'.tr(),
              icon: Icons.check_rounded,
              color: _kPrimary,
              fullWidth: true,
              onTap: () async {
                // Zákazku možno prijať až s kompletnými fakturačnými údajmi
                // (samofakturácia vyžaduje IČO, DIČ, IBAN a súhlas).
                if (await BillingProfileScreen.ensureReady(
                    context, 'craftsman')) {
                  await _acceptWithFee(o);
                }
              }),
            const SizedBox(height: 8),
            _outlineBtn(
              label: 'workOrders_pending_reject'.tr(),
              color: Colors.red,
              fullWidth: true,
              onTap: () => WorkOrderService.cancel(o.id)),
          ]),
        ]);

      case WorkOrderStatus.confirmed:
        if (o.isFixed && o.depositDue) {
          return Column(children: [
            _statusBox(
              icon: Icons.hourglass_top_rounded,
              color: Colors.orange,
              title: 'order_wait_deposit_title'.tr(),
              text: Markets.cur('order_wait_deposit_desc'.tr(namedArgs: {
                'deposit': o.depositGross.toStringAsFixed(2)}), o.currency),
              showSupport: false),
            const SizedBox(height: 8),
            _outlineBtn(
              label: 'order_cancel_btn'.tr(), color: Colors.red,
              fullWidth: true, onTap: () => _cancelFixed(o)),
          ]);
        }
        if (o.isGoods) {
          return Column(children: [
            _infoBanner(
              icon: Icons.local_shipping_outlined,
              color: _kPrimary,
              title: 'goods_confirmed_title'.tr(),
              text: (o.isRental ? 'rent_confirmed_desc' : 'goods_confirmed_desc').tr()),
            const SizedBox(height: 12),
            _primaryBtn(
              label: (o.isRental ? 'rent_handover_btn' : 'goods_handover_btn').tr(),
              icon: Icons.local_shipping_outlined,
              color: Colors.purple,
              fullWidth: true,
              onTap: () => _goodsHandover(o)),
            const SizedBox(height: 8),
            _outlineBtn(
              label: 'order_cancel_btn'.tr(), color: Colors.red,
              fullWidth: true, onTap: () => _cancelFixed(o)),
          ]);
        }
        return Column(children: [
          _infoBanner(
            icon: Icons.handyman_outlined,
            color: _kPrimary,
            title: 'workOrders_confirmed_title'.tr(),
            text: 'workOrders_confirmed_desc'.tr()),
          const SizedBox(height: 12),
          _primaryBtn(
            label: 'workOrders_start'.tr(),
            icon: Icons.play_arrow_rounded,
            color: Colors.purple,
            onTap: () => WorkOrderService.startWork(o.id),
            fullWidth: true),
          if (o.isFixed) ...[
            const SizedBox(height: 8),
            _outlineBtn(
              label: 'order_cancel_btn'.tr(), color: Colors.red,
              fullWidth: true, onTap: () => _cancelFixed(o)),
          ],
          // zw: presun terminu + zrusenie s dovodom
          OrderChanges(order: o, isCraftsman: true, allowCancel: !o.isFixed),
        ]);

      case WorkOrderStatus.inProgress:
        if (o.isGoods) return _goodsInProgress(o);
        if (o.isFixed) return _fixedInProgress(o);
        if (o.isMultiDay) return _buildDailyLogsSection(o);
        return Column(children: [
          _infoBanner(
            icon: Icons.construction_outlined,
            color: Colors.green,
            title: 'workOrders_in_progress_title'.tr(),
            text: 'workOrders_in_progress_desc'.tr()),
          const SizedBox(height: 12),
          _primaryBtn(
            label: 'workOrders_log_hours'.tr(),
            icon: Icons.timer_outlined,
            color: Colors.green,
            onTap: () => _showLogHoursDialog(o),
            fullWidth: true),
        ]);

      case WorkOrderStatus.hoursLogged:
        if (o.isFixed) {
          return _statusBox(
            icon: Icons.hourglass_top_rounded,
            color: Colors.orange,
            title: (o.isGoods ? 'goods_sent_title' : 'order_done_sent_title').tr(),
            text: (o.isGoods ? (o.isRental ? 'rent_sent_desc' : 'goods_sent_desc') : 'order_done_sent_desc').tr(),
            showSupport: false);
        }
        return _statusBox(
          icon: Icons.hourglass_top_rounded,
          color: Colors.orange,
          title: 'workOrders_hours_sent_title'.tr(),
          text: 'workOrders_hours_sent_desc'.tr(),
          showSupport: false);

      // ── VIACDŇOVÁ ZÁKAZKA: všetky dni schválené, čaká sa na výber
      //    platby zákazníkom (rovnaké UX ako hoursApproved s
      //    paymentMode == null nižšie — text sa preto zámerne
      //    zhoduje s 'craftsman_hoursApproved_pending' vetvou) ────────
      case WorkOrderStatus.daysApproved:
        return _statusBox(
          icon: Icons.check_circle_outline,
          color: Colors.teal,
          title: 'hoursApproved_title'.tr(),
          text: 'craftsman_hoursApproved_pending'.tr(),
          showSupport: false);

      // ── NOVÉ: hodiny schválené, čaká na výber platby zákazníkom ─────────
      case WorkOrderStatus.hoursApproved:
        return _statusBox(
          icon: Icons.check_circle_outline,
          color: Colors.teal,
          title: 'hoursApproved_title'.tr(),
          text: o.paymentMode == PaymentMode.weekly
              ? 'craftsman_hoursApproved_weekly'.tr()
              : o.paymentMode == PaymentMode.biweekly
                  ? 'craftsman_hoursApproved_biweekly'.tr()
                  : 'craftsman_hoursApproved_pending'.tr(),
          showSupport: false);

      case WorkOrderStatus.reworkRequested:
        return Column(children: [
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Colors.orange.shade50,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: Colors.orange.shade300)),
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: Colors.orange.shade100,
                    borderRadius: BorderRadius.circular(8)),
                  child: Icon(Icons.refresh_rounded,
                      color: Colors.orange.shade700, size: 16)),
                const SizedBox(width: 10),
                Expanded(child: Text('workOrders_rework_title'.tr(),
                    style: TextStyle(fontWeight: FontWeight.bold,
                        fontSize: 14, color: Colors.orange.shade800))),
              ]),
              if (o.reworkNote != null && o.reworkNote!.isNotEmpty) ...[
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                        color: Colors.orange.shade100)),
                  child: Row(children: [
                    Icon(Icons.format_quote_rounded,
                        size: 16, color: Colors.orange.shade300),
                    const SizedBox(width: 8),
                    Expanded(child: Text(o.reworkNote!,
                        style: TextStyle(fontSize: 13,
                            color: Colors.grey.shade700,
                            fontStyle: FontStyle.italic))),
                  ])),
              ],
              const SizedBox(height: 12),
              Text('workOrders_rework_options'.tr(),
                  style: TextStyle(fontSize: 12,
                      color: Colors.orange.shade700, height: 1.4)),
            ])),
          const SizedBox(height: 10),
          Column(children: [
            _primaryBtn(
              label: o.isFixed
                  ? 'order_done_btn'.tr() : 'workOrders_rework_btn'.tr(),
              icon: Icons.edit_rounded,
              color: _kPrimary,
              fullWidth: true,
              onTap: () => o.isFixed
                  ? _confirmComplete(o)
                  : _showLogHoursDialog(o, isRework: true)),
            const SizedBox(height: 8),
            _outlineBtn(
              label: 'workOrders_insist_btn'.tr(),
              color: Colors.red,
              fullWidth: true,
              onTap: () => _showInsistDialog(o)),
          ]),
        ]);

      case WorkOrderStatus.craftsmanInsisting:
        return _statusBox(
          icon: Icons.hourglass_empty_rounded,
          color: Colors.red,
          title: 'workOrders_insisting_waiting'.tr(),
          text: 'workOrders_insisting_desc2'.tr(),
          showSupport: true);

      case WorkOrderStatus.disputed:
        return _statusBox(
          icon: Icons.admin_panel_settings_outlined,
          color: Colors.red.shade700,
          title: 'workOrders_disputed'.tr(),
          text: o.disputeNote != null
              ? 'Zákazník uviedol: „${o.disputeNote}"\n\n'
                'Administrátor vás bude kontaktovať.'
              : 'Administrátor preskúma situáciu a kontaktuje obe strany.',
          showSupport: true);

      case WorkOrderStatus.paymentDue:
        return _statusBox(
          icon: Icons.payment_outlined,
          color: _kPrimary,
          title: o.weeklyInvoiceId != null
              ? 'invoiceIncluded_title'.tr()
              : 'workOrders_payment_processing_title'.tr(),
          text: o.weeklyInvoiceId != null
              ? 'craftsman_invoice_included_text'.tr()
              : 'workOrders_payment_processing_desc'.tr(),
          showSupport: false);

      case WorkOrderStatus.paid:
      case WorkOrderStatus.completed:
        return Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [Colors.green.shade50, Colors.teal.shade50],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: Colors.green.shade200)),
          child: Row(children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: Colors.green.shade100,
                shape: BoxShape.circle),
              child: Icon(Icons.check_circle_rounded,
                  color: Colors.green.shade700, size: 22)),
            const SizedBox(width: 12),
            Expanded(child: Column(
                crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('workOrders_paid_title'.tr(),
                  style: TextStyle(fontWeight: FontWeight.bold,
                      fontSize: 14, color: Colors.green.shade800)),
              Text(
                Markets.cur('workOrders_paid_reward'.tr(args: [o.netTotal?.toStringAsFixed(2) ?? '?']), o.currency),
                style: TextStyle(fontSize: 12,
                    color: Colors.green.shade700)),
            ])),
          ]));

      case WorkOrderStatus.cancelled:
        return Column(children: [
          _cancelledDepositBox(o),
          OrderChanges(order: o, isCraftsman: true, allowCancel: false), // zw
        ]);

      default:
        return const SizedBox.shrink();
    }
  }

  // ── Pevná cena: doklad o nákupe materiálu ─────────────────────────────────
  // Záloha zaplatená → remeselník nakúpi materiál a nahrá doklad (suma + fotka).
  // Zákazník ho uvidí; pri zrušení zákazníkom ostane remeselníkovi suma z dokladu.
  Widget _materialProofSection(WorkOrder o) {
    if (o.status == WorkOrderStatus.cancelled ||
        o.status == WorkOrderStatus.paid ||
        o.status == WorkOrderStatus.completed) {
      return const SizedBox.shrink();
    }
    if (o.depositDue) {
      // Záloha ešte nezaplatená → zatiaľ nenakupovať (v stave "confirmed" to
      // ukazuje samostatný box pri tlačidlách, preto tu len pre "pending").
      if (o.status != WorkOrderStatus.pending) return const SizedBox.shrink();
      return Padding(
        padding: const EdgeInsets.only(top: 10),
        child: _infoBanner(
          icon: Icons.hourglass_top_rounded,
          color: Colors.orange,
          title: 'order_wait_deposit_title'.tr(),
          text: Markets.cur('order_wait_deposit_desc'.tr(namedArgs: {
            'deposit': o.depositGross.toStringAsFixed(2)}), o.currency)));
    }
    if (!o.depositPaid) return const SizedBox.shrink();
    if (o.hasMaterialProof) {
      return Padding(
        padding: const EdgeInsets.only(top: 10),
        child: Column(children: [
          _infoBanner(
            icon: Icons.receipt_long_outlined,
            color: Colors.green,
            title: 'order_material_proof_title'.tr(),
            text: Markets.cur('order_material_proof_cr_desc'.tr(namedArgs: {
              'amount': o.materialProofAmount.toStringAsFixed(2)}), o.currency)),
          const SizedBox(height: 8),
          Row(children: [
            if (o.materialProofUrl != null)
              Expanded(child: _outlineBtn(
                label: 'order_material_proof_open'.tr(),
                color: _kPrimary,
                onTap: () => launchUrl(Uri.parse(o.materialProofUrl!),
                    mode: LaunchMode.externalApplication))),
            if (o.materialProofUrl != null) const SizedBox(width: 8),
            Expanded(child: _outlineBtn(
              label: 'order_material_change_btn'.tr(),
              color: Colors.grey.shade700,
              onTap: () => _uploadMaterialProof(o))),
          ]),
        ]));
    }
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Column(children: [
        _infoBanner(
          icon: Icons.shopping_cart_outlined,
          color: _kPrimary,
          title: 'order_material_buy_title'.tr(),
          text: Markets.cur('order_material_buy_desc'.tr(namedArgs: {
            'deposit': o.depositGross.toStringAsFixed(2)}), o.currency)),
        const SizedBox(height: 8),
        _primaryBtn(
          label: 'order_material_upload_btn'.tr(),
          icon: Icons.upload_file_rounded,
          color: _kPrimary,
          fullWidth: true,
          onTap: () => _uploadMaterialProof(o)),
      ]));
  }

  Future<void> _uploadMaterialProof(WorkOrder o) async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;
    final amountCtrl = TextEditingController(
        text: o.hasMaterialProof ? o.materialProofAmount.toStringAsFixed(2) : '');
    XFile? picked;
    bool busy = false;
    String? err;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(builder: (ctx, setS) {
        Future<void> pick(ImageSource src) async {
          try {
            final f = await ImagePicker().pickImage(
                source: src, maxWidth: 2000, imageQuality: 85);
            if (f != null) setS(() => picked = f);
          } catch (e) {
            setS(() => err = '$e');
          }
        }

        Future<void> send() async {
          final amt = double.tryParse(
              amountCtrl.text.trim().replaceAll(',', '.'));
          if (amt == null || amt <= 0) {
            setS(() => err = 'order_material_amount_err'.tr());
            return;
          }
          if (picked == null && !o.hasMaterialProof) {
            setS(() => err = 'order_material_photo_err'.tr());
            return;
          }
          setS(() { busy = true; err = null; });
          try {
            String url = o.materialProofUrl ?? '';
            if (picked != null) {
              final ref = FirebaseStorage.instance.ref(
                  'material_proofs/$uid/${o.id}_${DateTime.now().millisecondsSinceEpoch}.jpg');
              await ref.putFile(File(picked!.path),
                  SettableMetadata(contentType: 'image/jpeg'));
              url = await ref.getDownloadURL();
            }
            await WorkOrderService.submitMaterialProof(
                orderId: o.id, amount: amt, receiptUrl: url);
            if (ctx.mounted) Navigator.pop(ctx);
            if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                content: Text('order_material_saved'.tr()),
                backgroundColor: Colors.green));
          } catch (e) {
            setS(() { busy = false; err = '${'error'.tr()}: $e'; });
          }
        }

        return Container(
          padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
            child: Column(mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start, children: [
              Center(child: Container(width: 40, height: 4,
                  decoration: BoxDecoration(color: Colors.grey.shade300,
                      borderRadius: BorderRadius.circular(2)))),
              const SizedBox(height: 16),
              Text('order_material_upload_title'.tr(),
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
              const SizedBox(height: 6),
              Text(Markets.cur('order_material_upload_desc'.tr(namedArgs: {
                    'deposit': o.depositGross.toStringAsFixed(2)}), o.currency),
                  style: TextStyle(fontSize: 13, color: Colors.grey.shade600, height: 1.4)),
              const SizedBox(height: 14),
              TextField(
                controller: amountCtrl,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(
                  labelText: 'order_material_amount_label'.tr(),
                  suffixText: o.currencySymbol,
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)))),
              const SizedBox(height: 12),
              Row(children: [
                Expanded(child: OutlinedButton.icon(
                  onPressed: busy ? null : () => pick(ImageSource.camera),
                  icon: const Icon(Icons.photo_camera_outlined),
                  label: Text('order_material_camera'.tr()))),
                const SizedBox(width: 8),
                Expanded(child: OutlinedButton.icon(
                  onPressed: busy ? null : () => pick(ImageSource.gallery),
                  icon: const Icon(Icons.photo_library_outlined),
                  label: Text('order_material_gallery'.tr()))),
              ]),
              if (picked != null) ...[
                const SizedBox(height: 10),
                ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: Image.file(File(picked!.path), height: 120,
                      width: double.infinity, fit: BoxFit.cover)),
              ],
              if (err != null) ...[
                const SizedBox(height: 8),
                Text(err!, style: const TextStyle(color: Colors.red, fontSize: 12)),
              ],
              const SizedBox(height: 14),
              SizedBox(width: double.infinity, child: ElevatedButton(
                onPressed: busy ? null : send,
                style: ElevatedButton.styleFrom(
                  backgroundColor: _kPrimary, foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
                child: busy
                    ? const SizedBox(width: 20, height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                    : Text('order_material_send_btn'.tr()))),
            ])));
      }));
    // Uvoľni až po dobehnutí animácie zatvorenia (inak 'Failed assertion: _dependents.isEmpty').
    Future.delayed(const Duration(milliseconds: 600), amountCtrl.dispose);
  }

  // ── Pevná cena: box s cenou, zálohou a odmenou ─────────────────────────────
  Widget _fixedPriceBox(WorkOrder o) {
    final depStatus = switch (o.depositStatus) {
      'due'  => 'order_deposit_due'.tr(),
      'paid' => 'order_deposit_paid'.tr(),
      'refunded' => 'order_deposit_refunded'.tr(),
      'kept' => 'order_deposit_kept'.tr(),
      'partially_kept' => Markets.cur('order_deposit_partial_short'.tr(namedArgs: {
        'kept': o.depositKeptAmount.toStringAsFixed(2)}), o.currency),
      'refund_pending_decision' => 'order_deposit_decide'.tr(),
      _ => null,
    };
    return Container(
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: _kPrimary.withOpacity(0.05),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _kPrimary.withOpacity(0.2))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const Icon(Icons.lock_outline_rounded, size: 16, color: _kPrimary),
          const SizedBox(width: 6),
          Text('order_fixed_price'.tr(), style: const TextStyle(
              fontWeight: FontWeight.bold, fontSize: 12, color: _kPrimary)),
        ]),
        const SizedBox(height: 8),
        if (o.goodsPhotoUrl != null && o.goodsPhotoUrl!.isNotEmpty) ...[
          GoodsPhoto(url: o.goodsPhotoUrl!),
          const SizedBox(height: 8),
        ],
        Text('order_your_reward'.tr(namedArgs: {
              'total': (o.craftsmanFixedNet ?? 0).toStringAsFixed(2)}).replaceAll('€', o.currencySymbol), // v178
            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15,
                color: Color(0xFF1E293B))),
        if ((o.craftsmanFixedMaterial ?? 0) > 0)
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Text((o.isGoods || o.isRide)
                ? '${(o.isRental ? 'quote_rent_short' : o.isRide ? 'quote_ride_short' : 'quote_goods_short').tr()} ${(o.craftsmanFixedLabor ?? 0).toStringAsFixed(2)} ${o.currencySymbol} · ${(o.isRental ? 'quote_rent_extra_short' : o.isRide ? 'quote_ride_extra_short' : 'quote_postage_short').tr()} ${(o.craftsmanFixedMaterial ?? 0).toStringAsFixed(2)} ${o.currencySymbol}'
                : 'order_labor_material'.tr(namedArgs: {
                  'labor': (o.craftsmanFixedLabor ?? 0).toStringAsFixed(2),
                  'material': (o.craftsmanFixedMaterial ?? 0).toStringAsFixed(2)}).replaceAll('€', o.currencySymbol),
                style: TextStyle(fontSize: 12, color: Colors.grey.shade600))),
        if (depStatus != null)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Row(children: [
              Icon(Icons.savings_outlined, size: 14, color: Colors.grey.shade600),
              const SizedBox(width: 6),
              Expanded(child: Text(
                  '${'order_deposit'.tr()}: ${o.depositGross.toStringAsFixed(2)} ${o.currencySymbol} — $depStatus',
                  style: TextStyle(fontSize: 12, color: Colors.grey.shade700))),
            ])),
      ]));
  }

  // ── Kontakt na zákazníka (zapisuje server po prijatí zákazky) ──────────────
  Widget _contactBox(WorkOrder o) {
    final c = o.contactOf(true);
    final phone = (c?['phone'] as String?)?.trim();
    final email = (c?['email'] as String?)?.trim();
    if ((phone == null || phone.isEmpty) && (email == null || email.isEmpty)) {
      return const SizedBox.shrink();
    }
    Future<void> open(Uri u) async {
      if (!await launchUrl(u)) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('error'.tr())));
      }
    }
    return Container(
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.green.withOpacity(0.05),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.green.withOpacity(0.25))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('order_contact_title'.tr(), style: TextStyle(
            fontWeight: FontWeight.bold, fontSize: 12, color: Colors.green.shade800)),
        const SizedBox(height: 4),
        Text('order_contact_hint_craftsman'.tr(),
            style: TextStyle(fontSize: 11, color: Colors.grey.shade600)),
        const SizedBox(height: 8),
        Wrap(spacing: 8, runSpacing: 8, children: [
          if (phone != null && phone.isNotEmpty)
            ActionChip(
              avatar: const Icon(Icons.phone_outlined, size: 16),
              label: Text(phone),
              onPressed: () => open(Uri(scheme: 'tel', path: phone))),
          if (email != null && email.isNotEmpty)
            ActionChip(
              avatar: const Icon(Icons.mail_outline, size: 16),
              label: Text(email),
              onPressed: () => open(Uri(scheme: 'mailto', path: email))),
        ]),
      ]));
  }

  // ── Pevná cena: práca prebieha → "Práca dokončená" ─────────────────────────
  Widget _fixedInProgress(WorkOrder o) => Column(children: [
        _infoBanner(
          icon: Icons.construction_outlined,
          color: Colors.green,
          title: 'workOrders_in_progress_title'.tr(),
          text: 'order_in_progress_desc'.tr()),
        const SizedBox(height: 12),
        _primaryBtn(
          label: 'order_done_btn'.tr(),
          icon: Icons.task_alt_rounded,
          color: Colors.green,
          onTap: () => _confirmComplete(o),
          fullWidth: true),
      ]);

  // ── NOVÝ MODEL (provízia): zákazník platí priamo remeselníkovi ────────────
  String _cmMoney(WorkOrder o, double v) =>
      '${v.toStringAsFixed(2)} ${o.currencySymbol}';

  Widget? _commissionActions(WorkOrder o) {
    switch (o.status) {
      case WorkOrderStatus.confirmed:
        if (!(o.isFixed && o.depositDue)) return null;
        return Column(children: [
          _infoBanner(
            icon: Icons.savings_outlined,
            color: Colors.orange,
            title: 'cm_cr_deposit_title'.tr(),
            text: 'cm_cr_deposit_desc'.tr(namedArgs: {
              'amount': _cmMoney(o, o.depositGross) +
                  (o.isCommission && o.workVatPercent > 0 ? ' ${'price_incl_vat'.tr()}' : '')})),
          const SizedBox(height: 10),
          _primaryBtn(
            label: 'cm_cr_deposit_btn'.tr(),
            icon: Icons.check_rounded,
            color: _kPrimary,
            fullWidth: true,
            onTap: () => _cmConfirmDeposit(o)),
          const SizedBox(height: 8),
          _outlineBtn(
            label: 'order_cancel_btn'.tr(), color: Colors.red,
            fullWidth: true, onTap: () => _cancelFixed(o)),
        ]);

      case WorkOrderStatus.paymentDue:
        final amount = o.isCommission
            ? (o.isFixed ? (o.workBalanceGross ?? 0) : (o.workTotalGross ?? 0))
            : (o.isFixed ? (o.balanceGross ?? 0) : (o.calculatedTotal ?? 0));
        final claimed = o.customerClaimedPaid;
        return Column(children: [
          if (o.paymentDisputeOpen)
            _infoBanner(
              icon: Icons.admin_panel_settings_outlined,
              color: Colors.red,
              title: 'cm_problem_title'.tr(),
              text: 'cm_problem_open'.tr())
          else
            _infoBanner(
              icon: claimed ? Icons.hourglass_top_rounded : Icons.payments_outlined,
              color: claimed ? Colors.orange : _kPrimary,
              title: 'cm_cr_pay_title'.tr(),
              text: (claimed
                  ? (o.customerClaimedCash ? 'cm_cr_pay_claimed_cash' : 'cm_cr_pay_claimed')
                  : 'cm_cr_pay_desc').tr(
                  namedArgs: {'amount': _cmMoney(o, amount) +
                      (o.isCommission && o.workVatPercent > 0 ? ' ${'price_incl_vat'.tr()}' : '')})),
          const SizedBox(height: 10),
          if (!o.paymentDisputeOpen)
            _primaryBtn(
              label: 'cm_cr_pay_btn'.tr(),
              icon: Icons.check_circle_outline,
              color: Colors.green,
              fullWidth: true,
              onTap: () => _cmConfirmPayment(o)),
          if (!o.paymentDisputeOpen) const SizedBox(height: 8),
          if (!o.paymentDisputeOpen)
            _outlineBtn(
              label: 'cm_problem_btn'.tr(), color: Colors.red,
              fullWidth: true, onTap: () => _cmReportProblem(o)),
        ]);

      default:
        return null;
    }
  }

  /// Prijatie zákazky s poplatkom: najprv ukáže výšku poplatku, potom prijme.
  /// Firma / SZČO: poplatok ide do týždennej faktúry. Súkromná osoba: platí
  /// kartou hneď (Stripe PaymentSheet rieši WorkOrderService.confirm).
  Future<void> _acceptWithFee(WorkOrder o) async {
    try {
      final p = await WorkOrderService.feePreview(o.id);
      if (p.fee > 0) {
        final sym = Markets.symbolOfCurrency(p.currency); // v195zh
        final amount = p.payByCard ? p.gross : p.fee;
        final txt = '${amount.toStringAsFixed(2)} $sym';
        final ok = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: Text('fee_accept_title'.tr()),
            content: Text((p.payByCard
                    ? 'fee_accept_body_card'
                    : 'fee_accept_body')
                .tr(args: [txt])),
            actions: [
              TextButton(
                  onPressed: () => Navigator.pop(ctx, false),
                  child: Text('cancel'.tr())),
              ElevatedButton(
                  onPressed: () => Navigator.pop(ctx, true),
                  child: Text((p.payByCard
                          ? 'fee_accept_pay'
                          : 'fee_accept_confirm')
                      .tr())),
            ],
          ),
        );
        if (ok != true) return;
      }
      await WorkOrderService.confirm(o.id);
    } catch (e) {
      final m = e.toString();
      if (m.contains('PRIVATE_LIMIT_REACHED')) {
        _cmSnack('private_limit_reached'.tr(), error: true);
      } else if (m.contains('CRAFTSMAN_BLOCKED')) {
        _cmSnack('cm_inv_blocked_desc'.tr(), error: true);
      } else {
        _cmSnack('${'error'.tr()}: $e', error: true);
      }
    }
  }

  void _cmSnack(String text, {bool error = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(text),
        backgroundColor: error ? Colors.red : Colors.green));
  }

  // v49-cash: remeselník potvrdí, ako platbu prijal
  Future<String?> _cmPickMethod(String title, String text) {
    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Text(text),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx),
              child: Text('cancel'.tr())),
          TextButton(onPressed: () => Navigator.pop(ctx, 'transfer'),
              child: Text('cm_cr_method_transfer'.tr())),
          TextButton(onPressed: () => Navigator.pop(ctx, 'cash'),
              child: Text('cm_cr_method_cash'.tr())),
        ]));
  }

  Future<bool> _cmAsk(String title, String text) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Text(text),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false),
              child: Text('cancel'.tr())),
          TextButton(onPressed: () => Navigator.pop(ctx, true),
              child: Text('cm_confirm'.tr())),
        ]));
    return ok == true;
  }

  Future<void> _cmConfirmDeposit(WorkOrder o) async {
    final method = await _cmPickMethod('cm_cr_deposit_btn'.tr(),
        'cm_cr_deposit_confirm'.tr(
            namedArgs: {'amount': _cmMoney(o, o.depositGross)}) +
        '\n\n' + 'cm_cr_method_title'.tr());
    if (method == null) return;
    try {
      await WorkOrderService.confirmDepositReceived(o.id, method: method);
      _cmSnack('cm_deposit_confirmed'.tr());
    } catch (e) {
      _cmSnack('${'error'.tr()}: $e', error: true);
    }
  }

  Future<void> _cmConfirmPayment(WorkOrder o) async {
    final method = await _cmPickMethod('cm_cr_pay_confirm_title'.tr(),
        'cm_cr_pay_confirm_desc'.tr() + '\n\n' + 'cm_cr_method_title'.tr());
    if (method == null) return;
    try {
      await WorkOrderService.confirmPaymentReceived(o.id, method: method);
    } catch (e) {
      _cmSnack('${'error'.tr()}: $e', error: true);
    }
  }

  Future<void> _cmReportProblem(WorkOrder o) async {
    final ctrl = TextEditingController();
    final send = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('cm_problem_title'.tr()),
        content: TextField(
          controller: ctrl, maxLines: 4, maxLength: 600,
          decoration: InputDecoration(hintText: 'cm_problem_hint'.tr())),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false),
              child: Text('cancel'.tr())),
          TextButton(onPressed: () => Navigator.pop(ctx, true),
              child: Text('cm_problem_send'.tr())),
        ]));
    final text = ctrl.text.trim();
    // Uvoľni až po dobehnutí animácie zatvorenia (inak 'Failed assertion: _dependents.isEmpty').
    Future.delayed(const Duration(milliseconds: 600), ctrl.dispose);
    if (send != true || text.length < 5) return;
    try {
      await WorkOrderService.reportPaymentProblem(o.id, text);
      _cmSnack('cm_problem_sent'.tr());
    } catch (e) {
      _cmSnack('${'error'.tr()}: $e', error: true);
    }
  }

  Future<void> _cancelFixed(WorkOrder o) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('order_cancel_title'.tr()),
        content: Text(o.depositPaid
            ? 'order_cancel_craftsman_paid_desc'.tr()
            : 'order_cancel_desc'.tr()),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false),
              child: Text('cancel'.tr())),
          TextButton(onPressed: () => Navigator.pop(ctx, true),
              child: Text('order_cancel_confirm'.tr(),
                  style: const TextStyle(color: Colors.red))),
        ]));
    if (ok != true) return;
    try {
      final zwR = await OrderChanges.pickReason(context, isCraftsman: true); // zw
      if (zwR == null) return;
      await WorkOrderService.cancel(o.id, reason: zwR.note, reasonCode: zwR.code);
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('${'error'.tr()}: $e'), backgroundColor: Colors.red));
    }
  }

  // ── Tovar: "odovzdané / odoslané" (od tohto momentu sa už nedá zrušiť) ────
  Future<void> _goodsHandover(WorkOrder o) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text((o.isRental ? 'rent_handover_btn' : 'goods_handover_btn').tr()),
        content: Text((o.isRental ? 'rent_handover_confirm' : 'goods_handover_confirm').tr()),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false),
              child: Text('cancel'.tr())),
          TextButton(onPressed: () => Navigator.pop(ctx, true),
              child: Text('confirm'.tr())),
        ]));
    if (ok != true) return;
    try {
      if (o.status == WorkOrderStatus.confirmed) {
        await WorkOrderService.startWork(o.id);
      }
      await WorkOrderService.completeFixed(o.id);
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('${'error'.tr()}: $e'), backgroundColor: Colors.red));
    }
  }

  Widget _goodsInProgress(WorkOrder o) => Column(children: [
        _infoBanner(
          icon: Icons.local_shipping_outlined,
          color: Colors.green,
          title: 'goods_progress_title'.tr(),
          text: (o.isRental ? 'rent_progress_desc' : 'goods_progress_desc').tr()),
        const SizedBox(height: 12),
        _primaryBtn(
          label: (o.isRental ? 'rent_handover_btn' : 'goods_handover_btn').tr(),
          icon: Icons.local_shipping_outlined,
          color: Colors.green,
          onTap: () => _goodsHandover(o),
          fullWidth: true),
      ]);

  Future<void> _confirmComplete(WorkOrder o) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('order_done_confirm_title'.tr()),
        content: Text('order_done_confirm_desc'.tr()),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false),
              child: Text('cancel'.tr())),
          TextButton(onPressed: () => Navigator.pop(ctx, true),
              child: Text('confirm'.tr())),
        ]));
    if (ok != true) return;
    try {
      await WorkOrderService.completeFixed(o.id);
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('${'error'.tr()}: $e'), backgroundColor: Colors.red));
    }
  }

  // ── Zrušená zákazka: záloha ────────────────────────────────────────────────
  Widget _cancelledDepositBox(WorkOrder o) {
    if (!o.isFixed) return const SizedBox.shrink();
    if (o.depositNeedsDecision) {
      Future<void> decide(bool refund) async {
        try {
          await WorkOrderService.decideDepositRefund(o.id, refund: refund);
        } catch (e) {
          if (mounted) ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text('${'error'.tr()}: $e'), backgroundColor: Colors.red));
        }
      }
      return Column(children: [
        _infoBanner(
          icon: Icons.savings_outlined,
          color: Colors.orange,
          title: 'order_deposit_decide_title'.tr(),
          text: Markets.cur('order_deposit_decide_desc'.tr(namedArgs: {
            'deposit': o.depositGross.toStringAsFixed(2)}), o.currency)),
        const SizedBox(height: 10),
        _primaryBtn(
          label: 'order_deposit_refund_btn'.tr(),
          icon: Icons.undo_rounded,
          color: _kPrimary,
          fullWidth: true,
          onTap: () => decide(true)),
        const SizedBox(height: 8),
        _outlineBtn(
          label: 'order_deposit_keep_btn'.tr(),
          color: Colors.red,
          fullWidth: true,
          onTap: () => decide(false)),
      ]);
    }
    final text = switch (o.depositStatus) {
      'refunded' => 'order_deposit_refunded_info'.tr(),
      'kept' => 'order_deposit_kept_info'.tr(),
      'partially_kept' => Markets.cur('order_deposit_partial_info'.tr(namedArgs: {
        'kept': o.depositKeptAmount.toStringAsFixed(2),
        'refund': o.depositRefundAmount.toStringAsFixed(2)}), o.currency),
      'refund_failed' => 'order_deposit_failed_info'.tr(),
      _ => null,
    };
    if (text == null) return const SizedBox.shrink();
    return _statusBox(
      icon: Icons.savings_outlined,
      color: Colors.grey,
      title: 'order_deposit'.tr(),
      text: text,
      showSupport: o.depositStatus == 'refund_failed');
  }

  // ── Info banner ────────────────────────────────────────────────────────────
  Widget _infoBanner({
    required IconData icon,
    required Color color,
    required String title,
    required String text,
  }) =>
      Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: color.withOpacity(0.06),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: color.withOpacity(0.2))),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: color.withOpacity(0.12),
              borderRadius: BorderRadius.circular(8)),
            child: Icon(icon, size: 16, color: color)),
          const SizedBox(width: 10),
          Expanded(child: Column(
              crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: TextStyle(fontWeight: FontWeight.bold,
                fontSize: 13, color: color)),
            const SizedBox(height: 4),
            Text(text, style: TextStyle(fontSize: 12,
                color: Colors.grey.shade600, height: 1.5)),
          ])),
        ]));

  // ── Status box ─────────────────────────────────────────────────────────────
  Widget _statusBox({
    required IconData icon,
    required Color color,
    required String title,
    required String text,
    required bool showSupport,
  }) =>
      Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: color.withOpacity(0.05),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: color.withOpacity(0.2))),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: color.withOpacity(0.12),
                borderRadius: BorderRadius.circular(8)),
              child: Icon(icon, size: 16, color: color)),
            const SizedBox(width: 10),
            Expanded(child: Text(title, style: TextStyle(
                fontWeight: FontWeight.bold, fontSize: 13, color: color))),
          ]),
          const SizedBox(height: 8),
          Text(text, style: TextStyle(fontSize: 12,
              color: Colors.grey.shade600, height: 1.5)),
          if (showSupport) ...[
            const SizedBox(height: 12),
            _supportContactBox(),
          ],
        ]));

  // ── Tlačidlá ───────────────────────────────────────────────────────────────
  Widget _primaryBtn({
    required String label,
    required IconData icon,
    required Color color,
    required VoidCallback onTap,
    bool fullWidth = false,
  }) {
    final btn = GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [color, color.withOpacity(0.85)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight),
          borderRadius: BorderRadius.circular(12),
          boxShadow: [BoxShadow(
            color: color.withOpacity(0.3),
            blurRadius: 8, offset: const Offset(0, 3))]),
        child: Row(mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: fullWidth ? MainAxisSize.max : MainAxisSize.min,
            children: [
          Icon(icon, size: 16, color: Colors.white),
          const SizedBox(width: 8),
          Text(label, style: const TextStyle(
              color: Colors.white, fontWeight: FontWeight.bold,
              fontSize: 14)),
        ])));
    return fullWidth ? SizedBox(width: double.infinity, child: btn) : btn;
  }

  Widget _outlineBtn({
    required String label,
    required Color color,
    required VoidCallback onTap,
    bool fullWidth = false,
  }) {
    final btn = GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
        decoration: BoxDecoration(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: color, width: 1.5)),
        child: Center(child: Text(label, style: TextStyle(
            color: color, fontWeight: FontWeight.bold, fontSize: 14)))));
    return fullWidth ? SizedBox(width: double.infinity, child: btn) : btn;
  }

  // ── Info chip ──────────────────────────────────────────────────────────────
  Widget _infoChip(IconData icon, String text, Color bg, Color fg) =>
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: bg, borderRadius: BorderRadius.circular(20)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 13, color: fg),
          const SizedBox(width: 6),
          Text(text, style: TextStyle(
              fontSize: 13, color: fg, fontWeight: FontWeight.w600)),
        ]));

  // ── Viacdňová zákazka: zoznam dní s vlastným mini-cyklom ───────────────────
  Widget _buildDailyLogsSection(WorkOrder o) {
    final days = o.sortedDailyLogs;
    final approvedCount = o.approvedDaysCount;

    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      _infoBanner(
        icon: Icons.event_repeat_outlined,
        color: Colors.green,
        title: 'workOrders_multiday_title'.tr(
            namedArgs: {'approved': '$approvedCount', 'total': '${days.length}'}),
        text: 'workOrders_multiday_desc'.tr()),
      const SizedBox(height: 12),
      ...days.map((entry) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: _dailyLogRow(o, entry.key, entry.value))),
    ]);
  }

  Widget _dailyLogRow(WorkOrder o, String dateKey, DailyLog log) {
    final day = DateTime.parse(dateKey);
    final dateLabel = DateFormat('EEE d. MMM').format(day);

    late final IconData icon;
    late final Color color;
    late final String title;
    Widget? extra;

    switch (log.status) {
      case DailyLogStatus.notLogged:
        icon = Icons.timer_outlined; color = Colors.grey.shade600;
        title = 'workOrders_day_not_logged'.tr();
        extra = _primaryBtn(
          label: 'workOrders_log_hours'.tr(),
          icon: Icons.timer_outlined,
          color: Colors.green,
          fullWidth: true,
          onTap: () => _showLogDailyHoursDialog(o, day));
        break;
      case DailyLogStatus.logged:
        icon = Icons.hourglass_top_rounded; color = Colors.orange;
        title = 'workOrders_day_logged'.tr(namedArgs: {
          'hours': log.hours?.toStringAsFixed(1) ?? '?'});
        break;
      case DailyLogStatus.approved:
        icon = Icons.check_circle_rounded; color = Colors.green;
        title = 'workOrders_day_approved'.tr(namedArgs: {
          'hours': log.hours?.toStringAsFixed(1) ?? '?'});
        break;
      case DailyLogStatus.reworkRequested:
        icon = Icons.refresh_rounded; color = Colors.orange.shade800;
        title = 'workOrders_day_rework'.tr();
        extra = Column(children: [
          if (log.reworkNote != null && log.reworkNote!.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text('„${log.reworkNote}"', style: TextStyle(
                  fontSize: 12, color: Colors.grey.shade700,
                  fontStyle: FontStyle.italic))),
          _primaryBtn(
            label: 'workOrders_rework_btn'.tr(),
            icon: Icons.edit_rounded,
            color: _kPrimary,
            fullWidth: true,
            onTap: () => _showLogDailyHoursDialog(o, day, isRework: true)),
          const SizedBox(height: 8),
          _outlineBtn(
            label: 'workOrders_insist_btn'.tr(),
            color: Colors.red,
            fullWidth: true,
            onTap: () => _showInsistDailyDialog(o, day, log)),
        ]);
        break;
      case DailyLogStatus.craftsmanInsisting:
        icon = Icons.hourglass_empty_rounded; color = Colors.red;
        title = 'workOrders_day_insisting'.tr();
        break;
      case DailyLogStatus.disputed:
        icon = Icons.admin_panel_settings_outlined; color = Colors.red.shade700;
        title = 'workOrders_day_disputed'.tr();
        break;
    }

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withOpacity(0.05),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withOpacity(0.2))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: color.withOpacity(0.12),
              borderRadius: BorderRadius.circular(8)),
            child: Icon(icon, size: 15, color: color)),
          const SizedBox(width: 10),
          Expanded(child: Column(
              crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(dateLabel, style: TextStyle(fontSize: 11,
                color: Colors.grey.shade500, fontWeight: FontWeight.w600)),
            Text(title, style: TextStyle(fontSize: 13,
                fontWeight: FontWeight.bold, color: color)),
          ])),
        ]),
        if (extra != null) ...[const SizedBox(height: 10), extra],
      ]));
  }

  // ── Dialog: zadaj hodiny za jeden deň (viacdňová zákazka) ──────────────────
  Future<void> _showLogDailyHoursDialog(WorkOrder o, DateTime day,
      {bool isRework = false}) async {
    if (!await BillingProfileScreen.ensureReady(context, 'craftsman')) return;
    if (!mounted) return;
    final key = WorkOrderService.dateKeyFor(day);
    final existing = o.dailyLogs[key];
    // Denný strop je pevné, rozumné číslo (16h) — netreba ho škálovať
    // podľa dĺžky celej zákazky, keďže sa teraz zadáva vždy len za
    // JEDEN konkrétny deň, nie za celý rozsah naraz.
    // Minimum je 0 (nie 0.5) — pri viacdňovej zákazke musí byť možné
    // zadať aj 0 hodín, napr. keď sa zákazka skráti alebo sa v daný deň
    // vôbec nepracovalo. Pri jednodňovej zákazke (_showLogHoursDialog
    // nižšie) minimum 0,5 ostáva, keďže tam 0 hodín nedáva zmysel —
    // taká zákazka by fakticky vôbec neprebehla.
    double hours = existing?.hours ?? 8.0;
    final noteController = TextEditingController(
        text: isRework ? existing?.craftsmanNote ?? '' : '');
    final rate = o.netHourlyRate ?? _myHourlyRate ?? 0;
    final dateLabel = DateFormat('EEEE d. MMM').format(day);

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setBS) => Container(
          padding: EdgeInsets.only(
              bottom: MediaQuery.of(ctx).viewInsets.bottom),
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
          child: SingleChildScrollView(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Container(margin: const EdgeInsets.only(top: 8, bottom: 20),
                    width: 40, height: 4,
                    decoration: BoxDecoration(
                        color: Colors.grey.shade300,
                        borderRadius: BorderRadius.circular(2))),

                Text(
                  isRework
                      ? 'workOrders_rework_btn'.tr()
                      : 'workOrders_log_hours_dialog_title'.tr(),
                  style: const TextStyle(fontSize: 20,
                      fontWeight: FontWeight.bold)),
                const SizedBox(height: 4),
                Text(dateLabel, style: TextStyle(fontSize: 13,
                    color: Colors.grey.shade500)),

                if (isRework && existing?.reworkNote != null) ...[
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.orange.shade50,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: Colors.orange.shade200)),
                    child: Row(children: [
                      Icon(Icons.chat_bubble_outline,
                          size: 14, color: Colors.orange.shade700),
                      const SizedBox(width: 8),
                      Expanded(child: Text('„${existing!.reworkNote}"',
                          style: TextStyle(fontSize: 12,
                              color: Colors.orange.shade800,
                              fontStyle: FontStyle.italic))),
                    ])),
                ],
                const SizedBox(height: 24),

                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [_kDeep, _kPrimary],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight),
                    borderRadius: BorderRadius.circular(16)),
                  child: Column(children: [
                    Text('workOrders_hours_label'.tr(namedArgs: {'hours': hours.toStringAsFixed(1)}),
                        style: const TextStyle(color: Colors.white70,
                            fontSize: 14)),
                    Text('${(hours * rate).toStringAsFixed(2)} ${o.currencySymbol}',
                        style: const TextStyle(color: Colors.white,
                            fontSize: 32, fontWeight: FontWeight.bold)),
                    Text('${rate.toStringAsFixed(0)} ${o.currencySymbol}/h',
                        style: const TextStyle(color: Colors.white54,
                            fontSize: 12)),
                  ])),
                const SizedBox(height: 20),

                Row(children: [
                  _stepperBtn(Icons.remove_rounded,
                      hours > 0
                          ? () => setBS(() =>
                              hours = (hours - 0.5).clamp(0, 16))
                          : null),
                  Expanded(child: Slider(
                      value: hours, min: 0, max: 16, divisions: 32,
                      activeColor: _kPrimary,
                      onChanged: (v) => setBS(() => hours = v))),
                  _stepperBtn(Icons.add_rounded,
                      hours < 16
                          ? () => setBS(() =>
                              hours = (hours + 0.5).clamp(0, 16))
                          : null),
                ]),
                const SizedBox(height: 12),

                TextField(
                  controller: noteController,
                  decoration: InputDecoration(
                    hintText: isRework ? 'workOrders_rework_note_hint'.tr() : 'workOrders_hours_note_hint'.tr(),
                    filled: true, fillColor: Colors.grey.shade50,
                    border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(
                            color: Colors.grey.shade200)),
                    enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(
                            color: Colors.grey.shade200)),
                    focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(
                            color: _kPrimary, width: 2)))),
                const SizedBox(height: 16),

                SizedBox(width: double.infinity, child: _primaryBtn(
                  label: isRework ? 'workOrders_hours_send_rework'.tr() : 'workOrders_confirm_hours_btn'.tr(),
                  icon: Icons.send_rounded,
                  color: _kPrimary,
                  fullWidth: true,
                  onTap: () async {
                    Navigator.pop(ctx);
                    await WorkOrderService.logDailyHours(
                      orderId: o.id, day: day, hours: hours,
                      hourlyRate: o.isCommission ? rate : rate * 1.1,
                      note: noteController.text.trim().isEmpty
                          ? null : noteController.text.trim());
                    if (mounted) ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                            content: Text(isRework ? 'workOrders_hours_rework_snack'.tr() : 'workOrders_hours_snack2'.tr()),
                            backgroundColor: Colors.green));
                  })),
              ]),
            ),
          ))));
  }

  // ── Dialog: trvám na hodinách za jeden deň (viacdňová zákazka) ─────────────
  Future<void> _showInsistDailyDialog(
      WorkOrder o, DateTime day, DailyLog log) async {
    final ctrl = TextEditingController();
    final dateLabel = DateFormat('EEEE d. MMM').format(day);
    final netTotal = (log.hours != null && o.netHourlyRate != null)
        ? log.hours! * o.netHourlyRate! : null;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => Dialog(
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20)),
        insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
        child: ConstrainedBox(
          constraints: BoxConstraints(
              maxHeight: MediaQuery.of(ctx).size.height * 0.85),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: Colors.red.shade50,
                    borderRadius: BorderRadius.circular(10)),
                  child: Icon(Icons.gavel_outlined,
                      color: Colors.red.shade600, size: 22)),
                const SizedBox(width: 12),
                Expanded(child: Text('workOrders_insist_title'.tr(),
                    style: TextStyle(fontSize: 18,
                        fontWeight: FontWeight.bold))),
              ]),
              const SizedBox(height: 4),
              Text(dateLabel, style: TextStyle(fontSize: 13,
                  color: Colors.grey.shade500)),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: _kBg,
                  borderRadius: BorderRadius.circular(12)),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('workOrders_insist_hours_label'.tr(),
                      style: TextStyle(fontSize: 12,
                          color: Colors.grey.shade500)),
                  Text(
                    Markets.cur('workOrders_hours_reward'.tr(args: [
                      log.hours?.toStringAsFixed(1) ?? '?',
                      netTotal?.toStringAsFixed(2) ?? '?']), o.currency),
                    style: const TextStyle(fontSize: 18,
                        fontWeight: FontWeight.bold, color: _kPrimary)),
                ])),
              const SizedBox(height: 12),
              Text('workOrders_insist_escalate_desc'.tr(),
                style: TextStyle(fontSize: 13,
                    color: Colors.grey.shade600, height: 1.5)),
              const SizedBox(height: 14),
              TextField(
                controller: ctrl, maxLines: 3,
                decoration: InputDecoration(
                  hintText: 'workOrders_insist_reason_hint'.tr(),
                  filled: true, fillColor: Colors.grey.shade50,
                  border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(color: Colors.grey.shade200)),
                  enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(color: Colors.grey.shade200)),
                  focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(
                          color: _kPrimary, width: 2)))),
              const SizedBox(height: 12),
              _supportContactBox(),
              const SizedBox(height: 20),
              Row(children: [
                Expanded(child: TextButton(
                  onPressed: () => Navigator.pop(ctx, false),
                  child: Text('cancel'.tr()))),
                const SizedBox(width: 8),
                Expanded(child: _primaryBtn(
                  label: 'workOrders_pending_confirm'.tr(),
                  icon: Icons.gavel_outlined,
                  color: Colors.red,
                  onTap: () => Navigator.pop(ctx, true))),
              ]),
            ]),
          ),
        )));

    if (confirmed == true && mounted) {
      if (ctrl.text.trim().isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('workOrders_insist_reason_required'.tr()),
                backgroundColor: Colors.orange));
        return;
      }
      await WorkOrderService.insistOnDailyHours(
          orderId: o.id, day: day, reason: ctrl.text.trim());
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
              content: Text('workOrders_insist_snack'.tr()),
              backgroundColor: Colors.orange));
    }
  }

  // ── Dialog: zadaj hodiny ───────────────────────────────────────────────────
  Future<void> _showLogHoursDialog(WorkOrder o,
      {bool isRework = false}) async {
    if (!await BillingProfileScreen.ensureReady(context, 'craftsman')) return;
    if (!mounted) return;
    double hours = o.loggedHours ?? o.estimatedHours.toDouble();
    final noteController = TextEditingController(
        text: isRework ? o.craftsmanNote ?? '' : '');
    // NET sadzba remeselníka (bez 10% poplatku)
    final rate = o.netHourlyRate ?? _myHourlyRate ?? 0;

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setBS) => Container(
          padding: EdgeInsets.only(
              bottom: MediaQuery.of(ctx).viewInsets.bottom),
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
          child: SingleChildScrollView(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                // Handle
                Container(margin: const EdgeInsets.only(top: 8, bottom: 20),
                    width: 40, height: 4,
                    decoration: BoxDecoration(
                        color: Colors.grey.shade300,
                        borderRadius: BorderRadius.circular(2))),

                Text(isRework ? 'workOrders_rework_btn'.tr() : 'workOrders_log_hours_dialog_title'.tr(),
                    style: const TextStyle(fontSize: 20,
                        fontWeight: FontWeight.bold)),

                if (isRework && o.reworkNote != null) ...[
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.orange.shade50,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: Colors.orange.shade200)),
                    child: Row(children: [
                      Icon(Icons.chat_bubble_outline,
                          size: 14, color: Colors.orange.shade700),
                      const SizedBox(width: 8),
                      Expanded(child: Text('„${o.reworkNote}"',
                          style: TextStyle(fontSize: 12,
                              color: Colors.orange.shade800,
                              fontStyle: FontStyle.italic))),
                    ])),
                ],
                const SizedBox(height: 24),

                // Suma display
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [_kDeep, _kPrimary],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight),
                    borderRadius: BorderRadius.circular(16)),
                  child: Column(children: [
                    Text('workOrders_hours_label'.tr(namedArgs: {'hours': hours.toStringAsFixed(1)}),
                        style: const TextStyle(color: Colors.white70,
                            fontSize: 14)),
                    Text('${(hours * rate).toStringAsFixed(2)} ${o.currencySymbol}',
                        style: const TextStyle(color: Colors.white,
                            fontSize: 32, fontWeight: FontWeight.bold)),
                    Text('${rate.toStringAsFixed(0)} ${o.currencySymbol}/h',
                        style: const TextStyle(color: Colors.white54,
                            fontSize: 12)),
                  ])),
                const SizedBox(height: 20),

                // Stepper
                Row(children: [
                  _stepperBtn(Icons.remove_rounded,
                      hours > 0.5
                          ? () => setBS(() =>
                              hours = (hours - 0.5).clamp(0.5, 24))
                          : null),
                  Expanded(child: Slider(
                      value: hours, min: 0.5, max: 24, divisions: 47,
                      activeColor: _kPrimary,
                      onChanged: (v) => setBS(() => hours = v))),
                  _stepperBtn(Icons.add_rounded,
                      hours < 24
                          ? () => setBS(() =>
                              hours = (hours + 0.5).clamp(0.5, 24))
                          : null),
                ]),
                const SizedBox(height: 12),

                TextField(
                  controller: noteController,
                  decoration: InputDecoration(
                    hintText: isRework ? 'workOrders_rework_note_hint'.tr() : 'workOrders_hours_note_hint'.tr(),
                    filled: true, fillColor: Colors.grey.shade50,
                    border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(
                            color: Colors.grey.shade200)),
                    enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(
                            color: Colors.grey.shade200)),
                    focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(
                            color: _kPrimary, width: 2)))),
                const SizedBox(height: 16),

                SizedBox(width: double.infinity, child: _primaryBtn(
                  label: isRework ? 'workOrders_hours_send_rework'.tr() : 'workOrders_confirm_hours_btn'.tr(),
                  icon: Icons.send_rounded,
                  color: _kPrimary,
                  fullWidth: true,
                  onTap: () async {
                    Navigator.pop(ctx);
                    await WorkOrderService.logHours(
                      id: o.id, hours: hours,
                      hourlyRate: o.isCommission ? rate : rate * 1.1,
                      note: noteController.text.trim().isEmpty
                          ? null : noteController.text.trim());
                    if (mounted) ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                            content: Text(isRework ? 'workOrders_hours_rework_snack'.tr() : 'workOrders_hours_snack2'.tr()),
                            backgroundColor: Colors.green));
                  })),
              ]),
            ),
          ))));
  }

  // ── Dialog: trvám na hodinách ──────────────────────────────────────────────
  Future<void> _showInsistDialog(WorkOrder o) async {
    final ctrl = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => Dialog(
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20)),
        insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
        child: ConstrainedBox(
          constraints: BoxConstraints(
              maxHeight: MediaQuery.of(ctx).size.height * 0.85),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: Colors.red.shade50,
                    borderRadius: BorderRadius.circular(10)),
                  child: Icon(Icons.gavel_outlined,
                      color: Colors.red.shade600, size: 22)),
                const SizedBox(width: 12),
                Expanded(child: Text('workOrders_insist_title'.tr(),
                    style: TextStyle(fontSize: 18,
                        fontWeight: FontWeight.bold))),
              ]),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: _kBg,
                  borderRadius: BorderRadius.circular(12)),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('workOrders_insist_hours_label'.tr(),
                      style: TextStyle(fontSize: 12,
                          color: Colors.grey.shade500)),
                  Text(
                    Markets.cur('workOrders_hours_reward'.tr(args: [
                      o.loggedHours?.toStringAsFixed(1) ?? '?',
                      o.netTotal?.toStringAsFixed(2) ?? '?']), o.currency),
                    style: const TextStyle(fontSize: 18,
                        fontWeight: FontWeight.bold, color: _kPrimary)),
                ])),
              const SizedBox(height: 12),
              Text('workOrders_insist_escalate_desc'.tr(),
                style: TextStyle(fontSize: 13,
                    color: Colors.grey.shade600, height: 1.5)),
              const SizedBox(height: 14),
              TextField(
                controller: ctrl, maxLines: 3,
                decoration: InputDecoration(
                  hintText: 'workOrders_insist_reason_hint'.tr(),
                  filled: true, fillColor: Colors.grey.shade50,
                  border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(color: Colors.grey.shade200)),
                  enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(color: Colors.grey.shade200)),
                  focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(
                          color: _kPrimary, width: 2)))),
              const SizedBox(height: 12),
              _supportContactBox(),
              const SizedBox(height: 20),
              Row(children: [
                Expanded(child: TextButton(
                  onPressed: () => Navigator.pop(ctx, false),
                  child: Text('cancel'.tr()))),
                const SizedBox(width: 8),
                Expanded(child: _primaryBtn(
                  label: 'workOrders_pending_confirm'.tr(),
                  icon: Icons.gavel_outlined,
                  color: Colors.red,
                  onTap: () => Navigator.pop(ctx, true))),
              ]),
            ]),
          ),
        )));

    if (confirmed == true && mounted) {
      if (ctrl.text.trim().isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('workOrders_insist_reason_required'.tr()),
                backgroundColor: Colors.orange));
        return;
      }
      await WorkOrderService.insistOnHours(o.id, ctrl.text.trim());
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
              content: Text(
                  'workOrders_insist_snack'.tr()),
              backgroundColor: Colors.orange));
    }
  }

  // ── Pomocné widgety ────────────────────────────────────────────────────────
  Widget _stepperBtn(IconData icon, VoidCallback? onTap) =>
      GestureDetector(
        onTap: onTap,
        child: Container(
          width: 36, height: 36,
          decoration: BoxDecoration(
            color: onTap != null
                ? _kPrimary.withOpacity(0.1) : Colors.grey.shade100,
            shape: BoxShape.circle),
          child: Icon(icon, size: 18,
              color: onTap != null
                  ? _kPrimary : Colors.grey.shade300)));

  Widget _supportContactBox() => Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: Colors.grey.shade50,
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: Colors.grey.shade200)),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('workOrders_support'.tr(),
          style: TextStyle(fontSize: 11, color: Colors.grey.shade500,
              fontWeight: FontWeight.w600)),
      const SizedBox(height: 6),
      Row(children: [
        Icon(Icons.email_outlined, size: 14, color: _kPrimary),
        const SizedBox(width: 6),
        Text(_kSupportEmail, style: const TextStyle(
            fontSize: 12, fontWeight: FontWeight.w600, color: _kPrimary)),
      ]),
      const SizedBox(height: 4),
      Row(children: [
        Icon(Icons.phone_outlined, size: 14, color: _kPrimary),
        const SizedBox(width: 6),
        Text(_kSupportPhone, style: const TextStyle(
            fontSize: 12, fontWeight: FontWeight.w600, color: _kPrimary)),
      ]),
    ]));

  Widget _row(IconData icon, String text, {int maxLines = 1}) => Padding(
    padding: const EdgeInsets.only(bottom: 4),
    child: Row(children: [
      Icon(icon, size: 14, color: Colors.grey.shade400),
      const SizedBox(width: 6),
      Expanded(child: Text(text, maxLines: maxLines,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(fontSize: 13, color: Colors.grey.shade600))),
    ]));

  // ── Status konfigurácia ────────────────────────────────────────────────────
  _StatusCfg _statusConfig(WorkOrderStatus status) {
    return switch (status) {
      WorkOrderStatus.pending =>
        _StatusCfg(Colors.orange, Icons.schedule_rounded, 'status_pending'.tr()),
      WorkOrderStatus.confirmed =>
        _StatusCfg(_kPrimary, Icons.check_rounded, 'calendar_confirmed_label'.tr()),
      WorkOrderStatus.inProgress =>
        _StatusCfg(Colors.purple, Icons.construction_rounded, 'status_in_progress'.tr()),
      WorkOrderStatus.hoursLogged =>
        _StatusCfg(Colors.teal, Icons.timer_rounded, 'workOrders_tab_hours'.tr()),
      WorkOrderStatus.daysApproved =>
        _StatusCfg(Colors.teal, Icons.check_circle_rounded, 'hoursApproved_title'.tr()),
      WorkOrderStatus.hoursApproved =>
        _StatusCfg(Colors.teal, Icons.check_circle_rounded, 'workOrders_hours_approved_badge'.tr()),
      WorkOrderStatus.reworkRequested =>
        _StatusCfg(Colors.orange, Icons.refresh_rounded, 'status_rework'.tr()),
      WorkOrderStatus.craftsmanInsisting =>
        _StatusCfg(Colors.red, Icons.gavel_rounded, 'status_insisting'.tr()),
      WorkOrderStatus.disputed =>
        _StatusCfg(Colors.red.shade700, Icons.admin_panel_settings_outlined, 'status_disputed'.tr()),
      WorkOrderStatus.paymentDue =>
        _StatusCfg(Colors.indigo, Icons.payment_outlined, 'status_payment_due'.tr()),
      WorkOrderStatus.paid =>
        _StatusCfg(Colors.green, Icons.check_circle_rounded, 'status_paid'.tr()),
      WorkOrderStatus.completed =>
        _StatusCfg(Colors.green, Icons.verified_rounded, 'status_completed'.tr()),
      WorkOrderStatus.cancelled =>
        _StatusCfg(Colors.grey, Icons.cancel_outlined, 'status_cancelled'.tr()),
    };
  }
}

class _StatusCfg {
  final Color color;
  final IconData icon;
  final String label;
  const _StatusCfg(this.color, this.icon, this.label);
}

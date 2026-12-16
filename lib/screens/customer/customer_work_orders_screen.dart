// lib/screens/customer/customer_work_orders_screen.dart

import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:easy_localization/easy_localization.dart';
import '../../utils/markets.dart'; // v195zh
import 'package:intl/intl.dart';
import '../../models/work_order.dart';
import 'broadcast_request_screen.dart';
import '../../widgets/goods_photo.dart';
import '../../widgets/order_changes.dart'; // zw
import '../../models/weekly_invoice.dart';
import '../../services/work_order_service.dart';
import '../../services/weekly_invoice_service.dart';
import 'work_order_payment_screen.dart';
import 'weekly_invoice_screen.dart';
import '../review_screen.dart';
import '../chat_screen.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:flutter/services.dart';

const _kPrimary = Color(0xFF2563EB);
const _kDeep    = Color(0xFF1E40AF);
const _kAccent  = Color(0xFF60A5FA);
const _kBg      = Color(0xFFF0F4FF);

const _kSupportEmail = 'info@susedko.sk';
const _kSupportPhone = '+421 902 744 743';

class CustomerWorkOrdersScreen extends StatefulWidget {
  // Externý signál "prepni na túto pod-záložku" pre už bežiacu inštanciu
  // tejto obrazovky — CustomerHomeScreen drží CustomerWorkOrdersScreen()
  // v IndexedStacku vytvorenú LEN RAZ (field initializer), takže bežný
  // konštruktorový parameter by sa uplatnil len pri štarte appky a nikdy
  // znova. Nastavením .value sa ozve listener v _CustomerWorkOrdersScreenState
  // (pozri initState), aj keď je táto obrazovka práve prekrytá inou.
  // 0 = Aktívne, 1 = Na platbu, 2 = História.
  static final ValueNotifier<int?> requestedTab = ValueNotifier<int?>(null);

  const CustomerWorkOrdersScreen({super.key});
  @override
  State<CustomerWorkOrdersScreen> createState() =>
      _CustomerWorkOrdersScreenState();
}

class _CustomerWorkOrdersScreenState extends State<CustomerWorkOrdersScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    CustomerWorkOrdersScreen.requestedTab.addListener(_onTabRequested);
  }

  void _onTabRequested() {
    final index = CustomerWorkOrdersScreen.requestedTab.value;
    if (index == null || !mounted) return;
    _tabController.index = index;
    CustomerWorkOrdersScreen.requestedTab.value = null; // spotrebované
  }

  @override
  void dispose() {
    CustomerWorkOrdersScreen.requestedTab.removeListener(_onTabRequested);
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final uid = FirebaseAuth.instance.currentUser?.uid ?? '';

    return Scaffold(
      backgroundColor: _kBg,
      body: NestedScrollView(
        headerSliverBuilder: (ctx, _) => [
          SliverAppBar(
            expandedHeight: 130,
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
                    child: Container(width: 160, height: 160,
                      decoration: BoxDecoration(
                        color: Colors.white.withOpacity(0.05),
                        shape: BoxShape.circle))),
                  Positioned(left: -20, bottom: -20,
                    child: Container(width: 110, height: 110,
                      decoration: BoxDecoration(
                        color: Colors.white.withOpacity(0.04),
                        shape: BoxShape.circle))),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 52, 20, 0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text('customerOrders_title'.tr(),
                          style: const TextStyle(
                            color: Colors.white, fontSize: 22,
                            fontWeight: FontWeight.bold,
                            letterSpacing: -0.5)),
                        const SizedBox(height: 2),
                        Text('customerOrders_subtitle'.tr(),
                          style: const TextStyle(
                            color: Colors.white70, fontSize: 13)),
                      ])),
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
                Tab(text: 'customerOrders_tab_active'.tr()),
                Tab(text: 'customerOrders_tab_hours'.tr()),
                Tab(text: 'customerOrders_tab_done'.tr()),
              ]),
          ),
        ],
        body: StreamBuilder<List<WorkOrder>>(
          stream: WorkOrderService.watchCustomer(uid),
          builder: (ctx, snap) {
            if (snap.connectionState == ConnectionState.waiting) {
              return const Center(
                  child: CircularProgressIndicator(color: _kPrimary));
            }
            final all = snap.data ?? [];

            final active = all.where((o) => [
              WorkOrderStatus.pending, WorkOrderStatus.confirmed,
              WorkOrderStatus.inProgress, WorkOrderStatus.hoursLogged,
              WorkOrderStatus.reworkRequested,
              WorkOrderStatus.craftsmanInsisting,
              WorkOrderStatus.disputed,
            ].contains(o.status)).toList();

            // Tab 2: hodiny schválené (čaká na výber platby) + paymentDue
            final paymentDue = all.where((o) =>
                o.status == WorkOrderStatus.paymentDue ||
                o.status == WorkOrderStatus.daysApproved ||
                o.status == WorkOrderStatus.hoursApproved).toList();

            final history = all.where((o) => [
              WorkOrderStatus.paid, WorkOrderStatus.completed,
              WorkOrderStatus.cancelled,
            ].contains(o.status)).toList();

            return TabBarView(controller: _tabController, children: [
              _buildList(active, tab: 'active'),
              _buildList(paymentDue, tab: 'payment', highlight: true),
              _buildList(history, tab: 'history'),
            ]);
          }),
      ),
    );
  }

  // ── List ───────────────────────────────────────────────────────────────────
  Widget _buildList(List<WorkOrder> orders,
      {required String tab, bool highlight = false}) {
    if (orders.isEmpty) {
      return Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
        Container(
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: _kPrimary.withOpacity(0.07), shape: BoxShape.circle),
          child: Icon(Icons.inbox_outlined, size: 48,
              color: _kPrimary.withOpacity(0.4))),
        const SizedBox(height: 16),
        Text(
          tab == 'payment' ? 'customerOrders_empty_payment'.tr()
              : tab == 'active' ? 'customerOrders_empty_active'.tr()
              : 'customerOrders_empty_history'.tr(),
          style: const TextStyle(fontWeight: FontWeight.bold,
              fontSize: 16, color: Color(0xFF1E293B))),
      ]));
    }
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 100),
      itemCount: orders.length,
      itemBuilder: (ctx, i) =>
          _buildCard(orders[i], tab: tab, highlight: highlight));
  }

  // ── Card ───────────────────────────────────────────────────────────────────
  Widget _buildCard(WorkOrder o,
      {required String tab, bool highlight = false}) {
    final dateStr =
        DateFormat('EEE d. MMM yyyy, HH:mm').format(o.scheduledAt);
    final craftsmanName =
        o.craftsmanSnapshot?['name'] ?? 'craftsman'.tr();
    final craftsmanImage =
        o.craftsmanSnapshot?['profileImage'] as String?;
    final profLabel = o.profession != null
        ? (o.profession!.startsWith('prof_')
            ? o.profession!.tr()
            : o.profession!)
        : null;

    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: highlight
            ? Border.all(color: _kPrimary, width: 2)
            : Border.all(color: _kPrimary.withOpacity(0.08)),
        boxShadow: [BoxShadow(
          color: highlight
              ? _kPrimary.withOpacity(0.12)
              : Colors.black.withOpacity(0.05),
          blurRadius: 16, offset: const Offset(0, 4))]),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start,
          children: [

        // ── Header ────────────────────────────────────────────────────────
        Container(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
          decoration: BoxDecoration(
            gradient: LinearGradient(colors: [
              _kDeep.withOpacity(0.06), _kAccent.withOpacity(0.04)],
              begin: Alignment.topLeft, end: Alignment.bottomRight),
            borderRadius: const BorderRadius.vertical(
                top: Radius.circular(20))),
          child: Row(children: [
            Container(
              width: 42, height: 42,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                    color: _kPrimary.withOpacity(0.2), width: 2)),
              child: ClipOval(child: craftsmanImage != null
                  ? Image.network(craftsmanImage, fit: BoxFit.cover)
                  : Container(
                      color: _kPrimary.withOpacity(0.1),
                      child: const Icon(Icons.handyman,
                          size: 18, color: _kPrimary)))),
            const SizedBox(width: 10),
            Expanded(child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
              Text(craftsmanName,
                  style: const TextStyle(fontWeight: FontWeight.bold,
                      fontSize: 14, color: Color(0xFF1E293B)),
                  overflow: TextOverflow.ellipsis),
              const SizedBox(height: 2),
              Row(children: [
                Icon(Icons.calendar_today_outlined,
                    size: 10, color: Colors.grey.shade400),
                const SizedBox(width: 3),
                Expanded(child: Text(dateStr,
                    style: TextStyle(
                        color: Colors.grey.shade500, fontSize: 11),
                    overflow: TextOverflow.ellipsis)),
              ]),
            ])),
            const SizedBox(width: 8),
            GestureDetector(
              onTap: () => showServiceRequestChat(context,
                  requestId: o.id,
                  customerId: FirebaseAuth.instance.currentUser!.uid,
                  craftsmanId: o.craftsmanId,
                  otherUserName: craftsmanName),
              child: Container(
                margin: const EdgeInsets.only(right: 8),
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: _kPrimary.withOpacity(0.1),
                  shape: BoxShape.circle),
                child: Icon(Icons.chat_bubble_outline_rounded,
                    size: 15, color: _kPrimary)),
            ),
            _statusBadge(o.status),
          ])),

        // ── Body ──────────────────────────────────────────────────────────
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 0),
          child: Column(
              crossAxisAlignment: CrossAxisAlignment.start, children: [

            if (profLabel != null)
              Container(
                padding: const EdgeInsets.symmetric(
                    horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: _kPrimary.withOpacity(0.08),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: _kPrimary.withOpacity(0.2))),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  const Icon(Icons.handyman_outlined,
                      size: 12, color: _kPrimary),
                  const SizedBox(width: 5),
                  Text(profLabel, style: const TextStyle(
                      color: _kPrimary, fontSize: 12,
                      fontWeight: FontWeight.w600)),
                ])),

            if (o.description != null) ...[
              const SizedBox(height: 8),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.grey.shade50,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: Colors.grey.shade200)),
                child: Text(o.description!,
                    maxLines: 2, overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12,
                        color: Colors.grey.shade700, height: 1.4))),
            ],

            if (o.address != null) ...[
              const SizedBox(height: 6),
              Row(children: [
                Icon(Icons.location_on_outlined,
                    size: 12, color: Colors.grey.shade400),
                const SizedBox(width: 4),
                Expanded(child: Text(o.address!,
                    style: TextStyle(fontSize: 12,
                        color: Colors.grey.shade600),
                    overflow: TextOverflow.ellipsis)),
              ]),
            ],

            // ── PEVNÁ CENA: cena, záloha, kontakt ─────────────────────
            if (o.isFixed) ...[
              const SizedBox(height: 10),
              _fixedCustomerBox(o),
              if (o.contacts != null && o.status != WorkOrderStatus.cancelled)
                _fixedContactBox(o),
            ],
            // v151-contact-hourly: kontakt remeselnika aj pri hodinovej zakazke
            if (!o.isFixed && o.contacts != null && o.status != WorkOrderStatus.cancelled)
              _fixedContactBox(o),

            // ── PEVNÁ CENA: záloha na materiál ────────────────────────
            // Záloha sa platí hneď po prijatí ponuky (stav pending); pri termíne
            // ďalej ako 14 dní až od depositPayableFrom (vtedy len informácia).
            if (o.isFixed && !o.isCommission && o.depositDue &&
                (o.status == WorkOrderStatus.pending ||
                 o.status == WorkOrderStatus.confirmed ||
                 o.status == WorkOrderStatus.inProgress)) ...[
              const SizedBox(height: 10),
              if (o.depositPayableNow) ...[
                _alertBox(
                  color: Colors.orange,
                  icon: Icons.savings_outlined,
                  title: 'order_pay_deposit_title'.tr(),
                  text: 'order_pay_deposit_desc'.tr()),
                const SizedBox(height: 8),
                _gradientBtn(
                  label: Markets.cur('order_pay_deposit_btn'.tr(namedArgs: {
                    'deposit': o.depositGross.toStringAsFixed(2)}), o.currency),
                  icon: Icons.payment_outlined,
                  onTap: () => Navigator.push(context, MaterialPageRoute(
                      builder: (_) => WorkOrderPaymentScreen(order: o)))),
              ] else
                _alertBox(
                  color: Colors.blueGrey,
                  icon: Icons.event_available_outlined,
                  title: 'order_deposit_later_title'.tr(),
                  text: Markets.cur('order_deposit_later_desc'.tr(namedArgs: {
                    'date': DateFormat('d.M.yyyy').format(o.depositPayableFrom!),
                    'deposit': o.depositGross.toStringAsFixed(2)}), o.currency)),
            ],

            // ── PEVNÁ CENA: doklad o nákupe materiálu ─────────────────
            if (o.isFixed && o.depositPaid &&
                o.status != WorkOrderStatus.cancelled) ...[
              const SizedBox(height: 10),
              if (o.hasMaterialProof) ...[
                _alertBox(
                  color: Colors.green,
                  icon: Icons.receipt_long_outlined,
                  title: 'order_material_proof_title'.tr(),
                  text: Markets.cur('order_material_proof_desc'.tr(namedArgs: {
                    'amount': o.materialProofAmount.toStringAsFixed(2)}), o.currency)),
                if (o.materialProofUrl != null) ...[
                  const SizedBox(height: 6),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      onPressed: () => launchUrl(Uri.parse(o.materialProofUrl!),
                          mode: LaunchMode.externalApplication),
                      icon: const Icon(Icons.open_in_new_rounded, size: 18),
                      label: Text('order_material_proof_open'.tr()))),
                ],
              ] else
                _alertBox(
                  color: Colors.blueGrey,
                  icon: Icons.hourglass_empty_rounded,
                  title: 'order_material_wait_title'.tr(),
                  text: 'order_material_wait_desc'.tr()),
            ],

            if (o.isCommission) ..._commissionBlocks(o),

            // v159: tovar na montaz -> ponuka dopytu na montaz
            if (o.isGoods && o.status != WorkOrderStatus.pending && o.status != WorkOrderStatus.cancelled && _kInstallMap.containsKey(o.profession))
              _InstallOffer(order: o),

            // ── PEVNÁ CENA: zrušenie zákazky ──────────────────────────
            if (o.isFixed && (o.status == WorkOrderStatus.pending ||
                o.status == WorkOrderStatus.confirmed)) ...[
              const SizedBox(height: 8),
              _outlineBtn(
                label: 'order_cancel_btn'.tr(),
                icon: Icons.close_rounded, color: Colors.red,
                onTap: () => _cancelFixed(o)),
            ],

            // zw: presun terminu, zrusenie s dovodom, info o zruseni
            if (o.status == WorkOrderStatus.pending ||
                o.status == WorkOrderStatus.confirmed ||
                o.status == WorkOrderStatus.cancelled)
              OrderChanges(
                  order: o,
                  isCraftsman: false,
                  allowCancel: !o.isFixed && !o.isGoods),

            // ── PEVNÁ CENA: remeselník ohlásil dokončenie ─────────────
            if (o.isFixed && o.status == WorkOrderStatus.hoursLogged) ...[
              const SizedBox(height: 10),
              _alertBox(
                color: Colors.teal,
                icon: Icons.task_alt_rounded,
                title: (o.isGoods ? (o.isRental ? 'rent_done_customer_title' : 'goods_done_customer_title') : 'order_done_customer_title').tr(),
                text: Markets.cur((o.isGoods ? (o.isRental ? 'rent_done_customer_desc' : 'goods_done_customer_desc') : 'order_done_customer_desc').tr(namedArgs: {
                  'balance': _dueNow(o).toStringAsFixed(2)}), o.currency)),
              const SizedBox(height: 8),
              _gradientBtn(
                label: Markets.cur((o.isGoods ? (o.isRental ? 'rent_approve_btn' : 'goods_approve_btn') : 'order_approve_pay_btn').tr(namedArgs: {
                  'balance': _dueNow(o).toStringAsFixed(2)}), o.currency),
                icon: Icons.check_circle_outline,
                onTap: () => _approveFixed(o)),
              const SizedBox(height: 8),
              Row(children: [
                Expanded(child: _outlineBtn(
                    label: 'requestAdjustment'.tr(),
                    icon: Icons.refresh, color: Colors.orange,
                    onTap: () => _showReworkDialog(o))),
                const SizedBox(width: 8),
                Expanded(child: _outlineBtn(
                    label: 'reject'.tr(),
                    icon: Icons.flag_outlined, color: Colors.red,
                    onTap: () => _showRejectInfoDialog(o))),
              ]),
            ],

            // ── PEVNÁ CENA: zrušená zákazka — osud zálohy ─────────────
            if (o.isFixed && o.status == WorkOrderStatus.cancelled &&
                const ['refund_pending_decision', 'refunded', 'kept',
                       'partially_kept', 'refund_failed'].contains(o.depositStatus)) ...[
              const SizedBox(height: 10),
              _alertBox(
                color: o.depositStatus == 'kept' || o.depositStatus == 'partially_kept' ||
                        o.depositStatus == 'refund_failed'
                    ? Colors.orange : Colors.green,
                icon: Icons.savings_outlined,
                title: 'order_deposit'.tr(),
                text: switch (o.depositStatus) {
                  'refund_pending_decision' => 'order_cust_deposit_pending'.tr(),
                  'refunded' => 'order_cust_deposit_refunded'.tr(),
                  'kept' => 'order_cust_deposit_kept'.tr(),
                  'partially_kept' => Markets.cur('order_cust_deposit_partial'.tr(namedArgs: {
                    'kept': o.depositKeptAmount.toStringAsFixed(2),
                    'refund': o.depositRefundAmount.toStringAsFixed(2)}), o.currency),
                  _ => 'order_cust_deposit_failed'.tr(),
                }),
            ],

            // ── VIACDŇOVÁ ZÁKAZKA: schvaľovanie po dňoch ─────────────
            if (o.status == WorkOrderStatus.inProgress && o.isMultiDay && !o.isFixed) ...[
              const SizedBox(height: 12),
              _buildCustomerDailyLogsSection(o),
            ],

            // ── VIACDŇOVÁ ZÁKAZKA: všetky dni schválené → výber platby ──
            // (Bez tlačidiel na úpravu/odmietnutie — tie už prebehli per
            // deň v _buildCustomerDailyLogsSection vyššie, kým bol status
            // ešte inProgress.)
            if (o.status == WorkOrderStatus.daysApproved) ...[
              const SizedBox(height: 12),
              _hoursCard(o),
              const SizedBox(height: 10),
              _gradientBtn(label: 'approveHours'.tr(),
                  icon: Icons.check_circle_outline,
                  onTap: () => _showPaymentChoiceDialog(o)),
            ],

            // ── HOURS TO CONFIRM ──────────────────────────────────────
            if (o.status == WorkOrderStatus.hoursLogged && !o.isFixed) ...[
              const SizedBox(height: 12),
              _hoursCard(o),
              const SizedBox(height: 10),
              // ✅ NOVÉ: Schváliť hodiny → zobrazí dialóg výberu platby
              _gradientBtn(label: 'approveHours'.tr(),
                  icon: Icons.check_circle_outline,
                  onTap: () => _showPaymentChoiceDialog(o)),
              const SizedBox(height: 8),
              Row(children: [
                Expanded(child: _outlineBtn(
                    label: 'requestAdjustment'.tr(),
                    icon: Icons.refresh, color: Colors.orange,
                    onTap: () => _showReworkDialog(o))),
                const SizedBox(width: 8),
                Expanded(child: _outlineBtn(
                    label: 'reject'.tr(),
                    icon: Icons.flag_outlined, color: Colors.red,
                    onTap: () => _showRejectInfoDialog(o))),
              ]),
            ],

            // ── HOURS APPROVED — zákazník si vybral súhrnnú platbu ────
            if (o.status == WorkOrderStatus.hoursApproved) ...[
              const SizedBox(height: 12),
              _hoursCard(o),
              const SizedBox(height: 8),
              _alertBox(
                color: Colors.teal,
                icon: Icons.schedule_rounded,
                title: 'hoursApproved_title'.tr(),
                text: o.paymentMode == PaymentMode.weekly
                    ? 'invoiceIncluded_weeklyText'.tr()
                    : 'invoiceIncluded_biweeklyText'.tr(),
              ),
            ],

            // ── REWORK REQUESTED ──────────────────────────────────────
            if (o.status == WorkOrderStatus.reworkRequested) ...[
              const SizedBox(height: 12),
              _hoursCard(o),
              const SizedBox(height: 8),
              _alertBox(color: Colors.orange, icon: Icons.refresh,
                  title: 'reworkRequested_title'.tr(),
                  text: o.reworkNote != null && o.reworkNote!.isNotEmpty
                      ? 'reworkRequested_comment'.tr(
                          namedArgs: {'note': o.reworkNote!})
                      : 'reworkRequested_waiting'.tr()),
            ],

            // ── CRAFTSMAN INSISTING ───────────────────────────────────
            if (o.status == WorkOrderStatus.craftsmanInsisting) ...[
              const SizedBox(height: 12),
              _hoursCard(o),
              const SizedBox(height: 8),
              _alertBox(color: Colors.red,
                  icon: Icons.warning_amber_rounded,
                  title: 'craftsmanInsisting_title'.tr(),
                  text: o.craftsmanInsistNote != null &&
                          o.craftsmanInsistNote!.isNotEmpty
                      ? '„${o.craftsmanInsistNote}"' : ''),
              const SizedBox(height: 10),
              _supportContactBox(),
              const SizedBox(height: 10),
              Row(children: [
                Expanded(child: _gradientBtn(
                    label: 'acceptAndPay'.tr(), icon: Icons.check,
                    color: Colors.green,
                    onTap: () => _acceptDespiteInsistence(o))),
                const SizedBox(width: 8),
                Expanded(child: _outlineBtn(
                    label: 'resolveWithAdmin'.tr(),
                    icon: Icons.admin_panel_settings_outlined,
                    color: Colors.red,
                    onTap: () => _showEscalateDialog(o))),
              ]),
            ],

            // ── PAYMENT DUE — okamžitá platba ─────────────────────────
            if (o.status == WorkOrderStatus.paymentDue && o.isFixed &&
                !o.isCommission && o.weeklyInvoiceId == null) ...[
              const SizedBox(height: 12),
              _gradientBtn(
                label: Markets.cur('payBtn'.tr(namedArgs: {
                  'total': (o.balanceGross ?? 0).toStringAsFixed(2)}), o.currency),
                icon: Icons.payment_outlined,
                onTap: () => Navigator.push(context, MaterialPageRoute(
                    builder: (_) => WorkOrderPaymentScreen(order: o)))),
            ],

            if (o.status == WorkOrderStatus.paymentDue && !o.isFixed &&
                !o.isCommission && o.weeklyInvoiceId == null) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  gradient: LinearGradient(colors: [
                    _kPrimary.withOpacity(0.06),
                    _kAccent.withOpacity(0.04)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                      color: _kPrimary.withOpacity(0.15))),
                child: Column(children: [
                  _priceRow(Icons.timelapse_outlined,
                      'paymentDue_worked'.tr(),
                      '${o.loggedHours?.toStringAsFixed(1)} h'),
                  _priceRow(o.currencySymbol == '€' ? Icons.euro_outlined : Icons.payments_outlined,
                      'paymentDue_rate'.tr(),
                      '${(o.loggedHours != null && o.loggedHours! > 0 && o.calculatedTotal != null ? o.calculatedTotal! / o.loggedHours! : o.hourlyRate ?? 0).toStringAsFixed(0)} ${o.currencySymbol}/h'),
                  const Divider(height: 16),
                  _priceRow(Icons.payments_outlined,
                      'paymentDue_total'.tr(),
                      '${o.calculatedTotal?.toStringAsFixed(2)} ${o.currencySymbol}',
                      bold: true, color: _kPrimary),
                ])),
              const SizedBox(height: 10),
              _gradientBtn(
                label: Markets.cur('payBtn'.tr(namedArgs: {
                  'total': o.calculatedTotal?.toStringAsFixed(2) ?? '?',
                }), o.currency),
                icon: Icons.payment_outlined,
                onTap: () => Navigator.push(context,
                    MaterialPageRoute(builder: (_) =>
                        WorkOrderPaymentScreen(order: o)))),
            ],

            // ── PAYMENT DUE — súhrnná faktúra ─────────────────────────
            if (o.status == WorkOrderStatus.paymentDue &&
                o.weeklyInvoiceId != null) ...[
              const SizedBox(height: 12),
              _alertBox(
                color: _kPrimary,
                icon: Icons.receipt_long_outlined,
                title: 'invoiceIncluded_title'.tr(),
                text: 'invoiceIncluded_text'.tr(),
              ),
              const SizedBox(height: 8),
              _gradientBtn(
                label: 'invoice_view_pay_btn'.tr(),
                icon: Icons.payment_outlined,
                onTap: () => _openWeeklyInvoice(o.weeklyInvoiceId!)),
            ],

            // ── HOURS APPROVED — súhrnná faktúra (čaká) ──────────────
            if (o.status == WorkOrderStatus.hoursApproved &&
                o.weeklyInvoiceId != null) ...[
              const SizedBox(height: 8),
              _gradientBtn(
                label: 'invoice_view_btn'.tr(),
                icon: Icons.receipt_long_outlined,
                color: Colors.teal,
                onTap: () => _openWeeklyInvoice(o.weeklyInvoiceId!)),
            ],

            // ── DISPUTED ──────────────────────────────────────────────
            if (o.status == WorkOrderStatus.disputed) ...[
              const SizedBox(height: 12),
              _alertBox(color: Colors.red,
                  icon: Icons.admin_panel_settings_outlined,
                  title: 'disputed_title'.tr(),
                  text: 'disputed_desc'.tr()),
              const SizedBox(height: 8),
              _supportContactBox(),
            ],

            // ── PAID + REVIEW ─────────────────────────────────────────
            if (o.status == WorkOrderStatus.completed ||
                o.status == WorkOrderStatus.paid) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.green.shade50,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: Colors.green.shade200)),
                child: Row(children: [
                  Icon(Icons.check_circle_rounded,
                      color: Colors.green.shade700, size: 16),
                  const SizedBox(width: 8),
                  Text(
                    Markets.cur('paid_label'.tr(namedArgs: {
                      'total': (o.isFixed ? o.totalWithVat : o.calculatedTotal)
                              ?.toStringAsFixed(2) ?? '?',
                    }), o.currency),
                    style: TextStyle(fontSize: 13,
                        color: Colors.green.shade700,
                        fontWeight: FontWeight.bold)),
                ])),
              if (!o.isReviewed) ...[
                const SizedBox(height: 8),
                GestureDetector(
                  onTap: () => Navigator.push(context,
                      MaterialPageRoute(builder: (_) => ReviewScreen(
                        craftsmanId: o.craftsmanId,
                        craftsmanName:
                            o.craftsmanSnapshot?['name'] ?? '',
                        bookingId: o.id))),
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(vertical: 11),
                    decoration: BoxDecoration(
                      color: Colors.amber.withOpacity(0.08),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                          color: Colors.amber.withOpacity(0.4))),
                    child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                      const Icon(Icons.star_rounded,
                          color: Colors.amber, size: 16),
                      const SizedBox(width: 8),
                      Text('rateBtn'.tr(),
                          style: const TextStyle(color: Colors.amber,
                              fontWeight: FontWeight.bold,
                              fontSize: 13)),
                    ]))),
              ],
            ],

            const SizedBox(height: 14),
          ])),
      ]));
  }

  // ── NOVÝ DIALÓG: Výber spôsobu platby ─────────────────────────────────────
  // ── NOVÝ MODEL (provízia): platba priamo remeselníkovi ────────────────────
  String _cmMoney(WorkOrder o, double v) =>
      '${v.toStringAsFixed(2)} ${o.currencySymbol}';

  void _cmSnack(String text, {bool error = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(text),
        backgroundColor: error ? Colors.red : Colors.green));
  }

  // v185: USA/Kanada - platobné údaje bez IBANu
  List<Widget> _payToNaRows(WorkOrder o) {
    final m = o.payToMethod ?? '';
    final name = o.payToName;
    final handle = o.payToHandle ?? '';
    final routing = o.payToRouting ?? '';
    final account = o.payToAccount ?? '';
    Widget copyRow(String label, String value) => Row(children: [
          Expanded(child: SelectableText('$label: $value',
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600))),
          IconButton(
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.copy_rounded, size: 18),
            onPressed: () {
              Clipboard.setData(ClipboardData(text: value));
              _cmSnack('cm_copied'.tr());
            }),
        ]);
    return [
      if (name != null && name.isNotEmpty)
        Text('${'cm_holder'.tr()}: $name',
            style: TextStyle(fontSize: 12, color: Colors.grey.shade700)),
      const SizedBox(height: 2),
      Text('pay_method_$m'.tr(),
          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
      if ((m == 'zelle' || m == 'interac') && handle.isNotEmpty)
        copyRow('pay_handle_$m'.tr(), handle),
      if (m == 'ach' && routing.isNotEmpty)
        copyRow((o.market == 'CA' ? 'pay_routing_ca' : 'pay_routing_us').tr(), routing),
      if (m == 'ach' && account.isNotEmpty)
        copyRow('pay_account'.tr(), account),
      if (m == 'check' || m == 'cash')
        Text('pay_hint_$m'.tr(),
            style: TextStyle(fontSize: 12, color: Colors.grey.shade600, height: 1.4)),
    ];
  }

  Widget _payToBox(WorkOrder o, double amount) {
    final iban = o.payToIban;
    final name = o.payToName;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: _kPrimary.withOpacity(0.05),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _kPrimary.withOpacity(0.2))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('cm_amount'.tr(namedArgs: {'amount': _cmMoney(o, amount)}),
            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15,
                color: Color(0xFF1E293B))),
        const SizedBox(height: 8),
        if (iban == null || iban.isEmpty) ...[ // v185
          if (o.payToMethod != null && o.payToMethod!.isNotEmpty)
            ..._payToNaRows(o)
          else
            Text('cm_iban_missing'.tr(),
                style: TextStyle(fontSize: 12, color: Colors.grey.shade600, height: 1.4)),
        ] else ...[
          if (name != null && name.isNotEmpty)
            Text('${'cm_holder'.tr()}: $name',
                style: TextStyle(fontSize: 12, color: Colors.grey.shade700)),
          const SizedBox(height: 2),
          Row(children: [
            Expanded(child: SelectableText('${'cm_iban'.tr()}: $iban',
                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600))),
            IconButton(
              visualDensity: VisualDensity.compact,
              icon: const Icon(Icons.copy_rounded, size: 18),
              onPressed: () {
                Clipboard.setData(ClipboardData(text: iban));
                _cmSnack('cm_copied'.tr());
              }),
          ]),
        ],
      ]));
  }

  List<Widget> _commissionBlocks(WorkOrder o) {
    final w = <Widget>[];

    // Záloha na materiál: platí sa priamo remeselníkovi, on ju potvrdí.
    if (o.isFixed && o.depositDue &&
        (o.status == WorkOrderStatus.pending ||
         o.status == WorkOrderStatus.confirmed ||
         o.status == WorkOrderStatus.inProgress)) {
      w.add(const SizedBox(height: 10));
      w.add(_alertBox(
        color: Colors.orange,
        icon: Icons.savings_outlined,
        title: 'cm_deposit_title'.tr(),
        text: 'cm_deposit_desc'.tr(namedArgs: {
          'amount': _cmMoney(o, o.depositGross)})));
      w.add(const SizedBox(height: 8));
      w.add(_payToBox(o, o.depositGross));
    }

    // Doplatok / platba za hodiny
    if (o.status == WorkOrderStatus.paymentDue) {
      final amount = o.isFixed ? _dueNow(o) : (o.calculatedTotal ?? 0);
      w.add(const SizedBox(height: 12));
      if (!o.isFixed) {
        w.add(Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: _kPrimary.withOpacity(0.05),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: _kPrimary.withOpacity(0.15))),
          child: Column(children: [
            _priceRow(Icons.timelapse_outlined, 'paymentDue_worked'.tr(),
                '${o.loggedHours?.toStringAsFixed(1)} h'),
            _priceRow(Icons.payments_outlined, 'paymentDue_total'.tr(),
                _cmMoney(o, amount), bold: true, color: _kPrimary),
          ])));
        w.add(const SizedBox(height: 10));
      }
      if (o.paymentDisputeOpen) {
        w.add(_alertBox(
          color: Colors.red,
          icon: Icons.admin_panel_settings_outlined,
          title: 'cm_problem_title'.tr(),
          text: 'cm_problem_open'.tr()));
      } else if (o.customerClaimedPaid) {
        w.add(_alertBox(
          color: Colors.orange,
          icon: Icons.hourglass_top_rounded,
          title: 'cm_claimed_title'.tr(),
          text: 'cm_claimed_desc'.tr()));
        w.add(const SizedBox(height: 8));
        w.add(_outlineBtn(
          label: 'cm_withdraw_btn'.tr(),
          icon: Icons.undo_rounded, color: Colors.orange,
          onTap: () => _cmWithdraw(o)));
        w.add(const SizedBox(height: 8));
        w.add(_outlineBtn(
          label: 'cm_problem_btn'.tr(),
          icon: Icons.flag_outlined, color: Colors.red,
          onTap: () => _cmReportProblem(o)));
      } else {
        w.add(_alertBox(
          color: _kPrimary,
          icon: Icons.payments_outlined,
          title: 'cm_pay_title'.tr(),
          text: 'cm_pay_desc'.tr()));
        w.add(const SizedBox(height: 8));
        w.add(_payToBox(o, amount));
        w.add(const SizedBox(height: 10));
        w.add(_gradientBtn(
          label: 'cm_paid_btn'.tr(),
          icon: Icons.check_circle_outline,
          color: Colors.green,
          onTap: () => _cmClaimPaid(o, amount)));
        w.add(const SizedBox(height: 8));
        w.add(_outlineBtn(
          label: 'cm_problem_btn'.tr(),
          icon: Icons.flag_outlined, color: Colors.red,
          onTap: () => _cmReportProblem(o)));
      }
    }
    return w;
  }

  Future<void> _cmClaimPaid(WorkOrder o, double amount) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('cm_claim_confirm_title'.tr()),
        content: Text('cm_claim_confirm_desc'.tr(
            namedArgs: {'amount': _cmMoney(o, amount)})),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false),
              child: Text('cancel'.tr())),
          TextButton(onPressed: () => Navigator.pop(ctx, true),
              child: Text('cm_paid_btn'.tr())),
        ]));
    if (ok != true) return;
    try {
      await WorkOrderService.claimPaymentSent(o.id);
    } catch (e) {
      _cmSnack('${'error'.tr()}: $e', error: true);
    }
  }

  Future<void> _cmWithdraw(WorkOrder o) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        content: Text('cm_withdraw_confirm'.tr()),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false),
              child: Text('cancel'.tr())),
          TextButton(onPressed: () => Navigator.pop(ctx, true),
              child: Text('cm_withdraw_btn'.tr())),
        ]));
    if (ok != true) return;
    try {
      await WorkOrderService.withdrawPaymentClaim(o.id);
      _cmSnack('cm_withdraw_done'.tr());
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

  /// Schválenie hodín v novom modeli: bez výberu platby cez Susedko — zákazka
  /// ide rovno do stavu "na platbu" (platí sa priamo remeselníkovi).
  Future<void> _approveCommission(WorkOrder o) async {
    try {
      if (o.isFixed) {
        await WorkOrderService.approveFixedAndPay(o.id);
      } else {
        await WorkOrderService.approveAndPayNow(o.id);
      }
    } catch (e) {
      _cmSnack('${'error'.tr()}: $e', error: true);
    }
  }

  Future<void> _showPaymentChoiceDialog(WorkOrder o) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;
    if (o.isCommission) { await _approveCommission(o); return; }

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          // Handle
          Container(
            margin: const EdgeInsets.only(top: 8, bottom: 20),
            width: 40, height: 4,
            decoration: BoxDecoration(
                color: Colors.grey.shade300,
                borderRadius: BorderRadius.circular(2))),

          // Titulok
          Text('approveHours'.tr(),
              style: const TextStyle(fontSize: 20,
                  fontWeight: FontWeight.bold, color: Color(0xFF1E293B))),
          const SizedBox(height: 6),
          Text(
            '${o.loggedHours?.toStringAsFixed(1)} h '
            '× ${o.hourlyRate?.toStringAsFixed(0)} ${o.currencySymbol}/h '
            '= ${o.calculatedTotal?.toStringAsFixed(2)} ${o.currencySymbol}',
            style: TextStyle(fontSize: 14, color: Colors.grey.shade600)),
          const SizedBox(height: 24),

          // Možnosť 1: Zaplatiť hneď
          _paymentOptionTile(
            icon: Icons.payment_outlined,
            color: _kPrimary,
            title: 'paymentChoice_immediate_title'.tr(),
            subtitle: 'paymentChoice_immediate_subtitle'.tr(),
            onTap: () async {
              Navigator.pop(ctx);
              await WorkOrderService.approveAndPayNow(o.id);
              if (mounted) {
                Navigator.push(context, MaterialPageRoute(
                    builder: (_) => WorkOrderPaymentScreen(order: o.copyWith(
                      status: WorkOrderStatus.paymentDue,
                      paymentMode: PaymentMode.immediate,
                    ))));
              }
            }),
          const SizedBox(height: 10),

          // Možnosť 2: Týždenná faktúra
          _paymentOptionTile(
            icon: Icons.calendar_view_week_outlined,
            color: Colors.teal,
            title: 'paymentChoice_weekly_title'.tr(),
            subtitle: 'paymentChoice_weekly_subtitle'.tr(),
            badge: 'paymentChoice_recommended_badge'.tr(),
            onTap: () async {
              Navigator.pop(ctx);
              await _approveAndAddToInvoice(o, InvoicePeriod.weekly);
            }),
          const SizedBox(height: 10),

          // Možnosť 3: Dvojtýždenná faktúra
          _paymentOptionTile(
            icon: Icons.calendar_month_outlined,
            color: Colors.indigo,
            title: 'paymentChoice_biweekly_title'.tr(),
            subtitle: 'paymentChoice_biweekly_subtitle'.tr(),
            onTap: () async {
              Navigator.pop(ctx);
              await _approveAndAddToInvoice(o, InvoicePeriod.biweekly);
            }),
          const SizedBox(height: 8),
        ])));
  }

  Widget _paymentOptionTile({
    required IconData icon,
    required Color color,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
    String? badge,
  }) => GestureDetector(
    onTap: onTap,
    child: Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: color.withOpacity(0.05),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withOpacity(0.25))),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: color.withOpacity(0.12),
            borderRadius: BorderRadius.circular(12)),
          child: Icon(icon, color: color, size: 22)),
        const SizedBox(width: 14),
        Expanded(child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
          if (badge != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Container(
                padding: const EdgeInsets.symmetric(
                    horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: Colors.teal,
                  borderRadius: BorderRadius.circular(6)),
                child: Text(badge, style: const TextStyle(
                    color: Colors.white, fontSize: 9,
                    fontWeight: FontWeight.bold)))),
          Text(title, style: const TextStyle(
              fontWeight: FontWeight.bold, fontSize: 14,
              color: Color(0xFF1E293B))),
          const SizedBox(height: 3),
          Text(subtitle, style: TextStyle(
              fontSize: 12, color: Colors.grey.shade600)),
        ])),
        const SizedBox(width: 4),
        Icon(Icons.chevron_right, color: color.withOpacity(0.5)),
      ])));

  // ── Otvor súhrnnú faktúru podľa ID ────────────────────────────────────────
  Future<void> _openWeeklyInvoice(String invoiceId) async {
    try {
      final doc = await FirebaseFirestore.instance
          .collection('weekly_invoices')
          .doc(invoiceId)
          .get();

      if (!doc.exists) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text('invoice_not_found'.tr()),      // ✅ opravené: odstránené const
            backgroundColor: Colors.red));
        return;
      }

      final invoice = WeeklyInvoice.fromFirestore(doc);

      if (mounted) {
        Navigator.push(context, MaterialPageRoute(
            builder: (_) => WeeklyInvoiceScreen(invoice: invoice)));
      }
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('errorWithMessage'.tr(namedArgs: {'error': '$e'})),
          backgroundColor: Colors.red));
    }
  }

  Future<void> _approveAndAddToInvoice(
      WorkOrder o, InvoicePeriod period) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    try {
      // 1. Nastav paymentMode na zákazke
      await WorkOrderService.approveAndAddToInvoice(o.id, period);

      // 2. Vytvor alebo aktualizuj faktúru
      final invoice = await WeeklyInvoiceService.createOrUpdate(
        customerId: o.customerId,
        craftsmanId: o.craftsmanId,
        orders: [o],
        period: period,
        customerSnapshot: o.customerSnapshot,
        craftsmanSnapshot: o.craftsmanSnapshot,
      );

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(
            period == InvoicePeriod.weekly
                ? 'invoice_added_weekly_snack'.tr()
                : 'invoice_added_biweekly_snack'.tr()),
          backgroundColor: Colors.teal,
          action: SnackBarAction(
            label: 'invoice_view_btn'.tr(),
            textColor: Colors.white,
            onPressed: () => Navigator.push(context,
                MaterialPageRoute(builder: (_) =>
                    WeeklyInvoiceScreen(invoice: invoice))),
          )));
      }
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('errorWithMessage'.tr(namedArgs: {'error': '$e'})),
          backgroundColor: Colors.red));
    }
  }

  // ── Hours card ─────────────────────────────────────────────────────────────
  Widget _hoursCard(WorkOrder o) => o.isFixed ? const SizedBox.shrink() : Container(
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      gradient: LinearGradient(colors: [
        Colors.orange.withOpacity(0.08),
        Colors.orange.withOpacity(0.04)],
        begin: Alignment.topLeft, end: Alignment.bottomRight),
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: Colors.orange.withOpacity(0.3))),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start,
        children: [
      Row(children: [
        Container(
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(
            color: Colors.orange.withOpacity(0.15),
            borderRadius: BorderRadius.circular(8)),
          child: Icon(Icons.timer,
              color: Colors.orange.shade700, size: 15)),
        const SizedBox(width: 8),
        Text('hoursLogged_title'.tr(),
            style: TextStyle(fontWeight: FontWeight.bold,
                fontSize: 13, color: Colors.orange.shade800)),
      ]),
      const SizedBox(height: 10),
      _priceRow(Icons.timelapse_outlined, 'hoursLogged_worked'.tr(),
          '${o.loggedHours?.toStringAsFixed(1)} h'),
      _priceRow(o.currencySymbol == '€' ? Icons.euro_outlined : Icons.payments_outlined, 'hoursLogged_rate'.tr(),
          '${(o.loggedHours != null && o.loggedHours! > 0 && o.calculatedTotal != null ? o.calculatedTotal! / o.loggedHours! : o.hourlyRate ?? 0).toStringAsFixed(0)} ${o.currencySymbol}/h'),
      const Divider(height: 14),
      _priceRow(Icons.payments_outlined, 'hoursLogged_total'.tr(),
          '${o.calculatedTotal?.toStringAsFixed(2)} ${o.currencySymbol}', bold: true),
      if (o.craftsmanNote != null && o.craftsmanNote!.isNotEmpty) ...[
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
                color: Colors.orange.withOpacity(0.2))),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start,
              children: [
            Icon(Icons.notes_outlined,
                size: 12, color: Colors.orange.shade400),
            const SizedBox(width: 6),
            Expanded(child: Text(
              'hoursLogged_note'.tr(
                  namedArgs: {'note': o.craftsmanNote!}),
              style: TextStyle(fontSize: 12,
                  color: Colors.orange.shade800,
                  fontStyle: FontStyle.italic))),
          ])),
      ],
    ]));

  // ── Support box ────────────────────────────────────────────────────────────
  Widget _supportContactBox() => Container(
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: _kPrimary.withOpacity(0.04),
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: _kPrimary.withOpacity(0.15))),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start,
        children: [
      Row(children: [
        Container(
          padding: const EdgeInsets.all(5),
          decoration: BoxDecoration(
            color: _kPrimary.withOpacity(0.1),
            borderRadius: BorderRadius.circular(7)),
          child: const Icon(Icons.support_agent_outlined,
              size: 13, color: _kPrimary)),
        const SizedBox(width: 8),
        Text('supportContact'.tr(),
            style: const TextStyle(fontSize: 12,
                fontWeight: FontWeight.bold, color: _kPrimary)),
      ]),
      const SizedBox(height: 8),
      Row(children: [
        Icon(Icons.email_outlined,
            size: 12, color: Colors.grey.shade400),
        const SizedBox(width: 6),
        const Text(_kSupportEmail,
            style: TextStyle(fontSize: 12,
                fontWeight: FontWeight.w600, color: _kPrimary)),
      ]),
      const SizedBox(height: 4),
      Row(children: [
        Icon(Icons.phone_outlined,
            size: 12, color: Colors.grey.shade400),
        const SizedBox(width: 6),
        const Text(_kSupportPhone,
            style: TextStyle(fontSize: 12,
                fontWeight: FontWeight.w600, color: _kPrimary)),
      ]),
    ]));

  // ── Actions ────────────────────────────────────────────────────────────────
  // ── Viacdňová zákazka: schvaľovanie/rework po dňoch ─────────────────────────
  Widget _buildCustomerDailyLogsSection(WorkOrder o) {
    final days = o.sortedDailyLogs;
    final approvedCount = o.approvedDaysCount;

    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      _alertBox(
        color: Colors.teal,
        icon: Icons.event_repeat_outlined,
        title: 'workOrders_multiday_title'.tr(
            namedArgs: {'approved': '$approvedCount', 'total': '${days.length}'}),
        text: 'workOrders_multiday_customer_desc'.tr()),
      const SizedBox(height: 10),
      ...days.map((entry) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: _customerDailyLogRow(o, entry.key, entry.value))),
    ]);
  }

  Widget _customerDailyLogRow(WorkOrder o, String dateKey, DailyLog log) {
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
        break;
      case DailyLogStatus.logged:
        icon = Icons.hourglass_top_rounded; color = Colors.orange;
        title = 'workOrders_day_logged'.tr(namedArgs: {
          'hours': log.hours?.toStringAsFixed(1) ?? '?'});
        extra = Column(children: [
          _priceRow(Icons.timelapse_outlined, 'hoursLogged_worked'.tr(),
              '${log.hours?.toStringAsFixed(1) ?? '?'} h'),
          _priceRow(Icons.payments_outlined, 'hoursLogged_total'.tr(),
              '${log.total?.toStringAsFixed(2) ?? '?'} ${o.currencySymbol}', bold: true),
          if (log.craftsmanNote != null && log.craftsmanNote!.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text('„${log.craftsmanNote}"', style: TextStyle(
                  fontSize: 12, color: Colors.grey.shade600,
                  fontStyle: FontStyle.italic))),
          const SizedBox(height: 10),
          _gradientBtn(label: 'approveHours'.tr(),
              icon: Icons.check_circle_outline,
              onTap: () => WorkOrderService.approveDailyHours(
                  orderId: o.id, day: day)),
          const SizedBox(height: 8),
          _outlineBtn(
              label: 'requestAdjustment'.tr(),
              icon: Icons.refresh, color: Colors.orange,
              onTap: () => _showDailyReworkDialog(o, day)),
        ]);
        break;
      case DailyLogStatus.approved:
        icon = Icons.check_circle_rounded; color = Colors.green;
        title = 'workOrders_day_approved'.tr(namedArgs: {
          'hours': log.hours?.toStringAsFixed(1) ?? '?'});
        break;
      case DailyLogStatus.reworkRequested:
        icon = Icons.refresh_rounded; color = Colors.orange.shade800;
        title = 'workOrders_day_rework'.tr();
        extra = Text('reworkRequested_waiting'.tr(), style: TextStyle(
            fontSize: 12, color: Colors.grey.shade600, height: 1.4));
        break;
      case DailyLogStatus.craftsmanInsisting:
        icon = Icons.warning_amber_rounded; color = Colors.red;
        title = 'workOrders_day_insisting'.tr();
        extra = Column(children: [
          if (log.craftsmanInsistNote != null &&
              log.craftsmanInsistNote!.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text('„${log.craftsmanInsistNote}"', style: TextStyle(
                  fontSize: 12, color: Colors.grey.shade700,
                  fontStyle: FontStyle.italic))),
          _supportContactBox(),
          const SizedBox(height: 8),
          Row(children: [
            Expanded(child: _gradientBtn(
                label: 'acceptAndPay'.tr(), icon: Icons.check,
                color: Colors.green,
                onTap: () => _acceptDailyDespiteInsistence(o, day))),
            const SizedBox(width: 8),
            Expanded(child: _outlineBtn(
                label: 'resolveWithAdmin'.tr(),
                icon: Icons.admin_panel_settings_outlined,
                color: Colors.red,
                onTap: () => _showDailyEscalateDialog(o, day))),
          ]),
        ]);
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

  Future<void> _showDailyReworkDialog(WorkOrder o, DateTime day) async {
    final ctrl = TextEditingController();
    final dateLabel = DateFormat('EEEE d. MMM').format(day);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => Dialog(
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20)),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Colors.orange.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(10)),
                child: Icon(Icons.refresh,
                    color: Colors.orange.shade600, size: 20)),
              const SizedBox(width: 10),
              Expanded(child: Text('reworkDialog_title'.tr(),
                  style: const TextStyle(
                      fontWeight: FontWeight.bold, fontSize: 16))),
            ]),
            const SizedBox(height: 4),
            Text(dateLabel, style: TextStyle(fontSize: 13,
                color: Colors.grey.shade500)),
            const SizedBox(height: 12),
            Text('reworkDialog_desc'.tr(),
                style: TextStyle(fontSize: 13,
                    color: Colors.grey.shade600, height: 1.5)),
            const SizedBox(height: 14),
            TextField(
              controller: ctrl, maxLines: 3,
              decoration: InputDecoration(
                hintText: 'reworkDialog_hint'.tr(),
                hintStyle: TextStyle(
                    color: Colors.grey.shade400, fontSize: 13),
                filled: true, fillColor: Colors.grey.shade50,
                border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide:
                        BorderSide(color: Colors.grey.shade200)),
                focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(
                        color: _kPrimary, width: 2)))),
            const SizedBox(height: 16),
            Row(children: [
              Expanded(child: GestureDetector(
                onTap: () => Navigator.pop(ctx, false),
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  decoration: BoxDecoration(
                    color: Colors.grey.shade100,
                    borderRadius: BorderRadius.circular(12)),
                  child: Center(child: Text('cancel'.tr(),
                      style: const TextStyle(
                          fontWeight: FontWeight.w600,
                          color: Colors.black54)))))),
              const SizedBox(width: 12),
              Expanded(child: GestureDetector(
                onTap: () => Navigator.pop(ctx, true),
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(colors: [
                      Colors.orange.shade600,
                      Colors.orange.shade400],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight),
                    borderRadius: BorderRadius.circular(12)),
                  child: Center(child: Text('reworkDialog_send'.tr(),
                      style: const TextStyle(color: Colors.white,
                          fontWeight: FontWeight.bold)))))),
            ]),
          ]))));

    if (confirmed == true && mounted) {
      if (ctrl.text.trim().isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text('reworkDialog_empty'.tr()),
            backgroundColor: Colors.orange));
        return;
      }
      await WorkOrderService.requestDailyRework(
          orderId: o.id, day: day, customerNote: ctrl.text.trim());
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('reworkDialog_sent'.tr()),
          backgroundColor: Colors.orange));
    }
  }

  // Na rozdiel od celoobjednávkovej verzie NEotvára _showPaymentChoiceDialog
  // — výber platby sa zobrazí sám (cez zmenu o.status na hoursApproved),
  // až keď sú schválené úplne všetky dni rozsahu (pozri
  // onWorkOrderDailyLogsChanged v index.js).
  Future<void> _acceptDailyDespiteInsistence(WorkOrder o, DateTime day) async {
    final dateLabel = DateFormat('EEEE d. MMM').format(day);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => Dialog(
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20)),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Colors.green.withOpacity(0.08),
                shape: BoxShape.circle),
              child: Icon(Icons.check_circle_outline,
                  color: Colors.green.shade600, size: 30)),
            const SizedBox(height: 14),
            Text('acceptInsist_title'.tr(),
                style: const TextStyle(
                    fontWeight: FontWeight.bold, fontSize: 18)),
            const SizedBox(height: 4),
            Text(dateLabel, style: TextStyle(fontSize: 13,
                color: Colors.grey.shade500)),
            const SizedBox(height: 20),
            Row(children: [
              Expanded(child: GestureDetector(
                onTap: () => Navigator.pop(ctx, false),
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  decoration: BoxDecoration(
                    color: Colors.grey.shade100,
                    borderRadius: BorderRadius.circular(12)),
                  child: Center(child: Text('cancel'.tr(),
                      style: const TextStyle(
                          fontWeight: FontWeight.w600,
                          color: Colors.black54)))))),
              const SizedBox(width: 12),
              Expanded(child: GestureDetector(
                onTap: () => Navigator.pop(ctx, true),
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(colors: [
                      Colors.green.shade600, Colors.green.shade500],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight),
                    borderRadius: BorderRadius.circular(12)),
                  child: Center(child: Text('acceptAndPay'.tr(),
                      style: const TextStyle(color: Colors.white,
                          fontWeight: FontWeight.bold)))))),
            ]),
          ]))));

    if (confirmed == true && mounted) {
      await WorkOrderService.acceptDailyDespiteInsistence(
          orderId: o.id, day: day);
    }
  }

  // Eskalácia blokuje len TENTO deň — ostatné dni v rozsahu môžu
  // naďalej pokračovať nezávisle (zadanie, schválenie...).
  Future<void> _showDailyEscalateDialog(WorkOrder o, DateTime day) async {
    final ctrl = TextEditingController();
    final dateLabel = DateFormat('EEEE d. MMM').format(day);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => Dialog(
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20)),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Colors.red.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(10)),
                child: Icon(Icons.admin_panel_settings_outlined,
                    color: Colors.red.shade600, size: 20)),
              const SizedBox(width: 10),
              Expanded(child: Text('escalate_title'.tr(),
                  style: const TextStyle(
                      fontWeight: FontWeight.bold, fontSize: 16))),
            ]),
            const SizedBox(height: 4),
            Text(dateLabel, style: TextStyle(fontSize: 13,
                color: Colors.grey.shade500)),
            const SizedBox(height: 12),
            Text('escalate_desc'.tr(),
                style: TextStyle(fontSize: 13,
                    color: Colors.grey.shade600, height: 1.5)),
            const SizedBox(height: 14),
            TextField(
              controller: ctrl, maxLines: 2,
              decoration: InputDecoration(
                hintText: 'escalate_hint'.tr(),
                hintStyle: TextStyle(
                    color: Colors.grey.shade400, fontSize: 13),
                filled: true, fillColor: Colors.grey.shade50,
                border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide:
                        BorderSide(color: Colors.grey.shade200)),
                focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(
                        color: _kPrimary, width: 2)))),
            const SizedBox(height: 12),
            _supportContactBox(),
            const SizedBox(height: 16),
            Row(children: [
              Expanded(child: GestureDetector(
                onTap: () => Navigator.pop(ctx, false),
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  decoration: BoxDecoration(
                    color: Colors.grey.shade100,
                    borderRadius: BorderRadius.circular(12)),
                  child: Center(child: Text('cancel'.tr(),
                      style: const TextStyle(fontWeight: FontWeight.w600,
                          color: Colors.black54)))))),
              const SizedBox(width: 12),
              Expanded(child: GestureDetector(
                onTap: () => Navigator.pop(ctx, true),
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(colors: [
                      Colors.red.shade700, Colors.red.shade500],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight),
                    borderRadius: BorderRadius.circular(12)),
                  child: Center(child: Text('escalate_send'.tr(),
                      style: const TextStyle(color: Colors.white,
                          fontWeight: FontWeight.bold,
                          fontSize: 13)))))),
            ]),
          ]))));

    if (confirmed == true && mounted) {
      await WorkOrderService.escalateDailyToAdmin(
          orderId: o.id, day: day, finalNote: ctrl.text.trim());
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('escalate_sent'.tr()),
          backgroundColor: Colors.red));
    }
  }

  Future<void> _showReworkDialog(WorkOrder o) async {
    final ctrl = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => Dialog(
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20)),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Colors.orange.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(10)),
                child: Icon(Icons.refresh,
                    color: Colors.orange.shade600, size: 20)),
              const SizedBox(width: 10),
              Expanded(child: Text('reworkDialog_title'.tr(),
                  style: const TextStyle(
                      fontWeight: FontWeight.bold, fontSize: 16))),
            ]),
            const SizedBox(height: 14),
            Text('reworkDialog_desc'.tr(),
                style: TextStyle(fontSize: 13,
                    color: Colors.grey.shade600, height: 1.5)),
            const SizedBox(height: 14),
            TextField(
              controller: ctrl, maxLines: 3,
              decoration: InputDecoration(
                hintText: 'reworkDialog_hint'.tr(),
                hintStyle: TextStyle(
                    color: Colors.grey.shade400, fontSize: 13),
                filled: true, fillColor: Colors.grey.shade50,
                border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide:
                        BorderSide(color: Colors.grey.shade200)),
                focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(
                        color: _kPrimary, width: 2)))),
            const SizedBox(height: 16),
            Row(children: [
              Expanded(child: GestureDetector(
                onTap: () => Navigator.pop(ctx, false),
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  decoration: BoxDecoration(
                    color: Colors.grey.shade100,
                    borderRadius: BorderRadius.circular(12)),
                  child: Center(child: Text('cancel'.tr(),
                      style: const TextStyle(
                          fontWeight: FontWeight.w600,
                          color: Colors.black54)))))),
              const SizedBox(width: 12),
              Expanded(child: GestureDetector(
                onTap: () => Navigator.pop(ctx, true),
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(colors: [
                      Colors.orange.shade600,
                      Colors.orange.shade400],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight),
                    borderRadius: BorderRadius.circular(12)),
                  child: Center(child: Text('reworkDialog_send'.tr(),
                      style: const TextStyle(color: Colors.white,
                          fontWeight: FontWeight.bold)))))),
            ]),
          ]))));

    if (confirmed == true && mounted) {
      if (ctrl.text.trim().isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text('reworkDialog_empty'.tr()),
            backgroundColor: Colors.orange));
        return;
      }
      await WorkOrderService.requestRework(o.id, ctrl.text.trim());
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('reworkDialog_sent'.tr()),
          backgroundColor: Colors.orange));
    }
  }

  Future<void> _showRejectInfoDialog(WorkOrder o) async {
    await showDialog(
      context: context,
      builder: (ctx) => Dialog(
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20)),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Colors.orange.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(10)),
                child: Icon(Icons.info_outline,
                    color: Colors.orange.shade600, size: 20)),
              const SizedBox(width: 10),
              Expanded(child: Text('rejectInfo_title'.tr(),
                  style: const TextStyle(
                      fontWeight: FontWeight.bold, fontSize: 16))),
            ]),
            const SizedBox(height: 14),
            Text('rejectInfo_desc'.tr(),
                style: TextStyle(fontSize: 13,
                    color: Colors.grey.shade600, height: 1.5)),
            const SizedBox(height: 16),
            Row(children: [
              Expanded(child: GestureDetector(
                onTap: () => Navigator.pop(ctx),
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  decoration: BoxDecoration(
                    color: Colors.grey.shade100,
                    borderRadius: BorderRadius.circular(12)),
                  child: Center(child: Text(
                      'rejectInfo_understand'.tr(),
                      style: const TextStyle(fontWeight: FontWeight.w600,
                          color: Colors.black54)))))),
              const SizedBox(width: 12),
              Expanded(child: GestureDetector(
                onTap: () {
                  Navigator.pop(ctx);
                  _showReworkDialog(o);
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(colors: [
                      Colors.orange.shade600,
                      Colors.orange.shade400],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight),
                    borderRadius: BorderRadius.circular(12)),
                  child: Center(child: Text(
                      'requestAdjustment'.tr(),
                      style: const TextStyle(color: Colors.white,
                          fontWeight: FontWeight.bold,
                          fontSize: 12)))))),
            ]),
          ]))));
  }

  Future<void> _acceptDespiteInsistence(WorkOrder o) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => Dialog(
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20)),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Colors.green.withOpacity(0.08),
                shape: BoxShape.circle),
              child: Icon(Icons.check_circle_outline,
                  color: Colors.green.shade600, size: 30)),
            const SizedBox(height: 14),
            Text('acceptInsist_title'.tr(),
                style: const TextStyle(
                    fontWeight: FontWeight.bold, fontSize: 18)),
            const SizedBox(height: 8),
            Text(
              Markets.cur('acceptInsist_desc'.tr(namedArgs: {
                'hours': o.loggedHours?.toStringAsFixed(1) ?? '?',
                'total': o.calculatedTotal?.toStringAsFixed(2) ?? '?',
              }), o.currency),
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13,
                  color: Colors.grey.shade600, height: 1.5)),
            const SizedBox(height: 20),
            Row(children: [
              Expanded(child: GestureDetector(
                onTap: () => Navigator.pop(ctx, false),
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  decoration: BoxDecoration(
                    color: Colors.grey.shade100,
                    borderRadius: BorderRadius.circular(12)),
                  child: Center(child: Text('cancel'.tr(),
                      style: const TextStyle(
                          fontWeight: FontWeight.w600,
                          color: Colors.black54)))))),
              const SizedBox(width: 12),
              Expanded(child: GestureDetector(
                onTap: () => Navigator.pop(ctx, true),
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(colors: [
                      Colors.green.shade600, Colors.green.shade500],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight),
                    borderRadius: BorderRadius.circular(12)),
                  child: Center(child: Text('acceptAndPay'.tr(),
                      style: const TextStyle(color: Colors.white,
                          fontWeight: FontWeight.bold)))))),
            ]),
          ]))));

    if (confirmed == true && mounted) {
      // Zobraz dialóg výberu platby namiesto okamžitého paymentDue
      if (o.isFixed) {
        await _approveFixed(o);
      } else {
        await _showPaymentChoiceDialog(o);
      }
    }
  }

  Future<void> _cancelFixed(WorkOrder o) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('order_cancel_title'.tr()),
        content: Text(!o.depositPaid
            ? 'order_cancel_desc'.tr()
            : o.hasMaterialProof
                ? Markets.cur('order_cancel_customer_proof_desc'.tr(namedArgs: {
                    'amount': (o.materialProofAmount > o.depositGross
                        ? o.depositGross : o.materialProofAmount).toStringAsFixed(2)}), o.currency)
                : 'order_cancel_customer_paid_desc'.tr()),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false),
              child: Text('cancel'.tr())),
          TextButton(onPressed: () => Navigator.pop(ctx, true),
              child: Text('order_cancel_confirm'.tr(),
                  style: const TextStyle(color: Colors.red))),
        ]));
    if (ok != true) return;
    try {
      final zwR = await OrderChanges.pickReason(context, isCraftsman: false); // zw
      if (zwR == null) return;
      await WorkOrderService.cancel(o.id, reason: zwR.note, reasonCode: zwR.code);
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('${'error'.tr()}: $e'), backgroundColor: Colors.red));
    }
  }

  // ── Pevná cena: schválenie dokončenia → rovno doplatok ─────────────────────
  Future<void> _approveFixed(WorkOrder o) async {
    try {
      await WorkOrderService.approveFixedAndPay(o.id);
      if (o.isCommission) return; // platí sa priamo remeselníkovi
      if (!mounted) return;
      Navigator.push(context, MaterialPageRoute(
          builder: (_) => WorkOrderPaymentScreen(order: o.copyWith(
            status: WorkOrderStatus.paymentDue,
            paymentMode: PaymentMode.immediate,
          ))));
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('${'error'.tr()}: $e'), backgroundColor: Colors.red));
    }
  }

  Widget _fixedCustomerBox(WorkOrder o) {
    final net = o.totalAmount ?? 0;
    final total = (o.isCommission && o.workVatPercent > 0) ? (o.workTotalGross ?? net) : (o.totalWithVat ?? net);
    final depStatus = switch (o.depositStatus) {
      'due'  => 'order_deposit_due'.tr(),
      'paid' => 'order_deposit_paid'.tr(),
      _ => null,
    };
    return Container(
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
        if ((o.fixedMaterialNet ?? 0) > 0) ...[
          _priceRow(Icons.handyman_outlined, (o.isGoods ? (o.isRental ? 'quote_rent_short' : 'quote_goods_short') : (o.isRide ? 'quote_ride_short' : 'quote_labor_short')).tr(),
              '${(o.fixedLaborNet ?? 0).toStringAsFixed(2)} ${o.currencySymbol}'),
          _priceRow(Icons.inventory_2_outlined, (o.isGoods ? (o.isRental ? 'quote_rent_extra_short' : 'quote_postage_short') : (o.isRide ? 'quote_ride_extra_short' : 'quote_material_short')).tr(),
              '${(o.fixedMaterialNet ?? 0).toStringAsFixed(2)} ${o.currencySymbol}'),
        ],
        if (o.isCommission && o.workVatPercent > 0)
          _priceRow(Icons.percent_rounded, '${'quote_vat'.tr()} ${o.workVatPercent.toStringAsFixed(0)} %',
              '${o.workVatAmount.toStringAsFixed(2)} ${o.currencySymbol}'),
        if (o.vatPercent > 0)
          _priceRow(Icons.percent_rounded, (o.market == 'US' || o.market == 'CA' ? 'quote_salestax' : 'quote_vat').tr(),
              '${o.vatAmount.toStringAsFixed(2)} ${o.currencySymbol}'),
        _priceRow(Icons.payments_outlined, 'quote_total'.tr(),
            '${total.toStringAsFixed(2)} ${o.currencySymbol}', bold: true, color: _kPrimary),
        if (depStatus != null)
          _priceRow(Icons.savings_outlined, 'order_deposit'.tr(),
              '${o.depositGross.toStringAsFixed(2)} ${o.currencySymbol} — $depStatus'),
      ]));
  }

  /// v160: suma, ktorú má zákazník zaplatiť (pri platiteľovi DPH vrátane DPH).
  double _dueNow(WorkOrder o) =>
      (o.isCommission && o.workVatPercent > 0) ? (o.workBalanceGross ?? 0) : (o.balanceGross ?? 0);

  Widget _fixedContactBox(WorkOrder o) {
    final c = o.contactOf(false);
    final phone = (c?['phone'] as String?)?.trim();
    final email = (c?['email'] as String?)?.trim();
    if ((phone == null || phone.isEmpty) && (email == null || email.isEmpty)) {
      return const SizedBox.shrink();
    }
    Future<void> open(Uri u) async {
      if (!await launchUrl(u) && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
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
        Text('order_contact_hint_customer'.tr(),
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

  Future<void> _showEscalateDialog(WorkOrder o) async {
    final ctrl = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => Dialog(
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20)),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Colors.red.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(10)),
                child: Icon(Icons.admin_panel_settings_outlined,
                    color: Colors.red.shade600, size: 20)),
              const SizedBox(width: 10),
              Expanded(child: Text('escalate_title'.tr(),
                  style: const TextStyle(
                      fontWeight: FontWeight.bold, fontSize: 16))),
            ]),
            const SizedBox(height: 14),
            Text('escalate_desc'.tr(),
                style: TextStyle(fontSize: 13,
                    color: Colors.grey.shade600, height: 1.5)),
            const SizedBox(height: 14),
            TextField(
              controller: ctrl, maxLines: 2,
              decoration: InputDecoration(
                hintText: 'escalate_hint'.tr(),
                hintStyle: TextStyle(
                    color: Colors.grey.shade400, fontSize: 13),
                filled: true, fillColor: Colors.grey.shade50,
                border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide:
                        BorderSide(color: Colors.grey.shade200)),
                focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(
                        color: _kPrimary, width: 2)))),
            const SizedBox(height: 12),
            _supportContactBox(),
            const SizedBox(height: 16),
            Row(children: [
              Expanded(child: GestureDetector(
                onTap: () => Navigator.pop(ctx, false),
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  decoration: BoxDecoration(
                    color: Colors.grey.shade100,
                    borderRadius: BorderRadius.circular(12)),
                  child: Center(child: Text('cancel'.tr(),
                      style: const TextStyle(fontWeight: FontWeight.w600,
                          color: Colors.black54)))))),
              const SizedBox(width: 12),
              Expanded(child: GestureDetector(
                onTap: () => Navigator.pop(ctx, true),
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(colors: [
                      Colors.red.shade700, Colors.red.shade500],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight),
                    borderRadius: BorderRadius.circular(12)),
                  child: Center(child: Text('escalate_send'.tr(),
                      style: const TextStyle(color: Colors.white,
                          fontWeight: FontWeight.bold,
                          fontSize: 13)))))),
            ]),
          ]))));

    if (confirmed == true && mounted) {
      await WorkOrderService.escalateToAdmin(o.id, ctrl.text.trim());
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('escalate_sent'.tr()),
          backgroundColor: Colors.red));
    }
  }

  // ── Helpers ────────────────────────────────────────────────────────────────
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
          padding: const EdgeInsets.symmetric(vertical: 12),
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
          child: Row(mainAxisAlignment: MainAxisAlignment.center,
              children: [
            Icon(icon, color: Colors.white, size: 15),
            const SizedBox(width: 7),
            Flexible(child: Text(label,
                style: const TextStyle(color: Colors.white,
                    fontWeight: FontWeight.bold, fontSize: 13),
                overflow: TextOverflow.ellipsis)),
          ])));

  Widget _outlineBtn({
    required String label,
    required IconData icon,
    required Color color,
    required VoidCallback onTap,
  }) =>
      GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 11),
          decoration: BoxDecoration(
            color: Colors.transparent,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: color, width: 1.5)),
          child: Row(mainAxisAlignment: MainAxisAlignment.center,
              children: [
            Icon(icon, color: color, size: 14),
            const SizedBox(width: 5),
            Flexible(child: Text(label,
                style: TextStyle(color: color,
                    fontWeight: FontWeight.bold, fontSize: 12),
                overflow: TextOverflow.ellipsis)),
          ])));

  Widget _alertBox({
    required Color color,
    required IconData icon,
    required String title,
    required String text,
  }) =>
      Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: color.withOpacity(0.06),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: color.withOpacity(0.25))),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start,
            children: [
          Container(
            padding: const EdgeInsets.all(5),
            decoration: BoxDecoration(
              color: color.withOpacity(0.12),
              borderRadius: BorderRadius.circular(8)),
            child: Icon(icon, size: 14, color: color)),
          const SizedBox(width: 8),
          Expanded(child: Column(
              crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: TextStyle(fontWeight: FontWeight.bold,
                fontSize: 12, color: color)),
            if (text.isNotEmpty) ...[
              const SizedBox(height: 3),
              Text(text, style: TextStyle(fontSize: 12,
                  color: Colors.grey.shade600, height: 1.4)),
            ],
          ])),
        ]));

  Widget _priceRow(IconData icon, String label, String value,
      {bool bold = false, Color? color}) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 5),
        child: Row(children: [
          Icon(icon, size: 13, color: Colors.grey.shade400),
          const SizedBox(width: 7),
          Expanded(child: Text(label, style: TextStyle(
              fontSize: 12, color: Colors.grey.shade600))),
          Text(value, style: TextStyle(fontSize: 13,
              fontWeight: bold ? FontWeight.bold : FontWeight.normal,
              color: color ?? Colors.grey.shade800)),
        ]));

  Widget _statusBadge(WorkOrderStatus status) {
    final cfg = {
      WorkOrderStatus.pending:            (Colors.orange,      'pending'),
      WorkOrderStatus.confirmed:          (_kPrimary,          'confirmed'),
      WorkOrderStatus.inProgress:         (Colors.purple,      'workOrders_tab_active'),
      WorkOrderStatus.hoursLogged:        (Colors.teal,        'customerOrders_tab_hours'),
      WorkOrderStatus.daysApproved:       (Colors.teal,        'customerOrders_tab_hours'),
      WorkOrderStatus.hoursApproved:      (Colors.teal,        'workOrders_hours_approved_badge'),
      WorkOrderStatus.reworkRequested:    (Colors.orange,      'reworkRequested_title'),
      WorkOrderStatus.craftsmanInsisting: (Colors.red,         'craftsmanInsistingNote'),
      WorkOrderStatus.disputed:           (Colors.red.shade700,'disputed_title'),
      WorkOrderStatus.paymentDue:         (Colors.indigo,      'customerOrders_tab_hours'),
      WorkOrderStatus.paid:               (Colors.green,       'completed'),
      WorkOrderStatus.completed:          (Colors.green,       'completed'),
      WorkOrderStatus.cancelled:          (Colors.grey,        'cancelled'),
    };
    final entry = cfg[status];
    final color = entry?.$1 ?? Colors.grey;
    final rawLabel = entry?.$2 ?? '?';
    // Niektoré hodnoty sú translation keys, iné sú priame stringy
    String label;
    try {
      label = rawLabel.tr();
    } catch (_) {
      label = rawLabel;
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withOpacity(0.12),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withOpacity(0.3))),
      child: Text(label, style: TextStyle(
          color: color, fontSize: 10, fontWeight: FontWeight.bold),
          overflow: TextOverflow.ellipsis));
  }
}

// v159: ponuka montaze po objednavke tovaru
const Map<String, List<String>> _kInstallMap = {
  'prof_tovary_okna_dvere': ['prof_oknar', 'prof_montaz_dveri'],
  'prof_tovary_podlahy_obklady': ['prof_podlahar', 'prof_obkladac'],
  'prof_tovary_nabytok_miera': ['prof_montaz_nabytku'],
  'prof_tovary_kovovyroba': ['prof_zamocnik'],
};

class _InstallOffer extends StatefulWidget {
  final WorkOrder order;
  const _InstallOffer({required this.order});
  @override
  State<_InstallOffer> createState() => _InstallOfferState();
}

class _InstallOfferState extends State<_InstallOffer> {
  bool? _exists;

  @override
  void initState() {
    super.initState();
    _check();
  }

  Future<void> _check() async {
    try {
      final uid = FirebaseAuth.instance.currentUser?.uid;
      final q = await FirebaseFirestore.instance
          .collection('service_requests')
          .where('parentOrderId', isEqualTo: widget.order.id)
          .where('customerId', isEqualTo: uid)
          .limit(1)
          .get();
      if (mounted) setState(() => _exists = q.docs.isNotEmpty);
    } catch (_) {
      if (mounted) setState(() => _exists = false);
    }
  }

  Future<void> _open() async {
    final o = widget.order;
    final profs = _kInstallMap[o.profession] ?? const <String>[];
    final goods = (o.profession ?? 'prof_tovary_vyrobky').tr();
    final prefix = 'install_prefill'.tr(namedArgs: {'goods': goods});
    final done = await Navigator.push<bool>(context, MaterialPageRoute(
        builder: (_) => BroadcastRequestScreen(
              initialProfessions: profs,
              initialDescription: prefix + ' ',
              initialAddress: o.address,
              parentOrderId: o.id,
            )));
    if (done == true) _check();
  }

  @override
  Widget build(BuildContext context) {
    if (_exists == null) return const SizedBox.shrink();
    return Container(
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
          color: const Color(0xFFF0FDFA),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: const Color(0xFF99F6E4))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const Icon(Icons.handyman_outlined, size: 18, color: Color(0xFF0D9488)),
          const SizedBox(width: 8),
          Expanded(child: Text('install_offer_title'.tr(),
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14))),
        ]),
        const SizedBox(height: 6),
        Text(_exists! ? 'install_offer_sent'.tr() : 'install_offer_desc'.tr(),
            style: TextStyle(fontSize: 12.5, height: 1.4, color: Colors.grey.shade700)),
        if (!_exists!) ...[
          const SizedBox(height: 8),
          SizedBox(width: double.infinity, child: OutlinedButton.icon(
              onPressed: _open,
              icon: const Icon(Icons.add_rounded, size: 18),
              label: Text('install_offer_btn'.tr()))),
        ],
      ]),
    );
  }
}

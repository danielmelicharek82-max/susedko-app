// lib/screens/customer/customer_craftsmen.dart
// KEY FIX: interested count + action button changed from Row to Column
// to prevent RIGHT OVERFLOW on narrow screens

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart' show Timestamp, FirebaseFirestore;
import 'package:cloud_functions/cloud_functions.dart';
import '../../models/craftsman.dart';
import '../../models/service_request.dart';
import '../../providers/geo_provider.dart';
import '../../services/service_request_service.dart';
import '../auth/craftsman_register_form.dart';
import 'craftsman_detail_screen.dart';
import 'broadcast_request_screen.dart';
import 'request_interested_screen.dart';
import '../../utils/request_info.dart'; // zz36
import 'create_work_order_screen.dart';
import '../../models/work_order.dart';
import 'customer_home.dart';
import 'customer_work_orders_screen.dart';
import '../../utils/pricing.dart';
import '../../utils/provider_policy.dart';
import '../../utils/markets.dart'; // v43-budget
import '../../widgets/quote_state_banner.dart';
import '../../widgets/open_chat_button.dart'; // zz6:

const _kPrimary = Color(0xFF2563EB);
const _kDeep    = Color(0xFF1E40AF);
const _kAccent  = Color(0xFF60A5FA);
const _kBg      = Color(0xFFF0F4FF);

const List<double> _radiusOptions = [0.5, 1, 2, 5, 10, 20, 50, 100, 200];

String _formatRadius(double km) {
  if (km < 1.0) return '${(km * 1000).round()} m';
  return '${km.toStringAsFixed(0)} km';
}

class CustomerCraftsmenScreen extends StatefulWidget {
  const CustomerCraftsmenScreen({super.key});
  @override
  State<CustomerCraftsmenScreen> createState() => _CustomerCraftsmenScreenState();
}

class _CustomerCraftsmenScreenState extends State<CustomerCraftsmenScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final geo = Provider.of<GeoProvider>(context, listen: false);
      if (!geo.hasLocation) geo.init();
    });
  }

  @override
  void dispose() { _tabController.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _kBg,
      body: NestedScrollView(
        headerSliverBuilder: (ctx, _) => [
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
                    begin: Alignment.topLeft, end: Alignment.bottomRight)),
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
                        Text('craftsmen'.tr(),
                          style: const TextStyle(color: Colors.white,
                            fontSize: 22, fontWeight: FontWeight.bold,
                            letterSpacing: -0.5)),
                        const SizedBox(height: 2),
                        Text('findYourArtist'.tr(),
                          style: const TextStyle(
                            color: Colors.white70, fontSize: 13)),
                      ])),
                ])),
            ),
          ),
        ],
        body: _CraftsmenTab(), // dopyty sú v spodnej lište v záložke Dopyty (v145)
      ),
    );
  }
}

// ── TAB 1 ─────────────────────────────────────────────────────────────────────
class _CraftsmenTab extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Consumer<GeoProvider>(builder: (context, geo, _) {
      if (geo.locationDenied) {
        return Center(child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: Colors.red.withOpacity(0.07), shape: BoxShape.circle),
              child: Icon(Icons.location_off_outlined,
                  size: 48, color: Colors.red.withOpacity(0.5))),
            const SizedBox(height: 16),
            Text('locationDenied'.tr(),
                textAlign: TextAlign.center,
                style: const TextStyle(fontWeight: FontWeight.bold,
                    fontSize: 16, color: Color(0xFF1E293B))),
            const SizedBox(height: 24),
            GestureDetector(
              onTap: geo.init,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 14),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(colors: [_kDeep, _kPrimary],
                    begin: Alignment.topLeft, end: Alignment.bottomRight),
                  borderRadius: BorderRadius.circular(14),
                  boxShadow: [BoxShadow(color: _kPrimary.withOpacity(0.3),
                    blurRadius: 10, offset: const Offset(0, 4))]),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  const Icon(Icons.my_location_rounded, color: Colors.white, size: 18),
                  const SizedBox(width: 8),
                  Text('enableLocation'.tr(), style: const TextStyle(
                      color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15)),
                ]))),
          ])));
      }

      return Column(children: [
        Container(
          color: Colors.white,
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Container(
                padding: const EdgeInsets.all(5),
                decoration: BoxDecoration(
                  color: _kPrimary.withOpacity(0.08),
                  borderRadius: BorderRadius.circular(7)),
                child: Icon(Icons.radar, size: 14, color: _kPrimary)),
              const SizedBox(width: 8),
              Text('${'radius'.tr()}: ${_formatRadius(geo.radiusKm)}',
                  style: TextStyle(fontSize: 13, color: _kPrimary,
                      fontWeight: FontWeight.bold)),
            ]),
            const SizedBox(height: 8),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(children: _radiusOptions.map((r) {
                final sel = geo.radiusKm == r;
                return GestureDetector(
                  onTap: () => geo.setRadius(r),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 150),
                    margin: const EdgeInsets.only(right: 8),
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                    decoration: BoxDecoration(
                      color: sel ? _kPrimary : Colors.grey.shade100,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: sel ? _kPrimary : Colors.grey.shade300)),
                    child: Text(_formatRadius(r), style: TextStyle(fontSize: 12,
                        fontWeight: sel ? FontWeight.bold : FontWeight.normal,
                        color: sel ? Colors.white : Colors.grey.shade700))));
              }).toList())),
            const SizedBox(height: 10),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(children: kAllProfessionKeys.map((key) {
                final sel = geo.selectedProfessions.contains(key);
                final icon = kProfessionIcons[key] ?? Icons.handyman_outlined;
                return GestureDetector(
                  onTap: () {
                    final current = List<String>.from(geo.selectedProfessions);
                    sel ? current.remove(key) : current.add(key);
                    geo.setProfessionFilter(current);
                  },
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    margin: const EdgeInsets.only(right: 8),
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                    decoration: BoxDecoration(
                      color: sel ? _kPrimary : Colors.grey.shade100,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: sel ? _kPrimary : Colors.grey.shade300)),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      Icon(icon, size: 13,
                          color: sel ? Colors.white : Colors.grey.shade600),
                      const SizedBox(width: 5),
                      Text(key.tr(), style: TextStyle(fontSize: 12,
                          color: sel ? Colors.white : Colors.grey.shade700,
                          fontWeight: sel ? FontWeight.bold : FontWeight.normal)),
                    ])));
              }).toList())),
          ])),
        Expanded(
          child: geo.isLoading
              ? const Center(child: CircularProgressIndicator(color: _kPrimary))
              : Builder(builder: (context) {
                  final myUid = FirebaseAuth.instance.currentUser?.uid;
                  final visible = geo.nearbyCraftsmen
                      .where((item) => item.craftsman.id != myUid)
                      .toList();
                  if (visible.isEmpty) {
                    return Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
                      Container(
                        padding: const EdgeInsets.all(24),
                        decoration: BoxDecoration(
                          color: _kPrimary.withOpacity(0.07), shape: BoxShape.circle),
                        child: Icon(Icons.search_off, size: 48,
                            color: _kPrimary.withOpacity(0.4))),
                      const SizedBox(height: 16),
                      Text('noCraftsmenFound'.tr(),
                          style: const TextStyle(fontWeight: FontWeight.bold,
                              fontSize: 16, color: Color(0xFF1E293B))),
                    ]));
                  }
                  return RefreshIndicator(
                      onRefresh: geo.refresh,
                      child: ListView.builder(
                        padding: const EdgeInsets.fromLTRB(16, 16, 16, 100),
                        itemCount: visible.length,
                        itemBuilder: (ctx, i) {
                          final item = visible[i];
                          return _CraftsmanCard(
                            craftsman: item.craftsman,
                            distance: item.formattedDistance,
                            onTap: () => Navigator.push(ctx,
                                MaterialPageRoute(builder: (_) =>
                                    CraftsmanDetailScreen(craftsman: item.craftsman))));
                        }));
                })),
      ]);
    });
  }
}

// ── Broadcast card ────────────────────────────────────────────────────────────
/// Karta dopytu (hromadného alebo z neho vzniknutého) — používa ju aj záložka Dopyty.
/// [order] = objednávka, ktorá z dopytu vznikla (ak už existuje).
class RequestOverviewCard extends StatelessWidget {
  final ServiceRequest request;
  final WorkOrder? order;
  const RequestOverviewCard({super.key, required this.request, this.order});

  @override
  Widget build(BuildContext context) {
    final r               = request;
    final interestedCount = r.interestedCraftsmanIds.length;
    final isOpen          = r.status == ServiceRequestStatus.open;
    final isFilled        = (r.rawData['status'] ?? '').toString() == 'filled';
    final profLabel       = r.profession.startsWith('prof_')
        ? r.profession.tr() : r.profession;

    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: isOpen && interestedCount > 0
            ? Border.all(color: _kPrimary, width: 1.5)
            : Border.all(color: _kPrimary.withOpacity(0.08)),
        boxShadow: [BoxShadow(
          color: isOpen && interestedCount > 0
              ? _kPrimary.withOpacity(0.1) : Colors.black.withOpacity(0.05),
          blurRadius: 16, offset: const Offset(0, 4))]),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [

        // Header
        Container(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
          decoration: BoxDecoration(
            gradient: LinearGradient(colors: [
              _kDeep.withOpacity(0.06), _kAccent.withOpacity(0.04)],
              begin: Alignment.topLeft, end: Alignment.bottomRight),
            borderRadius: const BorderRadius.vertical(top: Radius.circular(20))),
          child: Row(children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: _kPrimary.withOpacity(0.12),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: _kPrimary.withOpacity(0.25))),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                const Icon(Icons.handyman_outlined, size: 12, color: _kPrimary),
                const SizedBox(width: 5),
                Text(profLabel, style: const TextStyle(color: _kPrimary,
                    fontSize: 12, fontWeight: FontWeight.bold)),
              ])),
            const SizedBox(width: 8),
            Expanded(child: Text(r.category.tr(), // v176
                style: TextStyle(color: Colors.grey.shade600, fontSize: 12),
                overflow: TextOverflow.ellipsis)),
            if ((r.craftsmanId ?? '').isNotEmpty) // zz6: chat s vybranym remeselnikom
              OpenChatButton(
                  otherUserId: r.craftsmanId!,
                  otherUserName: r.craftsmanName ?? '',
                  requestId: r.id,
                  customerId: r.customerId,
                  craftsmanId: r.craftsmanId),
            _StatusBadge(status: r.status, filled: isFilled),
          ])),

        // Stav podľa cenových ponúk (čaká sa na zákazníka / bez ponuky / zrušená ponuka)
        if (r.quoteState != QuoteState.none)
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 0),
            child: QuoteStateBanner(raw: r.rawData, compact: true)),

        // Body
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 0),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            // v177: cielený dopyt – meno predajcu
            if (r.rawData['targetCraftsmanId'] != null) ...[
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: _kPrimary.withOpacity(0.08),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: _kPrimary.withOpacity(0.25))),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  const Icon(Icons.person_pin_outlined, size: 14, color: _kPrimary),
                  const SizedBox(width: 6),
                  Flexible(child: Text(
                    'bc_target_chip'.tr(namedArgs: {'name': (r.rawData['targetCraftsmanName'] ?? '').toString()}),
                    style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: _kPrimary),
                    overflow: TextOverflow.ellipsis)),
                ])),
              const SizedBox(height: 10),
            ],

            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Colors.grey.shade50,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.grey.shade200)),
              child: Text(r.description,
                  maxLines: 2, overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 13,
                      color: Colors.grey.shade700, height: 1.4))),
            const SizedBox(height: 10),

            // Info chips
            Wrap(spacing: 8, runSpacing: 6, children: [
              if (r.budget != null)
                _chip(Icons.payments_outlined,
                    '${r.budget!.toStringAsFixed(0)} ${Markets.of(r.market).symbol}', Colors.green),
              _chip(Icons.schedule_outlined,
                  _timeframeLabel(r.timeframe), Colors.blue),
              _chip(Icons.access_time_outlined,
                  _formatDate(r.createdAt), Colors.grey),
            ]),
            const SizedBox(height: 12),

            // ── FIX: Column instead of Row to prevent overflow ──────────
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [

              // Interested badge — full width
              // v195zb: pri zrušenom/uzavretom dopyte bez záujemcov sa „čaká sa na ponuku“ nezobrazuje
              if (isOpen || interestedCount > 0) Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: interestedCount > 0
                      ? Colors.green.shade50 : Colors.grey.shade100,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                      color: interestedCount > 0
                          ? Colors.green.shade300 : Colors.grey.shade300)),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(Icons.people_outline, size: 14,
                      color: interestedCount > 0
                          ? Colors.green.shade700 : Colors.grey.shade500),
                  const SizedBox(width: 6),
                  Flexible(child: Text(
                    interestedCount > 0
                        ? 'openRequests_interested_count'.tr(namedArgs: {
                            'count': interestedCount.toString()})
                        : (r.rawData['targetCraftsmanId'] != null ? 'bc_target_waiting' : 'waitingForCraftsmen').tr(namedArgs: {'name': (r.rawData['targetCraftsmanName'] ?? '').toString()}), // v176
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w500,
                        color: interestedCount > 0
                            ? Colors.green.shade700 : Colors.grey.shade500),
                    overflow: TextOverflow.ellipsis)),
                ])),

              if (isOpen) RequestInfoBanner(requestId: r.id, onEdit: () => Navigator.push(context, MaterialPageRoute(builder: (_) => BroadcastRequestScreen(existingRequest: r)))), // zz36
              // Action button — only if open & interested
              if (isOpen && interestedCount > 0) ...[
                if (!r.quoteRequired) ...[
                  // v46-hourly-flow
                  const SizedBox(height: 8),
                  Text('hourlyFlowCardHint'.tr(),
                      style: TextStyle(fontSize: 12, height: 1.35,
                          color: Colors.grey.shade700)),
                ],
                const SizedBox(height: 8),
                GestureDetector(
                  onTap: () => Navigator.push(context,
                      MaterialPageRoute(builder: (_) =>
                          RequestInterestedScreen(request: r))),
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(colors: [_kDeep, _kPrimary],
                        begin: Alignment.topLeft, end: Alignment.bottomRight),
                      borderRadius: BorderRadius.circular(12),
                      boxShadow: [BoxShadow(color: _kPrimary.withOpacity(0.3),
                        blurRadius: 6, offset: const Offset(0, 2))]),
                    child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                      const Icon(Icons.people_alt_outlined,
                          color: Colors.white, size: 15),
                      const SizedBox(width: 6),
                      Text('viewInterested'.tr(), style: const TextStyle(
                          color: Colors.white, fontWeight: FontWeight.bold,
                          fontSize: 13)),
                    ]))),
              ] else if (order != null) ...[
                const SizedBox(height: 8),
                GestureDetector(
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
                    ]))),
              ] else if (r.isCancelled) ...[
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 12),
                  decoration: BoxDecoration(
                    color: Colors.grey.shade100,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Colors.grey.shade300)),
                  child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                    Icon(Icons.cancel_outlined, size: 14, color: Colors.grey.shade600),
                    const SizedBox(width: 6),
                    Flexible(child: Text(
                        r.cancelReason == 'customer'
                            ? 'requestCancelledByCustomer'.tr()
                            : r.cancelReason == 'auto_expired'
                                ? 'requestCancelledExpired'.tr()
                                : 'requestStatusCancelled'.tr(),
                        style: TextStyle(fontSize: 12, color: Colors.grey.shade700,
                            fontWeight: FontWeight.w500))),
                  ])),
              ] else if (!isOpen) ...[
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  decoration: BoxDecoration(
                    color: Colors.green.shade50,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Colors.green.shade200)),
                  child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                    Icon(Icons.check_circle_outline,
                        size: 14, color: Colors.green.shade700),
                    const SizedBox(width: 6),
                    Text(r.craftsmanName != null && r.craftsmanName!.isNotEmpty
                        ? 'requestSelectedInfo'.tr(namedArgs: {'name': r.craftsmanName!})
                        : 'requestAlreadyHandled'.tr(), style: TextStyle(
                        fontSize: 12, color: Colors.green.shade700,
                        fontWeight: FontWeight.w500)),
                  ])),
              ],
            ]),

            // „Stále aktuálne“ — len keď systém poslal kontrolu a zákazník ešte nepotvrdil
            if (isOpen && _needsStillActiveConfirm(r)) ...[
              const SizedBox(height: 10),
              _StillActiveBanner(requestId: r.id),
            ],

            const SizedBox(height: 10),
            const Divider(height: 1, color: Color(0xFFEFF2F7)),
            const SizedBox(height: 10),

            // Upraviť / Zrušiť (len otvorený dopyt); inak len „Skryť z prehľadu“
            if (isOpen) Row(children: [
              Expanded(child: GestureDetector(
                onTap: () => Navigator.push(context,
                    MaterialPageRoute(builder: (_) =>
                        BroadcastRequestScreen(existingRequest: r))),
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
                onTap: () async {
                  final ok = await showDialog<bool>(
                    context: context,
                    builder: (_) => Dialog(
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(20)),
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(mainAxisSize: MainAxisSize.min, children: [
                          Container(
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: Colors.red.withOpacity(0.08),
                              shape: BoxShape.circle),
                            child: Icon(Icons.delete_outline_rounded,
                                color: Colors.red.shade500, size: 30)),
                          const SizedBox(height: 16),
                          Text('requestCancelTitle'.tr(), style: const TextStyle(
                              fontSize: 18, fontWeight: FontWeight.bold)),
                          const SizedBox(height: 8),
                          Text('$profLabel — ${r.category}\n\n${'requestCancelDesc'.tr()}',
                              textAlign: TextAlign.center,
                              style: TextStyle(fontSize: 13,
                                  color: Colors.grey.shade500)),
                          const SizedBox(height: 24),
                          Row(children: [
                            Expanded(child: GestureDetector(
                              onTap: () => Navigator.pop(context, false),
                              child: Container(
                                padding: const EdgeInsets.symmetric(vertical: 13),
                                decoration: BoxDecoration(
                                  color: Colors.grey.shade100,
                                  borderRadius: BorderRadius.circular(12)),
                                child: Center(child: Text('requestCancelNo'.tr(),
                                    style: const TextStyle(fontWeight: FontWeight.w600,
                                        color: Colors.black54)))))),
                            const SizedBox(width: 12),
                            Expanded(child: GestureDetector(
                              onTap: () => Navigator.pop(context, true),
                              child: Container(
                                padding: const EdgeInsets.symmetric(vertical: 13),
                                decoration: BoxDecoration(
                                  color: Colors.red,
                                  borderRadius: BorderRadius.circular(12),
                                  boxShadow: [BoxShadow(
                                    color: Colors.red.withOpacity(0.3),
                                    blurRadius: 8, offset: const Offset(0, 3))]),
                                child: Center(child: Text('requestCancelConfirm'.tr(),
                                    style: const TextStyle(color: Colors.white,
                                        fontWeight: FontWeight.bold)))))),
                          ]),
                        ]))));
                  if (ok == true) {
                    final messenger = ScaffoldMessenger.of(context);
                    try {
                      await ServiceRequestService.cancelRequest(r.id);
                      messenger.showSnackBar(SnackBar(
                          content: Text('requestCancelledSnack'.tr()),
                          backgroundColor: Colors.green));
                    } catch (e) {
                      messenger.showSnackBar(SnackBar(
                          content: Text(e.toString().replaceFirst('Exception: ', '')),
                          backgroundColor: Colors.red));
                    }
                  }
                },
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
            ]) else if (r.status == ServiceRequestStatus.pending && r.cameFromBroadcast &&
                order == null && !isFilled)
              _PendingSelectionActions(request: r)
            else if (r.status != ServiceRequestStatus.pending ||
                order != null || isFilled)
              GestureDetector(
                onTap: () => ServiceRequestService.hideRequestForCustomer(r.id),
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  decoration: BoxDecoration(
                    color: Colors.grey.shade100,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Colors.grey.shade300)),
                  child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                    Icon(Icons.visibility_off_outlined, size: 15, color: Colors.grey.shade700),
                    const SizedBox(width: 6),
                    Text('requestHideBtn'.tr(), style: TextStyle(
                        color: Colors.grey.shade700, fontWeight: FontWeight.bold, fontSize: 13)),
                  ]))),
            const SizedBox(height: 14),
          ])),
      ]));
  }

  Widget _chip(IconData icon, String label, Color color) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
    decoration: BoxDecoration(
      color: color.withOpacity(0.08),
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: color.withOpacity(0.2))),
    child: Row(mainAxisSize: MainAxisSize.min, children: [
      Icon(icon, size: 12, color: color.withOpacity(0.8)),
      const SizedBox(width: 5),
      Text(label, style: TextStyle(fontSize: 12,
          color: color.withOpacity(0.9), fontWeight: FontWeight.w500)),
    ]));

  String _formatDate(DateTime dt) {
    final diff = DateTime.now().difference(dt);
    if (diff.inMinutes < 60) return 'minutesAgo'.tr(namedArgs: {'min': diff.inMinutes.toString()});
    if (diff.inHours < 24)   return 'hoursAgo'.tr(namedArgs: {'hrs': diff.inHours.toString()});
    return 'daysAgo'.tr(namedArgs: {'days': diff.inDays.toString()});
  }

  String _timeframeLabel(String tf) {
    const map = {
      'asap':       'timeframe_asap',
      '1_3_days':   'timeframe_1_3_days',
      '1_2_weeks':  'timeframe_1_2_weeks',
      '1_3_months': 'timeframe_1_3_months',
      '3_6_months': 'timeframe_3_6_months',
      'over_6_months': 'timeframe_over_6_months',
      'no_rush':    'timeframe_no_rush',
    };
    final key = map[tf];
    return key != null ? key.tr() : tf;
  }
}

/// Systém poslal kontrolu „je dopyt ešte aktuálny?“ (staleCheck1At/2At) a zákazník
/// ju zatiaľ nepotvrdil (keepAliveAt) ani na dopyt medzitým nepribudol nový záujem.
bool _needsStillActiveConfirm(ServiceRequest r) {
  DateTime? ts(dynamic v) => v is Timestamp ? v.toDate() : null;
  final c1 = ts(r.rawData['staleCheck1At']);
  final c2 = ts(r.rawData['staleCheck2At']);
  DateTime? check = c1;
  if (c2 != null && (check == null || c2.isAfter(check))) check = c2;
  if (check == null) return false;
  final ka = ts(r.rawData['keepAliveAt']);
  if (ka != null && !ka.isBefore(check)) return false;
  for (final e in r.rawData.entries) {
    if (e.key.startsWith('interest_') && e.value is Map) {
      final t = ts((e.value as Map)['timestamp']);
      if (t != null && t.isAfter(check)) return false;
    }
  }
  return true;
}

class _StillActiveBanner extends StatefulWidget {
  final String requestId;
  const _StillActiveBanner({required this.requestId});
  @override
  State<_StillActiveBanner> createState() => _StillActiveBannerState();
}

class _StillActiveBannerState extends State<_StillActiveBanner> {
  bool _busy = false;

  Future<void> _confirm() async {
    setState(() => _busy = true);
    try {
      await FirebaseFunctions.instanceFor(region: 'europe-west1')
          .httpsCallable('confirmRequestStillActive')
          .call({'requestId': widget.requestId});
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('requestStillActive_ok'.tr()),
          backgroundColor: Colors.green));
    } catch (e) {
      if (mounted) {
        setState(() => _busy = false);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text('requestStillActive_err'.tr()),
            backgroundColor: Colors.red));
      }
    }
  }

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
    decoration: BoxDecoration(
      color: Colors.green.shade50,
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: Colors.green.shade200)),
    child: Row(children: [
      Expanded(child: Text('requestStillActive_q'.tr(),
          style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600,
              color: Colors.green.shade800))),
      const SizedBox(width: 8),
      TextButton(
        onPressed: _busy ? null : _confirm,
        style: TextButton.styleFrom(
          foregroundColor: Colors.green.shade800,
          backgroundColor: Colors.white,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
              side: BorderSide(color: Colors.green.shade300))),
        child: _busy
            ? const SizedBox(width: 14, height: 14,
                child: CircularProgressIndicator(strokeWidth: 2))
            : Text('requestStillActive_btn'.tr(),
                style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold))),
    ]));
}

/// Dopyt po výbere remeselníka, kým nevznikla objednávka: dokončiť objednávku alebo zmeniť výber.
class _PendingSelectionActions extends StatefulWidget {
  final ServiceRequest request;
  const _PendingSelectionActions({required this.request});
  @override
  State<_PendingSelectionActions> createState() => _PendingSelectionActionsState();
}

class _PendingSelectionActionsState extends State<_PendingSelectionActions> {
  bool _busy = false;

  Future<void> _continue() async {
    final r = widget.request;
    final cid = r.craftsmanId;
    if (cid == null || cid.isEmpty) return;
    setState(() => _busy = true);
    try {
      final doc = await FirebaseFirestore.instance.collection('craftsmen').doc(cid).get();
      if (!doc.exists) throw Exception('craftsman');
      final craftsman = Craftsman.fromFirestore(doc);
      if (!mounted) return;
      await Navigator.push(context, MaterialPageRoute(
          builder: (_) => CreateWorkOrderScreen(
              craftsman: craftsman,
              serviceRequestId: r.id,
              initialProfession: r.profession)));
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('${'error'.tr()}: $e'), backgroundColor: Colors.red));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _change() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text('requestChangeChoiceTitle'.tr()),
        content: Text('requestChangeChoiceDesc'.tr()),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false),
              child: Text('requestCancelNo'.tr())),
          TextButton(onPressed: () => Navigator.pop(ctx, true),
              child: Text('requestChangeChoiceBtn'.tr())),
        ]));
    if (ok != true || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    try {
      await ServiceRequestService.reopenRequest(widget.request.id);
      messenger.showSnackBar(SnackBar(
          content: Text('requestReopenedSnack'.tr()), backgroundColor: Colors.green));
    } catch (e) {
      messenger.showSnackBar(SnackBar(
          content: Text(e.toString().replaceFirst('Exception: ', '')),
          backgroundColor: Colors.red));
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text('requestPendingHint'.tr(),
          style: TextStyle(fontSize: 12, height: 1.35, color: Colors.grey.shade700)),
      const SizedBox(height: 8),
      Row(children: [
        Expanded(child: GestureDetector(
          onTap: _busy ? null : _continue,
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 10),
            decoration: BoxDecoration(
              gradient: const LinearGradient(colors: [_kDeep, _kPrimary],
                begin: Alignment.topLeft, end: Alignment.bottomRight),
              borderRadius: BorderRadius.circular(12)),
            child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              const Icon(Icons.assignment_turned_in_outlined, color: Colors.white, size: 15),
              const SizedBox(width: 6),
              Flexible(child: Text('requestContinueOrderBtn'.tr(),
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Colors.white,
                      fontWeight: FontWeight.bold, fontSize: 13))),
            ])))),
        const SizedBox(width: 10),
        Expanded(child: GestureDetector(
          onTap: _busy ? null : _change,
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 10),
            decoration: BoxDecoration(
              color: _kPrimary.withOpacity(0.06),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: _kPrimary.withOpacity(0.2))),
            child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              const Icon(Icons.swap_horiz, size: 16, color: _kPrimary),
              const SizedBox(width: 6),
              Flexible(child: Text('requestChangeChoiceBtn'.tr(),
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: _kPrimary,
                      fontWeight: FontWeight.bold, fontSize: 13))),
            ])))),
      ]),
    ]);
}

// ── Status badge ──────────────────────────────────────────────────────────────
class _StatusBadge extends StatelessWidget {
  final ServiceRequestStatus status;
  final bool filled; // server zapísal status "filled" (dopyt obsadený objednávkou)
  const _StatusBadge({required this.status, this.filled = false});

  @override
  Widget build(BuildContext context) {
    final cfg = {
      ServiceRequestStatus.open:     (_kPrimary,     'requestOpen'),
      ServiceRequestStatus.pending:  (Colors.orange, 'statusPending'),
      ServiceRequestStatus.accepted: (Colors.green,  'requestAcceptedStatus'),
      ServiceRequestStatus.declined: (Colors.red,    'requestDeclinedStatus'),
      ServiceRequestStatus.expired:  (Colors.grey,   'requestExpiredStatus'),
      ServiceRequestStatus.cancelled: (Colors.grey,  'requestStatusCancelled'),
    };
    final (Color, String)? entry =
        filled ? (Colors.green, 'requestStatusFilled') : cfg[status];
    final color = entry?.$1 ?? _kPrimary;
    final label = entry != null ? entry.$2.tr() : '';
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

// ── Craftsman card ────────────────────────────────────────────────────────────
class _CraftsmanCard extends StatelessWidget {
  final Craftsman craftsman;
  final String distance;
  final VoidCallback onTap;
  const _CraftsmanCard({required this.craftsman, required this.distance, required this.onTap});

  @override
  Widget build(BuildContext context) {
    String lbl(String s) => s.startsWith('prof_') ? s.tr() : s;
    final sk = craftsman.skills.isNotEmpty ? craftsman.skills : [craftsman.profession];
    final _ordered = [...sk.where((s) => !isGoodsProfession(s)), ...sk.where(isGoodsProfession)];
    final profLabel = _ordered.length > 1
        ? '${lbl(_ordered.first)} +${_ordered.length - 1}' : lbl(_ordered.first);

    return GestureDetector(
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.only(bottom: 14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: _kPrimary.withOpacity(0.08)),
          boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.05),
            blurRadius: 16, offset: const Offset(0, 4))]),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(children: [
            Container(
              width: 64, height: 64,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: _kPrimary.withOpacity(0.2), width: 2)),
              child: ClipOval(child: craftsman.profileImage != null
                  ? Image.network(craftsman.profileImage!, fit: BoxFit.cover)
                  : Container(color: _kPrimary.withOpacity(0.1),
                      child: const Icon(Icons.handyman, size: 28, color: _kPrimary)))),
            const SizedBox(width: 14),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Expanded(child: Text(craftsman.name, style: const TextStyle(
                    fontWeight: FontWeight.bold, fontSize: 15,
                    color: Color(0xFF1E293B)),
                    overflow: TextOverflow.ellipsis)),
                if (craftsman.isPrivate)
                  Container(
                    margin: const EdgeInsets.only(right: 6),
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                    decoration: BoxDecoration(
                      color: Colors.orange.withOpacity(0.12),
                      borderRadius: BorderRadius.circular(10)),
                    child: Text('provider_private'.tr(), style: TextStyle(
                        fontSize: 10, fontWeight: FontWeight.w600,
                        color: Colors.orange.shade800))),
                if (craftsman.isVerified)
                  Container(
                    padding: const EdgeInsets.all(3),
                    decoration: BoxDecoration(
                      color: _kPrimary.withOpacity(0.08), shape: BoxShape.circle),
                    child: const Icon(Icons.verified, size: 14, color: _kPrimary)),
              ]),
              const SizedBox(height: 4),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  gradient: LinearGradient(colors: [
                    _kPrimary.withOpacity(0.12), _kAccent.withOpacity(0.08)],
                    begin: Alignment.topLeft, end: Alignment.bottomRight),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: _kPrimary.withOpacity(0.2))),
                child: Text(profLabel, style: const TextStyle(
                    fontSize: 11, color: _kPrimary, fontWeight: FontWeight.w600))),
              if (craftsman.cityName != null) ...[
                const SizedBox(height: 5),
                Row(children: [
                  Icon(Icons.location_on, size: 12, color: Colors.grey.shade400),
                  const SizedBox(width: 3),
                  Expanded(child: Text(craftsman.fullAddress ?? craftsman.cityName!,
                      maxLines: 1, overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12, color: Colors.grey.shade500))),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                    decoration: BoxDecoration(
                      color: _kPrimary.withOpacity(0.08),
                      borderRadius: BorderRadius.circular(10)),
                    child: Text('· $distance', style: TextStyle(
                        fontSize: 11, color: _kPrimary, fontWeight: FontWeight.bold))),
                ]),
              ],
              const SizedBox(height: 6),
              Row(children: [
                Container(
                  padding: const EdgeInsets.all(3),
                  decoration: BoxDecoration(
                    color: Colors.amber.withOpacity(0.15),
                    borderRadius: BorderRadius.circular(6)),
                  child: const Icon(Icons.star_rounded, size: 13, color: Colors.amber)),
                const SizedBox(width: 4),
                Text(craftsman.rating.toStringAsFixed(1), style: const TextStyle(
                    fontSize: 12, fontWeight: FontWeight.bold)),
                const SizedBox(width: 3),
                Text('(${craftsman.reviewCount})', style: TextStyle(
                    fontSize: 11, color: Colors.grey.shade400)),
                if (craftsman.skills.isNotEmpty && craftsman.skills.every(isGoodsProfession)) ...[
                  const Spacer(),
                  Text('cp_sellsGoods'.tr(), style: const TextStyle(
                      fontSize: 12, fontWeight: FontWeight.w600, color: _kPrimary)),
                ] else if ((craftsman.displayRateForCustomer ?? 0) > 0) ...[
                  const Spacer(),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(colors: [_kDeep, _kPrimary],
                        begin: Alignment.topLeft, end: Alignment.bottomRight),
                      borderRadius: BorderRadius.circular(12)),
                    child: Text(
                      '${craftsman.displayRateForCustomer!.toStringAsFixed(0)} ${craftsman.currencySymbol}/h${craftsman.showsVatTag ? ' ${'price_incl_vat'.tr()}' : ''}',
                      style: const TextStyle(fontSize: 12, color: Colors.white,
                          fontWeight: FontWeight.bold))),
                ],
              ]),
            ])),
            const SizedBox(width: 8),
            OpenChatButton( // zz6:
                otherUserId: craftsman.id,
                otherUserName: craftsman.name),
            Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: _kPrimary.withOpacity(0.08),
                borderRadius: BorderRadius.circular(10)),
              child: const Icon(Icons.chevron_right, color: _kPrimary, size: 18)),
          ]))));
  }
}
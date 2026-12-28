// lib/screens/customer/inspection_payment_screen.dart
//
// Zákazník vybral remeselníka na obhliadku → zhrnutie + platba cez Stripe
// PaymentSheet. Výber je platný až po úspešnej platbe (stav obhliadky
// nastavuje server). Nič sa neúčtuje pri zadaní dopytu.

import 'package:flutter/material.dart';
import 'package:flutter_stripe/flutter_stripe.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:easy_localization/easy_localization.dart';
import '../../services/inspection_service.dart';
import '../../utils/markets.dart';
import '../../utils/inspection_deposit_texts.dart'; // zz26

const _kPrimary = Color(0xFF2563EB);
const _kBg      = Color(0xFFF0F4FF);
const _kMerchantName = 'Susedko s.r.o.';
const _kGooglePayTestEnv = false;

class InspectionPaymentScreen extends StatefulWidget {
  final String requestId;
  final String craftsmanId;
  final String craftsmanName;
  final String? proposedDates;
  const InspectionPaymentScreen({
    super.key,
    required this.requestId,
    required this.craftsmanId,
    required this.craftsmanName,
    this.proposedDates,
  });

  @override
  State<InspectionPaymentScreen> createState() => _InspectionPaymentScreenState();
}

class _InspectionPaymentScreenState extends State<InspectionPaymentScreen> {
  bool _paying = false;
  String? _error;
  double _fee = InspectionService.defaultFee;
  String _market = 'SK';
  bool _direct = false;
  DepositConfig _dep = DepositConfig.off; // zz26: záloha cez Susedko
  bool _consent = false;
  bool get _isDirectUi => _direct && !_dep.enabled;

  @override
  void initState() {
    super.initState();
    InspectionService.isDirect().then((d) {
      if (mounted) setState(() => _direct = d);
    });
    InspectionService.marketOf(widget.craftsmanId).then((m) async {
      final f = await InspectionService.fee(market: m);
      final dc = await InspectionService.depositConfig(m); // zz26
      if (mounted) setState(() { _market = m; _fee = f; _dep = dc; });
    });
  }

  String _mapError(FirebaseFunctionsException e) {
    final m = e.message ?? '';
    if (m.contains('MAX_INSPECTIONS')) return 'inspection_err_max'.tr();
    if (m.contains('REQUEST_CLOSED')) return 'inspection_err_closed'.tr();
    if (m.contains('ALREADY_PAID')) return 'inspection_err_already'.tr();
    return m.isEmpty ? e.toString() : m;
  }

  Future<void> _pay() async {
    if (_dep.enabled && !_consent) { // zz26: súhlas s podmienkami zrušenia
      setState(() => _error = DepositTexts.of(context, 'consent_needed'));
      return;
    }
    setState(() { _paying = true; _error = null; });
    try {
      final r = await InspectionService.createPayment(
          requestId: widget.requestId, craftsmanId: widget.craftsmanId);
      if (r['direct'] == true) {
        // Nový model: bez Stripe, poplatok sa platí remeselníkovi pri obhliadke.
        if (!mounted) return;
        Navigator.pop(context, true);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text('cm_insp_chosen_waiting'.tr()),
            backgroundColor: Colors.green));
        return;
      }
      await Stripe.instance.initPaymentSheet(
        paymentSheetParameters: SetupPaymentSheetParameters(
          paymentIntentClientSecret: r['clientSecret'] as String,
          merchantDisplayName: _kMerchantName,
          style: ThemeMode.system,
          googlePay: PaymentSheetGooglePay(
              merchantCountryCode: 'SK',
              currencyCode: 'eur',
              testEnv: _kGooglePayTestEnv),
          billingDetailsCollectionConfiguration:
              const BillingDetailsCollectionConfiguration(
                  name: CollectionMode.automatic,
                  email: CollectionMode.automatic),
        ),
      );
      await Stripe.instance.presentPaymentSheet();
      // Stav nastaví server (webhook); sync ho len dorovná, ak je webhook pomalší.
      await InspectionService.syncPayment(r['inspectionId'] as String);
      if (!mounted) return;
      Navigator.pop(context, true);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('inspection_paid_snack'.tr()),
          backgroundColor: Colors.green));
    } on FirebaseFunctionsException catch (e) {
      setState(() => _error = _mapError(e));
    } on StripeException catch (e) {
      if (e.error.code != FailureCode.Canceled) {
        setState(() => _error = e.error.localizedMessage ?? 'error'.tr());
      }
    } catch (e) {
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _paying = false);
    }
  }

  /// zz26: pravidlá modelu "záloha cez Susedko" so skutočnými sumami.
  List<Widget> _depositRules() {
    String m(double v) => Markets.format(v, marketCode: _market);
    final rules = <String>[
      DepositTexts.of(context, 'r_pay', args: {'fee': m(_fee)}),
      DepositTexts.of(context, 'r_deduct', args: {'fee': m(_fee)}),
      DepositTexts.of(context, 'r_early', args: {
        'refund': m(_fee - _dep.earlyCancelFee), 'keep': m(_dep.earlyCancelFee)}),
      DepositTexts.of(context, 'r_late', args: {
        'craft': m(_dep.lateCraftsmanAmount), 'rest': m(_fee - _dep.lateCraftsmanAmount)}),
      DepositTexts.of(context, 'r_noshow'),
      DepositTexts.of(context, 'r_noquote', args: {
        'refund': m(_fee - _dep.susedkoFee), 'keep': m(_dep.susedkoFee)}),
    ];
    return [
      for (final t in rules)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Icon(Icons.check_circle_outline, size: 16, color: _kPrimary),
            const SizedBox(width: 8),
            Expanded(child: Text(t, style: const TextStyle(fontSize: 12.5, height: 1.4))),
          ])),
    ];
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _kBg,
      appBar: AppBar(
        title: Text('inspection_pay_title'.tr()),
        backgroundColor: _kPrimary, foregroundColor: Colors.white),
      body: SafeArea(child: ListView(padding: const EdgeInsets.all(16), children: [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
              color: Colors.white, borderRadius: BorderRadius.circular(16)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              const Icon(Icons.home_repair_service_outlined, color: _kPrimary),
              const SizedBox(width: 10),
              Expanded(child: Text(widget.craftsmanName,
                  style: const TextStyle(
                      fontSize: 17, fontWeight: FontWeight.bold))),
            ]),
            if ((widget.proposedDates ?? '').isNotEmpty) ...[
              const SizedBox(height: 10),
              Text('${'inspection_proposed_dates'.tr()}: ${widget.proposedDates}',
                  style: TextStyle(fontSize: 13, color: Colors.grey.shade700)),
            ],
            const Divider(height: 28),
            Row(children: [
              Expanded(child: Text('inspection_fee_label'.tr(),
                  style: const TextStyle(fontSize: 15))),
              Text(Markets.format(_fee, marketCode: _market),
                  style: const TextStyle(
                      fontSize: 20, fontWeight: FontWeight.bold, color: _kPrimary)),
            ]),
          ])),
        if (_isDirectUi) ...[
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
                color: Colors.white, borderRadius: BorderRadius.circular(16)),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Icon(Icons.info_outline, size: 18, color: _kPrimary),
              const SizedBox(width: 8),
              Expanded(child: Text('cm_insp_direct_info'.tr() + '\n\n' + 'cm_cash_hint'.tr(), // v49-cash

                  style: const TextStyle(fontSize: 12.5, height: 1.4))),
            ])),
        ],
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
              color: Colors.white, borderRadius: BorderRadius.circular(16)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (_dep.enabled) ..._depositRules(),
            if (!_dep.enabled) for (final k in const [
              'inspection_rule_deduct', 'inspection_rule_refund_noshow',
              'inspection_rule_refund_noquote', 'inspection_rule_cancel',
            ])
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Icon(Icons.check_circle_outline, size: 16, color: _kPrimary),
                  const SizedBox(width: 8),
                  Expanded(child: Text(InspectionService.localize(k.tr(namedArgs: {'fee': _fee.toStringAsFixed(0)}), _market),
                      style: const TextStyle(fontSize: 12.5, height: 1.4))),
                ])),
          ])),
        if (_dep.enabled) // zz26: súhlas s podmienkami zrušenia
          CheckboxListTile(
            value: _consent,
            onChanged: _paying ? null : (v) => setState(() => _consent = v == true),
            controlAffinity: ListTileControlAffinity.leading,
            contentPadding: EdgeInsets.zero,
            title: Text(DepositTexts.of(context, 'consent'),
                style: const TextStyle(fontSize: 13, height: 1.4))),
        if (_error != null) ...[
          const SizedBox(height: 12),
          Text(_error!, style: const TextStyle(color: Colors.red)),
        ],
        const SizedBox(height: 18),
        SizedBox(height: 52, child: ElevatedButton(
          onPressed: (_paying || (_dep.enabled && !_consent)) ? null : _pay,
          style: ElevatedButton.styleFrom(
              backgroundColor: _kPrimary, foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
          child: _paying
              ? const SizedBox(width: 22, height: 22,
                  child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
              : Text((_isDirectUi ? 'cm_insp_choose_btn'.tr() : InspectionService.localize('inspection_pay_btn'.tr(
                  namedArgs: {'fee': _fee.toStringAsFixed(0)}), _market)),
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
        )),
      ])),
    );
  }
}

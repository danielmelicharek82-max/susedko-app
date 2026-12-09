// lib/screens/craftsman/craftsman_interests_list.dart
// v143 — Remeselník: „Moje záujmy“ = hromadné dopyty, o ktoré prejavil záujem, aj s ich stavom
// (čaká na výber / vybraný ty / vybraný iný / zrušený / uzavretý). Zobrazuje sa v Otvorených zákazkách
// po prepnutí hore. Dotaz arrayContains nepotrebuje index; triedime v appke.

import 'package:flutter/material.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:intl/intl.dart';
import '../../models/service_request.dart';

const _kPrimary = Color(0xFF2563EB);

enum _Kind { waiting, me, other, cancelled, closed }

class CraftsmanInterestsList extends StatelessWidget {
  const CraftsmanInterestsList({super.key});

  _Kind _kindOf(ServiceRequest r, String uid) {
    final raw = r.rawData;
    final status = (raw['status'] ?? '').toString();
    final type = (raw['type'] ?? '').toString();
    if (status == 'cancelled') return _Kind.cancelled;
    if (status == 'expired') return _Kind.closed;
    if (status == 'filled') {
      return raw['filledByCraftsmanId'] == uid ? _Kind.me : _Kind.other;
    }
    if (type == 'broadcast' && status == 'open') return _Kind.waiting;
    if (type == 'direct') {
      final cid = raw['craftsmanId'];
      if (cid == uid) return _Kind.me;
      if (cid != null) return _Kind.other;
    }
    return _Kind.closed;
  }

  @override
  Widget build(BuildContext context) {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return const SizedBox();
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: FirebaseFirestore.instance
          .collection('service_requests')
          .where('interestedCraftsmanIds', arrayContains: uid)
          .snapshots(),
      builder: (ctx, snap) {
        if (snap.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator(color: _kPrimary));
        }
        if (snap.hasError) {
          return Center(child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text('${'error'.tr()}: ${snap.error}',
                textAlign: TextAlign.center)));
        }
        final list = (snap.data?.docs ?? [])
            .map(ServiceRequest.fromFirestore)
            .toList()
          ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
        if (list.isEmpty) {
          return Center(child: Padding(
            padding: const EdgeInsets.all(32),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Container(
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                    color: _kPrimary.withOpacity(0.07), shape: BoxShape.circle),
                child: Icon(Icons.pan_tool_outlined,
                    size: 48, color: _kPrimary.withOpacity(0.4))),
              const SizedBox(height: 16),
              Text('interestsEmpty'.tr(), textAlign: TextAlign.center,
                  style: const TextStyle(fontWeight: FontWeight.bold,
                      fontSize: 16, color: Color(0xFF1E293B))),
              const SizedBox(height: 6),
              Text('interestsEmptyDesc'.tr(), textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 13,
                      color: Colors.grey.shade500, height: 1.5)),
            ])));
        }
        return ListView.builder(
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 100),
          itemCount: list.length,
          itemBuilder: (c, i) => _card(list[i], _kindOf(list[i], uid)));
      });
  }

  Widget _card(ServiceRequest r, _Kind kind) {
    late final Color color;
    late final IconData icon;
    late final String label;
    late final String hint;
    switch (kind) {
      case _Kind.waiting:
        color = Colors.green; icon = Icons.hourglass_top_rounded;
        label = 'interestStatusWaiting'.tr(); hint = 'interestHintWaiting'.tr();
        break;
      case _Kind.me:
        color = _kPrimary; icon = Icons.verified_outlined;
        label = 'interestStatusMe'.tr(); hint = 'interestHintMe'.tr();
        break;
      case _Kind.other:
        color = Colors.orange; icon = Icons.person_off_outlined;
        label = 'interestStatusOther'.tr(); hint = 'interestHintOther'.tr();
        break;
      case _Kind.cancelled:
        color = Colors.grey; icon = Icons.cancel_outlined;
        label = 'interestStatusCancelled'.tr(); hint = 'interestHintCancelled'.tr();
        break;
      case _Kind.closed:
        color = Colors.grey; icon = Icons.lock_outline;
        label = 'interestStatusClosed'.tr(); hint = 'interestHintClosed'.tr();
        break;
    }
    final prof = r.profession.startsWith('prof_') ? r.profession.tr() : r.profession;
    final dateStr = DateFormat('d. MMM yyyy').format(r.createdAt);

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withOpacity(0.25)),
        boxShadow: [BoxShadow(
            color: color.withOpacity(0.06),
            blurRadius: 16, offset: const Offset(0, 4))]),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Container(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
          decoration: BoxDecoration(
            color: color.withOpacity(0.05),
            borderRadius: const BorderRadius.vertical(top: Radius.circular(20))),
          child: Row(children: [
            Flexible(child: Text(prof, overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.bold,
                    fontSize: 13, color: _kPrimary))),
            const SizedBox(width: 8),
            Expanded(child: Text(r.category.tr(), overflow: TextOverflow.ellipsis,
                style: TextStyle(color: Colors.grey.shade600, fontSize: 12))),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: color.withOpacity(0.12),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: color.withOpacity(0.3))),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(icon, size: 11, color: color),
                const SizedBox(width: 4),
                Text(label, style: TextStyle(
                    color: color, fontSize: 11, fontWeight: FontWeight.bold)),
              ])),
          ])),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.grey.shade50,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.grey.shade200)),
              child: Text(r.description, maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 13,
                      color: Colors.grey.shade700, height: 1.4))),
            const SizedBox(height: 8),
            Row(children: [
              Icon(Icons.calendar_today_outlined,
                  size: 12, color: Colors.grey.shade400),
              const SizedBox(width: 5),
              Text(dateStr, style: TextStyle(
                  color: Colors.grey.shade500, fontSize: 12)),
            ]),
            const SizedBox(height: 8),
            Text(hint, style: TextStyle(
                fontSize: 12.5, height: 1.4, color: Colors.grey.shade700)),
          ])),
      ]));
  }
}

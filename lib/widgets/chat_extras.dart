// lib/widgets/chat_extras.dart  (zy)
// Pomocné prvky chatu: upozornenie na skryté kontakty, poznámka pod maskovanou správou,
// tlačidlo "Vytvoriť objednávku" (len pre zákazníka v rozhovore s remeselníkom).
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:easy_localization/easy_localization.dart';
import '../models/craftsman.dart';
import '../screens/customer/create_work_order_screen.dart';

/// Malý text nad poľom na písanie správy.
class ChatContactHint extends StatelessWidget {
  const ChatContactHint({super.key});
  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        color: const Color(0xFFF8FAFC),
        padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
        child: Row(children: [
          Icon(Icons.lock_outline_rounded, size: 13, color: Colors.grey.shade500),
          const SizedBox(width: 6),
          Expanded(
              child: Text('cht_contact_hint'.tr(),
                  style: TextStyle(fontSize: 11, color: Colors.grey.shade600, height: 1.3))),
        ]),
      );
}

/// Poznámka pod správou, v ktorej server skryl kontakt (pole masked == true).
Widget chatMaskedNote(Map<String, dynamic> data, bool isMe) {
  if (data['masked'] != true) return const SizedBox.shrink();
  return Padding(
    padding: const EdgeInsets.only(top: 4),
    child: Text('cht_masked_note'.tr(),
        style: TextStyle(
            fontSize: 11,
            fontStyle: FontStyle.italic,
            color: isMe ? Colors.white70 : Colors.grey.shade600)),
  );
}

/// Tlačidlo v AppBare: zákazník vytvorí objednávku u remeselníka, s ktorým si píše.
/// Ak druhá strana nie je remeselník (alebo ide o remeselníka samotného), nič nezobrazí.
class ChatOrderButton extends StatelessWidget {
  final String craftsmanId;
  const ChatOrderButton({super.key, required this.craftsmanId});

  @override
  Widget build(BuildContext context) {
    final me = FirebaseAuth.instance.currentUser?.uid;
    if (me == null || me == craftsmanId) return const SizedBox.shrink();
    return FutureBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      future: FirebaseFirestore.instance.collection('craftsmen').doc(craftsmanId).get(),
      builder: (context, snap) {
        if (snap.data == null || !snap.data!.exists) return const SizedBox.shrink();
        return TextButton.icon(
          style: TextButton.styleFrom(foregroundColor: Colors.white),
          icon: const Icon(Icons.assignment_add, size: 18),
          label: Text('cht_order_btn'.tr()),
          onPressed: () {
            Navigator.push(
                context,
                MaterialPageRoute(
                    builder: (_) => CreateWorkOrderScreen(
                        craftsman: Craftsman.fromFirestore(snap.data!))));
          },
        );
      },
    );
  }
}

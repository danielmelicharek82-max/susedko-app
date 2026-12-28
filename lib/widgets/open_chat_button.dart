// zz6: male okruhle tlacidlo "Napisat" pre karty remeselnikov / dopytov
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:easy_localization/easy_localization.dart';
import '../screens/chat_screen.dart';
import '../services/chat_service.dart';

class OpenChatButton extends StatelessWidget {
  final String otherUserId;
  final String otherUserName;
  /// Ak su zname oba ID a dopyt, otvori sa chat ako spodny panel (rovnako ako pri objednavkach).
  final String? requestId;
  final String? customerId;
  final String? craftsmanId;
  final Color color;
  const OpenChatButton({
    super.key,
    required this.otherUserId,
    required this.otherUserName,
    this.requestId,
    this.customerId,
    this.craftsmanId,
    this.color = const Color(0xFF2563EB),
  });

  Future<void> _open(BuildContext context) async {
    final me = FirebaseAuth.instance.currentUser;
    if (me == null || otherUserId.isEmpty || otherUserId == me.uid) return;
    final nav = Navigator.of(context);
    if (requestId != null && customerId != null && craftsmanId != null) {
      await showServiceRequestChat(context,
          requestId: requestId!,
          customerId: customerId!,
          craftsmanId: craftsmanId!,
          otherUserName: otherUserName);
      return;
    }
    final conversationId = await ChatService()
        .getOrCreateConversation(userId1: me.uid, userId2: otherUserId);
    nav.push(MaterialPageRoute(
        builder: (_) => ChatScreen(
            conversationId: conversationId, receiverId: otherUserId)));
  }

  @override
  Widget build(BuildContext context) {
    return const SizedBox.shrink(); // zz48: chat vypnuty
  }

  // ignore: unused_element
  Widget _zz48OldBuild(BuildContext context) {
    final me = FirebaseAuth.instance.currentUser;
    if (me == null || otherUserId.isEmpty || otherUserId == me.uid) {
      return const SizedBox.shrink();
    }
    return Tooltip(
      message: 'craftsmanDetail_message'.tr(),
      child: GestureDetector(
        onTap: () => _open(context),
        child: Container(
          margin: const EdgeInsets.only(right: 8),
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
              color: color.withOpacity(0.1), shape: BoxShape.circle),
          child: Icon(Icons.chat_bubble_outline_rounded,
              size: 16, color: color)),
      ),
    );
  }
}

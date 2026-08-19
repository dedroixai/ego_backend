import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/constants/app_spacing.dart';
import '../../core/errors/app_exception.dart';
import '../../core/theme/app_colors.dart';
import '../../models/message.dart';
import '../../widgets/feedback/empty_state.dart';
import '../../widgets/feedback/error_state.dart';
import '../../widgets/feedback/loading_indicator.dart';
import '../auth/current_ego_user_controller.dart';
import 'chat_controller.dart';

/// One chat thread - reached from (1) Application Details, once a
/// business has accepted a worker's application (job-scoped, both
/// sides), or (2) a `WorkerCard` on the Business dashboard's Nearby
/// Workers ("contact this worker directly," job-less). See
/// `ChatController`'s doc comment for the job-scoped-vs-job-less
/// distinction.
///
/// No real-time transport (no websockets/Firestore in this app) - stays
/// current via a plain periodic poll while this screen is open, on top
/// of the initial load and post-send update (see `ChatController.poll`'s
/// doc comment for why that's silent-on-failure, unlike a real refresh).
class ChatScreen extends ConsumerStatefulWidget {
  const ChatScreen({super.key, required this.otherUserId, this.jobId, this.otherUserName});

  final String otherUserId;
  final String? jobId;
  /// Display-only, passed by whichever screen navigated here (Message
  /// itself carries no name) - falls back to a generic title if the
  /// caller didn't have one on hand.
  final String? otherUserName;

  @override
  ConsumerState<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends ConsumerState<ChatScreen> {
  final _controller = TextEditingController();
  final _scrollController = ScrollController();
  Timer? _pollTimer;
  bool _isSending = false;

  ({String otherUserId, String? jobId}) get _key => (otherUserId: widget.otherUserId, jobId: widget.jobId);

  @override
  void initState() {
    super.initState();
    _pollTimer = Timer.periodic(const Duration(seconds: 4), (_) {
      ref.read(chatControllerProvider(_key).notifier).poll();
    });
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    _controller.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final content = _controller.text.trim();
    if (content.isEmpty || _isSending) return;

    setState(() => _isSending = true);
    try {
      await ref.read(chatControllerProvider(_key).notifier).send(content);
      _controller.clear();
      _scrollToBottom();
    } catch (error) {
      if (!mounted) return;
      final message = error is AppException ? error.message : 'Could not send that message. Please try again.';
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
    } finally {
      if (mounted) setState(() => _isSending = false);
    }
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scrollController.hasClients) return;
      _scrollController.animateTo(
        _scrollController.position.maxScrollExtent,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final chatState = ref.watch(chatControllerProvider(_key));
    final myUserId = ref.watch(egoUserProvider).value?.userId;

    ref.listen(chatControllerProvider(_key), (previous, next) {
      if (previous?.value?.length != next.value?.length) _scrollToBottom();
    });

    return Scaffold(
      appBar: AppBar(title: Text(widget.otherUserName ?? 'Chat')),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: chatState.when(
                loading: () => const LoadingIndicator(message: 'Loading conversation...'),
                error: (error, _) => ErrorState(
                  message: error is AppException ? error.message : 'Something went wrong. Please try again.',
                  onRetry: () => ref.read(chatControllerProvider(_key).notifier).refresh(),
                ),
                data: (messages) {
                  if (messages.isEmpty) {
                    return const EmptyState(
                      icon: Icons.chat_bubble_outline,
                      message: 'No messages yet. Say hello!',
                    );
                  }
                  return ListView.builder(
                    controller: _scrollController,
                    padding: const EdgeInsets.all(AppSpacing.md),
                    itemCount: messages.length,
                    itemBuilder: (context, index) {
                      final message = messages[index];
                      final isMine = message.senderId == myUserId;
                      return _MessageBubble(message: message, isMine: isMine);
                    },
                  );
                },
              ),
            ),
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.all(AppSpacing.sm),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _controller,
                      textInputAction: TextInputAction.send,
                      minLines: 1,
                      maxLines: 4,
                      decoration: const InputDecoration(hintText: 'Type a message...'),
                      onSubmitted: (_) => _send(),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.xs),
                  IconButton.filled(
                    onPressed: _isSending ? null : _send,
                    icon: _isSending
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                          )
                        : const Icon(Icons.send),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MessageBubble extends StatelessWidget {
  const _MessageBubble({required this.message, required this.isMine});

  final Message message;
  final bool isMine;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: isMine ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 4),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.75),
        decoration: BoxDecoration(
          color: isMine ? AppColors.accent : AppColors.surface,
          borderRadius: BorderRadius.only(
            topLeft: const Radius.circular(16),
            topRight: const Radius.circular(16),
            bottomLeft: Radius.circular(isMine ? 16 : 4),
            bottomRight: Radius.circular(isMine ? 4 : 16),
          ),
        ),
        child: Text(
          message.content,
          style: TextStyle(color: isMine ? Colors.white : AppColors.textPrimary),
        ),
      ),
    );
  }
}

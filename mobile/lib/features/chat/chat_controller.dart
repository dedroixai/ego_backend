import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers.dart';
import '../../models/message.dart';

/// One chat thread with [otherUserId] - [jobId] is `null` for the
/// general (job-less) "direct contact" thread, or a job ID for that
/// job's conversation (only reachable once the backend confirms an
/// accepted match - see `MessageService.send_message`'s docstring). The
/// two are genuinely separate threads with the same person, matching the
/// backend's own model (backend/app/models/message.py's doc comment).
///
///     ChatScreen -> chatControllerProvider((otherUserId, jobId)) -> MessageRepository
///     -> ApiClient -> POST/GET /api/v1/messages... -> FastAPI
class ChatController extends AsyncNotifier<List<Message>> {
  ChatController(this.otherUserId, this.jobId);

  final String otherUserId;
  final String? jobId;

  @override
  FutureOr<List<Message>> build() => _fetch();

  Future<List<Message>> _fetch() {
    return ref.read(messageRepositoryProvider).listThread(otherUserId, jobId: jobId);
  }

  /// Pull-to-refresh - shows a real error if the fetch fails (Riverpod's
  /// normal `AsyncError` handling), unlike [poll].
  Future<void> refresh() async {
    state = await AsyncValue.guard(_fetch);
  }

  /// Background polling (`ChatScreen`'s periodic timer - there is no
  /// real-time/websocket transport in this app, see
  /// backend/app/api/v1/endpoints/messages.py's module docstring for why
  /// this is a plain REST poll). Deliberately silent on failure - a
  /// transient network blip every few seconds must never blank out an
  /// otherwise-working chat with an error screen; the last successfully
  /// loaded messages just stay shown until the next poll succeeds.
  Future<void> poll() async {
    try {
      final messages = await _fetch();
      state = AsyncData(messages);
    } on Exception {
      // silent - see doc comment above
    }
  }

  /// Sends, then appends the real (server-confirmed) message to state -
  /// never a locally-fabricated optimistic message, since a job-scoped
  /// send can genuinely fail authorization (the match could be
  /// withdrawn/rejected between screens) and this app's standing
  /// principle is to never show a fake "sent" state before the backend
  /// actually confirms it (same discipline `ApplyButton` follows).
  /// Rethrows on failure - the caller (`ChatScreen`) shows the real
  /// error.
  Future<void> send(String content) async {
    final sent = await ref
        .read(messageRepositoryProvider)
        .sendMessage(receiverId: otherUserId, content: content, jobId: jobId);
    state = AsyncData([...(state.value ?? const []), sent]);
  }
}

final chatControllerProvider =
    AsyncNotifierProvider.family<ChatController, List<Message>, ({String otherUserId, String? jobId})>(
      (arg) => ChatController(arg.otherUserId, arg.jobId),
    );

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app_controller.dart';

/// The REVO question being answered, wherever it was asked, so the chat shows
/// the wait, the answer or the problem for questions from Home and Cards too.
class ChatProgress {
  const ChatProgress({this.status, this.prompt, this.error, this.answers = 0});

  /// What REVO is doing, or null when nothing is being answered.
  final String? status;

  /// The question [error] is about.
  final String? prompt;
  final String? error;

  /// Counts answers, so a new one can be told from a rebuild.
  final int answers;

  bool get waiting => status != null;
}

final chatProgressProvider =
    NotifierProvider<ChatProgressNotifier, ChatProgress>(
      ChatProgressNotifier.new,
    );

class ChatProgressNotifier extends Notifier<ChatProgress> {
  @override
  ChatProgress build() {
    // Nothing of one account stays for the next, also when a link signs in
    // another account without signing out first.
    final app = ref.read(appControllerProvider.notifier);
    var session = app.sessionGeneration;
    ref.listen(appControllerProvider, (before, now) {
      if (app.sessionGeneration == session &&
          before?.isAuthenticated == now.isAuthenticated) {
        return;
      }
      session = app.sessionGeneration;
      state = const ChatProgress();
    });
    return const ChatProgress();
  }

  /// Ends the wait when nothing else has: an answer or a problem stays.
  void settle() {
    if (ref.mounted && state.waiting) clear();
  }

  void waiting(String status) =>
      state = ChatProgress(status: status, answers: state.answers);

  void answered() => state = ChatProgress(answers: state.answers + 1);

  void failed(String prompt, String error) => state = ChatProgress(
    prompt: prompt,
    error: error,
    answers: state.answers,
  );

  void clear() => state = ChatProgress(answers: state.answers);
}

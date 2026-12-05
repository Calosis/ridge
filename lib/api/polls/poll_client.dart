import '../../data/content_json.dart';
import '../../data/portal/student_models.dart';
import '../../data/services/uct_products.dart';
import '../portal/student_portal.dart';

class PollClient {
  PollClient(this.portal);

  final StudentPortal portal;

  Future<List<QuickPoll>> load({bool history = false}) async {
    final user = portal.personId;
    if (!portal.authenticated || user == null) {
      throw const PortalException(
        'Sign in with UCT to view your quick polls.',
        requiresLogin: true,
      );
    }

    final value = await portal.productValue(
      '/cmrest/polls/getPolls/283/${history ? 0 : 1}',
      query: history ? null : {'code': pollUserCode(user)},
    );
    final rows = value is List
        ? value
        : value is Map
        ? value['data']
        : null;
    if (rows is! List) {
      throw const PortalException('UCT returned an unexpected poll list.');
    }

    return records(rows)
        .map(QuickPoll.fromJson)
        .where((p) => history ? p.answered : p.enabled && !p.answered)
        .toList()
      ..sort(
        (a, b) =>
            (b.posted ?? DateTime(1970)).compareTo(a.posted ?? DateTime(1970)),
      );
  }

  Future<void> respond(
    QuickPoll poll, {
    required Set<String> answers,
    String text = '',
  }) async {
    final user = portal.personId;
    if (!portal.authenticated || user == null) {
      throw const PortalException(
        'Sign in to submit your response.',
        requiresLogin: true,
      );
    }

    final valid = poll.answers.map((a) => scalar(a['answerId'])).toSet();
    if (poll.characterLimit != null && text.length > poll.characterLimit!) {
      throw const PortalException(
        'Your response is longer than this poll allows.',
      );
    }
    if (poll.freeText
        ? text.trim().isEmpty
        : answers.isEmpty ||
              !valid.containsAll(answers) ||
              (!poll.multiple && answers.length != 1)) {
      throw const PortalException('Choose a response before submitting.');
    }

    final ids =
        (poll.freeText
                ? poll.answers.take(1).map((a) => scalar(a['answerId']))
                : answers)
            .map((id) => int.tryParse(id) ?? id)
            .toList();
    final value = await portal.productValue(
      '/cmrest/polls/addPollResponse/283',
      body: {
        'answerId': ids,
        'pollOccurrenceId': int.tryParse(poll.occurrence) ?? poll.occurrence,
        'pollId': int.tryParse(poll.id) ?? poll.id,
        'freeTextResponse': text.trim(),
        'code': pollUserCode(user),
      },
    );
    if ((num.tryParse(scalar(value is Map ? value['data'] : value)) ?? 0) <=
        0) {
      throw const PortalException(
        'UCT did not confirm your response. Refresh before trying again.',
      );
    }
  }

  Future<Map<String, dynamic>> results(QuickPoll poll) => portal.productJson(
    '/cmrest/polls/admin/getPollResponsesStats/283/${Uri.encodeComponent(poll.occurrence)}/1',
  );
}

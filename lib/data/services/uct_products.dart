import 'dart:convert';

import 'package:crypto/crypto.dart';

import '../content_json.dart';
import '../portal/student_models.dart';

Iterable<({String id, String name, Map<String, dynamic> config})>
productInstances(Map<String, dynamic> startup) sync* {
  dynamic products = startup['products'];
  if (products is String) {
    try {
      products = jsonDecode(products);
    } catch (_) {
      return;
    }
  }
  for (final product in records(object(products)['product'])) {
    final raw = object(product['instances'])['instance'];
    for (final item in raw is List ? records(raw) : [object(raw)]) {
      dynamic config = item['config'];
      if (config is String) {
        try {
          config = jsonDecode(config);
        } catch (_) {
          continue;
        }
      }
      yield (
        id: scalar(item['id']),
        name: scalar(product['name']),
        config: object(config),
      );
    }
  }
}

List<String> richBlocks(Object? value) {
  final blocks = object(value)['ast'];
  if (blocks is! List) return [];

  final result = <String>[];
  for (final block in blocks) {
    if (block is! List ||
        block.length < 2 ||
        block[0] != 'block' ||
        block[1] is! List) {
      continue;
    }
    final detail = block[1] as List;
    if (detail.length < 3 || detail[2] is! List) continue;
    final text = (detail[2] as List).whereType<List>().map((part) {
      if (part.length < 2 || part[1] is! List) return '';
      final inside = part[1] as List;
      return inside.length > 1 ? scalar(inside[1]) : '';
    }).join();
    if (text.trim().isNotEmpty) result.add(plainText(text));
  }
  return result;
}

/// Explicit whitelist: published content/settings only, never vendor credentials.
Map<String, dynamic> publishedProducts(Map<String, dynamic> startup) {
  final result = <String, dynamic>{};
  for (final product in productInstances(startup)) {
    final c = product.config, g = object(c['general']);
    if (product.name == 'LIST') {
      final categories = records(
        object(object(c['vendor'])['configItems'])['categories'],
      );
      result[product.id] = {
        'name': product.name,
        'title': c['screenTitle'],
        'categories': categories
            .map(
              (category) => {
                'title': category['categoryTitle'],
                'filter': category['filter'],
                'action': category['action'],
                'items': records(category['itemsArray'])
                    .map(
                      (i) => {
                        for (final k in [
                          'itemTitle',
                          'description',
                          'url',
                          'image',
                        ])
                          if (i[k] != null) k: i[k],
                      },
                    )
                    .toList(),
              },
            )
            .toList(),
      };
    } else if (product.name == 'PRIMO') {
      result[product.id] = {
        'name': product.name,
        'title': c['screenTitle'],
        'baseUrl': g['baseUrl'],
        'vid': g['vid'],
        'lang': g['lang'],
      };
    } else if (product.name == 'POLLS') {
      result[product.id] = {
        'name': product.name,
        'title': c['screenTitle'],
        'text': c['text'],
        'results': object(c['results'])['enableResults'] == true,
        'help': richBlocks(object(c['helpPage'])['helpPageBody']),
        'acknowledgement': richBlocks(
          object(c['actionText'])['actionTextBody'],
        ),
      };
    }
  }
  return result;
}

class FaqEntry {
  FaqEntry({
    required this.category,
    required this.title,
    required this.description,
    required this.url,
  }) : id = sha256
           .convert(utf8.encode('$category|$title'))
           .toString()
           .substring(0, 20);

  final String id;
  final String category;
  final String title;
  final String description;
  final String url;

  static List<FaqEntry> parse(Map<String, dynamic> product) =>
      records(product['categories'])
          .expand(
            (c) => records(c['items']).map(
              (i) => FaqEntry(
                category: plainText(c['title']),
                title: plainText(i['itemTitle']),
                description: scalar(i['description']),
                url: scalar(i['url']),
              ),
            ),
          )
          .toList();
}

class QuickPoll {
  QuickPoll.fromJson(this.raw) : poll = object(raw['poll']);

  final Map<String, dynamic> raw;
  final Map<String, dynamic> poll;

  String get id => scalar(raw['pollId']);

  String get occurrence => scalar(raw['pollOccurrenceId']);

  String get question => plainText(poll['question']);

  String get responseType => scalar(poll['responseType']);

  bool get freeText => responseType == 'FreeTextResponse';

  bool get multiple => responseType != 'SingleSelection';

  bool get anonymous => poll['anon'] == true;

  bool get wellbeing => poll['wellbeingPoll'] == true;

  int? get characterLimit {
    final n = int.tryParse(scalar(answers.firstOrNull?['charLimit']));
    return n != null && n > 0 ? n : null;
  }

  List<String> responseMessage(Set<String> selected, List<String> fallback) {
    dynamic value = raw['useActionText'] == true ? raw['actionText'] : null;
    if (!multiple || freeText) {
      final choice = answers
          .where((a) => freeText || selected.contains(scalar(a['answerId'])))
          .firstOrNull;
      if (choice?['useActionText'] == true) value = choice?['actionText'];
    }
    if (value is String) {
      try {
        value = jsonDecode(value);
      } catch (_) {
        return fallback;
      }
    }
    final blocks = richBlocks(value);
    return blocks.isEmpty ? fallback : blocks;
  }

  bool get answered =>
      scalar(raw['selectedAnswer']).isNotEmpty &&
      scalar(raw['selectedAnswer']) != '0';

  bool get enabled =>
      raw['enabled'] == true || raw['enabled'] == 1 || raw['enabled'] == 'true';

  DateTime? get posted => portalDate(raw['startDate']);

  DateTime? get responded => portalDate(raw['selectedAnswerCreatedDate']);

  List<Map<String, dynamic>> get answers {
    final value = poll['pollAnswers'];
    final list = value is Map
        ? value.values
              .whereType<Map>()
              .map((e) => Map<String, dynamic>.from(e))
              .toList()
        : records(value);
    list.sort(
      (a, b) => (int.tryParse(scalar(a['answerOrder'])) ?? 0).compareTo(
        int.tryParse(scalar(b['answerOrder'])) ?? 0,
      ),
    );
    return list;
  }
}

/// UCT's number in the addresses of CampusM.
const _organisation = '283';

String pollUserCode(String personId) {
  var hash = 0;
  for (final unit in '$_organisation$personId'.codeUnits) {
    hash = (hash * 31 + unit).toSigned(32);
  }
  return '$hash#$personId';
}

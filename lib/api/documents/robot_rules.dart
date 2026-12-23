import 'dart:convert';
import 'dart:typed_data';

/// What a site's robots.txt asks of programs that read it (RFC 9309).
class RobotRules {
  const RobotRules._(
    this._rules, {
    this._none = false,
    this.wantsPauses = false,
  });

  /// [status] and [bytes] of the answer for /robots.txt.
  factory RobotRules.of(int status, Uint8List bytes) {
    // Without the file everything may be read. While the site is broken it
    // cannot say so.
    if (status >= 500) return const RobotRules._([], none: true);
    if (status != 200) return const RobotRules._([]);
    final text = utf8.decode(bytes, allowMalformed: true);
    return RobotRules._(
      _read(text),
      wantsPauses: RegExp(
        r'^\s*crawl-delay\s*:\s*0*[1-9]',
        caseSensitive: false,
        multiLine: true,
      ).hasMatch(text),
    );
  }

  final List<({bool allow, RegExp path, int length})> _rules;
  final bool _none;

  /// Whether the site asks anybody for a pause between requests.
  final bool wantsPauses;

  /// Whether [address] may be read. The longest rule that fits decides.
  bool allow(Uri address) {
    if (_none) return false;
    final path = address.hasQuery
        ? '${address.path}?${address.query}'
        : address.path;
    var length = -1, allowed = true;
    for (final rule in _rules) {
      if (rule.length < length || !rule.path.hasMatch(path)) continue;
      allowed = rule.allow || (rule.length == length && allowed);
      length = rule.length;
    }
    return allowed;
  }

  static const _name = 'campusreader';

  static List<({bool allow, RegExp path, int length})> _read(String text) {
    final forAll = <({bool allow, RegExp path, int length})>[];
    final forUs = <({bool allow, RegExp path, int length})>[];
    var named = false, everybody = false, us = false, agents = false;
    for (final line in const LineSplitter().convert(text)) {
      final said = line.split('#').first;
      final colon = said.indexOf(':');
      if (colon < 0) continue;
      final key = said.substring(0, colon).trim().toLowerCase();
      final value = said.substring(colon + 1).trim();
      if (key == 'user-agent') {
        if (!agents) everybody = us = false;
        agents = true;
        everybody |= value == '*';
        us |= value.toLowerCase() == _name;
        named |= us;
        continue;
      }
      if (key != 'allow' && key != 'disallow') continue;
      agents = false;
      if (value.isEmpty) continue;
      final rule = (
        allow: key == 'allow',
        path: _pattern(value),
        length: value.length,
      );
      if (everybody) forAll.add(rule);
      if (us) forUs.add(rule);
    }
    return named ? forUs : forAll;
  }

  static RegExp _pattern(String value) {
    final end = value.endsWith(r'$');
    final path = end ? value.substring(0, value.length - 1) : value;
    return RegExp(
      '^${path.split('*').map(RegExp.escape).join('.*')}${end ? r'$' : ''}',
    );
  }
}

const _day = '(?:Mon|Tues|Wednes|Thurs|Fri|Satur|Sun)day';
const _month =
    '(?:January|February|March|April|May|June|July|August|September|October|'
    r'November|December|(?:Jan|Feb|Mar|Apr|Jun|Jul|Aug|Sept?|Oct|Nov|Dec)\b)';
const _date =
    r'(?:\d{1,2}(?:st|nd|rd|th)?(?: of)? '
    '$_month'
    r'(?:,? 20\d\d)?|'
    '$_month'
    r' \d{1,2}(?:st|nd|rd|th)?\b(?:,? 20\d\d)?|'
    r'20\d\d-\d\d-\d\d|\d{1,2}/\d{1,2}/20\d\d)';
const _time =
    r'(?:(?:[01]?\d|2[0-3])[:hH][0-5]\d(?: ?[ap]m\b)?|'
    r'(?:1[0-2]|[1-9])(?:\.[0-5]\d)? ?(?:am|pm|AM|PM)\b)';
const _times = '$_time(?: ?(?:to|until|till|and|–|-) ?$_time)?';

final _when = RegExp(
  r'(?<![\w/.:-])(?:'
  '(?:$_day(?:,? (?:the )?$_date)?|$_date)(?:,? (?:at |from |by )?$_times)?|'
  '$_times'
  r')(?![\w/])',
);

/// The dates and times in [text], such as "Thursday 15 October, 14:00". Only
/// what can be told without guessing.
Iterable<Match> mailWhens(String text) => _when.allMatches(text);

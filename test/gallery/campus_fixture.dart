import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart' show LatLng;
import 'package:material_ui/material_ui.dart';
import 'package:ridge/api/portal/student_portal.dart';
import 'package:ridge/app/campus_store.dart';
import 'package:ridge/data/live/live.dart';
import 'package:ridge/data/campus/uct_content.dart';
import 'package:ridge/data/campus_info/campus_sources.dart';
import 'package:ridge/data/shuttles/shuttle_timetable.dart';
import 'package:ridge/theme/ridge_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _crs = Epsg3857();
const _tilt = 8 * math.pi / 180;

// A pixel at zoom 17 is about a metre in Cape Town, so the synthetic campus is
// drawn in metres around its centre.
final _origin = _crs.latLngToOffset(const LatLng(-33.9576, 18.4607), 17);

LatLng _at(double x, double y) => _crs.offsetToLatLng(
  _origin +
      Offset(
        x * math.cos(_tilt) - y * math.sin(_tilt),
        x * math.sin(_tilt) + y * math.cos(_tilt),
      ),
  17,
);

typedef _Spot = (String name, String kind, double x, double y);

/// Public building names at made-up positions.
const _upper = <_Spot>[
  ('Sarah Baartman Hall', 'b', -52, -8),
  ('Molly Blackburn Hall', 'b', -96, 26),
  ('Chancellor Oppenheimer Library', 'b', -92, 66),
  ('Leslie Social Science Building', 'b', -48, 92),
  ('Leslie Commerce Building', 'b', -40, 132),
  ('Neville Alexander Building', 'b', -24, 172),
  ('A C Jordan Building', 'b', -58, -62),
  ('Robert Leslie Building Annexe', 'b', -100, 116),
  ('John Day Building', 'b', -118, -70),
  ('PD Hahn Building', 'b', -62, -122),
  ('RW James Building', 'b', -112, -146),
  ('HW Pearson Building', 'b', -66, -176),
  ('Computer Science Building', 'b', 26, -172),
  ('Menzies Building', 'b', 30, -112),
  ('Snape Building', 'b', 34, -64),
  ('New Engineering Building', 'b', -132, -110),
  ('Centlivres Building', 'b', 32, -14),
  ('Mathematics Building', 'b', -104, -14),
  ('Kramer Law Building', 'b', 200, 250),
  ('Steve Biko Students’ Union', 'b', -140, 8),
  ('Bremner Building', 'b', 230, 180),
  ('Hoerikwaggo Building', 'b', -146, 62),
  ('Beattie Building', 'b', 26, 116),
  ('Student Wellness Service', 'm', 176, 206),
  ('Sports Centre', 'b', -170, -36),
  ('ScLT Computer Lab', 'l', -84, -118),
  ('Menzies Lab 3', 'l', 38, -118),
  ('Computer Science Senior Lab', 'l', 32, -180),
  ('Library Knowledge Commons', 'l', -84, 74),
  ('Commerce Computer Lab', 'l', -34, 126),
  ('Leslie Social 2B Lab', 'l', -56, 98),
  ('Upper Campus Student Orientation Lab for First Years', 'l', -132, 14),
  ('Smuts Hall', 'r', 66, -58),
  ('Fuller Hall', 'r', 66, 66),
  ('Graca Machel Hall', 'r', 270, 120),
  ('Kopano Residence', 'r', 262, 28),
  ('Baxter Hall', 'r', 300, 206),
  ('North Stop Parking', 'p', 82, -236),
  ('Rugby Fields Parking P4', 'p', 112, -10),
  ('Madiba Circle Parking', 'p', -196, 70),
  ('South Campus Parking P1', 'p', 108, 152),
  ('Upper Campus North', 's', 24, -226),
  ('Upper Campus South', 's', 40, 214),
  ('Kramer', 's', 214, 268),
  ('Tugwell', 's', 290, 96),
];

const _hiddingh = <_Spot>[
  ('Michaelis Main Building', 'b', -4300, -3300),
  ('Hiddingh Hall Library', 'b', -4270, -3260),
  ('Little Theatre', 'b', -4330, -3230),
  ('Hiddingh Computer Lab', 'l', -4260, -3310),
];

const _groups = {
  'b': 'Buildings',
  'l': 'Computer labs',
  'r': 'Student Housing - Residences',
  'p': 'Parking',
  'm': 'Medical Facilities',
  's': 'Shuttle stops',
};

Map<String, dynamic> _map(String id, String name, List<_Spot> spots) => {
  'code': id,
  'desc': name,
  'locations': [
    for (final group in _groups.entries)
      if (spots.any((spot) => spot.$2 == group.key))
        {
          'code': group.key,
          'desc': group.value,
          'positions': [
            for (final (index, spot) in spots.indexed)
              if (spot.$2 == group.key) '$id-$index',
          ],
          if (group.key == 'l') 'realTimeData': 'Y',
          if (group.key == 'l') 'realTimeServiceName': 'labs',
        },
  ],
};

ShuttleRoute _route(
  String number,
  String name,
  List<String> stops,
) => ShuttleRoute(
  id: 'route-$number',
  number: number,
  name: name,
  notice: '',
  sourceUrl: 'https://example.test/route-$number',
  checkedAt: DateTime.now(),
  tabs: [
    Timetable(
      label: 'Monday - Sunday',
      gid: '0',
      rows: [
        stops,
        for (var hour = 0; hour < 24; hour++)
          for (var minute = 7; minute < 60; minute += 20)
            [
              for (var i = 0; i < stops.length; i++)
                '${((hour * 60 + minute + i * 6) ~/ 60 % 24).toString().padLeft(2, '0')}:'
                    '${((hour * 60 + minute + i * 6) % 60).toString().padLeft(2, '0')}',
            ],
      ],
    ),
  ],
);

/// UCT's list of buildings, as its website might have it.
const _listed = [
  ('Menzies Building', 'Upper Campus', 'F4'),
  ('Baxter Theatre', 'Lower Campus', 'K9'),
  ('Bremner Building', 'Lower Campus', 'H7'),
  ('Department of Construction Economics and Management', 'Upper Campus', 'F5'),
  ('Snape Building', 'Upper Campus', 'F3'),
  ('Leslie Commerce Building', 'Upper Campus', 'E6'),
  ('Michaelis School of Fine Art', 'Hiddingh Campus', 'B2'),
  ('Graduate School of Business', 'Breakwater Campus', 'A1'),
  ('Barnard Fuller Building', 'Medical Campus', 'C4'),
];

String _buildings() =>
    '<table><tr><th>Building</th><th>Campus</th><th>Map co-ordinates</th></tr>'
    '${[
      for (final (name, campus, grid) in [..._listed, for (var i = 1; i <= 16; i++) ('Sample Office $i', 'Upper Campus', 'D$i')]) '<tr><td>$name</td><td>$campus</td><td>$grid</td></tr>',
    ].join()}</table>';

/// Made-up rules, long enough to be read as a guide.
const _parking =
    '<h2>Sample rules</h2>'
    '<p>Everybody who parks at the sample campus shows a sample disc.</p>'
    '<p>Sample students may use the P4 parking area after 16:00.</p>'
    '<p>The rest of this page is only here to be long enough. It says nothing '
    'about any other parking area, and nothing that anybody should go by.</p>';

/// The hours of one library for the week of the pictures.
final _hours = jsonEncode({
  'locations': [
    {
      'lid': 1,
      'name': 'Chancellor Oppenheimer Library',
      'weeks': [
        {
          for (var day = 19; day <= 25; day++)
            'day $day': {
              'date': '2026-10-$day',
              'times': {
                'status': 'open',
                'hours': [
                  {'from': '8:00am', 'to': '10:00pm'},
                ],
              },
              'rendered': '8am – 10pm',
            },
        },
      ],
    },
  ],
});

/// What official pages say in tests, read at 09:30 on the morning of the
/// pictures: the buildings, the hours of one library and a page about parking.
/// Each request goes to [asked].
LiveData campusLive({
  bool Function()? online,
  void Function(Uri address)? asked,
  LiveStorage? storage,
  DateTime Function()? now,
}) => LiveData(
  client: MockClient((request) async {
    asked?.call(request.url);
    if (online?.call() == false) throw http.ClientException('offline');

    String page(String body) =>
        '<article class="node--view-mode-full">$body</article>';
    final answer = {
      OfficialPage.buildings.uri: page(_buildings()),
      OfficialPage.parking.uri: page(_parking),
      Uri.parse(libraryHoursSource.address!): _hours,
    }[request.url];
    return http.Response.bytes(
      utf8.encode(answer ?? ''),
      answer == null ? 404 : 200,
      headers: {'content-type': 'text/html; charset=utf-8'},
    );
  }),
  storage: storage ?? LiveStorage.memory(),
  now: now ?? () => DateTime.utc(2026, 10, 21, 7, 30),
);

/// A portal that says how the student is signed in. Nobody is, by default.
class SessionPortal extends StudentPortal {
  SessionPortal(
    this._session, {
    required super.client,
    required super.cookieReader,
  });

  final StudentSession? _session;

  @override
  StudentSession get session => _session ?? super.session;
}

/// A store with a plausible campus and nothing from the network. As a
/// [StudentSession.visitor] there is only what UCT publishes for everybody.
Future<CampusStore> campusStore({
  bool places = true,
  StudentSession? session,
  LiveData? live,
  List<String> saved = const [],
  List<String> recent = const [],
}) async {
  SharedPreferences.setMockInitialValues({
    'favorites': [for (final id in saved) 'position:$id'],
    'campusRecentPlaces': recent,
  });
  final store = CampusStore(
    await SharedPreferences.getInstance(),
    live: live ?? campusLive(),
    portal: SessionPortal(
      session,
      client: MockClient((_) async => http.Response('', 503)),
      cookieReader: () async => '',
    ),
  );
  if (session == StudentSession.visitor) return store;

  store.routes = [
    _route('1', 'Claremont', ['UC NORTH', 'KRAMER', 'CLAREMONT']),
    _route('2', 'Health Sciences', ['UC SOUTH', 'TUGWELL', 'FHS']),
    _route('9', 'Hiddingh', ['UC NORTH', 'TUGWELL', 'HIDDINGH']),
  ];
  if (!places) return store;

  store.content.maps = [
    UctMap.fromJson(_map('upper', 'UCT Upper Campus', _upper)),
    UctMap.fromJson(_map('hiddingh', 'UCT Hiddingh Campus', _hiddingh)),
  ];
  store.content.updatedAt = DateTime(2026, 10, 14);
  store.content.positions = {
    for (final (map, spots) in [('upper', _upper), ('hiddingh', _hiddingh)])
      for (final (index, (name, kind, x, y)) in spots.indexed)
        '$map-$index': CampusPosition.fromJson('$map-$index', {
          'desc': name,
          // One place without a published pin.
          if (name != 'Hoerikwaggo Building') ...{
            'latitude': '${_at(x, y).latitude}',
            'longitude': '${_at(x, y).longitude}',
          },
          'note': switch (name) {
            'Chancellor Oppenheimer Library' => '<p>The main library, with the Knowledge Commons, group study rooms and the research wing. Bring your student card to enter.</p><p>Enter from University Avenue or from Library Road.</p>',
            // As long as the longest that UCT writes about a place.
            'Student Wellness Service' => '<p>Doctors, nurses, counsellors and psychologists for registered students. Make an appointment online before you come, and bring your student card and the name of your medical aid.</p><p>For urgent help outside office hours, call the student careline on the back of your student card. It answers day and night.</p><p>The entrance is on the side of the parking area. There is a ramp to the left of the stairs, and a lift to the rooms on the first and second floor.</p>',
            _ when kind == 'l' => 'Student card access.',
            _ => '',
          },
        }),
  };
  return store;
}

String placeId(CampusStore store, String name) =>
    store.content.positions.values.firstWhere((p) => p.name == name).id;

LatLng nearLibrary() => _at(-20, 40);

/// Tiles that never load.
class OfflineTiles extends TileProvider {
  @override
  ImageProvider getImage(TileCoordinates coordinates, TileLayer options) =>
      _Offline(coordinates);
}

class _Offline extends ImageProvider<_Offline> {
  _Offline(this.tile);

  final TileCoordinates tile;

  @override
  Future<_Offline> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture(this);

  @override
  ImageStreamCompleter loadImage(_Offline key, ImageDecoderCallback decode) =>
      OneFrameImageStreamCompleter(
        Future.error(const FormatException('offline')),
      );
}

/// A stand-in for OpenStreetMap, painted in the colours of its standard style
/// so the tint is judged against the real thing.
class SyntheticTiles extends TileProvider {
  @override
  ImageProvider getImage(TileCoordinates coordinates, TileLayer options) =>
      _SyntheticTile(coordinates);
}

class _SyntheticTile extends ImageProvider<_SyntheticTile> {
  _SyntheticTile(this.tile);

  final TileCoordinates tile;

  @override
  Future<_SyntheticTile> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture(this);

  @override
  bool operator ==(Object other) =>
      other is _SyntheticTile && other.tile == tile;

  @override
  int get hashCode => tile.hashCode;

  @override
  ImageStreamCompleter loadImage(
    _SyntheticTile key,
    ImageDecoderCallback decode,
  ) => OneFrameImageStreamCompleter(
    SynchronousFuture(ImageInfo(image: _draw(), scale: 2)),
  );

  ui.Image _draw() {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder)..scale(2);
    final scale = math.pow(2, tile.z - 17).toDouble();
    canvas
      ..clipRect(const Rect.fromLTWH(0, 0, 256, 256))
      ..translate(-tile.x * 256.0, -tile.y * 256.0)
      ..scale(scale)
      ..translate(_origin.dx, _origin.dy)
      ..rotate(_tilt);
    _campus(canvas, scale);
    final picture = recorder.endRecording();
    final image = picture.toImageSync(512, 512);
    picture.dispose();
    return image;
  }
}

const _land = Color(0xFFF2EFE9);
const _university = Color(0xFFFFFFE5);
const _grass = Color(0xFFCDEBB0);
const _wood = Color(0xFFADD19E);
const _heath = Color(0xFFD6D99F);
const _pitch = Color(0xFF88E0BE);
const _house = Color(0xFFD9D0C9);
const _houseEdge = Color(0xFFB9A99C);
const _trunk = Color(0xFFE892A2);
const _trunkEdge = Color(0xFFDC2A67);
const _path = Color(0xFFFA8072);

void _campus(Canvas canvas, double scale) {
  void fill(Color color, List<Offset> points) =>
      canvas.drawPath(Path()..addPolygon(points, true), Paint()..color = color);
  void block(Color color, double x, double y, double w, double h) {
    final rect = Rect.fromCenter(center: Offset(x, y), width: w, height: h);
    canvas.drawRect(rect, Paint()..color = color);
    if (color == _house && scale > .4) {
      canvas.drawRect(
        rect,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = .8
          ..color = _houseEdge,
      );
    }
  }

  void line(
    List<Offset> points,
    double width,
    Color color, [
    Color edge = const Color(0xFFBDBDBD),
  ]) {
    final path = Path()..moveTo(points.first.dx, points.first.dy);
    for (var i = 1; i < points.length - 1; i++) {
      final mid = (points[i] + points[i + 1]) / 2;
      path.quadraticBezierTo(points[i].dx, points[i].dy, mid.dx, mid.dy);
    }
    path.lineTo(points.last.dx, points.last.dy);
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    canvas
      ..drawPath(
        path,
        stroke
          ..strokeWidth = width + 1.6
          ..color = edge,
      )
      ..drawPath(
        path,
        stroke
          ..strokeWidth = width
          ..color = color,
      );
  }

  void path(Offset a, Offset b) {
    final length = (b - a).distance;
    final step = (b - a) / length;
    for (var d = 0.0; d < length; d += 5) {
      canvas.drawLine(
        a + step * d,
        a + step * math.min(d + 3, length),
        Paint()
          ..strokeWidth = 1.4
          ..color = _path,
      );
    }
  }

  void label(String text, Offset at, double angle, {Color? color}) {
    if (scale < .45) return;
    final size = 11 / scale.clamp(.8, 1.6);
    for (final halo in [true, false]) {
      final painter = TextPainter(
        textDirection: TextDirection.ltr,
        text: TextSpan(
          text: text,
          style: TextStyle(
            fontFamily: RidgeType.family,
            fontSize: size,
            fontWeight: FontWeight.w500,
            foreground: halo
                ? (Paint()
                    ..style = PaintingStyle.stroke
                    ..strokeWidth = 2.4
                    ..color = const Color(0xCCFFFFFF))
                : (Paint()..color = color ?? const Color(0xFF333333)),
          ),
        ),
      )..layout();
      canvas
        ..save()
        ..translate(at.dx, at.dy)
        ..rotate(angle);
      painter.paint(canvas, Offset(-painter.width / 2, -painter.height / 2));
      canvas.restore();
    }
  }

  canvas.drawRect(
    const Rect.fromLTRB(-9000, -9000, 9000, 9000),
    Paint()..color = _land,
  );
  // The mountain side.
  fill(_heath, const [
    Offset(-9000, -9000),
    Offset(-230, -9000),
    Offset(-190, -300),
    Offset(-250, 60),
    Offset(-330, 400),
    Offset(-420, 9000),
    Offset(-9000, 9000),
  ]);
  fill(_wood, const [
    Offset(-9000, 240),
    Offset(-560, 250),
    Offset(-370, 420),
    Offset(-300, 9000),
    Offset(-9000, 9000),
  ]);
  // The suburbs below.
  for (var row = -14; row < 15; row++) {
    line(
      [Offset(420, row * 118.0), Offset(2400, row * 118.0 + 40)],
      7,
      Colors.white,
    );
    if (scale > .2) {
      for (var i = 0; i < 24; i++) {
        block(
          _house,
          450 + i * 38.0,
          row * 118.0 + 34 + (i * 7 % 12),
          20 + i % 3 * 5,
          26,
        );
        block(
          _house,
          446 + i * 38.0,
          row * 118.0 + 82 + (i * 5 % 9),
          22,
          22 + i % 4 * 4,
        );
      }
    }
  }
  for (var column = 0; column < 8; column++) {
    line(
      [Offset(520 + column * 230, -1700), Offset(500 + column * 230, 1700)],
      9,
      const Color(0xFFF7FABF),
    );
  }
  // Upper Campus.
  fill(_university, const [
    Offset(-210, -300),
    Offset(120, -300),
    Offset(150, 40),
    Offset(130, 270),
    Offset(-60, 300),
    Offset(-240, 170),
    Offset(-226, 20),
  ]);
  fill(_grass, const [
    Offset(44, 130),
    Offset(96, 140),
    Offset(84, 210),
    Offset(52, 214),
  ]);
  block(_grass, -76, -30, 26, 22);
  block(_grass, 62, 4, 34, 40);
  fill(_pitch, const [
    Offset(122, -190),
    Offset(196, -196),
    Offset(206, -20),
    Offset(196, 118),
    Offset(130, 100),
  ]);
  block(_pitch, -214, -130, 22, 120);
  fill(_wood, const [
    Offset(150, 250),
    Offset(330, 236),
    Offset(420, 330),
    Offset(400, 470),
    Offset(170, 480),
  ]);
  for (final (index, (_, kind, x, y)) in _upper.indexed) {
    if (kind == 'b' || kind == 'r') {
      final width = 30.0 + index * 7 % 14;
      final height = 30.0 + index * 11 % 12;
      block(_house, x, y, width, height);
      if (index % 3 == 0) block(_university, x, y, width * .36, height * .36);
    }
    if (kind == 'p') block(const Color(0xFFEEEEEE), x, y, 40, 26);
  }
  for (final (x, y, w, h) in const [
    (-20.0, 60.0, 26.0, 30.0),
    (-140.0, 136.0, 30.0, 40.0),
    (-22.0, -96.0, 20.0, 34.0),
    (-150.0, -180.0, 32.0, 30.0),
    (60.0, -200.0, 30.0, 44.0),
    (24.0, 60.0, 24.0, 44.0),
    (-20.0, -150.0, 22.0, 30.0),
  ]) {
    block(_house, x, y, w, h);
  }
  const white = Colors.white;
  line(
    const [
      Offset(-170, -240),
      Offset(-182, -120),
      Offset(-168, 20),
      Offset(-182, 110),
      Offset(-120, 190),
      Offset(-20, 230),
    ],
    9,
    white,
  );
  line(const [Offset(4, -250), Offset(2, 0), Offset(6, 220)], 9, white);
  line(
    const [Offset(92, -270), Offset(96, -40), Offset(94, 120), Offset(30, 250)],
    8,
    white,
  );
  line(
    const [Offset(-170, -240), Offset(-60, -262), Offset(92, -270)],
    8,
    white,
  );
  line(const [Offset(-76, 150), Offset(-70, 40), Offset(-80, -20)], 6, white);
  for (final (a, b) in const [
    (Offset(-168, -90), Offset(96, -92)),
    (Offset(-168, 40), Offset(96, 38)),
    (Offset(-168, 152), Offset(96, 150)),
    (Offset(-30, -240), Offset(-28, 210)),
    (Offset(-120, -40), Offset(-120, 160)),
    (Offset(50, -240), Offset(50, 130)),
    (Offset(-420, -260), Offset(-240, -40)),
    (Offset(-520, 160), Offset(-250, 120)),
  ]) {
    path(a, b);
  }
  line(
    const [
      Offset(330, -9000),
      Offset(300, -600),
      Offset(232, -240),
      Offset(240, 20),
      Offset(226, 190),
      Offset(90, 310),
      Offset(-60, 520),
      Offset(-200, 9000),
    ],
    22,
    _trunk,
    _trunkEdge,
  );
  label('University Avenue', const Offset(3, -10), -math.pi / 2);
  label('Madiba Circle', const Offset(-176, -40), -math.pi / 2);
  label('Residence Road', const Offset(95, -120), -math.pi / 2);
  label('Library Road', const Offset(-74, 128), -math.pi / 2);
  label('Rhodes Drive', const Offset(238, -80), -math.pi / 2);
  label('Rhodes Drive', const Offset(150, 262), -.72);
  label(
    'The Green Mile',
    const Offset(162, -60),
    0,
    color: const Color(0xFF3B7A64),
  );
  label('Main Road', const Offset(520, 20), -math.pi / 2);
}

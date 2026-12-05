import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ridge/data/shuttles/shuttle_timetable.dart';

import '../shuttle_departures_test.dart' show fixture;

const _shuttleGuide = '23012';

final _routes = [
  ShuttleRoute(
    id: '0',
    number: '1',
    name: 'Claremont',
    notice: '',
    sourceUrl: 'https://docs.google.com/spreadsheets/d/e/sample-0/pubhtml',
    tabs: fixture().tabs,
  ),
  for (var i = 1; i < 15; i++)
    ShuttleRoute(
      id: '$i',
      number: i == 2 ? '10 / 17' : '${i + 1}',
      name: i == 14 ? 'Overnight library' : 'Example route ${i + 1}',
      notice: '',
      sourceUrl: 'https://docs.google.com/spreadsheets/d/e/sample-$i/pubhtml',
      tabs: [
        Timetable(
          label: 'Mon - Fri',
          gid: '0',
          rows: [
            if (i == 1)
              ['KRAMER', 'FHS', 'TUGWELL', 'UC NORTH']
            else
              ['EXAMPLE STOP $i', 'EXAMPLE TERMINUS $i'],
            if (i == 1)
              ['07:00', '07:25', '07:42', '07:59']
            else
              ['08:00', '08:10'],
            if (i == 1) ['18:20', '18:35', '18:46', '19:01'],
          ],
        ),
      ],
    ),
];

final _snapshots = <String, Object>{
  'services': {
    'menu': [
      {'code': _shuttleGuide, 'desc': 'Shuttle guide', 'menuRefCode': 'TILE'},
      {
        'code': 'sample-library',
        'desc': 'Example library',
        'menuRefCode': 'TILE',
        'action': 'https://example.test/library',
      },
      {'code': 'sample-map', 'desc': 'Campus map', 'menuRefCode': 'LOC'},
      {'code': 'sample-saved', 'desc': 'Saved', 'menuRefCode': 'CONTAINER'},
    ],
    'integrations': {},
    'productContent': {
      '28023': {
        'categories': [
          {
            'title': 'Example funding',
            'items': [
              {
                'itemTitle': '1. Where can I find application details?',
                'description': '<p>Apply online for the example grant.</p>',
                'url': 'https://example.test/funding',
              },
            ],
          },
        ],
      },
    },
  },
  'pocket_guide': {
    'content': [
      {
        'menuCode': _shuttleGuide,
        'items': [
          for (final route in _routes)
            {
              'itemNo': 'example-guide-${route.id}',
              'desc': '${route.number.replaceAll(' ', '')}. ${route.name}',
              'htmlContent': '<iframe src="${route.sourceUrl}"></iframe>',
            },
          {
            'itemNo': 'sample-link',
            'desc': 'Example information',
            'htmlContent': '<a href="campusm://openURL?url=https%3A%2F%2Fexample.test">Example</a>',
            'items': [
              {'itemNo': 'sample-child', 'desc': 'Nested information'},
            ],
          },
        ],
      },
    ],
  },
  'campus_maps': {
    'maps': [
      {
        'code': 'example-upper',
        'desc': 'Upper Campus',
        'locations': [
          {
            'code': 'labs',
            'desc': 'Computer labs',
            'positions': ['sample-lab'],
          },
          {
            'code': 'buildings',
            'desc': 'Buildings',
            'positions': ['sample-menzies', 'sample-arts', 'sample-hall'],
          },
        ],
      },
      {
        'code': 'example-breakwater',
        'desc': 'Breakwater Campus',
        'locations': [
          {
            'code': 'labs',
            'desc': 'Computer labs',
            'positions': ['other-lab'],
          },
          {
            'code': 'buildings',
            'desc': 'Buildings',
            'positions': ['sample-lodge'],
          },
        ],
      },
      {
        'code': 'example-hiddingh',
        'desc': 'Hiddingh Campus',
        'locations': [
          {
            'code': 'buildings',
            'desc': 'Buildings',
            'positions': ['sample-studio'],
          },
        ],
      },
    ],
    'positions': {
      'sample-menzies': {
        'desc': 'Menzies Building',
        'latitude': '-33.955',
        'longitude': '18.459',
      },
      'sample-arts': {
        'desc': 'Example Arts Building',
        'note': 'Humanities offices',
        'latitude': '-33.956',
        'longitude': '18.460',
      },
      'sample-hall': {
        'desc': 'Sarah Baartman Hall',
        'latitude': '-33.95515',
        'longitude': '18.45915',
      },
      'sample-lodge': {
        'desc': 'Breakwater Lodge',
        'latitude': '-33.910',
        'longitude': '18.417',
      },
      'sample-studio': {
        'desc': 'Example studio',
        'latitude': '-33.930',
        'longitude': '18.419',
      },
      'sample-lab': {
        'desc': 'Example lab',
        'latitude': '-33.958',
        'longitude': '18.464',
      },
      'other-lab': {'desc': 'Another lab'},
    },
  },
  'buildings': [
    {'name': 'Menzies Building', 'campus': 'Upper Campus', 'grid': 'A1'},
    {'name': 'Example Arts Building', 'campus': 'Upper Campus', 'grid': 'B2'},
  ],
  'shuttles': {
    'capturedAt': '2026-11-14T12:00:00Z',
    'validUntil': '2026-11-20',
    'routes': _routes.map((route) => route.toJson()).toList(),
  },
  'shuttle_stops': {
    'stops': [
      {
        'stop': 'UC NORTH',
        'name': 'Example stop pin',
        'latitude': -33.955,
        'longitude': 18.459,
        'source': 'https://example.test/stop',
      },
      {
        'stop': 'KRAMER',
        'name': 'Example landmark',
        'latitude': -33.956,
        'longitude': 18.460,
        'source': 'https://example.test/landmark',
        'landmark': true,
        'note': 'Confirm the stop before boarding.',
      },
    ],
  },
};

/// Use synthetic campus assets while leaving other Flutter assets available.
void useCampusSnapshots() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final files = {
    for (final entry in _snapshots.entries)
      'assets/data/${entry.key}.json': const StringCodec().encodeMessage(
        jsonEncode(entry.value),
      ),
  };
  setUp(() {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMessageHandler('flutter/assets', (message) {
      final asset = const StringCodec().decodeMessage(message);
      if (files.containsKey(asset)) return Future.value(files[asset]);
      return messenger.delegate.send('flutter/assets', message)!;
    });
  });
}

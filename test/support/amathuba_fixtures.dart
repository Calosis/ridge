import 'dart:convert';

import 'package:ridge/api/amathuba/amathuba_client.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

final apiVersions = [
  {
    'ProductCode': 'le',
    'SupportedVersions': ['1.81', '1.82', '1.95', '1.99'],
  },
  {
    'ProductCode': 'lp',
    'SupportedVersions': ['1.49', '1.64', '1.66'],
  },
];

Map<String, dynamic> groupFixture(
  int id, {
  int category = 4,
  bool full = false,
}) => {
  'GroupId': id,
  'GroupCategoryId': category,
  'GroupCategoryName': 'Tutorials',
  'Name': 'Tutorial $id',
  'Description': {'Text': 'Meet weekly'},
  'MemberCount': 4,
  'IsFull': full,
};

Map<String, dynamic> categoryFixture({int style = 3}) => {
  'GroupCategoryId': 4,
  'Name': 'Tutorials',
  'EnrollmentStyle': style,
};

Map<String, dynamic> postFixture(
  int id, {
  int? parent,
  bool approval = false,
}) => {
  'PostId': id,
  'ThreadId': 7,
  'ParentPostId': parent,
  'Subject': 'Question',
  'Message': {'Html': '<p>Some content</p>'},
  'PostingUserDisplayName': 'Student',
  'DatePosted': '2026-11-15T08:00:00Z',
  'RequiresApproval': approval,
};

http.Response learningResponse(Object? data, {int status = 200}) =>
    http.Response(
      jsonEncode(data),
      status,
      headers: {'content-type': 'application/json'},
    );

Future<AmathubaClient> learningClient(
  Future<http.Response> Function(http.Request) handle, {
  Future<http.Response> Function(http.Request)? versions,
  BaseCacheManager? profileImageCache,
}) async {
  FlutterSecureStorage.setMockInitialValues({
    'amathuba.mobile.oauth.v1': jsonEncode({
      'access': 'own-access',
      'refresh': 'own-refresh',
      'expires': '2099-01-01T00:00:00Z',
    }),
  });
  final client = AmathubaClient(
    profileImageCache: profileImageCache,
    httpClient: MockClient((r) async {
      expect(
        r.url.host,
        anyOf(
          'amathuba.uct.ac.za',
          'auth.brightspace.com',
          'usergraph.api.brightspace.com',
        ),
      );
      if (r.url.path == '/d2l/api/versions/') {
        return versions == null ? learningResponse(apiVersions) : versions(r);
      }
      return handle(r);
    }),
  );
  await client.restore();
  return client;
}

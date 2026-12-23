import 'dart:convert';

import 'package:ridge/api/amathuba/amathuba_client.dart';
import 'package:ridge/api/amathuba/amathuba_web_files.dart';
import 'package:ridge/api/transport/public_file_reader.dart';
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

/// What the graph calls the course with this [number]: an id that means nothing
/// to Amathuba's own addresses, which take the number.
String graphId(Object number) => 'graph-$number-id';

String courseHome(Object number) =>
    'https://amathuba.uct.ac.za/d2l/home/$number';

OrgUnit orgUnit(Object number) => OrgUnit.ofHome(courseHome(number))!;

/// An answer or a question that mixes up the two would work in a test and
/// nowhere else. Said at the end of the test, because a page would swallow it.
void _checkGraph(
  http.Request request,
  http.Response response,
  Set<String> mixedUp,
) {
  final number = RegExp(r'^\d+$');
  void look(Object? at) {
    if (at is List) return at.forEach(look);
    if (at is! Map) return;
    if (at['organization'] case {'id': final Object id}) {
      if (number.hasMatch('$id')) mixedUp.add('graph answered with $id');
    }
    at.values.forEach(look);
  }

  final asked = jsonDecode(request.body) as Map;
  final course = (asked['variables'] as Map?)?['orgId'];
  if (number.hasMatch('$course')) mixedUp.add('graph was asked for $course');
  if (response.statusCode == 200) look(jsonDecode(response.body));
}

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
  PublicFileReader? publicFiles,
  AmathubaWebFiles Function()? webFiles,
  Future<bool> Function()? removeWebSignIn,
}) async {
  FlutterSecureStorage.setMockInitialValues({
    'amathuba.mobile.oauth.v1': jsonEncode({
      'access': 'own-access',
      'refresh': 'own-refresh',
      'expires': '2099-01-01T00:00:00Z',
    }),
  });
  final mixedUp = <String>{};
  addTearDown(
    () => expect(mixedUp, isEmpty, reason: 'See graphId and orgUnit'),
  );
  final client = AmathubaClient(
    profileImageCache: profileImageCache,
    publicFiles: publicFiles,
    webFiles: webFiles,
    removeWebSignIn: removeWebSignIn ?? () async => true,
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
      final response = await handle(r);
      if (r.url.path == '/graphql') _checkGraph(r, response, mixedUp);
      return response;
    }),
  );
  await client.restore();
  return client;
}

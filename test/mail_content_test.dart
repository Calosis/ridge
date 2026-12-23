import 'package:ridge/api/mail/mail_image_loader.dart';
import 'package:ridge/api/mail/outlook_client.dart';
import 'package:ridge/data/mail/mail_document.dart';
import 'package:ridge/data/mail/mail_download.dart';
import 'package:ridge/features/mail/mail_html_view.dart';
import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:html/parser.dart' as html;
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'outlook_test.dart' show makePortal, json, item;

Future<RenderedMail> render(
  String source, {
  required Future<String?> Function(String) loadImage,
  Map<String, String> inlineImages = const {},
}) =>
    prepareMailHtml(source)
        .render(loadImage: loadImage, inlineImages: inlineImages);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final png = Uint8List.fromList([137, 80, 78, 71, 13, 10, 26, 10]);
  test(
    'Prepared mail can render a preview and then resolve its images',
    () async {
      final prepared = prepareMailHtml(
        '<p>News</p><script>blocked()</script>'
        '<img src="cid:logo"><img src="https://images.example.test/news.png">',
      );
      final preview = await prepared.render();
      expect(preview.missingImages, 2);
      expect(
        html.parse(preview.document).querySelectorAll('img[src]'),
        isEmpty,
      );
      expect(prepared.hasInlineImages, isTrue);

      final data = mailImageData('image/png', png)!;
      final loaded = <String>[];
      final complete = await prepared.render(
        inlineImages: {'logo': data},
        loadImage: (url) async {
          loaded.add(url);
          return data;
        },
      );
      expect(loaded, ['https://images.example.test/news.png']);
      expect(complete.missingImages, 0);
      final document = html.parse(complete.document);
      expect(document.querySelectorAll('img[src]'), hasLength(2));
      expect(document.querySelectorAll('script'), isEmpty);
      expect((await prepared.render()).document, preview.document);
    },
  );

  testWidgets(
    'Mail wheel scrolling reverses direction and scales native pixels',
    (tester) async {
      final scrolls = <Offset>[];
      await tester.pumpWidget(
        MaterialApp(
          home: MailScrollRegion(
            pixelRatio: 2,
            onScroll: (x, y) => scrolls.add(Offset(x.toDouble(), y.toDouble())),
            child: const SizedBox.expand(),
          ),
        ),
      );
      await tester.sendEventToBinding(
        const PointerScrollEvent(
          position: Offset(100, 100),
          scrollDelta: Offset(0, 100),
        ),
      );
      await tester.sendEventToBinding(
        const PointerScrollEvent(
          position: Offset(100, 100),
          scrollDelta: Offset(0, -100),
        ),
      );
      expect(scrolls, [const Offset(0, 200), const Offset(0, -200)]);
    },
  );
  test(
    'Word conditional images, VML and missing content IDs resolve',
    () async {
      final data = mailImageData('application/octet-stream', png)!;
      final result = await render(
        '<p>Signature</p><!--[if !vml]><img src="cid:Photo.png@exchange"><![endif]--><v:shape style="width:100pt"><v:imagedata src="cid:logo"></v:imagedata></v:shape>',
        loadImage: (_) async => null,
        inlineImages: {'photo.png': data, 'logo': data},
      );
      final doc = html.parse(result.document);
      expect(doc.querySelectorAll('img').length, 2);
      expect(
        doc.querySelectorAll('img').every((n) => n.attributes['src'] == data),
        isTrue,
      );
      expect(result.missingImages, 0);
      expect(result.document, contains('overflow-y:visible!important'));
    },
  );
  test(
    'Rich email preserves layouts and resolves external, CID and CSS images',
    () async {
      final data = mailImageData('image/png', png)!;
      final loaded = <String>[];
      final result = await render(
        '<html><head><style>.hero{background-image:url(https://example.test/banner.png)}</style></head><body><table cellpadding="8"><tr><td style="color:red">Hello <b>student</b><img src="cid:logo%40uct" alt="Logo"><img src="https://example.test/photo.png"></td></tr></table><a href="https://uct.ac.za">UCT</a></body></html>',
        inlineImages: {'logo@uct': data},
        loadImage: (url) async {
          loaded.add(url);
          return data;
        },
      );
      final doc = html.parse(result.document);
      expect(doc.querySelector('table')!.attributes['cellpadding'], '8');
      expect(doc.querySelector('b')!.text, 'student');
      expect(
        doc.querySelectorAll('img').every((i) => i.attributes['src'] == data),
        isTrue,
      );
      expect(loaded.toSet(), {
        'https://example.test/banner.png',
        'https://example.test/photo.png',
      });
      expect(doc.querySelector('a')!.attributes['href'], 'https://uct.ac.za');
      expect(result.missingImages, 0);
    },
  );
  test(
    'Email active content cannot execute or fetch resources in the WebView',
    () async {
      final result = await render(
        '''<head><base href="https://evil.test"><meta http-equiv="refresh" content="0;url=https://evil.test"><style>@import "https://evil.test/a.css";p{background:url(https://evil.test/a.png)}</style></head><body onload="alert(1)"><script>alert(1)</script><iframe src="https://evil.test"></iframe><form action="https://evil.test"><input></form><a href="javascript:alert(1)">Bad</a><img src="file:///etc/passwd" onerror="alert(1)" srcset="https://evil.test/a.png 2x"><p>Readable</p></body>''',
        loadImage: (_) async => null,
      );
      final doc = html.parse(result.document);
      expect(
        doc.querySelectorAll('script,iframe,form,input,base,link'),
        isEmpty,
      );
      expect(
        doc.querySelector('body')!.attributes.containsKey('onload'),
        isFalse,
      );
      expect(
        doc.querySelector('img')!.attributes.keys,
        isNot(contains('srcset')),
      );
      expect(doc.querySelector('img')!.attributes.containsKey('src'), isFalse);
      expect(doc.querySelector('a')!.attributes.containsKey('href'), isFalse);
      expect(result.document, contains("script-src 'none'"));
      expect(result.document, contains("img-src data:"));
      expect(result.document, isNot(contains('@import')));
      expect(result.document, contains('Readable'));
      expect(result.missingImages, 2);
    },
  );
  test('Remote image loading never receives mailbox credentials and checks redirects', () async {
    var calls = 0;
    final loader = MailImageLoader(
      client: MockClient((r) async {
        calls++;
        expect(r.headers.containsKey('Authorization'), isFalse);
        expect(r.headers.containsKey('Cookie'), isFalse);
        expect(r.followRedirects, isFalse);
        return calls == 1
            ? http.Response('', 302, headers: {'location': '/image.png'})
            : http.Response.bytes(
                png,
                200,
                headers: {'content-type': 'image/png'},
              );
      }),
    );
    expect(
      await loader.load('https://images.example.test/start'),
      startsWith('data:image/png;base64,'),
    );
    expect(calls, 2);
    expect(await loader.load('file:///etc/passwd'), isNull);
    expect(await loader.load('https://127.0.0.1/image.png'), isNull);
    expect(calls, 2);
    loader.close();
  });
  test(
    'Attachments use metadata listing and authenticated raw byte download',
    () async {
      final portal = makePortal();
      await portal.restore();
      final client = OutlookClient(
        portal: portal,
        client: MockClient((r) async {
          expect(r.headers['Authorization'], 'Bearer synthetic-token');
          expect(r.headers.containsKey('Cookie'), isFalse);
          if (r.url.path.endsWith('/attachments')) {
            expect(
              r.url.queryParameters[r'$select'],
              isNot(contains('contentBytes')),
            );
            return json({
              'value': [
                {
                  'id': 'a1',
                  'name': 'notes.pdf',
                  'contentType': 'application/pdf',
                  'size': 4,
                  '@odata.type': '#microsoft.graph.fileAttachment',
                },
              ],
            });
          }
          expect(r.url.pathSegments, [
            'v1.0',
            'me',
            'messages',
            'mail-1',
            'attachments',
            'a1',
            r'$value',
          ]);
          expect(r.headers['Accept'], '*/*');
          return http.Response.bytes([1, 2, 0, 255], 200);
        }),
      );
      final attachments = await client.attachmentsFor('mail-1');
      expect(attachments.single.downloadable, isTrue);
      expect(await client.attachmentBytes('mail-1', attachments.single), [
        1,
        2,
        0,
        255,
      ]);
      client.close();
      portal.dispose();
    },
  );
  test('HTML bodies retained and inline image content IDs decoded', () async {
    final portal = makePortal();
    await portal.restore();
    final client = OutlookClient(
      portal: portal,
      client: MockClient((r) async {
        if (r.url.path.contains('/attachments/')) {
          return json({'contentId': '<logo@uct>', 'contentBytes': 'AQID'});
        }
        expect(r.headers['Prefer'], 'outlook.body-content-type="html"');
        return json({
          ...item,
          'body': {
            'contentType': 'html',
            'content': '<p>Welcome<img src="cid:logo@uct"></p>',
          },
        });
      }),
    );
    final message = await client.message('mail-1');
    expect(message.htmlBody, contains('<img'));
    expect(message.body, contains('Welcome'));
    final inline = await client.inlineImage(
      'mail-1',
      MailAttachment.fromJson({
        'id': 'a1',
        'size': 3,
        'isInline': true,
        'contentType': 'image/png',
      }),
    );
    expect(normaliseContentId(inline.contentId), 'logo@uct');
    expect(inline.bytes, [1, 2, 3]);
    client.close();
    portal.dispose();
  });
  test('System save receives sanitized filename and exact bytes, cancellation is supported', () async {
    const channel = MethodChannel('ridge/session');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          expect(call.method, 'saveMailAttachment');
          expect(call.arguments['name'], '_._notes.pdf');
          expect(call.arguments['bytes'], [0, 1, 255]);
          return true;
        });
    expect(
      await saveMailAttachment(
        '.././notes.pdf',
        'application/pdf',
        Uint8List.fromList([0, 1, 255]),
      ),
      isTrue,
    );
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (_) async => false);
    expect(
      await saveMailAttachment('test.pdf', 'application/pdf', png),
      isFalse,
    );
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });
}

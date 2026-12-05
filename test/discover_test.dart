import 'package:discover_flutter/data/backend.dart';
import 'package:discover_flutter/data/models.dart';
import 'package:discover_flutter/widgets/article_row.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('two-stage swipe', () {
    test('stage boundaries', () {
      expect(stageForOffset(0), isNull);
      expect(stageForOffset(71), isNull);
      expect(stageForOffset(72), 'inbox');
      expect(stageForOffset(159), 'inbox');
      expect(stageForOffset(160), 'inbox_high');
      expect(stageForOffset(-72), 'dislike');
      expect(stageForOffset(-160), 'known');
    });
  });

  group('contract models', () {
    test('article parses snake_case and finance extensions', () {
      final a = Article.fromJson({
        'id': 7,
        'source_id': 2,
        'source_name': 'Example',
        'canonical_url': 'https://example.com/a',
        'title': 'Title',
        'summary': '',
        'thumbnail_url': 'https://example.com/og.png',
        'published_at': '2026-12-05T00:00:00+09:00',
        'topic': null,
        'event_cluster_id': 3,
        'state': 'new',
        'position': 0,
        'slot_type': 'near_explore',
        'score': 0.5,
        'article_type': 'call',
        'instruments': ['日経225'],
        'price_at_publication': 51200,
        'price_now': 51840.5,
        'outcome_state': 'pending',
      });
      expect(a.isExplore, isTrue);
      expect(a.instruments, ['日経225']);
      expect(metaLine(a), contains('51200 → 51841'));
    });

    test('base article without finance fields parses', () {
      final a = Article.fromJson({
        'id': 1,
        'source_id': 1,
        'source_name': null,
        'canonical_url': 'https://example.com/',
        'title': 'T',
        'summary': '',
        'thumbnail_url': null,
        'published_at': null,
        'topic': null,
        'event_cluster_id': null,
        'state': 'new',
      });
      expect(a.articleType, isNull);
      expect(a.instruments, isEmpty);
    });

    test('event wire format carries client_event_id', () {
      final e = ClientEvent(
        clientEventId: 'app-1',
        type: 'inbox_high',
        articleId: 12,
      );
      expect(e.toWire(), {
        'type': 'inbox_high',
        'article_id': 12,
        'client_event_id': 'app-1',
      });
    });
  });

  group('og:image extraction', () {
    test('property before content, relative resolved', () {
      const html =
          '<meta property="og:image" content="/img/og.png">';
      expect(OgpResolver.extractOgImage(html, 'https://example.com/a/b'),
          'https://example.com/img/og.png');
    });

    test('content before property, entities decoded', () {
      const html =
          '<meta content="https://cdn.example.com/o.png?a=1&amp;b=2" property="og:image">';
      expect(OgpResolver.extractOgImage(html, 'https://example.com/'),
          'https://cdn.example.com/o.png?a=1&b=2');
    });

    test('missing og:image is null', () {
      expect(OgpResolver.extractOgImage('<html></html>', 'https://e.com/'),
          isNull);
    });

    test('falls back to apple-touch-icon', () {
      const html =
          '<link rel="apple-touch-icon" sizes="180x180" href="/touch.png">';
      expect(OgpResolver.extractOgImage(html, 'https://e.com/a'),
          'https://e.com/touch.png');
    });

    test('falls back to first content img, skipping logo/svg/small', () {
      const html = '<img src="/logo.png">'
          '<img src="/s.gif">'
          '<img src="/tiny.jpg" width="16">'
          '<img src="/photo.jpg">';
      expect(OgpResolver.extractOgImage(html, 'https://e.com/a'),
          'https://e.com/photo.jpg');
    });

    test('og:image wins over fallbacks', () {
      const html = '<link rel="apple-touch-icon" href="/touch.png">'
          '<meta property="og:image" content="/og.png">';
      expect(OgpResolver.extractOgImage(html, 'https://e.com/'),
          'https://e.com/og.png');
    });
  });
}

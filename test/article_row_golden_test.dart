// Golden reference environment is the Muse VM (Flutter 3.50.1);
// CI excludes this tag because rendering is environment-sensitive.
// See docs/dev-loop-log.md.
@Tags(['golden'])
library;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:discover_flutter/data/models.dart';
import 'package:discover_flutter/widgets/article_row.dart';

Article _article({
  required int id,
  required String title,
  String? topic,
  bool explore = false,
  List<String> instruments = const [],
  double? priceAtPublication,
  double? priceNow,
  String? articleType,
}) {
  return Article(
    id: id,
    sourceId: 1,
    sourceName: 'Example Source',
    canonicalUrl: 'https://example.com/$id',
    title: title,
    summary: '',
    thumbnailUrl: null,
    publishedAt: DateTime.now().subtract(const Duration(hours: 3)),
    topic: topic,
    eventClusterId: null,
    state: 'unread',
    position: id,
    slotType: explore ? 'explore' : 'exploit',
    score: null,
    eventType: null,
    articleType: articleType,
    expiresAt: null,
    instruments: instruments,
    priceAtPublication: priceAtPublication,
    priceNow: priceNow,
    outcomeState: null,
    authorTier: null,
  );
}

void main() {
  testWidgets('article rows golden', (tester) async {
    tester.view.physicalSize = const Size(800, 600);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ListView(
            children: [
              ArticleRow(
                article: _article(
                  id: 1,
                  title: 'A normal article title that wraps onto a second line '
                      'when it is long enough',
                  topic: 'technology',
                ),
                onTap: () {},
                onLongPress: () {},
              ),
              ArticleRow(
                article: _article(
                  id: 2,
                  title: 'Exploration slot article',
                  topic: 'science',
                  explore: true,
                ),
                onTap: () {},
                onLongPress: () {},
              ),
              ArticleRow(
                article: _article(
                  id: 3,
                  title: 'Finance call with price context',
                  instruments: const ['SPX'],
                  priceAtPublication: 6800,
                  priceNow: 6950,
                  articleType: 'call',
                ),
                onTap: () {},
                onLongPress: () {},
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pump();

    await expectLater(
      find.byType(ListView),
      matchesGoldenFile('goldens/article_rows.png'),
    );
  });
}

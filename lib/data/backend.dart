import 'dart:convert';
import 'dart:io';

import 'models.dart';

/// The backend boundary. [HttpBackend] speaks CONTRACT.md to the Python
/// service on the tailnet; [FakeBackend] is the in-process stand-in used
/// until a backend URL is configured.
abstract class Backend {
  Future<List<Article>> fetchFeed();
  Future<List<Article>> fetchInbox();
  Future<List<Source>> fetchSources();
  Future<List<Article>> fetchSourceArticles(int sourceId);
  Future<void> setFollowState(int sourceId, String state);
  Future<double> fetchExplorationRate();
  Future<void> postExplorationRate(double rate);
  Future<List<int>> postEvents(List<ClientEvent> events);
  Future<List<HistoryEntry>> fetchHistory();
  Future<void> correctHistory(int serverEventId, String newType);
  Future<void> undoHistory(int serverEventId);
}

class HttpBackend implements Backend {
  final String baseUrl;
  HttpBackend(String baseUrl)
      : baseUrl = baseUrl.replaceAll(RegExp(r'/+$'), '');

  Future<dynamic> _request(String method, String path,
      [Object? body]) async {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 8);
    try {
      final req = await client.openUrl(method, Uri.parse('$baseUrl$path'));
      req.headers.contentType = ContentType.json;
      if (body != null) req.write(jsonEncode(body));
      final res = await req.close().timeout(const Duration(seconds: 15));
      final text = await res.transform(utf8.decoder).join();
      if (res.statusCode < 200 || res.statusCode >= 300) {
        throw HttpException('HTTP ${res.statusCode}: $text',
            uri: Uri.parse('$baseUrl$path'));
      }
      return text.isEmpty ? null : jsonDecode(text);
    } finally {
      client.close(force: true);
    }
  }

  List<Article> _articles(dynamic json) =>
      ((json['items'] as List?) ?? const [])
          .map((e) => Article.fromJson((e as Map).cast<String, dynamic>()))
          .toList();

  @override
  Future<List<Article>> fetchFeed() async =>
      _articles(await _request('GET', '/feed?limit=20'));

  @override
  Future<List<Article>> fetchInbox() async =>
      _articles(await _request('GET', '/inbox'));

  @override
  Future<List<Source>> fetchSources() async {
    final json = await _request('GET', '/sources');
    return ((json['items'] as List?) ?? const [])
        .map((e) => Source.fromJson((e as Map).cast<String, dynamic>()))
        .toList();
  }

  @override
  Future<List<Article>> fetchSourceArticles(int sourceId) async {
    final json = await _request('GET', '/sources/$sourceId');
    return ((json['articles'] as List?) ?? const [])
        .map((e) => Article.fromJson((e as Map).cast<String, dynamic>()))
        .toList();
  }

  @override
  Future<void> setFollowState(int sourceId, String state) async {
    // Unblock and unfollow are distinct endpoints in the contract; the
    // caller passes the exact verb.
    await _request('POST', '/sources/$sourceId/$state');
  }

  @override
  Future<double> fetchExplorationRate() async {
    final json = await _request('GET', '/settings');
    return ((json['exploration_rate'] as num?) ?? 0.2).toDouble();
  }

  @override
  Future<void> postExplorationRate(double rate) async {
    // Fraction, not percent (contract Settings).
    await _request('POST', '/settings', {'exploration_rate': rate});
  }

  @override
  Future<List<int>> postEvents(List<ClientEvent> events) async {
    final json = await _request('POST', '/events', {
      'events': events.map((e) => e.toWire()).toList(),
    });
    return ((json['event_ids'] as List?) ?? const [])
        .map((e) => e as int)
        .toList();
  }

  @override
  Future<List<HistoryEntry>> fetchHistory() async {
    final json = await _request('GET', '/history');
    return ((json['items'] as List?) ?? const [])
        .map((e) =>
            HistoryEntry.fromJson((e as Map).cast<String, dynamic>()))
        .toList();
  }

  @override
  Future<void> correctHistory(int serverEventId, String newType) async {
    await _request(
        'POST', '/history/$serverEventId/correct', {'new_type': newType});
  }

  @override
  Future<void> undoHistory(int serverEventId) async {
    await _request('POST', '/history/$serverEventId/undo');
  }
}

/// In-process fake with real article links (opened in the WebView) so
/// the row UI, OGP thumbnails and swipe feel can be judged before the
/// backend is reachable. Finance rows are labelled samples.
class FakeBackend implements Backend {
  double _explorationRate = 0.2;
  final Set<int> _handled = {};
  final Map<int, String> _inbox = {}; // articleId -> event type
  final Map<int, String> _followStates = {};
  int _nextServerId = 1;

  static final _sources = <Source>[
    const Source(
      id: 1,
      name: 'Simon Willison',
      feedUrl: 'https://simonwillison.net/atom/everything/',
      homepage: 'https://simonwillison.net/',
      domain: 'simonwillison.net',
      followState: 'following',
      topics: ['ai', 'datasette', 'python'],
      stats: SourceStats(shown: 42, opened: 11, highRated: 3),
    ),
    const Source(
      id: 2,
      name: 'Hacker News',
      feedUrl: 'https://news.ycombinator.com/rss',
      homepage: 'https://news.ycombinator.com/',
      domain: 'news.ycombinator.com',
      followState: 'neutral',
      topics: ['tech'],
      stats: SourceStats(shown: 60, opened: 9, highRated: 1, regretRate: 0.22),
    ),
    const Source(
      id: 3,
      name: 'Publickey',
      feedUrl: 'https://www.publickey1.jp/atom.xml',
      homepage: 'https://www.publickey1.jp/',
      domain: 'publickey1.jp',
      followState: 'neutral',
      topics: ['cloud', 'ai'],
      stats: SourceStats(shown: 18, opened: 4),
    ),
    const Source(
      id: 4,
      name: '金融サンプル',
      feedUrl: '',
      homepage: 'https://www.nikkei.com/markets/',
      domain: 'nikkei.com',
      followState: 'following',
      topics: ['日経225', '金利'],
      stats: SourceStats(shown: 12, opened: 5, highRated: 2),
    ),
  ];

  static Article _a(
    int id,
    int sourceId,
    String sourceName,
    String title,
    String url, {
    String topic = '',
    String slot = 'exploit',
    int hoursAgo = 3,
    String? articleType,
    List<String> instruments = const [],
    double? priceAt,
    double? priceNow,
    String? outcome,
    String? tier,
  }) =>
      Article(
        id: id,
        sourceId: sourceId,
        sourceName: sourceName,
        canonicalUrl: url,
        title: title,
        summary: '',
        thumbnailUrl: null, // resolved from the page's og:image
        publishedAt: DateTime.now().subtract(Duration(hours: hoursAgo)),
        topic: topic.isEmpty ? null : topic,
        eventClusterId: null,
        state: 'new',
        position: id,
        slotType: slot,
        score: 1.0 - id * 0.01,
        articleType: articleType,
        expiresAt: articleType == 'call'
            ? DateTime.now().add(const Duration(days: 3))
            : null,
        instruments: instruments,
        priceAtPublication: priceAt,
        priceNow: priceNow,
        outcomeState: outcome,
        authorTier: tier,
      );

  static final _articles = <Article>[
    _a(1, 4, '金融サンプル', '（サンプル）日経225は上値抵抗を試す展開、押し目買いの条件',
        'https://www.nikkei.com/markets/',
        topic: '日経225',
        articleType: 'call',
        instruments: ['日経225'],
        priceAt: 51200,
        priceNow: 51840,
        outcome: 'pending',
        tier: 'S',
        hoursAgo: 2),
    _a(2, 1, 'Simon Willison', 'Quoting Lawrence Lessig',
        'https://simonwillison.net/2026/Dec/5/lawrence-lessig/',
        topic: 'ai-ethics', hoursAgo: 5),
    _a(3, 1, 'Simon Willison',
        'Talk Python: Hello Python 3.15, now we can use 3.11',
        'https://simonwillison.net/2026/Dec/4/talk-python/',
        topic: 'python', hoursAgo: 9),
    _a(4, 4, '金融サンプル', '（サンプル）ボラティリティの期間構造を読む枠組み',
        'https://www.nikkei.com/markets/',
        topic: 'ボラティリティ',
        articleType: 'framework',
        instruments: ['日経VI'],
        tier: 'S',
        hoursAgo: 12),
    _a(5, 1, 'Simon Willison',
        'Datasette in WebAssembly using Datasette Lite',
        'https://simonwillison.net/2026/Dec/4/datasette-lite/',
        topic: 'datasette', hoursAgo: 14),
    _a(6, 2, 'Hacker News', 'Hacker News front page',
        'https://news.ycombinator.com/',
        topic: 'tech', slot: 'near_explore', hoursAgo: 1),
    _a(7, 1, 'Simon Willison', 'datasette-graphql 3.1a0',
        'https://simonwillison.net/2026/Dec/3/datasette-graphql/',
        topic: 'datasette', hoursAgo: 30),
    _a(8, 3, 'Publickey', 'Publickey 最新記事',
        'https://www.publickey1.jp/',
        topic: 'cloud', slot: 'far_explore', hoursAgo: 4),
    _a(9, 1, 'Simon Willison', 'Quoting Matthew Prince',
        'https://simonwillison.net/2026/Dec/3/matthew-prince/',
        topic: 'security', hoursAgo: 40),
    _a(10, 4, '金融サンプル', '（サンプル）ドル円はレンジ上限、介入警戒と実需の綱引き',
        'https://www.nikkei.com/markets/kawase/',
        topic: 'ドル円',
        articleType: 'call',
        instruments: ['USD/JPY'],
        priceAt: 154.20,
        priceNow: 153.85,
        outcome: 'pending',
        tier: 'A',
        hoursAgo: 6),
  ];

  bool _blocked(int sourceId) => _followStates[sourceId] == 'blocked' ||
      (_followStates[sourceId] == null &&
          _sources.firstWhere((s) => s.id == sourceId).followState ==
              'blocked');

  @override
  Future<List<Article>> fetchFeed() async => _articles
      .where((a) =>
          !_handled.contains(a.id) &&
          !_inbox.containsKey(a.id) &&
          !_blocked(a.sourceId))
      .toList();

  @override
  Future<List<Article>> fetchInbox() async => _articles
      .where((a) => _inbox.containsKey(a.id))
      .map((a) => Article.fromJson(
          {...a.toJson(), 'event_type': _inbox[a.id]}))
      .toList();

  @override
  Future<List<Source>> fetchSources() async => _sources
      .map((s) => _followStates.containsKey(s.id)
          ? s.copyWith(followState: _followStates[s.id])
          : s)
      .toList();

  @override
  Future<List<Article>> fetchSourceArticles(int sourceId) async =>
      _articles.where((a) => a.sourceId == sourceId).toList();

  @override
  Future<void> setFollowState(int sourceId, String state) async {
    _followStates[sourceId] = switch (state) {
      'follow' => 'following',
      'block' => 'blocked',
      _ => 'neutral', // unfollow / unblock
    };
  }

  @override
  Future<double> fetchExplorationRate() async => _explorationRate;

  @override
  Future<void> postExplorationRate(double rate) async {
    _explorationRate = rate;
  }

  @override
  Future<List<int>> postEvents(List<ClientEvent> events) async {
    final ids = <int>[];
    for (final e in events) {
      ids.add(_nextServerId++);
      final articleId = e.articleId;
      if (articleId == null) continue;
      switch (e.type) {
        case 'dislike':
        case 'known':
          _handled.add(articleId);
          _inbox.remove(articleId);
        case 'inbox':
        case 'inbox_high':
          _inbox[articleId] = e.type;
        case 'undo':
          _handled.remove(articleId);
          _inbox.remove(articleId);
      }
    }
    return ids;
  }

  @override
  Future<List<HistoryEntry>> fetchHistory() async => const [];

  @override
  Future<void> correctHistory(int serverEventId, String newType) async {}

  @override
  Future<void> undoHistory(int serverEventId) async {}
}

/// Interim client-side og:image resolver. The contract makes og:image
/// a backend concern; until the backend supplies thumbnail_url, the
/// client fetches the article page head and extracts og:image /
/// twitter:image, cached per URL. Failures are silent (placeholder).
class OgpResolver {
  static final _cache = <String, String?>{};
  static final _inflight = <String, Future<String?>>{};

  static Future<String?> resolve(String url) {
    if (_cache.containsKey(url)) return Future.value(_cache[url]);
    return _inflight.putIfAbsent(url, () async {
      String? result;
      try {
        result = await _fetch(url);
      } catch (_) {
        result = null;
      }
      _cache[url] = result;
      _inflight.remove(url);
      return result;
    });
  }

  static Future<String?> _fetch(String url) async {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 6)
      ..userAgent = 'Mozilla/5.0 (Linux; Android) DiscoverFlutter/0.1';
    try {
      final req = await client.getUrl(Uri.parse(url));
      final res = await req.close().timeout(const Duration(seconds: 10));
      if (res.statusCode != 200) return null;
      final bytes = <int>[];
      await for (final chunk in res) {
        bytes.addAll(chunk);
        if (bytes.length > 262144) break; // head is enough
      }
      final html = utf8.decode(bytes, allowMalformed: true);
      return extractOgImage(html, url);
    } finally {
      client.close(force: true);
    }
  }

  static String? extractOgImage(String html, String pageUrl) {
    for (final key in ['og:image', 'twitter:image']) {
      final patterns = [
        RegExp(
            '<meta[^>]+(?:property|name)=["\']$key["\'][^>]+content=["\']([^"\']+)["\']',
            caseSensitive: false),
        RegExp(
            '<meta[^>]+content=["\']([^"\']+)["\'][^>]+(?:property|name)=["\']$key["\']',
            caseSensitive: false),
      ];
      for (final re in patterns) {
        final m = re.firstMatch(html);
        if (m != null) {
          final raw = m.group(1)!.replaceAll('&amp;', '&');
          return Uri.parse(pageUrl).resolve(raw).toString();
        }
      }
    }
    // Fallbacks, in order: apple-touch-icon (a real site image,
    // usually 180px), then the first content <img> that is not a
    // logo/icon/sprite. Many real pages (e.g. simonwillison.net)
    // have none of these either; those keep the placeholder, which
    // is correct - there is no image to show.
    final base = Uri.parse(pageUrl);
    final icon = RegExp(
            '<link[^>]+rel=["\'][^"\']*apple-touch-icon[^"\']*["\'][^>]+href=["\']([^"\']+)["\']',
            caseSensitive: false)
        .firstMatch(html);
    if (icon != null) {
      return base.resolve(icon.group(1)!.replaceAll('&amp;', '&')).toString();
    }
    for (final m in RegExp('<img[^>]+>', caseSensitive: false).allMatches(html)) {
      final tag = m.group(0)!;
      final src = RegExp('src=["\']([^"\']+)["\']', caseSensitive: false)
          .firstMatch(tag)
          ?.group(1);
      if (src == null || src.startsWith('data:')) continue;
      final lower = src.toLowerCase();
      if (lower.endsWith('.svg') ||
          lower.endsWith('.gif') ||
          lower.contains('logo') ||
          lower.contains('icon') ||
          lower.contains('sprite') ||
          lower.contains('avatar') ||
          lower.contains('favicon')) {
        continue;
      }
      final w = RegExp(r'width="?(\d+)').firstMatch(tag)?.group(1);
      if (w != null && int.parse(w) < 100) continue;
      return base.resolve(src.replaceAll('&amp;', '&')).toString();
    }
    return null;
  }
}

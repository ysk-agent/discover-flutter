/// Wire models for the backend contract (CONTRACT.md in
/// moka/discover-recommender). Field names are snake_case on the wire.
/// Finance fields are nullable extensions: the base backend does not
/// send them yet, and the client must render without them.
class Article {
  final int id;
  final int sourceId;
  final String? sourceName;
  final String canonicalUrl;
  final String title;
  final String summary;
  final String? thumbnailUrl;
  final DateTime? publishedAt;
  final String? topic;
  final int? eventClusterId;
  final String state;
  final int? position;
  final String? slotType;
  final double? score;
  final String? eventType;

  // Finance-variant extensions (all optional).
  final String? articleType; // call | framework
  final DateTime? expiresAt;
  final List<String> instruments;
  final double? priceAtPublication;
  final double? priceNow;
  final String? outcomeState; // pending | hit | miss | expired
  final String? authorTier;

  const Article({
    required this.id,
    required this.sourceId,
    required this.sourceName,
    required this.canonicalUrl,
    required this.title,
    required this.summary,
    required this.thumbnailUrl,
    required this.publishedAt,
    required this.topic,
    required this.eventClusterId,
    required this.state,
    this.position,
    this.slotType,
    this.score,
    this.eventType,
    this.articleType,
    this.expiresAt,
    this.instruments = const [],
    this.priceAtPublication,
    this.priceNow,
    this.outcomeState,
    this.authorTier,
  });

  factory Article.fromJson(Map<String, dynamic> j) => Article(
        id: j['id'] as int,
        sourceId: j['source_id'] as int,
        sourceName: j['source_name'] as String?,
        canonicalUrl: j['canonical_url'] as String,
        title: j['title'] as String,
        summary: (j['summary'] as String?) ?? '',
        thumbnailUrl: j['thumbnail_url'] as String?,
        publishedAt: _parseDate(j['published_at']),
        topic: j['topic'] as String?,
        eventClusterId: j['event_cluster_id'] as int?,
        state: (j['state'] as String?) ?? 'new',
        position: j['position'] as int?,
        slotType: j['slot_type'] as String?,
        score: (j['score'] as num?)?.toDouble(),
        eventType: j['event_type'] as String?,
        articleType: j['article_type'] as String?,
        expiresAt: _parseDate(j['expires_at']),
        instruments: ((j['instruments'] as List?) ?? const [])
            .map((e) => e.toString())
            .toList(),
        priceAtPublication:
            (j['price_at_publication'] as num?)?.toDouble(),
        priceNow: (j['price_now'] as num?)?.toDouble(),
        outcomeState: j['outcome_state'] as String?,
        authorTier: j['author_tier'] as String?,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'source_id': sourceId,
        'source_name': sourceName,
        'canonical_url': canonicalUrl,
        'title': title,
        'summary': summary,
        'thumbnail_url': thumbnailUrl,
        'published_at': publishedAt?.toIso8601String(),
        'topic': topic,
        'event_cluster_id': eventClusterId,
        'state': state,
        'position': position,
        'slot_type': slotType,
        'score': score,
        'event_type': eventType,
        'article_type': articleType,
        'expires_at': expiresAt?.toIso8601String(),
        'instruments': instruments,
        'price_at_publication': priceAtPublication,
        'price_now': priceNow,
        'outcome_state': outcomeState,
        'author_tier': authorTier,
      };

  bool get isExplore =>
      slotType == 'near_explore' || slotType == 'far_explore';
}

DateTime? _parseDate(Object? v) =>
    v is String && v.isNotEmpty ? DateTime.tryParse(v) : null;

class SourceStats {
  final int shown;
  final int opened;
  final int highRated;
  final double regretRate;
  const SourceStats({
    this.shown = 0,
    this.opened = 0,
    this.highRated = 0,
    this.regretRate = 0.0,
  });
  factory SourceStats.fromJson(Map<String, dynamic>? j) => SourceStats(
        shown: (j?['shown'] as int?) ?? 0,
        opened: (j?['opened'] as int?) ?? 0,
        highRated: (j?['high_rated'] as int?) ?? 0,
        regretRate: ((j?['regret_rate'] as num?) ?? 0).toDouble(),
      );
  Map<String, dynamic> toJson() => {
        'shown': shown,
        'opened': opened,
        'high_rated': highRated,
        'regret_rate': regretRate,
      };
}

class Source {
  final int id;
  final String name;
  final String feedUrl;
  final String? homepage;
  final String? domain;
  final String followState; // neutral | following | blocked
  final List<String> topics;
  final SourceStats stats;

  const Source({
    required this.id,
    required this.name,
    required this.feedUrl,
    required this.homepage,
    required this.domain,
    required this.followState,
    required this.topics,
    required this.stats,
  });

  factory Source.fromJson(Map<String, dynamic> j) => Source(
        id: j['id'] as int,
        name: j['name'] as String,
        feedUrl: (j['feed_url'] as String?) ?? '',
        homepage: j['homepage'] as String?,
        domain: j['domain'] as String?,
        followState: (j['follow_state'] as String?) ?? 'neutral',
        topics: ((j['topics'] as List?) ?? const [])
            .map((e) => e.toString())
            .toList(),
        stats: SourceStats.fromJson(j['stats'] as Map<String, dynamic>?),
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'feed_url': feedUrl,
        'homepage': homepage,
        'domain': domain,
        'follow_state': followState,
        'topics': topics,
        'stats': stats.toJson(),
      };

  Source copyWith({String? followState}) => Source(
        id: id,
        name: name,
        feedUrl: feedUrl,
        homepage: homepage,
        domain: domain,
        followState: followState ?? this.followState,
        topics: topics,
        stats: stats,
      );
}

/// One queued/posted event. [clientEventId] is the idempotency key;
/// [serverEventId] is filled in after a successful flush.
class ClientEvent {
  final String clientEventId;
  String type;
  final int? articleId;
  final int? sourceId;
  final Map<String, dynamic> payload;
  int? serverEventId;
  final DateTime createdAt;

  ClientEvent({
    required this.clientEventId,
    required this.type,
    this.articleId,
    this.sourceId,
    Map<String, dynamic>? payload,
    this.serverEventId,
    DateTime? createdAt,
  })  : payload = payload ?? {},
        createdAt = createdAt ?? DateTime.now();

  Map<String, dynamic> toWire() => {
        'type': type,
        if (articleId != null) 'article_id': articleId,
        if (sourceId != null) 'source_id': sourceId,
        if (payload.isNotEmpty) 'payload': payload,
        'client_event_id': clientEventId,
      };

  Map<String, dynamic> toJson() => {
        ...toWire(),
        'server_event_id': serverEventId,
        'created_at': createdAt.toIso8601String(),
      };

  factory ClientEvent.fromJson(Map<String, dynamic> j) => ClientEvent(
        clientEventId: j['client_event_id'] as String,
        type: j['type'] as String,
        articleId: j['article_id'] as int?,
        sourceId: j['source_id'] as int?,
        payload: (j['payload'] as Map?)?.cast<String, dynamic>() ?? {},
        serverEventId: j['server_event_id'] as int?,
        createdAt: _parseDate(j['created_at']),
      );
}

/// A history row as shown on the correction screen. Local entries are
/// built from [ClientEvent]s; server entries come from GET /history.
class HistoryEntry {
  final String localId; // client_event_id, or 'server-<id>'
  final int? serverEventId;
  String type;
  final Article? article;
  final int? sourceId;
  final DateTime createdAt;
  final int? supersededBy;

  HistoryEntry({
    required this.localId,
    required this.serverEventId,
    required this.type,
    required this.article,
    required this.sourceId,
    required this.createdAt,
    this.supersededBy,
  });

  factory HistoryEntry.fromJson(Map<String, dynamic> j) => HistoryEntry(
        localId: 'server-${j['event_id']}',
        serverEventId: j['event_id'] as int?,
        type: j['type'] as String,
        article: j['article'] == null
            ? null
            : Article.fromJson((j['article'] as Map).cast<String, dynamic>()),
        sourceId: j['source_id'] as int?,
        createdAt: _parseDate(j['created_at']) ?? DateTime.now(),
        supersededBy: j['superseded_by'] as int?,
      );

  bool get inEffect => supersededBy == null;
}

const explicitTypes = ['dislike', 'known', 'inbox', 'inbox_high'];

String typeLabel(String type) => switch (type) {
      'dislike' => '興味なし',
      'known' => 'もう知っている',
      'inbox' => 'Inbox',
      'inbox_high' => 'Inbox + 高評価',
      'open' => '開いた',
      'follow' => 'Follow',
      'block' => 'Block',
      'unfollow' => 'Unfollow',
      'unblock' => 'Unblock',
      _ => type,
    };

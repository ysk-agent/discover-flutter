import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'backend.dart';
import 'models.dart';

/// App state: backend selection, feed/inbox/sources/history, the
/// persistent event queue, and offline cache. Explicit actions apply
/// optimistically, queue an event with a client_event_id, and flush;
/// a failed flush leaves the queue for the next attempt (idempotent
/// on the server by client_event_id).
class AppState extends ChangeNotifier {
  Backend _backend = FakeBackend();
  bool get usingFake => _backend is FakeBackend;

  List<Article> feed = [];
  List<Article> inbox = [];
  List<Source> sources = [];
  List<HistoryEntry> history = [];
  double explorationRate = 0.2;
  String backendUrl = '';
  bool loading = false;
  String? error;

  final List<ClientEvent> _queue = [];
  int get queuedCount => _queue.length;
  final Set<int> _impressed = {};
  SharedPreferences? _prefs;
  final _random = Random();

  Future<void> init() async {
    _prefs = await SharedPreferences.getInstance();
    backendUrl = _prefs!.getString('backend_url') ?? '';
    explorationRate = _prefs!.getDouble('exploration_rate') ?? 0.2;
    _backend = backendUrl.isEmpty ? FakeBackend() : HttpBackend(backendUrl);
    _restoreQueue();
    _restoreCache();
    await refresh();
  }

  String _newClientId() =>
      'app-${DateTime.now().microsecondsSinceEpoch}-${_random.nextInt(1 << 32)}';

  void _restoreQueue() {
    final raw = _prefs!.getString('event_queue');
    if (raw == null) return;
    try {
      _queue
        ..clear()
        ..addAll((jsonDecode(raw) as List).map(
            (e) => ClientEvent.fromJson((e as Map).cast<String, dynamic>())));
    } catch (_) {
      _queue.clear();
    }
  }

  Future<void> _persistQueue() async {
    await _prefs!.setString(
        'event_queue', jsonEncode(_queue.map((e) => e.toJson()).toList()));
  }

  void _restoreCache() {
    List<Article> read(String key) {
      final raw = _prefs!.getString(key);
      if (raw == null) return [];
      try {
        return (jsonDecode(raw) as List)
            .map((e) =>
                Article.fromJson((e as Map).cast<String, dynamic>()))
            .toList();
      } catch (_) {
        return [];
      }
    }

    feed = read('cache_feed');
    inbox = read('cache_inbox');
  }

  Future<void> _persistCache() async {
    await _prefs!.setString(
        'cache_feed', jsonEncode(feed.map((a) => a.toJson()).toList()));
    await _prefs!.setString(
        'cache_inbox', jsonEncode(inbox.map((a) => a.toJson()).toList()));
  }

  Future<void> refresh() async {
    loading = true;
    error = null;
    notifyListeners();
    try {
      feed = await _backend.fetchFeed();
      inbox = await _backend.fetchInbox();
      sources = await _backend.fetchSources();
      explorationRate = await _backend.fetchExplorationRate();
      if (!usingFake) {
        history = await _backend.fetchHistory();
      }
      _impressed.clear();
      await _persistCache();
      await flushQueue();
    } catch (e) {
      error = usingFake ? null : 'backendに接続できません: $e';
    } finally {
      loading = false;
      notifyListeners();
    }
  }

  Future<void> setBackendUrl(String url) async {
    backendUrl = url.trim();
    await _prefs!.setString('backend_url', backendUrl);
    _backend = backendUrl.isEmpty ? FakeBackend() : HttpBackend(backendUrl);
    history = [];
    await refresh();
  }

  Future<void> setExplorationRate(double rate) async {
    explorationRate = rate.clamp(0.0, 0.5);
    await _prefs!.setDouble('exploration_rate', explorationRate);
    notifyListeners();
    try {
      await _backend.postExplorationRate(explorationRate);
    } catch (_) {
      // Kept locally; applied on next successful contact.
    }
  }

  void recordImpression(Article article) {
    if (!_impressed.add(article.id)) return;
    _queue.add(ClientEvent(
      clientEventId: _newClientId(),
      type: 'impression',
      articleId: article.id,
    ));
    _persistQueue();
  }

  /// Applies an explicit swipe action. Returns an undo closure.
  Future<void> Function() applyAction(Article article, String type) {
    final feedBefore = List<Article>.of(feed);
    final inboxBefore = List<Article>.of(inbox);
    feed = feed.where((a) => a.id != article.id).toList();
    if (type == 'inbox' || type == 'inbox_high') {
      inbox = [
        Article.fromJson({...article.toJson(), 'event_type': type}),
        ...inbox.where((a) => a.id != article.id),
      ];
    } else {
      inbox = inbox.where((a) => a.id != article.id).toList();
    }
    final event = ClientEvent(
      clientEventId: _newClientId(),
      type: type,
      articleId: article.id,
    );
    _queue.add(event);
    history = [
      HistoryEntry(
        localId: event.clientEventId,
        serverEventId: null,
        type: type,
        article: article,
        sourceId: article.sourceId,
        createdAt: event.createdAt,
      ),
      ...history,
    ];
    _persistQueue();
    _persistCache();
    notifyListeners();
    flushQueue();

    return () async {
      feed = feedBefore;
      inbox = inboxBefore;
      history =
          history.where((h) => h.localId != event.clientEventId).toList();
      if (_queue.remove(event)) {
        // Not yet flushed: dropping the queued event is the undo.
      } else if (event.serverEventId != null) {
        _queue.add(ClientEvent(
          clientEventId: _newClientId(),
          type: 'undo',
          articleId: article.id,
          payload: {'supersedes_event_id': event.serverEventId},
        ));
        await flushQueue();
      }
      await _persistQueue();
      await _persistCache();
      notifyListeners();
    };
  }

  Future<void> recordOpen(
      Article article, int dwellMs, double completion) async {
    final event = ClientEvent(
      clientEventId: _newClientId(),
      type: 'open',
      articleId: article.id,
      payload: {'dwell_ms': dwellMs, 'completion': completion},
    );
    _queue.add(event);
    history = [
      HistoryEntry(
        localId: event.clientEventId,
        serverEventId: null,
        type: 'open',
        article: article,
        sourceId: article.sourceId,
        createdAt: event.createdAt,
      ),
      ...history,
    ];
    await _persistQueue();
    notifyListeners();
    await flushQueue();
  }

  Future<void> setFollowState(Source source, String verb) async {
    final next = switch (verb) {
      'follow' => 'following',
      'block' => 'blocked',
      _ => 'neutral',
    };
    sources = sources
        .map((s) => s.id == source.id ? s.copyWith(followState: next) : s)
        .toList();
    if (next == 'blocked') {
      feed = feed.where((a) => a.sourceId != source.id).toList();
    }
    notifyListeners();
    try {
      await _backend.setFollowState(source.id, verb);
    } catch (e) {
      error = 'source状態の更新に失敗しました: $e';
      notifyListeners();
    }
  }

  Future<List<Article>> sourceArticles(int sourceId) =>
      _backend.fetchSourceArticles(sourceId);

  Future<void> correctHistory(HistoryEntry entry, String newType) async {
    if (entry.serverEventId != null && !usingFake) {
      await _backend.correctHistory(entry.serverEventId!, newType);
      history = await _backend.fetchHistory();
    } else {
      // Local/fake: mutate the queued event if it has not flushed,
      // otherwise queue a correction event.
      final queued =
          _queue.where((e) => e.clientEventId == entry.localId).toList();
      if (queued.isNotEmpty) {
        queued.first.type = newType;
      }
      entry.type = newType;
      await _persistQueue();
    }
    notifyListeners();
  }

  Future<void> undoHistory(HistoryEntry entry) async {
    if (entry.serverEventId != null && !usingFake) {
      await _backend.undoHistory(entry.serverEventId!);
      history = await _backend.fetchHistory();
    } else {
      _queue.removeWhere((e) => e.clientEventId == entry.localId);
      history = history.where((h) => h.localId != entry.localId).toList();
      await _persistQueue();
    }
    notifyListeners();
  }

  bool _flushing = false;
  Future<void> flushQueue() async {
    if (_flushing || _queue.isEmpty) return;
    _flushing = true;
    try {
      final batch = List<ClientEvent>.of(_queue);
      final ids = await _backend.postEvents(batch);
      for (var i = 0; i < batch.length && i < ids.length; i++) {
        batch[i].serverEventId = ids[i];
        final h = history.where((x) => x.localId == batch[i].clientEventId);
        if (h.isNotEmpty) {
          final old = h.first;
          history = history
              .map((x) => x.localId == old.localId
                  ? HistoryEntry(
                      localId: old.localId,
                      serverEventId: ids[i],
                      type: old.type,
                      article: old.article,
                      sourceId: old.sourceId,
                      createdAt: old.createdAt,
                    )
                  : x)
              .toList();
        }
      }
      _queue.removeWhere(batch.contains);
      await _persistQueue();
      notifyListeners();
    } catch (_) {
      // Offline or backend down: queue stays for the next flush.
    } finally {
      _flushing = false;
    }
  }
}

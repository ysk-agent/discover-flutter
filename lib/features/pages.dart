import 'package:material_ui/material_ui.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../data/models.dart';
import '../data/store.dart';
import '../widgets/article_row.dart';

void openArticle(BuildContext context, AppState state, Article article) {
  Navigator.of(context).push(MaterialPageRoute(
    builder: (_) => ReaderPage(state: state, article: article),
  ));
}

void showSourceSheet(BuildContext context, AppState state, Article article) {
  final matches =
      state.sources.where((s) => s.id == article.sourceId).toList();
  final source = matches.isEmpty ? null : matches.first;
  showModalBottomSheet<void>(
    context: context,
    builder: (sheetContext) => Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(article.sourceName ?? 'source',
              style: Theme.of(sheetContext).textTheme.titleMedium),
          if (source?.domain != null) Text(source!.domain!),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            children: [
              if (source != null && source.followState != 'following')
                FilledButton(
                  onPressed: () {
                    state.setFollowState(source, 'follow');
                    Navigator.pop(sheetContext);
                  },
                  child: const Text('Follow'),
                ),
              if (source != null && source.followState == 'following')
                OutlinedButton(
                  onPressed: () {
                    state.setFollowState(source, 'unfollow');
                    Navigator.pop(sheetContext);
                  },
                  child: const Text('Unfollow'),
                ),
              if (source != null && source.followState != 'blocked')
                OutlinedButton(
                  onPressed: () {
                    state.setFollowState(source, 'block');
                    Navigator.pop(sheetContext);
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('${source.name}をBlockしました')),
                    );
                  },
                  child: const Text('Block'),
                ),
              if (source != null && source.followState == 'blocked')
                FilledButton(
                  onPressed: () {
                    state.setFollowState(source, 'unblock');
                    Navigator.pop(sheetContext);
                  },
                  child: const Text('Unblock'),
                ),
              if (source != null)
                TextButton(
                  onPressed: () {
                    Navigator.pop(sheetContext);
                    Navigator.of(context).push(MaterialPageRoute(
                      builder: (_) =>
                          SourcePage(state: state, source: source),
                    ));
                  },
                  child: const Text('sourceページを開く'),
                ),
            ],
          ),
        ],
      ),
    ),
  );
}

void _applyWithUndo(
    BuildContext context, AppState state, Article article, String type) {
  final undo = state.applyAction(article, type);
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      content: Text('${typeLabel(type)}: ${article.title}',
          maxLines: 1, overflow: TextOverflow.ellipsis),
      action: SnackBarAction(label: 'Undo', onPressed: () => undo()),
    ));
}

class ArticleList extends StatelessWidget {
  final AppState state;
  final List<Article> articles;
  final String emptyText;
  final bool swipeable;
  const ArticleList({
    super.key,
    required this.state,
    required this.articles,
    required this.emptyText,
    this.swipeable = true,
  });

  @override
  Widget build(BuildContext context) {
    if (articles.isEmpty) {
      return Center(child: Text(emptyText));
    }
    return ListView.separated(
      itemCount: articles.length,
      separatorBuilder: (_, _) => const Divider(height: 1),
      itemBuilder: (context, i) {
        final article = articles[i];
        state.recordImpression(article);
        return ArticleRow(
          key: ValueKey(article.id),
          article: article,
          onTap: () => openArticle(context, state, article),
          onLongPress: () => showSourceSheet(context, state, article),
          onAction: swipeable
              ? (type) => _applyWithUndo(context, state, article, type)
              : null,
        );
      },
    );
  }
}

class SourcesPage extends StatelessWidget {
  final AppState state;
  const SourcesPage({super.key, required this.state});

  @override
  Widget build(BuildContext context) {
    if (state.sources.isEmpty) {
      return const Center(child: Text('sourceがありません'));
    }
    return ListView.separated(
      itemCount: state.sources.length,
      separatorBuilder: (_, _) => const Divider(height: 1),
      itemBuilder: (context, i) {
        final s = state.sources[i];
        return ListTile(
          title: Text(s.name),
          subtitle: Text(
            [
              if (s.domain != null) s.domain!,
              s.followState,
              '表示${s.stats.shown} 開封${s.stats.opened} 高評価${s.stats.highRated}',
              if (s.stats.regretRate > 0)
                'regret ${(s.stats.regretRate * 100).round()}%',
            ].join(' · '),
          ),
          trailing: PopupMenuButton<String>(
            onSelected: (verb) => state.setFollowState(s, verb),
            itemBuilder: (_) => [
              if (s.followState != 'following')
                const PopupMenuItem(value: 'follow', child: Text('Follow')),
              if (s.followState == 'following')
                const PopupMenuItem(
                    value: 'unfollow', child: Text('Unfollow')),
              if (s.followState != 'blocked')
                const PopupMenuItem(value: 'block', child: Text('Block')),
              if (s.followState == 'blocked')
                const PopupMenuItem(value: 'unblock', child: Text('Unblock')),
            ],
          ),
          onTap: () => Navigator.of(context).push(MaterialPageRoute(
            builder: (_) => SourcePage(state: state, source: s),
          )),
        );
      },
    );
  }
}

class SourcePage extends StatelessWidget {
  final AppState state;
  final Source source;
  const SourcePage({super.key, required this.state, required this.source});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(source.name)),
      body: FutureBuilder<List<Article>>(
        future: state.sourceArticles(source.id),
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snap.hasError) {
            return Center(child: Text('読み込みに失敗しました: ${snap.error}'));
          }
          return ArticleList(
            state: state,
            articles: snap.data ?? const [],
            emptyText: '記事がありません',
          );
        },
      ),
    );
  }
}

class HistoryPage extends StatelessWidget {
  final AppState state;
  const HistoryPage({super.key, required this.state});

  @override
  Widget build(BuildContext context) {
    if (state.history.isEmpty) {
      return const Center(child: Text('履歴がありません'));
    }
    return ListView.separated(
      itemCount: state.history.length,
      separatorBuilder: (_, _) => const Divider(height: 1),
      itemBuilder: (context, i) {
        final h = state.history[i];
        return ListTile(
          title: Text(h.article?.title ?? 'source ${h.sourceId}',
              maxLines: 2, overflow: TextOverflow.ellipsis),
          subtitle: Text(
              '${typeLabel(h.type)} · ${elapsedLabel(h.createdAt)}${h.inEffect ? '' : ' · 取消済み'}'),
          trailing: h.inEffect
              ? PopupMenuButton<String>(
                  onSelected: (value) {
                    if (value == 'undo') {
                      state.undoHistory(h);
                    } else {
                      state.correctHistory(h, value);
                    }
                  },
                  itemBuilder: (_) => [
                    for (final t in explicitTypes)
                      if (t != h.type)
                        PopupMenuItem(
                            value: t, child: Text('${typeLabel(t)}に変更')),
                    const PopupMenuItem(value: 'undo', child: Text('Undo')),
                  ],
                )
              : null,
          onTap: h.article == null
              ? null
              : () => openArticle(context, state, h.article!),
        );
      },
    );
  }
}

class SettingsPage extends StatefulWidget {
  final AppState state;
  const SettingsPage({super.key, required this.state});

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  late final TextEditingController _urlController;

  @override
  void initState() {
    super.initState();
    _urlController = TextEditingController(text: widget.state.backendUrl);
  }

  @override
  void dispose() {
    _urlController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text('探索比率 ${(state.explorationRate * 100).round()}%',
            style: Theme.of(context).textTheme.titleMedium),
        Slider(
          value: state.explorationRate,
          min: 0,
          max: 0.5,
          divisions: 10,
          label: '${(state.explorationRate * 100).round()}%',
          onChanged: (v) => state.setExplorationRate(v),
        ),
        const Text('次のfeed構築から反映されます。0%は純粋な活用のみです。'),
        const SizedBox(height: 24),
        Text('backend URL', style: Theme.of(context).textTheme.titleMedium),
        TextField(
          controller: _urlController,
          decoration: const InputDecoration(
            hintText: 'http://<tailnet-host>:8000（空欄でモック）',
          ),
          keyboardType: TextInputType.url,
        ),
        const SizedBox(height: 8),
        FilledButton(
          onPressed: () => state.setBackendUrl(_urlController.text),
          child: const Text('適用'),
        ),
        const SizedBox(height: 24),
        Text(state.usingFake ? '現在: モックbackend' : '現在: 実backend'),
        Text('未送信event: ${state.queuedCount}件'),
        OutlinedButton(
          onPressed: () => state.flushQueue(),
          child: const Text('eventを送信'),
        ),
        const SizedBox(height: 24),
        const Text('Discover Flutter 0.1.0'),
      ],
    );
  }
}

/// In-app WebView reader. Dwell and scroll completion are logged with
/// the open event; per design they are measured, not model signals.
class ReaderPage extends StatefulWidget {
  final AppState state;
  final Article article;
  const ReaderPage({super.key, required this.state, required this.article});

  @override
  State<ReaderPage> createState() => _ReaderPageState();
}

class _ReaderPageState extends State<ReaderPage> {
  late final WebViewController _controller;
  final _openedAt = DateTime.now();
  int _progress = 0;
  bool _logged = false;

  @override
  void initState() {
    super.initState();
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setNavigationDelegate(NavigationDelegate(
        onProgress: (p) {
          if (mounted) setState(() => _progress = p);
        },
      ))
      ..loadRequest(Uri.parse(widget.article.canonicalUrl));
  }

  Future<void> _logOpen() async {
    if (_logged) return;
    _logged = true;
    double completion = 0;
    try {
      final result = await _controller.runJavaScriptReturningResult(
        '(() => { const h = document.documentElement; '
        'const max = h.scrollHeight - h.clientHeight; '
        'return max <= 0 ? 1 : Math.min(1, window.scrollY / max); })()',
      );
      completion = double.tryParse(result.toString()) ?? 0;
    } catch (_) {
      completion = 0;
    }
    final dwell = DateTime.now().difference(_openedAt).inMilliseconds;
    await widget.state.recordOpen(widget.article, dwell, completion);
  }

  @override
  void dispose() {
    _logOpen();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.article.sourceName ?? '記事',
            maxLines: 1, overflow: TextOverflow.ellipsis),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: () => _controller.reload(),
          ),
        ],
        bottom: _progress < 100
            ? PreferredSize(
                preferredSize: const Size.fromHeight(2),
                child: LinearProgressIndicator(value: _progress / 100),
              )
            : null,
      ),
      body: WebViewWidget(controller: _controller),
    );
  }
}

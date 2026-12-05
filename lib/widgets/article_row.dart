import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../data/backend.dart';
import '../data/models.dart';

/// Two-stage swipe thresholds (logical pixels). Stage 1 at 72,
/// stage 2 at 160; the label/colour change at the boundary is the
/// point — overshooting left flips dislike into already-known.
const double kStage1 = 72;
const double kStage2 = 160;

String? stageForOffset(double dx) {
  if (dx <= -kStage2) return 'known';
  if (dx <= -kStage1) return 'dislike';
  if (dx >= kStage2) return 'inbox_high';
  if (dx >= kStage1) return 'inbox';
  return null;
}

Color stageColor(String? stage) => switch (stage) {
      'dislike' => const Color(0xFFB3261E),
      'known' => const Color(0xFF5F6368),
      'inbox' => const Color(0xFF0E7C66),
      'inbox_high' => const Color(0xFFB8860B),
      _ => Colors.transparent,
    };

String elapsedLabel(DateTime? t) {
  if (t == null) return '';
  final d = DateTime.now().difference(t);
  if (d.inMinutes < 60) return '${d.inMinutes}分前';
  if (d.inHours < 24) return '${d.inHours}時間前';
  return '${d.inDays}日前';
}

/// Meta line: source · elapsed · topic, plus the finance anti-misread
/// context (instrument, price since publication, expiry/outcome)
/// when the backend supplies it.
String metaLine(Article a) {
  final finance = <String>[
    ...a.instruments,
    if (a.priceAtPublication != null && a.priceNow != null)
      '${_price(a.priceAtPublication!)} → ${_price(a.priceNow!)}',
    if (a.outcomeState != null) a.outcomeState!,
    if (a.articleType == 'framework') 'framework',
  ];
  // Finance context goes before the topic so the one-line ellipsis
  // truncates the topic first: the price is the anti-misread
  // signal and must stay visible at phone width (seen truncated
  // as "51200 …" on the emulator, 2026-12-05). A topic that just
  // repeats an instrument is dropped.
  final parts = <String>[
    if (a.sourceName != null) a.sourceName!,
    elapsedLabel(a.publishedAt),
    ...finance,
    if (a.isExplore) '新しい話題',
    if (a.topic != null && !a.instruments.contains(a.topic)) a.topic!,
  ]..removeWhere((p) => p.isEmpty);
  return parts.join(' · ');
}

String _price(double v) =>
    v >= 100 ? v.toStringAsFixed(0) : v.toStringAsFixed(2);

class ArticleRow extends StatefulWidget {
  final Article article;
  final VoidCallback onTap;
  final VoidCallback onLongPress;
  final void Function(String type)? onAction;

  const ArticleRow({
    super.key,
    required this.article,
    required this.onTap,
    required this.onLongPress,
    this.onAction,
  });

  @override
  State<ArticleRow> createState() => _ArticleRowState();
}

class _ArticleRowState extends State<ArticleRow> {
  double _dx = 0;
  String? _stage;
  String? _ogImage;

  @override
  void initState() {
    super.initState();
    final thumb = widget.article.thumbnailUrl;
    if (thumb == null) {
      OgpResolver.resolve(widget.article.canonicalUrl).then((url) {
        if (mounted && url != null) setState(() => _ogImage = url);
      });
    }
  }

  void _onDragUpdate(DragUpdateDetails d) {
    setState(() {
      _dx = (_dx + d.delta.dx).clamp(-240.0, 240.0);
      final next = stageForOffset(_dx);
      if (next != _stage) {
        _stage = next;
        if (next != null) HapticFeedback.selectionClick();
      }
    });
  }

  void _onDragEnd(DragEndDetails d) {
    final stage = _stage;
    setState(() {
      _dx = 0;
      _stage = null;
    });
    if (stage != null) widget.onAction?.call(stage);
  }

  @override
  Widget build(BuildContext context) {
    final a = widget.article;
    final thumb = a.thumbnailUrl ?? _ogImage;
    final theme = Theme.of(context);
    return Stack(
      children: [
        Positioned.fill(
          child: Container(
            color: stageColor(_stage),
            alignment:
                _dx < 0 ? Alignment.centerRight : Alignment.centerLeft,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: _stage == null
                ? null
                : Text(
                    typeLabel(_stage!),
                    style: const TextStyle(
                        color: Colors.white, fontWeight: FontWeight.bold),
                  ),
          ),
        ),
        Transform.translate(
          offset: Offset(_dx, 0),
          child: Material(
            color: theme.colorScheme.surface,
            child: InkWell(
              onTap: widget.onTap,
              onLongPress: widget.onLongPress,
              child: GestureDetector(
                behavior: HitTestBehavior.translucent,
                onHorizontalDragUpdate:
                    widget.onAction == null ? null : _onDragUpdate,
                onHorizontalDragEnd:
                    widget.onAction == null ? null : _onDragEnd,
                child: Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(6),
                        child: SizedBox(
                          width: 72,
                          height: 54,
                          child: thumb == null
                              ? Container(
                                  color:
                                      theme.colorScheme.surfaceContainerHighest,
                                  child: Icon(Icons.article_outlined,
                                      color: theme.colorScheme.outline),
                                )
                              : Image.network(
                                  thumb,
                                  fit: BoxFit.cover,
                                  errorBuilder: (_, _, _) => Container(
                                    color: theme
                                        .colorScheme.surfaceContainerHighest,
                                    child: Icon(Icons.article_outlined,
                                        color: theme.colorScheme.outline),
                                  ),
                                ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              a.title,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.titleSmall,
                            ),
                            const SizedBox(height: 4),
                            Text(
                              metaLine(a),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodySmall?.copyWith(
                                  color: theme.colorScheme.outline),
                            ),
                          ],
                        ),
                      ),
                      if (a.eventType == 'inbox_high')
                        const Icon(Icons.star, size: 18, color: Colors.amber),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

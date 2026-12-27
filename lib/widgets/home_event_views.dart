import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/l10n/app_localizations.dart';
import '../core/theme/app_theme.dart';
import '../models/live_event.dart';
import '../pages/event_detail_page.dart';
import '../providers/app_providers.dart';
import '../ui/screens/add_event_screen.dart';
import 'ticket_stub_card.dart';

/// 首页长按演出条目弹出的快捷操作菜单（支持【修改演出记录】与【删除演出记录】）
Future<void> showEventLongPressMenu(
  BuildContext context,
  WidgetRef ref,
  LiveEvent event,
) async {
  final strings = ref.read(appStringsProvider);
  final action = await showModalBottomSheet<String>(
    context: context,
    backgroundColor: AppTheme.cardWhite,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (ctx) {
      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: const Color(0xFFCBD5E1),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      event.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w800,
                        color: AppTheme.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '${event.artist} · ${event.city} ${event.venue}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 11.5,
                        color: AppTheme.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              const Divider(height: 1),
              ListTile(
                leading: const CircleAvatar(
                  radius: 18,
                  backgroundColor: AppTheme.softBlue,
                  child: Icon(
                    Icons.edit_outlined,
                    color: AppTheme.primaryBlue,
                    size: 19,
                  ),
                ),
                title: Text(
                  strings.tr(
                    zhHans: '修改演出记录',
                    zhHant: '修改演出記錄',
                    en: 'Edit Live Event',
                    ja: 'ライブ記録を編集',
                  ),
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.textPrimary,
                  ),
                ),
                subtitle: Text(
                  strings.tr(
                    zhHans: '编辑演出名称、时间、场馆、票价、座位或歌单',
                    zhHant: '編輯演出名稱、時間、場館、票價、座位或歌單',
                    en: 'Update title, date, venue, price, seat or setlist',
                    ja: '公演名・日時・会場・料金・座席・セトリを編集',
                  ),
                  style: const TextStyle(fontSize: 11.5),
                ),
                onTap: () => Navigator.pop(ctx, 'edit'),
              ),
              ListTile(
                leading: CircleAvatar(
                  radius: 18,
                  backgroundColor: Colors.redAccent.withValues(alpha: 0.12),
                  child: const Icon(
                    Icons.delete_outline_rounded,
                    color: Colors.redAccent,
                    size: 19,
                  ),
                ),
                title: Text(
                  strings.tr(
                    zhHans: '删除演出记录',
                    zhHant: '刪除演出記錄',
                    en: 'Delete Live Event',
                    ja: 'ライブ記録を削除',
                  ),
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: Colors.redAccent,
                  ),
                ),
                subtitle: Text(
                  strings.tr(
                    zhHans: '从本地与云端移除该条演出记录',
                    zhHant: '從本機與雲端移除該筆演出記錄',
                    en: 'Remove from local device and cloud archive',
                    ja: '端末とクラウドからこの記録を削除します',
                  ),
                  style: const TextStyle(fontSize: 11.5),
                ),
                onTap: () => Navigator.pop(ctx, 'delete'),
              ),
            ],
          ),
        ),
      );
    },
  );

  if (!context.mounted || action == null) return;

  if (action == 'edit') {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => AddEventScreen(editingEvent: event),
      ),
    );
  } else if (action == 'delete') {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppTheme.cardWhite,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: Text(
          strings.tr(
            zhHans: '删除本场演出记录？',
            zhHant: '刪除本場演出記錄？',
            en: 'Delete Live Event?',
            ja: 'このライブ記録を削除しますか？',
          ),
        ),
        content: Text(
          strings.tr(
            zhHans: '确定要删除「${event.title}」吗？删除后将无法恢复。',
            zhHant: '確定要刪除「${event.title}」嗎？刪除後將無法恢復。',
            en: 'Delete "${event.title}"? This action cannot be undone.',
            ja: '「${event.title}」を削除しますか？元に戻せません。',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(strings.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(backgroundColor: Colors.redAccent),
            child: Text(strings.delete),
          ),
        ],
      ),
    );
    if (confirmed == true && context.mounted) {
      await ref.read(liveEventsProvider.notifier).removeEvent(event.id);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              strings.tr(
                zhHans: '已删除演出记录「${event.title}」',
                zhHant: '已刪除演出記錄「${event.title}」',
                en: 'Deleted "${event.title}"',
                ja: '「${event.title}」を削除しました',
              ),
            ),
            backgroundColor: AppTheme.primaryBlue,
          ),
        );
      }
    }
  }
}

/// 演出状态微标组件（全多语言极简标签：已开演 / 待开演 / 待开票）
class EventStatusBadge extends ConsumerWidget {
  final LiveEvent event;
  final bool compact;

  const EventStatusBadge({
    super.key,
    required this.event,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final strings = ref.watch(appStringsProvider);
    final status = event.effectiveStatus;
    Color bg;
    Color fg;

    switch (status) {
      case EventTicketStatus.pendingTicket:
        bg = const Color(0xFFFEF3C7);
        fg = const Color(0xFFB45309);
        break;
      case EventTicketStatus.upcoming:
        bg = const Color(0xFFD1FAE5);
        fg = const Color(0xFF065F46);
        break;
      case EventTicketStatus.attended:
        bg = const Color(0xFFF1F2F4);
        fg = const Color(0xFF4B5563);
        break;
    }

    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 5.5 : 6.5,
        vertical: compact ? 2 : 2.5,
      ),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        compact
            ? event.localizedStatusLabel(strings)
            : event.localizedStatusBadgeText(strings),
        style: TextStyle(
          fontSize: compact ? 9.5 : 10,
          fontWeight: FontWeight.w600,
          color: fg,
          height: 1.1,
        ),
      ),
    );
  }
}

/// 智能演出海报封面组件（优先展示本地/网络海报图；若无则生成高颜值定制渐变演出海报）
class EventPosterThumbnail extends StatelessWidget {
  final LiveEvent event;
  final double? width;
  final double? height;
  final double borderRadius;
  final bool showTextOverlayWhenGenerated;

  const EventPosterThumbnail({
    super.key,
    required this.event,
    this.width,
    this.height,
    this.borderRadius = 8,
    this.showTextOverlayWhenGenerated = true,
  });

  static const List<(Color, Color)> _posterPalettes = [
    (Color(0xFF18181B), Color(0xFF27272A)),
    (Color(0xFF1C1917), Color(0xFF292524)),
    (Color(0xFF1F2937), Color(0xFF374151)),
    (Color(0xFF27272A), Color(0xFF3F3F46)),
    (Color(0xFF262626), Color(0xFF404040)),
    (Color(0xFF1E1B18), Color(0xFF332E2A)),
  ];

  @override
  Widget build(BuildContext context) {
    final poster = event.posterUrl?.trim();
    final fallbackPhoto =
        (poster == null || poster.isEmpty) && event.photoUrls.isNotEmpty
        ? event.photoUrls.first
        : poster;

    return ClipRRect(
      borderRadius: BorderRadius.circular(borderRadius),
      child: SizedBox(
        width: width,
        height: height,
        child: _buildPosterContent(fallbackPhoto),
      ),
    );
  }

  Widget _buildPosterContent(String? pathOrUrl) {
    // 缩略图按 360px 宽度解码，避免解析出的超大原图海报一次性解码占满内存导致黑屏/闪退
    const decodeWidth = 360;
    if (pathOrUrl != null && pathOrUrl.isNotEmpty) {
      if (pathOrUrl.startsWith('http://') || pathOrUrl.startsWith('https://')) {
        return Image.network(
          pathOrUrl,
          fit: BoxFit.cover,
          cacheWidth: decodeWidth,
          gaplessPlayback: true,
          errorBuilder: (_, _, _) => _buildGeneratedPoster(),
        );
      } else {
        final f = File(pathOrUrl);
        if (f.existsSync()) {
          return Image.file(
            f,
            fit: BoxFit.cover,
            cacheWidth: decodeWidth,
            gaplessPlayback: true,
            errorBuilder: (_, _, _) => _buildGeneratedPoster(),
          );
        }
      }
    }
    return _buildGeneratedPoster();
  }

  Widget _buildGeneratedPoster() {
    final idx = event.id.hashCode.abs() % _posterPalettes.length;
    final palette = _posterPalettes[idx];

    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [palette.$1, palette.$2],
        ),
      ),
      child: Stack(
        fit: StackFit.expand,
        children: [
          Positioned(
            right: -12,
            top: -12,
            child: Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white.withValues(alpha: 0.1),
              ),
            ),
          ),
          if (showTextOverlayWhenGenerated)
            Padding(
              padding: const EdgeInsets.all(6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 4,
                      vertical: 1,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.18),
                      borderRadius: BorderRadius.circular(3),
                    ),
                    child: Text(
                      event.city,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 8,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
                  ),
                  Text(
                    event.artist,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 9.5,
                      fontWeight: FontWeight.w800,
                      color: Colors.white,
                      height: 1.15,
                    ),
                  ),
                ],
              ),
            )
          else
            Center(
              child: Padding(
                padding: const EdgeInsets.all(8.0),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.music_note_rounded,
                      color: Colors.white70,
                      size: 20,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      event.artist,
                      textAlign: TextAlign.center,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 9.5,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                        height: 1.15,
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// ==================== 视图 2：三列高清海报墙视图（自适应行高，完整展示演出名、艺人与场馆日期，不截断不遮挡） ====================
class PosterWallSliverGrid extends ConsumerWidget {
  final List<LiveEvent> events;

  const PosterWallSliverGrid({super.key, required this.events});

  Widget _buildPosterCard(
    BuildContext context,
    WidgetRef ref,
    LiveEvent event,
  ) {
    final dateStr =
        '${event.eventDate.year}.${event.eventDate.month.toString().padLeft(2, '0')}.${event.eventDate.day.toString().padLeft(2, '0')}';

    return GestureDetector(
      onTap: () {
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => EventDetailPage(eventId: event.id),
          ),
        );
      },
      onLongPress: () => showEventLongPressMenu(context, ref, event),
      child: Container(
        decoration: BoxDecoration(
          color: AppTheme.cardWhite,
          borderRadius: BorderRadius.circular(11),
          border: Border.all(color: AppTheme.dividerColor),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.025),
              blurRadius: 6,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // 上半部分：标准竖版海报比例 (0.71) 的高清演出海报区（文字在下方白底区完整展示，不遮挡海报）
              AspectRatio(
                aspectRatio: 0.71,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    EventPosterThumbnail(
                      event: event,
                      borderRadius: 0,
                      showTextOverlayWhenGenerated: false,
                    ),
                    Positioned(
                      top: 5,
                      left: 5,
                      right: 5,
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          EventStatusBadge(event: event, compact: true),
                          Flexible(
                            child: Container(
                              margin: const EdgeInsets.only(left: 4),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 4.5,
                                vertical: 1.5,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.black.withValues(alpha: 0.55),
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: Text(
                                event.city,
                                softWrap: true,
                                style: const TextStyle(
                                  fontSize: 8.5,
                                  fontWeight: FontWeight.w700,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),

              // 下半部分：自适应高度，完整展示演出名称 + 艺人 + 日期/场馆（无省略号截断）
              Padding(
                padding: const EdgeInsets.fromLTRB(6.5, 6, 6.5, 7),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      event.title,
                      softWrap: true,
                      style: const TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w800,
                        color: AppTheme.textPrimary,
                        height: 1.24,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      event.artist,
                      softWrap: true,
                      style: const TextStyle(
                        fontSize: 9.5,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.primaryBlue,
                        height: 1.2,
                      ),
                    ),
                    const SizedBox(height: 2.5),
                    Text(
                      '$dateStr · ${event.venue}',
                      softWrap: true,
                      style: const TextStyle(
                        fontSize: 8.5,
                        color: AppTheme.textSecondary,
                        height: 1.2,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rowCount = (events.length + 2) ~/ 3;
    return SliverList.builder(
      itemCount: rowCount,
      itemBuilder: (context, rowIndex) {
        final startIdx = rowIndex * 3;
        return Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: List.generate(3, (col) {
                final idx = startIdx + col;
                return Expanded(
                  child: Padding(
                    padding: EdgeInsets.only(right: col < 2 ? 9 : 0),
                    child: idx < events.length
                        ? _buildPosterCard(context, ref, events[idx])
                        : const SizedBox.shrink(),
                  ),
                );
              }),
            ),
          ),
        );
      },
    );
  }
}

/// ==================== 视图 3：仿真纪念票根夹视图（演出名称与其余票面信息全部自适应完整展示） ====================
class TicketStubsSliverList extends ConsumerWidget {
  final List<LiveEvent> events;

  const TicketStubsSliverList({super.key, required this.events});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return SliverList.builder(
      itemCount: events.length,
      itemBuilder: (context, index) {
        final event = events[index];
        final dateStr =
            '${event.eventDate.year}.${event.eventDate.month.toString().padLeft(2, '0')}.${event.eventDate.day.toString().padLeft(2, '0')} '
            '${event.eventDate.hour.toString().padLeft(2, '0')}:${event.eventDate.minute.toString().padLeft(2, '0')}';

        return Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: GestureDetector(
            onTap: () {
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => EventDetailPage(eventId: event.id),
                ),
              );
            },
            onLongPress: () => showEventLongPressMenu(context, ref, event),
            child: ClipPath(
              clipper: _HorizontalTicketNotchClipper(notchXRatio: 0.75),
              child: Container(
                decoration: BoxDecoration(
                  color: AppTheme.cardWhite,
                  borderRadius: BorderRadius.circular(13),
                  border: Border.all(color: AppTheme.softBlueBorder),
                ),
                child: IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // 左侧主票面 (占比 75%)：演出名 + 艺人 + 城市·场馆 + 日期·座位全部完整展示
                      Expanded(
                        flex: 75,
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(11, 10, 8, 10),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              EventPosterThumbnail(
                                event: event,
                                width: 66,
                                height: 94,
                                borderRadius: 8,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Wrap(
                                      spacing: 5,
                                      runSpacing: 4,
                                      crossAxisAlignment:
                                          WrapCrossAlignment.center,
                                      children: [
                                        EventStatusBadge(
                                          event: event,
                                          compact: false,
                                        ),
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 5,
                                            vertical: 1.5,
                                          ),
                                          decoration: BoxDecoration(
                                            color: AppTheme.softBlue,
                                            borderRadius: BorderRadius.circular(
                                              4,
                                            ),
                                          ),
                                          child: Text(
                                            event.platform,
                                            style: const TextStyle(
                                              fontSize: 9.5,
                                              fontWeight: FontWeight.w700,
                                              color: AppTheme.primaryBlue,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 5),
                                    // 演出名称：完整展示，不截断
                                    Text(
                                      event.title,
                                      softWrap: true,
                                      style: const TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w800,
                                        color: AppTheme.textPrimary,
                                        height: 1.28,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    // 艺人阵容：完整展示
                                    Text(
                                      event.artist,
                                      softWrap: true,
                                      style: const TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w600,
                                        color: AppTheme.textPrimary,
                                        height: 1.24,
                                      ),
                                    ),
                                    const SizedBox(height: 2.5),
                                    // 城市与场馆：完整展示
                                    Text(
                                      '${event.city} · ${event.venue}',
                                      softWrap: true,
                                      style: const TextStyle(
                                        fontSize: 10.5,
                                        color: AppTheme.textSecondary,
                                        height: 1.24,
                                      ),
                                    ),
                                    const SizedBox(height: 2.5),
                                    // 时间与座位号：完整展示
                                    Text(
                                      '$dateStr  |  ${event.seatInfo}',
                                      softWrap: true,
                                      style: const TextStyle(
                                        fontSize: 10,
                                        fontWeight: FontWeight.w600,
                                        color: AppTheme.primaryBlue,
                                        height: 1.24,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),

                      // 中间垂直票根虚线分割
                      SizedBox(
                        width: 10,
                        child: CustomPaint(
                          painter: _VerticalDashedLinePainter(),
                        ),
                      ),

                      // 右侧副券存根 (占比 25%)：点击可直接弹出高清纪念票根海报生成弹窗
                      Expanded(
                        flex: 25,
                        child: InkWell(
                          onTap: () =>
                              TicketStubShareModal.show(context, event),
                          child: Container(
                            color: AppTheme.softBlue.withValues(alpha: 0.45),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 8,
                            ),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text(
                                    event.price,
                                    style: const TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w900,
                                      color: AppTheme.primaryBlue,
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 3.5,
                                  ),
                                  decoration: BoxDecoration(
                                    color: AppTheme.primaryBlue,
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const Icon(
                                        Icons.qr_code_2_rounded,
                                        size: 11,
                                        color: Colors.white,
                                      ),
                                      const SizedBox(width: 2),
                                      Text(
                                        ref.watch(appStringsProvider).tr(
                                          zhHans: '晒票根',
                                          zhHant: '曬票根',
                                          en: 'Stub',
                                          ja: '半券',
                                        ),
                                        style: const TextStyle(
                                          fontSize: 9.5,
                                          fontWeight: FontWeight.w700,
                                          color: Colors.white,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _HorizontalTicketNotchClipper extends CustomClipper<Path> {
  final double notchXRatio;
  const _HorizontalTicketNotchClipper({this.notchXRatio = 0.75});

  @override
  Path getClip(Size size) {
    const r = 6.5;
    final notchX = size.width * notchXRatio;
    final rectPath = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(0, 0, size.width, size.height),
          const Radius.circular(13),
        ),
      );
    final holes = Path()
      ..addOval(Rect.fromCircle(center: Offset(notchX, 0), radius: r))
      ..addOval(
        Rect.fromCircle(center: Offset(notchX, size.height), radius: r),
      );
    return Path.combine(PathOperation.difference, rectPath, holes);
  }

  @override
  bool shouldReclip(covariant _HorizontalTicketNotchClipper oldClipper) =>
      oldClipper.notchXRatio != notchXRatio;
}

class _VerticalDashedLinePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = AppTheme.softBlueBorder
      ..strokeWidth = 1.1;
    final x = size.width / 2;
    for (double y = 8; y < size.height - 8; y += 5) {
      canvas.drawLine(Offset(x, y), Offset(x, y + 2.5), paint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// ==================== 视图 4：按演出艺人/组合归档视图（展开列表支持 2 行完整演出名与完整场馆座位） ====================
class ArtistGroupedArchiveView extends ConsumerStatefulWidget {
  final List<LiveEvent> events;

  const ArtistGroupedArchiveView({super.key, required this.events});

  @override
  ConsumerState<ArtistGroupedArchiveView> createState() =>
      _ArtistGroupedArchiveViewState();
}

class _ArtistGroupItem {
  final String artistName;
  final List<LiveEvent> events;
  final Set<String> cities;

  const _ArtistGroupItem({
    required this.artistName,
    required this.events,
    required this.cities,
  });

  int get count => events.length;
}

class _ArtistGroupedArchiveViewState
    extends ConsumerState<ArtistGroupedArchiveView> {
  String? _expandedArtist;

  List<_ArtistGroupItem> _buildArtistGroups() {
    final Map<String, List<LiveEvent>> map = {};
    final Map<String, Set<String>> cityMap = {};

    for (final evt in widget.events) {
      final parts = evt.artist
          .split(RegExp(r'[/×、,&+]'))
          .map((s) => s.trim())
          .where((s) => s.isNotEmpty)
          .toList();
      final names = parts.isEmpty ? ['未知艺人'] : parts;

      for (final name in names) {
        map.putIfAbsent(name, () => []).add(evt);
        cityMap.putIfAbsent(name, () => {}).add(evt.city);
      }
    }

    final list = <_ArtistGroupItem>[];
    map.forEach((artist, evts) {
      evts.sort((a, b) => b.eventDate.compareTo(a.eventDate));
      list.add(
        _ArtistGroupItem(
          artistName: artist,
          events: evts,
          cities: cityMap[artist] ?? {},
        ),
      );
    });

    list.sort((a, b) {
      final cmp = b.count.compareTo(a.count);
      if (cmp != 0) return cmp;
      return b.events.first.eventDate.compareTo(a.events.first.eventDate);
    });
    return list;
  }

  @override
  Widget build(BuildContext context) {
    final strings = ref.watch(appStringsProvider);
    final groups = _buildArtistGroups();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: AppTheme.softBlue.withValues(alpha: 0.6),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: AppTheme.softBlueBorder),
          ),
          child: Row(
            children: [
              const Icon(
                Icons.people_alt_outlined,
                size: 15,
                color: AppTheme.primaryBlue,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  strings.tr(
                    zhHans: '共解锁 ${groups.length} 组演出艺人/乐队 · 点击展开记录',
                    zhHant: '共解鎖 ${groups.length} 組演出藝人/樂團 · 點擊展開記錄',
                    en: '${groups.length} Artists Unlocked · Tap to expand',
                    ja: '${groups.length} 組のアーティスト · タップして履歴を表示',
                  ),
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.primaryBlue,
                  ),
                ),
              ),
            ],
          ),
        ),

        ...groups.map((group) {
          final isExpanded =
              _expandedArtist == group.artistName ||
              (_expandedArtist == null && group == groups.first);
          final latestDate = group.events.first.eventDate;
          final latestDateStr =
              '${latestDate.year}.${latestDate.month.toString().padLeft(2, '0')}.${latestDate.day.toString().padLeft(2, '0')}';

          return Container(
            margin: const EdgeInsets.only(bottom: 8),
            decoration: BoxDecoration(
              color: AppTheme.cardWhite,
              borderRadius: BorderRadius.circular(13),
              border: Border.all(
                color: isExpanded
                    ? AppTheme.softBlueBorder
                    : AppTheme.dividerColor,
              ),
            ),
            child: Column(
              children: [
                InkWell(
                  borderRadius: BorderRadius.circular(13),
                  onTap: () {
                    setState(() {
                      _expandedArtist = isExpanded ? '' : group.artistName;
                    });
                  },
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 38,
                          height: 38,
                          decoration: BoxDecoration(
                            color: AppTheme.primaryBlue,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          alignment: Alignment.center,
                          child: Text(
                            group.artistName.characters.firstOrNull
                                    ?.toUpperCase() ??
                                '?',
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                              color: Colors.white,
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                group.artistName,
                                softWrap: true,
                                style: const TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w800,
                                  color: AppTheme.textPrimary,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '${group.cities.join(' / ')} · $latestDateStr',
                                softWrap: true,
                                style: const TextStyle(
                                  fontSize: 10.5,
                                  color: AppTheme.textSecondary,
                                  height: 1.24,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: AppTheme.softBlue,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            strings.tr(
                              zhHans: '${group.count} 场',
                              zhHant: '${group.count} 場',
                              en: '${group.count}×',
                              ja: '${group.count} 公演',
                            ),
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              color: AppTheme.primaryBlue,
                            ),
                          ),
                        ),
                        const SizedBox(width: 4),
                        Icon(
                          isExpanded
                              ? Icons.keyboard_arrow_up_rounded
                              : Icons.keyboard_arrow_down_rounded,
                          size: 18,
                          color: AppTheme.textSecondary,
                        ),
                      ],
                    ),
                  ),
                ),
                if (isExpanded) ...[
                  const Divider(height: 1, color: AppTheme.dividerColor),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(10, 6, 10, 8),
                    child: Column(
                      children: group.events.map((evt) {
                        final dStr =
                            '${evt.eventDate.year}.${evt.eventDate.month.toString().padLeft(2, '0')}.${evt.eventDate.day.toString().padLeft(2, '0')}';
                        return InkWell(
                          borderRadius: BorderRadius.circular(8),
                          onTap: () {
                            Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) =>
                                    EventDetailPage(eventId: evt.id),
                              ),
                            );
                          },
                          onLongPress: () =>
                              showEventLongPressMenu(context, ref, evt),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 4,
                              vertical: 7,
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    EventStatusBadge(event: evt, compact: true),
                                    const SizedBox(width: 6),
                                    Expanded(
                                      child: Text(
                                        '$dStr · ${evt.platform}',
                                        softWrap: true,
                                        style: const TextStyle(
                                          fontSize: 10.5,
                                          fontWeight: FontWeight.w600,
                                          color: AppTheme.textSecondary,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    Text(
                                      evt.price,
                                      style: const TextStyle(
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w800,
                                        color: AppTheme.primaryBlue,
                                      ),
                                    ),
                                    const Icon(
                                      Icons.chevron_right_rounded,
                                      size: 15,
                                      color: AppTheme.textSecondary,
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  evt.title,
                                  softWrap: true,
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w800,
                                    color: AppTheme.textPrimary,
                                    height: 1.25,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  '${evt.city} · ${evt.venue}  |  ${evt.seatInfo}',
                                  softWrap: true,
                                  style: const TextStyle(
                                    fontSize: 10.5,
                                    color: AppTheme.textSecondary,
                                    height: 1.24,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                ],
              ],
            ),
          );
        }),
      ],
    );
  }
}

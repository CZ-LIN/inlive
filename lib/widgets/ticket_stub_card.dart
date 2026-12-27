import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gal/gal.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../core/l10n/app_localizations.dart';
import '../core/theme/app_theme.dart';
import '../models/live_event.dart';
import '../services/ticket_link_parser.dart';

/// 3 套可切换的仿真纪念票根配色主题
enum TicketStubSkin {
  /// 1. 经典热敏纸白
  thermalWhite(
    label: '经典热敏纸白',
    paperColor: Color(0xFFFAF9F6),
    paperSecondaryColor: Color(0xFFF2F1ED),
    borderColor: Color(0xFFE4E2DD),
    primaryTextColor: Color(0xFF111318),
    secondaryTextColor: Color(0xFF6B7280),
    accentColor: Color(0xFF18181B),
    badgeBgColor: Color(0xFFEBEAE4),
    barcodeColor: Color(0xFF18181B),
  ),

  /// 2. 暗夜黑胶
  neonNightBlack(
    label: '暗夜黑胶',
    paperColor: Color(0xFF121214),
    paperSecondaryColor: Color(0xFF1C1C1F),
    borderColor: Color(0xFF2E2E33),
    primaryTextColor: Color(0xFFF8FAFC),
    secondaryTextColor: Color(0xFF9CA3AF),
    accentColor: Color(0xFFE4E4E7),
    badgeBgColor: Color(0xFF27272A),
    barcodeColor: Color(0xFFE4E4E7),
  ),

  /// 3. 复古牛皮纸·流金
  vintageKraftLaser(
    label: '复古牛皮纸·流金',
    paperColor: Color(0xFFF5EFE2),
    paperSecondaryColor: Color(0xFFEBE1CD),
    borderColor: Color(0xFFD5C4A1),
    primaryTextColor: Color(0xFF2C221E),
    secondaryTextColor: Color(0xFF6E5A4F),
    accentColor: Color(0xFFB45309),
    badgeBgColor: Color(0xFFE8D8B9),
    barcodeColor: Color(0xFF3B2F2F),
  );

  final String label;
  final Color paperColor;
  final Color paperSecondaryColor;
  final Color borderColor;
  final Color primaryTextColor;
  final Color secondaryTextColor;
  final Color accentColor;
  final Color badgeBgColor;
  final Color barcodeColor;

  const TicketStubSkin({
    required this.label,
    required this.paperColor,
    required this.paperSecondaryColor,
    required this.borderColor,
    required this.primaryTextColor,
    required this.secondaryTextColor,
    required this.accentColor,
    required this.badgeBgColor,
    required this.barcodeColor,
  });
}

/// 自定义票根打孔裁剪器：
/// 在票根左右两侧撕裂分割线高度处绘制逼真的半圆打孔缺口，并在四角及底部边缘绘制票根细节
class TicketPerforatedClipper extends CustomClipper<Path> {
  /// 左右半圆打孔距卡片顶部的比例或固定高度偏移
  final double punchOffsetFromTop;

  /// 左右打孔半圆半径
  final double punchRadius;

  /// 卡片圆角半径
  final double cornerRadius;

  const TicketPerforatedClipper({
    this.punchOffsetFromTop = 192.0,
    this.punchRadius = 11.0,
    this.cornerRadius = 18.0,
  });

  @override
  Path getClip(Size size) {
    final path = Path();
    final r = cornerRadius;
    final pr = punchRadius;
    final punchY = punchOffsetFromTop.clamp(pr + r + 10, size.height - pr - r - 10);

    // 起点：左上圆角后
    path.moveTo(r, 0);

    // 顶部边缘 + 右上圆角
    path.lineTo(size.width - r, 0);
    path.arcToPoint(
      Offset(size.width, r),
      radius: Radius.circular(r),
      clockwise: true,
    );

    // 右侧边缘上半段 -> 右侧向内半圆打孔缺口
    path.lineTo(size.width, punchY - pr);
    path.arcToPoint(
      Offset(size.width, punchY + pr),
      radius: Radius.circular(pr),
      clockwise: false,
    );

    // 右侧边缘下半段 + 右下圆角
    path.lineTo(size.width, size.height - r);
    path.arcToPoint(
      Offset(size.width - r, size.height),
      radius: Radius.circular(r),
      clockwise: true,
    );

    // 底部边缘 + 左下圆角
    path.lineTo(r, size.height);
    path.arcToPoint(
      Offset(0, size.height - r),
      radius: Radius.circular(r),
      clockwise: true,
    );

    // 左侧边缘下半段 -> 左侧向内半圆打孔缺口
    path.lineTo(0, punchY + pr);
    path.arcToPoint(
      Offset(0, punchY - pr),
      radius: Radius.circular(pr),
      clockwise: false,
    );

    // 左侧边缘上半段 + 左上圆角闭合
    path.lineTo(0, r);
    path.arcToPoint(
      Offset(r, 0),
      radius: Radius.circular(r),
      clockwise: true,
    );

    path.close();
    return path;
  }

  @override
  bool shouldReclip(covariant TicketPerforatedClipper oldClipper) {
    return oldClipper.punchOffsetFromTop != punchOffsetFromTop ||
        oldClipper.punchRadius != punchRadius ||
        oldClipper.cornerRadius != cornerRadius;
  }
}

/// 仿真纪念票根组件（可用于详情展示或包裹在 RepaintBoundary 中高清导出）
class TicketStubCard extends StatelessWidget {
  final LiveEvent event;
  final TicketStubSkin skin;

  /// 上半部分海报区固定高度（与 TicketPerforatedClipper 打孔位置精准对齐）
  static const double headerHeight = 192.0;

  const TicketStubCard({
    super.key,
    required this.event,
    this.skin = TicketStubSkin.thermalWhite,
  });

  @override
  Widget build(BuildContext context) {
    final platformEnum = TicketPlatform.detect(
      url: event.sourceUrl,
      rawText: event.platform,
    );
    final dateStr =
        '${event.eventDate.year}.${event.eventDate.month.toString().padLeft(2, '0')}.${event.eventDate.day.toString().padLeft(2, '0')}';
    final timeStr =
        '${event.eventDate.hour.toString().padLeft(2, '0')}:${event.eventDate.minute.toString().padLeft(2, '0')}';
    final serialNo = _generateTicketSerial(event);

    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.14),
            blurRadius: 24,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: ClipPath(
        clipper: const TicketPerforatedClipper(
          punchOffsetFromTop: headerHeight,
          punchRadius: 11.0,
          cornerRadius: 18.0,
        ),
        child: Container(
          width: 345,
          decoration: BoxDecoration(
            color: skin.paperColor,
            gradient: skin == TicketStubSkin.vintageKraftLaser
                ? const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      Color(0xFFF7F1E5),
                      Color(0xFFEDE2CC),
                      Color(0xFFF3E9D7),
                    ],
                  )
                : null,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // ==================== 1. 上半部分：高清海报 + 渐变暗角 + 平台角标 + 演出主标题与艺人 ====================
              SizedBox(
                height: headerHeight,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    // 海报背景图或黑胶舞台质感默认封面
                    _buildPosterBackground(platformEnum),

                    // 渐变暗角遮罩，确保白色文字高对比度清晰可读
                    Container(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            Colors.black.withValues(alpha: 0.35),
                            Colors.black.withValues(alpha: 0.25),
                            Colors.black.withValues(alpha: 0.85),
                          ],
                        ),
                      ),
                    ),

                    // 顶部平台角标 + 城市徽章
                    Positioned(
                      top: 14,
                      left: 16,
                      right: 16,
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          // 平台角标
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 9,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: platformEnum.brandColor,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  platformEnum.icon,
                                  size: 12,
                                  color: Colors.white,
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  event.platform,
                                  style: const TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w800,
                                    color: Colors.white,
                                    letterSpacing: 0.3,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          // 纪念票标记（Flexible 防超长城市名溢出）
                          Flexible(
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 9,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.black.withValues(alpha: 0.45),
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(
                                  color: Colors.white.withValues(alpha: 0.25),
                                  width: 0.8,
                                ),
                              ),
                              child: Text(
                                'LIVE STUB · ${event.city}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w700,
                                  color: Colors.white,
                                  letterSpacing: 0.6,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),

                    // 底部演出主标题 + 艺人/乐队名称
                    Positioned(
                      left: 18,
                      right: 18,
                      bottom: 16,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            event.title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 17.5,
                              fontWeight: FontWeight.w900,
                              color: Colors.white,
                              height: 1.25,
                              shadows: [
                                Shadow(
                                  color: Colors.black54,
                                  blurRadius: 6,
                                  offset: Offset(0, 2),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 6),
                          Row(
                            children: [
                              Icon(
                                Icons.mic_external_on_rounded,
                                size: 14,
                                color: skin == TicketStubSkin.neonNightBlack
                                    ? const Color(0xFFE4E4E7)
                                    : const Color(0xFFFBBF24),
                              ),
                              const SizedBox(width: 5),
                              Expanded(
                                child: Text(
                                  event.artist,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                    color: Color(0xFFF1F5F9),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),

              // ==================== 2. 撕裂线虚线分割（与左右半圆打孔对齐） ====================
              SizedBox(
                height: 1,
                child: CustomPaint(
                  painter: _TicketDashedLinePainter(color: skin.borderColor),
                ),
              ),

              // ==================== 3. 下半部分：票面网格信息 + 五星评分 + 精选 Repo + 仿真条形码水印 ====================
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // 第一行网格：DATE / TIME / PRICE
                    Row(
                      children: [
                        Expanded(
                          flex: 3,
                          child: _TicketGridField(
                            label: 'DATE',
                            value: dateStr,
                            skin: skin,
                          ),
                        ),
                        Expanded(
                          flex: 2,
                          child: _TicketGridField(
                            label: 'TIME',
                            value: timeStr,
                            skin: skin,
                          ),
                        ),
                        Expanded(
                          flex: 3,
                          child: _TicketGridField(
                            label: 'PRICE',
                            value: event.price,
                            skin: skin,
                            highlightValue: true,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),

                    // 第二行网格：VENUE / SEAT
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          flex: 5,
                          child: _TicketGridField(
                            label: 'VENUE',
                            value: '${event.city} · ${event.venue}',
                            skin: skin,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          flex: 4,
                          child: _TicketGridField(
                            label: 'SEAT / SECTION',
                            value: event.seatInfo.isNotEmpty
                                ? event.seatInfo
                                : 'STANDING GA',
                            skin: skin,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),

                    // 用户五星评分 + 精选一句现场 Repo 框（歌名加 Expanded + ellipsis，彻底杜绝超长歌名溢出）
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: skin.paperSecondaryColor,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: skin.borderColor),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Text(
                                'RATING',
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 0.8,
                                  color: skin.secondaryTextColor,
                                ),
                              ),
                              const SizedBox(width: 6),
                              ...List.generate(5, (index) {
                                final full = event.rating >= index + 1;
                                final half =
                                    !full && event.rating >= index + 0.5;
                                return Icon(
                                  full
                                      ? Icons.star_rounded
                                      : (half
                                            ? Icons.star_half_rounded
                                            : Icons.star_outline_rounded),
                                  size: 14,
                                  color: const Color(0xFFF59E0B),
                                );
                              }),
                              const SizedBox(width: 4),
                              Text(
                                event.rating.toStringAsFixed(1),
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w800,
                                  color: skin.primaryTextColor,
                                ),
                              ),
                              if (event.setlist.isNotEmpty) ...[
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    '♪ ${event.setlist.first}${event.setlist.length > 1 ? ' +${event.setlist.length - 1}' : ''}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    textAlign: TextAlign.end,
                                    style: TextStyle(
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w600,
                                      color: skin.accentColor,
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                          if (event.notes.trim().isNotEmpty) ...[
                            const SizedBox(height: 8),
                            Text(
                              '“${event.notes.trim()}”',
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12,
                                height: 1.35,
                                fontStyle: FontStyle.italic,
                                color: skin.primaryTextColor.withValues(
                                  alpha: 0.88,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),

                    // ==================== 4. 底部细节：仿真装饰条形码 + 品牌水印 ====================
                    SizedBox(
                      height: 36,
                      width: double.infinity,
                      child: CustomPaint(
                        painter: _TicketBarcodePainter(
                          seed: serialNo,
                          barColor: skin.barcodeColor,
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'NO. $serialNo',
                          style: TextStyle(
                            fontSize: 9.5,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.8,
                            color: skin.secondaryTextColor,
                          ),
                        ),
                        Text(
                          'Recorded on InLive',
                          style: TextStyle(
                            fontSize: 9.5,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.3,
                            color: skin.accentColor,
                          ),
                        ),
                      ],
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

  /// 构建上半部分海报图层（优先加载网络/本地海报，无海报时绘制高质感舞台声波封面）
  Widget _buildPosterBackground(TicketPlatform platformEnum) {
    final poster = event.posterUrl?.trim();
    if (poster != null && poster.isNotEmpty) {
      if (poster.startsWith('http://') || poster.startsWith('https://')) {
        return Image.network(
          poster,
          fit: BoxFit.cover,
          cacheWidth: 1080,
          gaplessPlayback: true,
          errorBuilder: (_, _, _) => _buildFallbackStageCover(platformEnum),
        );
      } else {
        final file = File(poster);
        if (file.existsSync()) {
          return Image.file(
            file,
            fit: BoxFit.cover,
            cacheWidth: 1080,
            gaplessPlayback: true,
            errorBuilder: (_, _, _) => _buildFallbackStageCover(platformEnum),
          );
        }
      }
    }
    return _buildFallbackStageCover(platformEnum);
  }

  Widget _buildFallbackStageCover(TicketPlatform platformEnum) {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color(0xFF18181B),
            Color(0xFF27272A),
            Color(0xFF121214),
          ],
        ),
      ),
      child: Stack(
        children: [
          Positioned(
            right: -28,
            top: -28,
            child: Icon(
              Icons.album_rounded,
              size: 170,
              color: Colors.white.withValues(alpha: 0.08),
            ),
          ),
          Positioned(
            left: 20,
            top: 52,
            child: Icon(
              Icons.graphic_eq_rounded,
              size: 64,
              color: Colors.white.withValues(alpha: 0.12),
            ),
          ),
        ],
      ),
    );
  }

  String _generateTicketSerial(LiveEvent ev) {
    final d =
        '${ev.eventDate.year}${ev.eventDate.month.toString().padLeft(2, '0')}${ev.eventDate.day.toString().padLeft(2, '0')}';
    final hash = ev.id.hashCode.abs().toString().padLeft(4, '0').substring(0, 4);
    return 'INL-$d-$hash';
  }
}

/// 票面单个网格字段组件
class _TicketGridField extends StatelessWidget {
  final String label;
  final String value;
  final TicketStubSkin skin;
  final bool highlightValue;

  const _TicketGridField({
    required this.label,
    required this.value,
    required this.skin,
    this.highlightValue = false,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 9.5,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.5,
            color: skin.secondaryTextColor,
          ),
        ),
        const SizedBox(height: 3),
        Text(
          value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: highlightValue ? 15 : 13,
            fontWeight: highlightValue ? FontWeight.w900 : FontWeight.w700,
            color: highlightValue ? skin.accentColor : skin.primaryTextColor,
          ),
        ),
      ],
    );
  }
}

/// 票根撕裂线虚线绘制器
class _TicketDashedLinePainter extends CustomPainter {
  final Color color;

  const _TicketDashedLinePainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1.4
      ..style = PaintingStyle.stroke;

    const double dashWidth = 6.0;
    const double dashSpace = 4.5;
    double startX = 16.0;
    final double endX = size.width - 16.0;

    while (startX < endX) {
      canvas.drawLine(
        Offset(startX, 0),
        Offset((startX + dashWidth).clamp(0.0, endX), 0),
        paint,
      );
      startX += dashWidth + dashSpace;
    }
  }

  @override
  bool shouldRepaint(covariant _TicketDashedLinePainter oldDelegate) =>
      oldDelegate.color != color;
}

/// 仿真一维条形码绘制器（根据票根序列号生成具有粗细节奏感的装饰性条形码）
class _TicketBarcodePainter extends CustomPainter {
  final String seed;
  final Color barColor;

  const _TicketBarcodePainter({
    required this.seed,
    required this.barColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = barColor
      ..style = PaintingStyle.fill;

    final codeUnits = seed.codeUnits;
    if (codeUnits.isEmpty) return;
    double currentX = 0.0;
    int idx = 0;

    while (currentX < size.width) {
      final unit = codeUnits[idx % codeUnits.length];
      final barWidth = ((unit + idx) % 3 == 0)
          ? 3.2
          : (((unit + idx) % 2 == 0) ? 1.8 : 1.0);
      final gapWidth = ((unit * idx) % 3 == 0) ? 2.6 : 1.5;

      if (currentX + barWidth > size.width) break;
      canvas.drawRect(
        Rect.fromLTWH(currentX, 0, barWidth, size.height),
        paint,
      );
      currentX += barWidth + gapWidth;
      idx++;
    }
  }

  @override
  bool shouldRepaint(covariant _TicketBarcodePainter oldDelegate) =>
      oldDelegate.seed != seed || oldDelegate.barColor != barColor;
}

/// 仿真纪念票根预览、主题切换、高清截图保存与社交分享弹窗
class TicketStubShareModal extends ConsumerStatefulWidget {
  final LiveEvent event;

  const TicketStubShareModal({super.key, required this.event});

  static Future<void> show(BuildContext context, LiveEvent event) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => TicketStubShareModal(event: event),
    );
  }

  @override
  ConsumerState<TicketStubShareModal> createState() =>
      _TicketStubShareModalState();
}

class _TicketStubShareModalState extends ConsumerState<TicketStubShareModal> {
  final GlobalKey _repaintBoundaryKey = GlobalKey();
  TicketStubSkin _selectedSkin = TicketStubSkin.thermalWhite;
  bool _isProcessing = false;

  /// 使用 RepaintBoundary (pixelRatio: 3.0) 将票根组件渲染为视网膜级高清 PNG 字节流
  Future<Uint8List?> _captureHighResTicketPng() async {
    final boundary =
        _repaintBoundaryKey.currentContext?.findRenderObject()
            as RenderRepaintBoundary?;
    if (boundary == null) return null;
    final ui.Image image = await boundary.toImage(pixelRatio: 3.0);
    try {
      final ByteData? byteData = await image.toByteData(
        format: ui.ImageByteFormat.png,
      );
      return byteData?.buffer.asUint8List();
    } finally {
      image.dispose();
    }
  }

  /// 【保存到相册】：先校验并申请系统相册权限，再使用 gal 插件写入系统相册
  Future<void> _handleSaveToGallery() async {
    if (_isProcessing) return;
    final strings = ref.read(appStringsProvider);
    setState(() => _isProcessing = true);
    try {
      final hasAccess = await Gal.hasAccess(toAlbum: false);
      if (!hasAccess) {
        final granted = await Gal.requestAccess(toAlbum: false);
        if (!granted) {
          if (!mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                strings.tr(
                  zhHans: '未授予相册保存权限，请在系统设置中开启后重试',
                  zhHant: '未授予相簿儲存權限，請在系統設定中開啟後重試',
                  en: 'Gallery permission denied. Please allow photo access in Settings.',
                  ja: '写真へのアクセス権限がありません。端末の設定から許可してください。',
                ),
              ),
            ),
          );
          return;
        }
      }

      final pngBytes = await _captureHighResTicketPng();
      if (pngBytes == null) return;

      await Gal.putImageBytes(
        pngBytes,
        name:
            'inlive_ticket_${widget.event.id}_${DateTime.now().millisecondsSinceEpoch}',
      );

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Row(
            children: [
              const Icon(
                Icons.check_circle_rounded,
                color: Colors.white,
                size: 18,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  strings.tr(
                    zhHans: '纪念票根高清图已保存至手机相册！',
                    zhHant: '紀念票根高清圖已儲存至手機相簿！',
                    en: 'HD ticket stub saved to gallery!',
                    ja: '高画質の記念半券をアルバムに保存しました！',
                  ),
                ),
              ),
            ],
          ),
          backgroundColor: AppTheme.primaryBlue,
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            strings.tr(
              zhHans: '保存相册失败：$e',
              zhHant: '儲存相簿失敗：$e',
              en: 'Failed to save image: $e',
              ja: '保存に失敗しました：$e',
            ),
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _isProcessing = false);
    }
  }

  /// 【分享票根】：使用 share_plus (Share.shareXFiles) 调用系统原生分享面板
  Future<void> _handleShareTicket() async {
    if (_isProcessing) return;
    final strings = ref.read(appStringsProvider);
    setState(() => _isProcessing = true);
    try {
      final pngBytes = await _captureHighResTicketPng();
      if (pngBytes == null) return;

      final tempDir = await getTemporaryDirectory();
      final filePath =
          '${tempDir.path}/inlive_ticket_${widget.event.id}_${DateTime.now().millisecondsSinceEpoch}.png';
      final file = File(filePath);
      await file.writeAsBytes(pngBytes);

      await Share.shareXFiles(
        [XFile(file.path)],
        text:
            'InLive · ${widget.event.title} · ${widget.event.artist} @ ${widget.event.venue}',
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            strings.tr(
              zhHans: '调用系统分享失败：$e',
              zhHant: '呼叫系統分享失敗：$e',
              en: 'Unable to open share sheet: $e',
              ja: '共有メニューを開けませんでした：$e',
            ),
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _isProcessing = false);
    }
  }

  String _skinLabel(TicketStubSkin skin, AppStrings strings) {
    switch (skin) {
      case TicketStubSkin.thermalWhite:
        return strings.tr(
          zhHans: '经典热敏纸白',
          zhHant: '經典熱感紙白',
          en: 'Archival Paper',
          ja: 'クラシック紙白',
        );
      case TicketStubSkin.neonNightBlack:
        return strings.tr(
          zhHans: '暗夜黑胶',
          zhHant: '暗夜黑膠',
          en: 'Vinyl Black',
          ja: 'バイナル黒',
        );
      case TicketStubSkin.vintageKraftLaser:
        return strings.tr(
          zhHans: '复古牛皮纸·流金',
          zhHant: '復古牛皮紙·流金',
          en: 'Vintage Kraft Gold',
          ja: 'ヴィンテージ金箔',
        );
    }
  }

  /// 切换票根皮肤主题
  void _onSelectSkin(TicketStubSkin skin) {
    setState(() => _selectedSkin = skin);
  }

  @override
  Widget build(BuildContext context) {
    final strings = ref.watch(appStringsProvider);

    return Container(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
      decoration: const BoxDecoration(
        color: AppTheme.bgPage,
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // 顶部拖拽指示条
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: const Color(0xFFCBD5E1),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(height: 12),

            // 标题栏
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  strings.tr(
                    zhHans: '专属纪念票根生成与分享',
                    zhHant: '專屬紀念票根產生與分享',
                    en: 'Commemorative Ticket Stub',
                    ja: '記念半券の作成と共有',
                  ),
                  style: const TextStyle(
                    fontSize: 16.5,
                    fontWeight: FontWeight.w800,
                    color: AppTheme.textPrimary,
                  ),
                ),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close_rounded),
                ),
              ],
            ),
            const SizedBox(height: 8),

            // 3 套票根配色主题切换器
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: TicketStubSkin.values.map((skin) {
                  final isSelected = _selectedSkin == skin;
                  final label = _skinLabel(skin, strings);
                  return Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      selected: isSelected,
                      selectedColor: AppTheme.softBlue,
                      backgroundColor: AppTheme.cardWhite,
                      side: BorderSide(
                        color: isSelected
                            ? AppTheme.primaryBlue
                            : AppTheme.dividerColor,
                      ),
                      label: Text(
                        label,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: isSelected
                              ? FontWeight.w700
                              : FontWeight.w500,
                          color: isSelected
                              ? AppTheme.primaryBlue
                              : AppTheme.textPrimary,
                        ),
                      ),
                      onSelected: (_) => _onSelectSkin(skin),
                    ),
                  );
                }).toList(),
              ),
            ),
            const SizedBox(height: 14),

            // 包裹在 RepaintBoundary 中的仿真纪念票根卡片
            Flexible(
              child: SingleChildScrollView(
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 4,
                    vertical: 6,
                  ),
                  child: RepaintBoundary(
                    key: _repaintBoundaryKey,
                    child: TicketStubCard(
                      event: widget.event,
                      skin: _selectedSkin,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 16),

            // 底部双操作按钮：【保存到相册】 + 【分享票根】
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _isProcessing ? null : _handleSaveToGallery,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppTheme.primaryBlue,
                      backgroundColor: AppTheme.cardWhite,
                      side: const BorderSide(
                        color: AppTheme.primaryBlue,
                        width: 1.3,
                      ),
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    icon: const Icon(Icons.download_rounded, size: 19),
                    label: Text(
                      strings.tr(
                        zhHans: '保存到相册',
                        zhHant: '儲存到相簿',
                        en: 'Save Image',
                        ja: '画像保存',
                      ),
                      style: const TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton.icon(
                    onPressed: _isProcessing ? null : _handleShareTicket,
                    style: FilledButton.styleFrom(
                      backgroundColor: AppTheme.primaryBlue,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    icon: _isProcessing
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(Icons.ios_share_rounded, size: 18),
                    label: Text(
                      strings.tr(
                        zhHans: '分享票根',
                        zhHant: '分享票根',
                        en: 'Share Stub',
                        ja: '共有する',
                      ),
                      style: const TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}


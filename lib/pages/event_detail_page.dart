import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../core/l10n/app_localizations.dart';
import '../core/theme/app_theme.dart';
import '../models/live_event.dart';
import '../providers/app_providers.dart';
import '../services/local_backup_service.dart';
import '../services/ticket_link_parser.dart';
import '../ui/screens/add_event_screen.dart';
import '../widgets/ticket_stub_card.dart';

/// 演出详情页：展示完整观演档案、上传/浏览现场实拍照片、查看歌单与 Repo，并可一键生成专属纪念票根
class EventDetailPage extends ConsumerStatefulWidget {
  final String eventId;

  const EventDetailPage({super.key, required this.eventId});

  @override
  ConsumerState<EventDetailPage> createState() => _EventDetailPageState();
}

class _EventDetailPageState extends ConsumerState<EventDetailPage> {
  final ImagePicker _picker = ImagePicker();
  bool _isUploadingPhotos = false;

  /// 选择并上传多张现场实拍照片（相册多选或相机拍照）
  Future<void> _pickAndAddLivePhotos(
    LiveEvent currentEvent, {
    required ImageSource source,
  }) async {
    if (_isUploadingPhotos) return;
    setState(() => _isUploadingPhotos = true);
    try {
      final newPaths = <String>[];
      if (source == ImageSource.gallery) {
        final pickedList = await _picker.pickMultiImage(imageQuality: 88);
        for (final xfile in pickedList) {
          final persistedPath =
              await LocalBackupService.persistPickedMediaFile(xfile.path);
          newPaths.add(persistedPath);
        }
      } else {
        final captured = await _picker.pickImage(
          source: ImageSource.camera,
          imageQuality: 88,
        );
        if (captured != null) {
          final persistedPath =
              await LocalBackupService.persistPickedMediaFile(captured.path);
          newPaths.add(persistedPath);
        }
      }

      if (newPaths.isEmpty) return;

      final updatedPhotos = [...currentEvent.photoUrls, ...newPaths];
      final updatedEvent = currentEvent.copyWith(photoUrls: updatedPhotos);
      await ref.read(liveEventsProvider.notifier).updateEvent(updatedEvent);

      if (!mounted) return;
      final strings = ref.read(appStringsProvider);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            strings.tr(
              zhHans: '已成功添加 ${newPaths.length} 张现场实拍照片',
              zhHant: '已成功新增 ${newPaths.length} 張現場實拍照片',
              en: 'Added ${newPaths.length} live photo(s)',
              ja: 'ライブ写真を ${newPaths.length} 枚追加しました',
            ),
          ),
          backgroundColor: AppTheme.primaryBlue,
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      final strings = ref.read(appStringsProvider);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            strings.tr(
              zhHans: '选择照片失败：$e',
              zhHant: '選擇照片失敗：$e',
              en: 'Failed to pick photos: $e',
              ja: '写真の選択に失敗しました：$e',
            ),
          ),
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _isUploadingPhotos = false);
      }
    }
  }

  /// 更换或上传演出海报封面
  Future<void> _pickPosterImage(LiveEvent currentEvent) async {
    try {
      final picked = await _picker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 90,
      );
      if (picked == null) return;
      final persistedPoster =
          await LocalBackupService.persistPickedMediaFile(picked.path);
      final updated = currentEvent.copyWith(posterUrl: persistedPoster);
      await ref.read(liveEventsProvider.notifier).updateEvent(updated);
      if (!mounted) return;
      final strings = ref.read(appStringsProvider);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            strings.tr(
              zhHans: '已更新演出海报封面',
              zhHant: '已更新演出海報封面',
              en: 'Poster updated',
              ja: 'ポスター画像を更新しました',
            ),
          ),
          backgroundColor: AppTheme.primaryBlue,
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      final strings = ref.read(appStringsProvider);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            strings.tr(
              zhHans: '更换海报失败：$e',
              zhHant: '更換海報失敗：$e',
              en: 'Failed to update poster: $e',
              ja: 'ポスターの更新に失敗しました：$e',
            ),
          ),
        ),
      );
    }
  }

  /// 删除单张现场照片
  Future<void> _removePhotoAt(LiveEvent currentEvent, int index) async {
    final updatedPhotos = [...currentEvent.photoUrls]..removeAt(index);
    final updatedEvent = currentEvent.copyWith(photoUrls: updatedPhotos);
    await ref.read(liveEventsProvider.notifier).updateEvent(updatedEvent);
  }

  /// 弹出添加照片来源选择底部菜单（从相册多选 / 拍照）
  void _showAddPhotoSourceSheet(LiveEvent currentEvent) {
    final strings = ref.read(appStringsProvider);
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppTheme.cardWhite,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const CircleAvatar(
                  backgroundColor: AppTheme.softBlue,
                  child: Icon(
                    Icons.photo_library_rounded,
                    color: AppTheme.primaryBlue,
                  ),
                ),
                title: Text(
                  strings.tr(
                    zhHans: '从手机相册选择（支持多选）',
                    zhHant: '從手機相簿選擇（支援多選）',
                    en: 'Choose from Gallery (Multi-select)',
                    ja: 'アルバムから選択（複数選択可）',
                  ),
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                onTap: () {
                  Navigator.pop(ctx);
                  _pickAndAddLivePhotos(
                    currentEvent,
                    source: ImageSource.gallery,
                  );
                },
              ),
              ListTile(
                leading: const CircleAvatar(
                  backgroundColor: AppTheme.softBlue,
                  child: Icon(
                    Icons.camera_alt_rounded,
                    color: AppTheme.primaryBlue,
                  ),
                ),
                title: Text(
                  strings.tr(
                    zhHans: '使用相机拍摄照片',
                    zhHant: '使用相機拍攝照片',
                    en: 'Take a Photo',
                    ja: 'カメラで撮影する',
                  ),
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                onTap: () {
                  Navigator.pop(ctx);
                  _pickAndAddLivePhotos(
                    currentEvent,
                    source: ImageSource.camera,
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// 删除整场演出确认
  Future<void> _confirmDeleteEvent(LiveEvent event, AppStrings strings) async {
    final ok = await showDialog<bool>(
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
    if (ok == true && mounted) {
      await ref.read(liveEventsProvider.notifier).removeEvent(event.id);
      if (mounted) Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = ref.watch(appStringsProvider);
    final events = ref.watch(liveEventsProvider);
    final event = events.where((e) => e.id == widget.eventId).firstOrNull;

    if (event == null) {
      return Scaffold(
        appBar: AppBar(
          title: Text(
            strings.tr(
              zhHans: '演出详情',
              zhHant: '演出詳情',
              en: 'Show Details',
              ja: '公演詳細',
            ),
          ),
        ),
        body: Center(
          child: Text(
            strings.tr(
              zhHans: '该演出记录不存在或已被删除',
              zhHant: '該演出記錄不存在或已被刪除',
              en: 'This live event no longer exists.',
              ja: 'この記録は見つからないか削除されました。',
            ),
          ),
        ),
      );
    }

    final dateStr =
        '${event.eventDate.year}-${event.eventDate.month.toString().padLeft(2, '0')}-${event.eventDate.day.toString().padLeft(2, '0')} '
        '${event.eventDate.hour.toString().padLeft(2, '0')}:${event.eventDate.minute.toString().padLeft(2, '0')}';

    final platformMeta = TicketPlatform.detect(
      url: event.sourceUrl,
      rawText: event.platform,
    );

    return Scaffold(
      appBar: AppBar(
        title: Text(
          strings.tr(
            zhHans: '演出详情',
            zhHant: '演出詳情',
            en: 'Show Details',
            ja: '公演詳細',
          ),
        ),
        actions: [
          IconButton(
            tooltip: strings.tr(
              zhHans: '修改记录',
              zhHant: '修改記錄',
              en: 'Edit',
              ja: '編集',
            ),
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => AddEventScreen(editingEvent: event),
                ),
              );
            },
            icon: const Icon(
              Icons.edit_outlined,
              color: AppTheme.primaryBlue,
            ),
          ),
          IconButton(
            tooltip: strings.delete,
            onPressed: () => _confirmDeleteEvent(event, strings),
            icon: const Icon(
              Icons.delete_outline_rounded,
              color: Colors.redAccent,
            ),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 110),
        children: [
          // ==================== 1. 顶部海报与演出主标题卡片 ====================
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: AppTheme.cardWhite,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: AppTheme.dividerColor),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.03),
                  blurRadius: 14,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // 左侧海报缩略图（点击可上传/更换海报）
                GestureDetector(
                  onTap: () => _pickPosterImage(event),
                  child: Stack(
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(14),
                        child: SizedBox(
                          width: 96,
                          height: 128,
                          child: _buildPosterImage(
                            event.posterUrl,
                            platformMeta,
                          ),
                        ),
                      ),
                      Positioned(
                        right: 6,
                        bottom: 6,
                        child: Container(
                          padding: const EdgeInsets.all(5),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.6),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.edit_rounded,
                            size: 13,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 16),
                // 右侧标题、艺人、平台标签与评分
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 9,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: AppTheme.softBlue,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              strings.platformLabel(event.platform),
                              style: const TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                                color: AppTheme.primaryBlue,
                              ),
                            ),
                          ),
                          const Spacer(),
                          Text(
                            event.price,
                            style: const TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w800,
                              color: AppTheme.primaryBlue,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Text(
                        event.title,
                        style: const TextStyle(
                          fontSize: 17.5,
                          fontWeight: FontWeight.w800,
                          color: AppTheme.textPrimary,
                          height: 1.35,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          const Icon(
                            Icons.mic_none_rounded,
                            size: 16,
                            color: AppTheme.primaryBlue,
                          ),
                          const SizedBox(width: 4),
                          Expanded(
                            child: Text(
                              event.artist,
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                                color: AppTheme.textSecondary,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          ...List.generate(5, (idx) {
                            return Icon(
                              event.rating >= idx + 1
                                  ? Icons.star_rounded
                                  : Icons.star_outline_rounded,
                              size: 18,
                              color: AppTheme.starAmber,
                            );
                          }),
                          const SizedBox(width: 6),
                          Text(
                            event.rating.toStringAsFixed(1),
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: AppTheme.textPrimary,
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
          const SizedBox(height: 18),

          // ==================== 2. 票面时间、场馆与座位档案 ====================
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: AppTheme.cardWhite,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: AppTheme.dividerColor),
            ),
            child: Column(
              children: [
                _DetailInfoRow(
                  icon: Icons.calendar_today_rounded,
                  label: strings.tr(
                    zhHans: '演出时间',
                    zhHant: '演出時間',
                    en: 'Date & Time',
                    ja: '公演日時',
                  ),
                  value: dateStr,
                ),
                const Divider(height: 28),
                _DetailInfoRow(
                  icon: Icons.stadium_outlined,
                  label: strings.tr(
                    zhHans: '城市与场馆',
                    zhHant: '城市與場館',
                    en: 'City & Venue',
                    ja: '都市・会場',
                  ),
                  value: '${event.city} · ${event.venue}',
                ),
                const Divider(height: 28),
                _DetailInfoRow(
                  icon: Icons.event_seat_outlined,
                  label: strings.tr(
                    zhHans: '座位 / 入场番号',
                    zhHant: '座位 / 入場番號',
                    en: 'Seat / Entry #',
                    ja: '座席・整理番号',
                  ),
                  value: event.seatInfo.isNotEmpty
                      ? event.seatInfo
                      : 'Standing GA',
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),

          // ==================== 3. 当场实拍照片相册（支持上传、网格浏览、全屏放大预览与删除） ====================
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: AppTheme.cardWhite,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: AppTheme.dividerColor),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        const Icon(
                          Icons.photo_library_outlined,
                          size: 20,
                          color: AppTheme.primaryBlue,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          strings.tr(
                            zhHans: '现场实拍记录 (${event.photoUrls.length})',
                            zhHant: '現場實拍記錄 (${event.photoUrls.length})',
                            en: 'Live Photos (${event.photoUrls.length})',
                            ja: 'ライブ写真 (${event.photoUrls.length})',
                          ),
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            color: AppTheme.textPrimary,
                          ),
                        ),
                      ],
                    ),
                    TextButton.icon(
                      onPressed: _isUploadingPhotos
                          ? null
                          : () => _showAddPhotoSourceSheet(event),
                      icon: const Icon(Icons.add_a_photo_outlined, size: 17),
                      label: Text(
                        strings.tr(
                          zhHans: '上传照片',
                          zhHant: '上傳照片',
                          en: 'Add Photos',
                          ja: '写真を追加',
                        ),
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                if (event.photoUrls.isEmpty)
                  InkWell(
                    onTap: () => _showAddPhotoSourceSheet(event),
                    borderRadius: BorderRadius.circular(14),
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(vertical: 28),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF8FAFC),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: AppTheme.softBlueBorder),
                      ),
                      child: Column(
                        children: [
                          const Icon(
                            Icons.add_photo_alternate_outlined,
                            size: 36,
                            color: AppTheme.primaryBlue,
                          ),
                          const SizedBox(height: 8),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 16),
                            child: Text(
                              strings.tr(
                                zhHans: '点击上传当场演出的实拍照片、大屏或纸质票合照',
                                zhHant: '點擊上傳當場演出的實拍照片、大螢幕或紙質票合照',
                                en: 'Tap to add concert photos, stage shots or physical ticket pics',
                                ja: 'タップしてライブ写真や紙チケットの写真を記録',
                              ),
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                fontSize: 13,
                                color: AppTheme.textSecondary,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                else
                  GridView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: event.photoUrls.length + 1,
                    gridDelegate:
                        const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 3,
                          mainAxisSpacing: 10,
                          crossAxisSpacing: 10,
                          childAspectRatio: 1.0,
                        ),
                    itemBuilder: (ctx, idx) {
                      if (idx == event.photoUrls.length) {
                        return InkWell(
                          onTap: () => _showAddPhotoSourceSheet(event),
                          borderRadius: BorderRadius.circular(12),
                          child: Container(
                            decoration: BoxDecoration(
                              color: AppTheme.softBlue.withValues(alpha: 0.5),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: AppTheme.softBlueBorder,
                              ),
                            ),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                const Icon(
                                  Icons.add_rounded,
                                  color: AppTheme.primaryBlue,
                                  size: 28,
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  strings.tr(
                                    zhHans: '继续添加',
                                    zhHant: '繼續新增',
                                    en: 'Add More',
                                    ja: '追加する',
                                  ),
                                  style: const TextStyle(
                                    fontSize: 11.5,
                                    color: AppTheme.primaryBlue,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      }

                      final pathOrUrl = event.photoUrls[idx];
                      return GestureDetector(
                        onTap: () {
                          Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => _FullScreenPhotoViewer(
                                photoUrls: event.photoUrls,
                                initialIndex: idx,
                                onDeleteIndex: (delIdx) =>
                                    _removePhotoAt(event, delIdx),
                              ),
                            ),
                          );
                        },
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(12),
                          child: _buildPhotoItemImage(pathOrUrl),
                        ),
                      );
                    },
                  ),
              ],
            ),
          ),
          const SizedBox(height: 18),

          // ==================== 4. 本场演出歌单 (Setlist) ====================
          if (event.setlist.isNotEmpty) ...[
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: AppTheme.cardWhite,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: AppTheme.dividerColor),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(
                        Icons.queue_music_rounded,
                        size: 20,
                        color: AppTheme.primaryBlue,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        strings.tr(
                          zhHans: '本场歌单 Setlist (${event.setlist.length} 首)',
                          zhHant: '本場歌單 Setlist (${event.setlist.length} 首)',
                          en: 'Setlist (${event.setlist.length} songs)',
                          ja: 'セットリスト (${event.setlist.length} 曲)',
                        ),
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: AppTheme.textPrimary,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: event.setlist.asMap().entries.map((entry) {
                      return Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 7,
                        ),
                        decoration: BoxDecoration(
                          color: AppTheme.softBlue.withValues(alpha: 0.65),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          '${entry.key + 1}. ${entry.value}',
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: AppTheme.primaryBlue,
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
          ],

          // ==================== 5. 现场 Repo / 随笔感想 ====================
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: AppTheme.cardWhite,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: AppTheme.dividerColor),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(
                      Icons.edit_note_rounded,
                      size: 21,
                      color: AppTheme.primaryBlue,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      strings.tr(
                        zhHans: '现场 Repo 与感想记录',
                        zhHant: '現場 Repo 與感想記錄',
                        en: 'Live Notes & Review',
                        ja: 'ライブ感想・メモ',
                      ),
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.textPrimary,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  event.notes.trim().isNotEmpty
                      ? event.notes
                      : strings.tr(
                          zhHans: '暂无现场感想记录。',
                          zhHant: '暫無現場感想記錄。',
                          en: 'No notes added yet.',
                          ja: '感想メモはまだありません。',
                        ),
                  style: const TextStyle(
                    fontSize: 14.5,
                    height: 1.65,
                    color: AppTheme.textPrimary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),

      // ==================== 底部固定按钮：生成专属纪念票根 / 分享 ====================
      bottomNavigationBar: SafeArea(
        child: Container(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
          decoration: const BoxDecoration(
            color: AppTheme.cardWhite,
            border: Border(top: BorderSide(color: AppTheme.dividerColor)),
          ),
          child: FilledButton.icon(
            onPressed: () => TicketStubShareModal.show(context, event),
            style: FilledButton.styleFrom(
              backgroundColor: AppTheme.primaryBlue,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 15),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
            icon: const Icon(Icons.confirmation_number_rounded, size: 20),
            label: Text(
              strings.tr(
                zhHans: '生成专属纪念票根 / 保存分享',
                zhHant: '產生專屬紀念票根 / 儲存分享',
                en: 'Generate Ticket Stub / Share',
                ja: '記念半券を作成・共有',
              ),
              style: const TextStyle(
                fontSize: 15.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildPosterImage(String? posterUrl, TicketPlatform platformMeta) {
    if (posterUrl != null && posterUrl.trim().isNotEmpty) {
      if (posterUrl.startsWith('http://') || posterUrl.startsWith('https://')) {
        return Image.network(
          posterUrl,
          fit: BoxFit.cover,
          cacheWidth: 360,
          gaplessPlayback: true,
          errorBuilder: (_, _, _) => _buildDefaultPosterPlaceholder(),
        );
      } else {
        final file = File(posterUrl);
        if (file.existsSync()) {
          return Image.file(
            file,
            fit: BoxFit.cover,
            cacheWidth: 360,
            gaplessPlayback: true,
            errorBuilder: (_, _, _) => _buildDefaultPosterPlaceholder(),
          );
        }
      }
    }
    return _buildDefaultPosterPlaceholder();
  }

  Widget _buildDefaultPosterPlaceholder() {
    final strings = ref.watch(appStringsProvider);
    return Container(
      color: AppTheme.softBlue,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(
            Icons.album_rounded,
            size: 36,
            color: AppTheme.primaryBlue,
          ),
          const SizedBox(height: 6),
          Text(
            strings.tr(
              zhHans: '点击上传海报',
              zhHant: '點擊上傳海報',
              en: 'Add Poster',
              ja: 'ポスター追加',
            ),
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 11,
              color: AppTheme.primaryBlue,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPhotoItemImage(String pathOrUrl) {
    if (pathOrUrl.startsWith('http://') || pathOrUrl.startsWith('https://')) {
      return Image.network(
        pathOrUrl,
        fit: BoxFit.cover,
        cacheWidth: 360,
        gaplessPlayback: true,
        errorBuilder: (_, _, _) => Container(
          color: AppTheme.softBlue,
          child: const Icon(Icons.broken_image_outlined),
        ),
      );
    } else {
      final file = File(pathOrUrl);
      if (file.existsSync()) {
        return Image.file(
          file,
          fit: BoxFit.cover,
          cacheWidth: 360,
          gaplessPlayback: true,
          errorBuilder: (_, _, _) => Container(
            color: AppTheme.softBlue,
            child: const Icon(Icons.image_outlined, color: AppTheme.primaryBlue),
          ),
        );
      }
      return Container(
        color: AppTheme.softBlue,
        child: const Icon(Icons.image_outlined, color: AppTheme.primaryBlue),
      );
    }
  }
}

class _DetailInfoRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;

  const _DetailInfoRow({
    required this.icon,
    required this.label,
    required this.value,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: AppTheme.softBlue,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(icon, size: 18, color: AppTheme.primaryBlue),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: const TextStyle(
                  fontSize: 12,
                  color: AppTheme.textSecondary,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                value,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: AppTheme.textPrimary,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// 现场实拍照片全屏放大预览器（支持双指缩放、左右滑动切换与带二次确认的删除）
class _FullScreenPhotoViewer extends ConsumerStatefulWidget {
  final List<String> photoUrls;
  final int initialIndex;
  final ValueChanged<int> onDeleteIndex;

  const _FullScreenPhotoViewer({
    required this.photoUrls,
    required this.initialIndex,
    required this.onDeleteIndex,
  });

  @override
  ConsumerState<_FullScreenPhotoViewer> createState() =>
      _FullScreenPhotoViewerState();
}

class _FullScreenPhotoViewerState
    extends ConsumerState<_FullScreenPhotoViewer> {
  late PageController _pageController;
  late int _currentIndex;

  @override
  void initState() {
    super.initState();
    _currentIndex = widget.initialIndex;
    _pageController = PageController(initialPage: widget.initialIndex);
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  Future<void> _confirmDeletePhoto(AppStrings strings) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppTheme.cardWhite,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: Text(
          strings.tr(
            zhHans: '移除这张现场照片？',
            zhHant: '移除這張現場照片？',
            en: 'Remove Photo?',
            ja: 'この写真を削除しますか？',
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
    if (confirmed == true && mounted) {
      widget.onDeleteIndex(_currentIndex);
      Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = ref.watch(appStringsProvider);
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        iconTheme: const IconThemeData(color: Colors.white),
        title: Text(
          '${_currentIndex + 1} / ${widget.photoUrls.length}',
          style: const TextStyle(color: Colors.white, fontSize: 16),
        ),
        actions: [
          IconButton(
            tooltip: strings.delete,
            onPressed: () => _confirmDeletePhoto(strings),
            icon: const Icon(Icons.delete_outline_rounded, color: Colors.white),
          ),
        ],
      ),
      body: PageView.builder(
        controller: _pageController,
        itemCount: widget.photoUrls.length,
        onPageChanged: (idx) => setState(() => _currentIndex = idx),
        itemBuilder: (_, idx) {
          final pathOrUrl = widget.photoUrls[idx];
          return InteractiveViewer(
            minScale: 0.8,
            maxScale: 4.0,
            child: Center(
              child:
                  pathOrUrl.startsWith('http://') ||
                      pathOrUrl.startsWith('https://')
                  ? Image.network(
                      pathOrUrl,
                      fit: BoxFit.contain,
                      errorBuilder: (_, _, _) => const Icon(
                        Icons.broken_image_outlined,
                        color: Colors.white54,
                        size: 48,
                      ),
                    )
                  : Image.file(
                      File(pathOrUrl),
                      fit: BoxFit.contain,
                      errorBuilder: (_, _, _) => const Icon(
                        Icons.broken_image_outlined,
                        color: Colors.white54,
                        size: 48,
                      ),
                    ),
            ),
          );
        },
      ),
    );
  }
}


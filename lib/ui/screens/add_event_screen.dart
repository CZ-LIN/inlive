import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import '../../core/constants/app_constants.dart';
import '../../core/l10n/app_localizations.dart';
import '../../core/theme/app_theme.dart';
import '../../models/live_event.dart';
import '../../providers/app_providers.dart';
import '../../services/local_backup_service.dart';
import '../../services/ticket_link_parser.dart';

class AddEventScreen extends ConsumerStatefulWidget {
  final LiveEvent? editingEvent;

  const AddEventScreen({super.key, this.editingEvent});

  @override
  ConsumerState<AddEventScreen> createState() => _AddEventScreenState();
}

class _AddEventScreenState extends ConsumerState<AddEventScreen> {
  final _formKey = GlobalKey<FormState>();
  final _ticketParser = TicketLinkParser();

  bool get _isEditing => widget.editingEvent != null;

  final _sourceUrlController = TextEditingController();
  final _titleController = TextEditingController();
  final _artistController = TextEditingController();
  final _venueController = TextEditingController();
  final _cityController = TextEditingController();
  final _priceAmountController = TextEditingController();
  final _seatInfoController = TextEditingController();
  final _notesController = TextEditingController();
  final _songInputController = TextEditingController();

  DateTime _selectedDateTime = DateTime.now();
  EventTicketStatus _selectedTicketStatus = EventTicketStatus.attended;
  String _selectedCurrency = '¥';
  String _selectedPlatform = '秀动';
  TicketPlatform _detectedTicketPlatform = TicketPlatform.showstart;
  String? _remotePosterUrl;
  final List<String> _photoUrls = [];
  final ImagePicker _imagePicker = ImagePicker();
  ParseConfidence? _lastConfidence;
  double _rating = 5.0;
  final List<String> _setlist = [];
  bool _isParsingLink = false;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    final ev = widget.editingEvent;
    if (ev != null) {
      _titleController.text = ev.title;
      _artistController.text = ev.artist;
      _venueController.text = ev.venue;
      _cityController.text = ev.city;
      _priceAmountController.text =
          ev.priceAmount == ev.priceAmount.truncateToDouble()
          ? ev.priceAmount.toInt().toString()
          : ev.priceAmount.toStringAsFixed(2);
      _seatInfoController.text = ev.seatInfo;
      _notesController.text = ev.notes;
      _sourceUrlController.text = ev.sourceUrl ?? '';
      _selectedDateTime = ev.eventDate;
      _selectedTicketStatus = ev.effectiveStatus;
      final sym = LiveEvent.currencySymbol(ev.currency);
      _selectedCurrency = AppConstants.currencies.contains(sym) ? sym : '¥';
      _selectedPlatform = ev.platform;
      _remotePosterUrl = ev.posterUrl;
      _photoUrls
        ..clear()
        ..addAll(ev.photoUrls);
      _setlist
        ..clear()
        ..addAll(ev.setlist);
      _rating = ev.rating;
    } else {
      // 根据当前语言/海外地区自动设置默认币种与默认票务平台
      final strings = ref.read(appStringsProvider);
      _selectedCurrency = strings.defaultCurrencySymbol;
      _selectedPlatform = strings.defaultTicketPlatform;
      _detectedTicketPlatform = TicketPlatform.detect(
        rawText: _selectedPlatform,
      );
    }
  }

  @override
  void dispose() {
    _sourceUrlController.dispose();
    _titleController.dispose();
    _artistController.dispose();
    _venueController.dispose();
    _cityController.dispose();
    _priceAmountController.dispose();
    _seatInfoController.dispose();
    _notesController.dispose();
    _songInputController.dispose();
    super.dispose();
  }

  /// 点击【粘贴购票链接 / 分享口令智能填入】主交互：
  /// 自动读取系统剪贴板；若剪贴板为空则弹出手动粘贴/示例口令输入框
  Future<void> _onTapSmartImportCard() async {
    if (_isParsingLink) return;

    String? inputText;
    try {
      final clipData = await Clipboard.getData(Clipboard.kTextPlain);
      inputText = clipData?.text?.trim();
    } catch (_) {
      inputText = null;
    }

    // 若剪贴板为空，但页面链接框已有内容则直接解析；否则弹出粘贴输入弹窗
    if (inputText == null || inputText.isEmpty) {
      if (_sourceUrlController.text.trim().isNotEmpty) {
        inputText = _sourceUrlController.text.trim();
      } else {
        if (!mounted) return;
        inputText = await _showManualPasteDialog();
      }
    }

    if (inputText == null || inputText.trim().isEmpty) return;
    await _runTicketLinkParser(inputText.trim());
  }

  /// 当剪贴板为空或用户点击“手动输入/示例”时弹出的粘贴对话框
  Future<String?> _showManualPasteDialog() async {
    final strings = ref.read(appStringsProvider);
    final dialogController = TextEditingController(
      text: _sourceUrlController.text,
    );
    final pasted = await showDialog<String>(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          backgroundColor: AppTheme.cardWhite,
          surfaceTintColor: Colors.transparent,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
          title: Row(
            children: [
              const Icon(
                Icons.content_paste_go_rounded,
                color: AppTheme.primaryBlue,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  strings.tr(
                    zhHans: '粘贴购票链接或分享口令',
                    zhHant: '貼上購票連結或分享文案',
                    en: 'Paste Ticket Link or Share Text',
                    ja: 'チケットURL・共有テキストを貼付',
                  ),
                  style: const TextStyle(
                    fontSize: 16.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                controller: dialogController,
                maxLines: 4,
                autofocus: true,
                decoration: InputDecoration(
                  hintText: strings.tr(
                    zhHans:
                        '粘贴来自 Ticketmaster、e+、KKTIX、大麦、猫眼、秀动等平台的分享口令或链接...',
                    zhHant:
                        '貼上來自 Ticketmaster、e+、KKTIX、大麥、秀動等平台的分享文案或連結...',
                    en: 'Paste link or confirmation text from Ticketmaster, AXS, e+, KKTIX, Damai, ShowStart...',
                    ja: 'e+・ぴあ・Ticketmaster・KKTIXなどのURLや案内文を貼り付け...',
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Text(
                strings.tr(
                  zhHans: '没有复制链接？点击下方示例快速体验解析：',
                  zhHant: '沒有複製連結？點擊下方範例快速體驗解析：',
                  en: 'Tap a sample below to try auto-parsing:',
                  ja: 'サンプルをタップして自動解析をお試し：',
                ),
                style: const TextStyle(
                  fontSize: 12,
                  color: AppTheme.textSecondary,
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  ActionChip(
                    label: const Text(
                      'Ticketmaster (EN)',
                      style: TextStyle(fontSize: 11.5),
                    ),
                    onPressed: () {
                      dialogController.text =
                          'Order #: TM-9283741\n'
                          'Coldplay: Music Of The Spheres World Tour\n'
                          'Sat, Oct 18, 2026 • 7:30 PM\n'
                          'Venue: Madison Square Garden, New York, NY\n'
                          'Sec 104, Row 12, Seat 8\n'
                          'Total: \$149.50\n'
                          'https://www.ticketmaster.com/coldplay-music-of-the-spheres-new-york-10-18-2026/event/demo';
                    },
                  ),
                  ActionChip(
                    label: const Text(
                      'DICE (UK)',
                      style: TextStyle(fontSize: 11.5),
                    ),
                    onPressed: () {
                      dialogController.text =
                          'Four Tet at Alexandra Palace, London\n'
                          '15 Nov 2026, 8pm\n'
                          'Floor Standing GA\n'
                          'Price: £42.50\n'
                          'https://dice.fm/event/demo1-four-tet-15th-nov-alexandra-palace-london-tickets';
                    },
                  ),
                  ActionChip(
                    label: Text(
                      strings.tr(
                        zhHans: '日本 e+ 示例',
                        zhHant: '日本 e+ 範例',
                        en: 'eplus (JP)',
                        ja: 'イープラス (JP)',
                      ),
                      style: const TextStyle(fontSize: 11.5),
                    ),
                    onPressed: () {
                      dialogController.text =
                          '『YOASOBI HALL TOUR 2026』\n'
                          '2026/12/05(土) 開場 17:00 / 開演 18:00\n'
                          '出演：YOASOBI\n'
                          '会場：東京 日本武道館\n'
                          '料金：8,800円\n'
                          'https://eplus.jp/sf/detail/yoasobi2026';
                    },
                  ),
                  ActionChip(
                    label: Text(
                      strings.tr(
                        zhHans: 'KKTIX 台北',
                        zhHant: 'KKTIX 台北',
                        en: 'KKTIX (Taipei)',
                        ja: 'KKTIX (台北)',
                      ),
                      style: const TextStyle(fontSize: 11.5),
                    ),
                    onPressed: () {
                      dialogController.text =
                          '【草东没有派对《瓦合》2026 台北小巨蛋专场】\n'
                          '时间：2026.11.28 19:30\n'
                          '艺人：草东没有派对\n'
                          '场馆：台北小巨蛋\n'
                          '票价：NT\$ 3200\n'
                          'https://kktix.cc/events/no-party-2026';
                    },
                  ),
                  ActionChip(
                    label: Text(
                      strings.tr(
                        zhHans: '大麦单行口令',
                        zhHant: '大麥單行文案',
                        en: 'Damai (CN)',
                        ja: '大麦 (CN)',
                      ),
                      style: const TextStyle(fontSize: 11.5),
                    ),
                    onPressed: () {
                      dialogController.text =
                          '【大麦】快来！我在大麦发现了【上海】周杰伦 2026 嘉年华世界巡回演唱会，时间：2026.10.18 周日 19:00，场馆：上海市 | 上海体育场，看台5区12排8座，票价：¥1280';
                    },
                  ),
                ],
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(strings.cancel),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, dialogController.text.trim()),
              child: Text(
                strings.tr(
                  zhHans: '立即解析',
                  zhHant: '立即解析',
                  en: 'Parse Now',
                  ja: '解析する',
                ),
              ),
            ),
          ],
        );
      },
    );
    Future<void>.delayed(
      const Duration(milliseconds: 300),
      dialogController.dispose,
    );
    return pasted;
  }

  /// 调用四层流水线解析器并回填表单
  Future<void> _runTicketLinkParser(String rawInput) async {
    setState(() => _isParsingLink = true);

    try {
      final result = await _ticketParser.parse(rawInput);
      if (!mounted) return;

      setState(() {
        _detectedTicketPlatform = result.platform;
        _lastConfidence = result.confidence;

        // 1. 平台标签同步
        if (result.platform != TicketPlatform.other) {
          _selectedPlatform = result.platform.displayName;
        }

        // 2. 原始购票链接回填（仅回填有效 URL，避免整段长口令塞入链接框）
        if (result.sourceUrl != null && result.sourceUrl!.isNotEmpty) {
          _sourceUrlController.text = result.sourceUrl!;
        } else if (rawInput.trim().startsWith('http')) {
          _sourceUrlController.text = rawInput.trim();
        }

        // 3. 演出名称、艺人、场馆、城市、座位信息回填
        if (result.title != null && result.title!.isNotEmpty) {
          _titleController.text = result.title!;
        }
        if (result.artist != null && result.artist!.isNotEmpty) {
          _artistController.text = result.artist!;
        }
        if (result.venue != null && result.venue!.isNotEmpty) {
          _venueController.text = result.venue!;
        }
        if (result.city != null && result.city!.isNotEmpty) {
          _cityController.text = result.city!;
        }
        if (result.seatInfo != null && result.seatInfo!.isNotEmpty) {
          _seatInfoController.text = result.seatInfo!;
        }

        // 4. 演出日期时间回填 & 自动判断待参加/已观演状态
        if (result.eventDate != null) {
          _selectedDateTime = result.eventDate!;
          _selectedTicketStatus = result.eventDate!.isAfter(DateTime.now())
              ? EventTicketStatus.upcoming
              : EventTicketStatus.attended;
        }

        // 5. 币种与票价回填（同时兼容 ISO 代码如 JPY/USD/GBP 与展示符号如 JP¥/$/£）
        if (result.currency != null && result.currency!.isNotEmpty) {
          final normalizedSym = LiveEvent.currencySymbol(result.currency!);
          if (AppConstants.currencies.contains(normalizedSym)) {
            _selectedCurrency = normalizedSym;
          }
        }
        if (result.priceAmount != null && result.priceAmount!.isNotEmpty) {
          _priceAmountController.text = result.priceAmount!;
        }

        // 6. 远程海报预览图回填
        if (result.posterUrl != null && result.posterUrl!.isNotEmpty) {
          _remotePosterUrl = result.posterUrl;
        }
      });

      final strings = ref.read(appStringsProvider);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Row(
            children: [
              Icon(
                result.confidence == ParseConfidence.full
                    ? Icons.check_circle_rounded
                    : Icons.info_outline_rounded,
                color: Colors.white,
                size: 18,
              ),
              const SizedBox(width: 8),
              Expanded(child: Text(result.localizedStatusMessage(strings))),
            ],
          ),
          backgroundColor: result.platform.brandColor,
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (e) {
      if (mounted) {
        final strings = ref.read(appStringsProvider);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              strings.tr(
                zhHans: '解析失败，请手动补全信息',
                zhHant: '解析失敗，請手動補全資訊',
                en: 'Parsing failed. Please fill in the details manually.',
                ja: '解析できませんでした。手動で入力してください。',
              ),
            ),
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isParsingLink = false);
      }
    }
  }

  Future<void> _pickEventDateTime() async {
    final pickedDate = await showDatePicker(
      context: context,
      initialDate: _selectedDateTime,
      firstDate: DateTime(2000),
      lastDate: DateTime(2035),
    );
    if (pickedDate == null || !mounted) return;

    final pickedTime = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_selectedDateTime),
    );
    if (pickedTime == null || !mounted) return;

    setState(() {
      _selectedDateTime = DateTime(
        pickedDate.year,
        pickedDate.month,
        pickedDate.day,
        pickedTime.hour,
        pickedTime.minute,
      );
    });
  }

  /// 解析单行或多行歌单文本（自动剥离题号如 "01. "、"1、"、"Track 2:"，支持换行、分号分割）
  static List<String> _parseSongsFromText(String raw) {
    final lines = raw.split(RegExp(r'[\r\n;；]+'));
    final parsed = <String>[];
    final prefixRegex = RegExp(
      r'^\s*(?:(?:track|song|encore|en)\s*\d*[:：.\s-]*|\d{1,2}\s*[.、:：)\]-]\s*|[①②③④⑤⑥⑦⑧⑨⑩⑪⑫⑬⑭⑮⑯⑰⑱⑲⑳]\s*)',
      caseSensitive: false,
    );
    for (var line in lines) {
      var cleaned = line.trim().replaceFirst(prefixRegex, '').trim();
      if (cleaned.isNotEmpty) {
        parsed.add(cleaned);
      }
    }
    return parsed;
  }

  void _addSongToSetlist() {
    final songs = _parseSongsFromText(_songInputController.text);
    if (songs.isEmpty) return;
    setState(() {
      _setlist.addAll(songs);
      _songInputController.clear();
    });
  }

  /// 弹出批量粘贴多行歌单对话框
  Future<void> _showBatchPasteSetlistDialog() async {
    final strings = ref.read(appStringsProvider);
    final batchCtrl = TextEditingController();
    final added = await showDialog<List<String>>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppTheme.cardWhite,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: Row(
          children: [
            const Icon(Icons.playlist_add_rounded, color: AppTheme.primaryBlue),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                strings.tr(
                  zhHans: '批量粘贴演出歌单 (Setlist)',
                  zhHant: '批次貼上演出歌單 (Setlist)',
                  en: 'Batch Paste Setlist',
                  ja: 'セットリストを一括貼付',
                ),
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              strings.tr(
                zhHans: '每行一首歌（或用分号隔开），系统会自动去除开头的数字序号：',
                zhHant: '每行一首歌（或用分號隔開），系統會自動去除開頭的數字序號：',
                en: 'One song per line (or semicolon-separated). Track numbers are stripped automatically:',
                ja: '1行に1曲ずつ入力してください（先頭の番号は自動で除去されます）：',
              ),
              style: const TextStyle(
                fontSize: 12,
                color: AppTheme.textSecondary,
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: batchCtrl,
              maxLines: 6,
              autofocus: true,
              decoration: const InputDecoration(
                hintText: '1. Song One\n2. Song Two\n3. Encore Track',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(strings.cancel),
          ),
          FilledButton(
            onPressed: () {
              Navigator.pop(ctx, _parseSongsFromText(batchCtrl.text));
            },
            child: Text(
              strings.tr(
                zhHans: '一键导入歌单',
                zhHant: '一鍵匯入歌單',
                en: 'Import Songs',
                ja: '一括追加',
              ),
            ),
          ),
        ],
      ),
    );
    Future<void>.delayed(
      const Duration(milliseconds: 300),
      batchCtrl.dispose,
    );
    if (added != null && added.isNotEmpty && mounted) {
      setState(() => _setlist.addAll(added));
    }
  }

  /// 选择本地演出海报封面（自动拷贝至应用持久化目录，防系统清理缓存丢失）
  Future<void> _pickPosterFromAlbum() async {
    try {
      final picked = await _imagePicker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 90,
      );
      if (picked != null) {
        final persisted =
            await LocalBackupService.persistPickedMediaFile(picked.path);
        if (mounted) {
          setState(() => _remotePosterUrl = persisted);
        }
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('选择海报失败：$e')),
      );
    }
  }

  /// 选择或拍摄当场记录照片（支持多选，自动持久化至应用文档目录）
  Future<void> _pickLivePhotos(ImageSource source) async {
    try {
      if (source == ImageSource.gallery) {
        final list = await _imagePicker.pickMultiImage(imageQuality: 88);
        if (list.isNotEmpty) {
          final persistedPaths = <String>[];
          for (final item in list) {
            persistedPaths.add(
              await LocalBackupService.persistPickedMediaFile(item.path),
            );
          }
          if (mounted) {
            setState(() {
              _photoUrls.addAll(persistedPaths);
            });
          }
        }
      } else {
        final shot = await _imagePicker.pickImage(
          source: ImageSource.camera,
          imageQuality: 88,
        );
        if (shot != null) {
          final persisted =
              await LocalBackupService.persistPickedMediaFile(shot.path);
          if (mounted) {
            setState(() {
              _photoUrls.add(persisted);
            });
          }
        }
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('添加照片失败：$e')),
      );
    }
  }

  Future<void> _submitForm() async {
    // 防止连点重复保存（重复保存会产生两条记录，并连续 pop 两次导致首页也被关闭而黑屏）
    if (_isSaving || _isParsingLink) return;
    FocusScope.of(context).unfocus();
    if (!_formKey.currentState!.validate()) return;
    setState(() => _isSaving = true);

    try {
      await _doSubmit();
      if (!mounted) return;
      final navigator = Navigator.of(context);
      if (navigator.canPop()) navigator.pop(true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _isSaving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('保存失败：$e')),
      );
    }
  }

  Future<void> _doSubmit() async {
    final rawPrice = _priceAmountController.text.trim().isEmpty
        ? '0'
        : _priceAmountController.text.trim();
    final parsedPrice =
        double.tryParse(rawPrice.replaceAll(',', '')) ?? 0.0;
    final numericPrice = parsedPrice < 0 ? 0.0 : parsedPrice;

    final existing = widget.editingEvent;
    final newEvent = LiveEvent(
      id: existing?.id ?? 'evt_${DateTime.now().millisecondsSinceEpoch}',
      userId: existing?.userId ?? 'local_device',
      title: _titleController.text.trim(),
      artist: _artistController.text.trim(),
      venue: _venueController.text.trim(),
      city: _cityController.text.trim(),
      eventDate: _selectedDateTime,
      priceAmount: numericPrice,
      currency: LiveEvent.normalizeIsoCurrency(_selectedCurrency),
      seatInfo: _seatInfoController.text.trim().isEmpty
          ? (_selectedTicketStatus == EventTicketStatus.pendingTicket
                ? ref.read(appStringsProvider).statusPendingTicket
                : 'Standing GA')
          : _seatInfoController.text.trim(),
      platform: _selectedPlatform,
      ticketStatus: _selectedTicketStatus.code,
      sourceUrl: _sourceUrlController.text.trim().isEmpty
          ? null
          : _sourceUrlController.text.trim(),
      posterUrl: _remotePosterUrl,
      photoUrls: List<String>.from(_photoUrls),
      rating: _rating,
      notes: _notesController.text.trim(),
      setlist: List<String>.from(_setlist),
    );

    if (_isEditing) {
      await ref.read(liveEventsProvider.notifier).updateEvent(newEvent);
    } else {
      await ref.read(liveEventsProvider.notifier).addEvent(newEvent);
    }
  }

  String _ticketStatusLabel(EventTicketStatus st, AppStrings strings) {
    switch (st) {
      case EventTicketStatus.attended:
        return strings.statusAttended;
      case EventTicketStatus.upcoming:
        return strings.statusUpcoming;
      case EventTicketStatus.pendingTicket:
        return strings.statusPendingTicket;
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = ref.watch(appStringsProvider);
    final historySuggestions = ref.watch(frequentHistorySuggestionsProvider);
    final orderedPlatforms = strings.orderedPlatforms(
      AppConstants.ticketPlatforms,
    );
    final dateStr =
        '${_selectedDateTime.year}-${_selectedDateTime.month.toString().padLeft(2, '0')}-${_selectedDateTime.day.toString().padLeft(2, '0')} '
        '${_selectedDateTime.hour.toString().padLeft(2, '0')}:${_selectedDateTime.minute.toString().padLeft(2, '0')}';

    return Scaffold(
      appBar: AppBar(
        title: Text(
          _isEditing
              ? strings.tr(
                  zhHans: '修改演出记录',
                  zhHant: '修改演出記錄',
                  en: 'Edit Live Event',
                  ja: 'ライブ記録を編集',
                )
              : strings.tr(
                  zhHans: '新增演出记录',
                  zhHant: '新增演出記錄',
                  en: 'Add Live Event',
                  ja: 'ライブを記録',
                ),
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: FilledButton.icon(
              onPressed: (_isSaving || _isParsingLink) ? null : _submitForm,
              style: FilledButton.styleFrom(
                backgroundColor: AppTheme.primaryBlue,
                foregroundColor: Colors.white,
              ),
              icon: _isSaving
                  ? const SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.check_rounded, size: 18),
              label: Text(
                _isSaving
                    ? strings.tr(
                        zhHans: '保存中…',
                        zhHant: '儲存中…',
                        en: 'Saving…',
                        ja: '保存中…',
                      )
                    : (_isEditing
                          ? strings.tr(
                              zhHans: '保存修改',
                              zhHant: '儲存修改',
                              en: 'Update',
                              ja: '更新',
                            )
                          : strings.save),
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
            ),
          ),
        ],
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 40),
          children: [
            // ==================== 1. 顶部智能粘贴导入交互卡片 ====================
            _buildSmartImportHeaderCard(strings),
            const SizedBox(height: 16),

            // 若解析出了远程演出海报，展示海报预览条
            if (_remotePosterUrl != null && _remotePosterUrl!.isNotEmpty) ...[
              _buildRemotePosterPreviewCard(strings),
              const SizedBox(height: 16),
            ],

            // ==================== 2. 演出基本信息卡片 ====================
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AppTheme.cardWhite,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppTheme.dividerColor),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      _SectionHeader(
                        title: strings.tr(
                          zhHans: '演出基本信息',
                          zhHant: '演出基本資訊',
                          en: 'Show Details',
                          ja: '公演基本情報',
                        ),
                      ),
                      const Spacer(),
                      if (_lastConfidence != null)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: _detectedTicketPlatform.brandColor
                                .withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                _detectedTicketPlatform.icon,
                                size: 13,
                                color: _detectedTicketPlatform.brandColor,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                strings.tr(
                                  zhHans:
                                      '已匹配 ${strings.platformLabel(_detectedTicketPlatform.displayName)}',
                                  zhHant:
                                      '已配對 ${strings.platformLabel(_detectedTicketPlatform.displayName)}',
                                  en: 'Matched ${strings.platformLabel(_detectedTicketPlatform.displayName)}',
                                  ja: '${strings.platformLabel(_detectedTicketPlatform.displayName)} 検出済',
                                ),
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: _detectedTicketPlatform.brandColor,
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _titleController,
                    decoration: InputDecoration(
                      labelText: strings.tr(
                        zhHans: '演出名称 *',
                        zhHant: '演出名稱 *',
                        en: 'Show / Tour Title *',
                        ja: '公演タイトル *',
                      ),
                      hintText: strings.tr(
                        zhHans: '例如：万能青年旅店 2026 巡演上海站',
                        zhHant: '例如：草東沒有派對 2026 台北小巨蛋',
                        en: 'e.g. Coldplay World Tour — London',
                        ja: '例：YOASOBI DOME TOUR 2026 東京',
                      ),
                      prefixIcon: const Icon(Icons.confirmation_number_outlined),
                    ),
                    validator: (v) => (v == null || v.trim().isEmpty)
                        ? strings.tr(
                            zhHans: '请输入演出名称',
                            zhHant: '請輸入演出名稱',
                            en: 'Please enter the show title',
                            ja: '公演タイトルを入力してください',
                          )
                        : null,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _artistController,
                    decoration: InputDecoration(
                      labelText: strings.tr(
                        zhHans: '演出艺人 / 乐队 *',
                        zhHant: '演出藝人 / 樂團 *',
                        en: 'Artist / Band *',
                        ja: 'アーティスト・バンド *',
                      ),
                      hintText: strings.tr(
                        zhHans: '例如：万能青年旅店',
                        zhHant: '例如：草東沒有派對',
                        en: 'e.g. Fujii Kaze / Coldplay',
                        ja: '例：YOASOBI / King Gnu',
                      ),
                      prefixIcon: const Icon(Icons.mic_none_rounded),
                      suffixIcon: historySuggestions.artists.isEmpty
                          ? null
                          : IconButton(
                              tooltip: strings.tr(
                                zhHans: '从常看艺人中选择',
                                zhHant: '從常看藝人中選擇',
                                en: 'Pick from frequent artists',
                                ja: 'よく行くアーティストから選択',
                              ),
                              onPressed: () => _showFrequentArtistPicker(
                                historySuggestions.artists,
                                strings,
                              ),
                              icon: const Icon(Icons.history_rounded, size: 19),
                            ),
                    ),
                    validator: (v) => (v == null || v.trim().isEmpty)
                        ? strings.tr(
                            zhHans: '请输入艺人或乐队名称',
                            zhHant: '請輸入藝人或樂團名稱',
                            en: 'Please enter the artist name',
                            ja: 'アーティスト名を入力してください',
                          )
                        : null,
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        flex: 2,
                        child: TextFormField(
                          controller: _cityController,
                          decoration: InputDecoration(
                            labelText: strings.tr(
                              zhHans: '城市 *',
                              zhHant: '城市 *',
                              en: 'City *',
                              ja: '都市 *',
                            ),
                            hintText: strings.tr(
                              zhHans: '上海 / 东京',
                              zhHant: '台北 / 東京',
                              en: 'London / Tokyo',
                              ja: '東京 / 大阪',
                            ),
                            prefixIcon: const Icon(Icons.location_on_outlined),
                            prefixIconConstraints: const BoxConstraints(
                              minWidth: 38,
                              minHeight: 38,
                            ),
                            suffixIcon: historySuggestions.cities.isEmpty
                                ? null
                                : IconButton(
                                    tooltip: strings.tr(
                                      zhHans: '从常去城市中选择',
                                      zhHant: '從常去城市中選擇',
                                      en: 'Pick from frequent cities',
                                      ja: 'よく行く都市から選択',
                                    ),
                                    padding: EdgeInsets.zero,
                                    constraints: const BoxConstraints(
                                      minWidth: 30,
                                      minHeight: 30,
                                    ),
                                    onPressed: () => _showFrequentCityPicker(
                                      historySuggestions.cities,
                                      strings,
                                    ),
                                    icon: const Icon(
                                      Icons.history_rounded,
                                      size: 18,
                                    ),
                                  ),
                            suffixIconConstraints: const BoxConstraints(
                              minWidth: 32,
                              minHeight: 32,
                            ),
                          ),
                          validator: (v) => (v == null || v.trim().isEmpty)
                              ? strings.tr(
                                  zhHans: '必填',
                                  zhHant: '必填',
                                  en: 'Required',
                                  ja: '必須',
                                )
                              : null,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        flex: 3,
                        child: TextFormField(
                          controller: _venueController,
                          decoration: InputDecoration(
                            labelText: strings.tr(
                              zhHans: '演出场馆 *',
                              zhHant: '演出場館 *',
                              en: 'Venue *',
                              ja: '会場 *',
                            ),
                            hintText: strings.tr(
                              zhHans: 'MAO Livehouse / 日本武道館',
                              zhHant: '台北小巨蛋 / 日本武道館',
                              en: 'The O2 / Tokyo Dome',
                              ja: '日本武道館 / 東京ドーム',
                            ),
                            prefixIcon: const Icon(Icons.stadium_outlined),
                            prefixIconConstraints: const BoxConstraints(
                              minWidth: 38,
                              minHeight: 38,
                            ),
                            suffixIcon: historySuggestions.venues.isEmpty
                                ? null
                                : IconButton(
                                    tooltip: strings.tr(
                                      zhHans: '从常去场馆中选择',
                                      zhHant: '從常去場館中選擇',
                                      en: 'Pick from frequent venues',
                                      ja: 'よく行く会場から選択',
                                    ),
                                    padding: EdgeInsets.zero,
                                    constraints: const BoxConstraints(
                                      minWidth: 30,
                                      minHeight: 30,
                                    ),
                                    onPressed: () => _showFrequentVenuePicker(
                                      historySuggestions.venuesForCity(
                                        _cityController.text,
                                      ),
                                      strings,
                                    ),
                                    icon: const Icon(
                                      Icons.history_rounded,
                                      size: 18,
                                    ),
                                  ),
                            suffixIconConstraints: const BoxConstraints(
                              minWidth: 32,
                              minHeight: 32,
                            ),
                          ),
                          validator: (v) => (v == null || v.trim().isEmpty)
                              ? strings.tr(
                                  zhHans: '请输入场馆',
                                  zhHant: '請輸入場館',
                                  en: 'Enter venue',
                                  ja: '会場を入力',
                                )
                              : null,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  InkWell(
                    onTap: _pickEventDateTime,
                    borderRadius: BorderRadius.circular(12),
                    child: InputDecorator(
                      decoration: InputDecoration(
                        labelText: strings.tr(
                          zhHans: '演出日期与开演时间',
                          zhHant: '演出日期與開演時間',
                          en: 'Date & Showtime',
                          ja: '公演日時',
                        ),
                        prefixIcon: const Icon(Icons.calendar_today_rounded),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            dateStr,
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                              color: AppTheme.textPrimary,
                            ),
                          ),
                          const Icon(
                            Icons.chevron_right_rounded,
                            color: AppTheme.textSecondary,
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    strings.tr(
                      zhHans: '演出状态',
                      zhHant: '演出狀態',
                      en: 'Status',
                      ja: 'ステータス',
                    ),
                    style: const TextStyle(
                      fontSize: 12.5,
                      color: AppTheme.textSecondary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: EventTicketStatus.values.map((st) {
                      final isSelected = _selectedTicketStatus == st;
                      return Expanded(
                        child: Padding(
                          padding: EdgeInsets.only(
                            right: st != EventTicketStatus.pendingTicket ? 8 : 0,
                          ),
                          child: ChoiceChip(
                            label: SizedBox(
                              width: double.infinity,
                              child: Text(
                                _ticketStatusLabel(st, strings),
                                textAlign: TextAlign.center,
                              ),
                            ),
                            selected: isSelected,
                            selectedColor: AppTheme.softBlue,
                            backgroundColor: const Color(0xFFF8FAFC),
                            side: BorderSide(
                              color: isSelected
                                  ? AppTheme.primaryBlue
                                  : AppTheme.dividerColor,
                            ),
                            labelStyle: TextStyle(
                              fontSize: 12,
                              color: isSelected
                                  ? AppTheme.primaryBlue
                                  : AppTheme.textSecondary,
                              fontWeight: isSelected
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                            ),
                            onSelected: (_) {
                              setState(() => _selectedTicketStatus = st);
                            },
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // ==================== 3. 票面与座位信息卡片 ====================
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AppTheme.cardWhite,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppTheme.dividerColor),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _SectionHeader(
                    title: strings.tr(
                      zhHans: '票价、座位与来源平台',
                      zhHant: '票價、座位與來源平台',
                      en: 'Ticket, Seat & Platform',
                      ja: 'チケット料金・座席・購入先',
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      SizedBox(
                        width: 110,
                        child: DropdownButtonFormField<String>(
                          key: ValueKey('currency_$_selectedCurrency'),
                          initialValue: _selectedCurrency,
                          decoration: InputDecoration(
                            labelText: strings.tr(
                              zhHans: '币种',
                              zhHant: '幣種',
                              en: 'Currency',
                              ja: '通貨',
                            ),
                          ),
                          items: AppConstants.currencies
                              .map(
                                (c) => DropdownMenuItem(
                                  value: c,
                                  child: Text(
                                    c,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                              )
                              .toList(),
                          onChanged: (val) {
                            if (val != null) {
                              setState(() => _selectedCurrency = val);
                            }
                          },
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: TextFormField(
                          controller: _priceAmountController,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          decoration: InputDecoration(
                            labelText: strings.tr(
                              zhHans: '票面价格',
                              zhHant: '票面價格',
                              en: 'Ticket Price',
                              ja: 'チケット価格',
                            ),
                            hintText: '120 / 8800',
                            prefixIcon: const Icon(Icons.payments_outlined),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _seatInfoController,
                    decoration: InputDecoration(
                      labelText: strings.tr(
                        zhHans: '座位号 / 区域 / 入场番号',
                        zhHant: '座位號 / 區域 / 入場番號',
                        en: 'Seat / Section / Entry #',
                        ja: '座席・ブロック・整理番号',
                      ),
                      hintText: strings.tr(
                        zhHans: '如：スタンディング A区 120番 / 内场前排',
                        zhHant: '如：特A區 3排12號 / 搖滾區',
                        en: 'e.g. Floor GA / Sec 104 Row B',
                        ja: '例：アリーナ A3ブロック 120番',
                      ),
                      prefixIcon: const Icon(Icons.event_seat_outlined),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _sourceUrlController,
                    onFieldSubmitted: (val) {
                      final trimmed = val.trim();
                      if (trimmed.isNotEmpty) {
                        _runTicketLinkParser(trimmed);
                      }
                    },
                    decoration: InputDecoration(
                      labelText: strings.tr(
                        zhHans: '原始购票链接 / 粘贴口令解析',
                        zhHant: '原始購票連結 / 貼上文案解析',
                        en: 'Ticket URL / Paste Text to Parse',
                        ja: '購入URL・案内文から自動解析',
                      ),
                      hintText: strings.tr(
                        zhHans: '粘贴链接或分享文案后点击右侧「解析」...',
                        zhHant: '貼上連結或分享文案後點擊右側「解析」...',
                        en: 'Paste URL or text, then tap Parse...',
                        ja: 'URLや案内文を貼って右の「解析」をタップ...',
                      ),
                      prefixIcon: const Icon(Icons.link_rounded),
                      suffixIcon: TextButton(
                        onPressed: _isParsingLink
                            ? null
                            : () {
                                final text = _sourceUrlController.text.trim();
                                if (text.isNotEmpty) {
                                  _runTicketLinkParser(text);
                                } else {
                                  _onTapSmartImportCard();
                                }
                              },
                        child: Text(
                          strings.tr(
                            zhHans: '解析',
                            zhHant: '解析',
                            en: 'Parse',
                            ja: '解析',
                          ),
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    strings.tr(
                      zhHans: '购票平台来源',
                      zhHant: '購票平台來源',
                      en: 'Ticketing Platform',
                      ja: 'プレイガイド',
                    ),
                    style: const TextStyle(
                      fontSize: 13,
                      color: AppTheme.textSecondary,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: orderedPlatforms.map((platformName) {
                      final isSelected = _selectedPlatform == platformName;
                      return ChoiceChip(
                        label: Text(strings.platformLabel(platformName)),
                        selected: isSelected,
                        selectedColor: AppTheme.softBlue,
                        backgroundColor: const Color(0xFFF8FAFC),
                        side: BorderSide(
                          color: isSelected
                              ? AppTheme.primaryBlue
                              : AppTheme.dividerColor,
                        ),
                        labelStyle: TextStyle(
                          fontSize: 12.5,
                          color: isSelected
                              ? AppTheme.primaryBlue
                              : AppTheme.textSecondary,
                          fontWeight: isSelected
                              ? FontWeight.w700
                              : FontWeight.normal,
                        ),
                        onSelected: (_) {
                          setState(() => _selectedPlatform = platformName);
                        },
                      );
                    }).toList(),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // ==================== 4. 评分、歌单与感想卡片 ====================
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AppTheme.cardWhite,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppTheme.dividerColor),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _SectionHeader(
                    title: strings.tr(
                      zhHans: '评分与现场记录',
                      zhHant: '評分與現場記錄',
                      en: 'Rating, Setlist & Notes',
                      ja: '評価・セトリ・感想',
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Text(
                        strings.tr(
                          zhHans: '现场评分',
                          zhHant: '現場評分',
                          en: 'Rating',
                          ja: 'ライブ評価',
                        ),
                        style: const TextStyle(
                          fontWeight: FontWeight.w600,
                          color: AppTheme.textPrimary,
                        ),
                      ),
                      const Spacer(),
                      ...List.generate(5, (index) {
                        final starValue = index + 1.0;
                        return GestureDetector(
                          onTap: () => setState(() => _rating = starValue),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 2),
                            child: Icon(
                              _rating >= starValue
                                  ? Icons.star_rounded
                                  : Icons.star_outline_rounded,
                              color: AppTheme.starAmber,
                              size: 28,
                            ),
                          ),
                        );
                      }),
                      const SizedBox(width: 8),
                      Text(
                        _rating.toStringAsFixed(1),
                        style: const TextStyle(
                          color: AppTheme.starAmber,
                          fontWeight: FontWeight.w800,
                          fontSize: 16,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _songInputController,
                          onSubmitted: (_) => _addSongToSetlist(),
                          decoration: InputDecoration(
                            labelText: strings.tr(
                              zhHans: '添加演出曲目 (Setlist)',
                              zhHant: '新增演出曲目 (Setlist)',
                              en: 'Add Song to Setlist',
                              ja: 'セットリストに曲を追加',
                            ),
                            hintText: strings.tr(
                              zhHans: '输入歌名（支持分号分隔）点右侧添加',
                              zhHant: '輸入歌名（支援分號分隔）點右側新增',
                              en: 'Song name (semicolon separated)',
                              ja: '曲名を入力して右のボタンで追加',
                            ),
                            prefixIcon: const Icon(Icons.queue_music_rounded),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      IconButton.filled(
                        tooltip: strings.tr(
                          zhHans: '添加曲目',
                          zhHant: '新增曲目',
                          en: 'Add song',
                          ja: '曲を追加',
                        ),
                        onPressed: _addSongToSetlist,
                        style: IconButton.styleFrom(
                          backgroundColor: AppTheme.primaryBlue,
                          padding: const EdgeInsets.all(14),
                        ),
                        icon: const Icon(
                          Icons.add_rounded,
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(width: 6),
                      IconButton.filledTonal(
                        tooltip: strings.tr(
                          zhHans: '批量粘贴多行歌单',
                          zhHant: '批次貼上多行歌單',
                          en: 'Batch paste setlist',
                          ja: 'セトリを一括貼付',
                        ),
                        onPressed: _showBatchPasteSetlistDialog,
                        style: IconButton.styleFrom(
                          backgroundColor: AppTheme.softBlue,
                          foregroundColor: AppTheme.primaryBlue,
                          padding: const EdgeInsets.all(14),
                        ),
                        icon: const Icon(Icons.playlist_add_rounded),
                      ),
                    ],
                  ),
                  if (_setlist.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            strings.tr(
                              zhHans: '已录入 ${_setlist.length} 首曲目（按住右侧图标可上下拖拽排序）',
                              zhHant: '已輸入 ${_setlist.length} 首曲目（按住右側圖示可上下拖曳排序）',
                              en: '${_setlist.length} songs (drag handle to reorder)',
                              ja: '${_setlist.length} 曲登録済（右アイコンをドラッグして並替）',
                            ),
                            style: const TextStyle(
                              fontSize: 11.5,
                              color: AppTheme.textSecondary,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        TextButton(
                          onPressed: () => setState(() => _setlist.clear()),
                          style: TextButton.styleFrom(
                            visualDensity: VisualDensity.compact,
                            padding: const EdgeInsets.symmetric(horizontal: 6),
                          ),
                          child: Text(
                            strings.tr(
                              zhHans: '清空歌单',
                              zhHant: '清空歌單',
                              en: 'Clear',
                              ja: 'クリア',
                            ),
                            style: const TextStyle(fontSize: 11.5),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    ReorderableListView.builder(
                      shrinkWrap: true,
                      buildDefaultDragHandles: false,
                      physics: const NeverScrollableScrollPhysics(),
                      itemCount: _setlist.length,
                      onReorderItem: (oldIndex, newIndex) {
                        setState(() {
                          final item = _setlist.removeAt(oldIndex);
                          _setlist.insert(newIndex, item);
                        });
                      },
                      itemBuilder: (ctx, idx) {
                        final song = _setlist[idx];
                        return Container(
                          key: ValueKey('setlist_${idx}_$song'),
                          margin: const EdgeInsets.only(bottom: 6),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: AppTheme.softBlue,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Row(
                            children: [
                              Container(
                                width: 22,
                                height: 22,
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  color: AppTheme.primaryBlue.withValues(
                                    alpha: 0.14,
                                  ),
                                  shape: BoxShape.circle,
                                ),
                                child: Text(
                                  '${idx + 1}',
                                  style: const TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w800,
                                    color: AppTheme.primaryBlue,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  song,
                                  style: const TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                    color: AppTheme.textPrimary,
                                  ),
                                ),
                              ),
                              InkWell(
                                onTap: () =>
                                    setState(() => _setlist.removeAt(idx)),
                                borderRadius: BorderRadius.circular(12),
                                child: const Padding(
                                  padding: EdgeInsets.all(4),
                                  child: Icon(
                                    Icons.close_rounded,
                                    size: 16,
                                    color: AppTheme.textSecondary,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 4),
                              ReorderableDragStartListener(
                                index: idx,
                                child: const Padding(
                                  padding: EdgeInsets.all(4),
                                  child: Icon(
                                    Icons.drag_indicator_rounded,
                                    size: 18,
                                    color: AppTheme.primaryBlue,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                  ],
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _notesController,
                    maxLines: 4,
                    decoration: InputDecoration(
                      labelText: strings.tr(
                        zhHans: '现场感想 / Repo 随笔',
                        zhHant: '現場感想 / Repo 隨筆',
                        en: 'Live Review / Memories',
                        ja: 'ライブ感想・メモ',
                      ),
                      hintText: strings.tr(
                        zhHans: '写下这一场的难忘瞬间...',
                        zhHant: '寫下這一場的難忘瞬間...',
                        en: 'Write down your favorite moments from the night...',
                        ja: '忘れられない瞬間を書き残そう...',
                      ),
                      alignLabelWithHint: true,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // ==================== 5. 现场实拍照片与演出海报上传卡片 ====================
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AppTheme.cardWhite,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppTheme.dividerColor),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      _SectionHeader(
                        title: strings.tr(
                          zhHans: '现场实拍照片与海报',
                          zhHant: '現場實拍照片與海報',
                          en: 'Photos & Poster',
                          ja: '写真・ポスター',
                        ),
                      ),
                      TextButton.icon(
                        onPressed: _pickPosterFromAlbum,
                        icon: const Icon(Icons.wallpaper_rounded, size: 16),
                        label: Text(
                          _remotePosterUrl == null
                              ? strings.tr(
                                  zhHans: '上传海报封面',
                                  zhHant: '上傳海報封面',
                                  en: 'Upload Poster',
                                  ja: 'ポスター設定',
                                )
                              : strings.tr(
                                  zhHans: '更换海报封面',
                                  zhHant: '更換海報封面',
                                  en: 'Change Poster',
                                  ja: 'ポスター変更',
                                ),
                          style: const TextStyle(fontSize: 12.5),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () => _pickLivePhotos(ImageSource.gallery),
                          icon: const Icon(
                            Icons.photo_library_outlined,
                            size: 18,
                          ),
                          label: Text(
                            strings.tr(
                              zhHans: '从相册多选实拍',
                              zhHant: '從相簿多選實拍',
                              en: 'Gallery',
                              ja: 'アルバムから選択',
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () => _pickLivePhotos(ImageSource.camera),
                          icon: const Icon(Icons.camera_alt_outlined, size: 18),
                          label: Text(
                            strings.tr(
                              zhHans: '拍照记录',
                              zhHant: '拍照記錄',
                              en: 'Camera',
                              ja: 'カメラで撮影',
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (_photoUrls.isNotEmpty) ...[
                    const SizedBox(height: 14),
                    SizedBox(
                      height: 92,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        itemCount: _photoUrls.length,
                        separatorBuilder: (_, _) => const SizedBox(width: 10),
                        itemBuilder: (_, idx) {
                          final p = _photoUrls[idx];
                          return Stack(
                            children: [
                              ClipRRect(
                                borderRadius: BorderRadius.circular(10),
                                child: SizedBox(
                                  width: 92,
                                  height: 92,
                                  child: p.startsWith('http')
                                      ? Image.network(
                                          p,
                                          fit: BoxFit.cover,
                                          cacheWidth: 280,
                                          gaplessPlayback: true,
                                          errorBuilder: (_, _, _) => Container(
                                            color: AppTheme.softBlue,
                                            child: const Icon(
                                              Icons.broken_image_outlined,
                                              color: AppTheme.primaryBlue,
                                            ),
                                          ),
                                        )
                                      : Image.file(
                                          File(p),
                                          fit: BoxFit.cover,
                                          cacheWidth: 280,
                                          gaplessPlayback: true,
                                          errorBuilder: (_, _, _) => Container(
                                            color: AppTheme.softBlue,
                                            child: const Icon(
                                              Icons.image_outlined,
                                              color: AppTheme.primaryBlue,
                                            ),
                                          ),
                                        ),
                                ),
                              ),
                              Positioned(
                                top: 4,
                                right: 4,
                                child: GestureDetector(
                                  onTap: () =>
                                      setState(() => _photoUrls.removeAt(idx)),
                                  child: Container(
                                    padding: const EdgeInsets.all(3),
                                    decoration: const BoxDecoration(
                                      color: Colors.black54,
                                      shape: BoxShape.circle,
                                    ),
                                    child: const Icon(
                                      Icons.close_rounded,
                                      size: 14,
                                      color: Colors.white,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          );
                        },
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// 顶部【粘贴购票链接 / 分享口令】快捷填入卡片（克制纸感排版）
  Widget _buildSmartImportHeaderCard(AppStrings strings) {
    return Material(
      color: AppTheme.cardWhite,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: _isParsingLink ? null : _onTapSmartImportCard,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppTheme.dividerColor),
          ),
          child: Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: AppTheme.softBlue,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: _isParsingLink
                    ? const Padding(
                        padding: EdgeInsets.all(10),
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: AppTheme.textPrimary,
                        ),
                      )
                    : const Icon(
                        Icons.content_paste_rounded,
                        color: AppTheme.textPrimary,
                        size: 19,
                      ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _isParsingLink
                          ? strings.tr(
                              zhHans: '正在解析演出信息...',
                              zhHant: '正在解析演出資訊...',
                              en: 'Parsing ticket info...',
                              ja: 'チケット情報を解析中...',
                            )
                          : strings.tr(
                              zhHans: '从剪贴板粘贴链接或口令',
                              zhHant: '從剪貼簿貼上連結或文案',
                              en: 'Paste Ticket Link from Clipboard',
                              ja: 'クリップボードから自動入力',
                            ),
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      _isParsingLink
                          ? strings.tr(
                              zhHans: '正在读取演出名称、时间、场馆与票价',
                              zhHant: '正在讀取演出名稱、時間、場館與票價',
                              en: 'Extracting title, date, venue & price...',
                              ja: '公演名・日時・会場・料金を抽出中...',
                            )
                          : strings.tr(
                              zhHans: '支持 Ticketmaster、e+、KKTIX、大麦、秀动等自动填写',
                              zhHant: '支援 Ticketmaster、e+、KKTIX、大麥、秀動等自動填寫',
                              en: 'Auto-fill from Ticketmaster, DICE, AXS, e+ & 30+ platforms',
                              ja: 'e+・ぴあ・Ticketmaster・DICE など30+サイト対応',
                            ),
                      style: const TextStyle(
                        fontSize: 11.5,
                        color: AppTheme.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              TextButton(
                onPressed: _isParsingLink
                    ? null
                    : () async {
                        final manual = await _showManualPasteDialog();
                        if (manual != null && manual.isNotEmpty) {
                          await _runTicketLinkParser(manual);
                        }
                      },
                style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  foregroundColor: AppTheme.textSecondary,
                ),
                child: Text(
                  strings.tr(
                    zhHans: '手动输入',
                    zhHant: '手動輸入',
                    en: 'Paste',
                    ja: '手動貼付',
                  ),
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// 解析出远程海报 URL 或选择了本地海报封面时的预览卡片
  Widget _buildRemotePosterPreviewCard(AppStrings strings) {
    final isRemote =
        _remotePosterUrl!.startsWith('http://') ||
        _remotePosterUrl!.startsWith('https://');
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppTheme.cardWhite,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppTheme.dividerColor),
      ),
      child: Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: isRemote
                ? Image.network(
                    _remotePosterUrl!,
                    width: 52,
                    height: 68,
                    fit: BoxFit.cover,
                    cacheWidth: 200,
                    errorBuilder: (_, _, _) => Container(
                      width: 52,
                      height: 68,
                      color: AppTheme.softBlue,
                      child: const Icon(
                        Icons.image_outlined,
                        color: AppTheme.primaryBlue,
                      ),
                    ),
                  )
                : Image.file(
                    File(_remotePosterUrl!),
                    width: 52,
                    height: 68,
                    fit: BoxFit.cover,
                    cacheWidth: 200,
                    errorBuilder: (_, _, _) => Container(
                      width: 52,
                      height: 68,
                      color: AppTheme.softBlue,
                      child: const Icon(
                        Icons.image_outlined,
                        color: AppTheme.primaryBlue,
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
                  isRemote
                      ? strings.tr(
                          zhHans: '已识别演出海报',
                          zhHant: '已識別演出海報',
                          en: 'Poster Detected',
                          ja: 'ポスター画像を検出',
                        )
                      : strings.tr(
                          zhHans: '已选择本地海报',
                          zhHant: '已選擇本機海報',
                          en: 'Local Poster Selected',
                          ja: 'ローカルポスター選択済',
                        ),
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.textPrimary,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  _remotePosterUrl!,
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
          IconButton(
            tooltip: strings.delete,
            onPressed: () => setState(() => _remotePosterUrl = null),
            icon: const Icon(Icons.close_rounded, size: 18),
          ),
        ],
      ),
    );
  }

  void _selectFrequentArtist(String artist) {
    _artistController.value = TextEditingValue(
      text: artist,
      selection: TextSelection.collapsed(offset: artist.length),
    );
  }

  void _appendFrequentArtist(String artist) {
    final current = _artistController.text.trim();
    if (current.isEmpty) {
      _selectFrequentArtist(artist);
      return;
    }
    final parts = current
        .split(RegExp(r'[/,，、×&]+'))
        .map((s) => s.trim().toLowerCase())
        .toSet();
    if (parts.contains(artist.toLowerCase())) return;
    final next = '$current / $artist';
    _artistController.value = TextEditingValue(
      text: next,
      selection: TextSelection.collapsed(offset: next.length),
    );
  }

  void _selectFrequentCity(String city) {
    _cityController.value = TextEditingValue(
      text: city,
      selection: TextSelection.collapsed(offset: city.length),
    );
  }

  void _selectFrequentVenue(FrequentVenueOption option) {
    _venueController.value = TextEditingValue(
      text: option.venue,
      selection: TextSelection.collapsed(offset: option.venue.length),
    );
    if (option.city.isNotEmpty) {
      _selectFrequentCity(option.city);
    }
  }

  Future<void> _showFrequentArtistPicker(
    List<FrequentFieldOption> items,
    AppStrings strings,
  ) async {
    final currentText = _artistController.text.trim();
    final currentParts = currentText
        .split(RegExp(r'[/,，、×&]+'))
        .map((s) => s.trim().toLowerCase())
        .where((s) => s.isNotEmpty)
        .toSet();

    await _showFrequentPickerSheet<_FrequentSheetEntry>(
      title: strings.tr(
        zhHans: '选择常看艺人',
        zhHant: '選擇常看藝人',
        en: 'Frequent Artists',
        ja: 'よく行くアーティスト',
      ),
      searchHint: strings.tr(
        zhHans: '搜索已记录过的艺人 / 乐队...',
        zhHant: '搜尋已記錄過的藝人 / 樂團...',
        en: 'Search recorded artists...',
        ja: '記録済みアーティストを検索...',
      ),
      icon: Icons.mic_none_rounded,
      entries: items
          .map(
            (item) => _FrequentSheetEntry(
              title: item.value,
              subtitle: strings.tr(
                zhHans: '已看 ${item.count} 场',
                zhHant: '已看 ${item.count} 場',
                en: '${item.count} ${item.count == 1 ? 'show' : 'shows'}',
                ja: '${item.count} 回参戦',
              ),
              searchText: item.value.toLowerCase(),
              selected: currentText.toLowerCase() == item.value.toLowerCase(),
              onSelect: () => _selectFrequentArtist(item.value),
              onAppend:
                  currentText.isNotEmpty &&
                      !currentParts.contains(item.value.toLowerCase())
                  ? () => _appendFrequentArtist(item.value)
                  : null,
            ),
          )
          .toList(),
      strings: strings,
    );
  }

  Future<void> _showFrequentCityPicker(
    List<FrequentFieldOption> items,
    AppStrings strings,
  ) async {
    final currentLower = _cityController.text.trim().toLowerCase();
    await _showFrequentPickerSheet<_FrequentSheetEntry>(
      title: strings.tr(
        zhHans: '选择常去城市',
        zhHant: '選擇常去城市',
        en: 'Frequent Cities',
        ja: 'よく行く都市',
      ),
      searchHint: strings.tr(
        zhHans: '搜索已记录过的城市...',
        zhHant: '搜尋已記錄過的城市...',
        en: 'Search recorded cities...',
        ja: '記録済み都市を検索...',
      ),
      icon: Icons.location_on_outlined,
      entries: items
          .map(
            (item) => _FrequentSheetEntry(
              title: item.value,
              subtitle: strings.tr(
                zhHans: '去过 ${item.count} 场',
                zhHant: '去過 ${item.count} 場',
                en: '${item.count} ${item.count == 1 ? 'show' : 'shows'}',
                ja: '${item.count} 公演',
              ),
              searchText: item.value.toLowerCase(),
              selected: currentLower == item.value.toLowerCase(),
              onSelect: () => _selectFrequentCity(item.value),
            ),
          )
          .toList(),
      strings: strings,
    );
  }

  Future<void> _showFrequentVenuePicker(
    List<FrequentVenueOption> items,
    AppStrings strings,
  ) async {
    final currentCityLower = _cityController.text.trim().toLowerCase();
    final currentVenueLower = _venueController.text.trim().toLowerCase();
    await _showFrequentPickerSheet<_FrequentSheetEntry>(
      title: strings.tr(
        zhHans: '选择常去场馆',
        zhHant: '選擇常去場館',
        en: 'Frequent Venues',
        ja: 'よく行く会場',
      ),
      searchHint: strings.tr(
        zhHans: '搜索已记录过的场馆或城市...',
        zhHant: '搜尋已記錄過的場館或城市...',
        en: 'Search recorded venues or cities...',
        ja: '記録済み会場・都市を検索...',
      ),
      icon: Icons.stadium_outlined,
      entries: items
          .map(
            (item) => _FrequentSheetEntry(
              title: item.venue,
              subtitle: item.city.isNotEmpty
                  ? strings.tr(
                      zhHans: '${item.city} · 去过 ${item.count} 场',
                      zhHant: '${item.city} · 去過 ${item.count} 場',
                      en: '${item.city} · ${item.count} ${item.count == 1 ? 'show' : 'shows'}',
                      ja: '${item.city} · ${item.count} 公演',
                    )
                  : strings.tr(
                      zhHans: '去过 ${item.count} 场',
                      zhHant: '去過 ${item.count} 場',
                      en: '${item.count} ${item.count == 1 ? 'show' : 'shows'}',
                      ja: '${item.count} 公演',
                    ),
              searchText: '${item.venue} ${item.city}'.toLowerCase(),
              selected:
                  currentVenueLower == item.venue.toLowerCase() &&
                  (item.city.isEmpty ||
                      currentCityLower.isEmpty ||
                      currentCityLower == item.city.toLowerCase()),
              onSelect: () => _selectFrequentVenue(item),
            ),
          )
          .toList(),
      strings: strings,
    );
  }

  Future<void> _showFrequentPickerSheet<T extends _FrequentSheetEntry>({
    required String title,
    required String searchHint,
    required IconData icon,
    required List<T> entries,
    required AppStrings strings,
  }) async {
    final searchController = TextEditingController();
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppTheme.cardWhite,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            final query = searchController.text.trim().toLowerCase();
            final filtered = query.isEmpty
                ? entries
                : entries
                      .where((e) => e.searchText.contains(query))
                      .toList();
            final maxHeight = MediaQuery.of(ctx).size.height * 0.68;
            return SafeArea(
              child: Padding(
                padding: EdgeInsets.only(
                  bottom: MediaQuery.of(ctx).viewInsets.bottom,
                ),
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxHeight: maxHeight),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const SizedBox(height: 10),
                      Container(
                        width: 36,
                        height: 4,
                        decoration: BoxDecoration(
                          color: const Color(0xFFCBD5E1),
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 12, 12, 8),
                        child: Row(
                          children: [
                            Icon(icon, size: 19, color: AppTheme.primaryBlue),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                '$title (${entries.length})',
                                style: const TextStyle(
                                  fontSize: 15.5,
                                  fontWeight: FontWeight.w800,
                                  color: AppTheme.textPrimary,
                                ),
                              ),
                            ),
                            IconButton(
                              onPressed: () => Navigator.pop(ctx),
                              icon: const Icon(Icons.close_rounded, size: 20),
                            ),
                          ],
                        ),
                      ),
                      if (entries.length >= 6)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                          child: TextField(
                            controller: searchController,
                            onChanged: (_) => setSheetState(() {}),
                            decoration: InputDecoration(
                              hintText: searchHint,
                              prefixIcon: const Icon(
                                Icons.search_rounded,
                                size: 19,
                              ),
                              isDense: true,
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 10,
                              ),
                              suffixIcon: query.isEmpty
                                  ? null
                                  : IconButton(
                                      onPressed: () {
                                        searchController.clear();
                                        setSheetState(() {});
                                      },
                                      icon: const Icon(
                                        Icons.close_rounded,
                                        size: 16,
                                      ),
                                    ),
                            ),
                          ),
                        ),
                      const Divider(height: 1),
                      if (filtered.isEmpty)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 28),
                          child: Text(
                            strings.tr(
                              zhHans: '没有找到匹配的历史记录',
                              zhHant: '沒有找到相符的歷史記錄',
                              en: 'No matching history found',
                              ja: '一致する履歴がありません',
                            ),
                            style: const TextStyle(
                              fontSize: 13,
                              color: AppTheme.textSecondary,
                            ),
                          ),
                        )
                      else
                        Flexible(
                          child: ListView.separated(
                            shrinkWrap: true,
                            itemCount: filtered.length,
                            separatorBuilder: (_, _) =>
                                const Divider(height: 1, indent: 16, endIndent: 16),
                            itemBuilder: (_, idx) {
                              final entry = filtered[idx];
                              return ListTile(
                                dense: true,
                                title: Text(
                                  entry.title,
                                  style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: entry.selected
                                        ? FontWeight.w800
                                        : FontWeight.w600,
                                    color: AppTheme.textPrimary,
                                  ),
                                ),
                                subtitle: Text(
                                  entry.subtitle,
                                  style: const TextStyle(
                                    fontSize: 11.5,
                                    color: AppTheme.textSecondary,
                                  ),
                                ),
                                trailing: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    if (entry.onAppend != null)
                                      TextButton.icon(
                                        onPressed: () {
                                          entry.onAppend!();
                                          Navigator.pop(ctx);
                                        },
                                        style: TextButton.styleFrom(
                                          foregroundColor: AppTheme.primaryBlue,
                                          backgroundColor: AppTheme.softBlue,
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 8,
                                            vertical: 4,
                                          ),
                                          minimumSize: Size.zero,
                                          tapTargetSize:
                                              MaterialTapTargetSize.shrinkWrap,
                                        ),
                                        icon: const Icon(
                                          Icons.add_rounded,
                                          size: 14,
                                        ),
                                        label: Text(
                                          strings.tr(
                                            zhHans: '拼接',
                                            zhHant: '拼接',
                                            en: 'Add',
                                            ja: '追加',
                                          ),
                                          style: const TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                      ),
                                    if (entry.selected)
                                      const Padding(
                                        padding: EdgeInsets.only(left: 6),
                                        child: Icon(
                                          Icons.check_rounded,
                                          size: 19,
                                          color: AppTheme.primaryBlue,
                                        ),
                                      ),
                                  ],
                                ),
                                onTap: () {
                                  entry.onSelect();
                                  Navigator.pop(ctx);
                                },
                              );
                            },
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
    searchController.dispose();
  }
}

class _FrequentSheetEntry {
  final String title;
  final String subtitle;
  final String searchText;
  final bool selected;
  final VoidCallback onSelect;
  final VoidCallback? onAppend;

  const _FrequentSheetEntry({
    required this.title,
    required this.subtitle,
    required this.searchText,
    required this.selected,
    required this.onSelect,
    this.onAppend,
  });
}

class _SectionHeader extends StatelessWidget {
  final String title;
  const _SectionHeader({required this.title});

  @override
  Widget build(BuildContext context) {
    return Text(
      title,
      style: const TextStyle(
        fontSize: 14,
        fontWeight: FontWeight.w700,
        color: AppTheme.textPrimary,
        letterSpacing: -0.1,
      ),
    );
  }
}

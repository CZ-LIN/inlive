import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:inlive/models/live_event.dart';
import 'package:inlive/providers/app_providers.dart';
import 'package:inlive/services/webdav_sync_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 轻量级内存 WebDAV 协议适配器（实现 Basic Auth、PROPFIND、MKCOL、HEAD、GET、PUT）
class _InMemoryWebDavAdapter implements HttpClientAdapter {
  final String expectedUser;
  final String expectedPass;
  final Map<String, List<int>> storage = {};
  final Set<String> createdDirs = {};

  _InMemoryWebDavAdapter({
    required this.expectedUser,
    required this.expectedPass,
  });

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final expectedAuth =
        'Basic ${base64Encode(utf8.encode('$expectedUser:$expectedPass'))}';
    if (options.headers['Authorization'] != expectedAuth) {
      return ResponseBody.fromString('Unauthorized', 401);
    }

    final path = options.uri.path;
    switch (options.method.toUpperCase()) {
      case 'PROPFIND':
        return ResponseBody.fromString('<multistatus/>', 207);
      case 'MKCOL':
        createdDirs.add(path);
        return ResponseBody.fromString('', 201);
      case 'HEAD':
        return ResponseBody.fromString('', storage.containsKey(path) ? 200 : 404);
      case 'PUT':
        final bytes = <int>[];
        if (requestStream != null) {
          await for (final chunk in requestStream) {
            bytes.addAll(chunk);
          }
        }
        storage[path] = bytes;
        return ResponseBody.fromString('', 201);
      case 'GET':
        final data = storage[path];
        if (data == null) {
          return ResponseBody.fromString('Not Found', 404);
        }
        return ResponseBody.fromBytes(data, 200);
      default:
        return ResponseBody.fromString('Method Not Allowed', 405);
    }
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('WebDavConfig & URL Builder', () {
    test('Normalizes server URL, slashes and remote folder segments', () {
      const cfg = WebDavConfig(
        serverUrl: 'https://dav.jianguoyun.com/dav///',
        username: 'user@example.com',
        password: 'app-password',
        remoteDir: '/apps/InLive Archive/',
      );

      expect(cfg.isConfigured, isTrue);
      expect(cfg.normalizedRemoteDir, 'apps/InLive Archive');
      expect(cfg.displayHost, 'dav.jianguoyun.com/apps/InLive Archive');
      expect(
        WebDavSyncNotifier.buildRemoteUrl(
          cfg,
          relativePath: WebDavSyncNotifier.syncFileName,
        ),
        'https://dav.jianguoyun.com/dav/apps/InLive%20Archive/inlive_sync_v1.json',
      );

      final headers = WebDavSyncNotifier.buildAuthHeaders(cfg);
      expect(
        headers['Authorization'],
        'Basic ${base64Encode(utf8.encode('user@example.com:app-password'))}',
      );
    });
  });

  group('Bi-directional Merge & Tombstone Conflict Resolution', () {
    LiveEvent makeEvent(
      String id, {
      required String title,
      required DateTime updatedAt,
    }) {
      return LiveEvent(
        id: id,
        title: title,
        artist: 'Artist',
        venue: 'Venue',
        city: 'Tokyo',
        eventDate: DateTime(2026, 8, 22, 19, 0),
        priceAmount: 100,
        currency: 'USD',
        seatInfo: 'GA',
        platform: 'Ticketmaster',
        updatedAt: updatedAt,
      );
    }

    test('Merges disjoint events, picks newer updatedAt and honors deletion tombstones', () {
      final t1 = DateTime.utc(2026, 10, 1, 10, 0);
      final t2 = DateTime.utc(2026, 10, 2, 10, 0);
      final t3 = DateTime.utc(2026, 10, 3, 10, 0);

      final localEvents = [
        makeEvent('only_local', title: 'Local Show', updatedAt: t1),
        makeEvent('conflict_remote_wins', title: 'Old Local Title', updatedAt: t1),
        makeEvent('conflict_local_wins', title: 'New Local Title', updatedAt: t3),
        makeEvent('deleted_on_remote', title: 'Should Be Deleted', updatedAt: t1),
        makeEvent('resurrected_local', title: 'Re-edited After Delete', updatedAt: t3),
      ];

      final remoteEvents = [
        makeEvent('only_remote', title: 'Remote Show', updatedAt: t2),
        makeEvent('conflict_remote_wins', title: 'New Remote Title', updatedAt: t2),
        makeEvent('conflict_local_wins', title: 'Old Remote Title', updatedAt: t1),
        makeEvent('deleted_on_local', title: 'Deleted Locally', updatedAt: t1),
      ];

      final res = WebDavSyncNotifier.mergeSyncSnapshots(
        localEvents: localEvents,
        localDeletedIds: {'deleted_on_local': t2},
        remoteEvents: remoteEvents,
        remoteDeletedIds: {
          'deleted_on_remote': t2,
          'resurrected_local': t2,
        },
      );

      final byId = {for (final e in res.snapshot.events) e.id: e};

      expect(byId.keys, containsAll([
        'only_local',
        'only_remote',
        'conflict_remote_wins',
        'conflict_local_wins',
        'resurrected_local',
      ]));
      expect(byId.containsKey('deleted_on_remote'), isFalse);
      expect(byId.containsKey('deleted_on_local'), isFalse);
      expect(byId['conflict_remote_wins']?.title, 'New Remote Title');
      expect(byId['conflict_local_wins']?.title, 'New Local Title');
      expect(res.snapshot.deletedIds.containsKey('resurrected_local'), isFalse);
      expect(res.snapshot.deletedIds.containsKey('deleted_on_remote'), isTrue);
      expect(res.snapshot.deletedIds.containsKey('deleted_on_local'), isTrue);
    });

    test('Snapshot JSON encode & parse round-trip preserves events and tombstones', () {
      final t1 = DateTime.utc(2026, 11, 10, 12, 30);
      final snapshot = WebDavSyncSnapshot(
        events: [makeEvent('evt_1', title: 'Test Live', updatedAt: t1)],
        deletedIds: {'evt_deleted': t1},
      );

      final raw = WebDavSyncNotifier.encodeSnapshotJson(snapshot);
      final parsed = WebDavSyncNotifier.parseSnapshotJson(raw);

      expect(parsed.events.length, 1);
      expect(parsed.events.first.id, 'evt_1');
      expect(parsed.events.first.updatedAt.toUtc(), t1);
      expect(parsed.deletedIds['evt_deleted'], t1);
    });
  });

  group('End-to-End WebDAV Protocol Flow (PROPFIND / MKCOL / GET / PUT)', () {
    test('Tests auth, creates remote dir, merges local+remote, and supports force pull/push', () async {
      SharedPreferences.setMockInitialValues({});
      final adapter = _InMemoryWebDavAdapter(
        expectedUser: 'demo',
        expectedPass: 'secret123',
      );
      final mockDio = Dio(
        BaseOptions(validateStatus: (status) => status != null && status < 600),
      )..httpClientAdapter = adapter;

      final container = ProviderContainer(
        overrides: [
          webDavSyncProvider.overrideWith(
            (ref) => WebDavSyncNotifier(ref, dio: mockDio),
          ),
        ],
      );
      addTearDown(container.dispose);

      const badCfg = WebDavConfig(
        serverUrl: 'https://dav.example.com/dav/',
        username: 'demo',
        password: 'wrong',
        remoteDir: 'InLive',
        autoSync: false,
        syncMedia: false,
      );
      final goodCfg = badCfg.copyWith(password: 'secret123');

      final syncNotifier = container.read(webDavSyncProvider.notifier);

      // 1. Wrong password -> auth_failed (401)
      final badTest = await syncNotifier.testConnection(badCfg);
      expect(badTest.success, isFalse);
      expect(badTest.code, 'auth_failed');

      // 2. Valid credentials -> connected (207)
      final goodTest = await syncNotifier.testConnection(goodCfg);
      expect(goodTest.success, isTrue);
      expect(goodTest.code, 'connected');

      await syncNotifier.saveConfig(goodCfg);

      // 3. Seed one remote event on the WebDAV server
      final remoteEvent = LiveEvent(
        id: 'evt_remote_1',
        title: 'Radiohead — The O2',
        artist: 'Radiohead',
        venue: 'The O2 Arena',
        city: 'London',
        eventDate: DateTime(2026, 11, 20, 20, 0),
        priceAmount: 95,
        currency: 'GBP',
        seatInfo: 'Floor GA',
        platform: 'AXS',
        updatedAt: DateTime.utc(2026, 10, 5, 10, 0),
      );
      const remoteJsonPath = '/dav/InLive/${WebDavSyncNotifier.syncFileName}';
      adapter.storage[remoteJsonPath] = utf8.encode(
        WebDavSyncNotifier.encodeSnapshotJson(
          WebDavSyncSnapshot(events: [remoteEvent]),
        ),
      );

      // 4. Add a local event & run bi-directional sync
      final localEvent = LiveEvent(
        id: 'evt_local_1',
        title: 'YOASOBI — Tokyo Dome',
        artist: 'YOASOBI',
        venue: 'Tokyo Dome',
        city: 'Tokyo',
        eventDate: DateTime(2026, 8, 22, 18, 30),
        priceAmount: 12500,
        currency: 'JPY',
        seatInfo: 'Arena B3',
        platform: 'eplus',
        updatedAt: DateTime.utc(2026, 10, 6, 10, 0),
      );
      await container.read(liveEventsProvider.notifier).addEvent(localEvent);

      final syncRes = await syncNotifier.syncNow();
      expect(syncRes.success, isTrue);
      expect(syncRes.totalCount, 2);
      expect(adapter.createdDirs, contains('/dav/InLive/'));

      final mergedLocal = container.read(liveEventsProvider);
      expect(
        mergedLocal.map((e) => e.id),
        containsAll(['evt_local_1', 'evt_remote_1']),
      );

      final uploadedRaw = utf8.decode(adapter.storage[remoteJsonPath]!);
      final uploadedSnapshot = WebDavSyncNotifier.parseSnapshotJson(uploadedRaw);
      expect(uploadedSnapshot.events.length, 2);

      // 5. Delete local event -> sync propagates deletion via tombstone to remote
      await container.read(liveEventsProvider.notifier).removeEvent('evt_remote_1');
      final syncAfterDel = await syncNotifier.syncNow();
      expect(syncAfterDel.success, isTrue);
      expect(syncAfterDel.totalCount, 1);

      final afterDelSnapshot = WebDavSyncNotifier.parseSnapshotJson(
        utf8.decode(adapter.storage[remoteJsonPath]!),
      );
      expect(afterDelSnapshot.events.map((e) => e.id), ['evt_local_1']);
      expect(afterDelSnapshot.deletedIds.containsKey('evt_remote_1'), isTrue);

      // 6. Clear local & force pull from WebDAV restores the remote snapshot
      await container.read(liveEventsProvider.notifier).clearAllLocalEvents();
      expect(container.read(liveEventsProvider), isEmpty);

      final pullRes = await syncNotifier.pullRemoteOverwriteLocal();
      expect(pullRes.success, isTrue);
      expect(container.read(liveEventsProvider).length, 1);
      expect(container.read(liveEventsProvider).first.id, 'evt_local_1');
    });
  });
}

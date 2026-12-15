import 'dart:async';

import 'package:dopmi_mobile/app.dart';
import 'package:dopmi_mobile/core/measurement.dart';
import 'package:dopmi_mobile/features/adoption/community_repository.dart';
import 'package:dopmi_mobile/features/adoption/publication_screens.dart';
import 'package:dopmi_mobile/features/identity/identity_controller.dart';
import 'package:dopmi_mobile/features/identity/identity_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_identity_repository.dart';
import 'rescue_test.dart' show FakeRescue;

import 'package:dopmi_mobile/features/rescue/rescue_repository.dart';

class DetailThreadCommunity extends FakeCommunity {
  final openedPosts = <String>[];
  @override
  Future<Json> thread(String id) async => {
    'id': id,
    'post_id': 'post',
    'pet_name': 'Luna',
    'participant_name': 'Patricia V.',
    'status': 'active',
  };
  @override
  Future<Adoption?> detail(String id) async {
    openedPosts.add(id);
    return post;
  }
}

class ReceiptThreadCommunity extends DetailThreadCommunity {
  bool failReceipt = true;
  int reads = 0;
  bool resumed = false;
  @override
  Future<void> readThread(String id) async {
    reads++;
    if (failReceipt) throw Exception('offline');
  }

  @override
  Future<List<Json>> messages(String id, {Json? before}) async => [
    {
      'id': 'first',
      'sender_id': 'other',
      'body': 'Puedes conocer a Luna el domingo.',
      'created_at': '2026-10-01T16:00:00Z',
    },
    if (resumed)
      {
        'id': 'second',
        'sender_id': 'other',
        'body': 'Te esperamos a las diez.',
        'created_at': '2026-10-02T16:00:00Z',
      },
  ];
}

class HistoryThreadCommunity extends DetailThreadCommunity {
  bool denyThread = false;
  @override
  Future<Json> thread(String id) async {
    if (denyThread) throw Exception('access denied');
    return super.thread(id);
  }

  Completer<List<Json>>? pendingOlder;
  final cursors = <String>[];
  Json message(int number) => {
    'id': 'message-$number',
    'sender_id': 'other',
    'body': 'Mensaje $number',
    'created_at': DateTime.utc(2026, 10, 1, 0, number).toIso8601String(),
  };
  @override
  Future<List<Json>> messages(String id, {Json? before}) async {
    if (before == null) return List.generate(40, (index) => message(index + 1));
    cursors.add(before['id'] as String);
    if (pendingOlder != null) return pendingOlder!.future;
    return [message(0), message(1)];
  }
}

class CommunityAnalyticsSpy implements ProductAnalytics {
  final events = <String>[];
  @override
  Future<void> pause() async {}
  @override
  Future<void> enabled(bool value) async {}
  @override
  Future<void> event(String name, {Map<String, Object>? parameters}) async {
    events.add(name);
  }
}

class RestoringPublicationAnalytics extends CommunityAnalyticsSpy {
  final ready = Completer<void>();

  @override
  Future<void> enabled(bool value) async {
    if (value) await ready.future;
  }
}

class CommunityDiagnosticsSpy implements ErrorDiagnostics {
  @override
  Future<void> discardPending() async {}
  @override
  Future<void> enabled(bool value) async {}
  @override
  Future<void> record(Object error, StackTrace stack, {String? reason}) async {}
  @override
  Future<void> sendPending() async {}
}

class FakeCommunity implements CommunityRepository {
  final seen = <String>{};
  final detailViews = <String>[];
  @override
  Future<Set<String>> seenAdoptions() async => Set.of(seen);
  @override
  Future<void> markAdoptionSeen(String postId) async => seen.add(postId);
  @override
  Future<void> resetSeenAdoptions() async => seen.clear();
  Adoption post = Adoption({
    'id': 'post',
    'owner_id': 'owner',
    'pet_name': 'Luna',
    'species': 'dog',
    'sex': 'female',
    'size': 'medium',
    'age_months': 24,
    'city': 'Monterrey',
    'region': 'Nuevo León',
    'story': 'Una historia por conocer.',
    'publisher_name': 'Refugio Luna',
    'publisher_bio': 'Ayudamos a adoptar.',
    'photos': <String>[],
    'status': 'published',
    'version': 1,
  });
  bool failSave = false, failSend = true;
  bool failFavorite = false;
  List<Adoption>? discoveryItems;
  Map<int, List<Adoption>>? discoveryPages;
  List<SupportOpportunity> supportItems = [];
  List<Json> threadItems = [];
  List<SavedEntry>? savedItems;
  final sentIds = <String>[];
  final stored = <String, Json>{};
  Json? savedPayload;
  Json? reported;
  @override
  String? get userId => 'one';
  @override
  Future<int> unreadNotificationCount() async => 0;
  @override
  VoidCallback watch(List<String> tables, VoidCallback refresh) => () {};
  @override
  Future<DataPage<Adoption>> catalog(Json filters, int page) async =>
      DataPage([post], 1);
  @override
  Future<DataPage<Adoption>> discovery(Json filters, int page) async {
    if (discoveryPages != null) {
      return DataPage(
        discoveryPages![page] ?? [],
        discoveryPages!.values.fold(0, (total, items) => total + items.length),
      );
    }
    return DataPage(
      discoveryItems ?? [post],
      (discoveryItems ?? [post]).length,
    );
  }

  @override
  Future<List<SupportOpportunity>> discoverySupport() async => supportItems;
  @override
  Future<Adoption?> detail(String id) async => post;
  @override
  Future<Adoption?> own(String id) async => post;
  @override
  Future<void> favorite(String id, bool saved) async {
    if (failFavorite) throw Exception('offline');
    post = Adoption({...post.data, 'saved': saved});
  }

  @override
  Future<DataPage<SavedEntry>> savedAdoptions(int page) async => DataPage(
    savedItems ??
        [
          SavedEntry({...post.data, 'available': true, 'saved': true}),
        ],
    savedItems?.length ?? 1,
  );
  @override
  Future<DataPage<SavedEntry>> matchFavorites(int page) => savedAdoptions(page);
  @override
  Future<DataPage<SavedEntry>> savedCases(int page) async =>
      const DataPage([], 0);
  @override
  Future<DataPage<SavedEntry>> savedRescuers(int page) async =>
      const DataPage([], 0);
  @override
  Future<void> favoriteCase(String id, bool saved) async {}
  @override
  Future<void> favoriteRescuer(String id, bool saved) async {}
  @override
  Future<String> report(
    String type,
    String id,
    String reason,
    String details,
  ) async {
    reported = {'type': type, 'id': id, 'reason': reason, 'details': details};
    return '119314cd-95b2-4c92-b7dd-5a9d820871d9';
  }

  @override
  Future<String> startThread(String postId) async => 'thread-one';
  @override
  Future<Json?> publicProfile(String id) async => {
    'id': id,
    'name': 'Refugio Luna',
    'bio': 'Rescate responsable.',
    'city': 'Monterrey',
    'region': 'Nuevo León',
    'adopted_count': 2,
    'saved': false,
    'activity': [
      {
        'id': 'update-one',
        'case_id': 'case-one',
        'body': 'Luna sigue mejorando.',
        'photos': <String>[],
        'published_at': '2026-09-26T20:00:00Z',
      },
    ],
    'adoptions': [post.data],
    'cases': [
      {
        'id': 'case-one',
        'status': 'approved',
        'accepts_support': true,
        'public_data': {'pet_name': 'Choco'},
      },
    ],
  };
  @override
  Future<Adoption?> ownForCase(String caseId) async => null;
  @override
  Future<List<Json>> personalImpact() async => [
    {
      'case_id': 'case-one',
      'public_data': {'pet_name': 'Choco'},
      'allocated_cents': 9200,
      'updates': [
        {
          'id': 'update-one',
          'body': 'Choco volvió a comer.',
          'photos': <String>[],
          'published_at': '2026-09-26T20:00:00Z',
        },
      ],
    },
  ];
  @override
  Future<DataPage<Json>> threads(int page, {String search = ''}) async =>
      DataPage(threadItems, threadItems.length);

  @override
  Future<void> recordAdoptionView(
    String postId, {
    required bool consent,
  }) async {}

  @override
  Future<void> recordAdoptionDetailView(String postId) async {
    detailViews.add(postId);
  }

  @override
  Future<DataPage<Json>> rescuerThreads(
    int page, {
    String? groupId,
    bool unreadOnly = false,
    bool history = false,
  }) async {
    final items = threadItems
        .where(
          (t) =>
              (t['status'] == 'closed') == history &&
              (groupId == null ||
                  '${t['group_id'] ?? t['case_id'] ?? t['post_id'] ?? t['pet_name']}' ==
                      groupId) &&
              (!unreadOnly || ((t['unread_count'] as int?) ?? 0) > 0),
        )
        .toList();
    return DataPage(
      items.skip((page - 1) * 20).take(20).toList(),
      items.length,
    );
  }

  @override
  Future<DataPage<Json>> rescuerInbox(int page, {bool history = false}) async {
    final groups = <String, Json>{};
    for (final thread in threadItems.where(
      (t) => (t['status'] == 'closed') == history,
    )) {
      final id =
          '${thread['case_id'] ?? thread['post_id'] ?? thread['pet_name']}';
      final group = groups.putIfAbsent(
        id,
        () => <String, dynamic>{
          'id': id,
          'pet_name': thread['pet_name'],
          'photo_path': thread['photo_path'],
          'photo': thread['photo'],
          'threads': <Json>[],
          'thread_count': 0,
          'unread_count': 0,
        },
      );
      (group['threads'] as List<Json>).add(thread);
      group['thread_count'] = (group['thread_count'] as int) + 1;
      group['unread_count'] =
          (group['unread_count'] as int) +
          ((thread['unread_count'] as int?) ?? 0);
    }
    return DataPage(groups.values.toList(), groups.length);
  }

  @override
  Future<DataPage<Json>> rescuerGroupThreads(
    String groupId,
    int page, {
    bool history = false,
  }) async {
    final items = threadItems
        .where(
          (t) =>
              '${t['case_id'] ?? t['post_id'] ?? t['pet_name']}' == groupId &&
              (t['status'] == 'closed') == history,
        )
        .toList();
    return DataPage(items, items.length);
  }

  @override
  Future<Adoption> save(Json payload, {String? id, int? version}) async {
    savedPayload = payload;
    if (failSave) throw Exception('offline');
    post = Adoption({
      ...payload,
      'id': id ?? 'new-post',
      'owner_id': 'one',
      'version': 2,
      'status': 'draft',
    });
    return post;
  }

  @override
  Future<Json> thread(String id) async => {
    'id': id,
    'pet_name': 'Luna',
    'status': 'active',
  };
  @override
  Future<List<Json>> messages(String id, {Json? before}) async =>
      stored.values.toList();
  @override
  Future<void> readThread(String id) async {}
  @override
  Future<Json> sendMessage(
    String threadId,
    String messageId,
    String body,
  ) async {
    sentIds.add(messageId);
    stored[messageId] = {
      'id': messageId,
      'body': body,
      'sender_id': 'one',
      'created_at': '2026-09-13T20:00:00Z',
    };
    if (failSend) {
      failSend = false;
      throw Exception('Response lost after server accepted message');
    }
    return stored[messageId]!;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class PagedMatchCommunity extends FakeCommunity {
  final pages = <int>[];
  @override
  Future<DataPage<SavedEntry>> savedAdoptions(int page) async {
    pages.add(page);
    return DataPage([
      for (var i = (page - 1) * 20; i < (page == 1 ? 20 : 21); i++)
        SavedEntry({
          ...post.data,
          'id': 'pet-$i',
          'pet_name': 'Mascota $i',
          'available': true,
        }),
    ], 21);
  }
}

class PhotoDraftCommunity extends FakeCommunity {
  PhotoDraftCommunity() {
    post = Adoption({
      ...post.data,
      'status': 'draft',
      'photos': ['fixture/draft-photo'],
    });
  }
  @override
  Future<String> photoUrl(String path) async =>
      throw const FormatException('Foto sin conexión en fixture');
}

class MeasuredPublicationCommunity extends PhotoDraftCommunity {
  String actor = 'one';
  bool failProcessing = false, failUpload = false, failTransition = false;
  int uploads = 0;

  @override
  String? get userId => actor;

  @override
  Future<String> uploadPhoto(String postId, Uint8List bytes) async {
    uploads++;
    if (failProcessing) throw const FormatException('Invalid photo');
    if (failUpload) throw StateError('storage unavailable');
    return 'fixture/$postId/photo';
  }

  @override
  Future<Adoption> transition(Adoption post, String action) async {
    if (failTransition) throw StateError('review unavailable');
    return this.post = Adoption({...post.data, 'status': 'submitted'});
  }
}

class MeasuredPublicationPicker extends ImagePicker {
  final sources = <ImageSource>[];
  Future<XFile?> Function() result = () async => null;

  @override
  Future<XFile?> pickImage({
    required ImageSource source,
    double? maxWidth,
    double? maxHeight,
    int? imageQuality,
    CameraDevice preferredCameraDevice = CameraDevice.rear,
    bool requestFullMetadata = true,
  }) {
    sources.add(source);
    return result();
  }
}

class PagedSavedCommunity extends FakeCommunity {
  final pages = <int>[];
  @override
  Future<DataPage<SavedEntry>> savedAdoptions(int page) async {
    pages.add(page);
    return DataPage(
      List.generate(page == 1 ? 20 : 1, (index) {
        final number = (page - 1) * 20 + index + 1;
        return SavedEntry({
          'id': 'saved-$number',
          'pet_name': 'Guardado $number',
          'available': true,
          'sex': 'female',
          'age_months': 24,
        });
      }),
      21,
    );
  }
}

class PendingSavedRemovalCommunity extends FakeCommunity {
  final pendingRemoval = Completer<void>();
  int removalCalls = 0;
  @override
  Future<void> favorite(String id, bool saved) async {
    removalCalls++;
    await pendingRemoval.future;
  }
}

class SavedRescuerCommunity extends FakeCommunity {
  bool failPublic = false;
  int savedRescuerReads = 0;
  final publicReads = <String>[];
  @override
  Future<DataPage<SavedEntry>> savedRescuers(int page) async {
    savedRescuerReads++;
    return DataPage([
      SavedEntry({
        'id': 'owner',
        'name': 'Nombre anterior',
        'city': 'Monterrey',
        'region': 'NL',
        'available': true,
      }),
      SavedEntry({
        'id': 'retired',
        'name': 'Nombre privado',
        'available': false,
      }),
    ], 2);
  }

  @override
  Future<Json?> publicProfile(String id) async {
    publicReads.add(id);
    if (failPublic) throw Exception('offline');
    return {
      'id': id,
      'name': 'María R.',
      'city': 'Monterrey',
      'region': 'NL',
      'verified': true,
      'metrics': {'published_cases': 8},
    };
  }
}

void main() {
  Future<ProviderContainer> start(
    WidgetTester tester,
    FakeCommunity repo,
    String path, {
    MeasurementController? measurement,
    ImagePicker? photoPicker,
    bool rescuer = false,
  }) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final identity = FakeIdentityRepository()
      ..user = const Identity('one', 'ana@example.test', verified: true);
    if (rescuer) await identity.setExperience('rescuer');
    final container = ProviderContainer(
      overrides: [
        identityRepositoryProvider.overrideWithValue(identity),
        communityRepositoryProvider.overrideWithValue(repo),
        rescueRepositoryProvider.overrideWithValue(FakeRescue()),
        routerInitialLocationProvider.overrideWithValue(path),
        if (measurement != null)
          measurementControllerProvider.overrideWith((ref) => measurement),
        if (photoPicker != null)
          publicationImagePickerProvider.overrideWithValue(photoPicker),
      ],
    );
    addTearDown(() async {
      container.dispose();
      await identity.changes.close();
    });
    await tester.pumpWidget(
      UncontrolledProviderScope(container: container, child: const DopmiApp()),
    );
    await tester.pumpAndSettle();
    return container;
  }

  Future<void> tap(WidgetTester tester, String label) async {
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text(label).last,
      250,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text(label).last);
    await tester.pumpAndSettle();
  }

  testWidgets('conversation history pages and ignores an obsolete page error', (
    tester,
  ) async {
    final repo = HistoryThreadCommunity()
      ..pendingOlder = Completer<List<Json>>();
    await start(tester, repo, '/messages/thread-one');
    await tester.enterText(find.byType(TextField), 'Borrador pendiente');
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ver mensajes anteriores'));
    await tester.pump();
    expect(repo.cursors, ['message-1']);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    repo.pendingOlder!.completeError(Exception('obsolete page response'));
    await tester.pumpAndSettle();
    expect(find.textContaining('No pudimos completar'), findsNothing);
    repo.pendingOlder = null;
    await tester.tap(find.text('Ver mensajes anteriores'));
    await tester.pumpAndSettle();
    expect(repo.cursors, ['message-1', 'message-1']);
    expect(find.text('Mensaje 0'), findsOneWidget);
    expect(find.text('Mensaje 1'), findsOneWidget);
    expect(find.text('Ver mensajes anteriores'), findsNothing);
    await tester.scrollUntilVisible(
      find.text('Mensaje 40'),
      400,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    expect(find.text('Mensaje 40'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Mensaje 0'),
      -400,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    expect(find.text('Mensaje 0'), findsOneWidget);
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      'Borrador pendiente',
    );
    repo.denyThread = true;
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(find.text('Mensaje 0'), findsNothing);
    expect(find.byType(TextField), findsNothing);
    expect(find.text('Volver a cargar'), findsOneWidget);
    expect(repo.sentIds, isEmpty);
    expect(tester.takeException(), isNull);
  });
  testWidgets('receipt failure keeps history and resume recovers with draft', (
    tester,
  ) async {
    final repo = ReceiptThreadCommunity();
    await start(tester, repo, '/messages/thread-one');
    expect(find.text('Puedes conocer a Luna el domingo.'), findsOneWidget);
    expect(find.textContaining('No pudimos marcar'), findsOneWidget);
    expect(find.text('Volver a cargar'), findsNothing);
    await tester.enterText(find.byType(TextField), 'Nos vemos el domingo');
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    repo.failReceipt = false;
    repo.resumed = true;
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(repo.reads, 2);
    expect(find.textContaining('No pudimos marcar'), findsNothing);
    expect(find.text('Puedes conocer a Luna el domingo.'), findsOneWidget);
    expect(find.text('Te esperamos a las diez.'), findsOneWidget);
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      'Nos vemos el domingo',
    );
    expect(repo.sentIds, isEmpty);
    expect(tester.takeException(), isNull);
  });
  testWidgets('chat detail keyboard navigation keeps the unsent draft', (
    tester,
  ) async {
    final repo = DetailThreadCommunity();
    await start(tester, repo, '/messages/thread-one');
    expect(find.text('Patricia V.'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'Quiero conocer a Luna');
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pumpAndSettle();
    expect(repo.openedPosts, isEmpty);
    final link = find.byKey(const ValueKey('chat-detail-link'));
    expect(
      find.descendant(
        of: link,
        matching: find.byKey(const ValueKey('reference-keyboard-outline')),
      ),
      findsOneWidget,
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(repo.openedPosts, ['post']);
    expect(find.text('Quiero saber más'), findsOneWidget);
    await tester.tap(find.byTooltip('Volver'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      'Quiero conocer a Luna',
    );
    expect(repo.sentIds, isEmpty);
    expect(tester.takeException(), isNull);
  });
  for (final rescuer in [false, true]) {
    testWidgets(
      'conversation composer palette and keyboard; rescuer=$rescuer',
      (tester) async {
        await start(
          tester,
          FakeCommunity(),
          '/messages/thread-one',
          rescuer: rescuer,
        );
        final field = tester.widget<TextField>(find.byType(TextField));
        final border = field.decoration!.enabledBorder! as OutlineInputBorder;
        expect(
          border.borderSide.color,
          rescuer ? const Color(0xffe3e4ed) : const Color(0xffe6e2dd),
        );
        expect(
          field.style!.color,
          rescuer ? const Color(0xff151423) : const Color(0xff46281d),
        );
        expect(
          field.decoration!.hintStyle!.color,
          rescuer ? const Color(0xff4f4e5c) : const Color(0xff7a655c),
        );
        tester.view.viewInsets = const FakeViewPadding(bottom: 300);
        addTearDown(tester.view.resetViewInsets);
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField), 'Hola');
        await tester.pumpAndSettle();
        expect(
          tester.getBottomRight(find.byTooltip('Enviar mensaje')).dy,
          lessThanOrEqualTo(544),
        );
        expect(tester.takeException(), isNull);
      },
    );
  }
  testWidgets(
    'catalog opens approved detail and persists a favorite at narrow width',
    (tester) async {
      final repo = FakeCommunity();
      await start(tester, repo, '/adoptions');
      await tester.tap(find.text('Luna'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Guardar'));
      await tester.pumpAndSettle();
      expect(repo.post.saved, true);
      expect(find.byTooltip('Guardada'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'detail observation excludes discovery cards and does not repeat after a favorite refresh',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final measurement = MeasurementController(
        await SharedPreferences.getInstance(),
        'test',
        CommunityAnalyticsSpy(),
        CommunityDiagnosticsSpy(),
      );
      await measurement.owner('one');
      await measurement.setAnalytics(true);
      final repo = FakeCommunity();
      await start(tester, repo, '/adoptions', measurement: measurement);
      expect(repo.detailViews, isEmpty);
      await tester.tap(find.text('Luna'));
      await tester.pumpAndSettle();
      expect(repo.detailViews, ['post']);
      await tester.tap(find.byTooltip('Guardar'));
      await tester.pumpAndSettle();
      expect(repo.detailViews, ['post']);
    },
  );

  for (final ownerView in [false, true]) {
    testWidgets(
      'detail observation ${ownerView ? 'skips the owner' : 'counts with optional analytics off'}',
      (tester) async {
        SharedPreferences.setMockInitialValues({});
        final measurement = MeasurementController(
          await SharedPreferences.getInstance(),
          'test',
          CommunityAnalyticsSpy(),
          CommunityDiagnosticsSpy(),
        );
        await measurement.owner('one');
        if (ownerView) await measurement.setAnalytics(true);
        final repo = FakeCommunity();
        if (ownerView) {
          repo.post = Adoption({...repo.post.data, 'owner_id': 'one'});
        }
        await start(tester, repo, '/adoptions/post', measurement: measurement);
        expect(find.text('Luna'), findsOneWidget);
        expect(repo.detailViews, ownerView ? isEmpty : ['post']);
      },
    );
  }
  testWidgets(
    'detail activity remains counted once while optional analytics changes',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final measurement = MeasurementController(
        await SharedPreferences.getInstance(),
        'test',
        CommunityAnalyticsSpy(),
        CommunityDiagnosticsSpy(),
      );
      await measurement.owner('one');
      final repo = FakeCommunity();
      await start(tester, repo, '/adoptions/post', measurement: measurement);
      expect(repo.detailViews, ['post']);
      await measurement.setAnalytics(true);
      await tester.pumpAndSettle();
      expect(repo.detailViews, ['post']);
      await measurement.setAnalytics(false);
      await tester.pumpAndSettle();
      expect(repo.detailViews, ['post']);
      await measurement.setAnalytics(true);
      await tester.pumpAndSettle();
      expect(repo.detailViews, ['post']);
    },
  );
  testWidgets(
    'match favorite contact can be cancelled without starting a thread',
    (tester) async {
      final repo = FakeCommunity();
      repo.savedItems = [
        SavedEntry({...repo.post.data, 'pet_name': 'Zelda', 'available': true}),
      ];
      await start(tester, repo, '/messages');
      expect(find.text('Mis favoritos'), findsOneWidget);
      expect(find.text('Zelda'), findsOneWidget);
      await tester.tap(find.byTooltip('Escribir sobre Zelda'));
      await tester.pumpAndSettle();
      expect(find.text('Conectar con Zelda'), findsOneWidget);
      expect(find.text('Conectar con la mascota'), findsNothing);
      expect(find.text('Sí, contactar rescatista'), findsOneWidget);
      await tester.tap(find.text('Todavía no'));
      await tester.pumpAndSettle();
      expect(find.text('Chats'), findsOneWidget);
      expect(find.text('Sí, contactar rescatista'), findsNothing);
    },
  );
  testWidgets('match rail drag scrolls without opening a pet or contact', (
    tester,
  ) async {
    final repo = PagedMatchCommunity();
    final container = await start(tester, repo, '/messages');
    final rail = find.byWidgetPredicate(
      (widget) =>
          widget is Scrollable && widget.axisDirection == AxisDirection.right,
    );
    expect(rail, findsOneWidget);
    final position = tester.state<ScrollableState>(rail).position;
    await tester.drag(rail, const Offset(-220, 0));
    await tester.pumpAndSettle();
    expect(position.pixels, greaterThan(0));
    expect(container.read(routerProvider).state.uri.path, '/messages');
    expect(find.text('Sí, contactar rescatista'), findsNothing);
    expect(find.text('Chats'), findsOneWidget);
    final list = tester.widget<ListView>(find.byType(ListView).first);
    expect(list.padding, const EdgeInsets.fromLTRB(18, 16, 18, 188));
    expect(tester.takeException(), isNull);
  });
  testWidgets('system back from a chat preserves the match list scroll', (
    tester,
  ) async {
    final repo = FakeCommunity()
      ..threadItems = List.generate(
        20,
        (index) => {
          'id': 'thread-$index',
          'pet_name': 'Mascota $index',
          'participant_name': 'Rescatista',
          'last_message': 'Vista $index',
          'unread_count': 0,
          'status': 'active',
        },
      );
    final container = await start(tester, repo, '/messages');
    await tester.scrollUntilVisible(
      find.text('Vista 12'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await Scrollable.ensureVisible(
      tester.element(find.text('Vista 12')),
      alignment: .3,
    );
    await tester.pumpAndSettle();
    final position = tester
        .state<ScrollableState>(find.byType(Scrollable).first)
        .position;
    final offset = position.pixels;
    expect(offset, greaterThan(0));
    await tester.tap(find.text('Vista 12'));
    await tester.pumpAndSettle();
    expect(
      container.read(routerProvider).state.uri.path,
      '/messages/thread-12',
    );
    await tester.enterText(find.byType(TextField), 'Borrador sin enviar');
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(container.read(routerProvider).state.uri.path, '/messages');
    final restored = tester
        .state<ScrollableState>(find.byType(Scrollable).first)
        .position;
    expect(identical(restored, position), isTrue);
    expect(restored.pixels, offset);
    expect(find.text('Vista 12').hitTestable(), findsOneWidget);
    expect(repo.sentIds, isEmpty);
    expect(tester.takeException(), isNull);
  });
  testWidgets('match rows show real unread counts and closed status', (
    tester,
  ) async {
    final repo = FakeCommunity()
      ..threadItems = [
        {
          'id': 'one',
          'post_id': 'post',
          'pet_name': 'Luna',
          'participant_name': 'Ana',
          'last_message': 'Hola Luna',
          'unread_count': 3,
          'status': 'active',
          'updated_at': '2026-09-30T18:30:00Z',
        },
        {
          'id': 'two',
          'pet_name': 'Milo',
          'participant_name': 'Patricia',
          'last_message': 'Old preview',
          'unread_count': 0,
          'status': 'closed',
        },
      ];
    await start(tester, repo, '/messages');
    expect(find.text('Hola Luna'), findsOneWidget);
    expect(find.text('3'), findsOneWidget);
    expect(find.text('Conversación cerrada'), findsOneWidget);
    expect(find.text('Old preview'), findsNothing);
    expect(find.textContaining('null'), findsNothing);
  });
  testWidgets(
    'all match favorites load beyond first page and sort the complete list',
    (tester) async {
      final semantics = tester.ensureSemantics();
      try {
        final repo = PagedMatchCommunity();
        await start(tester, repo, '/messages');
        await tester.tap(find.text('Ver más'));
        await tester.pumpAndSettle();
        expect(repo.pages, contains(2));
        expect(find.text('Chats'), findsNothing);
        expect(
          tester
              .getSize(
                find
                    .ancestor(
                      of: find.byTooltip('Volver a Mis match'),
                      matching: find.byType(IconButton),
                    )
                    .first,
              )
              .shortestSide,
          greaterThanOrEqualTo(48),
        );
        expect(
          tester.getSize(find.byKey(const ValueKey('match-sort'))).height,
          greaterThanOrEqualTo(48),
        );
        expect(find.bySemanticsLabel('Ordenar Más recientes'), findsOneWidget);
        await tester.tap(find.byKey(const ValueKey('match-sort')));
        await tester.pumpAndSettle();
        expect(find.text('Más antiguos'), findsOneWidget);
        expect(find.bySemanticsLabel('Ordenar Más antiguos'), findsOneWidget);
        expect(
          tester.getTopLeft(find.text('Mascota 20')).dy,
          lessThan(tester.getTopLeft(find.text('Mascota 0')).dy),
        );
        await tester.tap(find.byTooltip('Volver a Mis match'));
        await tester.pumpAndSettle();
        expect(find.text('Chats'), findsOneWidget);
        await tester.tap(find.text('Ver más'));
        await tester.pumpAndSettle();
        expect(find.text('Más antiguos'), findsOneWidget);
      } finally {
        semantics.dispose();
      }
    },
  );
  testWidgets(
    'system back from full favorites returns to match instead of leaving the app',
    (tester) async {
      final repo = PagedMatchCommunity();
      await start(tester, repo, '/messages');
      await tester.tap(find.text('Ver más'));
      await tester.pumpAndSettle();
      expect(find.text('Chats'), findsNothing);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Mis match'), findsOneWidget);
      expect(find.text('Chats'), findsOneWidget);
      expect(find.byKey(const ValueKey('match-sort')), findsNothing);
    },
  );
  testWidgets('enlarged empty saved CTA scrolls, cancels and opens adoption', (
    tester,
  ) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final repo = FakeCommunity()..savedItems = [];
    final container = await start(tester, repo, '/saved');
    tester.view.physicalSize = const Size(320, 640);
    await tester.pumpAndSettle();
    final button = find.widgetWithText(FilledButton, 'Ir a Adoptar');
    await tester.ensureVisible(button);
    await tester.pumpAndSettle();
    expect(button.hitTestable(), findsOneWidget);
    final position = tester
        .state<ScrollableState>(find.byType(Scrollable).first)
        .position;
    expect(position.pixels, greaterThan(0));
    final offset = position.pixels;
    final held = await tester.startGesture(tester.getCenter(button));
    await tester.pump(const Duration(milliseconds: 150));
    expect(container.read(routerProvider).state.uri.path, '/saved');
    await held.cancel();
    await tester.pumpAndSettle();
    expect(container.read(routerProvider).state.uri.path, '/saved');
    expect(position.pixels, offset);
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(container.read(routerProvider).state.uri.path, '/adoptions');
    expect(tester.takeException(), isNull);
  });
  testWidgets('empty favorites explores the real adoption feed', (
    tester,
  ) async {
    final repo = FakeCommunity()..savedItems = [];
    await start(tester, repo, '/messages');
    expect(
      find.text('Es tiempo de compartir una nueva aventura'),
      findsOneWidget,
    );
    expect(find.text('Ver más'), findsNothing);
    await tester.tap(find.text('Explorar'));
    await tester.pumpAndSettle();
    expect(find.text('Perros'), findsOneWidget);
    expect(find.byTooltip('Pasar'), findsOneWidget);
  });
  testWidgets(
    'chat composer remains above the keyboard and empty send is disabled',
    (tester) async {
      final repo = FakeCommunity();
      await start(tester, repo, '/messages/thread-one');
      expect(
        tester
            .widget<IconButton>(
              find.byWidgetPredicate(
                (widget) =>
                    widget is IconButton && widget.tooltip == 'Enviar mensaje',
              ),
            )
            .onPressed,
        isNull,
      );
      tester.view.viewInsets = const FakeViewPadding(bottom: 300);
      addTearDown(tester.view.resetViewInsets);
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Hola');
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<IconButton>(
              find.byWidgetPredicate(
                (widget) =>
                    widget is IconButton && widget.tooltip == 'Enviar mensaje',
              ),
            )
            .onPressed,
        isNotNull,
      );
      expect(
        tester.getBottomRight(find.byTooltip('Enviar mensaje')).dy,
        lessThanOrEqualTo(544),
      );
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets('failed detail favorite rolls the optimistic state back', (
    tester,
  ) async {
    final repo = FakeCommunity()..failFavorite = true;
    await start(tester, repo, '/adoptions/post');
    await tester.tap(find.byTooltip('Guardar'));
    await tester.pumpAndSettle();
    expect(repo.post.saved, false);
    expect(find.byTooltip('Guardar'), findsOneWidget);
    expect(find.textContaining('No pudimos completar'), findsOneWidget);
  });
  testWidgets('contact asks for confirmation before opening the thread', (
    tester,
  ) async {
    final repo = FakeCommunity();
    await start(tester, repo, '/adoptions/post');
    await tap(tester, 'Quiero saber más');
    expect(find.text('Conectar con Luna'), findsOneWidget);
    await tester.tap(find.text('Sí, contactar rescatista'));
    await tester.pumpAndSettle();
    expect(find.text('Luna'), findsOneWidget);
  });
  testWidgets(
    'legacy saved rescuer link shows pets without reading private saves',
    (tester) async {
      final repo = SavedRescuerCommunity();
      await start(tester, repo, '/saved?kind=rescuer');
      expect(find.text('Mis mascotas'), findsOneWidget);
      expect(find.text('Rescatistas guardados'), findsNothing);
      expect(repo.publicReads, isEmpty);
      expect(repo.savedRescuerReads, 0);
      await tester.tap(find.byTooltip('Tipos de guardados'));
      await tester.pumpAndSettle();
      expect(find.text('Rescatistas'), findsNothing);
      expect(find.text('Adopción'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'saved removal is single flight and an old category failure cannot replace the new list',
    (tester) async {
      final repo = PendingSavedRemovalCommunity();
      await start(tester, repo, '/saved');
      final button = find.byWidgetPredicate(
        (widget) =>
            widget is IconButton && widget.tooltip == 'Quitar de guardados',
      );
      final action = tester.widget<IconButton>(button).onPressed!;
      action();
      action();
      await tester.pump();
      expect(repo.removalCalls, 1);
      expect(tester.widget<IconButton>(button).onPressed, isNull);
      await tester.tap(find.byTooltip('Tipos de guardados'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Donación'));
      await tester.pumpAndSettle();
      repo.pendingRemoval.completeError(Exception('offline'));
      await tester.pumpAndSettle();
      expect(find.text('Casos guardados'), findsOneWidget);
      expect(
        find.text('Guarda un caso desde Apoyar para encontrarlo aquí.'),
        findsOneWidget,
      );
      expect(find.text(communityError(Exception('offline'))), findsNothing);
      expect(repo.removalCalls, 1);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'saved list reaches its second page and returns with large text',
    (tester) async {
      final repo = PagedSavedCommunity();
      await start(tester, repo, '/saved');
      tester.view.physicalSize = const Size(320, 640);
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byTooltip('Página siguiente'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Página siguiente'));
      await tester.pumpAndSettle();
      expect(find.text('Guardado 21'), findsOneWidget);
      expect(find.text('Guardado 1'), findsNothing);
      await tester.ensureVisible(find.byTooltip('Página anterior'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Página anterior'));
      await tester.pumpAndSettle();
      expect(find.text('Guardado 1'), findsOneWidget);
      expect(find.text('Guardado 21'), findsNothing);
      expect(repo.pages, [1, 2, 1]);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets('saved experience separates adoption and donation', (
    tester,
  ) async {
    final repo = FakeCommunity();
    await start(tester, repo, '/saved');
    expect(find.text('Luna'), findsOneWidget);
    expect(find.text('Mis mascotas'), findsOneWidget);
    await tester.tap(find.byTooltip('Tipos de guardados'));
    await tester.pumpAndSettle();
    expect(find.text('Adopción'), findsOneWidget);
    expect(find.text('Donación'), findsOneWidget);
    await tester.tap(find.text('Donación'));
    await tester.pumpAndSettle();
    expect(
      find.text('Guarda un caso desde Apoyar para encontrarlo aquí.'),
      findsOneWidget,
    );
  });
  testWidgets('failed saved removal keeps the item and remains retryable', (
    tester,
  ) async {
    final repo = FakeCommunity()..failFavorite = true;
    await start(tester, repo, '/saved');
    await tester.tap(find.byTooltip('Quitar de guardados'));
    await tester.pumpAndSettle();
    expect(find.text('Luna'), findsOneWidget);
    expect(find.text(communityError(Exception('offline'))), findsOneWidget);
    expect(
      tester
          .widget<IconButton>(
            find.byWidgetPredicate(
              (widget) =>
                  widget is IconButton &&
                  widget.tooltip == 'Quitar de guardados',
            ),
          )
          .onPressed,
      isNotNull,
    );
    expect(tester.takeException(), isNull);
  });
  testWidgets(
    'public rescuer hides saving while preserving reports and contextual contact',
    (tester) async {
      final repo = FakeCommunity();
      await start(tester, repo, '/people/owner');
      expect(find.text('Guardar'), findsNothing);
      expect(find.text('Guardado'), findsNothing);
      await tester.ensureVisible(find.text('Reportar perfil'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Reportar perfil'));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Enviar reporte'),
            )
            .onPressed,
        isNull,
      );
      await tester.enterText(
        find.byType(TextField),
        'Datos del perfil incorrectos',
      );
      await tester.pump();
      await tester.tap(find.text('Enviar reporte'));
      await tester.pumpAndSettle();
      expect(repo.reported?['reason'], 'other');
      expect(repo.reported?['details'], 'Datos del perfil incorrectos');
      expect(repo.reported?['type'], 'rescuer');
      expect(find.text('Recibimos tu reporte para revisión.'), findsOneWidget);
      await tester.pump(const Duration(seconds: 4));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Apoyo'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Apoyo'));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('public-case-case-one')),
        findsOneWidget,
      );
      await tester.ensureVisible(find.text('Enviar mensaje'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Enviar mensaje'));
      await tester.pumpAndSettle();
      expect(find.text('¿Enviar mensaje?'), findsOneWidget);
      expect(
        find.text('Abriremos una conversación sobre Luna.'),
        findsOneWidget,
      );
      await tester.tap(find.text('Ahora no'));
      await tester.pumpAndSettle();
      expect(find.text('Refugio Luna'), findsOneWidget);
    },
  );
  testWidgets('personal impact only renders allocated cases and updates', (
    tester,
  ) async {
    final repo = FakeCommunity();
    await start(tester, repo, '/impact');
    expect(find.text('Choco'), findsOneWidget);
    expect(find.text('\$92.00 MXN'), findsOneWidget);
    expect(find.text('Asignados de tus aportaciones'), findsOneWidget);
    expect(find.text('Choco volvió a comer.'), findsOneWidget);
  });
  testWidgets('swipe buttons pass and persist likes without double actions', (
    tester,
  ) async {
    final repo = FakeCommunity();
    await start(tester, repo, '/adoptions');
    expect(find.text('Luna'), findsOneWidget);
    await tester.tap(find.byTooltip('Me gusta').hitTestable());
    await tester.pumpAndSettle();
    expect(repo.post.saved, true);
    expect(
      find.text('Nuestra manada llegó hasta aquí por ahora'),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });
  testWidgets('swipe contact records analytics only after the thread exists', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final analytics = CommunityAnalyticsSpy();
    final measurement = MeasurementController(
      await SharedPreferences.getInstance(),
      'test',
      analytics,
      CommunityDiagnosticsSpy(),
    );
    await measurement.owner('one');
    await measurement.setAnalytics(true);
    await start(
      tester,
      FakeCommunity(),
      '/adoptions',
      measurement: measurement,
    );
    await tester.ensureVisible(find.byTooltip('Ver detalle de la mascota'));
    await tester.tap(find.byTooltip('Ver detalle de la mascota'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Quiero saber más'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Quiero saber más'));
    await tester.pumpAndSettle();
    expect(analytics.events, isEmpty);
    await tester.tap(find.text('Sí, contactar rescatista'));
    await tester.pumpAndSettle();
    expect(analytics.events, ['contact_started']);
    expect(find.text('Luna'), findsOneWidget);
  });
  testWidgets('an eligible support card appears after two adoptions', (
    tester,
  ) async {
    final repo = FakeCommunity();
    repo.discoveryItems = [
      repo.post,
      Adoption({...repo.post.data, 'id': 'second', 'pet_name': 'Milo'}),
    ];
    repo.supportItems = [
      SupportOpportunity({
        'case_id': 'case-one',
        'expense_id': 'expense-one',
        'pet_name': 'Choco',
        'expense_title': 'Tratamiento',
        'reimbursable_cents': 10000,
        'funded_cents': 2500,
      }),
    ];
    await start(tester, repo, '/adoptions');
    await tester.tap(find.byTooltip('Pasar').hitTestable());
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Pasar').hitTestable());
    await tester.pumpAndSettle();
    expect(find.text('Choco'), findsOneWidget);
    final semantics = tester.ensureSemantics();
    expect(find.bySemanticsLabel(RegExp('25 % cubierto')), findsOneWidget);
    expect(find.text(r'$25 de $100'), findsOneWidget);
    expect(find.text('Apoya con sus necesidades'), findsOneWidget);
    await tester.drag(find.text('Choco'), const Offset(40, 0));
    await tester.pumpAndSettle();
    expect(find.text('Choco'), findsOneWidget);
    await tester.tap(find.text('Apoya con sus necesidades'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Choco necesita recuperarse'), findsOneWidget);
    final context = tester.element(
      find.textContaining('Choco necesita recuperarse'),
    );
    Navigator.of(context).pop();
    await tester.pumpAndSettle();
    expect(find.text('Apoya con sus necesidades'), findsOneWidget);
    await tester.drag(find.text('Choco'), const Offset(150, 0));
    await tester.pumpAndSettle();
    expect(
      find.text('Nuestra manada llegó hasta aquí por ahora'),
      findsOneWidget,
    );
    expect(find.text('Confirmar aportación'), findsNothing);
    semantics.dispose();
  });
  testWidgets('short drag returns and long drag passes the current card', (
    tester,
  ) async {
    final repo = FakeCommunity();
    repo.discoveryItems = [
      repo.post,
      Adoption({...repo.post.data, 'id': 'second', 'pet_name': 'Milo'}),
    ];
    await start(tester, repo, '/adoptions');
    await tester.drag(find.text('Luna'), const Offset(-40, 0));
    await tester.pumpAndSettle();
    expect(find.text('Luna'), findsOneWidget);
    await tester.drag(find.text('Luna'), const Offset(-150, 0));
    await tester.pumpAndSettle();
    expect(find.text('Milo'), findsOneWidget);
  });
  testWidgets('failed like remains retryable while the deck advances', (
    tester,
  ) async {
    final repo = FakeCommunity()..failFavorite = true;
    repo.discoveryItems = [
      repo.post,
      Adoption({...repo.post.data, 'id': 'second', 'pet_name': 'Milo'}),
    ];
    await start(tester, repo, '/adoptions');
    await tester.tap(find.byTooltip('Me gusta').hitTestable());
    await tester.pumpAndSettle();
    expect(find.text('Milo'), findsOneWidget);
    expect(
      find.text('No pudimos guardar a Luna. Intenta de nuevo.'),
      findsOneWidget,
    );
    expect(find.text('Volver a intentar'), findsOneWidget);
    expect(repo.post.saved, false);
    repo.failFavorite = false;
    await tester.ensureVisible(find.text('Volver a intentar'));
    await tester.tap(find.text('Volver a intentar'));
    await tester.pumpAndSettle();
    expect(repo.post.saved, true);
    expect(find.text('Milo'), findsOneWidget);
    expect(
      find.text('No pudimos guardar a Luna. Intenta de nuevo.'),
      findsNothing,
    );
  });
  testWidgets('the deck fetches the next page without duplicating cards', (
    tester,
  ) async {
    final repo = FakeCommunity();
    repo.discoveryPages = {
      1: [
        repo.post,
        Adoption({...repo.post.data, 'id': 'second', 'pet_name': 'Milo'}),
      ],
      2: [
        Adoption({...repo.post.data, 'id': 'third', 'pet_name': 'Nina'}),
      ],
    };
    await start(tester, repo, '/adoptions');
    await tester.tap(find.byTooltip('Pasar').hitTestable());
    await tester.pumpAndSettle();
    expect(find.text('Milo'), findsOneWidget);
    await tester.tap(find.byTooltip('Pasar').hitTestable());
    await tester.pumpAndSettle();
    expect(find.text('Nina'), findsOneWidget);
  });
  Future<MeasurementController> publicationMeasurement(
    CommunityAnalyticsSpy analytics, {
    bool consent = true,
  }) async {
    SharedPreferences.setMockInitialValues({});
    final measurement = MeasurementController(
      await SharedPreferences.getInstance(),
      'test',
      analytics,
      CommunityDiagnosticsSpy(),
    );
    await measurement.owner('one');
    if (consent) await measurement.setAnalytics(true);
    return measurement;
  }

  Future<void> openPhotoSourceMenu(WidgetTester tester) async {
    final edit = find.byTooltip('Editar foto de la mascota');
    await tester.ensureVisible(edit);
    await tester.pumpAndSettle();
    await tester.tap(edit);
    await tester.pumpAndSettle();
  }

  testWidgets('initial adoption records main photo outcomes on each retry', (
    tester,
  ) async {
    final repo = MeasuredPublicationCommunity();
    final picker = MeasuredPublicationPicker();
    final analytics = CommunityAnalyticsSpy();
    await start(
      tester,
      repo,
      '/my-adoptions/new',
      measurement: await publicationMeasurement(analytics),
      photoPicker: picker,
    );

    await openPhotoSourceMenu(tester);
    await tester.tap(find.text('Tomar foto'));
    await tester.pumpAndSettle();
    expect(repo.post.photos, isEmpty);

    picker.result = () async => throw PlatformException(
      code: 'photo_access_denied',
      message: 'Private platform details',
    );
    await openPhotoSourceMenu(tester);
    await tester.tap(find.text('Subir desde galería'));
    await tester.pumpAndSettle();
    expect(repo.uploads, 0);

    picker.result = () async => XFile.fromData(Uint8List.fromList([1, 2, 3]));
    repo.failProcessing = true;
    await openPhotoSourceMenu(tester);
    await tester.tap(find.text('Subir desde galería'));
    await tester.pumpAndSettle();
    expect(repo.post.photos, isEmpty);

    repo.failProcessing = false;
    repo.failUpload = true;
    await openPhotoSourceMenu(tester);
    await tester.tap(find.text('Subir desde galería'));
    await tester.pumpAndSettle();
    expect(repo.post.photos, isEmpty);

    repo.failUpload = false;
    await openPhotoSourceMenu(tester);
    await tester.tap(find.text('Subir desde galería'));
    await tester.pumpAndSettle();
    expect(repo.post.photos, hasLength(1));
    expect(analytics.events, [
      'adoption_form_opened',
      'adoption_main_photo_camera',
      'adoption_photo_picker_cancelled',
      'adoption_main_photo_gallery',
      'adoption_photo_picker_denied',
      'adoption_main_photo_gallery',
      'adoption_photo_process_failed',
      'adoption_main_photo_gallery',
      'adoption_photo_upload_failed',
      'adoption_main_photo_gallery',
      'adoption_photo_attached',
    ]);
    expect(tester.takeException(), isNull);
  });

  testWidgets('resumed adoption records each step once and an accepted retry', (
    tester,
  ) async {
    final repo = MeasuredPublicationCommunity();
    final analytics = CommunityAnalyticsSpy();
    await start(
      tester,
      repo,
      '/my-adoptions/post',
      measurement: await publicationMeasurement(analytics),
    );
    await tap(tester, 'Continuar');
    await tester.tap(find.byKey(const ValueKey('publication-header-back')));
    await tester.pumpAndSettle();
    await tap(tester, 'Continuar');
    await tap(tester, 'Ir a vista previa');
    expect(find.text('Valida tu caso'), findsOneWidget);

    repo.failSave = true;
    await tap(tester, 'Enviar a revisión');
    repo.failSave = false;
    repo.failTransition = true;
    await tap(tester, 'Enviar a revisión');
    expect(repo.post.status, 'draft');
    repo.failTransition = false;
    await tap(tester, 'Enviar a revisión');
    expect(repo.post.status, 'submitted');
    expect(analytics.events, [
      'adoption_draft_resumed',
      'adoption_details_reached',
      'adoption_preview_reached',
      'adoption_submit_attempted',
      'adoption_submit_save_failed',
      'adoption_submit_attempted',
      'adoption_submit_transition_failed',
      'adoption_submit_attempted',
      'adoption_submit_accepted',
      'publication_submitted',
    ]);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the adoption form works with analytics disabled', (
    tester,
  ) async {
    final repo = MeasuredPublicationCommunity();
    final picker = MeasuredPublicationPicker();
    final analytics = CommunityAnalyticsSpy();
    final measurement = await publicationMeasurement(analytics, consent: false);
    await start(
      tester,
      repo,
      '/my-adoptions/new',
      measurement: measurement,
      photoPicker: picker,
    );
    await openPhotoSourceMenu(tester);
    await tester.tap(find.text('Tomar foto'));
    await tester.pumpAndSettle();
    expect(picker.sources, [ImageSource.camera]);
    expect(analytics.events, isEmpty);
    await measurement.setAnalytics(true);
    await tester.pumpAndSettle();
    await openPhotoSourceMenu(tester);
    await tester.tap(find.text('Tomar foto'));
    await tester.pumpAndSettle();
    expect(picker.sources, [ImageSource.camera, ImageSource.camera]);
    expect(analytics.events, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('cold adoption form waits for saved consent before measuring', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({'dopmi.test.one.analytics': true});
    final analytics = RestoringPublicationAnalytics();
    final measurement = MeasurementController(
      await SharedPreferences.getInstance(),
      'test',
      analytics,
      CommunityDiagnosticsSpy(),
    );
    await measurement.owner(null);
    final picker = MeasuredPublicationPicker();
    await start(
      tester,
      MeasuredPublicationCommunity(),
      '/my-adoptions/new',
      measurement: measurement,
      photoPicker: picker,
    );
    expect(analytics.events, isEmpty);
    await openPhotoSourceMenu(tester);
    await tester.tap(find.text('Tomar foto'));
    await tester.pumpAndSettle();
    expect(analytics.events, isEmpty);

    analytics.ready.complete();
    await tester.pumpAndSettle();
    expect(analytics.events, ['adoption_form_opened']);
    await openPhotoSourceMenu(tester);
    await tester.tap(find.text('Tomar foto'));
    await tester.pumpAndSettle();
    expect(analytics.events, [
      'adoption_form_opened',
      'adoption_main_photo_camera',
      'adoption_photo_picker_cancelled',
    ]);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a main photo result for an obsolete account emits no outcome', (
    tester,
  ) async {
    final repo = MeasuredPublicationCommunity();
    final pending = Completer<XFile?>();
    final picker = MeasuredPublicationPicker()..result = () => pending.future;
    final analytics = CommunityAnalyticsSpy();
    await start(
      tester,
      repo,
      '/my-adoptions/new',
      measurement: await publicationMeasurement(analytics),
      photoPicker: picker,
    );
    await openPhotoSourceMenu(tester);
    await tester.tap(find.text('Tomar foto'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(picker.sources, [ImageSource.camera]);
    repo.actor = 'two';
    pending.complete(XFile.fromData(Uint8List.fromList([1])));
    await tester.pumpAndSettle();
    expect(repo.uploads, 0);
    expect(analytics.events, [
      'adoption_form_opened',
      'adoption_main_photo_camera',
    ]);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'failed draft save preserves authored content and can be retried',
    (tester) async {
      final repo = PhotoDraftCommunity();
      await start(tester, repo, '/my-adoptions/${repo.post.id}');
      await tester.enterText(
        find.byKey(const ValueKey('publication-field-pet_name')),
        'Mora',
      );
      repo.failSave = true;
      await tap(tester, 'Continuar');
      expect(repo.savedPayload!['pet_name'], 'Mora');
      expect(
        find.text(
          'No pudimos completar la solicitud. Comprueba tu conexión y vuelve a intentar.',
        ),
        findsWidgets,
      );
      repo.failSave = false;
      await tap(tester, 'Continuar');
      expect(repo.post.name, 'Mora');
      expect(repo.post.status, 'draft');
      await tap(tester, 'Ir a vista previa');
      expect(find.text('Valida tu caso'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets('case-linked adoption keeps an independent moderated draft', (
    tester,
  ) async {
    final repo = FakeCommunity();
    await start(tester, repo, '/my-adoptions/new?case=case-one');
    expect(
      find.text(
        'Esta publicación está vinculada a un caso aprobado. Su revisión de adopción es independiente.',
      ),
      findsOneWidget,
    );
    await tap(tester, 'Guardar borrador');
    expect(repo.savedPayload?['rescue_case_id'], 'case-one');
    expect(repo.post.status, 'draft');
    final lastDraft = repo.savedPayload;
    await tap(tester, 'Continuar');
    expect(find.text('Empecemos...'), findsOneWidget);
    expect(find.text('Agrega una foto principal.'), findsOneWidget);
    expect(repo.savedPayload, same(lastDraft));
  });
  testWidgets(
    'ambiguous message response retries with same id and removes private data on logout',
    (tester) async {
      final repo = FakeCommunity();
      final container = await start(tester, repo, '/messages/thread-one');
      await tester.enterText(
        find.byType(TextField),
        'Hola, quiero conocer a Luna.',
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Enviar mensaje'));
      await tester.pumpAndSettle();
      expect(find.text('Reintentar envío'), findsOneWidget);
      await tap(tester, 'Reintentar envío');
      expect(repo.sentIds.length, 2);
      expect(repo.sentIds.toSet().length, 1);
      expect(repo.stored.length, 1);
      expect(find.text('Hola, quiero conocer a Luna.'), findsOneWidget);
      await container.read(identityControllerProvider).logout();
      await tester.pumpAndSettle();
      expect(find.text('Hola, quiero conocer a Luna.'), findsNothing);
      expect(find.text('Bienvenido a DopMi'), findsOneWidget);
    },
  );
  test('photo processing strips location and description while bounding dimensions', () {
    final photo = img.Image(width: 2000, height: 500, numChannels: 3)
      ..clear(img.ColorRgb8(100, 120, 140));
    photo.exif.imageIfd.imageDescription = 'private description';
    photo.exif.gpsIfd.gpsLatitude = 25.6866;
    final input = Uint8List.fromList(img.encodeJpg(photo));
    final output = img.decodeJpg(preparePhoto(input))!;
    expect(output.width, 1600);
    expect(output.height, 400);
    expect(output.exif.imageIfd.imageDescription, isNull);
    expect(output.exif.gpsIfd.gpsLatitude, isNull);
    expect(
      () => preparePhoto(Uint8List.fromList([1, 2, 3])),
      throwsFormatException,
    );
  });
}

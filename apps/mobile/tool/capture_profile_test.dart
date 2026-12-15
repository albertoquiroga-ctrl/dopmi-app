import 'package:dopmi_mobile/features/adoption/location_map_picker.dart';
import 'package:dopmi_mobile/features/profile/monthly_impact_repository.dart';

import '../test/monthly_impact_test.dart' show FakeMonthlyImpact;
import '../test/guardian_registration_screen_test.dart'
    show RegistrationGuardian, registration;

import 'package:dopmi_mobile/features/adoption/community_ui.dart'
    show adoptionPhotoSource, LiveSection;
import 'package:dopmi_mobile/features/rescue/rescue_public_photo.dart';
import 'package:dopmi_mobile/features/rescue/rescue_videos.dart';
import 'package:dopmi_mobile/core/media/photo_store.dart';
import 'package:dopmi_mobile/core/media/photo_runtime.dart';

import 'bccd_home_fixtures.dart';

import 'package:dopmi_mobile/features/rescue/rescuer_funnel.dart';

import 'bccd_cases_fixtures.dart';
import 'bccd_messages_fixtures.dart';

import 'package:dopmi_mobile/features/communication/notification_tile.dart';
import 'package:dopmi_mobile/features/communication/notification_frame.dart';
import 'package:dopmi_mobile/features/communication/notification_activity_repository.dart';
import 'package:dopmi_mobile/features/adoption/publication_frame.dart';

import 'dart:async';
import 'dart:convert';

import '../test/notifications_test.dart' show NotificationCommunity;
import '../test/payment_history_screen_test.dart' as history_fixture;

import 'package:dopmi_mobile/features/communication/match_thread_row.dart';
import 'package:dopmi_mobile/features/rescue/support_home.dart';
import 'package:dopmi_mobile/features/profile/rescuer_profile_activity.dart';
import 'package:dopmi_mobile/features/profile/rescuer_profile_metrics.dart';
import 'package:dopmi_mobile/features/profile/rescuer_verification_card.dart';
import 'package:dopmi_mobile/features/profile/rescuer_settings_details.dart';
import 'package:dopmi_mobile/features/profile/rescuer_settings_verification.dart';
import 'package:dopmi_mobile/features/profile/rescuer_social_section.dart';
import 'package:dopmi_mobile/features/profile/rescuer_profile_access.dart';
import 'package:dopmi_mobile/features/profile/rescuer_profile_repository.dart';
import 'package:dopmi_mobile/features/profile/help_support_dialog.dart';
import 'package:dopmi_mobile/features/profile/rescuer_social_dialog.dart';
import 'package:dopmi_mobile/features/profile/support_repository.dart';

import '../test/rescuer_profile_test.dart' show FakeRescuerProfile;

import 'dart:io';

import 'package:go_router/go_router.dart';

import 'package:shared_preferences/shared_preferences.dart';

import 'fixture_photo_client.dart';

import 'package:dopmi_mobile/app.dart';
import 'package:dopmi_mobile/core/config.dart';
import 'package:dopmi_mobile/features/adoption/community_repository.dart';
import 'package:dopmi_mobile/core/navigation.dart';
import 'package:dopmi_mobile/features/adoption/discovery_screen.dart';
import 'package:dopmi_mobile/features/adoption/discovery_controls.dart';
import 'package:dopmi_mobile/features/store/store_repository.dart';
import 'package:dopmi_mobile/features/store/store_review_repository.dart';

import '../test/store_screen_test.dart' show StoreFake;

import 'package:dopmi_mobile/features/adoption/public_profile_layout.dart';
import 'package:dopmi_mobile/features/identity/identity_controller.dart';
import 'package:dopmi_mobile/features/identity/identity_repository.dart';
import 'package:dopmi_mobile/features/profile/profile_overview.dart';
import 'package:dopmi_mobile/features/profile/rescuer_profile_hero.dart';
import 'package:dopmi_mobile/features/payments/guardian_repository.dart';
import 'package:dopmi_mobile/features/payments/guardian_method_setup.dart';

import '../test/guardian_enrollment_test.dart' show EnrollmentMethodSetup;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';

import '../test/community_test.dart'
    show FakeCommunity, SavedRescuerCommunity, PagedSavedCommunity;
import '../test/fake_identity_repository.dart';
import '../test/fake_account_photo_repository.dart';

import 'package:dopmi_mobile/features/profile/account_photo_repository.dart';

import '../test/rescue_test.dart'
    show
        FakeRescue,
        FakeCaseUpdates,
        StripePendingCaseRescue,
        StripeCasePayments,
        StripeCaseVideos;
import '../test/case_publication_test.dart'
    show DraftCaseRescue, expenseFixture, WizardVideos;
import '../test/expense_field_test.dart'
    show DraftExpenseRescue, SubmittedExpenseRescue;
import '../test/payments_test.dart' show FakePayments;

import 'package:dopmi_mobile/features/payments/payment_repository.dart';
import 'package:dopmi_mobile/features/payments/payment_activity_repository.dart';

import 'package:dopmi_mobile/features/rescue/case_update_repository.dart';
import 'package:dopmi_mobile/features/rescue/owned_case_history.dart';

import 'package:dopmi_mobile/features/rescue/rescue_repository.dart';

import '../test/guardian_history_test.dart' show cycle;
import '../test/guardian_test.dart' show FakeGuardian, activePlan;

import 'package:dopmi_mobile/features/payments/guardian_payment_card.dart';

import 'capture_design_test.dart' show saveCapture;

class MyAdoptionsCaptureCommunity extends FakeCommunity {
  MyAdoptionsCaptureCommunity({required this.empty, required this.fail});
  final bool empty, fail;
  @override
  Future<DataPage<Adoption>> mine(int page) async {
    if (fail) throw Exception('fixture unavailable');
    if (empty) return const DataPage([], 0);
    final items = [
      for (final status in [
        'draft',
        'submitted',
        'changes_requested',
        'published',
      ])
        Adoption({
          ...post.data,
          'id': 'own-$status',
          'owner_id': 'one',
          'pet_name': status == 'draft' ? '' : 'Luna',
          'status': status,
          if (status == 'changes_requested')
            'review_feedback':
                'Agrega una foto clara y confirma los cuidados necesarios.',
        }),
    ];
    return DataPage(items, items.length);
  }
}

class PublicProfileCaptureCommunity extends FakeCommunity {
  PublicProfileCaptureCommunity({this.reference = false});
  final bool reference;
  @override
  Future<String> photoUrl(String path) async => 'https://fixture.invalid/$path';
  @override
  Future<Json?> publicProfile(String id) async => {
    ...?await super.publicProfile(id),
    'verified': true,
    if (reference) ...{
      'name': 'María R.',
      'city': 'Monterrey',
      'region': 'MX',
      'bio': 'Rescata perritos de calle desde 2019. Trabaja con una clínica veterinaria aliada en Monterrey.',
    },
    'instagram_url': 'https://instagram.com/fixture-refugio',
    'facebook_url': 'https://facebook.com/fixture-refugio',
    'metrics': {
      'published_cases': 1,
      'active_donation_cases': 1,
      'active_adoptions': 1,
      'published_donation_cases': 1,
      'published_adoptions': 3,
      'funded_cents': 2500,
      'completed_needs': 0,
      'helped_pets': 3,
      'closed_cases': 0,
    },
  };
}

class PublicProfileStateCaptureCommunity extends PublicProfileCaptureCommunity {
  PublicProfileStateCaptureCommunity(this.state) : super(reference: true);
  String state;
  final requestedProfiles = <String>[];
  final pending = Completer<Json?>();
  Future<void> finishLoading() async {
    state = 'ready';
    pending.complete(await super.publicProfile('owner'));
  }

  @override
  Future<Json?> publicProfile(String id) async {
    requestedProfiles.add(id);
    if (state == 'loading') return pending.future;
    if (state == 'error') throw Exception('fixture unavailable');
    if (state == 'unavailable') return null;
    return super.publicProfile(id);
  }
}

class ReportCaptureCommunity extends PublicProfileCaptureCommunity {
  ReportCaptureCommunity({required this.wait}) : super(reference: true);
  final bool wait;
  final pending = Completer<String>();
  @override
  Future<String> report(
    String type,
    String id,
    String reason,
    String details,
  ) async {
    if (wait) return pending.future;
    throw Exception('fixture network unavailable');
  }
}

class ManagedUpdatesCaptureRepository extends FakeCaseUpdates {
  ManagedUpdatesCaptureRepository({required this.empty, required this.fail});
  final bool empty, fail;
  @override
  Future<List<CaseUpdate>> mine(String caseId) async {
    if (fail) throw Exception('fixture unavailable');
    if (empty) return [];
    return [
      for (final status in [
        'draft',
        'submitted',
        'changes_requested',
        'approved',
      ])
        CaseUpdate({
          'id': 'update-$status',
          'case_id': caseId,
          'body': status == 'draft'
              ? ''
              : 'Luna recibió atención veterinaria y continúa su recuperación.',
          'status': status,
          'version': 1,
          'photos': <String>[],
        }),
    ];
  }
}

class OwnedHistoryCaptureUpdates extends FakeCaseUpdates {
  @override
  Future<List<CaseUpdate>> publicFor(String caseId) async => [
    CaseUpdate({
      'id': 'story-one',
      'case_id': caseId,
      'body': 'Choco recibió atención veterinaria y continúa su recuperación.',
      'photos': ['approved-story-one'],
      'published_at': '2026-09-30T16:00:00Z',
    }),
    CaseUpdate({
      'id': 'story-two',
      'case_id': caseId,
      'body': 'Seguimos los cuidados indicados por el equipo veterinario.',
      'photos': <String>[],
      'published_at': '2026-10-01T16:00:00Z',
    }),
  ];
  @override
  Future<String> photoUrl(String path) async =>
      'https://fixture.example.test/story/$path.png';
}

class SubmittedAdoptionCaptureCommunity extends DetailCaptureCommunity {
  @override
  Future<Adoption> transition(Adoption value, String action) async {
    if (action != 'submit') throw StateError('Unexpected capture action');
    post = Adoption({
      ...value.data,
      'status': 'submitted',
      'version': value.version + 1,
    });
    return post;
  }
}

class PublicationCaptureCommunity extends DetailCaptureCommunity {
  @override
  Future<Json?> publicProfile(String id) async => {
    'id': id,
    'name': 'María Rescatista',
    'verified': true,
  };
}

class CasePublicationCaptureRescue extends DraftCaseRescue {
  CasePublicationCaptureRescue({
    this.withNeeds = false,
    this.nameless = false,
    this.withGrid = false,
  }) {
    if (withNeeds) {
      expenses = [
        RescueRecord({
          ...expenseFixture().data,
          'id': 'expense-vet',
          'public_data': {
            'title': 'Consulta veterinaria',
            'category': 'veterinary',
            'description': 'Consulta y diagnóstico',
            'round_label': '',
          },
          'private_data': {
            ...expenseFixture().privateData,
            'amount_cents': '25000',
          },
        }),
      ];
    }
  }
  final bool withNeeds, nameless, withGrid;
  @override
  Future<Json> detail(String id) async {
    final data = await super.detail(id);
    final record = Json.from(data['record'] as Map);
    record['approximate_latitude'] = 25.69;
    record['approximate_longitude'] = -100.32;
    record['public_data'] = {
      ...Json.from(record['public_data'] as Map),
      'sex': 'female',
      if (nameless) 'pet_name': '',
    };
    if (withGrid) {
      record['files'] = [
        for (var i = 0; i < 6; i++)
          {'role': 'public', 'path': 'one/case-one/photo-$i.jpg'},
      ];
    }
    return {...data, 'record': record};
  }

  @override
  Future<String> fileUrl(String path) async =>
      'https://fixture.test/case-photo.jpg';
}

class OwnedCasesCaptureRescue extends FakeRescue {
  @override
  Future<String> fileUrl(String path) async =>
      'https://fixture.example.test/owned-case.png';

  @override
  Future<DataPage<RescueRecord>> mine(
    String kind,
    int page, {
    String? parent,
  }) async => DataPage([
    for (final status in [
      'approved',
      'draft',
      'submitted',
      'changes_requested',
      'closed',
    ])
      RescueRecord({
        ...caseRecord.data,
        'id': 'fixture-$status',
        'status': status,
        'public_data': {
          'pet_name':
              'Caso de ${{'approved': 'Luna', 'draft': 'Toby', 'submitted': 'Nala', 'changes_requested': 'Milo', 'closed': 'Sol'}[status]}',
          'photos': status == 'approved'
              ? <String>['fixture-owned-photo']
              : <String>[],
          'age': '2 años',
        },
        'feedback': status == 'changes_requested'
            ? 'Adjunta la evidencia solicitada.'
            : '',
      }),
  ], 5);
}

class OwnedCaseDetailCaptureRescue extends FakeRescue {
  OwnedCaseDetailCaptureRescue(this.closed);
  final bool closed;
  @override
  Future<String> fileUrl(String path) async =>
      'https://fixture.example.test/owned/$path.png';
  @override
  Future<Json> detail(String id) async => {
    'record': {
      ...caseRecord.data,
      'id': id,
      'owner_id': 'one',
      'status': closed ? 'closed' : 'approved',
      'public_data': {
        ...caseRecord.publicData,
        'age': '2 años',
        'photos': ['owner-one', 'owner-two'],
      },
    },
    'history': <Json>[],
  };
  @override
  Future<DataPage<RescueRecord>> mine(
    String kind,
    int page, {
    String? parent,
  }) async => kind == 'expense'
      ? DataPage([
          RescueRecord({...expenseRecord.data, 'owner_id': 'one'}),
        ], 1)
      : super.mine(kind, page, parent: parent);
}

class EmptyOwnedCasesCaptureRescue extends FakeRescue {
  @override
  Future<DataPage<RescueRecord>> mine(
    String kind,
    int page, {
    String? parent,
  }) async => DataPage([], 0);
}

class ActivityRowsCaptureRescue extends FakeRescue {
  @override
  Future<Json> dashboard() async => {
    ...await super.dashboard(),
    'recent_activity': [
      for (var n = 0; n < 3; n++)
        {
          'expense_id': 'expense-$n',
          'expense_title': 'Medicamentos',
          'allocated_cents': 3314,
          'transfer_status': n == 1 ? 'transferred' : 'pending',
        },
    ],
  };
}

class EmptyDashboardCaptureRescue extends FakeRescue {
  @override
  Future<Json> dashboard() async => {
    ...await super.dashboard(),
    'pending': <Json>[],
    'recent_activity': <Json>[],
    'unread_messages': 0,
  };
}

class VerificationCaptureRescue extends FakeRescue {
  VerificationCaptureRescue(this.status);
  final String status;
  @override
  Future<Json> dashboard() async => {
    ...await super.dashboard(),
    'verification_status': status,
  };
}

class VerificationStateCaptureRescue extends FakeRescue {
  VerificationStateCaptureRescue(this.status);
  final String status;
  @override
  Future<RescuerSealStatus> rescuerSealStatus() async =>
      RescuerSealStatus.fromJson({
        'status': status == 'draft' ? 'not_started' : status,
        'record_id': status == 'draft' ? null : 'verification-id',
        'verification_method': status == 'draft' ? null : 'documents',
        'missing': <String>[],
        'feedback': '',
      });
  @override
  Future<Json> detail(String id) async {
    final data = await super.detail(id);
    return {
      ...data,
      'record': {
        ...Json.from(data['record']),
        'owner_id': 'one',
        'status': status,
        'files': [
          {'role': 'identity', 'path': 'one/verification-id/identity.pdf'},
          {'role': 'address', 'path': 'one/verification-id/address.pdf'},
        ],
      },
    };
  }
}

class SupportCaptureRescue extends FakeRescue {
  @override
  Future<DataPage<RescueRecord>> catalog(int page, {String? caseId}) async =>
      caseId != null
      ? super.catalog(page, caseId: caseId)
      : DataPage([
          for (final item in [
            ('Luna', 1200, 1800),
            ('Milo', 800, 1200),
            ('Nina', 4500, 9500),
            ('Rocky', 25000, 145000),
          ])
            RescueRecord({
              'id': item.$1,
              'kind': 'case',
              'status': 'approved',
              'target_cents': item.$3,
              'funded_cents': item.$2,
              'public_data': {
                'pet_name': item.$1,
                'photos': ['fixture/approved'],
              },
            }),
        ], 4);
  @override
  Future<String> fileUrl(String path) async =>
      'https://fixture.invalid/approved';
}

class EmptySupportCaptureRescue extends SupportCaptureRescue {
  @override
  Future<DataPage<RescueRecord>> catalog(int page, {String? caseId}) async =>
      DataPage([], 0);
}

class FailedSupportCaptureRescue extends SupportCaptureRescue {
  @override
  Future<DataPage<RescueRecord>> catalog(int page, {String? caseId}) async =>
      throw Exception('offline');
}

class CaseCaptureRescue extends SupportCaptureRescue {
  CaseCaptureRescue({this.planned = false});
  final bool planned;
  @override
  Future<DataPage<RescueRecord>> catalog(int page, {String? caseId}) async =>
      DataPage([
        RescueRecord({
          'id': 'case-one',
          'owner_id': 'rescuer-one',
          'kind': 'case',
          'status': 'approved',
          'target_cents': 250000,
          'funded_cents': 50000,
          'rescuer_name': 'Patricia V.',
          'public_data': {
            'pet_name': 'Rocky',
            if (planned)
              'need_items': [
                {
                  'id': 'reviewed-one',
                  'type': 'medicine',
                  'title': 'Tratamiento revisado',
                  'amount_cents': 12345,
                  'detail': 'Indicado para su recuperación',
                  'urgent': true,
                },
              ],
            'city': 'Monterrey',
            'state': 'MX',
            'story': 'Rocky llegó con heridas y desnutrición. Con tu apoyo cubriremos su cirugía, controles y alimentación mientras se recupera y busca un hogar.',
            'photos': ['fixture/one', 'fixture/two', 'fixture/three'],
          },
        }),
        for (final item in [
          ('Cirugía', 'veterinary', 145000, 25000),
          ('Cita veterinario', 'veterinary', 70000, 20000),
          ('Desparasitante', 'medicine', 25000, 5000),
          ('Croquetas', 'food', 10000, 0),
        ])
          RescueRecord({
            'id': item.$1,
            'kind': 'expense',
            'status': 'approved',
            'parent_id': 'case-one',
            'target_cents': item.$3,
            'funded_cents': item.$4,
            'public_data': {
              'title': item.$1,
              'category': item.$2,
              'photos': <String>[],
            },
          }),
      ], 5);
}

class PrivateFileCaptureRescue extends FakeRescue {
  PrivateFileCaptureRescue({required this.pdf, required this.readFails});
  final bool pdf, readFails;
  final requestedPaths = <String>[];
  String get path => 'one/verification-id/fixture.${pdf ? 'pdf' : 'png'}';
  @override
  Future<Json> detail(String id) async {
    final result = await super.detail(id);
    return {
      ...result,
      'record': {
        ...Json.from(result['record']),
        'owner_id': 'one',
        'files': [
          {'path': path, 'role': 'identity', 'name': 'Archivo de prueba'},
        ],
      },
    };
  }

  @override
  Future<String> fileUrl(String requestedPath) async {
    requestedPaths.add(requestedPath);
    if (requestedPath != path) throw StateError('Unexpected private path');
    if (readFails) throw Exception('fixture unavailable');
    return 'https://fixture.invalid/private-document.${pdf ? 'pdf' : 'png'}';
  }
}

class ConnectCapturePayments extends FakePayments {
  ConnectCapturePayments({required this.ready, required this.readFails});
  final bool ready, readFails;
  @override
  Future<Json> action(String action, [Json payload = const {}]) async {
    if (action != 'connect_status') {
      throw StateError('The capturer only reads Connect status');
    }
    if (readFails) throw Exception('fixture unavailable');
    return {
      'verified': ready,
      'ready': ready,
      'transfers_enabled': ready,
      'payouts_enabled': ready,
      'payouts': ready
          ? [
              {'amount': 431400, 'currency': 'mxn', 'status': 'paid'},
              {'amount': 98000, 'currency': 'mxn', 'status': 'pending'},
            ]
          : [],
    };
  }
}

class ContributionCapturePayments extends FakePayments {
  @override
  Future<Json> funding(String expense) async => {
    'title': 'Cirugía',
    'reimbursable_cents': 145000,
    'funded_cents': 25000,
    'transferred_cents': 0,
    'available_cents': 120000,
    'payable': true,
  };
}

class WaitingContributionCapturePayments extends ContributionCapturePayments {
  final response = Completer<Json>();
  @override
  Future<Json> checkout(String expense, int cents, String key) async =>
      response.future;
}

class HistoryCaptureGuardian extends FakeGuardian {
  HistoryCaptureGuardian({this.empty = false});
  final bool empty;
  @override
  Future<Json> history({Json? cursor}) async => {
    'items': empty
        ? <Json>[]
        : [
            cycle('fixture-cycle-paid', 'assigned'),
            cycle('fixture-cycle-skipped', 'skipped'),
            cycle('fixture-cycle-pending', 'processing'),
          ],
    'next_cursor': null,
  };
}

class HistoryCapturePayments extends FakePayments {
  HistoryCapturePayments({this.empty = false});
  final bool empty;
  @override
  Future<DataPage<Json>> history(int page, {bool received = false}) async {
    if (empty) return const DataPage([], 0);
    final fixture = await fixturePaymentHistory();
    return DataPage([
      for (var i = 0; i < fixture.items.length; i++)
        {
          ...fixture.items[i],
          'id': 'fixture-payment-$i',
          'expense_id': i == 0 ? 'expense-one' : 'fixture-expense-$i',
          if (i == 0) 'expense_title': 'Comida',
          'created_at': '2026-04-${29 - i * 4}T12:00:00Z',
          'processor': 'stripe',
          'transfer_status': 'pending',
        },
    ], fixture.total);
  }
}

class ResultCapturePayments extends ContributionCapturePayments {
  ResultCapturePayments(this.status) {
    this.fail = false;
  }
  final String status;
  @override
  Future<DataPage<Json>> history(int page, {bool received = false}) async =>
      calls.isEmpty
      ? const DataPage([], 0)
      : DataPage([
          {
            'id': 'synthetic-case-contribution',
            'case_id': 'case-one',
            'contribution_scope': 'case',
            'currency': 'mxn',
            'donor_id': 'one',
            'created_at': '2026-10-17T16:00:00Z',
            if (status == 'confirmed') 'processed_at': '2026-10-17T16:01:00Z',
            'platform_fee_cents': ['confirmed', 'refunded'].contains(status)
                ? 200
                : null,
            'stripe_fee_cents': ['confirmed', 'refunded'].contains(status)
                ? 600
                : null,
            'refund_status': status == 'refunded' ? 'refunded' : 'none',
            'refund_cents': status == 'refunded' ? 10000 : 0,
            'case_allocations': [
              if (['confirmed', 'refunded'].contains(status)) ...[
                {
                  'title': 'Consulta aprobada',
                  'allocated_cents': 5000,
                  'reversed_cents': status == 'refunded' ? 5000 : 0,
                },
                {
                  'title': 'Medicamentos aprobados',
                  'allocated_cents': 4200,
                  'reversed_cents': status == 'refunded' ? 4200 : 0,
                },
              ],
            ],
            'idempotency_key': calls.last,
            'payment_status': status,
            'gross_cents': 10000,
            'allocated_cents': ['confirmed', 'refunded'].contains(status)
                ? 9200
                : 0,
            'transfer_status': status == 'refunded'
                ? 'reversed'
                : status == 'confirmed'
                ? 'pending'
                : 'not_started',
          },
        ], 1);
}

Future<DataPage<Json>> fixturePaymentHistory() async => const DataPage([
  {
    'expense_title': 'Max · Comida',
    'payment_status': 'confirmed',
    'gross_cents': 10000,
  },
  {
    'expense_title': 'Luna · Medicina',
    'payment_status': 'confirmed',
    'gross_cents': 12000,
  },
  {
    'expense_title': 'Milo · Tratamiento veterinario',
    'payment_status': 'pending',
    'gross_cents': 2500,
  },
], 3);

const _rescuerReferenceBio =
    'Refugio dedicado al rescate y rehabilitación de animales en situación de calle. Trabajamos con amor y compromiso para darles una segunda oportunidad.';

class RescuerReferenceCaptureCommunity extends FakeCommunity {
  RescuerReferenceCaptureCommunity({this.emptyAdoptions = false});
  final bool emptyAdoptions;
  @override
  Future<DataPage<Adoption>> mine(int page) async => emptyAdoptions
      ? const DataPage([], 0)
      : DataPage([
          for (final sample in const [
            ('luna', 'Luna', 'dog', 'published', 'luna-card.png'),
            ('rocky', 'Rocky', 'dog', 'published', 'rocky.png'),
            ('milo', 'Milo', 'cat', 'draft', 'milo-card.png'),
            ('toby', 'Toby', 'dog', 'submitted', 'toby.png'),
          ])
            Adoption({
              'id': 'capture-${sample.$1}',
              'owner_id': 'one',
              'pet_name': sample.$2,
              'species': sample.$3,
              'status': sample.$4,
              'version': 1,
              'photos': ['capture-owner/${sample.$5}'],
            }),
        ], 4);

  @override
  Future<String> photoUrl(String path) async => 'https://fixture.invalid/$path';

  @override
  Future<Json?> publicProfile(String id) async => {
    'id': id,
    'name': 'María Rescatista',
    'city': 'Ciudad de México',
    'region': 'CDMX',
    'bio': _rescuerReferenceBio,
  };
}

/// Current Home shares the established data fixture, with genuinely empty
/// aggregates for empty/unverified captures. No legacy inline view is restored.
class CurrentHomeCaptureRescue extends BccdHomeCaptureRescue {
  CurrentHomeCaptureRescue({required super.state});
  @override
  Future<RescuerFunnelMetrics> funnel(String period) async {
    if (state != 'empty' && state != 'unverified') return super.funnel(period);
    return RescuerFunnelMetrics.fromJson({
      'period': period,
      'period_start': '2026-10-01T06:00:00Z',
      'period_end': '2026-11-01T06:00:00Z',
      'as_of': '2026-10-27T07:00:00Z',
      'view_tracking_started_at': '2026-10-05T00:00:00Z',
      'adoption': {'views': 0, 'favorites': 0, 'messages': 0, 'adoptions': 0},
      'support': {'donors': 0, 'active': 0, 'completed': 0, 'raised_cents': 0},
    });
  }
}

class RescuerReferenceCaptureRescue extends FakeRescue {
  @override
  Future<Json> dashboard() async => {
    ...await super.dashboard(),
    'case_counts': {'active': 0, 'draft': 0, 'review': 0, 'corrections': 0},
    'financial': {
      'assigned_cents': 0,
      'transferred_cents': 0,
      'in_review_cents': 0,
    },
    'recent_activity': <Json>[],
    'pending': <Json>[],
  };
}

class NotificationSourceCaptureCommunity extends NotificationCommunity {
  @override
  Future<DataPage<Json>> notifications(int page) async {
    final now = DateTime.now();
    return DataPage([
      for (var i = 0; i < 3; i++)
        {
          'id': 'source-notice-$i',
          'kind': ['message', 'rescue', 'review'][i],
          'title': [
            'Nuevo mensaje de Rescatista',
            'Actualización del caso',
            'Nueva mascota en adopción',
          ][i],
          'body': [
            'María te respondió sobre el caso de Luna.',
            'El rescatista subió nueva evidencia del apoyo recibido.',
            'Hay una nueva mascota cerca de tu zona.',
          ][i],
          'created_at': now
              .subtract(i == 0 ? const Duration(minutes: 5) : Duration(days: i))
              .toUtc()
              .toIso8601String(),
          'read_at': i == 2 ? now.toUtc().toIso8601String() : null,
        },
    ], 3);
  }
}

/// Adapt existing offline notification fixtures to the current /notifications
/// repository. Capture scenarios do not exercise opening notification targets.
class CaptureNotificationActivity extends NotificationActivityRepository {
  CaptureNotificationActivity(this.source) : super(FakeRescue().client);
  final CommunityRepository source;

  @override
  Future<DataPage<Json>> page(int page) => source.notifications(page);

  @override
  Future<Json> open(String id) => throw UnsupportedError(
    'Notification targets are outside this visual capture fixture.',
  );
}

class NotificationCountCaptureCommunity extends FakeCommunity {
  @override
  Future<int> unreadNotificationCount() async => 3;
}

class NotificationKindsCaptureCommunity extends NotificationCommunity {
  @override
  Future<DataPage<Json>> notifications(int page) async => DataPage([
    for (final kind in ['message', 'review', 'rescue'])
      {
        'id': 'notice-$kind',
        'kind': kind,
        'title': kind == 'message'
            ? 'Patricia te escribió'
            : kind == 'review'
            ? 'Tu publicación fue revisada'
            : 'Tu caso fue revisado',
        'rescue_id': kind == 'rescue' ? 'case-one' : null,
        'post_id': kind == 'review' ? 'post-one' : null,
        'thread_id': kind == 'message' ? 'thread-one' : null,
        'created_at': '2026-10-02T12:00:00Z',
        'read_at': null,
      },
  ], 3);
}

class DetailCaptureCommunity extends FakeCommunity {
  @override
  Future<String> photoUrl(String path) async => 'https://fixture.invalid/$path';
  @override
  Future<Json?> publicProfile(String id) async => {'verified': true};
}

// Source889's four distinct publications use three existing public image
// assets. This client remains scoped to adoption capture fixtures only.
class AdoptionReferencePhotoClient extends FixturePhotoClient {
  AdoptionReferencePhotoClient(this.photos) : super(photos['rocky.png']!);
  final Map<String, Uint8List> photos;
  @override
  Future<HttpClientRequest> getUrl(Uri url) =>
      FixturePhotoClient(photos[url.pathSegments.last] ?? bytes).getUrl(url);
}

class RescuerInboxCaptureCommunity extends DetailCaptureCommunity {
  @override
  Future<int> unreadNotificationCount() async => 2;
}

class ChatHeaderCaptureCommunity extends DetailCaptureCommunity {
  ChatHeaderCaptureCommunity({this.participant = 'Patricia V.'});
  final String participant;
  @override
  Future<Json> thread(String id) async => {
    'id': id,
    'pet_name': 'Luna',
    'participant_name': participant,
    'post_id': 'post',
    'status': 'active',
  };
}

class ImpactCaptureCommunity extends DetailCaptureCommunity {
  ImpactCaptureCommunity(this.empty);
  final bool empty;
  @override
  Future<List<Json>> personalImpact() async => empty
      ? []
      : [
          {
            'case_id': 'case-one',
            'allocated_cents': 9200,
            'public_data': {
              'pet_name': 'Choco',
              'photos': ['approved-fixture.jpg'],
            },
            'updates': [
              {
                'id': 'approved-update',
                'body': 'Choco volvió a comer. Su avance está publicado por el rescatista.',
                'published_at': '2026-09-30T12:00:00Z',
              },
            ],
          },
        ];
}

bool captureTargetHasFocus(Finder target) {
  final focused = FocusManager.instance.primaryFocus?.context;
  if (focused == null) return false;
  final targets = target.evaluate().toSet();
  if (targets.contains(focused)) return true;
  var found = false;
  (focused as Element).visitAncestorElements((element) {
    if (targets.contains(element)) {
      found = true;
      return false;
    }
    return true;
  });
  return found;
}

Future<void> focusProfileCaptureTarget(
  WidgetTester tester,
  Finder target,
) async {
  expect(target, findsOneWidget);
  for (var i = 0; i < 32 && !captureTargetHasFocus(target); i++) {
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
  }
  expect(captureTargetHasFocus(target), isTrue);
  await Scrollable.ensureVisible(tester.element(target), alignment: .4);
  await tester.pumpAndSettle();
  expect(target.hitTestable(), findsOneWidget);
  expect(tester.getSize(target).width, greaterThanOrEqualTo(48));
  expect(tester.getSize(target).height, greaterThanOrEqualTo(48));
}

void main() {
  testWidgets('capture actual profile/settings/publication screens', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    debugDisableShadows = false;
    addTearDown(() => debugDisableShadows = true);
    tester.view.physicalSize = const Size(377, 852);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetViewInsets);
    for (final family in ['Inter', 'Fraunces', 'MaterialIcons']) {
      final loader = FontLoader(family)
        ..addFont(
          rootBundle.load(
            family == 'MaterialIcons'
                ? 'fonts/MaterialIcons-Regular.otf'
                : 'assets/fonts/$family.ttf',
          ),
        );
      await tester.runAsync(loader.load);
    }
    // Match the reference browser's installed emoji font on Windows captures.
    // Mobile production uses the platform emoji fallback; no system font is bundled.
    if (Platform.isWindows) {
      final emoji = File(
        '${Platform.environment['SystemRoot'] ?? 'C:/Windows'}/Fonts/seguiemj.ttf',
      );
      if (emoji.existsSync()) {
        final loader = FontLoader(
          'Segoe UI Emoji',
        )..addFont(Future.value(ByteData.sublistView(emoji.readAsBytesSync())));
        await tester.runAsync(loader.load);
      }
    }
    const captureOut = String.fromEnvironment(
      'CAPTURE_OUT',
      defaultValue: '../../.tools/design-review',
    );
    final out = Directory(captureOut);
    const integralFilter = String.fromEnvironment('CAPTURE_FILTER');
    final requestedCaptures = integralFilter
        .split(',')
        .map((value) => value.trim())
        .where((value) => value.isNotEmpty)
        .toList();
    for (final filter in requestedCaptures.where(
      (value) => value.startsWith('integral-guardian'),
    )) {
      await captureIntegralGuardian(tester, out, filter);
    }
    if (requestedCaptures.isNotEmpty &&
        requestedCaptures.every(
          (value) => value.startsWith('integral-guardian'),
        )) {
      // Flutter checks painting globals before addTearDown callbacks run.
      // Restore the same invariant as the ordinary capture completion path.
      debugDisableShadows = true;
      return;
    }

    for (final path in [
      for (final name in [
        'logo-paw',
        'empty-pending-heart',
        'icon-star',
        'icon-shield',
        'icon-edit',
        'icon-donation-in',
        'icon-settings',
        'icon-instagram',
        'icon-facebook',
        'icon-bookmark',
        'check-circle',
        'notif-case',
        'notif-pet',
        'icon-messages',
        'rtab-cases',
        'rtab-home',
        'onb-camera',
        'rtab-publish',
        'onb-adopt-heart',
        'icon-user',
        'icon-card',
        'icon-billing',
        'icon-clock',
        'icon-heart',
        'icon-bell',
        'icon-wallet',
        'icon-chat-yellow',
        'icon-doc',
        'icon-help',
        'icon-logout',
        'icon-chevron-right',
        'tab-adoption',
        'tab-donate',
        'intent-rescuer',
        'icon-x-muted',
        'discovery-message',
        'back',
        'location',
        'icon-share',
        'icon-alert-circle',
        'icon-verified',
        'check',
        'payment-card-error',
        'empty-publish-plus',
      ])
        'assets/profile/$name.svg',
      for (final name in [
        'rtab-home',
        'tab-donate',
        'icon-heart',
        'tab-profile',
      ])
        'assets/navigation/$name.svg',
    ]) {
      final asset = SvgAssetLoader(path);
      await tester.runAsync(
        () => svg.cache.putIfAbsent(
          asset.cacheKey(null),
          () => asset.loadBytes(null),
        ),
      );
    }
    await tester.runAsync(() => out.create(recursive: true));
    final fixturePhoto = await tester.runAsync(
      () => File('tool/fixtures/rocky.png').readAsBytes(),
    );
    final adoptionReferencePhotos = await tester.runAsync(
      () async => <String, Uint8List>{
        'rocky.png': fixturePhoto!,
        'nina-card.png': await File('assets/onboarding/nina-card.png')
            .readAsBytes(),
        'milo-card.png': await File('tool/fixtures/milo-card.png')
            .readAsBytes(),
        'publish-sample-pet.jpg': await File(
          'tool/fixtures/publish-sample-pet.jpg',
        ).readAsBytes(),
        'toby.png': await File('assets/onboarding/toby.png').readAsBytes(),
        'luna-card.png': await File('assets/onboarding/luna-card.png')
            .readAsBytes(),
      },
    );
    debugNetworkImageHttpClientProvider = () =>
        FixturePhotoClient(fixturePhoto!);
    addTearDown(() => debugNetworkImageHttpClientProvider = null);
    var captureCount = 0;
    final capturedNames = <String>{};
    var expectedAccountNavigation = 0, actualAccountNavigation = 0;
    var expectedConnectNavigation = 0, actualConnectNavigation = 0;
    var expectedPrivateFileNavigation = 0, actualPrivateFileNavigation = 0;
    var expectedPublicRecovery = 0, actualPublicRecovery = 0;
    for (final spec in [
      ('bccd-home-adoption', '/rescuer'),
      ('bccd-home-evidence', '/rescuer'),
      ('bccd-home-summary-adoption', '/rescuer'),
      ('bccd-home-summary-support', '/rescuer'),
      ('bccd-home-payments', '/rescuer'),
      ('bccd-home-payments-lower', '/rescuer'),
      ('bccd-home-empty', '/rescuer'),
      ('bccd-home-unverified-empty', '/rescuer'),
      ('bccd-home-review', '/rescuer'),
      ('bccd-home-adoption-large', '/rescuer'),
      ('bccd-home-adoption-samsung', '/rescuer'),
      ('bccd-cases-adoption', '/my-cases?program=adoption'),
      ('bccd-cases-adoption-active', '/my-cases?program=adoption'),
      ('bccd-cases-adoption-close', '/my-cases?program=adoption'),
      ('bccd-cases-adoption-close-other', '/my-cases?program=adoption'),
      ('bccd-cases-adoption-archive', '/my-cases?program=adoption'),
      ('bccd-cases-reactivate', '/my-cases?program=adoption'),
      ('bccd-cases-discard', '/my-cases?program=adoption'),
      ('bccd-cases-support-active', '/my-cases?program=support'),
      ('bccd-cases-support-breakdown', '/my-cases?program=support'),
      ('bccd-cases-support-close', '/my-cases?program=support'),
      ('bccd-cases-support-archive', '/my-cases?program=support'),
      ('bccd-cases-filters', '/my-cases?program=adoption'),
      ('bccd-cases-adoption-large', '/my-cases?program=adoption'),
      ('bccd-cases-filters-large', '/my-cases?program=adoption'),
      ('bccd-cases-support-completed', '/my-cases?program=support'),
      ('bccd-cases-adoption-samsung', '/my-cases?program=adoption'),
      ('bccd-messages-all', '/messages'),
      ('bccd-messages-pet', '/messages'),
      ('bccd-messages-pet-unread', '/messages'),
      ('bccd-messages-unread-empty', '/messages'),
      ('bccd-messages-all-large', '/messages'),
      ('bccd-messages-empty', '/messages'),
      ('bccd-messages-all-samsung', '/messages'),
      ('adoption-swipe', '/adoptions'),
      ('adoption-large', '/adoptions'),
      ('adoption-female', '/adoptions'),
      ('adoption-female-large', '/adoptions'),
      ('adoption-display-zoom', '/adoptions'),
      ('adoption-display-zoom-store', '/adoptions'),
      ('adoption-display-zoom-large', '/adoptions'),
      ('adoption-q38-09-large', '/adoptions'),
      ('adoption-q38-09-samsung', '/adoptions'),
      ('adoption-drag', '/adoptions'),
      ('adoption-filters', '/adoptions'),
      ('adoption-filters-large', '/adoptions'),
      ('adoption-contact', '/adoptions'),
      ('adoption-contact-large', '/adoptions'),
      ('adoption-detail', '/adoptions/post'),
      ('adoption-detail-large', '/adoptions/post'),
      ('adoption-detail-bottom', '/adoptions/post'),
      ('adoption-detail-contact', '/adoptions/post'),
      ('adoption-detail-contact-large', '/adoptions/post'),
      ('adoption-empty', '/adoptions'),
      ('adoption-empty-large', '/adoptions'),
      ('adoption-empty-wide-large', '/adoptions'),
      ('adoption-end', '/adoptions'),
      ('match-threads', '/messages'),
      ('match-threads-large', '/messages'),
      ('match-all', '/messages'),
      ('match-all-large', '/messages'),
      ('match-empty', '/messages'),
      ('match-empty-large', '/messages'),
      ('chat-bubbles', '/messages/thread-one'),
      ('chat-bubbles-large', '/messages/thread-one'),
      ('chat-bubbles-rescuer', '/messages/thread-one'),
      ('chat-detail-focus', '/messages/thread-one'),
      ('chat-detail-focus-large', '/messages/thread-one'),
      ('chat-keyboard', '/messages/thread-one'),
      ('chat-keyboard-large', '/messages/thread-one'),
      ('rescuer-home-unverified', '/rescuer'),
      ('rescuer-home-unverified-large', '/rescuer'),
      ('rescuer-home-review', '/rescuer'),
      ('rescuer-home-review-large', '/rescuer'),
      ('rescuer-home-empty', '/rescuer'),
      ('rescuer-home-empty-large', '/rescuer'),
      ('rescuer-home-actions', '/rescuer'),
      ('rescuer-home-actions-large', '/rescuer'),
      ('rescuer-home-evidence', '/rescuer'),
      ('rescuer-home-evidence-large', '/rescuer'),
      ('owned-case-detail', '/rescue/case-one'),
      ('owned-case-detail-back-focus', '/rescue/case-one'),
      ('owned-case-detail-dot-focus', '/rescue/case-one'),
      ('owned-case-detail-dot-focus-large', '/rescue/case-one'),
      ('owned-case-detail-back-focus-large', '/rescue/case-one'),
      ('owned-case-detail-large', '/rescue/case-one'),
      ('owned-case-detail-story', '/rescue/case-one'),
      ('owned-case-detail-story-large', '/rescue/case-one'),
      ('owned-case-detail-history-empty', '/rescue/case-one'),
      ('owned-case-detail-history-empty-large', '/rescue/case-one'),
      ('owned-case-detail-bottom', '/rescue/case-one'),
      ('owned-case-detail-bottom-large', '/rescue/case-one'),
      ('owned-case-detail-closed', '/rescue/case-one'),
      ('owned-case-detail-closed-large', '/rescue/case-one'),
      ('owned-cases', '/my-cases'),
      ('owned-cases-large', '/my-cases'),
      ('owned-cases-empty', '/my-cases'),
      ('owned-cases-empty-large', '/my-cases'),
      ('owned-cases-correction', '/my-cases'),
      ('owned-cases-correction-large', '/my-cases'),
      ('pending-stripe-owned', '/my-cases?program=support'),
      ('pending-stripe-owned-samsung', '/my-cases?program=support'),
      ('pending-stripe-owned-large', '/my-cases?program=support'),
      ('pending-stripe-dialog', '/rescue/case-one'),
      ('pending-stripe-dialog-samsung', '/rescue/case-one'),
      ('pending-stripe-dialog-large', '/rescue/case-one'),
      ('rescuer-home', '/rescuer'),
      ('rescuer-home-large', '/rescuer'),
      ('support-home', '/rescue-cases'),
      ('notifications-reference', '/notifications'),
      ('notifications-source', '/notifications'),
      ('notifications-reference-large', '/notifications'),
      ('notifications-reference-read', '/notifications'),
      ('notifications-reference-kinds', '/notifications'),
      ('notifications-reference-kinds-large', '/notifications'),
      ('notifications-reference-header-focus', '/notifications'),
      ('notifications-reference-header-focus-large', '/notifications'),
      ('support-home-large', '/rescue-cases'),
      ('support-home-empty', '/rescue-cases'),
      ('support-home-empty-large', '/rescue-cases'),
      ('support-home-error', '/rescue-cases'),
      ('support-home-error-large', '/rescue-cases'),
      ('support-home-error-retry', '/rescue-cases'),
      ('support-home-error-retry-large', '/rescue-cases'),
      ('support-home-notification-focus', '/rescue-cases'),
      ('support-home-notification-focus-large', '/rescue-cases'),
      ('support-home-notification-badge', '/rescue-cases'),
      ('support-home-notification-badge-large', '/rescue-cases'),
      ('support-home-case-focus', '/rescue-cases'),
      ('support-home-case-focus-large', '/rescue-cases'),
      ('support-home-guardian-card-focus', '/rescue-cases'),
      ('support-home-reference0962ebe', '/rescue-cases'),
      ('support-home-reference0962ebe-samsung', '/rescue-cases'),
      ('support-home-reference0962ebe-large', '/rescue-cases'),
      ('support-home-guardian-card-motion', '/rescue-cases'),
      ('support-home-guardian-card-focus-large', '/rescue-cases'),
      ('support-home-guardian-dock-focus', '/rescue-cases'),
      ('support-home-guardian-dock-focus-large', '/rescue-cases'),
      ('case-detail', '/rescue-cases/case-one'),
      ('case-detail-photo-focus', '/rescue-cases/case-one'),
      ('case-detail-photo-focus-large', '/rescue-cases/case-one'),
      ('case-detail-story', '/rescue-cases/case-one'),
      ('case-detail-story-large', '/rescue-cases/case-one'),
      ('case-detail-gallery', '/rescue-cases/case-one'),
      ('case-detail-gallery-large', '/rescue-cases/case-one'),
      ('case-detail-amount', '/rescue-cases/case-one'),
      ('case-detail-amount-large', '/rescue-cases/case-one'),
      ('case-detail-planned', '/rescue-cases/case-one'),
      ('case-detail-planned-large', '/rescue-cases/case-one'),
      (
        'contribution-result-confirmed',
        '/contribute-case/case-one?amount_cents=10000',
      ),
      (
        'contribution-result-confirmed-large',
        '/contribute-case/case-one?amount_cents=10000',
      ),
      (
        'contribution-result-pending',
        '/contribute-case/case-one?amount_cents=10000',
      ),
      (
        'contribution-result-canceled',
        '/contribute-case/case-one?amount_cents=10000',
      ),
      (
        'contribution-result-refunded',
        '/contribute-case/case-one?amount_cents=10000',
      ),

      ('contribution-review', '/contribute-case/case-one?amount_cents=10000'),
      (
        'contribution-review-large',
        '/contribute-case/case-one?amount_cents=10000',
      ),
      ('contribution-waiting', '/contribute-case/case-one?amount_cents=10000'),
      (
        'contribution-waiting-large',
        '/contribute-case/case-one?amount_cents=10000',
      ),
      ('payment-methods', '/settings/payment-methods'),
      ('payment-methods-large', '/settings/payment-methods'),
      ('payment-methods-inactive', '/settings/payment-methods'),
      ('payment-methods-cards', '/settings/payment-methods'),
      ('payment-methods-cards-canceled', '/settings/payment-methods'),
      ('payment-methods-cards-canceled-large', '/settings/payment-methods'),
      ('payment-methods-cards-canceled-waiting', '/settings/payment-methods'),
      (
        'payment-methods-cards-canceled-waiting-large',
        '/settings/payment-methods',
      ),
      (
        'payment-methods-cards-canceled-waiting-footer-large',
        '/settings/payment-methods',
      ),
      (
        'payment-methods-cards-independent-default-confirm',
        '/settings/payment-methods',
      ),
      (
        'payment-methods-cards-independent-default-confirm-large',
        '/settings/payment-methods',
      ),
      (
        'payment-methods-cards-independent-remove-confirm',
        '/settings/payment-methods',
      ),
      (
        'payment-methods-cards-independent-remove-confirm-large',
        '/settings/payment-methods',
      ),
      ('payment-methods-cards-add-confirm', '/settings/payment-methods'),
      ('payment-methods-cards-add-confirm-large', '/settings/payment-methods'),
      ('payment-methods-cards-added-toast', '/settings/payment-methods'),
      ('payment-methods-cards-added-toast-large', '/settings/payment-methods'),

      ('payment-methods-cards-large', '/settings/payment-methods'),
      ('payment-methods-cards-default-toast', '/settings/payment-methods'),
      (
        'payment-methods-cards-default-toast-large',
        '/settings/payment-methods',
      ),
      ('payment-methods-cards-remove-confirm', '/settings/payment-methods'),
      (
        'payment-methods-cards-remove-confirm-large',
        '/settings/payment-methods',
      ),
      ('guardian-billing-amount', '/guardian'),
      ('guardian-billing-amount-minimum20', '/guardian'),
      ('guardian-billing-amount-minimum20-samsung', '/guardian'),
      ('guardian-billing-amount-minimum20-large', '/guardian'),
      ('guardian-billing-amount-large', '/guardian'),
      ('guardian-billing-amount-tile-large', '/guardian'),
      ('guardian-billing-cancel', '/guardian'),
      ('guardian-billing-cancel-large', '/guardian'),
      ('guardian-billing-history-large', '/guardian'),
      ('guardian-billing-receipt', '/guardian'),
      ('guardian-billing-inactive', '/guardian'),
      ('guardian-billing-inactive-large', '/guardian'),
      ('impact-feed', '/impact?history=1'),
      ('impact-feed-large', '/impact?history=1'),
      ('impact-feed-empty', '/impact?history=1'),
      ('impact-feed-empty-large', '/impact?history=1'),
      ('impact-entry', '/impact'),
      ('impact-entry-large', '/impact'),
      ('guardian-promotion', '/impact/guardian'),
      ('guardian-promotion-large', '/impact/guardian'),
      ('guardian-promotion-controls-large', '/impact/guardian'),
      ('guardian-promotion-join-large', '/impact/guardian'),
      ('guardian-promotion-second', '/impact/guardian'),
      ('guardian-promotion-reports', '/impact/guardian'),
      ('guardian-billing-enrollment', '/guardian'),
      ('guardian-billing-enrollment-large', '/guardian'),
      ('guardian-billing-enrollment-custom', '/guardian'),
      ('guardian-billing-enrollment-custom-minimum20', '/guardian'),
      ('guardian-billing-enrollment-custom-minimum20-samsung', '/guardian'),
      ('guardian-billing-enrollment-custom-minimum20-large', '/guardian'),
      ('guardian-billing-enrollment-custom-large', '/guardian'),
      ('guardian-billing-enrollment-confirmation', '/guardian'),
      ('guardian-billing-enrollment-confirmation-large', '/guardian'),
      ('guardian-billing-active', '/guardian'),
      ('guardian-billing-active-large', '/guardian'),
      ('guardian-activation-success', '/guardian'),
      ('guardian-activation-success-large', '/guardian'),
      ('guardian-activation-failed', '/guardian'),
      ('guardian-activation-failed-large', '/guardian'),
      ('saved-adoptions', '/saved'),
      ('saved-adoptions-held', '/saved'),
      ('saved-adoptions-large', '/saved'),
      ('saved-adoptions-empty', '/saved'),
      ('saved-adoptions-empty-large', '/saved'),
      ('saved-rescuers-empty', '/saved?kind=rescuer'),
      ('saved-rescuers-empty-large', '/saved?kind=rescuer'),
      ('saved-rescuers', '/saved?kind=rescuer'),
      ('saved-rescuers-large', '/saved?kind=rescuer'),
      ('saved-pagination-large', '/saved'),
      ('saved-pagination-second-large', '/saved'),
      ('basic-info', '/basic-info'),
      ('basic-info-validation', '/basic-info'),
      ('basic-info-large', '/basic-info'),
      ('basic-info-keyboard-large', '/basic-info'),
      ('basic-info-saved', '/basic-info'),
      ('basic-info-saved-large', '/basic-info'),
      ('legal-terms', '/terms'),
      ('legal-terms-large', '/terms'),
      ('legal-privacy', '/privacy-notice'),
      ('legal-privacy-large', '/privacy-notice'),
      ('help-center', '/help'),
      ('help-center-large', '/help'),
      ('help-center-rescuer', '/help'),
      ('help-center-rescuer-large', '/help'),
      ('help-center-topic-held', '/help'),
      ('help-center-topic-held-large', '/help'),
      ('help-center-footer', '/help'),
      ('help-center-footer-large', '/help'),
      ('help-center-adoption', '/help'),
      ('help-center-adoption-large', '/help'),
      ('help-center-account-deletion', '/help'),
      ('help-center-account-deletion-samsung', '/help'),
      ('help-center-account-deletion-large', '/help'),
      ('help-center-account-edit', '/help'),
      ('help-center-account-edit-samsung', '/help'),
      ('help-center-account-edit-large', '/help'),
      ('help-center-support', '/help'),
      ('help-center-support-large', '/help'),
      ('help-center-support-keyboard', '/help'),
      ('help-center-support-keyboard-large', '/help'),
      ('help-center-support-rescuer', '/help'),
      ('help-center-support-rescuer-large', '/help'),
      ('help-center-support-photo', '/help'),
      ('help-center-support-photo-large', '/help'),
      ('help-center-support-received', '/help'),
      ('help-center-support-received-large', '/help'),
      ('help-center-rules', '/help'),
      ('help-center-rules-large', '/help'),
      ('public-profile-editor', '/rescuer/profile/edit'),
      ('public-profile-editor-large', '/rescuer/profile/edit'),
      ('public-profile-editor-keyboard-large', '/rescuer/profile/edit'),
      ('guardian-history', '/guardian/history'),
      ('guardian-history-large', '/guardian/history'),
      ('guardian-history-empty', '/guardian/history'),
      ('guardian-history-empty-large', '/guardian/history'),
      ('payment-history', '/payments'),
      ('payment-history-large', '/payments'),
      ('payment-history-empty', '/payments'),
      ('payment-history-received', '/rescuer/received-payments'),
      ('payment-history-received-large', '/rescuer/received-payments'),
      ('payment-history-received-empty', '/rescuer/received-payments'),
      ('contribution-amount', '/contribute-case/case-one'),
      ('contribution-amount-large', '/contribute-case/case-one'),
      ('case-detail-large', '/rescue-cases/case-one'),
      ('case-detail-expenses', '/rescue-cases/case-one'),
      ('case-detail-expenses-large', '/rescue-cases/case-one'),
      ('case-detail-expenses-footer-large', '/rescue-cases/case-one'),
      ('rescuer-messages', '/messages'),
      ('rescuer-messages-large', '/messages'),
      ('rescuer-messages-empty', '/messages'),
      ('rescuer-messages-empty-large', '/messages'),
      ('match-threads-photo-focus', '/messages'),
      ('match-threads-photo-focus-large', '/messages'),
      ('match-threads-focus', '/messages'),
      ('match-threads-focus-large', '/messages'),
      ('match-home', '/messages'),
      ('match-home-large', '/messages'),
      ('adoption-support', '/adoptions'),
      ('adoption-support-large', '/adoptions'),
      ('rescuer-profile', '/profile'),
      ('rescuer-profile-home-link-focus', '/profile'),
      ('rescuer-profile-row-focus', '/profile'),
      ('rescuer-profile-row-focus-large', '/profile'),
      ('rescuer-profile-reference', '/profile'),
      ('rescuer-profile-reference-wide', '/profile'),
      ('rescuer-profile-reference-focus', '/profile'),
      ('rescuer-profile-reference-activity-focus', '/profile'),
      ('rescuer-profile-reference-metric-focus', '/profile'),
      ('rescuer-profile-reference-transfer-focus', '/profile'),
      ('rescuer-profile-reference-transfer-focus-large', '/profile'),
      ('rescuer-profile-reference-large', '/profile'),
      ('rescuer-settings', '/settings'),
      ('rescuer-settings-scroll-blur', '/settings'),
      ('rescuer-settings-footer', '/settings'),
      // Retain capture names; these controls moved to the owner profile in 9ced.
      ('rescuer-settings-logout-focus', '/profile'),
      ('rescuer-settings-mode-focus', '/profile'),
      ('rescuer-settings-edit-focus', '/profile'),
      ('rescuer-settings-large', '/settings'),
      ('rescuer-settings-social-dialog', '/profile'),
      ('rescuer-settings-social-dialog-valid', '/profile'),
      ('rescuer-settings-social-values', '/profile'),
      ('rescuer-settings-social-values-large', '/profile'),
      ('rescuer-settings-social-dialog-large', '/profile'),
      ('rescuer-settings-social-dialog-facebook', '/profile'),
      ('rescuer-settings-social-dialog-keyboard', '/profile'),
      ('rescuer-settings-social-dialog-keyboard-large', '/profile'),
      ('rescuer-profile-large', '/profile'),
      ('public-profile', '/people/owner'),
      ('public-profile-large', '/people/owner'),
      ('public-profile-reference', '/people/owner'),
      ('public-profile-reference-samsung', '/people/owner'),
      ('public-profile-reference-large', '/people/owner'),
      ('public-profile-state-loading', '/people/owner'),
      ('public-profile-state-loading-large', '/people/owner'),
      ('public-profile-state-error', '/people/owner'),
      ('public-profile-state-error-large', '/people/owner'),
      ('public-profile-state-unavailable', '/people/owner'),
      ('public-profile-state-unavailable-large', '/people/owner'),
      ('public-profile-metrics', '/people/owner'),
      ('public-profile-metrics-large', '/people/owner'),
      ('public-profile-metrics-stats', '/people/owner'),
      ('public-profile-metrics-stats-large', '/people/owner'),
      ('public-profile-adoptions', '/people/owner'),
      ('public-profile-adoptions-samsung', '/people/owner'),
      ('public-profile-adoptions-large', '/people/owner'),
      ('public-profile-adoptions-filter', '/people/owner'),
      ('public-profile-adoptions-filter-samsung', '/people/owner'),
      ('public-profile-adoptions-filter-large', '/people/owner'),
      ('public-profile-report-reference-error', '/people/owner'),
      ('public-profile-report-reference-error-large', '/people/owner'),
      ('public-profile-report-reference-sending', '/people/owner'),
      ('public-profile-report-reference-sending-large', '/people/owner'),
      ('public-profile-report-reference', '/people/owner'),
      ('public-profile-report-reference-large', '/people/owner'),
      ('public-profile-report-reference-keyboard-large', '/people/owner'),
      ('public-profile-cases', '/people/owner'),
      ('public-profile-cases-large', '/people/owner'),
      ('profile-overview', '/profile'),
      ('profile-overview-active', '/profile'),
      ('profile-overview-large', '/profile'),
      ('profile-overview-store', '/profile'),
      ('profile-overview-store-large', '/profile'),
      ('profile-mode-dialog', '/profile'),
      ('profile-settings', '/settings'),
      ('profile-settings-back-held', '/settings'),
      ('profile-settings-large', '/settings'),
      ('profile-settings-footer', '/settings'),
      ('profile-settings-footer-large', '/settings'),
      ('profile-support', '/profile'),
      ('about', '/about'),
      ('about-large', '/about'),
      ('transparency', '/transparency'),
      ('transparency-criteria', '/transparency'),
      ('rescuer-notifications', '/notifications'),
      ('rescuer-notifications-large', '/notifications'),
      ('rescuer-help', '/help'),
      ('rescuer-help-large', '/help'),
      ('publish-choice', '/publish'),
      ('publish-choice-large', '/publish'),
      ('publish-choice-adoption', '/publish'),
      ('publish-choice-adoption-large', '/publish'),
      ('publish-choice-donation', '/publish'),
      ('publish-choice-donation-large', '/publish'),
      ('publish-choice-adoption-review-info', '/publish'),
      ('publish-choice-adoption-review-info-large', '/publish'),
      ('publish-choice-donation-review-info', '/publish'),
      ('managed-updates', '/rescue-cases/case-one/updates'),
      ('managed-updates-large', '/rescue-cases/case-one/updates'),
      ('managed-updates-empty', '/rescue-cases/case-one/updates'),
      ('managed-updates-empty-large', '/rescue-cases/case-one/updates'),
      ('managed-updates-error', '/rescue-cases/case-one/updates'),
      ('managed-updates-error-large', '/rescue-cases/case-one/updates'),
      ('managed-updates-editor-new', '/rescue-cases/case-one/updates/new'),
      (
        'managed-updates-editor-new-large',
        '/rescue-cases/case-one/updates/new',
      ),
      (
        'managed-updates-editor-draft',
        '/rescue-cases/case-one/updates/update-changes_requested',
      ),
      (
        'managed-updates-editor-draft-large',
        '/rescue-cases/case-one/updates/update-changes_requested',
      ),
      (
        'managed-updates-editor-error',
        '/rescue-cases/case-one/updates/update-draft',
      ),
      (
        'managed-updates-editor-error-large',
        '/rescue-cases/case-one/updates/update-draft',
      ),
      ('account-access-options', '/settings/account'),
      ('private-file-image', '/rescue/verification-id'),
      ('private-file-image-large', '/rescue/verification-id'),
      ('private-file-image-content-large', '/rescue/verification-id'),
      ('private-file-pdf', '/rescue/verification-id'),
      ('private-file-pdf-large', '/rescue/verification-id'),
      ('private-file-pdf-content-large', '/rescue/verification-id'),
      ('private-file-error', '/rescue/verification-id'),
      ('private-file-error-large', '/rescue/verification-id'),
      ('private-file-error-content-large', '/rescue/verification-id'),
      ('connect-account-ready', '/connect'),
      ('connect-account-ready-large', '/connect'),
      ('connect-account-ready-content-large', '/connect'),
      ('connect-account-pending', '/connect'),
      ('connect-account-pending-large', '/connect'),
      ('connect-account-pending-content-large', '/connect'),
      ('connect-account-error', '/connect'),
      ('connect-account-error-large', '/connect'),
      ('connect-account-error-content-large', '/connect'),
      ('account-access-options-large', '/settings/account'),
      ('account-access-options-content-large', '/settings/account'),
      ('account-access-consent', '/consent'),
      ('account-access-consent-large', '/consent'),
      ('account-access-consent-content-large', '/consent'),
      ('account-access-privacy', '/account-privacy'),
      ('account-access-privacy-large', '/account-privacy'),
      ('account-access-privacy-content-large', '/account-privacy'),
      ('my-adoptions', '/my-adoptions'),
      ('my-adoptions-large', '/my-adoptions'),
      ('my-adoptions-empty', '/my-adoptions'),
      ('my-adoptions-empty-large', '/my-adoptions'),
      ('my-adoptions-error', '/my-adoptions'),
      ('my-adoptions-error-large', '/my-adoptions'),
      ('my-adoptions-content-large', '/my-adoptions'),
      ('my-adoptions-empty-content-large', '/my-adoptions'),
      ('my-adoptions-error-content-large', '/my-adoptions'),
      ('publish-photos', '/my-adoptions/new'),
      ('publish-photos-large', '/my-adoptions/new'),
      ('publish-photo-grid', '/my-adoptions/post'),
      ('publish-photo-grid-large', '/my-adoptions/post'),
      ('publish-information', '/my-adoptions/post'),
      ('publish-information-large', '/my-adoptions/post'),
      ('publish-information-location', '/my-adoptions/post'),
      ('publish-review', '/my-adoptions/post'),
      ('publish-review-large', '/my-adoptions/post'),
      ('publish-review-submitted', '/my-adoptions/post'),
      ('publish-review-social', '/my-adoptions/post'),
      ('publish-review-social-large', '/my-adoptions/post'),
      ('publish-health', '/my-adoptions/post'),
      ('publish-health-large', '/my-adoptions/post'),
      ('publish-personality', '/my-adoptions/post'),
      ('publish-coexistence', '/my-adoptions/post'),
      ('publish-preview-gallery', '/my-adoptions/post'),
      ('expense-submitted', '/rescue/expense-one'),
      ('expense-submitted-large', '/rescue/expense-one'),
      ('expense-submitted-footer-large', '/rescue/expense-one'),
      ('case-publication', '/rescue/new?kind=case'),
      ('case-publication-header-focus', '/rescue/new?kind=case'),
      ('case-publication-header-focus-large', '/rescue/new?kind=case'),
      ('case-publication-large', '/rescue/new?kind=case'),
      ('case-publication-information-nameless', '/rescue/case-one'),
      ('case-publication-information-nameless-large', '/rescue/case-one'),
      ('case-publication-needs-list', '/rescue/case-one'),
      ('case-publication-needs-list-large', '/rescue/case-one'),
      ('case-publication-needs-list-icons-large', '/rescue/case-one'),
      ('case-publication-review-list', '/rescue/case-one'),
      ('case-publication-review-list-large', '/rescue/case-one'),
      ('case-publication-needs-medicine', '/rescue/case-one'),
      ('case-publication-needs-medicine-large', '/rescue/case-one'),
      ('case-publication-needs-food', '/rescue/case-one'),
      ('case-publication-needs-food-large', '/rescue/case-one'),
      ('case-publication-needs-veterinary', '/rescue/case-one'),
      ('case-publication-needs-veterinary-large', '/rescue/case-one'),
      ('case-publication-needs', '/rescue/case-one'),
      ('case-publication-needs-large', '/rescue/case-one'),
      ('case-publication-review', '/rescue/case-one'),
      ('case-publication-review-large', '/rescue/case-one'),
      ('case-publication-information', '/rescue/case-one'),
      ('case-publication-information-large', '/rescue/case-one'),
      ('case-publication-information-location', '/rescue/case-one'),
      ('case-publication-grid', '/rescue/case-one'),
      ('case-publication-grid-large', '/rescue/case-one'),
      ('case-publication-grid-help', '/rescue/case-one'),
      ('case-publication-grid-help-large', '/rescue/case-one'),
      ('case-publication-preview-gallery', '/rescue/case-one'),
      ('expense-record', '/rescue/expense-one'),
      ('expense-record-large', '/rescue/expense-one'),
      ('expense-review', '/rescue/expense-one'),
      ('expense-review-large', '/rescue/expense-one'),
      ('expense-review-private', '/rescue/expense-one'),
      ('expense-review-private-large', '/rescue/expense-one'),
      ('expense-dialog', '/rescue/expense-one'),
      ('expense-dialog-large', '/rescue/expense-one'),
      ('expense-evidence', '/rescue/expense-one'),
      ('expense-evidence-large', '/rescue/expense-one'),
      ('expense-information', '/rescue/expense-one'),
      ('expense-information-large', '/rescue/expense-one'),
      ('expense-description', '/rescue/expense-one'),
      ('expense-description-large', '/rescue/expense-one'),
      ('expense-description-footer-large', '/rescue/expense-one'),
      ('expense-private', '/rescue/expense-one'),
      ('expense-private-large', '/rescue/expense-one'),
      ('verification-intro', '/rescuer/verification'),
      ('verification-intro-large', '/rescuer/verification'),
      ('verification-intro-footer', '/rescuer/verification'),
      ('verification-intro-footer-large', '/rescuer/verification'),
      (
        'verification-form',
        '/rescue/verification-id?kind=verification&record=1',
      ),
      (
        'verification-form-large',
        '/rescue/verification-id?kind=verification&record=1',
      ),
      (
        'verification-form-inputs-large',
        '/rescue/verification-id?kind=verification&record=1',
      ),
      (
        'verification-form-experience-large',
        '/rescue/verification-id?kind=verification&record=1',
      ),
      (
        'verification-form-documents',
        '/rescue/verification-id?kind=verification&record=1',
      ),
      (
        'verification-form-documents-large',
        '/rescue/verification-id?kind=verification&record=1',
      ),
      ('verification-approved', '/rescue/verification-id'),
      ('verification-approved-large', '/rescue/verification-id'),
      ('verification-review', '/rescue/verification-id'),
      ('verification-review-large', '/rescue/verification-id'),
    ]) {
      const captureFilter = String.fromEnvironment('CAPTURE_FILTER');
      final prefixes = captureFilter
          .split(',')
          .map((value) => value.trim())
          .where((value) => value.isNotEmpty);
      if (prefixes.isNotEmpty &&
          !prefixes.any(
            (value) => value.startsWith('=')
                ? spec.$1 == value.substring(1)
                : spec.$1.startsWith(value),
          )) {
        continue;
      }
      expect(
        capturedNames.add(spec.$1),
        true,
        reason: 'Fixture names must not overwrite another captured state',
      );
      captureCount++;
      if (spec.$1.startsWith('public-profile-state-loading') ||
          spec.$1.startsWith('public-profile-state-error')) {
        expectedPublicRecovery++;
      }
      if (spec.$1.startsWith('private-file')) expectedPrivateFileNavigation++;
      if (spec.$1.startsWith('connect-account') &&
          !spec.$1.contains('content')) {
        expectedConnectNavigation++;
      }
      if (spec.$1 == 'account-access-options' ||
          spec.$1 == 'account-access-options-large') {
        expectedAccountNavigation++;
      }
      final waitingPayment = WaitingContributionCapturePayments();
      final privateFile = PrivateFileCaptureRescue(
        pdf: spec.$1.contains('-pdf'),
        readFails: spec.$1.startsWith('private-file-error'),
      );
      final pendingStripeCase = spec.$1.startsWith('pending-stripe')
          ? StripePendingCaseRescue(
              status: spec.$1.startsWith('pending-stripe-dialog')
                  ? 'draft'
                  : 'pending_stripe',
            )
          : null;
      final pendingStripePayments = pendingStripeCase == null
          ? null
          : StripeCasePayments(pendingStripeCase);
      // Synthetic preferences belong only to this flutter_test capturer.
      // ignore: invalid_use_of_visible_for_testing_member
      SharedPreferences.setMockInitialValues({});
      final repo = FakeIdentityRepository()
        ..user = const Identity('one', 'fixture@example.test', verified: true);
      await repo.saveProfile(name: 'Ana', phone: '', city: 'Monterrey, NL');
      if (spec.$1.startsWith('profile-overview') ||
          spec.$1.startsWith('basic-info')) {
        repo.user = const Identity('one', 'ana@example.test', verified: true);
        await repo.saveAccountNames(
          firstName: 'Ana',
          lastName: 'García',
          phone: '+52 55 0000 0000',
          city: 'Monterrey, NL',
        );
      }
      if (spec.$1.startsWith('account-access-consent')) {
        repo.profile = const Profile(
          id: 'one',
          name: 'Ana',
          phone: '',
          city: 'Monterrey, NL',
          mode: 'donor',
          intent: 'adopt',
          status: 'active',
          termsVersion: null,
          privacyVersion: null,
          adultConfirmed: false,
        );
      }
      if (spec.$1.startsWith('bccd-')) {
        await repo.saveProfile(
          name: 'María',
          phone: '',
          city: 'Ciudad de México',
        );
      }
      if (spec.$1.startsWith('rescuer-profile-reference')) {
        // Synthetic account from the public mockup; never production identity.
        repo.user = const Identity(
          'one',
          'maria@rescatista.com',
          verified: true,
        );
        await repo.saveProfile(
          name: 'María Rescatista',
          phone: '+52 55 1234 5678',
          city: 'Ciudad de México, CDMX',
        );
      }
      final sourceAdoptionReference =
          spec.$1.startsWith('adoption-') &&
          !spec.$1.startsWith('adoption-empty') &&
          !spec.$1.startsWith('adoption-support');
      final large = spec.$1.endsWith('-large');
      final displayZoom = spec.$1.startsWith('adoption-display-zoom');
      if ((sourceAdoptionReference ||
              spec.$1.startsWith('rescuer-home-review') ||
              spec.$1.startsWith('profile-overview-store')) &&
          const String.fromEnvironment('DOPMI_ENVIRONMENT') == 'production') {
        final profile = repo.profile;
        repo.profile = Profile(
          id: profile.id,
          name: profile.name,
          phone: profile.phone,
          city: profile.city,
          mode: profile.mode,
          intent: profile.intent,
          status: profile.status,
          termsVersion: productionTermsVersion,
          privacyVersion: productionPrivacyVersion,
          adultConfirmed: profile.adultConfirmed,
        );
      }
      tester.view.physicalSize = displayZoom && !large
          ? const Size(320, 690)
          : large && spec.$1 != 'adoption-empty-wide-large'
          ? const Size(320, 640)
          : spec.$1 == 'rescuer-profile-reference-wide'
          ? const Size(384, 852)
          : spec.$1 == 'rescuer-settings-scroll-blur'
          ? const Size(320, 480)
          : const Size(377, 852);
      tester.platformDispatcher.textScaleFactorTestValue = large
          ? 2
          : displayZoom
          ? 1.3
          : spec.$1.endsWith('-samsung')
          ? 1.15
          : 1;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      tester.view.padding = FakeViewPadding(
        top: displayZoom ? 24 : 0,
        bottom: displayZoom ? 24 : 0,
      );
      tester.view.viewPadding = FakeViewPadding(
        top: displayZoom ? 24 : 0,
        bottom: displayZoom ? 24 : 0,
      );
      addTearDown(tester.view.resetPadding);
      addTearDown(tester.view.resetViewPadding);
      if (sourceAdoptionReference ||
          spec.$1.startsWith('rescuer-home') ||
          spec.$1.startsWith('rescuer-messages') ||
          spec.$1.startsWith('bccd-')) {
        debugNetworkImageHttpClientProvider = () =>
            AdoptionReferencePhotoClient(adoptionReferencePhotos!);
      } else if (spec.$1.startsWith('adoption-support')) {
        final milo = await tester.runAsync(
          () => File('tool/fixtures/milo.png').readAsBytes(),
        );
        debugNetworkImageHttpClientProvider = () => FixturePhotoClient(milo!);
      } else {
        debugNetworkImageHttpClientProvider = () =>
            FixturePhotoClient(fixturePhoto!);
      }
      final guardian =
          (spec.$1.startsWith('payment-history') ||
              spec.$1.startsWith('guardian-billing') ||
              spec.$1.startsWith('guardian-history'))
          ? HistoryCaptureGuardian(
              empty:
                  spec.$1.endsWith('-empty') ||
                  (spec.$1.startsWith('guardian-history') &&
                      spec.$1.contains('-empty')) ||
                  spec.$1.contains('inactive') ||
                  spec.$1.contains('enrollment'),
            )
          : FakeGuardian();
      if (spec.$1.startsWith('payment-methods') &&
          !spec.$1.contains('inactive')) {
        guardian.value = {
          'plan': activePlan(),
          'activation': null,
          'method_change_available': true,
        };
      }
      if (spec.$1.startsWith('payment-methods-cards')) {
        if (spec.$1.contains('canceled')) {
          guardian.value = {
            'plan': {
              ...activePlan(),
              'status': 'canceled',
              'payment_in_flight': spec.$1.contains('waiting'),
            },
            'activation': null,
            'method_change_available': false,
          };
        }
        if (spec.$1.contains('independent')) {
          guardian.value = {'plan': null, 'activation': null};
        }
        guardian.applySelected = spec.$1.contains('default-toast');
        guardian.cards = [
          const GuardianPaymentCard(
            id: 'pm_one',
            brand: 'visa',
            last4: '4242',
            expMonth: 8,
            expYear: 2028,
            isDefault: true,
          ),
          const GuardianPaymentCard(
            id: 'pm_two',
            brand: 'mastercard',
            last4: '5556',
            expMonth: 3,
            expYear: 2029,
            isDefault: false,
          ),
        ];
      }
      if (spec.$1.startsWith('guardian-activation-')) {
        // Synthetic checkout is scoped to this flutter_test capturer.
        // ignore: invalid_use_of_visible_for_testing_member
        SharedPreferences.setMockInitialValues({
          'dopmi-guardian:one:intent': jsonEncode({
            'kind': 'checkout',
            'key': 'capture-confirmed',
            'cents': 7525,
            'consent_version': guardianConsent,
          }),
        });
        guardian.value = {
          'plan': spec.$1.contains('failed')
              ? null
              : {
                  ...activePlan(),
                  'gross_cents': 7525,
                  'next_billing_at': '2026-11-02T18:00:00Z',
                },
          'activation': {
            'status': spec.$1.contains('failed') ? 'failed' : 'active',
            'key': 'capture-confirmed',
            'gross_cents': 7525,
          },
        };
      }
      final bccdCases = BccdCasesCaptureRepository(
        state: spec.$1.contains('support-archive')
            ? 'support-archive'
            : spec.$1.contains('support')
            ? 'support'
            : spec.$1.contains('archive') || spec.$1.contains('reactivate')
            ? 'archive'
            : 'adoptions',
      );
      final bccdHome = BccdHomeCaptureRescue(
        state: spec.$1.contains('unverified')
            ? 'unverified'
            : spec.$1.contains('empty')
            ? 'empty'
            : spec.$1.endsWith('review') ||
                  spec.$1.startsWith('rescuer-home-review')
            ? 'review'
            : spec.$1.contains('evidence') ||
                  spec.$1.contains('summary') ||
                  spec.$1.contains('payments')
            ? 'evidence'
            : 'adoption',
        paymentsAcknowledged: large || spec.$1.endsWith('review'),
      );
      final community = spec.$1 == 'publish-review-submitted'
          ? SubmittedAdoptionCaptureCommunity()
          : spec.$1.startsWith('bccd-cases')
          ? BccdCasesCaptureCommunity(bccdCases)
          : spec.$1.startsWith('bccd-')
          ? BccdMessagesCaptureCommunity(
              empty: spec.$1 == 'bccd-messages-empty',
            )
          : spec.$1.startsWith('case-publication')
          ? PublicationCaptureCommunity()
          : spec.$1.startsWith('rescuer-messages')
          ? RescuerInboxCaptureCommunity()
          : spec.$1 == 'chat-bubbles-rescuer'
          ? ChatHeaderCaptureCommunity(participant: 'Ana P.')
          : spec.$1.startsWith('my-adoptions')
          ? MyAdoptionsCaptureCommunity(
              empty: spec.$1.contains('empty'),
              fail: spec.$1.contains('error'),
            )
          : spec.$1.startsWith('saved-pagination')
          ? PagedSavedCommunity()
          : spec.$1 == 'saved-rescuers' || spec.$1 == 'saved-rescuers-large'
          ? SavedRescuerCommunity()
          : spec.$1.startsWith('saved-adoptions-empty')
          ? (FakeCommunity()..savedItems = [])
          : spec.$1 == 'notifications-source' ||
                spec.$1.startsWith('rescuer-notifications')
          ? NotificationSourceCaptureCommunity()
          : spec.$1.startsWith('notifications-reference-kinds')
          ? NotificationKindsCaptureCommunity()
          : spec.$1.startsWith('support-home-notification-badge')
          ? NotificationCountCaptureCommunity()
          : spec.$1.startsWith('notifications-reference')
          ? (NotificationCommunity()..read = spec.$1.endsWith('-read'))
          : spec.$1.startsWith('rescuer-profile-reference') ||
                spec.$1.startsWith('rescuer-home')
          ? RescuerReferenceCaptureCommunity(
              emptyAdoptions:
                  spec.$1.startsWith('rescuer-home') &&
                  (spec.$1.contains('empty') || spec.$1.contains('unverified')),
            )
          : (spec.$1.startsWith('chat-detail-focus') ||
                spec.$1.startsWith('chat-keyboard'))
          ? ChatHeaderCaptureCommunity()
          : spec.$1.startsWith('impact-feed')
          ? ImpactCaptureCommunity(spec.$1.contains('empty'))
          : (sourceAdoptionReference ||
                spec.$1.startsWith('adoption-support') ||
                spec.$1.startsWith('match-threads-photo') ||
                (spec.$1.startsWith('publish-photo-grid') ||
                    (spec.$1.startsWith('publish-information') ||
                        spec.$1.startsWith('publish-review') ||
                        spec.$1.startsWith('publish-health') ||
                        spec.$1.startsWith('publish-personality') ||
                        spec.$1.startsWith('publish-coexistence') ||
                        spec.$1.startsWith('publish-preview-gallery'))))
          ? DetailCaptureCommunity()
          : spec.$1.startsWith('public-profile-state')
          ? PublicProfileStateCaptureCommunity(
              spec.$1
                  .replaceFirst('public-profile-state-', '')
                  .replaceFirst('-large', ''),
            )
          : spec.$1.startsWith('public-profile-report-reference') &&
                (spec.$1.contains('error') || spec.$1.contains('sending'))
          ? ReportCaptureCommunity(wait: spec.$1.contains('sending'))
          : spec.$1.startsWith('public-profile')
          ? PublicProfileCaptureCommunity(
              reference: spec.$1.contains('-reference'),
            )
          : FakeCommunity();
      if (spec.$1.startsWith('adoption-empty')) community.discoveryItems = [];
      if (spec.$1.startsWith('public-profile-adoptions')) {
        // Existing authorized capture image; FixturePhotoClient never opens a socket.
        community.post = Adoption({
          ...community.post.data,
          'pet_name': 'Rocky',
          'photos': ['fixture/rocky.png'],
        });
      }
      if ((spec.$1.startsWith('publish-photo-grid') ||
          (spec.$1.startsWith('publish-information') ||
              spec.$1.startsWith('publish-review') ||
              spec.$1.startsWith('publish-health') ||
              spec.$1.startsWith('publish-personality') ||
              spec.$1.startsWith('publish-coexistence') ||
              spec.$1.startsWith('publish-preview-gallery')))) {
        community.post = Adoption({
          ...community.post.data,
          'status': 'draft',
          'photos': ['fixture/one', 'fixture/two', 'fixture/three'],
          'publisher_name': 'María Rescatista',
          'approximate_latitude': 25.69,
          'approximate_longitude': -100.32,
          'age_band': 'adult',
          'personality': ['alegre', 'affectionate', 'obediente'],
          'coexistence': ['children', 'pets', 'apartment'],
          'vaccinated': true,
          'sterilized': true,
        });
      }
      if (sourceAdoptionReference) {
        // Public Source889 sample data only, never an installed account.
        community.post = Adoption({
          ...community.post.data,
          'pet_name': 'Rocky',
          'publisher_name': 'Patricia V.',
          'sex': 'male',
          'size': 'large',
          'age_band': 'adult',
          'region': 'MX',
          'distance_km': 3.4,
          'story': 'Rescatado de la calle el mes pasado. Muy amistoso y listo para encontrar hogar.',
          'photos': ['fixture/rocky.png'],
          'personality': ['alegre', 'playful'],
          'coexistence': ['children', 'pets', 'yard'],
          'vaccinated': true,
          'sterilized': true,
          'special_care': '',
          'saved': false,
        });
        if (spec.$1.startsWith('adoption-female')) {
          community.post = Adoption({
            ...community.post.data,
            'pet_name': 'Luna',
            'sex': 'female',
            'size': 'medium',
            'photos': ['fixture/luna-card.png'],
            'personality': ['playful', 'affectionate'],
          });
        }
        community.discoveryItems = [
          community.post,
          Adoption({
            ...community.post.data,
            'id': 'toby',
            'pet_name': 'Toby',
            'sex': 'male',
            'size': 'medium',
            'publisher_name': 'Diego F.',
            'city': 'Querétaro',
            'photos': ['fixture/toby.png'],
            'personality': ['tranquilo', 'affectionate'],
            'coexistence': ['children', 'pets', 'apartment', 'first_time'],
            'sterilized': false,
            'story': 'Entregado por su familia. Sano, tranquilo y listo para adopción.',
          }),
          Adoption({
            ...community.post.data,
            'id': 'canela',
            'pet_name': 'Canela',
            'sex': 'female',
            'size': 'small',
            'age_band': 'puppy',
            'publisher_name': 'María R.',
            'photos': ['fixture/luna-card.png'],
            'coexistence': ['children', 'pets', 'apartment'],
            'sterilized': false,
            'story': 'Cachorra juguetona, ya vacunada y lista para crecer con una familia paciente.',
          }),
          Adoption({
            ...community.post.data,
            'id': 'bruno',
            'pet_name': 'Bruno',
            'age_band': 'senior',
            'publisher_name': 'Diego F.',
            'city': 'Apodaca',
            'personality': ['tranquilo', 'obediente'],
            'coexistence': ['children', 'yard', 'experienced'],
            'story': 'Tranquilo y noble. Ideal para casa con patio y paseos diarios.',
          }),
        ];
      }
      if (spec.$1 == 'profile-overview-active' ||
          (spec.$1.startsWith('guardian-billing') &&
              !spec.$1.contains('inactive') &&
              !spec.$1.contains('enrollment'))) {
        guardian.value = {
          'plan': {
            ...activePlan(),
            if (spec.$1.startsWith('guardian-billing'))
              'next_billing_at': '2026-10-24T12:00:00Z',
          },
          'activation': null,
        };
      }
      if (spec.$1.startsWith('bccd-') ||
          spec.$1.startsWith('owned-case-detail') ||
          spec.$1.startsWith('private-file') ||
          spec.$1.startsWith('connect-account') ||
          spec.$1.startsWith('payment-history-received') ||
          spec.$1.startsWith('account-access-options') ||
          spec.$1.startsWith('managed-updates') ||
          spec.$1.startsWith('owned-cases') ||
          spec.$1.startsWith('pending-stripe') ||
          spec.$1.startsWith('rescuer-home') ||
          spec.$1.startsWith('rescuer-profile') ||
          spec.$1.startsWith('public-profile-editor') ||
          spec.$1.startsWith('rescuer-settings') ||
          spec.$1.startsWith('help-center-support-rescuer') ||
          spec.$1.startsWith('help-center-account-') ||
          spec.$1.startsWith('rescuer-notifications') ||
          spec.$1.startsWith('rescuer-help') ||
          spec.$1.startsWith('case-publication') ||
          spec.$1.startsWith('publish-') ||
          spec.$1.startsWith('verification-') ||
          spec.$1.startsWith('rescuer-messages') ||
          spec.$1 == 'chat-bubbles-rescuer') {
        await repo.setExperience('rescuer');
      }
      if (spec.$1.startsWith('rescuer-messages')) {
        community.threadItems = spec.$1.contains('empty')
            ? []
            : [
                {
                  'id': 'thread-one',
                  'participant_name': 'Ana P.',
                  'pet_name': 'Luna',
                  'last_message': 'Perfecto. ¿Cuándo podrías visitarla?',
                  'photo_path': 'fixture/luna-card.png',
                  'photo': 'https://fixture.invalid/luna-card.png',
                  'unread_count': 1,
                  'status': 'active',
                },
                {
                  'id': 'thread-luna-two',
                  'participant_name': 'Sofía L.',
                  'pet_name': 'Luna',
                  'photo_path': 'fixture/luna-card.png',
                  'photo': 'https://fixture.invalid/luna-card.png',
                  'last_message': '¿Sigue disponible para visitas?',
                  'unread_count': 0,
                  'status': 'active',
                },
                {
                  'id': 'thread-two',
                  'participant_name': 'Carlos M.',
                  'pet_name': 'Rocky',
                  'last_message': '¿Puedo visitarlo este fin de semana?',
                  'photo_path': 'fixture/rocky.png',
                  'photo': 'https://fixture.invalid/rocky.png',
                  'unread_count': 0,
                  'status': 'active',
                },
                {
                  'id': 'thread-three',
                  'participant_name': 'Lucia G.',
                  'pet_name': 'Milo',
                  'last_message': 'Gracias por la actualizacion!',
                  'unread_count': 0,
                  'status': 'closed',
                },
              ];
      }
      final captureStore = displayZoom
          ? (StoreFake()..enabled = spec.$1.endsWith('-store'))
          : null;
      if (captureStore != null) addTearDown(captureStore.changes.close);
      final container = ProviderContainer(
        overrides: [
          if (captureStore != null)
            storeRepositoryProvider.overrideWithValue(captureStore),
          if (spec.$1.startsWith('profile-overview-store') ||
              spec.$1.startsWith('rescuer-home-review'))
            storeRepositoryProvider.overrideWithValue(
              StoreReviewRepository(
                currentUser: () => 'one',
                changes: const Stream.empty(),
                preview: false,
              ),
            ),
          if (spec.$1 == 'publish-information-location' ||
              spec.$1 == 'case-publication-information-location')
            configProvider.overrideWithValue(
              const AppConfig(
                url: '',
                key: '',
                redirect: 'io.dopmi.app://auth/callback',
                mapsEnabled: true,
              ),
            ),
          if (spec.$1.startsWith('payment-history') ||
              spec.$1.startsWith('contribution'))
            rescueRepositoryProvider.overrideWithValue(FakeRescue()),
          if (spec.$1 == 'publish-information-location' ||
              spec.$1 == 'case-publication-information-location')
            locationMapBuilderProvider.overrideWithValue(
              (context, point, select) => const ColoredBox(
                color: Color(0xffeaf5fb),
                child: Center(child: Icon(Icons.map_outlined, size: 64)),
              ),
            ),
          identityRepositoryProvider.overrideWithValue(repo),
          if (spec.$1.startsWith('bccd-') || spec.$1.startsWith('rescuer-home'))
            photoRuntimeProvider.overrideWith((ref) {
              final runtime = PhotoRuntime(
                store: MemoryPhotoStore(),
                attemptTimeout: const Duration(hours: 1),
                actor: 'one',
                download: (url, _) async =>
                    adoptionReferencePhotos![url.pathSegments.last]!,
              );
              ref.onDispose(runtime.dispose);
              return runtime;
            }),
          if (spec.$1.startsWith('bccd-home'))
            rescueRepositoryProvider.overrideWithValue(bccdHome),
          if (spec.$1.startsWith('bccd-cases'))
            rescueRepositoryProvider.overrideWithValue(bccdCases),
          if (spec.$1.startsWith('bccd-messages'))
            rescueRepositoryProvider.overrideWithValue(FakeRescue()),
          accountPhotoRepositoryProvider.overrideWithValue(
            emptyAccountPhotoRepository(repo),
          ),
          communityRepositoryProvider.overrideWithValue(community),
          if (pendingStripeCase != null) ...[
            rescueRepositoryProvider.overrideWithValue(pendingStripeCase),
            paymentRepositoryProvider.overrideWithValue(pendingStripePayments!),
            rescueVideosRepositoryProvider.overrideWith((ref) {
              final videos = StripeCaseVideos();
              ref.onDispose(videos.dispose);
              return videos;
            }),
          ],
          if (spec.$2 == '/notifications')
            notificationActivityRepositoryProvider.overrideWithValue(
              CaptureNotificationActivity(community),
            ),
          if (spec.$1.startsWith('public-profile-cases'))
            rescueRepositoryProvider.overrideWithValue(FakeRescue()),
          if (spec.$1.startsWith('private-file'))
            rescueRepositoryProvider.overrideWithValue(privateFile),
          if (spec.$1.startsWith('rescuer-profile') ||
              spec.$1.startsWith('rescuer-settings') ||
              spec.$1.startsWith('connect-account') ||
              spec.$1.startsWith('account-access-options'))
            rescueRepositoryProvider.overrideWithValue(
              spec.$1.startsWith('rescuer-profile-reference')
                  ? RescuerReferenceCaptureRescue()
                  : spec.$1.startsWith('rescuer-profile-row-focus')
                  ? ActivityRowsCaptureRescue()
                  : FakeRescue(),
            ),
          if (spec.$1.startsWith('rescuer-profile') ||
              spec.$1.startsWith('rescuer-settings') ||
              spec.$1.startsWith('public-profile-editor'))
            rescuerProfileRepositoryProvider.overrideWithValue(
              SettingsSocialCaptureProfile()
                ..value['owner_id'] = 'one'
                ..value.addAll({
                  if (spec.$1.startsWith('rescuer-profile-reference')) ...{
                    'display_name': 'María Rescatista',
                    // Private draft matches the mock's unfilled owner profile;
                    // its separately approved public biography may differ.
                    'bio': '',
                    'city': 'Ciudad de México',
                    'region': 'CDMX',
                  },
                })
                ..value['instagram_url'] =
                    (spec.$1 == 'rescuer-settings-social-dialog-valid' ||
                        spec.$1.startsWith('rescuer-settings-social-values'))
                    ? 'https://www.instagram.com/maria.rescata'
                    : '',
            ),
          if (spec.$1.startsWith('case-publication'))
            rescueRepositoryProvider.overrideWithValue(
              CasePublicationCaptureRescue(
                withNeeds:
                    spec.$1.contains('-list') ||
                    spec.$1.startsWith('case-publication-review'),
                nameless: spec.$1.contains('-nameless'),
                withGrid:
                    spec.$1.contains('-grid') || spec.$1.contains('-gallery'),
              ),
            ),
          if (spec.$1.startsWith('case-publication'))
            rescueVideosRepositoryProvider.overrideWith((ref) {
              final videos = WizardVideos(
                ref.watch(rescueRepositoryProvider) as DraftCaseRescue,
              )..enabled = spec.$1.startsWith('case-publication-grid');
              ref.onDispose(videos.dispose);
              return videos;
            }),
          if (spec.$1.startsWith('expense-'))
            rescueRepositoryProvider.overrideWithValue(
              spec.$1.startsWith('expense-record')
                  ? (SubmittedExpenseRescue()..remoteStatus = 'submitted')
                  : spec.$1.startsWith('expense-submitted')
                  ? SubmittedExpenseRescue()
                  : DraftExpenseRescue(),
            ),
          if (spec.$1.startsWith('verification-approved') ||
              spec.$1.startsWith('verification-review') ||
              spec.$1.startsWith('verification-form') ||
              spec.$1.startsWith('verification-intro'))
            rescueRepositoryProvider.overrideWithValue(
              VerificationStateCaptureRescue(
                spec.$1.startsWith('verification-approved')
                    ? 'approved'
                    : spec.$1.startsWith('verification-review')
                    ? 'submitted'
                    : 'draft',
              ),
            ),

          if (spec.$1.startsWith('owned-case-detail'))
            rescueRepositoryProvider.overrideWithValue(
              OwnedCaseDetailCaptureRescue(spec.$1.contains('closed')),
            ),
          if (spec.$1.startsWith('owned-cases'))
            rescueRepositoryProvider.overrideWithValue(
              spec.$1.contains('empty')
                  ? EmptyOwnedCasesCaptureRescue()
                  : OwnedCasesCaptureRescue(),
            ),
          if (spec.$1.startsWith('rescuer-home'))
            rescueRepositoryProvider.overrideWithValue(
              CurrentHomeCaptureRescue(state: bccdHome.state),
            ),
          if (spec.$1.startsWith('payment-history'))
            paymentRepositoryProvider.overrideWithValue(
              HistoryCapturePayments(empty: spec.$1.endsWith('-empty')),
            ),
          if (spec.$1.startsWith('payment-history'))
            paymentActivityRepositoryProvider.overrideWithValue(
              history_fixture.RouteActivity(
                spec.$1.endsWith('-empty')
                    ? []
                    : [
                        {
                          ...history_fixture.cycle(),
                          'payment_method': {
                            'type': 'card',
                            'brand': 'visa',
                            'last4': '4242',
                          },
                        },
                        {
                          ...history_fixture.donation(),
                          'title': 'Comida',
                          'payment_method': {
                            'type': 'card',
                            'brand': 'mastercard',
                            'last4': '5556',
                          },
                        },
                      ],
              ),
            ),
          if (spec.$1.startsWith('connect-account'))
            paymentRepositoryProvider.overrideWithValue(
              ConnectCapturePayments(
                ready: spec.$1.contains('ready'),
                readFails: spec.$1.contains('error'),
              ),
            ),
          if (spec.$1.startsWith('contribution'))
            paymentRepositoryProvider.overrideWithValue(
              spec.$1.startsWith('contribution-result')
                  ? ResultCapturePayments(
                      spec.$1
                          .replaceFirst('contribution-result-', '')
                          .replaceFirst('-large', ''),
                    )
                  : spec.$1.startsWith('contribution-waiting')
                  ? waitingPayment
                  : ContributionCapturePayments(),
            ),
          if (spec.$1.startsWith('owned-case-detail'))
            paymentRepositoryProvider.overrideWithValue(
              ContributionCapturePayments(),
            ),
          if (spec.$1.startsWith('owned-case-detail'))
            caseUpdateRepositoryProvider.overrideWithValue(
              spec.$1.contains('history-empty')
                  ? FakeCaseUpdates()
                  : OwnedHistoryCaptureUpdates(),
            ),
          if (spec.$1.startsWith('case-detail') ||
              spec.$1.startsWith('contribution')) ...[
            rescueRepositoryProvider.overrideWithValue(
              CaseCaptureRescue(
                planned: spec.$1.startsWith('case-detail-planned'),
              ),
            ),
            caseUpdateRepositoryProvider.overrideWithValue(
              spec.$1.startsWith('case-detail-story')
                  ? OwnedHistoryCaptureUpdates()
                  : FakeCaseUpdates(),
            ),
          ],
          if (spec.$1.startsWith('impact-feed'))
            rescueRepositoryProvider.overrideWithValue(SupportCaptureRescue()),
          if (spec.$1.startsWith('support-home'))
            rescueRepositoryProvider.overrideWithValue(
              spec.$1.startsWith('support-home-empty')
                  ? EmptySupportCaptureRescue()
                  : spec.$1.startsWith('support-home-error')
                  ? FailedSupportCaptureRescue()
                  : SupportCaptureRescue(),
            ),
          if (spec.$1.startsWith('managed-updates'))
            caseUpdateRepositoryProvider.overrideWithValue(
              ManagedUpdatesCaptureRepository(
                empty: spec.$1.contains('empty'),
                fail: spec.$1.contains('error'),
              ),
            ),
          guardianEnabledProvider.overrideWithValue(true),
          guardianRepositoryProvider.overrideWithValue(guardian),
          if (spec.$1.startsWith('guardian-billing-enrollment'))
            guardianMethodSetupProvider.overrideWithValue(
              EnrollmentMethodSetup(),
            ),
          profilePaymentHistoryProvider.overrideWithValue(
            fixturePaymentHistory,
          ),
          routerInitialLocationProvider.overrideWithValue(spec.$2),
        ],
      );
      if (spec.$1.startsWith('bccd-home-payments')) {
        final runtime = container.read(photoRuntimeProvider);
        for (final row in bccdHome.home['recent_activity'] as List) {
          final path = row['photo'] as String;
          await tester.runAsync(
            () => runtime.load(rescuePhotoSource(bccdHome, path), width: 384),
          );
        }
      }
      if (spec.$1.startsWith('rescuer-home') &&
          !spec.$1.contains('empty') &&
          !spec.$1.contains('unverified')) {
        final runtime = container.read(photoRuntimeProvider);
        final posts = await community.mine(1);
        expect(posts.items, hasLength(4));
        expect(posts.items.every((post) => post.owner == 'one'), true);
        expect(posts.items.any((post) => post.text('species') == 'cat'), true);
        expect(posts.items.any((post) => post.status == 'draft'), true);
        for (final post in posts.items) {
          await tester.runAsync(
            () => runtime.load(
              adoptionPhotoSource(community, post.photos.first),
              width: 88,
            ),
          );
        }
      }
      if (spec.$1.startsWith('bccd-cases')) {
        final runtime = container.read(photoRuntimeProvider);
        for (final item in bccdCases.items) {
          final path = item['cover_path'] as String;
          final source = item['program'] == 'support'
              ? rescuePhotoSource(bccdCases, path)
              : adoptionPhotoSource(community, path);
          await tester.runAsync(() => runtime.load(source, width: 384));
        }
      }
      final key = GlobalKey();
      if (spec.$1.startsWith('adoption-support')) {
        community.discoveryItems = [
          community.post,
          Adoption({...community.post.data, 'id': 'second'}),
        ];
        community.supportItems = [
          SupportOpportunity({
            'case_id': 'case-one',
            'expense_id': 'expense-one',
            'pet_name': 'Milo',
            'photo': 'approved/milo.png',
            'expense_title': 'Spray para heridas',
            'reimbursable_cents': 1200,
            'funded_cents': 800,
          }),
        ];
      }
      if (spec.$1.startsWith('match-threads-photo')) {
        community.post = Adoption({
          ...community.post.data,
          'photos': ['approved/rocky.png'],
        });
        await tester.runAsync(() async {
          final ready = Completer<void>();
          final stream = const NetworkImage(
            'https://fixture.invalid/approved/rocky.png',
          ).resolve(ImageConfiguration.empty);
          final listener = ImageStreamListener(
            (info, synchronous) => ready.complete(),
            onError: (Object error, StackTrace? stack) =>
                ready.completeError(error, stack),
          );
          stream.addListener(listener);
          try {
            await ready.future.timeout(const Duration(seconds: 10));
          } finally {
            stream.removeListener(listener);
          }
        });
      }
      if (spec.$1.startsWith('match-threads')) {
        community.threadItems = [
          {
            'id': 'one',
            'post_id': 'post',
            'pet_name': 'Rocky',
            'participant_name': 'Patricia V.',
            'last_message': 'Perfecto. ¿Cuándo podrías visitarlo?',
            'unread_count': 1,
            'status': 'active',
            'updated_at': '2026-09-30T18:30:00Z',
          },
          {
            'id': 'two',
            'pet_name': 'Toby',
            'participant_name': 'Carlos Ruiz',
            'last_message':
                'Gracias por tu interés en adoptar. ¿Quieres conocerlo?',
            'unread_count': 0,
            'status': 'active',
          },
        ];
      }
      if (spec.$1.startsWith('match-empty')) community.savedItems = [];
      if (spec.$1.startsWith('chat-bubbles')) {
        community.stored.addAll({
          'one': {
            'id': 'one',
            'sender_id': 'rescuer',
            'body': 'Hola, gracias por interesarte en Luna.',
            'created_at': '2026-10-01T16:30:00Z',
          },
          'two': {
            'id': 'two',
            'sender_id': 'one',
            'body': 'Me gustaría conocerla este fin de semana.',
            'created_at': '2026-10-01T16:31:00Z',
          },
        });
      }
      await tester.pumpWidget(
        RepaintBoundary(
          key: key,
          child: UncontrolledProviderScope(
            container: container,
            child: const DopmiApp(),
          ),
        ),
      );
      // Let the signed URL future mount its image, then let the fixture image
      // stream decode before settling animated loading indicators.
      for (var imagePhase = 0; imagePhase < 3; imagePhase++) {
        await tester.pump(const Duration(seconds: 1));
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 100)),
        );
      }
      if (spec.$1.startsWith('public-profile-state-loading')) {
        await tester.pump();
      } else {
        await tester.pumpAndSettle();
      }
      expect(tester.takeException(), isNull);
      if (spec.$1 == 'help-center-rescuer' ||
          spec.$1 == 'help-center-rescuer-large') {
        final initialMode = repo.profile.mode;
        final audience = find.widgetWithText(TextButton, 'Rescatista');
        expect(audience, findsOneWidget);
        await tester.ensureVisible(audience);
        await tester.tap(audience);
        await tester.pumpAndSettle();
        expect(repo.profile.mode, initialMode);
      }
      if (spec.$1.startsWith('private-file')) {
        final openFile = find.text('Ver archivo 1');
        await tester.scrollUntilVisible(
          openFile,
          250,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.ensureVisible(openFile);
        await tester.pumpAndSettle();
        expect(openFile.hitTestable(), findsOneWidget);
        await tester.tap(openFile);
        for (var phase = 0; phase < 3; phase++) {
          await tester.pump(const Duration(seconds: 1));
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 100)),
          );
        }
        await tester.pumpAndSettle();
        expect(container.read(routerProvider).state.uri.path, '/rescue-file');
        expect(privateFile.requestedPaths, [privateFile.path]);
        if (spec.$1.contains('content')) {
          final reload = find.text('Recargar archivo');
          await tester.scrollUntilVisible(
            reload,
            200,
            scrollable: find.byType(Scrollable).first,
          );
          await tester.ensureVisible(reload);
          await tester.pumpAndSettle();
          expect(reload.hitTestable(), findsOneWidget);
          await tester.tap(reload);
          await tester.pumpAndSettle();
          expect(privateFile.requestedPaths, [
            privateFile.path,
            privateFile.path,
          ]);
        }
      }
      if (spec.$1.startsWith('saved-pagination')) {
        await tester.ensureVisible(find.byTooltip('Página siguiente'));
        await tester.pumpAndSettle();
        if (spec.$1.contains('-second')) {
          await tester.tap(find.byTooltip('Página siguiente'));
          await tester.pumpAndSettle();
          await tester.ensureVisible(find.byTooltip('Página anterior'));
          await tester.pumpAndSettle();
          expect(find.text('Guardado 21'), findsOneWidget);
        }
        expect(tester.takeException(), isNull);
      }
      if (spec.$1.startsWith('help-center-support')) {
        final support = find.widgetWithText(
          FilledButton,
          'Contactar a soporte',
        );
        await tester.scrollUntilVisible(
          support,
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.ensureVisible(support);
        await tester.pumpAndSettle();
        await tester.tap(support);
        await tester.pumpAndSettle();
        final photoState = spec.$1.contains('-photo');
        final receiptState = spec.$1.contains('-received');
        if (photoState || receiptState) {
          await tester.tap(find.byTooltip('Cerrar'));
          await tester.pumpAndSettle();
          final photo = await tester.runAsync(
            () => File('tool/fixtures/milo.png').readAsBytes(),
          );
          unawaited(
            showHelpSupportDialog(
              tester.element(support),
              topics: const ['Cómo funcionan los apoyos'],
              initialTopic: 0,
              pickImage: () async => photo,
              repository: SupportRepository(
                (_, params) async => {
                  'request_id': params['target_request'],
                  'status': 'received',
                },
                upload: (id, _) async => 'fixture/$id/photo.jpg',
              ),
            ),
          );
          await tester.pumpAndSettle();
        }
        final next = find.widgetWithText(FilledButton, 'Enviar mensaje');
        expect(tester.widget<FilledButton>(next).onPressed, isNull);
        expect(find.text('Continuar en correo'), findsNothing);
        await tester.enterText(
          find.byType(TextField).last,
          'Necesito ayuda con mi cuenta.',
        );
        await tester.pumpAndSettle();
        expect(tester.widget<FilledButton>(next).onPressed, isNotNull);
        if (spec.$1.contains('-keyboard')) {
          tester.view.viewInsets = const FakeViewPadding(bottom: 300);
          addTearDown(tester.view.resetViewInsets);
          await tester.pumpAndSettle();
        }
        await tester.ensureVisible(next);
        await tester.pumpAndSettle();
        expect(next.hitTestable(), findsOneWidget);
        expect(find.text('Recibimos tu mensaje.'), findsNothing);
        if (!large &&
            !photoState &&
            !receiptState &&
            !spec.$1.contains('-keyboard')) {
          expect(
            tester.getSize(find.byType(DropdownButtonFormField<int>)).height,
            closeTo(45, .1),
          );
          expect(
            tester.getSize(find.byType(TextField).first).height,
            closeTo(44, .1),
          );
          expect(
            tester.getSize(find.byType(TextField).last).height,
            closeTo(96, .1),
          );
          final card = tester.getRect(
            find.byKey(const ValueKey('help-support-card')),
          );
          expect(card.height, closeTo(505.59375, .5));
          expect(
            tester.getCenter(find.byTooltip('Cerrar')).dx,
            closeTo(331.71875, .1),
          );
          expect(
            tester.getCenter(find.byTooltip('Cerrar')).dy - card.top,
            closeTo(24, .1),
          );
          expect(
            tester
                .widget<FilledButton>(next)
                .style!
                .backgroundColor!
                .resolve({}),
            const Color(0xfff7cb2d),
          );
        }
        if (photoState) {
          final attach = find.widgetWithText(
            OutlinedButton,
            'Adjuntar imagen (opcional)',
          );
          await tester.ensureVisible(attach);
          await tester.pumpAndSettle();
          await tester.tap(attach);
          // Image preparation runs in a real isolate. Keep servicing real time
          // until it finishes instead of settling an animated loading state.
          for (
            var attempt = 0;
            attempt < 200 && find.text('Cambiar imagen').evaluate().isEmpty;
            attempt++
          ) {
            await tester.runAsync(() async {
              await Future<void>.delayed(const Duration(milliseconds: 50));
            });
            await tester.pump();
          }
          expect(find.text('Cambiar imagen'), findsOneWidget);
          await tester.pumpAndSettle();
          expect(find.text('Cambiar imagen'), findsOneWidget);
          expect(find.byType(Image), findsOneWidget);
          await tester.runAsync(
            () => precacheImage(
              tester.widget<Image>(find.byType(Image)).image,
              tester.element(find.byType(Image)),
            ),
          );
          await tester.pumpAndSettle();
          await tester.ensureVisible(next);
          await tester.pumpAndSettle();
        }
        if (receiptState) {
          await tester.tap(next);
          await tester.pumpAndSettle();
          expect(find.text('Recibimos tu mensaje.'), findsOneWidget);
          expect(find.text('Entendido'), findsOneWidget);
          expect(find.text('Enviar mensaje'), findsNothing);
        }
        expect(tester.takeException(), isNull);
      }
      if (spec.$1.startsWith('help-center-rules')) {
        final rules = find.widgetWithText(
          OutlinedButton,
          'Cómo funcionan los apoyos',
        );
        await tester.ensureVisible(rules);
        await tester.pumpAndSettle();
        await tester.tap(rules);
        await tester.pumpAndSettle();
        final heading = find.text('Cuando apoyas a un caso');
        await tester.scrollUntilVisible(
          heading,
          150,
          scrollable: find.byType(Scrollable).first,
        );
        await Scrollable.ensureVisible(tester.element(heading), alignment: .1);
        await tester.pumpAndSettle();
        expect(
          find.widgetWithText(TextButton, 'Cuando apoyas a un caso'),
          findsNothing,
        );
        expect(find.textContaining('gastos ya pagados'), findsOneWidget);
        expect(tester.takeException(), isNull);
      }
      if (spec.$1.startsWith('help-center-footer')) {
        final footer = find.widgetWithText(TextButton, 'Aviso de privacidad');
        await tester.scrollUntilVisible(
          footer,
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await Scrollable.ensureVisible(tester.element(footer), alignment: 1);
        await tester.pumpAndSettle();
        expect(footer.hitTestable(), findsOneWidget);
        expect(tester.takeException(), isNull);
      }
      if (spec.$1.startsWith('help-center-adoption')) {
        final topic = find.widgetWithText(OutlinedButton, 'Adoptar');
        await tester.ensureVisible(topic);
        await tester.pumpAndSettle();
        expect(topic.hitTestable(), findsOneWidget);
        await tester.tap(topic);
        await tester.pumpAndSettle();
        final faq = find.text('¿Cómo contacto a una rescatista?');
        await tester.ensureVisible(faq);
        await tester.pumpAndSettle();
        expect(faq.hitTestable(), findsOneWidget);
        await tester.tap(faq);
        await tester.pumpAndSettle();
        final answer = find.textContaining('La conversación sólo es visible');
        expect(answer, findsOneWidget);
        await tester.ensureVisible(answer);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }
      if (spec.$1.startsWith('help-center-account-')) {
        Future<void> reveal(Finder target, {double alignment = .5}) async {
          if (target.evaluate().isEmpty) {
            await tester.scrollUntilVisible(
              target,
              150,
              scrollable: find.byType(Scrollable).first,
            );
          }
          await Scrollable.ensureVisible(
            tester.element(target),
            alignment: alignment,
          );
          await tester.pumpAndSettle();
          expect(target.hitTestable(), findsOneWidget);
        }

        final topic = find.widgetWithText(OutlinedButton, 'Mi cuenta');
        await reveal(topic);
        await tester.tap(topic);
        await tester.pumpAndSettle();
        final editing = spec.$1.startsWith('help-center-account-edit');
        final faq = find.text(
          editing ? '¿Cómo edito mis datos?' : '¿Cómo elimino mi cuenta?',
        );
        await reveal(faq);
        await tester.tap(faq);
        await tester.pumpAndSettle();
        if (large || editing) {
          final answer = find
              .descendant(
                of: find.ancestor(of: faq, matching: find.byType(Column)).first,
                matching: find.byType(Text),
              )
              .last;
          await Scrollable.ensureVisible(tester.element(answer), alignment: .1);
          await tester.pumpAndSettle();
          if (!editing) {
            await tester.runAsync(
              () => saveCapture(key, '${out.path}/${spec.$1}-answer.png'),
            );
          }
        }
        if (!editing) {
          final deletion = find.widgetWithText(
            OutlinedButton,
            'Eliminar mi cuenta',
          );
          await reveal(deletion, alignment: 1);
        }
        expect(tester.takeException(), isNull);
      }
      if (spec.$1.startsWith('public-profile-editor-keyboard')) {
        tester.view.viewInsets = const FakeViewPadding(bottom: 300);
        final facebook = find.byKey(
          const ValueKey('public-profile-Facebook (https://)'),
        );
        await tester.scrollUntilVisible(
          facebook,
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.enterText(facebook, 'https://facebook.com/refugio');
        await tester.pumpAndSettle();
        final save = find.widgetWithText(FilledButton, 'Guardar borrador');
        await tester.scrollUntilVisible(
          save,
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.ensureVisible(save);
        await tester.pumpAndSettle();
        expect(save.hitTestable(), findsOneWidget);
        expect(tester.getBottomRight(save).dy, lessThanOrEqualTo(340));
        await tester.tap(save);
        await tester.pumpAndSettle();
        expect(find.text('Guardamos tu borrador.'), findsOneWidget);
        expect(tester.takeException(), isNull);
      }
      if (spec.$1.startsWith('profile-overview-store')) {
        final title = find.text('Croquetas con amor');
        if (spec.$1.endsWith('-large')) {
          await tester.scrollUntilVisible(
            title,
            250,
            scrollable: find.byType(Scrollable).first,
          );
          await Scrollable.ensureVisible(tester.element(title), alignment: .1);
          await tester.pumpAndSettle();
        } else if (find.text('Sé un Guardián').evaluate().isNotEmpty) {
          expect(
            tester.getTopLeft(title).dy,
            greaterThan(tester.getBottomLeft(find.text('Sé un Guardián')).dy),
          );
        }
        expect(title, findsOneWidget);
        expect(find.text('Ver más').hitTestable(), findsOneWidget);
      }
      if (spec.$1.startsWith('basic-info-saved')) {
        final save = find.widgetWithText(FilledButton, 'Guardar cambios');
        await tester.ensureVisible(save);
        await tester.pumpAndSettle();
        await tester.tap(save);
        await tester.pumpAndSettle();
        expect(find.text('Cambios guardados'), findsOneWidget);
      }
      if (spec.$1 == 'basic-info-validation') {
        await tester.enterText(find.byType(TextFormField).first, '');
        await tester.pump();
        final save = find.widgetWithText(FilledButton, 'Guardar cambios');
        expect(tester.widget<FilledButton>(save).onPressed, isNull);
        expect(
          tester.widget<TextField>(find.byType(TextField).at(2)).readOnly,
          isTrue,
        );
        expect(
          find.text('Correo vinculado a tu cuenta registrada'),
          findsOneWidget,
        );
        expect(find.text('Cambios guardados'), findsNothing);
        await tester.ensureVisible(find.byType(TextFormField).first);
        await tester.tap(find.byType(TextFormField).first);
        await tester.pumpAndSettle();
      }
      if (spec.$1.startsWith('basic-info-keyboard')) {
        tester.view.viewInsets = const FakeViewPadding(bottom: 300);
        await tester.ensureVisible(find.byType(TextFormField).last);
        await tester.enterText(
          find.byType(TextFormField).last,
          'Ciudad de México, CDMX',
        );
        await tester.pumpAndSettle();
        final save = find.widgetWithText(FilledButton, 'Guardar cambios');
        await tester.ensureVisible(save);
        await tester.pumpAndSettle();
        expect(save.hitTestable(), findsOneWidget);
        expect(tester.getBottomRight(save).dy, lessThanOrEqualTo(340));
        expect(tester.takeException(), isNull);
      }
      if (spec.$1.startsWith('chat-keyboard')) {
        tester.view.viewInsets = const FakeViewPadding(bottom: 300);
        await tester.enterText(
          find.byType(TextField),
          'Quiero conocer a Luna.',
        );
        await tester.pumpAndSettle();
        expect(
          tester.getBottomRight(find.byTooltip('Enviar mensaje')).dy,
          lessThanOrEqualTo(tester.view.physicalSize.height - 300),
        );
      }
      if (spec.$1.startsWith('public-profile-report-reference')) {
        final report = find.byTooltip('Reportar');
        if (report.hitTestable().evaluate().isEmpty) {
          await Scrollable.ensureVisible(
            tester.element(report),
            alignment: .35,
          );
        }
        await tester.pumpAndSettle();
        expect(report.hitTestable(), findsOneWidget);
        await tester.tap(report);
        await tester.pumpAndSettle();
        expect(find.text('Reportar rescatista'), findsOneWidget);
        if (spec.$1.contains('keyboard')) {
          tester.view.viewInsets = const FakeViewPadding(bottom: 300);
          await tester.enterText(
            find.byType(TextField),
            'Información del perfil incorrecta',
          );
          await tester.pumpAndSettle();
          final send = find.widgetWithText(FilledButton, 'Enviar reporte');
          await tester.ensureVisible(send);
          await tester.pumpAndSettle();
          expect(send.hitTestable(), findsOneWidget);
          expect(tester.getBottomRight(send).dy, lessThanOrEqualTo(340));
        }
        if (spec.$1.contains('error') || spec.$1.contains('sending')) {
          await tester.enterText(
            find.byType(TextField),
            'Información del perfil incorrecta',
          );
          final send = find.descendant(
            of: find.byType(Dialog),
            matching: find.byType(FilledButton),
          );
          await tester.ensureVisible(send);
          await tester.pumpAndSettle();
          await tester.tap(send);
          if (spec.$1.contains('sending')) {
            await tester.pump(const Duration(milliseconds: 300));
            expect(find.byType(CircularProgressIndicator), findsOneWidget);
            expect(tester.widget<FilledButton>(send).onPressed, isNull);
          } else {
            await tester.pumpAndSettle();
            expect(
              find.text(
                'No pudimos completar la solicitud. Comprueba tu conexión y vuelve a intentar.',
              ),
              findsOneWidget,
            );
            expect(
              tester.widget<TextField>(find.byType(TextField)).controller!.text,
              'Información del perfil incorrecta',
            );
            await tester.ensureVisible(send);
            await tester.pumpAndSettle();
          }
        }
        expect(tester.takeException(), isNull);
      }
      if (spec.$1.startsWith('public-profile-adoptions')) {
        expect(find.byType(PublicProfileIdentity), findsOneWidget);
        final adoptionTab = find.widgetWithText(TextButton, 'Adopción');
        await Scrollable.ensureVisible(
          tester.element(adoptionTab),
          alignment: .3,
        );
        await tester.pumpAndSettle();
        expect(adoptionTab.hitTestable(), findsOneWidget);
        await tester.tap(adoptionTab);
        for (var phase = 0; phase < 3; phase++) {
          await tester.pump(const Duration(seconds: 1));
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 100)),
          );
        }
        await tester.pumpAndSettle();
        final adoption = find.byKey(const ValueKey('public-adoption-post'));
        expect(adoption, findsOneWidget);
        await tester.ensureVisible(adoption);
        await tester.pumpAndSettle();
        expect(adoption.hitTestable(), findsOneWidget);
        final photo = find.descendant(
          of: adoption,
          matching: find.byType(RawImage),
        );
        expect(photo, findsOneWidget);
        expect(tester.widget<RawImage>(photo).image, isNotNull);
        if (spec.$1.contains('-filter')) {
          final filter = find.widgetWithText(OutlinedButton, 'Filtrar');
          await tester.ensureVisible(filter);
          await tester.pumpAndSettle();
          expect(filter.hitTestable(), findsOneWidget);
          await tester.tap(filter);
          await tester.pumpAndSettle();
          expect(find.text('Filtros'), findsOneWidget);
          expect(find.text('Aplicar filtros'), findsOneWidget);
          final barrier = tester
              .widgetList<ModalBarrier>(find.byType(ModalBarrier))
              .where((item) => item.color != null)
              .last;
          expect(barrier.color, const Color(0x29000000));
        }
      }
      if (spec.$1.startsWith('public-profile-metrics')) {
        final target = spec.$1.contains('-stats')
            ? find.text('Casos de donación')
            : find.textContaining('Numeralia de lo que');
        await Scrollable.ensureVisible(tester.element(target), alignment: .15);
        await tester.pumpAndSettle();
      }
      if (spec.$1.startsWith('public-profile-cases')) {
        await Scrollable.ensureVisible(
          tester.element(find.text('Casos')),
          alignment: .3,
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Casos'));
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text('Ver caso'));
        await tester.pumpAndSettle();
      }
      if (spec.$1 == 'support-home') {
        // Closed f693 dock at 377x852: 92px bottom reserve, 52px CTA,
        // and 36/21px insets for 17px Inter, 24px padding and a 2px border.
        // The former symmetric 36px inset predates the current CTA width.
        final cta = tester.getRect(
          find.byKey(const ValueKey('guardian-support-cta')),
        );
        final price = tester.getRect(find.text('Desde \$20 / mes'));
        expect(cta.top, closeTo(708, 1));
        expect(cta.height, closeTo(52, 1));
        expect(
          cta.right,
          closeTo(
            tester.view.physicalSize.width / tester.view.devicePixelRatio - 21,
            1,
          ),
        );
        expect(price.left, closeTo(36, 1));
        expect(price.center.dy, closeTo(cta.center.dy, 1));
        expect(price.right, lessThan(cta.left));
      }
      if (spec.$1 == 'support-home-empty') {
        // Same closed f693 dock contract as the populated screen. With no
        // eligible cases the rings disappear; registration stays reachable.
        expect(find.byType(SupportCaseRing), findsNothing);
        expect(
          find.bySemanticsLabel(
            'No hay casos para apoyar. Por ahora no hay gastos aprobados disponibles.',
          ),
          findsOneWidget,
        );
        expect(find.text('Ayudar se siente bien'), findsNothing);
        final hero = tester.getRect(find.byType(GuardianSupportCard));
        final cta = tester.getRect(
          find.byKey(const ValueKey('guardian-support-cta')),
        );
        // f693 removed the inactive heading; preserve the full poster and dock.
        expect(hero.width, closeTo(321, 1));
        expect(hero.height, greaterThan(300));
        expect(cta.top, closeTo(708, 1));
        expect(cta.height, closeTo(52, 1));
        expect(hero.bottom + 12, lessThanOrEqualTo(cta.top + 1));
        expect(cta.bottom, lessThanOrEqualTo(852 - 92));
      }
      if (spec.$1 == 'adoption-empty') {
        // Effective b9f6d5f warm-trust DOM at377x852, DPR1.25.
        final card = tester.getRect(
          find.byKey(const ValueKey('discovery-empty-card')),
        );
        final action = tester.getRect(
          find.widgetWithText(FilledButton, 'Ir a Apoyar'),
        );
        debugPrint(
          'Empty metrics: card=$card action=$action title=${tester.getRect(find.byKey(const ValueKey('discovery-empty-heading')))}',
        );
        expect(card.top, closeTo(144.8, 1));
        expect(card.width, closeTo(320, 1));
        // CSS hairlines round to .8px at DPR1.25; Flutter paints1px here.
        expect(card.height, closeTo(276.1, 1));
        expect(action.top, closeTo(336.1, 1));
        expect(action.width, closeTo(270.4, 1));
      }
      if (spec.$1 == 'guardian-promotion-controls-large') {
        final dot = find.byWidgetPredicate(
          (widget) =>
              widget is Semantics &&
              widget.properties.label == 'Ir a la página 3 de 3',
        );
        await tester.ensureVisible(dot);
        await tester.tap(dot);
        await tester.pumpAndSettle();
      }
      if (spec.$1 == 'guardian-promotion-join-large') {
        await tester.ensureVisible(find.text('Unirme como Guardián'));
        await tester.pumpAndSettle();
      }
      if (spec.$1 == 'guardian-promotion-second' ||
          spec.$1 == 'guardian-promotion-reports') {
        final index = spec.$1.endsWith('reports') ? 3 : 2;
        final dot = find.byWidgetPredicate(
          (widget) =>
              widget is Semantics &&
              widget.properties.label == 'Ir a la página $index de 3',
        );
        await tester.ensureVisible(dot);
        await tester.tap(dot);
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text('Conviértete en Guardián'));
        await tester.drag(
          find.byType(SingleChildScrollView).first,
          const Offset(0, 200),
        );
        await tester.pumpAndSettle();
      }
      if (spec.$1.startsWith('guardian-billing-enrollment')) {
        await tester.tap(find.text('Suscribirme'));
        await tester.pumpAndSettle();
        if (spec.$1.contains('custom')) {
          await tester.ensureVisible(find.text('Otra cantidad'));
          await tester.tap(find.text('Otra cantidad'));
          await tester.pumpAndSettle();
          await tester.enterText(
            find.byKey(const ValueKey('guardian-enrollment-custom-amount')),
            spec.$1.contains('minimum20') ? '20.00' : '75.25',
          );
          await tester.pumpAndSettle();
          if (!large && !spec.$1.contains('minimum20')) {
            FocusManager.instance.primaryFocus?.unfocus();
            Scrollable.of(
              tester.element(
                find.byKey(const ValueKey('guardian-enrollment-custom-amount')),
              ),
            ).position.jumpTo(0);
            await tester.pumpAndSettle();
            expect(
              InputDecorator.containerOf(
                tester.element(
                  find.descendant(
                    of: find.byKey(
                      const ValueKey('guardian-enrollment-custom-amount'),
                    ),
                    matching: find.byType(EditableText),
                  ),
                ),
              )!.size.height,
              closeTo(75.2, 1),
            );
          }
        }
        if (spec.$1.contains('confirmation')) {
          await tester.ensureVisible(find.text('Activar en Stripe'));
          await tester.pumpAndSettle();
        }
      }
      if (spec.$1 == 'guardian-billing-history-large') {
        await tester.ensureVisible(find.text('Historial de pagos'));
        await Scrollable.ensureVisible(
          tester.element(find.text('Historial de pagos')),
          alignment: .1,
        );
        await tester.pumpAndSettle();
      }
      if (spec.$1.startsWith('guardian-activation-') && large) {
        final label = spec.$1.contains('failed')
            ? 'Intentar de nuevo'
            : 'Volver a Apoyar';
        final text = tester.getRect(find.text(label));
        final button = tester.getRect(find.widgetWithText(FilledButton, label));
        expect(text.top, greaterThanOrEqualTo(button.top));
        expect(text.bottom, lessThanOrEqualTo(button.bottom));
        await tester.ensureVisible(find.text('Volver a Apoyar'));
        await tester.pumpAndSettle();
      }
      if (spec.$1 == 'guardian-billing-receipt') {
        await tester.ensureVisible(find.text('Suscripción').first);
        await tester.tap(find.text('Suscripción').first);
        await tester.pumpAndSettle();
        await Scrollable.ensureVisible(
          tester.element(find.text('Neto asignado: \$43.14 MXN')),
          alignment: .2,
        );
        await tester.pumpAndSettle();
      }
      if (spec.$1.startsWith('guardian-billing-amount')) {
        await tester.ensureVisible(find.text('Cambiar cantidad'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Cambiar cantidad'));
        await tester.pumpAndSettle();
        expect(find.text('Guardar nueva cantidad'), findsOneWidget);
        if (spec.$1.contains('minimum20')) {
          await tester.ensureVisible(find.byType(TextField));
          await tester.enterText(find.byType(TextField), '20.00');
          await tester.pumpAndSettle();
        }
        if (spec.$1.contains('-tile-')) {
          final tile = find.text('Aportación mensual').first;
          await Scrollable.ensureVisible(tester.element(tile), alignment: .1);
          await tester.pumpAndSettle();
        }
      }
      if (spec.$1.startsWith('guardian-billing-cancel')) {
        await tester.ensureVisible(find.text('Cancelar suscripción'));
        await tester.tap(find.text('Cancelar suscripción'));
        await tester.pumpAndSettle();
      }
      if (spec.$1.contains('minimum20')) {
        final field = find.byType(TextField);
        expect(tester.widget<TextField>(field).controller!.text, '20.00');
        FocusManager.instance.primaryFocus?.unfocus();
        await Scrollable.ensureVisible(tester.element(field), alignment: .15);
        await tester.pumpAndSettle();
        await tester.runAsync(
          () => saveCapture(key, '${out.path}/${spec.$1}-input.png'),
        );
        final consent = find.byType(CheckboxListTile);
        await tester.ensureVisible(consent);
        await tester.pumpAndSettle();
        expect(consent.hitTestable(), findsOneWidget);
        if (!tester.widget<CheckboxListTile>(consent).value!) {
          await tester.tap(consent);
          await tester.pumpAndSettle();
        }
        expect(tester.widget<CheckboxListTile>(consent).value, true);
        await tester.runAsync(
          () => saveCapture(key, '${out.path}/${spec.$1}-consent.png'),
        );
        await tester.ensureVisible(
          find.text(
            spec.$1.startsWith('guardian-billing-enrollment')
                ? 'Activar en Stripe'
                : 'Guardar nueva cantidad',
          ),
        );
        await tester.pumpAndSettle();
      }
      if (spec.$1.startsWith('contribution-result')) {
        await tester.ensureVisible(find.text('Confirmar en Stripe'));
        await tester.tap(find.text('Confirmar en Stripe'));
        await tester.pumpAndSettle();
        final heading = spec.$1.contains('confirmed')
            ? 'Pago exitoso'
            : spec.$1.contains('refunded')
            ? 'Pago devuelto'
            : spec.$1.contains('canceled')
            ? 'Pago cancelado'
            : 'Pago en procesamiento';
        expect(find.text(heading), findsOneWidget);
      }
      if (spec.$1.startsWith('contribution-waiting')) {
        await tester.ensureVisible(find.text('Confirmar en Stripe'));
        await tester.tap(find.text('Confirmar en Stripe'));
        await tester.pump(const Duration(milliseconds: 300));
        await Scrollable.ensureVisible(
          tester.element(find.text('Confirmar en Stripe')),
          alignment: .35,
        );
        await tester.pump(const Duration(milliseconds: 250));
      }
      if (spec.$1.startsWith('adoption-support')) {
        for (var i = 0; i < 2; i++) {
          await Scrollable.ensureVisible(
            tester.element(find.byTooltip('Pasar').last),
          );
          await tester.pumpAndSettle();
          await tester.tap(find.byTooltip('Pasar').hitTestable());
          await tester.pumpAndSettle();
        }
      }
      if (spec.$1.startsWith('adoption-support')) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 300)),
        );
        await tester.pumpAndSettle();
      }
      if (spec.$1 == 'match-threads-large') {
        await tester.scrollUntilVisible(
          find.text('Perfecto. ¿Cuándo podrías visitarlo?'),
          150,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
      }
      if (spec.$1.startsWith('match-all')) {
        await tester.tap(find.text('Ver más'));
        await tester.pumpAndSettle();
      }
      if (spec.$1 == 'match-empty-large') {
        await tester.scrollUntilVisible(
          find.text('Descubrir'),
          150,
          scrollable: find.byType(Scrollable).first,
        );
        await Scrollable.ensureVisible(
          tester.element(find.text('Descubrir')),
          alignment: .35,
        );
        await tester.pumpAndSettle();
      }
      if (spec.$1.startsWith('case-detail-planned')) {
        await tester.scrollUntilVisible(
          find.text('Tratamiento revisado'),
          150,
          scrollable: find.byType(Scrollable).first,
        );
        await Scrollable.ensureVisible(
          tester.element(find.text('Costos estimados')),
          alignment: .1,
        );
        await tester.pumpAndSettle();
      }
      if (spec.$1.startsWith('case-detail-amount')) {
        await tester.tap(find.text('Quiero apoyar'));
        await tester.pumpAndSettle();
        if (!large) {
          expect(tester.getSize(find.byType(TextField)).height, closeTo(52, 1));
          expect(
            tester.getSize(find.text('Otra cantidad:')).height,
            closeTo(18.4, 1),
          );
        }
      }
      if (spec.$1.startsWith('case-detail-expenses')) {
        if (spec.$1.contains('-footer-')) {
          final title = find.text('Desparasitante');
          await tester.scrollUntilVisible(
            title,
            150,
            scrollable: find.byType(Scrollable).first,
          );
          await Scrollable.ensureVisible(tester.element(title), alignment: .1);
          await tester.pumpAndSettle();
        } else {
          final card = find.byWidgetPredicate(
            (w) =>
                w is Semantics &&
                w.properties.label == 'Ocultar evidencia de Cirugía',
          );
          await tester.scrollUntilVisible(
            card,
            150,
            scrollable: find.byType(Scrollable).first,
          );
          await Scrollable.ensureVisible(tester.element(card), alignment: .1);
          await tester.pumpAndSettle();
        }
      }
      if (spec.$1.startsWith('notifications-reference-header-focus')) {
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('reference-keyboard-outline')),
          findsOneWidget,
        );
      }
      if (spec.$1.startsWith('support-home-error-retry')) {
        final retry = find.text('Volver a intentar');
        await tester.scrollUntilVisible(
          retry,
          150,
          scrollable: find.byType(Scrollable).first,
        );
        await Scrollable.ensureVisible(tester.element(retry), alignment: .3);
        await tester.pumpAndSettle();
        expect(retry.hitTestable(), findsOneWidget);
      }
      if (spec.$1.startsWith('support-home-notification-focus')) {
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('reference-keyboard-outline')),
          findsOneWidget,
        );
      }
      if (spec.$1.startsWith('support-home-case-focus')) {
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('reference-keyboard-outline')),
          findsOneWidget,
        );
      }
      if (spec.$1.startsWith('support-home-guardian-')) {
        final dock = spec.$1.contains('-dock-');
        final target = dock
            ? find.byType(GuardianSupportDock)
            : find.byKey(const ValueKey('guardian-support-card-action'));
        if (target.evaluate().isEmpty) {
          await tester.scrollUntilVisible(
            target,
            150,
            scrollable: find.byType(Scrollable).first,
          );
          await tester.pumpAndSettle();
        }
        await Scrollable.ensureVisible(tester.element(target), alignment: .5);
        await tester.pumpAndSettle();
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        final gesture = find
            .descendant(of: target, matching: find.byType(GestureDetector))
            .first;
        Focus.of(tester.element(gesture)).requestFocus();
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('reference-keyboard-outline')),
          findsOneWidget,
        );
        if (spec.$1 == 'support-home-guardian-card-motion') {
          final deck = find.byKey(const ValueKey('guardian-support-carousel'));
          final action = find.byKey(
            const ValueKey('guardian-support-card-action'),
          );
          Matrix4 matrix() => tester
              .widget<Transform>(
                find
                    .descendant(of: deck, matching: find.byType(Transform))
                    .first,
              )
              .transform;
          final frames = <Map<String, Object>>[];
          final started = tester.binding.clock.now();
          Future<void> frame(String name, int elapsed) async {
            frames.add({
              'frame': name,
              'requested_pump_ms': elapsed,
              'elapsed_ms': tester.binding.clock
                  .now()
                  .difference(started)
                  .inMilliseconds,
              'translation_x': matrix().storage[12],
              'matrix': matrix().storage.toList(),
              'image_label':
                  tester.widget<Semantics>(action).properties.label ?? '',
            });
            await tester.runAsync(
              () => saveCapture(key, '${out.path}/${spec.$1}-$name.png'),
            );
          }

          expect(
            tester.widget<Semantics>(action).properties.label,
            'Sé un Guardián. Imagen 1 de 3',
          );
          await frame('before', 0);
          final swipe = await tester.startGesture(
            tester.getTopLeft(deck) + const Offset(150, 100),
          );
          await swipe.moveBy(const Offset(-30, 0));
          await tester.pump();
          await swipe.moveBy(const Offset(-180, 0));
          await tester.pump(const Duration(milliseconds: 16));
          expect(matrix().storage[12], lessThan(-110));
          await frame('held', 16);
          await swipe.up();
          var previous = 0;
          for (final elapsed in [50, 100, 150, 200, 250, 280]) {
            await tester.pump(Duration(milliseconds: elapsed - previous));
            await frame('exit-$elapsed', 16 + elapsed);
            previous = elapsed;
          }
          await tester.pumpAndSettle();
          expect(
            tester.widget<Semantics>(action).properties.label,
            'Sé un Guardián. Imagen 2 de 3',
          );
          expect(matrix().storage[12], closeTo(0, .01));
          expect(
            GoRouter.of(tester.element(deck)).state.uri.path,
            '/rescue-cases',
          );
          await frame('settled', 296);
          await tester.runAsync(
            () =>
                File('${out.path}/${spec.$1}-frames.json')
                    .writeAsString(jsonEncode(frames)),
          );
        }
      }
      if (spec.$1 == 'support-home-large') {
        await tester.scrollUntilVisible(
          find.text('Suscríbete ahora'),
          150,
          scrollable: find.byType(Scrollable).first,
        );
        await Scrollable.ensureVisible(
          tester.element(find.text('Suscríbete ahora')),
          alignment: .5,
        );
        await tester.pumpAndSettle();
      }
      if (spec.$1.startsWith('chat-detail-focus')) {
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pumpAndSettle();
        expect(
          find.descendant(
            of: find.byKey(const ValueKey('chat-detail-link')),
            matching: find.byKey(const ValueKey('reference-keyboard-outline')),
          ),
          findsOneWidget,
        );
      }
      if (displayZoom) {
        if (large) {
          await tester.drag(
            find
                .descendant(
                  of: find.byType(DiscoveryScreen),
                  matching: find.byType(Scrollable),
                )
                .first,
            const Offset(0, -600),
          );
          await tester.pumpAndSettle();
        }
        final nav = tester.getRect(find.byType(DopmiBottomBar));
        final controls = find.descendant(
          of: find.byKey(const ValueKey('discovery-motion-post')),
          matching: find.descendant(
            of: find.byType(DiscoveryControls),
            matching: find.byType(IconButton),
          ),
        );
        expect(controls, findsNWidgets(3));
        final metrics = <String, Object>{
          'navigation_top': nav.top,
          'text_scale': large ? 2 : 1.3,
          'actions': [
            for (var index = 0; index < 3; index++)
              {
                'label': tester.widget<IconButton>(controls.at(index)).tooltip,
                'top': tester.getRect(controls.at(index)).top,
                'bottom': tester.getRect(controls.at(index)).bottom,
                'overlaps_navigation': tester
                    .getRect(controls.at(index))
                    .overlaps(nav),
              },
          ],
        };
        await tester.runAsync(
          () =>
              File('${out.path}/${spec.$1}-metrics.json')
                  .writeAsString(jsonEncode(metrics)),
        );
      }
      if (spec.$1.startsWith('chat-bubbles')) {
        await tester.scrollUntilVisible(
          find.text('Hola, gracias por interesarte en Luna.'),
          150,
          scrollable: find.byType(Scrollable).first,
        );
        await Scrollable.ensureVisible(
          tester.element(find.text('Hola, gracias por interesarte en Luna.')),
          alignment: .15,
        );
        await tester.pumpAndSettle();
        final metrics = <String, Object>{};
        for (final entry in {
          'composer': find.byType(TextField),
          'send': find.byTooltip('Enviar mensaje'),
        }.entries) {
          expect(entry.value, findsOneWidget);
          final rect = tester.getRect(entry.value);
          metrics[entry.key] = {
            'x': rect.left,
            'y': rect.top,
            'width': rect.width,
            'height': rect.height,
          };
        }
        await tester.runAsync(
          () =>
              File('${out.path}/${spec.$1}-metrics.json')
                  .writeAsString(jsonEncode(metrics)),
        );
      }
      if (spec.$1.startsWith('adoption-female')) {
        if (large) {
          final outer = tester
              .state<ScrollableState>(find.byType(Scrollable).first)
              .position;
          outer.jumpTo(outer.maxScrollExtent);
          await tester.pumpAndSettle();
        }
        for (final label in ['Hembra', 'Mediana', 'Juguetona']) {
          expect(find.text(label).hitTestable(), findsOneWidget);
        }
        for (final action in [
          'Pasar',
          'Ver detalle de la mascota',
          'Me gusta',
        ]) {
          expect(find.byTooltip(action).hitTestable(), findsOneWidget);
        }
      }
      if (spec.$1 == 'adoption-end') {
        expect(community.discoveryItems!.length, 4);
        expect(
          community.discoveryItems!.map((post) => post.id).toSet().length,
          4,
        );
        for (var i = 0; i < 4; i++) {
          await tester.tap(find.byTooltip('Pasar').hitTestable());
          await tester.pumpAndSettle();
        }
        expect(
          find.text('Nuestra manada llegó hasta aquí por ahora'),
          findsOneWidget,
        );
        final title = find.text('Nuestra manada llegó hasta aquí por ahora');
        final card = tester.getRect(
          find.ancestor(of: title, matching: find.byType(DecoratedBox)).first,
        );
        await tester.runAsync(
          () => File('${out.path}/adoption-end-source889-metrics.json')
              .writeAsString(
                jsonEncode({
                  'source_sha': '889c096ade9479b348530db7ba169f023b472ab9',
                  'publications': ['Rocky', 'Toby', 'Canela', 'Bruno'],
                  'photos': [
                    'rocky.png',
                    'toby.png',
                    'luna-card.png',
                    'rocky.png',
                  ],
                  'card': {
                    'x': card.left,
                    'y': card.top,
                    'width': card.width,
                    'height': card.height,
                  },
                }),
              ),
        );
      }
      if (spec.$1.startsWith('adoption-contact')) {
        await Scrollable.ensureVisible(
          tester.element(find.byTooltip('Ver detalle de la mascota').last),
          alignment: .25,
        );
        await tester.pumpAndSettle();
        await tester.tap(
          find.byTooltip('Ver detalle de la mascota').hitTestable(),
        );
        await tester.pumpAndSettle();
        await Scrollable.ensureVisible(
          tester.element(find.text('Quiero saber más')),
          alignment: .25,
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Quiero saber más'));
        await tester.pumpAndSettle();
      }
      if (spec.$1.startsWith('adoption-filters')) {
        await tester.tap(find.byTooltip('Filtros'));
        await tester.pumpAndSettle();
        for (final label in const [
          'Alegre',
          'Juguetón',
          'Tranquilo',
          'Nervioso',
          'Dormilón',
          'Protector',
          'Obediente',
          'Cariñoso',
          'Tímido',
        ]) {
          expect(
            find.descendant(
              of: find.byType(Dialog),
              matching: find.text(label),
            ),
            findsOneWidget,
          );
        }
        if (large) {
          await tester.ensureVisible(find.text('Limpiar filtros'));
          await tester.pumpAndSettle();
        }
        final dialog = tester.getRect(
          find
              .descendant(
                of: find.byType(Dialog),
                matching: find.byType(Material),
              )
              .first,
        );
        await tester.runAsync(
          () => File('${out.path}/${spec.$1}-source889-metrics.json')
              .writeAsString(
                jsonEncode({
                  'source_sha': '889c096ade9479b348530db7ba169f023b472ab9',
                  'personality_count': 9,
                  'dialog': {
                    'x': dialog.left,
                    'y': dialog.top,
                    'width': dialog.width,
                    'height': dialog.height,
                  },
                }),
              ),
        );
      }
      if (spec.$1.startsWith('adoption-detail')) {
        for (final label in const [
          'Rocky',
          'Adulto',
          'Alegre',
          'Juguetón',
          'Social con niños',
          'Social con otras mascotas',
          'Necesita patio',
          'Vacunado',
          'Esterilizado',
        ]) {
          expect(find.text(label), findsOneWidget);
        }
        final cta = find.widgetWithText(FilledButton, 'Quiero saber más');
        expect(cta, findsOneWidget);
        final ctaRect = tester.getRect(cta);
        expect(ctaRect.bottom, (large ? 640 : 852) - 14);
        if (spec.$1 == 'adoption-detail-bottom' ||
            spec.$1.startsWith('adoption-detail-contact')) {
          await tester.ensureVisible(find.text('Reportar publicación'));
          await tester.pumpAndSettle();
        }
        if (spec.$1.startsWith('adoption-detail-contact')) {
          await tester.tap(cta);
          await tester.pumpAndSettle();
          expect(find.text('Conectar con Rocky'), findsOneWidget);
          if (large) {
            await tester.ensureVisible(find.text('Sí, contactar rescatista'));
            await tester.pumpAndSettle();
          }
        }
        await tester.runAsync(
          () =>
              File('${out.path}/${spec.$1}-source889-metrics.json')
                  .writeAsString(
                    jsonEncode({
                      'source_sha': '889c096ade9479b348530db7ba169f023b472ab9',
                      'fixture': 'rocky/male/large/adult/alegre+playful/children+pets+yard',
                      'photo_count': community.post.photos.length,
                      'contact': {
                        'x': ctaRect.left,
                        'y': ctaRect.top,
                        'width': ctaRect.width,
                        'height': ctaRect.height,
                      },
                    }),
                  ),
        );
      }
      if (spec.$1 == 'support-home-reference0962ebe-large' ||
          spec.$1 == 'support-home-reference0962ebe-samsung') {
        await tester.runAsync(
          () => saveCapture(key, '${out.path}/${spec.$1}-top.png'),
        );
        final outer = tester
            .state<ScrollableState>(find.byType(Scrollable).first)
            .position;
        final hero = find.byKey(const ValueKey('guardian-support-carousel'));
        await Scrollable.ensureVisible(tester.element(hero), alignment: 0);
        await tester.pumpAndSettle();
        await tester.runAsync(
          () => saveCapture(key, '${out.path}/${spec.$1}-hero.png'),
        );
        outer.jumpTo(outer.maxScrollExtent);
        await tester.pumpAndSettle();
        expect(find.text('Suscríbete ahora').hitTestable(), findsOneWidget);
      }
      if (spec.$1.startsWith('support-home-reference0962ebe')) {
        final cta = tester.getRect(
          find.byKey(const ValueKey('guardian-support-cta')),
        );
        expect(
          cta.bottom,
          lessThanOrEqualTo(
            tester.view.physicalSize.height / tester.view.devicePixelRatio - 92,
          ),
        );
        expect(find.text('Suscríbete ahora').hitTestable(), findsOneWidget);
      }
      if (spec.$1.startsWith('adoption-q38-09')) {
        await tester.runAsync(
          () => saveCapture(key, '${out.path}/${spec.$1}-top.png'),
        );
        final outer = tester
            .state<ScrollableState>(find.byType(Scrollable).first)
            .position;
        outer.jumpTo(outer.maxScrollExtent);
        await tester.pumpAndSettle();
        expect(find.text('Alegre').hitTestable(), findsOneWidget);
        for (final label in [
          'Pasar',
          'Ver detalle de la mascota',
          'Me gusta',
        ]) {
          final control = find.byTooltip(label).hitTestable();
          expect(control, findsOneWidget);
          expect(
            tester.getRect(control).bottom,
            lessThanOrEqualTo(tester.view.physicalSize.height - 92),
          );
        }
        await tester.runAsync(
          () => saveCapture(key, '${out.path}/${spec.$1}-actions.png'),
        );
      }
      if (spec.$1 == 'adoption-drag') {
        final gesture = await tester.startGesture(
          tester.getCenter(find.text('Rocky')),
        );
        await gesture.moveBy(const Offset(65, 0));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 180));
        await tester.runAsync(
          () => saveCapture(key, '${out.path}/${spec.$1}.png'),
        );
        await gesture.cancel();
        await tester.pumpAndSettle();
      }
      if (spec.$1 == 'profile-support') {
        await tester.drag(find.byType(ListView).first, const Offset(0, -1600));
        await tester.pumpAndSettle();
      }
      if (spec.$1 == 'transparency-criteria') {
        final target = find.text('Ver criterios');
        await tester.scrollUntilVisible(target, 300);
        await Scrollable.ensureVisible(tester.element(target), alignment: .25);
        await tester.pumpAndSettle();
        await tester.tap(target);
        await tester.pumpAndSettle();
      }
      if (spec.$1 == 'profile-mode-dialog') {
        final target = find.text('Publica un caso de adopción');
        await Scrollable.ensureVisible(tester.element(target), alignment: .25);
        await tester.pumpAndSettle();
        await tester.tap(target);
        await tester.pumpAndSettle();
        expect(find.byType(DonorModeDialog), findsOneWidget);
        final body = tester.getRect(
          find.descendant(
            of: find.byType(DonorModeDialog),
            matching: find.byType(SingleChildScrollView),
          ),
        );
        final cancel = tester.getRect(
          find.widgetWithText(TextButton, 'Ahora no'),
        );
        expect(
          body.height,
          660.71875,
          reason: 'Source mode dialog fractional line boxes',
        );
        expect(body.top, 95.640625);
        expect(
          cancel.height,
          40,
          reason: 'Source text-link-button normal minimum height',
        );
        await tester.runAsync(
          () => File('${out.path}/profile-mode-metrics.json').writeAsString(
            jsonEncode({
              'body': {
                'x': body.left,
                'y': body.top,
                'width': body.width,
                'height': body.height,
              },
              'textBlocks': [
                for (final element
                    in find
                        .descendant(
                          of: find.byType(DonorModeDialog),
                          matching: find.byType(Text),
                        )
                        .evaluate())
                  {
                    'text': (element.widget as Text).data,
                    'x': tester.getRect(find.byWidget(element.widget)).left,
                    'y': tester.getRect(find.byWidget(element.widget)).top,
                    'width': tester
                        .getRect(find.byWidget(element.widget))
                        .width,
                    'height': tester
                        .getRect(find.byWidget(element.widget))
                        .height,
                  },
              ],
              'cancel': {
                'x': cancel.left,
                'y': cancel.top,
                'width': cancel.width,
                'height': cancel.height,
              },
            }),
          ),
        );
      }
      if (spec.$1.startsWith('rescuer-home')) {
        expect(find.textContaining('Hola,'), findsOneWidget);
      }
      if (spec.$1 == 'rescuer-home-review-large') {
        // At 200% text the store banner can fill the viewport.
        final cases = find.byKey(const ValueKey('home-adoption-cases'));
        await tester.scrollUntilVisible(
          cases,
          180,
          scrollable: find.byType(Scrollable).first,
        );
        await Scrollable.ensureVisible(tester.element(cases), alignment: .92);
        await tester.pumpAndSettle();
        expect(cases.hitTestable(), findsOneWidget);
      }
      if (spec.$1.contains('reference-transfer-focus') &&
          !spec.$1.endsWith('-large')) {
        for (final label in ['Mi cuenta', 'Mi historial', '¿Dudas?']) {
          final access = find.widgetWithText(TextButton, label);
          final circle = find.descendant(
            of: access,
            matching: find.byWidgetPredicate(
              (widget) =>
                  widget is Container &&
                  widget.decoration is BoxDecoration &&
                  (widget.decoration as BoxDecoration).shape == BoxShape.circle,
            ),
          );
          expect(
            tester.getCenter(circle).dx,
            closeTo(tester.getCenter(access).dx, .5),
            reason:
                'Payment access icon is centered in its complete touch target: $label',
          );
        }
      }
      if (spec.$1.contains('reference-metric-focus') ||
          spec.$1.contains('reference-transfer-focus')) {
        // The old metric cards were retired in 9ced. Exercise their live
        // replacements: verification and the account/privacy entry point.
        expect(find.byType(RescuerProfileMetric), findsNothing);
        final target = spec.$1.contains('transfer')
            ? find.widgetWithText(TextButton, 'Mi cuenta')
            : find.byType(RescuerVerificationCard);
        await focusProfileCaptureTarget(tester, target);
        if (!spec.$1.contains('transfer')) {
          final outline = find.descendant(
            of: target,
            matching: find.byKey(const ValueKey('reference-keyboard-outline')),
          );
          expect(outline, findsOneWidget);
          expect(tester.getRect(outline), tester.getRect(target).inflate(5));
          expect(tester.getRect(outline).left, greaterThanOrEqualTo(0));
          expect(
            tester.getRect(outline).right,
            lessThanOrEqualTo(
              tester.view.physicalSize.width / tester.view.devicePixelRatio,
            ),
          );
        }
      }
      if (spec.$1 == 'rescuer-profile-reference-activity-focus') {
        final activity = find.byType(RescuerProfileActivity);
        final button = find.descendant(
          of: activity,
          matching: find.byType(FilledButton),
        );
        final outline = find.descendant(
          of: activity,
          matching: find.byKey(const ValueKey('reference-keyboard-outline')),
        );
        for (var i = 0; i < 12 && outline.evaluate().isEmpty; i++) {
          await tester.sendKeyEvent(LogicalKeyboardKey.tab);
          await tester.pump();
        }
        expect(outline, findsOneWidget);
        await Scrollable.ensureVisible(tester.element(button), alignment: .4);
        await tester.pumpAndSettle();
        expect(tester.getRect(outline), tester.getRect(button).inflate(5));
      }
      if (spec.$1.startsWith('match-threads-focus') ||
          spec.$1.startsWith('match-threads-photo-focus')) {
        await tester.scrollUntilVisible(
          find.byKey(const ValueKey('match-thread-list')),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        final row = find.byType(MatchThreadRow).first;
        if (spec.$1.startsWith('match-threads-photo')) {
          final image = find.descendant(
            of: row,
            matching: find.byType(RawImage),
          );
          expect(image, findsOneWidget);
          expect(tester.widget<RawImage>(image).image, isNotNull);
          expect(tester.getSize(image), const Size(48, 48));
        }
        await tester.ensureVisible(row);
        await tester.pumpAndSettle();
        final outline = find.descendant(
          of: row,
          matching: find.byKey(const ValueKey('reference-keyboard-outline')),
        );
        for (var i = 0; i < 40 && outline.evaluate().isEmpty; i++) {
          await tester.sendKeyEvent(LogicalKeyboardKey.tab);
          await tester.pump();
        }
        expect(outline, findsOneWidget);
        await Scrollable.ensureVisible(tester.element(row), alignment: .4);
        await tester.pumpAndSettle();
        expect(tester.getRect(outline), tester.getRect(row).inflate(5));
      }
      if (spec.$1.startsWith('rescuer-profile-row-focus')) {
        final row = find.byType(RescuerProfileActivityRow).at(1);
        await Scrollable.ensureVisible(tester.element(row), alignment: .4);
        await tester.pumpAndSettle();
        final outline = find.descendant(
          of: row,
          matching: find.byKey(const ValueKey('reference-keyboard-outline')),
        );
        for (var i = 0; i < 16 && outline.evaluate().isEmpty; i++) {
          await tester.sendKeyEvent(LogicalKeyboardKey.tab);
          await tester.pump();
        }
        expect(outline, findsOneWidget);
        await Scrollable.ensureVisible(tester.element(row), alignment: .4);
        await tester.pumpAndSettle();
        expect(tester.getRect(outline), tester.getRect(row).inflate(5));
      }
      if (spec.$1 == 'rescuer-profile-home-link-focus') {
        final link = find.byType(RescuerActivityHomeLink);
        final outline = find.descendant(
          of: link,
          matching: find.byKey(const ValueKey('reference-keyboard-outline')),
        );
        for (var i = 0; i < 12 && outline.evaluate().isEmpty; i++) {
          await tester.sendKeyEvent(LogicalKeyboardKey.tab);
          await tester.pump();
        }
        expect(outline, findsOneWidget);
        await Scrollable.ensureVisible(tester.element(link), alignment: .3);
        await tester.pumpAndSettle();
        expect(tester.getSize(link).height, 48);
        expect(tester.getSize(outline).height, 54);
      }
      if (spec.$1 == 'rescuer-profile-reference-focus') {
        await focusProfileCaptureTarget(
          tester,
          find.byKey(const ValueKey('rescuer-profile-edit')),
        );
        final outline = find.descendant(
          of: find.byType(RescuerIdentityCard),
          matching: find.byKey(const ValueKey('reference-keyboard-outline')),
        );
        expect(outline, findsOneWidget);
        expect(tester.getSize(outline).height, closeTo(54, 1));
      }
      if (spec.$1 == 'rescuer-profile-reference' ||
          spec.$1 == 'rescuer-profile-reference-wide') {
        final hero = tester.getRect(find.byType(RescuerIdentityCard));
        expect(hero.top, closeTo(136, 1));
        // f693: 56px avatar + 14px top/bottom padding.
        expect(hero.height, closeTo(84, 1));
        final verification = tester.getRect(
          find.byType(RescuerVerificationCard),
        );
        final about = tester.getRect(
          find.byKey(const ValueKey('rescuer-profile-about')),
        );
        // f693 places About between the identity hero and verification.
        expect(about.top - hero.bottom, closeTo(12, 1));
        expect(verification.top - about.bottom, closeTo(12, 1));
        // f693: 52px chip + 16px top/bottom padding.
        expect(verification.height, closeTo(84, 1));
        // b9 has five owner-contact rows (172px), plus its heading, placeholder,
        // 10px gaps and 16px padding: actual reference DOM = 268.7px.
        expect(about.height, closeTo(268.7, 1));
        expect(find.byType(RescuerProfileMetric), findsNothing);
        expect(find.text('Verificado'), findsNothing);
        expect(find.byType(RescuerSocialSection), findsNothing);
        expect(find.byType(RescuerOwnerContacts), findsOneWidget);
        expect(
          tester.getSize(find.text('Ciudad de México, CDMX')).height,
          closeTo(32, 1),
        );
      }
      if (spec.$1 == 'rescuer-profile') {
        final heading = tester.getRect(find.text('Mi perfil'));
        final hero = tester.getRect(find.byType(RescuerIdentityCard));
        expect(heading.top, closeTo(84.6, 1));
        expect(heading.height, closeTo(30.8, 1));
        expect(hero.top, closeTo(136, 1));
        expect(hero.left, closeTo(18, 1));
        expect(hero.width, closeTo(341, 1));
        expect(find.byTooltip('Notificaciones'), findsOneWidget);
        expect(find.byType(RescuerProfileMetric), findsNothing);
      }
      if (spec.$1.startsWith('owned-case-detail-story')) {
        await Scrollable.ensureVisible(
          tester.element(find.byType(OwnedCaseStory).first),
          alignment: 0,
        );
        await tester.pumpAndSettle();
      }
      if (spec.$1.startsWith('owned-case-detail-back-focus')) {
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('reference-keyboard-outline')),
          findsOneWidget,
        );
      }
      if (spec.$1.startsWith('owned-case-detail-dot-focus')) {
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pumpAndSettle();
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pumpAndSettle();
        final outline = find.byKey(
          const ValueKey('reference-keyboard-outline'),
        );
        expect(outline, findsOneWidget);
        expect(tester.getSize(outline), const Size(18, 18));
        expect(find.text('1 / 2'), findsOneWidget);
      }
      if (spec.$1.startsWith('case-detail-photo-focus')) {
        final dot = find.byKey(const ValueKey('public-case-photo-0'));
        final outline = find.descendant(
          of: find.ancestor(of: dot, matching: find.byType(Semantics)).first,
          matching: find.byKey(const ValueKey('reference-keyboard-outline')),
        );
        for (
          var attempt = 0;
          attempt < 10 && outline.evaluate().isEmpty;
          attempt++
        ) {
          await tester.sendKeyEvent(LogicalKeyboardKey.tab);
          await tester.pumpAndSettle();
        }
        expect(outline, findsOneWidget);
        expect(tester.getSize(outline), const Size(18, 18));
      }
      if (spec.$1.startsWith('case-detail-gallery')) {
        final thumbnail = find.byWidgetPredicate(
          (widget) =>
              widget is Semantics && widget.properties.label == 'Ver foto 3',
        );
        await Scrollable.ensureVisible(
          tester.element(thumbnail),
          alignment: .25,
        );
        await tester.pumpAndSettle();
        await tester.tap(thumbnail);
        await tester.pumpAndSettle();
        final selected = find.byWidgetPredicate(
          (widget) =>
              widget is Semantics && widget.properties.label == 'Foto 3 de 3',
        );
        expect(tester.widget<Semantics>(selected).properties.selected, isTrue);
      }
      if (spec.$1.startsWith('case-detail-story')) {
        await Scrollable.ensureVisible(
          tester.element(find.text('La historia hasta ahora')),
          alignment: .1,
        );
        await tester.pumpAndSettle();
        expect(find.byType(OwnedCaseStory), findsNWidgets(2));
      }
      if (spec.$1.startsWith('owned-case-detail-bottom')) {
        await Scrollable.ensureVisible(
          tester.element(find.text('Consultar expediente')),
          alignment: 1,
        );
        await tester.pumpAndSettle();
      }
      if (spec.$1.startsWith('owned-cases') && !spec.$1.contains('empty')) {
        await tester.tap(find.text('Apoyo'));
        await tester.pumpAndSettle();
      }
      if (spec.$1.startsWith('owned-cases-correction')) {
        await tester.scrollUntilVisible(
          find.text('Caso de Milo'),
          200,
          maxScrolls: 20,
        );
        await Scrollable.ensureVisible(
          tester.element(find.text('Caso de Milo')),
          alignment: 0,
        );
        await tester.pumpAndSettle();
      }
      Future<void> publicationNext([String label = 'Continuar']) async {
        final action = find.text(label);
        await tester.ensureVisible(action);
        await tester.pumpAndSettle();
        await tester.tap(action);
        await tester.pumpAndSettle();
      }

      if (pendingStripeCase != null) {
        final semantics = tester.ensureSemantics();
        final metrics = <String, Object?>{
          'viewport': {
            'width': tester.view.physicalSize.width,
            'height': tester.view.physicalSize.height,
            'textScale': large
                ? 2
                : spec.$1.endsWith('-samsung')
                ? 1.15
                : 1,
          },
        };
        Future<void> recordTarget(String name, Finder target) async {
          expect(target, findsOneWidget);
          await tester.ensureVisible(target);
          await tester.pumpAndSettle();
          expect(target.hitTestable(), findsOneWidget);
          final rect = tester.getRect(target);
          metrics[name] = {
            'x': rect.left,
            'y': rect.top,
            'width': rect.width,
            'height': rect.height,
            'semanticLabel': tester
                .getSemantics(target)
                .getSemanticsData()
                .label,
          };
        }

        try {
          if (spec.$1.startsWith('pending-stripe-dialog')) {
            final originalFiles = pendingStripeCase.current.files;
            for (var step = 0; step < 3; step++) {
              await publicationNext();
            }
            final send = find.text('Enviar a revisión');
            await tester.ensureVisible(send);
            await tester.pumpAndSettle();
            await tester.tap(send);
            await tester.pumpAndSettle();
            expect(
              find.byKey(const ValueKey('pending-stripe-dialog')),
              findsOneWidget,
            );
            expect(find.text('Sólo un paso más…'), findsOneWidget);
            expect(find.text('Enviado a revisión'), findsNothing);
            expect(pendingStripeCase.current.pendingStripe, isTrue);
            expect(pendingStripeCase.current.id, 'case-one');
            expect(
              pendingStripeCase.current.version,
              pendingStripeCase.submittedVersion! + 1,
            );
            expect(pendingStripeCase.current.files, originalFiles);
            expect(pendingStripePayments!.actions, isEmpty);
            final close = find.byKey(
              const ValueKey('pending-stripe-dialog-close'),
            );
            await recordTarget('close', close);
            expect(
              tester.getSize(close).shortestSide,
              greaterThanOrEqualTo(48),
            );
            if (large) {
              await tester.runAsync(
                () => saveCapture(key, '${out.path}/${spec.$1}-top.png'),
              );
            }
            for (final title in [
              'Pagos seguros',
              'Procesa las aportaciones',
              'Regístrate para recibir',
            ]) {
              await recordTarget(title, find.text(title));
            }
            for (final entry in {
              'continue': 'pending-stripe-continue',
              'return': 'pending-stripe-return',
            }.entries) {
              final action = find.byKey(ValueKey(entry.value));
              await recordTarget(entry.key, action);
              expect(tester.getSize(action).height, greaterThanOrEqualTo(48));
            }
          } else {
            expect(container.read(routerProvider).state.uri.path, '/my-cases');
            expect(find.text('Pendiente Stripe'), findsOneWidget);
            expect(find.text('En revisión'), findsNothing);
            await recordTarget(
              'pending-case',
              find.byKey(const ValueKey('owned-case-open-case-one')),
            );
            await recordTarget('pending-status', find.text('Pendiente Stripe'));
            await recordTarget(
              'pending-copy',
              find.text('Completa tu registro Stripe desde tu perfil'),
            );
            expect(pendingStripeCase.current.editable, isFalse);
            expect(pendingStripeCase.actions, isEmpty);
          }
          metrics['record'] = {
            'id': pendingStripeCase.current.id,
            'version': pendingStripeCase.current.version,
            'status': pendingStripeCase.current.status,
            'submittedAt': pendingStripeCase.current.data['submitted_at'],
          };
          await tester.runAsync(() async {
            await File('${out.path}/${spec.$1}-metrics.json')
                .writeAsString(jsonEncode(metrics));
          });
        } finally {
          semantics.dispose();
        }
      }

      if (spec.$1.startsWith('publish-choice-adoption') ||
          spec.$1.startsWith('publish-choice-donation')) {
        final orb = find.text(
          spec.$1.contains('-adoption') ? 'Dar en adopción' : 'Recibir Apoyo',
        );
        await tester.ensureVisible(orb);
        await tester.pumpAndSettle();
        await tester.tap(orb);
        await tester.pumpAndSettle();
      }
      if (spec.$1.contains('publish-choice-') &&
          spec.$1.contains('review-info')) {
        final info = find.text('DopMi revisará el caso antes de publicar');
        await Scrollable.ensureVisible(tester.element(info), alignment: .5);
        await tester.pumpAndSettle();
        await tester.tap(info);
        await tester.pumpAndSettle();
      }
      if (spec.$1.startsWith('publish-photo-grid') ||
          spec.$1.startsWith('publish-review') ||
          spec.$1.startsWith('publish-health') ||
          spec.$1.startsWith('publish-personality') ||
          spec.$1.startsWith('publish-coexistence') ||
          spec.$1.startsWith('publish-preview-gallery')) {
        await publicationNext();
      }
      if (spec.$1.startsWith('publish-review') ||
          spec.$1.startsWith('publish-preview-gallery')) {
        await publicationNext('Ir a vista previa');
      }
      if (spec.$1 == 'publish-review-submitted') {
        final send = find.text('Enviar a revisión');
        await Scrollable.ensureVisible(tester.element(send), alignment: .5);
        await tester.pumpAndSettle();
        await tester.tap(send);
        await tester.pumpAndSettle();
        expect(find.text('Enviado a revisión'), findsOneWidget);
      }
      if (spec.$1.startsWith('publish-review-social')) {
        await Scrollable.ensureVisible(
          tester.element(find.text('Convivencia y hogar')),
          alignment: .1,
        );
        await tester.pumpAndSettle();
      }
      if (spec.$1.startsWith('publish-health')) {
        await Scrollable.ensureVisible(
          tester.element(find.text('Salud').first),
          alignment: .1,
        );
        await tester.pumpAndSettle();
      }
      if (spec.$1.startsWith('publish-personality')) {
        await Scrollable.ensureVisible(
          tester.element(find.text('Personalidad')),
          alignment: .1,
        );
        await tester.pumpAndSettle();
      }
      if (spec.$1.startsWith('publish-coexistence')) {
        await Scrollable.ensureVisible(
          tester.element(find.text('Convivencia y hogar')),
          alignment: .1,
        );
        await tester.pumpAndSettle();
      }
      if (spec.$1.startsWith('case-publication-needs')) {
        await publicationNext();
      }
      if (spec.$1.startsWith('case-publication-grid')) {
        await publicationNext();
        await publicationNext();
      }
      if (spec.$1 == 'publish-information-location' ||
          spec.$1 == 'case-publication-information-location') {
        await tester.ensureVisible(
          find.byKey(const ValueKey('publication-location-map')),
        );
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const ValueKey('publication-location-map')),
        );
        await tester.pumpAndSettle();
        expect(find.byType(LocationMapPicker), findsOneWidget);
      }
      for (final entry in {
        'medicine': 'Medicina',
        'food': 'Alimento',
        'veterinary': 'Veterinario',
      }.entries) {
        if (spec.$1.startsWith('case-publication-needs-${entry.key}')) {
          final card = find.text(entry.value);
          await tester.ensureVisible(card);
          await tester.pumpAndSettle();
          await tester.tap(card);
          await tester.pumpAndSettle();
        }
      }
      if (spec.$1.startsWith('case-publication-review') ||
          spec.$1.startsWith('case-publication-preview-gallery')) {
        for (var i = 0; i < 3; i++) {
          await publicationNext();
        }
      }
      if (spec.$1.startsWith('case-publication-needs-list')) {
        await tester.ensureVisible(
          find.text(
            spec.$1.contains('icons') ? 'Alimento' : 'Consulta veterinaria',
          ),
        );
        await tester.pumpAndSettle();
      }
      if (spec.$1.startsWith('case-publication-grid')) {
        await tester.ensureVisible(
          find.byKey(const ValueKey('publication-thanks-video-title')),
        );
        await tester.pumpAndSettle();
        if (spec.$1.startsWith('case-publication-grid-help')) {
          final help = find.byKey(
            const ValueKey('publication-thanks-video-help'),
          );
          await tester.ensureVisible(help);
          await tester.pumpAndSettle();
          await tester.tap(help);
          await tester.pumpAndSettle();
        }
      }
      if (large &&
          (spec.$1.startsWith('publish-review') ||
              spec.$1.startsWith('case-publication-review'))) {
        final frame = find.byType(PublicationPreviewFrame);
        await tester.ensureVisible(frame);
        await tester.pumpAndSettle();
        final petName = find.descendant(
          of: frame,
          matching: find.text(spec.$1.startsWith('publish-') ? 'Luna' : 'Mora'),
        );
        await Scrollable.ensureVisible(tester.element(petName), alignment: .15);
        await tester.pumpAndSettle();
      }
      if (spec.$1.startsWith('publish-preview-gallery') ||
          spec.$1.startsWith('case-publication-preview-gallery')) {
        final dot = find.bySemanticsLabel(RegExp(r'^Foto 2 de '));
        final handle = tester.ensureSemantics();
        await tester.pump();
        final available = dot.evaluate().isNotEmpty;
        if (available) {
          await tester.ensureVisible(dot);
          await tester.pumpAndSettle();
          await tester.tap(dot);
          await tester.pumpAndSettle();
        }
        handle.dispose();
      }
      if (spec.$1 == 'case-publication-information') {
        final fields = <String, Object?>{};
        for (final key in ['pet_name', 'story']) {
          final target = find.byKey(ValueKey('case-field-$key'));
          final rect = tester.getRect(target);
          fields[key] = {'width': rect.width, 'height': rect.height};
        }
        await tester.runAsync(() async {
          await File('${out.path}/case-information-metrics.json')
              .writeAsString(jsonEncode(fields));
        });
      }
      if (spec.$1.startsWith('expense-review')) {
        for (var i = 0; i < 3; i++) {
          await tester.scrollUntilVisible(
            find.text('Siguiente'),
            300,
            maxScrolls: 100,
            scrollable: find.byType(Scrollable).first,
          );
          await tester.pumpAndSettle();
          await tester.tap(find.text('Siguiente'));
          await tester.pumpAndSettle();
        }
        final outer = tester.state<ScrollableState>(
          find.byType(Scrollable).first,
        );
        outer.position.jumpTo(0);
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(
          find.text('Revisa antes de enviar'),
          300,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
      }
      if (spec.$1.startsWith('expense-review-private')) {
        await Scrollable.ensureVisible(
          tester.element(find.text('Solo para revisión privada')),
          alignment: 0,
        );
        await tester.pumpAndSettle();
      }
      if (spec.$1.startsWith('expense-submitted')) {
        for (var i = 0; i < 4; i++) {
          final action = find.text(i < 3 ? 'Siguiente' : 'Enviar a revisión');
          await tester.scrollUntilVisible(
            action,
            300,
            maxScrolls: 100,
            scrollable: find.byType(Scrollable).first,
          );
          await tester.pumpAndSettle();
          await tester.tap(action);
          await tester.pumpAndSettle();
        }
      }
      if (spec.$1 == 'expense-submitted-footer-large') {
        await tester.scrollUntilVisible(
          find.text('Entendido'),
          300,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
      }
      if (spec.$1.startsWith('expense-evidence')) {
        final target = find.text('Comprobante del gasto');
        await tester.scrollUntilVisible(
          target,
          300,
          scrollable: find.byType(Scrollable).first,
        );
        await Scrollable.ensureVisible(tester.element(target), alignment: 0);
        await tester.pumpAndSettle();
      }
      if (spec.$1.startsWith('expense-') &&
          !spec.$1.startsWith('expense-evidence') &&
          !spec.$1.startsWith('expense-dialog') &&
          !spec.$1.startsWith('expense-submitted') &&
          !spec.$1.startsWith('expense-review') &&
          !spec.$1.startsWith('expense-record')) {
        final next = find.text('Siguiente');
        await tester.scrollUntilVisible(
          next,
          300,
          maxScrolls: 100,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        await tester.tap(next);
        await tester.pumpAndSettle();
        if (!spec.$1.startsWith('expense-private')) {
          await tester.scrollUntilVisible(
            next,
            300,
            maxScrolls: 100,
            scrollable: find.byType(Scrollable).first,
          );
          await tester.pumpAndSettle();
          await tester.tap(next);
          await tester.pumpAndSettle();
        }
        tester
            .state<ScrollableState>(find.byType(Scrollable).first)
            .position
            .jumpTo(0);
        await tester.pumpAndSettle();
        final target = spec.$1.startsWith('expense-private')
            ? find.text('Importe pagado en pesos MXN')
            : spec.$1.startsWith('expense-description')
            ? find.text('Describe la evidencia')
            : find.text('Información para publicación');
        await tester.scrollUntilVisible(
          target,
          300,
          scrollable: find.byType(Scrollable).first,
        );
        await Scrollable.ensureVisible(tester.element(target), alignment: .1);
        await tester.pumpAndSettle();
      }
      if (spec.$1 == 'expense-description-footer-large') {
        final note = find.text(
          'El reembolso requiere evidencia revisada y aprobada por Dopmi.',
        );
        await tester.scrollUntilVisible(
          note,
          300,
          maxScrolls: 100,
          scrollable: find.byType(Scrollable).first,
        );
        await Scrollable.ensureVisible(tester.element(note), alignment: 0);
        await tester.pumpAndSettle();
      }
      if (spec.$1.startsWith('verification-intro-footer')) {
        final scroll = tester.state<ScrollableState>(
          find.byType(Scrollable).first,
        );
        scroll.position.jumpTo(scroll.position.maxScrollExtent);
        await tester.pumpAndSettle();
      }
      if (spec.$1 == 'verification-form-inputs-large' ||
          spec.$1 == 'verification-form-experience-large') {
        final target = find.byKey(
          ValueKey(
            spec.$1.contains('experience')
                ? 'verification-field-experience'
                : 'verification-field-legal_name',
          ),
        );
        await tester.scrollUntilVisible(
          target,
          250,
          maxScrolls: 100,
          scrollable: find
              .descendant(
                of: find.byKey(const ValueKey('verification-form-body')),
                matching: find.byType(Scrollable),
              )
              .first,
        );
        await Scrollable.ensureVisible(tester.element(target), alignment: .1);
        await tester.pumpAndSettle();
      }
      if (spec.$1.startsWith('verification-form-documents')) {
        final documents = find.text('Documentos');
        await tester.scrollUntilVisible(
          documents,
          250,
          maxScrolls: 30,
          scrollable: find
              .descendant(
                of: find.byKey(const ValueKey('verification-form-body')),
                matching: find.byType(Scrollable),
              )
              .first,
        );
        await Scrollable.ensureVisible(tester.element(documents), alignment: 0);
        await tester.pumpAndSettle();
      }

      if (spec.$1.startsWith('case-publication-header-focus')) {
        final name = find.byKey(const ValueKey('case-field-pet_name'));
        await tester.ensureVisible(name);
        await tester.pumpAndSettle();
        await tester.tap(name);
        await tester.pumpAndSettle();
        expect(tester.testTextInput.isVisible, isTrue);
      }
      if (spec.$1 != 'adoption-drag') {
        if (spec.$1 == 'rescuer-settings') {
          expect(find.byType(RescuerDonorModeCard), findsNothing);
          expect(find.byType(RescuerSocialSection), findsNothing);
          expect(find.text('Cerrar sesión'), findsNothing);
          expect(find.text('Centro de ayuda'), findsNothing);
          expect(find.text('Cuenta y privacidad'), findsOneWidget);
          expect(
            tester.getTopLeft(find.text('Estado de verificación')).dy,
            closeTo(88, 1),
          );
          expect(
            tester.getTopLeft(find.byType(SettingsVerificationCard)).dy,
            closeTo(121.4, 1),
          );
          expect(
            tester.getCenter(find.text('Configuración')).dx,
            closeTo(377 / 2, 1),
          );
          expect(
            tester.getCenter(find.byTooltip('Regresar')).dx,
            closeTo(38, 1),
          );
          final banking = find.byType(SettingsDataRow).first;
          expect(tester.widget<SettingsDataRow>(banking).path, '/connect');
          expect(find.text('Configurar pagos con Stripe'), findsOneWidget);
          final row = tester.getRect(banking);
          final editor = tester.getRect(
            find.byTooltip('Gestionar datos bancarios en Stripe'),
          );
          expect(row.height, greaterThanOrEqualTo(64));
          expect(editor.size, const Size(48, 48));
          expect(editor.center.dx, closeTo(row.right - 35, 1));
        }
        if (spec.$1 == 'rescuer-settings-scroll-blur') {
          final headerRect = tester.getRect(find.byType(AppBar));
          await tester.drag(find.byType(ListView).first, const Offset(0, -90));
          await tester.pumpAndSettle();
          expect(tester.getRect(find.byType(AppBar)), headerRect);
          expect(
            tester.getTopLeft(find.text('Estado de verificación')).dy,
            lessThan(headerRect.bottom),
          );
        }
        if (spec.$1 == 'rescuer-settings-footer') {
          final account = find.widgetWithText(
            TextButton,
            'Cuenta y privacidad',
          );
          await Scrollable.ensureVisible(
            tester.element(account),
            alignment: .7,
          );
          await tester.pumpAndSettle();
          expect(account.hitTestable(), findsOneWidget);
          expect(find.text('Cerrar sesión'), findsNothing);
          expect(find.byType(RescuerSocialSection), findsNothing);
        }
        if (spec.$1 == 'rescuer-settings-logout-focus' ||
            spec.$1 == 'rescuer-settings-mode-focus' ||
            spec.$1 == 'rescuer-settings-edit-focus') {
          final focusTarget = spec.$1 == 'rescuer-settings-mode-focus'
              ? find.byKey(const ValueKey('rescuer-adoptant-banner'))
              : spec.$1 == 'rescuer-settings-edit-focus'
              ? find.byTooltip('Editar Instagram')
              : find.byType(DonorLogoutRow);
          await focusProfileCaptureTarget(tester, focusTarget);
          expect(find.byType(RescuerSocialSection), findsOneWidget);
          expect(find.byType(RescuerDonorModeCard), findsNothing);
          if (spec.$1 == 'rescuer-settings-edit-focus') {
            final outline = find.descendant(
              of: focusTarget,
              matching: find.byKey(
                const ValueKey('reference-keyboard-outline'),
              ),
            );
            expect(outline, findsOneWidget);
            expect(tester.getSize(outline), const Size(50, 50));
          }
          if (spec.$1 == 'rescuer-settings-logout-focus') {
            final account = find.widgetWithText(
              DonorSupportRow,
              'Centro de ayuda',
            );
            final logout = find.byType(DonorLogoutRow);
            expect(
              tester.getRect(logout).top - tester.getRect(account).bottom,
              closeTo(12, 1),
            );
          }
        }
        if (spec.$1 == 'profile-settings') {
          final rows = find.byType(RescuerNavigationRow);
          for (var i = 0; i < 3; i++) {
            final card = tester.getRect(rows.at(i));
            expect(card.top, closeTo([88.0, 170.0, 264.0][i], .1));
            expect(card.height, closeTo([70.0, 82.0, 82.0][i], .1));
          }
        }
        if (spec.$1.startsWith('rescuer-settings-social-values')) {
          final row = find
              .descendant(
                of: find.byType(RescuerSocialSection),
                matching: find.byType(SettingsDataRow),
              )
              .first;
          expect(container.read(routerProvider).state.uri.path, '/profile');
          await Scrollable.ensureVisible(tester.element(row), alignment: .35);
          await tester.pumpAndSettle();
          expect(find.text('@maria.rescata'), findsOneWidget);
          if (!spec.$1.endsWith('-large')) {
            expect(tester.getSize(row).height, closeTo(70, .1));
          }
        }
        if (spec.$1.startsWith('rescuer-settings-social-dialog')) {
          final network = spec.$1.endsWith('-facebook')
              ? 'Facebook'
              : 'Instagram';
          final edit = find.byTooltip('Editar $network');
          await Scrollable.ensureVisible(tester.element(edit), alignment: .35);
          await tester.pumpAndSettle();
          await tester.tap(edit);
          await tester.pumpAndSettle();
          expect(find.byType(RescuerSocialDialog), findsOneWidget);
          final dialogSave = find.descendant(
            of: find.byType(RescuerSocialDialog),
            matching: find.byType(FilledButton),
          );
          if (spec.$1 == 'rescuer-settings-social-dialog') {
            final card = tester.getRect(
              find.byKey(const ValueKey('rescuer-social-card')),
            );
            expect(card.top, closeTo(279.90625, .1));
            expect(
              tester.getCenter(find.byTooltip('Cerrar')).dx,
              closeTo(331.71875, .1),
            );
            expect(
              tester.getCenter(find.byTooltip('Cerrar')).dy,
              closeTo(303.90625, .1),
            );
            expect(card.height, closeTo(292.1875, .1));
            expect(
              tester
                  .getSize(find.byKey(const ValueKey('rescuer-social-input')))
                  .height,
              closeTo(44, .1),
            );
            expect(tester.getSize(dialogSave).height, closeTo(36, .1));
            expect(
              tester.getSize(find.byType(OutlinedButton)).height,
              closeTo(48, .1),
            );
          }
          expect(find.text('Editar $network'), findsOneWidget);
          if (spec.$1.endsWith('-valid')) {
            expect(
              tester.widget<FilledButton>(dialogSave).onPressed,
              isNotNull,
            );
          }
          if (spec.$1.contains('social-dialog-keyboard')) {
            tester.view.viewInsets = const FakeViewPadding(bottom: 320);
            await tester.pumpAndSettle();
            final cancel = find.text('Cancelar');
            final scroll = find.descendant(
              of: find.byType(RescuerSocialDialog),
              matching: find.byType(SingleChildScrollView),
            );
            await Scrollable.ensureVisible(
              tester.element(cancel),
              alignment: .8,
            );
            await tester.pumpAndSettle();
            expect(
              tester.getRect(cancel).bottom,
              lessThanOrEqualTo(tester.view.physicalSize.height - 320),
            );
            expect(scroll, findsOneWidget);
          }
          expect(tester.takeException(), isNull);
        }
        if (spec.$1.startsWith('profile-settings-footer')) {
          await tester.scrollUntilVisible(
            find.text('Cerrar sesión'),
            250,
            scrollable: find.byType(Scrollable).first,
          );
          await Scrollable.ensureVisible(
            tester.element(find.text('Cerrar sesión')),
            alignment: .7,
          );
          await tester.pumpAndSettle();
        }
        if (spec.$1.startsWith('payment-methods-cards-add')) {
          await tester.scrollUntilVisible(find.text('Agregar tarjeta'), 180);
          await tester.pumpAndSettle();
          await tester.tap(find.text('Agregar tarjeta'));
          await tester.pumpAndSettle();
          expect(find.textContaining('no activa Guardián'), findsOneWidget);
          if (spec.$1.startsWith('payment-methods-cards-added-toast')) {
            await tester.ensureVisible(find.text('Guardar y continuar'));
            await tester.pumpAndSettle();
            await tester.tap(find.text('Guardar y continuar'));
            await tester.pumpAndSettle();
            guardian.savedCard = {
              'key': guardian.calls.last['key'],
              'status': 'saved',
              'card_id': 'pm_added',
            };
            guardian.cards = [
              ...guardian.cards,
              const GuardianPaymentCard(
                id: 'pm_added',
                brand: 'visa',
                last4: '9999',
                isDefault: false,
              ),
            ];
            await tester.scrollUntilVisible(
              find.text('Actualizar estado'),
              180,
            );
            await tester.pumpAndSettle();
            await tester.tap(find.text('Actualizar estado'));
            await tester.pumpAndSettle();
            expect(find.text('Tarjeta agregada'), findsOneWidget);
          }
        }
        if (spec.$1.startsWith('payment-methods-cards-independent')) {
          await tester.tap(
            spec.$1.contains('remove')
                ? find.byTooltip('Eliminar tarjeta')
                : find.text('Hacer predeterminada'),
          );
          await tester.pumpAndSettle();
        }
        if (spec.$1.startsWith('payment-methods-cards-default-toast')) {
          await tester.scrollUntilVisible(
            find.text('Hacer predeterminada'),
            180,
          );
          await tester.pumpAndSettle();
          await tester.tap(find.text('Hacer predeterminada'));
          await tester.pumpAndSettle();
          await tester.ensureVisible(find.text('Autorizar y continuar'));
          await tester.pumpAndSettle();
          await tester.tap(find.text('Autorizar y continuar'));
          await tester.pumpAndSettle();
          expect(
            find.text('Método predeterminado actualizado'),
            findsOneWidget,
          );
        }
        if (spec.$1.startsWith('payment-methods-cards-remove-confirm')) {
          await tester.ensureVisible(find.byTooltip('Eliminar tarjeta'));
          await tester.pumpAndSettle();
          await tester.tap(find.byTooltip('Eliminar tarjeta'));
          await tester.pumpAndSettle();
          expect(find.text('¿Eliminar esta tarjeta?'), findsOneWidget);
        }
        if (spec.$1.startsWith('payment-methods-cards-canceled')) {
          final waiting = spec.$1.contains('waiting');
          if (!large) {
            final rows = find.byType(GuardianPaymentCardRow);
            expect(rows, findsNWidgets(2));
            if (!waiting) {
              expect(tester.getTopLeft(rows.at(0)).dy, closeTo(121.390625, .1));
              expect(tester.getTopLeft(rows.at(1)).dy, closeTo(201.390625, .1));
            }
            for (var i = 0; i < 2; i++) {
              expect(
                tester.getSize(rows.at(i)).height,
                70,
                reason: 'Source card-row $i measured 70px at 377px width',
              );
            }
          }
          expect(
            find.text('Hacer predeterminada'),
            waiting ? findsNothing : findsOneWidget,
          );
          expect(
            find.byTooltip('Eliminar tarjeta'),
            waiting ? findsNothing : findsOneWidget,
          );
          expect(
            find.textContaining('Hay un apoyo pendiente de confirmación.'),
            waiting ? findsOneWidget : findsNothing,
          );
          expect(guardian.calls, isEmpty);
          if (spec.$1.contains('footer')) {
            await tester.scrollUntilVisible(
              find.text('Actualizar estado'),
              220,
            );
            await tester.ensureVisible(find.text('Actualizar estado'));
            await tester.pumpAndSettle();
          }
        }
        if (spec.$1.startsWith('my-adoptions')) {
          final target = spec.$1.contains('error')
              ? find.text('Volver a intentar')
              : spec.$1.contains('empty')
              ? find.text(
                  'Aquí encontrarás tus borradores, las publicaciones en revisión y sus respuestas.',
                )
              : find.text('Borrador sin nombre');
          if (spec.$1.contains('content')) {
            await tester.scrollUntilVisible(target, 200);
            await tester.ensureVisible(target);
            await tester.pumpAndSettle();
            expect(target.hitTestable(), findsOneWidget);
          } else if (!spec.$1.endsWith('-large')) {
            expect(target, findsOneWidget);
          }
        }
        if (spec.$1.startsWith('account-access') ||
            spec.$1.startsWith('connect-account')) {
          expect(container.read(routerProvider).state.uri.path, spec.$2);
        }
        if (spec.$1.startsWith('public-profile-reference')) {
          expect(
            container.read(routerProvider).state.uri.path,
            '/people/owner',
          );
          expect(find.byType(PublicProfileIdentity), findsOneWidget);
          for (final label in [
            'Mascotas están buscando un hogar.',
            'Mascotas encontraron un hogar.',
            'Mascotas están recibiendo apoyo.',
            'Mascotas recibieron apoyo.',
          ]) {
            expect(find.text(label), findsOneWidget);
          }
          final identity = tester.widget<PublicProfileIdentity>(
            find.byType(PublicProfileIdentity),
          );
          final targets = <String, Finder>{
            'identity': find.byType(PublicProfileIdentity),
            'avatar': find.byWidget(identity.avatar),
            'name': find.text(identity.name),
            'city': find.text(identity.city),
            'bio': find.text(identity.bio),
            'instagram': find.widgetWithText(TextButton, 'Instagram'),
            'facebook': find.widgetWithText(TextButton, 'Facebook'),
            'tabs': find.byType(PublicProfileTabs),
            'summaryTab': find.widgetWithText(TextButton, 'Resumen'),
            'adoptionTab': find.widgetWithText(TextButton, 'Adopción'),
            'supportTab': find.widgetWithText(TextButton, 'Apoyo'),
          };
          final metrics = <String, Object>{};
          for (final entry in targets.entries) {
            expect(entry.value, findsOneWidget);
            final rect = tester.getRect(entry.value);
            metrics[entry.key] = {
              'x': rect.left,
              'y': rect.top,
              'width': rect.width,
              'height': rect.height,
            };
          }
          await tester.runAsync(
            () =>
                File('${out.path}/${spec.$1}-metrics.json')
                    .writeAsString(jsonEncode(metrics)),
          );
        }
        if (spec.$1.startsWith('public-profile-state')) {
          expect(container.read(routerProvider).state.uri.path, spec.$2);
          final fixture = community as PublicProfileStateCaptureCommunity;
          expect(fixture.requestedProfiles, ['owner']);
          expect(find.byType(PublicProfileIdentity), findsNothing);
          if (fixture.state == 'loading') {
            expect(find.byType(CircularProgressIndicator), findsOneWidget);
          } else if (fixture.state == 'error') {
            expect(
              find.text('Volver a intentar').hitTestable(),
              findsOneWidget,
            );
          } else {
            expect(
              find.text('Este perfil público no está disponible.'),
              findsOneWidget,
            );
          }
        }
        if (spec.$1 == 'connect-account-ready') {
          expect(find.text(r'$4,314.00 MXN'), findsOneWidget);
          expect(find.text(r'$980.00 MXN'), findsOneWidget);
        }
        if (spec.$1.startsWith('connect-account') &&
            spec.$1.contains('content')) {
          final target = find.text('Completar datos en Stripe');
          await tester.scrollUntilVisible(target, 250);
          await tester.ensureVisible(target);
          await tester.pumpAndSettle();
          expect(target.hitTestable(), findsOneWidget);
          if (spec.$1.contains('ready')) {
            expect(find.text(r'$4,314.00 MXN'), findsOneWidget);
            expect(find.text(r'$980.00 MXN'), findsOneWidget);
          }
        }
        if (spec.$1.startsWith('account-access') &&
            spec.$1.contains('content')) {
          final label = spec.$1.contains('options')
              ? 'Configurar pagos con Stripe'
              : spec.$1.contains('consent')
              ? 'Privacidad y eliminación de cuenta'
              : 'Eliminar mi cuenta';
          final target = find.text(label);
          await tester.scrollUntilVisible(target, 200);
          await tester.ensureVisible(target);
          await tester.pumpAndSettle();
          expect(target.hitTestable(), findsOneWidget);
        }
        if (spec.$1.startsWith('payment-history-received')) {
          expect(
            container.read(routerProvider).state.uri.path,
            '/rescuer/received-payments',
          );
          final link = find.text('Consultar mi historial en mi cuenta Stripe');
          expect(link, findsOneWidget);
          if (large) {
            await tester.ensureVisible(link);
            await tester.pumpAndSettle();
          }
          expect(link.hitTestable(), findsOneWidget);
          if (spec.$1.endsWith('-empty')) {
            expect(
              find.text('Aún no has recibido pagos por tus casos de apoyo.'),
              findsOneWidget,
            );
          }
          expect(find.textContaining('4242'), findsNothing);
          expect(find.textContaining('5556'), findsNothing);
        } else if (spec.$1.startsWith('payment-history')) {
          if (spec.$1.endsWith('-empty')) {
            expect(
              find.text('Aún no hay movimientos en tu historial.'),
              findsOneWidget,
            );
          } else {
            final title = find.text('Comida - Choco');
            expect(title, findsOneWidget);
            if (large) {
              await tester.ensureVisible(title);
              await tester.pumpAndSettle();
              expect(title.hitTestable(), findsOneWidget);
            }
          }
        }
        if (spec.$1 == 'payment-methods-cards') {
          final add = find.widgetWithText(OutlinedButton, 'Agregar tarjeta');
          expect(add.hitTestable(), findsOneWidget);
          final rect = tester.getRect(add);
          await tester.runAsync(
            () =>
                saveCapture(key, '${out.path}/payment-methods-add-before.png'),
          );
          final held = await tester.startGesture(rect.center);
          await tester.pump(const Duration(milliseconds: 200));
          expect(tester.getRect(add), rect);
          await tester.runAsync(
            () => saveCapture(key, '${out.path}/payment-methods-add-held.png'),
          );
          await held.cancel();
          await tester.pumpAndSettle();
          expect(
            container.read(routerProvider).state.uri.path,
            '/settings/payment-methods',
          );
          expect(add.hitTestable(), findsOneWidget);
        }
        if (spec.$1 == 'impact-feed' || spec.$1 == 'impact-feed-large') {
          final share = find.widgetWithText(OutlinedButton, 'Compartir');
          await tester.ensureVisible(share);
          await tester.pumpAndSettle();
          expect(share.hitTestable(), findsOneWidget);
          final rect = tester.getRect(share);
          final surface = tester.getRect(
            find.descendant(of: share, matching: find.byType(Material)).first,
          );
          await tester.runAsync(
            () => File('${out.path}/${spec.$1}-share-metrics.json')
                .writeAsString(
                  jsonEncode({
                    'x': rect.left,
                    'y': rect.top,
                    'width': rect.width,
                    'height': rect.height,
                    'surfaceHeight': surface.height,
                  }),
                ),
          );
        }
        TestGesture? savedHold;
        if (spec.$1 == 'notifications-source') {
          final cards = find.byType(NotificationTile);
          final loadSection = find.byWidgetPredicate(
            (widget) => widget is LiveSection<DataPage<Json>>,
          );
          final dynamic loadState = loadSection.evaluate().length == 1
              ? tester.state(loadSection)
              : null;
          final inkWells = find.descendant(
            of: cards,
            matching: find.byType(InkWell),
          );
          await tester.runAsync(() async {
            await saveCapture(
              key,
              '${out.path}/notifications-source-diagnostic.png',
            );
            await File('${out.path}/notifications-source-diagnostic.json')
                .writeAsString(
                  jsonEncode({
                    'route': container.read(routerProvider).state.uri.path,
                    'frames': find.byType(NotificationFrame).evaluate().length,
                    'cards': cards.evaluate().length,
                    'inkWells': inkWells.evaluate().length,
                    'repositoryType': community.runtimeType.toString(),
                    'loadError': loadState?.error?.toString(),
                    'loadingIndicators': find
                        .byType(CircularProgressIndicator)
                        .evaluate()
                        .length,
                  }),
                );
          });
          expect(
            container.read(routerProvider).state.uri.path,
            '/notifications',
          );
          expect(find.byType(NotificationFrame), findsOneWidget);
          expect(
            cards,
            findsNWidgets(3),
            reason:
                'The three notification fixtures must be mounted before '
                'measuring their geometry.',
          );
          expect(inkWells, findsNWidgets(3));
          final geometry = [
            for (var i = 0; i < 3; i++)
              tester.getRect(
                find
                    .descendant(of: cards.at(i), matching: find.byType(InkWell))
                    .first,
              ),
          ];
          await tester.runAsync(() async {
            await File('${out.path}/notifications-source-geometry.json')
                .writeAsString(
                  jsonEncode([
                    for (final rect in geometry)
                      [rect.left, rect.top, rect.width, rect.height],
                  ]),
                );
          });
        }
        if (spec.$1 == 'saved-adoptions') {
          final remove = find.byTooltip('Quitar de guardados').first;
          final icon = tester.getRect(
            find.descendant(of: remove, matching: find.byType(SvgPicture)),
          );
          final name = tester.getRect(find.text('Luna'));
          await tester.runAsync(() async {
            await File('${out.path}/saved-adoptions-row-geometry.json')
                .writeAsString(
                  jsonEncode({
                    'iconCenterX': icon.center.dx,
                    'iconCenterY': icon.center.dy,
                    'nameX': name.left,
                    'nameY': name.top,
                  }),
                );
          });
        }
        if (spec.$1 == 'saved-adoptions-held') {
          final row = find
              .ancestor(of: find.text('Luna'), matching: find.byType(InkWell))
              .first;
          savedHold = await tester.startGesture(tester.getCenter(row));
          await tester.pump(const Duration(milliseconds: 150));
          expect(row.hitTestable(), findsOneWidget);
          expect(container.read(routerProvider).state.uri.path, '/saved');
        }
        TestGesture? settingsHold;
        if (spec.$1 == 'profile-settings-back-held') {
          final back = find.byTooltip('Regresar');
          settingsHold = await tester.startGesture(tester.getCenter(back));
          await tester.pump(const Duration(milliseconds: 150));
          final ink = tester.widget<InkWell>(
            find
                .descendant(
                  of: find.byType(IconButton).first,
                  matching: find.byType(InkWell),
                )
                .first,
          );
          expect(ink.statesController!.value, contains(WidgetState.pressed));
          expect(container.read(routerProvider).state.uri.path, '/settings');
        }
        TestGesture? helpHold;
        if (spec.$1.startsWith('help-center-topic-held')) {
          final topic = find.widgetWithText(
            OutlinedButton,
            'Cómo funcionan los apoyos',
          );
          await tester.ensureVisible(topic);
          await tester.pumpAndSettle();
          expect(topic.hitTestable(), findsOneWidget);
          helpHold = await tester.startGesture(tester.getCenter(topic));
          await tester.pump(const Duration(milliseconds: 150));
          await tester.pump();
          final ink = tester.widget<InkWell>(
            find.descendant(of: topic, matching: find.byType(InkWell)).first,
          );
          expect(ink.statesController!.value, contains(WidgetState.pressed));
        }
        if (spec.$1.startsWith('basic-info')) {
          final fields = find.byType(TextFormField);
          final geometry = <Map<String, double>>[
            for (var i = 0; i < fields.evaluate().length; i++)
              {
                'x': tester.getRect(fields.at(i)).left,
                'y': tester.getRect(fields.at(i)).top,
                'width': tester.getRect(fields.at(i)).width,
                'height': tester.getRect(fields.at(i)).height,
              },
          ];
          final backRect = tester.getRect(
            find.descendant(
              of: find.byTooltip('Volver'),
              matching: find.byType(SvgPicture),
            ),
          );
          final titleRect = tester.getRect(find.text('Información básica'));
          final photoEditRect = tester.getRect(
            find
                .descendant(
                  of: find.byTooltip('Editar foto de perfil'),
                  matching: find.byType(Material),
                )
                .first,
          );
          await tester.runAsync(() async {
            await File('${out.path}/${spec.$1}-geometry.json')
                .writeAsString(jsonEncode(geometry));
            await File('${out.path}/${spec.$1}-header-geometry.json')
                .writeAsString(
                  jsonEncode({
                    'backCenterX': backRect.center.dx,
                    'backCenterY': backRect.center.dy,
                    'backWidth': backRect.width,
                    'backHeight': backRect.height,
                    'titleCenterX': titleRect.center.dx,
                    'titleCenterY': titleRect.center.dy,
                    'titleWidth': titleRect.width,
                    'titleHeight': titleRect.height,
                    'photoEditX': photoEditRect.left,
                    'photoEditY': photoEditRect.top,
                    'photoEditWidth': photoEditRect.width,
                    'photoEditHeight': photoEditRect.height,
                  }),
                );
          });
        }
        if (spec.$1 == 'match-all') {
          List<double> coordinates(Rect rect) => [
            rect.left,
            rect.top,
            rect.width,
            rect.height,
          ];
          final grid = find.byType(GridView);
          final back = tester.getRect(
            find.descendant(
              of: find.byTooltip('Volver a Mis match'),
              matching: find.byType(SvgPicture),
            ),
          );
          final target = tester.getRect(
            find.byKey(const ValueKey('match-sort')),
          );
          expect(target.height, greaterThanOrEqualTo(48));
          final backTarget = tester.getRect(
            find
                .ancestor(
                  of: find.byTooltip('Volver a Mis match'),
                  matching: find.byType(IconButton),
                )
                .first,
          );
          expect(backTarget.shortestSide, greaterThanOrEqualTo(48));
          final geometry = {
            'back': coordinates(back),
            'backTarget': coordinates(backTarget),
            'sortLabel': coordinates(tester.getRect(find.text('Ordenar'))),
            'sortValue': coordinates(
              tester.getRect(find.text('Más recientes')),
            ),
            'sortTarget': coordinates(target),
            'grid': coordinates(tester.getRect(grid)),
            'firstCard': coordinates(
              tester.getRect(
                find.descendant(of: grid, matching: find.byType(Stack)).first,
              ),
            ),
          };
          await tester.runAsync(() async {
            await File('${out.path}/match-all-geometry.json')
                .writeAsString(jsonEncode(geometry));
          });
        }
        if (spec.$1 == 'profile-settings') {
          final back = tester.getRect(
            find.descendant(
              of: find.byTooltip('Regresar'),
              matching: find.byType(SvgPicture),
            ),
          );
          final target = tester.getRect(
            find
                .ancestor(
                  of: find.byTooltip('Regresar'),
                  matching: find.byType(IconButton),
                )
                .first,
          );
          expect(target.shortestSide, greaterThanOrEqualTo(48));
          await tester.runAsync(() async {
            await File('${out.path}/profile-settings-header-geometry.json')
                .writeAsString(
                  jsonEncode({
                    'centerX': back.center.dx,
                    'centerY': back.center.dy,
                    'targetWidth': target.width,
                    'targetHeight': target.height,
                  }),
                );
          });
        }
        if (spec.$1 == 'help-center') {
          final title = tester.getRect(find.text('Centro de ayuda'));
          await tester.runAsync(() async {
            await File('${out.path}/help-center-header-geometry.json')
                .writeAsString(
                  jsonEncode({
                    'x': title.left,
                    'y': title.top,
                    'width': title.width,
                    'height': title.height,
                  }),
                );
          });
          final buttons = find.byType(OutlinedButton);
          final geometry = [
            for (var i = 0; i < buttons.evaluate().length; i++)
              {
                'label': tester
                    .widget<Text>(
                      find.descendant(
                        of: buttons.at(i),
                        matching: find.byType(Text),
                      ),
                    )
                    .data,
                'x': tester.getRect(buttons.at(i)).left,
                'y': tester.getRect(buttons.at(i)).top,
                'width': tester.getRect(buttons.at(i)).width,
                'height': tester.getRect(buttons.at(i)).height,
              },
          ];
          await tester.runAsync(() async {
            await File('${out.path}/help-center-geometry.json')
                .writeAsString(jsonEncode(geometry));
          });
        }
        if (spec.$1.startsWith('bccd-home') &&
            (spec.$1.contains('evidence') ||
                spec.$1.contains('summary') ||
                spec.$1.contains('payments'))) {
          await tester.tap(find.text('Recibiendo apoyo'));
          await tester.pumpAndSettle();
          final label = spec.$1.contains('summary-adoption')
              ? 'Adopción'
              : spec.$1.contains('summary-support')
              ? 'Apoyo'
              : spec.$1.contains('payments')
              ? 'Pagos'
              : null;
          if (label != null) {
            await tester.tap(find.text(label));
            await tester.pumpAndSettle();
          }
          if (spec.$1.endsWith('lower')) {
            await tester.drag(
              find.byType(Scrollable).first,
              const Offset(0, -300),
            );
            await tester.pumpAndSettle();
          }
        }
        if (spec.$1.startsWith('bccd-cases')) {
          final name = spec.$1;
          final scrollable = find
              .descendant(
                of: find.byKey(const ValueKey('owned-cases-scroll')),
                matching: find.byType(Scrollable),
              )
              .first;
          Future<void> show(Finder finder) async {
            if (finder.evaluate().isEmpty) {
              await tester.scrollUntilVisible(
                finder,
                180,
                scrollable: scrollable,
              );
            }
            await tester.ensureVisible(finder);
            await tester.pumpAndSettle();
          }

          Future<void> tapIcon(String label, {String? card}) async {
            final f = card == null
                ? find.byTooltip(label)
                : find
                      .descendant(
                        of: find.byKey(ValueKey(card)),
                        matching: find.byTooltip(label),
                      )
                      .first;
            await show(f);
            await tester.tap(f);
            if (label == 'Archivar caso completado') {
              await tester.pump();
              await tester.pump(const Duration(milliseconds: 300));
              expect(find.text('Caso finalizado'), findsOneWidget);
            } else {
              await tester.pumpAndSettle();
            }
          }

          if (name.contains('archive') || name.endsWith('reactivate')) {
            await tapIcon('Ver archivo');
          }
          if (name.contains('active')) {
            await show(
              find.byKey(
                ValueKey(
                  name.contains('support') ? 'support/nina' : 'adoption/luna',
                ),
              ),
            );
          }
          if (name.contains('filters')) {
            await tester.tap(find.text('Filtrar'));
            await tester.pumpAndSettle();
          }
          if (name == 'bccd-cases-support-close') {
            await tapIcon('Ver desglose', card: 'support/milo');
          }
          if (name.contains('close')) {
            await tapIcon(
              'Cerrar caso',
              card: name.contains('support') ? 'support/milo' : 'adoption/luna',
            );
          }
          if (name.endsWith('close-other')) {
            await tester.tap(find.byKey(const ValueKey('owned-close-reason')));
            await tester.pumpAndSettle();
            await tester.tap(find.text('Otro motivo').last);
            await tester.pumpAndSettle();
          }
          if (name.endsWith('reactivate')) {
            await tapIcon(
              'Reactivar caso',
              card: 'adoption/bruno-adopt-cerrado',
            );
          }
          if (name.endsWith('discard')) {
            await tapIcon('Archivar borrador', card: 'adoption/max-rejected');
          }
          if (name.endsWith('breakdown')) {
            await tapIcon('Ver desglose', card: 'support/milo');
          }
          if (name.endsWith('completed')) {
            await tapIcon('Archivar caso completado', card: 'support/nina');
          }
        }
        if (spec.$1.startsWith('bccd-messages')) {
          if (spec.$1.contains('pet') || spec.$1.contains('unread-empty')) {
            await tester.tap(
              find.byKey(
                ValueKey(
                  'rescuer-pet-${spec.$1.contains('unread-empty') ? bccdMessagesRockyGroupId : bccdMessagesLunaGroupId}',
                ),
              ),
            );
            await tester.pumpAndSettle();
          }
          if (spec.$1.contains('unread')) {
            await tester.tap(
              find.byKey(const ValueKey('rescuer-unread-filter')),
            );
            await tester.pumpAndSettle();
          }
        }
        if (spec.$1.startsWith('bccd-')) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 150)),
          );
          await tester.pump();
        }
        if (spec.$1.startsWith('rescuer-home')) {
          expect(find.text('Mis pendientes'), findsNothing);
          expect(find.text('Completar mi perfil'), findsNothing);
          expect(
            find.byKey(const ValueKey('home-complete-profile')),
            findsNothing,
          );
          expect(container.read(routerProvider).state.uri.path, '/rescuer');
          expect(find.text('Volver a intentar'), findsNothing);
          if (spec.$1.contains('empty') || spec.$1.contains('unverified')) {
            expect(find.text('¿Empezamos?'), findsOneWidget);
            expect(
              find.byKey(const ValueKey('home-adoption-cases')),
              findsNothing,
            );
          } else {
            expect(
              find.byKey(const ValueKey('home-adoption-cases')),
              findsOneWidget,
            );
          }
        }
        await tester.runAsync(
          () => saveCapture(key, '${out.path}/${spec.$1}.png'),
        );
        if (spec.$1 == 'pending-stripe-dialog') {
          final close = find.byKey(
            const ValueKey('pending-stripe-dialog-close'),
          );
          await tester.ensureVisible(close);
          await tester.pumpAndSettle();
          await tester.tap(close);
          await tester.pumpAndSettle();
          expect(container.read(routerProvider).state.uri.path, '/my-cases');
          expect(
            container.read(routerProvider).state.uri.queryParameters['program'],
            'support',
          );
          expect(pendingStripeCase!.current.pendingStripe, isTrue);
          expect(pendingStripeCase.actions, ['submit']);
          expect(pendingStripePayments!.actions, isEmpty);
        }
        if (spec.$1.contains('rescuer-profile-reference-metric-focus')) {
          await tester.tap(find.byType(RescuerVerificationCard));
          await tester.pumpAndSettle();
          expect(container.read(routerProvider).state.uri.path, '/settings');
          expect(find.text('Cuenta verificada'), findsOneWidget);
          expect(repo.profile.mode, 'rescuer');
        }
        if (spec.$1.contains('rescuer-profile-reference-transfer-focus') ||
            spec.$1 == 'rescuer-settings-footer') {
          await tester.tap(
            find.widgetWithText(
              TextButton,
              spec.$1.contains('reference-transfer-focus')
                  ? 'Mi cuenta'
                  : 'Cuenta y privacidad',
            ),
          );
          await tester.pumpAndSettle();
          if (spec.$1.contains('reference-transfer-focus')) {
            expect(container.read(routerProvider).state.uri.path, '/settings');
            final account = find.widgetWithText(
              TextButton,
              'Cuenta y privacidad',
            );
            await tester.scrollUntilVisible(
              account,
              200,
              scrollable: find.byType(Scrollable).first,
            );
            await Scrollable.ensureVisible(
              tester.element(account),
              alignment: .5,
            );
            await tester.pumpAndSettle();
            await tester.tap(account);
            await tester.pumpAndSettle();
          }
          expect(
            container.read(routerProvider).state.uri.path,
            '/settings/account',
          );
          final privacy = find.text('Privacidad y eliminación');
          await tester.scrollUntilVisible(
            privacy,
            240,
            scrollable: find.byType(Scrollable).first,
          );
          await tester.pumpAndSettle();
          await tester.tap(privacy);
          await tester.pumpAndSettle();
          expect(
            container.read(routerProvider).state.uri.path,
            '/account-privacy',
          );
          expect(repo.profile.mode, 'rescuer');
          expect(repo.profile.id, 'one');
        }
        if (spec.$1 == 'rescuer-settings-mode-focus') {
          await tester.tap(
            find.byKey(const ValueKey('rescuer-adoptant-banner')),
          );
          await tester.pumpAndSettle();
          expect(repo.profile.mode, 'donor');
          expect(repo.profile.id, 'one');
          expect(container.read(routerProvider).state.uri.path, '/adoptions');
        }
        if (spec.$1 == 'rescuer-settings-logout-focus') {
          await tester.tap(find.byType(DonorLogoutRow));
          await tester.pumpAndSettle();
          expect(repo.current, isNull);
          expect(container.read(identityControllerProvider).identity, isNull);
        }
        if (spec.$1 == 'rescuer-settings-social-dialog-valid') {
          final social = container.read(
            rescuerProfileRepositoryProvider,
          ) as SettingsSocialCaptureProfile;
          expect(social.value['owner_id'], 'one');
          expect(social.value['version'], 3);
          final save = find.descendant(
            of: find.byType(RescuerSocialDialog),
            matching: find.byType(FilledButton),
          );
          await tester.tap(save);
          await tester.pumpAndSettle();
          expect(find.byType(RescuerSocialDialog), findsNothing);
          expect(social.saves, 1);
          expect(social.value['version'], 4);
          expect(social.value['status'], 'draft');
          expect(
            social.value['instagram_url'],
            'https://www.instagram.com/maria.rescata',
          );
          expect(social.value['owner_id'], 'one');
          expect(
            find.textContaining('Los cambios pasan por revisión.'),
            findsOneWidget,
          );
          expect(repo.profile.mode, 'rescuer');
        }
        if (spec.$1.startsWith('public-profile-state-loading') ||
            spec.$1.startsWith('public-profile-state-error')) {
          final fixture = community as PublicProfileStateCaptureCommunity;
          final loading = fixture.state == 'loading';
          if (loading) {
            await fixture.finishLoading();
          } else {
            fixture.state = 'ready';
            await tester.tap(find.text('Volver a intentar'));
          }
          await tester.pumpAndSettle();
          expect(find.byType(PublicProfileIdentity), findsOneWidget);
          expect(find.text('María R.'), findsOneWidget);
          expect(
            fixture.requestedProfiles,
            loading ? ['owner'] : ['owner', 'owner'],
          );
          expect(container.read(routerProvider).state.uri.path, spec.$2);
          actualPublicRecovery++;
        }
        if (spec.$1.startsWith('private-file')) {
          expect(find.byTooltip('Regresar').hitTestable(), findsOneWidget);
          await tester.tap(find.byTooltip('Regresar'));
          await tester.pumpAndSettle();
          expect(container.read(routerProvider).state.uri.path, spec.$2);
          expect(privateFile.saveCalls, 0);
          actualPrivateFileNavigation++;
        }
        if (spec.$1.startsWith('connect-account') &&
            !spec.$1.contains('content')) {
          expect(find.byTooltip('Regresar').hitTestable(), findsOneWidget);
          await tester.tap(find.byTooltip('Regresar'));
          await tester.pumpAndSettle();
          expect(
            container.read(routerProvider).state.uri.path,
            '/settings/account',
          );
          expect(repo.profile.mode, 'rescuer');
          actualConnectNavigation++;
        }
        if (spec.$1 == 'account-access-options' ||
            spec.$1 == 'account-access-options-large') {
          final privacy = find.text('Privacidad y eliminación');
          await tester.scrollUntilVisible(privacy, 200);
          await tester.ensureVisible(privacy);
          await tester.pumpAndSettle();
          expect(privacy.hitTestable(), findsOneWidget);
          await tester.tap(privacy);
          await tester.pumpAndSettle();
          expect(
            container.read(routerProvider).state.uri.path,
            '/account-privacy',
          );
          await tester.tap(find.byTooltip('Regresar'));
          await tester.pumpAndSettle();
          expect(
            container.read(routerProvider).state.uri.path,
            '/settings/account',
          );
          expect(find.byTooltip('Regresar').hitTestable(), findsOneWidget);
          await tester.tap(find.byTooltip('Regresar'));
          await tester.pumpAndSettle();
          expect(container.read(routerProvider).state.uri.path, '/profile');
          expect(repo.profile.mode, 'rescuer');
          actualAccountNavigation++;
        }
        if (spec.$1 == 'my-adoptions' || spec.$1 == 'my-adoptions-large') {
          final back = find.byTooltip('Regresar');
          expect(back.hitTestable(), findsOneWidget);
          await tester.tap(back);
          await tester.pumpAndSettle();
          expect(container.read(routerProvider).state.uri.path, '/profile');
        }
        if (savedHold != null) {
          await savedHold.cancel();
          await tester.pumpAndSettle();
          expect(container.read(routerProvider).state.uri.path, '/saved');
        }
        if (settingsHold != null) {
          await settingsHold.cancel();
          await tester.pumpAndSettle();
          expect(container.read(routerProvider).state.uri.path, '/settings');
        }
        if (helpHold != null) {
          await helpHold.cancel();
          await tester.pumpAndSettle();
          expect(container.read(routerProvider).state.uri.path, '/help');
          final topic = find.widgetWithText(
            OutlinedButton,
            'Cómo funcionan los apoyos',
          );
          expect(
            tester
                .widget<OutlinedButton>(topic)
                .style!
                .backgroundColor!
                .resolve({}),
            Colors.white,
          );
          await tester.tap(topic);
          await tester.pumpAndSettle();
          expect(
            tester
                .widget<OutlinedButton>(topic)
                .style!
                .backgroundColor!
                .resolve({}),
            const Color(0xfffff8e0),
          );
        }
        if (spec.$1.contains('social-dialog-keyboard')) {
          await tester.tap(find.text('Cancelar'));
          await tester.pumpAndSettle();
          expect(find.byType(RescuerSocialDialog), findsNothing);
          expect(
            (container.read(
              rescuerProfileRepositoryProvider,
            ) as SettingsSocialCaptureProfile).saves,
            0,
          );
        }
      }
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      if (spec.$1.startsWith('contribution-waiting')) {
        waitingPayment.response.completeError(Exception('fixture complete'));
        await tester.pump();
      }
      tester.view.resetViewInsets();
      container.dispose();
      await repo.changes.close();
    }
    expect(
      actualAccountNavigation,
      expectedAccountNavigation,
      reason:
          'Every selected account navigation fixture must execute its checks',
    );
    expect(
      actualConnectNavigation,
      expectedConnectNavigation,
      reason:
          'Every selected Connect navigation fixture must execute its checks',
    );
    expect(
      actualPrivateFileNavigation,
      expectedPrivateFileNavigation,
      reason: 'Every selected private file fixture must return to its request',
    );
    expect(
      actualPublicRecovery,
      expectedPublicRecovery,
      reason: 'Every selected loading or failed public profile must recover',
    );
    expect(
      captureCount,
      greaterThan(0),
      reason: 'CAPTURE_FILTER must select at least one screen',
    );
    debugNetworkImageHttpClientProvider = null;
    debugDisableShadows = true;
  });
}

class SettingsSocialCaptureProfile extends FakeRescuerProfile {
  @override
  String? get userId => 'one';
}

// Isolated integral20d21 fixtures. They contain no real person, account or payment.
const _integralGuardianPets = [
  ('case-one', 'Luna', 'integral-luna.jpg', 'guardian-luna.jpg'),
  ('case-two', 'Milo', 'integral-milo.jpg', 'guardian-milo.jpg'),
  ('case-three', 'Rocky', 'integral-rocky.jpg', 'guardian-urgent.jpg'),
  ('case-four', 'Bella', 'integral-bella.jpg', 'guardian-reports.jpg'),
];

class _IntegralGuardianCommunity extends ImpactCaptureCommunity {
  _IntegralGuardianCommunity() : super(false);
  @override
  Future<List<Json>> personalImpact() async => [
    for (final pet in _integralGuardianPets)
      {
        'case_id': pet.$1,
        'allocated_cents': 9200,
        'public_data': {
          'pet_name': pet.$2,
          'photos': [pet.$3],
        },
        'updates': <Json>[],
      },
  ];
}

class _IntegralGuardianMonthly extends FakeMonthlyImpact {
  @override
  Future<MonthlyPersonalImpact> personal({String? month}) async =>
      MonthlyPersonalImpact(
        month: month ?? currentMonth,
        currentMonth: currentMonth,
        allocatedCents: 36800,
        casesSupported: _integralGuardianPets.length,
        caseIds: [for (final pet in _integralGuardianPets) pet.$1],
      );
}

class _IntegralGuardianRescue extends FakeRescue {
  List<RescueRecord> get publicCases => [
    for (final pet in _integralGuardianPets)
      RescueRecord({
        'id': pet.$1,
        'owner_id': 'synthetic-rescuer',
        'kind': 'case',
        'status': 'approved',
        'rescuer_name': 'Refugio de prueba',
        'public_data': {
          'pet_name': pet.$2,
          'story': 'Caso sintético con una aportación asignada confirmada.',
          'photos': [pet.$3],
        },
      }),
  ];
  @override
  Future<DataPage<RescueRecord>> completeCaseCatalog(String caseId) async {
    final cases = publicCases.where((item) => item.id == caseId).toList();
    return DataPage(cases, cases.length);
  }

  @override
  Future<DataPage<RescueRecord>> catalog(int page, {String? caseId}) async {
    final cases = publicCases
        .where((item) => caseId == null || item.id == caseId)
        .toList();
    return DataPage(page == 1 ? cases : [], cases.length);
  }

  @override
  Future<String> fileUrl(String path) async => 'https://fixture.invalid/$path';
}

Future<void> captureIntegralGuardian(
  WidgetTester tester,
  Directory out,
  String filter,
) async {
  await tester.runAsync(() => out.create(recursive: true));
  final photos = <String, Uint8List>{};
  for (final pet in _integralGuardianPets) {
    photos[pet.$3] = (await rootBundle.load('assets/guardian/${pet.$4}')).buffer
        .asUint8List();
  }
  var captured = 0;
  for (final state in ['support-active', 'registered', 'pending', 'canceled']) {
    for (final variant in [
      ('normal', 1.0, 377.0),
      ('115', 1.15, 377.0),
      ('200', 2.0, 320.0),
    ]) {
      final name = 'integral-guardian-$state-${variant.$1}';
      if (!name.startsWith(filter)) continue;
      // This helper runs exclusively inside the capture testWidgets above.
      // ignore: invalid_use_of_visible_for_testing_member
      SharedPreferences.setMockInitialValues({});
      tester.view.physicalSize = Size(variant.$3, 852);
      tester.platformDispatcher.textScaleFactorTestValue = variant.$2;
      final identity = FakeIdentityRepository()
        ..user = const Identity(
          'one',
          'synthetic@example.test',
          verified: true,
        );
      final guardian = RegistrationGuardian();
      if (state == 'support-active') {
        guardian.value = {'plan': activePlan(), 'activation': null};
      } else {
        guardian.registrationValue = registration(
          '72000000-0000-4000-8000-000000000002',
          status: state == 'pending' ? 'method_pending' : state,
        );
      }
      final rescue = _IntegralGuardianRescue();
      final container = ProviderContainer(
        overrides: [
          identityRepositoryProvider.overrideWithValue(identity),
          guardianRepositoryProvider.overrideWithValue(guardian),
          guardianEnabledProvider.overrideWithValue(true),
          communityRepositoryProvider.overrideWithValue(
            _IntegralGuardianCommunity(),
          ),
          monthlyImpactRepositoryProvider.overrideWithValue(
            _IntegralGuardianMonthly(),
          ),
          rescueRepositoryProvider.overrideWithValue(rescue),
          caseUpdateRepositoryProvider.overrideWithValue(FakeCaseUpdates()),
          photoRuntimeProvider.overrideWith((ref) {
            final runtime = PhotoRuntime(
              store: MemoryPhotoStore(),
              actor: 'one',
              download: (url, _) async => photos[url.pathSegments.last]!,
            );
            ref.onDispose(runtime.dispose);
            return runtime;
          }),
          routerInitialLocationProvider.overrideWithValue(
            state == 'support-active' ? '/rescue-cases' : '/guardian',
          ),
        ],
      );
      final key = GlobalKey();
      try {
        // Complete download/decode in real async before RemotePhoto mounts.
        // A post-mount prewarm cannot clear a widget's cached load failure.
        if (state == 'support-active') {
          await tester.runAsync(() async {
            final runtime = container.read(photoRuntimeProvider);
            for (final pet in _integralGuardianPets) {
              await runtime.load(rescuePhotoSource(rescue, pet.$3), width: 384);
            }
          });
        }
        await tester.pumpWidget(
          RepaintBoundary(
            key: key,
            child: UncontrolledProviderScope(
              container: container,
              child: const DopmiApp(),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: name);
        if (state == 'support-active') {
          expect(
            find.byTooltip('Foto no disponible. Reintentar foto'),
            findsNothing,
            reason: '$name must show the warmed public fixture photos',
          );
          final horizontal = find.ancestor(
            of: find.byKey(const ValueKey('impact-ring-case-one')),
            matching: find.byWidgetPredicate(
              (widget) =>
                  widget is Scrollable &&
                  widget.axisDirection == AxisDirection.right,
            ),
          );
          expect(horizontal, findsOneWidget);
          final lastRing = find.byKey(
            ValueKey('impact-ring-${_integralGuardianPets.last.$1}'),
          );
          await tester.scrollUntilVisible(lastRing, 80, scrollable: horizontal);
          expect(lastRing.hitTestable(), findsOneWidget);
          await tester.runAsync(
            () => saveCapture(key, '${out.path}/$name-rings-last.png'),
          );
          final firstRing = find.byKey(
            ValueKey('impact-ring-${_integralGuardianPets.first.$1}'),
          );
          await tester.scrollUntilVisible(
            firstRing,
            -80,
            scrollable: horizontal,
          );
          // ensureVisible aligns the inner ring inset, not the rail's true start.
          // Return with a real gesture so the reversible flight can resume.
          await tester.drag(horizontal, const Offset(400, 0));
          await tester.pumpAndSettle();
          expect(
            tester.state<ScrollableState>(horizontal).position.pixels,
            closeTo(0, .01),
          );
          expect(firstRing.hitTestable(), findsOneWidget);
        }
        await tester.runAsync(() => saveCapture(key, '${out.path}/$name.png'));
        captured++;
        if (state == 'support-active') {
          final hero = find.byKey(const ValueKey('impact-hero-case-one'));
          final heroOpacity = find.byKey(const ValueKey('impact-hero-opacity'));
          final flight = find.byKey(const ValueKey('impact-photo-flight'));
          final outer = find.ancestor(
            of: hero,
            matching: find.byType(Scrollable),
          );
          expect(outer, findsOneWidget);
          final actions = <Map<String, Object>>[];
          Future<void> saveMoment(String suffix, String action) async {
            expect(tester.takeException(), isNull, reason: '$name $suffix');
            final file = '$name-$suffix.png';
            actions.add({
              'file': file,
              'action': action,
              'scroll_pixels': tester
                  .state<ScrollableState>(outer)
                  .position
                  .pixels,
              'hero_opacity': tester.widget<Opacity>(heroOpacity).opacity,
              'flight_visible': flight.evaluate().isNotEmpty,
            });
            await tester.runAsync(() => saveCapture(key, '${out.path}/$file'));
          }

          // Real vertical drags on the page drive the existing scroll listener.
          // No controller jump or private animation state is injected.
          for (
            var attempt = 0;
            attempt < 8 && flight.evaluate().isEmpty;
            attempt++
          ) {
            await tester.drag(outer, const Offset(0, -60));
            await tester.pump(const Duration(milliseconds: 100));
            await tester.pump();
          }
          expect(
            flight,
            findsOneWidget,
            reason: '$name must expose an intermediate flight',
          );
          expect(
            tester.widget<Opacity>(heroOpacity).opacity,
            allOf(greaterThan(0), lessThan(1)),
          );
          await saveMoment(
            'midflight',
            'Desplazamiento vertical en pasos de 60 px hasta el vuelo intermedio',
          );

          for (
            var attempt = 0;
            attempt < 16 && tester.widget<Opacity>(heroOpacity).opacity > 0;
            attempt++
          ) {
            await tester.drag(outer, const Offset(0, -60));
            await tester.pump(const Duration(milliseconds: 100));
            await tester.pump();
          }
          expect(
            flight,
            findsNothing,
            reason: '$name flight must finish at its own ring',
          );
          expect(tester.widget<Opacity>(heroOpacity).opacity, 0);
          await saveMoment(
            'endflight',
            'Continuar el desplazamiento vertical hasta completar el vuelo',
          );

          if (variant.$1 == '200') {
            final heading = find.text('Ayudar se siente bien');
            expect(heading, findsOneWidget);
            await Scrollable.ensureVisible(
              tester.element(heading),
              alignment: .2,
            );
            await tester.pump(const Duration(milliseconds: 100));
            await tester.pump();
            await saveMoment(
              'hero-heading',
              'Mostrar el encabezado completo con texto al 200 %',
            );
            final heroName = find.byKey(const ValueKey('impact-collage-name'));
            expect(heroName, findsOneWidget);
            await Scrollable.ensureVisible(
              tester.element(heroName),
              alignment: .3,
            );
            await tester.pump(const Duration(milliseconds: 100));
            await tester.pump();
            await saveMoment(
              'hero-name',
              'Mostrar el nombre de la mascota asignada con texto al 200 %',
            );
          }

          final amount = find.byKey(
            const ValueKey('impact-stat-Asignados de tus aportaciones'),
          );
          await Scrollable.ensureVisible(tester.element(amount), alignment: .4);
          await tester.pumpAndSettle();
          await saveMoment(
            'personal-amount',
            'Mostrar el importe íntegro; desplazable horizontalmente si excede el ancho con texto grande',
          );

          final amountScroll = find.byKey(
            const ValueKey(
              'impact-amount-scroll-Asignados de tus aportaciones',
            ),
          );
          if (amountScroll.evaluate().isNotEmpty) {
            await tester.drag(amountScroll, const Offset(-400, 0));
            await tester.pumpAndSettle();
            final amountPosition = tester
                .state<ScrollableState>(
                  find.descendant(
                    of: amountScroll,
                    matching: find.byType(Scrollable),
                  ),
                )
                .position;
            expect(
              amountPosition.pixels,
              closeTo(amountPosition.maxScrollExtent, .01),
            );
            await saveMoment(
              'personal-amount-end',
              'Deslizar el importe hasta su extremo final',
            );
            await tester.drag(amountScroll, const Offset(400, 0));
            await tester.pumpAndSettle();
            expect(amountPosition.pixels, closeTo(0, .01));
            await saveMoment(
              'personal-amount-start',
              'Volver al inicio del importe sin partir ni elidir cifras',
            );
          }
          final lower = find.text('Este mes logramos');
          expect(lower, findsOneWidget);
          await Scrollable.ensureVisible(tester.element(lower), alignment: .1);
          await tester.pump(const Duration(milliseconds: 100));
          await tester.pump();
          await saveMoment('monthly', 'Mostrar el mosaico comunitario del mes');
          await tester.runAsync(
            () =>
                File('${out.path}/$name-actions.json')
                    .writeAsString(jsonEncode(actions)),
          );
        }
      } finally {
        await tester.pumpWidget(const SizedBox());
        container.dispose();
        await identity.changes.close();
      }
    }
  }
  expect(
    captured,
    greaterThan(0),
    reason: 'No integral Guardian fixture matches $filter',
  );
}

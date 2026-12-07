import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:provider/provider.dart';
import 'package:papikost_mobile/data/models/user_model.dart';
import 'package:papikost_mobile/data/repositories/notification_repository.dart';
import 'package:papikost_mobile/data/repositories/admin_user_repository.dart';
import 'package:papikost_mobile/features/auth/presentation/providers/auth_provider.dart';
import 'package:papikost_mobile/features/notifications/notifications_page.dart';
import 'package:papikost_mobile/features/admin/presentation/pages/identity_queue_page.dart';
import 'package:papikost_mobile/features/admin/presentation/pages/admin_users_page.dart';
import 'package:papikost_mobile/features/admin/presentation/providers/admin_users_provider.dart';
import '../../support/fixtures/auth_fixtures.dart';
import '../../support/fixtures/verification_fixtures.dart';

class _Notices extends Mock implements NotificationRepository {}

class _Accounts extends Mock implements AdminUserRepository {}

void main() {
  testWidgets(
    'rejection requires nonblank reason and trims it before returning',
    (t) async {
      String? result;
      await t.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (ctx) => TextButton(
              onPressed: () async {
                result = await showDialog<String>(
                  context: ctx,
                  builder: (_) => const RejectionDialog(),
                );
              },
              child: const Text('Tolak'),
            ),
          ),
        ),
      );
      await t.tap(find.text('Tolak'));
      await t.pumpAndSettle();
      await t.enterText(find.byType(TextFormField), '   ');
      await t.tap(find.text('Kirim keputusan'));
      await t.pumpAndSettle();
      expect(find.text('Alasan wajib diisi.'), findsOneWidget);
      await t.enterText(find.byType(TextFormField), '  KK kabur  ');
      await t.tap(find.text('Kirim keputusan'));
      await t.pumpAndSettle();
      expect(result, 'KK kabur');
    },
  );
  testWidgets('badge and inbox follow read state from recipient streams', (
    t,
  ) async {
    final repo = _Notices(), authRepo = MockAuthRepository();
    final counts = StreamController<int>.broadcast(),
        inbox = StreamController<List<AccountNotice>>.broadcast();
    when(() => authRepo.getCurrentUser()).thenAnswer((_) async => testUser);
    final auth = AuthProvider(repository: authRepo);
    await auth.checkAuthStatus();
    when(() => repo.unread(testUser.id)).thenAnswer((_) => counts.stream);
    when(() => repo.inbox(testUser.id)).thenAnswer((_) => inbox.stream);
    when(() => repo.markRead('event')).thenAnswer((_) async {
      counts.add(0);
      inbox.add([
        const AccountNotice(
          'event',
          'Keputusan',
          'KK kabur',
          true,
          null,
          'VERIFIKASI_BERKAS',
          null,
        ),
      ]);
    });
    await t.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<AuthProvider>.value(value: auth),
          Provider<NotificationRepository>.value(value: repo),
        ],
        child: const MaterialApp(
          home: Column(
            children: [
              NotificationBell(),
              Expanded(child: NotificationsPage()),
            ],
          ),
        ),
      ),
    );
    counts.add(1);
    inbox.add([
      const AccountNotice(
        'event',
        'Keputusan',
        'KK kabur',
        false,
        null,
        'VERIFIKASI_BERKAS',
        null,
      ),
    ]);
    await t.pumpAndSettle();
    expect(find.text('1'), findsOneWidget);
    await t.tap(find.byTooltip('Tandai dibaca'));
    await t.pumpAndSettle();
    verify(() => repo.markRead('event')).called(1);
    expect(find.byTooltip('Tandai dibaca'), findsNothing);
    expect(t.widget<Badge>(find.byType(Badge)).isLabelVisible, false);
    await t.pumpWidget(const SizedBox());
    await counts.close();
    await inbox.close();
    auth.dispose();
  });
  testWidgets(
    'reactivating a suspended account requires explicit confirmation',
    (t) async {
      final repo = _Accounts();
      final user = UserModel.fromJson({
        ...testUser.toJson(),
        'isActive': false,
      });
      when(() => repo.watchUsers()).thenAnswer((_) => Stream.value([user]));
      when(() => repo.setActive(user.id, true)).thenAnswer((_) async {});
      final accounts = AdminUsersProvider(repository: repo)
        ..bindUser(verificationAdmin);
      await t.pumpWidget(
        ChangeNotifierProvider.value(
          value: accounts,
          child: const MaterialApp(home: AdminUsersPage()),
        ),
      );
      await t.pumpAndSettle();
      await t.tap(find.text(user.name));
      await t.pumpAndSettle();
      Future<void> confirm() async {
        await t.ensureVisible(find.text('Aktifkan akun'));
        await t.tap(find.text('Aktifkan akun'));
        await t.pumpAndSettle();
      }

      await confirm();
      await t.tap(find.text('Batal'));
      await t.pumpAndSettle();
      verifyNever(() => repo.setActive(user.id, true));
      await confirm();
      await t.tap(find.widgetWithText(FilledButton, 'Aktifkan'));
      await t.pumpAndSettle();
      verify(() => repo.setActive(user.id, true)).called(1);
      await t.pumpWidget(const SizedBox());
      accounts.dispose();
    },
  );
}

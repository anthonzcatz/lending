import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lending_app/features/auth/application/auth_controller.dart';
import 'package:lending_app/features/settings/presentation/security_settings_page.dart';

class TestAuthController extends AuthController {
  @override
  AuthState build() => const AuthState(status: AuthStatus.authenticated);
}

void main() {
  testWidgets('current password accepts an existing legacy credential', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [authControllerProvider.overrideWith(TestAuthController.new)],
        child: const MaterialApp(home: SecuritySettingsPage()),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextFormField).at(0), '123456!!!');
    await tester.enterText(find.byType(TextFormField).at(1), 'abc12345');
    await tester.enterText(find.byType(TextFormField).at(2), 'abc12345');

    final form = tester.state<FormState>(find.byType(Form));
    expect(form.validate(), isTrue);
  });
}

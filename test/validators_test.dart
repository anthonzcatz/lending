import 'package:flutter_test/flutter_test.dart';
import 'package:lending_app/core/utils/validators.dart';

void main() {
  test('login password accepts existing non-empty credentials', () {
    expect(Validators.loginPassword('123456!!!'), isNull);
    expect(Validators.loginPassword('password-without-numbers'), isNull);
    expect(Validators.loginPassword(''), isNotNull);
    expect(Validators.loginPassword(null), isNotNull);
  });

  test('new password validation still requires letters and numbers', () {
    expect(Validators.password('123456!!!'), 'Use both letters and numbers');
    expect(Validators.password('lettersOnly'), 'Use both letters and numbers');
    expect(Validators.password('abc12345'), isNull);
  });
}

import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/features/auth/domain/me.dart';

const Map<String, Object?> _meJson = {
  'id': 'u1',
  'email': 'nour.s@lamma.example',
  'username': null,
  'displayName': 'nour.s',
  'avatarUrl': null,
  'needsOnboarding': true,
};

void main() {
  test('Me decodes the API object, with a null username before onboarding', () {
    final me = Me.fromJson(_meJson);

    expect(me.id, 'u1');
    expect(me.email, 'nour.s@lamma.example');
    expect(me.username, isNull);
    expect(me.needsOnboarding, isTrue);
  });

  test('Me compares by value', () {
    expect(Me.fromJson(_meJson), Me.fromJson(_meJson));
    expect(Me.fromJson(_meJson).hashCode, Me.fromJson(_meJson).hashCode);
    expect(Me.fromJson(Map.of(_meJson)..['username'] = 'nour'), isNot(Me.fromJson(_meJson)));
  });

  test('a body of the wrong shape is a TypeError (ApiClient turns it into a failure)', () {
    expect(() => Me.fromJson(const {'id': 1}), throwsA(isA<TypeError>()));
    expect(() => Me.fromJson(null), throwsA(isA<TypeError>()));
  });

  test('AuthSession decodes tokens and the player', () {
    final session = AuthSession.fromJson(const {
      'accessToken': 'a',
      'refreshToken': 'r',
      'user': _meJson,
    });

    expect(session.accessToken, 'a');
    expect(session.refreshToken, 'r');
    expect(session.user.id, 'u1');
  });
}

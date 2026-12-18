import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/features/auth/domain/username_rules.dart';

void main() {
  group('UsernameRules.isWellFormed', () {
    test('accepts 3-20 characters of a-z 0-9 _ .', () {
      for (final name in ['abc', 'mahmoud_10', 'a.b', 'x' * 20, '_ab', 'a1_']) {
        expect(UsernameRules.isWellFormed(name), isTrue, reason: name);
      }
    });

    test('rejects the rest', () {
      for (final name in ['ab', 'x' * 21, '.abc', 'abc.', 'a b', 'اسم_عربي', 'a-b', 'ABC', '']) {
        expect(UsernameRules.isWellFormed(name), isFalse, reason: name);
      }
    });
  });

  test('normalize trims and lower-cases like the API', () {
    expect(UsernameRules.normalize('  Mahmoud_10 '), 'mahmoud_10');
  });

  group('suggestions', () {
    test('derive two valid names from an email local part', () {
      expect(UsernameRules.suggestions('mahmoud'), ['mahmoud.estim', 'mahmoud_10']);
      for (final name in UsernameRules.suggestions('Nour.S+tag')) {
        expect(UsernameRules.isWellFormed(name), isTrue, reason: name);
      }
    });

    test('are cut to fit the length limit', () {
      final names = UsernameRules.suggestions('a' * 30);
      expect(names, isNotEmpty);
      expect(names.every((name) => name.length <= UsernameRules.maxLength), isTrue);
    });

    test('are empty when nothing usable is left', () {
      expect(UsernameRules.suggestions('...'), isEmpty);
      expect(UsernameRules.suggestions('نور'), isEmpty);
    });
  });

  test('sanitize keeps only username characters and trims dots', () {
    expect(UsernameRules.sanitize('..Nour S!@x.'), 'nourSx'.toLowerCase());
  });

  test('UsernameUnavailableReason reads the wire values', () {
    expect(UsernameUnavailableReason.fromWire('TAKEN'), UsernameUnavailableReason.taken);
    expect(UsernameUnavailableReason.fromWire('RESERVED'), UsernameUnavailableReason.reserved);
    expect(UsernameUnavailableReason.fromWire('INVALID'), UsernameUnavailableReason.invalid);
    expect(UsernameUnavailableReason.fromWire('NEW'), isNull);
    expect(UsernameUnavailableReason.fromWire(null), isNull);
  });

  test('UsernameAvailability decodes the API answer', () {
    final free = UsernameAvailability.fromJson({'available': true});
    final taken = UsernameAvailability.fromJson({'available': false, 'reason': 'TAKEN'});
    expect(free.available, isTrue);
    expect(free.reason, isNull);
    expect(taken.available, isFalse);
    expect(taken.reason, UsernameUnavailableReason.taken);
  });
}

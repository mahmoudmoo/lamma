import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/core/network/app_failure.dart';
import 'package:lamma/features/friends/application/user_search_controller.dart';
import 'package:lamma/features/friends/domain/friends_models.dart';

import '../../helpers/fake_backend.dart';

void main() {
  late FakeBackend backend;
  late ProviderContainer container;

  setUp(() {
    backend =
        FakeBackend()
          ..seed(email: 'karim@lamma.example', password: 'pw', username: 'karim')
          ..seed(email: 'kamal@lamma.example', password: 'pw', username: 'kamal')
          ..seed(email: 'nour@lamma.example', password: 'pw', username: 'nour');
    container = ProviderContainer(overrides: backend.overrides(MemorySecureStore()));
    addTearDown(container.dispose);
  });

  UserSearchController search() => container.read(userSearchControllerProvider.notifier);
  UserSearchState state() => container.read(userSearchControllerProvider);

  void run(void Function(FakeAsync async) body) => fakeAsync((async) {
    final keepAlive = container.listen(userSearchControllerProvider, (_, _) {});
    body(async);
    keepAlive.close();
  });

  test('fewer than 2 characters is idle and sends nothing', () {
    run((async) {
      search().setQuery(' K ');
      async.elapse(const Duration(seconds: 1));

      expect(state().phase, UserSearchPhase.idle);
      expect(state().query, 'k');
      expect(backend.friendsApi.searches, isEmpty);
    });
  });

  test('characters a username cannot have are invalid and send nothing', () {
    run((async) {
      search().setQuery('ka rim');
      async.elapse(const Duration(seconds: 1));

      expect(state().phase, UserSearchPhase.invalid);
      expect(backend.friendsApi.searches, isEmpty);
    });
  });

  test('typing sends one request after the pause, lower-cased', () {
    run((async) {
      for (final text in ['Ka', 'Kar', 'Kari']) {
        search().setQuery(text);
        async.elapse(const Duration(milliseconds: 100));
      }
      expect(state().phase, UserSearchPhase.searching);
      expect(backend.friendsApi.searches, isEmpty);

      async.elapse(UserSearchController.debounce);

      expect(backend.friendsApi.searches, ['kari']);
      expect(state().phase, UserSearchPhase.done);
      expect(state().results.single.user.username, 'karim');
      expect(state().results.single.relation, UserRelation.none);
    });
  });

  test('a slow answer for an older prefix never replaces the newer one', () {
    run((async) {
      final slow = backend.friendsApi.searchGates['ka'] = Completer<void>();
      search().setQuery('ka');
      async.elapse(UserSearchController.debounce);
      search().setQuery('kam');
      async.elapse(UserSearchController.debounce);
      expect(state().results.single.user.username, 'kamal');

      slow.complete();
      async.flushMicrotasks();

      expect(state().query, 'kam');
      expect(state().results.single.user.username, 'kamal');
    });
  });

  test('a failure is reported with its code and retry runs it again', () {
    run((async) {
      backend.failNext = const AppFailure(code: AppErrorCode.rateLimited, statusCode: 429);
      search().setQuery('ka');
      async.elapse(UserSearchController.debounce);
      expect(state().phase, UserSearchPhase.failed);
      expect(state().failure, AppErrorCode.rateLimited);

      unawaited(search().retry());
      async.flushMicrotasks();

      expect(state().phase, UserSearchPhase.done);
      expect(state().results, hasLength(2));
      expect(backend.friendsApi.searches, ['ka', 'ka']);
    });
  });
}

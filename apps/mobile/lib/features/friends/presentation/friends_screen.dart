import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lamma/app/theme.dart';
import 'package:lamma/core/l10n/l10n.dart';
import 'package:lamma/features/friends/application/friends_controller.dart';
import 'package:lamma/features/friends/application/user_search_controller.dart';
import 'package:lamma/features/friends/domain/friends_models.dart';
import 'package:lamma/features/friends/presentation/friends_widgets.dart';

/// The three tabs of the Friends screen; the route's `?tab=` picks one.
enum FriendsTab {
  friends,
  requests,
  search;

  static FriendsTab parse(String? value) =>
      values.firstWhere((tab) => tab.name == value, orElse: () => friends);
}

/// Friends, pending requests and username search (prototype `m-friends`, LAM-52). Everything
/// shown comes from [friendsControllerProvider], which the socket keeps live.
class FriendsScreen extends ConsumerStatefulWidget {
  const FriendsScreen({this.tab = FriendsTab.friends, super.key});

  final FriendsTab tab;

  @override
  ConsumerState<FriendsScreen> createState() => _FriendsScreenState();
}

class _FriendsScreenState extends ConsumerState<FriendsScreen> with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(
    length: FriendsTab.values.length,
    vsync: this,
    initialIndex: widget.tab.index,
  );

  @override
  void didUpdateWidget(FriendsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.tab != oldWidget.tab) _tabs.animateTo(widget.tab.index);
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final incoming = ref.watch(incomingRequestCountProvider);
    return Scaffold(
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(24, 20, 24, 0),
              child: Semantics(
                header: true,
                child: Text(
                  l10n.screenFriends,
                  style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700),
                ),
              ),
            ),
            Container(
              margin: const EdgeInsetsDirectional.fromSTEB(24, 14, 24, 0),
              height: 48,
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: const Color(0xFFEAE4D6),
                borderRadius: BorderRadius.circular(12),
              ),
              child: TabBar(
                controller: _tabs,
                dividerHeight: 0,
                indicatorSize: TabBarIndicatorSize.tab,
                indicator: BoxDecoration(
                  color: LammaColors.surface,
                  borderRadius: BorderRadius.circular(9),
                  boxShadow: const [
                    BoxShadow(color: Color(0x14000000), blurRadius: 2, offset: Offset(0, 1)),
                  ],
                ),
                labelColor: LammaColors.felt,
                unselectedLabelColor: const Color(0xFF3F4743),
                tabs: [
                  Tab(key: const Key('tab-friends'), text: l10n.friendsTabFriends),
                  Tab(
                    key: const Key('tab-requests'),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Flexible(child: Text(l10n.friendsTabRequests)),
                        if (incoming > 0) ...[
                          const SizedBox(width: 6),
                          CountBadge(count: incoming),
                        ],
                      ],
                    ),
                  ),
                  Tab(key: const Key('tab-search'), text: l10n.friendsTabSearch),
                ],
              ),
            ),
            Expanded(
              child: TabBarView(
                controller: _tabs,
                children: [
                  _FriendsTabView(onFind: () => _tabs.animateTo(FriendsTab.search.index)),
                  const _RequestsTabView(),
                  const _SearchTabView(),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Shows [builder] once the lists load, a spinner before, and the failure with a retry button.
class _Loaded extends ConsumerWidget {
  const _Loaded({required this.builder});

  final Widget Function(FriendsData data) builder;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final friends = ref.watch(friendsControllerProvider);
    final controller = ref.read(friendsControllerProvider.notifier);
    return friends.when(
      skipLoadingOnReload: true,
      data: (data) => RefreshIndicator(onRefresh: controller.reload, child: builder(data)),
      loading: () => const Center(child: CircularProgressIndicator()),
      error:
          (error, _) => Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(friendsFailureText(context.l10n, error), textAlign: TextAlign.center),
                  const SizedBox(height: 12),
                  OutlinedButton(
                    key: const Key('friends-retry'),
                    onPressed: () => unawaited(controller.reload()),
                    child: Text(context.l10n.actionRetry),
                  ),
                ],
              ),
            ),
          ),
    );
  }
}

const _listPadding = EdgeInsetsDirectional.fromSTEB(24, 16, 24, 24);

class _Message extends StatelessWidget {
  const _Message(this.text, {this.action});

  final String text;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: _listPadding,
      children: [
        Text(text, style: const TextStyle(fontSize: 15, color: LammaColors.muted)),
        if (action != null) ...[const SizedBox(height: 16), action!],
      ],
    );
  }
}

class _FriendsTabView extends ConsumerWidget {
  const _FriendsTabView({required this.onFind});

  final VoidCallback onFind;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    return _Loaded(
      builder: (data) {
        if (data.friends.isEmpty) {
          return _Message(
            l10n.friendsEmpty,
            action: FilledButton(
              key: const Key('find-friends'),
              onPressed: onFind,
              child: Text(l10n.friendsFindAction),
            ),
          );
        }
        return ListView(
          padding: _listPadding,
          children: [
            RowsCard(
              children: [
                for (final friend in data.friends)
                  PlayerRow(
                    key: ValueKey('friend-${friend.user.id}'),
                    user: friend.user,
                    subtitle: presenceText(l10n, friend.presence),
                    dotColor: PresenceColors.of(friend.presence),
                    trailing: [_FriendMenu(friend: friend)],
                  ),
              ],
            ),
          ],
        );
      },
    );
  }
}

class _FriendMenu extends ConsumerWidget {
  const _FriendMenu({required this.friend});

  final Friend friend;

  Future<void> _confirmRemove(BuildContext context, WidgetRef ref) async {
    final l10n = context.l10n;
    final name = friend.user.displayName;
    final confirmed = await showDialog<bool>(
      context: context,
      builder:
          (context) => AlertDialog(
            title: Text(l10n.friendsRemoveTitle(name)),
            content: Text(l10n.friendsRemoveBody),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(false),
                child: Text(l10n.actionCancel),
              ),
              TextButton(
                key: const Key('confirm-remove'),
                style: TextButton.styleFrom(foregroundColor: LammaColors.redSuit),
                onPressed: () => Navigator.of(context).pop(true),
                child: Text(l10n.friendsRemoveConfirm),
              ),
            ],
          ),
    );
    if (confirmed != true || !context.mounted) return;
    try {
      await ref.read(friendsControllerProvider.notifier).removeFriend(friend.user.id);
    } on Exception catch (error) {
      if (context.mounted) showSnack(context, friendsFailureText(l10n, error));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    return PopupMenuButton<void>(
      key: ValueKey('friend-menu-${friend.user.id}'),
      tooltip: l10n.friendsMoreFor(friend.user.displayName),
      icon: const Icon(Icons.more_vert, color: LammaColors.muted),
      itemBuilder:
          (context) => [
            PopupMenuItem<void>(
              key: const Key('remove-friend'),
              onTap: () => unawaited(_confirmRemove(context, ref)),
              child: Text(l10n.friendsRemove),
            ),
          ],
    );
  }
}

class _RequestsTabView extends ConsumerWidget {
  const _RequestsTabView();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final controller = ref.read(friendsControllerProvider.notifier);
    return _Loaded(
      builder: (data) {
        if (data.incoming.isEmpty && data.outgoing.isEmpty) return _Message(l10n.requestsEmpty);
        return ListView(
          padding: _listPadding,
          children: [
            if (data.incoming.isNotEmpty) ...[
              _SectionHeading(l10n.requestsIncoming),
              RowsCard(
                children: [
                  for (final request in data.incoming)
                    PlayerRow(
                      key: ValueKey('incoming-${request.id}'),
                      user: request.user,
                      trailing: [
                        ActionButton<void>(
                          key: ValueKey('decline-${request.id}'),
                          label: l10n.requestDecline(request.user.displayName),
                          style: ActionButtonStyle.iconOnly,
                          action: () => controller.decline(request.id),
                        ),
                        ActionButton<void>(
                          key: ValueKey('accept-${request.id}'),
                          label: l10n.requestAccept,
                          action: () => controller.accept(request.id),
                          onDone:
                              (context, _) => showSnack(
                                context,
                                l10n.friendsNowFriends(request.user.displayName),
                              ),
                        ),
                      ],
                    ),
                ],
              ),
            ],
            if (data.outgoing.isNotEmpty) ...[
              _SectionHeading(l10n.requestsOutgoing),
              RowsCard(
                children: [
                  for (final request in data.outgoing)
                    PlayerRow(
                      key: ValueKey('outgoing-${request.id}'),
                      user: request.user,
                      trailing: [
                        ActionButton<void>(
                          key: ValueKey('cancel-${request.id}'),
                          label: l10n.requestCancel,
                          style: ActionButtonStyle.text,
                          action: () => controller.cancel(request.id),
                        ),
                      ],
                    ),
                ],
              ),
            ],
          ],
        );
      },
    );
  }
}

class _SectionHeading extends StatelessWidget {
  const _SectionHeading(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsetsDirectional.only(top: 6, bottom: 8),
      child: Semantics(
        header: true,
        child: Text(text, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
      ),
    );
  }
}

class _SearchTabView extends ConsumerStatefulWidget {
  const _SearchTabView();

  @override
  ConsumerState<_SearchTabView> createState() => _SearchTabViewState();
}

class _SearchTabViewState extends ConsumerState<_SearchTabView> {
  final _field = TextEditingController();

  @override
  void dispose() {
    _field.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final search = ref.watch(userSearchControllerProvider);
    final data = ref.watch(friendsControllerProvider).valueOrNull;
    return ListView(
      padding: _listPadding,
      children: [
        TextField(
          key: const Key('friend-search-field'),
          controller: _field,
          autocorrect: false,
          enableSuggestions: false,
          textInputAction: TextInputAction.search,
          // Usernames are Latin, so the text runs left to right even in Arabic.
          textDirection: TextDirection.ltr,
          onChanged: ref.read(userSearchControllerProvider.notifier).setQuery,
          decoration: InputDecoration(
            labelText: l10n.searchLabel,
            prefixIcon: const Icon(Icons.search, color: LammaColors.muted),
          ),
        ),
        const SizedBox(height: 14),
        ..._body(l10n, search, data),
      ],
    );
  }

  List<Widget> _body(AppLocalizations l10n, UserSearchState search, FriendsData? data) {
    const muted = TextStyle(fontSize: 13, color: LammaColors.muted);
    switch (search.phase) {
      case UserSearchPhase.idle:
        return [Text(l10n.searchHint, style: muted)];
      case UserSearchPhase.invalid:
        return [Text(l10n.searchInvalid, style: muted)];
      case UserSearchPhase.searching:
        return [const Center(child: CircularProgressIndicator())];
      case UserSearchPhase.failed:
        return [
          Text(friendsFailureText(l10n, search.failure), style: muted),
          const SizedBox(height: 8),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: OutlinedButton(
              key: const Key('search-retry'),
              onPressed: () => unawaited(ref.read(userSearchControllerProvider.notifier).retry()),
              child: Text(l10n.actionRetry),
            ),
          ),
        ];
      case UserSearchPhase.done:
        return [
          Text(l10n.searchResults(search.results.length), style: muted),
          if (search.results.isNotEmpty) ...[
            const SizedBox(height: 8),
            RowsCard(
              children: [
                for (final result in search.results)
                  PlayerRow(
                    key: ValueKey('result-${result.user.id}'),
                    user: result.user,
                    trailing: [_relationAction(l10n, result, data)],
                  ),
              ],
            ),
          ],
        ];
    }
  }

  Widget _relationAction(AppLocalizations l10n, UserSearchResult result, FriendsData? data) {
    final user = result.user;
    final controller = ref.read(friendsControllerProvider.notifier);
    // The live lists win over the relation the search saw, which may be seconds old.
    final relation = data?.relationTo(user.id) ?? result.relation;
    switch (relation) {
      case UserRelation.friend:
        return StatusPill(label: l10n.relationFriends, filled: true);
      case UserRelation.requestSent:
        return StatusPill(label: l10n.relationRequested);
      case UserRelation.requestReceived:
        final request = data?.incoming.where((r) => r.user.id == user.id).firstOrNull;
        return ActionButton<void>(
          key: ValueKey('search-accept-${user.id}'),
          label: l10n.requestAccept,
          action: request == null ? null : () => controller.accept(request.id),
          onDone: (context, _) => showSnack(context, l10n.friendsNowFriends(user.displayName)),
        );
      case UserRelation.none:
        return ActionButton<SendFriendRequestResult>(
          key: ValueKey('add-${user.id}'),
          label: l10n.relationAdd,
          icon: Icons.add,
          action: () => controller.sendRequest(user.id),
          onDone:
              (context, result) => showSnack(
                context,
                result is FriendRequestAccepted
                    ? l10n.friendsNowFriends(user.displayName)
                    : l10n.friendsRequestSent(user.displayName),
              ),
        );
    }
  }
}

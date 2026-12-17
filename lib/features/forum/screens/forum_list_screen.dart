import 'dart:developer' as developer;
import 'package:material_ui/material_ui.dart';
import '../../../design/widgets/composite/design_refresh_indicator.dart';
import '../../../design/widgets/primitives/design_spinner.dart';
import 'package:go_router/go_router.dart';
import '../../../core/di/app_scope.dart';
import '../../../design/theme/design_theme.dart';
import '../../../design/widgets/composite/design_tab_bar.dart';
import '../../../design/widgets/foundation/design_surface.dart';
import '../../../design/widgets/foundation/design_text.dart';
import '../../../design/widgets/primitives/design_button.dart';
import '../models/forum_models.dart';
import '../widgets/forum_card.dart';

/// Foren, in denen der eingeloggte Nutzer Mitglied ist („Meine Foren").
List<Forum> joinedForums(Iterable<Forum> forums) =>
    forums.where((forum) => forum.isMember).toList(growable: false);

class ForumListScreen extends StatefulWidget {
  const ForumListScreen({super.key});

  @override
  State<ForumListScreen> createState() => _ForumListScreenState();
}

class _ForumListScreenState extends State<ForumListScreen> {
  List<Forum> _allForums = [];
  bool _loading = true;
  String? _error;
  int _tabIndex = 0;

  final _pageController = PageController();

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_allForums.isEmpty && _loading) {
      _load();
      _refreshUnread();
    }
  }

  Future<void> _refreshUnread() async {
    try {
      final scope = AppScope.of(context);
      final token = await scope.auth.getAccessToken();
      await scope.notification.refreshUnread(token: token);
    } catch (e) {
      developer.log('refreshUnread failed', error: e);
    }
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final forumService = AppScope.of(context).forum;
      final response = await forumService.list(limit: 20);
      if (!mounted) return;
      setState(() {
        _allForums = response.data;
        _loading = false;
      });
    } catch (e, st) {
      developer.log('Failed to load forums', error: e, stackTrace: st);
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Foren konnten nicht geladen werden.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final myForums = joinedForums(_allForums);

    return DesignSurface(
      child: Column(
        children: [
          DesignTabBar(
            index: _tabIndex,
            onChanged: (index) {
              setState(() => _tabIndex = index);
              _pageController.animateToPage(
                index,
                duration: const Duration(milliseconds: 250),
                curve: Curves.easeOut,
              );
            },
            items: const <DesignTabBarItem>[
              DesignTabBarItem(
                icon: Icons.groups_rounded,
                label: 'Meine Foren',
              ),
              DesignTabBarItem(icon: Icons.public_rounded, label: 'Alle Foren'),
            ],
          ),
          Expanded(child: _buildBody(context, myForums, tokens)),
        ],
      ),
    );
  }

  Widget _buildBody(
    BuildContext context,
    List<Forum> myForums,
    DesignTokens tokens,
  ) {
    if (_loading && _allForums.isEmpty) {
      return Center(child: DesignSpinner(color: tokens.primary));
    }
    if (_error != null && _allForums.isEmpty) {
      return DesignRefreshIndicator(
        onRefresh: _load,
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          child: Padding(
            padding: EdgeInsets.symmetric(vertical: tokens.spaceXxl),
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.error_outline, size: 48, color: tokens.danger),
                  SizedBox(height: tokens.spaceSm),
                  DesignText(
                    _error!,
                    style: DesignTextStyle.body,
                    color: tokens.textHigh,
                  ),
                  SizedBox(height: tokens.spaceLg),
                  DesignButton(
                    variant: DesignButtonVariant.filled,
                    label: 'Erneut versuchen',
                    onPressed: _load,
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return PageView(
      controller: _pageController,
      onPageChanged: (index) => setState(() => _tabIndex = index),
      children: [
        _ForumList(
          forums: myForums,
          emptyText: 'Du bist noch keinem Forum beigetreten.',
          onForumTap: (forum) => context.go('/forum/${forum.id}'),
          onRefresh: _load,
        ),
        _ForumList(
          forums: _allForums,
          emptyText: 'Keine Foren vorhanden.',
          onForumTap: (forum) => context.go('/forum/${forum.id}'),
          onRefresh: _load,
        ),
      ],
    );
  }
}

class _ForumList extends StatelessWidget {
  final List<Forum> forums;
  final String emptyText;
  final ValueChanged<Forum> onForumTap;
  final Future<void> Function() onRefresh;

  const _ForumList({
    required this.forums,
    required this.emptyText,
    required this.onForumTap,
    required this.onRefresh,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    return ListenableBuilder(
      listenable: AppScope.of(context).notification,
      builder: (context, _) {
        final unreadForumIds = AppScope.of(context).notification.unreadForumIds;
        return DesignRefreshIndicator(
          onRefresh: onRefresh,
          child: forums.isEmpty
              ? SingleChildScrollView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  child: Padding(
                    padding: EdgeInsets.symmetric(vertical: tokens.spaceXxl),
                    child: Center(
                      child: DesignText(
                        emptyText,
                        style: DesignTextStyle.body,
                        color: tokens.textLow,
                      ),
                    ),
                  ),
                )
              : ListView.builder(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: EdgeInsets.symmetric(vertical: tokens.spaceSm),
                  itemCount: forums.length,
                  itemBuilder: (context, index) {
                    final forum = forums[index];
                    return Padding(
                      padding: EdgeInsets.symmetric(
                        horizontal: tokens.spaceLg,
                        vertical: tokens.spaceXs,
                      ),
                      child: ForumCard(
                        key: ValueKey(forum.id),
                        forum: forum,
                        hasUnread: unreadForumIds.contains(forum.id),
                        onTap: () => onForumTap(forum),
                      ),
                    );
                  },
                ),
        );
      },
    );
  }
}

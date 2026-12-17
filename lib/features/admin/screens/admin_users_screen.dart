import 'dart:async';
import '../../../design/widgets/composite/design_refresh_indicator.dart';
import '../../../design/widgets/primitives/design_spinner.dart';

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/di/app_scope.dart';
import '../../../core/utils/date_utils.dart' as app_date;
import '../../../design/theme/design_theme.dart';
import '../../../design/widgets/foundation/design_text.dart';
import '../../../design/widgets/primitives/design_avatar.dart';
import '../../../design/widgets/primitives/design_button.dart';
import '../../../design/widgets/primitives/design_card.dart';
import '../../../design/widgets/primitives/design_text_field.dart';
import '../../moderation/models/moderation_models.dart' show PaginationMeta;
import '../admin_helpers.dart';
import '../models/admin_models.dart';
import '../widgets/admin_widgets.dart';

/// Nur lesende Admin-Nutzerliste mit Suche, Admin-Filter und Pagination.
class AdminUsersScreen extends StatefulWidget {
  const AdminUsersScreen({super.key});

  @override
  State<AdminUsersScreen> createState() => _AdminUsersScreenState();
}

class _AdminUsersScreenState extends State<AdminUsersScreen> {
  static const _pageSize = 20;
  static const _wideBreakpoint = 900.0;

  final _scrollController = ScrollController();
  final _searchController = TextEditingController();
  final List<AdminUser> _items = [];

  PaginationMeta? _meta;
  bool _loading = true;
  bool _loadingMore = false;
  String? _error;
  String _filter = '';
  Timer? _debounce;
  bool _hasLoaded = false;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_hasLoaded) {
      _hasLoaded = true;
      unawaited(_load());
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _scrollController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  bool? get _isAdminFilter => switch (_filter) {
    'admins' => true,
    'users' => false,
    _ => null,
  };

  void _onScroll() {
    if (!_scrollController.hasClients) return;
    final position = _scrollController.position;
    if (position.pixels >= position.maxScrollExtent - 200) {
      unawaited(_loadMore());
    }
  }

  void _onQueryChanged(String _) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), () {
      if (!mounted) return;
      unawaited(_load());
    });
  }

  void _selectFilter(String value) {
    if (value == _filter) return;
    setState(() {
      _filter = value;
      _items.clear();
      _meta = null;
      _error = null;
    });
    unawaited(_load());
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final response = await AppScope.of(context).admin.users(
        query: _searchController.text,
        isAdmin: _isAdminFilter,
        page: 1,
        limit: _pageSize,
      );
      if (!mounted) return;
      setState(() {
        _items
          ..clear()
          ..addAll(response.data);
        _meta = response.meta;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = adminErrorMessage(error);
      });
    }
  }

  Future<void> _loadMore() async {
    final meta = _meta;
    if (_loading || _loadingMore || meta == null || !meta.hasMore) return;
    setState(() => _loadingMore = true);
    try {
      final response = await AppScope.of(context).admin.users(
        query: _searchController.text,
        isAdmin: _isAdminFilter,
        page: meta.page + 1,
        limit: _pageSize,
      );
      if (!mounted) return;
      setState(() {
        _items.addAll(response.data);
        _meta = response.meta;
        _loadingMore = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loadingMore = false);
    }
  }

  Future<void> _open(AdminUser user) async {
    await context.push('/admin/nutzer/${user.id}');
  }

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final isWide = MediaQuery.sizeOf(context).width >= _wideBreakpoint;
    return AdminScaffold(
      title: 'Nutzer',
      fallbackRoute: '/admin',
      child: Column(
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(
              tokens.spaceLg,
              0,
              tokens.spaceLg,
              tokens.spaceSm,
            ),
            child: DesignTextField(
              hint: 'Name oder E-Mail suchen',
              controller: _searchController,
              prefixIcon: Icons.search_rounded,
              onChanged: _onQueryChanged,
            ),
          ),
          AdminFilterChips(
            options: const [
              AdminFilterOption(value: '', label: 'Alle', count: -1),
              AdminFilterOption(value: 'admins', label: 'Admins', count: -1),
              AdminFilterOption(value: 'users', label: 'Nutzer', count: -1),
            ],
            selected: _filter,
            onChanged: _selectFilter,
            showCount: false,
          ),
          Expanded(child: _buildBody(tokens, isWide)),
        ],
      ),
    );
  }

  Widget _buildBody(DesignTokens tokens, bool isWide) {
    if (_loading && _items.isEmpty) {
      return const Center(child: DesignSpinner());
    }
    if (_error != null && _items.isEmpty) {
      return Center(
        child: Padding(
          padding: EdgeInsets.all(tokens.spaceLg),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.error_outline_rounded, color: tokens.danger),
              SizedBox(height: tokens.spaceSm),
              DesignText(
                _error!,
                style: DesignTextStyle.body,
                color: tokens.textHigh,
                textAlign: TextAlign.center,
                linkify: false,
              ),
              SizedBox(height: tokens.spaceMd),
              DesignButton(label: 'Erneut versuchen', onPressed: _load),
            ],
          ),
        ),
      );
    }
    if (_items.isEmpty) {
      return DesignRefreshIndicator(
        onRefresh: _load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            SizedBox(height: tokens.spaceXl),
            Center(
              child: DesignText(
                'Keine Nutzer gefunden.',
                style: DesignTextStyle.body,
                color: tokens.textLow,
              ),
            ),
          ],
        ),
      );
    }
    return DesignRefreshIndicator(
      onRefresh: _load,
      child: isWide ? _buildTable(tokens) : _buildCards(tokens),
    );
  }

  Widget _buildTable(DesignTokens tokens) {
    return ListView(
      controller: _scrollController,
      physics: const AlwaysScrollableScrollPhysics(),
      padding: EdgeInsets.only(bottom: tokens.spaceXl),
      children: [
        AdminTable(
          columns: const [
            AdminTableColumn('Nutzer', flex: 5),
            AdminTableColumn('Rolle', flex: 2),
            AdminTableColumn('Registriert', flex: 2),
            AdminTableColumn('Zuletzt aktiv', flex: 2),
          ],
          rows: [
            for (final user in _items)
              [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    DesignText(
                      user.displayName,
                      style: DesignTextStyle.body,
                      color: tokens.textHigh,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      linkify: false,
                    ),
                    SizedBox(height: tokens.spaceXs),
                    DesignText(
                      user.email,
                      style: DesignTextStyle.label,
                      color: tokens.textLow,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      linkify: false,
                    ),
                  ],
                ),
                AdminStatusBadge(
                  label: user.isAdmin ? 'Admin' : 'Nutzer',
                  color: user.isAdmin ? tokens.primary : tokens.textLow,
                ),
                DesignText(
                  _formatDate(user.createdAt),
                  style: DesignTextStyle.label,
                  color: tokens.textLow,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  linkify: false,
                ),
                DesignText(
                  _formatLastActive(user.lastActiveAt),
                  style: DesignTextStyle.label,
                  color: tokens.textLow,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  linkify: false,
                ),
              ],
          ],
          onRowTap: (index) => _open(_items[index]),
        ),
        _footer(tokens),
      ],
    );
  }

  Widget _buildCards(DesignTokens tokens) {
    return ListView.builder(
      controller: _scrollController,
      physics: const AlwaysScrollableScrollPhysics(),
      padding: EdgeInsets.fromLTRB(
        tokens.spaceLg,
        0,
        tokens.spaceLg,
        tokens.spaceXl,
      ),
      itemCount: _items.length + (_loadingMore ? 1 : 0),
      itemBuilder: (context, index) {
        if (index >= _items.length) {
          return const Padding(
            padding: EdgeInsets.all(16),
            child: Center(child: DesignSpinner()),
          );
        }
        final user = _items[index];
        return _UserCard(user: user, onTap: () => _open(user));
      },
    );
  }

  Widget _footer(DesignTokens tokens) {
    final meta = _meta;
    return Padding(
      padding: EdgeInsets.symmetric(
        horizontal: tokens.spaceLg,
        vertical: tokens.spaceMd,
      ),
      child: Column(
        children: [
          if (_loadingMore)
            const Padding(
              padding: EdgeInsets.all(16),
              child: DesignSpinner(),
            )
          else if (meta != null)
            DesignText(
              '${meta.total} Nutzer',
              style: DesignTextStyle.label,
              color: tokens.textLow,
            ),
        ],
      ),
    );
  }

  static String _formatDate(DateTime? value) {
    if (value == null) return '–';
    return app_date.formatDateTime(value);
  }

  static String _formatLastActive(DateTime? value) {
    if (value == null) return 'Nie';
    return app_date.formatDateTime(value);
  }
}

class _UserCard extends StatelessWidget {
  const _UserCard({required this.user, required this.onTap});

  final AdminUser user;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    return DesignCard(
      margin: EdgeInsets.only(bottom: tokens.spaceMd),
      padding: EdgeInsets.all(tokens.spaceLg),
      onTap: onTap,
      child: Row(
        children: [
          DesignAvatar(imageUrl: user.image, name: user.displayName, size: 44),
          SizedBox(width: tokens.spaceMd),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: DesignText(
                        user.displayName,
                        style: DesignTextStyle.subtitle,
                        color: tokens.textHigh,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        linkify: false,
                      ),
                    ),
                    if (user.isAdmin) ...[
                      SizedBox(width: tokens.spaceSm),
                      AdminStatusBadge(label: 'Admin', color: tokens.primary),
                    ],
                  ],
                ),
                SizedBox(height: tokens.spaceXs),
                DesignText(
                  user.email,
                  style: DesignTextStyle.label,
                  color: tokens.textLow,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  linkify: false,
                ),
                SizedBox(height: tokens.spaceSm),
                DesignText(
                  'Zuletzt aktiv: '
                  '${_AdminUsersScreenState._formatLastActive(user.lastActiveAt)}',
                  style: DesignTextStyle.label,
                  color: tokens.textLow,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  linkify: false,
                ),
              ],
            ),
          ),
          Icon(Icons.chevron_right_rounded, size: 20, color: tokens.textLow),
        ],
      ),
    );
  }
}

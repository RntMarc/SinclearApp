import 'dart:async';
import '../../../design/widgets/composite/design_refresh_indicator.dart';
import '../../../design/widgets/primitives/design_spinner.dart';

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/di/app_scope.dart';
import '../../../core/utils/date_utils.dart' as app_date;
import '../../../design/theme/design_theme.dart';
import '../../../design/widgets/foundation/design_text.dart';
import '../../../design/widgets/primitives/design_button.dart';
import '../../../design/widgets/primitives/design_card.dart';
import '../../moderation/models/moderation_models.dart';
import '../admin_helpers.dart';
import '../widgets/admin_widgets.dart';

/// Moderations-Liste mit Server-Pagination und Statusfiltern.
class AdminModerationScreen extends StatefulWidget {
  const AdminModerationScreen({super.key});

  @override
  State<AdminModerationScreen> createState() => _AdminModerationScreenState();
}

class _AdminModerationScreenState extends State<AdminModerationScreen> {
  static const _pageSize = 20;
  static const _wideBreakpoint = 900.0;

  final _scrollController = ScrollController();
  final List<ModerationRequest> _items = [];

  PaginationMeta? _meta;
  Map<String, int> _counts = const {};
  bool _loading = true;
  bool _loadingMore = false;
  String? _error;
  String _status = ModerationRequestStatus.unread.apiValue;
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
    _scrollController.dispose();
    super.dispose();
  }

  String? get _statusFilter => _status.isEmpty ? null : _status;

  void _onScroll() {
    if (!_scrollController.hasClients) return;
    final position = _scrollController.position;
    if (position.pixels >= position.maxScrollExtent - 200) {
      unawaited(_loadMore());
    }
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final response = await AppScope.of(context).admin.moderationRequests(
        status: _statusFilter,
        page: 1,
        limit: _pageSize,
      );
      if (!mounted) return;
      setState(() {
        _items
          ..clear()
          ..addAll(response.data);
        _meta = response.meta;
        _counts = response.counts;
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
      final response = await AppScope.of(context).admin.moderationRequests(
        status: _statusFilter,
        page: meta.page + 1,
        limit: _pageSize,
      );
      if (!mounted) return;
      setState(() {
        _items.addAll(response.data);
        _meta = response.meta;
        _counts = response.counts;
        _loadingMore = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loadingMore = false);
    }
  }

  void _selectStatus(String value) {
    if (value == _status) return;
    setState(() {
      _status = value;
      _items.clear();
      _meta = null;
      _counts = const {};
      _error = null;
    });
    unawaited(_load());
  }

  Future<void> _open(ModerationRequest request) async {
    await context.push('/admin/meldungen/${request.id}');
    if (!mounted) return;
    await _load();
  }

  List<AdminFilterOption> get _filterOptions {
    final allCount = _counts.values.fold<int>(0, (sum, value) => sum + value);
    return [
      for (final status in ModerationRequestStatus.values)
        AdminFilterOption(
          value: status.apiValue,
          label: status.label,
          count: _counts[status.apiValue] ?? 0,
        ),
      AdminFilterOption(value: '', label: 'Alle', count: allCount),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final isWide = MediaQuery.sizeOf(context).width >= _wideBreakpoint;
    return AdminScaffold(
      title: 'Moderation',
      fallbackRoute: '/admin',
      child: Column(
        children: [
          const AdminNavBar(section: AdminSection.moderation),
          AdminFilterChips(
            options: _filterOptions,
            selected: _status,
            onChanged: _selectStatus,
          ),
          Expanded(child: _buildBody(isWide)),
        ],
      ),
    );
  }

  Widget _buildBody(bool isWide) {
    final tokens = DesignTheme.of(context);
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
                'Keine Anfragen in diesem Status.',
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
            AdminTableColumn('Anfrage', flex: 4),
            AdminTableColumn('Objekt', flex: 3),
            AdminTableColumn('Status', flex: 2),
            AdminTableColumn('Datum', flex: 2),
          ],
          rows: [
            for (final request in _items)
              [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    DesignText(
                      '${request.requestType.label} · '
                      '${request.userDisplayName ?? 'Unbekannt'}',
                      style: DesignTextStyle.body,
                      color: tokens.textHigh,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      linkify: false,
                    ),
                    SizedBox(height: tokens.spaceXs),
                    DesignText(
                      request.message,
                      style: DesignTextStyle.label,
                      color: tokens.textLow,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
                DesignText(
                  request.objectType.label,
                  style: DesignTextStyle.body,
                  color: tokens.textHigh,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  linkify: false,
                ),
                Align(
                  alignment: Alignment.centerLeft,
                  child: AdminStatusBadge(
                    label: request.status.label,
                    color: adminModerationStatusColor(tokens, request.status),
                  ),
                ),
                DesignText(
                  app_date.formatDateTime(
                    app_date.parseApiDate(request.createdAt),
                  ),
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
        if (_loadingMore)
          const Padding(
            padding: EdgeInsets.all(16),
            child: Center(child: DesignSpinner()),
          ),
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
        final request = _items[index];
        return _RequestCard(
          request: request,
          statusColor: adminModerationStatusColor(tokens, request.status),
          onTap: () => _open(request),
        );
      },
    );
  }
}

class _RequestCard extends StatelessWidget {
  const _RequestCard({
    required this.request,
    required this.statusColor,
    required this.onTap,
  });

  final ModerationRequest request;
  final Color statusColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    return DesignCard(
      margin: EdgeInsets.only(bottom: tokens.spaceMd),
      padding: EdgeInsets.all(tokens.spaceLg),
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(request.requestType.icon, size: 20, color: tokens.primary),
              SizedBox(width: tokens.spaceSm),
              Expanded(
                child: DesignText(
                  '${request.requestType.label} · '
                  '${request.objectType.label}',
                  style: DesignTextStyle.label,
                  color: tokens.textHigh,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  linkify: false,
                ),
              ),
              SizedBox(width: tokens.spaceSm),
              AdminStatusBadge(label: request.status.label, color: statusColor),
            ],
          ),
          SizedBox(height: tokens.spaceXs),
          DesignText(
            '${request.userDisplayName ?? 'Unbekannt'} · '
            '${app_date.formatDateTime(app_date.parseApiDate(request.createdAt))}',
            style: DesignTextStyle.label,
            color: tokens.textLow,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            linkify: false,
          ),
          SizedBox(height: tokens.spaceSm),
          DesignText(
            request.message,
            style: DesignTextStyle.body,
            color: tokens.textHigh,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }
}

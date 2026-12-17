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
import '../../explore/models/explore_models.dart' show ExploreSubmission;
import '../../moderation/models/moderation_models.dart' show PaginationMeta;
import '../admin_helpers.dart';
import '../widgets/admin_widgets.dart';

/// Einreichungs-Liste mit Server-Pagination und Statusfiltern.
class AdminSubmissionsScreen extends StatefulWidget {
  const AdminSubmissionsScreen({super.key});

  @override
  State<AdminSubmissionsScreen> createState() => _AdminSubmissionsScreenState();
}

class _AdminSubmissionsScreenState extends State<AdminSubmissionsScreen> {
  static const _pageSize = 20;
  static const _wideBreakpoint = 900.0;
  static const _statuses = ['pending', 'approved', 'rejected', 'transferred'];

  final _scrollController = ScrollController();
  final List<ExploreSubmission> _items = [];

  PaginationMeta? _meta;
  Map<String, int> _counts = const {};
  bool _loading = true;
  bool _loadingMore = false;
  String? _error;
  String _status = 'pending';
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
      final response = await AppScope.of(
        context,
      ).admin.submissions(status: _statusFilter, page: 1, limit: _pageSize);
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
      final response = await AppScope.of(context).admin.submissions(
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

  Future<void> _open(ExploreSubmission submission) async {
    await context.push('/admin/einreichungen/${submission.id}');
    if (!mounted) return;
    await _load();
  }

  List<AdminFilterOption> get _filterOptions {
    final allCount = _counts.values.fold<int>(0, (sum, value) => sum + value);
    return [
      for (final status in _statuses)
        AdminFilterOption(
          value: status,
          label: adminSubmissionStatusLabel(status),
          count: _counts[status] ?? 0,
        ),
      AdminFilterOption(value: '', label: 'Alle', count: allCount),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final isWide = MediaQuery.sizeOf(context).width >= _wideBreakpoint;
    return AdminScaffold(
      title: 'Einreichungen',
      fallbackRoute: '/admin',
      child: Column(
        children: [
          const AdminNavBar(section: AdminSection.submissions),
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
                'Keine Einreichungen in diesem Status.',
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
            AdminTableColumn('Ort', flex: 4),
            AdminTableColumn('Status', flex: 2),
            AdminTableColumn('Bewertung', flex: 1),
            AdminTableColumn('Datum', flex: 2),
          ],
          rows: [
            for (final submission in _items)
              [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    DesignText(
                      submission.name,
                      style: DesignTextStyle.body,
                      color: tokens.textHigh,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      linkify: false,
                    ),
                    SizedBox(height: tokens.spaceXs),
                    DesignText(
                      submission.address ?? 'Keine Adresse',
                      style: DesignTextStyle.label,
                      color: tokens.textLow,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      linkify: false,
                    ),
                  ],
                ),
                Align(
                  alignment: Alignment.centerLeft,
                  child: AdminStatusBadge(
                    label: adminSubmissionStatusLabel(submission.status),
                    color: adminSubmissionStatusColor(
                      tokens,
                      submission.status,
                    ),
                  ),
                ),
                DesignText(
                  submission.rating != null ? '${submission.rating}/5' : '–',
                  style: DesignTextStyle.label,
                  color: tokens.textLow,
                  linkify: false,
                ),
                DesignText(
                  app_date.formatDateTime(
                    app_date.parseApiDate(submission.createdAt),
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
        final submission = _items[index];
        return _SubmissionCard(
          submission: submission,
          onTap: () => _open(submission),
        );
      },
    );
  }
}

class _SubmissionCard extends StatelessWidget {
  const _SubmissionCard({required this.submission, required this.onTap});

  final ExploreSubmission submission;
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
              if ((submission.photo ?? '').isNotEmpty) ...[
                Icon(
                  Icons.photo_camera_rounded,
                  size: 18,
                  color: tokens.primary,
                ),
                SizedBox(width: tokens.spaceXs),
              ],
              Expanded(
                child: DesignText(
                  submission.name,
                  style: DesignTextStyle.subtitle,
                  color: tokens.textHigh,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  linkify: false,
                ),
              ),
              SizedBox(width: tokens.spaceSm),
              AdminStatusBadge(
                label: adminSubmissionStatusLabel(submission.status),
                color: adminSubmissionStatusColor(tokens, submission.status),
              ),
            ],
          ),
          SizedBox(height: tokens.spaceXs),
          DesignText(
            submission.address ?? 'Keine Adresse',
            style: DesignTextStyle.label,
            color: tokens.textLow,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            linkify: false,
          ),
          SizedBox(height: tokens.spaceSm),
          Row(
            children: [
              Icon(Icons.star_rounded, size: 16, color: tokens.warning),
              SizedBox(width: tokens.spaceXs),
              DesignText(
                submission.rating != null ? '${submission.rating}/5' : '–',
                style: DesignTextStyle.label,
                color: tokens.textLow,
                linkify: false,
              ),
              const Spacer(),
              DesignText(
                app_date.formatDateTime(
                  app_date.parseApiDate(submission.createdAt),
                ),
                style: DesignTextStyle.label,
                color: tokens.textLow,
                linkify: false,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

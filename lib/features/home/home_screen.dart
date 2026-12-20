import 'dart:async';
import '../../design/widgets/composite/design_refresh_indicator.dart';

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/di/app_scope.dart';
import '../../design/theme/design_theme.dart';
import '../../design/widgets/primitives/design_divider.dart';
import '../../design/widgets/composite/design_bottom_sheet.dart';
import '../../design/widgets/composite/design_tab_bar.dart';
import '../../design/widgets/foundation/design_surface.dart';
import '../../design/widgets/foundation/design_text.dart';
import '../../design/widgets/primitives/design_fab.dart';
import '../../design/widgets/primitives/press_scale.dart';
import '../announcements/models/announcement.dart';
import '../chat/widgets/chat_tab.dart';
import '../stories/widgets/stories_bar.dart';
import 'dashboard_controller.dart';
import 'dashboard_widget.dart';
import 'dashboard_widget_repository.dart';
import 'dashboard_widget_view.dart';
import 'widgets/announcements_widget.dart';

/// Ab dieser Breite stehen Dashboard und Chat nebeneinander (Desktop),
/// darunter wechseln sie über eine Tab-Leiste.
const double _desktopSideBySideWidth = 800;

/// Maximale Breite des Dashboards auf Desktop (z.B. 720), darunter volle Breite.
const double _desktopMaxWidth = 720;

/// Start-Seite: Dashboard und Chat.
///
/// Auf Desktop (>= [_desktopSideBySideWidth]) stehen beide nebeneinander,
/// auf schmalen Bildschirmen über eine Tab-Leiste mit PageView. Der Chat-Tab
/// trägt einen Unread-Zähler aus der Unread-Registry.
class HomeScreen extends StatefulWidget {
  const HomeScreen({this.announcementId, this.initialTab = 0, super.key});

  /// Aus einem Deep Link (`/home?ankuendigung=<id>`) — öffnet nach dem ersten
  /// Frame die Detailansicht dieser Ankündigung.
  final String? announcementId;

  /// Initialer Tab (0 = Dashboard, 1 = Chat), z. B. über `/home?tab=chat`.
  final int initialTab;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  late final PageController _pageController;
  late int _tabIndex;
  bool _announcementHandled = false;
  bool _initialTabApplied = false;

  @override
  void initState() {
    super.initState();
    final initialTab = widget.initialTab == 1 ? 1 : 0;
    _tabIndex = initialTab;
    _pageController = PageController(initialPage: initialTab);
    _scheduleAnnouncementOpen(widget.announcementId);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_initialTabApplied) {
      _initialTabApplied = true;
      if (_tabIndex != 0) {
        AppScope.of(context).dashboard.setHomeTab(_tabIndex);
      }
    }
  }

  @override
  void didUpdateWidget(HomeScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.announcementId != oldWidget.announcementId) {
      _announcementHandled = false;
      _scheduleAnnouncementOpen(widget.announcementId);
    }
  }

  void _scheduleAnnouncementOpen(String? id) {
    if (id == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(_openAnnouncement(id));
    });
  }

  /// Öffnet die per Deep Link angeforderte Ankündigung und räumt danach den
  /// Query-Parameter auf, damit ein Rebuild das Sheet nicht erneut öffnet.
  Future<void> _openAnnouncement(String id) async {
    if (_announcementHandled || !mounted) return;
    _announcementHandled = true;
    try {
      final list = await AppScope.of(context).announcements.listActive();
      if (!mounted) return;
      Announcement? match;
      for (final announcement in list) {
        if (announcement.id == id) {
          match = announcement;
          break;
        }
      }
      if (match != null) {
        await showAnnouncementSheet(context, match);
      }
    } catch (_) {
      // Ohne Treffer bleibt es beim normalen Dashboard.
    }
    if (!mounted) return;
    if (GoRouterState.of(
      context,
    ).uri.queryParameters.containsKey('ankuendigung')) {
      context.go('/home');
    }
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  void _setTab(int index) {
    setState(() => _tabIndex = index);
    AppScope.of(context).dashboard.setHomeTab(index);
    _pageController.animateToPage(
      index,
      duration: const Duration(milliseconds: 250),
      curve: Curves.easeOut,
    );
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= _desktopSideBySideWidth;
        return DesignSurface(
          child: wide
              ? Column(
                  children: [
                    StoriesBar(
                      controller: AppScope.of(context).dashboard,
                      service: AppScope.of(context).stories,
                    ),
                    const Expanded(
                      child: Row(
                        children: [
                          Expanded(child: DashboardTab()),
                          DesignDivider(axis: Axis.vertical),
                          Expanded(child: ChatTab()),
                        ],
                      ),
                    ),
                  ],
                )
              : Column(
                  children: [
                    StoriesBar(
                      controller: AppScope.of(context).dashboard,
                      service: AppScope.of(context).stories,
                    ),
                    _HomeTabBar(index: _tabIndex, onChanged: _setTab),
                    Expanded(
                      child: PageView(
                        controller: _pageController,
                        onPageChanged: (index) {
                          setState(() => _tabIndex = index);
                          AppScope.of(context).dashboard.setHomeTab(index);
                        },
                        children: const [DashboardTab(), ChatTab()],
                      ),
                    ),
                  ],
                ),
        );
      },
    );
  }
}

/// Tab-Leiste des Home-Screens (Dashboard | Chat) im Segmented-Pill-Stil.
class _HomeTabBar extends StatelessWidget {
  final int index;
  final ValueChanged<int> onChanged;

  const _HomeTabBar({required this.index, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    return ListenableBuilder(
      listenable: Listenable.merge([scope.notification, scope.chat]),
      builder: (context, _) {
        final unreadIds = {
          ...scope.notification.unreadConversationIds,
          ...scope.chat.unreadConversationIds,
        };
        return DesignTabBar(
          index: index,
          onChanged: onChanged,
          items: <DesignTabBarItem>[
            const DesignTabBarItem(
              icon: Icons.space_dashboard_rounded,
              label: 'Dashboard',
            ),
            DesignTabBarItem(
              icon: Icons.chat_rounded,
              label: 'Chat',
              badgeLabel: unreadIds.isEmpty
                  ? null
                  : (unreadIds.length > 99 ? '99+' : '${unreadIds.length}'),
            ),
          ],
        );
      },
    );
  }
}

/// Modulares Dashboard aus platzierbaren Widgets.
///
/// Normal-Modus: scrollende Liste mit Pull-to-Refresh. Edit-Modus: Widgets
/// per Drag & Drop oder Pfeilen sortieren, entfernen, hinzufügen (FAB) und
/// konfigurieren (Tipp auf die Karte).
class DashboardTab extends StatelessWidget {
  const DashboardTab({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = AppScope.of(context).dashboard;
    final repository = AppScope.of(context).dashboardWidgets;
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final editing = controller.editing;
        return Stack(
          children: [
            LayoutBuilder(
              builder: (context, constraints) {
                return Center(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      maxWidth: constraints.maxWidth >= _desktopMaxWidth
                          ? _desktopMaxWidth
                          : double.infinity,
                    ),
                    child: DesignRefreshIndicator(
                      onRefresh: controller.refreshAll,
                      child: _buildList(
                        context,
                        controller,
                        repository,
                        editing,
                      ),
                    ),
                  ),
                );
              },
            ),
            if (editing)
              _AddWidgetFab(onPressed: () => _showAddWidgetSheet(context)),
          ],
        );
      },
    );
  }

  Widget _buildList(
    BuildContext context,
    DashboardController controller,
    DashboardWidgetRepository repository,
    bool editing,
  ) {
    final tokens = DesignTheme.of(context);
    final layout = controller.layout;
    final padding = EdgeInsets.only(bottom: editing ? 96 : tokens.spaceXl);
    final entries = <Widget>[
      for (var i = 0; i < layout.widgets.length; i++)
        DashboardWidgetView(
          controller: controller,
          spec: repository.specFor(layout.widgets[i].type),
          index: i,
          total: layout.widgets.length,
        ),
    ];
    if (editing) {
      return ReorderableListView(
        padding: padding,
        buildDefaultDragHandles: false,
        onReorderItem: (oldIndex, newIndex) =>
            controller.moveWidget(oldIndex, newIndex),
        children: [
          for (var i = 0; i < entries.length; i++)
            if (layout.widgets[i].type.pinned)
              KeyedSubtree(
                key: ValueKey(layout.widgets[i].type),
                child: entries[i],
              )
            else
              ReorderableDelayedDragStartListener(
                key: ValueKey(layout.widgets[i].type),
                index: i,
                child: entries[i],
              ),
        ],
      );
    }
    return ListView(padding: padding, children: entries);
  }

  Future<void> _showAddWidgetSheet(BuildContext context) async {
    final controller = AppScope.of(context).dashboard;
    final tokens = DesignTheme.of(context);
    await showDesignSheet(
      context: context,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          DesignText(
            'Widget hinzufügen',
            style: DesignTextStyle.subtitle,
            color: tokens.textHigh,
          ),
          SizedBox(height: tokens.spaceLg),
          for (final type in DashboardWidgetType.values)
            if (!type.pinned)
              _AddWidgetTile(
                type: type,
                added: controller.layout.widgets.any((c) => c.type == type),
                onTap: () {
                  controller.addWidget(type);
                  Navigator.pop(context);
                },
              ),
        ],
      ),
    );
  }
}

class _AddWidgetFab extends StatelessWidget {
  const _AddWidgetFab({required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    return Positioned(
      right: tokens.spaceLg,
      bottom: tokens.spaceLg,
      child: DesignFab(
        icon: Icons.add_rounded,
        onPressed: onPressed,
        tooltip: 'Widget hinzufügen',
      ),
    );
  }
}

class _AddWidgetTile extends StatelessWidget {
  const _AddWidgetTile({
    required this.type,
    required this.added,
    required this.onTap,
  });

  final DashboardWidgetType type;
  final bool added;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    return Opacity(
      opacity: added ? 0.45 : 1,
      child: PressScale(
        onTap: added ? null : onTap,
        child: Padding(
          padding: EdgeInsets.symmetric(vertical: tokens.spaceMd),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: tokens.surfaceVariant,
                  borderRadius: BorderRadius.circular(tokens.radiusMd),
                ),
                child: Icon(type.icon, size: 18, color: tokens.primary),
              ),
              SizedBox(width: tokens.spaceMd),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    DesignText(
                      type.title,
                      style: DesignTextStyle.body,
                      color: tokens.textHigh,
                    ),
                    SizedBox(height: tokens.spaceXs),
                    DesignText(
                      type.description,
                      style: DesignTextStyle.label,
                      color: tokens.textLow,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              if (added)
                Icon(
                  Icons.check_circle_rounded,
                  color: tokens.success,
                  size: 20,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

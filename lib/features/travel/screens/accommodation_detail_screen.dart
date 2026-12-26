import 'dart:developer' as developer;

import 'package:go_router/go_router.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/di/app_scope.dart';
import '../../../core/network/api_client.dart';
import '../../../core/utils/map_helper.dart';
import '../../../core/widgets/open_in_map_button.dart';
import '../../../design/theme/design_theme.dart';
import '../../../design/widgets/composite/design_bottom_sheet.dart';
import '../../../design/widgets/composite/design_dialog.dart';
import '../../../design/widgets/composite/design_list_tile.dart';
import '../../../design/widgets/composite/design_map_card.dart';
import '../../../design/widgets/composite/design_map_marker.dart';
import '../../../design/widgets/composite/design_refresh_indicator.dart';
import '../../../design/widgets/composite/design_subpage_header.dart';
import '../../../design/widgets/composite/design_toast.dart';
import '../../../design/widgets/foundation/design_surface.dart';
import '../../../design/widgets/foundation/design_text.dart';
import '../../../design/widgets/primitives/design_avatar.dart';
import '../../../design/widgets/primitives/design_button.dart';
import '../../../design/widgets/primitives/design_icon_button.dart';
import '../../../design/widgets/primitives/design_spinner.dart';
import '../../moderation/models/moderation_models.dart';
import '../../moderation/widgets/moderation_request_sheet.dart';
import '../models/travel_models.dart';
import '../services/travel_service.dart';
import '../travel_error_messages.dart';

/// Detailansicht einer Unterkunft im Kontext einer Reise.
///
/// Zeigt Beschreibung, Adresse, Kontaktdaten, Kartenposition und zugeordnete
/// Teilnehmer. Unterstützt Bearbeiten/Entfernen für Reiseleiter, Ersteller und
/// Admins (mit `👑`-Kennzeichnung für reine Admin-Aktionen).
class AccommodationDetailScreen extends StatefulWidget {
  final String tripId;
  final String accommodationId;

  /// Optional vorbekanntes Bearbeitungsrecht der Reise (`null` bei Deep-Links,
  /// dann wird es automatisch über `GET /trips/{id}` nachgeladen).
  final bool? canEdit;

  const AccommodationDetailScreen({
    super.key,
    required this.tripId,
    required this.accommodationId,
    this.canEdit,
  });

  @override
  State<AccommodationDetailScreen> createState() =>
      _AccommodationDetailScreenState();
}

class _AccommodationDetailScreenState extends State<AccommodationDetailScreen> {
  TravelService get _service => AppScope.of(context).travel;

  TravelAccommodation? _accommodation;
  bool? _resolvedCanEdit;
  bool _loading = true;
  bool _hasLoaded = false;
  bool _changed = false;
  String? _error;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_hasLoaded) {
      _hasLoaded = true;
      _load();
    }
  }

  bool get _canEdit => widget.canEdit ?? _resolvedCanEdit ?? false;

  /// Ob der aktuelle Nutzer die Katalog-Unterkunft angelegt hat.
  bool get _isCreator {
    final acc = _accommodation;
    final userId = AppScope.of(context).auth.userId;
    return acc?.createdBy != null && acc!.createdBy == userId;
  }

  bool get _isAdmin => AppScope.of(context).auth.isAdmin;

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final accFuture = _service.getAccommodationDetail(
        widget.tripId,
        widget.accommodationId,
      );
      Future<bool?>? tripEditFuture;
      if (widget.canEdit == null && _resolvedCanEdit == null) {
        tripEditFuture = _service
            .getTrip(widget.tripId)
            .then<bool?>((t) => t.canEdit)
            .catchError((Object _) => null);
      }
      final acc = await accFuture;
      final tripCanEdit = tripEditFuture != null ? await tripEditFuture : null;
      if (!mounted) return;
      setState(() {
        _accommodation = acc;
        if (tripCanEdit != null) _resolvedCanEdit = tripCanEdit;
        _loading = false;
      });
    } on ApiException catch (e) {
      developer.log('Failed to load accommodation', error: e);
      if (!mounted) return;
      setState(() {
        _error = travelErrorMessage(e);
        _loading = false;
      });
    } catch (e, st) {
      developer.log('Failed to load accommodation', error: e, stackTrace: st);
      if (!mounted) return;
      setState(() {
        _error = describeApiError(e);
        _loading = false;
      });
    }
  }

  void _navigateBack() {
    if (context.canPop()) {
      context.pop(_changed);
    } else {
      context.go('/reisen/${widget.tripId}');
    }
  }

  @override
  Widget build(BuildContext context) {
    final showMenu =
        _accommodation != null && (_canEdit || _isCreator || _isAdmin);
    return DesignSurface(
      child: Column(
        children: [
          DesignSubpageHeader(
            leading: DesignIconButton(
              icon: Icons.arrow_back_rounded,
              semanticLabel: 'Zurück',
              tooltip: 'Zurück',
              onPressed: _navigateBack,
            ),
            title: _accommodation?.name ?? 'Unterkunft',
            actions: [
              if (showMenu)
                DesignIconButton(
                  icon: Icons.more_vert_rounded,
                  semanticLabel: 'Weitere Optionen',
                  tooltip: 'Weitere Optionen',
                  onPressed: _openMenu,
                ),
              if (_accommodation != null)
                DesignIconButton(
                  icon: Icons.flag_rounded,
                  semanticLabel: 'Unterkunft melden',
                  tooltip: 'Unterkunft melden',
                  onPressed: _report,
                ),
            ],
          ),
          Expanded(child: _buildBody()),
        ],
      ),
    );
  }

  void _openMenu() {
    final acc = _accommodation;
    if (acc == null) return;
    final isCreator = _isCreator;
    final isAdmin = _isAdmin;
    final editIsAdminOnly = !_canEdit && !isCreator && isAdmin;
    final globalDeleteIsAdminOnly = !isCreator && isAdmin;
    final tokens = DesignTheme.of(context);
    final tilePadding = EdgeInsets.symmetric(vertical: tokens.spaceSm);

    showDesignSheet<void>(
      context: context,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DesignText(
            acc.name,
            style: DesignTextStyle.subtitle,
            color: tokens.textHigh,
          ),
          SizedBox(height: tokens.spaceLg),
          DesignListTile(
            padding: tilePadding,
            leading: Icon(Icons.edit_rounded, color: tokens.primary, size: 20),
            title: editIsAdminOnly ? '👑 Bearbeiten' : 'Bearbeiten',
            onTap: () async {
              Navigator.of(context).pop();
              final changed = await context.push<bool>(
                '/reisen/${widget.tripId}/unterkunft/'
                '${widget.accommodationId}/bearbeiten',
              );
              if (changed == true && mounted) {
                _changed = true;
                await _load();
              }
            },
          ),
          if (_canEdit)
            DesignListTile(
              padding: tilePadding,
              leading: Icon(
                Icons.link_off_rounded,
                color: tokens.textHigh,
                size: 20,
              ),
              title: 'Von Reise entfernen',
              onTap: () {
                Navigator.of(context).pop();
                _confirmDelete();
              },
            ),
          if (isCreator || isAdmin)
            DesignListTile(
              padding: tilePadding,
              leading: Icon(
                Icons.delete_outline_rounded,
                color: tokens.danger,
                size: 20,
              ),
              title: globalDeleteIsAdminOnly
                  ? '👑 Aus Katalog löschen'
                  : 'Aus Katalog löschen',
              onTap: () {
                Navigator.of(context).pop();
                _confirmDeleteGlobal(adminOnly: globalDeleteIsAdminOnly);
              },
            ),
        ],
      ),
    );
  }

  Future<void> _confirmDeleteGlobal({required bool adminOnly}) async {
    final confirmed = await showDesignDialog<bool>(
      context: context,
      title: adminOnly
          ? '👑 Unterkunft endgültig löschen?'
          : 'Unterkunft endgültig löschen?',
      message:
          'Die Unterkunft wird aus dem Katalog entfernt und ist für alle '
          'Reisen nicht mehr verfügbar.',
      cancelLabel: 'Abbrechen',
      confirmLabel: 'Löschen',
    );
    if (confirmed != true || !mounted) return;
    try {
      await _service.deleteAccommodationGlobal(widget.accommodationId);
      if (!mounted) return;
      if (context.canPop()) {
        context.pop(true);
      } else {
        context.go('/reisen/${widget.tripId}');
      }
    } on ApiException catch (e) {
      if (!mounted) return;
      showDesignToast(context, travelErrorMessage(e));
    } catch (e, st) {
      developer.log(
        'Failed to delete accommodation globally',
        error: e,
        stackTrace: st,
      );
      if (!mounted) return;
      showDesignToast(context, describeApiError(e));
    }
  }

  Future<void> _confirmDelete() async {
    final confirmed = await showDesignDialog<bool>(
      context: context,
      title: 'Unterkunft von der Reise entfernen?',
      message:
          'Der Eintrag bleibt im Katalog und kann in anderen Reisen '
          'weiterverwendet werden.',
      cancelLabel: 'Abbrechen',
      confirmLabel: 'Entfernen',
    );
    if (confirmed != true || !mounted) return;
    try {
      await _service.deleteAccommodation(widget.tripId, widget.accommodationId);
      if (!mounted) return;
      if (context.canPop()) {
        context.pop(true);
      } else {
        context.go('/reisen/${widget.tripId}');
      }
    } on ApiException catch (e) {
      if (!mounted) return;
      showDesignToast(context, travelErrorMessage(e));
    } catch (e, st) {
      developer.log('Failed to delete accommodation', error: e, stackTrace: st);
      if (!mounted) return;
      showDesignToast(context, describeApiError(e));
    }
  }

  Future<void> _report() async {
    final acc = _accommodation;
    if (acc == null) return;
    await showModerationRequestSheet(
      context,
      objectType: ModerationObjectType.travelAccommodation,
      objectId: acc.id,
      objectName: acc.name,
      isOwn: _canEdit || _isCreator,
    );
  }

  Widget _buildBody() {
    final tokens = DesignTheme.of(context);
    if (_loading) {
      return Center(child: DesignSpinner(color: tokens.primary));
    }

    if (_error != null) {
      return DesignRefreshIndicator(
        onRefresh: _load,
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.all(tokens.spaceXl),
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DesignText(
                  'Fehler beim Laden der Unterkunft',
                  style: DesignTextStyle.body,
                  color: tokens.textHigh,
                  linkify: false,
                ),
                SizedBox(height: tokens.spaceSm),
                DesignText(
                  _error!,
                  style: DesignTextStyle.label,
                  color: tokens.textLow,
                ),
                SizedBox(height: tokens.spaceMd),
                DesignButton(
                  variant: DesignButtonVariant.outlined,
                  label: 'Erneut versuchen',
                  onPressed: _load,
                ),
              ],
            ),
          ),
        ),
      );
    }

    final acc = _accommodation!;
    final currentUserId = AppScope.of(context).auth.userId;
    final isMine =
        currentUserId != null && acc.users.any((u) => u.id == currentUserId);
    final hasCoords = acc.latitude != null && acc.longitude != null;

    return DesignRefreshIndicator(
      onRefresh: _load,
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.fromLTRB(
          tokens.spaceLg,
          tokens.spaceSm,
          tokens.spaceLg,
          tokens.spaceXl,
        ),
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 960),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (acc.description != null && acc.description!.isNotEmpty) ...[
                  DesignText(
                    acc.description!,
                    style: DesignTextStyle.body,
                    color: tokens.textHigh,
                  ),
                  SizedBox(height: tokens.spaceLg),
                ],
                if (acc.address != null && acc.address!.isNotEmpty) ...[
                  _InfoRow(icon: Icons.location_on_rounded, text: acc.address!),
                  SizedBox(height: tokens.spaceXs),
                ],
                if (acc.phone != null && acc.phone!.isNotEmpty) ...[
                  _InfoRow(icon: Icons.phone_rounded, text: acc.phone!),
                  SizedBox(height: tokens.spaceXs),
                ],
                if (acc.mail != null && acc.mail!.isNotEmpty) ...[
                  _InfoRow(icon: Icons.mail_rounded, text: acc.mail!),
                  SizedBox(height: tokens.spaceXs),
                ],
                if (hasCoords) ...[
                  SizedBox(height: tokens.spaceLg),
                  Stack(
                    children: [
                      DesignMapCard(
                        center: LatLng(acc.latitude!, acc.longitude!),
                        initialZoom: 14,
                        markers: [
                          designMapMarker(
                            point: LatLng(acc.latitude!, acc.longitude!),
                            icon: Icons.location_on_rounded,
                            color: isMine ? tokens.primary : tokens.danger,
                          ),
                        ],
                        height: 180,
                        interactive: true,
                      ),
                      OpenInMapButton(
                        target: MapTarget(
                          latitude: acc.latitude!,
                          longitude: acc.longitude!,
                          osmId: acc.osmId,
                          label: acc.name,
                        ),
                      ),
                    ],
                  ),
                ],
                if (acc.users.isNotEmpty) ...[
                  SizedBox(height: tokens.spaceXl),
                  DesignText(
                    'Zugeordnete Nutzer (${acc.users.length})',
                    style: DesignTextStyle.subtitle,
                    color: tokens.textHigh,
                  ),
                  SizedBox(height: tokens.spaceSm),
                  Wrap(
                    spacing: tokens.spaceSm,
                    runSpacing: tokens.spaceSm,
                    children: acc.users.map((u) {
                      return Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          DesignAvatar(
                            imageUrl: u.image,
                            name: u.displayName,
                            size: 32,
                          ),
                          SizedBox(width: tokens.spaceXs),
                          DesignText(
                            u.displayName,
                            style: DesignTextStyle.label,
                            color: tokens.textHigh,
                          ),
                        ],
                      );
                    }).toList(),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 18, color: tokens.textLow),
        SizedBox(width: tokens.spaceSm),
        Expanded(
          child: DesignText(
            text,
            style: DesignTextStyle.body,
            color: tokens.textHigh,
            linkify: false,
          ),
        ),
      ],
    );
  }
}

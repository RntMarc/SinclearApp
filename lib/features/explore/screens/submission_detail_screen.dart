import 'dart:developer' as developer;
import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:latlong2/latlong.dart';
import '../../../core/di/app_scope.dart';
import '../../../core/utils/date_utils.dart';
import '../../../design/theme/design_theme.dart';
import '../../../design/widgets/composite/design_map_card.dart';
import '../../../design/widgets/composite/design_map_marker.dart';
import '../../../design/widgets/composite/design_subpage_header.dart';
import '../../../design/widgets/foundation/design_surface.dart';
import '../../../design/widgets/foundation/design_text.dart';
import '../../../design/widgets/primitives/design_adaptive_image.dart';
import '../../../design/widgets/primitives/design_badge.dart';
import '../../../design/widgets/primitives/design_button.dart';
import '../../../design/widgets/primitives/design_card.dart';
import '../../../design/widgets/primitives/design_icon_button.dart';
import '../../../design/widgets/primitives/design_spinner.dart';
import '../models/explore_models.dart';
import '../screens/submit_place_screen.dart';
import '../widgets/detail_widgets.dart';

class SubmissionDetailScreen extends StatefulWidget {
  final String id;

  const SubmissionDetailScreen({super.key, required this.id});

  @override
  State<SubmissionDetailScreen> createState() => _SubmissionDetailScreenState();
}

class _SubmissionDetailScreenState extends State<SubmissionDetailScreen> {
  ExploreSubmission? _submission;
  bool _loading = true;
  String? _error;
  bool _hasLoaded = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_hasLoaded) {
      _hasLoaded = true;
      _load();
    }
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final explore = AppScope.of(context).explore;
      final submission = await explore.getSubmission(widget.id);
      if (!mounted) return;
      setState(() {
        _submission = submission;
        _loading = false;
        _error = null;
      });
    } catch (e, st) {
      developer.log('Failed to load submission', error: e, stackTrace: st);
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Einreichung konnte nicht geladen werden.';
      });
    }
  }

  Color _statusColor(DesignTokens tokens, String status) {
    return switch (status) {
      'pending' => tokens.warning,
      'approved' => tokens.success,
      'rejected' => tokens.danger,
      'transferred' => tokens.primary,
      _ => tokens.textLow,
    };
  }

  String _statusLabel(String status) {
    return switch (status) {
      'pending' => 'In Prüfung',
      'approved' => 'Freigegeben',
      'rejected' => 'Abgelehnt',
      'transferred' => 'Übernommen',
      _ => status,
    };
  }

  Future<void> _edit() async {
    if (_submission == null) return;
    final result = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => SubmitPlaceScreen(initial: _submission),
      ),
    );
    if (result == true && mounted) _load();
  }

  void _openPlace() {
    if (_submission?.targetPlaceId != null) {
      context.go('/entdecken/${_submission!.targetPlaceId}');
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    return DesignSurface(
      child: Column(
        children: [
          DesignSubpageHeader(
            leading: DesignIconButton(
              icon: Icons.arrow_back_rounded,
              semanticLabel: 'Zurück',
              onPressed: () => context.pop(),
            ),
            title: 'Einreichung',
          ),
          Expanded(child: _buildBody(tokens)),
        ],
      ),
    );
  }

  Widget _buildBody(DesignTokens tokens) {
    if (_loading) {
      return Center(child: DesignSpinner(color: tokens.primary));
    }

    if (_error != null || _submission == null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.error_outline, size: 48, color: tokens.danger),
            SizedBox(height: tokens.spaceSm),
            DesignText(
              _error ?? 'Unbekannter Fehler',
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
      );
    }

    final s = _submission!;
    final statusColor = _statusColor(tokens, s.status);

    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        tokens.spaceLg,
        tokens.spaceLg,
        tokens.spaceLg,
        tokens.spaceXl,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: DesignText(
                  s.name,
                  style: DesignTextStyle.subtitle,
                  color: tokens.textHigh,
                ),
              ),
              SizedBox(width: tokens.spaceSm),
              DesignBadge(label: _statusLabel(s.status), color: statusColor),
            ],
          ),
          SizedBox(height: tokens.spaceLg),
          if (s.photo != null) ...[
            DesignAdaptiveImage(
              source: s.photo,
              width: double.infinity,
              height: 200,
              fit: BoxFit.cover,
              borderRadius: BorderRadius.circular(tokens.radiusMd),
            ),
            SizedBox(height: tokens.spaceLg),
          ],
          _mapCard(tokens),
          SizedBox(height: tokens.spaceLg),
          _infoSection(tokens),
          if (s.rating != null) ...[
            SizedBox(height: tokens.spaceLg),
            DesignText(
              'Deine Bewertung',
              style: DesignTextStyle.subtitle,
              color: tokens.textHigh,
            ),
            SizedBox(height: tokens.spaceSm),
            PlaceStarRating(rating: s.rating!, size: 28),
            if (s.comment != null && s.comment!.isNotEmpty) ...[
              SizedBox(height: tokens.spaceSm),
              DesignText(
                s.comment!,
                style: DesignTextStyle.body,
                color: tokens.textHigh,
              ),
            ],
          ],
          if (s.adminNote != null && s.adminNote!.isNotEmpty) ...[
            SizedBox(height: tokens.spaceLg),
            DesignText(
              'Admin-Notiz',
              style: DesignTextStyle.subtitle,
              color: tokens.textHigh,
            ),
            SizedBox(height: tokens.spaceSm),
            DesignCard(
              margin: EdgeInsets.zero,
              padding: EdgeInsets.all(tokens.spaceMd),
              child: DesignText(
                s.adminNote!,
                style: DesignTextStyle.body,
                color: tokens.textHigh,
              ),
            ),
          ],
          if (s.note != null && s.note!.isNotEmpty) ...[
            SizedBox(height: tokens.spaceLg),
            DesignText(
              'Deine Notiz',
              style: DesignTextStyle.subtitle,
              color: tokens.textHigh,
            ),
            SizedBox(height: tokens.spaceSm),
            DesignText(
              s.note!,
              style: DesignTextStyle.body,
              color: tokens.textLow,
            ),
          ],
          SizedBox(height: tokens.spaceLg),
          _metaSection(tokens),
          SizedBox(height: tokens.spaceXl),
          _actionButtons(tokens),
        ],
      ),
    );
  }

  Widget _mapCard(DesignTokens tokens) {
    final s = _submission!;
    final latLng = LatLng(s.latitude, s.longitude);
    return DesignMapCard(
      center: latLng,
      initialZoom: 15,
      height: 180,
      markers: [
        designMapMarker(
          point: latLng,
          icon: Icons.location_on_rounded,
          color: tokens.danger,
        ),
      ],
    );
  }

  Widget _infoSection(DesignTokens tokens) {
    final s = _submission!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (s.address != null && s.address!.isNotEmpty)
          _infoRow(Icons.location_on_outlined, s.address!, tokens),
        if (s.website != null && s.website!.isNotEmpty)
          _infoRow(Icons.language_rounded, s.website!, tokens),
        if (s.mapLink != null && s.mapLink!.isNotEmpty)
          _infoRow(Icons.map_rounded, s.mapLink!, tokens),
        _infoRow(
          Icons.gps_fixed_rounded,
          '${s.latitude.toStringAsFixed(5)}, ${s.longitude.toStringAsFixed(5)}',
          tokens,
        ),
      ],
    );
  }

  Widget _infoRow(IconData icon, String text, DesignTokens tokens) {
    return Padding(
      padding: EdgeInsets.only(bottom: tokens.spaceSm),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 20, color: tokens.primary),
          SizedBox(width: tokens.spaceSm),
          Expanded(
            child: DesignText(
              text,
              style: DesignTextStyle.body,
              color: tokens.textHigh,
            ),
          ),
        ],
      ),
    );
  }

  Widget _metaSection(DesignTokens tokens) {
    final s = _submission!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _metaRow('Erstellt', _formatDate(s.createdAt), tokens),
        _metaRow('Aktualisiert', _formatDate(s.updatedAt), tokens),
        if (s.targetPlaceId != null)
          _metaRow('Übernommen als Place-ID', s.targetPlaceId!, tokens),
      ],
    );
  }

  String _formatDate(String iso) {
    try {
      final dt = parseApiDate(iso);
      return '${dt.day.toString().padLeft(2, '0')}.'
          '${dt.month.toString().padLeft(2, '0')}.${dt.year}';
    } catch (_) {
      return iso.length >= 10 ? iso.substring(0, 10) : iso;
    }
  }

  Widget _metaRow(String label, String value, DesignTokens tokens) {
    return Padding(
      padding: EdgeInsets.only(bottom: tokens.spaceXs),
      child: Row(
        children: [
          DesignText(
            '$label: ',
            style: DesignTextStyle.label,
            color: tokens.textLow,
          ),
          Expanded(
            child: DesignText(
              value,
              style: DesignTextStyle.label,
              color: tokens.textHigh,
            ),
          ),
        ],
      ),
    );
  }

  Widget _actionButtons(DesignTokens tokens) {
    final s = _submission!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (s.isPending)
          DesignButton(
            variant: DesignButtonVariant.filled,
            icon: Icons.edit_rounded,
            label: 'Bearbeiten',
            fullWidth: true,
            onPressed: _edit,
          ),
        if (s.isPending && s.targetPlaceId != null)
          SizedBox(height: tokens.spaceMd),
        if (s.targetPlaceId != null)
          DesignButton(
            variant: DesignButtonVariant.filled,
            icon: Icons.location_on_rounded,
            label: 'Zum Ort',
            fullWidth: true,
            onPressed: _openPlace,
          ),
      ],
    );
  }
}

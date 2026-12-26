import 'dart:developer' as developer;

import 'package:flutter_map/flutter_map.dart';
import 'package:go_router/go_router.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/di/app_scope.dart';
import '../../../core/image/image_provider_helper.dart';
import '../../../core/network/api_client.dart';
import '../../../core/utils/date_utils.dart';
import '../../../design/theme/design_theme.dart';
import '../../../design/widgets/composite/design_map_card.dart';
import '../../../design/widgets/composite/design_map_marker.dart';
import '../../../design/widgets/composite/design_subpage_header.dart';
import '../../../design/widgets/composite/design_toast.dart';
import '../../../design/widgets/foundation/design_surface.dart';
import '../../../design/widgets/foundation/design_text.dart';
import '../../../design/widgets/primitives/design_button.dart';
import '../../../design/widgets/primitives/design_icon_button.dart';
import '../../../design/widgets/primitives/design_spinner.dart';
import '../../../design/widgets/primitives/design_switch.dart';
import '../../../design/widgets/primitives/design_text_field.dart';
import '../../../design/widgets/primitives/press_scale.dart';
import '../services/travel_service.dart';
import '../travel_error_messages.dart';
import '../widgets/event_banner_picker.dart';
import '../widgets/travel_timing_fields.dart';

/// Formular zum Erstellen/Bearbeiten eines Reise-Events oder
/// Standalone-Events. Mit [tripId] gesetzt wird ein Reise-Event bearbeitet,
/// sonst ein Standalone-Event.
class EventFormScreen extends StatefulWidget {
  final String? tripId;
  final String? eventId;

  const EventFormScreen({super.key, this.tripId, this.eventId});

  @override
  State<EventFormScreen> createState() => _EventFormScreenState();
}

class _EventFormScreenState extends State<EventFormScreen> {
  TravelService get _service => AppScope.of(context).travel;

  final _name = TextEditingController();
  final _description = TextEditingController();
  final _url = TextEditingController();
  final _organizer = TextEditingController();
  final _address = TextEditingController();
  final _ticket = TextEditingController();
  final _ticketUrl = TextEditingController();
  final _mapController = MapController();

  TravelTimingInput _timing = const TravelTimingInput(
    allDay: false,
    timezone: 'UTC',
  );

  bool _hasTickets = false;
  String? _banner;
  bool _bannerTouched = false;
  LatLng? _location;
  bool _showMapPicker = false;
  bool _initialized = false;
  bool _loading = false;
  bool _saving = false;
  String? _error;
  String? _nameError;
  String? _timingError;

  bool get _isEdit => widget.eventId != null;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initialized) return;
    _initialized = true;
    _timing = TravelTimingInput(
      allDay: false,
      timezone: AppScope.of(context).timeZones.effective,
    );
    if (_isEdit) {
      _loading = true;
      _load();
    }
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final event = await _service.getEventUnified(widget.eventId!);
      if (!mounted) return;
      setState(() {
        _name.text = event.name;
        _description.text = event.description ?? '';
        _url.text = event.url ?? '';
        _organizer.text = event.organizer ?? '';
        _address.text = event.address ?? '';
        _ticket.text = event.ticket ?? '';
        _ticketUrl.text = event.ticketUrl ?? '';
        _hasTickets = event.hastickets == '1';
        _banner = event.image;
        if (event.latitude != null && event.longitude != null) {
          _location = LatLng(event.latitude!, event.longitude!);
          _showMapPicker = true;
        }
        _timing = TravelTimingInput(
          allDay: event.allDay,
          timezone: event.timezone,
          startDate: event.startDate,
          endDate: event.endDate,
          startAt: event.startAt != null
              ? instantToWallTime(event.startAt!, event.timezone)
              : null,
          endAt: event.endAt != null
              ? instantToWallTime(event.endAt!, event.timezone)
              : null,
        );
        _loading = false;
      });
    } on ApiException catch (e) {
      developer.log('Failed to load event', error: e);
      if (!mounted) return;
      setState(() {
        _error = travelErrorMessage(e);
        _loading = false;
      });
    } catch (e, st) {
      developer.log('Failed to load event', error: e, stackTrace: st);
      if (!mounted) return;
      setState(() {
        _error = describeApiError(e);
        _loading = false;
      });
    }
  }

  Future<void> _pickBanner() async {
    final banner = await pickEventBanner(context);
    if (banner == null || !mounted) return;
    setState(() {
      _banner = banner;
      _bannerTouched = true;
    });
  }

  void _removeBanner() {
    setState(() {
      _banner = null;
      _bannerTouched = true;
    });
  }

  bool _validate() {
    String? nameError;
    String? timingError;
    if (_name.text.trim().isEmpty) {
      nameError = 'Bitte gib einen Namen an.';
    }
    if (_timing.allDay) {
      if (_timing.startDate == null || _timing.endDate == null) {
        timingError = 'Bitte gib Start- und Enddatum an.';
      }
    } else {
      if (_timing.startAt == null || _timing.endAt == null) {
        timingError = 'Bitte gib Start- und Endzeit an.';
      }
    }
    setState(() {
      _nameError = nameError;
      _timingError = timingError;
    });
    return nameError == null && timingError == null;
  }

  Future<void> _save() async {
    if (!_validate()) return;
    final name = _name.text.trim();
    final ticketText = _hasTickets ? _ticket.text.trim() : '';
    final ticketUrlText = _hasTickets ? _ticketUrl.text.trim() : '';
    final clearBanner = _bannerTouched && _banner == null;

    setState(() => _saving = true);
    try {
      if (widget.tripId != null) {
        if (_isEdit) {
          await _service.updateTripEvent(
            widget.tripId!,
            widget.eventId!,
            name: name,
            description: _description.text.trim(),
            allDay: _timing.allDay,
            timezone: _timing.timezone,
            startDate: _timing.startDate,
            endDate: _timing.endDate,
            startAt: _timing.startAt,
            endAt: _timing.endAt,
            hastickets: _hasTickets,
            ticket: ticketText,
            ticketUrl: ticketUrlText,
            url: _url.text.trim(),
            organizer: _organizer.text.trim(),
            address: _address.text.trim(),
            latitude: _location?.latitude,
            longitude: _location?.longitude,
            image: _bannerTouched ? _banner : null,
            clearImage: clearBanner,
          );
        } else {
          await _service.createTripEvent(
            widget.tripId!,
            name: name,
            description: _description.text.trim().isEmpty
                ? null
                : _description.text.trim(),
            allDay: _timing.allDay,
            timezone: _timing.timezone,
            startDate: _timing.startDate,
            endDate: _timing.endDate,
            startAt: _timing.startAt,
            endAt: _timing.endAt,
            hastickets: _hasTickets,
            ticket: ticketText.isEmpty ? null : ticketText,
            ticketUrl: ticketUrlText.isEmpty ? null : ticketUrlText,
            url: _url.text.trim().isEmpty ? null : _url.text.trim(),
            organizer: _organizer.text.trim().isEmpty
                ? null
                : _organizer.text.trim(),
            address: _address.text.trim().isEmpty ? null : _address.text.trim(),
            latitude: _location?.latitude,
            longitude: _location?.longitude,
            image: _banner,
          );
        }
      } else {
        if (_isEdit) {
          await _service.updateStandaloneEvent(
            widget.eventId!,
            name: name,
            description: _description.text.trim(),
            allDay: _timing.allDay,
            timezone: _timing.timezone,
            startDate: _timing.startDate,
            endDate: _timing.endDate,
            startAt: _timing.startAt,
            endAt: _timing.endAt,
            hastickets: _hasTickets,
            ticket: ticketText,
            ticketUrl: ticketUrlText,
            url: _url.text.trim(),
            organizer: _organizer.text.trim(),
            address: _address.text.trim(),
            latitude: _location?.latitude,
            longitude: _location?.longitude,
            image: _bannerTouched ? _banner : null,
            clearImage: clearBanner,
          );
        } else {
          await _service.createStandaloneEvent(
            name: name,
            description: _description.text.trim().isEmpty
                ? null
                : _description.text.trim(),
            allDay: _timing.allDay,
            timezone: _timing.timezone,
            startDate: _timing.startDate,
            endDate: _timing.endDate,
            startAt: _timing.startAt,
            endAt: _timing.endAt,
            hastickets: _hasTickets,
            ticket: ticketText.isEmpty ? null : ticketText,
            ticketUrl: ticketUrlText.isEmpty ? null : ticketUrlText,
            url: _url.text.trim().isEmpty ? null : _url.text.trim(),
            organizer: _organizer.text.trim().isEmpty
                ? null
                : _organizer.text.trim(),
            address: _address.text.trim().isEmpty ? null : _address.text.trim(),
            latitude: _location?.latitude,
            longitude: _location?.longitude,
            image: _banner,
          );
        }
      }
      if (!mounted) return;
      if (context.canPop()) {
        context.pop(true);
      } else {
        context.go(
          widget.tripId != null ? '/reisen/${widget.tripId}' : '/reisen',
        );
      }
    } on ApiException catch (e) {
      developer.log('Failed to save event', error: e);
      if (!mounted) return;
      showDesignToast(context, travelErrorMessage(e));
    } catch (e, st) {
      developer.log('Failed to save event', error: e, stackTrace: st);
      if (!mounted) return;
      showDesignToast(context, describeApiError(e));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _navigateBack() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(
        widget.tripId != null ? '/reisen/${widget.tripId}' : '/reisen',
      );
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _description.dispose();
    _url.dispose();
    _organizer.dispose();
    _address.dispose();
    _ticket.dispose();
    _ticketUrl.dispose();
    _mapController.dispose();
    super.dispose();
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
              tooltip: 'Zurück',
              onPressed: _navigateBack,
            ),
            title: _isEdit ? 'Event bearbeiten' : 'Neues Event',
          ),
          Expanded(
            child: _loading
                ? Center(child: DesignSpinner(color: tokens.primary))
                : _error != null
                ? _errorView(tokens)
                : SingleChildScrollView(
                    padding: EdgeInsets.fromLTRB(
                      tokens.spaceLg,
                      tokens.spaceSm,
                      tokens.spaceLg,
                      tokens.spaceXl,
                    ),
                    child: Align(
                      alignment: Alignment.topCenter,
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 720),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            DesignTextField(
                              label: 'Name',
                              hint: 'Name des Events',
                              controller: _name,
                              errorText: _nameError,
                              onChanged: (_) {
                                if (_nameError != null) {
                                  setState(() => _nameError = null);
                                }
                              },
                            ),
                            SizedBox(height: tokens.spaceMd),
                            DesignTextField(
                              label: 'Beschreibung',
                              hint: 'Beschreibung (optional)',
                              controller: _description,
                              maxLines: 3,
                            ),
                            SizedBox(height: tokens.spaceXl),
                            TravelTimingFields(
                              initial: _timing,
                              errorText: _timingError,
                              onChanged: (value) {
                                _timing = value;
                                if (_timingError != null) {
                                  setState(() => _timingError = null);
                                }
                              },
                            ),
                            SizedBox(height: tokens.spaceXl),
                            DesignText(
                              'Banner-Bild',
                              style: DesignTextStyle.label,
                              color: tokens.textLow,
                            ),
                            SizedBox(height: tokens.spaceSm),
                            _bannerSection(tokens),
                            SizedBox(height: tokens.spaceXl),
                            DesignTextField(
                              label: 'Ort/Adresse (optional)',
                              hint: 'Ort oder Adresse',
                              controller: _address,
                            ),
                            SizedBox(height: tokens.spaceMd),
                            _mapPickerSection(tokens),
                            SizedBox(height: tokens.spaceMd),
                            DesignTextField(
                              label: 'Veranstalter (optional)',
                              hint: 'Veranstalter',
                              controller: _organizer,
                            ),
                            SizedBox(height: tokens.spaceMd),
                            DesignTextField(
                              label: 'Link (optional)',
                              hint: 'https://...',
                              controller: _url,
                              keyboardType: TextInputType.url,
                            ),
                            SizedBox(height: tokens.spaceXl),
                            DesignText(
                              'Tickets',
                              style: DesignTextStyle.label,
                              color: tokens.textLow,
                            ),
                            SizedBox(height: tokens.spaceSm),
                            _ticketSection(tokens),
                            SizedBox(height: tokens.spaceXxl),
                            DesignButton(
                              label: _isEdit ? 'Speichern' : 'Erstellen',
                              fullWidth: true,
                              loading: _saving,
                              onPressed: _saving ? null : _save,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _bannerSection(DesignTokens tokens) {
    if (!eventBannerSupported) {
      return DesignText(
        'Auf diesem Gerät nicht verfügbar.',
        style: DesignTextStyle.label,
        color: tokens.textLow,
      );
    }
    final provider = resolveImageProvider(_banner);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (provider != null) ...[
          ClipRRect(
            borderRadius: BorderRadius.circular(tokens.radiusLg),
            child: AspectRatio(
              aspectRatio: 3.5 / 1,
              child: Image(
                image: provider,
                width: double.infinity,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => const SizedBox.shrink(),
              ),
            ),
          ),
          SizedBox(height: tokens.spaceMd),
        ],
        Wrap(
          spacing: tokens.spaceSm,
          runSpacing: tokens.spaceSm,
          children: [
            DesignButton(
              label: _banner != null ? 'Bild ändern' : 'Bild auswählen',
              variant: DesignButtonVariant.outlined,
              icon: Icons.image_rounded,
              onPressed: _pickBanner,
            ),
            if (_banner != null)
              DesignButton(
                label: 'Entfernen',
                variant: DesignButtonVariant.text,
                icon: Icons.delete_outline_rounded,
                onPressed: _removeBanner,
              ),
          ],
        ),
      ],
    );
  }

  Widget _mapPickerSection(DesignTokens tokens) {
    final location = _location;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        PressScale(
          onTap: () => setState(() => _showMapPicker = !_showMapPicker),
          borderRadius: BorderRadius.circular(tokens.radiusMd),
          semanticLabel: 'Position auf der Karte wählen',
          child: Padding(
            padding: EdgeInsets.symmetric(vertical: tokens.spaceSm),
            child: Row(
              children: [
                Icon(Icons.map_rounded, size: 18, color: tokens.primary),
                SizedBox(width: tokens.spaceSm),
                Expanded(
                  child: DesignText(
                    location != null
                        ? 'Position auf der Karte gesetzt'
                        : 'Position auf der Karte wählen (optional)',
                    style: DesignTextStyle.body,
                    color: tokens.primary,
                    linkify: false,
                  ),
                ),
                Icon(
                  _showMapPicker
                      ? Icons.expand_less_rounded
                      : Icons.expand_more_rounded,
                  color: tokens.primary,
                ),
              ],
            ),
          ),
        ),
        if (_showMapPicker) ...[
          SizedBox(height: tokens.spaceSm),
          DesignMapCard(
            center: location ?? const LatLng(51.1657, 10.4515),
            initialZoom: location != null ? 15 : 6,
            mapController: _mapController,
            height: 220,
            markers: location != null
                ? [
                    designMapMarker(
                      point: location,
                      icon: Icons.location_on_rounded,
                      color: tokens.danger,
                    ),
                  ]
                : const [],
            onMapTap: (_, latLng) => setState(() => _location = latLng),
          ),
          if (location != null) ...[
            SizedBox(height: tokens.spaceSm),
            Row(
              children: [
                Expanded(
                  child: DesignText(
                    '${location.latitude.toStringAsFixed(5)}, '
                    '${location.longitude.toStringAsFixed(5)}',
                    style: DesignTextStyle.label,
                    color: tokens.textLow,
                  ),
                ),
                DesignButton(
                  label: 'Position entfernen',
                  variant: DesignButtonVariant.text,
                  onPressed: () => setState(() => _location = null),
                ),
              ],
            ),
          ],
        ],
      ],
    );
  }

  Widget _ticketSection(DesignTokens tokens) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: DesignText(
                'Tickets für das Event verwalten',
                style: DesignTextStyle.body,
                color: tokens.textHigh,
                linkify: false,
              ),
            ),
            DesignSwitch(
              value: _hasTickets,
              semanticLabel: 'Tickets für das Event verwalten',
              onChanged: (v) => setState(() => _hasTickets = v),
            ),
          ],
        ),
        if (_hasTickets) ...[
          SizedBox(height: tokens.spaceMd),
          DesignTextField(
            label: 'Ticket-Informationen',
            hint: 'Hinweise zu den Tickets (optional)',
            controller: _ticket,
          ),
          SizedBox(height: tokens.spaceMd),
          DesignTextField(
            label: 'Ticket-URL (optional)',
            hint: 'https://...',
            controller: _ticketUrl,
            keyboardType: TextInputType.url,
          ),
        ],
      ],
    );
  }

  Widget _errorView(DesignTokens tokens) {
    return SingleChildScrollView(
      padding: EdgeInsets.all(tokens.spaceXl),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            DesignText(
              _error!,
              style: DesignTextStyle.body,
              color: tokens.textHigh,
              linkify: false,
            ),
            SizedBox(height: tokens.spaceMd),
            DesignButton(
              label: 'Erneut versuchen',
              variant: DesignButtonVariant.outlined,
              onPressed: _load,
            ),
          ],
        ),
      ),
    );
  }
}
